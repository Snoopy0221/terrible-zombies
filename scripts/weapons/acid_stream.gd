class_name AcidStream
extends Node3D
## The Acid Spitter's continuous stream, built in code: a glowing tube (solid core
## plus translucent sheath) from the muzzle to the latest impact point, drooping
## in a slight arc, wobbling and pulsing once per shot. While it's on: a splash of
## droplets and rising vapor at the impact, sizzling puddles (Splat) and a green
## glow at the muzzle. On release the stream detaches from the nozzle, thins out
## and the nozzle drips. Purely visual: damage is the player's Combat.fire_ray.
##
## Owned by AcidSpitterView, which calls setup(), shot(), set_trigger(), update()
## and stop_now(). Every visible child is top_level (world space), so the gun's
## jitter doesn't drag the stream or the particles around.

# ---------------------------------------------------------------- look
const ACID_COLOR := Color(0.18, 0.95, 0.04)
const CORE_EMISSION := 2.0
const SHEATH_ALPHA := 0.28
const SHEATH_SCALE := 2.0          ## sheath radius / core radius
const VAPOR_COLOR := Color(0.72, 1.0, 0.62, 0.32)

# ---------------------------------------------------------------- stream shape (metres)
const STREAM_RADIUS := 0.011       ## core radius at the nozzle
const STREAM_SWELL := 0.006        ## extra radius mid-stream
const STREAM_RINGS := 12           ## tube segments along the stream
const STREAM_SIDES := 6
const JET_POINTS := (STREAM_RINGS + 1) * (STREAM_SIDES + 1)
const STREAM_LEAD := 0.45          ## arc control point along the barrel (fraction of length)
const STREAM_SAG := 0.06           ## droop at the middle (fraction of length)
const STREAM_WOBBLE := 0.012       ## sideways wander (fraction of length)
const STREAM_WOBBLE_SPEED := 7.0
const STREAM_PULSE := 0.22         ## radius pulse per shot, travelling down the stream
const STREAM_SPEED := 14.0         ## m/s the shot pulses travel
const STREAM_TAPER := 0.1          ## fraction of the stream that tapers at an open end
const STREAM_MIN_LENGTH := 0.2
const STREAM_GROW_TIME := 0.08     ## head reaches the target this fast after the first shot
const STREAM_FADE_TIME := 0.3      ## tail leaves the nozzle and thins out after release
const STREAM_RELEASE_THIN := 0.6
const STREAM_HOLD_TIME := 0.25     ## stream stays on this long after the latest shot
const TARGET_FOLLOW := 18.0        ## how fast the stream end follows new impact points

# ---------------------------------------------------------------- muzzle glow
const LIGHT_ENERGY := 1.6
const LIGHT_RANGE := 2.2
const LIGHT_FLICKER := 0.2
const LIGHT_FORWARD := 0.05

# ---------------------------------------------------------------- particles
const SPLASH_AMOUNT := 24
const SPLASH_LIFETIME := 0.45
const SPLASH_SIZE := 0.014
const SPLASH_SPREAD := 55.0
const SPLASH_SPEED := Vector2(1.2, 2.8)
const SPLASH_EMIT_RADIUS := 0.04
const VAPOR_AMOUNT := 10
const VAPOR_LIFETIME := 1.3
const VAPOR_SIZE := 0.16
const VAPOR_SPEED := Vector2(0.25, 0.55)
const VAPOR_LIFT := 0.3
const VAPOR_EMIT_RADIUS := 0.1
const DRIP_AMOUNT := 6
const DRIP_LIFETIME := 0.7
const DRIP_SIZE := 0.007
const DRIP_TIME := 0.35            ## nozzle drips this long after release
const GRAVITY := 9.8
## Cone spray: a messy fan of droplets around the main jet, as wide as the gun's current spread.
const SPRAY_AMOUNT := 140
const SPRAY_LIFETIME := 0.55
const SPRAY_SIZE := 0.015
const SPRAY_SPEED := Vector2(9.0, 15.0)
const SPRAY_EMIT_RADIUS := 0.03
const SPRAY_MIN_CONE := 4.0          ## degrees, even with no spread
const SPRAY_CONE_SCALE := 3.0        ## visual cone / gameplay spread (pellets bunch toward the middle; the mist fans wider)
## Fan of jets around the main stream (the visible cone).
const JET_COUNT := 6
const JET_RADIUS_SCALE := 0.6       ## outer jets are thinner than the main one
const JET_SWIRL := 1.3             ## rad/s the fan slowly turns
const JET_FLICKER := 9.0           ## how fast jets wander in and out of the cone edge
const JET_MIN_REACH := 0.45        ## jets land between this fraction and the full cone radius
const JET_MIN_LENGTH := 0.55       ## shortest broken-off jet, fraction of the stream
const MIST_ALPHA := 0.11
const MIST_FAR_ALPHA := 0.15       ## mist fades to this (fraction) at the spray's far edge
const MIST_SIDES := 16
const MIST_NOZZLE_RADIUS := 0.012
## Puddles land scattered across the cone, not just at the aim point.
const PUDDLE_SCATTER := 0.8          ## fraction of the cone radius at the target

# ---------------------------------------------------------------- puddles
const PUDDLE_INTERVAL := 0.12
const PUDDLE_MAX := 20
const PUDDLE_LIFETIME := 4.0
const PUDDLE_RADIUS := Vector2(0.12, 0.22)
const PUDDLE_ALPHA := 0.85
const PUDDLE_EMISSION := 1.5
const PUDDLE_DROP := 2.5           ## look this far down for a floor under a zombie / mid-air hit
const SURFACE_PROBE_BACK := 0.25   ## surface ray around the target, along the stream
const SURFACE_PROBE_AHEAD := 0.35

var _muzzle: Node3D
var _mesh: ArrayMesh
var _mesh_instance: MeshInstance3D
var _core_mat: StandardMaterial3D
var _sheath_mat: StandardMaterial3D
var _mist_mat: StandardMaterial3D
var _light: OmniLight3D
var _splash: CPUParticles3D
var _vapor: CPUParticles3D
var _drips: CPUParticles3D
var _spray: CPUParticles3D
var _cone := 0.0           # current spread, degrees

var _held := false
var _live := false         # stream exists (firing or fading after release)
var _age := 0.0            # seconds since the stream started
var _release_age := -1.0   # seconds since release; < 0 while firing
var _shot_age := 999.0
var _clock := 0.0
var _rate := 10.0
var _drip_left := 0.0
var _puddle_cooldown := 0.0
var _target := Vector3.ZERO
var _target_goal := Vector3.ZERO
var _normal := Vector3.UP
var _puddles: Array = []

# Reused every frame (no per-frame allocation).
var _ring_center := PackedVector3Array()
var _ring_side := PackedVector3Array()
var _ring_up := PackedVector3Array()
var _ring_radius := PackedFloat32Array()
# Every jet's tube goes into one core and one sheath surface: each point is worked
# out once and shared by the triangles round it (_tube_index, the same every frame).
var _core_points := PackedVector3Array()
var _core_normals := PackedVector3Array()
var _sheath_points := PackedVector3Array()
var _tube_index := PackedInt32Array()
var _jets := 0             # jets in them so far
var _cos := PackedFloat32Array()
var _sin := PackedFloat32Array()


func _ready() -> void:
	_ring_center.resize(STREAM_RINGS + 1)
	_ring_side.resize(STREAM_RINGS + 1)
	_ring_up.resize(STREAM_RINGS + 1)
	_ring_radius.resize(STREAM_RINGS + 1)
	_cos.resize(STREAM_SIDES + 1)
	_sin.resize(STREAM_SIDES + 1)
	for s in STREAM_SIDES + 1:
		var a := TAU * float(s) / float(STREAM_SIDES)
		_cos[s] = cos(a)
		_sin[s] = sin(a)

	var ring := STREAM_SIDES + 1
	var points := (JET_COUNT + 1) * JET_POINTS
	_core_points.resize(points)
	_core_normals.resize(points)
	_sheath_points.resize(points)
	for j in JET_COUNT + 1:
		for i in STREAM_RINGS:
			for s in STREAM_SIDES:
				var a := j * JET_POINTS + i * ring + s
				_tube_index.append_array([a, a + ring, a + ring + 1, a, a + ring + 1, a + 1])

	var mats := _materials()
	_core_mat = mats[0]
	_sheath_mat = mats[1]
	_mist_mat = mats[2]

	_mesh = ArrayMesh.new()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "Stream"
	_mesh_instance.top_level = true
	_mesh_instance.mesh = _mesh
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_instance)
	_mesh_instance.global_transform = Transform3D.IDENTITY

	_light = OmniLight3D.new()
	_light.name = "MuzzleGlow"
	_light.top_level = true
	_light.light_color = ACID_COLOR
	_light.omni_range = LIGHT_RANGE
	_light.light_energy = LIGHT_ENERGY
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)

	_splash = _make_particles("Splash", SPLASH_AMOUNT, SPLASH_LIFETIME,
			_drop_mesh(SPLASH_SIZE, SPLASH_SIZE * 2.0, ACID_COLOR))
	_splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_splash.emission_sphere_radius = SPLASH_EMIT_RADIUS
	_splash.direction = Vector3.UP
	_splash.spread = SPLASH_SPREAD
	_splash.initial_velocity_min = SPLASH_SPEED.x
	_splash.initial_velocity_max = SPLASH_SPEED.y
	_splash.gravity = Vector3(0.0, -GRAVITY, 0.0)
	_splash.scale_amount_min = 0.5
	_splash.scale_amount_max = 1.3
	_splash.color_ramp = _fade_ramp(Color(ACID_COLOR.r, ACID_COLOR.g, ACID_COLOR.b, 1.0))

	var vapor_mat := StandardMaterial3D.new()
	vapor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vapor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vapor_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	vapor_mat.vertex_color_use_as_albedo = true
	vapor_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(VAPOR_SIZE, VAPOR_SIZE)
	quad.material = vapor_mat
	_vapor = _make_particles("Vapor", VAPOR_AMOUNT, VAPOR_LIFETIME, quad)
	_vapor.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_vapor.emission_sphere_radius = VAPOR_EMIT_RADIUS
	_vapor.direction = Vector3.UP
	_vapor.spread = 25.0
	_vapor.initial_velocity_min = VAPOR_SPEED.x
	_vapor.initial_velocity_max = VAPOR_SPEED.y
	_vapor.gravity = Vector3(0.0, VAPOR_LIFT, 0.0)
	_vapor.damping_min = 0.2
	_vapor.damping_max = 0.5
	_vapor.scale_amount_min = 0.8
	_vapor.scale_amount_max = 1.4
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	_vapor.scale_amount_curve = grow
	_vapor.color_ramp = _fade_ramp(VAPOR_COLOR)

	_drips = _make_particles("Drips", DRIP_AMOUNT, DRIP_LIFETIME,
			_drop_mesh(DRIP_SIZE, DRIP_SIZE * 4.0, ACID_COLOR))
	_drips.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_drips.emission_sphere_radius = DRIP_SIZE
	_drips.direction = Vector3.DOWN
	_drips.spread = 8.0
	_drips.initial_velocity_min = 0.05
	_drips.initial_velocity_max = 0.3
	_drips.gravity = Vector3(0.0, -GRAVITY, 0.0)

	_spray = _make_particles("Spray", SPRAY_AMOUNT, SPRAY_LIFETIME,
			_drop_mesh(SPRAY_SIZE, SPRAY_SIZE * 3.0, ACID_COLOR))
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_spray.emission_sphere_radius = SPRAY_EMIT_RADIUS
	_spray.direction = Vector3.FORWARD
	_spray.spread = SPRAY_MIN_CONE
	_spray.initial_velocity_min = SPRAY_SPEED.x
	_spray.initial_velocity_max = SPRAY_SPEED.y
	_spray.gravity = Vector3(0.0, -GRAVITY, 0.0)
	_spray.scale_amount_min = 0.6
	_spray.scale_amount_max = 1.6
	_spray.particle_flag_align_y = true
	_spray.color_ramp = _fade_ramp(Color(ACID_COLOR.r, ACID_COLOR.g, ACID_COLOR.b, 1.0))


## The stream's own three: the core, the sheath round it and the mist.
static func _materials() -> Array[StandardMaterial3D]:
	var core := StandardMaterial3D.new()
	core.albedo_color = ACID_COLOR
	core.roughness = 0.15
	core.emission_enabled = true
	core.emission = ACID_COLOR
	core.emission_energy_multiplier = CORE_EMISSION
	core.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sheath := StandardMaterial3D.new()
	sheath.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sheath.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sheath.albedo_color = Color(ACID_COLOR.r, ACID_COLOR.g, ACID_COLOR.b, SHEATH_ALPHA)
	sheath.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mist := StandardMaterial3D.new()
	mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mist.albedo_color = Color(ACID_COLOR.r, ACID_COLOR.g, ACID_COLOR.b, MIST_ALPHA)
	mist.cull_mode = BaseMaterial3D.CULL_DISABLED
	mist.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mist.vertex_color_use_as_albedo = true
	return [core, sheath, mist]


## What EffectWarmup shows the engine at load: [mesh, material] of the stream, whose
## mesh is empty until the first shot (a 170 ms freeze, the first time ever on a PC). The
## droplets are there already.
static func samples() -> Array:
	var out := []
	var mats := _materials()
	for i in 3:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
		if i == 0:
			arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
		if i < 2:
			arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
		else:
			arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.append([mesh, mats[i]])
	return out


func setup(muzzle: Node3D) -> void:
	_muzzle = muzzle


func set_trigger(held: bool) -> void:
	_held = held


## The gun's current spread in degrees (widens as the bloom builds).
func set_cone(degrees: float) -> void:
	_cone = degrees


## One shot arrived (physics frame): find the surface for the splash and puddles.
func shot(target_point: Vector3, rate: float) -> void:
	_rate = rate
	_shot_age = 0.0
	var from := _muzzle_position()
	var span := target_point - from
	var dir := span.normalized() if span.length_squared() > 0.0001 else -global_basis.z
	var impact := target_point
	var normal := -dir
	var puddle_at := Vector3.ZERO
	var puddle_normal := Vector3.UP
	var has_puddle := false
	if is_inside_tree():
		var space := get_world_3d().direct_space_state
		var hit := _ray(space, target_point - dir * SURFACE_PROBE_BACK,
				target_point + dir * SURFACE_PROBE_AHEAD)
		if not hit.is_empty():
			impact = hit.position
			normal = hit.normal
			puddle_at = impact
			puddle_normal = normal
			has_puddle = true
		else:
			# Hit a zombie or nothing: the acid runs down to the floor below.
			var down := _ray(space, target_point, target_point + Vector3.DOWN * PUDDLE_DROP)
			if not down.is_empty():
				puddle_at = down.position
				puddle_normal = down.normal
				has_puddle = true
	_target_goal = impact
	_normal = normal
	if not _live or _release_age >= 0.0:
		_live = true
		_age = 0.0
		_release_age = -1.0
		_target = impact
	if has_puddle and _puddle_cooldown <= 0.0:
		_puddle_cooldown = PUDDLE_INTERVAL
		var radius := span.length() * tan(deg_to_rad(_cone)) * PUDDLE_SCATTER
		var flat := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).limit_length(1.0)
		puddle_at += flat * radius
		_spawn_puddle(puddle_at, puddle_normal)


## Every frame, after the gun is posed. gun_forward = the barrel direction.
func update(delta: float, gun_forward: Vector3) -> void:
	_clock += delta
	_shot_age += delta
	_puddle_cooldown -= delta
	_drip_left -= delta
	if _live:
		if _held and _shot_age < STREAM_HOLD_TIME:
			_release_age = -1.0
			_age += delta
		else:
			if _release_age < 0.0:
				_release_age = 0.0
				_drip_left = DRIP_TIME
			_release_age += delta
			if _release_age >= STREAM_FADE_TIME:
				_live = false
	_target = _target.lerp(_target_goal, 1.0 - exp(-delta * TARGET_FOLLOW))

	var firing := _live and _release_age < 0.0
	_set_emitting(_splash, firing)
	_set_emitting(_vapor, firing)
	if firing:
		_splash.global_transform = Transform3D(_basis_with_up(_normal), _target)
		_vapor.global_position = _target
	var muzzle_pos := _muzzle_position()
	_drips.global_position = muzzle_pos
	_set_emitting(_spray, firing)
	if firing:
		var aim_dir := (_target - muzzle_pos).normalized() if (_target - muzzle_pos).length_squared() > 0.01 else gun_forward
		_spray.global_transform = Transform3D(Basis.looking_at(aim_dir, Vector3.UP if absf(aim_dir.y) < 0.99 else Vector3.FORWARD), muzzle_pos)
		_spray.spread = maxf(_cone * SPRAY_CONE_SCALE, SPRAY_MIN_CONE)
	_set_emitting(_drips, _drip_left > 0.0)

	_light.visible = _live
	if _live:
		var fade := 1.0 - clampf(_release_age / STREAM_FADE_TIME, 0.0, 1.0) if _release_age >= 0.0 else 1.0
		_light.global_position = muzzle_pos + gun_forward * LIGHT_FORWARD
		_light.light_energy = LIGHT_ENERGY * fade * (1.0 + LIGHT_FLICKER * sin(TAU * _rate * _age))
	_rebuild(muzzle_pos, gun_forward)


## Everything off at once (holster).
func stop_now() -> void:
	_held = false
	_live = false
	_release_age = -1.0
	_drip_left = 0.0
	_set_emitting(_splash, false)
	_set_emitting(_vapor, false)
	_set_emitting(_spray, false)
	_set_emitting(_drips, false)
	_light.visible = false
	if _mesh.get_surface_count() > 0:
		_mesh.clear_surfaces()


# ---------------------------------------------------------------- stream mesh
func _rebuild(p0: Vector3, forward: Vector3) -> void:
	if _mesh.get_surface_count() > 0:
		_mesh.clear_surfaces()
	if not _live:
		return
	var span := _target - p0
	var length := span.length()
	if length < STREAM_MIN_LENGTH:
		return
	var u1 := clampf(_age / STREAM_GROW_TIME, 0.0, 1.0)
	var fade := clampf(_release_age / STREAM_FADE_TIME, 0.0, 1.0) if _release_age >= 0.0 else 0.0
	var u0 := fade
	if u1 - u0 < 0.01:
		return
	var thin := 1.0 - fade * STREAM_RELEASE_THIN
	var dir := span / length
	var fwd := forward.normalized() if forward.length_squared() > 0.0001 else dir
	var cone_basis := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	var side := cone_basis.x
	var up := cone_basis.y
	# How wide the spray is where it lands: follows the gun's spread, so it blooms.
	var spread := length * tan(deg_to_rad(maxf(_cone * SPRAY_CONE_SCALE, SPRAY_MIN_CONE)))
	# Main jet down the middle, then a messy fan of thinner jets around it that
	# swirl, flicker in and out and break off at different lengths.
	_jets = 0
	_build_jet(p0, fwd, _target, length, u0, u1, thin, fade, 1.0, 0.0)
	for j in JET_COUNT:
		var fj := float(j)
		var a := TAU * fj / float(JET_COUNT) + _clock * JET_SWIRL + sin(_clock * 3.1 + fj * 1.7) * 0.5
		var reach := lerpf(JET_MIN_REACH, 1.0, 0.5 + 0.5 * sin(_clock * JET_FLICKER + fj * 2.3))
		var end := _target + (side * cos(a) + up * sin(a)) * spread * reach
		var ju1 := minf(u1, lerpf(JET_MIN_LENGTH, 1.0, 0.5 + 0.5 * sin(_clock * 5.3 + fj * 1.1)))
		if ju1 - u0 > 0.02:
			_build_jet(p0, fwd, end, length, u0, ju1, thin, fade, JET_RADIUS_SCALE, fj * 1.9)
	_add_tubes()
	_add_mist_cone(p0, dir, side, up, length * u1, spread * u1, thin)


## One acid jet: a tube along a sagging curve from the nozzle to `end`.
func _build_jet(p0: Vector3, fwd: Vector3, end: Vector3, length: float, u0: float, u1: float,
		thin: float, fade: float, radius_scale: float, phase: float) -> void:
	var dir := (end - p0).normalized()
	var p1 := p0 + fwd * (length * STREAM_LEAD) + Vector3.DOWN * (length * STREAM_SAG)
	var lateral := dir.cross(Vector3.UP)
	lateral = lateral.normalized() if lateral.length_squared() > 0.0001 else Vector3.RIGHT
	var travel := length / STREAM_SPEED
	for i in STREAM_RINGS + 1:
		var u := lerpf(u0, u1, float(i) / float(STREAM_RINGS))
		var bell := sin(PI * u)
		var wob := (sin(_clock * STREAM_WOBBLE_SPEED - u * 5.0 + phase)
				+ 0.6 * sin(_clock * STREAM_WOBBLE_SPEED * 2.3 + u * 3.0 + phase)) * STREAM_WOBBLE * length * bell
		_ring_center[i] = _bezier(p0, p1, end, u) + lateral * wob
		var tangent := _bezier_tangent(p0, p1, end, u)
		var s := tangent.cross(Vector3.UP)
		s = s.normalized() if s.length_squared() > 0.000001 else Vector3.RIGHT
		_ring_side[i] = s
		_ring_up[i] = s.cross(tangent).normalized()
		var r := (STREAM_RADIUS + STREAM_SWELL * sin(u * PI * 0.8)) * thin * radius_scale
		r *= 1.0 + STREAM_PULSE * sin(TAU * _rate * (_age - u * travel) + phase)
		if fade > 0.0:
			r *= lerpf(0.2, 1.0, smoothstep(0.0, STREAM_TAPER, u - u0))
		r *= lerpf(0.15, 1.0, smoothstep(0.0, STREAM_TAPER, u1 - u))  # broken-off tip
		_ring_radius[i] = r
	var at := _jets * JET_POINTS
	for i in STREAM_RINGS + 1:
		var center := _ring_center[i]
		var side := _ring_side[i]
		var up := _ring_up[i]
		var r := _ring_radius[i]
		for s in STREAM_SIDES + 1:
			var n := side * _cos[s] + up * _sin[s]
			_core_normals[at] = n
			n *= r
			_core_points[at] = center + n
			_sheath_points[at] = center + n * SHEATH_SCALE
			at += 1
	_jets += 1


## A faint glowing cone of acid mist from the nozzle out to the spray's edge.
func _add_mist_cone(p0: Vector3, dir: Vector3, side: Vector3, up: Vector3, reach: float,
		radius: float, thin: float) -> void:
	if reach < STREAM_MIN_LENGTH or radius <= 0.0:
		return
	_mist_mat.albedo_color.a = MIST_ALPHA * thin
	var tip := p0 + dir * reach
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var near := Color(1.0, 1.0, 1.0, 1.0)
	var far := Color(1.0, 1.0, 1.0, MIST_FAR_ALPHA)
	for s in MIST_SIDES:
		var a0 := TAU * float(s) / float(MIST_SIDES)
		var a1 := TAU * float(s + 1) / float(MIST_SIDES)
		var e0 := side * cos(a0) + up * sin(a0)
		var e1 := side * cos(a1) + up * sin(a1)
		var n0 := p0 + e0 * MIST_NOZZLE_RADIUS
		var n1 := p0 + e1 * MIST_NOZZLE_RADIUS
		var f0 := tip + e0 * radius
		var f1 := tip + e1 * radius
		points.append_array([n0, f0, f1, n0, f1, n1])
		colors.append_array([near, far, far, near, far, near])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.surface_set_material(_mesh.get_surface_count() - 1, _mist_mat)


func _add_tubes() -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _core_points.slice(0, _jets * JET_POINTS)
	arrays[Mesh.ARRAY_NORMAL] = _core_normals.slice(0, _jets * JET_POINTS)
	arrays[Mesh.ARRAY_INDEX] = _tube_index.slice(0, _jets * STREAM_RINGS * STREAM_SIDES * 6)
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.surface_set_material(0, _core_mat)
	arrays[Mesh.ARRAY_VERTEX] = _sheath_points.slice(0, _jets * JET_POINTS)
	arrays[Mesh.ARRAY_NORMAL] = null   # it isn't lit
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.surface_set_material(1, _sheath_mat)


static func _bezier(p0: Vector3, p1: Vector3, p2: Vector3, u: float) -> Vector3:
	var v := 1.0 - u
	return p0 * (v * v) + p1 * (2.0 * v * u) + p2 * (u * u)


static func _bezier_tangent(p0: Vector3, p1: Vector3, p2: Vector3, u: float) -> Vector3:
	return (p1 - p0) * (2.0 * (1.0 - u)) + (p2 - p1) * (2.0 * u)


# ---------------------------------------------------------------- helpers
func _muzzle_position() -> Vector3:
	return _muzzle.global_position if _muzzle != null else global_position


func _spawn_puddle(at: Vector3, normal: Vector3) -> void:
	var parent := get_tree().current_scene
	if parent == null:
		return
	for i in range(_puddles.size() - 1, -1, -1):
		if not is_instance_valid(_puddles[i]):
			_puddles.remove_at(i)
	while _puddles.size() >= PUDDLE_MAX:
		var oldest: Node = _puddles.pop_front()
		oldest.queue_free()
	var color := Color(ACID_COLOR.r, ACID_COLOR.g, ACID_COLOR.b, PUDDLE_ALPHA)
	var splat := Splat.spawn(parent, at, normal, randf_range(PUDDLE_RADIUS.x, PUDDLE_RADIUS.y),
			color, PUDDLE_LIFETIME, PUDDLE_EMISSION)
	_puddles.append(splat)


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, Combat.LAYER_WORLD)
	return space.intersect_ray(query)


func _make_particles(node_name: String, amount: int, lifetime: float, mesh: Mesh) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = node_name
	p.top_level = true
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.mesh = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## A small glowing droplet whose alpha follows the particle colour ramp.
static func _drop_mesh(radius: float, height: float, color: Color) -> SphereMesh:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.15
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = CORE_EMISSION
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = mat
	return mesh


static func _fade_ramp(color: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, color)
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	return g


static func _set_emitting(p: CPUParticles3D, on: bool) -> void:
	if p != null and p.emitting != on:
		p.emitting = on


static func _basis_with_up(up: Vector3) -> Basis:
	var y := up.normalized() if up.length_squared() > 0.0001 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.99 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)
