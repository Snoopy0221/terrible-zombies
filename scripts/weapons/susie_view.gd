extends GunView
## Susie viewmodel: a big kick per shot, the energy wave out of the muzzle, the
## Also the SPAS-12's view (MODEL_ROOT, PORT, PUMP_TRAVEL set in its scene): a gun with
## no energy wave (wave_range 0) gets a muzzle flash instead.
## coil and vent glow flaring, then the pump racks back and forward. Reloads one
## shell at a time (WeaponDef.reload_per_round): the gun tilts to show its
## underside and the left hand pushes each shell into the loading port.
##
## Model parts (assets/models/weapons/susie.glb, art/weapons/susie_model.py):
## Pump (slides back along +Z to rack), Glow (emissive strips), Muzzle (empty).

@export var MODEL_ROOT := "Susie"

# --- recoil (per shot, decays)
const KICK_BACK := 0.07             ## metres back
const KICK_UP := 0.16               ## radians muzzle climb
const KICK_RECOVER := 4.5           ## per second
const AIMED_KICK := 0.6

# --- pump rack after each shot, seconds after the shot
const RACK_DELAY := 0.14
const RACK_BACK := 0.13             ## pump fully back
const RACK_FORWARD := 0.13          ## and forward again
@export var PUMP_TRAVEL := 0.3       ## model units
const RACK_TILT := Vector3(0.0, 0.0, 0.1)   ## the gun rolls a little as it's racked

# --- muzzle flash (guns without the wave)
const FLASH_TIME := 0.05
const FLASH_COLOR := Color(1.0, 0.72, 0.32)

# --- glow
const GLOW_IDLE := 1.0
const GLOW_FLASH := 6.0
const GLOW_FADE := 5.0              ## per second

# --- idle sway
const IDLE_PERIOD := 2.8
const IDLE_POS := Vector3(0.004, 0.006, 0.0)

# --- shell reload, as fractions of one shell's load time
const RELOAD_TILT_POS := Vector3(-0.08, 0.09, 0.02)
const RELOAD_TILT_ROT := Vector3(0.25, 0.15, 0.35)   ## raised and rolled to show the loading port
const TILT_SPEED := 5.0
const S_REACH := 0.45               ## hand under the port
const S_PUSH := 0.7                 ## shell pushed in
## Loading port, in the model root's space (model units): under the receiver,
## just behind the magazine tube.
@export var PORT := Vector3(0.0, -0.06, -0.32)
const HAND_ELBOW := Vector3(-0.3, -0.45, -0.12)   ## camera space
const HAND_FROM := Vector3(-0.1, -0.26, -0.33)   ## camera space: where the hand picks up a shell
const SHELL_COLOR := Color(0.75, 0.08, 0.06)

var _root: Node3D
var _pump: Node3D
var _pump_rest := Vector3.ZERO
var _glow_mat: StandardMaterial3D
var _glow := GLOW_IDLE
var _kick := 0.0
var _rack_t := -1.0
var _idle_t := 0.0
var _tilt := 0.0
var _reloading := false
var _shell_t := 0.0
var _shell_len := 0.47
var _hand: ViewHand
var _shell: MeshInstance3D
var _flash_t := -1.0
var _flash_light: OmniLight3D
var _flash_mesh: MeshInstance3D
var _smoke: CPUParticles3D
var _sparks: CPUParticles3D
var _hand_on_pump: Node3D   ## the model's own left hand (HandL), hidden while the reload hand loads shells


func _ready() -> void:
	_root = find_child(MODEL_ROOT, true, false) as Node3D
	_pump = find_child("Pump", true, false) as Node3D
	_hand_on_pump = find_child("HandL", true, false) as Node3D
	if _pump:
		_pump_rest = _pump.position
	var glow := find_child("Glow", true, false) as MeshInstance3D
	if glow != null and glow.mesh != null:
		var src := glow.get_active_material(0)
		if src is StandardMaterial3D:
			_glow_mat = (src as StandardMaterial3D).duplicate()
			_glow_mat.emission_enabled = true
			glow.set_surface_override_material(0, _glow_mat)
	_hand = ViewHand.new()
	_hand.name = "LeftHand"
	_hand.visible = false
	add_child(_hand)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.011
	cyl.bottom_radius = 0.011
	cyl.height = 0.045
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SHELL_COLOR
	mat.roughness = 0.5
	cyl.material = mat
	_shell = MeshInstance3D.new()
	_shell.mesh = cyl
	_shell.top_level = true
	_shell.visible = false
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shell)
	_build_flash()


func _build_flash() -> void:
	var muzzle := get_muzzle()
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = FLASH_COLOR
	_flash_light.light_energy = 4.0
	_flash_light.omni_range = 4.0
	_flash_light.visible = false
	muzzle.add_child(_flash_light)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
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
	_smoke = _burst(muzzle, 12, 1.2, Color(0.75, 0.75, 0.78, 0.22), 0.1, 0.5, 0.3, 1.5, false)
	_sparks = _burst(muzzle, 14, 0.18, Color(1.0, 0.62, 0.22), 0.006, 0.01, 4.0, 9.0, true)


## A one-shot puff of particles out of the muzzle (smoke: soft grey, slow, growing; sparks: hot, fast).
func _burst(muzzle: Node3D, amount: int, life: float, color: Color, size_from: float, size_to: float,
		speed_min: float, speed_max: float, hot: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.95
	p.local_coords = false
	p.direction = Vector3(0, 0, -1)
	p.spread = 10.0 if not hot else 25.0
	if not hot:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.03
		p.angle_max = 180.0
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.gravity = Vector3(0, 0.25, 0) if not hot else Vector3(0, -4.0, 0)
	p.damping_min = 1.5 if not hot else 0.0
	p.damping_max = 2.5 if not hot else 0.0
	var quad := QuadMesh.new()
	quad.size = Vector2(size_from, size_from) if not hot else Vector2(size_from, size_from * 4.0)
	var mat := StandardMaterial3D.new()
	if hot:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # sparks glow; smoke is lit by the scene
	else:
		mat.roughness = 1.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if not hot else BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.vertex_color_use_as_albedo = true
	if hot:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		var tex := GradientTexture2D.new()
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.45))
		tex.gradient = g
		mat.albedo_texture = tex
	quad.material = mat
	p.mesh = quad
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color, 0.0))
	p.color_ramp = fade
	if not hot:
		var grow := Curve.new()
		grow.add_point(Vector2(0, 1.0))
		grow.add_point(Vector2(1, size_to / size_from))
		p.scale_amount_curve = grow
		p.scale_amount_max = 1.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle.add_child(p)
	return p


func on_holstered() -> void:
	_reloading = false
	_rack_t = -1.0
	_flash_t = -1.0
	_flash_light.visible = false
	_flash_mesh.visible = false
	_hand.visible = false
	_shell.visible = false


func on_fire(_target_point: Vector3) -> void:
	_kick = 1.0
	_rack_t = 0.0
	_glow = GLOW_FLASH
	var cam := get_parent() as Node3D
	var parent: Node = get_tree().current_scene
	if cam == null or parent == null or weapon == null:
		return
	if weapon.wave_range <= 0.0:
		_flash_t = 0.0
		_flash_mesh.rotation.z = randf() * TAU
		_smoke.restart()
		_sparks.restart()
		return
	# The wave leaves the barrel and runs to where the crosshair points at the
	# end of its range, so on screen it comes out of the gun, not the camera.
	var muzzle := get_muzzle().global_position
	var aim_end := cam.global_position - cam.global_basis.z * weapon.wave_range
	var forward := (aim_end - muzzle).normalized()
	EnergyWave.spawn(parent, muzzle, forward, muzzle.distance_to(aim_end), weapon.wave_radius)


func on_reload_started(duration: float) -> void:
	_reloading = true
	_shell_t = 0.0
	_shell_len = maxf(duration, 0.1)


func on_reload_cancelled() -> void:
	_reloading = false


func on_reload_finished() -> void:
	_reloading = false   # the player starts the next shell straight away if there's room


func _animate(delta: float) -> void:
	var a := clampf(aim, 0.0, 1.0)
	_kick = move_toward(_kick, 0.0, KICK_RECOVER * delta)
	_idle_t = fmod(_idle_t + delta / IDLE_PERIOD, 1.0)
	var phase := _idle_t * TAU
	var pos := Vector3(IDLE_POS.x * sin(phase), IDLE_POS.y * sin(phase * 2.0), 0.0) * lerpf(1.0, 0.3, a)
	var rot := Vector3.ZERO
	var k := _kick * _kick * lerpf(1.0, AIMED_KICK, a)
	pos.z += KICK_BACK * k
	rot.x += KICK_UP * k

	# pump rack
	var pump_back := 0.0
	if _rack_t >= 0.0:
		_rack_t += delta
		var t := _rack_t - RACK_DELAY
		if t >= 0.0:
			if t < RACK_BACK:
				pump_back = smoothstep(0.0, RACK_BACK, t)
			else:
				pump_back = 1.0 - smoothstep(RACK_BACK, RACK_BACK + RACK_FORWARD, t)
			rot += RACK_TILT * pump_back
			if t > RACK_BACK + RACK_FORWARD:
				_rack_t = -1.0
	if _pump:
		_pump.position = _pump_rest + Vector3(0.0, 0.0, PUMP_TRAVEL * pump_back)

	# reload tilt holds through shell after shell
	_tilt = move_toward(_tilt, 1.0 if _reloading else 0.0, TILT_SPEED * delta)
	var tilt := smoothstep(0.0, 1.0, _tilt)
	pos += RELOAD_TILT_POS * tilt
	rot += RELOAD_TILT_ROT * tilt
	if _reloading:
		_shell_t += delta

	_glow = move_toward(_glow, GLOW_IDLE, GLOW_FADE * delta)
	if _glow_mat:
		_glow_mat.emission_energy_multiplier = _glow

	if _flash_t >= 0.0:
		_flash_t += delta
		var on := _flash_t < FLASH_TIME
		_flash_light.visible = on
		_flash_mesh.visible = on
		if not on:
			_flash_t = -1.0

	pose_offset = pos
	pose_rotation = rot
	_update_hand()


## Left hand: brings a shell up under the loading port and pushes it in.
func _update_hand() -> void:
	var cam := get_parent() as Node3D
	if _hand_on_pump:   # one left hand at a time: it lets go of the pump to load shells
		_hand_on_pump.visible = not _reloading
	if not _reloading or cam == null or _root == null or _tilt < 0.6:
		_hand.visible = false
		_shell.visible = false
		return
	var u := clampf(_shell_t / _shell_len, 0.0, 1.0)
	var cam_t := cam.global_transform
	# The fist comes in from the left, just beside the port, so the gun body
	# doesn't hide it.
	var port := _root.to_global(PORT) - cam_t.basis.x * 0.045
	var below := port - cam_t.basis.y * 0.05
	var from := cam_t * HAND_FROM
	var hand: Vector3
	if u < S_REACH:
		hand = from.lerp(below, smoothstep(0.0, S_REACH, u))
	elif u < S_PUSH:
		hand = below.lerp(port - cam_t.basis.y * 0.015, smoothstep(S_REACH, S_PUSH, u))
	else:
		hand = (port - cam_t.basis.y * 0.015).lerp(from, smoothstep(S_PUSH, 1.0, u))
	_hand.visible = true
	_hand.place(hand, hand + cam_t.basis.y * 0.1, cam_t * HAND_ELBOW)
	# the shell rides on top of the fist until it's pushed in
	_shell.visible = u < S_PUSH
	_shell.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, cam_t.basis.z.lerp(cam_t.basis.y, 0.3).normalized())),
			hand + cam_t.basis.y * 0.05)
