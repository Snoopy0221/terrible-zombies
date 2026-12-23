extends "res://scripts/weapons/reload_rig.gd"
## A magazine change for any gun with a magazine: the MPL and AK-74u (mpl_view.gd)
## and the pistol (player.gd). With rounds left the left hand takes the old
## magazine out and stows it; from empty the old one is dropped while the hand is
## already on its way for the next, and the bolt or slide is let go at the end.
##
## While the hand has a magazine the magazine follows the hand, so they can't
## drift apart. `plan` says when (fractions of the reload) and where:
##   hold      the hand on the seated magazine      (gun space, metres)
##   well      which way the magazine comes out     (gun space, unit vector)
##   pocket    the hand where magazines are kept    (camera space, out of view)
##   handle    the hand on the cocking handle, travel how far it's pulled (gun space)
##   tac, empty  the two reloads: `at` the moments, `gun` the gun's own track
##     [time, offset, rotation], `knocks` what hits it [moment, offset, rotation]
## An empty reload may have `slide`: the moment the slide is let go.

enum { IDLE, RELOAD, FETCH, RETURN }

const START_EASE := 0.12     ## s out of the ready pose
const AGAIN_EASE := 0.32     ## s out of a reload that was just stopped
const STOP_EASE := 0.26      ## s back to the ready pose after a cancel
const RETURN_TIME := 0.26    ## s to put the magazine back in after a cancel
const FALL := 0.95           ## m a dropped magazine falls before it's out of the way

var plan := {}
var gun: Node3D              ## the gun's own node; `mag` is somewhere under it
var mag: Node3D
var _mag_local := Transform3D.IDENTITY
var _mag_rest := Transform3D.IDENTITY   ## in gun space

## What animate() worked out for this frame.
var pos := Vector3.ZERO
var rot := Vector3.ZERO
var bolt := 0.0              ## 0..1 pulled back

var held := false            ## the hand has the magazine (it's out of the gun)
var falling := false
var state := IDLE
var _u := 0.0
var _duration := 1.0
var _way := {}
var _fall := 0.0             ## 0..1 of the drop
var _fall_time := 0.3
var _in_hand_already := false   ## started again with a magazine still in the hand (or on its way to one)


func setup_gun(gun_node: Node3D, mag_node: Node3D, gun_plan: Dictionary) -> void:
	gun = gun_node
	mag = mag_node
	plan = gun_plan
	_mag_local = mag.transform
	_mag_rest = _mag_local
	var n := mag.get_parent()
	while n != gun:
		if n is Node3D:
			_mag_rest = (n as Node3D).transform * _mag_rest
		n = n.get_parent()


func start(duration: float, from_empty: bool) -> void:
	ease_from_here(AGAIN_EASE if state != IDLE or blending() else START_EASE)
	_in_hand_already = held or falling
	state = RELOAD
	_u = 0.0
	_duration = maxf(duration, 0.1)
	_way = plan.empty if from_empty else plan.tac
	if not _in_hand_already and _way.at.has("eject"):
		_fall = 0.0
		_fall_time = (float(_way.at.pocket) - float(_way.at.eject)) * _duration


## Interrupted: the magazine goes back in (a dropped one: the next one does) and
## the hand back to the gun.
func cancel() -> void:
	if state != RELOAD:
		return
	ease_from_here(STOP_EASE)
	if held:
		state = RETURN
	elif falling:
		state = FETCH
	else:
		state = IDLE


func finish() -> void:
	if state == RELOAD:
		ease_from_here(0.1)
		state = IDLE
		held = false
		falling = false


## The gun's own part of it, before the gun is placed.
func animate(delta: float) -> void:
	advance(delta)
	var p := Vector3.ZERO
	var r := Vector3.ZERO
	var b := 0.0
	if state == RELOAD:
		_u += delta / _duration
		var at: Dictionary = _way.at
		p = sample(_way.gun, _u, 1)
		r = sample(_way.gun, _u, 2)
		for k in _way.knocks:
			var hit := knock((_u - float(at[k[0]])) * _duration)
			p += k[1] * hit
			r += k[2] * hit
		if at.has("bolt"):
			b = smoothstep(at.bolt, at.pulled, _u) * (1.0 - smoothstep(at.let_go, at.let_go + 0.045 / _duration, _u))
	if falling:
		_fall = minf(_fall + delta / _fall_time, 1.0)
	pos = mix(&"pos", p)
	rot = mix(&"rot", r)
	bolt = mix(&"bolt", b)


## Nothing going on: no reload, and nothing still easing back after one.
func is_idle() -> bool:
	return state == IDLE and not falling and not held and not blending()


## 1 while an empty gun's slide is still locked back.
func slide_locked() -> bool:
	return state != RELOAD or not _way.at.has("slide") or _u < float(_way.at.slide)


## The hand and the magazine, once the gun is where it'll be drawn.
func follow(cam: Transform3D) -> void:
	var cam_inv := cam.affine_inverse()
	var g := cam_inv * gun.global_transform
	var on_mag: Transform3D = g * plan.hold
	match state:
		RELOAD:
			_follow_reload(g, on_mag, cam, cam_inv)
		FETCH:   # the dropped one falls out of view, then the next comes up
			move(plan.pocket, cam)
			if _fall >= 1.0 and not blending():
				ease_from_here(RETURN_TIME)
				state = RETURN
				falling = false
				held = true
		RETURN:
			move(on_mag, cam, true)
			if not blending():
				ease_from_here(STOP_EASE)
				state = IDLE
				held = false
		_:
			if blending():
				move(home(cam_inv), cam)
			else:
				rest(cam)
	if falling:
		_drop(g, cam)
	elif held:
		mag.global_transform = (cam * pose) * (plan.hold as Transform3D).affine_inverse() * _mag_rest
	else:
		mag.transform = _mag_local


func _follow_reload(g: Transform3D, on_mag: Transform3D, cam: Transform3D, cam_inv: Transform3D) -> void:
	var at: Dictionary = _way.at
	var well: Vector3 = plan.well
	var under: Transform3D = g * Transform3D(Basis.from_euler(plan.get("tilt", Vector3.ZERO)), well * float(plan.clear)) * plan.hold
	var lined_up: Transform3D = g * Transform3D(Basis(), well * float(plan.clear) * 0.62) * plan.hold
	var there := home(cam_inv)
	var keys: Array = [[0.0, there, STOP]]
	if at.has("grab"):
		keys.append([at.grab, on_mag, STOP])
		keys.append([at.tug, on_mag, STOP])
		keys.append([lerpf(at.tug, at.pocket, 0.42), g * Transform3D(Basis(), well * float(plan.clear)) * plan.hold, VIA])
	keys.append([at.pocket, plan.pocket, STOP])
	keys.append([at.back, plan.pocket, STOP])
	keys.append([at.under, under, VIA])
	keys.append([at.push, lined_up, STOP])
	keys.append([at.seat, on_mag, HIT])
	keys.append([at.leave, on_mag, STOP])
	if at.has("bolt"):
		var handle: Transform3D = plan.handle
		var back := Transform3D(Basis(), plan.travel)
		for by in plan.get("round", []):
			keys.append([lerpf(at.leave, at.reach, by[0]), g * by[1], VIA])
		keys.append([at.reach, g * handle, STOP])
		keys.append([at.bolt, g * handle, STOP])
		keys.append([at.pulled, g * back * handle, STOP])
		keys.append([at.let_go, g * back * handle, STOP])
		for by in plan.get("round", []):
			keys.append([lerpf(at.let_go, at.home, 0.75 - 0.5 * by[0]), g * by[1], VIA])
	keys.append([at.home, there, STOP])
	var target: Transform3D = sample(keys, _u)
	if _in_hand_already and _u < float(at.back):   # skips straight to putting it in
		target = plan.pocket
		falling = falling and (_fall < 1.0 or blending())   # the hand gets there first
		held = not falling
	elif at.has("grab"):
		held = _u > float(at.tug) and _u < float(at.seat)
	else:
		falling = _u > float(at.eject) and _u < float(at.seat) and _fall < 1.0 and not held
		held = not falling and _u > float(at.eject) and _u < float(at.seat)
	move(target, cam, held)


## A dropped magazine: slides out of the well, then falls out of view.
func _drop(g: Transform3D, cam: Transform3D) -> void:
	var k := _fall
	var out: float = float(plan.clear) * 1.4 * smoothstep(0.0, 0.8, k)
	var fall := FALL * k * k * k
	var there := g * Transform3D(Basis(Vector3.RIGHT, -0.7 * k * k), (plan.well as Vector3) * out) * _mag_rest
	there.origin.y -= fall
	mag.global_transform = cam * there
