class_name Jackpots
extends Node
## Sound bait: runs every SlotMachine's jackpots. One machine rings at a time.
##  - A player facing a machine presses E and pays Config.slot_bait_cost to rig
##    it, drawing the zombies away from everyone.
##  - During a round one goes off by itself now and then, somewhere near.
## In co-op the host decides; Net tells the others, and guests ask it.
## One per scene, added by the first slot machine (ensure()).

const GROUP := "jackpots"
const USE_DISTANCE := 1.7      ## metres from the machine's middle
const DENY_TIME := 1.6

var _ringing: SlotMachine
var _next_random := 0.0        # seconds of round time until one goes off by itself
var _deny := ""
var _deny_t := 0.0
var _prompt: Label


static func ensure(from: Node) -> void:
	var scene := from.get_tree().current_scene
	if scene == null or from.get_tree().get_first_node_in_group(GROUP) != null:
		return
	var node := Jackpots.new()
	node.name = "Jackpots"
	node.add_to_group(GROUP)   # now, so the next machine sees it
	scene.add_child.call_deferred(node)


func _ready() -> void:
	_next_random = _random_gap()
	if not InputMap.has_action("interact"):
		InputMap.add_action("interact")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		InputMap.action_add_event("interact", key)
	_build_prompt()


func ringing() -> SlotMachine:
	return _ringing if is_instance_valid(_ringing) and _ringing.is_ringing() else null


## Every machine, in scene order: the same index on every computer.
func machines() -> Array[Node]:
	return get_tree().get_nodes_in_group(SlotMachine.GROUP)


## Offline or host: sets a machine off for everyone. False if it can't ring now.
func start(index: int) -> bool:
	var all := machines()
	if index < 0 or index >= all.size() or ringing() != null \
			or not (all[index] as SlotMachine).is_ready_to_ring():
		return false
	play(index, Config.slot_bait_time)
	Net.send_jackpot(index, Config.slot_bait_time)
	return true


## Rings a machine on this computer only (guests: the host said so).
func play(index: int, seconds: float) -> void:
	var all := machines()
	if index < 0 or index >= all.size():
		return
	if ringing():
		_ringing.stop()
	_ringing = all[index]
	_ringing.ring(seconds)


func _physics_process(delta: float) -> void:
	if Net.is_client() or RoundManager.alive_count() == 0 or ringing():
		return
	_next_random -= delta
	if _next_random <= 0.0:
		_next_random = _random_gap()
		_ring_random()


func _random_gap() -> float:
	return randf_range(Config.slot_bait_random_min, Config.slot_bait_random_max)


## A machine near enough to a player to hear well, but not right beside anyone.
func _ring_random() -> void:
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return
	var all := machines()
	var choices: Array[int] = []
	for i in all.size():
		var m: SlotMachine = all[i]
		if not m.is_ready_to_ring():
			continue
		var nearest := INF
		for p: Node3D in players:
			nearest = minf(nearest, p.global_position.distance_to(m.global_position))
		if nearest >= Config.slot_bait_random_near and nearest <= Config.slot_bait_random_far:
			choices.append(i)
	if not choices.is_empty():
		start(choices.pick_random())


func _process(delta: float) -> void:
	_deny_t -= delta
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var index := _machine_in_front(player)
	var text := ""
	if index >= 0:
		var m: SlotMachine = machines()[index]
		if Input.is_action_just_pressed("interact"):
			_use(index)
		if _deny_t > 0.0:
			text = _deny
		elif ringing() == null and m.is_ready_to_ring():
			text = "Press E to rig the jackpot [Cost: %d]" % Config.slot_bait_cost
	_prompt.text = text
	_prompt.visible = text != ""


func _use(index: int) -> void:
	if ringing():
		_say_no("One is already ringing")
		return
	if not (machines()[index] as SlotMachine).is_ready_to_ring():
		_say_no("This one is empty for now")
		return
	var points := Points.find(get_tree())
	if points == null or not points.spend(Config.slot_bait_cost, &"slot_bait"):
		_say_no("Not enough points")
		return
	if Net.is_client():
		Net.request_jackpot(index)   # the host rings it, or gives the points back
	else:
		start(index)


func _say_no(text: String) -> void:
	_deny = text
	_deny_t = DENY_TIME


## The nearest upright machine the player is standing in front of and facing (-1: none).
func _machine_in_front(player: Node3D) -> int:
	if player == null or (player.has_method("is_alive") and not player.is_alive()):
		return -1
	var box := get_tree().get_first_node_in_group("mystery_box") as MysteryBox
	if box and box._can_use(player):
		return -1   # E is for the box here
	var facing := -player.global_transform.basis.z
	var best := -1
	var best_d := USE_DISTANCE
	var all := machines()
	for i in all.size():
		var m: SlotMachine = all[i]
		var to := m.global_position - player.global_position
		if absf(to.y) > 1.5:
			continue
		to.y = 0.0
		var d := to.length()
		if d >= best_d or not m.is_upright() or facing.dot(to) < 0.6 * d \
				or m.global_transform.basis.z.dot(to) > 0.0:   # behind it
			continue
		best = i
		best_d = d
	return best


func _build_prompt() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_prompt = Label.new()
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_left = -400.0
	_prompt.offset_right = 400.0
	_prompt.offset_top = -190.0
	_prompt.offset_bottom = -150.0
	var settings := LabelSettings.new()
	settings.font_size = 24
	settings.outline_size = 6
	settings.outline_color = Color(0, 0, 0, 0.85)
	_prompt.label_settings = settings
	_prompt.visible = false
	layer.add_child(_prompt)
