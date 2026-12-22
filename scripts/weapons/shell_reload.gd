extends "res://scripts/weapons/reload_rig.gd"
## Loading a tube magazine one shell at a time (Susie, SPAS-12; susie_view.gd).
## The player starts one reload per shell; here they run together: the gun stays
## up while the left hand goes round and round between the pouch and the loading
## port, and the shell goes home just as its round is counted. After the last one
## the hand goes back to the pump, and racks it if the gun had run dry.
##
## `plan`: port  the hand as the shell is right in (gun space, metres)
##         in_line  the way the shell slides in (gun space, unit vector)
##         pocket   the hand at the pouch (camera space)
##         offset, rotation  the gun held up for loading

const FIRST_REACH := 0.4      ## of a shell's time: the hand is at the pouch
const OTHER_REACH := 0.31
const AT_PORT := 0.82        ## the shell's nose in the port
const HOME := 0.97           ## pushed right in
const PUSH := 0.05           ## m the shell slides in
const FULL_TIME := 0.6       ## a shell slower than this: the hand goes all the way to the pouch
const RAISE_TIME := 0.29     ## s to bring the gun up
const LOWER_EASE := 0.28
const RACK_AFTER := 0.27     ## s after the last shell: the hand is back on the pump

var plan := {}
var gun: Node3D
var shell: Node3D            ## top level, its long axis +Y, its middle at its origin
var pos := Vector3.ZERO
var rot := Vector3.ZERO
var loading := false
var racked := false          ## true for the one frame the pump should start racking
var _t_shell := 0.0
var _shell_len := 0.47
var _raised := 0.0
var _count := 0              ## shells loaded this time
var _ran_dry := false
var _since := 10.0           ## s since the last shell went in or it was stopped
var _ending := false         ## a shell just went in; false again if another is started
var _drop := Vector3.ZERO    ## a shell let go of: its speed (world, m/s)
var _dropping := -1.0        ## s left of seeing it fall


func start(duration: float, from_empty: bool) -> void:
	if not loading:
		_count = 0
		_ran_dry = from_empty
		ease_from_here(0.3 if blending() or _raised > 0.0 else 0.1)
	loading = true
	_t_shell = 0.0
	_shell_len = maxf(duration, 0.05)
	_since = 0.0


## A shell is in. If there's room the player starts the next at once.
func finish() -> void:
	_count += 1
	_since = 0.0
	loading = false
	_ending = true


func cancel() -> void:
	if not loading:
		return
	loading = false
	_ending = false
	_ran_dry = false
	ease_from_here(LOWER_EASE)
	if shell.visible:   # it slips out of the hand
		_drop = gun.global_basis.orthonormalized() * Vector3(-0.25, -1.2, 0.0)
		_dropping = 0.2


func animate(delta: float) -> void:
	advance(delta)
	racked = false
	if _dropping > 0.0:
		_dropping -= delta
		_drop.y -= 9.8 * delta
		shell.global_position += _drop * delta
		shell.global_basis = Basis(shell.global_basis.z.normalized(), -5.0 * delta) * shell.global_basis
	if loading:
		_ending = false
		_t_shell += delta
	else:
		if _ending:   # that was the last one
			_ending = false
			ease_from_here(LOWER_EASE)
		var before := _since
		_since += delta
		if _ran_dry and before < RACK_AFTER and _since >= RACK_AFTER:
			racked = true
			_ran_dry = false
	_raised = move_toward(_raised, 1.0 if loading else 0.0, delta / RAISE_TIME)
	var up := smoothstep(0.0, 1.0, _raised)
	var p: Vector3 = plan.offset * up
	var r: Vector3 = plan.rotation * up
	if loading:
		var u := _t_shell / _shell_len
		# it leans into the push and rocks back while the hand is away
		var press := smoothstep(AT_PORT - 0.06, HOME, u)
		if _count > 0:
			press += 1.0 - smoothstep(0.0, 0.3, u)
		var wait := sin(clampf(u / AT_PORT, 0.0, 1.0) * PI) * up
		p += Vector3(0.0, 0.007, 0.0) * press + Vector3(0.0, -0.005, 0.004) * wait
		r += Vector3(0.03, 0.0, -0.02) * press + Vector3(-0.02, 0.015, 0.03) * wait
	pos = mix(&"pos", p)
	rot = mix(&"rot", r)


func follow(cam: Transform3D) -> void:
	var cam_inv := cam.affine_inverse()
	var g := cam_inv * gun.global_transform
	if not loading:
		shell.visible = _dropping > 0.0
		if blending():
			move(home(cam_inv), cam)
		else:
			rest(cam)
		return
	var u := _t_shell / _shell_len
	var into: Vector3 = plan.in_line
	var port: Transform3D = g * plan.port
	var at_port: Transform3D = g * Transform3D(Basis(), -into * PUSH) * plan.port
	var under: Transform3D = g * Transform3D(Basis(), -into * PUSH * 1.3 + Vector3(-0.012, -0.05, 0.0)) * plan.port
	# Slow enough, the hand goes down to the pouch out of view; loading fast it only
	# dips below the gun and has the next shell ready in the fist.
	var turn := FIRST_REACH if _count == 0 else OTHER_REACH
	var depth := clampf(_shell_len / (FULL_TIME * (0.8 if _count == 0 else 1.0)), 0.45, 1.0)
	var pouch: Transform3D = under.interpolate_with(plan.pocket, depth)
	var from := home(cam_inv) if _count == 0 else port
	var keys: Array = [[0.0, from, STOP], [turn, pouch, STOP], [lerpf(turn, AT_PORT, 0.74), under, VIA],
			[AT_PORT, at_port, VIA], [HOME, port, STOP]]
	move(sample(keys, u), cam)
	if _dropping > 0.0 and u < turn * 0.92:   # the last one is still falling
		return
	_dropping = -1.0
	shell.visible = u > turn * 0.92 and u < HOME
	if shell.visible:
		shell.global_transform = (cam * pose) * (plan.shell as Transform3D)
