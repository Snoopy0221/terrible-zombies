extends SceneTree
## Checks XP and levels: the level curve, what a game earns, that dying pays it
## out once and saves it, and that the next game starts from zero.
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/leveling_check.gd
## With a folder after -- (and no --headless) it also saves pictures.
## Saves to its own file, never to your real records.

const SAVE := "user://leveling_check.cfg"

var _failures := 0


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
	var settings := root.get_node("/root/GameSettings")
	settings.path = SAVE
	settings.total_xp = 0
	var progress := root.get_node("/root/Progress")
	var config := root.get_node("/root/Config")
	var events := root.get_node("/root/Events")
	var rounds := root.get_node("/root/RoundManager")
	var args := OS.get_cmdline_user_args()
	var first: int = config.xp_level_base

	_check(progress.level_info(0).level == 1, "you start at level 1")
	_check(progress.level_info(first - 1).level == 1 and progress.level_info(first).level == 2,
			"level 2 at exactly %d XP" % first)
	var last := 1
	for xp in range(0, 60000, 50):
		var info: Dictionary = progress.level_info(xp)
		if info.level < last or info.into < 0 or info.into >= info.needed:
			_check(false, "the level curve breaks at %d XP" % xp)
			break
		last = info.level

	if not args.is_empty():
		settings.total_xp = 1000
		change_scene_to_file("res://scenes/ui/main_menu.tscn")
		await create_timer(1.0).timeout
		await _shot(args[0], "menu")
		settings.total_xp = 0

	config.rounds.first_round_delay = 0.1
	change_scene_to_file("res://scenes/casino.tscn")
	await _frames(120)
	root.get_node("/root/DevTools").ai_frozen = true
	_check(rounds.round_number == 1, "round 1 is running")
	_check(progress.earned() == 0, "a new game has earned nothing")

	# One real kill through the damage path.
	var player: Node3D = get_first_node_in_group("player")
	var hit_script: Script = load("res://scripts/combat/hit.gd")
	var zombie: Node3D = rounds.spawn_extra()
	await _frames(10)
	root.get_node("/root/Combat").apply_hit(zombie, hit_script.new(player, 0, 99999.0, 0.0,
			zombie.global_position + Vector3.UP, Vector3.FORWARD, 1))
	_check(not zombie.is_alive() and progress.earned() == config.xp_kill, "a kill is worth %d XP" % config.xp_kill)
	for i in 20:
		events.points_changed.emit(0, 0, &"headshot")
	events.points_changed.emit(0, 0, &"hit")
	events.points_changed.emit(0, 0, &"melee_kill")
	events.round_ended.emit(1, 1.0)
	events.round_ended.emit(2, 1.0)
	var want: int = config.xp_kill + 20 * config.xp_headshot_kill + config.xp_melee_kill + 3 * config.xp_round
	_check(progress.earned() == want, "the game has earned %d XP (%d)" % [want, progress.earned()])

	settings.total_xp = first - 100
	player.health.died.emit()
	_check(settings.total_xp == first - 100 + want, "dying pays it out")
	_check(progress.earned() == 0, "and only once")
	var saved := ConfigFile.new()
	saved.load(SAVE)
	_check(saved.get_value("records", "total_xp", 0) == settings.total_xp, "it's saved")
	var old_scene := current_scene
	_check(old_scene.get_children().any(func(n: Node) -> bool:
			return n.get_script() != null and n.get_script().resource_path.ends_with("xp_summary.gd")), "the summary is up")
	if not args.is_empty():
		await create_timer(3.2).timeout
		await _shot(args[0], "summary")

	await _frames(int(config.game_over_time * 60.0) + 120)
	_check(is_instance_valid(current_scene) and not is_instance_valid(old_scene), "the game restarts")
	_check(progress.earned() == 0, "from no XP earned")
	_check(settings.total_xp == first - 100 + want, "and the total is kept")

	# Closing the window mid-game.
	events.points_changed.emit(0, 0, &"kill")
	progress.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_check(settings.total_xp == first - 100 + want + config.xp_kill, "closing the window keeps the XP too")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("LEVELING CHECK: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _shot(folder: String, shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(shot_name + ".png"))
