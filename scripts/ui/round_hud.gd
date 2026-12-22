extends CanvasLayer
## Round HUD, bottom-left: a poker chip with the round number. The gold ring
## around it is the round's zombies left (or the break's time left) running
## down, with the same in words beside it. A marquee sign lights up in the
## middle when a round starts or ends.
## Reads RoundManager each frame; banners come from Events.

const BANNER_TIME := 3.0
const CHIP_AT := Vector2(82.0, -82.0)   ## from the bottom-left corner
const CHIP_RADIUS := 52.0
const RING_RADIUS := 59.0
const SPIN_TIME := 1.2                  ## the chip spins this long when a round starts
const BANNER_TOP := 96.0
const BANNER_HEIGHT := 78.0

var _hud: Control
var _sign: Control
var _banner_time := 0.0
var _banner_text := "ROUND 0123456789 SURVIVED"   # all it ever says, to warm up with
var _spin := 0.0
var _round_total := 1      # zombies in this round, for the ring
var _wait_total := 1.0     # seconds in this break
var _last_phase := -1
var _warm := 3             # frames the sign is drawn unseen at the start (see _process)
var _drawn := []           # what the chip last showed: only redrawn when it changes


func _ready() -> void:
	_hud = HudStyle.canvas(self, _draw_hud)
	_sign = HudStyle.canvas(self, _draw_sign)
	_sign.visible = false

	# Game version, top-right, so bug reports say which build they came from.
	var version := Label.new()
	version.add_theme_font_size_override("font_size", 12)
	version.add_theme_color_override("font_color", Color(HudStyle.GOLD, 0.55))
	version.add_theme_color_override("font_outline_color", Color.BLACK)
	version.add_theme_constant_override("outline_size", 4)
	version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	version.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	version.offset_left = -200.0
	version.offset_right = -10.0
	version.offset_top = 6.0
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.text = "v%s" % ProjectSettings.get_setting("application/config/version", "0.0.0")
	add_child(version)

	Events.round_started.connect(_on_round_started)
	Events.round_ended.connect(_on_round_ended)


func _process(delta: float) -> void:
	var rm := RoundManager
	if rm.phase != _last_phase:
		_last_phase = rm.phase
		_wait_total = maxf(rm.phase_time_left, 0.1)
	_round_total = maxi(_round_total, rm.remaining)   # dev extras can add to a round
	_spin = maxf(_spin - delta / SPIN_TIME, 0.0)

	var now := [rm.round_number, _info_text(), snappedf(_ring_fraction(), 0.005), _spin]
	if now != _drawn:
		_drawn = now
		_hud.queue_redraw()

	_banner_time -= delta
	# Its big letters are drawn into the font's texture as they're first used, which
	# takes 10 ms: done now, transparent, instead of as the first round starts.
	_warm = maxi(_warm - 1, 0)
	_sign.visible = _banner_time > 0.0 or _warm > 0
	if _sign.visible:
		_sign.queue_redraw()


func _info_text() -> String:
	var rm := RoundManager
	match rm.phase:
		RoundManager.Phase.ACTIVE:
			return "Zombies left: %d" % rm.remaining
		RoundManager.Phase.STARTING:
			return "Get ready... %d" % ceili(rm.phase_time_left)
		RoundManager.Phase.BREAK:
			return "Next round in %d" % ceili(rm.phase_time_left)
		RoundManager.Phase.GAME_OVER:
			var survived := maxi(rm.round_number - 1, 0)
			return "You survived %d round%s" % [survived, "" if survived == 1 else "s"]
	return ""


func _ring_fraction() -> float:
	var rm := RoundManager
	match rm.phase:
		RoundManager.Phase.ACTIVE:
			return clampf(float(rm.remaining) / _round_total, 0.0, 1.0)
		RoundManager.Phase.STARTING, RoundManager.Phase.BREAK:
			return clampf(rm.phase_time_left / _wait_total, 0.0, 1.0)
	return 0.0


func _draw_hud() -> void:
	var c := Vector2(0.0, _hud.size.y) + CHIP_AT
	_hud.draw_arc(c, RING_RADIUS, 0.0, TAU, 64, Color(0, 0, 0, 0.5), 6.0, true)
	var left := _ring_fraction()
	if left > 0.001:
		_hud.draw_arc(c, RING_RADIUS, -PI * 0.5, -PI * 0.5 + TAU * left, 64, HudStyle.GOLD, 4.0, true)
	HudStyle.chip(_hud, c, CHIP_RADIUS, TAU * 1.5 * _spin * _spin)
	if RoundManager.round_number > 0:
		var digits := str(RoundManager.round_number)
		HudStyle.text(_hud, HudStyle.number_font(), c, digits, 50 if digits.length() < 3 else 34,
				HudStyle.CREAM, 0.5)
	else:
		HudStyle.suit(_hud, c, 34.0, HudStyle.CREAM)
	HudStyle.text(_hud, HudStyle.head_font(), c + Vector2(72.0, 36.0), _info_text(), 19,
			HudStyle.CREAM, 0.0, 6)


func _draw_sign() -> void:
	var a := clampf(_banner_time / 0.5, 0.0, 1.0)
	_sign.modulate.a = a
	var font := HudStyle.title_font()
	var width := HudStyle.text_width(font, _banner_text, 44) + 84.0
	var rect := Rect2((_sign.size.x - width) * 0.5, BANNER_TOP, width, BANNER_HEIGHT)
	_sign.draw_rect(rect, Color(HudStyle.RED_DARK, 0.92))
	_sign.draw_rect(rect.grow(-14.0), HudStyle.INK)
	_sign.draw_rect(rect, HudStyle.GOLD, false, 2.0)
	_sign.draw_rect(rect.grow(-14.0), HudStyle.GOLD_DARK, false, 1.5)
	HudStyle.bulbs(_sign, rect.grow(-7.0), _banner_time * -1.0 + BANNER_TIME)
	var mid := rect.get_center()
	# A red glow behind the letters, like the neon over the door.
	var pos := Vector2(mid.x - HudStyle.text_width(font, _banner_text, 44) * 0.5,
			mid.y + (font.get_ascent(44) - font.get_descent(44)) * 0.5)
	_sign.draw_string_outline(font, pos, _banner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, 14,
			Color(HudStyle.RED_BRIGHT, 0.22))
	_sign.draw_string_outline(font, pos, _banner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, 7,
			Color(HudStyle.RED_BRIGHT, 0.5))
	_sign.draw_string(font, pos, _banner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, HudStyle.CREAM)


func _on_round_started(round_number: int, zombie_count: int) -> void:
	_round_total = maxi(zombie_count, 1)
	_spin = 1.0
	_show_banner("ROUND %d" % round_number)


func _on_round_ended(round_number: int, _next_in: float) -> void:
	if round_number > 0:
		_show_banner("ROUND %d SURVIVED" % round_number)


func _show_banner(text: String) -> void:
	_banner_text = text
	_banner_time = BANNER_TIME
