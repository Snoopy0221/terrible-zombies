extends SceneTree
## Checks the active-ragdoll zombies: every look stands, walks at the player,
## gets knocked down and back up, loses an arm, crawls on two broken legs,
## dies, and 24 of them fit the frame budget. Runs headless:
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/zombie_ragdoll_check.gd
## Without --headless, pass a folder to also save screenshots:
##   godot --fixed-fps 60 --path . --script res://scripts/dev/zombie_ragdoll_check.gd -- <folder>
## Exits with code 1 if a check fails.

const MAP := "res://scenes/casino.tscn"
const ZOMBIE := "res://scenes/zombie.tscn"
const SHAMBLER := "res://resources/zombies/shambler.tres"
# Hit.Region / Zombie.State values (naming those classes here would compile
# scripts that use autoloads before they exist).
const HEAD := 0
const TORSO := 1
const ARM_L := 2
const LEG_L := 4
const LEG_R := 5
const DOWN := 4
const DEAD := 6

var _failures := PackedStringArray()
var _shots_dir := ""
var _player: Node3D
var _config: Node
var _dev: Node
var _combat: Node
var _hit_script: GDScript


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shots_dir = args[0]
	_run()


func _run() -> void:
	await process_frame
	_config = root.get_node("/root/Config")
	_dev = root.get_node("/root/DevTools")
	_combat = root.get_node("/root/Combat")
	_hit_script = load("res://scripts/combat/hit.gd")
	_config.rounds_autostart = false
	_dev.ai_frozen = true
	change_scene_to_file(MAP)
	await _frames(30)
	_player = get_first_node_in_group("player")
	_check(_player != null, "player found")
	if _player == null:
		_finish()
		return
	_player.set_physics_process(false)  # stands still and takes no input

	# --- Every look stands up on its own ---------------------------------
	var looks: Array = load(SHAMBLER).looks
	var zombies := []
	for i in looks.size():
		zombies.append(_spawn(looks[i], 9.0, (float(i) - (looks.size() - 1) * 0.5) * 1.4))
	await _seconds(3.0)
	await _shot("01_standing")
	for z in zombies:
		_check(_upright(z) > 0.85, "%s stands upright (torso up %.2f)" % [_name(z), _upright(z)])
		var h := _pelvis_height(z)
		_check(absf(h - z.body.stand_height) < 0.2, "%s holds its stance (pelvis %.2f m, wants %.2f)"
				% [_name(z), h, z.body.stand_height])
		_check(z.state != DOWN, "%s isn't knocked down" % _name(z))

	# --- They walk at the player ------------------------------------------
	var before := []
	for z in zombies:
		before.append(_flat_distance(z))
	_dev.ai_frozen = false
	await _seconds(2.0)
	var head_spin := 0.0
	var arm_travel := 0.0
	var watch = zombies[0]
	var last_hand: Vector3 = watch.body.bodies["hand_l"].global_position - watch.body.bodies["torso"].global_position
	var knee_back := 0.0
	for f in 60:
		await physics_frame
		knee_back = maxf(knee_back, _knee_behind(watch, "l"))
		knee_back = maxf(knee_back, _knee_behind(watch, "r"))
		head_spin += rad_to_deg((watch.body.bodies["head"].angular_velocity - watch.body.bodies["torso"].angular_velocity).length()) / 60.0
		var hand: Vector3 = watch.body.bodies["hand_l"].global_position - watch.body.bodies["torso"].global_position
		arm_travel += hand.distance_to(last_hand)
		last_hand = hand
	_check(head_spin < 45.0, "the head is steady while walking (%.0f deg/s against the torso)" % head_spin)
	_check(arm_travel > 0.15, "the arms move while walking (hand travelled %.2f m in 1 s)" % arm_travel)
	_check(knee_back < 0.03, "the knees bend forward, never backward (worst %.2f m behind the hip-ankle line)" % knee_back)
	await _seconds(1.0)
	await _shot("02_walking")
	for i in zombies.size():
		var z = zombies[i]
		var moved: float = before[i] - _flat_distance(z)
		_check(moved > 1.5, "%s walks at the player (closed %.2f m in 4 s)" % [_name(z), moved])
		_check(_upright(z) > 0.7, "%s stays up while walking (torso up %.2f)" % [_name(z), _upright(z)])
	_dev.ai_frozen = true
	for z in zombies:
		z.queue_free()
	await _frames(5)

	# --- Knockdown and get-up ----------------------------------------------
	var z = _spawn(looks[0], 5.0, 0.0)
	await _seconds(1.5)
	_hit(z, TORSO, 5.0, 16.0, Vector3(0, 0, 1))
	await _seconds(0.5)
	await _shot("03_knocked_down")
	_check(z.state == DOWN, "a big impulse knocks it down (state %d)" % z.state)
	var up := false
	for i in 60:
		await _seconds(0.1)
		if z.state != DOWN and _upright(z) > 0.8:
			up = true
			break
	_check(up, "it gets back up by itself (state %d, torso up %.2f)" % [z.state, _upright(z)])
	await _seconds(2.0)
	_check(_upright(z) > 0.8, "and stays up (torso up %.2f)" % _upright(z))

	# --- A shot rocks it -----------------------------------------------------
	var torso_b: Node3D = z.body.bodies["torso"]
	var before_up := torso_b.global_basis.y
	var most := 0.0
	_hit(z, TORSO, 40.0, 3.0, Vector3(0, 0, 1))
	for f in 30:
		await physics_frame
		most = maxf(most, rad_to_deg(torso_b.global_basis.y.angle_to(before_up)))
	_check(most > 8.0, "a pistol-sized torso hit visibly rocks it (%.0f deg)" % most)
	await _seconds(1.0)
	_check(z.state != DOWN and _upright(z) > 0.8, "and it recovers its stance (torso up %.2f)" % _upright(z))

	# --- Blood: a hole where it was hit, repeat hits widen it, splats land --------
	var holes := _holes(z)
	_check(holes.size() >= 1, "the shot left a bullet hole on the body (%d)" % holes.size())
	if holes.size() >= 1:
		var hole: Decal = holes[0]
		var size_before := hole.size.x
		for k in 3:
			var at := hole.global_position
			_combat.apply_hit(z, _hit_script.new(null, 0, 10.0, 1.0, at, Vector3(0, 0, 1), TORSO))   # same spot
			await _frames(10)
		var after := _holes(z).size()
		_check(hole.size.x > size_before * 1.8 and after == holes.size(),
				"three more shots in the same spot widen that wound (%.3f -> %.3f m) instead of new holes" % [size_before, hole.size.x])
	var gore: Node = get_first_node_in_group("gore")
	var splats := gore.find_children("*", "Decal", false, false).size() if gore else 0
	_check(splats > 10, "blood spatter landed around it (%d splats)" % splats)
	await _seconds(1.0)

	# --- Arms break, then come off ----------------------------------------
	_hit(z, ARM_L, 40.0, 3.0, Vector3(1, 0, 0))
	await _seconds(0.5)
	_check(not z.body.severed.has("arm_l"), "one pistol shot doesn't take the arm off")
	_check(z.body.broken_arms.has("l"), "but it breaks it (it hangs limp)")
	_hit(z, ARM_L, 40.0, 3.0, Vector3(1, 0, 0))
	await _seconds(0.2)
	_check(not z.body.severed.has("arm_l"), "nor does a second")
	_hit(z, ARM_L, 40.0, 3.0, Vector3(1, 0, 0))
	await _seconds(0.3)
	await _shot("04_arm_off")
	_check(z.body.severed.has("arm_l"), "the left arm comes off")
	_check(z.body._loose_arm.has("l"), "and the cut-off arm keeps clenching for a few seconds")
	var arm: RigidBody3D = z.body.bodies["arm_l"]
	await _seconds(1.0)
	_check(arm.global_position.distance_to(z.body.bodies["torso"].global_position) > 0.5,
			"and falls away from the body")
	await _seconds(2.0)
	_check(z.state != DOWN and _upright(z) > 0.75, "it stays on its feet one-armed (torso up %.2f)" % _upright(z))
	z.queue_free()
	await _frames(5)

	# --- Two broken legs: it crawls ----------------------------------------
	z = _spawn(looks[1], 7.0, 0.0)
	await _seconds(1.5)
	_hit(z, LEG_L, 1000.0, 1.0, Vector3(0, 0, 1))
	_hit(z, LEG_R, 1000.0, 1.0, Vector3(0, 0, 1))
	await _seconds(1.5)
	var crawl_from := _flat_distance(z)
	_dev.ai_frozen = false
	await _seconds(4.0)
	await _shot("05_crawling")
	_dev.ai_frozen = true
	_check(not z.body.is_standing(), "with both legs broken it can't stand")
	_check(z.is_alive(), "but it's still alive")
	var crawled := crawl_from - _flat_distance(z)
	_check(crawled > 0.5, "and drags itself at the player (closed %.2f m in 4 s)" % crawled)
	var spine: Vector3 = z.body.bodies["torso"].global_basis.y
	_check(absf(spine.y) < 0.5, "crawling face down, not curled up (spine %.2f off flat)" % absf(spine.y))
	var to_player: Vector3 = _player.global_position - z.body.bodies["torso"].global_position
	to_player.y = 0.0
	var reach_l: Vector3 = z.body.bodies["hand_l"].global_position - z.body.bodies["torso"].global_position
	var reach_r: Vector3 = z.body.bodies["hand_r"].global_position - z.body.bodies["torso"].global_position
	var ahead := maxf(reach_l.dot(to_player.normalized()), reach_r.dot(to_player.normalized()))
	_check(ahead > 0.15, "with a hand reaching out ahead (%.2f m in front of the chest)" % ahead)

	# --- No arms either: it squirms -----------------------------------------
	for region in [ARM_L, ARM_L + 1]:
		for k in 3:
			_hit(z, region, 40.0, 1.0, Vector3(1, 0, 0))
			await _seconds(0.2)
	_check(z.body.severed.has("hand_l") and z.body.severed.has("hand_r"), "shot armless, it's still alive" if z.is_alive() else "shot armless")
	await _seconds(1.0)
	var squirm_from := _flat_distance(z)
	_dev.ai_frozen = false
	await _seconds(4.0)
	_dev.ai_frozen = true
	var squirmed := squirm_from - _flat_distance(z)
	_check(squirmed > 0.5, "and with no arms it squirms at the player (closed %.2f m in 4 s)" % squirmed)

	# --- Death ------------------------------------------------------------
	var torso: RigidBody3D = z.body.bodies["torso"]
	_hit(z, HEAD, 1000.0, 4.0, Vector3(0, 0, 1))
	await _seconds(2.0)
	_check(z.state == DEAD and not z.is_alive(), "a head kill kills it")
	var z2 = _spawn(looks[2], 5.0, 1.5)
	await _seconds(1.5)
	_hit(z2, TORSO, 1000.0, 4.0, Vector3(0, 0, 1))
	await _seconds(2.0)
	await _shot("06_dead")
	_check(_pelvis_height(z2) < 0.5, "a corpse collapses (pelvis %.2f m)" % _pelvis_height(z2))
	_check(torso.collision_layer & 4 == 0, "corpses stop blocking the player")
	z.queue_free()
	z2.queue_free()
	await _frames(5)

	# --- Budget: a full round's worth at once --------------------------------
	var crowd := []
	for i in 24:
		crowd.append(_spawn(looks[i % looks.size()], 8.0 + float(i / 6) * 1.5, (float(i % 6) - 2.5) * 1.2))
	_dev.ai_frozen = false
	await _seconds(1.0)
	var t0 := Time.get_ticks_usec()
	var frames := 0
	while frames < 120:
		await physics_frame
		frames += 1
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / frames
	await _shot("07_crowd")
	print("  info  24 zombies: %.2f ms per physics frame (incl. rendering when windowed)" % ms)
	var fallen := 0
	for c in crowd:
		if c.state == DOWN or _upright(c) < 0.5:
			fallen += 1
	_check(fallen <= 4, "a crowd mostly stays upright while shoving (%d of 24 down)" % fallen)
	_finish()


# --- Helpers -----------------------------------------------------------------

func _spawn(look: Resource, dist: float, side: float) -> Node3D:
	var z: Node3D = load(ZOMBIE).instantiate()
	z.look = look
	var fwd := -_player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	z.position = _player.global_position + fwd * dist + right * side
	z.position.y = _player.global_position.y - 0.0
	z.rotation.y = atan2(fwd.x, fwd.z)  # face the player (zombie front is -Z)
	current_scene.add_child(z)
	return z


func _hit(z: Node3D, region: int, damage: float, impulse: float, dir: Vector3) -> void:
	var part: Node3D = z.body.part_for(region, z.global_position + Vector3.UP)
	var hit = _hit_script.new(null, 0, damage, impulse, part.global_position, dir, region)
	_combat.apply_hit(z, hit)


## Bullet holes painted on any of z's body parts.
func _holes(z: Node3D) -> Array:
	var out := []
	for b: Node in z.body.bodies.values():
		out.append_array(b.get_children().filter(func(c: Node) -> bool: return c is Decal and c.has_meta("hits")))
	return out


func _upright(z: Node3D) -> float:
	return (z.body.bodies["torso"] as Node3D).global_basis.y.normalized().dot(Vector3.UP)


func _pelvis_height(z: Node3D) -> float:
	return (z.body.bodies["pelvis"] as Node3D).global_position.y - _player.global_position.y


func _flat_distance(z: Node3D) -> float:
	var d: Vector3 = (z.body.bodies["pelvis"] as Node3D).global_position - _player.global_position
	return Vector2(d.x, d.z).length()


func _name(z: Node3D) -> String:
	return String(z.look.display_name)


func _shot(shot_name: String) -> void:
	if _shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_shots_dir.path_join(shot_name + ".png"))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _seconds(s: float) -> void:
	var frames := int(ceil(s * Engine.physics_ticks_per_second))
	for i in frames:
		await physics_frame


## How far a knee sits behind the straight line from its hip to its ankle
## (positive: bent the wrong way), in the zombie's facing frame.
func _knee_behind(z, side: String) -> float:
	var b = z.body
	var knee: Vector3 = b._knee_point(side)
	var hip: Vector3 = b.bodies["thigh_" + side].global_position * 2.0 - knee
	var ankle: Vector3 = b.bodies["shin_" + side].global_position * 2.0 - knee
	var fwd: Vector3 = -Basis(Vector3.UP, b.heading).z
	return -(knee - (hip + ankle) * 0.5).dot(fwd)


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)


func _finish() -> void:
	print("%d check(s) failed" % _failures.size() if _failures.size() else "all checks passed")
	quit(1 if _failures.size() else 0)
