extends CanvasLayer
## Points HUD, beside the round chip: the score on slot-machine reels that roll
## to each new total, and every change pops out of it as "+10" / "+100" in gold
## (red when spent) that drifts up and to the right and fades.

const POP_TIME := 0.9          ## seconds a popup lives
const POP_RISE := 46.0         ## pixels it drifts up over that time
const POP_DRIFT := 90.0        ## and to the right
const REEL := Vector2(26.0, 36.0)
const REEL_GAP := 2.0
const MIN_REELS := 5
const PLAQUE_AT := Vector2(152.0, -124.0)   ## top left, from the bottom-left corner
const PAD := 9.0
const ROLL_SPEED := 12.0       ## how quickly the reels settle

var _plaque: Control
var _reels: Control            # clips the digits as they roll past
var _total := 0
var _wheels: Array[float] = []   # each reel's position (0-10), units first
var _rolling := false
var _pops: Array[Dictionary] = []   # {label, age, dir, x, y}
var _spare: Array[Label] = []    # popups that have faded, to use again


func _ready() -> void:
	_total = Config.points_start
	_plaque = Control.new()
	_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plaque.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_plaque.draw.connect(func() -> void:
		HudStyle.plaque(_plaque, Rect2(Vector2.ZERO, _plaque.size)))
	add_child(_plaque)
	_reels = Control.new()
	_reels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reels.clip_contents = true
	_reels.position = Vector2(PAD, PAD)
	_reels.draw.connect(_draw_reels)
	_plaque.add_child(_reels)
	_fit_reels()
	for i in _wheels.size():
		_wheels[i] = _digit(i)
	Events.points_changed.connect(_on_points_changed)


func _digit(place: int) -> int:
	return (maxi(_total, 0) / int(pow(10, place))) % 10


## Enough reels for the total, and the plaque sized around them.
func _fit_reels() -> void:
	var count := maxi(str(maxi(_total, 0)).length(), MIN_REELS)
	if _wheels.size() == count:
		return
	while _wheels.size() < count:
		_wheels.append(0.0)
	_wheels.resize(count)
	_reels.size = Vector2(count * (REEL.x + REEL_GAP) - REEL_GAP, REEL.y)
	_plaque.offset_left = PLAQUE_AT.x
	_plaque.offset_top = PLAQUE_AT.y
	_plaque.offset_right = PLAQUE_AT.x + _reels.size.x + PAD * 2.0
	_plaque.offset_bottom = PLAQUE_AT.y + REEL.y + PAD * 2.0
	_plaque.queue_redraw()


func _draw_reels() -> void:
	var font := HudStyle.number_font()
	var used := str(maxi(_total, 0)).length()
	for i in _wheels.size():
		var x := _reels.size.x - REEL.x - i * (REEL.x + REEL_GAP)
		_reels.draw_rect(Rect2(Vector2(x, 0), REEL), HudStyle.PAPER)
		var at := _wheels[i]
		var ink := Color(HudStyle.INK, 1.0 if i < used else 0.22)   # leading zeros are faint
		for k in 2:   # the digit leaving and the one coming in
			var n := int(floorf(at)) + k
			var y := REEL.y * (0.5 + float(n) - at)
			HudStyle.text(_reels, font, Vector2(x + REEL.x * 0.5, y), str(posmod(n, 10)), 32, ink, 0.5)
		# Shaded top and bottom, so it reads as a drum.
		for band in 5:
			var shade := Color(0.1, 0.05, 0.02, 0.32 * (1.0 - band / 5.0))
			_reels.draw_rect(Rect2(x, band * 2.0, REEL.x, 2.0), shade)
			_reels.draw_rect(Rect2(x, REEL.y - (band + 1) * 2.0, REEL.x, 2.0), shade)


func _on_points_changed(total: int, delta: int, _reason: StringName) -> void:
	_total = total
	_fit_reels()
	_rolling = true
	if delta == 0:
		return
	var big := absi(delta) >= Config.points_kill
	var pop: Label = _new_pop() if _spare.is_empty() else _spare.pop_back()
	var look := pop.label_settings
	look.font_size = 30 if big else 23
	look.font_color = HudStyle.GOLD if delta > 0 else HudStyle.RED_BRIGHT
	pop.text = ("+%d" if delta > 0 else "%d") % delta
	pop.modulate.a = 1.0
	pop.visible = true
	var x := _plaque.offset_right + 10.0
	pop.offset_left = x
	pop.offset_right = x + 120.0
	pop.offset_top = -999.0   # placed in _process
	pop.offset_bottom = -961.0
	# Each one heads off on a slightly different line.
	var dir := Vector2(POP_DRIFT * randf_range(0.7, 1.2), -POP_RISE * randf_range(0.4, 1.3))
	# Several at once (a blast, a burst) fan out instead of landing on each other.
	var fresh := 0
	for q in _pops:
		if float(q.age) < 0.12:
			fresh += 1
	var y := PLAQUE_AT.y + 8.0 - 24.0 * float(fresh % 4)
	x += 26.0 * float(fresh / 4)
	_pops.append({"label": pop, "age": 0.0, "dir": dir, "x": x, "y": y})


func _new_pop() -> Label:
	var pop := Label.new()
	pop.label_settings = LabelSettings.new()
	pop.label_settings.font = HudStyle.number_font()
	pop.label_settings.outline_color = Color.BLACK
	pop.label_settings.outline_size = 6
	pop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pop.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	add_child(pop)
	return pop


func _process(delta: float) -> void:
	if _rolling:
		_rolling = false
		for i in _wheels.size():
			var gap := wrapf(_digit(i) - _wheels[i], -5.0, 5.0)   # the short way round
			if absf(gap) < 0.02:
				_wheels[i] = _digit(i)
				continue
			_wheels[i] = fposmod(_wheels[i] + gap * (1.0 - exp(-ROLL_SPEED * delta)), 10.0)
			_rolling = true
		_reels.queue_redraw()
	for i in range(_pops.size() - 1, -1, -1):
		var p := _pops[i]
		p.age = float(p.age) + delta
		var k := float(p.age) / POP_TIME
		var label: Label = p.label
		if k >= 1.0:
			label.visible = false
			_spare.append(label)
			_pops.remove_at(i)
			continue
		var off := (p.dir as Vector2) * (1.0 - pow(1.0 - k, 2.0))   # quick out, easing off
		label.offset_left = float(p.x) + off.x
		label.offset_right = label.offset_left + 120.0
		label.offset_top = float(p.y) + off.y
		label.offset_bottom = label.offset_top + 38.0
		label.modulate.a = 1.0 - smoothstep(0.45, 1.0, k)
