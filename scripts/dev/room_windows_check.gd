extends SceneTree
## Checks every window zombies climb in through (the ZombieSpawns markers with
## window_inside), all over casino.tscn. Give the parts to run after --, or none for
## all but the pictures:
##   rooms  which rooms have a window: all but the ones in NONE;
##   open   each opening is clear, nothing stands where they land, it's on the navmesh,
##          and WallOccluder doesn't cover it;
##   stay   the player can't get out through one, running and jumping at it;
##   slide  nor sliding, or slide-jumping, at it;
##   climb  a zombie at each climbs in and gets to a player further into the building;
##   hit    one that's hit on the ledge still gets in, or falls and is spawned again;
##   only=Main1,Slots2   just those windows;   shots=<folder>   pictures (needs a window).
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/room_windows_check.gd

## Map coords: x0, y0, x1, y1, floor.
const ROOMS := {
	"garage P1": [-24.0, -42.0, 24.0, -21.0, 0.0], "garage P2": [-24.0, -42.0, 24.0, -21.0, 4.25],
	"garage P3": [-24.0, -42.0, 24.0, -21.0, 8.5],
	"lobby": [-12.0, -13.0, 12.0, 8.0, 0.0], "buffet": [-37.0, -13.0, -19.0, 8.0, 0.0],
	"kitchen": [-56.0, -13.0, -41.0, 8.0, 0.0], "security": [19.0, -13.0, 37.0, 8.0, 0.0],
	"offices": [41.0, -13.0, 56.0, 8.0, 0.0], "slot hall": [-54.0, 17.0, -27.0, 47.0, 0.0],
	"main floor": [-18.0, 17.0, 18.0, 47.0, 0.0], "pit": [26.0, 17.0, 53.0, 47.0, 0.0],
	"high rollers' lounge": [-15.0, 47.0, 15.0, 71.0, 3.0], "vault": [-4.5, 71.0, 4.5, 80.0, 3.0],
	"hotel lobby": [-60.5, -33.0, -30.5, -21.0, 4.25], "bar": [-46.0, -42.0, -30.5, -33.0, 4.25],
	"laundry": [-60.5, -42.0, -46.0, -33.0, 4.25], "gallery": [-60.5, -33.0, -41.5, -21.0, 8.5],
	"301": [-38.0, -42.0, -30.5, -33.0, 8.5], "302": [-45.5, -42.0, -38.0, -33.0, 8.5],
	"303": [-41.5, -25.9, -30.5, -21.0, 8.5], "suite": [-60.5, -42.0, -45.5, -33.0, 8.5],
	"sky lounge": [-60.5, -29.5, -30.5, -21.0, 12.75], "ballroom": [-60.5, -42.0, -45.2, -29.5, 12.75],
	"owner's office": [-45.2, -42.0, -37.8, -29.5, 12.75], "owner's bedroom": [-37.8, -42.0, -30.5, -29.5, 12.75],
}
## Rooms without one, on purpose: the vault stays shut, 302 and 303 have a wardrobe, a bed or
## a bathroom along every outside wall (and neighbours with windows). Nor do the hallways.
const NONE := ["vault", "302", "303"]
const WINDOW_W := 1.6
const WINDOW_TOP := 2.7

var _failures := 0
var _map: Node3D
var _player: CharacterBody3D
var _windows: Array[Marker3D] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var parts := []
	var only := PackedStringArray()
	var shots := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.trim_prefix("only=").split(",")
		elif a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		else:
			parts.append(a)
	if parts.is_empty() and shots == "":
		parts = ["rooms", "open", "stay", "slide", "climb", "hit"]
	root.get_node("DevTools").ai_frozen = true
	root.get_node("Config").rounds_autostart = false
	_map = (load("res://scenes/casino.tscn") as PackedScene).instantiate()
	root.add_child(_map)
	current_scene = _map
	await _frames(30)
	_player = get_first_node_in_group("player") as CharacterBody3D
	# Tough enough to outlast them all: they stop when the player dies.
	_player.health.max_health = 1000000.0
	_player.health.reset()
	for m: Marker3D in _map.get_node("ZombieSpawns").get_children():
		if m.has_meta("window_inside") and (only.is_empty() or String(m.name) in only):
			_windows.append(m)
	# The path map is ready a little after the scene is.
	for i in 600:
		if _off_navmesh(_land(_windows[0])) < 1.0:
			break
		await physics_frame
	if "rooms" in parts:
		_rooms()
	if "open" in parts:
		_open()
	if "stay" in parts:
		await _stay()
	if "slide" in parts:
		await _slide()
	root.get_node("DevTools").ai_frozen = false
	if "climb" in parts:
		await _climb(false)
	if "hit" in parts:
		await _climb(true)
	if shots != "":
		await _shots(shots)
	print("ROOM WINDOWS CHECK (%s, %d windows): %s" % [" ".join(parts), _windows.size(), "all passed" if _failures == 0 else "%d failed" % _failures])
	quit(0 if _failures == 0 else 1)


func _land(m: Marker3D) -> Vector3:
	return m.get_meta("window_inside")


## Which way is in, flat.
func _in(m: Marker3D) -> Vector3:
	return (_land(m) - m.global_position).normalized()


## The middle of the opening, on the floor. It's on the wall line: 1.1 m from the landing.
func _middle(m: Marker3D) -> Vector3:
	return _land(m) - _in(m) * 1.1


func _nav() -> RID:
	return (_map.get_node("NavigationRegion3D") as NavigationRegion3D).get_navigation_map()


func _off_navmesh(p: Vector3) -> float:
	return NavigationServer3D.map_get_closest_point(_nav(), p).distance_to(p)


# --- Rooms --------------------------------------------------------------------------------

func _rooms() -> void:
	for r: String in ROOMS:
		var q: Array = ROOMS[r]
		var here := PackedStringArray()
		for m in _windows:
			var l := _land(m)
			if absf(l.y - q[4]) < 0.5 and l.x > q[0] and l.x < q[2] and -l.z > q[1] and -l.z < q[3]:
				here.append(m.name)
		_check(here.is_empty() == (r in NONE), "%s: %s" % [r, ", ".join(here) if here.size() else "no window"])


# --- Openings ------------------------------------------------------------------------------

func _open() -> void:
	var space := _map.get_world_3d().direct_space_state
	var occluder := _map.get_node("WallOccluder") as OccluderInstance3D
	var v := occluder.occluder.get_vertices()
	var idx := occluder.occluder.get_indices()
	var start := (_map.get_node("PlayerSpawn") as Node3D).global_position
	for m in _windows:
		var why := PackedStringArray()
		var c := _middle(m)
		var side := Vector3.UP.cross(_in(m))
		var sill: float = m.get_meta("window_sill")
		var open_top := WINDOW_TOP if sill < 1.0 else 3.0   # the garage decks' parapets are open above
		# (The garage decks are open all along, with posts here and there.)
		for a: float in ([-0.7, 0.0, 0.7] if sill < 1.0 else [-0.3, 0.0, 0.3]):
			for z: float in [sill + 0.1, (sill + open_top) * 0.5, open_top - 0.1]:
				var p := c + side * a + Vector3.UP * z
				var from := p - _in(m) * 1.4
				var to := p + _in(m) * 1.4
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
				if hit:
					why.append("%s in the way at %.1v" % [hit.collider.name, hit.position])
				for i in range(0, idx.size(), 3):
					if Geometry3D.segment_intersects_triangle(from, to, v[idx[i]], v[idx[i + 1]], v[idx[i + 2]]) != null:
						why.append("WallOccluder covers it")
						break
		var shape := CapsuleShape3D.new()
		shape.radius = 0.35
		shape.height = 1.7
		for spot: Vector3 in [m.global_position, _land(m)]:
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = shape
			q.collision_mask = 1
			q.transform.origin = spot + Vector3.UP * 0.95
			for h in space.intersect_shape(q, 2):
				why.append("%s where it %s" % [h.collider.name, "stands" if spot == m.global_position else "lands"])
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.5, spot + Vector3.DOWN * 0.3, 1)):
				why.append("no floor where it %s" % ("stands" if spot == m.global_position else "lands"))
		if _off_navmesh(_land(m)) > 0.3:
			why.append("%.2f m off the navmesh" % _off_navmesh(_land(m)))
		var path := NavigationServer3D.map_get_path(_nav(), _land(m), start, true)
		if path.size() < 2 or path[-1].distance_to(start) > 0.6:
			why.append("no way to the garage")
		_check(why.is_empty(), "%s is open%s" % [m.name, "" if why.is_empty() else ": " + ", ".join(why)])


# --- The player stays in ---------------------------------------------------------------------

func _stay() -> void:
	for m in _windows:
		var c := _middle(m)
		var d := -_in(m)
		var least := INF
		for off: float in [-0.5, 0.0, 0.5]:   # straight at it, and at each side of it
			_player.global_position = _land(m) + Vector3.UP.cross(d) * off + Vector3.UP * 0.1
			_player.velocity = Vector3.ZERO
			_player.rotation.y = atan2(-d.x, -d.z)
			for a in ["move_forward", "sprint", "jump"]:
				Input.action_press(a)
			for i in 75:
				await physics_frame
				if i % 20 == 19:   # jump again
					Input.action_release("jump")
				elif i % 20 == 0:
					Input.action_press("jump")
				least = minf(least, (_player.global_position - c).dot(-d))
			for a in ["move_forward", "sprint", "jump"]:
				Input.action_release(a)
			await _frames(2)
		_check(least > 0.0, "%s keeps the player in (%.2f m short of it)" % [m.name, least])


## Low and fast, at sprint speed from the landing: a slide's body is only 1.1 m tall.
func _slide() -> void:
	for m in _windows:
		var c := _middle(m)
		var d := -_in(m)
		var least := INF
		var slid := 0
		for jump in [false, true]:
			for off: float in [-0.5, 0.0, 0.5]:
				for a in ["move_forward", "sprint", "jump", "slide"]:
					Input.action_release(a)
				_player.slide.reset()
				_player.global_position = _land(m) + Vector3.UP.cross(d) * off + Vector3.UP * 0.02
				_player.velocity = Vector3.ZERO
				_player.rotation.y = atan2(-d.x, -d.z)
				await _frames(4)
				_player.velocity = d * _player.sprint_speed * root.get_node("Config").game_pace
				for a in ["move_forward", "sprint", "slide"]:
					Input.action_press(a)
				var went := false
				for i in 60:
					await physics_frame
					went = went or _player.slide.active
					if jump and i == 3:
						Input.action_press("jump")
					least = minf(least, (c - _player.global_position).dot(d))
				slid += int(went)
		_check(least > 0.0 and slid == 6, "%s: the player can't slide out (%.2f m short of it, %d of 6 slides)" % [m.name, least, slid])
	for a in ["move_forward", "sprint", "jump", "slide"]:
		Input.action_release(a)
	_player.slide.reset()


# --- Zombies ---------------------------------------------------------------------------------

## One zombie at a time, spawned as RoundManager does. The player waits 10 m along the way
## from the window to the garage. `hit`: it's shot as it stands on the ledge.
func _climb(hit: bool) -> void:
	var hit_script: GDScript = load("res://scripts/combat/hit.gd")   # not by name: this script loads before the autoloads they use
	var start := (_map.get_node("PlayerSpawn") as Node3D).global_position
	for m in _windows:
		var path := NavigationServer3D.map_get_path(_nav(), _land(m), start, true)
		_player.global_position = _along(path, 10.0) + Vector3.UP * 0.1
		_player.velocity = Vector3.ZERO
		var z: Node3D = (load("res://scenes/zombie.tscn") as PackedScene).instantiate()
		z.position = m.global_position
		var d := _in(m)
		z.rotation.y = atan2(-d.x, -d.z)
		_map.add_child(z)
		z.climb_in(_land(m), m.get_meta("window_sill"))
		var inside := -1.0
		var reached := -1.0
		var nearest := INF
		var gone := false
		for t in 60 * (45 if hit else 20):
			await physics_frame
			if not is_instance_valid(z) or z.is_queued_for_deletion():
				gone = true
				break
			if hit and t == 20:
				root.get_node("Combat").apply_hit(z, hit_script.new(_player, 0, 5.0, 60.0,
						z.body.pelvis().global_position + Vector3.UP * 0.4, -d))
			var at: Vector3 = z.body.pelvis().global_position
			if inside < 0.0 and (at - _middle(m)).dot(d) > 0.5 and at.y > _land(m).y:
				inside = t / 60.0
			nearest = minf(nearest, at.distance_to(_player.global_position + Vector3.UP * 0.9))
			if inside > 0.0 and nearest < 2.0:
				reached = t / 60.0
				break
		if gone:
			_check(hit, "%s: %s" % [m.name, "fell off outside, so it's spawned again" if hit else "the zombie disappeared"])
		else:
			_check(reached > 0.0, "%s: %s %s, %s (%.1f s)" % [m.name, "hit on the ledge, it" if hit else "the zombie", "climbs in" if inside > 0.0 else "never gets in",
					"gets to the player" if reached > 0.0 else "stops %.1f m from the player" % nearest, reached])
			z.queue_free()
		await _frames(3)


func _along(path: PackedVector3Array, far: float) -> Vector3:
	for i in range(1, path.size()):
		var l := path[i - 1].distance_to(path[i])
		if l >= far:
			return path[i - 1].move_toward(path[i], far)
		far -= l
	return path[-1]


# --- Pictures ----------------------------------------------------------------------------------

## Each window from the room, with a zombie on the sill in the second picture, and from outside.
func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var cam := Camera3D.new()
	cam.fov = 78.0
	cam.far = 200.0
	_map.add_child(cam)
	_player.set_physics_process(false)
	root.get_node("DevTools").visible = false
	for n in root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for n in root.find_children("*", "SpotLight3D", true, false):
		(n as SpotLight3D).visible = false
	for m in _windows:
		var c := _middle(m)
		var d := _in(m)
		var side := Vector3.UP.cross(d)
		_player.global_position = _land(m) + d * 6.0 + Vector3.DOWN * 30.0
		await _picture(cam, c + d * 4.6 + side * 1.6 + Vector3.UP * 1.7, c + Vector3.UP * 1.5, dir.path_join("%s_in.png" % m.name))
		await _picture(cam, c - d * 4.2 + side * 2.6 + Vector3.UP * 2.0, c + Vector3.UP * 1.3, dir.path_join("%s_out.png" % m.name))
		var z: Node3D = (load("res://scenes/zombie.tscn") as PackedScene).instantiate()
		z.position = m.global_position
		z.rotation.y = atan2(-d.x, -d.z)
		_map.add_child(z)
		z.climb_in(_land(m), m.get_meta("window_sill"))
		cam.global_position = c + d * 3.6 - side * 1.0 + Vector3.UP * 1.7
		cam.look_at(c + Vector3.UP * 1.3)
		await _frames(84)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join("%s_climb.png" % m.name))
		z.queue_free()


func _picture(cam: Camera3D, from: Vector3, to: Vector3, path: String) -> void:
	cam.global_position = from
	cam.look_at(to)
	cam.make_current()
	for i in 25:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
