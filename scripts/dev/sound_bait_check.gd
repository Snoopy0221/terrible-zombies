extends SceneTree
## Sound bait: rigs a slot machine in the casino with zombies around it and
## the player further off, and checks that they go to it, that a shot one turns
## on the player, and that they go back to the player when it stops. Also that
## only the marked machines sell jackpots, only so many a round, and none goes off
## by itself.
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/sound_bait_check.gd -- [screenshot_dir]
## With "quiet" after -- it plays a round nobody pays in instead, and checks that
## none goes off by itself; the two can run side by side.
## (screenshots need a window: leave out --headless). Exits with code 1 on a failure.

const MACHINE := "Slot30"
const COUNT := 10

var _failures := 0


func _initialize() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	await process_frame
	var config := root.get_node("/root/Config")
	config.rounds_autostart = false
	change_scene_to_file("res://scenes/casino.tscn")
	await _frames(120)
	var jackpots: Node = get_first_node_in_group("jackpots")
	if args.has("quiet"):
		await _quiet(jackpots, config)
		return
	_check(get_nodes_in_group("jackpots").size() == 1, "the slot machines added one jackpots node (%d)" % get_nodes_in_group("jackpots").size())
	var all: Array = jackpots.machines()
	var index := -1
	for i in all.size():
		if all[i].name == MACHINE:
			index = i
	_check_pick(jackpots, all, config)
	# A known four for the rest, MACHINE among them.
	var chosen: Array[int] = [index]
	for i in all.size():
		if all[i].slots_room and i % 40 == 0 and i != index and chosen.size() < config.slot_bait_machines:
			chosen.append(i)
	jackpots.set_selling(PackedInt32Array(chosen), 0)
	var m: Node3D = all[index]
	var lure: Vector3 = m.lure_point()
	var map: RID = m.get_world_3d().navigation_map
	var player: Node3D = get_first_node_in_group("player")
	player.set_physics_process(false)

	# Paying for it.
	var points: Node = get_first_node_in_group("points")
	points.total = config.slot_bait_cost - 1
	jackpots._use(index)
	_check(not m.is_ringing(), "can't rig it without the points")
	points.total = config.slot_bait_cost
	player.global_position = lure + m.global_transform.basis.z * 0.3
	player.rotation.y = m.rotation.y   # facing the machine (the player looks along -Z)
	_check(jackpots._machine_in_front(player) == index, "the player in front of a machine can use it")
	player.rotation.y += PI
	_check(jackpots._machine_in_front(player) != index, "but not with their back to it")

	# The player well away; zombies between and around.
	player.global_position = NavigationServer3D.map_get_closest_point(map, Vector3(-8, 0, -27))   # the main floor, as far from it as before the hallways
	var looks: Array = load("res://resources/zombies/shambler.tres").looks
	var zombies: Array[Node3D] = []
	for i in COUNT:
		var a := TAU * i / COUNT
		var z: Node3D = load("res://scenes/zombie.tscn").instantiate()
		z.look = looks[i % looks.size()]
		z.setup_for_round(1.0, 3.145)   # a round-1 walker
		# As near as it can walk to, so not on a ledge outside a window.
		var way := NavigationServer3D.map_get_path(map, NavigationServer3D.map_get_closest_point(map, lure), lure + Vector3(cos(a), 0, sin(a)) * 13.0, true)
		z.position = way[-1]
		current_scene.add_child(z)
		zombies.append(z)
	print("machine %s, player %.0f m from it" % [lure.snapped(Vector3.ONE * 0.1), player.global_position.distance_to(lure)])
	await _frames(60)
	jackpots._use(index)
	_check(m.is_ringing() and points.total == 0, "rigging it costs the points and rings it")
	var health: float = player.get_node("Health").current if player.has_node("Health") and "current" in player.get_node("Health") else 0.0
	var reached := {}
	var cam: Camera3D
	if args.size() > 0:
		for n in root.find_children("*", "CanvasLayer", true, false):
			if not String(n.name).begins_with("Post"):
				n.visible = false
		cam = Camera3D.new()
		current_scene.add_child(cam)
		cam.global_position = lure + m.global_transform.basis.z * 3.0 + m.global_transform.basis.x * 1.6 + Vector3.UP * 1.9
		cam.look_at(lure + Vector3.UP * 0.9)
		cam.make_current()
	for f in int((config.slot_bait_time - 0.5) * 60):
		await physics_frame
		for z in zombies:
			if z.global_position.distance_to(lure) < 2.6:
				reached[z] = true
		if cam and f in [40, 300, 480, 700]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(args[0].path_join("bait_%d.png" % f))
		if f == int(9.0 * 60):
			var z := zombies[0]
			var hit = load("res://scripts/combat/hit.gd").new(player, 0, 5.0, 1.0, z.global_position + Vector3.UP, Vector3.FORWARD)
			root.get_node("/root/Combat").apply_hit(z, hit)
			await _frames(90)
			_check(z._get_target() == player, "a shot zombie turns on the player")
			_check(zombies[1]._get_target() == m, "the others stay on the machine")
	_check(reached.size() >= COUNT - 1, "%d of %d zombies reached the machine" % [reached.size(), COUNT])
	await _frames(180)
	_check(not m.is_ringing() and not m.is_ready_to_ring(), "it stopped, and rests before ringing again")
	_check(zombies.all(func(z: Node3D) -> bool: return z._get_target() == player), "everyone is after the player again")
	var before := {}
	for z in zombies:
		before[z] = z.global_position
	await _frames(300)
	var moved := zombies.filter(func(z: Node3D) -> bool: return z.global_position.distance_to(before[z]) > 1.5).size()
	_check(moved >= COUNT - 1, "%d of %d left the machine" % [moved, COUNT])

	# Which machines, and how many a round.
	var selling := all.filter(func(s: Node) -> bool: return s.sells_jackpots)
	var plain: int = all.find(all.filter(func(s: Node) -> bool: return not s.sells_jackpots and s.is_upright())[0])
	points.total = 10000
	jackpots._use(plain)
	_check(jackpots.ringing() == null and points.total == 10000 and not jackpots.start(plain), "the others can't be rigged, and cost nothing")
	var others := selling.filter(func(s: Node) -> bool: return s != m)
	var rung := 1   # the one above
	for s: Node in others:
		var was: int = points.total
		jackpots._use(all.find(s))
		if not s.is_ringing():
			_check(points.total == was, "a refused jackpot costs nothing")
			break
		rung += 1
		_check(not jackpots.start(all.find(others[-1])), "only one rings at a time")
		s.stop()
	_check(rung == config.slot_bait_per_round and jackpots.left() == 0, "%d jackpots in a round, then no more" % rung)
	for i in 3:
		await process_frame
	_check(not others[-1]._sign_lit, "the signs go dark when they're used up")
	root.get_node("/root/Events").round_started.emit(2, 6)
	for i in 3:
		await process_frame
	_check(jackpots.left() == config.slot_bait_per_round and others[-1]._sign_lit, "a new round brings them back")

	print("all passed" if _failures == 0 else "%d failed" % _failures)
	quit(1 if _failures else 0)


## A few of the slots room's machines, others each time.
func _check_pick(jackpots: Node, all: Array, config: Node) -> void:
	var seen := {}
	var good := true
	for i in 12:
		if i > 0:
			jackpots._pick()
		var picked: PackedInt32Array = jackpots.selling()
		seen[picked] = true
		good = good and picked.size() == config.slot_bait_machines
		for k in picked:
			good = good and all[k].slots_room and all[k].is_upright() and String(all[k].name).trim_prefix("Slot").is_valid_int()
	_check(good, "%d of the %d machines sell jackpots, all in the slots room" % [config.slot_bait_machines, all.size()])
	_check(seen.size() > 8, "a different few each game (%d of 12 picks differ)" % seen.size())


## 140 s of a real round (they used to go off every 70 to 130), the zombies held still.
func _quiet(jackpots: Node, config: Node) -> void:
	root.get_node("/root/DevTools").ai_frozen = true
	config.rounds_autostart = true
	var rounds := root.get_node("/root/RoundManager")
	rounds.begin(current_scene)
	var rang := false
	var busy := 0
	for i in 140 * 60:
		await physics_frame
		rang = rang or jackpots.ringing() != null
		busy += int(rounds.alive_count() > 0)
	_check(busy > 130 * 60, "a round was on, with zombies, for %d s" % (busy / 60))
	_check(not rang, "no machine went off by itself")
	print("all passed" if _failures == 0 else "%d failed" % _failures)
	quit(1 if _failures else 0)
