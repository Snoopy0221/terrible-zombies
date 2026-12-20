class_name Weapon
extends RefCounted
## Base weapon. Subclasses implement fire()/alt_fire(). A weapon resolves its own
## hits against subject bodies via physics raycasts.

var display_name: String = "Weapon"
var cooldown: float = 0.25
var automatic: bool = false
var _cd := 0.0

func tick(delta: float) -> void:
	if _cd > 0.0:
		_cd = maxf(0.0, _cd - delta)

func ready_to_fire() -> bool:
	return _cd <= 0.0

func _start_cd() -> void:
	_cd = cooldown

func fire(_from: Vector3, _dir: Vector3, _world: Node3D) -> void:
	pass

func alt_fire(_from: Vector3, _dir: Vector3, _world: Node3D) -> void:
	pass

## Raycast helper returning the first subject body hit, or {} .
static func ray_body(world: Node3D, from: Vector3, to: Vector3, exclude: Array = []) -> Dictionary:
	var ss := world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_bodies = true
	q.exclude = exclude
	var hit := ss.intersect_ray(q)
	return hit
