extends Node3D
## The map's lighting and finish: sky, sun, global illumination (SDFGI),
## volumetric fog, screen-space AO/indirect light, bloom, AgX tonemapping, a
## few practical lamps, and a full-screen vignette/grain pass.
## Everything lives in this scene (scenes/world_lighting.tscn) and
## resources/environment/world_environment.tres; the map just instances it.
##
## quality: HIGH is everything; LOW drops SDFGI, volumetric fog and SSIL for
## weaker GPUs (also toggled at runtime with the "lighting_low" feature tag or
## by setting this export).

enum Quality { LOW, HIGH }

@export var quality := Quality.HIGH
## Lamps in this group flicker like a failing tube.
const FLICKER_GROUP := "flicker_lamp"

var _flicker := []   # [light, base_energy, seed]
var _time := 0.0


func _ready() -> void:
	if OS.has_feature("lighting_low"):
		quality = Quality.LOW
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	if quality == Quality.LOW:
		env.sdfgi_enabled = false
		env.volumetric_fog_enabled = false
		env.ssil_enabled = false
	# Temporal AA smooths the noise in SDFGI and volumetric fog and the
	# shimmer on thin geometry; FXAA catches the rest.
	var vp := get_viewport()
	vp.use_taa = quality == Quality.HIGH
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	for light in get_tree().get_nodes_in_group(FLICKER_GROUP):
		_flicker.append([light, (light as Light3D).light_energy, randf() * 100.0])


func _process(delta: float) -> void:
	_time += delta
	for f in _flicker:
		var light: Light3D = f[0]
		if not is_instance_valid(light):
			continue
		var t: float = _time + float(f[2])
		# Mostly steady with a faint hum, now and then a quick stutter.
		var hum := 0.94 + 0.06 * sin(t * 47.0)
		var stutter := 1.0
		if fmod(t, 5.3) < 0.35:
			stutter = 0.15 if sin(t * 90.0) > 0.2 else 1.0
		light.light_energy = float(f[1]) * hum * stutter
