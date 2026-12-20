extends GunView
## SMG / carbine viewmodel (MPL, AK-74u): per-shot recoil, bolt kick and muzzle flash;
## reload = mag drops out, the left hand brings a fresh one up into the grip,
## then pulls the cocking handle back.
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

# --- reload, as fractions of the reload time
const R_TILT_IN := 0.12
const R_MAG_OUT_END := 0.32        ## old mag has dropped out of sight
const R_HAND_IN_START := 0.24      ## left hand comes up with the new mag
const R_MAG_SEAT := 0.6            ## new mag clicks home
const R_HAND_TO_BOLT := 0.68       ## hand moves to the cocking handle
const R_BOLT_PULL := 0.76
const R_BOLT_RELEASE := 0.82
const R_HAND_OUT := 0.9
const R_TILT_OUT := 1.0
const RELOAD_TILT_POS := Vector3(-0.05, -0.02, 0.03)
const RELOAD_TILT_ROT := Vector3(0.18, 0.25, 0.42)   ## turned to show the mag well
@export var MAG_DROP := 3.5               ## model units the old mag falls
@export var MAG_FROM := Vector3(0.0, -2.6, 0.4)   ## where the new mag starts (model units, below the grip)
@export var MAG_UNDER := Vector3(0.0, -0.45, 0.0) ## lined up just under the grip before pushing in
@export var BOLT_TRAVEL := 0.35
## Camera-space (metres): the left arm's elbow, below and left of the view.
const HAND_ELBOW := Vector3(-0.3, -0.45, -0.12)
const HAND_GRIP_OFFSET := Vector3(0.0, -0.05, 0.0)   ## fist under the mag base
@export var HAND_BOLT_OFFSET := Vector3(-0.04, 0.0, 0.0)   ## fist beside the cocking handle
## Bottom of the magazine in its own space (model units), where the hand holds it.
@export var MAG_BASE := Vector3(0.0, -0.65, 0.0)

var _mag: Node3D
var _bolt: Node3D
var _mag_rest := Vector3.ZERO
var _bolt_rest := Vector3.ZERO
var _unit := 0.17
var _kick := 0.0
var _kick_side := 0.0
var _bolt_kick := 0.0
var _flash_t := -1.0
var _flash_light: OmniLight3D
var _flash_mesh: MeshInstance3D
var _idle_t := 0.0
var _reloading := false
var _reload_t := 0.0
var _reload_len := 2.25
var _hand: ViewHand


func _ready() -> void:
	var root := find_child(MODEL_ROOT, true, false) as Node3D
	if root != null and root.scale.x > 0.0:
		_unit = root.scale.x
	_mag = find_child("Magazine", true, false) as Node3D
	_bolt = find_child("Bolt", true, false) as Node3D
	if _mag:
		_mag_rest = _mag.position
	if _bolt:
		_bolt_rest = _bolt.position
	_build_flash()
	_hand = ViewHand.new()
	_hand.name = "LeftHand"
	_hand.visible = false
	add_child(_hand)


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
	_reloading = false
	_hand.visible = false
	_flash_t = -1.0
	_flash_light.visible = false
	_flash_mesh.visible = false


func on_fire(_target_point: Vector3) -> void:
	_kick = minf(_kick + 1.0, KICK_MAX)
	_kick_side = clampf(_kick_side + randf_range(-1.0, 1.0), -1.5, 1.5)
	_bolt_kick = 1.0
	_flash_t = 0.0
	_flash_mesh.rotation.z = randf() * TAU


func on_reload_started(duration: float) -> void:
	_reloading = true
	_reload_t = 0.0
	_reload_len = maxf(duration, 0.1)


func on_reload_cancelled() -> void:
	_reloading = false


func on_reload_finished() -> void:
	_reloading = false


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

	var bolt_back := BOLT_KICK * _bolt_kick
	var mag_offset := Vector3.ZERO
	var mag_visible := true
	if _reloading:
		_reload_t += delta
		var u := _reload_t / _reload_len
		var tilt := smoothstep(0.0, R_TILT_IN, u) * (1.0 - smoothstep(R_HAND_OUT, R_TILT_OUT, u))
		pos += RELOAD_TILT_POS * tilt
		rot += RELOAD_TILT_ROT * tilt
		if u < R_HAND_IN_START:
			# old mag slides out and falls
			var k := smoothstep(R_TILT_IN * 0.6, R_MAG_OUT_END, u)
			mag_offset = Vector3(0.0, -MAG_DROP * k * k, 0.0)
			mag_visible = k < 0.98
		elif u < R_MAG_SEAT:
			# new mag comes up from below, lines up under the grip, pushes in
			var k := smoothstep(R_HAND_IN_START, R_MAG_SEAT - 0.1, u)
			mag_offset = MAG_FROM.lerp(MAG_UNDER, k)
			if u > R_MAG_SEAT - 0.1:
				mag_offset = MAG_UNDER.lerp(Vector3.ZERO, smoothstep(R_MAG_SEAT - 0.1, R_MAG_SEAT, u))
		# bolt pull
		var pull := smoothstep(R_HAND_TO_BOLT, R_BOLT_PULL, u) * (1.0 - smoothstep(R_BOLT_PULL, R_BOLT_RELEASE, u))
		bolt_back = maxf(bolt_back, BOLT_TRAVEL * pull)
	if _mag:
		_mag.position = _mag_rest + mag_offset
		_mag.visible = mag_visible
	if _bolt:
		_bolt.position = _bolt_rest + Vector3(0.0, 0.0, bolt_back)

	pose_offset = pos
	pose_rotation = rot
	_update_flash(delta)
	_update_hand()


func _update_flash(delta: float) -> void:
	if _flash_t < 0.0:
		return
	_flash_t += delta
	var on := _flash_t < FLASH_TIME
	_flash_light.visible = on
	_flash_mesh.visible = on
	if not on:
		_flash_t = -1.0


## Left hand: carries the new magazine up into the grip, then pulls the bolt.
func _update_hand() -> void:
	var cam := get_parent() as Node3D
	if not _reloading or cam == null or _mag == null:
		_hand.visible = false
		return
	var u := _reload_t / _reload_len
	if u < R_HAND_IN_START or u > R_HAND_OUT:
		_hand.visible = false
		return
	var cam_t := cam.global_transform
	var up := cam_t.basis.y
	var grip: Vector3
	var hand: Vector3
	if u < R_HAND_TO_BOLT:
		# holding the mag from underneath
		var base := _mag.to_global(MAG_BASE)
		grip = _mag.global_position
		hand = base + up * HAND_GRIP_OFFSET.y
	else:
		var at_bolt := _bolt.global_position if _bolt else _mag.global_position
		var from := _mag.to_global(MAG_BASE)
		var k := smoothstep(R_HAND_TO_BOLT - 0.04, R_BOLT_PULL - 0.03, u)
		grip = at_bolt
		hand = from.lerp(at_bolt + cam_t.basis.x * HAND_BOLT_OFFSET.x, k)
		if u > R_BOLT_RELEASE:
			var out := cam_t * HAND_ELBOW.lerp(Vector3(-0.2, -0.2, -0.35), 0.5)
			hand = hand.lerp(out, smoothstep(R_BOLT_RELEASE, R_HAND_OUT, u))
	_hand.visible = true
	_hand.place(hand, grip, cam_t * HAND_ELBOW)
