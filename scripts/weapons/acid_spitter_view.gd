class_name AcidSpitterView
extends GunView
## First-person Acid Spitter: buzzing recoil while the trigger is held, a pressure
## needle that pins in the red, an acid tank that drains with the ammo, and a
## capsule-swap reload (unlock, throw the empty tank away, clunk a full one in,
## lock, two pump strokes). Ported from the approved Blender animation
## (acid_spitter_anim.py, AcidSpitter_anim_roblox.md). The acid stream, splash,
## puddles, vapor, drips and muzzle glow live in AcidStream (acid_stream.gd).
##
## Units: part offsets are in model units (studs, children of the glb root
## "AcidSpitter"); whole-gun offsets are in studs too and get multiplied by the
## root's scale (0.18) into metres. Angles are degrees until applied.

# ---------------------------------------------------------------- model
const DEFAULT_MODEL_SCALE := 0.18
## The hand on the pistol grip (model units): whole-gun rotations pivot here.
const GRIP_PIVOT := Vector3(0.0, -0.55, 0.45)
const FLUID_MIN := 0.08            ## AcidFluid Y scale when the tank is empty
const DEG := PI / 180.0
const DEFAULT_FIRE_RATE := 10.0

# ---------------------------------------------------------------- idle (studs / degrees)
const IDLE_SPEED := TAU / 1.333    ## one sway cycle every 32 frames at 24 fps
const IDLE_POS := Vector3(0.008, 0.03, 0.0)
const IDLE_ROT := Vector3(1.2, 0.6, -0.8)
const IDLE_ADS_SCALE := 0.35       ## less sway when aimed
const IDLE_BLEND_SPEED := 4.0      ## idle sway fades out/in this fast (per second)
const IDLE_NEEDLE_QUIVER := 1.5
const IDLE_SLOSH := Vector2(1.2, 2.0)

# ---------------------------------------------------------------- sustained fire
const BUZZ_HZ := 24.0              ## sign flips per second (a 12 Hz vibration)
const FIRE_JITTER_POS := 0.006
const FIRE_PUSH := 0.045           ## gun pushed back into the shoulder while firing
const FIRE_PUSH_TIME := 0.1
const FIRE_KICK_BACK := 0.018
const FIRE_JITTER_PITCH := 0.7
const FIRE_JITTER_YAW := 0.35
const FIRE_JITTER_ROLL := 0.5
const FIRE_WANDER_YAW := 0.3
const FIRE_WANDER_ROLL := 0.4
const CLIMB_UP := 4.5              ## muzzle climb (deg) the shooter then drags back down
const CLIMB_UP_TIME := 0.18
const CLIMB_FIGHT := 2.8
const CLIMB_FIGHT_TIME := 0.8
const CLIMB_WANDER := 0.6
const FIRE_ADS_SCALE := 0.6        ## jitter and climb are smaller when aimed
const FIRE_SETTLE := 12.0          ## how fast the recoil settles after release (per second)
const PUMP_BUZZ_HIGH := 0.022
const PUMP_BUZZ_LOW := 0.006
const PUMP_SETTLE := 15.0
## Pressure sputters as the tank runs dry.
const LOW_PRESSURE_AMMO := 4
const PRESSURE_FLOOR := 0.4
const PRESSURE_PER_ROUND := 0.15
## Release: the gun lurches forward and settles (damped wave).
const LURCH_POS := Vector3(0.0, -0.006, -0.02)
const LURCH_ROT := Vector3(-1.6, 0.0, -0.4)
const LURCH_FREQ := 3.0
const LURCH_DECAY := 6.0
const LURCH_NORM := 1.65           ## makes the first peak about 1
const LURCH_TIME := 0.6

# ---------------------------------------------------------------- needle (deg about local X)
const NEEDLE_RED := -106.0         ## middle of the red zone (-96 .. -120)
const NEEDLE_WANDER := 2.5
const NEEDLE_JITTER := 4.0
const NEEDLE_OMEGA := 30.0         ## spring: slams into the red with an overshoot
const NEEDLE_ZETA := 0.55

# ---------------------------------------------------------------- acid slosh (deg)
const FIRE_SURGE := -2.5           ## acid pushed toward the back while firing
const FIRE_SURGE_TIME := 0.2
const FIRE_SLOSH_WAVE := Vector2(0.8, 1.6)
const FIRE_WOBBLE := 0.03
const SLOSH_OMEGA := 12.0
const SLOSH_ZETA := 0.2
const SLOSH_WOBBLE := 0.012        ## surface breathing per degree of slosh lag
const MAX_WOBBLE := 0.06
const LEVEL_FOLLOW := 0.6          ## level units per second the acid drains toward the ammo level
const SPRING_MAX_STEP := 1.0 / 120.0

# ---------------------------------------------------------------- reload (capsule swap)
## Source animation: 58 frames at 24 fps, stretched to WeaponDef.reload_time.
const RELOAD_FRAMES := 58.0
const THROW_FRAME := 17.6          ## the old capsule leaves the hand (a spent copy flies off)
const NEW_CAPSULE_FRAME := 23.0    ## the hand has the full one, down out of view
const FULL_LEVEL_FRAME := 19.0     ## acid level switches to full (capsule hidden)
## The left hand, off the pump and back (reload_rig.gd): it takes the old capsule
## by its near (left) side while the valve unlocks, lifts it off the mounts, flings
## it away to the left and follows through, fetches the full one from below, lowers
## it on and goes back to the pump for the two strokes. The capsule moves with the
## hand whenever it's off the gun.
const ReloadRig := preload("res://scripts/weapons/reload_rig.gd")
const GRAB_FRAME := 5.5            ## hand on the capsule
const LIFT_FROM_FRAME := 11.6      ## unlocked: it comes up with the hand
const LIFT_FRAME := 14.9           ## clear of the mounts
const FLING_END_FRAME := 20.0      ## follow-through of the throw, up and out to the left
const OVER_FRAME := 28.0           ## the full one over the gun
const LINED_UP_FRAME := 30.3       ## lined up over the mounts
const CLUNK_FRAME := 33.0          ## and home
const LET_GO_FRAME := 34.6
const HAND_HOME_FRAME := 39.8      ## back on the pump, just before the first stroke
const LIFT := Vector3(0.004, 0.06, 0.004)          ## gun space, metres: clear of the mounts
const OVER := Vector3(-0.045, 0.1, 0.01)
const LINED_UP := Vector3(0.0, 0.045, 0.0)
const FLING := Vector3(-0.12, 0.05, -0.05)      ## camera space: from the lift to where it lets go
const FLING_TO := Vector3(-0.19, -0.06, -0.34)      ## camera space: where the throwing hand ends up
const HOLD := Vector3(-0.066, -0.004, 0.012)       ## the hand from the capsule's middle: its left side
const CARRY_TURN := 0.2            ## the full one is held this much (rad) further round, from below
const CLUNK_POS := Vector3(0.0, -0.06, 0.03)       ## the gun takes the weight (studs, degrees)
const CLUNK_ROT := Vector3(-2.2, 0.0, 1.2)
const START_EASE := 0.12           ## s out of whatever the hand was doing
const AGAIN_EASE := 0.32           ## s out of a reload that was just stopped
const STOP_EASE := 0.28            ## s back after a cancel
## Whole gun: [frame, offset (studs), rotation (deg)], already pivoting about the grip.
const RELOAD_ROOT: Array = [
	[0.0, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0)],
	[6.0, Vector3(0.132, 0.127, 0.137), Vector3(6.7, 3.0, -16.5)],
	[13.0, Vector3(0.156, 0.161, 0.151), Vector3(8.1, 2.3, -18.5)],
	[16.0, Vector3(0.104, 0.082, 0.101), Vector3(4.9, 2.9, -13.3)],
	[20.0, Vector3(0.132, 0.127, 0.137), Vector3(6.7, 3.0, -16.5)],
	[31.0, Vector3(0.132, 0.127, 0.137), Vector3(6.7, 3.0, -16.5)],
	[33.0, Vector3(0.116, 0.057, 0.118), Vector3(4.8, 3.7, -15.4)],
	[36.0, Vector3(0.132, 0.127, 0.137), Vector3(6.7, 3.0, -16.5)],
	[40.0, Vector3(0.028, 0.044, 0.049), Vector3(2.0, 1.4, -4.0)],
	[42.0, Vector3(0.029, 0.045, 0.104), Vector3(3.5, 1.3, -4.1)],
	[45.0, Vector3(0.022, 0.031, 0.024), Vector3(1.5, 0.9, -3.0)],
	[47.0, Vector3(0.023, 0.042, 0.089), Vector3(3.0, 0.8, -3.0)],
	[50.0, Vector3(0.011, 0.014, 0.005), Vector3(0.5, 0.5, -1.5)],
	[53.0, Vector3(-0.005, -0.022, -0.034), Vector3(-1.5, -0.3, 0.8)],
	[56.0, Vector3(0.002, 0.003, 0.008), Vector3(0.4, 0.0, -0.2)],
	[58.0, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0)],
]
## Capsule on its mounts: [frame, offset from rest (model units), scale].
const RELOAD_CAPSULE: Array = [
	[0.0, Vector3(0.0, 0.0, 0.0), Vector3(1.0, 1.0, 1.0)],
	[10.0, Vector3(0.0, 0.0, 0.0), Vector3(1.0, 1.0, 1.0)],
	[11.0, Vector3(0.0, 0.03, 0.0), Vector3(1.0, 1.0, 1.0)],      # unlock: jumps loose
	[11.6, Vector3(0.0, 0.02, 0.0), Vector3(1.0, 1.0, 1.0)],
	[32.9, Vector3(0.0, 0.0, 0.0), Vector3(1.0, 1.0, 1.0)],
	[33.6, Vector3(0.0, -0.03, 0.0), Vector3(1.03, 0.94, 0.97)],  # CLUNK (squash)
	[35.2, Vector3(0.0, 0.01, 0.0), Vector3(1.0, 1.0, 1.0)],
	[37.0, Vector3(0.0, 0.0, 0.0), Vector3(1.0, 1.0, 1.0)],
]
## Valve wheel spin (deg about local Y): unlock one way, lock back the other.
const RELOAD_VALVE: Array = [
	[0.0, 0.0], [5.0, 0.0], [7.0, 60.0], [10.0, 300.0], [11.0, 360.0],
	[34.0, 360.0], [35.0, 320.0], [38.0, 30.0], [39.0, 0.0],
]
## Needle: pressure dumps on unlock, recovers with the pump strokes.
const RELOAD_NEEDLE: Array = [
	[0.0, 0.0], [7.0, 0.0], [10.0, 78.0], [12.0, 70.0], [34.0, 70.0], [43.0, 38.0],
	[46.0, 30.0], [48.0, 4.0], [51.0, -9.0], [54.0, 3.0], [57.0, 0.0],
]
## Pump: two strokes (model units toward the shooter, +Z).
const RELOAD_PUMP: Array = [
	[0.0, 0.0], [40.0, 0.0], [42.0, 0.14], [45.0, 0.0], [47.0, 0.14], [50.0, 0.0],
]
## Acid: [frame, level multiplier, slosh (rx, rz deg)].
const RELOAD_FLUID: Array = [
	[0.0, 1.0, Vector2(0.0, 0.0)],
	[6.0, 1.025, Vector2(-3.0, 6.0)],
	[15.0, 1.025, Vector2(2.0, -3.0)],
	[18.0, 1.0, Vector2(0.0, 0.0)],
	[26.0, 1.02, Vector2(-2.0, -4.0)],
	[33.0, 1.05, Vector2(4.0, 3.0)],     # clunk slosh
	[36.0, 0.97, Vector2(-2.5, -2.0)],
	[40.0, 1.01, Vector2(1.2, 1.0)],
	[45.0, 1.0, Vector2(-0.5, -0.4)],
	[58.0, 1.0, Vector2(0.0, 0.0)],
]

# ---------------------------------------------------------------- spent capsule (metres, m/s)
const THROW_SIDE := -2.2           ## out to the left: the left hand flings it
const THROW_UP := 1.8
const THROW_FORWARD := 1.6
const THROW_ROLL_SPIN := Vector2(8.0, 10.0)   ## rad/s about the tank's long axis (min, max)
const THROW_YAW_SPIN := Vector2(3.5, 6.0)
const SPENT_RADIUS := 0.3          ## model units (tank radius + rim)
const SPENT_GRAVITY := 9.8
const SPENT_RESTITUTION := 0.35
const SPENT_FRICTION := 0.55
const SPENT_LIFETIME := 4.0
const SPENT_SHRINK_TIME := 0.5

# ---------------------------------------------------------------- state
var _model_scale := DEFAULT_MODEL_SCALE
var _pump: Node3D
var _capsule: Node3D
var _fluid: Node3D
var _needle: Node3D
var _valve: Node3D
var _pump_rest := Transform3D.IDENTITY
var _capsule_rest := Transform3D.IDENTITY
var _fluid_rest := Transform3D.IDENTITY
var _needle_rest := Transform3D.IDENTITY
var _valve_rest := Transform3D.IDENTITY
var _stream: AcidStream

var _time := 0.0
var _idle_weight := 1.0
var _ammo := 100
var _magazine := 100
var _level_target := 1.0
var _level := 1.0

var _firing := false
var _fire_time := 0.0
var _buzz_index := -1
var _buzz := 1.0
var _jit := 0.0
var _jit_sx := 1.0
var _jit_sy := 1.0
var _fire_pos := Vector3.ZERO
var _fire_rot := Vector3.ZERO
var _pump_back := 0.0
var _lurch_age := -1.0

var _needle_angle := 0.0
var _needle_vel := 0.0
var _slosh := Vector2.ZERO
var _slosh_vel := Vector2.ZERO

var _reloading := false
var _reload_elapsed := 0.0
var _reload_duration := 2.6
var _thrown := false
var _reload_frame := 0.0
var _rig := ReloadRig.new()
var _grip := Transform3D.IDENTITY   # the hand on the capsule on its mounts (gun space, metres): the old one
var _carry := Transform3D.IDENTITY  # ... and the full one
var _pocket := ReloadRig.grip(Vector3(-0.12, -0.44, -0.36), Vector3(-0.2, 0.35, -0.9), Vector3(-0.35, -0.6, 0.5))   # where the full ones are kept, out of view (camera space)
var _held := false                  # the capsule is off the gun, in the hand
var _held_full := false
var _putting_back := false          # a cancelled reload: the capsule goes back on
var _fetching := false              # ... once the hand has one again
var _from_old := false              # a reload that began with the old capsule in the hand, or the full one
var _from_full := false


func _ready() -> void:
	var root := find_child("AcidSpitter", true, false) as Node3D
	if root != null and root.scale.x > 0.0:
		_model_scale = root.scale.x
	_pump = find_child("Pump", true, false) as Node3D
	_capsule = find_child("Capsule", true, false) as Node3D
	_fluid = find_child("AcidFluid", true, false) as Node3D
	_needle = find_child("Needle", true, false) as Node3D
	_valve = find_child("Valve", true, false) as Node3D
	if _pump: _pump_rest = _pump.transform
	if _capsule: _capsule_rest = _capsule.transform
	if _fluid: _fluid_rest = _fluid.transform
	if _needle: _needle_rest = _needle.transform
	if _valve: _valve_rest = _valve.transform
	_stream = AcidStream.new()
	_stream.name = "AcidStream"
	add_child(_stream)
	_stream.setup(get_muzzle())
	var hand := ViewHand.new()
	hand.name = "LeftHand"
	hand.visible = false
	add_child(hand)
	var glass := find_child("CapsuleGlass", true, false) as MeshInstance3D
	var middle := Vector3(0.0, 0.144, 0.0135)
	if glass:
		middle = _model_to(glass, self) * glass.get_aabb().get_center()
	_grip = ReloadRig.grip(middle + HOLD, Vector3(0.0, 0.15, -1.0), Vector3(-0.35, -0.8, 0.25))
	var turn := Basis(Vector3.BACK, CARRY_TURN)
	_carry = Transform3D(turn, middle - turn * middle) \
			* ReloadRig.grip(middle + HOLD, Vector3(0.0, 0.15, -1.0), Vector3(-0.75, -0.55, 0.3))


# ---------------------------------------------------------------- hooks
func on_equipped() -> void:
	_snap_to_rest()


func on_holstered() -> void:
	_firing = false
	on_reload_cancelled()   # it goes on being drawn while it dips out of view
	if _stream:
		_stream.stop_now()


func on_fire(target_point: Vector3) -> void:
	if _stream:
		_stream.shot(target_point, _fire_rate())


func on_trigger(held: bool) -> void:
	if held and not _firing:
		_fire_time = 0.0
		_buzz_index = -1
		_lurch_age = -1.0
	elif not held and _firing:
		_lurch_age = 0.0
	_firing = held
	if _stream:
		_stream.set_trigger(held)


func on_reload_started(duration: float) -> void:
	_reloading = true
	_reload_elapsed = 0.0
	_reload_duration = maxf(duration, 0.1)
	_rig.ease_from_here(AGAIN_EASE if _rig.blending() else START_EASE)
	# started again with a capsule still in the hand: go on from there
	_from_old = _held and not _held_full
	_from_full = (_held and _held_full) or _fetching
	_thrown = _from_full
	_putting_back = false
	_fetching = false
	_firing = false
	if _stream:
		_stream.set_trigger(false)


func on_reload_cancelled() -> void:
	if not _reloading:
		return
	_reloading = false
	_level = _level_target  # the full tank never got locked in
	_rig.ease_from_here(STOP_EASE)
	_putting_back = _held
	_fetching = _reload_frame >= THROW_FRAME and _reload_frame < NEW_CAPSULE_FRAME


func on_reload_finished() -> void:
	_reloading = false
	_level_target = 1.0
	_level = 1.0
	_rig.ease_from_here(0.1)


func on_ammo(in_magazine: int, magazine_size: int) -> void:
	_ammo = in_magazine
	_magazine = maxi(magazine_size, 1)
	_level_target = _level_for(in_magazine)
	if in_magazine >= _magazine and not _reloading:
		_level = _level_target  # refilled or freshly equipped: no slow fill


# ---------------------------------------------------------------- animation
func _animate(delta: float) -> void:
	_time += delta
	var a := smoothstep(0.0, 1.0, aim)
	var pos := Vector3.ZERO   # studs
	var rot := Vector3.ZERO   # degrees

	# Idle sway, fading out while firing or reloading.
	_idle_weight = move_toward(_idle_weight, 0.0 if (_reloading or _firing) else 1.0,
			delta * IDLE_BLEND_SPEED)
	var it := _time * IDLE_SPEED
	var idle_k := _idle_weight * lerpf(1.0, IDLE_ADS_SCALE, a)
	pos += Vector3(IDLE_POS.x * sin(it), IDLE_POS.y * sin(it), 0.0) * idle_k
	rot += Vector3(IDLE_ROT.x * sin(it), IDLE_ROT.y * sin(it * 0.5 + 0.4),
			IDLE_ROT.z * sin(it + 1.3)) * idle_k

	_update_fire(delta, a)
	pos += _fire_pos
	rot += _fire_rot

	if _lurch_age >= 0.0:
		_lurch_age += delta
		var w := sin(TAU * LURCH_FREQ * _lurch_age) * exp(-LURCH_DECAY * _lurch_age) * LURCH_NORM
		pos += LURCH_POS * w
		rot += LURCH_ROT * w
		if _lurch_age > LURCH_TIME:
			_lurch_age = -1.0

	# Idle/fire rotations pivot about the grip; the reload rows already do.
	var pivot := GRIP_PIVOT * _model_scale
	var comp := pivot - Basis.from_euler(rot * DEG) * pivot
	var reload_pos := Vector3.ZERO
	var reload_rot := Vector3.ZERO

	var needle_deg := 0.0
	var valve_deg := 0.0
	var pump := _pump_back
	var level := _level
	var slosh := Vector2.ZERO
	var wobble := 0.0
	_rig.advance(delta)
	var cap_offset := Vector3.ZERO
	var cap_scale := Vector3.ONE

	if _reloading:
		_reload_elapsed += delta
		var f := clampf(_reload_elapsed / _reload_duration, 0.0, 1.0) * RELOAD_FRAMES
		_reload_frame = f
		reload_pos = ReloadRig.sample(RELOAD_ROOT, f, 1)
		reload_rot = ReloadRig.sample(RELOAD_ROOT, f, 2)
		var clunk := ReloadRig.knock((f - CLUNK_FRAME) / RELOAD_FRAMES * _reload_duration)
		reload_pos += CLUNK_POS * clunk
		reload_rot += CLUNK_ROT * clunk
		needle_deg = ReloadRig.sample(RELOAD_NEEDLE, f)
		valve_deg = ReloadRig.sample(RELOAD_VALVE, f)
		pump = ReloadRig.sample(RELOAD_PUMP, f)
		var mult: float = _sample(RELOAD_FLUID, f, 1)
		slosh = _sample(RELOAD_FLUID, f, 2)
		wobble = mult - 1.0
		level = (1.0 if f >= FULL_LEVEL_FRAME else _level) * mult
		cap_offset = ReloadRig.sample(RELOAD_CAPSULE, f, 1)
		cap_scale = ReloadRig.sample(RELOAD_CAPSULE, f, 2)
		# Keep the springs where the reload leaves them, so cancel/finish don't jump.
		_needle_angle = needle_deg
		_needle_vel = 0.0
		_slosh = slosh
		_slosh_vel = Vector2.ZERO
	else:
		_level = move_toward(_level, _level_target, delta * LEVEL_FOLLOW)
		level = _level
		var needle_target := 0.0
		var needle_extra := IDLE_NEEDLE_QUIVER * sin(3.0 * it + 0.5) * _idle_weight
		var slosh_target := Vector2(-IDLE_SLOSH.x * sin(it - 0.9), IDLE_SLOSH.y * sin(it + 0.4)) \
				* _idle_weight
		if _firing:
			var t := _fire_time
			needle_target = NEEDLE_RED * _pressure() + NEEDLE_WANDER * sin(t * 5.1)
			needle_extra = NEEDLE_JITTER * _jit * _buzz
			slosh_target = Vector2(FIRE_SURGE * (1.0 - exp(-t / FIRE_SURGE_TIME))
					+ FIRE_SLOSH_WAVE.x * sin(t * 7.0), FIRE_SLOSH_WAVE.y * sin(t * 5.3))
			wobble = FIRE_WOBBLE * sin(t * 19.0)
		var n := _spring(_needle_angle, _needle_vel, needle_target, NEEDLE_OMEGA, NEEDLE_ZETA, delta)
		_needle_angle = n.x
		_needle_vel = n.y
		needle_deg = _needle_angle + needle_extra
		var sx := _spring(_slosh.x, _slosh_vel.x, slosh_target.x, SLOSH_OMEGA, SLOSH_ZETA, delta)
		var sz := _spring(_slosh.y, _slosh_vel.y, slosh_target.y, SLOSH_OMEGA, SLOSH_ZETA, delta)
		_slosh = Vector2(sx.x, sz.x)
		_slosh_vel = Vector2(sx.y, sz.y)
		slosh = _slosh
		wobble += clampf(SLOSH_WOBBLE * (_slosh.x - slosh_target.x), -MAX_WOBBLE, MAX_WOBBLE)
		level = _level * (1.0 + wobble)

	valve_deg = _rig.mix(&"valve", valve_deg)
	pump = _rig.mix(&"pump", pump)
	level = _rig.mix(&"level", level)
	pose_offset = (pos + _rig.mix(&"pos", reload_pos)) * _model_scale + comp
	pose_rotation = (rot + _rig.mix(&"rot", reload_rot)) * DEG
	_apply_parts(needle_deg, valve_deg, pump, level, slosh, wobble, cap_offset, cap_scale)


func _process(delta: float) -> void:
	super(delta)
	# After the gun is posed, so the stream leaves the muzzle where it is this frame.
	if _stream:
		_stream.set_cone(spread_now)
		_stream.update(delta, -global_basis.z)


func _update_fire(delta: float, a: float) -> void:
	if not _firing:
		var k := 1.0 - exp(-delta * FIRE_SETTLE)
		_fire_pos = _fire_pos.lerp(Vector3.ZERO, k)
		_fire_rot = _fire_rot.lerp(Vector3.ZERO, k)
		_pump_back = lerpf(_pump_back, 0.0, 1.0 - exp(-delta * PUMP_SETTLE))
		return
	_fire_time += delta
	var t := _fire_time
	var p := _pressure()
	# New random jitter every half buzz cycle, so it's framerate independent.
	var flips := int(t * BUZZ_HZ)
	if flips != _buzz_index:
		_buzz_index = flips
		_buzz = 1.0 if flips % 2 == 0 else -1.0
		_jit = randf_range(0.6, 1.0) * p
		_jit_sx = 1.0 if randf() < 0.5 else -1.0
		_jit_sy = 1.0 if randf() < 0.5 else -1.0
	var jk := lerpf(1.0, FIRE_ADS_SCALE, a)
	var j := _jit * jk
	var climb := CLIMB_UP * (1.0 - exp(-t / CLIMB_UP_TIME)) \
			- CLIMB_FIGHT * (1.0 - exp(-t / CLIMB_FIGHT_TIME)) + CLIMB_WANDER * sin(t * 4.4)
	var push := FIRE_PUSH * (1.0 - exp(-t / FIRE_PUSH_TIME)) * (0.5 + 0.5 * p)
	var kick_back := FIRE_KICK_BACK * j if _buzz > 0.0 else 0.0
	_fire_pos = Vector3(FIRE_JITTER_POS * j * _jit_sx, FIRE_JITTER_POS * j * _buzz, push + kick_back)
	_fire_rot = Vector3(
			climb * (0.4 + 0.6 * p) * jk + FIRE_JITTER_PITCH * j * _buzz,
			FIRE_JITTER_YAW * j * _jit_sy + FIRE_WANDER_YAW * sin(t * 1.7),
			FIRE_JITTER_ROLL * j * _buzz - FIRE_WANDER_ROLL * sin(t * 2.9))
	_pump_back = (PUMP_BUZZ_HIGH if _buzz > 0.0 else PUMP_BUZZ_LOW) * j


func _apply_parts(needle_deg: float, valve_deg: float, pump: float, level: float, slosh: Vector2,
		wobble: float, cap_offset: Vector3, cap_scale: Vector3) -> void:
	if _needle:
		_needle.transform = Transform3D(_needle_rest.basis * Basis(Vector3.RIGHT, needle_deg * DEG),
				_needle_rest.origin)
	if _valve:
		_valve.transform = Transform3D(_valve_rest.basis * Basis(Vector3.UP, valve_deg * DEG),
				_valve_rest.origin)
	if _pump:
		_pump.transform = Transform3D(_pump_rest.basis, _pump_rest.origin + Vector3(0.0, 0.0, pump))
	if _fluid:
		var s := Vector3(1.0 + wobble * 0.4, maxf(FLUID_MIN * 0.9, level), 1.0)
		var tilt := Basis.from_euler(Vector3(slosh.x, 0.0, slosh.y) * DEG)
		_fluid.transform = Transform3D(_fluid_rest.basis * tilt * Basis.from_scale(s), _fluid_rest.origin)
	if _capsule:
		_capsule.transform = Transform3D(_capsule_rest.basis * Basis.from_scale(cap_scale),
				_capsule_rest.origin + cap_offset)


## Everything back to rest for the current ammo (equip).
func _snap_to_rest() -> void:
	_reloading = false
	_fire_pos = Vector3.ZERO
	_fire_rot = Vector3.ZERO
	_pump_back = 0.0
	_lurch_age = -1.0
	_level = _level_target
	_snap_parts()


func _snap_parts() -> void:
	_thrown = false
	_needle_angle = 0.0
	_needle_vel = 0.0
	_slosh = Vector2.ZERO
	_slosh_vel = Vector2.ZERO
	_apply_parts(0.0, 0.0, _pump_back, _level, Vector2.ZERO, 0.0, Vector3.ZERO, Vector3.ONE)


func _level_for(ammo: int) -> float:
	return clampf(float(ammo) / float(maxi(_magazine, 1)), FLUID_MIN, 1.0)


func _pressure() -> float:
	if _ammo < LOW_PRESSURE_AMMO:
		return PRESSURE_FLOOR + PRESSURE_PER_ROUND * float(_ammo)
	return 1.0


func _fire_rate() -> float:
	return weapon.fire_rate if weapon != null else DEFAULT_FIRE_RATE


## Samples a keyframe track ([frame, value, value...] rows, frames ascending) at
## frame f, column col, easing in and out between keys like the Blender curves.
func _sample(track: Array, f: float, col: int) -> Variant:
	var first: Array = track[0]
	if f <= float(first[0]):
		return first[col]
	for i in range(1, track.size()):
		var b: Array = track[i]
		var fb := float(b[0])
		if f < fb:
			var prev: Array = track[i - 1]
			var fa := float(prev[0])
			var k := smoothstep(0.0, 1.0, (f - fa) / maxf(fb - fa, 0.0001))
			return lerp(prev[col], b[col], k)
	var last: Array = track[track.size() - 1]
	return last[col]


## Damped spring step (sub-stepped so low framerates stay stable). Returns (x, v).
static func _spring(x: float, v: float, target: float, omega: float, zeta: float,
		delta: float) -> Vector2:
	var steps := maxi(1, ceili(delta / SPRING_MAX_STEP))
	var h := delta / float(steps)
	for _i in steps:
		v += (omega * omega * (target - x) - 2.0 * zeta * omega * v) * h
		x += v * h
	return Vector2(x, v)


# ---------------------------------------------------------------- spent capsule
## Throws a copy of the (empty) capsule into the world: tumbling toss up and over
## the gun's left side, a bounce or two, then it shrinks away.
func _throw_capsule() -> void:
	if _capsule == null or not is_inside_tree():
		return
	var parent := get_tree().current_scene
	if parent == null:
		return
	var copy := _capsule.duplicate() as Node3D
	if copy == null:
		return
	var fluid := copy.find_child("AcidFluid", true, false)
	if fluid != null:
		fluid.get_parent().remove_child(fluid)
		fluid.free()
	copy.visible = true
	var gt := _capsule.global_transform
	var gb := global_basis.orthonormalized()
	var spent := SpentCapsule.new()
	spent.name = "SpentAcidCapsule"
	parent.add_child(spent)
	spent.add_child(copy)
	copy.transform = Transform3D(Basis.from_scale(gt.basis.get_scale()), Vector3.ZERO)
	var velocity := gb.x * THROW_SIDE + Vector3.UP * THROW_UP - gb.z * THROW_FORWARD
	var spin := -gb.z * randf_range(THROW_ROLL_SPIN.x, THROW_ROLL_SPIN.y) \
			+ Vector3.UP * randf_range(THROW_YAW_SPIN.x, THROW_YAW_SPIN.y)
	spent.launch(Transform3D(gt.basis.orthonormalized(), gt.origin), velocity, spin,
			SPENT_RADIUS * _model_scale, SPENT_GRAVITY, SPENT_RESTITUTION, SPENT_FRICTION,
			SPENT_LIFETIME, SPENT_SHRINK_TIME, Combat.LAYER_WORLD)


class SpentCapsule extends Node3D:
	var _pos := Vector3.ZERO
	var _rot := Basis.IDENTITY
	var _velocity := Vector3.ZERO
	var _spin := Vector3.ZERO
	var _radius := 0.05
	var _gravity := 9.8
	var _restitution := 0.35
	var _friction := 0.55
	var _lifetime := 4.0
	var _shrink_time := 0.5
	var _mask := 1
	var _age := 0.0
	var _resting := false

	func launch(start: Transform3D, velocity: Vector3, spin: Vector3, radius: float,
			gravity: float, restitution: float, friction: float, lifetime: float,
			shrink_time: float, mask: int) -> void:
		_pos = start.origin
		_rot = start.basis
		_velocity = velocity
		_spin = spin
		_radius = radius
		_gravity = gravity
		_restitution = restitution
		_friction = friction
		_lifetime = lifetime
		_shrink_time = shrink_time
		_mask = mask
		global_transform = start

	func _physics_process(delta: float) -> void:
		_age += delta
		if _age >= _lifetime:
			queue_free()
			return
		if not _resting:
			_step(delta)
		var shrink := clampf((_lifetime - _age) / maxf(_shrink_time, 0.01), 0.01, 1.0)
		global_transform = Transform3D(_rot.scaled(Vector3.ONE * shrink), _pos)

	func _step(delta: float) -> void:
		_velocity.y -= _gravity * delta
		var move := _velocity * delta
		var to := _pos + move
		var dir := move.normalized() if move.length_squared() > 0.0 else Vector3.DOWN
		var query := PhysicsRayQueryParameters3D.create(_pos, to + dir * _radius, _mask)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			_pos = to
		else:
			var n: Vector3 = hit.normal
			var p: Vector3 = hit.position
			_pos = p + n * _radius
			var vn := n * _velocity.dot(n)
			var vt := _velocity - vn
			_velocity = vt * _friction - vn * _restitution
			_spin *= 0.5
			if n.y > 0.5 and _velocity.length() < 0.4:
				_resting = true
		if _spin.length_squared() > 0.0001:
			_rot = (Basis(_spin.normalized(), _spin.length() * delta) * _rot).orthonormalized()


# ---------------------------------------------------------------- left hand
## The left hand and the capsule it carries, on the gun as it's drawn this frame.
func _after_pose(_delta: float) -> void:
	var cam := get_parent() as Node3D
	if cam == null or _capsule == null:
		return
	if _rig.fist == null:
		_rig.setup(get_node("LeftHand"), _hand_l)
	var cam_t := cam.global_transform
	var g := cam_t.affine_inverse() * global_transform
	var seen := true
	if _reloading:
		var f := _reload_frame
		_rig.move(_hand_at(f, g, cam_t), cam_t, _held)
		if f >= THROW_FRAME and not _thrown:
			_thrown = true
			_capsule.global_transform = (cam_t * _rig.pose) * _grip.affine_inverse() \
					* (_model_to(_capsule.get_parent(), self) * _capsule_rest)   # it leaves from the hand
			_throw_capsule()
		_held_full = f >= THROW_FRAME or _from_full
		_held = _from_full and f < CLUNK_FRAME or _from_old and f < THROW_FRAME or (f >= LIFT_FROM_FRAME and f < THROW_FRAME) or (f >= NEW_CAPSULE_FRAME and f < CLUNK_FRAME)
		seen = f < THROW_FRAME or f >= NEW_CAPSULE_FRAME or _from_full
	elif _fetching:   # cancelled with nothing on the gun: get the next one, then put it on
		_rig.move(_pocket, cam_t)
		seen = false
		if not _rig.blending():
			_rig.ease_from_here(STOP_EASE)
			_fetching = false
			_putting_back = true
			_held = true
			_held_full = true
	elif _putting_back:
		_rig.move(g * (_carry if _held_full else _grip), cam_t, true)
		if not _rig.blending():
			_rig.ease_from_here(STOP_EASE)
			_putting_back = false
			_held = false
	elif _rig.blending():
		_rig.move(_rig.home(cam_t.affine_inverse()), cam_t)
		_held = false
	else:
		_rig.rest(cam_t)
		_held = false
	_capsule.visible = seen
	if _held:
		var on_gun := _model_to(_capsule.get_parent(), self) * _capsule_rest
		_capsule.global_transform = (cam_t * _rig.pose) * (_carry if _held_full else _grip).affine_inverse() * on_gun


## Where the hand is at reload frame f (camera space); g is the gun there.
func _hand_at(f: float, g: Transform3D, cam_t: Transform3D) -> Transform3D:
	var there := _rig.home(cam_t.affine_inverse())
	var jump := Transform3D(Basis(), ReloadRig.sample(RELOAD_CAPSULE, f, 1) * _model_scale)
	var on_old := g * jump * _grip
	var loose := g * Transform3D(Basis(), ReloadRig.sample(RELOAD_CAPSULE, LIFT_FROM_FRAME, 1) * _model_scale) * _grip
	var up := g * Transform3D(Basis(Vector3.RIGHT, 0.12), LIFT) * _grip
	var let_go := Transform3D(Basis.from_euler(Vector3(-0.15, 0.3, 0.1)) * up.basis, up.origin + FLING)
	var flung := Transform3D(Basis.from_euler(Vector3(-0.3, 0.45, 0.05)) * up.basis, FLING_TO)
	var on_new := g * jump * _carry
	var over := g * Transform3D(Basis.from_euler(Vector3(0.2, 0.15, 0.12)), OVER) * _carry
	var lined_up := g * Transform3D(Basis(), LINED_UP) * _carry
	if _from_full and f < NEW_CAPSULE_FRAME:
		return _pocket
	if _from_old and f < LIFT_FRAME:
		return up
	if f < LIFT_FROM_FRAME:
		return ReloadRig.sample([[0.0, there, ReloadRig.STOP], [GRAB_FRAME, on_old, ReloadRig.STOP],
				[LIFT_FROM_FRAME, on_old, ReloadRig.STOP]], f)
	if f < THROW_FRAME:
		return ReloadRig.sample([[LIFT_FROM_FRAME, loose, ReloadRig.STOP], [LIFT_FRAME, up, ReloadRig.STOP],
				[THROW_FRAME, let_go, ReloadRig.HIT]], f)
	if f < CLUNK_FRAME:
		return ReloadRig.sample([[LIFT_FRAME, up, ReloadRig.STOP], [THROW_FRAME, let_go, ReloadRig.VIA],
				[FLING_END_FRAME, flung, ReloadRig.VIA],
				[NEW_CAPSULE_FRAME, _pocket, ReloadRig.STOP], [OVER_FRAME, over, ReloadRig.VIA],
				[LINED_UP_FRAME, lined_up, ReloadRig.STOP], [CLUNK_FRAME, g * _carry, ReloadRig.HIT]], f)
	return ReloadRig.sample([[CLUNK_FRAME, on_new, ReloadRig.STOP], [LET_GO_FRAME, on_new, ReloadRig.STOP],
			[HAND_HOME_FRAME, there, ReloadRig.STOP]], f)
