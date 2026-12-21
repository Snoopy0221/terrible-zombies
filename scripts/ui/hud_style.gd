class_name HudStyle
extends RefCounted
## The casino look every HUD piece shares: colours and fonts (the same as the
## main menu's), and the shapes they draw: gold-trimmed plaques, poker chips,
## playing cards and marquee bulbs.

const GOLD := Color("e8b64c")
const GOLD_DARK := Color("8a6425")
const CREAM := Color("ede6d6")
const PAPER := Color("cbbfa5")     ## cards and reels: aged, so they don't glare in the dark
const RED := Color("a3161b")
const RED_DARK := Color("5a0d12")
const RED_BRIGHT := Color("e2352f")
const INK := Color("120a0b")
const MUTED := Color("9aa3a8")

static var _fonts := {}
static var _card_back: Texture2D


## Tall narrow capitals: labels, gun names, prompts.
static func head_font() -> Font:
	return _font("head", ["Bahnschrift", "Oswald", "Arial Narrow", "Arial"], 600, 75)


## Bold serif numerals: chips, cards, reels.
static func number_font() -> Font:
	return _font("number", ["Times New Roman", "Georgia", "serif"], 700)


## The sign over the casino door: banners.
static func title_font() -> Font:
	return _font("title", ["Impact", "Bungee", "Arial Black"], 400)


static func _font(key: String, names: Array, weight: int, stretch := 100) -> Font:
	if not _fonts.has(key):
		var f := SystemFont.new()
		f.font_names = PackedStringArray(names)
		f.font_weight = weight
		f.font_stretch = stretch
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_fonts[key] = f
	return _fonts[key]


## A full-screen control that draws itself with `draw_fn` and ignores the mouse.
static func canvas(parent: Node, draw_fn: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(draw_fn)
	parent.add_child(c)
	return c


static func text_width(font: Font, text: String, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Text on one line, vertically centred on at.y. `align` 0 starts at at.x,
## 0.5 is centred on it, 1 ends there.
static func text(ci: CanvasItem, font: Font, at: Vector2, string: String, size: int,
		color: Color, align := 0.0, outline := 0) -> void:
	var pos := Vector2(at.x - text_width(font, string, size) * align,
			at.y + (font.get_ascent(size) - font.get_descent(size)) * 0.5)
	if outline > 0:
		ci.draw_string_outline(font, pos, string, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline,
				Color(0, 0, 0, color.a * 0.9))
	ci.draw_string(font, pos, string, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## A dark art-deco plaque: stepped corners and a double gold line.
static func plaque(ci: CanvasItem, rect: Rect2, fill := Color(INK, 0.82), step := 7.0) -> void:
	ci.draw_colored_polygon(_stepped(rect, step), fill)
	var outer := _stepped(rect, step)
	outer.append(outer[0])
	ci.draw_polyline(outer, GOLD, 2.0, true)
	var inner := _stepped(rect.grow(-4.0), step)
	inner.append(inner[0])
	ci.draw_polyline(inner, Color(GOLD_DARK, 0.7), 1.0, true)


static func _stepped(r: Rect2, s: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	return PackedVector2Array([
		Vector2(a.x + s, a.y), Vector2(b.x - s, a.y), Vector2(b.x - s, a.y + s), Vector2(b.x, a.y + s),
		Vector2(b.x, b.y - s), Vector2(b.x - s, b.y - s), Vector2(b.x - s, b.y), Vector2(a.x + s, b.y),
		Vector2(a.x + s, b.y - s), Vector2(a.x, b.y - s), Vector2(a.x, a.y + s), Vector2(a.x + s, a.y + s)])


## A red poker chip, turned by `angle`. Leaves the dark middle free for a number.
static func chip(ci: CanvasItem, c: Vector2, radius: float, angle := 0.0) -> void:
	ci.draw_circle(c + Vector2(0, 3), radius + 1.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	ci.draw_circle(c, radius, RED, true, -1.0, true)
	var band := radius * 0.2
	for i in 8:
		var a := angle + TAU * i / 8.0
		ci.draw_arc(c, radius - band * 0.5, a, a + TAU / 18.0, 6, CREAM, band, true)
	ci.draw_arc(c, radius, 0.0, TAU, 64, RED_DARK, 1.5, true)
	ci.draw_circle(c, radius * 0.76, RED_DARK, true, -1.0, true)
	ci.draw_circle(c, radius * 0.7, INK, true, -1.0, true)
	ci.draw_arc(c, radius * 0.73, 0.0, TAU, 48, GOLD, 2.0, true)


## A playing card centred on the current transform's origin.
static func card(ci: CanvasItem, size: Vector2, face_up := true) -> void:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(7)
	box.bg_color = PAPER
	box.border_color = GOLD_DARK
	box.set_border_width_all(1)
	box.shadow_color = Color(0, 0, 0, 0.4)
	box.shadow_size = 4
	var rect := Rect2(-size * 0.5, size)
	ci.draw_style_box(box, rect)
	if not face_up:
		if _card_back == null:   # kept: drawing doesn't hold on to the texture
			_card_back = load("res://assets/ui/card_back.svg")
		ci.draw_texture_rect(_card_back, rect, false, Color(0.9, 0.9, 0.9))   # so it doesn't glare in the dark


## A card suit about `s` pixels tall: a spade, or a diamond when `red`.
static func suit(ci: CanvasItem, c: Vector2, s: float, color: Color, red := false) -> void:
	if red:
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.5), c + Vector2(s * 0.38, 0),
				c + Vector2(0, s * 0.5), c + Vector2(-s * 0.38, 0)]), color)
		return
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.5), c + Vector2(s * 0.42, s * 0.08),
			c + Vector2(-s * 0.42, s * 0.08)]), color)
	for x in [-0.21, 0.21]:
		ci.draw_circle(c + Vector2(s * x, s * 0.12), s * 0.23, color, true, -1.0, true)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, s * 0.05), c + Vector2(s * 0.17, s * 0.5),
			c + Vector2(-s * 0.17, s * 0.5)]), color)


## A heart about `s` pixels tall.
static func heart(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	for x in [-0.22, 0.22]:
		ci.draw_circle(c + Vector2(s * x, -s * 0.2), s * 0.25, color, true, -1.0, true)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.2), c + Vector2(s * 0.43, -s * 0.06),
			c + Vector2(0, s * 0.5), c + Vector2(-s * 0.43, -s * 0.06)]), color)


## A club about `s` pixels tall.
static func club(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	for at: Vector2 in [Vector2(0, -0.26), Vector2(-0.23, 0.1), Vector2(0.23, 0.1)]:
		ci.draw_circle(c + at * s, s * 0.23, color, true, -1.0, true)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.2), c + Vector2(s * 0.17, s * 0.5),
			c + Vector2(-s * 0.17, s * 0.5)]), color)


## Marquee bulbs around a rectangle, every third one lit and running along it.
static func bulbs(ci: CanvasItem, rect: Rect2, time: float, alpha := 1.0, gap := 20.0) -> void:
	var nx := maxi(roundi(rect.size.x / gap), 1)
	var ny := maxi(roundi(rect.size.y / gap), 1)
	var points := PackedVector2Array()
	for i in nx:
		points.append(rect.position + Vector2(rect.size.x * i / nx, 0))
	for i in ny:
		points.append(rect.position + Vector2(rect.size.x, rect.size.y * i / ny))
	for i in nx:
		points.append(rect.end - Vector2(rect.size.x * i / nx, 0))
	for i in ny:
		points.append(rect.position + Vector2(0, rect.size.y * (1.0 - float(i) / ny)))
	var step := int(time * 8.0)
	for i in points.size():
		var lit := posmod(i - step, 3) == 0
		if lit:
			ci.draw_circle(points[i], 7.0, Color(1.0, 0.75, 0.3, 0.25 * alpha), true, -1.0, true)
		ci.draw_circle(points[i], 3.2, Color(Color("ffe9b0") if lit else GOLD_DARK, alpha), true, -1.0, true)
