class_name PackAPunch
extends CasinoCabinet
## The Pack-a-Punch, Black Ops style, as the casino's own gilding press. Stand
## by it with a gun in your hands and press E: it costs Config.pack_a_punch_cost,
## the gun leaves your hands and slides into the slot, the shutter comes down,
## the gears grind, and it comes back out as WeaponDef.upgrade. Press E again to
## take it, within Config.pack_a_punch_take_time: after that the machine keeps it.
##
## The front (where the player stands) is local +Z, its back against the wall.
## Each player upgrades their own gun (Player.hand_over_weapon / take_back_weapon);
## in co-op the others see and hear it work (show_other).

enum State { IDLE, INSERT, WORK, READY }

const USE_DISTANCE := 2.2          ## metres from its origin
const DENY_TIME := 1.6
## As in tools/make_pack_sounds.gd: change them together.
const INSERT_TIME := 0.9           ## seconds: the gun flies over and slides in
const WORK_TIME := 3.2             ## seconds behind the shutter
const OUT_TIME := 0.7              ## seconds for the upgraded gun to slide back out
const SINK_SHARE := 0.4            ## last share of the take time spent sliding back in
const SHOW_OTHER_TIME := 3.0       ## seconds a teammate's gun stays in view
const BACK := -0.6
const FRONT := 0.3
const WIDTH := 1.9
const SLOT := Rect2(-0.68, 0.98, 1.36, 0.46)   ## the opening: x, bottom, width, height
const SLOT_IN := Vector3(0, 1.2, -0.12)
const SLOT_OUT := Vector3(0, 1.27, 0.62)
const GUN_LENGTH := 1.05
const INK := Color("2a0510")       ## the cabinet: dark oxblood lacquer
const GLOW := Color("ff2a44")

var state := State.IDLE
var _mine := false                 ## it's this player's gun in there, not a teammate's
var _t := 0.0
var _clock := 0.0
var _bulbs_on := -1                ## what the bulbs show now, so they're only set when that changes
var _gun: WeaponDef                ## the gun as it went in
var _shown: Node3D
var _from := Vector3.ZERO          ## where it left the player's hands (local)
var _anchor: Node3D
var _shutter: MeshInstance3D
var _gears: Array[Node3D] = []
var _bulbs: Array[StandardMaterial3D] = []
var _slot_glow: StandardMaterial3D
var _light: OmniLight3D
var _sparks: CPUParticles3D
var _sound: AudioStreamPlayer3D
var _jingle: AudioStreamPlayer3D
var _prompt: HudPrompt
var _deny := ""
var _deny_t := 0.0


func _ready() -> void:
	add_to_group("pack_a_punch")
	want_sounds(["pack_work", "pack_ready", "perk_deny"])
	add_interact_key()
	_build_cabinet()
	_build_gears()
	_build_sign()
	_anchor = Node3D.new()
	add_child(_anchor)
	_light = OmniLight3D.new()
	_light.light_color = GLOW.lerp(Color("ffc070"), 0.45)
	_light.omni_range = 4.5
	_light.position = Vector3(0, 1.45, 1.1)
	add_child(_light)
	_build_sparks()
	_sound = _speaker(Vector3(0, 1.2, FRONT))
	_jingle = _speaker(Vector3(0, 1.2, FRONT))
	_prompt = HudPrompt.create(self)


# --- How it's built --------------------------------------------------------------

## Satin, not polished: you stand right in front of it, and the flashlight would
## burn a white spot over the slot.
func _gold() -> StandardMaterial3D:
	var m := _mat(HudStyle.GOLD, 0.65, 0.3)
	m.metallic_specular = 0.2
	return m


func _build_cabinet() -> void:
	var body := _mat(INK, 0.6)
	var dark := _mat(Color("0b0708"), 0.5)
	var gold := _gold()
	var steel := _mat(Color("6d6f76"), 0.6, 0.3)
	var depth := FRONT - BACK
	var mid := (FRONT + BACK) * 0.5
	var slot_top := SLOT.position.y + SLOT.size.y
	var side := (WIDTH - SLOT.size.x) * 0.5
	# A plinth, the lower and upper halves, and the sides: the slot is a real hole.
	_box(Vector3(WIDTH + 0.14, 0.1, depth + 0.1), Vector3(0, 0.05, mid), gold)
	_box(Vector3(WIDTH, SLOT.position.y - 0.1, depth), Vector3(0, (SLOT.position.y + 0.1) * 0.5, mid), body)
	_box(Vector3(WIDTH, 0.62, depth), Vector3(0, slot_top + 0.31, mid), body)
	for x: float in [-1.0, 1.0]:
		_box(Vector3(side, SLOT.size.y, depth), Vector3(x * (WIDTH - side) * 0.5, SLOT.get_center().y, mid), body)
		_box(Vector3(0.07, 1.96, 0.07), Vector3(x * (WIDTH * 0.5 - 0.03), 1.08, FRONT + 0.01), gold)
	_box(Vector3(SLOT.size.x, SLOT.size.y, 0.04), Vector3(0, SLOT.get_center().y, BACK + 0.08), dark)
	# The furnace light at the back of the slot, and the rollers the gun rides on.
	_slot_glow = _mat(Color("3a0a08"), 0.6)
	_slot_glow.emission_enabled = true
	_slot_glow.emission = Color("ff5a20")
	_box(Vector3(SLOT.size.x - 0.1, SLOT.size.y - 0.1, 0.02), Vector3(0, SLOT.get_center().y, BACK + 0.12), _slot_glow)
	for i in 4:
		var roller := _cylinder(0.028, SLOT.size.x - 0.04, Vector3(0, SLOT.position.y + 0.02, FRONT - 0.08 - i * 0.18), steel)
		roller.rotation.z = PI * 0.5
	# A gold frame round it, a shelf in front, and the shutter up inside the top.
	for y: float in [SLOT.position.y - 0.025, slot_top + 0.025]:
		_box(Vector3(SLOT.size.x + 0.12, 0.05, 0.06), Vector3(0, y, FRONT + 0.02), gold)
	for x: float in [-1.0, 1.0]:
		_box(Vector3(0.05, SLOT.size.y + 0.1, 0.06), Vector3(x * (SLOT.size.x * 0.5 + 0.03), SLOT.get_center().y, FRONT + 0.02), gold)
	_box(Vector3(SLOT.size.x, 0.03, 0.2), Vector3(0, SLOT.position.y - 0.05, FRONT + 0.1), steel)
	_shutter = _box(Vector3(SLOT.size.x, SLOT.size.y, 0.03), Vector3.ZERO, steel)
	for i in 5:
		_box(Vector3(SLOT.size.x - 0.04, 0.02, 0.02), Vector3(0, (i - 2) * 0.09, 0.02), dark, _shutter)
	_place_shutter(1.0)
	# The lower front: stepped deco panels, each with a suit.
	var suits := ["heart", "spade", "diamond", "club"]
	for i in 4:
		var x := (i - 1.5) * 0.42
		_box(Vector3(0.36, 0.62, 0.012), Vector3(x, 0.5, FRONT + 0.006), gold)
		_box(Vector3(0.32, 0.58, 0.012), Vector3(x, 0.5, FRONT + 0.014), body)
		var suit: String = suits[i]
		var badge := _picture(Vector2i(128, 128), func(c: Control) -> void:
			PerkCard._suit(c, suit, Vector2(64, 64), 100, HudStyle.GOLD))
		_panel(Vector2(0.22, 0.22), Vector3(x, 0.5, FRONT + 0.024), badge, 0.3, true)


## Two meshed gears on the face, above the slot, and a flywheel on the side.
func _build_gears() -> void:
	var gold := _gold()
	var steel := _mat(Color("6d6f76"), 0.6, 0.3)
	_gears.append(_gear(0.17, 14, Vector3(-0.19, 1.77, FRONT + 0.03), gold))
	_gears.append(_gear(0.17, 14, Vector3(0.19, 1.77, FRONT + 0.03), steel))
	_gears[1].rotation.z = PI / 14.0   # so the teeth mesh
	var wheel := _gear(0.36, 20, Vector3(WIDTH * 0.5 + 0.06, 1.1, -0.15), gold)
	wheel.rotation.y = PI * 0.5
	_gears.append(wheel)


func _gear(radius: float, teeth: int, at: Vector3, m: Material) -> Node3D:
	var gear := Node3D.new()
	gear.position = at
	add_child(gear)
	var disc := _cylinder(radius * 0.88, 0.05, Vector3.ZERO, m, gear)
	disc.rotation.x = PI * 0.5
	var hub := _cylinder(radius * 0.3, 0.09, Vector3.ZERO, _mat(Color("0b0708"), 0.4, 0.5), gear)
	hub.rotation.x = PI * 0.5
	for i in teeth:
		var a := TAU * i / teeth
		var tooth := _box(Vector3(radius * 0.17, radius * 0.24, 0.045), Vector3(sin(a), cos(a), 0) * radius * 0.96, m, gear)
		tooth.rotation.z = -a
	for i in 3:
		var a := TAU * i / 3.0
		var spoke := _box(Vector3(radius * 0.12, radius * 0.6, 0.06), Vector3(sin(a), cos(a), 0) * radius * 0.5, _mat(INK, 0.4), gear)
		spoke.rotation.z = -a
	return gear


func _build_sign() -> void:
	var gold := _gold()
	var body := _mat(Color("5a0d1c"), 0.5)
	var z := FRONT - 0.16
	_box(Vector3(2.06, 0.42, 0.3), Vector3(0, 2.27, z), gold)
	_box(Vector3(2.0, 0.36, 0.31), Vector3(0, 2.27, z), body)
	for i in 3:
		_box(Vector3(1.4 - i * 0.42, 0.08, 0.22 - i * 0.05), Vector3(0, 2.52 + i * 0.08, z), gold if i % 2 == 0 else body)
	var title := Label3D.new()
	title.text = "PACK-A-PUNCH"
	title.font = HudStyle.title_font()
	title.font_size = 120
	title.outline_size = 16
	title.outline_modulate = INK
	title.modulate = HudStyle.CREAM
	title.pixel_size = 0.0019
	title.position = Vector3(0, 2.27, z + 0.165)
	add_child(title)
	var spots: Array[Vector3] = []
	_ring(spots, Vector2(2.03, 0.39), Vector3(0, 2.27, z + 0.155), 0.1)
	_ring(spots, Vector2(SLOT.size.x + 0.2, SLOT.size.y + 0.2), Vector3(0, SLOT.get_center().y, FRONT + 0.03), 0.1)
	_bulbs = add_bulbs(spots)


func _build_sparks() -> void:
	var m := _mat(Color("ffb040"), 0.5)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bit := BoxMesh.new()
	bit.size = Vector3(0.008, 0.03, 0.008)
	bit.material = m
	_sparks = CPUParticles3D.new()
	_sparks.mesh = bit
	_sparks.emitting = false
	_sparks.amount = 40
	_sparks.lifetime = 0.55
	_sparks.randomness = 0.6
	_sparks.particle_flag_align_y = true
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_sparks.emission_box_extents = Vector3(SLOT.size.x * 0.45, 0.01, 0.01)
	_sparks.direction = Vector3(0, 0.4, 1)
	_sparks.spread = 50.0
	_sparks.initial_velocity_min = 1.0
	_sparks.initial_velocity_max = 2.8
	_sparks.position = Vector3(0, SLOT.position.y + 0.03, FRONT + 0.05)
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sparks)


# --- Running it --------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_deny_t -= delta
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if state != State.IDLE:
		_t += delta
		_advance(player)
	_animate(delta)
	var near := player != null and can_use(player)
	_prompt.text = _prompt_text(player) if near else ""
	if near and Input.is_action_just_pressed("interact"):
		use(player)


func _advance(player: Node3D) -> void:
	match state:
		State.INSERT:
			var over := smoothstep(0.0, 0.6, _t / INSERT_TIME)
			var into := smoothstep(0.6, 1.0, _t / INSERT_TIME)
			_anchor.position = _from.lerp(SLOT_OUT, over).lerp(SLOT_IN, into)
			if _t >= INSERT_TIME:
				_enter(State.WORK)
				_show(null, player)
		State.WORK:
			if _t >= WORK_TIME:
				_enter(State.READY)
				_show(_gun.upgrade, player)
				_play(_jingle, "pack_ready")
		State.READY:
			var out := smoothstep(0.0, 1.0, _t / OUT_TIME)
			var take := maxf(Config.pack_a_punch_take_time, 1.0) if _mine else SHOW_OTHER_TIME
			var sink := clampf((_t / take - (1.0 - SINK_SHARE)) / SINK_SHARE, 0.0, 1.0)
			_anchor.position = SLOT_IN.lerp(SLOT_OUT, out * (1.0 - sink * sink))
			_anchor.position.y += sin(_t * 2.2) * 0.02 * out * (1.0 - sink)
			if _t >= take:
				if _mine and player:
					player.lose_handed_over_weapon()
					_play(_sound, "perk_deny")
				_finish()


func _enter(next: State) -> void:
	state = next
	_t = 0.0


func _finish() -> void:
	_show(null, null)
	_mine = false
	_gun = null
	_enter(State.IDLE)


func _animate(delta: float) -> void:
	var working := state == State.WORK
	var step := int(_clock / BULB_STEP)
	var show := posmod(int(_clock / 0.07) if working else step, 3)   # which set is lit
	if state == State.READY:
		show = 3 + step % 2   # 3 = all of them, 4 = none
	if show != _bulbs_on:
		_bulbs_on = show
		for k in 3:
			_bulbs[k].emission_energy_multiplier = 2.2 if show == k or show == 3 else 0.15
	# The shutter: down as the work starts, up again as it ends.
	var open := 1.0
	if working:
		open = maxf(1.0 - _t / 0.12, clampf((_t - WORK_TIME + 0.2) / 0.2, 0.0, 1.0))
	_place_shutter(open)
	_sparks.emitting = working and _t > 0.3 and _t < WORK_TIME - 0.4
	var speed := 0.25
	if working:
		speed = 9.0 * smoothstep(0.0, 0.5, _t) * (1.0 - smoothstep(WORK_TIME - 0.5, WORK_TIME, _t)) + 0.25
	var turns := [speed, -speed, speed * 0.7]
	for i in _gears.size():
		_gears[i].rotate_object_local(Vector3.BACK, turns[i] * delta)
	var beat := 0.5 + 0.5 * sin(_clock * 23.0) * sin(_clock * 7.3)
	_slot_glow.emission_energy_multiplier = 0.5 + 0.15 * sin(_clock * 2.0) + (3.0 * beat if working else 0.0)
	var glow := 0.9 + 0.1 * sin(_clock * 2.1)
	if working:
		glow += 1.4 * beat
	elif state == State.READY:
		glow += 0.8
	_light.light_energy = glow


func _place_shutter(open: float) -> void:
	_shutter.position = Vector3(0, SLOT.get_center().y + (SLOT.size.y + 0.02) * open, FRONT - 0.06)


func _show(weapon: WeaponDef, player: Node3D) -> void:
	if _shown:
		_shown.queue_free()
		_shown = null
	if weapon == null:
		return
	_shown = GunDisplay.make(weapon, _anchor, GUN_LENGTH, player)
	if _shown and _gun and weapon == _gun.upgrade:
		PackCamo.apply(_shown, true)


## Close enough, on its floor, alive, facing it and with free hands.
func can_use(player: Node3D) -> bool:
	if not player.has_method("hand_over_weapon") or not player.is_alive() or player.is_taking_pill():
		return false
	var to := global_position - player.global_position
	if absf(to.y) > 1.5:
		return false
	to.y = 0.0
	var facing := -player.global_basis.z
	facing.y = 0.0
	return to.length() < USE_DISTANCE and facing.normalized().dot(to.normalized()) > 0.3


func use(player: Node3D) -> void:
	if _mine:
		if state == State.READY:
			player.take_back_weapon()
			_finish()
		return
	var weapon: WeaponDef = player.primary_weapon
	if weapon == null or weapon.upgrade == null or player.is_switching():
		return
	var points := Points.find(get_tree())
	if points == null or not points.spend(Config.pack_a_punch_cost, &"pack_a_punch"):
		_deny = "Not enough points"
		_deny_t = DENY_TIME
		_play(_sound, "perk_deny")
		return
	if player.hand_over_weapon() == null:
		points.add(Config.pack_a_punch_cost, &"pack_a_punch_refund")
		return
	_mine = true
	var eyes: Node3D = player.camera
	_start(weapon, to_local(eyes.global_transform * Vector3(0.1, -0.2, -0.55)), player)
	Net.send_pack(weapon)


## Co-op: a teammate's gun goes through. If this player's own is in there, that's
## what they see instead.
func show_other(weapon: WeaponDef) -> void:
	if not _mine:
		_start(weapon, SLOT_OUT + Vector3(0, 0, 0.5), get_tree().get_first_node_in_group("player") as Node3D)


func _start(weapon: WeaponDef, from: Vector3, player: Node3D) -> void:
	_gun = weapon
	_from = from
	_anchor.position = from
	_enter(State.INSERT)
	_show(weapon, player)
	_play(_sound, "pack_work")


func _prompt_text(player: Node3D) -> String:
	if _mine:
		if state != State.READY:
			return ""
		var swap := ""
		if player.carried.size() >= Config.gun_slots and player.primary_weapon != null:
			swap = " (drops %s)" % player.primary_weapon.display_name
		return "Press E for %s%s" % [_gun.upgrade.display_name, swap]
	if _deny_t > 0.0:
		return _deny
	var weapon: WeaponDef = player.primary_weapon
	if weapon == null:
		return ""
	if weapon.upgrade == null:
		return "%s is already Pack-a-Punched" % weapon.display_name
	return "Press E to Pack-a-Punch the %s [Cost: %d]" % [weapon.display_name, Config.pack_a_punch_cost]
