extends GunView
## SMG / carbine viewmodel (MPL, AK-74u): per-shot recoil, bolt kick and muzzle flash;
## the magazine change is MagReload's (mag_reload.gd), planned here for each gun.
##
## Model parts (assets/models/weapons/mpl.glb, see art/weapons/README.md):
## Magazine (origin where it seats in the grip), Bolt (cocking handle, slides
## back along +Z), Muzzle (empty at the barrel tip).
##
## The @export values default to the MPL; another gun sets its own in its
## view scene (see ak74u_view.tscn).

@export var MODEL_ROOT := "MPL"

# --- recoil (per shot, decays)
@export var KICK_BACK := 0.022            ## metres back per shot
@export var KICK_UP := 0.035              ## radians muzzle climb per shot
@export var KICK_SIDE := 0.012            ## radians random sideways
const KICK_MAX := 2.2               ## cap on stacked kicks
const KICK_RECOVER := 14.0          ## per second
const AIMED_KICK := 0.45
const BOLT_KICK := 0.25             ## model units the bolt kicks back on each shot

# --- muzzle flash
const FLASH_TIME := 0.035
const FLASH_COLOR := Color(1.0, 0.75, 0.35)

# --- idle sway
const IDLE_PERIOD := 2.6
const IDLE_POS := Vector3(0.004, 0.006, 0.0)

# --- reload (mag_reload.gd says what everything here means)
const MagReload := preload("res://scripts/weapons/mag_reload.gd")
@export var BOLT_TRAVEL := 0.35     ## model units the cocking handle comes back

## MPL: rolled away so the left side and the grip's well face you; the left hand
## finds the cocking handle on that same side.
static func _mpl_plan() -> Dictionary:
	return {
		hold = MagReload.grip(Vector3(0.0, -0.185, 0.037), Vector3(0, 1, 0), Vector3(-0.75, 0, 0.66)),
		well = Vector3(0, -1, 0), clear = 0.115, tilt = Vector3(0.18, 0.0, -0.1),
		pocket = MagReload.grip(Vector3(0.0, -0.52, -0.35), Vector3(0.1, 1, -0.15), Vector3(-0.5, 0, 0.85)),
		handle = Transform3D(Basis.from_euler(Vector3(0.12, 0.19, -0.36)).inverse()   # palm against its side, fingers in front of it
				* MagReload.grip(Vector3.ZERO, Vector3(0.0, 0.65, 0.76), Vector3(-0.35, -0.7, 0.6)).basis, Vector3(-0.05, 0.062, -0.078)),
		tac = {
			at = {grab = 0.15, tug = 0.19, pocket = 0.37, back = 0.45, under = 0.6, push = 0.65, seat = 0.7, leave = 0.77, home = 0.95},
			gun = [
				[0.0, Vector3.ZERO, Vector3.ZERO],
				[0.04, Vector3(0.0, -0.008, 0.006), Vector3(-0.03, 0.0, 0.04)],
				[0.17, Vector3(-0.035, 0.115, 0.02), Vector3(0.3, 0.2, -0.42)],
				[0.26, Vector3(-0.03, 0.125, 0.015), Vector3(0.34, 0.2, -0.36)],
				[0.45, Vector3(-0.04, 0.115, 0.03), Vector3(0.27, 0.24, -0.46)],
				[0.64, Vector3(-0.04, 0.12, 0.02), Vector3(0.32, 0.22, -0.44)],
				[0.76, Vector3(-0.03, 0.115, 0.02), Vector3(0.3, 0.18, -0.38)],
				[0.91, Vector3(0.0, -0.008, -0.004), Vector3(-0.035, -0.01, 0.045)],
				[0.985, Vector3.ZERO, Vector3.ZERO]],
			knocks = [["tug", Vector3(0, -0.006, 0), Vector3(-0.03, 0, 0.02)],
				["seat", Vector3(0, 0.014, 0), Vector3(0.05, 0, -0.03)]]},
		empty = {
			at = {eject = 0.09, pocket = 0.2, back = 0.25, under = 0.4, push = 0.44, seat = 0.48, leave = 0.53,
				reach = 0.63, bolt = 0.65, pulled = 0.72, let_go = 0.745, home = 0.92},
			gun = [
				[0.0, Vector3.ZERO, Vector3.ZERO],
				[0.03, Vector3(0.0, -0.01, 0.006), Vector3(-0.04, 0.0, 0.06)],
				[0.13, Vector3(-0.035, 0.12, 0.02), Vector3(0.36, 0.2, -0.5)],
				[0.25, Vector3(-0.04, 0.112, 0.03), Vector3(0.27, 0.24, -0.44)],
				[0.43, Vector3(-0.04, 0.12, 0.02), Vector3(0.32, 0.22, -0.44)],
				[0.53, Vector3(-0.035, 0.115, 0.02), Vector3(0.3, 0.18, -0.4)],
				[0.65, Vector3(-0.05, 0.085, 0.02), Vector3(0.14, 0.1, -0.34)],
				[0.72, Vector3(-0.05, 0.08, 0.04), Vector3(0.1, 0.16, -0.38)],
				[0.77, Vector3(-0.045, 0.08, 0.01), Vector3(0.1, 0.09, -0.3)],
				[0.91, Vector3(0.0, -0.008, -0.004), Vector3(-0.035, -0.01, 0.04)],
				[0.985, Vector3.ZERO, Vector3.ZERO]],
			knocks = [["eject", Vector3(0, 0.005, 0), Vector3(0.02, 0, 0)],
				["seat", Vector3(0, 0.014, 0), Vector3(0.05, 0, -0.03)],
				["let_go", Vector3(0, 0, -0.014), Vector3(-0.03, 0, 0.02)]]},
	}


## AK-74u: the magazine rocks forward out of the well. The cocking handle is on the
## right, so for that the gun rolls over to the left and the hand goes under it.
static func _ak_plan() -> Dictionary:
	return {
		hold = MagReload.grip(Vector3(0.0, -0.098, -0.034), Vector3(0, 0.95, 0.3), Vector3(-0.7, 0, 0.7)),
		well = Vector3(0, -0.97, -0.24), clear = 0.1, tilt = Vector3(0.4, 0.0, -0.08),
		pocket = MagReload.grip(Vector3(0.0, -0.43, -0.35), Vector3(0.1, 1, 0.1), Vector3(-0.5, 0, 0.85)),
		handle = MagReload.grip(Vector3(0.052, 0.045, 0.004), Vector3(-0.1, 0.1, -1), Vector3(-0.35, -0.95, 0.1)),
		round = [[0.5, MagReload.grip(Vector3(0.03, -0.11, -0.02), Vector3(-0.1, 0.4, -0.9), Vector3(-0.5, -0.85, 0.2))]],
		tac = {
			at = {grab = 0.14, tug = 0.18, pocket = 0.37, back = 0.44, under = 0.59, push = 0.645, seat = 0.7, leave = 0.77, home = 0.94},
			gun = [
				[0.0, Vector3.ZERO, Vector3.ZERO],
				[0.04, Vector3(0.0, -0.008, 0.006), Vector3(-0.03, 0.0, 0.04)],
				[0.16, Vector3(-0.03, 0.07, 0.01), Vector3(0.26, 0.18, -0.36)],
				[0.25, Vector3(-0.025, 0.08, 0.005), Vector3(0.32, 0.18, -0.3)],
				[0.44, Vector3(-0.035, 0.07, 0.02), Vector3(0.24, 0.22, -0.4)],
				[0.64, Vector3(-0.035, 0.075, 0.01), Vector3(0.3, 0.2, -0.38)],
				[0.76, Vector3(-0.025, 0.07, 0.01), Vector3(0.27, 0.16, -0.32)],
				[0.91, Vector3(0.0, -0.009, -0.004), Vector3(-0.035, -0.01, 0.045)],
				[0.985, Vector3.ZERO, Vector3.ZERO]],
			knocks = [["tug", Vector3(0, -0.006, -0.004), Vector3(-0.035, 0, 0.02)],
				["seat", Vector3(0, 0.013, 0.004), Vector3(0.055, 0, -0.03)]]},
		empty = {
			at = {eject = 0.09, pocket = 0.2, back = 0.25, under = 0.39, push = 0.435, seat = 0.48, leave = 0.53,
				reach = 0.65, bolt = 0.665, pulled = 0.73, let_go = 0.755, home = 0.94},
			gun = [
				[0.0, Vector3.ZERO, Vector3.ZERO],
				[0.03, Vector3(0.0, -0.01, 0.006), Vector3(-0.04, 0.0, 0.06)],
				[0.13, Vector3(-0.03, 0.075, 0.01), Vector3(0.34, 0.18, -0.42)],
				[0.25, Vector3(-0.035, 0.07, 0.02), Vector3(0.24, 0.22, -0.4)],
				[0.43, Vector3(-0.035, 0.075, 0.01), Vector3(0.3, 0.2, -0.38)],
				[0.53, Vector3(-0.03, 0.07, 0.01), Vector3(0.27, 0.16, -0.32)],
				[0.65, Vector3(-0.07, 0.05, 0.02), Vector3(0.2, 0.22, 0.42)],
				[0.73, Vector3(-0.07, 0.048, 0.045), Vector3(0.15, 0.27, 0.46)],
				[0.78, Vector3(-0.065, 0.045, 0.01), Vector3(0.14, 0.18, 0.38)],
				[0.92, Vector3(0.0, -0.009, -0.004), Vector3(-0.035, -0.01, -0.03)],
				[0.985, Vector3.ZERO, Vector3.ZERO]],
			knocks = [["eject", Vector3(0, 0.005, 0), Vector3(0.02, 0, 0)],
				["seat", Vector3(0, 0.013, 0.004), Vector3(0.055, 0, -0.03)],
				["let_go", Vector3(0, 0, -0.016), Vector3(-0.03, 0, -0.03)]]},
	}


var _mag: Node3D
var _bolt: Node3D
var _bolt_rest := Vector3.ZERO
var _unit := 0.17
var _kick := 0.0
var _kick_side := 0.0
var _bolt_kick := 0.0
var _flash_t := -1.0
var _flash_light: OmniLight3D
var _flash_mesh: MeshInstance3D
var _idle_t := 0.0
var _reload := MagReload.new()
var _rounds := 1                 ## in the magazine, to know an empty reload


func _ready() -> void:
	var root := find_child(MODEL_ROOT, true, false) as Node3D
	if root != null and root.scale.x > 0.0:
		_unit = root.scale.x
	_mag = find_child("Magazine", true, false) as Node3D
	_bolt = find_child("Bolt", true, false) as Node3D
	if _bolt:
		_bolt_rest = _bolt.position
	_build_flash()
	var hand := ViewHand.new()
	hand.name = "LeftHand"
	hand.visible = false
	add_child(hand)
	if _mag:
		var plan := _ak_plan() if MODEL_ROOT == "AK74u" else _mpl_plan()
		plan.travel = Vector3(0.0, 0.0, BOLT_TRAVEL * _unit)
		_reload.setup_gun(self, _mag, plan)


func _build_flash() -> void:
	var muzzle := get_muzzle()
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = FLASH_COLOR
	_flash_light.light_energy = 3.0
	_flash_light.omni_range = 3.0
	_flash_light.visible = false
	muzzle.add_child(_flash_light)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = FLASH_COLOR
	quad.material = mat
	_flash_mesh = MeshInstance3D.new()
	_flash_mesh.mesh = quad
	_flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash_mesh.visible = false
	muzzle.add_child(_flash_mesh)


func on_holstered() -> void:
	_reload.cancel()   # it goes on being drawn while it dips out of view
	_flash_t = -1.0
	_flash_light.visible = false
	_flash_mesh.visible = false


func on_ammo(in_magazine: int, _magazine_size: int) -> void:
	_rounds = in_magazine


func on_reload_started(duration: float) -> void:
	_reload.start(duration, _rounds == 0)


func on_reload_cancelled() -> void:
	_reload.cancel()


func on_reload_finished() -> void:
	_reload.finish()


func _animate(delta: float) -> void:
	var a := clampf(aim, 0.0, 1.0)
	var kick_scale := lerpf(1.0, AIMED_KICK, a)
	_kick = move_toward(_kick, 0.0, KICK_RECOVER * delta)
	_kick_side = move_toward(_kick_side, 0.0, KICK_RECOVER * 0.5 * delta)
	_bolt_kick = move_toward(_bolt_kick, 0.0, 30.0 * delta)
	_idle_t = fmod(_idle_t + delta / IDLE_PERIOD, 1.0)
	var phase := _idle_t * TAU
	var sway := lerpf(1.0, 0.3, a)

	var pos := Vector3(IDLE_POS.x * sin(phase), IDLE_POS.y * sin(phase * 2.0), 0.0) * sway
	var rot := Vector3.ZERO
	pos.z += KICK_BACK * _kick * kick_scale
	rot.x += KICK_UP * _kick * kick_scale
	rot.y += KICK_SIDE * _kick_side * kick_scale

	_reload.animate(delta)
	if _bolt:
		_bolt.position = _bolt_rest + Vector3(0.0, 0.0, maxf(BOLT_KICK * _bolt_kick, BOLT_TRAVEL * _reload.bolt))
	pose_offset = pos + _reload.pos
	pose_rotation = rot + _reload.rot
	_update_flash(delta)


## Left hand and magazine, on the gun as it's drawn this frame.
func _after_pose(_delta: float) -> void:
	var cam := get_parent() as Node3D
	if cam == null or _reload.gun == null:
		return
	if _reload.fist == null:
		_reload.setup(get_node("LeftHand"), _hand_l)
	_reload.follow(cam.global_transform)


func _update_flash(delta: float) -> void:
	if _flash_t < 0.0:
		return
	_flash_t += delta
	var on := _flash_t < FLASH_TIME
	_flash_light.visible = on
	_flash_mesh.visible = on
	if not on:
		_flash_t = -1.0
