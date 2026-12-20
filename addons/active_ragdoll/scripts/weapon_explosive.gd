class_name ExplosiveWeapon
extends Weapon
## Throws a Grenade along the aim direction.

var throw_speed := 12.0

static func frag_grenade() -> ExplosiveWeapon:
	var w := ExplosiveWeapon.new()
	w.display_name = "Frag Grenade"
	w.cooldown = 1.2
	return w

func fire(from: Vector3, dir: Vector3, world: Node3D) -> void:
	if not ready_to_fire():
		return
	_start_cd()
	var g := Grenade.new()
	world.add_child(g)
	g.global_position = from + dir * 0.6
	g.linear_velocity = dir * throw_speed + Vector3.UP * 2.0
