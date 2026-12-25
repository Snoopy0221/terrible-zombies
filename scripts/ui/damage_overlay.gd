extends CanvasLayer
## Blood on the screen when a zombie hurts the player: it floods in from the
## edges on each hit (more for bigger hits), then fades. At low health a
## faint stain stays at the edges and throbs like a heartbeat.
## Listens to the local player (its `hurt`), so co-op guests see their own hits
## and nobody sees another player's.

## How much of the screen one hit covers, plus extra for its share of max health.
@export var hit_flash := 0.3
@export var hit_flash_per_damage := 1.0
## Seconds the hit flash holds at full before it fades, and how fast it fades (per second).
@export var flash_hold := 0.15
@export var flash_fade := 0.7
## Below this fraction of max health the edges stay stained.
@export var low_health_fraction := 0.5
@export var low_health_intensity := 0.4
@export var heartbeat_bpm := 70.0

@onready var _rect: ColorRect = $Blood
var _material: ShaderMaterial
var _player: Node
var _flash := 0.0
var _hold := 0.0
var _health_frac := 1.0
var _clock := 0.0
var _shown := -1.0         # the intensity the shader has now
var _warm := 3             # frames it's drawn, clear, at the start: the first hit shouldn't wait for its shader


func _ready() -> void:
	_material = _rect.material as ShaderMaterial
	_rect.visible = false
	Events.player_health_changed.connect(_on_player_health_changed)


func _process(delta: float) -> void:
	_hook_player()
	_clock += delta
	if _hold > 0.0:
		_hold -= delta
	else:
		_flash = maxf(_flash - flash_fade * delta, 0.0)

	var low := 0.0
	if _health_frac < low_health_fraction and _health_frac > 0.0:
		var depth := 1.0 - _health_frac / low_health_fraction
		var beat := pow(maxf(sin(_clock * TAU * heartbeat_bpm / 60.0), 0.0), 6.0)
		low = depth * low_health_intensity * (0.8 + 0.2 * beat)

	var intensity := clampf(maxf(_flash, low), 0.0, 1.0)
	_warm = maxi(_warm - 1, 0)
	_rect.visible = intensity > 0.005 or _warm > 0  # skip the full-screen pass when clear
	if intensity != _shown:
		_shown = intensity
		_material.set_shader_parameter("intensity", intensity)


func _hook_player() -> void:
	if is_instance_valid(_player):
		return
	var scene := get_tree().current_scene
	_player = scene.get_node_or_null("Player") if scene else null
	if _player and _player.has_signal("hurt"):
		_player.hurt.connect(_on_hurt)


func _on_hurt(hit: Hit) -> void:
	var max_health := Config.player_max_health
	_flash = clampf(maxf(_flash, hit_flash) + hit_flash_per_damage * hit.damage / max_health, 0.0, 1.0)
	_hold = flash_hold


func _on_player_health_changed(current: float, maximum: float) -> void:
	_health_frac = current / maximum if maximum > 0.0 else 1.0
	if current >= maximum:
		_flash = 0.0  # a restart clears the screen straight away
