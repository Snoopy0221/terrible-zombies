extends SceneTree
## Plays every gun's reload (and its Pack-a-Punch version's) frame by frame at 60 a
## second and checks that it holds together: with rounds left, from empty, with
## Quick Deal, started aimed and out of a sprint, stopped at many moments, stopped
## by a weapon switch and by the knife, started again straight after, fired straight
## after, and a shot cutting in on a shell-by-shell reload.
## Fails if on screen
##   - the gun, the left hand or a magazine / shell / capsule / meatball jumps from
##     one frame to the next (how far it moved, and how suddenly that changed),
##   - the left hand is shown twice or not at all, or something appears or vanishes,
##   - what the hand carries isn't in the hand, or hangs in the air by itself,
##   - or a part isn't back exactly where it rests afterwards;
## or if a reload takes a different time or loads a different number of rounds.
##   godot --headless --path . --script res://scripts/dev/reload_check.gd [-- "" gun]
## With a folder after -- (and no --headless) it saves a strip of 12 frames of each
## reload there instead: <gun>_<normal|empty|quick|pap|aimed|sprint>.png.
## A gun's name after that does only that one. -v prints the largest steps seen.
## Exits with code 1 if a check fails.

const DT := 1.0 / 60.0
## Largest step in one frame, by how fast the reload is played (Quick Deal halves
## the time, so everything moves twice as fast), and the largest change between one
## step and the next: a pop is a big step with small ones on both sides of it.
const GUN_STEP := 0.036          ## m
const GUN_TURN := 8.5            ## degrees
const GUN_JERK := 0.015
const HAND_STEP := 0.092
const HAND_JERK := 0.052
const HAND_TURN := 26.0
const PART_JERK := 0.05
const IN_HAND := 0.035           ## m from the middle of the fist to what it carries
const THROWN_FROM := 0.01        ## m between where the old capsule was in the hand and where it's thrown from
const SLIP := 0.002              ## m the carried thing may shift in the hand in a frame
const REST := 0.0002
const STRIP_FRAMES := 12

var _p: Node3D
var _cam: Camera3D
var _config: Node
var _failures := 0
var _checks := 0
var _verbose := false
var _cup_to_fist := Transform3D.IDENTITY   ## ReloadRig's: the two left hand meshes as one
var _worst := {}

# per run
var _gun: Node3D
var _key := ""
var _what := ""
var _problems := {}
var _prev := {}
var _step_before := {}
var _parts: Array[Node3D] = []
var _parts_rest: Array[Transform3D] = []
var _limit := 1.0
var _skip := 0
var _by_gun := false        ## the gun is being put away or has just fired: judge the hand and parts from it


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	_verbose = args.has("-v")
	args = PackedStringArray(Array(args).filter(func(a: String) -> bool: return a != "-v"))
	var out := args[0] if args.size() > 0 else ""
	var only := args[1] if args.size() > 1 else ""
	_config = root.get_node("Config")
	_config.rounds_autostart = false
	_config.player_carries_all_guns = true
	_config.unlimited_ammo = true
	root.get_node("DevTools").visible = false
	_set_up()
	for i in _p.weapons.size():
		_key = _p.base_weapons[i].resource_path.get_file().get_basename()
		if only != "" and _key != only:
			continue
		if out != "":
			await _strips(i, out)
		else:
			_check_gun(i)
	if out != "":
		quit(0)
		return
	if _verbose:
		print(_worst)
	print("RELOAD CHECK: %d reloads, %s" % [_checks, "all passed" if _failures == 0 else "%d failed" % _failures])
	quit(1 if _failures else 0)


## An empty, evenly lit place: the guns' motion doesn't depend on the map.
func _set_up() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.42, 0.47, 0.52)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.55
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, -0.5, 0.0)
	world.add_child(sun)
	_cup_to_fist = load("res://scripts/weapons/reload_rig.gd").CUP_TO_FIST
	_p = load("res://scenes/player.tscn").instantiate()
	world.add_child(_p)
	_p.process_mode = Node.PROCESS_MODE_DISABLED   # _step() runs it
	_p.get_node("Body").visible = false
	_cam = _p.camera
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	load("res://scripts/weapons/fp_hands.gd").set_look(0)


## One frame, as the game does it: physics, the player, then the guns.
func _step(dt := DT) -> void:
	for thrown in current_scene.get_children():   # the Acid Spitter's old capsules
		if thrown.has_method("launch"):
			thrown.set_physics_process(false)
			thrown._physics_process(dt)
	_p._update_weapons(dt)
	_p._process(dt)
	for view: Node3D in _p._views:
		if view:
			view._process(dt)


# ---------------------------------------------------------------- the runs

func _check_gun(i: int) -> void:
	for pap in [false, true]:
		_hold(i, pap)
		var w: Resource = _p.primary_weapon
		var name := "%s%s" % [_key, " (Pack-a-Punch)" if pap else ""]
		var some: int = maxi(w.magazine_size - 3, 1) if w.reload_per_round else w.magazine_size / 2
		for quick in [false, true]:
			var q := ", Quick Deal" if quick else ""
			_play(name + ", rounds left" + q, some, quick)
			_play(name + ", empty" + q, 0, quick)
			_play(name + ", one round short" + q, w.magazine_size - 1, quick)
		_play(name + ", started aimed", some, false, func() -> void: _p._ads = 1.0)
		_play(name + ", started aimed, empty", 0, false, func() -> void: _p._ads = 1.0)
		_play(name + ", out of a sprint", some, false, func() -> void: _p._sprint = 1.0)
		for from: int in [some, 0]:
			for u: float in ([0.14, 0.32, 0.5, 0.75] if pap else [0.05, 0.14, 0.22, 0.31, 0.4, 0.5, 0.6, 0.7, 0.85]):
				var at := "%s, %s, stopped at %d%%" % [name, "empty" if from == 0 else "rounds left", roundi(u * 100.0)]
				_play(at, from, false, Callable(), u, &"cancel")
				_play(at + " and started again", from, false, Callable(), u, &"again")
				_play(at + " by a switch", from, false, Callable(), u, &"switch")
				_play(at + " by the knife", from, false, Callable(), u, &"knife")
				if w.reload_per_round:
					_play(at + " by a shot", from, false, Callable(), u, &"shot")
		if not pap:
			_go_down(name, some)
		_play(name + ", fired straight after", some, false, Callable(), 1.0, &"fire after")


func _hold(i: int, pap: bool) -> void:
	_p.perks._owned.clear()
	_p._set_upgraded(i, pap)
	_p.switch_weapon(i)
	_p._swing = -1.0
	for f in 90:
		_step()
	_gun = _p._views[i] if _p._views[i] else _p._pistol
	_parts.clear()
	for part in ["Magazine", "MagBase", "Capsule", "Bolt", "Slide", "Pump", "HopperMeat",
			"HopperBall1", "HopperBall2", "HopperBall3", "HopperBall4"]:
		var node := _gun.find_child(part, true, false) as Node3D
		if node:
			_parts.append(node)
	if _gun.get("_shell") != null:
		_parts.append(_gun._shell)


## Plays one reload from `rounds` in the magazine, interrupted at fraction `u` of it
## if `how` is given, and one second more.
func _play(what: String, rounds: int, quick: bool, before := Callable(), u := -1.0, how := &"") -> void:
	_what = what
	_problems = {}
	_checks += 1
	var w: Resource = _p.primary_weapon
	_p.perks._owned = {&"quick_deal": true} if quick else {}
	_p.ammo_in_magazine = w.magazine_size
	_p._emit_ammo()
	for f in 5:
		_step()
	_parts_rest.clear()
	for part in _parts:
		_parts_rest.append(part.transform)
	_p.ammo_in_magazine = rounds
	_p._emit_ammo()
	for f in 50:
		_step()
	if before.is_valid():
		before.call()
		_p._update_weapons(0.0)
		_p._process(0.0)
		if _gun != _p._pistol:
			_gun._process(0.0)
	var one: float = w.empty_reload_time if rounds == 0 and w.empty_reload_time > 0.0 else w.reload_time
	one *= _p.perks.reload_scale()
	var shells: int = mini(w.magazine_size - rounds, 4) if w.reload_per_round else 1
	if w.reload_per_round and w.magazine_size - rounds > shells:   # a few are enough
		w = w.duplicate()
		w.magazine_size = rounds + shells
		_p.primary_weapon = w
	var length := one * shells
	_limit = 2.0 if quick else 1.0
	_by_gun = false
	_prev = {}
	_step_before = {}
	_measure()
	_p.start_reload()
	if not _p.is_reloading():
		_problem("doesn't start")
	var stop := int(length * u / DT) if u >= 0.0 else -1
	var t := 0
	var done := -1
	var last := int(length / DT) + 70
	while t < last:
		if t == stop and how != &"fire after":
			_interrupt(how)
		_step()
		t += 1
		if done < 0 and not _p.is_reloading():
			done = t
			if how == &"fire after":
				_shoot()
		_measure()
	if how in [&"", &"fire after"]:
		if absf(done * DT - length) > DT * (1.5 + shells):
			_problem("takes %.2f s, not %.2f" % [done * DT, length])
		if how == &"" and _p.ammo_in_magazine != w.magazine_size:
			_problem("loads %d rounds of %d" % [_p.ammo_in_magazine, w.magazine_size])
	if how == &"switch":
		_p.switch_weapon(_index())
		for f in 60:
			_step()
	_p.primary_weapon = _p.weapons[_p._current]
	for f in 60:
		_step()
	_p.ammo_in_magazine = _p.primary_weapon.magazine_size
	_p._emit_ammo()
	for f in 45:
		_step()
	_at_rest()
	if not _problems.is_empty():
		_failures += 1
		print("FAIL  %s: %s" % [what, "; ".join(PackedStringArray(_problems.values()))])


## Going down stops a reload (Rebuy gets you up again, here at once).
func _go_down(name: String, rounds: int) -> void:
	_checks += 1
	_p.ammo_in_magazine = rounds
	_p.start_reload()
	for f in 20:
		_step()
	_config.perk_rebuy_time = 0.0
	_p.perks._owned = {&"rebuy": true}
	_p._on_died()
	if _p.is_reloading() or _rig().fist == null:
		_failures += 1
		print("FAIL  %s: still reloading after going down" % name)
	_p._down_goal = 0.0
	for f in 90:
		_step()


func _index() -> int:
	return _p._views.find(_gun) if _gun != _p._pistol else 0


func _interrupt(how: StringName) -> void:
	match how:
		&"cancel":
			_p.cancel_reload()
		&"again":
			_p.cancel_reload()
			for f in 6:
				_step()
				_measure()
			_p.start_reload()
		&"switch":
			_by_gun = true
			_prev = {}
			_step_before = {}
			_p.switch_weapon((_index() + 1) % _p.weapons.size())
		&"knife":
			_by_gun = true
			_prev = {}
			_step_before = {}
			_p.cancel_reload()
			_p._swing = 0.0
		&"shot":
			_p.cancel_reload()
			_shoot()


func _shoot() -> void:
	_by_gun = true   # the gun's own kick isn't the reload's, nor the frame it comes in
	_skip = 2
	_p.ammo_in_magazine -= 1
	if _gun != _p._pistol:
		_gun.on_fire(_cam.global_position - _cam.global_basis.z * 10.0)
	else:
		_p._recoil = 1.0
	_p._emit_ammo()


# ---------------------------------------------------------------- measuring

func _problem(text: String) -> void:
	var kind := text.get_slice(" ", 0) + text.get_slice(" ", 1)
	if not _problems.has(kind):
		_problems[kind] = text


func _rig() -> RefCounted:
	if _gun == _p._pistol:
		return _p._pistol_reload
	var r: Variant = _gun.get("_reload")
	return r if r is RefCounted else _gun.get("_rig")


## Camera space point in view (80 degrees up and down, 16:9)?
static func _on_screen(at: Vector3) -> bool:
	return at.z < -0.02 and absf(at.y) < -at.z * 0.84 and absf(at.x) < -at.z * 1.49


func _note(what: String, value: float) -> void:
	var k := "%s%s" % [what, " x2" if _limit > 1.0 else ""]
	if value > float(_worst.get(k, [0.0])[0]):
		_worst[k] = [snappedf(value, 0.0001), _what]


## Compares a thing's place this frame with the last: how far it went, and how much
## that differs from the frame before.
func _track(name: String, at: Transform3D, seen: bool, step: float, turn: float, jerk: float) -> void:
	if not seen:
		_prev.erase(name)
		_step_before.erase(name)
		return
	if _prev.has(name):
		var was: Transform3D = _prev[name]
		var move := at.origin - was.origin
		var turned := rad_to_deg((at.basis.orthonormalized().get_rotation_quaternion()).angle_to(was.basis.orthonormalized().get_rotation_quaternion()))
		if _on_screen_now(at) or _on_screen_now(was):
			_note(name + " step", move.length())
			_note(name + " turn", turned)
			if move.length() > step * _limit:
				_problem("%s moves %.1f cm in a frame" % [name, move.length() * 100.0])
			if turned > turn * _limit:
				_problem("%s turns %.0f degrees in a frame" % [name, turned])
			if _step_before.has(name):
				var sudden: float = (move - (_step_before[name] as Vector3)).length()
				_note(name + " jerk", sudden)
				if sudden > jerk * _limit * _limit:
					_problem("%s jerks %.1f cm" % [name, sudden * 100.0])
		_step_before[name] = move
	_prev[name] = at


func _on_screen_now(at: Transform3D) -> bool:
	return _on_screen(_cam.global_transform.affine_inverse() * (_gun.global_transform * at.origin) if _by_gun else at.origin)


func _measure() -> void:
	if _skip > 0:
		_skip -= 1
		_prev = {}
		_step_before = {}
	if not _gun.is_visible_in_tree():
		_prev = {}
		_step_before = {}
		return
	var cam_inv := _cam.global_transform.affine_inverse()
	var g := cam_inv * _gun.global_transform
	var from := _gun.global_transform.affine_inverse() if _by_gun else cam_inv
	_track("gun", g, not _by_gun, GUN_STEP, GUN_TURN, GUN_JERK)

	# the left hand: one of its two meshes
	var rig := _rig()
	var cup: MeshInstance3D = rig.cup
	var fist: Node3D = rig.fist
	var cup_on := cup != null and cup.is_visible_in_tree()
	var fist_on := fist.is_visible_in_tree()
	if cup_on and fist_on:
		_problem("two left hands")
	if cup != null and not cup_on and not fist_on:
		_problem("no left hand")
	var hand := Transform3D()
	if cup_on:
		hand = (cup.global_transform.orthonormalized() * _cup_to_fist)
	elif fist_on:
		hand = fist.global_transform.orthonormalized()
	_track("hand", from * hand, cup_on or fist_on, HAND_STEP, HAND_TURN, HAND_JERK)

	# what it carries
	for n in _parts.size():
		var part := _parts[n]
		if part.name in [&"Bolt", &"Slide", &"Pump", &"HopperMeat"]:
			continue
		var name := "shell" if part == _gun.get("_shell") else str(part.name)
		var seen := part.is_visible_in_tree()
		var at := from * part.global_transform
		var on := _on_screen_now(at)
		var was_seen: bool = _prev.has(name)
		var hidden_for: String = name + " hidden"
		if name == "Capsule" and not seen and _prev.has("Capsule in hand"):   # thrown: it has to leave from the hand
			for thrown in current_scene.get_children():
				if thrown.has_method("launch") and thrown._age == 0.0:
					var off: float = (hand.affine_inverse() * thrown.global_position).distance_to(_prev["Capsule in hand"])
					_note("thrown from", off)
					if off > THROWN_FROM:
						_problem("the old capsule is thrown from %.1f cm out of the hand" % (off * 100.0))
		if not seen and was_seen and not _may_vanish(part, _prev[name]):
			_problem("%s vanishes in view" % name)
		if seen and not was_seen and _prev.has(hidden_for) and on \
				and not (fist_on and part.global_position.distance_to(fist.global_position) < 0.07) \
				and not name.begins_with("HopperBall"):
			_problem("%s appears in view" % name)
		if seen:
			_prev.erase(hidden_for)
		else:
			_prev[hidden_for] = true
		var carried := _is_carried(part)
		if carried and seen:
			var near := _distance_to(part, hand.origin)
			_note("in hand", near)
			if not fist_on:
				_problem("%s carried without a hand" % name)
			elif near > IN_HAND:
				_problem("%s is %.1f cm out of the hand" % [name, near * 100.0])
			var in_hand: Vector3 = hand.affine_inverse() * part.global_position
			if _prev.has(name + " in hand"):
				var slip: float = in_hand.distance_to(_prev[name + " in hand"])
				if slip > SLIP:
					_problem("%s slips %.1f mm in the hand" % [name, slip * 1000.0])
			_prev[name + " in hand"] = in_hand
		else:
			_prev.erase(name + " in hand")
			if seen and on and was_seen and name in ["Magazine", "MagBase", "shell"] \
					and not _by_gun and (name == "shell" or not part.transform.is_equal_approx(_parts_rest[n])):
				var up := (_gun.global_transform.affine_inverse() * part.global_position).y
				if name != "shell" and up > float(_prev.get(name + " up", up)) + 0.002:
					_problem("%s rises by itself" % name)
		_prev[name + " up"] = (_gun.global_transform.affine_inverse() * part.global_position).y
		_track(name, at, seen, 1.0, 360.0, PART_JERK)


func _is_carried(part: Node3D) -> bool:
	var rig := _rig()
	if part == _gun.get("_shell"):
		return part.visible and rig.loading and rig._dropping <= 0.0
	if part.name in [&"Magazine", &"MagBase"]:
		return rig.held
	if part.name == &"Capsule":
		return _gun._held
	if not _gun._reloading:
		return false
	for drop: Array in _gun._drops:   # a meatball, from below up to where it's let go
		if _gun._balls[drop[0]] == part:
			return _gun._reload_t < float(drop[1]) \
					and _gun._reload_t >= float(drop[1]) - minf(float(drop[3]) * 0.5, _gun.HAND_UP)
	return false


## Out of sight: off screen, or for good reason (a shell in the gun, a meatball
## ground in, the old capsule now flying off as a thing of its own).
func _may_vanish(part: Node3D, was: Transform3D) -> bool:
	if not _on_screen_now(was) or part.name.begins_with("HopperBall"):
		return true
	if part == _gun.get("_shell"):
		var g := _gun.global_transform.affine_inverse() if _by_gun else Transform3D()
		var at := was.origin if _by_gun else _gun.global_transform.affine_inverse() * (_cam.global_transform * was.origin)
		return absf(at.x) < 0.015 and at.y > -0.03 or _rig()._dropping <= 0.0 and not _rig().loading
	if part.name == &"Capsule":
		return current_scene.find_child("SpentAcidCapsule*", false, false) != null
	return false


## From a point to the nearest of a part's mesh boxes (metres).
func _distance_to(part: Node3D, point: Vector3) -> float:
	var best := INF
	var meshes := part.find_children("*", "MeshInstance3D", true, false)
	if part is MeshInstance3D:
		meshes.append(part)
	for m: MeshInstance3D in meshes:
		if m.mesh == null:
			continue
		var local := m.global_transform.affine_inverse() * point
		var box := m.get_aabb()
		var nearest := local.clamp(box.position, box.end)
		best = minf(best, point.distance_to(m.global_transform * nearest))
	return best


func _at_rest() -> void:
	for n in _parts.size():
		var part := _parts[n]
		if part == _gun.get("_shell"):
			if part.visible:
				_problem("shell is left over")
			continue
		if part.name == &"HopperMeat" or part.name.begins_with("HopperBall") and _gun._rounds < _gun._balls.size():
			continue   # the pile breathes with the idle sway
		var is_at := part.transform
		var rest := _parts_rest[n]
		if not part.visible:
			_problem("%s is missing afterwards" % part.name)
		elif is_at.origin.distance_to(rest.origin) > REST or not is_at.basis.is_equal_approx(rest.basis):
			_problem("%s isn't back at rest (%.2f mm off)" % [part.name, is_at.origin.distance_to(rest.origin) * 1000.0])
	var rig := _rig()
	if rig.get("support") != null and rig.support > 0.99:
		var on: Transform3D = rig.home(_p.camera.global_transform.affine_inverse())
		if rig.pose.origin.distance_to(on.origin) > 0.004: _problem("the left hand isn't back on the grip (%.1f mm)" % (rig.pose.origin.distance_to(on.origin) * 1000.0))
	elif rig.fist.is_visible_in_tree():
		_problem("the reload hand is still out")
	if rig.cup and (not rig.cup.visible or not rig.cup.transform.is_equal_approx(rig._cup_rest)):
		_problem("the hand isn't back on the gun")
	if not _gun.is_visible_in_tree():
		_problem("the gun is gone")
	for pose: StringName in [&"pos", &"rot"]:
		if (rig._last[pose] as Vector3).length() > 0.0001:
			_problem("the gun isn't back at rest")


# ---------------------------------------------------------------- pictures

func _strips(i: int, out: String) -> void:
	for kind in ["normal", "empty", "quick", "pap", "aimed", "sprint"]:
		_hold(i, kind == "pap")
		var w: Resource = _p.primary_weapon
		_p.perks._owned = {&"quick_deal": true} if kind == "quick" else {}
		_p.ammo_in_magazine = 0 if kind == "empty" else maxi(w.magazine_size - 3, 1) if w.reload_per_round else w.magazine_size / 2
		_p._emit_ammo()
		for f in 40:
			_step()
		if kind == "aimed":
			_p._ads = 1.0
			_step(0.0001)
		if kind == "sprint":
			_p._sprint = 1.0
		var length: float = w.empty_reload_time if kind == "empty" and w.empty_reload_time > 0.0 else w.reload_time
		length *= _p.perks.reload_scale() * (3 if w.reload_per_round else 1)
		length += 0.3 if w.reload_per_round else 0.05
		var size := Vector2i(480, 270)
		var sheet := Image.create(size.x * 4, size.y * ceili(STRIP_FRAMES / 4.0), false, Image.FORMAT_RGB8)
		_p.start_reload()
		var t := 0.0
		for n in STRIP_FRAMES:
			while t < length * n / (STRIP_FRAMES - 1) - 0.001:
				_step()
				t += DT
			await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			shot.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, size), Vector2i(n % 4 * size.x, n / 4 * size.y))
		sheet.save_png("%s/%s_%s.png" % [out, _key, kind])
		for f in 90:
			_step()
		for thrown in current_scene.get_children():
			if thrown.has_method("launch"):
				thrown.free()
		print("saved %s_%s.png" % [_key, kind])
