extends CanvasLayer
## Dev tools (autoload: DevTools). An on-screen readout plus hotkeys:
##   F1  spawn an extra zombie with this round's stats (it counts toward the round)
##   F2  freeze / unfreeze zombie AI
##   F3  slow motion on / off
##   F4  restart the scene (back to round 1)
##   F5  skip to the next round   F6  skip ahead 5 rounds
##   F12 hide / show this overlay
## In release builds (exported without debug) the overlay starts hidden and the
## hotkeys are off, so players can't skip rounds or spawn zombies.

const MAX_ZOMBIE_LINES := 8

var ai_frozen := false

var _label: Label
var _last_hit := "-"


func _ready() -> void:
	layer = 100
	if not OS.is_debug_build():
		visible = false
		set_process_unhandled_input(false)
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
	lines.append(_round_text())
	lines.append("Last hit: " + _last_hit)
	var zombies := get_tree().get_nodes_in_group("zombies")
	for i in mini(zombies.size(), MAX_ZOMBIE_LINES):
		lines.append(zombies[i].get_debug_text())
	if zombies.size() > MAX_ZOMBIE_LINES:
		lines.append("(+%d more)" % (zombies.size() - MAX_ZOMBIE_LINES))
	lines.append("[F1] spawn zombie  [F2] freeze AI  [F3] slow-mo  [F4] restart  [F5] next round  [F6] +5 rounds  [F12] hide")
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
			get_tree().reload_current_scene()  # the map restarts the rounds
		KEY_F5:
			RoundManager.skip_rounds(1)
		KEY_F6:
			RoundManager.skip_rounds(5)
		KEY_F12:
			visible = not visible


func spawn_zombie() -> Node3D:
	return RoundManager.spawn_extra()


func _round_text() -> String:
	var rm := RoundManager
	var curves := Config.rounds
	var r := maxi(rm.round_number, 1)
	var w := curves.speed_weights(r)
	return "Round %d %s  left %d (alive %d, queued %d, cap %d)  HP x%.2f  walk/jog/run %d/%d/%d%%  spawn %.2fs" % [
			rm.round_number, RoundManager.Phase.keys()[rm.phase], rm.remaining, rm.alive_count(),
			rm.to_spawn, curves.max_alive(rm.player_count(), Config.max_active_zombies),
			curves.health_multiplier(r), roundi(w[0] * 100.0), roundi(w[1] * 100.0),
			roundi(w[2] * 100.0), curves.spawn_delay(r)]


func _on_hit_applied(target: Node, hit: Hit) -> void:
	_last_hit = "%s -> %s  %s %s  damage %.0f  impulse %.1f" % [
			hit.attacker.name if is_instance_valid(hit.attacker) else "?", target.name,
			Hit.Kind.keys()[hit.kind], Hit.Region.keys()[hit.region], hit.damage, hit.impulse]
