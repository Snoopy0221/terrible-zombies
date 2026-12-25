extends SceneTree
## Checks the player's slide (player_slide.gd, Config.slide_*) with the real input
## actions: on a small course built here in code, then on the casino's lounge stairs.
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/slide_check.gd
## Without --headless it also aims and shoots in a slide.
## After --: shots=<folder> takes screenshots of a slide in the casino (needs a window);
## window does only what needs one (aiming and shooting, and the shots): some 20 s, and the
## mouse is only captured for the first few.
## It also searches the whole casino for places only a slide can get to: run it after
## changing the map.
## Exits with code 1 if a check fails.

const TICK := 1.0 / 60.0
const STAND_EYE := 1.6
const LOW_AT := Vector3(20, 0, 0)       ## a slab to slide right under
const TUNNEL_AT := Vector3(40, 0, 0)    ## a low tunnel too long for one slide
const TIGHT_AT := Vector3(60, 0, 0)     ## a gap too low even for a slide
const RAMP_AT := Vector3(-20, 0, 0)     ## 30 degrees up, a landing, and down again
const EDGE_AT := Vector3(-40, 0, 0)     ## a 3 m drop
const WALL_AT := Vector3(-60, 0, 0)
const WINDOW_AT := Vector3(80, 0, 0)    ## an opening from 0.7 m up with a player-only pane, as zombies climb in by
const CLEAR := 1.3                      ## m under the slab and in the tunnel

var _failures := 0
var _player: CharacterBody3D
var _config: Node
var _hit: GDScript    ## Hit (named outright it would compile before the autoloads it needs)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _run() -> void:
	var shots := ""
	var window_only := OS.get_cmdline_user_args().has("window")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	await process_frame
	_config = root.get_node("Config")
	_hit = load("res://scripts/combat/hit.gd")
	_config.rounds_autostart = false
	root.get_node("DevTools").ai_frozen = true
	root.get_node("DevTools").set_process_unhandled_input(false)   # a stray F4 would restart the map
	print("SLIDE CHECK")
	_build_course()
	await _new_player()
	if DisplayServer.get_name() != "headless":
		await _aiming()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not window_only:
		await _basics()
		await _pace()
		await _jumping()
		await _ceilings()
		await _ground_shapes()
		await _while_sliding()
		await _going_down()
	change_scene_to_file("res://scenes/casino.tscn")
	await _ticks(60)
	_player = get_first_node_in_group("player")
	_player.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not window_only:
		await _casino()
		await _gaps()
	if shots != "":
		await _shots(shots)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("SLIDE CHECK: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


# --- The course -----------------------------------------------------------------

func _build_course() -> void:
	var world := Node3D.new()
	world.name = "Course"
	root.add_child(world)
	current_scene = world
	_box(Vector3(400, 1, 400), Vector3(0, -0.5, 0))
	_box(Vector3(6, 1, 1.5), LOW_AT + Vector3(0, CLEAR + 0.5, -4))
	_box(Vector3(6, 1, 14), TUNNEL_AT + Vector3(0, CLEAR + 0.5, -9))
	_box(Vector3(6, 1, 3), TIGHT_AT + Vector3(0, 1.0 + 0.5, -5))
	_box(Vector3(8, 6, 1), WALL_AT + Vector3(0, 3, -4))
	_box(Vector3(8, 3, 14), EDGE_AT + Vector3(0, 1.5, 0))   # its edge is at z = -7
	_box(Vector3(8, 0.7, 0.3), WINDOW_AT + Vector3(0, 0.35, -4))
	_box(Vector3(8, 2, 0.3), WINDOW_AT + Vector3(0, 3.7, -4))
	_box(Vector3(8, 2, 0.3), WINDOW_AT + Vector3(0, 1.7, -4), 64)
	var run := 3.0 / tan(deg_to_rad(30.0))
	var shape := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for x in [-3.0, 3.0]:
		pts.append_array([Vector3(x, 0, 0), Vector3(x, 3, -run), Vector3(x, 3, -run - 8.0), Vector3(x, 0, -run * 2.0 - 8.0)])
	shape.points = pts
	_body(shape, RAMP_AT, 1)


func _box(size: Vector3, at: Vector3, layer := 1) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(shape, at, layer)


func _body(shape: Shape3D, at: Vector3, layer: int) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	var c := CollisionShape3D.new()
	c.shape = shape
	b.add_child(c)
	b.position = at
	current_scene.add_child(b)


func _new_player() -> void:
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate()
	current_scene.add_child(_player)
	_player.set_process_unhandled_input(false)   # someone nudging the mouse would turn the player
	await _ticks(20)


# --- Helpers ---------------------------------------------------------------------

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _wait(seconds: float) -> void:
	await _ticks(roundi(seconds / TICK))


func _hold(actions: Array) -> void:
	for a: String in ["move_forward", "move_back", "move_left", "move_right", "sprint", "slide", "jump", "aim", "fire"]:
		if actions.has(a) and not Input.is_action_pressed(a):
			Input.action_press(a)
		elif not actions.has(a) and Input.is_action_pressed(a):
			Input.action_release(a)


func _flat() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()


func _sprint() -> float:
	return _player.sprint_speed * _config.game_pace


func _walk() -> float:
	return _player.walk_speed * _config.game_pace


func _height() -> float:
	return ((_player.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D).height


func _eye() -> float:
	return _player.head.position.y


func _standing() -> bool:
	return is_equal_approx(_height(), 1.8) and absf(_eye() - STAND_EYE) < 0.001 and not _player.slide.active


func _place(at: Vector3, yaw := 0.0) -> void:
	_hold([])
	_player.global_position = at + Vector3.UP * 0.01
	_player.rotation.y = yaw
	_player.velocity = Vector3.ZERO
	await _wait(1.2)   # the cooldown too


## Sprints until up to speed, then taps the slide. `lead` metres before `at`.
func _slide_from(at: Vector3, yaw := 0.0, lead := 4.0) -> void:
	var back := Basis(Vector3.UP, yaw) * Vector3(0, 0, lead)
	await _place(at + back, yaw)
	_hold(["move_forward", "sprint"])
	var t := 0
	while Vector2(_player.global_position.x - at.x, _player.global_position.z - at.z).dot(Vector2(back.x, back.z)) > 0.0 and t < 120:
		await physics_frame
		t += 1
	await _tap()


func _tap(keys: Array = ["move_forward", "sprint"]) -> void:
	_hold(keys + ["slide"])
	await _ticks(2)
	_hold(keys)


## Until the slide is over (at most 2 s): [seconds, metres, top speed].
func _ride() -> Array:
	var from := _player.global_position
	var top := 0.0
	var t := 0.0
	while _player.slide.active and t < 2.0:
		top = maxf(top, _flat())
		await physics_frame
		t += TICK
	return [t, from.distance_to(_player.global_position), top]


# --- Tests -----------------------------------------------------------------------

func _basics() -> void:
	print("Starting and ending:")
	await _place(Vector3(0, 0, 20))
	await _tap([])
	_check(not _player.slide.active, "nothing happens standing still")
	_hold(["move_forward"])
	await _wait(0.6)
	await _tap(["move_forward"])
	_check(not _player.slide.active, "or walking")
	await _place(Vector3(0, 0, 20))
	_hold(["move_back", "sprint"])
	await _wait(0.6)
	await _tap(["move_back", "sprint"])
	_check(not _player.slide.active, "or going backwards")

	await _slide_from(Vector3(0, 0, 20))
	_check(_player.slide.active, "sprinting, it starts")
	var last := _eye()
	var jolt := 0.0
	var speeds: Array[float] = []
	var lowest := last
	while _player.slide.active and speeds.size() < 120:
		speeds.append(_flat())
		await physics_frame
		jolt = maxf(jolt, absf(_eye() - last))
		last = _eye()
		lowest = minf(lowest, last)
	var top: float = speeds.max()
	var end: float = speeds[-1]
	_check(absf(top / _sprint() - _config.slide_speed) < 0.05, "a burst to %.2f m/s (sprint %.2f)" % [top, _sprint()])
	_check(speeds.find(top) < 9 and end < _sprint(), "early on, easing off to %.2f" % end)
	var steady := true
	for i in range(speeds.find(top) + 1, speeds.size()):
		steady = steady and speeds[i] <= speeds[i - 1] + 0.01
	_check(steady, "without a second push")
	_check(absf(speeds.size() * TICK - _config.slide_time) < 0.08, "lasts %.2f s" % (speeds.size() * TICK))
	_check(absf(lowest - _config.slide_eye_height) < 0.02, "the eyes go down to %.2f m" % lowest)
	_check(jolt < 0.16, "smoothly: at most %.0f mm in a tick" % (jolt * 1000.0))
	await _wait(0.6)
	_check(_standing() and absf(_flat() - _sprint()) < 0.05, "ends in a sprint with the keys held (%.2f m/s, eyes %.2f)" % [_flat(), _eye()])

	await _slide_from(Vector3(0, 0, 20))
	_hold(["move_forward"])
	await _ride()
	await _wait(0.6)
	_check(_standing() and absf(_flat() - _walk()) < 0.05, "in a walk without sprint (%.2f m/s)" % _flat())
	await _slide_from(Vector3(0, 0, 20))
	_hold([])
	var r := await _ride()
	_check(r[0] > _config.slide_time - 0.15, "letting go of everything doesn't cut it short (%.2f s)" % r[0])
	await _wait(0.6)
	_check(_standing() and _flat() < 0.05, "and then you stand still")

	await _slide_from(Vector3(0, 0, 20))
	await _ride()
	await _tap()
	_check(not _player.slide.active, "not again straight away")
	await _wait(_config.slide_cooldown)
	await _tap()
	_check(_player.slide.active, "again after the cooldown")
	await _ride()

	# Steering: a little, not a U-turn.
	await _slide_from(Vector3(0, 0, 20))
	_player.rotation.y = -1.2
	await _ride()
	var turned := absf(Vector2(0, -1).angle_to(Vector2(_player.velocity.x, _player.velocity.z)))
	_check(turned > 0.2 and turned <= deg_to_rad(_config.slide_steer) * _config.slide_time + 0.05, "the keys bend it %.0f degrees" % rad_to_deg(turned))


## The fastest a player can get along by sliding, against a sprint and a runner.
func _pace() -> void:
	print("Against sprinting and zombies:")
	var runner: float = 1.59 * _config.game_pace * _config.rounds.run_multiplier
	for jump in [false, true]:
		await _place(Vector3(0, 0, 150))
		_hold(["move_forward", "sprint"])
		await _wait(1.2)
		var from := _player.global_position
		var slides := 0
		var since := 0.0
		for i in 1200:
			var press: Array = ["move_forward", "sprint"]
			if _player.slide.active:
				since += TICK
				if jump and since > 0.12:
					press.append("jump")
			else:
				if since > 0.0:
					slides += 1
				since = 0.0
				if i % 2 == 0:
					press.append("slide")
			_hold(press)
			await physics_frame
		var pace := from.distance_to(_player.global_position) / 20.0
		_check(slides > 5 and pace < _sprint() * 1.06, "sliding%s over and over: %.2f m/s on average (sprint %.2f, runner %.2f), %d slides in 20 s"
				% [" and jumping" if jump else "", pace, _sprint(), runner, slides])


func _jumping() -> void:
	print("Jumping out of it:")
	await _slide_from(Vector3(0, 0, 20))
	await _wait(0.15)
	_hold(["move_forward", "sprint", "jump"])
	await _ticks(2)
	var speed := _flat()
	_check(not _player.slide.active and _player.velocity.y > 3.0, "it jumps")
	_check(speed > _sprint() * 0.98 and speed <= _sprint() * _config.slide_jump_speed + 0.01, "with %.2f m/s kept" % speed)
	_check(is_equal_approx(_height(), 1.8), "standing up as it leaves the ground")
	var apex := 0.0
	var t := 0
	while (not _player.is_on_floor() or t < 5) and t < 120:
		await physics_frame
		apex = maxf(apex, _player.global_position.y)
		t += 1
	_check(apex > 0.98 and apex < 1.1, "as high as any jump (%.2f m)" % apex)
	await _wait(0.5)
	_check(_standing() and absf(_flat() - _sprint()) < 0.1, "then on sprinting (%.2f m/s)" % _flat())
	# Pressed just before landing from a sprinting jump.
	await _place(Vector3(0, 0, 20))
	_hold(["move_forward", "sprint"])
	await _wait(1.0)
	_hold(["move_forward", "sprint", "jump"])
	await _ticks(8)
	t = 0
	while (_player.velocity.y > 0.0 or _player.global_position.y > 0.3) and t < 120:
		await physics_frame
		t += 1
	_hold(["move_forward", "sprint", "slide"])
	await _ticks(8)
	_check(_player.slide.active, "pressed just before landing, it slides on touching down")
	await _ride()


func _ceilings() -> void:
	print("Low ceilings:")
	await _slide_from(LOW_AT + Vector3(0, 0, -1.0), 0.0, 5.0)
	await _ride()
	await _wait(0.6)
	_check(_player.global_position.z < -5.2 and _standing(), "slides under a slab %.1f m up and stands up past it (z %.1f)" % [CLEAR, _player.global_position.z])
	await _place(LOW_AT + Vector3(0, 0, 2))
	_hold(["move_forward", "sprint"])
	await _wait(1.5)
	_check(_player.global_position.z > -3.3, "which stops you on foot")

	await _slide_from(TUNNEL_AT + Vector3(0, 0, -0.6), 0.0, 5.0)
	await _ride()
	_hold([])
	await _wait(0.6)
	var y := _player.global_position.y
	_check(_player.global_position.z < -3.0 and is_equal_approx(_height(), _config.slide_height) and _eye() < CLEAR - 0.1,
			"stopped inside a tunnel you stay low (z %.1f, %.2f m tall, eyes %.2f)" % [_player.global_position.z, _height(), _eye()])
	_hold(["jump"])
	await _ticks(10)
	_check(absf(_player.global_position.y - y) < 0.02 and is_equal_approx(_height(), _config.slide_height), "jumping in there does nothing")
	_hold(["move_forward", "sprint"])
	await _wait(0.5)
	_check(_flat() < _walk() and _flat() > 1.0, "you creep out at %.2f m/s, even holding sprint" % _flat())
	var t := 0
	while not _standing() and t < 900:
		await physics_frame
		t += 1
	_check(_standing() and _player.global_position.z < -16.0, "and stand up once out (z %.1f)" % _player.global_position.z)

	await _slide_from(TIGHT_AT + Vector3(0, 0, -1.5), 0.0, 5.0)
	await _ride()
	await _wait(0.5)
	_check(_player.global_position.z > -3.5 and _standing(), "a 1 m gap is too low (z %.1f)" % _player.global_position.z)
	await _slide_from(WINDOW_AT + Vector3(0, 0, -1.0), 0.0, 5.0)
	await _wait(0.2)
	_hold(["move_forward", "sprint", "jump"])
	await _wait(1.5)
	_check(_player.global_position.z > -3.7, "a zombie window isn't a way out, sliding or slide-jumping (z %.1f)" % _player.global_position.z)


func _ground_shapes() -> void:
	print("Ramps, edges and walls:")
	for going in [["up", RAMP_AT + Vector3(0, 0, 0.3), 0.0], ["over the top", RAMP_AT + Vector3(0, 0, -3.5), 0.0],
			["off the landing, down", RAMP_AT + Vector3(0, 0, -12.0), 0.0]]:
		await _slide_from(going[1], going[2], 3.0 if going[0] != "over the top" else 3.4)
		var r := await _watch_ground()
		_check(r.air == 0 and r.kept and r.off < 0.02, "%s a 30 degree ramp: %.1f m, %d ticks off the ground" % [going[0], r.metres, r.air])
	# (On the ramp it starts from its foot; the run-up is on the ground before it.)
	await _slide_from(EDGE_AT + Vector3(0, 3, -5.5), 0.0, 5.0)
	var speed := 0.0
	var rise := 0.0
	var t := 0
	while t < 150:
		await physics_frame
		t += 1
		rise = maxf(rise, _player.global_position.y - 3.0)
		if _player.is_airborne() and speed == 0.0:
			speed = _flat()
	_check(speed > 0.0 and speed <= _sprint() * _config.slide_jump_speed + 0.05 and rise < 0.05,
			"off a 3 m edge at %.2f m/s, falling, not launched" % speed)
	_check(_player.global_position.y < 0.05 and _player.global_position.y > -0.05 and _standing(), "landing on the floor, standing")
	await _slide_from(WALL_AT + Vector3(0, 0, -1.0), 0.0, 5.0)
	var r := await _ride()
	_check(r[0] < 0.6 and _player.global_position.z > -3.15, "into a wall it stops (%.2f s, z %.2f)" % [r[0], _player.global_position.z])
	await _wait(0.4)
	_check(_standing(), "and you stand up")
	await _slide_from(WALL_AT + Vector3(-2.5, 0, -2.0), -1.0, 4.0)
	r = await _ride()
	_check(_player.global_position.z > -3.15 and r[1] > 2.0, "along a wall at an angle it keeps going (%.1f m)" % r[1])


## Rides the slide out: ticks in the air, whether it moved every tick, how far the feet were from the ground.
func _watch_ground() -> Dictionary:
	var from := _player.global_position
	var out := {"air": 0, "kept": true, "off": 0.0, "metres": 0.0}
	while _player.slide.active:
		var before := _player.global_position
		await physics_frame
		out.air += 0 if _player.is_on_floor() else 1
		var d := _player.global_position - before
		out.kept = out.kept and (Vector2(d.x, d.z).length() > 0.03 or not _player.slide.active)
	out.metres = from.distance_to(_player.global_position)
	return out


func _while_sliding() -> void:
	print("Everything else, in a slide:")
	await _place(Vector3(0, 0, 20))
	_player.ammo_in_magazine = 3
	_player.start_reload()
	_hold(["move_forward", "sprint"])
	await _wait(0.7)
	await _tap()
	var r := await _ride()
	await _wait(_player.primary_weapon.reload_time)
	_check(r[0] > 0.5 and _player.ammo_in_magazine == _player.primary_weapon.magazine_size, "a reload carries on through it")
	_player.give_weapon(_player.weapons[4])
	await _slide_from(Vector3(0, 0, 20))
	_player.cycle_weapon(1)
	r = await _ride()
	_check(r[0] > 0.5 and _player._current == 0 and not _player.is_switching(), "switching guns works")
	await _slide_from(Vector3(0, 0, 20))
	var took: bool = _player.take_pill(&"full_house")
	r = await _ride()
	await _wait(4.0)
	_check(took and r[0] > 0.5 and _player.perks.has(&"full_house") and _standing(), "a perk pill goes down")
	await _slide_from(Vector3(0, 0, 20))
	_player.take_hit(_hit.new(null, 1, 5.0, 4.0, _player.global_position, Vector3(1, 0, 0)))
	r = await _ride()
	await _wait(0.5)
	_check(r[0] > 0.3 and _standing(), "a zombie's hit doesn't break it")


func _aiming() -> void:
	print("Aiming and shooting:")
	await _slide_from(Vector3(0, 0, 20))
	_hold(["move_forward", "sprint", "aim"])
	await _wait(0.35)
	var ammo: int = _player.ammo_in_magazine
	var aimed: float = _player._ads
	_hold(["move_forward", "sprint", "aim", "fire"])
	await _ticks(3)
	_check(_player.slide.active and aimed > 0.95 and _player.ammo_in_magazine < ammo, "both work in a slide")
	await _ride()
	_hold([])


func _going_down() -> void:
	print("Going down in a slide:")
	_player.health.reset()
	_player.perks.gain(&"rebuy")
	await _slide_from(TUNNEL_AT + Vector3(0, 0, -0.6), 0.0, 5.0)
	await _wait(0.4)
	_player.health.damage(100000.0)
	_hold([])
	await _wait(1.0)
	var eye: float = _player.camera.global_position.y - _player.global_position.y
	_check(not _player.slide.active and eye > 0.35 and eye < 0.7, "the view lies at %.2f m, not in the floor" % eye)
	await _wait(_config.perk_rebuy_time + 0.5)
	_check(_player.is_alive() and _player.slide.is_squeezed() and _eye() < CLEAR - 0.1, "Rebuy under a low ceiling: up, but still low")
	_hold(["move_back"])
	await _wait(4.0)
	_check(_standing(), "and standing once out")
	await _wait(3.0)
	_player.perks.gain(&"rebuy")
	await _slide_from(Vector3(0, 0, 20))
	await _wait(0.2)
	_player.health.damage(100000.0)
	_hold([])
	await _wait(_config.perk_rebuy_time + 1.2)
	_check(_player.is_alive() and _standing(), "Rebuy in the open: back on your feet, full height")
	# What a co-op respawn does (Player._respawn_later).
	await _slide_from(TUNNEL_AT + Vector3(0, 0, -0.6), 0.0, 5.0)
	await _wait(0.3)
	_player.global_position = Vector3(0, 0.01, 20)
	_player._reset_motion()
	_hold([])
	_check(_standing(), "a co-op respawn stands you up at once")
	await _slide_from(Vector3(0, 0, 20))
	_check(_player.slide.active, "and you can slide again")
	await _ride()


# --- The casino ------------------------------------------------------------------

func _casino() -> void:
	print("In the casino:")
	for flight in [["up the lounge stairs", Vector3(0, 0.05, -34.8), 0.0], ["halfway up them", Vector3(0, 0.6, -39.0), 0.0],
			["down them", Vector3(0, 3.05, -46.9), PI], ["from halfway down", Vector3(0, 1.8, -42.5), PI]]:
		var at: Vector3 = flight[1]
		if flight[0].contains("half"):
			at.y = _floor_y(at)
			var start := at + Basis(Vector3.UP, flight[2]) * Vector3(0, 0, 3.0)
			start.y = _floor_y(start)
			await _place(start, flight[2])
			_hold(["move_forward", "sprint"])
			await _wait(0.5)
			await _tap()
		else:
			await _slide_from(at, flight[2], 1.6 if flight[2] == 0.0 else 2.5)
		var began: bool = _player.slide.active
		var r := await _watch_ground()
		await _wait(0.4)
		_check(began and r.air == 0 and r.kept and r.metres > 3.0 and _standing(), "%s: %.1f m, %d ticks off the ground" % [flight[0], r.metres, r.air])


func _floor_y(at: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.5, at + Vector3.DOWN * 3.0, 1, [_player.get_rid()])
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y + 0.02 if hit else at.y


## Walks a grid out from the player spawn twice, as a standing body and as one that may
## go low, and looks for places to stand that only the second one finds.
func _gaps() -> void:
	print("Places only a slide can reach:")
	_hold([])
	await _place((current_scene.get_node("PlayerSpawn") as Node3D).global_position)
	var began := Time.get_ticks_msec()
	var tall := _flood(false)
	var low := _flood(true)
	var spots: Array[Vector3] = []
	var under := 0
	for key: Vector3i in low:
		if tall.has(key) or tall.has(key + Vector3i(0, 1, 0)) or tall.has(key - Vector3i(0, 1, 0)):
			continue
		if not low[key][1]:
			under += 1
			continue
		var at: Vector3 = low[key][0]
		var near := false
		for s in spots:
			near = near or s.distance_to(at) < 3.0
		if not near:
			spots.append(at)
	_check(tall.size() > 10000 and spots.is_empty(), "none (%d spots on foot, %d more under things, %.0f s)"
			% [tall.size(), under, (Time.get_ticks_msec() - began) / 1000.0])
	for s in spots:
		print("        by ", s.snapped(Vector3.ONE * 0.1))


## Every 0.25 m spot reached: grid key -> [feet, a standing body fits].
func _flood(may_go_low: bool) -> Dictionary:
	const STEP := 0.25
	const LIFT := 0.22   # over floor bumps, and up a ramp between two spots
	var space := _player.get_world_3d().direct_space_state
	var mask: int = _player.collision_mask & ~(4 | 16)   # not zombies (Combat.LAYER_*)
	var queries := []
	for height: float in [1.8, _config.slide_height]:
		var shape := CapsuleShape3D.new()
		shape.radius = 0.38
		shape.height = height - LIFT
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.collision_mask = mask
		q.exclude = [_player.get_rid()]
		queries.append(q)
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = mask
	ray.exclude = [_player.get_rid()]
	var found := {}
	var start := _player.global_position.snapped(Vector3(STEP, 0.01, STEP))
	var todo: Array[Vector3] = [start]
	found[_key(start)] = [start, true]
	while not todo.is_empty():
		var at: Vector3 = todo.pop_back()
		for d: Vector3 in [Vector3(STEP, 0, 0), Vector3(-STEP, 0, 0), Vector3(0, 0, STEP), Vector3(0, 0, -STEP)]:
			ray.from = at + d + Vector3.UP * 0.5
			ray.to = at + d + Vector3.DOWN * 1.0
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				continue
			var to: Vector3 = hit.position
			var key := _key(to)
			if found.has(key):
				continue
			var fits := [false, false]
			for i in 2:
				var q: PhysicsShapeQueryParameters3D = queries[i]
				var tall: float = [1.8, _config.slide_height][i]
				q.transform.origin = to + Vector3.UP * ((tall + LIFT) * 0.5)
				fits[i] = space.intersect_shape(q, 1).is_empty()
				if fits[0]:
					break   # room to stand: room to go low
			if fits[0] or (may_go_low and fits[1]):
				found[key] = [to, fits[0]]
				todo.append(to)
	return found


func _key(at: Vector3) -> Vector3i:
	return Vector3i(roundi(at.x * 4.0), roundi(at.y / 0.4), roundi(at.z * 4.0))


# --- Screenshots -------------------------------------------------------------------

func _shots(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var spawn := (current_scene.get_node("PlayerSpawn") as Node3D).global_position
	for gun in [0, 4]:
		_player.give_weapon(_player.weapons[gun])
		await _place(spawn)
		await _wait(1.0)
		_hold(["move_forward", "sprint"])
		await _wait(0.8)
		await _save(folder, "%d_a_sprint" % gun)
		await _tap()
		for i in 6:
			await _save(folder, "%d_b_slide%d" % [gun, i])
			await _ticks(8)
		await _wait(0.5)
		await _save(folder, "%d_c_after" % gun)
	# What others see of it: a co-op player's figure.
	await _place(spawn)
	for i in 3:
		var other: Node3D = load("res://scripts/net/player_puppet.gd").new()
		other.look = i
		current_scene.add_child(other)
		var at := spawn + Vector3(-1.6 + i * 1.6, 0, -4.0)
		other.set_pose(at, [PI * 0.5, PI * 0.8, 0.0][i], 0.0, _player.weapons[[0, 4, 5][i]], true, true)
	await _wait(0.8)
	await _save(folder, "others")
	_hold([])


func _save(folder: String, title: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, title])
