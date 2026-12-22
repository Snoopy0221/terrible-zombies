class_name PackCamo
extends RefCounted
## The finish the Pack-a-Punch leaves on a gun: pack_camo.gdshader laid over
## every solid part of the model, keeping the gun's own materials underneath.
## Hands, glass, muzzle flashes and anything that glows are left alone.

const SHADER := preload("res://scripts/weapons/pack_camo.gdshader")

static var _finish: ShaderMaterial


## What EffectWarmup shows the engine at load.
static func samples() -> Array:
	return [[BoxMesh.new(), _shared_finish()]]


static func _shared_finish() -> ShaderMaterial:
	if _finish == null:
		_finish = ShaderMaterial.new()
		_finish.shader = SHADER
	return _finish


## Puts the finish on a gun (a GunView, the pistol, or a bare model), or takes it off.
static func apply(gun: Node3D, on: bool) -> void:
	if gun == null:
		return
	var model := gun.get_node_or_null("Model") as Node3D if gun is GunView else gun
	if model == null:
		return
	for part: MeshInstance3D in _parts(model):
		part.material_overlay = _shared_finish() if on else null
		if on:
			part.set_instance_shader_parameter(&"part_scale", _size_of(part, gun))


static func _parts(model: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var all := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		all.append(model)
	for mi: MeshInstance3D in all:
		if mi.mesh == null or FPHands.is_hand(mi) or mi.get_parent().name == "MuzzleFlash" \
				or _is_food(mi, model):
			continue
		var m := mi.get_active_material(0) as BaseMaterial3D
		if m and (m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
				or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED):
			continue
		out.append(mi)
	return out


## The Meat Slinger's ammo isn't part of the gun.
static func _is_food(part: Node, model: Node) -> bool:
	while part != model:
		if part.name.begins_with("HopperBall") or part.name in [&"HopperMeat", &"LoadedMeat"]:
			return true
		part = part.get_parent()
	return false


## The part's scale below the gun's own node, so it doesn't matter where the gun is.
static func _size_of(part: Node3D, gun: Node3D) -> Vector3:
	var b := Basis.IDENTITY
	var n: Node = part
	while n != gun and n is Node3D:
		b = (n as Node3D).basis * b
		n = n.get_parent()
	return b.get_scale()
