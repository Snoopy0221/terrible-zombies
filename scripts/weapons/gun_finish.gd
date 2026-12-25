extends RefCounted
## Gives the guns' plain colours a real finish (shaders/gun_finish.gdshader), by the name of
## the material each part was modelled with: steel, painted steel, polymer or wood. Glass,
## glowing parts, dots on the sights and food are left as they are.

enum Of { STEEL, PAINT, POLYMER, WOOD }

const BY_NAME := {
	"body": Of.STEEL, "metal": Of.STEEL, "steel": Of.STEEL, "mag": Of.STEEL, "trim": Of.STEEL,
	"dark": Of.POLYMER, "grip": Of.POLYMER, "polymer": Of.POLYMER, "rubber": Of.POLYMER,
	"wood": Of.WOOD, "paint": Of.PAINT, "panel": Of.PAINT, "edge": Of.STEEL,
}
const SHADER := preload("res://shaders/gun_finish.gdshader")
const COLOR := preload("res://assets/textures/surfaces/surface_color.png")
const SHAPE := preload("res://assets/textures/surfaces/surface_shape.png")
const PATCHES := preload("res://resources/materials/grime_mask.tres")

static var _made := {}   ## the plain material -> its finish


## What EffectWarmup shows the engine at load.
static func samples() -> Array:
	return [[BoxMesh.new(), _finish(StandardMaterial3D.new(), Of.STEEL)]]


## Finishes every part under `gun` that isn't yet. `names`: what its unnamed materials are.
static func apply(gun: Node3D) -> void:
	for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or FPHands.is_hand(mi):
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m == null or not _suits(m):
				continue
			mi.set_surface_override_material(s, _finish(m, _what(m)))
			if mi.mesh is BoxMesh:
				mi.set_instance_shader_parameter(&"box_half", (mi.mesh as BoxMesh).size * 0.5)


static func _suits(m: StandardMaterial3D) -> bool:
	return m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not m.emission_enabled \
			and m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and m.albedo_texture == null \
			and (m.resource_name == "" or BY_NAME.has(m.resource_name))


static func _what(m: StandardMaterial3D) -> Of:
	var of: Of = BY_NAME.get(m.resource_name, Of.STEEL if m.metallic >= 0.4 else Of.POLYMER)
	return Of.PAINT if of == Of.STEEL and m.metallic < 0.1 else of   # the Acid Spitter's yellow body


static func _finish(m: StandardMaterial3D, of: Of) -> ShaderMaterial:
	if _made.has(m):
		return _made[m]
	var f := ShaderMaterial.new()
	f.resource_name = m.resource_name
	f.shader = SHADER
	f.set_shader_parameter("surface_color", COLOR)
	f.set_shader_parameter("surface_shape", SHAPE)
	f.set_shader_parameter("grime_noise", PATCHES)
	f.set_shader_parameter("roughness", m.roughness)
	var set := {}
	match of:
		Of.STEEL:
			# Blued: darker than the bare metal that shows at the edges.
			var c := m.albedo_color
			set = {tint = c if c.v > 0.55 else Color(c.r * 1.05, c.g * 1.07, c.b * 1.13).lightened(0.05), metal = minf(m.metallic, 0.55),
				kind = 2, tile = Vector2(0.4, 0.4), relief = 0.18, detail = 0.3, wear = 0.85}
		Of.PAINT:
			set = {tint = m.albedo_color, metal = m.metallic * 0.4, kind = 0, tile = Vector2(0.3, 0.3), relief = 0.7,
				wear = 1.0, under = Color(0.42, 0.41, 0.4)}
		Of.POLYMER:
			set = {tint = (m.albedo_color * 1.25).lightened(0.03) if m.albedo_color.v < 0.3 else m.albedo_color, metal = 0.0, kind = 0, tile = Vector2(0.2, 0.2), relief = 0.4, stipple = 1.0,
				wear = 0.45, under = m.albedo_color.lerp(Color(0.6, 0.6, 0.6), 0.3), under_metal = 0.0,
				roughness = clampf(m.roughness, 0.5, 0.8)}
		Of.WOOD:
			set = {tint = m.albedo_color, metal = 0.0, kind = 1, tile = Vector2(0.34, 0.11), relief = 0.8, wear = 0.7,
				under = m.albedo_color.lerp(Color(0.85, 0.7, 0.5), 0.35), under_metal = 0.0, roughness = 0.42}
	for k: String in set:
		f.set_shader_parameter(k, set[k])
	_made[m] = f
	return f
