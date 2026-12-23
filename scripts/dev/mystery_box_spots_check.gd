extends SceneTree
## Checks the mystery box's spots in casino.tscn (BOX_SPOTS in build_casino_map.gd):
##   - thirteen of them, and the scene matches the builder's list;
##   - at each, the table and the player's side of it are clear (collision and
##     visible meshes), there's a floor and a wall behind, and the player can
##     walk there from the start;
##   - the start pick and the white-ball move only use the spots, and use all.
## With a folder after --, saves a screenshot of the box at each spot instead.
##   godot --path . --script res://scripts/dev/mystery_box_spots_check.gd [-- <shots dir>]

const COUNT := 13
const TABLE := AABB(Vector3(-1.3, 0.15, -0.575), Vector3(2.6, 1.9, 1.15))
const FRONT := AABB(Vector3(-1.1, 0.2, 0.65), Vector3(2.2, 1.7, 1.4))
const START := Vector3(0.0, 0.0, 32.25)

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _run() -> void:
	root.get_node("DevTools").ai_frozen = true
	var map := (load("res://scenes/casino.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(map)
	for i in 30:
		await physics_frame
	var rm := root.get_node("RoundManager")
	if rm.has_method("stop"):
		rm.stop()
	print("MYSTERY BOX SPOTS CHECK")
	# Untyped: naming the class here would compile it before the autoloads exist.
	var box: Variant = get_first_node_in_group("mystery_box")
	var spots: Array[Node3D] = box._spots()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		await _screenshots(box, spots, args[0])
		quit()
		return
	_check(spots.size() == COUNT, "%d spots" % spots.size())
	var builder: Script = load("res://scripts/dev/build_casino_map.gd")
	var listed: Array = builder.BOX_SPOTS
	for s in listed:
		var m := map.get_node_or_null("MysteryBoxSpots/" + s[0]) as Node3D
		var by: Vector2 = builder.shift_at(s[1], s[2])   # the list is on the plan; the rooms stand apart
		_check(m != null and m.global_position.distance_to(Vector3(s[1] + by.x, s[3], -s[2] - by.y)) < 0.01
				and m.global_basis.z.distance_to(Vector3(s[4].x, 0, -s[4].y)) < 0.01, "%s is where the builder puts it" % s[0])

	_check(box.spot_index() >= 0 and box.global_position.distance_to(spots[box.spot_index()].global_position) < 0.01,
			"the box starts on a spot")
	var starts := {}
	for i in 500:
		box._pick_start_spot()
		starts[box.spot_index()] = true
	_check(starts.size() == COUNT, "500 starts use %d spots" % starts.size())
	var moves := {}
	var stayed := 0
	for i in 2000:
		var from: int = box.spot_index()
		var r: Array = box.roll()
		if r[0]:
			moves[r[1]] = true
			stayed += int(r[1] == from)
			box.set_spot(r[1])
	_check(moves.size() == COUNT and stayed == 0, "white balls move it to %d spots, never the one it's on" % moves.size())

	box.global_position = Vector3(0, -50, 0)   # out of the way of the tests
	for i in 3:
		await physics_frame
	for s in spots:
		var bad := _problems(map, box, s.global_transform)
		_check(bad.is_empty(), "%s is clear and reachable %s" % [s.name, ", ".join(bad)])

	print("MYSTERY BOX SPOTS CHECK: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(0 if _failures == 0 else 1)


func _screenshots(box: Variant, spots: Array[Node3D], dir: String) -> void:
	var cam := Camera3D.new()
	cam.fov = 80.0
	root.add_child(cam)
	for i in spots.size():
		box.set_spot(i)
		cam.global_position = spots[i].global_transform * Vector3(1.4, 2.0, 3.6)
		cam.look_at(spots[i].global_transform * Vector3(0, 0.8, 0))
		cam.make_current()
		for f in 30:
			await process_frame
		root.get_texture().get_image().save_png(dir.path_join("%s.png" % spots[i].name))


func _problems(map: Node3D, box: Node3D, t: Transform3D) -> PackedStringArray:
	var out := PackedStringArray()
	var space := map.get_world_3d().direct_space_state
	var player := get_first_node_in_group("player")
	for zone: AABB in [TABLE, FRONT]:
		var q := PhysicsShapeQueryParameters3D.new()
		var shape := BoxShape3D.new()
		shape.size = zone.size
		q.shape = shape
		q.transform = t * Transform3D(Basis(), zone.get_center())
		for hit in space.intersect_shape(q, 4):
			out.append("hits %s" % hit.collider.name)
		var world := (t * zone).grow(-0.03)
		for m: MeshInstance3D in map.find_children("*", "MeshInstance3D", true, false):
			if m.mesh == null or box.is_ancestor_of(m) or player.is_ancestor_of(m):
				continue
			if world.intersects(m.global_transform * m.mesh.get_aabb()) and _mesh_in(m, world):
				out.append("%s in the way" % m.name)
	for x in [-1.2, 0.0, 1.2]:
		if not _ray(space, t * Vector3(x, 0.5, 0), t * Vector3(x, 0.5, -1.2)):
			out.append("no wall behind")
		if not _ray(space, t * Vector3(x, 1.0, 0.5), t * Vector3(x, -0.2, 0.5)):
			out.append("no floor")
	var front := t * Vector3(0, 0, 1.3)
	var nav := (map.get_node("NavigationRegion3D") as NavigationRegion3D).get_navigation_map()
	var path := NavigationServer3D.map_get_path(nav, START, front, true)
	if path.is_empty() or path[path.size() - 1].distance_to(front) > 0.6:
		out.append("can't be reached")
	return out


func _mesh_in(m: MeshInstance3D, world: AABB) -> bool:
	var f := m.mesh.get_faces()
	var x := m.global_transform
	for i in range(0, f.size(), 3):
		if world.intersects(AABB(x * f[i], Vector3.ZERO).expand(x * f[i + 1]).expand(x * f[i + 2])):
			return true
	return false


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b)).is_empty()
