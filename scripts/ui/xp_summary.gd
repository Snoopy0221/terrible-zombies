class_name XpSummary
extends CanvasLayer
## Shown when a game ends: what earned XP, the total, and the level bar filling
## up, with a LEVEL UP sign when it goes over. Progress adds it to the map, so
## the restart clears it away.

const SIZE := Vector2(480.0, 330.0)
const FILL_DELAY := 0.6     ## seconds before the bar starts to move
const FILL_TIME := 2.0

var _lines: Array = []
var _before := 0
var _after := 0
var _time := 0.0
var _panel: Control


static func make(breakdown: Array, before: int, after: int) -> XpSummary:
	var s := XpSummary.new()
	s._lines = breakdown
	s._before = before
	s._after = after
	return s


func _ready() -> void:
	layer = 20   # over the HUD and the blood
	_panel = HudStyle.canvas(self, _draw_panel)


func _process(delta: float) -> void:
	_time += delta
	_panel.queue_redraw()


func _draw_panel() -> void:
	var rect := Rect2((_panel.size - SIZE) * 0.5, SIZE)
	_panel.modulate.a = clampf(_time / 0.3, 0.0, 1.0)
	HudStyle.plaque(_panel, rect, Color(HudStyle.INK, 0.94))
	var head := HudStyle.head_font()
	var number := HudStyle.number_font()
	var left := rect.position.x + 34.0
	var right := rect.end.x - 34.0
	var y := rect.position.y + 40.0
	HudStyle.text(_panel, HudStyle.title_font(), Vector2(rect.get_center().x, y), "GAME OVER", 34,
			HudStyle.CREAM, 0.5)
	y += 46.0
	for line: Array in _lines:
		var color := HudStyle.CREAM if int(line[1]) > 0 else HudStyle.MUTED
		HudStyle.text(_panel, head, Vector2(left, y), line[0], 19, color)
		HudStyle.text(_panel, number, Vector2(right, y), "+%d" % line[1], 20, color, 1.0)
		y += 27.0
	_panel.draw_line(Vector2(left, y - 8.0), Vector2(right, y - 8.0), HudStyle.GOLD_DARK, 1.0)
	y += 12.0
	HudStyle.text(_panel, head, Vector2(left, y), "XP EARNED", 22, HudStyle.GOLD)
	HudStyle.text(_panel, number, Vector2(right, y), "+%d" % (_after - _before), 26, HudStyle.GOLD, 1.0)

	var k := smoothstep(0.0, 1.0, clampf((_time - FILL_DELAY) / FILL_TIME, 0.0, 1.0))
	var shown := _before + roundi((_after - _before) * k)
	draw_level(_panel, Vector2(left, rect.end.y - 58.0), right - left, shown)

	if Progress.level_info(shown).level > Progress.level_info(_before).level:
		var sign_rect := Rect2(rect.get_center().x - 130.0, rect.end.y + 14.0, 260.0, 56.0)
		_panel.draw_rect(sign_rect, Color(HudStyle.RED_DARK, 0.95))
		_panel.draw_rect(sign_rect, HudStyle.GOLD, false, 2.0)
		HudStyle.bulbs(_panel, sign_rect.grow(-7.0), _time)
		HudStyle.text(_panel, HudStyle.title_font(), sign_rect.get_center(), "LEVEL UP!", 28,
				HudStyle.CREAM, 0.5)


## A poker chip with the level on it and the bar to the next one, `width` wide,
## vertically centred on at.y. The main menu shows the same thing.
static func draw_level(ci: CanvasItem, at: Vector2, width: float, total: int) -> void:
	var info := Progress.level_info(total)
	var digits := str(info.level)
	var chip_at := at + Vector2(30.0, 0.0)
	HudStyle.chip(ci, chip_at, 30.0)
	HudStyle.text(ci, HudStyle.number_font(), chip_at, digits, 28 if digits.length() < 3 else 20,
			HudStyle.CREAM, 0.5)
	var x := at.x + 76.0
	HudStyle.text(ci, HudStyle.head_font(), Vector2(x, at.y - 13.0), "LEVEL %d" % info.level, 20, HudStyle.CREAM)
	HudStyle.text(ci, HudStyle.head_font(), Vector2(at.x + width, at.y - 13.0),
			"%d / %d XP" % [info.into, info.needed], 16, HudStyle.MUTED, 1.0)
	var bar := Rect2(x, at.y + 4.0, width - 76.0, 12.0)
	ci.draw_rect(bar, Color(0, 0, 0, 0.6))
	ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(info.into) / float(info.needed), bar.size.y)),
			HudStyle.GOLD)
	ci.draw_rect(bar, HudStyle.GOLD_DARK, false, 1.0)
