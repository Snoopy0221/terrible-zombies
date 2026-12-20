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
var arm_out := {"l": 0.0, "r": 0.0}      ## arms held out from the sides
var elbow := {"l": 0.0, "r": 0.0}        ## extra elbow bend
var arm_bob := 1.0                       ## scale on the swing with the steps
var arm_sway := 1.0                      ## scale on the slow drift
var hunch := 0.0                         ## extra stoop (radians)
var roll := 0.0                          ## torso rolls side to side with the steps (radians)
var lean_side := 0.0                     ## a constant list to one side (radians)
var head_drop := 0.0                     ## chin down (radians), split over neck and head
var head_tilt := 0.0                     ## head cocked to one side
var foot_lift := {"l": 1.0, "r": 1.0}    ## scale on how high each foot clears the ground
var cadence := 1.0                       ## scale on the stride time (more = slower steps)

# Running.
var pump := 1.0                          ## scale on the arm pump
var run_arm_lift := 0.0                  ## arms raised ahead instead of pumping low
var run_arm_out := 0.0
var run_elbow := 1.0                     ## scale on the running elbow bend
var run_lean := 0.0                      ## extra forward lean
var run_head_drop := 0.0


static func pick() -> ZombieGaitStyle:
	var s := ZombieGaitStyle.new()
	s.walk = randi() % Walk.size() as Walk
	s.run = randi() % Run.size() as Run
	s._apply_walk()
	s._apply_run()
	s._jitter()
	return s


func _apply_walk() -> void:
	var side := "l" if randf() < 0.5 else "r"
	var other := "r" if side == "l" else "l"
	match walk:
		Walk.REACHER:   # the classic: both arms out ahead
			arm_lift = {"l": 0.42, "r": 0.42}
			elbow = {"l": -0.05, "r": -0.05}
		Walk.DANGLER:   # arms hang dead, head down, heavy stoop
			arm_lift = {"l": -0.02, "r": -0.02}
			arm_bob = 1.8
			arm_sway = 1.6
			hunch = 0.12
			head_drop = 0.35
		Walk.ONE_ARM:   # one arm reaching, the other hanging
			arm_lift = {side: 0.55, other: 0.0}
			elbow = {side: 0.0, other: -0.15}
			arm_out = {side: 0.0, other: 0.08}
			head_tilt = 0.2 if side == "l" else -0.2
		Walk.LURCHER:   # rolls side to side over each step
			arm_lift = {"l": 0.12, "r": 0.12}
			arm_out = {"l": 0.12, "r": 0.12}
			roll = 0.12
			hunch = 0.06
			cadence = 1.08
		Walk.SHUFFLER:  # upright, feet barely leave the floor
			arm_lift = {"l": 0.28, "r": 0.28}
			elbow = {"l": -0.25, "r": -0.25}
			hunch = -0.06
			foot_lift = {"l": 0.45, "r": 0.45}
			head_drop = -0.1
		Walk.LIMPER:    # one leg drags, the body lists over it
			arm_lift = {"l": 0.15, "r": 0.15}
			foot_lift = {side: 0.35, other: 1.15}
			lean_side = 0.08 if side == "l" else -0.08
			arm_out = {side: 0.1, other: 0.0}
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


func _jitter() -> void:
	for k in ["l", "r"]:
		arm_lift[k] = float(arm_lift[k]) + randf_range(-0.06, 0.06)
		elbow[k] = float(elbow[k]) + randf_range(-0.06, 0.03)
	hunch += randf_range(-0.03, 0.04)
	head_drop += randf_range(-0.05, 0.08)
	head_tilt += randf_range(-0.08, 0.08)
	cadence *= randf_range(0.94, 1.06)
	pump *= randf_range(0.9, 1.1)
	run_lean += randf_range(-0.03, 0.03)
