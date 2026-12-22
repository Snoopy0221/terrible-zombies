extends SceneTree
## Checks the stairs up to the high rollers' lounge: the player walks and sprints up
## and down them without snagging, can't fall off the sides, and a zombie climbs them.
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/lounge_stairs_check.gd
## Exits with code 1 if a check fails.

var _failures := 0
var _player: CharacterBody3D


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
	await process_frame
	root.get_node("/root/Config").rounds_autostart = false
	var dev := root.get_node("/root/DevTools")
	dev.ai_frozen = true
	change_scene_to_file("res://scenes/casino.tscn")
	await _frames(60)
	_player = get_first_node_in_group("player")
	var map := _player.get_world_3d().navigation_map
	for ends: Array in [[Vector3(0, 0, -32.0), Vector3(0, 3, -50.0), "up"], [Vector3(0, 3, -50.0), Vector3(0, 0, -32.0), "down"]]:
		var path := NavigationServer3D.map_get_path(map, ends[0], ends[1], true)
		var length := 0.0
		for i in range(1, path.size()):
			length += path[i].distance_to(path[i - 1])
		_check(path.size() > 1 and path[path.size() - 1].distance_to(ends[1]) < 0.6 and length < 20.0, "zombies path straight %s them (%.1f m)" % [ends[2], length])
	for x: float in [0.0, -4.0, 4.0]:
		await _walk(Vector3(x, 0.05, -33.5), 0.0, false, "up", x)
		await _walk(Vector3(x, 3.05, -48.0), PI, false, "down", x)
	await _walk(Vector3(0, 0.05, -33.5), 0.0, true, "up", 0.0)
	await _walk(Vector3(0, 3.05, -48.0), PI, true, "down", 0.0)
	# Into the side from halfway up.
	for s: float in [-1.0, 1.0]:
		_player.global_position = Vector3(s * 3.5, 1.6, -41.0)
		_player.velocity = Vector3.ZERO
		_player.rotation.y = -s * PI * 0.5
		Input.action_press("move_forward")
		await _frames(120)
		Input.action_release("move_forward")
		_check(absf(_player.global_position.x) < 4.6 and _player.global_position.y > 1.0, "the %s side holds (at %s)" % ["west" if s < 0.0 else "east", _player.global_position])
	# A zombie at the foot, the player at the top.
	_player.global_position = Vector3(0, 3.05, -50.0)
	_player.velocity = Vector3.ZERO
	await _frames(20)
	var z: Node3D = load("res://scenes/zombie.tscn").instantiate()
	z.setup_for_round(100.0, 1.0)
	z.position = Vector3(1.0, 0.0, -31.0)
	current_scene.add_child(z)
	dev.ai_frozen = false
	var t := 0
	while t < 2400 and z.global_position.y < 2.9:
		await physics_frame
		t += 1
	_check(z.global_position.y >= 2.9, "a zombie climbs them (%.1f s, at %s)" % [t / 60.0, z.global_position])
	print("LOUNGE STAIRS CHECK: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


## Straight up or down the whole flight; it mustn't stall, leave the ground or jolt.
func _walk(from: Vector3, yaw: float, sprint: bool, way: String, x: float) -> void:
	_player.global_position = from
	_player.velocity = Vector3.ZERO
	_player.rotation.y = yaw
	await _frames(10)
	Input.action_press("move_forward")
	if sprint:
		Input.action_press("sprint")
	await _frames(20)
	var goal := 3.0 if way == "up" else 0.0
	var air := 0
	var slowest := INF
	var t := 20
	while t < 400:
		var before := _player.global_position
		await physics_frame
		t += 1
		var on_flight := _player.global_position.z < -35.5 and _player.global_position.z > -46.5
		if on_flight:
			var d := _player.global_position - before
			slowest = minf(slowest, Vector2(d.x, d.z).length() * 60.0)
			air += 0 if _player.is_on_floor() else 1
		elif (_player.global_position.z < -47.5) if way == "up" else (_player.global_position.z > -34.5):
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_check(absf(_player.global_position.y - goal) < 0.1 and air == 0 and slowest > 2.0,
			"%s %s at x %.0f: %.1f s, never under %.1f m/s, %d frames off the ground" % ["sprinting" if sprint else "walking", way, x, t / 60.0, slowest, air])
