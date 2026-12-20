class_name Anatomy
extends RefCounted
## Physiological state of one subject. There is no HP bar — death emerges from
## blood loss, brain oxygen, airway and spinal-cord state.

signal died(cause: String)
signal wound_added(wound: Wound)

const BLOOD_CAPACITY := 5000.0   ## mL
const CRITICAL_LINE := 0.40      ## exsanguination death at 40% volume remaining

var blood_ml: float = BLOOD_CAPACITY
var brain_oxygen: float = 1.0    ## 1 = fully oxygenated, 0 = brain death
var airway_damage: float = 0.0   ## 0..1 throttles oxygenation
var cervical_cord_cut: bool = false
var cord_stun: float = 0.0       ## seconds of transient paralysis
var brainstem_destroyed: bool = false
var alive: bool = true
var cause_of_death: String = ""

var wounds: Array[Wound] = []

func blood_fraction() -> float:
	return blood_ml / BLOOD_CAPACITY

## Oxygen delivery to the brain = circulation (blood fraction above the critical
## line) modulated by the airway.
func brain_perfusion() -> float:
	var circ := clampf((blood_fraction() - CRITICAL_LINE) / (1.0 - CRITICAL_LINE), 0.0, 1.0)
	return circ * (1.0 - clampf(airway_damage, 0.0, 1.0))

func add_wound(w: Wound) -> void:
	wounds.append(w)
	wound_added.emit(w)

func paralysed() -> bool:
	return cervical_cord_cut or cord_stun > 0.0

func tick(delta: float) -> void:
	if not alive:
		return
	if cord_stun > 0.0:
		cord_stun = maxf(0.0, cord_stun - delta)

	# 1. Bleeding (sum of all open bleeders).
	var lost := 0.0
	for w in wounds:
		lost += w.tick(delta)
	blood_ml = maxf(0.0, blood_ml - lost)

	# 2. Brain oxygen chases perfusion; starves when perfusion is low.
	var target := brain_perfusion()
	if brainstem_destroyed:
		brain_oxygen = 0.0
	elif target < brain_oxygen:
		brain_oxygen = maxf(0.0, brain_oxygen - (brain_oxygen - target) * delta * 0.5 - delta * 0.08)
	else:
		brain_oxygen = minf(1.0, brain_oxygen + (target - brain_oxygen) * delta * 0.3)

	# 3. Death triggers (critical blood loss / brain death / brainstem).
	if blood_fraction() <= CRITICAL_LINE:
		_die("exsanguination")
	elif brain_oxygen <= 0.0:
		_die("brain death" if not brainstem_destroyed else "brainstem destroyed")

func _die(cause: String) -> void:
	if not alive:
		return
	alive = false
	cause_of_death = cause
	died.emit(cause)

func status_line() -> String:
	if not alive:
		return "DECEASED — %s" % cause_of_death
	return "blood %d%%   O2 %d%%   airway %d%%   %s" % [
		roundi(blood_fraction() * 100.0),
		roundi(brain_oxygen * 100.0),
		roundi(airway_damage * 100.0),
		("CORD SEVERED" if cervical_cord_cut else ("STUNNED" if cord_stun > 0.0 else "upright")),
	]
