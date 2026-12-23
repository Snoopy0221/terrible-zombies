extends CanvasLayer
## Dev tools (autoload: DevTools). An on-screen readout plus hotkeys:
##   F1  spawn an extra zombie with this round's stats (it counts toward the round)
##   F2  freeze / unfreeze zombie AI
##   F3  slow motion on / off
##   F4  restart the scene (back to round 1)
##   F5  skip to the next round   F6  skip ahead 5 rounds
##   F8  mark this spot: saves where you stand and which way you face to
##       dev_marks.txt (project folder when run from the editor), and leaves a
##       numbered arrow on the floor
##   F12 hide / show this overlay
## Launch options (after -- on the command line, debug builds only):
##   --round=N   start the map at round N
##   --gun=NAME  start holding that gun (its file name, e.g. ak74u, mpl)
##   --all-guns  start carrying every gun (keys 1-7)
##   --points=N  start with N points
##   --freeze    start with zombie AI frozen (F2 unfreezes)
## e.g. godot --path . res://scenes/casino.tscn -- --round=30 --gun=ak74u
## In release builds (exported without debug) the overlay starts hidden and the
## hotkeys are off, so players can't skip rounds or spawn zombies.

const MAX_ZOMBIE_LINES := 8
const REFRESH_MS := 200          ## the readout's text is laid out again on every change: a few times a second will do

var ai_frozen := false

var _label: Label
var _next_refresh := 0     # ms: real time, whatever the slow motion
var _last_hit := "-"
var _marks := 0
var _last_mark := ""
var _start_round := 0      # --round=N, applied once the map is up
var _start_gun := ""      # --gun=NAME
var _start_points := -1   # --points=N


func _ready() -> void:
	layer = 100
	if not OS.is_debug_build():
		visible = false
		set_process_unhandled_input(false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.is_debug_build():
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--round="):
				_start_round = arg.get_slice("=", 1).to_int()
			elif arg.begins_with("--gun="):
				_start_gun = arg.get_slice("=", 1).to_lower()
			elif arg.begins_with("--points="):
				_start_points = arg.get_slice("=", 1).to_int()
			elif arg == "--freeze":
				ai_frozen = true
			elif arg == "--all-guns":
				Config.player_carries_all_guns = true
	_label = Label.new()
	_label.position = Vector2(10, 8)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	Events.hit_applied.connect(_on_hit_applied)


func _process(_delta: float) -> void:
	_apply_launch_options()
	if not visible or Time.get_ticks_msec() < _next_refresh:
		return
	_next_refresh = Time.get_ticks_msec() + REFRESH_MS
	var lines := PackedStringArray()
	lines.append("FPS %d   time x%.2f%s   ragdolls %d/%d" % [Engine.get_frames_per_second(),
			Engine.time_scale, "   AI FROZEN" if ai_frozen else "",
			Zombie.active_ragdolls, Config.max_simultaneous_ragdolls])
	var player := get_tree().get_first_node_in_group("player")
	if player and player.get("health"):
		lines.append("Player HP %d / %d" % [player.health.current, player.health.max_health])
	lines.append(_round_text())
	lines.append("Last hit: " + _last_hit)
	if player:
		lines.append("You: %s   facing %s   [F8] mark%s" % [_pos_text(player), _facing_text(player),
				("   last: " + _last_mark) if _last_mark != "" else ""])
	var zombies := get_tree().get_nodes_in_group("zombies")
	for i in mini(zombies.size(), MAX_ZOMBIE_LINES):
		lines.append(zombies[i].get_debug_text())
	if zombies.size() > MAX_ZOMBIE_LINES:
		lines.append("(+%d more)" % (zombies.size() - MAX_ZOMBIE_LINES))
	lines.append("[F1] spawn zombie  [F2] freeze AI  [F3] slow-mo  [F4] restart  [F5] next round  [F6] +5 rounds  [F8] mark spot  [F12] hide")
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
		KEY_F8:
			mark_spot()
		KEY_F12:
			visible = not visible
			_next_refresh = 0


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


# --- Spot marking (F8) -----------------------------------------------------------

## Where F8 saves: the project folder when run from the editor, else user://.
func marks_path() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://dev_marks.txt")
	return ProjectSettings.globalize_path("user://dev_marks.txt")


## Saves the player's spot and facing, and drops a numbered arrow there.
func mark_spot() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	_marks += 1
	var p := player.global_position
	var yaw := rad_to_deg(player.global_rotation.y)
	var map := get_tree().current_scene.scene_file_path.get_file() if get_tree().current_scene else "?"
	var line := "mark %d  map %s  pos (%.2f, %.2f, %.2f)  yaw %.0f deg  facing %s" % [
			_marks, map, p.x, p.y, p.z, yaw, _facing_text(player)]
	var path := marks_path()
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f:
		f.seek_end()
		if _marks == 1:
			f.store_line("# session %s" % Time.get_datetime_string_from_system())
		f.store_line(line)
		f.close()
	print("[DevTools] ", line, "  -> ", path)
	_last_mark = "#%d saved" % _marks
	_drop_arrow(p, player.global_rotation.y, _marks)


func _pos_text(player: Node3D) -> String:
	var p := player.global_position
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


## Compass facing (-Z is north) plus the yaw in degrees.
func _facing_text(player: Node3D) -> String:
	var fwd := -player.global_basis.z
	var deg := fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)   # 0 = north, 90 = east
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	return "%s (%.0f)" % [names[int(round(deg / 45.0)) % 8], deg]


## A glowing arrow on the floor pointing the way the player faced, with its number.
func _drop_arrow(at: Vector3, yaw: float, n: int) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.2, 1.0, 0.4)
	var root := Node3D.new()
	root.name = "DevMark%d" % n
	scene.add_child(root)
	root.global_position = at + Vector3.UP * 0.03
	root.rotation.y = yaw
	var shaft := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.12, 0.02, 0.6)
	box.material = mat
	shaft.mesh = box
	shaft.position = Vector3(0, 0, -0.1)
	root.add_child(shaft)
	var head := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.22
	cone.height = 0.35
	cone.material = mat
	head.mesh = cone
	head.rotation.x = -PI * 0.5   # tip points along -Z (forward)
	head.position = Vector3(0, 0, -0.55)
	root.add_child(head)
	var label := Label3D.new()
	label.text = str(n)
	label.font_size = 64
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.2, 1.0, 0.4)
	label.position = Vector3(0, 0.6, 0)
	root.add_child(label)


## --round / --gun from the command line, once the map and its player are up.
func _apply_launch_options() -> void:
	if _start_round <= 0 and _start_gun == "" and _start_points < 0:
		return
	var player := get_tree().get_first_node_in_group("player")
	if player == null or RoundManager.phase == RoundManager.Phase.IDLE and Config.rounds_autostart:
		return
	if _start_points >= 0 and Points.find(get_tree()):
		var points := Points.find(get_tree())
		points.add(_start_points - points.total, &"dev")
		_start_points = -1
	if _start_round > 0:
		RoundManager.skip_rounds(_start_round - RoundManager.round_number)
		_start_round = 0
	if _start_gun != "":
		var list: Array = player.get("weapons")
		for i in list.size():
			var w: WeaponDef = list[i]
			if w and (w.resource_path.get_file().get_basename().to_lower() == _start_gun \
					or w.display_name.to_lower() == _start_gun):
				player.give_weapon(w)
				player.switch_weapon(i)
				break
		_start_gun = ""
