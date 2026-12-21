extends SceneTree
## Checks the garage decks in casino.tscn (casino_garage_levels.gd):
##   - zombies can path between every deck, both ways (the navmesh);
##   - the player can walk up ramp A, ramp B and both flights of stairs, and
##     stays on the deck at the parapets;
##   - each deck spawn's landing spot is on the navmesh.
## With a folder after --, also saves screenshots from round the decks.
##   godot --path . --script res://scripts/dev/garage_decks_check.gd [-- <shots dir>]

const MAP := "res://scenes/casino.tscn"
const F2 := 4.25
const F3 := 8.5

var _failures := PackedStringArray()
var _shots := ""
var _map: Node3D
var _player: CharacterBody3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_shots = args[0] if args.size() > 0 else ""
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures.append(what)


## Map coords (x east, y north, z up) to Godot.
func _g(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, z, -y)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	root.get_node("DevTools").ai_frozen = true
	_map = (load(MAP) as PackedScene).instantiate()
	root.add_child(_map)
	await _frames(30)
	_player = get_first_node_in_group("player") as CharacterBody3D
	var rm := root.get_node("RoundManager")
	if rm.has_method("stop"):
		rm.stop()
	print("GARAGE DECKS CHECK")
	await _nav_checks()
	await _walk_checks()
	if _shots != "":
		await _screenshots()
	print("GARAGE DECKS CHECK: %s" % ("all passed" if _failures.is_empty() else "%d failed" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


func _nav_checks() -> void:
	var nav := (_map.get_node("NavigationRegion3D") as NavigationRegion3D)
	var rid := nav.get_navigation_map()
	await _frames(5)
	var spots := {
		"P1 spawn": _g(0.0, -32.25, 0.0), "P1 lobby": _g(0.0, -10.0, 0.0),
		"P2 middle": _g(0.0, -31.5, F2), "P2 lifts": _g(-22.0, -23.0, F2),
		"P3 middle": _g(0.0, -31.5, F3), "P3 camp": _g(-21.0, -28.0, F3),
		"stairs P1 landing": _g(-28.9, -22.0, 2.125),
	}
	for a in ["P1 spawn", "P2 middle", "P3 middle"]:
		for c in spots:
			if c == a:
				continue
			var from: Vector3 = spots[a]
			var to: Vector3 = spots[c]
			var path := NavigationServer3D.map_get_path(rid, from, to, true)
			var end := path[path.size() - 1] if path.size() > 0 else from
			var length := 0.0
			for i in range(1, path.size()):
				length += path[i - 1].distance_to(path[i])
			_check(path.size() > 1 and end.distance_to(to) < 0.8,
					"zombies path %s -> %s (%.0f m, ends %.2f m off)" % [a, c, length, end.distance_to(to)])
	for m: Node3D in _map.get_node("ZombieSpawns").get_children():
		if not m.has_meta("window_inside"):
			continue
		var land: Vector3 = m.get_meta("window_inside")
		var snap := NavigationServer3D.map_get_closest_point(rid, land)
		var path := NavigationServer3D.map_get_path(rid, land, _g(0.0, -32.25, 0.0), true)
		_check(snap.distance_to(land) < 0.5 and path.size() > 1, "%s lands on the navmesh and can reach P1 (%.2f m off)" % [m.name, snap.distance_to(land)])


## Walks the player from `from` toward `to` (map coords) by holding forward and
## turning to face the target each tick; returns where it ended (map coords).
func _walk(from: Vector3, to: Vector3, seconds: float) -> Vector3:
	_player.global_position = _g(from.x, from.y, from.z + 0.1)
	_player.velocity = Vector3.ZERO
	await _frames(5)
	Input.action_press("move_forward")
	var t := 0.0
	while t < seconds:
		var p := _player.global_position
		var target := _g(to.x, to.y, to.z)
		var d := target - p
		d.y = 0.0
		if d.length() < 0.4:
			break
		_player.rotation.y = atan2(-d.x, -d.z)
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	Input.action_release("move_forward")
	await _frames(20)
	var e := _player.global_position
	return Vector3(e.x, -e.z, e.y)


func _walk_checks() -> void:
	var e: Vector3
	e = await _walk(Vector3(2.0, -22.8, 0.0), Vector3(23.0, -22.8, F2), 9.0)
	_check(e.z > F2 - 0.15 and e.x > 21.0, "player walks up ramp A to P2 (ends at %.1f, %.1f, z %.2f)" % [e.x, e.y, e.z])
	e = await _walk(Vector3(22.5, -23.0, F2), Vector3(2.0, -22.8, 0.0), 9.0)
	_check(e.z < 0.15 and e.x < 5.0, "player walks down ramp A to P1 (ends at %.1f, %.1f, z %.2f)" % [e.x, e.y, e.z])
	e = await _walk(Vector3(-2.0, -22.8, F2), Vector3(-23.0, -22.8, F3), 9.0)
	_check(e.z > F3 - 0.15 and e.x < -21.0, "player walks up ramp B to P3 (ends at %.1f, %.1f, z %.2f)" % [e.x, e.y, e.z])
	# Stairs: in the P1 door, up the west flight, across the landing, up the east flight.
	e = await _walk(Vector3(-23.0, -27.5, 0.0), Vector3(-28.9, -27.5, 0.0), 4.0)
	e = await _walk(Vector3(e.x, e.y, e.z), Vector3(-28.9, -22.0, 2.125), 5.0)
	_check(e.z > 2.0, "player climbs the P1 west flight to the landing (z %.2f)" % e.z)
	e = await _walk(Vector3(e.x, e.y, e.z), Vector3(-25.6, -22.0, 2.125), 3.0)
	e = await _walk(Vector3(e.x, e.y, e.z), Vector3(-25.6, -27.5, F2), 5.0)
	e = await _walk(Vector3(e.x, e.y, e.z), Vector3(-22.0, -27.5, F2), 3.0)
	_check(e.z > F2 - 0.15 and e.x > -24.0, "player climbs the stairs to P2 and out of the door (ends at %.1f, %.1f, z %.2f)" % [e.x, e.y, e.z])
	e = await _walk(Vector3(-23.0, -27.5, F2), Vector3(-28.9, -27.5, F2), 4.0)
	e = await _walk(Vector3(e.x, e.y, e.z), Vector3(-28.9, -22.0, F2 + 2.125), 5.0)
	e = await _walk(Vector3(e.x, e.y, e.z), Vector3(-25.6, -22.0, F2 + 2.125), 3.0)
	e = await _walk(Vector3(e.x, e.y, e.z), Vector3(-25.6, -27.5, F3), 5.0)
	e = await _walk(Vector3(e.x, e.y, e.z), Vector3(-22.0, -27.5, F3), 3.0)
	_check(e.z > F3 - 0.15 and e.x > -24.0, "player climbs the stairs to P3 and out of the door (ends at %.1f, %.1f, z %.2f)" % [e.x, e.y, e.z])
	# Parapets: walk at each open edge; the player must stay on the deck.
	for t in [[Vector3(18.0, -32.0, F2), Vector3(30.0, -32.0, F2)], [Vector3(0.0, -36.0, F3), Vector3(0.0, -50.0, F3)],
			[Vector3(-18.0, -38.0, F3), Vector3(-32.0, -38.0, F3)]]:
		e = await _walk(t[0], t[1], 3.0)
		_check(absf(e.x) < 24.0 and e.y > -42.0 and e.z > t[0].z - 0.15, "the parapet keeps the player on the deck (ends at %.1f, %.1f, z %.2f)" % [e.x, e.y, e.z])


func _screenshots() -> void:
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 200.0
	_map.add_child(cam)
	_player.global_position = _g(0.0, -60.0, -20.0)   # out of the shots
	# No HUD, dev overlay or flashlight in the shots: the map as it's lit.
	root.get_node("DevTools").visible = false
	for n in root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for n in root.find_children("*", "SpotLight3D", true, false):
		(n as SpotLight3D).visible = false
	var views := [
		["p1_ramp", Vector3(-1.0, -29.0, 1.7), Vector3(14.0, -22.8, 2.2)],
		["p1_lifts_stairs", Vector3(-14.0, -31.0, 1.7), Vector3(-24.0, -25.0, 1.5)],
		["p2_overview", Vector3(-21.0, -40.0, F2 + 1.8), Vector3(8.0, -27.0, F2 + 0.8)],
		["p2_ramp_lifts", Vector3(6.0, -32.0, F2 + 1.7), Vector3(-16.0, -23.0, F2 + 1.8)],
		["p2_crash", Vector3(-6.0, -29.0, F2 + 1.7), Vector3(-15.0, -35.0, F2 + 0.6)],
		["p3_overview", Vector3(21.0, -40.0, F3 + 1.8), Vector3(-12.0, -26.0, F3 + 0.8)],
		["p3_camp", Vector3(-11.0, -35.0, F3 + 1.7), Vector3(-21.0, -28.5, F3 + 0.5)],
		["p3_ambulance", Vector3(-4.0, -27.0, F3 + 1.7), Vector3(8.0, -33.0, F3 + 0.8)],
		["p3_outside", Vector3(2.0, -38.0, F3 + 1.7), Vector3(6.0, -60.0, 0.0)],
		["stairs", Vector3(-24.6, -28.0, 1.7), Vector3(-29.0, -23.5, 2.6)],
		["stairs_p2", Vector3(-24.6, -28.0, F2 + 1.7), Vector3(-29.0, -23.5, F2 + 2.6)],
		["outside_south", Vector3(-4.0, -64.0, 2.0), Vector3(0.0, -32.0, 6.0)],
	]
	for v in views:
		var at: Vector3 = v[1]
		var look: Vector3 = v[2]
		cam.global_position = _g(at.x, at.y, at.z)
		cam.look_at(_g(look.x, look.y, look.z))
		cam.make_current()
		for i in 25:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_shots + "/%s.png" % v[0])
	print("  saved %d shots to %s" % [views.size(), _shots])
