class_name HudPrompt
extends Control
## The "Press E to ..." plaque at the bottom of the screen, for anything the
## player can use. Set `text`; an empty one hides it. A leading "Press X " is
## drawn as a gold key, and a trailing "[Cost: N]" as the price in gold.

const HEIGHT := 46.0
const FONT_SIZE := 22
const PAD := 18.0
const GAP := 10.0
const KEY := 28.0

var text := "":
	set(value):
		if value == text:
			return
		text = value
		visible = text != ""
		queue_redraw()


## Adds a prompt on its own layer under `parent`.
static func create(parent: Node) -> HudPrompt:
	var layer := CanvasLayer.new()
	layer.layer = 5
	parent.add_child(layer)
	var prompt := HudPrompt.new()
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_top = -193.0
	prompt.offset_bottom = -193.0 + HEIGHT
	prompt.visible = false
	layer.add_child(prompt)
	return prompt


func _draw() -> void:
	var font := HudStyle.head_font()
	var key := ""
	var body := text
	var cost := ""
	if body.begins_with("Press ") and body.get_slice_count(" ") > 2:
		key = body.get_slice(" ", 1)
		body = body.substr(7 + key.length())
		body = body.substr(0, 1).to_upper() + body.substr(1)   # "to spin" -> "To spin"
		if body.begins_with("To "):
			body = body.substr(3, 1).to_upper() + body.substr(4)
		elif body.begins_with("For "):
			body = "Take " + body.substr(4)
	var at := body.find("[Cost: ")
	if at >= 0:
		cost = body.substr(at + 7).trim_suffix("]")
		body = body.substr(0, at).strip_edges()

	var body_w := HudStyle.text_width(font, body, FONT_SIZE)
	var cost_w := HudStyle.text_width(font, cost, FONT_SIZE) + 22.0 if cost != "" else 0.0
	var width := PAD * 2.0 + body_w
	if key != "":
		width += KEY + GAP
	if cost != "":
		width += GAP * 1.6 + cost_w
	var mid := size.y * 0.5
	var x := (size.x - width) * 0.5
	HudStyle.plaque(self, Rect2(x, 0.0, width, size.y))
	x += PAD
	if key != "":
		var cap := StyleBoxFlat.new()
		cap.bg_color = HudStyle.GOLD
		cap.border_color = HudStyle.GOLD_DARK
		cap.border_width_bottom = 3
		cap.set_corner_radius_all(5)
		draw_style_box(cap, Rect2(x, mid - KEY * 0.5, KEY, KEY))
		HudStyle.text(self, font, Vector2(x + KEY * 0.5, mid - 1.0), key, 20, HudStyle.INK, 0.5)
		x += KEY + GAP
	HudStyle.text(self, font, Vector2(x, mid), body, FONT_SIZE, HudStyle.CREAM)
	if cost != "":
		x += body_w + GAP * 1.6
		# A small chip in front of the price.
		draw_circle(Vector2(x + 8.0, mid), 8.0, HudStyle.RED, true, -1.0, true)
		for i in 6:
			var a := TAU * i / 6.0
			draw_arc(Vector2(x + 8.0, mid), 6.5, a, a + TAU / 13.0, 4, HudStyle.CREAM, 3.0, true)
		HudStyle.text(self, font, Vector2(x + 22.0, mid), cost, FONT_SIZE, HudStyle.GOLD)
