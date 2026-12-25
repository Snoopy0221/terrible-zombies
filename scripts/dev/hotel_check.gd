extends SceneTree
## Checks the hotel in casino.tscn (casino_hotel.gd). Give the parts to run after
## --, or none for nav and walk; they don't depend on each other, so they can run
## side by side:
##   nav    zombies can path to every room and back, by both ways in, and every
##          window's landing spot is on the navmesh;
##   walk   the player can walk in from P2 and P3, up the grand and spiral stairs, through
##          every room, and not out of the windows;
##   climb  real zombies climb in at each hotel window and reach the lobby or gallery;
##   only=20,21 shots=<folder>   screenshots (only: just those numbers).
##   godot --headless --path . --script res://scripts/dev/hotel_check.gd -- nav walk

const F2 := 4.25
const F3 := 8.5
const F4 := 12.75
const SPAWNS := 10
const ROOMS := {
	"stairs P2": Vector3(-29.5, -27.5, F2), "stairs P3": Vector3(-29.5, -27.5, F3),
	"lobby": Vector3(-38.0, -28.0, F2), "behind the desk": Vector3(-37.8, -22.4, F2),
	"back lobby": Vector3(-57.8, -27.0, F2), "bar": Vector3(-40.8, -38.0, F2),
	"behind the bar": Vector3(-32.0, -38.0, F2), "laundry": Vector3(-49.0, -37.7, F2),
	"landing": Vector3(-37.0, -28.5, F3), "west gallery": Vector3(-57.8, -27.0, F3),
	"north gallery": Vector3(-49.0, -22.4, F3), "301": Vector3(-34.4, -38.5, F3),
	"302": Vector3(-41.6, -36.0, F3), "302's bathroom": Vector3(-43.6, -40.3, F3),
	"303": Vector3(-38.0, -24.0, F3), "suite": Vector3(-54.0, -37.5, F3),
	"spiral foot": Vector3(-62.0, -26.5, F3), "spiral top": Vector3(-62.0, -26.5, F4),
	"sky lounge": Vector3(-42.0, -27.0, F4), "ballroom": Vector3(-49.6, -33.0, F4),
	"office": Vector3(-42.0, -34.0, F4), "owner's bedroom": Vector3(-34.3, -33.0, F4),
}

var _failures := 0
var _only: Array = []      # only=20,21: just those screenshots
var _map: Node3D
var _player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


## Map coords (x east, y north, z up) to Godot.
func _g(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, -v.y)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	if args.is_empty():
		args = ["nav", "walk"]
	root.get_node("DevTools").ai_frozen = not (args.has("climb") or args.has("crowd"))
	root.get_node("Config").rounds_autostart = false
	_map = (load("res://scenes/casino.tscn") as PackedScene).instantiate()
	root.add_child(_map)
	await _frames(30)
	_player = get_first_node_in_group("player") as CharacterBody3D
	# The path map is ready a little after the scene is.
	var region := _map.get_node("NavigationRegion3D") as NavigationRegion3D
	for i in 600:
		if NavigationServer3D.map_get_closest_point(region.get_navigation_map(), _g(ROOMS["lobby"])).distance_to(_g(ROOMS["lobby"])) < 1.0:
			break
		await physics_frame
	for a: String in args:
		if a == "nav":
			_nav()
		elif a == "walk":
			await _walks()
		elif a == "crowd":
			await _crowd()
		elif a == "climb":
			await _climbs()
		elif a.begins_with("only="):
			_only = Array(a.trim_prefix("only=").split(","))
		elif a.begins_with("shots="):
			await _shots(a.trim_prefix("shots="))
	print("HOTEL CHECK (%s): %s" % [" ".join(args), "all passed" if _failures == 0 else "%d failed" % _failures])
	quit(0 if _failures == 0 else 1)


func _path(from: Vector3, to: Vector3) -> Array:
	var rid := (_map.get_node("NavigationRegion3D") as NavigationRegion3D).get_navigation_map()
	var p := NavigationServer3D.map_get_path(rid, from, to, true)
	var length := 0.0
	for i in range(1, p.size()):
		length += p[i - 1].distance_to(p[i])
	return [p.size() > 1 and p[p.size() - 1].distance_to(to) < 0.6, length]


func _nav() -> void:
	var start := _g(Vector3(0.0, -32.25, 0.0))
	for r: String in ROOMS:
		var at := _g(ROOMS[r])
		var there := _path(start, at)
		var back := _path(at, start)
		_check(there[0] and back[0], "zombies path between the start and %s (%.0f m)" % [r, there[1]])
	var up := _path(_g(ROOMS["lobby"]), _g(ROOMS["landing"]))
	_check(up[0] and up[1] < 45.0, "the grand stair joins the floors (%.0f m)" % up[1])
	var spiral := _path(_g(ROOMS["west gallery"]), _g(ROOMS["spiral top"]))
	_check(spiral[0] and spiral[1] < 26.0, "the spiral stair joins the gallery and the top floor (%.0f m)" % spiral[1])
	var service := _path(_g(Vector3(-51.8, -20.0, F3)), _g(Vector3(-41.6, -20.0, F4)))
	_check(service[0] and service[1] < 14.0, "so does the service stair (%.0f m)" % service[1])
	# Rooms with a second way out: the straight way between neighbours is short.
	for pair in [["301", "302", 12.0], ["302", "suite", 22.0], ["bar", "laundry", 14.0], ["ballroom", "office", 14.0], ["office", "owner's bedroom", 16.0]]:
		var d := _path(_g(ROOMS[pair[0]]), _g(ROOMS[pair[1]]))
		_check(d[0] and d[1] < pair[2], "%s opens into %s (%.0f m)" % [pair[0], pair[1], d[1]])
	var rid := (_map.get_node("NavigationRegion3D") as NavigationRegion3D).get_navigation_map()
	for i in SPAWNS:
		var m := _map.get_node("ZombieSpawns/Hotel%d" % (i + 1)) as Node3D
		var land: Vector3 = m.get_meta("window_inside")
		var off := NavigationServer3D.map_get_closest_point(rid, land).distance_to(land)
		_check(off < 0.3 and _path(land, start)[0], "%s lands on the navmesh (%.2f m off)" % [m.name, off])


## Walks the player through map-coord points holding forward; true if it got to
## the last one.
func _walk(points: Array, what: String) -> void:
	_player.global_position = _g(points[0]) + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
	await _frames(5)
	Input.action_press("move_forward")
	var stuck: Variant = null
	for i in range(1, points.size()):
		var t := 0
		while true:
			var d := _g(points[i]) - _player.global_position
			var up := absf(d.y)
			d.y = 0.0
			if d.length() < 0.35:
				if up > 0.4:
					stuck = points[i]
				break
			_player.rotation.y = atan2(-d.x, -d.z)
			await physics_frame
			t += 1
			if t > 600:
				stuck = points[i]
				break
		if stuck != null:
			break
	Input.action_release("move_forward")
	var e := _player.global_position
	_check(stuck == null, "player walks %s%s" % [what, "" if stuck == null else " (stuck at %.1f, %.1f, z %.2f, going to %s)" % [e.x, -e.z, e.y, stuck]])


func _walks() -> void:
	await _walk([Vector3(-22.5, -27.5, F2), Vector3(-29, -27.5, F2), Vector3(-34, -27.3, F2), Vector3(-46, -27, F2),
			Vector3(-56.5, -27, F3), Vector3(-57.6, -31.6, F3), Vector3(-44, -31.6, F3), Vector3(-36, -28.6, F3),
			Vector3(-31, -27.5, F3), Vector3(-22.5, -27.5, F3)], "in from P2, up the grand stair, round the gallery and out at P3")
	await _walk([Vector3(-38, -31, F2), Vector3(-38, -34.5, F2), Vector3(-41, -38, F2), Vector3(-48, -37.8, F2),
			Vector3(-50.5, -38.6, F2), Vector3(-54.3, -38.6, F2), Vector3(-59.0, -37.5, F2), Vector3(-59.4, -36.4, F2), Vector3(-55.8, -34.4, F2), Vector3(-55.7, -31.5, F2), Vector3(-57.8, -29, F2),
			Vector3(-57.8, -23, F2), Vector3(-47, -22.4, F2), Vector3(-38, -22.4, F2)], "bar, laundry, back lobby, behind the desk")
	await _walk([Vector3(-34.3, -31.6, F3), Vector3(-34.2, -34.5, F3), Vector3(-34.6, -38.6, F3), Vector3(-39.5, -38.6, F3),
			Vector3(-41.6, -37.2, F3), Vector3(-41.6, -34.6, F3), Vector3(-44, -34.4, F3), Vector3(-45, -35.4, F3), Vector3(-47.5, -35.3, F3),
			Vector3(-48.1, -34.4, F3), Vector3(-48.1, -31.6, F3), Vector3(-57.8, -31.6, F3), Vector3(-57.8, -34.3, F3), Vector3(-55.8, -35.5, F3), Vector3(-55.8, -39, F3)],
			"301, through the wall, 302, the suite and out both its doors")
	await _walk([Vector3(-35.8, -27, F3), Vector3(-35.7, -24.4, F3), Vector3(-40.5, -23.5, F3), Vector3(-43, -23, F3)], "through 303")
	var up := [Vector3(-58.5, -27.0, F3), Vector3(-62.4, -26.2, F3)]
	var down := []
	for i in 30:
		var a := deg_to_rad(33.0 + i * 10.1)
		up.append(Vector3(-65.4 + cos(a) * 3.2, -26.5 + sin(a) * 3.2, F3 + clampf(rad_to_deg(a) - 30.0, 0.0, 300.0) / 300.0 * 4.25))
	up.append_array([Vector3(-62.2, -27.2, F4), Vector3(-58.5, -27.0, F4)])
	await _walk(up, "up the spiral stair")
	down = up.duplicate()
	down.reverse()
	await _walk(down, "back down it")
	await _walk([Vector3(-58, -27, F4), Vector3(-55.7, -28.4, F4), Vector3(-55.7, -31.0, F4), Vector3(-49.4, -33.2, F4), Vector3(-44.6, -32.8, F4), Vector3(-41.8, -34.0, F4), Vector3(-39.6, -35.9, F4), Vector3(-39.3, -38.4, F4), Vector3(-36.6, -38.6, F4), Vector3(-34.4, -38.6, F4), Vector3(-34.0, -33.0, F4), Vector3(-33.7, -28.4, F4), Vector3(-41.6, -26.0, F4), Vector3(-41.6, -19.9, F4), Vector3(-43.0, -19.8, F4), Vector3(-51.8, -19.8, F3), Vector3(-51.8, -23.0, F3)], "through the top floor and down the service stair")
	for w in [[Vector3(-38.5, -40.0, F2), Vector3(-38.5, -46.0, F2)], [Vector3(-59.0, -37.5, F2), Vector3(-65.0, -37.5, F2)],
			[Vector3(-34.25, -40.0, F3), Vector3(-34.25, -46.0, F3)], [Vector3(-53.0, -40.0, F3), Vector3(-53.0, -46.0, F3)],
			[Vector3(-56.6, -40.8, F4), Vector3(-56.6, -46.0, F4)], [Vector3(-40.6, -40.5, F4), Vector3(-40.6, -46.0, F4)]]:
		_player.global_position = _g(w[0]) + Vector3.UP * 0.1
		_player.velocity = Vector3.ZERO
		var d := _g(w[1]) - _g(w[0])
		_player.rotation.y = atan2(-d.x, -d.z)
		Input.action_press("move_forward")
		Input.action_press("jump")
		await _frames(120)
		Input.action_release("move_forward")
		Input.action_release("jump")
		var e := _player.global_position
		_check(e.x > -60.5 and -e.z > -42.0 and e.y > w[0].z - 0.2, "the window keeps the player in (%.1f, %.1f, z %.2f)" % [e.x, -e.z, e.y])


func _climbs() -> void:
	# One zombie at each window at once; the player stands on the west gallery.
	_player.global_position = _g(Vector3(-57.8, -25.0, F3)) + Vector3.UP * 0.1
	# Tough enough to outlast the first one there: they all stop when the player dies.
	_player.health.max_health = 1000000.0
	_player.health.reset()
	var zs := []
	for i in SPAWNS:
		var m := _map.get_node("ZombieSpawns/Hotel%d" % (i + 1)) as Node3D
		var z: Node3D = (load("res://scenes/zombie.tscn") as PackedScene).instantiate()
		z.position = m.global_position
		var d: Vector3 = m.get_meta("window_inside") - m.global_position
		z.rotation.y = atan2(-d.x, -d.z)
		_map.add_child(z)
		z.climb_in(m.get_meta("window_inside"), m.get_meta("window_sill"))
		zs.append([m.name, z, false, INF])
	for t in 60 * 45:
		await physics_frame
		var left := 0
		for z in zs:
			if not is_instance_valid(z[1]):
				continue
			var at: Vector3 = z[1].body.pelvis().global_position
			z[2] = z[2] or -at.z > -41.5 and at.x > -60.0
			z[3] = minf(z[3], at.distance_to(_player.global_position + Vector3.UP * 0.9))
			left += int(z[3] > 2.5)
		if left == 0:
			break
	for z in zs:
		_check(z[2], "%s: the zombie climbs in" % z[0])
		_check(z[3] < 2.5, "%s: and gets to the player on the gallery (%.1f m)" % [z[0], z[3]])


## Eight zombies in the west gallery chase a player standing in the ballroom.
func _crowd() -> void:
	_player.global_position = _g(Vector3(-52.6, -30.5, F4)) + Vector3.UP * 0.1
	_player.health.max_health = 1000000.0
	_player.health.reset()
	var zs := []
	for i in 8:
		var z: Node3D = (load("res://scenes/zombie.tscn") as PackedScene).instantiate()
		z.position = _g(Vector3(-59.0 + (i % 2) * 1.2, -29.6 + (i / 2) * 1.4, F3)) + Vector3.UP * 0.05
		_map.add_child(z)
		zs.append([z, INF, 0.0])
	for t in 60 * 50:
		await physics_frame
		var left := 0
		for z in zs:
			if is_instance_valid(z[0]) and z[1] > 4.0:
				var at: Vector3 = z[0].body.pelvis().global_position
				z[1] = at.distance_to(_player.global_position + Vector3.UP * 0.9)
				z[2] = t / 60.0
				left += int(z[1] > 4.0)
		if left == 0:
			break
	for i in zs.size():
		_check(zs[i][1] <= 4.0, "zombie %d gets up to the top floor (%.1f m off after %.0f s)" % [i + 1, zs[i][1], zs[i][2]])


func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var cam := Camera3D.new()
	cam.fov = 78.0
	cam.far = 200.0
	_map.add_child(cam)
	_player.global_position = _g(Vector3(0.0, -60.0, -20.0))
	_player.set_physics_process(false)
	root.get_node("DevTools").visible = false
	for n in root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for n in root.find_children("*", "SpotLight3D", true, false):
		(n as SpotLight3D).visible = false
	var views := {
		"01_core_door": [Vector3(-24.6, -26.9, F2 + 1.7), Vector3(-31, -27.6, F2 + 1.7)],
		"02_lobby_in": [Vector3(-31.2, -27.3, F2 + 1.7), Vector3(-46, -27, F2 + 2.0)],
		"03_reception": [Vector3(-43.5, -29.6, F2 + 1.7), Vector3(-36, -22.5, F2 + 1.4)],
		"04_lobby_back": [Vector3(-56.5, -31.8, F2 + 1.7), Vector3(-60, -25, F2 + 1.2)],
		"05_bar": [Vector3(-44.8, -37.6, F2 + 1.7), Vector3(-32, -38.4, F2 + 1.4)],
		"06_bar_piano": [Vector3(-35.6, -40.8, F2 + 1.7), Vector3(-44, -35.4, F2 + 1.0)],
		"07_laundry": [Vector3(-46.6, -37.8, F2 + 1.7), Vector3(-58, -38.5, F2 + 1.1)],
		"08_well": [Vector3(-43.2, -31.8, F3 + 1.7), Vector3(-54, -26, F3 - 0.8)],
		"09_landing": [Vector3(-44.5, -32.0, F3 + 1.7), Vector3(-32, -28.6, F3 + 1.2)],
		"10_301": [Vector3(-34.2, -33.6, F3 + 1.7), Vector3(-34, -41, F3 + 0.9)],
		"11_301_hole": [Vector3(-32.5, -40.2, F3 + 1.7), Vector3(-38, -37, F3 + 1.1)],
		"12_302": [Vector3(-38.8, -40.6, F3 + 1.7), Vector3(-44.6, -36.4, F3 + 0.9)],
		"13_302_bath": [Vector3(-42.0, -39.6, F3 + 1.7), Vector3(-44.6, -41, F3 + 0.6)],
		"14_303": [Vector3(-40.8, -25.2, F3 + 1.7), Vector3(-33, -22.4, F3 + 0.9)],
		"15_suite": [Vector3(-46.3, -34.0, F3 + 1.7), Vector3(-56, -39.4, F3 + 0.7)],
		"16_suite_bed": [Vector3(-54.6, -40.2, F3 + 1.7), Vector3(-59.2, -36.6, F3 + 0.7)],
		"20_mark1": [Vector3(-46.0, -31.2, F3 + 1.7), Vector3(-58, -30.6, F3 + 1.4)],
		"21_east_landing": [Vector3(-42.2, -31.8, F3 + 1.7), Vector3(-49, -25, F3 + 0.8)],
		"22_mark2_arch": [Vector3(-56.4, -30.2, F3 + 1.7), Vector3(-62, -26.8, F3 + 1.7)],
		"23_spiral_foot": [Vector3(-59.6, -28.6, F3 + 1.7), Vector3(-66.0, -24.6, F3 + 2.2)],
		"24_spiral_mid": [Vector3(-68.6, -24.6, F3 + 3.6), Vector3(-67.0, -30.4, F3 + 3.9)],
		"25_spiral_top": [Vector3(-60.0, -27.6, F4 + 1.7), Vector3(-67.0, -26.0, F4 + 0.7)],
		"26_pool": [Vector3(-61.6, -26.2, F3 + 1.7), Vector3(-66.0, -30.4, F3 + 0.9)],
		"30_sky_west": [Vector3(-59.6, -28.4, F4 + 1.7), Vector3(-42, -25.6, F4 + 1.5)],
		"31_sky_east": [Vector3(-41.0, -28.6, F4 + 1.7), Vector3(-31, -24.8, F4 + 1.4)],
		"32_ballroom": [Vector3(-46.2, -30.6, F4 + 1.7), Vector3(-57, -38.4, F4 + 1.2)],
		"33_ballroom_door": [Vector3(-55.7, -30.2, F4 + 1.7), Vector3(-52.4, -39, F4 + 1.6)],
		"34_office": [Vector3(-39.6, -30.6, F4 + 1.7), Vector3(-42.6, -39.0, F4 + 1.0)],
		"35_office_east": [Vector3(-44.4, -40.6, F4 + 1.7), Vector3(-38.4, -34.0, F4 + 1.2)],
		"36_bedroom": [Vector3(-36.9, -30.6, F4 + 1.7), Vector3(-31.8, -37.4, F4 + 0.9)],
		"37_service": [Vector3(-52.3, -20.2, F3 + 1.7), Vector3(-44, -19.7, F3 + 3.4)],
		"38_outside": [Vector3(-74.0, -46.0, 6.0), Vector3(-58, -30, 9.0)],
		"17_front": [Vector3(-40.0, -62.0, 2.0), Vector3(-45.0, -42.0, 6.0)],
		"18_from_deck": [Vector3(-20.0, -36.5, F2 + 1.7), Vector3(-31.0, -35.8, F2 + 3.0)],
	}
	for v: String in views:
		if not _only.is_empty() and not _only.any(func(o: String) -> bool: return v.begins_with(o)):
			continue
		cam.global_position = _g(views[v][0])
		cam.look_at(_g(views[v][1]))
		cam.make_current()
		for i in 25:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join(v + ".png"))
