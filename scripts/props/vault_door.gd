class_name VaultDoor
extends CasinoCabinet
## The vault's round door, and the lights beside it: one for each VaultButton on
## the map, red until its button is hit, then green. With all of them hit, the
## hand wheel spins, the bolts draw back and the door swings open for good.
##
## Its origin is the hinge, at the height of the door's middle. Shut, the door
## reaches along +X; the lounge is on the +Z side, where it swings to.
## In co-op the host counts the buttons (Net.press_vault_button).

const RADIUS := 2.1
const REACH := 2.15                ## hinge to the door's middle
const OPEN_ANGLE := deg_to_rad(108.0)
const UNLOCK_TIME := 1.6           ## seconds the wheel spins. As in tools/make_pack_sounds.gd
const SWING_TIME := 4.0            ## seconds to swing open. Same there
const PANEL := Vector3(5.45, 0.35, 0.33)   ## middle of the lights' plaque
const LIGHT_GAP := 0.27
const PROMPT_DISTANCE := 3.2

var _hit := {}                     ## indices of the buttons hit
var _t := -1.0                     ## seconds since the last button was hit, < 0 = locked
var _swing: AnimatableBody3D
var _wheels: Array[Node3D] = []
var _bolts: Array[Node3D] = []     ## each slides along its own Y
var _lamps: Array[StandardMaterial3D] = []
var _label: Label3D
var _sound: AudioStreamPlayer3D
var _prompt: HudPrompt


func _ready() -> void:
	add_to_group("vault_door")
	want_sounds(["vault_open"])
	_build_door()
	_build_lights.call_deferred()   # once every button on the map is in its group
	_sound = _speaker(Vector3(REACH, 0, 0.3))
	_prompt = HudPrompt.create(self)


func buttons() -> Array[Node]:
	return get_tree().get_nodes_in_group("vault_button")


func left() -> int:
	return buttons().size() - _hit.size()


func is_unlocked() -> bool:
	return _t >= 0.0


## The buttons hit so far, a bit each (for co-op).
func state() -> int:
	var bits := 0
	for i: int in _hit:
		bits |= 1 << i
	return bits


## Marks every button in `bits` as hit. Hitting one again does nothing.
func set_state(bits: int, quiet := false) -> void:
	var fresh: Array[VaultButton] = []
	for b: VaultButton in buttons():
		if bits & (1 << b.index) and not _hit.has(b.index):
			_hit[b.index] = true
			fresh.append(b)
	if fresh.is_empty():
		return
	for b in fresh:
		b.set_pressed(left(), quiet)
	_show_lights()
	if left() == 0 and _t < 0.0:
		_t = 0.0
		_play(_sound, "vault_open")


# --- How it's built --------------------------------------------------------------

func _build_door() -> void:
	_swing = AnimatableBody3D.new()
	_swing.collision_mask = 0
	add_child(_swing)
	var shape := CollisionShape3D.new()
	var round_shape := CylinderShape3D.new()
	round_shape.radius = RADIUS
	round_shape.height = 0.42
	shape.shape = round_shape
	shape.position.x = REACH
	shape.rotation.x = PI * 0.5
	_swing.add_child(shape)
	var steel := _mat(Color(0.5, 0.51, 0.55), 0.5, 0.35)
	var dark := _mat(Color(0.28, 0.28, 0.31), 0.5, 0.3)
	var chrome := _mat(Color(0.75, 0.75, 0.78), 0.35, 0.5)
	var brass := _mat(HudStyle.GOLD, 0.55, 0.35)
	var door := Node3D.new()
	door.position.x = REACH
	_swing.add_child(door)
	_disc(RADIUS, 0.28, -0.06, steel, door)
	_disc(RADIUS - 0.15, 0.12, 0.14, dark, door)
	for side: float in [-1.0, 1.0]:
		var face := 0.2 * side
		_disc(0.34, 0.1, face + 0.05 * side, brass, door)
		var wheel := Node3D.new()
		wheel.position.z = face + 0.14 * side
		door.add_child(wheel)
		_wheels.append(wheel)
		for i in 5:
			var a := TAU * i / 5.0
			var spoke := _box(Vector3(0.62, 0.05, 0.05), Vector3(cos(a), sin(a), 0) * 0.32, chrome, wheel)
			spoke.rotation.z = a
		var rim := TorusMesh.new()
		rim.inner_radius = 0.58
		rim.outer_radius = 0.66
		rim.rings = 32
		rim.ring_segments = 8
		rim.material = chrome
		var ring := MeshInstance3D.new()
		ring.mesh = rim
		ring.rotation.x = PI * 0.5
		wheel.add_child(ring)
		for i in 16:
			var a := TAU * i / 16.0
			var rivet := _cylinder(0.06, 0.05, Vector3(cos(a) * 1.7, sin(a) * 1.7, face + 0.02 * side), steel, door)
			rivet.rotation.x = PI * 0.5
	for i in 12:
		var a := TAU * i / 12.0
		var bolt := Node3D.new()
		bolt.rotation.z = a - PI * 0.5   # its Y points outwards
		door.add_child(bolt)
		_bolts.append(bolt)
		_cylinder(0.07, 0.3, Vector3(0, RADIUS - 0.05, -0.06), chrome, bolt)
	for y: float in [-0.7, 0.7]:   # hinge arms
		_box(Vector3(0.7, 0.24, 0.16), Vector3(0.3, y, 0.02), dark, _swing)


func _disc(radius: float, thick: float, z: float, m: Material, parent: Node) -> void:
	var disc := _cylinder(radius, thick, Vector3(0, 0, z), m, parent)
	(disc.mesh as CylinderMesh).radial_segments = 48
	disc.rotation.x = PI * 0.5


func _build_lights() -> void:
	var n := buttons().size()
	var gold := _mat(HudStyle.GOLD, 0.6, 0.3)
	var dark := _mat(Color("0b0708"), 0.6)
	var width := n * LIGHT_GAP + 0.2
	_box(Vector3(width + 0.08, 0.68, 0.05), PANEL, gold)
	_box(Vector3(width, 0.6, 0.06), PANEL + Vector3(0, 0, 0.01), dark)
	for i in n:
		var at := PANEL + Vector3((i - (n - 1) * 0.5) * LIGHT_GAP, -0.12, 0.05)
		var socket := _cylinder(0.1, 0.03, at, gold)
		socket.rotation.x = PI * 0.5
		var m := _mat(Color.BLACK, 0.3)
		m.emission_enabled = true
		var bulb := SphereMesh.new()
		bulb.radius = 0.075
		bulb.height = 0.15
		bulb.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = bulb
		mi.position = at + Vector3(0, 0, 0.02)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_lamps.append(m)
	_label = Label3D.new()
	_label.font = HudStyle.title_font()
	_label.font_size = 96
	_label.outline_size = 12
	_label.pixel_size = 0.0017
	_label.modulate = HudStyle.CREAM
	_label.position = PANEL + Vector3(0, 0.15, 0.05)
	add_child(_label)
	_show_lights()


## Green from the left, one for each button hit; red for each still to find.
func _show_lights() -> void:
	for i in _lamps.size():
		var c := VaultButton.GREEN if i < _hit.size() else VaultButton.RED
		_lamps[i].albedo_color = c.darkened(0.4)
		_lamps[i].emission = c
		_lamps[i].emission_energy_multiplier = 1.6 if i < _hit.size() else 0.9
	if _label:
		_label.text = "UNLOCKED" if left() == 0 else "LOCKED: %d LEFT" % left()


# --- Running it --------------------------------------------------------------------

func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var near := false
	if player and not is_unlocked() and player.is_alive():
		var to := to_global(Vector3(REACH, 0, 0)) - player.global_position
		near = absf(to.y) < 2.5 and Vector2(to.x, to.z).length() < PROMPT_DISTANCE
	_prompt.text = "Vault locked: %d hidden %s left" % [left(), "button" if left() == 1 else "buttons"] if near else ""


func _physics_process(delta: float) -> void:
	if _t < 0.0 or _t > UNLOCK_TIME + SWING_TIME:
		return
	_t += delta
	var turn := smoothstep(0.0, 1.0, _t / UNLOCK_TIME)
	for wheel in _wheels:
		wheel.rotation.z = -TAU * 1.5 * turn
	for bolt in _bolts:
		bolt.position = bolt.basis.y * -0.2 * smoothstep(0.5, 1.0, _t / UNLOCK_TIME)
	_swing.rotation.y = -OPEN_ANGLE * smoothstep(0.0, 1.0, (_t - UNLOCK_TIME) / SWING_TIME)
