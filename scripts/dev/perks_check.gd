extends SceneTree
## Buys every perk from its machine in the casino and checks what each one does:
## cost, the pill, Full House's health, Quick Deal's reload, Loaded Dice's
## damage, and getting back up with Rebuy (which takes the perks away).
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/perks_check.gd
## With a folder after -- (and no --headless) it saves pictures of the machines
## and the pill instead. Exits with code 1 if a check fails.

var _failures := 0
var _player: Node3D
var _config: Node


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
	change_scene_to_file("res://scenes/casino.tscn")
	await _frames(90)
	_player = get_first_node_in_group("player")
	var machines := get_nodes_in_group("perk_machine")
	_check(machines.size() == 4, "four perk machines")
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		await _check_perks(machines)
	else:
		await _pictures(machines, args[0])
	print("PERKS CHECK: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _heard(sound: Node) -> String:
	return sound.stream.resource_path.get_file().get_basename() if sound.stream else ""


func _stand_at(machine: Node3D) -> void:
	_player.global_position = machine.global_position + machine.global_basis.z * 1.45
	_player.rotation.y = machine.global_rotation.y
	_player.velocity = Vector3.ZERO


func _zombie(at: Vector3) -> Node3D:
	var z: Node3D = load("res://scenes/zombie.tscn").instantiate()
	z.setup_for_round(20.0, 1.0)
	z.position = at
	current_scene.add_child(z)
	await _frames(20)
	return z


func _check_perks(machines: Array) -> void:
	var points: Node = get_first_node_in_group("points")
	var map := _player.get_world_3d().navigation_map
	var health: Node = _player.health
	var combat := root.get_node("/root/Combat")
	var hit_script: Script = load("res://scripts/combat/hit.gd")
	root.get_node("/root/DevTools").ai_frozen = true
	var by_id := {}

	for m: Node3D in machines:
		by_id[m.perk] = m
		_stand_at(m)
		await _frames(20)
		_check(m.can_use(_player), "%s: usable from the front" % m.perk)
		var stand := _player.global_position
		var near := NavigationServer3D.map_get_closest_point(map, stand)
		_check(Vector2(near.x - stand.x, near.z - stand.z).length() < 0.4, "%s: zombies and players can walk up to it" % m.perk)
		_check(absf(stand.y) < 0.2, "%s: on the floor" % m.perk)
		_player.rotation.y += PI
		_check(not m.can_use(_player), "%s: not with your back to it" % m.perk)
		_player.rotation.y -= PI
		points.total = m.cost() - 1
		m.use(_player)
		_check(not _player.is_taking_pill() and points.total == m.cost() - 1, "%s: not without the points" % m.perk)
		_check(_heard(m._sound) == "perk_deny" and m._sound.playing, "%s: buzzes at you" % m.perk)

	# Going down before swallowing gives the points back... checked on the real
	# player without letting the map restart: only the pill is cancelled.
	var first: Node3D = by_id[&"quick_deal"]
	var weapon: Resource = _player.primary_weapon
	_player.ammo_in_magazine = 1
	_player.start_reload()
	var slow: float = _player._reload_left
	_player.cancel_reload()
	var target := await _zombie(first.global_position + first.global_basis.z * 4.0)
	var torso: int = 1
	var before: float = target.health_left(torso)
	combat.apply_hit(target, hit_script.new(_player, 0, 10.0, 0.0, target.global_position + Vector3.UP, Vector3.FORWARD, torso))
	var plain: float = before - target.health_left(torso)

	for id: StringName in by_id:
		var m: Node3D = by_id[id]
		_stand_at(m)
		await _frames(5)
		points.total = m.cost() + 70
		for p: Node in [m._sound, m._jingle] + _player._pill._sounds:
			p.stream = null
		m.use(_player)
		_check(points.total == 70 and _player.is_taking_pill(), "%s: paid %d, taking the pill" % [id, m.cost()])
		_check(not _player.perks.has(id), "%s: not before it's swallowed" % id)
		m.use(_player)
		_check(points.total == 70, "%s: can't be bought twice at once" % id)
		var heard: Array[String] = []
		for i in 180:
			await physics_frame
			for p: Node in [m._sound, m._jingle] + _player._pill._sounds:
				if p.stream and not heard.has(_heard(p)):
					heard.append(_heard(p))
		_check(heard == ["perk_spin", "pill_rattle", "pill_cap", "pill_pour", "perk_win_" + id, "pill_gulp"], "%s: sounds %s" % [id, heard])
		_check(_player.perks.has(id) and not _player.is_taking_pill(), "%s: swallowed, and hands free again" % id)
		points.total = 9999
		m.use(_player)
		_check(points.total == 9999, "%s: can't buy it again" % id)

	var per_hit := ceilf(_config.player_max_health / _config.player_hits_to_die)
	_check(is_equal_approx(health.max_health, per_hit * _config.perk_full_house_hits) and health.current == health.max_health,
			"Full House: %d health" % health.max_health)
	_player.start_reload()
	_check(is_equal_approx(_player._reload_left, slow * _config.perk_reload_scale),
			"Quick Deal: %s reloads in %.2f s, was %.2f" % [weapon.display_name, _player._reload_left, slow])
	_player.cancel_reload()
	before = target.health_left(torso)
	combat.apply_hit(target, hit_script.new(_player, 0, 10.0, 0.0, target.global_position + Vector3.UP, Vector3.FORWARD, torso))
	var loaded: float = before - target.health_left(torso)
	_check(is_equal_approx(loaded, plain * _config.perk_damage_scale), "Loaded Dice: %.1f damage, was %.1f" % [loaded, plain])

	# Down with Rebuy, a zombie standing over you.
	var over := await _zombie(_player.global_position + _player.global_basis.z * -1.2)
	var hits := 0
	while _player.is_alive() and hits < 20:
		_player.take_hit(hit_script.new(over, 1, per_hit, 0.0))
		hits += 1
	_check(hits == _config.perk_full_house_hits, "went down after %d hits" % hits)
	_check(_player.perks._owned.is_empty(), "going down takes the perks")
	await _frames(int((_config.perk_rebuy_time - 0.5) * 60))
	_check(not _player.is_alive(), "still down just before the time's up")
	await _frames(60)
	_check(_player.is_alive() and health.current == _config.player_max_health and health.max_health == health.current,
			"Rebuy: back up with %d of %d health" % [health.current, health.max_health])
	_check(root.get_node("/root/RoundManager").phase != 4, "and it isn't game over")
	_check(over.state == over.State.DOWN, "the zombie standing over you is knocked down")
	_player.take_hit(hit_script.new(over, 1, per_hit, 0.0))
	_check(health.current == health.max_health, "nothing hurts you for a moment")
	await _frames(int(_config.perk_rebuy_mercy * 60) + 10)
	_player.take_hit(hit_script.new(over, 1, per_hit, 0.0))
	_check(health.current < health.max_health, "then it does again")

	# Hit while taking a pill: no perk, points back.
	points.total = 1500
	_stand_at(by_id[&"rebuy"])
	await _frames(5)
	by_id[&"rebuy"].use(_player)
	await _frames(30)
	_check(_player._pill.cancel(), "a pill can be interrupted")
	_check(not _player._pill._sounds.any(func(s: Node) -> bool: return s.playing), "which also stops its sounds")
	await _frames(180)
	_check(not _player.perks.has(&"rebuy"), "and then there's no perk")


func _pictures(machines: Array, folder: String) -> void:
	root.get_node("/root/DevTools").visible = false
	_player.set_physics_process(false)
	_player.set_process_unhandled_input(false)   # the real mouse mustn't turn the view
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_player.head.rotation = Vector3.ZERO
	for m: Node3D in machines:
		_player.global_position = m.global_position + m.global_basis.z * 3.4 + m.global_basis.x * 0.9
		_player.rotation.y = m.global_rotation.y + 0.22
		await create_timer(0.5).timeout
		await _shot(folder, "machine_" + m.perk)
	_stand_at(machines[0])
	await create_timer(0.3).timeout
	await _shot(folder, "prompt")
	machines[0]._spin = 0.0
	await create_timer(0.45).timeout
	await _shot(folder, "spinning")
	for m: Node3D in machines:
		_player.global_position = m.global_position + m.global_basis.z * 1.5 + m.global_basis.x * 0.45
		_player.rotation.y = m.global_rotation.y + 0.25
		_player.head.rotation.x = -0.35
		m._spin = 0.0
		await create_timer(1.8).timeout
		await _shot(folder, "landed_" + m.perk)
	_player.head.rotation.x = 0.0
	_stand_at(machines[0])
	_player.rotation.y += PI
	_player.take_pill(&"full_house")
	var pill: Node = _player._pill
	pill.set_process(false)
	for t: float in [0.24, 0.31, 0.44, 0.5, 0.58, 0.74]:
		pill._t = t
		pill._place()
		await create_timer(0.1).timeout
		await _shot(folder, "pill_%02d" % roundi(t * 100))


func _shot(folder: String, shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(shot_name + ".png"))
