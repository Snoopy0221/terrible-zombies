class_name Jackpots
extends Node
## Sound bait: runs every SlotMachine's jackpots. One machine rings at a time.
## Config.slot_bait_machines of those in the slots room, picked at random each
## game, sell them. None goes off by itself: a player facing one presses E and pays Config.slot_bait_cost to rig
## it, drawing the zombies away from everyone for Config.slot_bait_time. There
## are Config.slot_bait_per_round a round, shared by all the players.
## In co-op the host decides; Net tells the others, and guests ask it.
## One per scene, added by the first slot machine (ensure()).

const GROUP := "jackpots"
const USE_DISTANCE := 1.7      ## metres from the machine's middle
const DENY_TIME := 1.6

var _ringing: SlotMachine
var _used := 0                 # jackpots so far this round, everyone's
var _deny := ""
var _deny_t := 0.0
var _prompt: HudPrompt
var _sellers: Array[SlotMachine] = []   # the machines that sell, so the other hundred-odd aren't asked every frame


static func ensure(from: Node) -> void:
	var scene := from.get_tree().current_scene
	# Marked on the scene: the node itself only joins the tree (and its group) at
	# the end of the frame, after every other machine has already asked.
	if scene == null or scene.has_meta(GROUP):
		return
	scene.set_meta(GROUP, true)
	var node := Jackpots.new()
	node.name = "Jackpots"
	node.add_to_group(GROUP)
	scene.add_child.call_deferred(node)


func _ready() -> void:
	Events.round_started.connect(func(_n: int, _c: int) -> void: _used = 0)
	if not InputMap.has_action("interact"):
		InputMap.add_action("interact")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		InputMap.action_add_event("interact", key)
	_prompt = HudPrompt.create(self)
	if not Net.is_client():   # guests hear from the host
		_pick()


## Offline or host: which machines sell jackpots this game.
func _pick() -> void:
	var all := machines()
	var could: Array[int] = []
	for i in all.size():
		var m: SlotMachine = all[i]
		if m.slots_room and m.is_upright():
			could.append(i)
	could.shuffle()
	set_selling(PackedInt32Array(could.slice(0, Config.slot_bait_machines)), 0)
	Net.send_jackpot_machines(selling())


## The machines that sell jackpots, by index.
func selling() -> PackedInt32Array:
	var out := PackedInt32Array()
	var all := machines()
	for i in all.size():
		if (all[i] as SlotMachine).sells_jackpots:
			out.append(i)
	return out


## Jackpots so far this round.
func used() -> int:
	return _used


func set_selling(indices: PackedInt32Array, used_up: int) -> void:
	_used = used_up
	var all := machines()
	_sellers.clear()
	for i in all.size():
		var m: SlotMachine = all[i]
		m.set_sells_jackpots(indices.has(i))
		if m.sells_jackpots:
			_sellers.append(m)


func ringing() -> SlotMachine:
	return _ringing if is_instance_valid(_ringing) and _ringing.is_ringing() else null


## Every machine, in scene order: the same index on every computer.
func machines() -> Array[Node]:
	return get_tree().get_nodes_in_group(SlotMachine.GROUP)


## Offline or host: sets a machine off for everyone. False if it can't ring now.
func start(index: int) -> bool:
	var all := machines()
	if index < 0 or index >= all.size() or not can_start(all[index]):
		return false
	play(index, Config.slot_bait_time)
	Net.send_jackpot(index, Config.slot_bait_time)
	return true


## Jackpots left to buy this round.
func left() -> int:
	return maxi(Config.slot_bait_per_round - _used, 0)


func can_start(m: SlotMachine) -> bool:
	return m.sells_jackpots and left() > 0 and ringing() == null and m.is_ready_to_ring()


## Rings a machine on this computer only (guests: the host said so).
func play(index: int, seconds: float) -> void:
	var all := machines()
	if index < 0 or index >= all.size():
		return
	if ringing():
		_ringing.stop()
	_used += 1
	_ringing = all[index]
	_ringing.ring(seconds)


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
		elif can_start(m):
			text = "Press E to rig the jackpot (%d left this round) [Cost: %d]" % [left(), Config.slot_bait_cost]
		elif left() == 0 and ringing() == null:
			text = "No more jackpots this round"
	_prompt.text = text
	for m in _sellers:
		if is_instance_valid(m):
			m.light_sign(can_start(m) or m.is_ringing())


func _use(index: int) -> void:
	if not (machines()[index] as SlotMachine).sells_jackpots:
		return
	if ringing():
		_say_no("One is already ringing")
		return
	if left() == 0:
		_say_no("No more jackpots this round")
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


## The nearest machine selling jackpots that the player is standing in front of and
## facing (-1: none).
func _machine_in_front(player: Node3D) -> int:
	if player == null or (player.has_method("is_alive") and not player.is_alive()):
		return -1
	var box := get_tree().get_first_node_in_group("mystery_box") as MysteryBox
	if box and box._can_use(player):
		return -1   # E is for the box here
	var facing := -player.global_transform.basis.z
	var best: SlotMachine = null
	var best_d := USE_DISTANCE
	for m in _sellers:
		if not is_instance_valid(m):
			continue
		var to := m.global_position - player.global_position
		if absf(to.y) > 1.5:
			continue
		to.y = 0.0
		var d := to.length()
		if d >= best_d or not m.is_upright() or facing.dot(to) < 0.6 * d \
				or m.global_transform.basis.z.dot(to) > 0.0:   # behind it
			continue
		best = m
		best_d = d
	return machines().find(best) if best else -1
