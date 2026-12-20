extends Node3D
## The map's lighting and finish: a foggy night. A cold moon, global
## illumination (SDFGI), screen-space AO, indirect light and reflections,
## volumetric fog with drifting ground mist, dust in the air, sodium and tube
## lamps that sputter, a red alarm light, the player's flashlight, a teal
## night grade and a film pass (vignette, grain, aberration).
## Everything lives in this scene (scenes/world_lighting.tscn) and
## resources/environment/; the map just instances it.
##
## quality: HIGH is everything; LOW drops SDFGI, volumetric fog, mist, dust,
## SSIL and reflections for weaker GPUs (also set by the "lighting_low"
## feature tag).

enum Quality { LOW, HIGH }

@export var quality := Quality.HIGH
@export var flashlight_enabled := true

## Lamps in these groups: a faint hum with the odd stutter; a failing lamp that
## keeps cutting out; an alarm that pulses.
const FLICKER_GROUP := "flicker_lamp"
const DYING_GROUP := "dying_lamp"
const ALARM_GROUP := "alarm_lamp"
## Flashlight: a warm spot on the player's camera that trails the view a touch.
const FLASHLIGHT_ENERGY := 3.2
const FLASHLIGHT_RANGE := 24.0
const FLASHLIGHT_ANGLE := 26.0
const FLASHLIGHT_LAG := 14.0   ## how quickly it catches up with the view, 1/s
## The mist drifts this far back and forth, slowly.
const MIST_DRIFT := 3.0

var _lamps := []   # [light, base_energy, kind, seed]
var _time := 0.0
var _flashlight: SpotLight3D
var _camera: Camera3D
var _mist_home := Vector3.ZERO

@onready var _mist: FogVolume = $GroundMist
@onready var _dust: GPUParticles3D = $Dust


func _ready() -> void:
	if OS.has_feature("lighting_low"):
		quality = Quality.LOW
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	if quality == Quality.LOW:
		env.sdfgi_enabled = false
		env.volumetric_fog_enabled = false
		env.ssil_enabled = false
		env.ssr_enabled = false
		_mist.visible = false
		_dust.emitting = false
		_dust.visible = false
	# Temporal AA smooths the noise in SDFGI, fog and reflections and the
	# shimmer on thin geometry; FXAA catches the rest.
	var vp := get_viewport()
	vp.use_taa = quality == Quality.HIGH
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_mist_home = _mist.position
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
			# Out more than it's on: bursts of stutter, then dark for a while.
			var cycle := fmod(t, 7.0)
			if cycle < 2.2:
				return 1.0 if sin(t * 61.0) + sin(t * 23.0) > 0.3 else 0.05
			if cycle < 4.0:
				return 0.9 + 0.1 * sin(t * 50.0)
			return 0.03
		ALARM_GROUP:
			var p := 0.5 + 0.5 * sin(t * TAU * 0.6)
			return 0.1 + 0.9 * p * p
	# Mostly steady with a faint hum, now and then a quick stutter.
	var hum := 0.94 + 0.06 * sin(t * 47.0)
	if fmod(t, 5.3) < 0.35:
		return hum * (0.15 if sin(t * 90.0) > 0.2 else 1.0)
	return hum


func _update_flashlight(delta: float) -> void:
	if not flashlight_enabled:
		return
	var cam := get_viewport().get_camera_3d()   # follows camera switches (death cam, spectating)
	if cam == null:
		return
	if cam != _camera:
		_camera = cam
		if _flashlight == null:
			_flashlight = SpotLight3D.new()
			_flashlight.name = "Flashlight"
			_flashlight.top_level = true
			_flashlight.light_color = Color(1.0, 0.93, 0.82)
			_flashlight.light_energy = FLASHLIGHT_ENERGY
			_flashlight.spot_range = FLASHLIGHT_RANGE
			_flashlight.spot_angle = FLASHLIGHT_ANGLE
			_flashlight.spot_angle_attenuation = 1.4
			_flashlight.spot_attenuation = 1.2
			_flashlight.light_volumetric_fog_energy = 0.7
			_flashlight.shadow_enabled = true
			_flashlight.shadow_bias = 0.05
			add_child(_flashlight)
		_flashlight.global_transform = _camera.global_transform
	# Held a little low and to the right, and it lags the view slightly.
	var want := _camera.global_transform.translated_local(Vector3(0.18, -0.15, -0.35))
	var w := clampf(delta * FLASHLIGHT_LAG, 0.0, 1.0)
	_flashlight.global_transform = Transform3D(
			_flashlight.global_basis.orthonormalized().slerp(want.basis.orthonormalized(), w),
			want.origin)
	_dust.global_position = _camera.global_position
