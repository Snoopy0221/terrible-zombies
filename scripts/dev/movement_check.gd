extends SceneTree
## Measures how the player moves, on a small test course built here in code (no
## map needed): time to top speed, stopping, reversing, the jump's height and
## time in the air, air control, coyote time and jump buffering, how far the view
## dips on landing, ramps and kerbs without false landings, and that nothing in
## the camera or the gun jumps from one drawn frame to the next. Everything is
## done with the real input actions, at 30, 60 and 144 drawn frames a second
## (three runs of the game one after the other), and the three must agree.
##   godot --path . --script res://scripts/dev/movement_check.gd
## With --headless it skips aiming and shooting (the mouse can't be captured there).
## About a minute in a window, half that without. Exits with code 1 if a check fails.

const FPS := [30, 60, 144]
const DECK := 4.25                    ## m, a garage storey
const RAMP_AT := Vector3(20.0, 0.0, 0.0)
const DECK_AT := Vector3(-20.0, 0.0, 0.0)
const KERB_AT := Vector3(40.0, 0.0, 0.0)
const LEDGE_AT := Vector3(-50.0, 0.0, 0.0)
const LEDGES := [0.9, 1.0, 1.05, 1.1, 1.15, 1.2, 1.25, 1.3]

var _failures := 0
var _child := 0                       ## this run's frames a second; 0 = the parent
var _out := ""
var _m := {}                          ## what this run measured
var _player: CharacterBody3D
var _camera: Camera3D
var _tick := 1.0 / 60.0
var _landings: Array[float] = []
var _aim_off := 0.0                   ## worst gap between the true aim and the head, inside a tick
# Drawn-frame speeds, while _watching.
var _watching := ""
var _peak := {}                       ## what -> Vector3(camera m/s, gun m/s, gun rad/s), against the body
var _last := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("fps="):
			_child = int(a.trim_prefix("fps="))
		elif a.begins_with("out="):
			_out = a.trim_prefix("out=")
	if _child > 0:
		_run_child()
	else:
		_run_parent.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


# --- The parent: starts a run for each frame rate and judges the numbers ----------

func _run_parent() -> void:
	print("MOVEMENT CHECK")
	var headless := DisplayServer.get_name() == "headless"
	var runs := {}
	for fps: int in FPS:
		var path := OS.get_user_data_dir() + "/movement_check_%d_%d.json" % [OS.get_process_id(), fps]
		var args := ["--path", ProjectSettings.globalize_path("res://"), "--fixed-fps", str(fps), "--disable-vsync",
				"--resolution", "640x360", "--script", "res://scripts/dev/movement_check.gd", "--", "fps=%d" % fps, "out=" + path]
		if headless:
			args.push_front("--headless")
		var said := []
		OS.execute(OS.get_executable_path(), args, said, true)
		var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		DirAccess.remove_absolute(path)
		if result == null:
			_check(false, "the %d fps run finished" % fps)
			print("\n".join(said).right(3000))
		else:
			runs[fps] = result
	for fps: int in runs:
		print("At %d drawn frames a second:" % fps)
		_judge(runs[fps])
	if runs.size() == FPS.size():
		print("The same at every frame rate:")
		for key: String in runs[60]:
			if key.begins_with("peak") or key.begins_with("window") or typeof(runs[60][key]) != TYPE_FLOAT:
				continue
			var a: float = runs[30][key]
			var b: float = runs[60][key]
			var c: float = runs[144][key]
			var gap := maxf(absf(a - b), absf(c - b))
			# Ticks can fall one either side of a drawn frame; the view is only seen when drawn.
			var allowed := 0.035 if key.ends_with("_s") else maxf(0.12 * absf(b), 0.006) if key.begins_with("dip") else maxf(0.03 * absf(b), 0.02)
			if key.ends_with("_m") and not key.begins_with("dip"):
				allowed = maxf(allowed, 0.12)
			_check(gap <= allowed, "%s  %.3f / %.3f / %.3f" % [key, a, b, c])
	print("MOVEMENT CHECK: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _between(m: Dictionary, key: String, low: float, high: float, what: String) -> void:
	var v: float = m.get(key, NAN)
	_check(v >= low and v <= high, "%s: %.3f (%.2f to %.2f)" % [what, v, low, high])


func _judge(m: Dictionary) -> void:
	_between(m, "walk_top", 4.2, 4.3, "walking speed, m/s")
	_between(m, "sprint_top", 6.75, 6.85, "sprinting speed, m/s")
	_between(m, "walk_up_s", 0.05, 0.22, "standing to 95% of a walk, s")
	_between(m, "sprint_up_s", 0.3, 0.7, "standing to 95% of a sprint, s")
	_between(m, "walk_stop_s", 0.1, 0.27, "walk to a stop, s")
	_between(m, "sprint_stop_s", 0.2, 0.42, "sprint to a stop, s")
	_between(m, "sprint_stop_m", 0.4, 1.25, "sprint to a stop, m")
	_between(m, "reverse_zero_s", 0.08, 0.25, "walking forward, then back: momentum gone after, s")
	_between(m, "reverse_full_s", 0.2, 0.45, "...and backing at full pace after, s")
	_between(m, "jump_apex_m", 1.0, 1.08, "jump height, m")
	_between(m, "jump_air_s", 0.7, 0.95, "jump, time in the air, s")
	_between(m, "tap_apex_m", 0.55, 0.95, "tapped jump, height, m")
	_check(m.jump_rise_s > m.jump_fall_s, "falls faster than it rises (up %.3f s, down %.3f s)" % [m.jump_rise_s, m.jump_fall_s])
	_between(m, "air_reverse", 0.5, 4.0, "walking jump, holding back: still moving forward at, m/s")
	_between(m, "air_start", 0.8, 3.2, "standing jump, holding forward: reaches, m/s")
	_check(m.ledge_m >= 1.1 and m.ledge_m <= 1.2, "highest ledge jumped onto %.2f m (1.10 to 1.20)" % m.ledge_m)
	_check(m.coyote_in, "a jump 0.08 s after walking off an edge works")
	_check(not m.coyote_out, "a jump 0.2 s after walking off an edge doesn't")
	_check(m.buffer_in, "a jump pressed 0.08 s before landing works")
	_check(not m.buffer_out, "a jump pressed 0.25 s before landing doesn't")
	_check(m.dip_kerb_m < 0.012, "stepping off a 0.3 m block barely dips the view (%.3f m)" % m.dip_kerb_m)
	_between(m, "dip_jump_m", 0.02, 0.07, "a jump's landing dips the view, m")
	_between(m, "dip_deck_m", 0.09, 0.2, "a fall from a garage deck dips it, m")
	_check(m.dip_tap_m < m.dip_jump_m and m.dip_jump_m < m.dip_deck_m, "harder landings dip further (tap %.3f, jump %.3f, deck %.3f)" % [m.dip_tap_m, m.dip_jump_m, m.dip_deck_m])
	_between(m, "deck_settle_s", 0.2, 0.75, "the view is back after the deck, s")
	_between(m, "land_keep", 0.7, 0.98, "speed kept through a sprinting jump's landing")
	_between(m, "deck_keep", 0.3, 0.7, "speed kept through a sprint off the deck")
	_check(m.false_landings == 0, "no false landings on the ramps and a 0.12 m kerb, walking or sprinting (%d)" % m.false_landings)
	_check(m.downed_height < 0.05, "going down in midair drops to the floor (%.2f m above it)" % m.downed_height)
	_between(m, "downed_eye", 0.4, 0.75, "the view is down there, m")
	_check(m.up_again and absf(m.up_eye - 1.6) < 0.12, "up again and running, view back at %.2f m" % m.up_eye)
	_check(m.aim_off < 0.0005, "in the physics tick the aim is exactly the head's (%.5f off)" % m.aim_off)
	for key: String in m:
		if key.begins_with("peak_"):
			var p: Array = m[key]
			var hard := key.contains("deck") or key == "peak_downed"   # the view slumps
			_check(p[0] < (4.2 if hard else 1.6) and p[1] < (3.6 if hard else 2.0) and p[2] < 7.0,
					"%s: camera %.2f m/s, gun %.2f m/s, %.2f rad/s against the body" % [key.trim_prefix("peak_"), p[0], p[1], p[2]])
	if m.has("window_shot"):
		_check(m.window_shot < 0.06, "firing in midair, the aim line is where the camera points (%.3f m off at 20 m)" % m.window_shot)
		_check(m.window_aim_off < 0.004, "aimed and still, the sights are on the centre line (%.4f m)" % m.window_aim_off)


# --- A child: one frame rate -------------------------------------------------------

func _run_child() -> void:
	await process_frame
	root.get_node("Config").rounds_autostart = false
	root.get_node("Config").player_carries_all_guns = true
	_tick = 1.0 / Engine.physics_ticks_per_second
	_build_course()
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate()
	current_scene.add_child(_player)
	_camera = _player.get_node("Head/Camera3D")
	_player.set_process_unhandled_input(false)   # someone nudging the mouse would turn the player
	if _player.has_signal("landed"):
		_player.connect("landed", func(impact: float) -> void: _landings.append(impact))
	var probe := Probe.new()
	probe.check = self
	current_scene.add_child(probe)   # after the player, so it runs after it in the tick
	await _ticks(30)

	await _ground()
	await _jumps()
	await _grace()
	await _drops()
	await _slopes()
	await _guns()
	await _downed()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		await _aimed()
	_m["aim_off"] = _aim_off
	for what: String in _peak:
		var p: Vector3 = _peak[what]
		_m["peak_" + what] = [p.x, p.y, p.z]
	var f := FileAccess.open(_out, FileAccess.WRITE)
	f.store_string(JSON.stringify(_m))
	f.close()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit()


class Probe extends Node:
	var check: SceneTree

	func _process(_delta: float) -> void:
		check._watch()

	func _physics_process(_delta: float) -> void:
		if not check._player.is_physics_processing():
			return   # down: nothing is aimed
		var camera: Camera3D = check._camera
		var head := camera.get_parent() as Node3D
		check._aim_off = maxf(check._aim_off, camera.global_position.distance_to(head.global_position))
		check._aim_off = maxf(check._aim_off, camera.global_basis.z.distance_to(head.global_basis.z))


func _build_course() -> void:
	var world := Node3D.new()
	world.name = "Course"
	root.add_child(world)
	current_scene = world
	_box(Vector3(200, 1, 200), Vector3(0, -0.5, 0))
	_box(Vector3(8, DECK, 20), DECK_AT + Vector3(0, DECK * 0.5, 10))   # its edge is at z = 0
	_box(Vector3(6, 0.12, 6), KERB_AT + Vector3(0, 0.06, 0))
	_box(Vector3(6, 0.3, 6), KERB_AT + Vector3(20, 0.15, 0))
	for i in LEDGES.size():
		_box(Vector3(2, LEDGES[i], 4), LEDGE_AT + Vector3(i * 3.0, LEDGES[i] * 0.5, -3.0))   # faces at z = -1
	# Ramps up to 2.1 m and down again: as steep as the garage stairs, and as its car ramps.
	for r in [[RAMP_AT, 30.0], [RAMP_AT + Vector3(8, 0, 0), 15.0]]:
		var run := 2.1 / tan(deg_to_rad(r[1]))
		var shape := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for x in [-2.0, 2.0]:
			pts.append_array([Vector3(x, 0, 0), Vector3(x, 2.1, -run), Vector3(x, 2.1, -run - 3.0), Vector3(x, 0, -run * 2.0 - 3.0)])
		shape.points = pts
		_body(shape, r[0])
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0.0)
	world.add_child(sun)


func _box(size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(shape, at)


func _body(shape: Shape3D, at: Vector3) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = shape
	b.add_child(c)
	b.position = at
	current_scene.add_child(b)


# --- Helpers ---

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _wait(seconds: float) -> void:
	await _ticks(roundi(seconds / _tick))


func _hold(actions: Array) -> void:
	for a: String in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "aim", "fire"]:
		if actions.has(a):
			if not Input.is_action_pressed(a):
				Input.action_press(a)
		elif Input.is_action_pressed(a):
			Input.action_release(a)


func _place(at: Vector3, yaw := 0.0) -> void:
	_watching = ""
	_hold([])
	_player.global_position = at + Vector3.UP * 0.01
	_player.rotation.y = yaw
	_player.velocity = Vector3.ZERO
	await _wait(0.9)


func _flat() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()


func _ahead() -> float:
	return -_player.velocity.z


func _gun() -> Node3D:
	var view: Node3D = _player.current_view()
	return view if view else _player.get_node("Head/Camera3D/Pistol") as Node3D


## Every drawn frame: how fast the camera moves against the (smoothly drawn) body
## and the gun against the camera.
func _watch() -> void:
	if _player == null or not _player.is_inside_tree():
		return
	var gun := _gun()
	# The camera's own offset, with the part that smooths the body between ticks taken out.
	var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var at: Vector3 = _player._tick_prev.lerp(_player._tick_now, f)
	var own: Vector3 = _camera.position - _player.head.global_basis.orthonormalized().inverse() * (at - _player._tick_now)
	var dt := 1.0 / _child
	if _watching != "" and _last.get("watching", "") == _watching and _last.get("gun_node") == gun:
		var p: Vector3 = _peak.get(_watching, Vector3.ZERO)
		p.x = maxf(p.x, (own - (_last.own as Vector3)).length() / dt)
		p.y = maxf(p.y, (gun.position - (_last.gun as Vector3)).length() / dt)
		p.z = maxf(p.z, gun.quaternion.normalized().angle_to((_last.turn as Quaternion).normalized()) / dt)
		_peak[_watching] = p
	_last.own = own
	_last.gun = gun.position
	_last.gun_node = gun
	_last.turn = gun.quaternion
	_last.watching = _watching


# --- Tests ---

func _speed_up(actions: Array, key: String, top: float) -> void:
	await _place(Vector3(0, 0, 30))
	_watching = key
	_hold(actions)
	var t := 0.0
	var reached := NAN
	while t < 1.6:
		await physics_frame
		if is_nan(reached) and _flat() >= top * 0.95:
			reached = t
		t += _tick
	_m[key + "_up_s"] = reached
	_m[key + "_top"] = _flat()
	_hold([])
	var from := _player.global_position
	t = 0.0
	while _flat() > 0.1 and t < 2.0:
		await physics_frame
		t += _tick
	_m[key + "_stop_s"] = t
	_m[key + "_stop_m"] = from.distance_to(_player.global_position)
	await _wait(0.5)


func _ground() -> void:
	await _speed_up(["move_forward"], "walk", 4.25)
	await _speed_up(["move_forward", "sprint"], "sprint", 6.8)
	await _place(Vector3(0, 0, 20))
	_watching = "reverse"
	_hold(["move_forward"])
	await _wait(0.6)
	_hold(["move_back"])
	var t := 0.0
	var zero := NAN
	var full := NAN
	while t < 1.0:
		await physics_frame
		t += _tick
		if is_nan(zero) and _ahead() <= 0.0:
			zero = t
		if is_nan(full) and _ahead() <= -4.25 * 0.95:
			full = t
	_m["reverse_zero_s"] = zero
	_m["reverse_full_s"] = full
	# Weaving, and in and out of the sprint.
	_watching = "weave"
	for keys in [["move_left"], ["move_right"], ["move_forward", "sprint"], ["move_forward", "move_left", "sprint"],
			["move_forward", "move_right", "sprint"], ["move_forward"], ["move_right"], ["move_forward", "sprint"], []]:
		_hold(keys)
		await _wait(0.35)


## Jumps now, holding `keys` too, and returns [apex, rise time, air time, distance, least and most speed ahead].
func _jump(keys: Array, hold := 0.5, then: Array = []) -> Array:
	var from := _player.global_position
	_hold(keys + ["jump"])
	var t := 0.0
	var apex := 0.0
	var rise := 0.0
	var low := INF
	var high := -INF
	while t < 3.0:
		await physics_frame
		t += _tick
		if t >= hold or not then.is_empty():
			_hold((then if not then.is_empty() else keys) + (["jump"] if t < hold else []))
		var y := _player.global_position.y - from.y
		if y > apex:
			apex = y
			rise = t
		low = minf(low, _ahead())
		high = maxf(high, _ahead())
		if t > 0.1 and _player.is_on_floor():
			break
	return [apex, rise, t, Vector2(_player.global_position.x - from.x, _player.global_position.z - from.z).length(), low, high]


## Lowest the view dips over the next second, and when it's back within 4 mm.
func _dip() -> Array:
	var low := 0.0
	var back := 0.0
	var t := 0.0
	while t < 1.0:
		await process_frame
		t += 1.0 / _child
		var y: float = (_last.own as Vector3).y
		low = minf(low, y)
		if absf(y) > 0.004:
			back = t
	return [-low, back]


func _jumps() -> void:
	await _place(Vector3(0, 0, 10))
	_watching = "jump"
	var j := await _jump([])
	_m["jump_apex_m"] = j[0]
	_m["jump_rise_s"] = j[1]
	_m["jump_fall_s"] = j[2] - j[1]
	_m["jump_air_s"] = j[2]
	_m["dip_jump_m"] = (await _dip())[0]
	await _place(Vector3(0, 0, 10))
	_watching = "tap"
	j = await _jump([], 0.05)
	_m["tap_apex_m"] = j[0]
	_m["dip_tap_m"] = (await _dip())[0]
	# Sprinting jump: how far, and how much speed the landing takes.
	await _place(Vector3(0, 0, 20))
	_watching = "sprint_jump"
	_hold(["move_forward", "sprint"])
	await _wait(1.2)
	j = await _jump(["move_forward", "sprint"])
	_m["sprint_jump_m"] = j[3]
	_m["land_keep"] = _flat() / j[5]
	_hold(["move_forward", "sprint"])
	await _wait(0.6)
	await _place(Vector3(0, 0, 10))
	_hold(["move_forward"])
	await _wait(0.6)
	j = await _jump(["move_forward"], 0.5, ["move_back"])
	# The landing tick itself is on the ground: the least speed is taken a tick before.
	_m["air_reverse"] = j[4]
	await _place(Vector3(0, 0, 10))
	j = await _jump(["move_forward"])
	_m["air_start"] = j[5]
	# Ledges: stand close, jump, push forward.
	var highest := 0.0
	for i in LEDGES.size():
		await _place(LEDGE_AT + Vector3(i * 3.0, 0.0, -0.45))
		_hold(["move_forward", "jump"])
		await _wait(1.0)
		if _player.global_position.y > LEDGES[i] - 0.05:
			highest = maxf(highest, LEDGES[i])
	_m["ledge_m"] = highest


## Coyote time and buffering.
func _grace() -> void:
	for late in [[5, "coyote_in"], [12, "coyote_out"]]:
		await _place(DECK_AT + Vector3(0, DECK, 2.0))
		_hold(["move_forward"])
		var t := 0
		while _player.is_on_floor() and t < 120:
			await physics_frame
			t += 1
		await _ticks(late[0] - 1)
		var y := _player.global_position.y
		_hold(["move_forward", "jump"])
		await _ticks(8)
		_m[late[1]] = _player.global_position.y > y + 0.1
	for early in [[0.08, "buffer_in"], [0.25, "buffer_out"]]:
		await _place(Vector3(0, 0, 10))
		var air: float = _m.jump_air_s
		_hold(["jump"])
		await _wait(0.4)
		_hold([])
		await _wait(air - 0.4 - early[0])
		_hold(["jump"])
		await _wait(early[0] + 0.15)
		_m[early[1]] = _player.global_position.y > 0.2


func _drops() -> void:
	# Straight down: put in the air above the floor, as if just stepped off.
	for d in [[0.3, "dip_kerb_m", "drop_kerb"], [DECK, "dip_deck_m", "drop_deck"]]:
		await _place(Vector3(0, d[0], 10))
		# _place waits it out; again, watched from the start.
		_player.global_position = Vector3(0, d[0], 10)
		_player.velocity = Vector3.ZERO
		await physics_frame
		await physics_frame
		_watching = d[2]
		while not _player.is_on_floor():
			await physics_frame
		var dip := await _dip()
		_m[d[1]] = dip[0]
		if d[0] == DECK:
			_m["deck_settle_s"] = dip[1]
	# Sprinting off the deck and on.
	await _place(DECK_AT + Vector3(0, DECK, 9.0))
	_watching = "deck_sprint"
	_hold(["move_forward", "sprint"])
	while _player.global_position.y > DECK - 0.5:
		await physics_frame
	var before := _flat()
	while not _player.is_on_floor():
		await physics_frame
	_m["deck_keep"] = _flat() / before
	await _wait(1.0)


func _slopes() -> void:
	_landings.clear()
	for keys in [["move_forward"], ["move_forward", "sprint"]]:
		for at in [RAMP_AT, RAMP_AT + Vector3(8, 0, 0), KERB_AT + Vector3(0, 0, 4)]:
			await _place(at + Vector3(0, 0, 2))
			_landings.clear()
			_watching = "slopes"
			_hold(keys)
			await _wait(5.0 if at != KERB_AT + Vector3(0, 0, 4) else 3.0)
			_m["false_landings"] = _m.get("false_landings", 0) + _landings.size()


## The long guns through a sprint, a jump out of it, landing and stopping.
func _guns() -> void:
	for id in ["ak74u", "spas12"]:
		var index := -1
		for i in _player.weapons.size():
			if _player.weapons[i].resource_path.contains(id):
				index = i
		await _place(Vector3(0, 0, 40))
		_player.switch_weapon(index)
		await _wait(1.0)
		_watching = id
		_hold(["move_forward", "sprint"])
		await _wait(1.0)
		await _jump(["move_forward", "sprint"])
		await _wait(0.5)
		_hold(["move_forward"])
		await _wait(0.4)
		_hold([])
		await _wait(0.6)
	await _place(Vector3(0, 0, 40))
	_player.switch_weapon(0)
	await _wait(1.0)


## Rebuy: going down in the middle of a sprinting jump, and getting back up.
func _downed() -> void:
	await _place(Vector3(0, 0, 40))
	_player.perks.gain(&"rebuy")
	_hold(["move_forward", "sprint"])
	await _wait(0.8)
	_hold(["move_forward", "sprint", "jump"])
	await _wait(0.4)
	_watching = "downed"
	_player.health.damage(10000.0)
	await _wait(1.2)
	_m["downed_height"] = _player.global_position.y
	_m["downed_eye"] = _camera.global_position.y - _player.global_position.y
	await _wait(root.get_node("Config").perk_rebuy_time + 1.0)
	_watching = ""
	_m["up_again"] = _player.is_alive() and _flat() > 6.0   # the keys are still held
	_m["up_eye"] = _camera.global_position.y - _player.global_position.y
	_player.set_process_unhandled_input(false)
	_hold([])


## In a window only: aiming out of a sprint, and a shot in midair.
func _aimed() -> void:
	await _place(Vector3(0, 0, 20))
	_watching = "aim"
	_hold(["move_forward", "sprint"])
	await _wait(0.8)
	_hold(["move_forward", "sprint", "aim"])
	await _wait(0.5)
	_hold(["move_forward", "sprint"])
	await _wait(0.5)
	_hold(["move_forward", "aim"])
	await _wait(0.4)
	await _jump(["move_forward", "aim"])
	_hold(["aim"])
	await _wait(1.0)
	var pistol := _player.get_node("Head/Camera3D/Pistol") as Node3D
	_m["window_aim_off"] = Vector2(pistol.position.x, pistol.position.y + 0.0235).length()
	_watching = ""
	# A wall 20 m ahead; the shot against the middle of the screen as last drawn.
	await _place(Vector3(0, 0, 10))
	_box(Vector3(20, 10, 1), Vector3(0, 5, -10.5))
	var weapon: Resource = _player.weapons[0].duplicate()
	weapon.spread_degrees = 0.0
	_player.weapons[0] = weapon
	_player.primary_weapon = weapon
	_hold(["jump"])
	await _wait(0.3)
	var ammo: int = _player.ammo_in_magazine
	_hold(["jump", "fire"])
	await physics_frame
	var hit: Vector3 = _player._aim_point(_player.head.global_position, -_player.head.global_basis.z, 100.0)
	await process_frame
	var from := _camera.global_position
	var seen: Vector3 = from - _camera.global_basis.z * ((from.z + 10.0) / _camera.global_basis.z.z)
	_m["window_shot"] = hit.distance_to(seen) if _player.ammo_in_magazine < ammo else 99.0
	_hold([])
