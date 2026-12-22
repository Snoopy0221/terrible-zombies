extends GunView
## Susie viewmodel: a big kick per shot, the energy wave out of the muzzle, the
## coil and vent glow flaring, then the pump racks back and forward. Reloads one
## shell at a time (WeaponDef.reload_per_round): ShellReload (shell_reload.gd).
## Also the SPAS-12's view (MODEL_ROOT, PUMP_TRAVEL set in its scene): a gun with
## no energy wave (wave_range 0) gets a muzzle flash instead.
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

# --- shell reload (shell_reload.gd says what everything here means)
const ShellReload := preload("res://scripts/weapons/shell_reload.gd")
## Where a shell's middle is once it's in (gun space, metres), and the way it goes in.
const SHELL_IN := {"Susie": Vector3(0.0, -0.012, -0.07), "SPAS12": Vector3(0.0, 0.002, -0.05)}
const SHELL_WAY := Vector3(0.0, 0.6, -0.8)
const SHELL_THUMB := Vector3(-0.57, 0.07, -0.82)   ## camera space: the thumb's side of the hand, and
const SHELL_ARM := Vector3(-0.4, -0.7, 0.59)       ## its forearm
const SHELL_COLOR := Color(0.75, 0.08, 0.06)

var _pump: Node3D
var _pump_rest := Vector3.ZERO
var _glow_mat: StandardMaterial3D
var _glow := GLOW_IDLE
var _kick := 0.0
var _rack_t := -1.0
var _idle_t := 0.0
var _reload := ShellReload.new()
var _rounds := 1                 ## in the magazine, to know a reload from empty
var _shell: MeshInstance3D
var _flash_t := -1.0
var _flash_light: OmniLight3D
var _flash_mesh: MeshInstance3D
var _smoke: CPUParticles3D
var _sparks: CPUParticles3D


func _ready() -> void:
	_pump = find_child("Pump", true, false) as Node3D
	if _pump:
		_pump_rest = _pump.position
	var glow := find_child("Glow", true, false) as MeshInstance3D
	if glow != null and glow.mesh != null:
		var src := glow.get_active_material(0)
		if src is StandardMaterial3D:
			_glow_mat = (src as StandardMaterial3D).duplicate()
			_glow_mat.emission_enabled = true
			glow.set_surface_override_material(0, _glow_mat)
	var hand := ViewHand.new()
	hand.name = "LeftHand"
	hand.visible = false
	add_child(hand)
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
	_reload.gun = self
	_reload.shell = _shell
	_reload.plan = _reload_plan()
	_build_flash()


## The gun is held up and rolled away, its underside to you. The hand comes from
## below, palm up, the shell lying on its fingers.
func _reload_plan() -> Dictionary:
	var way := SHELL_WAY.normalized()
	var shell_in: Vector3 = SHELL_IN.get(MODEL_ROOT, SHELL_IN.SPAS12)
	var tilt := Vector3(0.24, 0.16, -0.5)
	var held_up := Basis.from_euler(hip_rotation + tilt)
	var palm := held_up.inverse() * ShellReload.grip(Vector3.ZERO, SHELL_THUMB, SHELL_ARM).basis
	var port := Transform3D(palm, shell_in - way * 0.032 - palm.x * 0.012)
	return {
		port = port,
		in_line = way,
		pocket = ShellReload.grip(Vector3(-0.02, -0.35, -0.33), SHELL_THUMB + Vector3(0.2, 0.2, 0.0), SHELL_ARM),
		shell = port.affine_inverse() * Transform3D(ShellReload.grip(Vector3.ZERO, way, Vector3.BACK).basis, shell_in),
		offset = Vector3(-0.05, 0.085, 0.02), rotation = tilt,
	}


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
	_reload.cancel()   # it goes on being drawn while it dips out of view
	_flash_t = -1.0
	_flash_light.visible = false
	_flash_mesh.visible = false


func on_ammo(in_magazine: int, _magazine_size: int) -> void:
	_rounds = in_magazine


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
	_reload.start(duration, _rounds == 0)


func on_reload_cancelled() -> void:
	_reload.cancel()


func on_reload_finished() -> void:
	_reload.finish()   # the player starts the next shell straight away if there's room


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

	_reload.animate(delta)
	if _reload.racked:   # it had run dry: chamber the first of the new shells
		_rack_t = RACK_DELAY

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

	pose_offset = pos + _reload.pos
	pose_rotation = rot + _reload.rot


## Left hand and shell, on the gun as it's drawn this frame.
func _after_pose(_delta: float) -> void:
	var cam := get_parent() as Node3D
	if cam == null:
		return
	if _reload.fist == null:
		_reload.setup(get_node("LeftHand"), _hand_l)
	_reload.follow(cam.global_transform)
