class_name ZombieGaitStyle
extends RefCounted
## How one zombie carries itself on its feet: a walk style and a run style,
## picked at random when it's built, plus a little jitter so no two of the
## same style match exactly. Only the pose targets change (arms, stoop, head,
## how high the feet lift, a sway): speed, balance and hit reactions don't.
## ZombieBody reads the values in _arm_target, _place_anchors, _drive_muscles
## and _drive_gait; the defaults below reproduce the original gait.
##
## Signs follow ZombieBody: arm x < 0 raises the arm forward, forearm x < 0
## bends the elbow, head/neck x > 0 drops the chin, z tilts sideways.

enum Walk { REACHER, DANGLER, ONE_ARM, LURCHER, SHUFFLER, LIMPER }
enum Run { SPRINTER, FLAILER, LUNGER, HUNCHED }

var walk: Walk = Walk.REACHER
var run: Run = Run.SPRINTER

# Walking.
var arm_lift := {"l": 0.22, "r": 0.22}   ## arms held up ahead (radians); 0 hangs
var arm_out := {"l": 0.15, "r": 0.15}    ## arms held out from the sides
var elbow := {"l": 0.0, "r": 0.0}        ## extra elbow bend
var arm_bob := 1.0                       ## scale on the swing with the steps
var arm_sway := 1.0                      ## scale on the slow drift
var hunch := 0.0                         ## extra stoop (radians)
var roll := 0.18                         ## torso rolls side to side with the steps (radians): the weight landing on each leg
var twist := 0.08                        ## shoulders twist with the steps (radians)
var lurch := 0.05                        ## extra stoop that pitches forward as each foot lands
var lean_side := 0.0                     ## a constant list to one side (radians)
var head_drop := 0.0                     ## chin down (radians), split over neck and head
var head_tilt := 0.0                     ## head cocked to one side
var head_loll := 0.1                     ## slow roll of a heavy head (radians)
var foot_lift := {"l": 1.0, "r": 1.0}    ## scale on how high each foot clears the ground
var cadence := 1.0                       ## scale on the stride time (more = slower steps)

# Running.
var pump := 1.0                          ## scale on the arm pump
var run_arm_lift := 0.0                  ## arms raised ahead instead of pumping low
var run_arm_out := 0.0
var run_elbow := 1.0                     ## scale on the running elbow bend
var run_lean := 0.0                      ## extra forward lean
var run_head_drop := 0.0


## Each zombie model moves its own way: model (look file name) -> [walk,
## run, arm temperament (ZombieArmMotion.Temper), overrides]. Only a little
## jitter goes on top, so you can tell them apart by how they move.
const MODELS := {
	# Stiff, reaching ahead low, a steady plod; lunges with its arms out when it runs.
	"office_worker": [Walk.REACHER, Run.LUNGER, 2, {"cadence": 1.0, "hunch": 0.04, "roll": 0.12, "twist": 0.05}],
	# Big and heavy: bent right over, arms dead and out, slow dragging steps.
	"construction_worker": [Walk.DANGLER, Run.HUNCHED, 3, {"cadence": 1.15, "hunch": 0.26, "roll": 0.26, "lurch": 0.12}],
	# Frail and twitchy: bent over to one side, head cocked hard, quick little steps.
	"hospital_patient": [Walk.ONE_ARM, Run.FLAILER, 1, {"cadence": 0.9, "head_loll": 0.22, "foot_lift": {"l": 0.6, "r": 0.6}}],
	# A waddle: rolls far side to side, arms held wide, very slow.
	"bloated": [Walk.LURCHER, Run.HUNCHED, 0, {"cadence": 1.28, "roll": 0.42, "twist": 0.1, "lurch": 0.06,
			"arm_out": {"l": 0.34, "r": 0.34}, "hunch": 0.02}],
	# Upright and quick, elbows still bent from running, never still.
	"jogger": [Walk.SHUFFLER, Run.SPRINTER, 1, {"cadence": 0.86, "hunch": -0.02, "foot_lift": {"l": 1.0, "r": 1.0},
			"elbow": {"l": -0.45, "r": -0.45}, "arm_lift": {"l": 0.05, "r": 0.05}, "pump": 1.2, "roll": 0.1}],
	# A limp on one leg and a lean over it, grabbing.
	"cop": [Walk.LIMPER, Run.SPRINTER, 2, {"cadence": 1.08, "lurch": 0.14}],
}

var temper := -1   ## the arm temperament for this model (ZombieArmMotion.Temper), -1 = random


## The style for this zombie's model, or a random one for a model not listed.
static func for_look(look: Resource) -> ZombieGaitStyle:
	var key := ""
	if look:
		key = look.resource_path.get_file().get_basename()
	if not MODELS.has(key):
		return pick()
	var entry: Array = MODELS[key]
	var s := ZombieGaitStyle.new()
	s.walk = entry[0]
	s.run = entry[1]
	s.temper = entry[2]
	s._apply_walk()
	s._apply_run()
	for prop: String in (entry[3] as Dictionary):
		var v = entry[3][prop]
		s.set(prop, (v as Dictionary).duplicate() if v is Dictionary else v)
	s._jitter(0.5)
	return s


static func pick() -> ZombieGaitStyle:
	var s := ZombieGaitStyle.new()
	s.walk = randi() % Walk.size() as Walk
	s.run = randi() % Run.size() as Run
	s._apply_walk()
	s._apply_run()
	s._jitter(1.0)
	return s


func _apply_walk() -> void:
	# Like motion-captured zombies: the arms mostly hang, low and a little out
	# from the body, elbows soft; the torso does the moving (a lean to one side,
	# a twist and a lurch forward over each step) and the head hangs cocked.
	var side := "l" if randf() < 0.5 else "r"
	var other := "r" if side == "l" else "l"
	var sgn := 1.0 if side == "l" else -1.0
	head_tilt = randf_range(0.12, 0.3) * (1.0 if randf() < 0.5 else -1.0)
	match walk:
		Walk.REACHER:   # arms a little up ahead, low, clawed
			arm_lift = {"l": 0.18, "r": 0.12}
			arm_out = {"l": 0.12, "r": 0.12}
			elbow = {"l": -0.22, "r": -0.22}
			hunch = 0.08
		Walk.DANGLER:   # arms hang dead and out, head down, heavy stoop
			arm_lift = {"l": -0.2, "r": -0.2}
			arm_out = {"l": 0.24, "r": 0.24}
			elbow = {"l": -0.1, "r": -0.1}
			arm_bob = 1.8
			arm_sway = 1.6
			hunch = 0.2
			roll = 0.22
			head_drop = 0.35
			head_loll = 0.18
		Walk.ONE_ARM:   # bent over to one side, that arm swinging low ahead
			arm_lift = {side: 0.22, other: -0.2}
			arm_out = {side: 0.04, other: 0.26}
			elbow = {side: -0.12, other: -0.15}
			hunch = 0.24
			lean_side = 0.22 * sgn
			twist = 0.16
			head_tilt = 0.3 * sgn
		Walk.LURCHER:   # pitches forward and rolls over each step
			arm_lift = {"l": -0.08, "r": -0.08}
			arm_out = {"l": 0.22, "r": 0.22}
			roll = 0.32
			twist = 0.2
			lurch = 0.16
			hunch = 0.14
			cadence = 1.08
		Walk.SHUFFLER:  # more upright, feet barely leave the floor
			arm_lift = {"l": 0.0, "r": 0.0}
			arm_out = {"l": 0.16, "r": 0.16}
			elbow = {"l": -0.3, "r": -0.3}
			hunch = 0.02
			roll = 0.16
			foot_lift = {"l": 0.45, "r": 0.45}
		Walk.LIMPER:    # one leg drags, the body lists over it
			arm_lift = {"l": -0.1, "r": -0.1}
			arm_out = {side: 0.28, other: 0.14}
			roll = 0.24
			lurch = 0.1
			hunch = 0.12
			foot_lift = {side: 0.35, other: 1.15}
			lean_side = 0.16 * sgn
			cadence = 1.1


func _apply_run() -> void:
	match run:
		Run.SPRINTER:   # arms pumping hard
			pump = 1.0
		Run.FLAILER:    # arms thrown up and out, wild
			pump = 1.15
			run_arm_lift = 0.3
			run_arm_out = 0.2
			run_elbow = 0.5
		Run.LUNGER:     # arms out ahead, reaching for you as it comes
			pump = 0.3
			run_arm_lift = 0.7
			run_elbow = 0.15
			run_lean = 0.08
		Run.HUNCHED:    # bent right over, arms swinging low
			pump = 0.75
			run_arm_lift = -0.1
			run_elbow = 0.6
			run_lean = 0.14
			run_head_drop = -0.2   # head up to see where it's going


func _jitter(amount: float) -> void:
	var a := amount
	for k in ["l", "r"]:
		arm_lift[k] = float(arm_lift[k]) + randf_range(-0.06, 0.06) * a
		elbow[k] = float(elbow[k]) + randf_range(-0.06, 0.03) * a
	hunch += randf_range(-0.03, 0.04) * a
	head_drop += randf_range(-0.05, 0.08) * a
	head_tilt += randf_range(-0.08, 0.08) * a
	head_loll *= 1.0 + randf_range(-0.4, 0.4) * a
	roll *= 1.0 + randf_range(-0.2, 0.25) * a
	twist *= 1.0 + randf_range(-0.3, 0.3) * a
	if randf() < 0.5 and lean_side == 0.0:
		lean_side = randf_range(-0.12, 0.12)   # many list to one side
	cadence *= 1.0 + randf_range(-0.06, 0.06) * a
	pump *= 1.0 + randf_range(-0.1, 0.1) * a
	run_lean += randf_range(-0.03, 0.03) * a
