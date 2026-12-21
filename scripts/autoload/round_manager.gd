extends Node
## Runs the rounds (autoload: RoundManager). The map calls begin() when it
## loads; from then on rounds run by themselves:
##   STARTING (short delay) -> ACTIVE (spawn the round's zombies, at most
##   max_alive at once) -> all dead -> BREAK -> next round ACTIVE -> ...
## Difficulty comes from the pure curves in Config.rounds (RoundCurves).
## Zombies must die to count; one that leaves the scene alive (fell out of the
## world) goes back in the spawn queue.

enum Phase { IDLE, STARTING, ACTIVE, BREAK, GAME_OVER }

const ZOMBIE_SCENE_PATH := "res://scenes/zombie.tscn"
const SPAWNS_NODE := "ZombieSpawns"

var phase := Phase.IDLE
var round_number := 0
## Zombies left to kill this round: alive ones plus ones not spawned yet.
var remaining := 0
## Zombies of this round that haven't spawned yet.
var to_spawn := 0
## Seconds left in STARTING or BREAK.
var phase_time_left := 0.0

var _map: Node3D
var _zombie_scene: PackedScene
var _alive := {}            # Zombie -> true, zombies of this round still alive
var _spawn_timer := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	Events.zombie_killed.connect(_on_zombie_killed)
	Events.player_died.connect(_on_player_died)


## Called by the map when it loads (also after F4 or a death restart).
func begin(map: Node3D) -> void:
	_map = map
	_alive.clear()
	round_number = 0
	remaining = 0
	to_spawn = 0
	_spawn_timer = 0.0
	_rng.randomize()
	if _zombie_scene == null:
		_zombie_scene = load(ZOMBIE_SCENE_PATH)
	if not Config.rounds_autostart:
		phase = Phase.IDLE
		return
	phase = Phase.STARTING
	phase_time_left = Config.rounds.first_round_delay


func alive_count() -> int:
	return _alive.size()


func player_count() -> int:
	return maxi(get_tree().get_nodes_in_group("player").size(), 1)


func _physics_process(delta: float) -> void:
	if _map == null or not is_instance_valid(_map):
		phase = Phase.IDLE
		_map = null
		return
	match phase:
		Phase.STARTING, Phase.BREAK:
			phase_time_left -= delta
			if phase_time_left <= 0.0:
				_start_round(round_number + 1)
		Phase.ACTIVE:
			_update_spawning(delta)


func _start_round(number: int) -> void:
	round_number = number
	var count := Config.rounds.zombie_count(round_number, player_count())
	remaining = count
	to_spawn = count
	_spawn_timer = 0.0  # first zombie straight away
	phase = Phase.ACTIVE
	Events.round_started.emit(round_number, count)
	Events.round_progress.emit(remaining, _alive.size())


func _end_round(break_override: float = -1.0) -> void:
	var pause := Config.rounds.break_time(round_number, _rng.randf()) if break_override < 0.0 \
			else break_override
	phase = Phase.BREAK
	phase_time_left = pause
	remaining = 0
	to_spawn = 0
	Events.round_ended.emit(round_number, pause)


func _update_spawning(delta: float) -> void:
	if to_spawn <= 0:
		return
	_spawn_timer -= delta
	if _spawn_timer > 0.0:
		return
	var cap := Config.rounds.max_alive(player_count(), Config.max_active_zombies)
	if _alive.size() >= cap:
		return  # try again next frame, once something dies
	if spawn_zombie() != null:
		to_spawn -= 1
		_spawn_timer = Config.rounds.spawn_delay(round_number)
		Events.round_progress.emit(remaining, _alive.size())


## Spawns one zombie with this round's health and speed, tracked by the round.
## Returns null if the map has no spawn points.
func spawn_zombie(climb := true) -> Zombie:
	var marker := _pick_spawn_point()
	if marker == null:
		return null
	var curves := Config.rounds
	var r := maxi(round_number, 1)
	var zombie: Zombie = _zombie_scene.instantiate()
	var tier := curves.pick_speed(r, _rng.randf())
	var jitter := 1.0 + _rng.randf_range(-curves.speed_jitter, curves.speed_jitter)
	zombie.setup_for_round(curves.health_multiplier(r), curves.speed_multiplier(tier) * jitter, tier)
	zombie.position = marker.global_position
	zombie.rotation.y = _rng.randf() * TAU
	var window := climb and marker.has_meta("window_inside")
	if window:
		var d: Vector3 = (marker.get_meta("window_inside") as Vector3) - marker.global_position
		zombie.rotation.y = atan2(-d.x, -d.z)   # face in through the window
	_map.add_child(zombie)
	if window:
		# A window spawn: it stands on the ledge outside and climbs in.
		zombie.climb_in(marker.get_meta("window_inside"), float(marker.get_meta("window_sill", 0.7)))
	_alive[zombie] = true
	zombie.tree_exiting.connect(_on_zombie_exiting.bind(zombie), CONNECT_ONE_SHOT)
	return zombie


## Dev (F1): one more zombie on top of the round. It counts toward the round,
## so the round won't end until it's dead too. Ignores the alive cap.
func spawn_extra() -> Zombie:
	if _map == null:
		return null
	var zombie := spawn_zombie(false)   # dev and test extras: placed by the caller, no climb
	if zombie and phase == Phase.ACTIVE:
		remaining += 1
		Events.round_progress.emit(remaining, _alive.size())
	elif zombie:
		_alive.erase(zombie)  # between rounds: a free-roaming extra
	return zombie


## Dev (F5/F6): clear the current round and start round current + rounds_ahead
## after a short pause.
func skip_rounds(rounds_ahead: int = 1) -> void:
	if _map == null or phase == Phase.GAME_OVER:
		return
	for zombie: Node in _alive.keys():
		if is_instance_valid(zombie):
			zombie.queue_free()
	_alive.clear()
	round_number = maxi(round_number + rounds_ahead - 1, 0)
	_end_round(1.0)


func _pick_spawn_point() -> Node3D:
	var spawns := _map.get_node_or_null(SPAWNS_NODE)
	if spawns == null or spawns.get_child_count() == 0:
		push_warning("RoundManager: the map has no %s children to spawn zombies at." % SPAWNS_NODE)
		return null
	var players := get_tree().get_nodes_in_group("player")
	var near: Array[Node3D] = []
	var far: Array[Node3D] = []
	for marker: Node3D in spawns.get_children():
		var ok := true
		for player: Node3D in players:
			if marker.global_position.distance_to(player.global_position) \
					< Config.min_spawn_distance_from_player:
				ok = false
				break
		if ok:
			far.append(marker)
		else:
			near.append(marker)
	var pool := far if not far.is_empty() else near
	return pool[_rng.randi_range(0, pool.size() - 1)]


func _on_zombie_killed(zombie: Node, _hit: Hit) -> void:
	if not _alive.has(zombie):
		return
	_alive.erase(zombie)
	if phase != Phase.ACTIVE:
		return
	remaining = maxi(remaining - 1, 0)
	Events.round_progress.emit(remaining, _alive.size())
	if remaining <= 0:
		_end_round()


func _on_zombie_exiting(zombie: Node) -> void:
	if not _alive.has(zombie):
		return  # dead already, or from an old map
	# Left the scene alive (fell out of the world, despawned): spawn it again.
	_alive.erase(zombie)
	if phase == Phase.ACTIVE:
		to_spawn += 1


func _on_player_died() -> void:
	if Net.is_online():
		return   # co-op: a downed player comes back (Player._respawn_later); the rounds go on
	# The player script restarts the scene, which calls begin() again.
	if phase != Phase.IDLE:
		phase = Phase.GAME_OVER
