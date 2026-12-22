extends SceneTree
## Checks the vault and the Pack-a-Punch in the casino: the way in, the price,
## every gun's upgrade, losing a gun left in the machine, swapping an upgraded gun
## away, and how co-op numbers the guns.
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/pack_a_punch_check.gd
## With a folder after -- (and no --headless) it saves pictures instead.
## Exits with code 1 if a check fails.

var _failures := 0
var _player: Node3D
var _config: Node
var _machine: Node3D
var _points: Node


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
	_config = root.get_node("/root/Config")
	_config.rounds_autostart = false
	root.get_node("/root/DevTools").ai_frozen = true
	change_scene_to_file("res://scenes/casino.tscn")
	await _frames(90)
	_player = get_first_node_in_group("player")
	_machine = get_first_node_in_group("pack_a_punch")
	_points = get_first_node_in_group("points")
	_check(_machine != null, "there's a Pack-a-Punch")
	get_first_node_in_group("vault_door").set_state(31)   # vault_check.gd checks the lock
	await _frames(360)
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		await _check_way_in()
		await _check_upgrades()
		await _check_edges()
		_check_co_op()
	else:
		await _pictures(args[0])
	print("PACK-A-PUNCH CHECK: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _stand() -> void:
	_player.global_position = _machine.global_position + _machine.global_basis.z * 1.5
	_player.rotation.y = _machine.global_rotation.y
	_player.velocity = Vector3.ZERO
	await _frames(20)


func _wait(state: int, seconds: float) -> bool:
	for i in int(seconds * 60):
		if _machine.state == state:
			return true
		await physics_frame
	return false


## Puts a gun through the machine and takes it back.
func _pack() -> void:
	_points.total = _config.pack_a_punch_cost
	_machine.use(_player)
	await _wait(_machine.State.READY, 8.0)
	await _frames(30)
	_machine.use(_player)
	await _frames(40)


func _check_way_in() -> void:
	var map := _player.get_world_3d().navigation_map
	var front := _machine.global_position + _machine.global_basis.z * 1.5
	var path := NavigationServer3D.map_get_path(map, Vector3(0, 0, 32.25), front, true)
	_check(not path.is_empty() and path[path.size() - 1].distance_to(front) < 0.6, "zombies can path from the garage to the machine")
	# Walk it as the player, straight up the lounge and through the round door.
	for x: float in [0.0, -0.7, 0.7]:
		_player.global_position = Vector3(x, 3.05, -67.5)
		_player.rotation.y = 0.0
		Input.action_press("move_forward")
		await _frames(200)
		Input.action_release("move_forward")
		_check(_player.global_position.z < -76.0 and absf(_player.global_position.y - 3.0) < 0.1,
				"the player walks in through the door at x %.1f (got to %s)" % [x, _player.global_position])
		await _frames(20)
	await _stand()
	_check(_machine.can_use(_player), "usable from the front")
	_player.rotation.y += PI
	_check(not _machine.can_use(_player), "not with your back to it")


func _check_upgrades() -> void:
	var cost: int = _config.pack_a_punch_cost
	await _stand()
	_points.total = cost - 1
	_machine.use(_player)
	_check(_machine.state == _machine.State.IDLE and _points.total == cost - 1 and _player.primary_weapon != null, "not without the points")
	for i in _player.base_weapons.size():
		var base: Resource = _player.base_weapons[i]
		# Start each one with only this gun.
		_player._set_upgraded(_player._current, false)
		_player.carried.clear()
		_player.give_weapon(base)
		await _frames(40)
		_check(_player.primary_weapon == base and _player.carried == [i], "%s: in hand" % base.display_name)
		_points.total = cost + 30
		_machine.use(_player)
		_check(_points.total == 30, "%s: paid %d" % [base.display_name, cost])
		_check(_player.primary_weapon == null and _player.carried.is_empty() and _player.current_view() == null, "%s: out of your hands" % base.display_name)
		_player.start_reload()
		_player.refill_ammo()
		_player.cycle_weapon(1)
		_check(_player.carries(base), "%s: still counts as yours (the box won't offer it)" % base.display_name)
		_machine.use(_player)
		_check(await _wait(_machine.State.READY, 6.0), "%s: comes back out" % base.display_name)
		_machine.use(_player)
		await _frames(40)
		var now: Resource = _player.primary_weapon
		_check(now == base.upgrade and _player.carried == [i], "%s -> %s" % [base.display_name, now.display_name if now else "nothing"])
		_check(_player.ammo_in_magazine == now.magazine_size and now.magazine_size > base.magazine_size, "%s: loaded, %d rounds (was %d)" % [now.display_name, now.magazine_size, base.magazine_size])
		var combat := root.get_node("/root/Combat")
		_check(combat.weapon_damage(now) > combat.weapon_damage(base), "%s: %.1f damage, was %.1f" % [now.display_name, combat.weapon_damage(now), combat.weapon_damage(base)])
		_points.total = cost
		_machine.use(_player)
		_check(_points.total == cost and _player.primary_weapon == now, "%s: can't go in twice" % now.display_name)


func _check_edges() -> void:
	var mpl: Resource = load("res://resources/weapons/mpl.tres")
	var ak: Resource = load("res://resources/weapons/ak74u.tres")
	var spas: Resource = load("res://resources/weapons/spas12.tres")
	_player._set_upgraded(_player._current, false)
	_player.carried.clear()
	_player.give_weapon(mpl)
	await _frames(40)
	_player.give_weapon(ak)
	await _frames(40)
	_points.total = _config.pack_a_punch_cost
	_machine.use(_player)
	await _frames(30)
	_check(_player.primary_weapon == mpl and _player.carried.size() == 1, "with two guns, the other one comes up")
	# Another gun from the box while it's in there: both slots full again.
	_player.give_weapon(spas)
	await _frames(40)
	await _wait(_machine.State.READY, 6.0)
	_machine.use(_player)
	await _frames(40)
	_check(_player.primary_weapon == ak.upgrade and _player.carried.size() == 2 and not _player.carries(spas), "taking it back with full slots replaces the gun held")
	_player.switch_weapon(_player.carried[0])
	await _frames(40)
	_player.cycle_weapon(1)
	await _frames(40)
	_check(_player.primary_weapon == ak.upgrade, "it stays upgraded when you switch away and back")
	_player.give_weapon(spas)
	await _frames(40)
	_check(not _player.carries(ak.upgrade) and _player.weapons.has(ak), "swapped at the box, it's gone, and the box has the plain one again")
	_player.give_weapon(ak)
	await _frames(40)
	_check(_player.primary_weapon == ak, "and a new one isn't upgraded")
	# Left in the machine too long.
	_config.pack_a_punch_take_time = 2.0
	_points.total = _config.pack_a_punch_cost
	_machine.use(_player)
	await _wait(_machine.State.READY, 6.0)
	await _frames(150)
	_check(_machine.state == _machine.State.IDLE and not _player.carries(ak) and _player.weapons.has(ak), "left too long, the machine keeps it")
	_config.pack_a_punch_take_time = 15.0
	await _pack()
	_check(_player.primary_weapon == mpl.upgrade, "and it works again after that")


## A guest's gun reaches the host as a number and has to come back as the same gun.
func _check_co_op() -> void:
	var net := root.get_node("/root/Net")
	var ok := true
	for base: Resource in _player.base_weapons:
		for w: Resource in [base, base.upgrade]:
			ok = ok and net._weapon(net._weapon_index(_player, w)) == w
	_check(ok and net._weapon(net._weapon_index(_player, null)) == null, "co-op: every gun and its upgrade survives the trip")
	_player._set_upgraded(_player._current, false)
	var before: int = _player.carried.size()
	_machine.show_other(load("res://resources/weapons/susie.tres"))
	_check(_machine.state == _machine.State.INSERT and _player.carried.size() == before and not _machine._mine, "co-op: a teammate's gun going in leaves yours alone")


# --- Pictures ------------------------------------------------------------------------

func _pictures(folder: String) -> void:
	root.get_node("/root/DevTools").visible = false
	_player.set_physics_process(false)
	_player.set_process_unhandled_input(false)   # the real mouse mustn't turn the view
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for v: Array in [["1_lounge", Vector3(1.5, 3, -61.0), 0.1], ["2_door", Vector3(1.2, 3, -66.5), 0.25],
			["3_inside", Vector3(0, 3, -72.0), 0.0], ["4_back_at_door", Vector3(1.0, 3, -78.0), PI - 0.1],
			["4b_side", Vector3(-1.5, 3, -75.0), -1.1]]:
		_player.global_position = v[1]
		_player.rotation.y = v[2]
		await create_timer(0.6).timeout
		await _shot(folder, v[0])
	_player.set_physics_process(true)
	await _stand()
	_points.total = 99999
	await _shot(folder, "5_prompt")
	_machine.use(_player)
	for s: Array in [["6_insert", 0.4], ["7_work", 1.6], ["8_out", 3.3]]:
		await create_timer(s[1]).timeout
		await _shot(folder, s[0])
	_machine.use(_player)
	await create_timer(0.8).timeout
	await _shot(folder, "gun_pistol")
	for base: Resource in _player.base_weapons.slice(1):
		_player.give_weapon(base)
		await _frames(40)
		_points.total = 99999
		_machine.use(_player)
		await _wait(_machine.State.READY, 8.0)
		await create_timer(0.9).timeout
		await _shot(folder, "out_" + base.resource_path.get_file().get_basename())
		_machine.use(_player)
		await create_timer(0.8).timeout
		_player.rotation.y += PI
		await create_timer(0.3).timeout
		await _shot(folder, "gun_" + base.resource_path.get_file().get_basename())
		_player.rotation.y -= PI
		await _frames(5)


func _shot(folder: String, shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(shot_name + ".png"))
