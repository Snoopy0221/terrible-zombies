class_name ZombieSkin
extends RefCounted
## What the dead look like up close: swaps a model's plain materials for dead skin, filthy torn
## cloth, matted hair and clouded eyes (shaders/zombie_*.gdshader), and its body, hair and gown for
## ones made to go with them: a jaw that opens, teeth, torn flesh inside the shoulders
## (assets/models/zombies/bodies). Each material is made once and shared by
## everyone who wears it; what makes one zombie differ from the next is set per mesh
## (`vary`, `dye`), so a crowd is still only a few materials.

const SKIN := preload("res://shaders/zombie_skin.gdshader")
const CLOTH := preload("res://shaders/zombie_cloth.gdshader")
const EYE := preload("res://shaders/zombie_eye.gdshader")
const HAIR_SHADER := preload("res://shaders/zombie_hair.gdshader")
const SKIN_DETAIL := preload("res://assets/textures/zombies/zombie_skin.png")
const FOLDS := preload("res://assets/textures/zombies/zombie_folds.png")
const WEAVE := preload("res://assets/textures/zombies/zombie_weave.png")
const STRANDS := preload("res://assets/textures/zombies/zombie_hair.png")

## Names of what is worn but isn't cloth.
const HARD := ["shoes", "hard_hat", "visor", "belt", "pearls", "button"]
const FRESH := 0.35    ## how far gone a corpse is, next to a zombie
const HAIR := Color(0.55, 0.50, 0.45)   ## matted: what a zombie's hair is multiplied by
const BODIES := "res://assets/models/zombies/bodies/"

static var _made := {}
static var _laid_out := {}   ## mesh -> the same with a texture layout, for those that came without
static var _made_for := {}   ## mesh name -> the one made to take its place, or null
static var _jawed := {}      ## skin -> the same with the jaw's bone, for the bodies


static func _static_init() -> void:   # all of them now, or the first zombie of each kind waits for its own
	for file in ResourceLoader.list_directory(BODIES):
		if file.ends_with(".res"):
			_instead(file.get_basename())


## Dresses a zombie's model. The same `who` gives the same looks (a torn-off arm's).
static func dress(model: Node, who: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = who
	var vary := Vector4(rng.randf(), rng.randf(), rng.randf(), rng.randf())
	var warm := rng.randf_range(-0.12, 0.12)
	var shade := rng.randf_range(0.68, 1.0)
	var dye := Color(shade * (1.0 + warm), shade, shade * (1.0 - warm))
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var plain := mi.mesh
		var ours_instead := _instead(String(mi.name))
		if ours_instead:
			mi.mesh = ours_instead
			if String(mi.name).ends_with("body"):
				mi.skin = _with_jaw(mi.skin)
		else:
			mi.mesh = _with_layout(plain)
		var ours := false
		for i in mi.mesh.get_surface_count():
			var m := of(plain.surface_get_material(i), String(mi.name), 1.0, Color.WHITE)
			mi.set_surface_override_material(i, m)
			ours = ours or m is ShaderMaterial
		if ours:
			mi.set_instance_shader_parameter("vary", vary)
			mi.set_instance_shader_parameter("dye", dye)


## The mesh made to take this one's place, if there is one.
static func _instead(mesh_name: String) -> Mesh:
	if not _made_for.has(mesh_name):
		var path := BODIES + mesh_name + ".res"
		_made_for[mesh_name] = load(path) if ResourceLoader.exists(path) else null
	return _made_for[mesh_name]


## The jaw's bone (ZombieRig adds it to the skeleton) comes after a body's others.
static func _with_jaw(skin: Skin) -> Skin:
	if not _jawed.has(skin):
		var s := skin.duplicate() as Skin
		for i in skin.get_bind_count():
			if skin.get_bind_name(i) == &"Head":
				s.add_named_bind("Jaw", Transform3D(Basis.IDENTITY, -ZombieRig.JAW_AT) * skin.get_bind_pose(i))
		_jawed[skin] = s
	return _jawed[skin]


## The hats have no texture layout, so scuffs and dirt had nowhere to go: wrap one round them.
static func _with_layout(mesh: Mesh) -> Mesh:
	if _laid_out.has(mesh):
		return _laid_out[mesh]
	var out: Mesh = mesh
	if not mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV and mesh.get_blend_shape_count() == 0:
		var wrapped := ArrayMesh.new()
		var middle := mesh.get_aabb().get_center()
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uvs := PackedVector2Array()
			var tangents := PackedFloat32Array()
			for k in points.size():   # flat, from above: no seam
				var p := points[k] - middle
				uvs.append(Vector2(p.x + p.y * 0.5, p.z + p.y * 0.5) * 0.9)
				var t := Vector3.RIGHT.slide(normals[k]).normalized()
				tangents.append_array([t.x, t.y, t.z, 1.0])
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_TANGENT] = tangents
			wrapped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
					mesh.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			wrapped.surface_set_material(i, mesh.surface_get_material(i))
		out = wrapped
	_laid_out[mesh] = out
	return out

## The dead version of one of the models' materials. `part` is the mesh's name, `rot` how far
## gone (1: a zombie), `tint` what its colours are multiplied by.
static func of(m: Material, part: String, rot: float, tint: Color) -> Material:
	var from := m as BaseMaterial3D
	if from == null:
		return m
	var key := [m, rot, tint]
	if not _made.has(key):
		_made[key] = _make(from, part, rot, tint)
	return _made[key]


static func _make(from: BaseMaterial3D, part: String, rot: float, tint: Color) -> Material:
	var s := ShaderMaterial.new()
	s.resource_name = from.resource_name
	if part.ends_with("low-poly") and rot == 1.0:
		s.shader = EYE
		s.set_shader_parameter("detail", SKIN_DETAIL)
		return s
	if part.ends_with("body"):
		s.shader = SKIN
		s.set_shader_parameter("albedo_tex", from.albedo_texture)
		s.set_shader_parameter("detail", SKIN_DETAIL)
		s.set_shader_parameter("tint", tint)
		s.set_shader_parameter("rot", rot)
		return s
	if rot == 1.0 and _instead(part) != null and from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		s.shader = HAIR_SHADER
		s.set_shader_parameter("albedo_tex", from.albedo_texture)
		s.set_shader_parameter("strands", STRANDS)
		s.set_shader_parameter("tint", tint * HAIR)
		return s
	if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:   # hair, brows, lashes, a corpse's eyes
		var d := from.duplicate() as BaseMaterial3D
		var c := tint * HAIR if rot == 1.0 else tint
		d.albedo_color = Color(from.albedo_color * c, from.albedo_color.a)
		return d
	s.shader = CLOTH
	s.set_shader_parameter("albedo_tex", from.albedo_texture)
	s.set_shader_parameter("normal_tex", from.normal_texture)
	s.set_shader_parameter("folds", FOLDS)
	s.set_shader_parameter("weave", WEAVE)
	s.set_shader_parameter("tint", from.albedo_color * tint)
	s.set_shader_parameter("roughness", from.roughness)
	s.set_shader_parameter("rot", rot)
	var hard := HARD.any(func(w: String) -> bool: return from.resource_name.contains(w))
	s.set_shader_parameter("cloth", 0.0 if hard else 1.0)
	return s
