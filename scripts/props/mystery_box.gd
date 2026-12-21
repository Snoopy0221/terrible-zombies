class_name MysteryBox
extends Node3D
## The mystery box, Black Ops style, as a roulette table. Stand by it and press
## E: it costs Config.mystery_box_cost points, the wheel spins and the guns
## flick through above the table, slowing until one lands. Press E again to
## take it: it goes in a free slot, or replaces the gun in your hands. Leave it
## and it sinks back into the table after Config.mystery_box_take_time (the
## points are gone). It never offers a gun you already carry.
##
## The model is assets/models/props/roulette_table.glb (art/props/roulette_table.py):
## its "Wheel" node spins about its own centre. The table's front, where the
## player stands, is local +Z.
##
## It starts each game at a random spot (Marker3D nodes in the group
## "mystery_box_spot"; the table's front is the marker's +Z). After
## Config.mystery_box_safe_uses spins at a spot, each spin has a
## Config.mystery_box_move_chance chance of landing the white ball instead of a
## gun: the points come back, and the box moves to another spot.

enum State { IDLE, SPINNING, READY, MOVING }

const USE_DISTANCE := 1.3          ## metres from the table's edge
const HALF_SIZE := Vector2(1.3, 0.6)   ## the table's footprint (half extents, local X / Z)
const FELT_HEIGHT := 0.8
const SHOW_POINT := Vector3(-0.35, 1.32, 0.0)   ## where the gun floats (local)
const RISE_TIME := 0.6             ## seconds for the guns to rise out of the table
const SINK_SHARE := 0.4            ## last share of the take time spent sinking back
const WHEEL_IDLE_SPEED := 0.25     ## rad/s
const WHEEL_SPIN_SPEED := 9.0
const DENY_TIME := 1.6

var state := State.IDLE
var _t := 0.0
var _next_swap := 0.0
var _prize: WeaponDef
var _shown_def: WeaponDef
var _shown: Node3D
var _wheel_speed := WHEEL_IDLE_SPEED
var _deny := ""
var _deny_t := 0.0
var _uses := 0          # spins at this spot
var _ball := false     # this spin lands the white ball
var _ball_node: MeshInstance3D
var _spot := -1         # index into _spots()
var _next_spot := -1    # where the box goes once the white ball has shown

@onready var _wheel: Node3D = find_child("Wheel", true, false)
var _anchor: Node3D
var _light: OmniLight3D
var _prompt: Label


func _ready() -> void:
	add_to_group("mystery_box")
	if not InputMap.has_action("interact"):
		InputMap.add_action("interact")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		InputMap.action_add_event("interact", key)
	_anchor = Node3D.new()
	_anchor.position = SHOW_POINT
	add_child(_anchor)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.82, 0.45)
	_light.omni_range = 2.6
	_light.light_energy = 0.0
	_light.position = SHOW_POINT + Vector3(0.0, 0.25, 0.3)
	add_child(_light)
	_build_prompt()
	_pick_start_spot.call_deferred()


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


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	match state:
		State.SPINNING:
			_update_spin(delta)
		State.READY:
			_update_ready(delta)
		State.MOVING:
			_update_moving(delta)
	var target_speed := WHEEL_IDLE_SPEED
	if state == State.SPINNING:
		var k := clampf(_t / maxf(Config.mystery_box_spin_time, 0.1), 0.0, 1.0)
		target_speed = lerpf(WHEEL_SPIN_SPEED, 0.8, k * k)
	_wheel_speed = lerpf(_wheel_speed, target_speed, clampf(delta * 3.0, 0.0, 1.0))
	if _wheel:
		_wheel.rotate_y(_wheel_speed * delta)
	_deny_t -= delta
	var near := player != null and _can_use(player)
	_update_prompt(player, near)
	if near and Input.is_action_just_pressed("interact"):
		_use(player)


## Close enough to the table, alive and facing it.
func _can_use(player: Node3D) -> bool:
	if player.has_method("is_alive") and not player.is_alive():
		return false
	var p := to_local(player.global_position)
	var off := Vector2(maxf(absf(p.x) - HALF_SIZE.x, 0.0), maxf(absf(p.z) - HALF_SIZE.y, 0.0))
	if off.length() > USE_DISTANCE or absf(p.y) > 2.0:
		return false
	var to_table := global_position - player.global_position
	to_table.y = 0.0
	var facing := -player.global_transform.basis.z
	facing.y = 0.0
	return off.length() < 0.25 or facing.normalized().dot(to_table.normalized()) > 0.0


func _use(player: Node3D) -> void:
	match state:
		State.IDLE:
			var pool := _pool(player)
			if pool.is_empty():
				_say_no("You already carry every gun")
				return
			var points := Points.find(get_tree())
			if points == null or not points.spend(Config.mystery_box_cost, &"mystery_box"):
				_say_no("Not enough points")
				return
			_prize = pool.pick_random()
			_ball = false
			if _net_client():
				_net().request_box_roll()   # the host rolls; the answer comes during the spin
			else:
				var r := roll()
				_ball = r[0]
				_next_spot = r[1]
			state = State.SPINNING
			_t = 0.0
			_next_swap = 0.0
		State.READY:
			if player.has_method("give_weapon"):
				player.give_weapon(_prize)
			_clear()


func _say_no(text: String) -> void:
	_deny = text
	_deny_t = DENY_TIME


## Guns the box can give this player: every gun it can hold with a model to
## show, except the ones in its hands.
func _pool(player: Node3D) -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	var all: Array = player.get("weapons") if player.get("weapons") != null else []
	for w: WeaponDef in all:
		if w == null or w.type != WeaponDef.Type.GUN or w.viewmodel == null:
			continue
		if player.has_method("carries") and player.carries(w):
			continue
		out.append(w)
	return out


func _update_spin(delta: float) -> void:
	_t += delta
	var spin := maxf(Config.mystery_box_spin_time, 0.1)
	var rise := smoothstep(0.0, RISE_TIME, _t)
	_anchor.position = SHOW_POINT.lerp(Vector3(SHOW_POINT.x, FELT_HEIGHT, SHOW_POINT.z), 1.0 - rise)
	_light.light_energy = 1.5 * rise
	if _t >= spin:
		if _ball:
			_land_ball()
			return
		_show(_prize)
		state = State.READY
		_t = 0.0
		return
	if _t >= _next_swap:
		var player := get_tree().get_first_node_in_group("player")
		var pool := _pool(player) if player else ([] as Array[WeaponDef])
		if pool.size() > 1:
			pool.erase(_shown_def)
		if not pool.is_empty():
			_show(pool.pick_random())
		# Quick flicks at first, slowing toward the end, like the real thing.
		var k := _t / spin
		_next_swap = _t + lerpf(0.07, 0.5, k * k * k)


func _update_ready(delta: float) -> void:
	_t += delta
	var take := maxf(Config.mystery_box_take_time, 0.1)
	var sink := clampf((_t / take - (1.0 - SINK_SHARE)) / SINK_SHARE, 0.0, 1.0)
	var y := lerpf(SHOW_POINT.y, FELT_HEIGHT - 0.1, sink * sink)
	_anchor.position = Vector3(SHOW_POINT.x, y + sin(_t * 2.2) * 0.025 * (1.0 - sink), SHOW_POINT.z)
	_anchor.rotation.y = sin(_t * 0.9) * 0.35
	_light.light_energy = lerpf(2.2, 0.0, sink)
	if _t >= take:
		_clear()


## Floats a gun's model above the table (the first-person model, unanimated).
func _show(weapon: WeaponDef) -> void:
	if _shown:
		_shown.queue_free()
		_shown = null
	_shown_def = weapon
	if weapon == null or weapon.viewmodel == null:
		return
	var node := weapon.viewmodel.instantiate() as Node3D
	if node == null:
		return
	node.process_mode = Node.PROCESS_MODE_DISABLED   # no hip pose, recoil or sway
	if node is GunView:
		(node as GunView).weapon = weapon
	node.rotation = Vector3(0.0, PI / 2.0, 0.0)   # side on to the player
	node.scale = Vector3.ONE * 1.25
	_anchor.add_child(node)
	node.position = Vector3.ZERO
	# Centre the gun's model on the anchor, wherever its origin is.
	var box := _bounds(node)
	if box.size != Vector3.ZERO:
		node.position -= _anchor.global_transform.affine_inverse() * box.get_center()
	_shown = node


## World-space bounds of every mesh under a node.
func _bounds(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not mi.visible or mi.mesh == null:
			continue
		var b := mi.global_transform * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


func _clear() -> void:
	if _shown:
		_shown.queue_free()
	_shown = null
	_shown_def = null
	_prize = null
	state = State.IDLE
	_t = 0.0
	_anchor.position = SHOW_POINT
	_anchor.rotation = Vector3.ZERO
	_light.light_energy = 0.0


func _update_prompt(player: Node3D, near: bool) -> void:
	var text := ""
	if near:
		match state:
			State.IDLE:
				text = "Press E to spin the Roulette [Cost: %d]" % Config.mystery_box_cost
			State.MOVING:
				text = "The box is moving!"
			State.READY:
				var slots_full: bool = player.get("carried") != null \
						and (player.get("carried") as Array).size() >= Config.gun_slots
				var swap := ""
				if slots_full and player.get("primary_weapon") != null:
					swap = " (drops %s)" % (player.get("primary_weapon") as WeaponDef).display_name
				text = "Press E for %s%s" % [_prize.display_name, swap]
		if _deny_t > 0.0:
			text = _deny
	_prompt.text = text
	_prompt.visible = text != ""


# --- The white ball: the box moves --------------------------------------------

## The spin lands the white ball: no gun, the points come back, and the box
## leaves after Config.mystery_box_move_time.
func _land_ball() -> void:
	_show(null)
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.97, 0.97, 0.95)
	mat.roughness = 0.25
	mesh.material = mat
	ball.mesh = mesh
	_anchor.add_child(ball)
	_ball_node = ball
	var points := Points.find(get_tree())
	if points:
		points.add(Config.mystery_box_cost, &"mystery_box_refund")
	state = State.MOVING
	_t = 0.0


func _update_moving(delta: float) -> void:
	_t += delta
	var move := maxf(Config.mystery_box_move_time, 0.5)
	# The ball bobs, then everything sinks and the box goes.
	var sink := clampf((_t - move * 0.6) / (move * 0.4), 0.0, 1.0)
	_anchor.position = Vector3(SHOW_POINT.x, lerpf(SHOW_POINT.y, FELT_HEIGHT - 0.1, sink) + sin(_t * 3.0) * 0.04, SHOW_POINT.z)
	_light.light_color = Color(0.85, 0.9, 1.0)
	_light.light_energy = lerpf(0.9, 0.0, sink)
	if _t >= move:
		if _ball_node:
			_ball_node.queue_free()
		_ball_node = null
		_light.light_color = Color(1.0, 0.82, 0.45)
		_ball = false
		_clear()
		var to := _next_spot
		_next_spot = -1
		if to >= 0:
			set_spot(to)



# --- Spots, and who decides (co-op: the host) -------------------------------------
# Offline, the box decides everything itself. In co-op the host does: it picks
# the start spot, counts every player's spins, rolls each spin's white ball and
# picks where the box goes; Net sends that to the others.

## The box's spots, in a fixed order (by name), the same on every machine.
func _spots() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for s in get_tree().get_nodes_in_group("mystery_box_spot"):
		out.append(s as Node3D)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return String(a.name) < String(b.name))
	return out


func spot_index() -> int:
	return _spot


## Moves the box to spot `index`. Mid white-ball it moves once the ball is gone.
func set_spot(index: int) -> void:
	var spots := _spots()
	if index < 0 or index >= spots.size():
		return
	if state == State.MOVING:
		_next_spot = index
		return
	_spot = index
	global_transform = spots[index].global_transform


## The start of a game: a random spot (offline or host); guests wait for the host.
func _pick_start_spot() -> void:
	if _net_client():
		return
	var spots := _spots()
	if spots.is_empty():
		return
	set_spot(randi() % spots.size())
	if _net_host():
		_net().send_box_spot(_spot)


## Offline or host: one spin. Returns [lands the white ball, spot to move to
## (-1 if not)]. On a white ball the host tells everyone where the box went
## once the ball has had its moment.
func roll() -> Array:
	_uses += 1
	var ball := _uses > Config.mystery_box_safe_uses and randf() < Config.mystery_box_move_chance
	if not ball:
		return [false, -1]
	_uses = 0
	var others: Array[int] = []
	for i in _spots().size():
		if i != _spot:
			others.append(i)
	var to: int = others.pick_random() if not others.is_empty() else _spot
	if _net_host():
		var net := _net()
		get_tree().create_timer(maxf(Config.mystery_box_move_time, 0.5) + maxf(Config.mystery_box_spin_time, 0.1)) \
				.timeout.connect(func() -> void:
					if is_instance_valid(self):
						set_spot(to)
						net.send_box_spot(to))
	return [true, to]


## Guest: the host's roll for the spin in progress.
func take_roll(ball: bool, to: int) -> void:
	if state == State.SPINNING:
		_ball = ball
		_next_spot = to


func _net() -> Node:
	return get_node_or_null("/root/Net")


func _net_client() -> bool:
	var n := _net()
	return n != null and n.is_client()


func _net_host() -> bool:
	var n := _net()
	return n != null and n.is_online() and n.is_host()
