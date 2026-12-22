extends SceneTree
## Checks the vault's lock: the hidden buttons, the lights that count them, and the
## door that stays shut until they've all been hit.
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/vault_check.gd
## With a folder after -- (and no --headless) it saves pictures instead.
## Exits with code 1 if a check fails.

const START := Vector3(0, 0, 32.25)   ## the garage

var _failures := 0
var _player: Node3D
var _door: Node3D
var _shots := ""


func _initialize() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	await process_frame
	root.get_node("/root/Config").rounds_autostart = false
	root.get_node("/root/DevTools").ai_frozen = true
	change_scene_to_file("res://scenes/casino.tscn")
	await _frames(90)
	_player = get_first_node_in_group("player")
	_door = get_first_node_in_group("vault_door")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_shots = args[0]
		root.get_node("/root/DevTools").visible = false
		_player.set_process_unhandled_input(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var buttons := get_nodes_in_group("vault_button")
	_check(buttons.size() == 5 and _door != null and _door.left() == 5, "five buttons and a door")
	_check(_green() == 0 and _door._lamps.size() == 5, "five lights, none green")
	await _walk(false, "locked, the door keeps the player out")
	await _look_at_door("0_locked")
	var map := _player.get_world_3d().navigation_map
	for i in buttons.size():
		var b: Node3D = buttons[i]
		var stand := b.global_position + b.global_basis.z * 1.0
		stand.y -= 1.5
		var path := NavigationServer3D.map_get_path(map, START, stand, true)
		_check(not path.is_empty() and path[path.size() - 1].distance_to(stand) < 0.6, "%s: can be walked to" % b.name)
		_player.global_position = stand + Vector3.UP * 0.05
		_player.rotation.y = b.global_rotation.y
		_player.velocity = Vector3.ZERO
		await _frames(20)
		_check(b.can_use(_player), "%s: in reach" % b.name)
		_player.rotation.y += PI
		_check(not b.can_use(_player), "%s: not with your back to it" % b.name)
		_player.rotation.y -= PI
		await _shot("button_%s" % b.name)
		if i < 2:   # the first is shot, the second stabbed, the rest pushed
			await _attack(b, i == 1)
		else:
			await process_frame   # saving a picture stalls the game: let it catch up,
			await process_frame   # or the press is over before a frame sees it
			Input.action_press("interact")
			await _frames(6)
			await process_frame
			Input.action_release("interact")
			await _frames(3)
		_check(b.pressed and _door.left() == 4 - i and _green() == i + 1, "%s: hit, %d left, %d green" % [b.name, _door.left(), _green()])
		b.hit()
		_check(_door.left() == 4 - i, "%s: only counts once" % b.name)
		if i == 2:
			await _shot("button_hit")
			await _look_at_door("1_three_hit")
		if i == 3:
			await _walk(false, "still shut with one to go")
	_check(_door.is_unlocked(), "the last one unlocks it")
	# Standing right where it swings must not trap or launch the player.
	var spot := Vector3(-1.0, 3.05, -68.6)
	_player.global_position = spot
	_player.velocity = Vector3.ZERO
	await _look_at_door("2_opening", 150)
	_player.global_position = spot
	await _frames(400)
	_check(absf(_player.global_position.y - 3.0) < 0.15 and _player.global_position.distance_to(spot) < 4.0, "the door pushes you aside, no more (now at %s)" % _player.global_position)
	_check(absf(_door._swing.rotation.y + _door.OPEN_ANGLE) < 0.01, "it ends up wide open")
	await _look_at_door("3_open")
	await _walk(true, "open, the player walks in")
	print("VAULT CHECK: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _green() -> int:
	return _door._lamps.filter(func(m: StandardMaterial3D) -> bool: return m.emission.g > m.emission.r).size()


## A shot or a stab at the button, by the game's own code (the fire key needs a captured mouse).
func _attack(b: Node3D, knife: bool) -> void:
	var cam: Camera3D = _player.get_viewport().get_camera_3d()
	var aim := (b.global_position - cam.global_position).normalized()
	if knife:
		root.get_node("/root/Combat").melee(_player, cam.global_position, aim, _player.melee_weapon, _player._exclude)
	else:
		_player._shoot(_player.primary_weapon, cam.global_position, aim)
	await _frames(5)


## Straight up the lounge at the vault.
func _walk(gets_in: bool, what: String) -> void:
	for x: float in [0.0, -0.7, 0.7]:
		_player.global_position = Vector3(x, 3.05, -67.0)
		_player.rotation.y = 0.0
		_player.velocity = Vector3.ZERO
		Input.action_press("move_forward")
		await _frames(200)
		Input.action_release("move_forward")
		_check((_player.global_position.z < -74.0) if gets_in else (_player.global_position.z > -71.0), "%s (x %.1f, got to %s)" % [what, x, _player.global_position])


func _look_at_door(shot: String, wait := 20) -> void:
	if _shots.is_empty():
		return
	_player.global_position = Vector3(1.8, 3.05, -63.5)
	_player.rotation.y = 0.0
	_player.velocity = Vector3.ZERO
	await _frames(wait)
	await _shot(shot)


func _shot(shot: String) -> void:
	if _shots.is_empty():
		return
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join(shot + ".png"))
