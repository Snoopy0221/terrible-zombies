class_name Meatball
extends Node3D
## The Meat Slinger's projectile: a spinning meatball that arcs under gravity,
## drips sauce, and bursts on impact (or when it runs out of range), hitting
## everything within WeaponDef.blast_radius through Combat.apply_hit().
## Built entirely in code; spawn one with Meatball.launch().
##
## Gameplay numbers (damage, impulse, speed, gravity, range, blast radius and
## falloff, noise) come from the WeaponDef and Config. The constants below are
## visuals only, plus the upward lift that makes blasts throw bodies up.

# --- Look -----------------------------------------------------------------
const RADIUS := 0.09
const LUMP_COUNT := 6
const LUMP_RADIUS := 0.035
const SPIN_SPEED := 14.0                       # rad/s
const MEAT_COLOR := Color(0.33, 0.12, 0.07)
const MEAT_DARK_COLOR := Color(0.22, 0.07, 0.04)
## Butcher Classic marinara, darkened and saturated so it reads as sauce.
const SAUCE_COLOR := Color(0.34, 0.015, 0.006)
const SAUCE_DOME_COLOR := Color(0.42, 0.02, 0.008, 0.35)

# --- Sauce trail ------------------------------------------------------------
const TRAIL_AMOUNT := 24
const TRAIL_LIFETIME := 0.5
const TRAIL_DROP_RADIUS := 0.018

# --- Burst ------------------------------------------------------------------
## The burst centre is lifted off the surface it hit, so the blast and
## line-of-sight checks don't start inside a wall or the floor.
const BURST_SURFACE_OFFSET := 0.1
## Blast direction gets this much extra "up" before normalising, so bodies fly.
const BLAST_UPWARD_LIFT := 0.35
const MAX_BLAST_RESULTS := 128
const DROPLET_AMOUNT := 70
const DROPLET_LIFETIME := 0.9
const DROPLET_RADIUS := 0.03
const DROPLET_SPEED_MIN := 2.5
const DROPLET_SPEED_MAX := 7.0
const CHUNK_AMOUNT := 10
const CHUNK_LIFETIME := 1.2
const CHUNK_SIZE := 0.05
const CHUNK_SPEED_MIN := 2.5
const CHUNK_SPEED_MAX := 5.5
const DOME_START_FRACTION := 0.2              # dome starts at this fraction of the blast radius
const DOME_GROW_TIME := 0.22
const DOME_FADE_TIME := 0.4
const PUDDLE_RADIUS_SCALE := 1.05             # puddle radius = blast radius * this
const PUDDLE_LIFETIME := 8.0
const PUDDLE_ALPHA := 0.92
const EDGE_SPLATS := 5
const EDGE_SPLAT_DISTANCE_MIN := 1.0          # x blast radius from the centre
const EDGE_SPLAT_DISTANCE_MAX := 1.5
const EDGE_SPLAT_RADIUS_MIN := 0.08           # x blast radius
const EDGE_SPLAT_RADIUS_MAX := 0.18
const GROUND_PROBE_UP := 0.3                  # puddle ray starts this far above the burst...
const GROUND_PROBE_DOWN := 1.5                # ...and reaches this far below it (plus the radius)

## The meshes and materials never change, so every ball shares them. Kept between
## shots too: when the last material using a shader goes, the engine throws the
## shader away and the next shot waits for it to be built again.
static var _core_mesh: SphereMesh
static var _lump_meshes: Array[SphereMesh] = []   ## dark, meat
static var _trail_mesh: SphereMesh
static var _droplet_mesh: SphereMesh
static var _chunk_mesh: BoxMesh
static var _dome_mesh: SphereMesh
static var _dome_sample: StandardMaterial3D

var _weapon: WeaponDef
var _attacker: Node
var _exclude: Array[RID] = []
var _velocity := Vector3.ZERO
var _age := 0.0
var _fuse := 3.0
var _burst_done := false
var _spin_axis := Vector3.RIGHT
var _body: Node3D
var _trail: CPUParticles3D


## Fires a meatball from `from` with the given velocity. exclude: RIDs the ball
## passes through (the shooter).
static func launch(parent: Node, from: Vector3, velocity: Vector3, weapon: WeaponDef,
		attacker: Node, exclude: Array[RID]) -> Meatball:
	var ball := Meatball.new()
	ball._weapon = weapon
	ball._attacker = attacker
	ball._exclude.assign(exclude)
	ball._velocity = velocity
	# Bursts when it would have flown max_range at launch speed.
	ball._fuse = weapon.max_range / maxf(weapon.projectile_speed, 0.01)
	ball._spin_axis = velocity.cross(Vector3.UP).normalized()
	if ball._spin_axis == Vector3.ZERO:
		ball._spin_axis = Vector3.RIGHT
	ball._build()
	parent.add_child(ball)
	ball.global_position = from
	ball._trail.emitting = true
	return ball


func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	_make_shared()
	var core := MeshInstance3D.new()
	core.mesh = _core_mesh
	_body.add_child(core)
	# Lumps: smaller dark blobs poking out of the surface, so it reads as minced meat.
	for i in LUMP_COUNT:
		var lump := MeshInstance3D.new()
		lump.mesh = _lump_meshes[i % 2]
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
		if dir.length_squared() < 0.01:
			dir = Vector3.UP
		lump.position = dir.normalized() * RADIUS * 0.8
		_body.add_child(lump)

	_trail = CPUParticles3D.new()
	_trail.emitting = false
	_trail.local_coords = false
	_trail.amount = TRAIL_AMOUNT
	_trail.lifetime = TRAIL_LIFETIME
	_trail.mesh = _trail_mesh
	_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_trail.emission_sphere_radius = RADIUS * 0.6
	_trail.direction = Vector3.UP
	_trail.spread = 180.0
	_trail.initial_velocity_min = 0.2
	_trail.initial_velocity_max = 0.8
	_trail.scale_amount_min = 0.5
	_trail.scale_amount_max = 1.3
	add_child(_trail)


func _physics_process(delta: float) -> void:
	if _burst_done:
		return
	_age += delta
	var from := global_position
	_velocity += Vector3.DOWN * _weapon.projectile_gravity * delta
	var to := from + _velocity * delta
	var query := PhysicsRayQueryParameters3D.create(from, to, Combat.MASK_ATTACK, _exclude)
	query.collide_with_areas = true
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if not result.is_empty():
		var hit_pos: Vector3 = result.position
		var hit_normal: Vector3 = result.normal
		global_position = hit_pos
		_burst(hit_pos, hit_normal)
		return
	global_position = to
	if _age >= _fuse:
		_burst(to, -_velocity.normalized())


func _process(delta: float) -> void:
	if _body != null and _body.visible:
		_body.rotate(_spin_axis, SPIN_SPEED * delta)


# --- Burst ------------------------------------------------------------------

func _burst(at: Vector3, normal: Vector3) -> void:
	if _burst_done:
		return
	_burst_done = true
	var n := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var center := at + n * BURST_SURFACE_OFFSET
	_apply_blast(center)
	Events.noise_emitted.emit(center, _weapon.noise_radius, _attacker)
	_spawn_burst_fx(center, n)
	# Hide the ball but let the trail's last drops finish falling, then go.
	_body.visible = false
	_trail.emitting = false
	get_tree().create_timer(TRAIL_LIFETIME).timeout.connect(queue_free)


## Hits every zombie / damageable thing / loose prop inside the blast radius.
## Zombies are hit once, on their nearest region; damage and impulse fall off
## from the centre to weapon.blast_edge_fraction at the edge.
func _apply_blast(center: Vector3) -> void:
	var radius := _weapon.blast_radius
	if radius <= 0.0:
		return
	var space := get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = Combat.LAYER_HITBOX | Combat.LAYER_RAGDOLL | Combat.LAYER_PROPS
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.exclude = _exclude

	# target -> [distance, point, region]; nearest collider wins per target.
	var targets := {}
	var props: Array[RigidBody3D] = []
	for result in space.intersect_shape(query, MAX_BLAST_RESULTS):
		var collider: Object = result.collider
		if not collider is Node3D:
			continue
		var node := collider as Node3D
		var pos := node.global_position
		var resolved := Combat.resolve(collider)
		var target: Node = resolved[0]
		if target != null:
			var dist := center.distance_to(pos)
			if not targets.has(target) or dist < float(targets[target][0]):
				targets[target] = [dist, pos, resolved[1]]
		elif collider is RigidBody3D and not props.has(collider):
			props.append(collider as RigidBody3D)

	for target in targets:
		if not is_instance_valid(target):
			continue
		var entry: Array = targets[target]
		var dist: float = entry[0]
		var point: Vector3 = entry[1]
		if Config.blast_line_of_sight and not _clear_line(space, center, point):
			continue
		var scaled := lerpf(_weapon.blast_edge_fraction, 1.0, Hit.blast_falloff(dist, radius))
		var damage := Combat.weapon_damage(_weapon) * scaled
		var region: Hit.Region = entry[2]
		if target is Zombie:
			# Wonder weapon: anything the blast reaches dies, at any round, and
			# never as a crawler (a hit on the legs would only break them).
			region = Hit.Region.TORSO
			damage = maxf(damage, (target as Zombie).health_left(Hit.Region.TORSO) + 1.0)
		var hit := Hit.new(_attacker, _weapon.hit_kind, damage,
				_weapon.impulse * scaled, point, _blast_direction(center, point), region)
		Combat.apply_hit(target, hit)

	for body in props:
		if not is_instance_valid(body):
			continue
		var pos := body.global_position
		if Config.blast_line_of_sight and not _clear_line(space, center, pos):
			continue
		var scaled := lerpf(_weapon.blast_edge_fraction, 1.0,
				Hit.blast_falloff(center.distance_to(pos), radius))
		body.apply_central_impulse(_blast_direction(center, pos) * _weapon.impulse * scaled)


## Away from the burst, with some upward lift so bodies get thrown up.
func _blast_direction(center: Vector3, point: Vector3) -> Vector3:
	var away := point - center
	if away.length_squared() < 0.0001:
		away = _velocity
	var dir := away.normalized() + Vector3.UP * BLAST_UPWARD_LIFT
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP


func _clear_line(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Combat.LAYER_WORLD, _exclude)
	return space.intersect_ray(query).is_empty()


# --- Burst visuals ----------------------------------------------------------

func _spawn_burst_fx(center: Vector3, normal: Vector3) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var radius := _weapon.blast_radius
	var fx := Node3D.new()
	parent.add_child(fx)
	fx.global_position = center

	# Marinara droplets, thrown out of the surface.
	var drops := _one_shot_particles(DROPLET_AMOUNT, DROPLET_LIFETIME,
			_droplet_mesh, DROPLET_SPEED_MIN, DROPLET_SPEED_MAX)
	drops.direction = normal
	drops.spread = 75.0
	drops.scale_amount_min = 0.5
	drops.scale_amount_max = 1.5
	fx.add_child(drops)
	drops.emitting = true

	# Meat chunks: tumbling bits of the ball.
	var chunks := _one_shot_particles(CHUNK_AMOUNT, CHUNK_LIFETIME, _chunk_mesh,
			CHUNK_SPEED_MIN, CHUNK_SPEED_MAX)
	chunks.direction = normal
	chunks.spread = 60.0
	chunks.angular_velocity_min = -540.0
	chunks.angular_velocity_max = 540.0
	chunks.angle_min = 0.0
	chunks.angle_max = 360.0
	chunks.scale_amount_min = 0.6
	chunks.scale_amount_max = 1.4
	fx.add_child(chunks)
	chunks.emitting = true

	# Translucent sauce dome that swells to the blast radius and fades: shows the AoE.
	if radius > 0.0:
		var dome := MeshInstance3D.new()
		dome.mesh = _dome_mesh
		dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dome_mat := _dome_material()
		dome.material_override = dome_mat
		fx.add_child(dome)
		dome.scale = Vector3.ONE * radius * DOME_START_FRACTION
		var tween := dome.create_tween()
		tween.tween_property(dome, "scale", Vector3.ONE * radius, DOME_GROW_TIME) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(dome_mat, "albedo_color:a", 0.0,
				DOME_GROW_TIME + DOME_FADE_TIME).set_ease(Tween.EASE_IN)
		tween.tween_callback(dome.queue_free)

	# Sauce puddle on the ground under the burst, plus a few small splats round its edge.
	if radius > 0.0:
		var ground := _ground_below(center, radius)
		if not ground.is_empty():
			var ground_pos: Vector3 = ground.position
			var ground_normal: Vector3 = ground.normal
			var puddle_color := Color(SAUCE_COLOR.r, SAUCE_COLOR.g, SAUCE_COLOR.b, PUDDLE_ALPHA)
			Splat.spawn(parent, ground_pos, ground_normal, radius * PUDDLE_RADIUS_SCALE,
					puddle_color, PUDDLE_LIFETIME)
			for i in EDGE_SPLATS:
				var angle := randf() * TAU
				var dist := radius * randf_range(EDGE_SPLAT_DISTANCE_MIN, EDGE_SPLAT_DISTANCE_MAX)
				var probe := center + Vector3(cos(angle), 0.0, sin(angle)) * dist
				var edge := _ground_below(probe, radius)
				if edge.is_empty():
					continue
				var edge_pos: Vector3 = edge.position
				var edge_normal: Vector3 = edge.normal
				Splat.spawn(parent, edge_pos, edge_normal,
						radius * randf_range(EDGE_SPLAT_RADIUS_MIN, EDGE_SPLAT_RADIUS_MAX),
						puddle_color, PUDDLE_LIFETIME * randf_range(0.7, 1.0))

	var fx_life := maxf(maxf(DROPLET_LIFETIME, CHUNK_LIFETIME), DOME_GROW_TIME + DOME_FADE_TIME)
	get_tree().create_timer(fx_life + 0.2).timeout.connect(fx.queue_free)


func _ground_below(at: Vector3, radius: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * GROUND_PROBE_UP,
			at + Vector3.DOWN * (radius + GROUND_PROBE_DOWN), Combat.LAYER_WORLD, _exclude)
	return space.intersect_ray(query)


func _one_shot_particles(amount: int, lifetime: float, mesh: Mesh, speed_min: float,
		speed_max: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.amount = amount
	p.lifetime = lifetime
	p.mesh = mesh
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = RADIUS
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.gravity = Vector3(0.0, -9.8, 0.0)
	return p


static func _make_shared() -> void:
	if _core_mesh:
		return
	var meat := _meat_material(MEAT_COLOR)
	var dark := _meat_material(MEAT_DARK_COLOR)
	_core_mesh = _sphere(RADIUS, 12, 6, meat)
	_lump_meshes = [_sphere(LUMP_RADIUS, 8, 4, dark), _sphere(LUMP_RADIUS, 8, 4, meat)]
	_trail_mesh = _sauce_drop_mesh(TRAIL_DROP_RADIUS)
	_droplet_mesh = _sauce_drop_mesh(DROPLET_RADIUS)
	_chunk_mesh = BoxMesh.new()
	_chunk_mesh.size = Vector3.ONE * CHUNK_SIZE
	_chunk_mesh.material = meat
	_dome_mesh = _sphere(1.0, 24, 12, null)
	_dome_sample = _dome_material()


## What EffectWarmup shows the engine at load: [mesh, material] of everything here.
static func samples() -> Array:
	_make_shared()
	return [[_core_mesh, null], [_trail_mesh, null], [_chunk_mesh, null], [_dome_mesh, _dome_sample]]


static func _sphere(radius: float, sides: int, rings: int, mat: Material) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = sides
	mesh.rings = rings
	mesh.material = mat
	return mesh


## Its own for each burst: it fades.
static func _dome_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SAUCE_DOME_COLOR
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.2
	return mat


static func _sauce_drop_mesh(radius: float) -> SphereMesh:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SAUCE_COLOR
	mat.roughness = 0.15
	mat.metallic_specular = 0.7
	return _sphere(radius, 6, 3, mat)


static func _meat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	return mat
