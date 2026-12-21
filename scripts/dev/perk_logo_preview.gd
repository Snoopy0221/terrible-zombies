extends SceneTree
## Shows the perk cards in the casino map: big cards in front of the player's
## start, and the row of cards on the HUD. Walk up to one and press E to get
## it (its HUD card flips over), E again to give it back. No zombies.
## Only a look at the art: the perks don't do anything here.
##   godot --path . --script res://scripts/dev/perk_logo_preview.gd [-- folder for screenshots]

const SIGN_HEIGHT := 1.15      ## metres
const SIGN_DISTANCE := 3.6     ## from where the player starts
const USE_DISTANCE := 2.0

var _signs := {}               # id -> its stand in the map
var _got := {}
var _player: Node3D
var _prompt: Control
var _events: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	_events = root.get_node("/root/Events")
	root.get_node("/root/Config").rounds_autostart = false
	root.get_node("/root/DevTools").visible = false
	change_scene_to_file("res://scenes/casino.tscn")
	await create_timer(1.5).timeout
	_player = get_first_node_in_group("player") as Node3D
	var forward := -_player.global_basis.z
	var right := _player.global_basis.x
	current_scene.add_child((load("res://scenes/ui/perk_hud.tscn") as PackedScene).instantiate())
	_prompt = HudPrompt.create(current_scene)
	var ids := PerkCard.PERKS.keys()
	for i in ids.size():
		var side := (i - (ids.size() - 1) * 0.5) * 1.25
		var at := _player.global_position + forward * (SIGN_DISTANCE - absf(side) * 0.25) + right * side
		_add_sign(ids[i], at, _player.global_position)
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		process_frame.connect(_update_use)
	else:
		await _take_screenshots(args[0], ids)
		quit()


func _update_use() -> void:
	var near := &""
	var best := USE_DISTANCE
	for id: StringName in _signs:
		var d := _player.global_position.distance_to(_signs[id].global_position)
		if d < best:
			best = d
			near = id
	if near == &"":
		_prompt.text = ""
		return
	var perk: Dictionary = PerkCard.PERKS[near]
	_prompt.text = "Press E to %s %s" % ["give back" if _got.has(near) else "get",
			(perk.name as String).capitalize()]
	if Input.is_action_just_pressed("interact"):
		if _got.erase(near):
			_events.perk_lost.emit(near)
		else:
			_got[near] = true
			_events.perk_gained.emit(near)


func _take_screenshots(folder: String, ids: Array) -> void:
	await create_timer(1.0).timeout
	await _shot(folder, "1_face_down")
	_events.perk_gained.emit(ids[0])
	await create_timer(0.42).timeout
	await _shot(folder, "2_flipping")
	await create_timer(0.8).timeout
	await _shot(folder, "3_shown")
	for id in ids.slice(1):
		_events.perk_gained.emit(id)
	await create_timer(9.0).timeout
	await _shot(folder, "4_last_shown")
	await create_timer(3.0).timeout
	await _shot(folder, "5_all")
	_events.perk_lost.emit(ids[1])
	await create_timer(0.6).timeout
	await _shot(folder, "6_one_lost")


func _shot(folder: String, shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(shot_name + ".png"))


## A perk's card as a texture, for the map: drawn once by the same code as the HUD's.
func _card_texture(id: StringName) -> ViewportTexture:
	const PIXELS := 768
	var view := SubViewport.new()
	view.size = Vector2i(roundi(PIXELS * PerkCard.ASPECT), PIXELS)
	view.transparent_bg = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	current_scene.add_child(view)
	var c := Control.new()
	c.draw.connect(func() -> void:
		PerkCard.draw_face(c, id, Vector2(view.size) * 0.5, PIXELS * 0.94))
	view.add_child(c)
	return view.get_texture()


func _add_sign(id: StringName, at: Vector3, face: Vector3) -> void:
	var perk: Dictionary = PerkCard.PERKS[id]
	var stand := Node3D.new()
	current_scene.add_child(stand)
	stand.global_position = at
	stand.look_at(Vector3(face.x, at.y, face.z), Vector3.UP, true)
	_signs[id] = stand
	var card := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(PerkCard.ASPECT, 1.0) * SIGN_HEIGHT
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true   # the map's fog greys the colours
	mat.albedo_texture = _card_texture(id)
	quad.material = mat
	card.mesh = quad
	card.position.y = 1.75
	stand.add_child(card)
	var title := Label3D.new()
	title.text = perk.name
	title.font = HudStyle.title_font()
	title.font_size = 96
	title.outline_size = 20
	title.pixel_size = 0.0016
	title.modulate = HudStyle.GOLD
	title.position.y = 1.03
	stand.add_child(title)
	var light := OmniLight3D.new()
	light.light_color = perk.glow
	light.light_energy = 1.2
	light.omni_range = 2.5
	light.position = Vector3(0.0, 1.0, 0.5)
	stand.add_child(light)
