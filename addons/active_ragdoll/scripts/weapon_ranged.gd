class_name RangedWeapon
extends Weapon
## Guns. Hitscan with penetration: a round that carries more
## energy than the zone's toughness punches through and makes an exit wound in the
## next body behind it. Applies knockback at the hit point.

var energy: float = 1.0       ## round power (~0.6 pistol .. ~2.4 rifle)
var impulse: float = 6.0      ## knockback N·s
var pellets: int = 1          ## >1 = shotgun
var spread: float = 0.0       ## radians
var range_m: float = 200.0
var max_penetrations: int = 2

# NOTE impulses are REAL bullet momentum (mass·velocity), a few N·s — a round
# does NOT launch a body. The lethality is the wound/anatomy effect, not knockback.
# cooldown = seconds between shots; energy is scaled to this project's anatomy model.
static func pistol() -> RangedWeapon:
	var w := RangedWeapon.new(); w.display_name = "Pistol"
	w.energy = 0.9; w.impulse = 1.8; w.cooldown = 0.15; return w

static func smg() -> RangedWeapon:
	var w := RangedWeapon.new(); w.display_name = "CompactSMG"
	w.energy = 0.8; w.impulse = 1.6; w.cooldown = 0.10; w.automatic = true; return w

static func shotgun() -> RangedWeapon:
	var w := RangedWeapon.new(); w.display_name = "Shotgun"
	w.energy = 0.6; w.impulse = 0.9; w.cooldown = 0.72; w.pellets = 9; w.spread = deg_to_rad(6.0); return w

static func rifle() -> RangedWeapon:
	var w := RangedWeapon.new(); w.display_name = "BoltRifle"
	w.energy = 2.4; w.impulse = 4.5; w.cooldown = 1.15; w.max_penetrations = 4; return w

static func rifle_auto() -> RangedWeapon:
	var w := RangedWeapon.new(); w.display_name = "Rifle"
	w.energy = 2.0; w.impulse = 3.6; w.cooldown = 0.12; w.automatic = true; w.max_penetrations = 3; return w

func fire(from: Vector3, dir: Vector3, world: Node3D) -> void:
	if not ready_to_fire():
		return
	_start_cd()
	for p in pellets:
		var d := dir
		if spread > 0.0:
			d = (dir + Vector3(randfn(0.0, spread), randfn(0.0, spread), randfn(0.0, spread))).normalized()
		_trace_round(from, d, world)

func _trace_round(from: Vector3, dir: Vector3, world: Node3D) -> void:
	var remaining := energy
	var origin := from
	var exclude: Array = []
	var pen := 0
	while pen <= max_penetrations and remaining > 0.05:
		var to := origin + dir * range_m
		var hit := Weapon.ray_body(world, origin, to, exclude)
		if hit.is_empty():
			return
		var col = hit.collider
		if col is RigidBody3D and col.has_meta("subject"):
			var subject: Subject = col.get_meta("subject")
			var zi := HitZone.info(col.get_meta("zone"))
			subject.apply_hit(col, hit.position, dir, Wound.Kind.GUNSHOT, remaining, impulse)
			# energy bleeds off against the zone toughness; the rest exits
			remaining -= float(zi.toughness)
			exclude.append(col.get_rid())
			origin = hit.position + dir * 0.05
			pen += 1
		else:
			return  # hit world geometry; stop
