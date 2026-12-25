extends "res://scripts/weapons/mag_reload.gd"
## The pistol's magazine change (the pistol is part of player.tscn, so player.gd
## runs this): the gun rolls onto its side with the grip turned in, the magazine
## drops free, the left hand brings the next one up and slaps it home, and from
## empty the slide runs forward. The pistol is held in the right hand alone: the left is
## out of view, below the screen, the rest of the time.

const AXIS := Vector3(0.0, 0.9563, -0.2924)       ## up the grip (its bottom end leans back)
const MAG_BASE := Vector3(0.0, -0.128, 0.0715)   ## the magazine's floor plate, seated
const HAND_SCALE := 1.38   ## the pistol is life size, and so is the hand that loads it


func setup_pistol(pistol: Node3D, mag_base: MeshInstance3D, hand: ViewHand) -> void:
	setup(hand, null)
	_scale = HAND_SCALE
	setup_gun(pistol, mag_base, _plan())
	home_pose = plan.pocket
	pose = home_pose
	# The model has only the floor plate, as nothing else shows with the magazine in
	# the grip. Out of it there has to be a magazine on it.
	var body := MeshInstance3D.new()
	body.name = "MagBody"
	var box := BoxMesh.new()
	box.size = Vector3(0.021, 0.088, 0.034)
	body.mesh = box
	body.position = Vector3(0.0, 0.046, 0.0)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.set_surface_override_material(0, mag_base.get_active_material(0))
	mag_base.add_child(body)


static func _plan() -> Dictionary:
	var at := {eject = 0.15, pocket = 0.31, back = 0.32, under = 0.47, push = 0.51, seat = 0.56, leave = 0.63, home = 0.84}
	var track := [
		[0.0, Vector3.ZERO, Vector3.ZERO],
		[0.04, Vector3(0.0, -0.01, 0.004), Vector3(-0.05, 0.0, 0.08)],
		[0.24, Vector3(-0.035, 0.085, 0.03), Vector3(0.36, 0.17, -1.02)],
		[0.35, Vector3(-0.045, 0.078, 0.035), Vector3(0.26, 0.2, -1.1)],
		[0.5, Vector3(-0.04, 0.085, 0.03), Vector3(0.32, 0.16, -1.02)],
		[0.63, Vector3(-0.035, 0.08, 0.03), Vector3(0.3, 0.14, -0.98)],
		[0.78, Vector3(-0.015, 0.05, 0.015), Vector3(0.18, 0.06, -0.4)],
		[0.91, Vector3(0.0, -0.006, -0.004), Vector3(-0.035, -0.01, 0.06)],
		[0.985, Vector3.ZERO, Vector3.ZERO]]
	var knocks := [["eject", Vector3(0.004, 0.004, 0), Vector3(0.03, 0, -0.04)],
		["seat", Vector3(0.006, 0.016, 0), Vector3(0.09, 0, -0.06)]]
	var slide_at := at.duplicate()
	slide_at.slide = 0.72
	return {
		hold = grip(MAG_BASE + AXIS * 0.012, AXIS, Vector3(0.75, 0, 0.4)),
		well = -AXIS, clear = 0.105, tilt = Vector3(0.15, 0.0, 0.25),
		pocket = grip(Vector3(-0.1, -0.4, -0.31), Vector3(0.45, 1, -0.2), Vector3(-0.6, -0.4, 0.7)),
		tac = {at = at, gun = track, knocks = knocks},
		empty = {at = slide_at, gun = track,
			knocks = knocks + [["slide", Vector3(0, 0.002, -0.014), Vector3(-0.07, 0, 0.03)]]},
	}
