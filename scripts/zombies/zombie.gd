class_name Zombie
extends CharacterBody3D
## One zombie. Its body is six regions (head, torso, arms, legs), each with its
## own HP and hitbox. Knockdowns come from impulse, not damage: enough impulse
## inside a short window turns the body into a ragdoll, which later gets up.
##
## Graybox body: the parts are capsules built in code from _make_layout(), so
## the walking body, the hitboxes and the ragdoll always match. Swap in a
## rigged model later.

enum State { IDLE, CHASE, ATTACK, STAGGERED, DOWN, GETTING_UP, DEAD }

const ATTACK_WINDUP := 0.45
const STAGGER_TIME := 0.4
const CRAWL_SPEED_FACTOR := 0.35
const HIP_HEIGHT := 0.84

## Live ragdolls across all zombies (budget: Config.max_simultaneous_ragdolls).
static var active_ragdolls := 0
static var _materials := {}

@export var def: ZombieDef

## Per-round scaling, set by RoundManager through setup_for_round() before the
## zombie enters the tree. 1.0 = the archetype as written in its ZombieDef.
var health_multiplier := 1.0
var speed_multiplier := 1.0
var speed_tier: RoundCurves.Speed = RoundCurves.Speed.WALK
## Chase speed in m/s: def.move_speed * speed_multiplier, worked out in _ready().
var move_speed := 0.0

var state: State = State.IDLE

var _layout := {}          # Hit.Region -> part description (see _make_layout)
var _parts := {}           # Hit.Region -> MeshInstance3D of the walking body
var _rest := {}            # Hit.Region -> Transform3D standing pose, local to the zombie
var _hitboxes := {}        # Hit.Region -> Area3D
var _ragdoll := {}         # Hit.Region -> RigidBody3D
var _joints := {}          # Hit.Region -> Joint3D attaching that part to the torso
var _region_hp := {}       # Hit.Region -> float
var _lost := {}            # arms that have come off
var _broken_legs := {}     # legs at 0 HP (zombie crawls)
var _impulses := []        # Vector2(time, impulse) inside the knockdown window
var _ragdoll_active := false
var _body_root: Node3D
var _player: Node3D
var _clock := 0.0
var _timer := 0.0          # time spent in the current state
var _repath_timer := 0.0
var _attack_done := false
var _getup_from := {}
var _getup_duration := 1.0
var _walk_phase := 0.0
var _last_impulse := 0.0

@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var _collision: CollisionShape3D = $CollisionShape3D


static func _make_layout() -> Dictionary:
	var arms_forward := Vector3(deg_to_rad(-90.0), 0.0, 0.0)
	# height 0 means a sphere. "joint" is where the part attaches to the torso.
	return {
		Hit.Region.TORSO: {"radius": 0.2, "height": 0.75, "pos": Vector3(0, 1.17, 0),
				"rot": Vector3.ZERO, "mass": 30.0, "joint": null, "limit": 0.0},
		Hit.Region.HEAD: {"radius": 0.13, "height": 0.0, "pos": Vector3(0, 1.65, 0),
				"rot": Vector3.ZERO, "mass": 5.0, "joint": Vector3(0, 1.52, 0), "limit": 0.6},
		Hit.Region.ARM_L: {"radius": 0.07, "height": 0.65, "pos": Vector3(-0.27, 1.4, -0.3),
				"rot": arms_forward, "mass": 4.0, "joint": Vector3(-0.27, 1.42, 0), "limit": 1.2},
		Hit.Region.ARM_R: {"radius": 0.07, "height": 0.65, "pos": Vector3(0.27, 1.4, -0.3),
				"rot": arms_forward, "mass": 4.0, "joint": Vector3(0.27, 1.42, 0), "limit": 1.2},
		Hit.Region.LEG_L: {"radius": 0.09, "height": 0.84, "pos": Vector3(-0.11, 0.42, 0),
				"rot": Vector3.ZERO, "mass": 10.0, "joint": Vector3(-0.11, HIP_HEIGHT, 0), "limit": 0.9},
		Hit.Region.LEG_R: {"radius": 0.09, "height": 0.84, "pos": Vector3(0.11, 0.42, 0),
				"rot": Vector3.ZERO, "mass": 10.0, "joint": Vector3(0.11, HIP_HEIGHT, 0), "limit": 0.9},
	}


func _ready() -> void:
	if def == null:
		def = load("res://resources/zombies/shambler.tres")
	add_to_group("zombies")
	_layout = _make_layout()
	move_speed = def.move_speed * speed_multiplier
	for region in _layout:
		_region_hp[region] = def.base_health * health_multiplier \
				* float(Config.region_hp_fraction[region])
	_build_body()
	_build_ragdoll()


## Round scaling: call before adding the zombie to the scene.
func setup_for_round(p_health_multiplier: float, p_speed_multiplier: float,
		p_tier: RoundCurves.Speed = RoundCurves.Speed.WALK) -> void:
	health_multiplier = p_health_multiplier
	speed_multiplier = p_speed_multiplier
	speed_tier = p_tier


func _exit_tree() -> void:
	if _ragdoll_active:
		_ragdoll_active = false
		active_ragdolls -= 1


# --- Damage --------------------------------------------------------------

func take_hit(hit: Hit) -> void:
	if state == State.DEAD:
		if _ragdoll_active:
			_push_ragdoll(hit)
		return
	if state == State.IDLE:
		_set_state(State.CHASE)

	var region := hit.region
	if _lost.has(region):
		region = Hit.Region.TORSO
	_region_hp[region] = float(_region_hp[region]) - hit.damage
	if float(_region_hp[region]) <= 0.0:
		match region:
			Hit.Region.HEAD, Hit.Region.TORSO:
				_die(hit)
				return
			Hit.Region.ARM_L, Hit.Region.ARM_R:
				_lose_arm(region, hit)
			Hit.Region.LEG_L, Hit.Region.LEG_R:
				_broken_legs[region] = true

	if _ragdoll_active:
		_push_ragdoll(hit)
		_timer = 0.0  # being hit while down keeps it down
		return

	_impulses.append(Vector2(_clock, hit.impulse))
	_impulses = _impulses.filter(func(e: Vector2) -> bool: return _clock - e.x <= Config.knockdown_window)
	var total := 0.0
	for e: Vector2 in _impulses:
		total += e.y
	_last_impulse = total

	if total >= Config.knockdown_threshold * def.mass_multiplier:
		_knock_down(hit)
	elif hit.impulse >= Config.stagger_threshold * def.mass_multiplier:
		_stagger(hit)


func is_alive() -> bool:
	return state != State.DEAD


func _knock_down(hit: Hit) -> void:
	if _enter_ragdoll():
		_push_ragdoll(hit)
		_impulses.clear()
		_set_state(State.DOWN)
		Events.zombie_knocked_down.emit(self)
	else:
		_stagger(hit)  # ragdoll budget is full


func _stagger(hit: Hit) -> void:
	if state not in [State.IDLE, State.CHASE, State.ATTACK, State.STAGGERED]:
		return
	_set_state(State.STAGGERED)
	var push := Vector3(hit.direction.x, 0.0, hit.direction.z).normalized()
	velocity += push * 2.0


func _die(hit: Hit) -> void:
	_set_state(State.DEAD)
	Events.zombie_killed.emit(self, hit)
	if _enter_ragdoll():
		_push_ragdoll(hit)
	else:
		_despawn()  # over the ragdoll budget: just vanish


func _lose_arm(region: Hit.Region, hit: Hit) -> void:
	if _lost.has(region):
		return
	_lost[region] = true
	var part: MeshInstance3D = _parts[region]
	var source: Node3D = part
	if _ragdoll_active:
		source = _ragdoll[region]
		_detach_ragdoll_part(region)
	_spawn_debris(region, source.global_transform, hit)
	part.visible = false
	(_hitboxes[region] as Area3D).collision_layer = 0
	Events.limb_lost.emit(self, region)


func _spawn_debris(region: Hit.Region, xform: Transform3D, hit: Hit) -> void:
	var p: Dictionary = _layout[region]
	var debris := RigidBody3D.new()
	debris.collision_layer = Combat.LAYER_RAGDOLL
	debris.collision_mask = Combat.LAYER_WORLD | Combat.LAYER_RAGDOLL | Combat.LAYER_PROPS
	debris.mass = p.mass
	var shape := CollisionShape3D.new()
	shape.shape = _make_shape(p)
	debris.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = (_parts[region] as MeshInstance3D).mesh
	mesh.material_override = _material_for(region)
	debris.add_child(mesh)
	get_tree().current_scene.add_child(debris)
	debris.global_transform = xform
	debris.apply_impulse(hit.direction * maxf(hit.impulse, 2.0) * 2.0 + Vector3.UP * 4.0)
	get_tree().create_timer(Config.debris_lifetime).timeout.connect(debris.queue_free)


func _despawn() -> void:
	# P4 replaces this with returning the zombie to a pool.
	_exit_ragdoll()
	queue_free()


# --- Update --------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_clock += delta
	match state:
		State.DOWN, State.DEAD:
			_update_ragdolled(delta)
			return
		State.GETTING_UP:
			_update_getup(delta)
		State.IDLE:
			_stop()
			if _get_player():
				_set_state(State.CHASE)
		State.CHASE:
			_update_chase(delta)
		State.ATTACK:
			_update_attack(delta)
		State.STAGGERED:
			_timer += delta
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
			if _timer >= STAGGER_TIME:
				_set_state(State.CHASE)
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
	_animate(delta)


func _update_chase(delta: float) -> void:
	if DevTools.ai_frozen:
		_stop()
		return
	var player := _get_player()
	if player == null:
		_stop()
		_set_state(State.IDLE)
		return
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	if dist <= def.attack_range:
		_stop()
		_set_state(State.ATTACK)
		return

	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_agent.target_position = player.global_position
		_repath_timer = _ai_tick(dist)
	var dir := _agent.get_next_path_position() - global_position
	dir.y = 0.0
	if dir.length() < 0.05:
		dir = to_player  # no navmesh yet, or path finished: walk straight at the player
	dir = dir.normalized()
	var speed := move_speed * (CRAWL_SPEED_FACTOR if not _broken_legs.is_empty() else 1.0)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	_face_towards(global_position + dir, minf(1.0, 8.0 * delta))


func _update_attack(delta: float) -> void:
	_stop()
	_timer += delta
	var player := _get_player()
	if player == null:
		_set_state(State.IDLE)
		return
	if DevTools.ai_frozen:
		return
	_face_towards(player.global_position, minf(1.0, 10.0 * delta))
	if not _attack_done and _timer >= ATTACK_WINDUP:
		_attack_done = true
		var to := player.global_position - global_position
		to.y = 0.0
		if to.length() <= def.attack_range + 0.5:
			var arms_left := 2 - _lost.size()
			var damage := def.attack_damage * maxf(arms_left / 2.0, 0.3)
			Combat.apply_hit(player, Hit.new(self, Hit.Kind.BLUNT, damage, 2.0,
					player.global_position + Vector3.UP, to.normalized()))
	if _timer >= def.attack_cooldown:
		_set_state(State.CHASE)


func _update_ragdolled(delta: float) -> void:
	_timer += delta
	if not _ragdoll_active:
		return
	var torso: RigidBody3D = _ragdoll[Hit.Region.TORSO]
	if torso.global_position.y < -20.0:
		_despawn()
		return
	if state == State.DEAD:
		if _timer >= Config.corpse_time:
			_despawn()
	elif _timer >= Config.ragdoll_min_time and torso.linear_velocity.length() < 0.4:
		_begin_getup()


func _update_getup(delta: float) -> void:
	_stop()
	_timer += delta
	var w := smoothstep(0.0, 1.0, _timer / _getup_duration)
	for region in _getup_from:
		var from: Transform3D = _getup_from[region]
		(_parts[region] as Node3D).transform = from.interpolate_with(_rest[region], w)
	if _timer >= _getup_duration:
		_getup_from.clear()
		_set_state(State.CHASE)


## Cheap walk cycle and attack lunge on the graybox body.
func _animate(delta: float) -> void:
	if state == State.GETTING_UP or not _body_root.visible:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	_walk_phase += delta * speed * 4.0
	var swing := sin(_walk_phase) * clampf(speed / 2.0, 0.0, 1.0) * 0.45
	(_parts[Hit.Region.LEG_L] as Node3D).transform = _leg_pose(Hit.Region.LEG_L, swing)
	(_parts[Hit.Region.LEG_R] as Node3D).transform = _leg_pose(Hit.Region.LEG_R, -swing)
	var lunge := 0.0
	if state == State.ATTACK:
		lunge = sin(clampf(_timer / (ATTACK_WINDUP * 2.0), 0.0, 1.0) * PI) * 0.25
	for region in [Hit.Region.ARM_L, Hit.Region.ARM_R]:
		var rest: Transform3D = _rest[region]
		(_parts[region] as Node3D).transform = rest.translated(Vector3(0.0, 0.0, -lunge))


func _leg_pose(region: Hit.Region, angle: float) -> Transform3D:
	var rest: Transform3D = _rest[region]
	var hip := Vector3(rest.origin.x, HIP_HEIGHT, 0.0)
	return Transform3D(Basis(Vector3.RIGHT, angle), hip) * Transform3D(Basis.IDENTITY, -hip) * rest


# --- Ragdoll -------------------------------------------------------------

func _enter_ragdoll() -> bool:
	if _ragdoll_active:
		return true
	if active_ragdolls >= Config.max_simultaneous_ragdolls:
		return false
	active_ragdolls += 1
	_ragdoll_active = true

	# Wake the parts in the standing pose and join them there, so the joint
	# limits are centred on a natural pose...
	for region in _ragdoll:
		if _lost.has(region):
			continue
		var body: RigidBody3D = _ragdoll[region]
		body.global_transform = global_transform * (_rest[region] as Transform3D)
		body.freeze = false
		body.collision_layer = Combat.LAYER_RAGDOLL
		body.visible = true
	for region in _layout:
		var p: Dictionary = _layout[region]
		if region == Hit.Region.TORSO or _lost.has(region):
			continue
		var joint := Generic6DOFJoint3D.new()
		joint.top_level = true
		joint.transform = Transform3D(global_basis, global_transform * (p.joint as Vector3))
		var limit: float = p.limit
		for axis in ["x", "y", "z"]:
			joint.set("angular_limit_%s/lower_angle" % axis, -limit)
			joint.set("angular_limit_%s/upper_angle" % axis, limit)
		add_child(joint)
		joint.node_a = joint.get_path_to(_ragdoll[Hit.Region.TORSO])
		joint.node_b = joint.get_path_to(_ragdoll[region])
		_joints[region] = joint

	# ...then move every part to where the walking body was, keeping momentum.
	for region in _ragdoll:
		if _lost.has(region):
			continue
		var body: RigidBody3D = _ragdoll[region]
		body.global_transform = (_parts[region] as Node3D).global_transform
		body.linear_velocity = velocity
		body.angular_velocity = Vector3.ZERO

	_body_root.visible = false
	_set_hitboxes_enabled(false)
	_collision.set_deferred("disabled", true)
	velocity = Vector3.ZERO
	return true


func _exit_ragdoll() -> void:
	if not _ragdoll_active:
		return
	_ragdoll_active = false
	active_ragdolls -= 1
	for region in _joints.keys():
		_detach_ragdoll_part(region)
	_park_ragdoll_part(Hit.Region.TORSO)


func _detach_ragdoll_part(region: Hit.Region) -> void:
	if _joints.has(region):
		(_joints[region] as Node).free()
		_joints.erase(region)
	_park_ragdoll_part(region)


func _park_ragdoll_part(region: Hit.Region) -> void:
	var body: RigidBody3D = _ragdoll[region]
	body.freeze = true
	body.collision_layer = 0
	body.visible = false


func _push_ragdoll(hit: Hit) -> void:
	var region := hit.region
	if _lost.has(region) or not _ragdoll.has(region):
		region = Hit.Region.TORSO
	var body: RigidBody3D = _ragdoll[region]
	body.apply_impulse(hit.impulse_vector() * Config.ragdoll_impulse_scale,
			hit.point - body.global_position)


func _begin_getup() -> void:
	var torso: RigidBody3D = _ragdoll[Hit.Region.TORSO]
	var face_up := (-torso.global_basis.z).dot(Vector3.UP) > 0.0
	var pos := torso.global_position
	global_position = Vector3(pos.x, _floor_height(pos), pos.z)
	velocity = Vector3.ZERO
	var player := _get_player()
	if player:
		_face_towards(player.global_position, 1.0)

	# Start the walking body in the ragdoll's pose, then blend back to standing.
	var to_local := global_transform.affine_inverse()
	_getup_from.clear()
	for region in _ragdoll:
		if not _lost.has(region):
			_getup_from[region] = to_local * (_ragdoll[region] as Node3D).global_transform
	_exit_ragdoll()
	for region in _getup_from:
		(_parts[region] as Node3D).transform = _getup_from[region]
	_body_root.visible = true
	_set_hitboxes_enabled(true)
	_collision.set_deferred("disabled", false)
	_getup_duration = Config.getup_time * (1.0 if face_up else 0.8)
	_set_state(State.GETTING_UP)


# --- Helpers -------------------------------------------------------------

func _set_state(new_state: State) -> void:
	state = new_state
	_timer = 0.0
	_attack_done = false


func _stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _get_player() -> Node3D:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player and _player.has_method("is_alive") and not _player.is_alive():
		return null
	return _player


func _face_towards(target: Vector3, weight: float) -> void:
	var d := target - global_position
	d.y = 0.0
	if d.length() < 0.01:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), weight)


func _ai_tick(distance: float) -> float:
	if distance < Config.ai_near_distance:
		return 0.1
	if distance < Config.ai_mid_distance:
		return Config.ai_mid_tick
	return Config.ai_far_tick


func _floor_height(from: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(
			from + Vector3.UP * 0.5, from + Vector3.DOWN * 5.0, Combat.LAYER_WORLD)
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return from.y - 0.2
	return result.position.y


func _set_hitboxes_enabled(enabled: bool) -> void:
	for region in _hitboxes:
		var on := enabled and not _lost.has(region)
		(_hitboxes[region] as Area3D).collision_layer = Combat.LAYER_HITBOX if on else 0


func get_debug_text() -> String:
	var hp := PackedStringArray()
	for region in _region_hp:
		hp.append("%s %d" % [Hit.Region.keys()[region], maxf(float(_region_hp[region]), 0.0)])
	return "%s %s  %s  [%s]  impulse %.1f/%.1f" % [def.display_name,
			RoundCurves.Speed.keys()[speed_tier], State.keys()[state],
			", ".join(hp), _last_impulse, Config.knockdown_threshold * def.mass_multiplier]


# --- Building the body ---------------------------------------------------

func _build_body() -> void:
	_body_root = Node3D.new()
	_body_root.name = "Body"
	add_child(_body_root)
	for region in _layout:
		var p: Dictionary = _layout[region]
		var rest := Transform3D(Basis.from_euler(p.rot), p.pos)
		var part := MeshInstance3D.new()
		part.name = Hit.Region.keys()[region]
		part.mesh = _make_mesh(p)
		part.material_override = _material_for(region)
		part.transform = rest
		_body_root.add_child(part)

		var area := Area3D.new()
		area.collision_layer = Combat.LAYER_HITBOX
		area.collision_mask = 0
		area.monitoring = false
		area.set_meta("zombie", self)
		area.set_meta("region", region)
		var shape := CollisionShape3D.new()
		shape.shape = _make_shape(p)
		area.add_child(shape)
		part.add_child(area)

		_parts[region] = part
		_rest[region] = rest
		_hitboxes[region] = area


func _build_ragdoll() -> void:
	for region in _layout:
		var p: Dictionary = _layout[region]
		var body := RigidBody3D.new()
		body.name = "Ragdoll_" + Hit.Region.keys()[region]
		body.top_level = true
		body.mass = float(p.mass) * def.mass_multiplier
		body.linear_damp = 0.1
		body.angular_damp = 2.0
		body.collision_layer = 0
		body.collision_mask = Combat.LAYER_WORLD | Combat.LAYER_RAGDOLL | Combat.LAYER_PROPS
		body.freeze = true
		body.visible = false
		body.set_meta("zombie", self)
		body.set_meta("region", region)
		var shape := CollisionShape3D.new()
		shape.shape = _make_shape(p)
		body.add_child(shape)
		var mesh := MeshInstance3D.new()
		mesh.mesh = (_parts[region] as MeshInstance3D).mesh
		mesh.material_override = _material_for(region)
		body.add_child(mesh)
		body.transform = global_transform * (_rest[region] as Transform3D)
		add_child(body)
		_ragdoll[region] = body


static func _make_mesh(p: Dictionary) -> Mesh:
	var r: float = p.radius
	var h: float = p.height
	if h <= 0.0:
		var sphere := SphereMesh.new()
		sphere.radius = r
		sphere.height = r * 2.0
		return sphere
	var capsule := CapsuleMesh.new()
	capsule.radius = r
	capsule.height = h
	return capsule


static func _make_shape(p: Dictionary) -> Shape3D:
	var r: float = p.radius
	var h: float = p.height
	if h <= 0.0:
		var sphere := SphereShape3D.new()
		sphere.radius = r
		return sphere
	var capsule := CapsuleShape3D.new()
	capsule.radius = r
	capsule.height = h
	return capsule


static func _material_for(region: Hit.Region) -> StandardMaterial3D:
	var key := "skin"
	match region:
		Hit.Region.TORSO:
			key = "shirt"
		Hit.Region.LEG_L, Hit.Region.LEG_R:
			key = "pants"
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = {"skin": Color(0.42, 0.52, 0.36), "shirt": Color(0.36, 0.28, 0.3),
				"pants": Color(0.24, 0.27, 0.34)}[key]
		_materials[key] = mat
	return _materials[key]
