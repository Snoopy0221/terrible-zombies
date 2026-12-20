class_name EnergyWave
extends Node3D
## The Susie's shot, visuals only (Combat.energy_wave does the hitting): cyan
## rings that build up fast from the muzzle to full size, then the same full-size
## ring repeated straight down the aim line out to the wave's range, with streaks
## of shoved air along it. Each ring flashes on as the wave front passes it and
## fades out. Spawn one with EnergyWave.spawn(); it frees itself.

const COLOR := Color(0.3, 0.85, 1.0)
const BUILD_SIZES := [0.15, 0.35, 0.6, 0.85]   ## build-up rings, fraction of the full radius
const BUILD_LENGTH := 0.9                    ## metres from the muzzle to the first full-size ring
const RING_SPACING := 1.4                    ## metres between full-size rings
const FRONT_SPEED := 45.0                    ## m/s the wave front travels
const RING_LIFE := 0.28                      ## seconds a ring stays after the front passes
const RING_THICKNESS := 0.035                ## fraction of the radius
const RING_GROW := 0.12                      ## rings widen this much (fraction) as they fade
const WOBBLE := 0.06                         ## ring shape ripple (fraction of the radius)
const STREAKS := 12
const STREAK_WIDTH := 0.012

var _rings: Array = []       # [node, material, distance]
var _streaks: Array = []     # [node, material, start, length]
var _t := 0.0
var _end := 0.0


static func spawn(parent: Node, origin: Vector3, direction: Vector3, length: float, radius: float) -> EnergyWave:
	var w := EnergyWave.new()
	parent.add_child(w)
	w.global_transform = Transform3D(Basis(Quaternion(Vector3.FORWARD, direction.normalized())), origin)
	w._build(length, radius)
	return w


func _build(length: float, radius: float) -> void:
	# The wave's local -Z is the aim direction; rings lie in the local XY plane.
	for i in BUILD_SIZES.size():
		var bd := BUILD_LENGTH * float(i + 1) / float(BUILD_SIZES.size() + 1)
		_add_ring(bd, radius * float(BUILD_SIZES[i]))
	var d := BUILD_LENGTH
	while d <= length:
		_add_ring(d, radius)
		d += RING_SPACING
	for i in STREAKS:
		var a := TAU * float(i) / STREAKS + 0.2
		var r := radius * 0.9
		var start := BUILD_LENGTH
		var span := (length - BUILD_LENGTH) * (0.6 + 0.4 * float((i * 7) % 5) / 4.0)
		var box := BoxMesh.new()
		box.size = Vector3(STREAK_WIDTH, STREAK_WIDTH, 1.0)
		var mat := _material()
		box.material = mat
		var m := MeshInstance3D.new()
		m.mesh = box
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = Vector3(cos(a) * r, sin(a) * r, -start)
		m.scale = Vector3(1.0, 1.0, 0.001)
		add_child(m)
		_streaks.append([m, mat, start, span])
	_end = length / FRONT_SPEED + RING_LIFE


func _add_ring(distance: float, radius: float) -> void:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 40
	var thick := maxf(radius * RING_THICKNESS, 0.006)
	# A flat ribbon facing the camera along the aim line: easier to see than a thin tube.
	var phase := randf() * TAU
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var r0 := radius * (1.0 + WOBBLE * sin(a0 * 5.0 + phase))
		var r1 := radius * (1.0 + WOBBLE * sin(a1 * 5.0 + phase))
		var p0i := Vector3(cos(a0), sin(a0), 0.0) * (r0 - thick)
		var p0o := Vector3(cos(a0), sin(a0), 0.0) * (r0 + thick)
		var p1i := Vector3(cos(a1), sin(a1), 0.0) * (r1 - thick)
		var p1o := Vector3(cos(a1), sin(a1), 0.0) * (r1 + thick)
		for v in [p0i, p0o, p1o, p0i, p1o, p1i]:
			st.add_vertex(v)
	st.commit(mesh)
	var mat := _material()
	mesh.surface_set_material(0, mat)
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = Vector3(0.0, 0.0, -distance)
	m.visible = false
	add_child(m)
	_rings.append([m, mat, distance])


func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(COLOR, 0.0)
	return mat


func _process(delta: float) -> void:
	_t += delta
	var front := _t * FRONT_SPEED
	for e in _rings:
		var age: float = _t - float(e[2]) / FRONT_SPEED
		var node := e[0] as MeshInstance3D
		node.visible = age >= 0.0
		if age < 0.0:
			continue
		var k := clampf(age / RING_LIFE, 0.0, 1.0)
		(e[1] as StandardMaterial3D).albedo_color = Color(COLOR, (1.0 - k) * 0.9)
		node.scale = Vector3.ONE * (1.0 + RING_GROW * k)
	for e in _streaks:
		var node := e[0] as MeshInstance3D
		var start: float = e[2]
		var full: float = e[3]
		var shown := clampf(front - start, 0.0, full)
		node.scale.z = maxf(shown, 0.001)
		node.position.z = -(start + shown * 0.5)
		var fade := clampf((_t - (start + full) / FRONT_SPEED) / RING_LIFE, 0.0, 1.0)
		(e[1] as StandardMaterial3D).albedo_color = Color(COLOR, (1.0 - fade) * 0.6 * float(shown > 0.0))
	if _t >= _end:
		queue_free()
