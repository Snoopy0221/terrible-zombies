class_name Hit
extends RefCounted
## One shared description of a hit. Guns, melee, explosions and thrown props
## all build a Hit and send it through the same pipeline, so they all speak
## the same language.

enum Kind { BULLET, BLUNT, SHARP, BLAST, CRUSH }
enum Region { HEAD, TORSO, ARM_L, ARM_R, LEG_L, LEG_R }

var attacker: Node
var region: Region = Region.TORSO
var point := Vector3.ZERO
var direction := Vector3.FORWARD
var damage := 0.0
var impulse := 0.0          # magnitude in N·s, applied along direction
var kind: Kind = Kind.BULLET


func _init(p_attacker: Node = null, p_kind: Kind = Kind.BULLET, p_damage: float = 0.0,
		p_impulse: float = 0.0, p_point: Vector3 = Vector3.ZERO,
		p_direction: Vector3 = Vector3.FORWARD, p_region: Region = Region.TORSO) -> void:
	attacker = p_attacker
	kind = p_kind
	damage = p_damage
	impulse = p_impulse
	point = p_point
	direction = p_direction.normalized() if p_direction != Vector3.ZERO else Vector3.FORWARD
	region = p_region


func impulse_vector() -> Vector3:
	return direction * impulse


## Crush damage from a prop hitting something: mass times relative speed,
## ignored below a minimum speed and capped (see Config).
static func crush_damage(mass: float, relative_speed: float) -> float:
	if relative_speed < Config.crush_min_speed:
		return 0.0
	return minf(mass * relative_speed * Config.crush_damage_scale, Config.crush_damage_cap)


## Blast falloff: full strength at the centre, zero at the radius.
static func blast_falloff(distance: float, radius: float) -> float:
	if radius <= 0.0:
		return 0.0
	return clampf(1.0 - distance / radius, 0.0, 1.0)
