extends SceneTree
## Crawlers (both legs broken) dragging themselves at the player past the lobby's
## front desk, fountain and walls: checks no body part gets pulled away from
## the joint that holds it to the rest of the body (that stretches the model
## into a long spike). Runs windowed or headless:
##   godot --fixed-fps 60 --path . --script res://scripts/dev/crawl_snag_check.gd -- [screenshot_dir]
## Exits with code 1 if a joint stretches past MAX_STRETCH.

const MAP := "res://scenes/casino.tscn"
const ZOMBIE := "res://scenes/zombie.tscn"
const SHAMBLER := "res://resources/zombies/shambler.tres"
const LEG_L := 4
const LEG_R := 5
const MAX_STRETCH := 0.12      ## m a joint may open before the model visibly tears
const CRAWL_TIME := 12.0       ## s each crawler gets
# Start spots (x, z) in the casino lobby (on the map builder's plan; the lobby has
# since moved by SHIFT there): right behind the front desk, at its
# ends, along the west wall, in the south-west corner, beside the fountain and
# out in the open. The player stands north of the desk at PLAYER_AT.
const PLAYER_AT := Vector3(0.0, 0.0, 3.25)
const STARTS := [Vector2(0.0, 7.25), Vector2(-2.0, 6.75), Vector2(3.0, 6.95), Vector2(-11.2, 5.25),
		Vector2(-10.0, 18.4), Vector2(-3.5, 14.0), Vector2(9.0, 15.0)]

var _failures := PackedStringArray()
var _shots_dir := ""
var _player: Node3D
var _dev: Node
var _combat: Node
var _hit_script: GDScript
var _logged := 0
var _cam: Camera3D
var _moved := Vector2.ZERO


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shots_dir = args[0]
	_run()


func _run() -> void:
	await process_frame
	var config := root.get_node("/root/Config")
	_dev = root.get_node("/root/DevTools")
	_combat = root.get_node("/root/Combat")
	_hit_script = load("res://scripts/combat/hit.gd")
	config.rounds_autostart = false
	_dev.ai_frozen = true
	change_scene_to_file(MAP)
	await _frames(30)
	_player = get_first_node_in_group("player")
	_player.set_physics_process(false)
	var by: Vector2 = load("res://scripts/dev/build_casino_map.gd").SHIFT["Lobby"]
	_moved = Vector2(by.x, -by.y)
	_player.global_position = PLAYER_AT + Vector3(_moved.x, 0.0, _moved.y)
	if _shots_dir != "":
		_cam = Camera3D.new()
		current_scene.add_child(_cam)
		_cam.current = true
	var looks: Array = load(SHAMBLER).looks
	var only := int(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else -1
	for i in STARTS.size():
		if only >= 0 and i != only:
			continue
		await _crawl_from(STARTS[i] + _moved, looks[i % looks.size()], i)
	_finish()


func _crawl_from(at: Vector2, look: Resource, i: int) -> void:
	_dev.ai_frozen = true
	var z: Node3D = load(ZOMBIE).instantiate()
	z.look = look
	z.position = Vector3(at.x, 0.0, at.y)
	var to_p := _player.global_position - z.position
	z.rotation.y = atan2(-to_p.x, -to_p.z)
	current_scene.add_child(z)
	# Each joint's anchor in both bodies' own space, read the moment the body is
	# built (its joints are placed with every part at rest).
	var anchors := []
	for nm: String in z.body.joints:
		var j: Generic6DOFJoint3D = z.body.joints[nm]
		var a: Node3D = j.get_node(j.node_a)
		var b: Node3D = j.get_node(j.node_b)
		anchors.append([nm, a, b, a.to_local(j.global_position), b.to_local(j.global_position)])
	await _seconds(1.0)
	for region in [LEG_L, LEG_R]:
		var part: Node3D = z.body.part_for(region, z.global_position + Vector3.UP)
		_combat.apply_hit(z, _hit_script.new(null, 0, 1000.0, 1.0, part.global_position, -to_p.normalized(), region))
	await _seconds(1.5)
	_dev.ai_frozen = false
	var worst := 0.0
	var worst_at := ""
	var shot_taken := false
	var start_d := _flat(z)
	for f in int(CRAWL_TIME * 60):
		await physics_frame
		if not is_instance_valid(z) or not z.is_alive():
			break
		if _cam != null:
			var pz: Vector3 = (z.body.bodies["pelvis"] as Node3D).global_position
			_cam.global_position = pz + Vector3(1.6, 1.8, 1.6)
			_cam.look_at(pz + Vector3(0, 0.2, 0))
		if f % 120 == 60:
			await _shot("c%d_t%02d" % [i, f / 60])
		if f % 60 == 30 and OS.get_environment("CRAWL_DEBUG") != "":
			print("    t%.1f chest %s dir %s crawling %s state %d path %s" % [f / 60.0, str((z.body.bodies["torso"] as Node3D).global_position.snapped(Vector3.ONE * 0.01)), str(z.body.travel_dir.snapped(Vector3.ONE * 0.01)), str(z.body.is_crawling()), int(z.get("state")), str(z.get("_crawl_path"))])
		if _flat(z) < 1.8:   # reached the player: stop before it starts attacking
			break
		for e: Array in anchors:
			var a: Node3D = e[1]
			var b: Node3D = e[2]
			if not is_instance_valid(a) or not is_instance_valid(b):
				continue
			var gap: float = a.to_global(e[3]).distance_to(b.to_global(e[4]))
			if gap > worst:
				worst = gap
				worst_at = "%s at %.1f s, %s at (%.2f, %.2f, %.2f)" % [e[0], f / 60.0, b.name,
						b.global_position.x, b.global_position.y, b.global_position.z]
			if gap > MAX_STRETCH and _logged < 6:
				_logged += 1
				print("    tear frame %d: %s gap %.2f, a=%s at %s, b=%s at %s, state %d crawling %s" % [f, e[0], gap, a.name, str(a.global_position), b.name, str(b.global_position), int(z.get("state")), str(z.body.is_crawling())])
			if gap > MAX_STRETCH and not shot_taken:
				shot_taken = true
				await _shot("snag_%d_%s" % [i, e[0]])
	print("  info  crawler %d from (%.1f, %.1f): closed %.1f m, worst joint gap %.3f m (%s)" % [i, at.x, at.y,
			start_d - (_flat(z) if is_instance_valid(z) else start_d), worst, worst_at])
	_check(worst <= MAX_STRETCH, "crawler %d from (%.1f, %.1f) stays in one piece (worst gap %.3f m)" % [i, at.x, at.y, worst])
	if is_instance_valid(z):
		z.queue_free()
	await _frames(5)


func _flat(z: Node3D) -> float:
	var d: Vector3 = (z.body.bodies["pelvis"] as Node3D).global_position - _player.global_position
	return Vector2(d.x, d.z).length()


func _shot(shot_name: String) -> void:
	if _shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_shots_dir.path_join(shot_name + ".png"))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _seconds(s: float) -> void:
	for i in int(ceil(s * Engine.physics_ticks_per_second)):
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)


func _finish() -> void:
	if _failures.is_empty():
		print("CRAWL SNAG CHECK: all passed")
		quit(0)
	else:
		print("CRAWL SNAG CHECK: %d failed" % _failures.size())
		quit(1)
