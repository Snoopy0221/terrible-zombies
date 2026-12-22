extends SceneTree
## Screenshots of the first-person hands on every gun, for checking placement:
## for each gun a first-person view, a close side view, a view from below and a
## reload frame, with the hands coloured for one character.
##   godot --path . --script res://scripts/dev/hands_check.gd -- <out dir> [look 0-3] [gun name filter]
var out := ""


func _initialize() -> void:
	_run()


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out + "/" + name + ".png")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var look := int(args[1]) if args.size() > 1 else 0
	var only := args[2] if args.size() > 2 else ""
	await process_frame
	root.get_node("/root/Config").rounds_autostart = false
	root.get_node("/root/DevTools").visible = false
	change_scene_to_file("res://scenes/casino.tscn")
	for i in 40: await process_frame
	root.get_node("/root/Net").set("_offline_look", look)   # the character whose hands we see
	load("res://scripts/weapons/fp_hands.gd").set_look(look)
	var player: Node3D = get_first_node_in_group("player")
	player.global_position = Vector3(0, 0, -7.5)
	player.rotation.y = 0.0
	var cam: Camera3D = player.get_node("Head/Camera3D")
	var body := player.get_node_or_null("Body") as Node3D
	if body:
		body.visible = false
	var side := Camera3D.new()
	side.fov = 30.0
	current_scene.add_child(side)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 3.0
	lamp.light_energy = 0.35
	current_scene.add_child(lamp)
	var list: Array = player.get("weapons")
	for i in list.size():
		var w = list[i]
		var key: String = w.resource_path.get_file().get_basename()
		if only != "" and not key.contains(only):
			continue
		player.give_weapon(w)
		player.switch_weapon(i)
		for f in 50: await process_frame
		var tag := "%s_l%d" % [key, look]
		lamp.global_position = cam.global_position + cam.global_basis * Vector3(0.6, 0.3, -0.2)
		cam.current = true
		await _shot(tag + "_1fp")
		var view = player.current_view()
		var target: Vector3 = view.global_position if view else cam.global_position + cam.global_basis * Vector3(0.18, -0.16, -0.36)
		side.global_position = target + cam.global_basis * Vector3(1.0, 0.05, -0.05)
		side.look_at(target, cam.global_basis.y)
		lamp.global_position = target + cam.global_basis * Vector3(0.5, 0.4, 0.2)
		side.current = true
		await _shot(tag + "_2side")
		side.global_position = target + cam.global_basis * Vector3(-0.9, -0.55, -0.2)
		side.look_at(target, cam.global_basis.y)
		lamp.global_position = target + cam.global_basis * Vector3(-0.4, -0.4, 0.1)
		await _shot(tag + "_3under")
		cam.current = true
		lamp.global_position = cam.global_position + cam.global_basis * Vector3(0.6, 0.3, -0.2)
		Input.action_press("fire"); await process_frame; await process_frame; Input.action_release("fire")
		for f in 20: await process_frame
		Input.action_press("reload"); await process_frame; Input.action_release("reload")
		await create_timer(maxf(0.3, float(w.reload_time) * 0.5)).timeout
		await _shot(tag + "_4reload")
		await create_timer(float(w.reload_time) + 0.5).timeout
	if only == "" or "knife".contains(only):
		cam.current = true
		for t in [0.06, 0.12, 0.2]:
			Input.action_press("melee"); await process_frame; Input.action_release("melee")
			await create_timer(t).timeout
			await _shot("knife_l%d_%dms" % [look, int(t * 1000)])
			await create_timer(1.0).timeout
		var kp: Node3D = player.get_node("Head/Camera3D/KnifePivot")
		Input.action_press("melee"); await process_frame; Input.action_release("melee")
		await create_timer(0.1).timeout
		side.global_position = kp.global_position + cam.global_basis * Vector3(0.7, 0.1, 0.0)
		side.look_at(kp.global_position, cam.global_basis.y)
		side.current = true
		await _shot("knife_l%d_side" % look)
	quit(0)
