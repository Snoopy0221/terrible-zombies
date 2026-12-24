extends RefCounted
## What every reload animation shares: the left hand's way between the gun and
## what it fetches, smooth keyframe tracks, and blending out of whatever pose a
## reload was interrupted in. The gun views and pistol_reload.gd each own one.
##
## There is one left hand but two meshes: "cup" (FPHands HandL) lies on the
## forend, "fist" (ViewHand) carries things. They are shown as one hand: its pose
## is kept in the fist's frame and in camera space, and near its place on the
## gun it's drawn as the open cup, further out as the fist (CUP_TO_FIST lines
## the forearms and fingertips up, so the change can't be seen in the move).
##
## Tracks are arrays of [time, value, how], values Vector3, float or Transform3D.
## The motion runs through the keys without stopping at each of them; `how`:
const VIA := 0    ## passes through at speed (the default)
const STOP := 1   ## comes to rest
const HIT := 2    ## arrives at speed and stops dead (a magazine seating)

## fist pose = cup pose * this (fitted to the wrist, forearm and nails of the two meshes).
const CUP_TO_FIST := Transform3D(Vector3(0.35984686, 0.84608036, 0.393266), Vector3(-0.8067239, 0.49390543, -0.32442826),
		Vector3(-0.4687287, -0.20051274, 0.86028355), Vector3(-0.00024678465, -0.005497763, 0.0070164725))
## Within this distance (metres) of its place on the gun the hand is the open cup.
const OPEN_NEAR := 0.075
## s over which an interrupted hand loses its speed.
const RUN_ON := 0.035

var fist: ViewHand
var cup: MeshInstance3D          ## null for the pistol (nothing to rest on)
var pose := Transform3D.IDENTITY ## the left hand now (fist frame, camera space)
var home_pose := Transform3D.IDENTITY   ## pistol: where the hand waits out of view
var _cup_rest := Transform3D.IDENTITY
var _scale := 1.0

var _last := {}                  ## mix(): name -> value shown last frame
var _from := {}                  ## ... and when the blend began
var _from_pose := Transform3D.IDENTITY
var _speed_now := Vector3.ZERO   ## of the hand, m/s
var _from_speed := Vector3.ZERO
var _delta := 0.0
var _t := 1.0
var _len := 0.0


func setup(fist_hand: ViewHand, cup_hand: MeshInstance3D) -> void:
	fist = fist_hand
	cup = cup_hand
	if cup:
		_cup_rest = cup.transform
		_scale = cup.global_basis.get_scale().x


## A hand closed round something at `at`, that thing pointing along `up` (out of
## the thumb side), the forearm going off towards `arm`.
static func grip(at: Vector3, up: Vector3, arm: Vector3) -> Transform3D:
	var y := up.normalized()
	var z := (arm - y * arm.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)


# ---------------------------------------------------------------- blending

## Everything from here eases out of what's on screen now into its new motion; the
## hand runs on a little the way it was going, so it doesn't stop dead.
func ease_from_here(seconds: float) -> void:
	_from = _last.duplicate()
	_from_pose = pose
	_from_speed = _speed_now
	_t = 0.0
	_len = seconds


## Call once a frame before mix() and move().
func advance(delta: float) -> void:
	_t += delta
	_delta = delta


func blending() -> bool:
	return _t < _len


func _weight() -> float:
	return smoothstep(0.0, 1.0, _t / _len) if _t < _len else 1.0


## `value`, eased out of what this `name` showed when the blend began.
func mix(name: StringName, value: Variant) -> Variant:
	if _t < _len and _from.has(name):
		value = lerp(_from[name], value, _weight())
	_last[name] = value
	return value


# ---------------------------------------------------------------- the hand

## Its place on the gun (or out of view, for the pistol), in camera space.
func home(cam_inv: Transform3D) -> Transform3D:
	if cup == null:
		return home_pose
	return ((cam_inv * (cup.get_parent() as Node3D).global_transform) * _cup_rest).orthonormalized() * CUP_TO_FIST


## Puts the hand at `target` (camera space), or on its way there. Closed if it's
## `carrying` something, even near its place on the gun.
func move(target: Transform3D, cam: Transform3D, carrying := false) -> void:
	if _t < _len:
		var from := _from_pose
		from.origin += _from_speed * RUN_ON * (1.0 - exp(-_t / RUN_ON))
		target = from.interpolate_with(target, _weight())
	if _delta > 0.0:
		_speed_now = (target.origin - pose.origin) / _delta
	pose = target
	var near := cup != null and not carrying and pose.origin.distance_to(home(cam.affine_inverse()).origin) < OPEN_NEAR
	if cup:
		cup.visible = near
	fist.visible = not near
	if near:
		cup.global_transform = (cam * pose * CUP_TO_FIST.affine_inverse()).scaled_local(Vector3.ONE * _scale)
	else:
		fist.global_transform = (cam * pose).scaled_local(Vector3.ONE * _scale)
		FPHands.reach(fist.hand, cam, FPHands.ELBOW_L)   # as the cup's does, so one can turn into the other


## Back on the gun, exactly where it rests.
func rest(cam: Transform3D) -> void:
	fist.visible = false
	if cup:
		cup.transform = _cup_rest
		cup.visible = true
	pose = home(cam.affine_inverse())
	_speed_now = Vector3.ZERO


# ---------------------------------------------------------------- tracks

static func _how(key: Array, default: int) -> int:
	return key[-1] if key[-1] is int else default


## The track's value at time t. col picks the value when a key has several.
static func sample(keys: Array, t: float, col := 1) -> Variant:
	if t <= float(keys[0][0]):
		return keys[0][col]
	var i := 1
	while i < keys.size() and t > float(keys[i][0]):
		i += 1
	if i == keys.size():
		return keys[-1][col]
	var a: Array = keys[i - 1]
	var b: Array = keys[i]
	var span := maxf(float(b[0]) - float(a[0]), 0.00001)
	var k := (t - float(a[0])) / span
	var before: Array = keys[i - 2] if i >= 2 else []
	var after: Array = keys[i + 1] if i + 1 < keys.size() else []
	if a[col] is Transform3D:
		return _sample_pose(before, a, b, after, span, k, col)
	return _hermite(a[col], b[col], _speed(before, a, b, false, col) * span,
			_speed(a, b, after, true, col) * span, k)


static func _hermite(p: Variant, q: Variant, v: Variant, w: Variant, k: float) -> Variant:
	var k2 := k * k
	var k3 := k2 * k
	return p * (2.0 * k3 - 3.0 * k2 + 1.0) + v * (k3 - 2.0 * k2 + k) + q * (3.0 * k2 - 2.0 * k3) + w * (k3 - k2)


## How fast the track goes through key `b` (value units per time unit). Never
## past the keys on either side: each axis turns round exactly at its key.
static func _speed(a: Array, b: Array, c: Array, arriving: bool, col: int) -> Variant:
	var how := _how(b, VIA)
	if how == HIT and arriving:
		return (b[col] - a[col]) * (2.0 / maxf(float(b[0]) - float(a[0]), 0.00001))
	if how != VIA or a.is_empty() or c.is_empty():
		return b[col] * 0.0
	var into: Variant = (b[col] - a[col]) / maxf(float(b[0]) - float(a[0]), 0.00001)
	var out: Variant = (c[col] - b[col]) / maxf(float(c[0]) - float(b[0]), 0.00001)
	if into is Vector3:
		return Vector3(_turn(into.x, out.x), _turn(into.y, out.y), _turn(into.z, out.z))
	return _turn(into, out)


static func _turn(into: float, out: float) -> float:
	return 0.0 if into * out <= 0.0 else 2.0 * into * out / (into + out)   # harmonic mean


## Poses: the place as above but free to swing wide round a via key (Catmull-Rom),
## the turn blended the same way on quaternions.
static func _sample_pose(before: Array, a: Array, b: Array, after: Array, span: float, k: float, col: int) -> Transform3D:
	var pa: Transform3D = a[col]
	var pb: Transform3D = b[col]
	var qa := pa.basis.get_rotation_quaternion()
	var qb := _near(pb.basis.get_rotation_quaternion(), qa)
	var v := Vector3.ZERO
	var w := Vector3.ZERO
	var qv := Quaternion(0, 0, 0, 0)
	var qw := Quaternion(0, 0, 0, 0)
	if _how(a, STOP) == VIA and not before.is_empty():
		var p: Transform3D = before[col]
		var s := span / maxf(float(b[0]) - float(before[0]), 0.00001)
		v = (pb.origin - p.origin) * s
		qv = (qb - _near(p.basis.get_rotation_quaternion(), qa)) * s
	var how := _how(b, STOP)
	if how == VIA and not after.is_empty():
		var p: Transform3D = after[col]
		var s := span / maxf(float(after[0]) - float(a[0]), 0.00001)
		w = (p.origin - pa.origin) * s
		qw = (_near(p.basis.get_rotation_quaternion(), qb) - qa) * s
	elif how == HIT:
		w = (pb.origin - pa.origin) * 2.0
	var at: Vector3 = _hermite(pa.origin, pb.origin, v, w, k)
	var q: Quaternion = _hermite(qa, qb, qv, qw, k)
	return Transform3D(Basis(q.normalized()), at)


static func _near(q: Quaternion, to: Quaternion) -> Quaternion:
	return q if q.dot(to) >= 0.0 else -q


## A knock at time 0: a quick push that swings back and dies away (seconds, so it
## feels the same however fast the reload is). Peaks near 1 at about 0.04 s.
static func knock(seconds: float) -> float:
	if seconds <= 0.0:
		return 0.0
	return 1.85 * sin(seconds * 30.0) * exp(-seconds * 13.0)
