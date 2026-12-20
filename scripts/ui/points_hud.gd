extends CanvasLayer
## Points HUD, Black Ops 3 style: the score in the bottom-left above the round
## number, and every change pops out of it as "+10" / "+100" in yellow (red
## when spent) that drifts up and to the right and fades.

const SCORE_COLOR := Color(0.96, 0.93, 0.82)
const EARN_COLOR := Color(1.0, 0.86, 0.25)
const SPEND_COLOR := Color(0.9, 0.18, 0.12)
const POP_TIME := 0.9          ## seconds a popup lives
const POP_RISE := 46.0         ## pixels it drifts up over that time
const POP_DRIFT := 90.0        ## and to the right
const SCORE_BUMP := 0.18       ## the score swells by this much when it changes

var _score: Label
var _pops: Array[Dictionary] = []   # {label, age, dir}
var _bump := 0.0


func _ready() -> void:
	_score = _make_label(34, SCORE_COLOR)
	_score.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_score.offset_left = 28.0
	_score.offset_right = 228.0
	_score.offset_top = -168.0
	_score.offset_bottom = -122.0
	_score.pivot_offset = Vector2(0.0, 23.0)
	_score.text = str(Config.points_start)
	Events.points_changed.connect(_on_points_changed)


func _make_label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", maxi(size / 8, 4))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _on_points_changed(total: int, delta: int, _reason: StringName) -> void:
	_score.text = str(total)
	if delta == 0:
		return
	_bump = 1.0
	var big := absi(delta) >= Config.points_kill
	var pop := _make_label(26 if big else 20, EARN_COLOR if delta > 0 else SPEND_COLOR)
	pop.text = ("+%d" if delta > 0 else "%d") % delta
	pop.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	var x := 28.0 + _score.get_minimum_size().x + 10.0
	pop.offset_left = x
	pop.offset_right = x + 120.0
	pop.offset_top = -999.0   # placed in _process
	pop.offset_bottom = -961.0
	# Each one heads off on a slightly different line, like the BO3 tally.
	var dir := Vector2(POP_DRIFT * randf_range(0.7, 1.2), -POP_RISE * randf_range(0.4, 1.3))
	# Several at once (a blast, a burst) fan out instead of landing on each other.
	var fresh := 0
	for q in _pops:
		if float(q.age) < 0.12:
			fresh += 1
	var y := -164.0 - 16.0 * float(fresh % 4)
	x += 26.0 * float(fresh / 4)
	_pops.append({"label": pop, "age": 0.0, "dir": dir, "x": x, "y": y})


func _process(delta: float) -> void:
	_bump = maxf(0.0, _bump - delta / 0.15)
	_score.scale = Vector2.ONE * (1.0 + SCORE_BUMP * _bump)
	for i in range(_pops.size() - 1, -1, -1):
		var p := _pops[i]
		p.age = float(p.age) + delta
		var k := float(p.age) / POP_TIME
		var label: Label = p.label
		if k >= 1.0:
			label.queue_free()
			_pops.remove_at(i)
			continue
		var off := (p.dir as Vector2) * (1.0 - pow(1.0 - k, 2.0))   # quick out, easing off
		label.offset_left = float(p.x) + off.x
		label.offset_right = label.offset_left + 120.0
		label.offset_top = float(p.y) + off.y
		label.offset_bottom = label.offset_top + 38.0
		label.modulate.a = 1.0 - smoothstep(0.45, 1.0, k)
