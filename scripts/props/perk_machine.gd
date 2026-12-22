class_name PerkMachine
extends Node3D
## A perk machine: a tall casino cabinet in the perk's colour, with its playing
## card lit up in the window, a marquee sign with running bulbs, three reels of
## card suits and a lever. Stand by it and press E: it costs Config.perk_costs,
## the lever drops, the reels spin and land on the perk's suit, and you take a
## pill (Player.take_pill); the perk starts when you swallow it. The front
## (where the player stands) is local +Z, its back is against the wall at -Z.
##
## Each player buys their own (PlayerPerks); in co-op only the show is shared (spin).
## Like the mystery box it's outside the navigation region, against a wall.

const USE_DISTANCE := 1.9          ## metres from its origin
const DENY_TIME := 1.6
const BACK := -0.6                 ## z of the cabinet's back
const FRONT := 0.08                ## z of its front
const WIDTH := 0.96
const CARD_HEIGHT := 0.7
const CARD_AT := 1.67              ## height of the card's middle
const REEL_AT := 1.08              ## height of the reels' middle
const REEL_RADIUS := 0.17
const REEL_WIDTH := 0.19
const FACES := 8                   ## suits round each reel
const TILE := 176                  ## pixels tall for each suit on the strip (256 wide), as the faces are
const SUITS := ["heart", "spade", "club", "diamond"]
const SPIN_TIMES := [0.9, 1.25, 1.6]   ## when each reel stops
const LEVER_TIME := 0.8
const BULB_STEP := 0.16            ## seconds per step of the running lights
const SOUNDS := "res://assets/audio/"   ## made by tools/make_perk_sounds.gd, timed to SPIN_TIMES and LEVER_TIME
const SOUND_NEAR := 3.5            ## metres: full volume here, half as loud each time that doubles
const SOUND_RANGE := 30.0          ## metres: silent past this

@export var perk := &"full_house"

var _light: OmniLight3D
var _sound: AudioStreamPlayer3D
var _jingle: AudioStreamPlayer3D   ## its own, or it would cut off the last reel
var _prompt: HudPrompt
var _reels: Array[Node3D] = []
var _lever: Node3D
var _bulbs: Array[StandardMaterial3D] = []   ## three sets, lit in turn
var _spin := -1.0                  ## seconds since the lever was pulled, < 0 = still
var _deny := ""
var _deny_t := 0.0
var _clock := 0.0
var _info: Dictionary


func _ready() -> void:
	add_to_group("perk_machine")
	if not InputMap.has_action("interact"):
		InputMap.add_action("interact")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		InputMap.action_add_event("interact", key)
	_info = PerkCard.PERKS[perk]
	_build_cabinet()
	_build_reels()
	_build_lever()
	_build_sign()
	_light = OmniLight3D.new()
	_light.light_color = _info.glow
	_light.omni_range = 3.4
	_light.position = Vector3(0, 1.2, 1.2)
	add_child(_light)
	_sound = _speaker()
	_jingle = _speaker()
	_prompt = HudPrompt.create(self)


# --- How it's built --------------------------------------------------------------

func _build_cabinet() -> void:
	var body := _mat(_info.ink, 0.35, 0.1)
	var dark := _mat(Color("0b0708"), 0.5)
	var gold := _mat(HudStyle.GOLD, 0.3, 0.75)
	var depth := FRONT - BACK
	var mid := (FRONT + BACK) * 0.5
	_box(Vector3(WIDTH + 0.1, 0.1, depth + 0.08), Vector3(0, 0.05, mid), gold)
	_box(Vector3(WIDTH, 2.0, depth), Vector3(0, 1.1, mid), body)
	# Gold columns up the front corners, and bands across.
	for x: float in [-1.0, 1.0]:
		_box(Vector3(0.05, 1.98, 0.05), Vector3(x * (WIDTH * 0.5 - 0.02), 1.1, FRONT + 0.01), gold)
	for y: float in [0.76, 1.27, 2.09]:
		_box(Vector3(WIDTH + 0.03, 0.035, 0.07), Vector3(0, y, FRONT + 0.01), gold)
	# The lower door: a stepped deco panel with the perk's suit, and the tray.
	for i in 3:
		_box(Vector3(0.7 - i * 0.12, 0.3 + i * 0.05, 0.012), Vector3(0, 0.55, FRONT + 0.006 + i * 0.01),
				gold if i % 2 == 0 else body)
	var badge := _picture(Vector2i(256, 256), func(c: Control) -> void:
		PerkCard._suit(c, _info.suit, Vector2(128, 128), 200, HudStyle.CREAM))
	_panel(Vector2(0.27, 0.27), Vector3(0, 0.55, FRONT + 0.034), badge, 0.25, true)
	_box(Vector3(0.56, 0.17, 0.02), Vector3(0, 0.23, FRONT + 0.005), dark)
	_box(Vector3(0.64, 0.035, 0.17), Vector3(0, 0.135, FRONT + 0.08), gold)
	_box(Vector3(0.64, 0.05, 0.02), Vector3(0, 0.17, FRONT + 0.155), gold)
	# The window with the card.
	_box(Vector3(0.76, 0.76, 0.02), Vector3(0, CARD_AT, FRONT + 0.004), dark)
	var card := _picture(Vector2i(roundi(1024 * PerkCard.ASPECT), 1024), func(c: Control) -> void:
		PerkCard.draw_face(c, perk, Vector2(512 * PerkCard.ASPECT, 512), 980))
	_panel(Vector2(CARD_HEIGHT * PerkCard.ASPECT, CARD_HEIGHT), Vector3(0, CARD_AT, FRONT + 0.03), card, 0.3, true)


func _build_reels() -> void:
	var dark := _mat(Color("0b0708"), 0.5)
	var gold := _mat(HudStyle.GOLD, 0.3, 0.75)
	_box(Vector3(0.76, 0.27, 0.02), Vector3(0, REEL_AT - 0.06, FRONT + 0.004), dark)
	var strip := _picture(Vector2i(256, TILE * FACES), _draw_strip)
	var paper := _lit(strip, 0.18)
	for i in 3:
		var reel := MeshInstance3D.new()
		reel.mesh = _reel_mesh()
		reel.material_override = paper
		reel.position = Vector3((i - 1) * (REEL_WIDTH + 0.035), REEL_AT - 0.06, FRONT - 0.115)
		reel.rotation.x = _landed()
		add_child(reel)
		_reels.append(reel)
	for i in 4:
		_box(Vector3(0.022, 0.25, 0.05), Vector3((i - 1.5) * (REEL_WIDTH + 0.035), REEL_AT - 0.06, FRONT + 0.05), gold)
	for y: float in [-0.125, 0.125]:
		_box(Vector3(0.7, 0.022, 0.05), Vector3(0, REEL_AT - 0.06 + y, FRONT + 0.05), gold)


## An eight-sided drum lying along X, one suit to a side.
func _reel_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := REEL_WIDTH * 0.5
	for i in FACES:
		var a := TAU * (i - 0.5) / FACES
		var b := TAU * (i + 0.5) / FACES
		var low := Vector3(0, sin(a), cos(a)) * REEL_RADIUS
		var high := Vector3(0, sin(b), cos(b)) * REEL_RADIUS
		var left := Vector3(-half, 0, 0)
		var right := Vector3(half, 0, 0)
		var v0 := float(i + 1) / FACES
		var v1 := float(i) / FACES
		st.set_normal((low + high).normalized())
		for p: Array in [[low + left, Vector2(0, v0)], [high + left, Vector2(0, v1)], [low + right, Vector2(1, v0)],
				[low + right, Vector2(1, v0)], [high + left, Vector2(0, v1)], [high + right, Vector2(1, v1)]]:
			st.set_uv(p[1])
			st.add_vertex(p[0])
	return st.commit()


func _draw_strip(c: Control) -> void:
	c.draw_rect(Rect2(0, 0, 256, TILE * FACES), HudStyle.CREAM)
	for i in FACES:
		var suit: String = SUITS[i % SUITS.size()]
		var ink := HudStyle.INK
		for id: StringName in PerkCard.PERKS:
			if PerkCard.PERKS[id].suit == suit:
				ink = PerkCard.PERKS[id].ink
		PerkCard._suit(c, suit, Vector2(128, TILE * (i + 0.5)), 138, ink)
		c.draw_line(Vector2(0, TILE * i), Vector2(256, TILE * i), HudStyle.GOLD_DARK, 5.0)


## The turn that puts this perk's suit at the front.
func _landed() -> float:
	return TAU * SUITS.find(_info.suit) / FACES


func _build_lever() -> void:
	var gold := _mat(HudStyle.GOLD, 0.25, 0.8)
	var hub := _cylinder(0.075, 0.09, Vector3(WIDTH * 0.5 + 0.03, 1.0, -0.12), gold)
	hub.rotation.z = PI * 0.5
	_lever = Node3D.new()
	_lever.position = Vector3(WIDTH * 0.5 + 0.09, 1.0, -0.12)
	add_child(_lever)
	_cylinder(0.018, 0.42, Vector3(0, 0.21, 0), gold, _lever)
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.062
	sphere.height = 0.124
	sphere.material = _mat(_info.glow, 0.2)
	ball.mesh = sphere
	ball.position.y = 0.45
	_lever.add_child(ball)


## The marquee on top: a stepped art-deco crown with the perk's name, and
## bulbs that run round it and round the card window.
func _build_sign() -> void:
	var gold := _mat(HudStyle.GOLD, 0.3, 0.75)
	var body := _mat(_info.felt, 0.5)
	var z := FRONT - 0.16
	_box(Vector3(1.16, 0.36, 0.3), Vector3(0, 2.29, z), gold)
	_box(Vector3(1.1, 0.3, 0.31), Vector3(0, 2.29, z), body)
	for i in 3:
		_box(Vector3(0.78 - i * 0.24, 0.07, 0.22 - i * 0.05), Vector3(0, 2.505 + i * 0.07, z), gold if i % 2 == 0 else body)
	var title := Label3D.new()
	title.text = _info.name
	title.font = HudStyle.title_font()
	title.font_size = 96
	title.outline_size = 14
	title.outline_modulate = _info.ink
	title.modulate = HudStyle.CREAM
	title.pixel_size = 0.0017
	title.position = Vector3(0, 2.29, z + 0.165)
	add_child(title)

	var spots: Array[Vector3] = []
	_ring(spots, Vector2(1.13, 0.33), Vector3(0, 2.29, z + 0.155), 0.09)
	_ring(spots, Vector2(0.69, 0.79), Vector3(0, CARD_AT, FRONT + 0.03), 0.09)
	var glass := SphereMesh.new()
	glass.radius = 0.017
	glass.height = 0.034
	glass.radial_segments = 10
	glass.rings = 5
	for k in 3:
		var m := _mat(Color("b98a3a"), 0.3)
		m.emission_enabled = true
		m.emission = Color("ffd98a")
		_bulbs.append(m)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = glass
		var mine := range(k, spots.size(), 3)
		mm.instance_count = mine.size()
		for j in mine.size():
			mm.set_instance_transform(j, Transform3D(Basis.IDENTITY, spots[mine[j]]))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Points evenly round a rectangle, in order, about `gap` apart.
func _ring(into: Array[Vector3], size: Vector2, at: Vector3, gap: float) -> void:
	var around := (size.x + size.y) * 2.0
	var n := roundi(around / gap / 3.0) * 3   # so the lights run on without a hitch
	for i in n:
		var d := around * i / n
		var p := Vector2(d, 0)
		if d > size.x * 2.0 + size.y:
			p = Vector2(0, around - d)
		elif d > size.x + size.y:
			p = Vector2(size.x * 2.0 + size.y - d, size.y)
		elif d > size.x:
			p = Vector2(size.x, d - size.x)
		into.append(at + Vector3(p.x - size.x * 0.5, size.y * 0.5 - p.y, 0))


func _mat(color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _box(size: Vector3, at: Vector3, m: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	add_child(mi)


func _cylinder(radius: float, length: float, at: Vector3, m: Material, parent: Node = self) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 20
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)
	return mi


## Something drawn once with the HUD's code, as a texture.
func _picture(size: Vector2i, draw_fn: Callable) -> Texture2D:
	var view := SubViewport.new()
	view.size = size
	view.transparent_bg = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var c := Control.new()
	c.draw.connect(draw_fn.bind(c))
	view.add_child(c)
	return view.get_texture()


## Printed paper with a light behind it: toned down, or the flashlight burns it out.
func _lit(texture: Texture2D, glow: float) -> StandardMaterial3D:
	var m := _mat(Color(0.55, 0.53, 0.5), 0.7)
	m.albedo_texture = texture
	m.emission_enabled = true
	m.emission_texture = texture
	m.emission_energy_multiplier = glow
	return m


func _panel(size: Vector2, at: Vector3, texture: Texture2D, glow: float, see_through := false) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	var m := _lit(texture, glow)
	if see_through:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	quad.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.position = at
	add_child(mi)


# --- Running it --------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_animate(delta)
	_deny_t -= delta
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var near := player != null and can_use(player)
	_prompt.text = _prompt_text(player) if near else ""
	if near and Input.is_action_just_pressed("interact"):
		use(player)


## The running lights (all flashing on a win), the lever, and the reels, which
## stop one after another on the perk's suit.
func _animate(delta: float) -> void:
	var busy := _spin >= 0.0
	var step := int(_clock / BULB_STEP)
	var won: bool = busy and _spin > SPIN_TIMES[2]
	for k in 3:
		var lit := step % 2 == 0 if won else posmod(step, 3) == k
		_bulbs[k].emission_energy_multiplier = 2.2 if lit else 0.15
	_light.light_energy = 0.8 + 0.08 * sin(_clock * 2.1) + (0.7 if won and step % 2 == 0 else 0.0)
	if not busy:
		return
	var before := _spin
	_spin += delta
	if before <= SPIN_TIMES[2] and _spin > SPIN_TIMES[2]:
		_play(_jingle, "perk_win_" + perk)
	_lever.rotation.x = 1.9 * sin(clampf(_spin / LEVER_TIME, 0.0, 1.0) * PI)
	for i in 3:
		var left := 1.0 - clampf(_spin / SPIN_TIMES[i], 0.0, 1.0)
		# Whole turns still to go, easing off, so it always ends on the suit.
		_reels[i].rotation.x = _landed() - TAU * (3 + i) * left * (0.6 + 0.4 * left)
	if _spin > SPIN_TIMES[2] + 1.4:
		_spin = -1.0


func cost() -> int:
	return Config.perk_costs.get(perk, 2000)


## Close enough, on its floor, alive, facing it and with free hands.
func can_use(player: Node3D) -> bool:
	if not player.has_method("take_pill") or not player.is_alive() or player.is_taking_pill():
		return false
	var to := global_position - player.global_position
	if absf(to.y) > 1.5:
		return false
	to.y = 0.0
	var facing := -player.global_basis.z
	facing.y = 0.0
	return to.length() < USE_DISTANCE and facing.normalized().dot(to.normalized()) > 0.3


func use(player: Node3D) -> void:
	if player.perks.has(perk) or player.is_taking_pill():
		return
	var points := Points.find(get_tree())
	if points == null or not points.spend(cost(), &"perk"):
		_deny = "Not enough points"
		_deny_t = DENY_TIME
		_play(_sound, "perk_deny")
		return
	if not player.take_pill(perk, cost()):
		points.add(cost(), &"perk_refund")
		return
	spin()
	Net.send_perk_spin(perk)


## The lever, the reels and their sounds. In co-op everyone sees and hears it.
func spin() -> void:
	_spin = 0.0
	_play(_sound, "perk_spin")


func _speaker() -> AudioStreamPlayer3D:
	var s := AudioStreamPlayer3D.new()
	s.unit_size = SOUND_NEAR
	s.max_distance = SOUND_RANGE
	s.position = Vector3(0, 1.2, FRONT)
	add_child(s)
	return s


func _play(speaker: AudioStreamPlayer3D, sound: String) -> void:
	speaker.stream = load(SOUNDS + sound + ".wav")
	speaker.play()


func _prompt_text(player: Node3D) -> String:
	var info: Dictionary = PerkCard.PERKS[perk]
	var title := (info.name as String).capitalize()
	if player.perks.has(perk):
		return "You already have %s" % title
	if _deny_t > 0.0:
		return _deny
	return "Press E to take %s: %s [Cost: %d]" % [title, (info.effect as String).to_lower(), cost()]
