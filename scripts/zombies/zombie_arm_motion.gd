class_name ZombieArmMotion
extends RefCounted
## What a zombie's arms are doing from moment to moment, on top of the pose
## its walk style holds them in (ZombieGaitStyle). Each arm runs its own
## string of motions, chosen at random by the zombie's temperament:
##
##   HOLD    stays in the style's pose, drifting a little
##   DROP    the arm gives out and hangs dead, swinging loose with the steps
##   RAISE   it comes up and reaches out ahead
##   CLAW    grasping at the air: reaches out, the elbow snapping open and
##           shut (far likelier when the player is close)
##   SWING   heavy, loose pendulum swings with the stride
##   TWITCH  a sudden jerk that settles back
##
## The arm moves to each new goal through a spring that's a touch under
## damped, so it eases off, overshoots a little and sags back like dead
## weight instead of snapping to the new pose. A loose arm also gets less
## muscle tone, so the physics swings it.
##
## Output per side (see ZombieBody._arm_target): lift (radians, + raises the
## arm forward), out (+ away from the body), elbow (- bends), tone (scale on
## the arm's muscles).

enum Act { HOLD, DROP, RAISE, CLAW, SWING, TWITCH }
enum Temper { SLUGGISH, RESTLESS, GRABBY, LIMP }

const NEAR := 4.5            ## m: inside this the player is close enough to grab at
const CLAW_RATE := 5.5       ## rad/s of the grasping cycle
const TWITCH_TIME := 0.28

var temper: Temper = Temper.SLUGGISH
## Spring of the arm toward its goal: stiffer is quicker. Damping ratio < 1 overshoots.
var stiffness := 30.0
var damping_ratio := 0.65
var weights := {}           ## Act -> chance weight
var hold_time := Vector2(1.6, 4.0)   ## s each motion lasts (min, max)

var lift := {"l": 0.0, "r": 0.0}
var out := {"l": 0.0, "r": 0.0}
var elbow := {"l": 0.0, "r": 0.0}
var tone := {"l": 1.0, "r": 1.0}

var _arms := {}   ## side -> Arm


## Where one arm is in its string of motions.
class Arm:
	var act: Act = Act.HOLD
	var t := 0.0                   ## seconds into it
	var dur := 1.0                 ## and how long it lasts
	var pos := Vector3.ZERO        ## (lift, out, elbow), sprung toward the motion's goal
	var vel := Vector3.ZERO
	var kick := Vector3.ZERO       ## a twitch still to be added to vel
	var salt := randf() * 10.0


static func pick(walk: int, temper := -1) -> ZombieArmMotion:
	var m := ZombieArmMotion.new()
	# The walk style leans the temperament: danglers go limp, reachers grab.
	var t := randi() % Temper.size()
	if walk == ZombieGaitStyle.Walk.DANGLER and randf() < 0.6:
		t = Temper.LIMP
	elif walk == ZombieGaitStyle.Walk.REACHER and randf() < 0.5:
		t = Temper.GRABBY
	if temper >= 0:
		t = temper   # this zombie's model has its own (ZombieGaitStyle.MODELS)
	m.temper = t as Temper
	match m.temper:
		Temper.SLUGGISH:   # slow, heavy, mostly holds and drops
			m.stiffness = randf_range(16.0, 24.0)
			m.damping_ratio = 0.75
			m.weights = {Act.HOLD: 3.0, Act.DROP: 2.5, Act.RAISE: 0.6, Act.CLAW: 0.2, Act.SWING: 2.5, Act.TWITCH: 0.3}
			m.hold_time = Vector2(2.5, 5.5)
		Temper.RESTLESS:   # never still: twitches, claws, swings
			m.stiffness = randf_range(45.0, 70.0)
			m.damping_ratio = 0.5
			m.weights = {Act.HOLD: 1.5, Act.DROP: 1.0, Act.RAISE: 0.8, Act.CLAW: 0.6, Act.SWING: 2.0, Act.TWITCH: 1.6}
			m.hold_time = Vector2(0.9, 2.4)
		Temper.GRABBY:     # arms up and grasping
			m.stiffness = randf_range(30.0, 45.0)
			m.damping_ratio = 0.6
			m.weights = {Act.HOLD: 2.0, Act.DROP: 0.6, Act.RAISE: 2.0, Act.CLAW: 1.0, Act.SWING: 1.2, Act.TWITCH: 0.5}
			m.hold_time = Vector2(1.5, 3.5)
		Temper.LIMP:       # dead weight, swinging
			m.stiffness = randf_range(14.0, 22.0)
			m.damping_ratio = 0.45
			m.weights = {Act.HOLD: 1.0, Act.DROP: 3.0, Act.RAISE: 0.3, Act.CLAW: 0.2, Act.SWING: 3.5, Act.TWITCH: 0.4}
			m.hold_time = Vector2(2.0, 5.0)
	for side in ["l", "r"]:
		var arm := Arm.new()
		arm.dur = randf_range(0.3, 2.0)
		m._arms[side] = arm
	return m


## Advances both arms. phase: the stride phase (0..1); near: distance to the
## player in metres (INF if none); walking: 0..1 how much it's moving.
func tick(delta: float, phase: float, near: float, walking: float) -> void:
	var close := near < NEAR
	for side: String in _arms:
		var a: Arm = _arms[side]
		a.t += delta
		if a.t >= a.dur or (close and (a.act == Act.HOLD or a.act == Act.DROP or a.act == Act.SWING) and randf() < delta * 1.5):
			_next(a, close)
		var act := a.act
		var k := a.t
		var sd := a.salt
		var opp := 0.0 if side == "l" else 0.5
		var goal: Vector3   # (lift, out, elbow)
		var arm_tone := 1.0
		match act:
			Act.HOLD:   # carried loosely: swings a little with the stride
				var hs := sin(TAU * (phase + opp))
				goal = Vector3(0.14 * hs * walking + 0.05 * sin(k * 0.8 + sd), 0.03 * sin(k * 0.6 + sd * 2.0),
						-0.06 * (1.0 + sin(k * 1.1 + sd)))
				arm_tone = 0.7
			Act.DROP:
				goal = Vector3(-0.6, -0.04, 0.12)
				arm_tone = 0.25   # hangs on almost nothing: the steps swing it
			Act.RAISE:
				goal = Vector3(0.16 + 0.06 * sin(k * 1.4 + sd) + (0.06 if close else 0.0), -0.08, -0.15 + 0.1 * sin(k * 0.9 + sd))
			Act.CLAW:
				var c := sin(k * CLAW_RATE + sd + opp * PI)   # the arms grab in turn
				goal = Vector3(0.1 + 0.1 * c, 0.03 * c, -0.08 - 0.32 * (0.5 + 0.5 * sin(k * CLAW_RATE * 1.3 + sd)))
				arm_tone = 1.15
			Act.SWING:
				var sw := sin(TAU * (phase + opp))
				goal = Vector3(-0.35 + 0.45 * sw * maxf(walking, 0.35), 0.05 * absf(sw), 0.05 - 0.12 * maxf(sw, 0.0))
				arm_tone = 0.4
			Act.TWITCH:
				goal = Vector3.ZERO
		# Spring toward the goal (with any twitch kick), a little under damped.
		var pos := a.pos
		var vel := a.vel
		var w := sqrt(stiffness)
		var acc := (goal - pos) * stiffness - vel * (2.0 * damping_ratio * w)
		vel += acc * delta
		vel += a.kick
		a.kick = Vector3.ZERO
		pos += vel * delta
		a.pos = pos
		a.vel = vel
		lift[side] = pos.x
		out[side] = pos.y
		elbow[side] = minf(pos.z, 0.25)
		tone[side] = move_toward(float(tone[side]), arm_tone, delta * 2.0)


func _next(a: Arm, close: bool) -> void:
	var w := weights.duplicate()
	if close:   # the player's right there: grab for them
		w[Act.CLAW] = float(w[Act.CLAW]) * 3.0 + 4.0
		w[Act.RAISE] = float(w[Act.RAISE]) * 2.0 + 2.0
		w[Act.DROP] = float(w[Act.DROP]) * 0.15
		w[Act.SWING] = float(w[Act.SWING]) * 0.2
	var total := 0.0
	for k in w:
		total += float(w[k])
	var r := randf() * total
	var act := Act.HOLD
	for k in w:
		r -= float(w[k])
		if r <= 0.0:
			act = k
			break
	a.act = act
	a.t = 0.0
	a.dur = TWITCH_TIME if act == Act.TWITCH else randf_range(hold_time.x, hold_time.y)
	if act == Act.TWITCH:
		# A jolt in a random direction: up and out, or a jerk of the elbow.
		a.kick = Vector3(randf_range(-1.5, 2.0), randf_range(-0.5, 0.8), randf_range(-1.8, 0.6)) * sqrt(stiffness) * 0.3
