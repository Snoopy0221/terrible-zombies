class_name Subject
extends Node3D
## Active-ragdoll humanoid with gait/lean locomotion. Its subsystems:
##   Stand/Support   — pelvis footing carries + moves COM
##   Gait/Stride     — gait phase, period, step length drive foot plant & swing
##   Lean            — lean sets travel; leaning early biases the step
##   Balance         — centre of mass vs support polygon -> catch-step/fall
##   Brace/Catch     — step toward a fall to recover
##   Recovery        — staged get-up when fallen & viable
##   Posture         — per-region muscle authority holds the upright pose
##   Reactions       — Pain/reach (grab the wound), Guard (cover it),
##                     Stumble/Buckle (knees give), Brace (catch a fall), Twitch,
##                     Writhe, Reel
##   Death           — authority -> 0, the whole stack goes slack (full ragdoll)
## Rig-geometric values (stand height) are scaled to this skeleton; the rest are tuned.

enum State { STAND, WALK, FALLEN, RECOVER, DEAD }

## Integration hooks — connect these to drive gore, audio, score, AI, etc. from any
## project without this class knowing about them. (Blood visuals also auto-bind via the
## "blood" group if a BloodSystem is in the scene, but it is entirely optional.)
signal wounded(zone: int, kind: int, energy: float, world_pos: Vector3)
signal limb_severed(part: String, world_pos: Vector3)
signal died
signal fell
signal got_up

const SEVER_THRESHOLD := 6.0

# --- designer-facing tuning (override per instance in the Inspector or in code) ---
@export_group("Tuning")
@export var walk_speed: float = MOVE_SPEED       ## travel speed, m/s
@export var stand_height: float = STAND_HEIGHT   ## pelvis height when standing, m
@export var strength: float = 1.0                ## master multiplier on postural drive
@export var sever_threshold: float = SEVER_THRESHOLD  ## limb damage before a part comes off

# --- footing / support (Stand*/Support*) ---
const STAND_HEIGHT := 0.92       ## pelvis target height (0.72 on a smaller rig)
const STAND_PROBE := 1.5
const SUPPORT_SPRING := 2200.0   ## support spring (force cap 2200)
const SUPPORT_DAMP := 380.0
const ROOT_KP := 1600.0          ## how firmly the pelvis tracks its upright anchor
const ROOT_KD := 130.0
const ROOT_LEAD := 0.5           ## anchor never leads the pelvis by more than this (m)
const MOVE_ACCEL := 6.0           ## gait acceleration cap
const MOVE_SPEED := 1.4           ## walk speed, m/s
const TRAVEL_GAIN := 1.6          ## horizontal footing push toward desired velocity
# --- posture muscles ---
const ORIENT_P := 16.0
const ORIENT_D := 10.0
const AUTH_AXIAL := 1.0
const AUTH_LEG := 1.0
const AUTH_ARM := 0.7            ## arms settle and hang at the sides instead of flailing
const TORQUE_PER_KG := 55.0
const UPRIGHT_GAIN := 2.2        ## extra upright authority for pelvis+torso (anti-tip)
# --- gait / stride (Gait*/Stride*/Foot*) ---
const HIP_SPREAD := 0.10         ## matches the rig's hip width
const STEP_PERIOD := 0.52        ## step period at base speed (full stride is 2x)
const STEP_LIFT := 0.08          ## swing foot lift, m
const STEP_LEN_SCALE := 0.55     ## walk step length lands ~0.25-0.3 m
const FOOT_KP := 2400.0          ## foot drive to the target
const FOOT_KD := 140.0
const FOOT_FORCE_MAX := 900.0    ## foot drive force cap
const STANCE_HALF := 0.10        ## how far behind->ahead the stance foot rolls
# --- balance / catch ---
const SUPPORT_RADIUS := 0.22     ## support polygon half-width before COM is "beyond"
const CATCH_LINE := 0.6          ## catch-step only when genuinely off balance (not every step)
const FALL_LINE := 2.4           ## give up and fall only when far past recovery
const CATCH_DIST := 0.30         ## catch-step reach toward the fall
const RECOVER_DELAY := 1.1       ## seconds braced before trying to get up
# --- injury reactions (Pain/Guard/Stumble/Brace/Twitch/Reel/Writhe) ---
const PAIN_NOTICE := 0.12        ## pain level it starts reacting at
const PAIN_RISE := 3.0           ## pain spikes fast on a fresh wound
const PAIN_DECAY := 0.25         ## then eases off
const REACH_FORCE := 140.0       ## involuntary reach: the hand pulled to the wound
const GUARD_RISE := 0.5          ## guard build-up rate
const GUARD_FORCE := 100.0       ## hands held protectively over the hurt area
const BUCKLE_TIME := 4.0         ## max stumble before it's a fall
const BRACE_FORCE_MAX := 620.0   ## bracing-arm force cap (N)
const TWITCH_RATE := 7.31        ## base spasm rate
const TWITCH_FORCE := 40.0
const WRITHE_HI := 0.26          ## pain level it writhes at
const REEL_DECAY := 8.0          ## recoil fades quickly

var anatomy := Anatomy.new()
var bodies: Dictionary = {}
var joints: Dictionary = {}
var limb_damage: Dictionary = {}
var region: Dictionary = {}

var state: int = State.STAND
var move_target = null            ## Variant: Vector3 destination, or null = stand
var desired_vel := Vector3.ZERO
var _flinch := 0.0
var _spray := 0.0
var _phase := 0.0                 ## gait phase in [0,1)
var _plant := {"leg_l": Vector3.ZERO, "leg_r": Vector3.ZERO}  ## world foot plant spots
var _fallen_t := 0.0
var _root := Vector3.ZERO     ## the upright anchor the pelvis follows
var _assist := 0.0            ## 0..1 postural assistance ramp (smooth stand / get-up)
var _knockdown := 0.0         ## seconds of forced limp after a heavy hit
var _was_active := false
var _was_alive := true
# reaction state
var _pain := 0.0              ## current pain level (drives reach/guard/writhe)
var _pain_body := ""          ## body the worst wound is on (reach/guard target)
var _pain_local := Vector3.ZERO  ## wound spot in that body's local space (exact reach point)
var _pain_hand := ""          ## hand doing the involuntary reach
var _guard := 0.0             ## sustained guard/protect level 0..1
var _buckle := {"l": 0.0, "r": 0.0}  ## per-leg "knee gives" timers
var _twitch_t := 0.0
var _reel := Vector3.ZERO     ## decaying recoil from the last blow
var _writhe_phase := 0.0
# staged recovery
var _recovering := false
var _rstage := 0              ## 0 push & roll up, 1 gather onto knees, 2 rise off knees
var _rstage_t := 0.0
var _rise_h := 0.0            ## current ramped pelvis-height target
var _rise_attempts := 0
# impaled (a blade left in): a labelled behaviour state until withdrawn
var _impaled := false
var _impaled_jerk_t := 0.0

# name, local_pos, radius, length, mass, zone, parent, region, shape
# Articulated capsule mannequin (matches the original's look): tapered torso, thin
# neck, round head, 2-segment arms with hands held at the sides, 2-segment legs with
# flat feet. Limbs sit out from the body so nothing fuses into a blob.
const SKELETON := [
	["pelvis", Vector3(0, 0.92, 0), 0.14, 0.16, 11.0, HitZone.Zone.PELVIS, "", "axial", "capsule"],
	["torso",  Vector3(0, 1.24, 0), 0.165, 0.40, 22.0, HitZone.Zone.CHEST,  "pelvis", "axial", "capsule"],
	["neck",   Vector3(0, 1.50, 0), 0.05, 0.05, 1.5,  HitZone.Zone.NECK,   "torso",  "axial", "capsule"],
	["head",   Vector3(0, 1.62, 0), 0.115, 0.0, 4.5,  HitZone.Zone.HEAD,   "neck",   "axial", "sphere"],
	["arm_l",  Vector3(-0.255, 1.36, 0), 0.052, 0.24, 2.4, HitZone.Zone.ARM_L, "torso", "arm", "capsule"],
	["arm_r",  Vector3(0.255, 1.36, 0),  0.052, 0.24, 2.4, HitZone.Zone.ARM_R, "torso", "arm", "capsule"],
	["forearm_l", Vector3(-0.265, 1.08, 0), 0.047, 0.24, 1.7, HitZone.Zone.ARM_L, "arm_l", "arm", "capsule"],
	["forearm_r", Vector3(0.265, 1.08, 0),  0.047, 0.24, 1.7, HitZone.Zone.ARM_R, "arm_r", "arm", "capsule"],
	["hand_l", Vector3(-0.265, 0.92, 0), 0.055, 0.0, 0.5, HitZone.Zone.ARM_L, "forearm_l", "arm", "sphere"],
	["hand_r", Vector3(0.265, 0.92, 0),  0.055, 0.0, 0.5, HitZone.Zone.ARM_R, "forearm_r", "arm", "sphere"],
	["thigh_l", Vector3(-0.10, 0.60, 0), 0.08, 0.32, 8.0, HitZone.Zone.LEG_L, "pelvis", "leg", "capsule"],
	["thigh_r", Vector3(0.10, 0.60, 0),  0.08, 0.32, 8.0, HitZone.Zone.LEG_R, "pelvis", "leg", "capsule"],
	["shin_l", Vector3(-0.10, 0.26, 0), 0.06, 0.32, 5.0, HitZone.Zone.LEG_L, "thigh_l", "leg", "capsule"],
	["shin_r", Vector3(0.10, 0.26, 0),  0.06, 0.32, 5.0, HitZone.Zone.LEG_R, "thigh_r", "leg", "capsule"],
	["foot_l", Vector3(-0.10, 0.035, 0.05), 0.05, 0.19, 1.2, HitZone.Zone.LEG_L, "shin_l", "foot", "box"],
	["foot_r", Vector3(0.10, 0.035, 0.05),  0.05, 0.19, 1.2, HitZone.Zone.LEG_R, "shin_r", "foot", "box"],
]

func _ready() -> void:
	add_to_group("subject")
	_build()

func _build() -> void:
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.82, 0.66, 0.56)
	for b in SKELETON:
		var nm: String = b[0]
		var body := RigidBody3D.new()
		body.name = nm
		body.mass = b[4]
		body.can_sleep = false
		body.linear_damp = 0.25
		body.angular_damp = 3.5 if b[7] == "arm" else 0.5   # damp the light arm chain so it hangs
		var shape := CollisionShape3D.new()
		var mi := MeshInstance3D.new()
		match b[8]:
			"sphere":
				var ss := SphereShape3D.new(); ss.radius = b[2]; shape.shape = ss
				var sm := SphereMesh.new(); sm.radius = b[2]; sm.height = b[2] * 2.0; mi.mesh = sm
			"box":
				var sz := Vector3(b[2] * 2.0, 0.06, b[3])
				var bs := BoxShape3D.new(); bs.size = sz; shape.shape = bs
				var bm := BoxMesh.new(); bm.size = sz; mi.mesh = bm
			_:
				var cap := CapsuleShape3D.new(); cap.radius = b[2]; cap.height = b[3] + b[2] * 2.0
				shape.shape = cap
				var cm := CapsuleMesh.new(); cm.radius = b[2]; cm.height = b[3] + b[2] * 2.0; mi.mesh = cm
		body.add_child(shape)
		mi.material_override = skin
		body.add_child(mi)
		add_child(body)
		body.global_position = global_position + b[1]
		body.set_meta("zone", b[5])
		body.set_meta("subject", self)
		bodies[nm] = body
		region[nm] = b[7]
		limb_damage[nm] = 0.0
	var all: Array = bodies.values()
	for i in all.size():
		for k in range(i + 1, all.size()):
			all[i].add_collision_exception_with(all[k])
	for b in SKELETON:
		if b[6] == "":
			continue
		var child: RigidBody3D = bodies[b[0]]
		var parent: RigidBody3D = bodies[b[6]]
		var j := PinJoint3D.new()
		add_child(j)
		# For a segment that hangs BELOW its parent (forearm, hand's wrist, thigh, shin),
		# pin at the segment's upper end — the real joint — so its mass swings below the
		# pivot and gravity keeps it hanging. Others (torso/neck/head/upper arm) use the
		# midpoint between the two centers.
		if child.global_position.y < parent.global_position.y and b[8] == "capsule":
			j.global_position = child.global_position + Vector3.UP * (b[3] * 0.5 + b[2])
		else:
			j.global_position = (child.global_position + parent.global_position) * 0.5
		j.node_a = parent.get_path()
		j.node_b = child.get_path()
		joints[b[0]] = j
	_plant["leg_l"] = bodies["foot_l"].global_position
	_plant["leg_r"] = bodies["foot_r"].global_position
	_root = bodies["pelvis"].global_position

func walk_to(p: Vector3) -> void:
	move_target = p

# ----- consciousness / viability -----
func _consciousness() -> float:
	if not anatomy.alive:
		return 0.0
	var c := clampf(anatomy.brain_oxygen, 0.0, 1.0)
	if anatomy.paralysed():
		c *= 0.05
	return c * (1.0 - _flinch)

func _leg_ok(side: String) -> bool:
	return joints.has("thigh_" + side) and joints.has("shin_" + side) and joints.has("foot_" + side)

func _can_stand() -> bool:
	return _leg_ok("l") or _leg_ok("r")

# ----- main loop -----
## While alive, conscious and standing on at least one leg, the body is actively held
## upright (anchor tracking + posture) and can walk. A heavy hit forces a brief limp
## (knockdown); losing consciousness or both legs makes it go fully limp. The _assist
## ramp fades drive in/out so standing up and collapsing look smooth, never a snap.
func _physics_process(delta: float) -> void:
	anatomy.tick(delta)
	_flinch = maxf(0.0, _flinch - delta * 2.5)
	_knockdown = maxf(0.0, _knockdown - delta)
	_decay_reactions(delta)
	var cons := _consciousness()
	var viable := anatomy.alive and cons > 0.2 and _can_stand() and _knockdown <= 0.0
	var pelvis_y: float = bodies["pelvis"].global_position.y
	var down: bool = pelvis_y < _ground_y() + stand_height * 0.45
	if viable and (_recovering or down):
		if not _recovering:
			_begin_recovery()
		_assist = minf(_assist + delta / 0.7, 1.0)
		_tick_recovery(delta, cons)                # staged get-up off the ground
		if not _recovering:
			_tick_active(delta, cons)              # finished rising this frame -> stand/walk
	elif viable:
		_recovering = false
		_assist = minf(_assist + delta / 0.7, 1.0)
		_tick_active(delta, cons)
	else:
		_recovering = false
		_assist = maxf(_assist - delta / 0.35, 0.0)
		state = State.DEAD if not anatomy.alive else State.FALLEN
		_root = bodies["pelvis"].global_position   # re-anchor where it lies, for a clean get-up
		if _assist > 0.01:
			_drive_posture(cons * _assist * 0.5)   # fade muscle tone out
		_drive_writhe(delta, cons)                 # writhe in pain while down
		_drive_brace(cons)                         # throw an arm out if dropping
	var active := viable and not _recovering
	# reactions that run in any conscious state (fade with consciousness)
	_update_pain(delta)
	_update_impaled(delta, cons)                   # clutch/stiffen while a blade is in
	_drive_reach(cons)                             # a hand grabs the wound
	_drive_guard(delta, cons)                      # the other arm covers it
	_drive_twitch(delta)                           # neuro spasms on cord/brain injury
	_apply_reel(delta)                             # recoil from the blow
	# fire transition hooks once per change
	if _was_alive and not anatomy.alive:
		_was_alive = false; died.emit()
	if active and not _was_active:
		got_up.emit()
	elif _was_active and not active and anatomy.alive:
		fell.emit()
	_was_active = active
	_bleed_visuals(delta)

func _tick_active(delta: float, cons: float) -> void:
	var want := Vector3.ZERO
	if move_target != null:
		var to: Vector3 = (move_target as Vector3) - bodies["pelvis"].global_position
		to.y = 0.0
		if to.length() < 0.4:
			move_target = null
		else:
			want = to.normalized() * walk_speed
	desired_vel = desired_vel.move_toward(want, MOVE_ACCEL * delta)
	state = State.WALK if desired_vel.length() > 0.15 else State.STAND
	# a knee giving dips the body; both giving drops it
	var buck := (1.0 if _buckle["l"] > 0.0 else 0.0) + (1.0 if _buckle["r"] > 0.0 else 0.0)
	if buck >= 2.0:
		_knockdown = maxf(_knockdown, 0.4)
	var scale := cons * _assist * strength * (0.6 if buck > 0.0 else 1.0)
	_drive_root(delta, scale)
	_drive_posture(scale)
	_drive_gait(delta, scale, _balance_error())
	_drive_lean(scale)

# ----- Stand / Support: the pelvis tracks a smooth upright anchor (Stand/Support) -----
func _drive_root(delta: float, scale: float) -> void:
	var pelvis: RigidBody3D = bodies["pelvis"]
	var ground = _ground_under(pelvis.global_position)
	if ground == null:
		return
	var gy: float = (ground as Vector3).y
	var ppos := pelvis.global_position
	_root += desired_vel * delta                       # advance anchor along travel
	var lead := Vector2(_root.x - ppos.x, _root.z - ppos.z)
	if lead.length() > ROOT_LEAD:                       # don't let it run off if blocked
		var c := lead.normalized() * ROOT_LEAD
		_root.x = ppos.x + c.x; _root.z = ppos.z + c.y
	_root.y = gy + stand_height
	var f := (_root - ppos) * ROOT_KP - pelvis.linear_velocity * ROOT_KD
	f += Vector3.UP * _total_mass() * _g()             # carry the whole body's weight
	f = f.limit_length(_total_mass() * _g() * 3.0)
	pelvis.apply_central_force(f * scale)

# ----- Posture: per-region muscle tone holds the upright pose -----
func _drive_posture(cons: float) -> void:
	for nm in bodies:
		var rb: RigidBody3D = bodies[nm]
		var auth := AUTH_AXIAL
		match region[nm]:
			"leg": auth = AUTH_LEG
			"arm": auth = AUTH_ARM
			"foot": auth = AUTH_LEG * 0.6
		if region[nm] == "arm":
			auth *= lerpf(1.0, 0.25, _guard)   # relax arms so reach/guard can pose them
		if region[nm] == "leg" and _buckle.get(nm.substr(nm.length() - 1), 0.0) > 0.0:
			auth *= 0.2                # the knee gives: the leg folds under
		if nm == "pelvis" or nm == "torso":
			auth *= UPRIGHT_GAIN       # keep the trunk vertical so it can't tip/buckle
		var q := rb.global_transform.basis.get_rotation_quaternion()
		var qv := Vector3(q.x, q.y, q.z)
		if q.w < 0.0: qv = -qv
		var err := -qv * 2.0
		if not _finite(err): continue
		var w_target := err * ORIENT_P * auth
		var torque := (w_target - rb.angular_velocity) * ORIENT_D * rb.mass * cons
		torque = torque.limit_length(TORQUE_PER_KG * rb.mass)
		rb.apply_torque(torque)

# ----- Gait / Stride: advance the phase, plant one foot, swing the other -----
func _drive_gait(delta: float, cons: float, be: float) -> void:
	var pelvis: RigidBody3D = bodies["pelvis"]
	var speed := Vector2(desired_vel.x, desired_vel.z).length()
	var ground_y := 0.0
	var g = _ground_under(pelvis.global_position)
	if g != null: ground_y = (g as Vector3).y

	var period := STEP_PERIOD / (1.0 + speed * 0.6)
	_phase += delta / maxf(period, 0.15)
	if _phase >= 1.0: _phase -= 1.0

	var dir := desired_vel.normalized() if speed > 0.05 else pelvis.global_transform.basis.z
	var step_len := clampf(speed * period * STEP_LEN_SCALE, 0.0, 0.45)

	if be > CATCH_LINE:
		var fall := _com_offset()
		if fall.length() > 0.001:
			dir = fall.normalized()
			step_len = maxf(step_len, CATCH_DIST)

	for side: String in ["l", "r"]:
		var leg: String = "leg_" + side
		if not _leg_ok(side):
			continue
		var local_ph: float = _phase if side == "l" else fposmod(_phase + 0.5, 1.0)
		var hx := -HIP_SPREAD if side == "l" else HIP_SPREAD
		var hip := pelvis.global_position + pelvis.global_transform.basis.x * hx
		var power := _leg_power(side)
		var base: Vector3 = _plant[leg]
		if local_ph < 0.5 and (speed > 0.05 or be > CATCH_LINE):
			# SWING: lift and reach to a new plant ahead of the hip
			var t := local_ph / 0.5
			var landing := hip + dir * step_len * power
			landing.y = ground_y
			var tgt := base.lerp(landing, t)
			tgt.y = ground_y + sin(t * PI) * STEP_LIFT
			_drive_foot(leg, tgt, cons * power)
			if t > 0.95:
				_plant[leg] = landing
		else:
			# STANCE: hold the planted spot (rolls slightly heel->toe)
			var roll: float = (local_ph - 0.5) / 0.5 if local_ph >= 0.5 else 0.0
			var tgt := base + dir * lerpf(-STANCE_HALF, STANCE_HALF, roll)
			tgt.y = ground_y
			_drive_foot(leg, tgt, cons)

func _drive_foot(leg: String, target: Vector3, scale: float) -> void:
	var foot: RigidBody3D = bodies["foot_" + leg.substr(4)]
	var f := (target - foot.global_position) * FOOT_KP - foot.linear_velocity * FOOT_KD
	f = f.limit_length(FOOT_FORCE_MAX) * scale
	foot.apply_central_force(f)

# ----- Lean: lean the spine into the direction of travel -----
func _drive_lean(cons: float) -> void:
	var speed := Vector2(desired_vel.x, desired_vel.z).length()
	if speed < 0.1:
		return
	var torso: RigidBody3D = bodies["torso"]
	var lean_axis := desired_vel.normalized().cross(Vector3.UP)
	torso.apply_torque(lean_axis * speed * 14.0 * cons)

# ----- Brace / catch on the ground while falling -----
func _maybe_catch(cons: float) -> void:
	for arm_nm in ["arm_l", "arm_r"]:
		var arm: RigidBody3D = bodies[arm_nm]
		var g = _ground_under(arm.global_position)
		if g != null and arm.global_position.y - (g as Vector3).y < 0.25:
			arm.apply_central_force(Vector3.UP * 700.0 * cons)

# ----- balance measurement (centre of mass vs support polygon) -----
func _center_of_mass() -> Vector3:
	var c := Vector3.ZERO; var m := 0.0
	for b in bodies.values():
		c += b.global_position * b.mass; m += b.mass
	return c / m

func _support_center() -> Vector3:
	var c := Vector3.ZERO; var n := 0
	for side: String in ["l", "r"]:
		if _leg_ok(side):
			var p: Vector3 = _plant["leg_" + side]
			c += p; n += 1
	if n == 0:
		return bodies["pelvis"].global_position
	return c / n

func _com_offset() -> Vector3:
	var o := _center_of_mass() - _support_center()
	o.y = 0.0
	return o

func _balance_error() -> float:
	var pelvis: RigidBody3D = bodies["pelvis"]
	var tilt := pelvis.global_transform.basis.y.angle_to(Vector3.UP)
	return _com_offset().length() / SUPPORT_RADIUS + tilt

func _upright() -> float:
	var torso: RigidBody3D = bodies["torso"]
	return torso.global_transform.basis.y.dot(Vector3.UP)

func _leg_power(side: String) -> float:
	# damage to the leg shortens & weakens the step
	var d: float = limb_damage.get("thigh_" + side, 0.0) + limb_damage.get("shin_" + side, 0.0)
	var p := clampf(1.0 - d / 8.0, 0.25, 1.0)
	if _buckle.get(side, 0.0) > 0.0:
		p *= 0.15                      # a buckling knee carries almost nothing
	return p

# ----- helpers -----
func _g() -> float:
	return ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
func _total_mass() -> float:
	var m := 0.0
	for b in bodies.values(): m += b.mass
	return m
func _finite(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)
func _self_rids() -> Array:
	var r := []
	for b in bodies.values(): r.append(b.get_rid())
	return r
func _ground_under(p: Vector3):
	var ss := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.1, p + Vector3.DOWN * STAND_PROBE)
	q.exclude = _self_rids()
	var hit := ss.intersect_ray(q)
	return hit.position if not hit.is_empty() else null

func _bleed_visuals(delta: float) -> void:
	_spray += delta
	if _spray < 0.35: return
	_spray = 0.0
	var blood := get_tree().get_first_node_in_group("blood") as BloodSystem
	if blood == null: return
	for w in anatomy.wounds:
		if not w.is_open or w.bleed_rate <= 4.0: continue
		var amt := clampi(roundi(w.bleed_rate / 60.0), 1, 3)   # a trickle, not a fountain
		blood.spray(w.position, Vector3.DOWN * 0.7 + Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25)), amt)

# ================= INJURY REACTIONS =================
func _decay_reactions(delta: float) -> void:
	_buckle["l"] = maxf(0.0, _buckle["l"] - delta)
	_buckle["r"] = maxf(0.0, _buckle["r"] - delta)

## Pain & target selection — how bad it hurts and where.
## Pain level is sustained by the open wounds; the reach target (body + exact spot + hand)
## is set by apply_hit at the moment of the blow, and cleared here once the pain fades.
func _update_pain(delta: float) -> void:
	var worst := 0.0
	for w in anatomy.wounds:
		var k: float = _kind_pain(w.kind) * clampf(w.severity, 0.2, 2.0)
		if not w.is_open and w.kind == Wound.Kind.STAB:
			k *= 1.3                    # a blade left in: clutch it (Impaled)
		worst = maxf(worst, k)
	var rate := PAIN_RISE if worst > _pain else PAIN_DECAY
	_pain = move_toward(_pain, worst, rate * delta)
	if _pain <= PAIN_NOTICE * 0.5:
		_pain_body = ""; _pain_hand = ""

func _pain_point() -> Vector3:
	if _pain_body != "" and bodies.has(_pain_body):
		return bodies[_pain_body].to_global(_pain_local)
	return bodies["torso"].global_position

func _kind_pain(kind: int) -> float:    # pain per wound kind
	match kind:
		Wound.Kind.GUNSHOT: return 0.7
		Wound.Kind.STAB: return 0.6
		Wound.Kind.CUT: return 0.5
		Wound.Kind.BLUNT: return 0.45
	return 0.5

func _zone_body(zone: int) -> String:
	match zone:
		HitZone.Zone.HEAD: return "head"
		HitZone.Zone.NECK: return "neck"
		HitZone.Zone.CHEST: return "torso"
		HitZone.Zone.ABDOMEN: return "pelvis"
		HitZone.Zone.PELVIS: return "pelvis"
		HitZone.Zone.ARM_L: return "forearm_l"
		HitZone.Zone.ARM_R: return "forearm_r"
		HitZone.Zone.LEG_L: return "thigh_l"
		HitZone.Zone.LEG_R: return "thigh_r"
	return "torso"

func _pick_reach_hand(wb: String) -> String:   # free hand nearest the wound
	if wb == "forearm_l": return "hand_r"
	if wb == "forearm_r": return "hand_l"
	if not bodies.has(wb): return "hand_r"
	var tp: Vector3 = bodies[wb].global_position
	var dl := 9e9; var dr := 9e9
	if bodies.has("hand_l") and joints.has("hand_l"): dl = bodies["hand_l"].global_position.distance_to(tp)
	if bodies.has("hand_r") and joints.has("hand_r"): dr = bodies["hand_r"].global_position.distance_to(tp)
	return "hand_l" if dl <= dr else "hand_r"

## Involuntary reach — the hand eases to the wound.
func _drive_reach(scale: float) -> void:
	if _pain < PAIN_NOTICE or _pain_body == "" or _pain_hand == "": return
	if not bodies.has(_pain_hand) or not joints.has(_pain_hand): return
	if not bodies.has(_pain_body): return
	var hand: RigidBody3D = bodies[_pain_hand]
	var tgt := _pain_point()
	var reach := clampf(_pain, 0.0, 1.5)
	var f := (tgt - hand.global_position) * REACH_FORCE * reach
	hand.apply_central_force(f.limit_length(REACH_FORCE * 1.6) * scale)

## Guard — the other arm settles protectively over the hurt region.
func _drive_guard(delta: float, scale: float) -> void:
	var want := clampf(_pain, 0.0, 1.0) if _pain > PAIN_NOTICE else 0.0
	_guard = move_toward(_guard, want, GUARD_RISE * delta)
	if _guard < 0.05: return
	var center := _pain_point()
	for hn in ["hand_l", "hand_r"]:
		if hn == _pain_hand: continue   # that hand is already reaching
		if not bodies.has(hn) or not joints.has(hn): continue
		var hand: RigidBody3D = bodies[hn]
		var f := (center - hand.global_position) * GUARD_FORCE * _guard
		hand.apply_central_force(f.limit_length(GUARD_FORCE * 1.6) * scale)

## Brace — while dropping, throw an arm to the ground and take load.
func _drive_brace(cons: float) -> void:
	if cons < 0.2: return
	var pelvis: RigidBody3D = bodies["pelvis"]
	if pelvis.linear_velocity.y > -0.5: return   # only when actually falling
	var gy := _ground_y()
	var vel := pelvis.linear_velocity; vel.y = 0.0
	for hn in ["hand_l", "hand_r"]:
		if not bodies.has(hn) or not joints.has(hn): continue
		var hand: RigidBody3D = bodies[hn]
		var tgt := hand.global_position + vel.normalized() * 0.2
		tgt.y = gy + 0.02
		hand.apply_central_force(((tgt - hand.global_position) * 200.0 * cons).limit_length(300.0))
		if hand.global_position.y < gy + 0.12:    # planted -> strut up to arrest the fall
			hand.apply_central_force(Vector3.UP * BRACE_FORCE_MAX * cons)

## Neuro twitch — cord/brain injury makes limbs spasm.
func _drive_twitch(delta: float) -> void:
	if not (anatomy.cervical_cord_cut or anatomy.cord_stun > 0.0 or anatomy.brainstem_destroyed):
		return
	_twitch_t += delta
	if _twitch_t < 1.0 / TWITCH_RATE: return
	_twitch_t = 0.0
	var keys: Array = bodies.keys()
	var rb: RigidBody3D = bodies[keys[randi() % keys.size()]]
	rb.apply_central_impulse(Vector3(randf_range(-1, 1), randf_range(-0.2, 0.6), randf_range(-1, 1)) * TWITCH_FORCE)

## Writhe — conscious and in pain on the ground.
func _drive_writhe(delta: float, cons: float) -> void:
	if cons < 0.3 or _pain < WRITHE_HI: return
	_writhe_phase += delta * 2.0
	var s := sin(_writhe_phase)
	bodies["torso"].apply_torque(Vector3(s, 0.0, cos(_writhe_phase)) * 30.0 * cons)
	for leg in ["thigh_l", "thigh_r"]:          # curl the knees up
		if bodies.has(leg):
			bodies[leg].apply_central_force(Vector3.UP * 40.0 * cons * maxf(s, 0.0))

## Push up on the hands while rising off the ground.
func _drive_rise_push(scale: float) -> void:
	var gy := _ground_y()
	for hn in ["hand_l", "hand_r"]:
		if not bodies.has(hn) or not joints.has(hn): continue
		var hand: RigidBody3D = bodies[hn]
		if hand.global_position.y < gy + 0.3:
			hand.apply_central_force(Vector3.DOWN * 220.0 * scale)

## Recoil of the head/trunk away from the blow (Reel), decaying.
func _apply_reel(delta: float) -> void:
	if _reel.length_squared() < 1.0: return
	bodies["head"].apply_central_force(_reel)
	bodies["torso"].apply_central_force(_reel * 0.5)
	_reel = _reel.lerp(Vector3.ZERO, clampf(REEL_DECAY * delta, 0.0, 1.0))

func _ground_y() -> float:
	var g = _ground_under(bodies["pelvis"].global_position)
	return (g as Vector3).y if g != null else 0.0

# ----- Staged get-up (stages, with fail & retry) -----
func _begin_recovery() -> void:
	_recovering = true
	_rstage = 0
	_rstage_t = 0.0
	_rise_h = bodies["pelvis"].global_position.y
	_root = bodies["pelvis"].global_position

## The pelvis is lifted through height stages, each gated on being upright
## enough: push off the ground -> gather onto the knees -> rise off the knees.
## If it can't get upright in time it aborts to the ground and tries again.
func _tick_recovery(delta: float, cons: float) -> void:
	_rstage_t += delta
	var scale := cons * _assist * strength
	var pelvis: RigidBody3D = bodies["pelvis"]
	var gy := _ground_y()
	var py := pelvis.global_position.y - gy
	var up := _upright()
	if _rstage == 0 and _rstage_t < 0.25:        # brace a beat first
		_drive_posture(scale)
		_drive_rise_push(scale)
		return
	var targets := [0.3, 0.6, stand_height]      # height ramp
	var stage_h: float = targets[mini(_rstage, 2)]
	_rise_h = move_toward(_rise_h, gy + stage_h, 0.9 * delta)
	_drive_root_h(scale, _rise_h)
	_drive_posture(scale)
	match _rstage:
		0:  # push up on the hands and roll upright
			_drive_rise_push(scale)
			if py > 0.26 and up > 0.35:
				_advance_rstage()
		1:  # gather onto the knees: bring the feet in under the hips
			_tuck_feet(scale)
			_drive_rise_push(scale * 0.5)
			if py > 0.55 and up > 0.6:
				_advance_rstage()
		2:  # rise off the knees to standing
			_drive_gait(delta, scale, 0.0)
			if py > stand_height * 0.9 and up > 0.8:
				_recovering = false              # upright -> back to normal standing
				_rise_attempts = 0
	if _rstage_t > 4.0 and up < 0.45:            # timeout -> fail & retry
		_fail_recovery()

func _advance_rstage() -> void:
	_rstage += 1
	_rstage_t = 0.0

func _fail_recovery() -> void:
	_rise_attempts += 1
	_rstage = 0
	_rstage_t = 0.0
	_knockdown = maxf(_knockdown, 0.5)           # sink back, then retry

func _drive_root_h(scale: float, h: float) -> void:
	var pelvis: RigidBody3D = bodies["pelvis"]
	var ppos := pelvis.global_position
	_root.x = ppos.x; _root.z = ppos.z           # rise straight up, no travel
	_root.y = h
	var f := (_root - ppos) * ROOT_KP - pelvis.linear_velocity * ROOT_KD
	f += Vector3.UP * _total_mass() * _g()
	f = f.limit_length(_total_mass() * _g() * 3.0)
	pelvis.apply_central_force(f * scale)

func _tuck_feet(scale: float) -> void:
	var pelvis: RigidBody3D = bodies["pelvis"]
	var gy := _ground_y()
	for side: String in ["l", "r"]:
		if not _leg_ok(side): continue
		var hx := -HIP_SPREAD if side == "l" else HIP_SPREAD
		var tgt := pelvis.global_position + pelvis.global_transform.basis.x * hx
		tgt.y = gy
		_plant["leg_" + side] = tgt
		_drive_foot("leg_" + side, tgt, scale)

# ----- Impaled: a blade left in locks the body into clutch/stiffen/jerk until withdrawn -----
func _update_impaled(delta: float, cons: float) -> void:
	var site := ""
	var local := Vector3.ZERO
	for w in anatomy.wounds:
		if w.kind == Wound.Kind.STAB and not w.is_open:
			site = w.part; local = w.local_pos
			break
	_impaled = site != "" and bodies.has(site)
	if not _impaled:
		return
	# clutch & guard the embedded blade (both hands lock onto the site)
	_pain = maxf(_pain, 0.85)
	_pain_body = site
	_pain_local = local
	if _pain_hand == "" or not joints.has(_pain_hand):
		_pain_hand = _pick_reach_hand(site)
	# stiffen / keep still -- don't walk it off
	move_target = null
	desired_vel *= 0.15
	# jerk in pain, periodically
	if cons > 0.25:
		_impaled_jerk_t += delta
		if _impaled_jerk_t > 1.5:
			_impaled_jerk_t = 0.0
			bodies[site].apply_central_impulse(Vector3(randf_range(-1, 1), 0.3, randf_range(-1, 1)) * 35.0)
			_reel = Vector3(randf_range(-1, 1), 0.2, randf_range(-1, 1)).normalized() * 60.0

# ----- combat (hit also seeds pain/reach/reel and can stagger or buckle the legs) -----
func apply_hit(body: RigidBody3D, world_pos: Vector3, direction: Vector3,
		kind: int, energy: float, impulse: float) -> void:
	if not bodies.values().has(body):
		return
	var zone: int = body.get_meta("zone")
	var zi := HitZone.info(zone)

	var w := Wound.new(kind, zone, world_pos)
	w.part = _body_name(body)
	w.local_pos = body.to_local(world_pos)
	w.severity = energy
	w.is_artery = randf() < zi.artery * clampf(energy, 0.3, 1.5)
	w.bleed_rate = zi.bleed * energy * (2.0 if w.is_artery else 1.0)
	w.is_fracture = kind == Wound.Kind.BLUNT or energy > 1.8
	w.is_open = kind != Wound.Kind.STAB
	anatomy.add_wound(w)
	wounded.emit(zone, kind, energy, world_pos)

	if zi.brain:
		if (kind == Wound.Kind.GUNSHOT and energy > 1.2) or energy > 2.4:
			anatomy.brainstem_destroyed = true
		else:
			anatomy.brain_oxygen = maxf(0.0, anatomy.brain_oxygen - 0.3 * energy)
	if zi.airway > 0.0:
		anatomy.airway_damage = clampf(anatomy.airway_damage + zi.airway * energy * 0.5, 0.0, 1.0)
	if zi.cord:
		if kind == Wound.Kind.CUT or (kind == Wound.Kind.STAB and energy > 1.0) or energy > 1.6:
			anatomy.cervical_cord_cut = true
		else:
			anatomy.cord_stun = maxf(anatomy.cord_stun, 1.5 * energy)

	body.apply_impulse(direction.normalized() * impulse, world_pos - body.global_position)
	_flinch = clampf(maxf(_flinch, energy * 0.45), 0.0, 0.95)
	if energy > 1.6 and (state == State.STAND or state == State.WALK):
		_knockdown = maxf(_knockdown, 0.6)   # heavy hit -> brief limp, then gets back up
	# reaction seeds: recoil, pain (so the hand reaches at once), and leg stagger/buckle
	_reel = direction.normalized() * clampf(energy, 0.2, 3.0) * 90.0
	var kp := _kind_pain(kind) * clampf(energy, 0.3, 2.0)
	if kp > _pain:
		_pain = kp
		_pain_body = _zone_body(zone)
		_pain_local = bodies[_pain_body].to_local(world_pos) if bodies.has(_pain_body) else Vector3.ZERO
		_pain_hand = _pick_reach_hand(_pain_body)
	if zone == HitZone.Zone.LEG_L and (energy > 0.8 or w.is_fracture):
		_buckle["l"] = minf(BUCKLE_TIME, energy * 1.5)
	if zone == HitZone.Zone.LEG_R and (energy > 0.8 or w.is_fracture):
		_buckle["r"] = minf(BUCKLE_TIME, energy * 1.5)

	var blood := get_tree().get_first_node_in_group("blood") as BloodSystem
	if blood:
		blood.wound_decal(body, body.to_local(world_pos))
		blood.spray(world_pos, direction * 0.6 + Vector3.UP * 0.3, clampi(roundi(energy * 5.0), 3, 12))

	var nm: String = _body_name(body)
	limb_damage[nm] = limb_damage.get(nm, 0.0) + energy + (2.0 if w.is_fracture else 0.0)
	if limb_damage[nm] >= sever_threshold and joints.has(nm):
		_sever(nm)

func _sever(child_nm: String) -> void:
	var j: PinJoint3D = joints[child_nm]
	if not is_instance_valid(j): return
	j.queue_free()
	joints.erase(child_nm)
	var body: RigidBody3D = bodies[child_nm]
	var stump := Wound.new(Wound.Kind.CUT, body.get_meta("zone"), body.global_position)
	stump.part = child_nm
	stump.is_artery = true
	stump.bleed_rate = 160.0
	anatomy.add_wound(stump)
	if child_nm == "head" or child_nm == "neck":
		anatomy.brainstem_destroyed = true
	limb_severed.emit(child_nm, body.global_position)

func withdraw_blades() -> void:
	for w in anatomy.wounds:
		if w.kind == Wound.Kind.STAB and not w.is_open:
			w.is_open = true
			w.bleed_rate *= 1.4

func _body_name(body: RigidBody3D) -> String:
	for k in bodies:
		if bodies[k] == body: return k
	return ""
