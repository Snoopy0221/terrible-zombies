extends Node
## The one hit pipeline (autoload: Combat). Every source of damage, whether
## guns, melee, explosions, props or zombie attacks, goes through apply_hit().

# Physics layers (names are set in Project Settings > Layer Names > 3D Physics).
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ZOMBIE := 4      # zombie movement capsule
const LAYER_HITBOX := 8      # per-region Area3D hitboxes
const LAYER_RAGDOLL := 16    # ragdoll parts and limb debris
const LAYER_PROPS := 32

## What bullets and melee can hit. Not LAYER_ZOMBIE: shots pass through the
## movement capsule and land on the region hitboxes inside it.
const MASK_ATTACK := LAYER_WORLD | LAYER_HITBOX | LAYER_RAGDOLL | LAYER_PROPS


func apply_hit(target: Node, hit: Hit) -> void:
	if target == null or not is_instance_valid(target):
		return
	# Loaded Dice: the player who made the hit (or, in co-op, their puppet).
	if target is Zombie and is_instance_valid(hit.attacker) and hit.attacker.has_method("damage_scale"):
		hit.damage *= hit.attacker.damage_scale()
	if target.has_method("take_hit"):
		target.take_hit(hit)
	Events.hit_applied.emit(target, hit)


## Works out who owns a collider and which body region it is.
## Returns [target: Node or null, region: Hit.Region].
func resolve(collider: Object) -> Array:
	if collider == null:
		return [null, Hit.Region.TORSO]
	if collider.has_meta("zombie"):
		return [collider.get_meta("zombie"), collider.get_meta("region")]
	if collider.has_method("take_hit"):
		return [collider, Hit.Region.TORSO]
	return [null, Hit.Region.TORSO]


## Hitscan shot (pistol, shotgun pellets, rifles). spread_scale shrinks the
## spread, e.g. weapon.ads_spread_multiplier while aiming down the sights.
func fire_ray(attacker: Node3D, origin: Vector3, forward: Vector3, weapon: WeaponDef,
		exclude: Array[RID] = [], spread_scale: float = 1.0) -> void:
	var space := attacker.get_world_3d().direct_space_state
	for i in maxi(weapon.pellets, 1):
		var dir := _spread(forward, weapon.spread_degrees * spread_scale)
		var query := PhysicsRayQueryParameters3D.create(
				origin, origin + dir * weapon.max_range, MASK_ATTACK, exclude)
		query.collide_with_areas = true
		var result := space.intersect_ray(query)
		if result.is_empty():
			continue
		_hit_collider(attacker, result.collider, result.position, dir, weapon, origin)
	Events.noise_emitted.emit(origin, weapon.noise_radius, attacker)



## Energy wave (WeaponDef.wave_range > 0): the gun's whole shot. Every zombie,
## damageable thing and loose prop with a part inside the rings you see is hit
## once with a BLAST (launched if strong enough): the rings open from the
## barrel to wave_radius over the first WAVE_OPEN_LENGTH metres and run out to
## wave_range. Damage and push fade with distance the way the rings fade (to
## wave_edge_fraction at the end). Walls block it.
const WAVE_OPEN_LENGTH := 3.0   ## matches EnergyWave.BUILD_LENGTH
const WAVE_PART_MARGIN := 0.2   ## a body part counts as inside if its centre is this close to the rings
func energy_wave(attacker: Node3D, origin: Vector3, forward: Vector3, weapon: WeaponDef,
		exclude: Array[RID] = []) -> void:
	if weapon.wave_range <= 0.0:
		return
	var space := attacker.get_world_3d().direct_space_state
	var fwd := forward.normalized()
	var sphere := SphereShape3D.new()
	sphere.radius = weapon.wave_range * 0.5 + weapon.wave_radius + WAVE_PART_MARGIN
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, origin + fwd * weapon.wave_range * 0.5)
	query.collision_mask = LAYER_HITBOX | LAYER_RAGDOLL | LAYER_PROPS
	query.collide_with_areas = true
	query.exclude = exclude
	var targets := {}   # target -> [along, point, region]; the part nearest the line wins
	var props: Array[RigidBody3D] = []
	for result in space.intersect_shape(query, 256):
		var node := result.collider as Node3D
		if node == null:
			continue
		var rel := node.global_position - origin
		var along := rel.dot(fwd)
		var off := (rel - fwd * along).length()
		var x := clampf(along / WAVE_OPEN_LENGTH, 0.0, 1.0)
		var ring := lerpf(0.035, weapon.wave_radius, 1.0 - pow(1.0 - x, 2.0))
		if along < 0.0 or along > weapon.wave_range or off > ring + WAVE_PART_MARGIN:
			continue
		var resolved := resolve(node)
		var target: Node = resolved[0]
		if target != null:
			if not targets.has(target) or off < float(targets[target][3]):
				targets[target] = [along, node.global_position, resolved[1], off]
		elif node is RigidBody3D and not props.has(node):
			props.append(node as RigidBody3D)
	for target in targets:
		if not is_instance_valid(target):
			continue
		var e: Array = targets[target]
		var point: Vector3 = e[1]
		if not _clear_line(space, origin, point, exclude):
			continue
		var k := lerpf(1.0, weapon.wave_edge_fraction, pow(float(e[0]) / weapon.wave_range, 2.0))
		var damage := weapon.wave_damage * k
		var region: Hit.Region = e[2]
		if weapon.wave_kill_rounds > 0 and target is Zombie:
			# A set number of shots per block of rounds, anywhere in the wave: a
			# torso hit for that share of its full torso HP (never just a limb).
			var shots := ceili(float(maxi(RoundManager.round_number, 1)) / weapon.wave_kill_rounds)
			damage = (target as Zombie).health_max(Hit.Region.TORSO) / shots + 0.01
			region = Hit.Region.TORSO
		apply_hit(target, Hit.new(attacker, Hit.Kind.BLAST, damage,
				weapon.wave_impulse * k, point, fwd, region))
	for body in props:
		if is_instance_valid(body) and _clear_line(space, origin, body.global_position, exclude):
			body.apply_central_impulse(fwd * weapon.wave_impulse)

## Melee swing: a sphere in front of the attacker, picking the region closest
## to the aim line, with a wall check so you can't hit through walls.
func melee(attacker: Node3D, origin: Vector3, forward: Vector3, weapon: WeaponDef,
		exclude: Array[RID] = []) -> bool:
	var space := attacker.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = 0.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, origin + forward * maxf(weapon.max_range - sphere.radius, 0.5))
	query.collision_mask = LAYER_HITBOX | LAYER_RAGDOLL | LAYER_PROPS
	query.collide_with_areas = true
	query.exclude = exclude
	var best: Node3D = null
	var best_score := INF
	for result in space.intersect_shape(query, 16):
		var collider = result.collider
		if not collider is Node3D:
			continue
		var pos: Vector3 = collider.global_position
		var to := pos - origin
		var along := to.dot(forward)
		if along < 0.0:
			continue
		var off_line := (to - forward * along).length()
		if off_line < best_score and _clear_line(space, origin, pos, exclude):
			best_score = off_line
			best = collider
	Events.noise_emitted.emit(origin, weapon.noise_radius, attacker)
	if best == null:
		return false
	var dir := (best.global_position - origin).normalized()
	_hit_collider(attacker, best, best.global_position, dir, weapon)
	return true


## Damage for this round: wonder weapons (round_damage_scaling > 0) grow with
## the zombies' health multiplier so they stay strong in high rounds.
func weapon_damage(weapon: WeaponDef) -> float:
	var r := maxi(RoundManager.round_number, 1)
	if weapon.round_damage_scaling <= 0.0:
		if weapon.round_damage_growth > 0.0:
			return weapon.damage * pow(Config.rounds.health_multiplier(r), weapon.round_damage_growth)
		return weapon.damage
	var mult := Config.rounds.health_multiplier(r)
	# Keeps pace until outpace_from_round, then pulls ahead.
	var pace := Config.rounds.health_multiplier(mini(r, maxi(weapon.outpace_from_round, 1)))
	return weapon.damage * mult * pow(mult / pace, weapon.round_damage_scaling - 1.0)


## Fraction of full damage a hitscan shot keeps at this distance.
func falloff(weapon: WeaponDef, distance: float) -> float:
	if weapon.falloff_end <= 0.0 or distance <= weapon.falloff_start:
		return 1.0
	var t := clampf((distance - weapon.falloff_start) / maxf(weapon.falloff_end - weapon.falloff_start, 0.001), 0.0, 1.0)
	return lerpf(1.0, weapon.falloff_min_fraction, t)


func _hit_collider(attacker: Node, collider: Object, point: Vector3, dir: Vector3,
		weapon: WeaponDef, origin: Vector3 = Vector3.INF) -> void:
	var resolved := resolve(collider)
	var target: Node = resolved[0]
	if target != null:
		var damage := weapon_damage(weapon)
		if origin != Vector3.INF:
			damage *= falloff(weapon, origin.distance_to(point))
		if resolved[1] == Hit.Region.HEAD:
			damage *= weapon.head_multiplier
		apply_hit(target, Hit.new(attacker, weapon.hit_kind, damage, weapon.impulse,
				point, dir, resolved[1]))
	elif collider is RigidBody3D:
		# Loose props just get shoved.
		var body := collider as RigidBody3D
		body.apply_impulse(dir * weapon.impulse, point - body.global_position)


func _clear_line(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3,
		exclude: Array[RID]) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, LAYER_WORLD, exclude)
	return space.intersect_ray(query).is_empty()


func _spread(forward: Vector3, degrees: float) -> Vector3:
	if degrees <= 0.0:
		return forward.normalized()
	var a := deg_to_rad(degrees)
	var up := Vector3.UP if absf(forward.normalized().dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var basis := Basis.looking_at(forward, up)
	return (basis * Vector3(randf_range(-a, a), randf_range(-a, a), -1.0)).normalized()
