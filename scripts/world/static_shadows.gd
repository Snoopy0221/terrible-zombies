extends Node3D
## The same shadows for a fraction of the drawing. The nearest lamps draw their
## shadows afresh every frame (the player's own shadow moves in them), and each
## time they drew every wall and prop once per material. Shadows don't care about
## materials, so everything that never moves gets a stand-in here: the same
## shapes merged into a few plain meshes per part of the map, seen by lamps only.
## The real walls and props are drawn as before, they just don't cast.
##
## What stands indoors is on a layer of its own, which the moon skips: only the
## building itself and what's out by the garage can come between it and the light.

const INDOORS := 1 << 19       ## layer: what the moon can't reach
const OUTDOORS := 1 << 18      ## layer: the building, and what's out by the garage
const GARAGE_Z := 12.0         ## the moon only gets in past here (the garage and outside)
const CELL := 24.0             ## metres: one set of merged meshes per square this big
const COPIES := 12             ## a mesh used this often gets one stand-in, drawn many times over
const ROUGHLY := 0.11          ## metres a shadow's shape may be off

const ON := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

var _merged := {}              # [square, indoors, seen from both sides] -> [vertices, triangles]
var _plain := StandardMaterial3D.new()
var _plain_both := StandardMaterial3D.new()   # for what is seen from both sides


## Takes over the shadows of `walls` (the CSG root) and of everything under `props`.
func build(walls: CSGShape3D, props: Array[Node]) -> void:
	_plain_both.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_walls(walls)
	var copies := {}   # mesh -> the nodes that show it
	for root in props:
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh and mi.is_visible_in_tree() and mi.cast_shadow == ON and _can_merge(mi):
				copies.get_or_add(mi.mesh, []).append(mi)
	for mesh: Mesh in copies:
		if copies[mesh].size() >= COPIES:
			_add_copies(mesh, copies[mesh])
			continue
		for mi: MeshInstance3D in copies[mesh]:
			_add_prop(mi)
	for key: Array in _merged:
		var a: Array = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _merged[key][0]
		a[Mesh.ARRAY_INDEX] = _merged[key][1]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(0, _plain_both if key[2] else _plain)
		_show(mesh, Transform3D.IDENTITY, key[1])
	_merged.clear()


## Solid materials only: holes in leaves and glass need their textures.
func _can_merge(mi: MeshInstance3D) -> bool:
	if mi.material_override != null or mi.transparency > 0.0:
		return false
	for i in mi.mesh.get_surface_count():
		var m := mi.get_active_material(i)
		if m is BaseMaterial3D and (m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.grow
				or m.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or m.cull_mode == BaseMaterial3D.CULL_FRONT):
			return false
	return true


func _both_sides(m: Material) -> bool:
	return m is BaseMaterial3D and m.cull_mode == BaseMaterial3D.CULL_DISABLED


## Adds triangles to the merged mesh of the square `at` is in.
func _merge(vertices: PackedVector3Array, order: PackedInt32Array, at: Vector3, indoors: bool, both: bool) -> void:
	var key := [Vector2i(floori(at.x / CELL), floori(at.z / CELL)), indoors, both]
	if not _merged.has(key):
		_merged[key] = [PackedVector3Array(), PackedInt32Array()]
	var into: Array = _merged[key]
	var first: int = into[0].size()
	into[0].append_array(vertices)
	for i in order.size():
		order[i] += first
	into[1].append_array(order)


## A surface's triangles as vertex numbers, whether or not it stores them so.
func _order(a: Array) -> PackedInt32Array:
	if a[Mesh.ARRAY_INDEX]:
		return a[Mesh.ARRAY_INDEX]
	return PackedInt32Array(range(a[Mesh.ARRAY_VERTEX].size()))


## The simplest version of a surface that is still within ROUGHLY of its real shape: what a
## shadow shows of a chair's piping isn't worth drawing for every lamp.
func _simple(shape: Mesh, i: int, a: Array) -> PackedInt32Array:
	var best := PackedByteArray()
	var data := RenderingServer.mesh_get_surface(shape.get_rid(), i)
	for lod: Dictionary in data.get("lods", []):
		if lod.edge_length <= ROUGHLY:
			best = lod.index_data
	if best.is_empty():
		return _order(a)
	if data.vertex_count > 65535:
		return best.to_int32_array()
	var order := PackedInt32Array()
	order.resize(best.size() / 2)
	for k in order.size():
		order[k] = best.decode_u16(k * 2)
	return order


func _add_walls(walls: CSGShape3D) -> void:
	var built := walls.get_meshes()
	if built.size() < 2:
		return   # not built yet: it keeps its own shadows
	var mesh := built[1] as Mesh
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		if m is BaseMaterial3D and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue   # the unseen slopes under the stairs never cast
		var both := _both_sides(m)
		var a := mesh.surface_get_arrays(i)
		var v: PackedVector3Array = walls.global_transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var order := _order(a)
		var squares := {}   # the building is one mesh: share its triangles out by where they are
		for t in range(0, order.size(), 3):
			var middle := (v[order[t]] + v[order[t + 1]] + v[order[t + 2]]) / 3.0
			var square: Array = squares.get_or_add(Vector2i(floori(middle.x / CELL), floori(middle.z / CELL)), [middle, PackedVector3Array()])
			for k in 3:
				square[1].append(v[order[t + k]])
		for square: Array in squares.values():
			_merge(square[1], PackedInt32Array(range(square[1].size())), square[0], false, both)
	walls.cast_shadow = OFF


func _add_prop(mi: MeshInstance3D) -> void:
	var shape := mi.mesh
	if mi.skin and mi.get_node_or_null(mi.skeleton) is Skeleton3D:
		shape = mi.bake_mesh_from_current_skeleton_pose()   # the corpses, as they lie
	var middle := mi.global_transform * mi.get_aabb().get_center()
	for i in shape.get_surface_count():
		var a := shape.surface_get_arrays(i)
		_merge(mi.global_transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array), _simple(shape, i, a), middle,
				_is_indoors(mi, middle), _both_sides(mi.get_active_material(i)))
	mi.cast_shadow = OFF


## The slot machines: one merged mesh with its own simpler versions for far away.
func _add_copies(mesh: Mesh, nodes: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var both := false
	for i in mesh.get_surface_count():
		st.append_from(mesh, i, Transform3D.IDENTITY)
		both = both or _both_sides(mesh.surface_get_material(i))
	var simple := ImporterMesh.new()
	var arrays := st.commit_to_arrays()
	for i in range(Mesh.ARRAY_TANGENT, Mesh.ARRAY_INDEX):
		arrays[i] = null   # a shadow needs no colours
	simple.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, _plain_both if both else _plain)
	simple.generate_lods(60.0, 25.0, [])
	var merged := simple.get_mesh()
	for mi: MeshInstance3D in nodes:
		_show(merged, mi.global_transform, _is_indoors(mi, mi.global_position))
		mi.cast_shadow = OFF


func _show(mesh: Mesh, at: Transform3D, indoors: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.layers = INDOORS if indoors else (OUTDOORS | 1)
	add_child(mi)
	mi.global_transform = at


## Ceilings count as outdoors: most rooms have nothing else over them to keep the moon out.
func _is_indoors(mi: MeshInstance3D, at: Vector3) -> bool:
	return at.z < GARAGE_Z and not mi.name.contains("Ceiling")
