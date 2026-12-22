extends "res://scripts/dev/casino_overhaul.gd"
## The grand stairs from the main floor up to the high rollers' lounge, run by
## build_casino_map.gd: marble steps with brass nosings, the red runner carried on
## up the middle, and a brass handrail on the solid sides.
##
## These are dressing, like the garage's stairs: you walk on a smooth invisible
## slope (_lounge_stairs() in build_casino_map.gd) that runs through the middle of
## every tread, so nobody snags on a step. Coordinates as in casino_overhaul.gd.

const STEPS := 18
const Y0 := 18.0          ## the foot...
const Y1 := 30.0          ## ...and the top, at LZ
const HALF := 4.5         ## half the width, between the sides
const RUNNER := 4.0       ## as wide as the runner on the floor (_main_ov)
const UNDER := 0.4        ## the slope's underside is this far below it
const SIDE_X := 4.6       ## the sides' middle, and how high they stand
const SIDE_H := 1.0

var _steps: Kit


func build() -> void:
	_off = b.SHIFT["Main"]   # it stands in the main floor
	_steps = Kit.new()
	_steps.name = "LoungeStairSteps"
	_kits.append([_steps, b._decor, true])
	_flight()
	_sides()
	_finish()


func _flight() -> void:
	var run := (Y1 - Y0) / STEPS
	var rise := LZ / STEPS
	var red := M("OvRunner", Color(0.38, 0.04, 0.05), 0.95, 0.0, true)
	var trim := M("OvRunnerGold", Color(0.65, 0.5, 0.2), 0.7, 0.0, true)
	var bare := HALF - RUNNER * 0.5
	for i in STEPS:
		var top := (i + 0.5) * rise
		var y := Y0 + i * run                  # its front edge
		var bottom := maxf(0.0, top - rise - 0.15)
		box(_steps, marble(), 0.0, y + run * 0.5, bottom, HALF * 2.0, run, top - bottom)
		for e: float in [-1.0, 1.0]:
			box(_steps, brass(), e * (HALF - bare * 0.5), y + 0.03, top, bare, 0.07, 0.008)
		# The runner: over the tread, down the front, a brass rod in the corner.
		var front := rise if i > 0 else top
		for s: Array in [[0.0, RUNNER, red, 0.012], [-RUNNER * 0.5 + 0.12, 0.1, trim, 0.015], [RUNNER * 0.5 - 0.12, 0.1, trim, 0.015]]:
			box(_steps, s[2], s[0], y + run * 0.5 - s[3] * 0.5, top, s[1], run + s[3], s[3])
			box(_steps, s[2], s[0], y - s[3] * 0.5, top - front, s[1], s[3], front)
		box(_steps, brass(), 0.0, y - 0.025, top - front + 0.015, RUNNER + 0.16, 0.025, 0.025)
	# A smooth underside: the space below the top end is open.
	var ang := atan2(LZ, Y1 - Y0)
	var f := X(0.0, (Y0 + Y1) * 0.5, LZ * 0.5) * Transform3D(Basis(Vector3.RIGHT, ang), Vector3.ZERO)
	lbox(_steps, dark_marble(), f, Vector3(0, -UNDER + 0.08, 0), Vector3(HALF * 2.0, 0.16, Vector2(Y1 - Y0, LZ).length()))


## A handrail along the top of each side, and a post at its foot.
func _sides() -> void:
	var ang := atan2(LZ, Y1 - Y0)
	var length := Vector2(Y1 - Y0, LZ).length()
	for e: float in [-1.0, 1.0]:
		var f := X(e * SIDE_X, (Y0 + Y1) * 0.5, LZ * 0.5) * Transform3D(Basis(Vector3.RIGHT, ang), Vector3.ZERO)
		lbox(_steps, gold(), f, Vector3(0, SIDE_H + 0.03, 0), Vector3(0.23, 0.08, length))
		# Under it, a strip that hides the ends of the steps.
		lbox(_steps, dark_marble(), f, Vector3(0, -UNDER * 0.5 - 0.01, 0), Vector3(0.19, UNDER + 0.06, length))
		for s: float in [-1.0, 1.0]:   # a line of brass along both faces
			lbox(_steps, brass(), f, Vector3(s * 0.08, 0.3, 0), Vector3(0.012, 0.04, length))
		box(_steps, dark_marble(), e * SIDE_X, Y0 - 0.05, 0.0, 0.4, 0.4, 0.2)
		box(_steps, marble(), e * SIDE_X, Y0 - 0.05, 0.2, 0.32, 0.32, 1.0)
		box(_steps, gold(), e * SIDE_X, Y0 - 0.05, 1.2, 0.4, 0.4, 0.08)
		_steps.cyl(brass(), X(e * SIDE_X, Y0 - 0.05, 1.28), 0.13, 0.04, 0.22, 12)
		_steps.solid(X(e * SIDE_X, Y0 - 0.05, 0.75), Vector3(0.4, 1.5, 0.4))
