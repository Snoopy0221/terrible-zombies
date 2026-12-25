extends Node
## Co-op networking (prototype, autoload "Net").
##
## Start the game with one of these after `--` on the command line:
##   godot --path . -- --host                 host a game (port 24680)
##   godot --path . -- --join=192.168.1.20    join one (default 127.0.0.1)
## Either flag skips the main menu. Without one the game opens on the menu,
## where PLAY is single-player and CO-OP hosts or joins.
##
## The host runs the real game: rounds, zombies (AI and ragdoll physics) and
## every hit. A joining player:
##  - moves and aims locally and sends its pose ~30 times a second;
##  - sends its shots, projectiles and knife swings to the host, which fires
##    them from that player's puppet (so hits and points are decided there);
##  - sees the host's zombies as ZombiePuppets: skins posed from snapshots of
##    every zombie's 16 body parts, packed to ~200 bytes each: 20 a second
##    for zombies near another player, 5-10 for far ones, about one for
##    ones lying still; drawn a little behind so they can be smoothed;
##  - gets its own damage and points back from the host.
## Everyone sees every other player as a PlayerPuppet: one of the four 1920s
## people (PlayerPuppet.LOOKS). The host shuffles them once per session and
## deals them out in join order (the host first), so each player in a session
## is someone different; a player who leaves frees theirs for the next to join.
## The mystery box, ammo and health regen stay per player.

const PORT := 24680
const MAX_PLAYERS := 4
const POSE_RATE := 30.0             ## player pose messages a second
const SNAP_RATE := 20.0             ## zombie snapshot ticks a second (the most a zombie is sent)
const PACKET_BYTES := 1100          ## a snapshot packet stays under one MTU, even through a VPN
## How often a zombie is sent, by its distance to the nearest other player:
## [up to metres, seconds between snapshots]. Past the last: FAR_PERIOD.
const NEAR_TIERS := [[14.0, 0.05], [28.0, 0.1]]
const FAR_PERIOD := 0.2
const STILL_MOVE := 0.01            ## metres a part must move for a zombie to count as moving
const STILL_PERIOD := 1.0           ## a zombie lying still is still sent this often
const POS_SCALE := 4000.0           ## part offsets from the pelvis: 1/4 mm steps, up to ±8 m
const ROT_SCALE := 32767.0
## Body parts in snapshot order (ZombieRig.make_layout's names).
const PARTS := ["pelvis", "torso", "neck", "head",
		"arm_l", "forearm_l", "hand_l", "arm_r", "forearm_r", "hand_r",
		"thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r"]

enum Mode { OFFLINE, HOST, CLIENT }

var mode := Mode.OFFLINE
var status := ""
var bytes_per_second := 0.0         ## zombie snapshot bytes the host sent last second

var _scene: Node
var _player_puppets := {}           ## peer id -> PlayerPuppet
var _zombie_ids := {}               ## Zombie -> id (host)
var _sent := {}                     ## Zombie -> {t, pos: PackedVector3Array} at its last snapshot (host)
var _clock := 0.0
var _next_zombie_id := 1
var _zombie_puppets := {}           ## id -> ZombiePuppet (clients)
var _pose_t := 0.0
var _snap_t := 0.0
var _rate_t := 0.0
var _bytes := 0
var _seq := 0
var _label: Label
var looks := {}                     ## peer id -> index into PlayerPuppet.LOOKS (dealt by the host)
var _look_order: Array[int] = []    ## the host's shuffled deck of looks for this session
var _offline_look := -1             ## single-player: a random look per game
var _self_body: PlayerPuppet        ## the local player's own body: only its shadow shows
const UPGRADED := 100               ## added to a gun's number when it's Pack-a-Punched (_weapon_index)
var _peer_perks := {}               ## peer id -> {perk id: true} (host): what each guest has


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg == "--host":
			host()
		elif arg == "--join" or arg.begins_with("--join="):
			join(arg.get_slice("=", 1) if arg.contains("=") else "127.0.0.1")
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: status = "Couldn't reach the host")
	multiplayer.server_disconnected.connect(_on_server_gone)
	Events.round_started.connect(func(n: int, c: int) -> void: if is_host(): _round_started.rpc(n, c))
	Events.round_ended.connect(func(n: int, t: float) -> void: if is_host(): _round_ended.rpc(n, t))
	Events.round_progress.connect(func(r: int, a: int) -> void: if is_host(): _round_progress.rpc(r, a))
	Events.limb_lost.connect(_on_limb_lost)
	Events.perk_gained.connect(_send_perk.bind(true))
	Events.perk_lost.connect(_send_perk.bind(false))
	_build_label()


func host(port := PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		status = "Couldn't host on port %d" % port
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	_look_order.clear()
	for i in PlayerPuppet.LOOKS.size():
		_look_order.append(i)
	_look_order.shuffle()
	looks = {1: _look_order[0]}
	status = "Hosting on port %d" % port
	return OK


func join(address: String, port := PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		status = "Couldn't join %s" % address
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	Config.rounds_autostart = false   # the host runs the rounds
	status = "Joining %s..." % address
	return OK


## Back to single-player: drops the connection (a failed join from the menu).
func leave() -> void:
	multiplayer.multiplayer_peer = null
	mode = Mode.OFFLINE
	status = ""
	Config.rounds_autostart = true
	looks.clear()
	_player_puppets.clear()
	_zombie_puppets.clear()
	_zombie_ids.clear()
	_sent.clear()


func is_online() -> bool:
	return mode != Mode.OFFLINE


func is_host() -> bool:
	return mode == Mode.HOST


func is_client() -> bool:
	return mode == Mode.CLIENT


## The player this machine controls (the map's own Player node).
func local_player() -> Node3D:
	return _scene.get_node_or_null("Player") as Node3D if is_instance_valid(_scene) else null


# --- Hooks the game calls ------------------------------------------------------

## On a joining player: sends a hitscan shot to the host instead of firing it
## here. Returns true if it did (the caller then skips its own hit detection).
func relay_shot(player: Node, weapon: WeaponDef, origin: Vector3, forward: Vector3,
		spread_scale: float) -> bool:
	if not is_client() or player != local_player():
		return false
	_shot.rpc_id(1, _weapon_index(player, weapon), origin, forward, spread_scale)
	return true


## On a joining player: the host launches the same projectile from its puppet.
## (The local one still flies, for the look of it; it can't hurt anything here.)
func relay_projectile(player: Node, weapon: WeaponDef, from: Vector3, velocity: Vector3) -> void:
	if is_client() and player == local_player():
		_projectile.rpc_id(1, _weapon_index(player, weapon), from, velocity)


## On a joining player: sends a knife swing to the host. Returns true if it did.
func relay_melee(player: Node, origin: Vector3, forward: Vector3) -> bool:
	if not is_client() or player != local_player():
		return false
	_melee.rpc_id(1, origin, forward)
	return true


## Host: a zombie hit another player's puppet; that player takes the damage.
func hurt_peer(peer: int, hit: Hit) -> void:
	if is_host():
		_hurt.rpc_id(peer, hit.damage, hit.impulse, hit.direction, int(hit.kind))


## Host: a zombie is about to swipe at another player's puppet; that player is warned.
func warn_peer(peer: int, zombie: Node3D) -> void:
	if is_host():
		_warn.rpc_id(peer, zombie.get_instance_id() & 0x7fffffff, zombie.global_position)


## Host: points earned by another player (Points works them out from hits).
func award(peer: int, amount: int, reason: StringName) -> void:
	if is_host():
		_award.rpc_id(peer, amount, String(reason))


## A gun as a number for the others: its place in the player's base_weapons, plus
## UPGRADED if it's been through the Pack-a-Punch. -1 = none.
func _weapon_index(player: Node, weapon: WeaponDef) -> int:
	var list: Array = player.get("base_weapons")
	if list == null or weapon == null:
		return -1
	for i in list.size():
		if list[i] == weapon:
			return i
		if list[i] != null and list[i].upgrade == weapon:
			return i + UPGRADED
	return -1


func _weapon(index: int) -> WeaponDef:
	var p := local_player()
	if p == null or index < 0:
		return null
	var list: Array = p.get("base_weapons")
	var base := index % UPGRADED
	if base >= list.size():
		return null
	return list[base].upgrade if index >= UPGRADED else list[base]


# --- Per frame ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var scene := get_tree().current_scene
	if scene != _scene:
		_scene = scene
		_on_new_scene()
	_clock += delta
	_update_label(delta)
	_update_self_body()
	if not is_online() or multiplayer.multiplayer_peer.get_connection_status() \
			!= MultiplayerPeer.CONNECTION_CONNECTED or _scene == null:
		return
	_pose_t -= delta
	if _pose_t <= 0.0:
		_pose_t = 1.0 / POSE_RATE
		_send_pose()
	if is_host():
		_track_zombies()
		_snap_t -= delta
		if _snap_t <= 0.0:
			_snap_t = 1.0 / SNAP_RATE
			_send_snapshots()


func _on_new_scene() -> void:
	# The old scene freed its puppets with it.
	_make_self_body()
	_player_puppets.clear()
	_zombie_puppets.clear()
	_zombie_ids.clear()
	_sent.clear()
	if is_client() and local_player() != null and multiplayer.multiplayer_peer.get_connection_status() \
			== MultiplayerPeer.CONNECTION_CONNECTED:
		_request_world.rpc_id(1)
	elif is_host():
		_clear_zombies.rpc()


func _send_pose() -> void:
	var p := local_player()
	if p == null:
		return
	var head := p.get_node_or_null("Head") as Node3D
	var pitch := head.rotation.x if head else 0.0
	var alive: bool = p.is_alive() if p.has_method("is_alive") else true
	var weapon: WeaponDef = p.get("primary_weapon")
	_pose.rpc(p.global_position, p.rotation.y, pitch, _weapon_index(p, weapon), alive, _is_low(p))


## Sliding (or still under something after one).
func _is_low(p: Node) -> bool:
	return p.has_method("is_low") and p.is_low()


# --- Players ---------------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if is_host():
		status = "Hosting: %d joined" % multiplayer.get_peers().size()
		for look in _look_order:   # the next free look in this session's shuffled order
			if not looks.values().has(look):
				looks[id] = look
				break
		_set_looks.rpc(looks)
		_apply_looks()


func _on_peer_disconnected(id: int) -> void:
	var p: Node = _player_puppets.get(id)
	if is_instance_valid(p):
		p.queue_free()
	_player_puppets.erase(id)
	_peer_perks.erase(id)
	if is_host():
		status = "Hosting: %d joined" % multiplayer.get_peers().size()
		looks.erase(id)
		_set_looks.rpc(looks)


## Who each player is this session: the host deals them, everyone shows them.
@rpc("authority", "reliable")
func _set_looks(dealt: Dictionary) -> void:
	looks = dealt
	_apply_looks()


func _apply_looks() -> void:
	for id: int in _player_puppets:
		var p: PlayerPuppet = _player_puppets[id]
		if is_instance_valid(p):
			p.set_look(looks.get(id, -1))


## This machine's player's look: the host's deal online, a random one offline
## (-1 while a joining player waits for the deal).
func _my_look_index() -> int:
	return looks.get(multiplayer.get_unique_id(), -1) if is_online() else _offline_look


## Your own body, shadow only (the camera sits in its head), so you see your
## shadow in other players' flashlights and the moonlight.
func _make_self_body() -> void:
	_self_body = null
	if local_player() == null:
		return
	_offline_look = randi() % PlayerPuppet.LOOKS.size()
	_self_body = PlayerPuppet.new()
	_self_body.name = "OwnShadow"
	_self_body.shadow_only = true
	_self_body.look = _my_look_index()
	_scene.add_child(_self_body)
	_scene.add_child(NearLampShadows.new())   # the lamps that throw that shadow


func _update_self_body() -> void:
	var p := local_player()
	if not is_instance_valid(_self_body) or p == null:
		return
	var i := _my_look_index()
	if i >= 0:
		_self_body.set_look(i)
		ViewHand.sleeve = PlayerPuppet.SLEEVES[i]
		FPHands.set_look(i)
	var head := p.get_node_or_null("Head") as Node3D
	var alive: bool = p.is_alive() if p.has_method("is_alive") else true
	_self_body.set_pose(p.global_position, p.rotation.y, head.rotation.x if head else 0.0, null, alive, _is_low(p))


## The look this machine's player has been dealt ("" before it's known).
func my_look() -> String:
	var i: int = looks.get(multiplayer.get_unique_id(), -1) if is_online() else -1
	return PlayerPuppet.LOOKS[i] if i >= 0 else ""


func _on_connected() -> void:
	status = "Joined (you are player %d)" % multiplayer.get_unique_id()
	if local_player() != null:   # still on the menu: asked for once the map loads
		_request_world.rpc_id(1)


func _on_server_gone() -> void:
	status = "The host left"
	multiplayer.multiplayer_peer = null
	mode = Mode.OFFLINE
	looks.clear()


func _puppet_for(id: int) -> PlayerPuppet:
	var p: PlayerPuppet = _player_puppets.get(id)
	if is_instance_valid(p):
		return p
	if local_player() == null:   # not in the game (yet)
		return null
	p = PlayerPuppet.new()
	p.peer_id = id
	p.look = looks.get(id, -1)
	p.name = "Peer%d" % id
	_scene.add_child(p)
	_player_puppets[id] = p
	return p


@rpc("any_peer", "unreliable_ordered")
func _pose(pos: Vector3, yaw: float, pitch: float, weapon: int, alive: bool, low: bool) -> void:
	var p := _puppet_for(multiplayer.get_remote_sender_id())
	if p:
		p.set_pose(pos, yaw, pitch, _weapon(weapon), alive, low)


@rpc("any_peer", "reliable")
func _shot(weapon_index: int, origin: Vector3, forward: Vector3, spread_scale: float) -> void:
	var p := _puppet_for(multiplayer.get_remote_sender_id())
	var weapon := _weapon(weapon_index)
	if not is_host() or p == null or weapon == null:
		return
	if weapon.wave_range > 0.0:
		Combat.energy_wave(p, origin, forward, weapon)   # the wave is the shot
	else:
		Combat.fire_ray(p, origin, forward, weapon, [], spread_scale)
	p.flash()


@rpc("any_peer", "reliable")
func _projectile(weapon_index: int, from: Vector3, velocity: Vector3) -> void:
	var p := _puppet_for(multiplayer.get_remote_sender_id())
	var weapon := _weapon(weapon_index)
	if not is_host() or p == null or weapon == null:
		return
	Meatball.launch(_scene, from, velocity, weapon, p, [])
	p.flash()


@rpc("any_peer", "reliable")
func _melee(origin: Vector3, forward: Vector3) -> void:
	var p := _puppet_for(multiplayer.get_remote_sender_id())
	var lp := local_player()
	if not is_host() or p == null or lp == null:
		return
	Combat.melee(p, origin, forward, lp.get("melee_weapon"), [])


@rpc("authority", "unreliable")
func _warn(key: int, from: Vector3) -> void:
	var p := local_player()
	if p and p.has_method("warn_swipe"):
		p.warn_swipe(null, from, key)


@rpc("authority", "reliable")
func _hurt(damage: float, impulse: float, direction: Vector3, kind: int) -> void:
	var p := local_player()
	if p and p.has_method("take_hit"):
		p.take_hit(Hit.new(null, kind as Hit.Kind, damage, impulse, p.global_position + Vector3.UP, direction))


@rpc("authority", "reliable")
func _award(amount: int, reason: String) -> void:
	var points := Points.find(get_tree())
	if points:
		points.add(amount, StringName(reason))


# --- Rounds (host -> everyone) -----------------------------------------------------

@rpc("authority", "reliable")
func _round_started(number: int, count: int) -> void:
	RoundManager.round_number = number
	Events.round_started.emit(number, count)


@rpc("authority", "reliable")
func _round_ended(number: int, next_in: float) -> void:
	Events.round_ended.emit(number, next_in)


@rpc("authority", "reliable")
func _round_progress(remaining: int, alive: int) -> void:
	RoundManager.remaining = remaining
	Events.round_progress.emit(remaining, alive)


# --- Zombies (host -> joining players) ------------------------------------------------

## A joining player's map has loaded: send it the round and every zombie.
@rpc("any_peer", "reliable")
func _request_world() -> void:
	if not is_host():
		return
	var to := multiplayer.get_remote_sender_id()
	_peer_perks.erase(to)   # a fresh map: a fresh player
	_clear_zombies.rpc_id(to)
	_sent.clear()   # send every zombie on the next tick, still ones too
	for z: Node in _zombie_ids:
		if is_instance_valid(z):
			_zombie_spawn.rpc_id(to, _zombie_ids[z], _look_path(z))
	var box := _mystery_box()
	if box and box.spot_index() >= 0:
		_box_spot.rpc_id(to, box.spot_index())
	var vault := _vault_door()
	if vault and vault.state() != 0:
		_vault_state.rpc_id(to, vault.state(), true)
	if RoundManager.round_number > 0:
		_round_started.rpc_id(to, RoundManager.round_number, RoundManager.remaining)
		_round_progress.rpc_id(to, RoundManager.remaining, RoundManager.alive_count())
	var jackpots := get_tree().get_first_node_in_group("jackpots") as Jackpots
	if jackpots:   # after the round: a new one resets the count
		_jackpot_machines.rpc_id(to, jackpots.selling(), jackpots.used())


func _track_zombies() -> void:
	for z: Node in get_tree().get_nodes_in_group("zombies"):
		if _zombie_ids.has(z) or not (z is Zombie) or (z as Zombie).body == null:
			continue
		var id := _next_zombie_id
		_next_zombie_id += 1
		_zombie_ids[z] = id
		z.tree_exiting.connect(_on_zombie_exiting.bind(z), CONNECT_ONE_SHOT)
		_zombie_spawn.rpc(id, _look_path(z))


func _look_path(z: Node) -> String:
	var look: Resource = z.get("look")
	return look.resource_path if look else ""


func _on_zombie_exiting(z: Node) -> void:
	if not _zombie_ids.has(z):
		return
	var id: int = _zombie_ids[z]
	_zombie_ids.erase(z)
	_sent.erase(z)
	if is_host() and multiplayer.multiplayer_peer:
		_zombie_gone.rpc(id)


func _on_limb_lost(zombie: Node, region: Hit.Region) -> void:
	if is_host() and _zombie_ids.has(zombie):
		_zombie_sever.rpc(_zombie_ids[zombie], int(region))


## Sends the zombies that are due. A zombie near another player goes 20 times
## a second, farther ones less often, and one lying still about once a second.
## Each is packed into 16 + 12 per part bytes (see _pack_zombie).
func _send_snapshots() -> void:
	if _player_puppets.is_empty():
		return   # nobody else is in the game to see them
	_seq += 1
	var packet := PackedByteArray()
	for z: Node in _zombie_ids:
		if not is_instance_valid(z):
			continue
		var bodies: Dictionary = (z as Zombie).body.bodies
		var pos := PackedVector3Array()
		pos.resize(PARTS.size())
		for i in PARTS.size():
			var b: Node3D = bodies.get(PARTS[i]) as Node3D if is_instance_valid(bodies.get(PARTS[i])) else null
			pos[i] = b.global_position if b != null and b.is_inside_tree() else Vector3.INF
		var last: Dictionary = _sent.get(z, {})
		var since := _clock - float(last.get("t", -INF))
		if since < _period_for(pos[0]) - 0.001:
			continue
		if since < STILL_PERIOD and not _moved(last.get("pos", PackedVector3Array()), pos):
			continue
		_sent[z] = {"t": _clock, "pos": pos}
		var bytes := _pack_zombie(_zombie_ids[z], bodies)
		if packet.size() + bytes.size() > PACKET_BYTES:
			_flush(packet)
			packet = PackedByteArray()
		packet.append_array(bytes)
	if not packet.is_empty():
		_flush(packet)


## Seconds between snapshots of a zombie whose pelvis is at `at`.
func _period_for(at: Vector3) -> float:
	var nearest := INF
	for p: Node3D in _player_puppets.values():
		if is_instance_valid(p):
			nearest = minf(nearest, p.global_position.distance_to(at))
	for tier: Array in NEAR_TIERS:
		if nearest <= float(tier[0]):
			return float(tier[1])
	return FAR_PERIOD


func _moved(before: PackedVector3Array, now: PackedVector3Array) -> bool:
	if before.size() != now.size():
		return true
	for i in now.size():
		if is_inf(now[i].x) != is_inf(before[i].x):
			return true
		if not is_inf(now[i].x) and now[i].distance_squared_to(before[i]) > STILL_MOVE * STILL_MOVE:
			return true
	return false


## One zombie: id (u16), which parts exist (u16, a bit each), the pelvis
## position (3 × f32), then per part its offset from the pelvis (3 × s16, 1/4 mm)
## and rotation (3 × s16: the quaternion with w made positive and left out).
func _pack_zombie(id: int, bodies: Dictionary) -> PackedByteArray:
	var parts: Array[Node3D] = []
	var mask := 0
	for i in PARTS.size():
		var b: Node3D = bodies.get(PARTS[i]) as Node3D if is_instance_valid(bodies.get(PARTS[i])) else null
		if b != null and b.is_inside_tree():
			mask |= 1 << i
			parts.append(b)
	var out := PackedByteArray()
	out.resize(16 + parts.size() * 12)
	out.encode_u16(0, id & 0xFFFF)
	out.encode_u16(2, mask)
	var base: Vector3 = parts[0].global_position if not parts.is_empty() else Vector3.ZERO
	out.encode_float(4, base.x)
	out.encode_float(8, base.y)
	out.encode_float(12, base.z)
	var at := 16
	for b in parts:
		var t := b.global_transform
		var d := (t.origin - base) * POS_SCALE
		var q := t.basis.get_rotation_quaternion()
		if q.w < 0.0:
			q = -q
		for v: float in [d.x, d.y, d.z]:
			out.encode_s16(at, clampi(roundi(v), -32767, 32767))
			at += 2
		for v: float in [q.x, q.y, q.z]:
			out.encode_s16(at, clampi(roundi(v * ROT_SCALE), -32767, 32767))
			at += 2
	return out


func _flush(packet: PackedByteArray) -> void:
	_bytes += packet.size() + 12   # payload plus a rough RPC header
	_snapshot.rpc(_seq, packet)


@rpc("authority", "reliable")
func _zombie_spawn(id: int, look_path: String) -> void:
	if local_player() == null or _zombie_puppets.has(id):
		return
	var look: ZombieLook = load(look_path) if look_path != "" else null
	var p := ZombiePuppet.new()
	p.look = look
	p.name = "ZombiePuppet%d" % id
	_scene.add_child(p)
	_zombie_puppets[id] = p


@rpc("authority", "reliable")
func _zombie_gone(id: int) -> void:
	var p: Node = _zombie_puppets.get(id)
	if is_instance_valid(p):
		p.queue_free()
	_zombie_puppets.erase(id)


@rpc("authority", "reliable")
func _zombie_sever(id: int, region: int) -> void:
	var p: ZombiePuppet = _zombie_puppets.get(id)
	if is_instance_valid(p):
		p.sever(ZombieBody.ARM_CHAIN.get(region, []))


@rpc("authority", "reliable")
func _clear_zombies() -> void:
	for p: Node in _zombie_puppets.values():
		if is_instance_valid(p):
			p.queue_free()
	_zombie_puppets.clear()


@rpc("authority", "unreliable")
func _snapshot(seq: int, data: PackedByteArray) -> void:
	var at := 0
	while at + 16 <= data.size():
		var z := _unpack_zombie(data, at)
		if z.is_empty():
			return
		at = z.next
		var p: ZombiePuppet = _zombie_puppets.get(z.id)
		if is_instance_valid(p):
			p.push(seq, z.xf)


## Reads one zombie packed by _pack_zombie at `at`: {id, xf: part -> Transform3D,
## next: where the next one starts}, or {} if the packet is cut short.
func _unpack_zombie(data: PackedByteArray, at: int) -> Dictionary:
	var id := data.decode_u16(at)
	var mask := data.decode_u16(at + 2)
	var base := Vector3(data.decode_float(at + 4), data.decode_float(at + 8), data.decode_float(at + 12))
	at += 16
	var xf := {}
	for i in PARTS.size():
		if mask & (1 << i) == 0:
			continue
		if at + 12 > data.size():
			return {}
		var d := Vector3(data.decode_s16(at), data.decode_s16(at + 2), data.decode_s16(at + 4)) / POS_SCALE
		var x := data.decode_s16(at + 6) / ROT_SCALE
		var y := data.decode_s16(at + 8) / ROT_SCALE
		var z := data.decode_s16(at + 10) / ROT_SCALE
		var w := sqrt(maxf(0.0, 1.0 - x * x - y * y - z * z))
		xf[PARTS[i]] = Transform3D(Basis(Quaternion(x, y, z, w).normalized()), base + d)
		at += 12
	return {"id": id, "xf": xf, "next": at}


# --- Status line ---------------------------------------------------------------------

func _build_label() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_label.offset_left = -520.0
	_label.offset_right = -16.0
	_label.offset_top = 36.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var s := LabelSettings.new()
	s.font_size = 15
	s.outline_size = 4
	s.outline_color = Color(0, 0, 0, 0.8)
	_label.label_settings = s
	layer.add_child(_label)


func _update_label(delta: float) -> void:
	_rate_t += delta
	if _rate_t >= 1.0:
		bytes_per_second = _bytes / _rate_t
		_bytes = 0
		_rate_t = 0.0
	_label.visible = is_online() or status != ""
	if not _label.visible:
		return
	var line := status
	if my_look() != "":
		line += "  ·  you're the %s" % my_look().capitalize()
	if is_host():
		line += "  ·  %d zombies synced  ·  %.0f KB/s" % [_zombie_ids.size(), bytes_per_second / 1024.0]
	elif is_client():
		line += "  ·  %d zombies" % _zombie_puppets.size()
	_label.text = line


# --- Mystery box (the host decides where it is and when it moves) -----------------

func _mystery_box() -> Node:
	return get_tree().get_first_node_in_group("mystery_box")


## Host: everyone puts the box on spot `index`.
func send_box_spot(index: int) -> void:
	if is_host():
		_box_spot.rpc(index)


@rpc("authority", "reliable")
func _box_spot(index: int) -> void:
	var box := _mystery_box()
	if box:
		box.set_spot(index)


## Guest: a spin started here; ask the host to roll it.
func request_box_roll() -> void:
	_box_roll.rpc_id(1)


@rpc("any_peer", "reliable")
func _box_roll() -> void:
	if not is_host():
		return
	var box := _mystery_box()
	if box == null:
		return
	var r: Array = box.roll()
	_box_roll_result.rpc_id(multiplayer.get_remote_sender_id(), r[0], r[1])


@rpc("authority", "reliable")
func _box_roll_result(ball: bool, to: int) -> void:
	var box := _mystery_box()
	if box:
		box.take_roll(ball, to)


# --- Slot machine jackpots (the host decides; see scripts/props/jackpots.gd) -------

## Host: everyone's machine `index` rings.
func send_jackpot(index: int, seconds: float) -> void:
	if is_host():
		_jackpot.rpc(index, seconds)


@rpc("authority", "reliable")
func _jackpot(index: int, seconds: float) -> void:
	var j := get_tree().get_first_node_in_group("jackpots") as Jackpots
	if j:
		j.play(index, seconds)


## Host: the machines that sell jackpots this game.
func send_jackpot_machines(indices: PackedInt32Array) -> void:
	if is_host():
		_jackpot_machines.rpc(indices, 0)


@rpc("authority", "reliable")
func _jackpot_machines(indices: PackedInt32Array, used: int) -> void:
	var j := get_tree().get_first_node_in_group("jackpots") as Jackpots
	if j:
		j.set_selling(indices, used)


## Guest: this player paid to rig machine `index`.
func request_jackpot(index: int) -> void:
	_rig_jackpot.rpc_id(1, index)


@rpc("any_peer", "reliable")
func _rig_jackpot(index: int) -> void:
	if not is_host():
		return
	var j := get_tree().get_first_node_in_group("jackpots") as Jackpots
	if j == null or not j.start(index):
		award(multiplayer.get_remote_sender_id(), Config.slot_bait_cost, &"slot_bait_refund")


# --- Perks (each player's own; the host needs to know for the damage) ---------------

## Guest: tell the host this player got or lost a perk.
func _send_perk(id: StringName, owned: bool) -> void:
	if is_client() and multiplayer.multiplayer_peer.get_connection_status() \
			== MultiplayerPeer.CONNECTION_CONNECTED:
		_perk.rpc_id(1, String(id), owned)


@rpc("any_peer", "reliable")
func _perk(id: String, owned: bool) -> void:
	if not is_host():
		return
	var theirs: Dictionary = _peer_perks.get_or_add(multiplayer.get_remote_sender_id(), {})
	if owned:
		theirs[StringName(id)] = true
	else:
		theirs.erase(StringName(id))


## This player bought from a perk machine: its reels spin on everyone's screen.
func send_perk_spin(perk: StringName) -> void:
	if is_host():
		_perk_spin.rpc(String(perk))
	elif is_client() and multiplayer.multiplayer_peer.get_connection_status() \
			== MultiplayerPeer.CONNECTION_CONNECTED:
		_perk_spun.rpc_id(1, String(perk))


@rpc("any_peer", "reliable")
func _perk_spun(perk: String) -> void:
	if not is_host():
		return
	var from := multiplayer.get_remote_sender_id()
	_perk_spin(perk)
	for id in multiplayer.get_peers():
		if id != from:
			_perk_spin.rpc_id(id, perk)


@rpc("authority", "reliable")
func _perk_spin(perk: String) -> void:
	for m: PerkMachine in get_tree().get_nodes_in_group("perk_machine"):
		if m.perk == StringName(perk):
			m.spin()


## Host: what a guest's hits are multiplied by (Loaded Dice).
func peer_damage_scale(peer: int) -> float:
	return Config.perk_damage_scale if _peer_perks.get(peer, {}).has(&"loaded_dice") else 1.0


# --- Pack-a-Punch (each player upgrades their own gun; everyone sees it go in) ----------

func send_pack(weapon: WeaponDef) -> void:
	var gun := _weapon_index(local_player(), weapon) if local_player() else -1
	if is_host():
		_pack_show.rpc(gun)
	elif is_client() and multiplayer.multiplayer_peer.get_connection_status() \
			== MultiplayerPeer.CONNECTION_CONNECTED:
		_pack_shown.rpc_id(1, gun)


@rpc("any_peer", "reliable")
func _pack_shown(gun: int) -> void:
	if not is_host():
		return
	var from := multiplayer.get_remote_sender_id()
	_pack_show(gun)
	for id in multiplayer.get_peers():
		if id != from:
			_pack_show.rpc_id(id, gun)


@rpc("authority", "reliable")
func _pack_show(gun: int) -> void:
	var machine := get_tree().get_first_node_in_group("pack_a_punch") as PackAPunch
	if machine and _weapon(gun):
		machine.show_other(_weapon(gun))


# --- The vault's buttons (shared: anyone's hit counts for everyone; the host keeps count) --

func press_vault_button(index: int) -> void:
	if not is_client():
		_count_vault_button(index)
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_vault_press.rpc_id(1, index)


func _vault_door() -> VaultDoor:
	return get_tree().get_first_node_in_group("vault_door") as VaultDoor


func _count_vault_button(index: int) -> void:
	var door := _vault_door()
	if door == null or index < 0 or index > 30:
		return
	door.set_state(door.state() | (1 << index))
	if is_host():
		_vault_state.rpc(door.state(), false)


@rpc("any_peer", "reliable")
func _vault_press(index: int) -> void:
	if is_host():
		_count_vault_button(index)


@rpc("authority", "reliable")
func _vault_state(bits: int, quiet: bool) -> void:
	var door := _vault_door()
	if door:
		door.set_state(bits, quiet)
