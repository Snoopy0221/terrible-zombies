class_name VaultButton
extends CasinoCabinet
## One of the hidden buttons that unlock the vault (VaultDoor). Press E at it, or
## shoot, stab or blast it. Red and pulsing until it's hit, then green for good.
## Its back is on the wall at local z = 0; the player stands on the +Z side.

const USE_DISTANCE := 1.9          ## metres
const RED := Color("ff2418")
const GREEN := Color("30ff60")
const CAP_OUT := 0.075             ## z of the cap, sticking out / pushed in
const CAP_IN := 0.045
const MESSAGE_TIME := 3.0

@export var index := 0             ## which one (0, 1, 2...), the same on every machine in co-op

var pressed := false
var _cap: MeshInstance3D
var _cap_mat: StandardMaterial3D
var _light: OmniLight3D
var _sound: AudioStreamPlayer3D
var _prompt: HudPrompt
var _clock := 0.0
var _glow := -1.0                  ## how bright it's lit now
var _message_t := 0.0


func _ready() -> void:
	add_to_group("vault_button")
	want_sounds(["vault_button"])
	add_interact_key()
	var gold := _mat(HudStyle.GOLD, 0.6, 0.3)
	var dark := _mat(Color("0b0708"), 0.5)
	_box(Vector3(0.32, 0.32, 0.02), Vector3(0, 0, 0.01), gold)
	_box(Vector3(0.28, 0.28, 0.02), Vector3(0, 0, 0.02), dark)
	for x: float in [-0.12, 0.12]:
		for y: float in [-0.12, 0.12]:
			_disc(0.012, 0.012, Vector3(x, y, 0.035), gold)
	_disc(0.105, 0.04, Vector3(0, 0, 0.045), gold)
	_cap_mat = _mat(RED, 0.35)
	_cap_mat.emission_enabled = true
	_cap = _disc(0.08, 0.06, Vector3(0, 0, CAP_OUT), _cap_mat)
	_light = OmniLight3D.new()
	_light.omni_range = 1.6
	_light.position.z = 0.35
	add_child(_light)
	_sound = _speaker(Vector3(0, 0, 0.1))
	_prompt = HudPrompt.create(self)
	_color(RED)


func _disc(radius: float, thick: float, at: Vector3, m: Material) -> MeshInstance3D:
	var disc := _cylinder(radius, thick, at, m)
	disc.rotation.x = PI * 0.5
	return disc


func _color(c: Color) -> void:
	_cap_mat.albedo_color = c.darkened(0.4)
	_cap_mat.emission = c
	_light.light_color = c


func _process(delta: float) -> void:
	_clock += delta
	_message_t -= delta
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var glow := 1.0 if pressed else 0.55 + 0.45 * sin(_clock * 3.0)
	if glow != _glow:
		_glow = glow
		_cap_mat.emission_energy_multiplier = 0.4 + 1.2 * glow
		_light.light_energy = 0.15 + 0.35 * glow
	var cap_z := CAP_IN if pressed else CAP_OUT
	if not is_equal_approx(_cap.position.z, cap_z):
		_cap.position.z = move_toward(_cap.position.z, cap_z, delta * 0.4)
	var near := not pressed and player != null and can_use(player)
	if near and Input.is_action_just_pressed("interact"):
		hit()
		near = not pressed
	if near:
		_prompt.text = "Press E to push the button"
	elif _message_t <= 0.0:
		_prompt.text = ""


## Close enough, on its floor, alive, facing it and with free hands.
func can_use(player: Node3D) -> bool:
	if not player.has_method("is_alive") or not player.is_alive() or player.is_taking_pill():
		return false
	var to := global_position - player.global_position
	if to.y < 0.0 or to.y > 2.5:
		return false
	to.y = 0.0
	var facing := -player.global_basis.z
	facing.y = 0.0
	return to.length() < USE_DISTANCE and facing.normalized().dot(to.normalized()) > 0.3


## Combat.apply_hit: bullets, the knife and blasts all count.
func take_hit(_hit: Hit) -> void:
	hit()


func hit() -> void:
	if not pressed:
		Net.press_vault_button(index)


## It's been hit, by anyone (VaultDoor calls this). `quiet`: it was hit before this player joined.
func set_pressed(left: int, quiet: bool) -> void:
	pressed = true
	_color(GREEN)
	if quiet:
		return
	_play(_sound, "vault_button")
	_prompt.text = "Vault unlocked" if left == 0 else "Vault: %d %s left" % [left, "button" if left == 1 else "buttons"]
	_message_t = MESSAGE_TIME
