class_name EnergyWave
extends Node3D
## The Susie's shot, visuals only (Combat.energy_wave does the hitting): a
## train of soft cyan rings that pour out of the barrel. Each ring is born
## barrel-sized at the muzzle, travels down the aim line and eases open to the
## full wave size in the first stretch, then carries on at full size out to the
## wave's range, fading as it goes. A soft glow at the muzzle and streaks of
## shoved air go with it. Spawn one with EnergyWave.spawn(); it frees itself.

const COLOR := Color(0.3, 0.85, 1.0)
const START_RADIUS := 0.035     ## metres: a ring's size as it leaves the barrel
const BUILD_LENGTH := 3.0       ## metres from the muzzle to full size
const SPEED := 30.0             ## m/s each ring travels
const LAUNCH_TIME := 0.06       ## seconds a ring takes to get up to speed
const EMIT_TIME := 0.2          ## seconds the barrel keeps pouring out rings
const EMIT_INTERVAL := 0.02     ## seconds between rings
const RING_THICKNESS := 0.06    ## half-width of the soft band, fraction of the radius
const RING_SPIN := 2.5          ## rad/s each ring turns (keeps the ripple moving)
const WOBBLE := 0.0             ## ring shape ripple (fraction of the radius)
const STREAKS := 12
const STREAK_WIDTH := 0.01
const GLOW_SIZE := 0.07         ## metres across the muzzle flash
const GLOW_LIFE := 0.06

## Made once and kept: building them took 7 ms of every shot.
static var _ring_mesh: ArrayMesh
static var _glow_texture: GradientTexture2D
static var _streak_mesh: BoxMesh
static var _kept: Array[Material] = []   ## one of each kind, or the engine drops their shaders between shots

var _rings: Array = []       # [node, material, born]
var _streaks: Array = []     # [node, material, start, length]
var _glow: MeshInstance3D
var _glow_mat: StandardMaterial3D
var _radius := 1.0
var _length := 10.0
var _t := 0.0
var _emitted := 0
var _end := 0.0


static func spawn(parent: Node, origin: Vector3, direction: Vector3, length: float, radius: float) -> EnergyWave:
	var w := EnergyWave.new()
	parent.add_child(w)
	w.global_transform = Transform3D(Basis(Quaternion(Vector3.FORWARD, direction.normalized())), origin)
	w._build(length, radius)
	return w


func _build(length: float, radius: float) -> void:
	# The wave's local -Z is the aim direction; rings lie in the local XY plane.
	_length = length
	_radius = radius
	_make_shared()
	for i in STREAKS:
		var a := TAU * float(i) / STREAKS + 0.2
		var r := radius * 0.9
		var start := BUILD_LENGTH
		var span := (length - BUILD_LENGTH) * (0.6 + 0.4 * float((i * 7) % 5) / 4.0)
		var mat := _material(false)
		var m := MeshInstance3D.new()
		m.mesh = _streak_mesh
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = Vector3(cos(a) * r, sin(a) * r, -start)
		m.scale = Vector3(1.0, 1.0, 0.001)
		add_child(m)
		_streaks.append([m, mat, start, span])
	_add_glow()
	_end = EMIT_TIME + length / SPEED + LAUNCH_TIME + 0.05


## One ring of unit radius: a band that is bright in the middle and fades to
## nothing at both edges, so it reads as light, not a hard hoop.
static func _make_ring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 64
	var phase := randf() * TAU
	var clear := Color(1, 1, 1, 0)
	var solid := Color(1, 1, 1, 1)
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var r0 := 1.0 + WOBBLE * sin(a0 * 5.0 + phase)
		var r1 := 1.0 + WOBBLE * sin(a1 * 5.0 + phase)
		var d0 := Vector3(cos(a0), sin(a0), 0.0)
		var d1 := Vector3(cos(a1), sin(a1), 0.0)
		# inner edge -> middle -> outer edge: [point at a0, point at a1, colour]
		var loops := [
			[d0 * (r0 - RING_THICKNESS), d1 * (r1 - RING_THICKNESS), clear],
			[d0 * r0, d1 * r1, solid],
			[d0 * (r0 + RING_THICKNESS), d1 * (r1 + RING_THICKNESS), clear],
		]
		for j in 2:
			var a: Array = loops[j]
			var b: Array = loops[j + 1]
			for v in [[a[0], a[2]], [b[0], b[2]], [b[1], b[2]], [a[0], a[2]], [b[1], b[2]], [a[1], a[2]]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	return st.commit()


func _add_glow() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(GLOW_SIZE, GLOW_SIZE)
	_glow_mat = _glow_material()
	quad.material = _glow_mat
	_glow = MeshInstance3D.new()
	_glow.mesh = quad
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.position = Vector3(0.0, 0.0, -0.04)
	add_child(_glow)


func _emit_ring() -> void:
	var mat := _material()
	var m := MeshInstance3D.new()
	m.mesh = _ring_mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.rotation.z = randf() * TAU
	m.scale = Vector3(START_RADIUS, START_RADIUS, 1.0)
	add_child(m)
	_rings.append([m, mat, _t])


static func _make_shared() -> void:
	if not _kept.is_empty():
		return
	_ring_mesh = _make_ring_mesh()
	_streak_mesh = BoxMesh.new()
	_streak_mesh.size = Vector3(STREAK_WIDTH, STREAK_WIDTH, 1.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	_glow_texture = GradientTexture2D.new()
	_glow_texture.gradient = grad
	_glow_texture.fill = GradientTexture2D.FILL_RADIAL
	_glow_texture.fill_from = Vector2(0.5, 0.5)
	_glow_texture.fill_to = Vector2(1.0, 0.5)
	_glow_texture.width = 64
	_glow_texture.height = 64
	_kept = [_material(true), _material(false), _glow_material()]


## What EffectWarmup shows the engine at load: [mesh, material] of everything here.
static func samples() -> Array:
	_make_shared()
	return [[_ring_mesh, _kept[0]], [_streak_mesh, _kept[1]], [QuadMesh.new(), _kept[2]]]


static func _glow_material() -> StandardMaterial3D:
	var mat := _material(false)
	mat.albedo_texture = _glow_texture
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return mat


static func _material(vertex_colors := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = vertex_colors
	mat.albedo_color = Color(COLOR, 0.0)
	return mat


func _process(delta: float) -> void:
	_t += delta
	while _emitted * EMIT_INTERVAL <= minf(_t, EMIT_TIME):
		_emit_ring()
		_emitted += 1
	for e in _rings:
		var node := e[0] as MeshInstance3D
		if not node.visible:
			continue
		# Leaves the barrel slowly and speeds up to SPEED, so the rings visibly
		# pour out of the muzzle before they shoot away.
		var age: float = _t - float(e[2])
		var dist: float = SPEED * (age - LAUNCH_TIME * (1.0 - exp(-age / LAUNCH_TIME)))
		if dist > _length:
			node.visible = false
			continue
		# Eases open from barrel size to full size, fast at first.
		var x := clampf(dist / BUILD_LENGTH, 0.0, 1.0)
		var open := 1.0 - pow(1.0 - x, 2.0)
		var r := lerpf(START_RADIUS, _radius, open)
		node.position = Vector3(0.0, 0.0, -dist)
		node.scale = Vector3(r, r, 1.0)
		node.rotation.z += RING_SPIN * delta
		var fade_in := smoothstep(0.0, 0.08, dist)
		var fade_out := 1.0 - pow(dist / _length, 2.0)
		(e[1] as StandardMaterial3D).albedo_color = Color(COLOR, 0.85 * fade_in * fade_out)
	var front := maxf(_t - EMIT_INTERVAL, 0.0) * SPEED
	for e in _streaks:
		var node := e[0] as MeshInstance3D
		var start: float = e[2]
		var full: float = e[3]
		var shown := clampf(front - start, 0.0, full)
		node.scale.z = maxf(shown, 0.001)
		node.position.z = -(start + shown * 0.5)
		var fade := clampf((_t - (start + full) / SPEED) / 0.2, 0.0, 1.0)
		(e[1] as StandardMaterial3D).albedo_color = Color(COLOR, (1.0 - fade) * 0.25 * float(shown > 0.0))
	var g := clampf(_t / GLOW_LIFE, 0.0, 1.0)
	_glow_mat.albedo_color = Color(COLOR.lightened(0.4), (1.0 - g) * (1.0 - g))
	_glow.scale = Vector3.ONE * (0.7 + 0.6 * g)
	if _t >= _end:
		queue_free()
