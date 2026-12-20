extends CanvasLayer
## Round HUD: the round number big in the bottom-left corner, zombies left
## under it, and a banner in the middle when a round starts or ends.
## Reads RoundManager each frame; banners come from Events.

const BANNER_TIME := 3.0
const ROUND_COLOR := Color(0.75, 0.1, 0.08)

var _round_label: Label
var _info_label: Label
var _banner: Label
var _banner_time := 0.0
var _banner_text := ""


func _ready() -> void:
	_round_label = _make_label(64, ROUND_COLOR)
	_round_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_round_label.offset_left = 24.0
	_round_label.offset_top = -120.0
	_round_label.offset_bottom = -44.0
	_round_label.grow_vertical = Control.GROW_DIRECTION_BEGIN

	_info_label = _make_label(16, Color(0.9, 0.9, 0.9))
	_info_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_info_label.offset_left = 28.0
	_info_label.offset_top = -44.0
	_info_label.offset_bottom = -16.0

	_banner = _make_label(40, Color(0.95, 0.9, 0.85))
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 120.0
	_banner.offset_left = -400.0
	_banner.offset_right = 400.0
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.modulate.a = 0.0

	# Game version, top-right, so bug reports say which build they came from.
	var version := _make_label(12, Color(1, 1, 1, 0.5))
	version.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	version.offset_left = -200.0
	version.offset_right = -10.0
	version.offset_top = 6.0
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.text = "v%s" % ProjectSettings.get_setting("application/config/version", "0.0.0")

	Events.round_started.connect(_on_round_started)
	Events.round_ended.connect(_on_round_ended)


func _make_label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", maxi(size / 8, 4))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _process(delta: float) -> void:
	var rm := RoundManager
	_round_label.text = str(rm.round_number) if rm.round_number > 0 else ""
	if rm.phase == RoundManager.Phase.ACTIVE:
		_info_label.text = "Zombies left: %d" % rm.remaining
	elif rm.phase == RoundManager.Phase.STARTING:
		_info_label.text = "Get ready... %d" % ceili(rm.phase_time_left)
	elif rm.phase == RoundManager.Phase.BREAK:
		_info_label.text = "Next round in %d" % ceili(rm.phase_time_left)
	elif rm.phase == RoundManager.Phase.GAME_OVER:
		var survived := maxi(rm.round_number - 1, 0)
		_info_label.text = "You survived %d round%s" % [survived, "" if survived == 1 else "s"]
	else:
		_info_label.text = ""

	_banner_time -= delta
	_banner.text = _banner_text
	_banner.modulate.a = clampf(_banner_time / 0.5, 0.0, 1.0)


func _on_round_started(round_number: int, _zombie_count: int) -> void:
	_show_banner("Round %d" % round_number)


func _on_round_ended(round_number: int, _next_in: float) -> void:
	if round_number > 0:
		_show_banner("Round %d survived" % round_number)


func _show_banner(text: String) -> void:
	_banner_text = text
	_banner_time = BANNER_TIME
