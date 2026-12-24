extends SceneTree
## Checks that you see every zombie hit and that a crowd can't kill you at once:
## one zombie on each side, then 12 around you. Each hit must show a marker
## pointing at the zombie and blood on the screen; hits must be at least
## Config.player_hit_gap apart; everyone in reach must get a turn.
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/player_hits_check.gd -- [screenshot_dir]
## (Leave --headless out for screenshots.) Exits with code 1 if a check fails.
var _player: Node3D
var _config: Node
var _marker: Node
var _blood: Node
var _hits: Array[Dictionary] = []   # {frame, attacker, marked, blood}
var _died_at := -1
var _warned := {}                   # zombie: physics frame its warning began
var _fails := 0
var _out := ""
var _start := Vector3.ZERO


func _initialize() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_fails += 1


func _on_hurt(hit) -> void:
	_hits.append({frame = Engine.get_physics_frames(), attacker = hit.attacker, name = str(hit.attacker.name), dir = hit.direction})


func _zombie(angle: float, dist: float) -> Node3D:
	var z: Node3D = (load("res://scenes/zombie.tscn") as PackedScene).instantiate()
	z.setup_for_round(1.0, 1.0, 0)
	z.position = _start + Vector3(sin(angle), 0.0, -cos(angle)) * dist   # 0 = in front, + = right
	current_scene.add_child(z)
	return z


func _clear() -> void:
	for z in get_nodes_in_group("zombies"):
		z.queue_free()
	_hits.clear()
	_warned.clear()
	for i in 150: await physics_frame   # markers and blood fade


func _snap(name: String) -> void:
	if _out != "":
		for i in 4: await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [_out, name])


func _hold_still() -> void:
	_player.global_position = _start
	_player.velocity = Vector3.ZERO
	_player.rotation.y = 0.0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else ""
	await process_frame
	_config = root.get_node("/root/Config")
	_config.rounds_autostart = false
	root.get_node("/root/DevTools").visible = false
	root.gui_disable_input = true
	if _out != "":
		root.position = DisplayServer.screen_get_position(0)
	change_scene_to_file("res://scenes/casino.tscn")
	for i in 90: await physics_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_player = current_scene.get_node("Player")
	_marker = current_scene.get_node("HitIndicator")
	_blood = current_scene.get_node("DamageOverlay")
	_player.hurt.connect(_on_hurt)
	_player.swipe_coming.connect(func(who: Node3D, _from: Vector3, _key: int) -> void:
		if not _warned.has(who): _warned[who] = Engine.get_physics_frames())
	_player.health.died.connect(func() -> void: _died_at = Engine.get_physics_frames())
	_start = (current_scene.get_node("PlayerSpawn") as Node3D).global_position
	var gap: float = _config.get("player_hit_gap") if _config.get("player_hit_gap") != null else 0.0

	# One zombie at a time, from each side.
	_player.health.max_health = 1e9
	_player.health.reset()
	for side: Array in [["front", 0.0], ["right", PI / 2], ["behind", PI], ["left", -PI / 2]]:
		_zombie(side[1], 1.3)
		for i in 400:
			_hold_still()
			await physics_frame
			if not _hits.is_empty(): break
			if _out != "" and side[0] == "right" and _warned.size() > 0 and Engine.get_physics_frames() - int(_warned.values()[0]) == 24: await _snap("warning")
		await process_frame
		await process_frame
		_check(not _hits.is_empty(), "%s: the zombie hits" % side[0])
		if not _hits.is_empty():
			var ahead: float = (_hits[0].frame - int(_warned.get(_hits[0].attacker, _hits[0].frame))) / 60.0
			_check(ahead >= 0.55, "%s: warned %.2f s before it" % [side[0], ahead])
			_check(_marker._marks.size() == 1 and _marker._marks[0].attacker == _hits[0].attacker, "%s: a marker for it" % side[0])
			_check(_blood._flash > 0.3, "%s: blood on the screen (%.2f)" % [side[0], _blood._flash])
			for i in 12: await physics_frame
			await _snap(side[0])
		await _clear()

	# A crowd that can't kill: everyone who's in reach gets a turn, none share one.
	for i in 12: _zombie(TAU * i / 12.0, 1.3 if i % 2 == 0 else 2.0)
	var most := 0
	for i in 1500:
		_hold_still()
		await physics_frame
		most = maxi(most, _marker._marks.size())
		if i == 420: await _snap("crowd")
	var closest := 1e9
	var who := {}
	for i in _hits.size():
		who[_hits[i].name] = true
		if i > 0: closest = minf(closest, (_hits[i].frame - _hits[i - 1].frame) / 60.0)
	print("  crowd: %d hits from %d zombies in 25 s, closest two %.2f s apart, up to %d markers" % [_hits.size(), who.size(), closest, most])
	_check(_hits.size() >= 10, "the crowd keeps hitting")
	_check(closest >= gap - 0.02 and closest > 0.5, "no two hits at once")
	_check(who.size() >= 10, "nearly every zombie gets its turn")
	await _clear()

	# A crowd that can: how long from the first hit to going down.
	_player.health.max_health = _config.player_max_health
	_player.health.reset()
	_died_at = -1
	for i in 12: _zombie(TAU * i / 12.0, 1.3 if i % 2 == 0 else 2.0)
	for i in 1200:
		_hold_still()
		await physics_frame
		if _died_at >= 0: break
	_check(_died_at >= 0, "a crowd still kills you if you stand there")
	if _died_at >= 0:
		var took := (_died_at - int(_hits[0].frame)) / 60.0
		print("  first hit to death: %.2f s, %d hits" % [took, _hits.size()])
		_check(took >= 5.0, "death isn't instant")
		_check(_hits.size() == _config.player_hits_to_die, "it takes %d hits" % _config.player_hits_to_die)
	print("PLAYER HITS CHECK: %s" % ("all passed" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails else 0)
