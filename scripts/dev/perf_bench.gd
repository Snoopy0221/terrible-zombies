extends SceneTree
## Measures the game's speed in the casino, with and without zombies, at 1920x1080
## with vsync off: frames per second, the slowest 1% of frames, hitches, and what the
## CPU, the GPU and physics each take. Needs a window; leave the PC alone meanwhile.
##   godot --path . --script res://scripts/dev/perf_bench.gd -- [out.json] [scenario,scenario...]
## Scenarios (default: all of them):
##   rooms    standing in every room, no zombies
##   hotel    the same through the hotel, all its floors and stairs
##   explore  through the whole map and every hall at a run, no zombies
##   z6 z24 z42 z64   that many zombies chasing a player who runs and jumps in circles
##   hotel24  24 chasing on the hotel's top floor
##   attack   24 round a player who stands still
##   kills    24 chasing, one killed and one spawned every 0.35 s, with gunfire
## --size=WxH as a third argument picks another window size.

const MAIN_FLOOR := Vector3(0, 0.05, -30)      ## clear of the tables
const SKY_LOUNGE := Vector3(-50, 12.8, 27)     ## the hotel's top floor
const ROOMS := {   # where to stand, where to look (Godot coordinates)
	"garage": [Vector3(0, 0, 36), Vector3(-12, 1, 26)], "lobby": [Vector3(-8, 0, 9), Vector3(6, 1.5, -5)],
	"buffet": [Vector3(-22, 0, 8), Vector3(-35, 1, -4)], "kitchen": [Vector3(-44, 0, 6), Vector3(-54, 1, -5)],
	"security": [Vector3(21, 0, 9), Vector3(35, 1, -5)], "offices": [Vector3(43, 0, 6), Vector3(54, 1, -6)],
	"main": [Vector3(-12, 0, -20), Vector3(6, 1.5, -42)], "main_b": [Vector3(14, 0, -42), Vector3(-10, 1.5, -20)],
	"slots": [Vector3(-30, 0, -20), Vector3(-50, 1.5, -44)], "pit": [Vector3(30, 0, -20), Vector3(50, 1.5, -44)],
	"lounge": [Vector3(-10, 3, -50), Vector3(8, 4, -68)],
	"h_lobby": [Vector3(-32, 4.25, 27.3), Vector3(-46, 6.2, 27)], "h_bar": [Vector3(-45, 4.25, 35), Vector3(-31, 5.5, 38)],
	"h_hall": [Vector3(-50.6, 8.5, 31.4), Vector3(-60, 10, 30.9)], "h_landing": [Vector3(-43, 8.5, 31.5), Vector3(-40, 10, 22)],
	"h_suite": [Vector3(-46.5, 8.5, 34), Vector3(-59, 9.5, 39)], "h_sky": [Vector3(-58, 12.75, 26.5), Vector3(-40, 14, 27)],
	"h_ballroom": [Vector3(-46, 12.75, 34), Vector3(-58, 13.5, 40)],
}
const ROUTE: Array[Vector3] = [Vector3(0, 0, 34), Vector3(0, 0, 2), Vector3(-26, 0, 2), Vector3(-45, 0, 0), Vector3(-41, 0, -26),
		Vector3(0, 0, -31), Vector3(39, 0, -26), Vector3(41, 0, 0), Vector3(26, 0, 2), Vector3(0, 0, -20), Vector3(0, 3, -60)]
## The hotel: in from the garage, up the grand stair, the spiral, and down the service stair.
const HOTEL_ROUTE: Array[Vector3] = [Vector3(0, 0, 34), Vector3(-34, 4.25, 27), Vector3(-36, 4.25, 38), Vector3(-54, 4.25, 37), Vector3(-34, 8.5, 28), Vector3(-34, 8.5, 38),
		Vector3(-50, 8.5, 38), Vector3(-58, 8.5, 28), Vector3(-58, 12.75, 27), Vector3(-50, 12.75, 36), Vector3(-34, 12.75, 38), Vector3(-34, 12.75, 28), Vector3(-34, 8.5, 28)]

var _start := MAIN_FLOOR
var _player: CharacterBody3D
var _config: Node
var _results := {}
var _frames: Array[float] = []
var _cpu := 0.0
var _gpu := 0.0
var _draws := 0.0
var _physics := 0.0
var _worst_at := ""
var _t0 := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	seed(7)
	var args := OS.get_cmdline_user_args()
	var size := Vector2i(1920, 1080)
	var quality := 2   # not what this PC's menu is set to
	for a in args:
		if a.begins_with("--quality="):
			quality = int(a.get_slice("=", 1))
		if a.begins_with("--size="):
			var p := a.get_slice("=", 1).split("x")
			size = Vector2i(int(p[0]), int(p[1]))
	_config = root.get_node("/root/Config")
	_config.rounds_autostart = false
	root.get_node("/root/GameSettings").quality = quality
	_config.player_carries_all_guns = true
	change_scene_to_file("res://scenes/casino.tscn")
	await process_frame
	await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.borderless = true
	root.size = size
	root.position = DisplayServer.screen_get_position(0)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	_player = get_first_node_in_group("player")
	_player.health.max_health = 1e9
	_player.health.reset()
	for i in 120:
		await process_frame
	var want: PackedStringArray = args[1].split(",") if args.size() > 1 and args[1] != "" else PackedStringArray(["rooms", "explore", "hotel", "z6", "z24", "z42", "z64", "attack", "kills", "hotel24"])
	for s in want:
		await call("_do_" + s) if has_method("_do_" + s) else await _do_horde(int(s.substr(1)))
	print("%-9s %7s %7s %7s %7s %6s | %6s %6s %6s %6s" % ["scenario", "fps", "1%low", "p99 ms", "max ms", ">25ms", "gpu", "rcpu", "phys", "draws"])
	for s: String in _results:
		var r: Dictionary = _results[s]
		print("%-9s %7.1f %7.1f %7.2f %7.1f %6d | %6.2f %6.2f %6.2f %6d   mem %d MB, vram %d MB, %d nodes%s" % [s, r.fps, r.low, r.p99, r.max, r.hitches, r.gpu, r.rcpu, r.phys, r.draws, r.mem, r.vram, r.nodes, r.worst])
	if args.size() > 0 and args[0] != "":
		var f := FileAccess.open(args[0], FileAccess.WRITE)
		f.store_string(JSON.stringify(_results, "  "))
		f.close()
	quit()


# --- Measuring --------------------------------------------------------------------

func _begin() -> void:
	_frames.clear()
	_cpu = 0.0
	_gpu = 0.0
	_draws = 0.0
	_physics = 0.0
	_worst_at = ""
	_t0 = Time.get_ticks_usec()


## One drawn frame. `where` names the spot for the worst frame's label.
func _tick(where := "") -> float:
	await process_frame
	var now := Time.get_ticks_usec()
	var ms := (now - _t0) / 1000.0
	_t0 = now
	if _frames.is_empty() or ms > _frames.max():
		_worst_at = where
	_frames.append(ms)
	var vp := root.get_viewport_rid()
	_cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	return ms / 1000.0


func _end(scenario: String) -> void:
	var n := float(_frames.size())
	var total := 0.0
	for f in _frames:
		total += f
	var sorted := _frames.duplicate()
	sorted.sort()
	var tail := sorted.slice(int(n * 0.99))
	var tail_sum := 0.0
	for f: float in tail:
		tail_sum += f
	_results[scenario] = {"fps": 1000.0 * n / total, "low": 1000.0 * tail.size() / tail_sum, "p99": sorted[int(n * 0.99)], "max": sorted[-1],
		"hitches": sorted.filter(func(f: float) -> bool: return f > 25.0).size(), "gpu": _gpu / n, "rcpu": _cpu / n, "phys": _physics / n,
		"draws": int(_draws / n), "mem": int(OS.get_static_memory_usage() / 1048576.0),
		"vram": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "worst": (", worst in " + _worst_at) if _worst_at else ""}


func _place(at: Vector3, look: Vector3) -> void:
	_player.global_position = at + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO
	var d := look - at - Vector3.UP * 1.6
	_player.rotation.y = atan2(-d.x, -d.z)
	_player.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


# --- Scenarios ----------------------------------------------------------------------

func _do_rooms() -> void:
	var each := {}
	var all: Array[float] = []
	_begin()
	for room: String in ROOMS:
		_place(ROOMS[room][0], ROOMS[room][1])
		for i in 40:   # settle (and compile what's new) unmeasured
			await process_frame
		_t0 = Time.get_ticks_usec()
		var t := 0.0
		var n := 0
		var g0 := _gpu
		while t < 1.0:
			t += await _tick(room)
			n += 1
		each[room] = [n / t, (_gpu - g0) / n]
	_end("rooms")
	for room: String in each:
		print("  %-9s %6.1f fps, gpu %.2f ms" % [room, each[room][0], each[room][1]])


func _do_explore() -> void:
	await _walk(ROUTE, "explore")


func _do_hotel() -> void:
	await _walk(HOTEL_ROUTE, "hotel")


func _do_hotel24() -> void:
	_start = SKY_LOUNGE
	await _chase(24, "hotel24", false)
	_start = MAIN_FLOOR


func _walk(route: Array[Vector3], title: String) -> void:
	var map := _player.get_world_3d().navigation_map
	var path := PackedVector3Array()
	for i in range(1, route.size()):
		path.append_array(NavigationServer3D.map_get_path(map, route[i - 1], route[i], true))
	_place(route[0], route[1] + Vector3.UP * 1.6)
	for i in 30:
		await process_frame
	var at := path[0]
	var i := 1
	_begin()
	while i < path.size():
		var left := 18.0 * await _tick(title + " at %s" % at.round())
		while i < path.size() and left > 0.0:
			var step := path[i] - at
			if step.length() <= left:
				left -= step.length()
				at = path[i]
				i += 1
			else:
				at += step.normalized() * left
				left = 0.0
				var yaw := atan2(-step.x, -step.z)
				_player.rotation.y = lerp_angle(_player.rotation.y, yaw, 0.08)
				_player.head.rotation.x = 0.0
		_player.global_position = at + Vector3.UP * 0.05
		_player.velocity = Vector3.ZERO
	_end(title)


func _horde(n: int) -> void:
	for i in n:
		_spawn(i)
		await process_frame


func _spawn(i: int) -> Node3D:
	var z: Node3D = (load("res://scenes/zombie.tscn") as PackedScene).instantiate()
	z.setup_for_round(1.0, [1.0, 1.24, 1.46][i % 3], i % 3)
	var a := i * 2.4
	var r := 6.0 + (i % 5) * 1.6
	z.position = _start + Vector3(cos(a) * r * 1.3, 0.0, sin(a) * r * (0.85 if _start == MAIN_FLOOR else 0.2))
	current_scene.add_child(z)
	return z


func _clear() -> void:
	for z in get_nodes_in_group("zombies"):
		z.queue_free()
	for i in 30:
		await process_frame


func _do_horde(n: int) -> void:
	await _chase(n, "z%d" % n, false)


func _do_kills() -> void:
	await _chase(24, "kills", true)


## The player runs in circles, jumping, with the horde behind.
func _chase(n: int, title: String, kills: bool) -> void:
	_place(_start, _start + Vector3(0, 1.6, -8))
	await _horde(n)
	var t := -2.5   # seconds before it counts
	var jump := 0.0
	var kill := 0.0
	var spawned := n
	Input.action_press("move_forward")
	Input.action_press("sprint")
	_begin()
	while t < 7.0:
		var dt := await _tick("the chase")
		if t < 0.0 and t + dt >= 0.0:
			_begin()
		t += dt
		_player.rotation.y += dt * 0.85
		var off := _player.global_position - _start
		if Vector2(off.x, off.z).length() > (14.0 if _start == MAIN_FLOOR else 3.0):   # don't get stuck on the furniture
			_player.global_position = _start
		jump -= dt
		if jump <= 0.0:
			jump = 1.6
			Input.action_press("jump")
		elif jump < 1.5:
			Input.action_release("jump")
		if kills:
			kill -= dt
			if kill <= 0.0:
				kill = 0.35
				_kill_one()
				_spawn(spawned)
				spawned += 1
	for a in ["move_forward", "sprint", "jump"]:
		Input.action_release(a)
	_end(title)
	await _clear()


func _kill_one() -> void:
	var best: Node3D = null
	for z in get_nodes_in_group("zombies"):
		if z.is_alive() and (best == null or z.global_position.distance_to(_player.global_position) < best.global_position.distance_to(_player.global_position)):
			best = z
	if best == null:
		return
	var from: Vector3 = _player.camera.global_position
	var at: Vector3 = best.body.bodies["torso"].global_position
	_player._shoot(_player.primary_weapon, from, (at - from).normalized())
	var hit: RefCounted = load("res://scripts/combat/hit.gd").new(_player, 0, 9999.0, 4.0, at, (at - from).normalized())
	hit.region = 1
	best.take_hit(hit)


func _do_attack() -> void:
	_place(_start, _start + Vector3(0, 1.6, -8))
	await _horde(24)
	for i in 180:
		await physics_frame
	_begin()
	var t := 0.0
	while t < 6.0:
		t += await _tick("the crowd")
	_end("attack")
	await _clear()
