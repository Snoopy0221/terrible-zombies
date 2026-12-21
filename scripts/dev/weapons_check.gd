extends SceneTree
## Plays the three guns against frozen zombies and checks they work: switching,
## per-gun ammo, the Meat Slinger's meatball blast, the Acid Spitter's
## continuous fire and both reloads. Needs a window (the player only fires
## with the mouse captured), so run it without --headless:
##   godot --path . --script res://scripts/dev/weapons_check.gd -- [screenshot_dir] [ak]
## Add "ak" or "susie" after the folder to test only that gun.
## With a screenshot folder it also saves PNGs of each gun at key moments.
## Exits with code 1 if a check fails.

const MAP := "res://scenes/casino.tscn"
const TEST_SPOT := Vector3(-17.25, 0.0, 31.5)   ## garage lane, see _run()

var _failures := PackedStringArray()
var _hits := 0
var _blast_hits := 0
var _hit_log: Array = []   # [region, damage] of each hit on a zombie
var _shots_dir := ""
var _only := ""            # second argument "ak": test only the AK-74u
var _player: Node
# Autoloads, looked up at runtime (a --script main loop can't name them at compile time).
var _config: Node
var _dev: Node
var _rounds: Node
var _events: Node


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shots_dir = args[0]
	if args.size() > 1:
		_only = args[1]
	_run()


func _run() -> void:
	await process_frame
	_config = root.get_node("/root/Config")
	_dev = root.get_node("/root/DevTools")
	_rounds = root.get_node("/root/RoundManager")
	_events = root.get_node("/root/Events")
	_config.rounds_autostart = false
	_config.refill_ammo_each_round = false
	_config.player_carries_all_guns = true   # this check switches between every gun
	_dev.ai_frozen = true
	change_scene_to_file(MAP)
	await _frames(30)
	_player = get_first_node_in_group("player")
	_check(_player != null, "player found")
	if _player == null:
		_finish()
		return
	# The casino garage's middle lane, between the pillar rows: about 20 m clear
	# to the east, so every test line-up and the Susie wave have open floor.
	_player.global_position = TEST_SPOT
	_player.rotation.y = -PI * 0.5   # face east (+X)
	_events.hit_applied.connect(_on_hit)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _frames(20)
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "mouse captured (needed to fire)")
	if _only == "ak":
		await _test_ak()
		_finish()
		return
	if _only == "susie":
		await _test_susie()
		_finish()
		return

	# --- Pistol (gun 1) still works --------------------------------------
	_check(_player.primary_weapon.display_name == "Pistol", "starts on the pistol")
	await _shot("01_pistol_hip")

	# --- Meat Slinger (gun 2) --------------------------------------------
	await _key(KEY_2)
	await _seconds(_config.weapon_switch_time + 0.2)
	_check(_player.primary_weapon.display_name == "Meat Slinger", "2 selects the Meat Slinger")
	_check(_player.ammo_in_magazine == 4, "Meat Slinger has 4 meatballs (got %d)" % _player.ammo_in_magazine)
	await _shot("02_meat_slinger_hip")
	Input.action_press("aim")
	await _seconds(0.4)
	await _shot("03_meat_slinger_aimed")
	Input.action_release("aim")
	await _seconds(0.3)

	var zombies := _line_up_zombies(3, 7.0, 0.9)
	await _frames(10)
	# Aim at their chests: just over their heads the meatball flies on to the far wall.
	_player.head.rotation.x = deg_to_rad(-4.0)
	await _frames(2)
	_hits = 0
	_blast_hits = 0
	await _press("fire")
	await _seconds(0.12)
	await _shot("04_meat_slinger_fired")
	var waited := 0.0
	while _blast_hits == 0 and waited < 1.5:
		await _seconds(0.05)
		waited += 0.05
	print("  info  meatball burst after %.2f s" % (0.12 + waited))
	await _seconds(0.25)
	await _shot("05_meatball_burst")
	_player.head.rotation.x = 0.0
	_check(_player.ammo_in_magazine == 3, "one meatball used (3 left, got %d)" % _player.ammo_in_magazine)
	_check(_blast_hits >= 2, "meatball blast hit several zombies (%d blast hits)" % _blast_hits)
	_report_zombies(zombies, "after one meatball")
	await _seconds(1.5)
	await _shot("06_sauce_puddle")

	# Reload: R tops it up, balls drop in one by one.
	# Two more shots, so the reload drops 3 meatballs in one at a time by hand.
	for shot in 2:
		await _seconds(1.0 / _player.primary_weapon.fire_rate + 0.05)
		await _press("fire")
	await _seconds(0.9)
	_check(_player.ammo_in_magazine == 1, "three meatballs used (1 left, got %d)" % _player.ammo_in_magazine)
	var reserve_before: int = _player.ammo_reserve
	await _key(KEY_R)
	await _seconds(0.2)
	await _shot("07a_hand_brings_meatball")
	await _seconds(0.16)
	await _shot("07b_meatball_drops")
	await _seconds(0.39)
	await _shot("07c_hand_brings_next_meatball")
	await _seconds(_player.primary_weapon.reload_time)
	_check(_player.ammo_in_magazine == 4, "Meat Slinger reloaded to 4 (got %d)" % _player.ammo_in_magazine)
	if _config.unlimited_ammo:
		_check(_player.ammo_reserve == reserve_before, "unlimited ammo: reload left the reserve full (%d)" % _player.ammo_reserve)
	else:
		_check(_player.ammo_reserve == reserve_before - 3, "reload took 3 from the reserve")

	# --- Acid Spitter (gun 3) --------------------------------------------
	await _key(KEY_3)
	await _seconds(_config.weapon_switch_time + 0.2)
	_check(_player.primary_weapon.display_name == "Acid Spitter", "3 selects the Acid Spitter")
	_check(_player.ammo_in_magazine == 100, "Acid Spitter has 100 shots (got %d)" % _player.ammo_in_magazine)
	await _shot("08_acid_spitter_hip")
	_free_all(zombies)
	zombies = _line_up_zombies(1, 3.0, 0.0)
	await _frames(10)
	_hits = 0
	Input.action_press("fire")
	await _seconds(0.15)
	await _shot("09a_acid_spray_start")
	await _seconds(0.85)
	await _shot("09_acid_stream")
	_check(_player._bloom > 0.9, "holding the trigger blooms the spray to full (bloom %.2f)" % _player._bloom)
	await _seconds(0.5)
	Input.action_release("fire")
	var used: int = 100 - _player.ammo_in_magazine
	_check(used >= 11 and used <= 18, "holding fire for 1.5 s used ~13-15 acid shots (used %d)" % used)
	_check(_hits >= 5, "acid stream hit the zombie (%d hits)" % _hits)
	_report_zombies(zombies, "after the acid burst")
	await _seconds(0.25)
	await _shot("10_acid_released")

	# R: capsule swap. The left hand brings the new capsule in (frames 21-33 of 58).
	await _key(KEY_R)
	_check(_player.is_reloading(), "R starts the capsule-swap reload")
	var rt: float = _player.primary_weapon.reload_time
	await _seconds(rt * 18.0 / 58.0)
	await _shot("11_capsule_thrown")
	await _seconds(rt * 6.0 / 58.0)
	await _shot("12_left_hand_brings_capsule")
	await _seconds(rt * 4.0 / 58.0)
	await _shot("13_left_hand_lifts_capsule")
	await _seconds(rt * 4.0 / 58.0)
	await _shot("14_capsule_locking_on")
	await _seconds(rt * 0.6)
	_check(_player.ammo_in_magazine == 100, "Acid Spitter reloaded to 100 (got %d)" % _player.ammo_in_magazine)

	# --- Per-gun ammo is kept ---------------------------------------------
	await _key(KEY_2)
	await _seconds(_config.weapon_switch_time + 0.2)
	_check(_player.ammo_in_magazine == 4, "Meat Slinger kept its own ammo (got %d)" % _player.ammo_in_magazine)
	_player.cycle_weapon(1)
	await _seconds(_config.weapon_switch_time + 0.2)
	_check(_player.primary_weapon.display_name == "Acid Spitter", "wheel cycles to the next gun")
	# Acid shots to kill a zombie up close, rounds 1-10 (target: about 10).
	await _key(KEY_R)
	await _seconds(_player.primary_weapon.reload_time + 0.3)
	_free_all(zombies)
	var kill_shots: Array[int] = []
	for r in [1, 1, 1, 5, 5, 5, 10, 10, 10]:
		_rounds.round_number = r
		var z: Array[Node3D] = _line_up_zombies(1, 3.0, 0.0)
		await _frames(10)
		_player.head.rotation.x = deg_to_rad(-6.0)
		_player.ammo_in_magazine = 100
		_hits = 0
		var before: int = _player.ammo_in_magazine
		Input.action_press("fire")
		var t := 0.0
		while z[0].is_alive() and t < 5.0:
			await physics_frame
			t += 1.0 / 60.0
		Input.action_release("fire")
		var shots: int = before - _player.ammo_in_magazine
		print("  info  round %d: acid shots to kill %d (speed tier %d, hits %d)" % [r, shots, int(z[0].get("speed_tier")), _hits])
		_check(not z[0].is_alive(), "acid killed the round %d zombie (%d shots)" % [r, shots])
		kill_shots.append(shots)
		_player.head.rotation.x = 0.0
		await _seconds(0.3)
		_free_all(z)
	var total := 0
	for s in kill_shots:
		total += s
	var average := float(total) / float(maxi(kill_shots.size(), 1))
	print("  info  acid shots to kill, rounds 1-10: %s (average %.1f)" % [str(kill_shots), average])
	_check(average >= 7.5 and average <= 12.5, "acid kills in about 10 shots on average in rounds 1-10 (%.1f)" % average)
	_rounds.round_number = 0

	await _key(KEY_1)
	await _seconds(_config.weapon_switch_time + 0.2)
	_check(_player.primary_weapon.display_name == "Pistol", "1 goes back to the pistol")
	_check(_player.ammo_in_magazine == 8, "pistol kept its own ammo (got %d)" % _player.ammo_in_magazine)

	# --- MPL (gun 4) ---------------------------------------------------
	await _key(KEY_4)
	await _seconds(_config.weapon_switch_time + 0.2)
	_check(_player.primary_weapon.display_name == "MPL", "4 selects the MPL")
	_check(_player.ammo_in_magazine == 24, "MPL has 24 rounds (got %d)" % _player.ammo_in_magazine)
	await _shot("16_mpl_hip")
	Input.action_press("aim")
	await _seconds(0.4)
	await _shot("17_mpl_aimed")
	Input.action_release("aim")
	await _seconds(0.3)
	var mpl_kills: Array[String] = []
	for r in [1, 1, 10, 10]:
		_rounds.round_number = r
		var mz: Array[Node3D] = _line_up_zombies(1, 5.0, 0.0)
		await _frames(10)
		_player.head.rotation.x = deg_to_rad(-4.0)
		_player.cancel_reload()
		Input.action_press("aim")
		await _seconds(0.35)
		_player.ammo_in_magazine = 24
		_hit_log.clear()
		var before_mpl: int = _player.ammo_in_magazine
		Input.action_press("fire")
		var tt := 0.0
		while mz[0].is_alive() and tt < 3.0 and _player.ammo_in_magazine > 0:
			_aim_at(_chest(mz[0]))   # follow the chest (pitch only) like a player would
			await physics_frame
			tt += 1.0 / 60.0
		Input.action_release("fire")
		Input.action_release("aim")
		mpl_kills.append("r%d: %d shots, %d hits, state %d, %.1f m" % [r, before_mpl - _player.ammo_in_magazine, _hit_log.size(), int(mz[0].get("state")), mz[0].global_position.distance_to(_player.global_position)])
		_check(not mz[0].is_alive(), "MPL killed the round %d zombie" % r)
		_player.head.rotation.x = 0.0
		await _seconds(0.3)
		_free_all(mz)
	_rounds.round_number = 0
	print("  info  MPL shots to kill at 5 m: %s" % ", ".join(mpl_kills))
	# Headshot: aim at the head and check the 4x multiplier.
	var hz: Array[Node3D] = _line_up_zombies(1, 5.0, 0.0)
	await _frames(10)
	_player.ammo_in_magazine = 24
	_hit_log.clear()
	var head_seen := false
	_player.cancel_reload()
	Input.action_press("aim")
	await _seconds(0.35)
	for attempt in 4:
		if not hz[0].is_alive():
			break
		_aim_at_visible_head(hz[0])
		await _frames(2)
		if attempt == 0:
			await _shot("20_mpl_head_aim")
		await _press("fire")
		await _seconds(0.15)
	Input.action_release("aim")
	for e in _hit_log:
		if int(e[0]) == 0:   # Hit.Region.HEAD
			head_seen = true
			_check(is_equal_approx(float(e[1]), 67.0 * 0.7), "MPL headshot does 0.7x vs the smaller head HP (%.0f)" % float(e[1]))
			break
	print("  info  MPL headshot test hits: %s" % str(_hit_log))
	_check(head_seen, "MPL headshot test hit the head")
	_player.head.rotation.x = 0.0
	_free_all(hz)
	var combat_f := root.get_node("/root/Combat")
	var mpl_def: Resource = load("res://resources/weapons/mpl.tres")
	_check(is_equal_approx(combat_f.falloff(mpl_def, 10.0), 1.0) and is_equal_approx(combat_f.falloff(mpl_def, 30.0), 0.6), "MPL damage falls from 67 to 40 between 17.5 and 25 m")
	_player.ammo_in_magazine = 0
	await _key(KEY_R)
	await _seconds(1.0)
	await _shot("18_mpl_reload_new_mag")
	await _seconds(1.2)
	await _shot("19_mpl_reload_bolt")
	await _seconds(1.2)
	_check(_player.ammo_in_magazine == 24, "MPL empty reload refilled to 24 (got %d)" % _player.ammo_in_magazine)

	await _test_ak()

	# --- Wonder weapons keep pace with zombie health ------------------------
	var combat := root.get_node("/root/Combat")
	var acid: Resource = load("res://resources/weapons/acid_spitter.tres")
	var meat: Resource = load("res://resources/weapons/meat_slinger.tres")
	var pistol: Resource = load("res://resources/weapons/pistol.tres")
	for r in [1, 10, 20, 30]:
		_rounds.round_number = r
		var mult: float = _config.rounds.health_multiplier(r)
		print("  info  round %d: zombie health x%.2f  meatball %.0f  acid pellet %.1f  pistol %.0f" % [
				r, mult, combat.weapon_damage(meat), combat.weapon_damage(acid), combat.weapon_damage(pistol)])
		_check(is_equal_approx(combat.weapon_damage(meat), 150.0 * pow(mult, 1.25)) and combat.weapon_damage(meat) >= 150.0 * mult, "meatball damage outpaces zombie health at round %d" % r)
	_check(combat.weapon_damage(pistol) == 40.0, "pistol damage stays fixed")
	_rounds.round_number = 0
	_finish()


func _finish() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _failures.is_empty():
		print("WEAPONS CHECK: all passed")
		quit(0)
	else:
		print("WEAPONS CHECK: %d failed" % _failures.size())
		for f in _failures:
			print("  FAIL: ", f)
		quit(1)


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)


## Untyped on purpose: naming Hit or Zombie here would compile scripts that use
## autoloads before they exist.
const KIND_BLAST := 3   # Hit.Kind.BLAST


func _on_hit(target: Node, hit: Object) -> void:
	if target != null and target.is_in_group("zombies"):
		_hits += 1
		_hit_log.append([int(hit.get("region")), float(hit.get("damage"))])
		if int(hit.get("kind")) == KIND_BLAST:
			_blast_hits += 1


## Puts count zombies in front of the player, dist metres out, spacing apart sideways.
func _line_up_zombies(count: int, dist: float, spacing: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var cam: Camera3D = _player.camera
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP).normalized()
	for i in count:
		var z: Node3D = _rounds.spawn_extra()
		if z == null:
			continue
		var offset := (float(i) - float(count - 1) * 0.5) * spacing
		z.global_position = _player.global_position + fwd * dist + side * offset
		z.look_at(_player.global_position, Vector3.UP, true)
		out.append(z)
	_check(out.size() == count, "spawned %d test zombies" % count)
	return out


func _report_zombies(zombies: Array[Node3D], when: String) -> void:
	var states := PackedStringArray()
	for z in zombies:
		if not is_instance_valid(z):
			states.append("gone")
		else:
			states.append(str(z.get("state")))
	print("  info  zombie states %s: %s" % [when, ", ".join(states)])


func _free_all(zombies: Array[Node3D]) -> void:
	for z in zombies:
		if is_instance_valid(z):
			z.queue_free()


func _press(action: String) -> void:
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)
	await physics_frame


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	if _shots_dir == "":
		return
	var img := root.get_texture().get_image()
	img.save_png(_shots_dir.path_join(name + ".png"))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _seconds(s: float) -> void:
	await create_timer(s).timeout


## A real key press and release (number keys switch guns through input events).
func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await physics_frame


## Tilts the player's head (pitch only) to look at a world point.
func _aim_at(point: Vector3) -> void:
	var cam: Camera3D = _player.camera
	var to := point - cam.global_position
	_player.rotation.y = atan2(-to.x, -to.z)   # turn to it too: recoil can leave the aim off to the side
	_player.head.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())


## Aims at a part of the zombie's head the camera can actually see. Some zombie
## looks lean or hold their head so the torso hitbox covers the head's middle
## from the front; this test checks headshot damage, so it aims where a player
## would: at the visible part of the head (the middle, else a little above or
## to the side).
func _aim_at_visible_head(zombie: Node3D) -> void:
	var centre := _head(zombie)
	var cam: Camera3D = _player.camera
	for off in [Vector3.ZERO, Vector3(0, 0.06, 0), Vector3(0, 0.1, 0), Vector3(0, 0.13, 0),
			Vector3(0, 0.06, 0.06), Vector3(0, 0.06, -0.06), Vector3(0, -0.05, 0)]:
		_aim_at(centre + off)
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * 20.0)
		q.exclude = [_player.get_rid()]
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
		if hit and (hit.collider as Node).name == "head":
			return
	_aim_at(centre)


## A zombie's chest in world space (its ragdoll's upper body, even when knocked down).
func _chest(zombie: Node3D) -> Vector3:
	var body = zombie.get("body")
	if body != null:
		var parts: Dictionary = body.get("bodies")
		for key in ["spine_2", "chest", "torso", "spine"]:
			if parts.has(key):
				return (parts[key] as Node3D).global_position
	return zombie.global_position + Vector3.UP * 1.15


## A zombie's head in world space (its ragdoll head).
func _head(zombie: Node3D) -> Vector3:
	var body = zombie.get("body")
	if body != null:
		var parts: Dictionary = body.get("bodies")
		if parts.has("head"):
			# The middle of the head's hitbox: its collision shape sits offset from
			# the body's origin (near the neck), so aiming at the origin clips the torso.
			var head_body := parts["head"] as Node3D
			for c in head_body.get_children():
				if c is CollisionShape3D:
					return (c as Node3D).global_position
			return head_body.global_position
	return zombie.global_position + Vector3.UP * 1.6


## AK-74u (gun 5): switching, shots to kill, headshot, falloff, empty reload.
func _test_ak() -> void:
	var combat_f := root.get_node("/root/Combat")
	# --- AK-74u (gun 5) ------------------------------------------------
	await _key(KEY_5)
	await _seconds(_config.weapon_switch_time + 0.2)
	_check(_player.primary_weapon.display_name == "AK-74u", "5 selects the AK-74u")
	_check(_player.ammo_in_magazine == 30, "AK-74u has 30 rounds (got %d)" % _player.ammo_in_magazine)
	await _shot("21_ak_hip")
	Input.action_press("aim")
	await _seconds(0.4)
	await _shot("22_ak_aimed")
	Input.action_release("aim")
	await _seconds(0.3)
	var ak_kills: Array[String] = []
	for r in [1, 1, 10, 10]:
		_rounds.round_number = r
		var az: Array[Node3D] = _line_up_zombies(1, 5.0, 0.0)
		await _frames(10)
		_player.cancel_reload()
		Input.action_press("aim")
		await _seconds(0.35)
		_player.ammo_in_magazine = 30
		_hit_log.clear()
		Input.action_press("fire")
		var at := 0.0
		while az[0].is_alive() and at < 3.0 and _player.ammo_in_magazine > 0:
			_aim_at(_chest(az[0]))
			await physics_frame
			at += 1.0 / 60.0
		Input.action_release("fire")
		Input.action_release("aim")
		ak_kills.append("r%d: %d shots, %d hits" % [r, 30 - _player.ammo_in_magazine, _hit_log.size()])
		_check(not az[0].is_alive(), "AK-74u killed the round %d zombie" % r)
		_player.head.rotation.x = 0.0
		await _seconds(0.3)
		_free_all(az)
	_rounds.round_number = 0
	print("  info  AK-74u shots to kill at 5 m: %s" % ", ".join(ak_kills))
	var akh: Array[Node3D] = _line_up_zombies(1, 5.0, 0.0)
	await _frames(10)
	_player.ammo_in_magazine = 30
	_hit_log.clear()
	_player.cancel_reload()
	Input.action_press("aim")
	await _seconds(0.35)
	for attempt in 4:
		if not akh[0].is_alive():
			break
		_aim_at_visible_head(akh[0])
		await _frames(2)
		await _press("fire")
		await _seconds(0.15)
	Input.action_release("aim")
	var ak_head := false
	for e in _hit_log:
		if int(e[0]) == 0:
			ak_head = true
			_check(is_equal_approx(float(e[1]), 80.0 * 0.7), "AK-74u headshot does 0.7x vs the smaller head HP (%.0f)" % float(e[1]))
			break
	print("  info  AK-74u headshot test hits: %s" % str(_hit_log))
	_check(ak_head, "AK-74u headshot test hit the head")
	_player.head.rotation.x = 0.0
	_free_all(akh)
	var ak_def: Resource = load("res://resources/weapons/ak74u.tres")
	_check(is_equal_approx(combat_f.falloff(ak_def, 10.0), 1.0) and absf(combat_f.falloff(ak_def, 30.0) - 0.667) < 0.001, "AK-74u damage falls from 80 to 53 between 18.75 and 25 m")
	_player.ammo_in_magazine = 0
	await _key(KEY_R)
	await _seconds(0.9)
	await _shot("23_ak_reload_new_mag")
	await _seconds(1.2)
	await _shot("24_ak_reload_bolt")
	await _seconds(1.0)
	_check(_player.ammo_in_magazine == 30, "AK-74u empty reload refilled to 30 (got %d)" % _player.ammo_in_magazine)



## One zombie `along` metres ahead of the player and `side` metres to the right.
func _spawn_at(along: float, side: float) -> Node3D:
	var cam: Camera3D = _player.camera
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var z: Node3D = _rounds.spawn_extra()
	if z != null:
		z.global_position = _player.global_position + fwd * along + right * side
		z.look_at(_player.global_position, Vector3.UP, true)
	return z


func _pelvis(zombie: Node3D) -> Vector3:
	var parts: Dictionary = zombie.get("body").get("bodies")
	return (parts["pelvis"] as Node3D).global_position


func _test_susie() -> void:
	# --- Susie (gun 6) ---------------------------------------------------
	await _key(KEY_6)
	await _seconds(_config.weapon_switch_time + 0.2)
	var facing: float = _player.rotation.y
	_check(_player.primary_weapon.display_name == "Susie", "6 selects the Susie")
	_check(_player.ammo_in_magazine == 6, "Susie has 6 shells (got %d)" % _player.ammo_in_magazine)
	await _shot("31_susie_hip")
	Input.action_press("aim")
	await _seconds(0.4)
	await _shot("32_susie_aimed")
	Input.action_release("aim")
	await _seconds(0.3)

	# one shot at round 1, how many at round 10 (5 m, at the chest)
	var kills: Array[String] = []
	for r in [1, 10]:
		_rounds.round_number = r
		var z := _spawn_at(5.0, 0.0)
		await _frames(10)
		_player.cancel_reload()
		_player.ammo_in_magazine = 6
		var shots := 0
		while z.is_alive() and shots < 6:
			_aim_at(_chest(z))
			await _frames(2)
			await _press("fire")
			shots += 1
			if OS.get_environment("SUSIE_DEBUG") != "":
				await _frames(2)
				print("    r%d shot %d dist %.1f state %d hits %s" % [r, shots, _pelvis(z).distance_to(_player.global_position), int(z.get("state")), str(_hit_log)])
				_hit_log.clear()
			await _seconds(1.0 / 1.483 + 0.05)
		kills.append("r%d: %d shots" % [r, shots])
		if r == 1:
			_check(not z.is_alive() and shots == 1, "Susie kills a round 1 zombie in one shot at 5 m (%d)" % shots)
		_player.head.rotation.x = 0.0
		await _seconds(0.3)
		_free_all([z] as Array[Node3D])
	_rounds.round_number = 0
	print("  info  Susie shots to kill at 5 m: %s" % ", ".join(kills))

	# the wave throws everything in line, out to its range, and nothing beside it
	_player.rotation.y = facing   # the kill test turned to follow the thrown zombie
	_player.head.rotation.x = 0.0
	await _frames(2)
	_rounds.round_number = 30   # tough zombies, so the pellets don't kill the first one
	var line: Array[Node3D] = [_spawn_at(4.0, 0.0), _spawn_at(8.0, 0.3), _spawn_at(11.0, -0.3)]
	var beside := _spawn_at(6.0, 3.0)
	var beyond := _spawn_at(15.0, 0.0)
	await _frames(20)
	_player.cancel_reload()
	_player.ammo_in_magazine = 6
	_player.head.rotation.x = 0.0
	var all: Array[Node3D] = line + ([beside, beyond] as Array[Node3D])
	var before: Array[Vector3] = []
	for z in all:
		before.append(_pelvis(z))
	await _press("fire")
	await _seconds(0.08)
	await _shot("33_susie_wave")
	await _seconds(0.12)
	await _shot("34_susie_pump")
	await _seconds(0.6)
	var moved: Array[String] = []
	for i in all.size():
		moved.append("%.1f" % _pelvis(all[i]).distance_to(before[i]))
	print("  info  Susie wave moved the zombies at 4, 8, 11 m, beside, at 15 m by: %s m" % ", ".join(moved))
	for i in 3:
		_check(_pelvis(all[i]).distance_to(before[i]) > 1.0, "Susie wave threw the zombie %d in line" % i)
	_check(_pelvis(beside).distance_to(before[3]) < 0.3, "Susie wave left the zombie 3 m to the side alone")
	_check(_pelvis(beyond).distance_to(before[4]) < 0.3, "Susie wave stops before 15 m")
	_rounds.round_number = 0
	_free_all(all)

	# one shell at a time; a shot interrupts the reload
	_player.ammo_in_magazine = 0
	await _key(KEY_R)
	await _seconds(0.6)
	_check(_player.ammo_in_magazine == 1, "Susie loads one shell at a time (%d after 0.6 s)" % _player.ammo_in_magazine)
	await _seconds(0.15)
	await _shot("35_susie_reload_shell")
	await _seconds(0.5)
	var loaded: int = _player.ammo_in_magazine
	await _press("fire")
	await _frames(3)
	_check(_player.ammo_in_magazine == loaded - 1 and not _player.is_reloading(), "Susie fire interrupts the reload (%d -> %d)" % [loaded, _player.ammo_in_magazine])
	await _seconds(0.8)
	await _key(KEY_R)
	await _seconds(6 * 0.467 + 0.5)
	_check(_player.ammo_in_magazine == 6 and not _player.is_reloading(), "Susie reload fills all 6 shells (got %d)" % _player.ammo_in_magazine)
