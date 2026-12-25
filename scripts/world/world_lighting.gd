extends Node3D
## The map's lighting and finish: a foggy night. A cold moon, global
## illumination (SDFGI), screen-space AO, indirect light and reflections,
## volumetric fog with drifting ground mist, dust in the air, sodium and tube
## lamps that sputter, a red alarm light, the player's flashlight, a teal
## night grade and a film pass (vignette, grain, aberration).
## Everything lives in this scene (scenes/world_lighting.tscn) and
## resources/environment/; the map just instances it.
##
## quality, from the main menu's settings: HIGH is everything. MEDIUM keeps the
## bounced light and the fog but drops SSIL and reflections, with coarser fog and
## a slightly smaller picture, sharpened back up. LOW also drops SDFGI, volumetric
## fog, mist and dust, for weaker GPUs (also set by the "lighting_low" feature tag).

enum Quality { LOW, MEDIUM, HIGH }

var quality := Quality.HIGH
## The flashlight's state; F (the "flashlight" input action) toggles it.
@export var flashlight_enabled := true

## Lamps in these groups: a faint hum with the odd stutter; a failing lamp that
## keeps cutting out; an alarm that pulses.
const FLICKER_GROUP := "flicker_lamp"
const DYING_GROUP := "dying_lamp"
const ALARM_GROUP := "alarm_lamp"
## Flashlight: a warm spot on the player's camera that trails the view a touch.
const DYING_CYCLE := 11.0     ## s between a dying lamp's sputters (each lamp starts at its own point)
const DYING_SPUTTER := 0.9    ## s it sputters
const FLICKER_EVERY := 9.0    ## s between a flickering lamp's stutters
const FLICKER_FOR := 0.3      ## s a stutter lasts
const FLASHLIGHT_ENERGY := 8.5
const FLASHLIGHT_GLINT := 0.35     ## how much of it shines back off what is polished: at 1 a white disc
const FLASHLIGHT_RANGE := 24.0
const FLASHLIGHT_ANGLE := 34.0
const SPILL := Vector2(0.10, 0.42)   ## its strength with the flashlight off and on
const SPILL_AT := Vector3(-0.35, 0.25, 0.1)   ## in the camera's space
const FLASHLIGHT_LAG := 14.0   ## how quickly it catches up with the view, 1/s
const FLASHLIGHT_AHEAD := 0.06   ## m past the muzzle, so the gun doesn't shade the beam
## The mist drifts this far back and forth, slowly.
const MIST_DRIFT := 3.0
## Volumetric fog cells across the screen and in depth (Godot's default is 64).
const FOG_GRID := 96
const FOG_GRID_MEDIUM := 64
## How much of the screen's height and width the 3D picture is drawn at, by quality.
const PICTURE_SCALE: Array[float] = [0.75, 0.85, 1.0]
## Input action for the flashlight, added on F unless project.godot has it.
const FLASHLIGHT_ACTION := "flashlight"
const FLASHLIGHT_KEY := KEY_F
## m the cameras see (Godot's default is 4000). The renderer sorts lamps into 32 steps of this
## distance: with shorter steps, walls aren't lit pixel by pixel by lamps far behind them.
const VIEW_FAR := 200.0
## Switching on, it stutters for this long before it holds steady.
const FLASHLIGHT_WARMUP := 0.18

var _lamps := []   # [light, base_energy, kind, seed]
var _time := 0.0
var _flashlight: SpotLight3D
var _spill: OmniLight3D      ## what the beam and the room throw back on the gun and hands
var _camera: Camera3D
var _mist_home := Vector3.ZERO
var _flash_level := 1.0   ## 0 off .. 1 on, eased
var _flash_warmup := 0.0

@onready var _mist: FogVolume = $GroundMist
@onready var _dust: GPUParticles3D = $Dust


func _ready() -> void:
	process_priority = 100   # after the player has placed its camera this frame, so the flashlight is on it
	quality = GameSettings.quality as Quality
	if OS.has_feature("lighting_low"):
		quality = Quality.LOW
	var we := $WorldEnvironment as WorldEnvironment
	var env := we.environment.duplicate() as Environment   # a copy: the next map may be played at another quality
	we.environment = env
	if quality != Quality.HIGH:
		env.ssil_enabled = false
		env.ssr_enabled = false
	if quality == Quality.LOW:
		env.sdfgi_enabled = false
		env.volumetric_fog_enabled = false
		_mist.visible = false
		_dust.emitting = false
		_dust.visible = false
	# Temporal AA smooths the noise in SDFGI, fog and reflections and the
	# shimmer on thin geometry; FXAA catches the rest.
	var vp := get_viewport()
	vp.use_taa = quality != Quality.LOW
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if quality == Quality.HIGH else Viewport.SCALING_3D_MODE_FSR
	vp.scaling_3d_scale = PICTURE_SCALE[quality]
	_mist_home = _mist.position
	if quality != Quality.LOW:
		# Finer fog cells, blurred together: smooth fog instead of a blotchy grid.
		var grid := FOG_GRID if quality == Quality.HIGH else FOG_GRID_MEDIUM
		RenderingServer.environment_set_volumetric_fog_volume_size(grid, grid)
		RenderingServer.environment_set_volumetric_fog_filter_active(true)
		# Bounced light worked out at half the size and fitted back to the edges: soft as it
		# is, it looks the same and costs about half a millisecond less.
		RenderingServer.gi_set_use_half_resolution(true)
	_register_flashlight_action()
	_flash_level = 1.0 if flashlight_enabled else 0.0
	for kind in [FLICKER_GROUP, DYING_GROUP, ALARM_GROUP]:
		for light in get_tree().get_nodes_in_group(kind):
			_lamps.append([light, (light as Light3D).light_energy, kind, randf() * 100.0])


func _process(delta: float) -> void:
	_time += delta
	for l in _lamps:
		var light: Light3D = l[0]
		if not is_instance_valid(light):
			continue
		light.light_energy = float(l[1]) * _lamp_level(l[2], _time + float(l[3]))
		var fixture := light.get_node_or_null("Fixture") as GeometryInstance3D
		if fixture:
			fixture.transparency = 1.0 - clampf(light.light_energy / float(l[1]), 0.0, 1.0) * 0.9
	_mist.position = _mist_home + Vector3(sin(_time * 0.031), 0.0, cos(_time * 0.023)) * MIST_DRIFT
	_update_flashlight(delta)


func _lamp_level(kind: String, t: float) -> float:
	match kind:
		DYING_GROUP:
			# Mostly a weak, buzzing glow; now and then it sputters a moment and
			# drops low for a while. Never a hard strobe: each blink is eased over a
			# few frames, so it reads the same at any frame rate.
			var cycle := fmod(t, DYING_CYCLE)
			if cycle < DYING_SPUTTER:
				return lerpf(0.2, 1.0, _blink(t * 9.0))
			if cycle < DYING_CYCLE * 0.62:
				return 0.85 + 0.08 * sin(t * 31.0)
			return 0.22 + 0.05 * sin(t * 7.0)
		ALARM_GROUP:
			var p := 0.5 + 0.5 * sin(t * TAU * 0.6)
			return 0.1 + 0.9 * p * p
	# Mostly steady with a faint hum, now and then a short, soft stutter.
	var hum := 0.95 + 0.04 * sin(t * 37.0)
	if fmod(t, FLICKER_EVERY) < FLICKER_FOR:
		return hum * lerpf(0.45, 1.0, _blink(t * 11.0))
	return hum


## 0..1, a blinking that's eased (no single-frame jumps) and uneven.
func _blink(x: float) -> float:
	return smoothstep(-0.4, 0.4, sin(x) + 0.6 * sin(x * 2.3 + 1.1))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(FLASHLIGHT_ACTION) and not event.is_echo():
		set_flashlight(not flashlight_enabled)
		get_viewport().set_input_as_handled()


## Turns the flashlight on or off (also what F does).
func set_flashlight(on: bool) -> void:
	if on and not flashlight_enabled:
		_flash_warmup = FLASHLIGHT_WARMUP
	flashlight_enabled = on


func _register_flashlight_action() -> void:
	if InputMap.has_action(FLASHLIGHT_ACTION):
		return
	InputMap.add_action(FLASHLIGHT_ACTION)
	var key := InputEventKey.new()
	key.physical_keycode = FLASHLIGHT_KEY
	InputMap.action_add_event(FLASHLIGHT_ACTION, key)


func _update_flashlight(delta: float) -> void:
	# Snaps off; comes on with a short stutter, like a cheap torch.
	_flash_warmup = maxf(0.0, _flash_warmup - delta)
	_flash_level = 1.0 if flashlight_enabled else 0.0
	if _flash_warmup > 0.0:
		_flash_level = 0.25 if fmod(_flash_warmup, 0.06) < 0.03 else 0.9
	if _flashlight:
		_flashlight.visible = _flash_level > 0.0
		_flashlight.light_energy = FLASHLIGHT_ENERGY * _flash_level
	var cam := get_viewport().get_camera_3d()   # follows camera switches (death cam, spectating)
	if cam == null:
		return
	if cam != _camera:
		_camera = cam
		_camera.far = minf(_camera.far, VIEW_FAR)
		if _flashlight == null:
			_flashlight = SpotLight3D.new()
			_flashlight.name = "Flashlight"
			_flashlight.top_level = true
			_flashlight.light_color = Color(1.0, 0.93, 0.82)
			_flashlight.light_energy = FLASHLIGHT_ENERGY
			_flashlight.spot_range = FLASHLIGHT_RANGE
			_flashlight.spot_angle = FLASHLIGHT_ANGLE
			_flashlight.spot_angle_attenuation = 0.6   # the beam texture shapes it
			_flashlight.spot_attenuation = 0.6
			_flashlight.light_specular = FLASHLIGHT_GLINT
			_flashlight.light_volumetric_fog_energy = 0.7
			_flashlight.light_projector = _beam()
			_flashlight.light_size = 0.02
			_flashlight.shadow_enabled = true
			_flashlight.shadow_bias = 0.05
			add_child(_flashlight)
			_spill = OmniLight3D.new()
			_spill.name = "Spill"
			_spill.top_level = true
			_spill.light_color = Color(1.0, 0.94, 0.86)
			_spill.light_specular = 0.0   # a glint this near is a white disc
			_spill.omni_range = 1.6
			_spill.light_volumetric_fog_energy = 0.0
			_spill.light_bake_mode = Light3D.BAKE_DISABLED
			add_child(_spill)
		_flashlight.global_transform = _camera.global_transform
	# Mounted at the end of the gun's barrel (just past the muzzle, so the gun
	# itself never shades the beam), pointing where the view looks and lagging
	# it slightly. Without a gun in hand: held low and to the right.
	var want := _camera.global_transform.translated_local(Vector3(0.18, -0.15, -0.35))
	var muzzle := _gun_muzzle()
	if muzzle:
		want.origin = muzzle.global_position - _camera.global_basis.z * FLASHLIGHT_AHEAD
	var w := clampf(delta * FLASHLIGHT_LAG, 0.0, 1.0)
	_flashlight.global_transform = Transform3D(
			_flashlight.global_basis.orthonormalized().slerp(want.basis.orthonormalized(), w),
			want.origin)
	_spill.global_position = _camera.global_transform * SPILL_AT
	_spill.light_energy = lerpf(SPILL.x, SPILL.y, _flash_level)
	_dust.global_position = _camera.global_position


## The beam: a bright middle, a wide dimmer spill round it and the faint rings a
## torch's reflector makes.
func _beam() -> Texture2D:
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	ramp.offsets = PackedFloat32Array([0.0, 0.16, 0.3, 0.42, 0.5, 0.58, 0.86, 1.0])
	var levels := [1.0, 0.94, 0.55, 0.27, 0.24, 0.17, 0.09, 0.0]
	ramp.colors = PackedColorArray(levels.map(func(v: float) -> Color: return Color(v, v * lerpf(0.93, 1.0, v), v * lerpf(0.84, 1.0, v))))
	var t := GradientTexture2D.new()
	t.gradient = ramp
	t.width = 256
	t.height = 256
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


## The muzzle of the gun the camera's player is holding, or null.
func _gun_muzzle() -> Node3D:
	var player := _camera.get_parent()
	while player and not player.has_method("current_view"):
		player = player.get_parent()
	if player == null:
		return null
	var view: Node3D = player.current_view()
	if view == null:   # the pistol: it has no GunView
		var pistol := _camera.get_node_or_null("Pistol") as Node3D
		return pistol.get_node_or_null("MuzzleFlash") as Node3D if pistol and pistol.visible else null
	if not view.is_visible_in_tree():
		return null
	var m: Node3D = view.get_muzzle()
	return m if m != view else null
