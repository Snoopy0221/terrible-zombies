extends Control
## The main menu, the first screen the game opens on (docs/mockups/main_menu.dc.html).
##
## PLAY starts a single-player game. CO-OP hosts a game or joins one by IP;
## that's the only way into multiplayer from here. Starting the game with
## `-- --host` or `-- --join=<IP>` skips the menu and goes straight into co-op.
##
## Everything is laid out on a 1280×720 canvas that's scaled to fit the window.

const GAME_SCENE := "res://scenes/casino.tscn"
const SIZE := Vector2(1280, 720)
const JOIN_TIMEOUT := 8.0

const GOLD := Color("e8b64c")
const CREAM := Color("ede6d6")
const RED := Color("a3161b")
const MUTED := Color("9aa3a8")
const BODY := Color("d5d9db")
const LINE := Color("2b3236")

const ITEMS := [["play", "PLAY"], ["coop", "CO-OP"], ["controls", "CONTROLS"],
		["settings", "SETTINGS"], ["credits", "CREDITS"], ["quit", "QUIT"]]
const KEYS := [["W A S D", "Move"], ["Shift", "Sprint"], ["Space", "Jump"], ["C", "Slide (sprinting)"], ["Left click", "Fire"],
		["Right click", "Aim"], ["R", "Reload"], ["V", "Knife"], ["1 / 2", "Switch gun"],
		["Wheel", "Cycle guns"], ["E", "Roulette table"], ["F", "Flashlight"], ["Esc", "Free the mouse"]]

var _canvas: Control
var _items := {}            ## id -> Button
var _chips := {}            ## id -> Chip
var _panels := {}           ## id -> Control
var _picked := ""
var _ip: LineEdit
var _coop_status: Label
var _joining := false
var _join_t := 0.0

var title_font: SystemFont
var head_font: SystemFont
var body_font: SystemFont
var number_font: SystemFont


func _ready() -> void:
	# Started with --host / --join: that's co-op asked for, so go straight in.
	if Net.is_online():
		_start_game.call_deferred()
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DevTools.visible = false
	DevTools.set_process_unhandled_input(false)
	_make_fonts()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("07090b")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_canvas = Control.new()
	_canvas.size = SIZE
	_canvas.clip_contents = true
	add_child(_canvas)
	_build()
	resized.connect(_fit)
	_fit()
	_pick("play")
	_items["play"].grab_focus()
	multiplayer.connected_to_server.connect(_on_joined)
	multiplayer.connection_failed.connect(_on_join_failed)


func _exit_tree() -> void:
	if OS.is_debug_build():
		DevTools.visible = true
		DevTools.set_process_unhandled_input(true)


func _fit() -> void:
	var view := size
	var s := minf(view.x / SIZE.x, view.y / SIZE.y)
	_canvas.scale = Vector2(s, s)
	_canvas.position = ((view - SIZE * s) / 2.0).round()


func _process(delta: float) -> void:
	if _joining:
		_join_t += delta
		if _join_t > JOIN_TIMEOUT:
			_on_join_failed()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := (event as InputEventKey).keycode
	if _ip and _ip.has_focus():
		return
	var ids := ITEMS.map(func(i: Array) -> String: return i[0])
	var at := ids.find(_picked)
	if k == KEY_W or k == KEY_UP:
		_items[ids[posmod(at - 1, ids.size())]].grab_focus()
	elif k == KEY_S or k == KEY_DOWN:
		_items[ids[posmod(at + 1, ids.size())]].grab_focus()
	elif k == KEY_ESCAPE:
		_items["play"].grab_focus()
	else:
		return
	get_viewport().set_input_as_handled()


# --- Actions -------------------------------------------------------------------------

func _pick(id: String) -> void:
	_picked = id
	for k: String in _items:
		var on := k == id
		(_items[k] as Button).add_theme_color_override("font_color", GOLD if on else CREAM)
		(_chips[k] as Control).modulate.a = 1.0 if on else 0.0
		(_panels[k] as Control).visible = on


func _start_single() -> void:
	_start_game()


func _host() -> void:
	if Net.host() != OK:
		_coop_status.text = Net.status + ". Is another game already hosting?"
		return
	_start_game()


func _join() -> void:
	var address := _ip.text.strip_edges()
	if address == "":
		_coop_status.text = "Type the host's IP address first."
		return
	if Net.join(address) != OK:
		_coop_status.text = Net.status
		Net.leave()
		return
	GameSettings.last_ip = address
	GameSettings.save()
	_joining = true
	_join_t = 0.0
	_coop_status.text = "Connecting to %s..." % address


func _on_joined() -> void:
	if _joining:
		_joining = false
		_start_game()


func _on_join_failed() -> void:
	if not _joining:
		return
	_joining = false
	Net.leave()
	_coop_status.text = "Couldn't reach %s. Check the IP, and that they're hosting." % _ip.text.strip_edges()


func _start_game() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)


# --- Building the screen -----------------------------------------------------------------

func _make_fonts() -> void:
	title_font = _font(["Impact", "Bungee", "Arial Black"], 400)
	head_font = _font(["Bahnschrift", "Oswald", "Arial Narrow", "Arial"], 600, 75)
	body_font = _font(["Segoe UI", "Inter", "Arial"], 400)
	number_font = _font(["Times New Roman", "Georgia", "serif"], 700)


func _font(names: Array, weight: int, stretch := 100) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.font_stretch = stretch
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f


func _build() -> void:
	var backdrop := Backdrop.new()
	backdrop.menu = self
	backdrop.size = SIZE
	_canvas.add_child(backdrop)

	var wheel := Wheel.new()
	wheel.menu = self
	wheel.position = Vector2(790, 150)
	wheel.size = Vector2(720, 720)
	_canvas.add_child(wheel)

	# Night fog over the wheel, darkest behind the menu.
	_canvas.add_child(_gradient_rect(Rect2(Vector2.ZERO, SIZE), false, [
		[0.0, Color(0.027, 0.035, 0.043, 0.9)], [0.38, Color(0.027, 0.035, 0.043, 0.8)],
		[0.58, Color(0.027, 0.035, 0.043, 0.3)], [1.0, Color(0.027, 0.035, 0.043, 0.05)]]))
	_canvas.add_child(_gradient_rect(Rect2(0, 500, 1280, 220), true, [
		[0.0, Color(0.59, 0.65, 0.63, 0.0)], [1.0, Color(0.59, 0.65, 0.63, 0.16)]]))

	# Title.
	var tag := _label("ROUND-BASED ZOMBIE SURVIVAL", head_font, 16, GOLD)
	tag.add_theme_constant_override("outline_size", 0)
	tag.position = Vector2(96, 84)
	tag.label_settings = _spaced(head_font, 16, GOLD, 5.0)
	_canvas.add_child(tag)
	var title := Label.new()
	title.text = "TERRIBLE\nZOMBIES"
	var ts := LabelSettings.new()
	ts.font = title_font
	ts.font_size = 84
	ts.font_color = CREAM
	ts.line_spacing = -10.0
	ts.shadow_color = Color("7a1014")
	ts.shadow_offset = Vector2(4, 4)
	ts.shadow_size = 0
	title.label_settings = ts
	title.position = Vector2(92, 108)
	_canvas.add_child(title)

	# Menu.
	var nav := VBoxContainer.new()
	nav.position = Vector2(96, 318)
	nav.add_theme_constant_override("separation", 2)
	_canvas.add_child(nav)
	for item: Array in ITEMS:
		var id: String = item[0]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var chip := Chip.new()
		chip.custom_minimum_size = Vector2(18, 18)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(chip)
		var b := Button.new()
		b.text = item[1]
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(240, 50)
		b.add_theme_font_override("font", head_font)
		b.add_theme_font_size_override("font_size", 34)
		for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(state, GOLD)
		var none := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			b.add_theme_stylebox_override(state, none)
		b.focus_entered.connect(_pick.bind(id))
		b.pressed.connect(_pick.bind(id))
		b.mouse_entered.connect(b.grab_focus)
		row.add_child(b)
		nav.add_child(row)
		_items[id] = b
		_chips[id] = chip

	# The panel for the picked item.
	var panel := PanelContainer.new()
	panel.position = Vector2(640, 176)
	panel.custom_minimum_size = Vector2(540, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.035, 0.047, 0.055, 0.9)
	box.border_color = LINE
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.content_margin_left = 36
	box.content_margin_right = 36
	box.content_margin_top = 32
	box.content_margin_bottom = 32
	panel.add_theme_stylebox_override("panel", box)
	_canvas.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	_panels["play"] = _play_panel()
	_panels["coop"] = _coop_panel()
	_panels["controls"] = _controls_panel()
	_panels["settings"] = _settings_panel()
	_panels["credits"] = _credits_panel()
	_panels["quit"] = _quit_panel()
	for id: String in _panels:
		stack.add_child(_panels[id])
	# The panel shrinks to whichever page is showing.
	for id: String in _panels:
		(_panels[id] as Control).visibility_changed.connect(func() -> void: panel.reset_size())

	# Footer.
	var version := _label("v%s" % ProjectSettings.get_setting("application/config/version", "0.0.0"),
			body_font, 13, Color("8f989d"))
	version.position = Vector2(96, 670)
	_canvas.add_child(version)
	var hints := _label("W / S  SELECT      ENTER  CONFIRM      ESC  BACK", body_font, 13, Color("8f989d"))
	hints.position = Vector2(1184 - 420, 670)
	hints.size = Vector2(420, 20)
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_canvas.add_child(hints)


func _page(heading: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 18)
	page.add_child(_label(heading, head_font, 28, CREAM))
	return page


func _play_panel() -> Control:
	var page := _page("SOLO · THE CASINO")
	page.add_child(_para("You wake up with a pistol, a knife and %d points. Earn more by putting zombies down, then spin the roulette table for a better gun. Hold out as long as you can." % Config.points_start))
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 12)
	cards.add_child(_card("START POINTS", str(Config.points_start), GOLD))
	cards.add_child(_card("ROULETTE SPIN", str(Config.mystery_box_cost), GOLD))
	cards.add_child(_card("BEST ROUND", str(GameSettings.best_round) if GameSettings.best_round > 0 else "—", CREAM))
	page.add_child(cards)
	var level := Control.new()
	level.custom_minimum_size = Vector2(468, 64)
	level.draw.connect(func() -> void:
		XpSummary.draw_level(level, Vector2(0, 32), level.size.x, GameSettings.total_xp))
	page.add_child(level)
	page.add_child(_button("START ROUND 1", _start_single))
	return page


func _coop_panel() -> Control:
	var page := _page("CO-OP · UP TO 4 PLAYERS")
	page.add_child(_para("One player hosts and the others join by IP. Over the internet, join with the host's Tailscale or ZeroTier address, or forward UDP port %d on the host's router." % Net.PORT))
	page.add_child(_button("HOST A GAME", _host))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_ip = LineEdit.new()
	_ip.text = GameSettings.last_ip
	_ip.placeholder_text = "Host's IP address"
	_ip.custom_minimum_size = Vector2(300, 48)
	_ip.add_theme_font_override("font", body_font)
	_ip.add_theme_font_size_override("font_size", 18)
	var field := StyleBoxFlat.new()
	field.bg_color = Color(0, 0, 0, 0.35)
	field.border_color = Color("4a5357")
	field.set_border_width_all(1)
	field.set_corner_radius_all(4)
	field.content_margin_left = 12
	_ip.add_theme_stylebox_override("normal", field)
	var focused := field.duplicate() as StyleBoxFlat
	focused.border_color = GOLD
	_ip.add_theme_stylebox_override("focus", focused)
	_ip.text_submitted.connect(func(_t: String) -> void: _join())
	row.add_child(_ip)
	row.add_child(_button("JOIN", _join, false))
	page.add_child(row)
	_coop_status = _label("", body_font, 14, MUTED)
	_coop_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coop_status.custom_minimum_size = Vector2(468, 0)
	page.add_child(_coop_status)
	return page


func _controls_panel() -> Control:
	var page := _page("CONTROLS")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 10)
	for k: Array in KEYS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.custom_minimum_size = Vector2(222, 0)
		var key := PanelContainer.new()
		var kb := StyleBoxFlat.new()
		kb.bg_color = Color(0, 0, 0, 0)
		kb.border_color = Color("4a5357")
		kb.set_border_width_all(1)
		kb.border_width_bottom = 3
		kb.set_corner_radius_all(4)
		kb.content_margin_left = 8
		kb.content_margin_right = 8
		kb.content_margin_top = 2
		kb.content_margin_bottom = 2
		key.add_theme_stylebox_override("panel", kb)
		key.custom_minimum_size = Vector2(54, 0)
		var kl := _label(k[0], body_font, 13, CREAM)
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key.add_child(kl)
		row.add_child(key)
		row.add_child(_label(k[1], body_font, 15, BODY))
		grid.add_child(row)
	page.add_child(grid)
	return page


func _settings_panel() -> Control:
	var page := _page("SETTINGS")
	page.add_child(_slider("Mouse sensitivity", 1, 10, 1, GameSettings.sensitivity, func(v: float) -> void:
		GameSettings.sensitivity = v))
	page.add_child(_slider("Field of view", 60, 110, 1, GameSettings.fov, func(v: float) -> void:
		GameSettings.fov = v))
	page.add_child(_choice("FPS limit", ["60", "90", "120", "None"], GameSettings.FPS_LIMITS.find(GameSettings.fps_limit), func(i: int) -> void:
		GameSettings.fps_limit = GameSettings.FPS_LIMITS[i]
		GameSettings.apply_fps_limit()))
	page.add_child(_choice("Graphics", ["Low", "Medium", "High"], GameSettings.quality, func(i: int) -> void:
		GameSettings.quality = i))
	page.add_child(_slider("Master volume", 0, 100, 1, GameSettings.volume, func(v: float) -> void:
		GameSettings.volume = v
		GameSettings.apply_volume()))
	return page


func _credits_panel() -> Control:
	var page := _page("CREDITS")
	page.add_child(_para("Snoopy0221 — game lead, zombies, points and the mystery box\nItzNimo — the player and the guns\nArcTicRaze — zombie bodies, lighting and fog", BODY))
	page.add_child(_label("Made with Godot and Blender.", body_font, 14, MUTED))
	return page


func _quit_panel() -> Control:
	var page := _page("LEAVE THE CASINO?")
	page.add_child(_para("The zombies will still be here when you get back."))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_button("QUIT", func() -> void: get_tree().quit()))
	row.add_child(_button("STAY", func() -> void: _items["play"].grab_focus(), false, true))
	page.add_child(row)
	return page


# --- Widgets -------------------------------------------------------------------------------

func _label(text: String, font: Font, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _spaced(font: Font, font_size: int, color: Color, spacing: float) -> LabelSettings:
	var s := LabelSettings.new()
	var f := FontVariation.new()
	f.base_font = font
	f.spacing_glyph = int(spacing)
	s.font = f
	s.font_size = font_size
	s.font_color = color
	return s


func _para(text: String, color := Color("b9c0c4")) -> Label:
	var l := _label(text, body_font, 16, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(468, 0)
	return l


func _card(caption: String, value: String, color: Color) -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = LINE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.add_child(_label(caption, body_font, 12, MUTED))
	v.add_child(_label(value, head_font, 26, color))
	card.add_child(v)
	return card


func _button(text: String, action: Callable, wide := true, outline := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 50)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_override("font", head_font)
	b.add_theme_font_size_override("font_size", 22 if wide else 20)
	b.add_theme_color_override("font_color", Color.WHITE if not outline else CREAM)
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(state, Color.WHITE)
	var base := StyleBoxFlat.new()
	base.bg_color = RED if not outline else Color(0, 0, 0, 0)
	if outline:
		base.border_color = Color("4a5357")
		base.set_border_width_all(1)
	base.set_corner_radius_all(4)
	base.content_margin_left = 32 if wide else 26
	base.content_margin_right = base.content_margin_left
	var hover := base.duplicate() as StyleBoxFlat
	hover.bg_color = RED.lightened(0.15) if not outline else Color(1, 1, 1, 0.06)
	var focus := hover.duplicate() as StyleBoxFlat
	focus.border_color = GOLD
	focus.set_border_width_all(2)
	focus.draw_center = false
	b.add_theme_stylebox_override("normal", base)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(action)
	return b


func _slider(caption: String, lo: float, hi: float, step: float, value: float, on_change: Callable) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	var name_label := _label(caption, body_font, 15, BODY)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var shown := _label(str(int(value)), body_font, 15, GOLD)
	head.add_child(shown)
	v.add_child(head)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(468, 24)
	var track := StyleBoxFlat.new()
	track.bg_color = Color("2b3236")
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = GOLD
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.value_changed.connect(func(x: float) -> void:
		shown.text = str(int(x))
		on_change.call(x))
	s.drag_ended.connect(func(_changed: bool) -> void: GameSettings.save())
	s.focus_exited.connect(GameSettings.save)
	v.add_child(s)
	return v


## A row of buttons of which one is on; `on_change` gets its number.
func _choice(caption: String, options: Array, at: int, on_change: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var name_label := _label(caption, body_font, 15, BODY)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var group := ButtonGroup.new()
	for i in options.size():
		var b := Button.new()
		b.text = options[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == at
		b.custom_minimum_size = Vector2(76, 32)
		b.add_theme_font_override("font", body_font)
		b.add_theme_font_size_override("font_size", 15)
		var off := StyleBoxFlat.new()
		off.bg_color = Color(0, 0, 0, 0.35)
		off.border_color = Color("4a5357")
		off.set_border_width_all(1)
		off.set_corner_radius_all(4)
		var on := off.duplicate() as StyleBoxFlat
		on.bg_color = GOLD
		on.border_color = GOLD
		var ring := off.duplicate() as StyleBoxFlat
		ring.draw_center = false
		ring.border_color = CREAM
		ring.set_border_width_all(2)
		b.add_theme_stylebox_override("normal", off)
		b.add_theme_stylebox_override("hover", off)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		b.add_theme_stylebox_override("focus", ring)
		b.add_theme_color_override("font_color", CREAM)
		b.add_theme_color_override("font_hover_color", GOLD)
		for state in ["font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(state, Color("14100a"))
		b.pressed.connect(func() -> void:
			on_change.call(i)
			GameSettings.save())
		row.add_child(b)
	return row


func _gradient_rect(rect: Rect2, vertical: bool, stops: Array) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(stops.map(func(s: Array) -> float: return s[0]))
	g.colors = PackedColorArray(stops.map(func(s: Array) -> Color: return s[1]))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256 if not vertical else 4
	tex.height = 4 if not vertical else 256
	tex.fill_to = Vector2(0, 1) if vertical else Vector2(1, 0)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.position = rect.position
	tr.size = rect.size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


## The menu marker: a red chip with a dashed cream edge.
class Chip extends Control:
	func _draw() -> void:
		var c := size / 2.0
		draw_circle(c, 7.0, Color("7a1014"))
		for i in 8:
			var a := TAU * i / 8.0
			draw_arc(c, 7.0, a, a + TAU / 16.0, 4, Color("ede6d6"), 4.0)


## The run-down casino front at night, behind everything.
class Backdrop extends Control:
	var menu: Node
	var _t := 0.0

	const WINDOWS := ["dark", "boarded", "lit", "dark", "broken", "boarded", "dark", "lit",
			"boarded", "dark", "broken", "dark", "boarded", "lit"]

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		# Sky to street.
		var sky := [[0.0, Color("060911")], [0.4, Color("0e1220")], [0.62, Color("241a1d")], [1.0, Color("0b0b0c")]]
		for i in sky.size() - 1:
			var y0: float = sky[i][0] * 720.0
			var y1: float = sky[i + 1][0] * 720.0
			draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(1280, y0), Vector2(1280, y1), Vector2(0, y1)]),
					PackedColorArray([sky[i][1], sky[i][1], sky[i + 1][1], sky[i + 1][1]]))
		# Moon.
		for r in [60.0, 44.0, 34.0]:
			draw_circle(Vector2(537, 47), r, Color(0.91, 0.89, 0.82, 0.05))
		draw_circle(Vector2(537, 47), 25, Color("d9d3c2"))
		draw_circle(Vector2(533, 44), 17, Color("f3efe2"))
		# The building, with its vertical seams.
		draw_rect(Rect2(0, 150, 1280, 470), Color("1c1814"))
		var x := 0.0
		while x < 1280.0:
			draw_rect(Rect2(x, 150, 3, 470), Color(0, 0, 0, 0.22))
			draw_rect(Rect2(x + 37, 150, 4, 470), Color(0, 0, 0, 0.12))
			x += 83.0
		draw_rect(Rect2(0, 150, 1280, 18), Color("2a231d"))
		draw_rect(Rect2(0, 166, 1280, 2), Color("120f0c"))
		# Upper windows: dark, boarded, broken, the odd one still lit.
		for i in WINDOWS.size():
			var r := Rect2(30 + i * 92, 192, 48, 64)
			draw_rect(r.grow(3), Color("2e261f"))
			match WINDOWS[i]:
				"lit":
					draw_rect(r.grow(12), Color(0.79, 0.54, 0.18, 0.08))
					draw_rect(r, Color("6b4a1e"))
					draw_rect(r.grow(-6), Color("8a6024"))
				"boarded":
					draw_rect(r, Color("2b1f14"))
					for j in 6:
						draw_rect(Rect2(r.position.x, r.position.y + 2 + j * 11, 48, 8), Color("4a3622"))
				"broken":
					draw_rect(r, Color("0c0e12"))
					draw_line(r.position + Vector2(6, 64), r.position + Vector2(48, 14), Color("3a434b"), 2.0)
					draw_line(r.position + Vector2(20, 64), r.position + Vector2(48, 36), Color("2a3036"), 1.5)
				_:
					draw_rect(r, Color("0c0e12"))
		# The marquee over the doors, bulbs top and bottom, a few dead.
		draw_rect(Rect2(0, 380, 1280, 30), Color(1.0, 0.7, 0.31, 0.05))
		draw_rect(Rect2(0, 318, 1280, 62), Color("2b1d13"))
		_bulbs(323.0, 0.0, 18.0, [3, 10, 17, 24, 31, 38, 45, 52, 59, 66])
		_bulbs(375.0, 9.0, 18.0, [1, 10, 19, 28, 37, 46, 55, 64])
		# The doors, light spilling out.
		for r in [70.0, 45.0, 25.0]:
			draw_rect(Rect2(540 - r, 404 - r * 0.4, 200 + r * 2, 206 + r * 0.4), Color(1.0, 0.67, 0.27, 0.035))
		draw_rect(Rect2(536, 400, 208, 214), Color("2a1f15"))
		draw_polygon(PackedVector2Array([Vector2(540, 404), Vector2(740, 404), Vector2(740, 610), Vector2(540, 610)]),
				PackedColorArray([Color("6b4a22"), Color("6b4a22"), Color("3a2914"), Color("3a2914")]))
		draw_rect(Rect2(638, 404, 4, 206), Color("2a1f15"))
		draw_rect(Rect2(560, 430, 64, 26), Color("24190f"))
		for j in 3:
			draw_rect(Rect2(560, 432 + j * 8, 64, 6), Color("4a3622"))
		# Wet, cracked pavement.
		draw_rect(Rect2(0, 610, 1280, 110), Color("111112"))
		draw_rect(Rect2(0, 610, 1280, 3), Color("2a2724"))
		_glow(Vector2(640, 650), Vector2(170, 20), Color(1.0, 0.69, 0.31), 0.32)
		_glow(Vector2(1010, 665), Vector2(150, 15), Color(1.0, 0.27, 0.35), 0.22)
		var crack := Color(0, 0, 0, 0.7)
		for line in [[210, 614, 236, 640, 228, 662, 262, 698, 270, 720], [236, 640, 290, 650],
				[820, 612, 806, 636, 842, 668, 836, 694], [1050, 616, 1090, 644, 1080, 680, 1120, 720]]:
			var pts := PackedVector2Array()
			for k in range(0, line.size(), 2):
				pts.append(Vector2(line[k], line[k + 1]))
			draw_polyline(pts, crack, 1.5)
		_sign()

	func _bulbs(y: float, start: float, gap: float, dead: Array) -> void:
		var i := 0
		var x := start + 5.0
		while x < 1280.0:
			if not dead.has(i):
				draw_circle(Vector2(x, y), 6.0, Color(1.0, 0.73, 0.29, 0.18))
				draw_circle(Vector2(x, y), 3.5, Color("ffb94a"))
				draw_circle(Vector2(x, y), 2.5, Color("ffe7a3"))
			i += 1
			x += gap

	func _glow(c: Vector2, radii: Vector2, color: Color, alpha: float) -> void:
		for k in 6:
			var s := 1.0 - k * 0.15
			var pts := PackedVector2Array()
			for j in 24:
				var a := TAU * j / 24.0
				pts.append(c + Vector2(cos(a) * radii.x * s, sin(a) * radii.y * s))
			draw_colored_polygon(pts, Color(color, alpha / 6.0))

	## "LAST CHANCE CASINO" in neon: the H burnt out, the S of CASINO flickering.
	func _sign() -> void:
		draw_rect(Rect2(610, 116, 6, 36), Color("2a231d"))
		draw_rect(Rect2(1200, 116, 6, 36), Color("2a231d"))
		var center := Vector2(910, 74)
		draw_set_transform(center, deg_to_rad(-1.2))
		var r := Rect2(-320, -44, 640, 88)
		draw_rect(r, Color("120d0d"))
		draw_rect(r, Color("3a2a1a"), false, 3.0)
		var i := 0
		var x := -308.0
		while x < 312.0:
			draw_circle(Vector2(x + 5, -35), 3.0, Color("ffb94a"))
			if i % 7 != 2:
				draw_circle(Vector2(x + 13, 35), 3.0, Color("ffb94a"))
			x += 16.0
			i += 1
		var font: Font = menu.title_font
		var size_px := 38
		var red := Color("ff4d5e")
		var gold := Color("ffc94d")
		var left := "LAST CHANCE"
		var right := "CASINO"
		var w_left := font.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		var w_right := font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		var pen := Vector2(-(w_left + 18.0 + w_right + 2.0 * (left.length() + right.length())) / 2.0, 14)
		var flicker := _flicker_on()
		for k in left.length():
			var dead := k == 6
			pen.x += _neon_char(font, pen, left[k], size_px, red, dead, k == 2 and not flicker)
		pen.x += 18.0
		for k in right.length():
			pen.x += _neon_char(font, pen, right[k], size_px, gold, false, k == 2 and not flicker)
		draw_set_transform(Vector2.ZERO)

	func _neon_char(font: Font, at: Vector2, ch: String, size_px: int, color: Color, dead: bool, dim: bool) -> float:
		var w := font.get_char_size(ch.unicode_at(0), size_px).x
		if dead:
			draw_char(font, at, ch, size_px, Color("3a1a1e"))
			return w
		var a := 0.25 if dim else 1.0
		for g in [[22, 0.05], [12, 0.12], [5, 0.3]]:
			draw_char_outline(font, at, ch, size_px, g[0], Color(color, g[1] * a))
		draw_char(font, at, ch, size_px, Color(color.lerp(Color.WHITE, 0.25), a))
		return w + 2.0

	## The mockup's 3.2 s flicker: off at 41-44%, 46-48% and 71-73%.
	func _flicker_on() -> bool:
		var p := fmod(_t, 3.2) / 3.2
		return not ((p >= 0.41 and p < 0.44) or (p >= 0.46 and p < 0.48) or (p >= 0.71 and p < 0.73))


## The roulette wheel turning slowly behind the menu, the ball rolling the other way.
class Wheel extends Control:
	var menu: Node
	var _turn := 0.0
	var _ball := 0.0
	var _t := 0.0

	## American order, clockwise from the top.
	const ORDER := ["0", "28", "9", "26", "30", "11", "7", "20", "32", "17", "5", "22", "34", "15", "3",
			"24", "36", "13", "1", "00", "27", "10", "25", "29", "12", "8", "19", "31", "18", "6", "21",
			"33", "16", "4", "23", "35", "14", "2"]

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		_turn += TAU * delta / 90.0
		_ball -= TAU * delta / 3.4
		queue_redraw()

	func _draw() -> void:
		var c := Vector2(360, 360)
		var gold := Color("b08a3a")
		for k in 5:
			draw_circle(c, 360.0 + 10 + k * 14, Color(0.91, 0.71, 0.3, 0.025))
		draw_circle(c, 360, Color("b08a3a"))
		draw_circle(c, 346, Color("5e4418"))
		draw_circle(c, 336, Color("23130a"))
		var step := TAU / 38.0
		for i in 38:
			var a0 := _turn + i * step
			var col := Color("146b33") if i == 0 or i == 19 else (Color("7a1014") if i % 2 == 0 else Color("141414"))
			_sector(c, 210, 300, a0, a0 + step, col)
		draw_arc(c, 300, 0, TAU, 128, gold, 4.0)
		# The pockets ring under the numbers: darker, split by gold frets.
		for k in 6:
			draw_arc(c, 262 - k * 4, 0, TAU, 128, Color(0, 0, 0, 0.12), 4.0)
		draw_arc(c, 266, 0, TAU, 128, Color("d4b060"), 2.0)
		for i in 38:
			var a := _turn + i * step
			draw_line(c + _dir(a) * 210, c + _dir(a) * 266, Color("d9b766"), 1.5)
			draw_line(c + _dir(a) * 266, c + _dir(a) * 298, Color(0.94, 0.9, 0.82, 0.55), 1.0)
		# Numbers, tops facing out.
		var font: Font = menu.number_font
		for i in 38:
			var a := _turn + (i + 0.5) * step
			draw_set_transform(c, a, Vector2(0.78, 1.0))
			draw_string(font, Vector2(-20, -276), ORDER[i], HORIZONTAL_ALIGNMENT_CENTER, 40, 18, Color("f6f1e4"))
		draw_set_transform(Vector2.ZERO)
		# The cone, its turret and the cross.
		draw_circle(c, 210, gold)
		draw_circle(c, 206, Color("3a2112"))
		for k in 5:
			draw_arc(c, 200 - k * 8, 0, TAU, 96, Color(0, 0, 0, 0.1), 8.0)
		for k in 2:
			var a := _turn + k * PI / 2.0
			var d := _dir(a)
			var n := Vector2(-d.y, d.x) * 5.0
			draw_colored_polygon(PackedVector2Array([c - d * 130 - n, c + d * 130 - n, c + d * 130 + n, c - d * 130 + n]), gold)
		draw_circle(c, 35, Color("d4a548"))
		draw_circle(c + Vector2(0, 6), 26, Color(0, 0, 0, 0.12))
		# The ball, hopping a little as it rolls.
		var hop := (sin(_t * PI / 0.45) * 0.5 + 0.5) * 7.0
		var bp := c + _dir(_ball) * (323.0 - hop)
		draw_circle(bp, 14, Color(1, 1, 1, 0.08))
		draw_circle(bp, 9, Color("d8d4cb"))
		draw_circle(bp - Vector2(2, 2), 6, Color("f4f1ea"))

	## Unit vector at angle `a` measured clockwise from the top.
	func _dir(a: float) -> Vector2:
		return Vector2(sin(a), -cos(a))

	func _sector(c: Vector2, r0: float, r1: float, a0: float, a1: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for k in 5:
			pts.append(c + _dir(lerpf(a0, a1, k / 4.0)) * r1)
		for k in 5:
			pts.append(c + _dir(lerpf(a1, a0, k / 4.0)) * r0)
		draw_colored_polygon(pts, col)
