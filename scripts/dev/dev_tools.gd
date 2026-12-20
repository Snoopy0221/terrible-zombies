extends CanvasLayer
## Dev tools (autoload: DevTools). An on-screen readout plus hotkeys:
##   F1  spawn a zombie at a random spawn point away from the player
##   F2  freeze / unfreeze zombie AI
##   F3  slow motion on / off
##   F4  restart the scene
##   F12 hide / show this overlay

const ZOMBIE_SCENE_PATH := "res://scenes/zombie.tscn"

var ai_frozen := false

var _label: Label
var _last_hit := "-"


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.position = Vector2(10, 8)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	Events.hit_applied.connect(_on_hit_applied)


func _process(_delta: float) -> void:
	if not visible:
		return
	var lines := PackedStringArray()
	lines.append("FPS %d   time x%.2f%s   ragdolls %d/%d" % [Engine.get_frames_per_second(),
			Engine.time_scale, "   AI FROZEN" if ai_frozen else "",
			Zombie.active_ragdolls, Config.max_simultaneous_ragdolls])
	var player := get_tree().get_first_node_in_group("player")
	if player and player.get("health"):
		lines.append("Player HP %d / %d" % [player.health.current, player.health.max_health])
	lines.append("Last hit: " + _last_hit)
	for zombie in get_tree().get_nodes_in_group("zombies"):
		lines.append(zombie.get_debug_text())
	lines.append("[F1] spawn zombie  [F2] freeze AI  [F3] slow-mo  [F4] restart  [F12] hide")
	_label.text = "\n".join(lines)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_F1:
			spawn_zombie()
		KEY_F2:
			ai_frozen = not ai_frozen
		KEY_F3:
			Engine.time_scale = 1.0 if Engine.time_scale < 1.0 else 0.25
		KEY_F4:
			Engine.time_scale = 1.0
			get_tree().reload_current_scene()
		KEY_F12:
			visible = not visible


func spawn_zombie() -> Node3D:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return null
	var spawns := scene_root.get_node_or_null("ZombieSpawns")
	if spawns == null or spawns.get_child_count() == 0:
		return null
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var candidates: Array[Node3D] = []
	for marker: Node3D in spawns.get_children():
		if player == null or marker.global_position.distance_to(player.global_position) \
				>= Config.min_spawn_distance_from_player:
			candidates.append(marker)
	if candidates.is_empty():
		for marker: Node3D in spawns.get_children():
			candidates.append(marker)
	var zombie: Node3D = load(ZOMBIE_SCENE_PATH).instantiate()
	zombie.position = candidates.pick_random().global_position
	scene_root.add_child(zombie)
	return zombie


func _on_hit_applied(target: Node, hit: Hit) -> void:
	_last_hit = "%s -> %s  %s %s  damage %.0f  impulse %.1f" % [
			hit.attacker.name if is_instance_valid(hit.attacker) else "?", target.name,
			Hit.Kind.keys()[hit.kind], Hit.Region.keys()[hit.region], hit.damage, hit.impulse]
