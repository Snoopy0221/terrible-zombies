class_name Splat
extends MeshInstance3D
## A flat puddle (meatball sauce, acid) lying on a surface. It grows in quickly,
## holds, then fades out and frees itself. Purely visual: no collision.

const GROW_TIME := 0.12
const FADE_TIME := 1.0
const THICKNESS := 0.01
## Lifted off the surface so it doesn't z-fight with the floor.
const SURFACE_OFFSET := 0.015

## One of each kind of puddle material, kept: when the last one using a shader goes,
## the engine throws the shader away and the next puddle waits for it to be built again.
static var _kept: Array[Material] = []

var _material: StandardMaterial3D
var _age := 0.0
var _lifetime := 6.0
var _base_alpha := 0.9


## Spawns a puddle of the given radius at position, lying flat on the surface
## with the given normal. emission > 0 makes it glow (acid, hot sauce).
static func spawn(parent: Node, at: Vector3, normal: Vector3, radius: float, color: Color,
		lifetime: float, emission: float = 0.0) -> Splat:
	var splat := Splat.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = THICKNESS
	mesh.radial_segments = 24
	mesh.rings = 1
	splat.mesh = mesh
	splat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _kept.is_empty():
		samples()
	var mat := _make_material(color, emission)
	splat.material_override = mat
	splat._material = mat
	splat._lifetime = lifetime
	splat._base_alpha = color.a
	parent.add_child(splat)
	var n := normal.normalized() if normal != Vector3.ZERO else Vector3.UP
	var side := n.cross(Vector3.FORWARD if absf(n.dot(Vector3.FORWARD)) < 0.99 else Vector3.RIGHT).normalized()
	var fwd := side.cross(n).normalized()
	splat.global_transform = Transform3D(Basis(side, n, fwd), at + n * SURFACE_OFFSET)
	splat.rotate_object_local(Vector3.UP, randf() * TAU)
	splat.scale = Vector3(0.01, 1.0, 0.01)
	return splat


static func _make_material(color: Color, emission: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.15
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b)
		mat.emission_energy_multiplier = emission
	return mat


## What EffectWarmup shows the engine at load: [mesh, material] of everything here.
static func samples() -> Array:
	if _kept.is_empty():
		_kept = [_make_material(Color.RED, 0.0), _make_material(Color.RED, 1.0)]
	var puddle := CylinderMesh.new()
	return _kept.map(func(m: Material) -> Array: return [puddle, m])


func _process(delta: float) -> void:
	_age += delta
	var grow := clampf(_age / GROW_TIME, 0.0, 1.0)
	var s := ease(grow, 0.4)
	scale = Vector3(maxf(s, 0.01), 1.0, maxf(s, 0.01))
	var fade := clampf((_lifetime - _age) / FADE_TIME, 0.0, 1.0)
	_material.albedo_color.a = _base_alpha * fade
	if _age >= _lifetime:
		queue_free()
