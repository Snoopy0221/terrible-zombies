class_name MeleeWeapon
extends Weapon
## Melee. Three behaviours:
##  - STAB: deep, embeds (plugs the wound) until withdrawn (alt_fire).
##  - BLUNT: impact by deceleration, fractures, breaks bone without opening skin.
##  - CUT: slicing; across the neck severs the cord.

var kind: int = Wound.Kind.STAB
var energy: float = 1.0
var impulse: float = 4.0
var reach_m: float = 1.6
var _last_subject: Subject = null

# Melee carries real swing momentum: a blunt pipe can genuinely stagger/knock
# down (bigger impulse than a bullet), a thrust less so.
static func spike() -> MeleeWeapon:
	var w := MeleeWeapon.new(); w.display_name = "Spike"
	w.kind = Wound.Kind.STAB; w.energy = 1.2; w.impulse = 6.0; return w

static func pipe() -> MeleeWeapon:
	var w := MeleeWeapon.new(); w.display_name = "Pipe"
	w.kind = Wound.Kind.BLUNT; w.energy = 1.4; w.impulse = 22.0; w.cooldown = 0.45; return w

static func machete() -> MeleeWeapon:
	var w := MeleeWeapon.new(); w.display_name = "Machete"
	w.kind = Wound.Kind.CUT; w.energy = 1.6; w.impulse = 10.0; w.cooldown = 0.4; return w

func fire(from: Vector3, dir: Vector3, world: Node3D) -> void:
	if not ready_to_fire():
		return
	_start_cd()
	var hit := Weapon.ray_body(world, from, from + dir * reach_m)
	if hit.is_empty():
		return
	var col = hit.collider
	if col is RigidBody3D and col.has_meta("subject"):
		var subject: Subject = col.get_meta("subject")
		subject.apply_hit(col, hit.position, dir, kind, energy, impulse)
		_last_subject = subject

## Withdraw an embedded blade -> reopens the stab wound.
func alt_fire(_from: Vector3, _dir: Vector3, _world: Node3D) -> void:
	if kind == Wound.Kind.STAB and is_instance_valid(_last_subject):
		_last_subject.withdraw_blades()
