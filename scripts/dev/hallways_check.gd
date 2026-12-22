extends SceneTree
## Checks the hallways between the casino's rooms (casino_hallways.gd):
##   - zombies can path through each one, both ways (the navmesh);
##   - the player walks each way through, down the middle and to both sides of it,
##     without getting stuck;
##   - there's floor under and ceiling over all of it, no hole in its walls, and at
##     least 2 m to walk in between the furniture;
##   - looking straight down a hall from either end, nothing hangs in front of the
##     sign over the far doorway or the one across the hall.
## The walks run side by side, a player to each hall, so it takes about a minute.
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/hallways_check.gd
## With a folder after -- (and no --headless) it saves pictures of every hall and
## a plan of the map instead; a word after that picks halls by name.
## Exits with code 1 if a check fails.

const MAP := "res://scenes/casino.tscn"
const CLEAR := 2.0        ## m to walk in, everywhere
const SPEED_MIN := 1.5    ## m/s the player must average, or something held them up

var _halls: Dictionary
var _doors: Array         ## [centre, wall along x?, width]
var _failures := 0
var _map: Node3D
var _player: CharacterBody3D
var _space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## Map coords (x east, y north, z up) to Godot.
func _g(p: Vector2, z := 0.0) -> Vector3:
	return Vector3(p.x, z, -p.y)


func _run() -> void:
	await process_frame
	root.get_node("Config").rounds_autostart = false
	root.get_node("DevTools").ai_frozen = true
	_halls = load("res://scripts/dev/casino_hallways.gd").HALLS
	var builder: Script = load("res://scripts/dev/build_casino_map.gd")
	for d: Array in builder.DOORS:
		_doors.append([Vector2(d[1], d[2]) + builder.SHIFT.get(d[0], Vector2.ZERO), d[3], d[4]])
	change_scene_to_file(MAP)
	await _frames(60)
	_map = current_scene
	_player = get_first_node_in_group("player")
	_space = _map.get_world_3d().direct_space_state
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		await _pictures(args[0], args[1] if args.size() > 1 else "")
		quit()
		return
	print("HALLWAYS CHECK")
	for name: String in _halls:
		var hall: Dictionary = _halls[name]
		_shell(name, hall)
		for key in ["walk", "walk2"]:
			if hall.has(key):
				_navigation(name, hall, hall[key])
				_width(name, hall, hall[key])
	_signs()
	await _walk_all()
	print("HALLWAYS CHECK: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _inside(hall: Dictionary, p: Vector2, grow := 0.0) -> bool:
	for r: Array in hall["rects"]:
		if p.x > r[0] - grow and p.x < r[2] + grow and p.y > r[1] - grow and p.y < r[3] + grow:
			return true
	return false


func _hit(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.exclude = [_player.get_rid()]
	q.hit_from_inside = true   # inside a door frame or a cabinet is covered too
	return _space.intersect_ray(q)


# --- Checks --------------------------------------------------------------------------

## Floor, ceiling and walls: rays from points all over the hall.
func _shell(name: String, hall: Dictionary) -> void:
	var h: float = hall["h"]
	var points := 0
	var no_floor := 0
	var no_ceiling := 0
	var holes := 0
	var where := ""
	for r: Array in hall["rects"]:
		var x: float = r[0] + 0.16   # clear of the wall the doorway is in
		while x < r[2] - 0.15:
			var y: float = r[1] + 0.16
			while y < r[3] - 0.15:
				var p := Vector2(x, y)
				points += 1
				var down := _hit(_g(p, h - 0.4), _g(p, -0.05))
				if down.is_empty():
					no_floor += 1
					where = str(p)
				var over := _hit(_g(p, h - 0.4), _g(p, h + 0.1))
				if over.is_empty():
					no_ceiling += 1
					where = str(p)
				y += 0.45
			x += 0.45
	for r: Array in hall["rects"]:
		var c := Vector2((r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5)
		for z in [0.05, 1.2, h - 0.1]:
			for i in 180:
				var d := Vector2.from_angle(TAU * i / 180.0)
				var t := 0.0
				while _inside(hall, c + d * t):
					t += 0.02
				var out := c + d * (t + 0.3)
				if _through_door(c + d * t):
					continue
				if _hit(_g(c, z), _g(out, z)).is_empty():
					holes += 1
					where = "%s z %.1f" % [out, z]
	_check(no_floor == 0 and no_ceiling == 0 and holes == 0, "%s: floor and ceiling at %d points, walls all round %s" % [name, points,
			"" if where == "" else "(%d no floor, %d no ceiling, %d wall gaps, last %s)" % [no_floor, no_ceiling, holes, where]])


func _through_door(p: Vector2) -> bool:
	for d: Array in _doors:
		var off: Vector2 = p - d[0]
		var along := absf(off.x if d[1] else off.y)
		var across := absf(off.y if d[1] else off.x)
		if along < d[2] * 0.5 + 0.12 and across < 0.4:
			return true
	return false


func _navigation(name: String, hall: Dictionary, walk: Array) -> void:
	var nav := _player.get_world_3d().navigation_map
	for back in [false, true]:
		var from := _g(walk[-1] if back else walk[0])
		var to := _g(walk[0] if back else walk[-1])
		var path := NavigationServer3D.map_get_path(nav, from, to, true)
		var length := 0.0
		var through := false
		for i in range(1, path.size()):
			length += path[i - 1].distance_to(path[i])
			for k in 21:
				var p := path[i - 1].lerp(path[i], k / 20.0)
				through = through or _inside(hall, Vector2(p.x, -p.z), -0.5)
		var straight := 0.0
		for i in range(1, walk.size()):
			straight += walk[i - 1].distance_to(walk[i])
		_check(path.size() > 1 and path[-1].distance_to(to) < 0.4 and through and length < straight * 1.25 + 1.0,
				"%s: zombies path through it %s (%.1f m, walkway %.1f m)" % [name, "back" if back else "in", length, straight])


## Free width across the walkway, at shin, waist and head height.
func _width(name: String, hall: Dictionary, walk: Array) -> void:
	var least := 99.0
	var at := Vector2.ZERO
	for i in range(1, walk.size()):
		var a: Vector2 = walk[i - 1]
		var d: Vector2 = (walk[i] - a).normalized()
		var side := Vector2(d.y, -d.x)
		var t := 0.0
		while t < a.distance_to(walk[i]):
			var p := a + d * t
			t += 0.1
			if not _inside(hall, p, 0.5):
				continue
			var free := [6.0, 6.0]
			for k in 2:
				for z in [0.25, 0.9, 1.7]:
					var hit := _hit(_g(p, z), _g(p + side * (6.0 if k == 0 else -6.0), z))
					if not hit.is_empty():
						free[k] = minf(free[k], _g(p, z).distance_to(hit.position))
			if free[0] + free[1] < least:
				least = free[0] + free[1]
				at = p
	_check(least >= CLEAR, "%s: at least %.2f m clear to walk in (narrowest at %.1f, %.1f)" % [name, least, at.x, at.y])


## Walks every hall at once, each with a player of its own (they pass through one
## another): both ways, down the middle and to the side.
func _walk_all() -> void:
	var walkers: Array[CharacterBody3D] = [_player]
	var jobs := []   # [name, points]
	for name: String in _halls:
		for key in ["walk", "walk2"]:
			if _halls[name].has(key):
				jobs.append([name, _halls[name][key]])
	while walkers.size() < jobs.size():
		var p: CharacterBody3D = load("res://scenes/player.tscn").instantiate()
		p.position = _g(jobs[walkers.size()][1][0], 0.1)
		_map.add_child(p)
		for o in walkers:
			o.add_collision_exception_with(p)
			p.add_collision_exception_with(o)
		walkers.append(p)
	await _frames(5)
	Input.action_press("move_forward")   # all of them; each steers itself
	var left := [jobs.size()]
	for i in jobs.size():
		_walk_through(walkers[i], jobs[i][0], jobs[i][1], left)
	while left[0] > 0:
		await physics_frame
	Input.action_release("move_forward")


## Walks one player along the points, turning toward the next one.
func _walk_through(who: CharacterBody3D, name: String, walk: Array, left: Array) -> void:
	var worst := 99.0
	var stuck := ""
	for back in [false, true]:
		var points: Array = walk.duplicate()
		if back:
			points.reverse()
		for off: float in [0.0, 0.8]:
			var way := []
			for i in points.size():
				# Keep to that side in the hall, the middle in the rooms at its ends.
				way.append(points[i])
				if i + 1 < points.size():
					var e: Vector2 = (points[i + 1] - points[i]).normalized()
					var s := Vector2(e.y, -e.x) * off
					way.append(points[i] + e * points[i].distance_to(points[i + 1]) * 0.3 + s)
					way.append(points[i] + e * points[i].distance_to(points[i + 1]) * 0.7 + s)
			var r := await _walk(who, way)
			worst = minf(worst, r[0])
			if r[1] != "":
				stuck += " [%s side %.1f: %s]" % ["back" if back else "in", off, r[1]]
	_check(stuck == "" and worst > SPEED_MIN, "%s: the player walks it both ways, down the middle and to the side (slowest %.1f m/s)%s" % [name, worst, stuck])
	who.set_physics_process(false)
	left[0] -= 1


## [average speed, "" or where it got stuck]
func _walk(who: CharacterBody3D, points: Array) -> Array:
	who.global_position = _g(points[0], 0.1)
	who.velocity = Vector3.ZERO
	var frames := 0
	var length := 0.0
	var stuck := ""
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
		var limit := int((points[i - 1].distance_to(points[i]) / SPEED_MIN + 0.7) * 60.0)
		var target := _g(points[i])
		while limit > 0:
			var d := target - who.global_position
			d.y = 0.0
			if d.length() < 0.3:
				break
			who.rotation.y = atan2(-d.x, -d.z)
			await physics_frame
			limit -= 1
			frames += 1
		if limit <= 0 or absf(who.global_position.y) > 0.25:
			stuck = "at %s" % who.global_position.snapped(Vector3.ONE * 0.1)
			break
	return [length / maxf(frames / 60.0, 0.01), stuck]


## The straight halls' signs: from 1.5 m short of either doorway to half way in, sight
## lines from eye height to all over each sign that faces that way, against every
## visible triangle of the halls and the doorways.
func _signs() -> void:
	var meshes: Array[TriangleMesh] = []
	for mi: MeshInstance3D in _map.find_children("Ov*", "MeshInstance3D", true, false):
		meshes.append(mi.mesh.generate_triangle_mesh())
	var labels := _map.find_children("*", "Label3D", true, false)
	for name: String in _halls:
		var walk: Array = _halls[name]["walk"]
		if walk.size() != 2 or name.ends_with("Pass"):   # the passes' only sign is on the wall over the door
			continue
		var r: Array = _halls[name]["rects"][0]
		var mid := Vector2((r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5)
		var d: Vector2 = (walk[1] - walk[0]).normalized().round()
		var half: float = (r[2] - r[0] if d.x != 0.0 else r[3] - r[1]) * 0.5
		var hidden := PackedStringArray()
		var seen := 0
		for way: Vector2 in [d, -d]:
			for l: Label3D in labels:
				var at := Vector2(l.global_position.x, -l.global_position.z)
				var along := (at - mid).dot(way)
				var facing := l.global_basis.z   # a label reads from its +z
				if absf(along) > half + 0.5 or absf((at - mid).dot(Vector2(way.y, -way.x))) > 0.5 or Vector2(facing.x, -facing.z).dot(way) > -0.9:
					continue
				var size := l.get_aabb().size
				for from: float in [-half - 1.5, -half * 0.75, -half * 0.4, 0.0]:
					if along - from < 2.0:
						continue
					seen += 1
					var eye := _g(mid + way * from, 1.65)
					var clear := true
					for i in 7:
						for k in 3:
							var p := l.global_position + l.global_basis.x * size.x * (i / 6.0 - 0.5) * 0.96 + Vector3.UP * size.y * (k / 2.0 - 0.5) * 0.5
							p += (eye - p).normalized() * 0.03
							for m in meshes:
								if not m.intersect_segment(eye, p).is_empty():
									clear = false
					if not clear:
						hidden.append("%s from %.1f m" % [l.text, along - from])
		_check(hidden.is_empty() and seen > 0, "%s: its signs are clear from both ends (%d views) %s" % [name, seen, ", ".join(hidden)])


# --- Pictures -----------------------------------------------------------------------------

func _pictures(folder: String, only: String) -> void:
	root.get_node("DevTools").visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_player.set_physics_process(false)
	_player.set_process_unhandled_input(false)
	for n in root.find_children("*", "CanvasLayer", true, false):
		if not String(n.name).begins_with("Post"):
			(n as CanvasLayer).visible = false
	for n in root.find_children("*", "SpotLight3D", true, false):   # no flashlight: the halls as they're lit
		(n as SpotLight3D).light_cull_mask = 0
		(n as SpotLight3D).light_volumetric_fog_energy = 0.0
	var cam := Camera3D.new()
	cam.fov = 78.0
	_map.add_child(cam)
	cam.make_current()
	for name: String in _halls:
		if only != "" and not name.containsn(only):
			continue
		for key in ["walk", "walk2"]:
			if not _halls[name].has(key):
				continue
			var walk: Array = _halls[name][key]
			var n := walk.size()
			var tag := name + ("_b" if key == "walk2" else "")
			await _look(cam, folder, tag + "_in", walk[0], walk[1])
			await _look(cam, folder, tag + "_back", walk[n - 1], walk[n - 2])
			for i in range(1, n - 1):
				await _look(cam, folder, "%s_turn%d" % [tag, i], walk[i], walk[i + 1])
				await _look(cam, folder, "%s_turn%d_back" % [tag, i], walk[i], walk[i - 1])
			if n == 2:   # half way, at each wall
				var mid: Vector2 = (walk[0] + walk[1]) * 0.5
				var d: Vector2 = (walk[1] - walk[0]).normalized()
				var s := Vector2(d.y, -d.x)
				await _look(cam, folder, tag + "_right", mid - s * 1.2 - d * 1.5, mid + s * 1.6 + d * 0.6)
				await _look(cam, folder, tag + "_left", mid + s * 1.2 - d * 1.5, mid - s * 1.6 + d * 0.6)
	if only == "" or only == "plan":
		await _plan(cam, folder)


func _look(cam: Camera3D, folder: String, name: String, from: Vector2, to: Vector2) -> void:
	_player.global_position = _g(from) + (_g(from) - _g(to)).normalized() * 0.8   # the lamps near the player cast shadows
	cam.global_position = _g(from, 1.65)
	cam.look_at(_g(to, 1.55))
	for i in 40:
		await process_frame
	await _save(folder, name)


## The whole map from above, cut open below the ceilings.
func _plan(cam: Camera3D, folder: String) -> void:
	for n in _map.find_children("*", "FogVolume", true, false):
		(n as Node3D).visible = false
	for w: WorldEnvironment in _map.find_children("*", "WorldEnvironment", true, false):
		w.environment.volumetric_fog_enabled = false
		w.environment.fog_enabled = false
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.4, 0.3, 0.0)
	sun.light_energy = 1.2
	_map.add_child(sun)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	cam.near = 0.05
	cam.far = 60.0
	for v in [["plan", Vector2(0, 19), 126.0, 3.05], ["plan_halls_south", Vector2(0, 0), 46.0, 2.4], ["plan_halls_north", Vector2(0, 14), 46.0, 2.4],
			["plan_west", Vector2(-38, 8), 30.0, 2.4], ["plan_east", Vector2(38, 8), 30.0, 2.4]]:
		cam.size = v[2]
		cam.global_position = _g(v[1], v[3])
		for i in 30:
			await process_frame
		await _save(folder, v[0])


func _save(folder: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
