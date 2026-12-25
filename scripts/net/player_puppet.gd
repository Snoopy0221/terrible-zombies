class_name PlayerPuppet
extends Node3D
## Another player, as this machine sees them (co-op, see Net): one of the four
## 1920s people from art/humans, placed from that player's pose messages and
## smoothed. The models have no animations, so the body is posed here in code:
## legs walk at the speed the figure really moves, the spine and head follow the
## player's aim, and both hands hold the gun they have out (two-bone IK onto the
## gun). Down, they lie on their back until they're up again. Each carries a
## flashlight like the player's own, which casts shadows (the casino's lamps
## don't), so players see each other's shadows.
##
## With shadow_only, the figure is this machine's own player: never drawn, only
## its shadow (Net keeps it on the local player). It holds no gun and keeps its
## arms down, so nothing of it sits in front of the player's own flashlight.
##
## It's in the "player" group, so on the host zombies chase and swipe at it like
## the local player; take_hit() passes the damage on to that player's own game.

## The people a session deals out (assets/models/humans/<name>.glb).
const LOOKS := ["gentleman", "flapper", "newsboy", "lady"]
const SMOOTH := 18.0          ## how fast the figure catches up with the last pose (1/s)
const HEAD_HEIGHT := 1.5      ## Head bone height everyone is scaled towards (the camera is at 1.6)
const HEIGHT_KEEP := 0.3      ## how much of each person's own height is kept (0 = all the same)
## Held guns: real lengths in metres, by weapon file name. Anything else is a pistol.
const GUN_LENGTH := {"ak74u": 0.6, "mpl": 0.5, "susie": 0.9, "meat_slinger": 0.75, "acid_spitter": 0.8}
## Where the gun's stock end sits, from the middle of the shoulders (metres, aim-pitched).
const GUN_AT := Vector3(0.15, -0.03, -0.17)
const PISTOL_AT := Vector3(0.04, 0.0, -0.42)
## Which way each hand points (wrist to knuckles) in the gun's frame: the right
## hand down the pistol grip, the left along the underside of the barrel.
const HAND_R := Vector3(-0.15, -0.5, -1.0)
const HAND_L := Vector3(0.3, -0.1, -1.0)
## The flashlight each other player carries (as WorldLighting's own).
const LAMP_ENERGY := 9.0
const LAMP_RANGE := 24.0
const LAMP_ANGLE := 26.0
## Sleeves of each look, for the first-person hands (ViewHand): suit, bare arm,
## shirt, dress (seed 1927's colours).
const SLEEVES := [Color(0.12, 0.19, 0.14), Color(0.86, 0.69, 0.6), Color(0.84, 0.84, 0.82), Color(0.6, 0.54, 0.7)]
## Elbows point down and out.
const POLE_R := Vector3(0.7, -1.0, 0.3)
const POLE_L := Vector3(-0.7, -1.0, 0.3)

var peer_id := 0
var alive := true
var look := -1                ## index into LOOKS; set by Net when the host deals it
var shadow_only := false      ## this machine's own player: only the shadow shows

var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _target_pitch := 0.0
var _has_pose := false
var _pitch := 0.0
var _flash: OmniLight3D
var _flash_t := 0.0
var _label: Label3D
var _lamp: SpotLight3D

var _body: Node3D             ## tips over when down
var _model: Node3D
var _sk: Skeleton3D
var _b := {}                  ## bone name -> index
var _parent: PackedInt32Array
var _names: PackedStringArray
var _rest_g: Array[Transform3D] = []   ## each bone's rest, in skeleton space
var _rest_l: Array[Transform3D] = []   ## each bone's rest, from its parent
var _g: Array[Transform3D] = []        ## each bone's pose this frame, in skeleton space
var _shoulders := Vector3.ZERO         ## rest midpoint of the shoulders (skeleton space)
var _arm_len := {}                     ## "Left"/"Right" -> [upper, lower]
var _hand := {}                        ## "Left"/"Right" -> [rest direction, wrist-to-knuckles length]

var _weapon: WeaponDef
var _weapon_set := false
var _gun: Node3D              ## child of the skeleton, posed each frame
var _grip_r := Vector3.ZERO   ## where the hands go, in the gun's own frame
var _grip_l := Vector3.ZERO

var _last_pos := Vector3.ZERO
var _speed := 0.0             ## smoothed ground speed (m/s), < 0 walking backwards
var _phase := 0.0
var _rise := 0.0              ## smoothed speed upwards (m/s)
var _air := 0.0               ## 0..1 into the jumping pose (off the ground)
var _crouch := 0.0            ## metres the hips sink after a landing, easing back
const LEG := 0.85              ## m, hip to ankle
var low := false              ## sliding: sitting back on one leg, the other out in front
var _slide := 0.0             ## 0..1 into that pose
const SLIDE_SINK := 0.56       ## m the hips go down in it
var _slide_sound: AudioStreamPlayer3D
var _posed := []              ## shadow_only: what the last pose was worked out from
const STEP_CLEAR := 0.35      ## m of nothing under the feet before it counts as a jump, not a stair


var _turns := HitTurns.new()         # zombies take turns hitting you
var _warned := {}   # zombie's instance id: physics frame of the last warning sent


func _ready() -> void:
	_body = Node3D.new()
	add_child(_body)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.8, 0.45)
	_flash.omni_range = 4.0
	_flash.light_energy = 0.0
	if shadow_only:
		look = maxi(look, 0)
		_build_model(look)
		return
	add_to_group("player")
	add_to_group("net_puppet")

	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.93, 0.82)
	_lamp.light_energy = LAMP_ENERGY
	_lamp.spot_range = LAMP_RANGE
	_lamp.spot_angle = LAMP_ANGLE
	_lamp.spot_angle_attenuation = 1.8
	_lamp.spot_attenuation = 0.6
	_lamp.light_volumetric_fog_energy = 0.7
	_lamp.shadow_enabled = true
	_lamp.shadow_bias = 0.05

	_label = Label3D.new()
	_label.text = "Host" if peer_id == 1 else "Player %d" % peer_id
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, 2.05, 0)
	_label.font_size = 40
	_label.outline_size = 8
	_label.no_depth_test = true
	add_child(_label)

	# Until the host's deal arrives, someone stands in.
	_build_model(look if look >= 0 else peer_id % LOOKS.size())


## The host dealt this player a look (or a new one).
func set_look(index: int) -> void:
	if index < 0 or index == look:
		return
	look = index
	if is_inside_tree():
		_build_model(index)


func set_pose(pos: Vector3, yaw: float, pitch: float, weapon: WeaponDef, p_alive: bool, p_low := false) -> void:
	if p_low and not low and not shadow_only:
		_play_slide()
	low = p_low
	_target_pos = pos
	_target_yaw = yaw
	_target_pitch = pitch
	alive = p_alive
	if not _has_pose:
		_has_pose = true
		global_position = pos
		_last_pos = pos
		rotation.y = yaw
	if weapon != _weapon or not _weapon_set:
		_weapon = weapon
		_weapon_set = true
		_build_gun()


func is_alive() -> bool:
	return alive


## Like the player's: zombies take turns on a guest too.
func can_be_hit(by: Node) -> bool:
	return _turns.ask(by)


## Passed on to that player's own game, a few times a second per zombie.
func warn_swipe(who: Node3D) -> void:
	var now := Engine.get_physics_frames()
	var id := who.get_instance_id()
	if now - int(_warned.get(id, -100)) < 12:
		return
	if _warned.size() > 40:
		_warned.clear()
	_warned[id] = now
	Net.warn_peer(peer_id, who)


## On the host, zombies swipe at this figure: the real player takes the hit.
func take_hit(hit: Hit) -> void:
	_turns.landed()
	Net.hurt_peer(peer_id, hit)


## On the host: that player has Loaded Dice (Combat.apply_hit asks).
func damage_scale() -> float:
	return Net.peer_damage_scale(peer_id)


## A shot was fired from here (seen on the host).
func flash() -> void:
	_flash_t = 0.06


func _process(delta: float) -> void:
	var k := 1.0 if shadow_only else 1.0 - exp(-SMOOTH * delta)
	global_position = global_position.lerp(_target_pos, k)
	rotation.y = lerp_angle(rotation.y, _target_yaw, k)
	_pitch = lerpf(_pitch, clampf(_target_pitch, -1.2, 1.2), k)

	# Ground speed from how the figure really moved, in its own frame.
	var moved := global_position - _last_pos
	_last_pos = global_position
	_rise = lerpf(_rise, clampf(moved.y / maxf(delta, 1e-4), -12.0, 12.0), 1.0 - exp(-20.0 * delta))
	moved.y = 0.0
	_update_air(delta)
	_slide = move_toward(_slide, 1.0 if low and alive else 0.0, delta / 0.16)
	var speed := moved.length() / maxf(delta, 1e-4)
	if speed > 15.0:   # a jump in place (respawn), not a stride
		speed = 0.0
	if -global_basis.z.dot(moved) < -0.3 * moved.length():
		speed = -speed   # walking backwards
	_speed = lerpf(_speed, speed, 1.0 - exp(-8.0 * delta))
	var stride := 1.3 + 0.12 * absf(_speed)   # metres per full cycle (two steps)
	_phase = fmod(_phase + _speed * delta / stride * (1.0 - _air) * TAU + TAU, TAU)   # legs don't run on air

	# Down: lie on their back until they're up again.
	_body.rotation.x = lerpf(_body.rotation.x, 0.0 if alive else PI / 2.0, k * 0.5)
	_body.position.y = lerpf(_body.position.y, 0.0 if alive else 0.14, k * 0.5)
	if _gun:
		_gun.visible = alive
	if _lamp:
		_lamp.visible = alive
	_flash_t -= delta
	_flash.light_energy = 3.0 if _flash_t > 0.0 else 0.0
	if _sk and not _pose_is_same():
		_pose_body()


## Your own shadow while you stand still: the pose is what it was, so there's nothing
## to work out (or for the graphics card to bend again).
func _pose_is_same() -> bool:
	if not shadow_only:
		return false
	var now := [_phase, _speed, _pitch, _air, _rise * _air, sqrt(_crouch), _slide]   # the knees bend by the root of it
	if _posed.size() == now.size():
		var same := true
		for i in now.size():
			if absf(float(now[i]) - float(_posed[i])) > 0.0005:
				same = false
				break
		if same:
			return true
	_posed = now
	return false


## Off the ground (nothing just under the feet): into the jumping pose, and a
## bend of the knees on coming down, deeper the faster it was.
func _update_air(delta: float) -> void:
	var up := global_position + Vector3.UP * 0.3
	var query := PhysicsRayQueryParameters3D.create(up, up + Vector3.DOWN * (0.3 + STEP_CLEAR),
			Combat.LAYER_WORLD | Combat.LAYER_PROPS)
	var off := alive and get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	if not off and _air > 0.5 and _rise < -1.0:
		_crouch = clampf(-_rise * 0.025, 0.0, 0.22)
	_air = move_toward(_air, 1.0 if off else 0.0, delta / 0.12)
	_crouch *= exp(-7.0 * delta)


func _play_slide() -> void:
	if _slide_sound == null:
		_slide_sound = AudioStreamPlayer3D.new()
		_slide_sound.stream = preload("res://assets/audio/slide.wav")
		_slide_sound.unit_size = 4.0
		_slide_sound.max_distance = 30.0
		add_child(_slide_sound)
	_slide_sound.play()


# --- Building ---------------------------------------------------------------------

func _build_model(index: int) -> void:
	if _model:
		for light: Node in [_flash, _lamp]:
			if light and light.get_parent():
				light.get_parent().remove_child(light)
		_model.queue_free()
		_model = null
	_sk = null
	_gun = null
	_posed.clear()
	var scene: PackedScene = load("res://assets/models/humans/%s.glb" % LOOKS[index])
	_model = scene.instantiate()
	_body.add_child(_model)
	var found := _model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	_sk = found[0]
	var n := _sk.get_bone_count()
	_b.clear()
	_parent.resize(n)
	_names.resize(n)
	_rest_g.resize(n)
	_rest_l.resize(n)
	_g.resize(n)
	for i in n:
		_names[i] = _sk.get_bone_name(i)
		_b[_names[i]] = i
		_parent[i] = _sk.get_bone_parent(i)
		_rest_g[i] = _sk.get_bone_global_rest(i)
		_rest_l[i] = _sk.get_bone_rest(i)
	# Everyone roughly the same height, so heads sit where the player's eyes are.
	var head_y := _rest_g[_b["Head"]].origin.y
	_model.scale = Vector3.ONE * lerpf(HEAD_HEIGHT / head_y, 1.0, HEIGHT_KEEP)
	_shoulders = (_rest_g[_b["LeftUpperArm"]].origin + _rest_g[_b["RightUpperArm"]].origin) / 2.0
	for side in ["Left", "Right"]:
		var a := _rest_g[_b[side + "UpperArm"]].origin
		var e := _rest_g[_b[side + "LowerArm"]].origin
		var h := _rest_g[_b[side + "Hand"]].origin
		_arm_len[side] = [a.distance_to(e), e.distance_to(h)]
		var knuckles := _rest_g[_b[side + "MiddleProximal"]].origin
		_hand[side] = [(knuckles - h).normalized(), h.distance_to(knuckles)]
	if _weapon_set:
		_build_gun()
	_shade(_model)


## Own player: drawn nowhere, shadow only.
func _shade(node: Node) -> void:
	if not shadow_only or node == null:
		return
	for g: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


## The gun in their hands: the weapon's own model at its real size.
func _build_gun() -> void:
	if _gun:
		for light: Node in [_flash, _lamp]:
			if light and light.get_parent() == _gun:
				_gun.remove_child(light)
		_gun.queue_free()
		_gun = null
	if _sk == null or shadow_only:
		return
	_gun = Node3D.new()
	_sk.add_child(_gun)
	var unit := 1.0 / _model.scale.x   # skeleton units per metre
	var key := _weapon_key()
	var path := "res://assets/models/weapons/%s.glb" % key
	var length: float = GUN_LENGTH.get(key, 0.0)
	if length > 0.0 and ResourceLoader.exists(path):
		var m: Node3D = load(path).instantiate()
		_gun.add_child(m)
		var box := _bounds(m, m)
		var s := length * unit / box.size.z
		# The frame's origin is the top of the stock; the gun points along -Z.
		var rear := Vector3(box.get_center().x, box.position.y + box.size.y * 0.75, box.end.z)
		m.scale = Vector3.ONE * s
		m.position = -rear * s
		var low := box.get_center().y - box.size.y * 0.2
		var grip := m.find_child("Grip", true, false)
		var gb := _bounds(grip, m) if grip else AABB()
		if gb.size != Vector3.ZERO:
			_grip_r = (Vector3(rear.x, gb.get_center().y, gb.get_center().z) - rear) * s
		else:
			_grip_r = (Vector3(rear.x, low, box.end.z - box.size.z * 0.32) - rear) * s
		_grip_l = (Vector3(rear.x, box.end.y - box.size.y * 0.3, box.end.z - box.size.z * 0.74) - rear) * s
		_flash.position = Vector3(0, -0.02, -length - 0.05) * unit
	else:
		# Pistol (or anything without a model): a plain dark handgun, held in both hands.
		var metal := StandardMaterial3D.new()
		metal.albedo_color = Color(0.08, 0.08, 0.09)
		metal.metallic = 0.6
		metal.roughness = 0.4
		var slide := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.035, 0.035, 0.19) * unit
		sb.material = metal
		slide.mesh = sb
		slide.position = Vector3(0, 0, -0.06) * unit
		_gun.add_child(slide)
		var handle := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(0.03, 0.1, 0.045) * unit
		hb.material = metal
		handle.mesh = hb
		handle.position = Vector3(0, -0.055, 0.01) * unit
		handle.rotation.x = -0.25
		_gun.add_child(handle)
		_grip_r = Vector3(0, -0.06, 0.03) * unit
		_grip_l = Vector3(-0.03, -0.07, 0.03) * unit
		_flash.position = Vector3(0, 0, -0.2) * unit
	if _weapon and _weapon.resource_path.contains("_pap."):
		PackCamo.apply(_gun, true)
	_gun.add_child(_flash)
	if _lamp:
		# Just past the muzzle, so the gun doesn't shade its own beam.
		_lamp.position = _flash.position + Vector3(0, 0, -0.06) * unit
		_gun.add_child(_lamp)


func _weapon_key() -> String:
	return _weapon.resource_path.get_file().get_basename().trim_suffix("_pap") if _weapon else ""


## A node's meshes' bounds, in `root`'s space (root's own transform left out).
func _bounds(node: Node, root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for mi: MeshInstance3D in meshes:
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != root and n != null:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var bb: AABB = xf * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return box


# --- Posing (all in skeleton space: the person faces -Z, their right is +X) ---------

func _pose_body() -> void:
	var rot := {}   # bone -> rotation (skeleton space) applied on top of its rest orientation
	var walk := clampf(absf(_speed) / 6.0, 0.0, 1.0)
	var amp := 0.6 * walk
	var sit := smoothstep(0.0, 1.0, _slide)
	for side in ["Left", "Right"]:
		var ph := _phase + (0.0 if side == "Left" else PI)
		var swing := amp * sin(ph)                                  # + is forward
		var knee := 0.08 + amp * (0.3 + 1.2 * maxf(0.0, cos(ph)))   # bent while it swings through
		# In the air: one knee up and one leg trailing, reaching down as they fall.
		var reach := clampf(0.5 - _rise * 0.1, 0.0, 1.0)
		var tuck := lerpf(0.75, 0.3, reach) if side == "Left" else lerpf(-0.15, 0.1, reach)
		var fold := lerpf(1.1, 0.4, reach) if side == "Left" else lerpf(0.7, 0.25, reach)
		# Landing: both knees give so the feet stay where they are while the hips sink.
		var give := acos(clampf(1.0 - _crouch / LEG, 0.0, 1.0))
		swing = lerpf(swing, tuck, _air) + give
		knee = lerpf(knee, fold, _air) + give * 2.0
		swing = lerpf(swing, 1.25 if side == "Left" else 1.0, sit)
		knee = lerpf(knee, 0.1 if side == "Left" else 2.4, sit)
		rot[side + "UpperLeg"] = Basis(Vector3.RIGHT, swing)
		rot[side + "LowerLeg"] = Basis(Vector3.RIGHT, swing - knee)
		rot[side + "Foot"] = Basis(Vector3.RIGHT, (swing - knee) * 0.25)
	# Spine and head follow the aim; a forward lean when running.
	var lean := lerpf(-0.25 * walk * walk, 0.12, sit)
	rot["Spine"] = Basis(Vector3.RIGHT, 0.12 * _pitch + lean * 0.5)
	rot["Chest"] = Basis(Vector3.RIGHT, 0.25 * _pitch + lean)
	rot["UpperChest"] = Basis(Vector3.RIGHT, 0.4 * _pitch + lean)
	rot["Neck"] = Basis(Vector3.RIGHT, 0.6 * _pitch)
	rot["Head"] = Basis(Vector3.RIGHT, 0.9 * _pitch)
	var bob := -0.025 * walk * (1.0 - cos(2.0 * _phase)) * (1.0 - _air) * (1.0 - sit) - (_crouch + SLIDE_SINK * sit) / _model.scale.x
	# The gun at the shoulder, pitched with the aim; hands on it.
	var aim := Basis(Vector3.RIGHT, _pitch)
	var unit := 1.0 / _model.scale.x
	var gun_xf := Transform3D.IDENTITY
	if _gun:
		_solve(rot, bob)   # where the shoulders are
		var uc: int = _b["UpperChest"]
		var pivot := _g[uc] * (_rest_g[uc].affine_inverse() * _shoulders)
		var at := GUN_AT if GUN_LENGTH.has(_weapon_key()) else PISTOL_AT
		gun_xf = Transform3D(aim, pivot + aim * (at * unit))
		_gun.transform = gun_xf
	if alive and _gun:
		_hold(rot, "Right", gun_xf * _grip_r, aim * HAND_R.normalized(), POLE_R)
		_hold(rot, "Left", gun_xf * (_grip_l + Vector3(-0.015, -0.02, 0) * unit), aim * HAND_L.normalized(), POLE_L)
	else:
		for side in ["Left", "Right"]:   # arms down at their sides
			rot[side + "UpperArm"] = Basis(Vector3.BACK, 0.7 if side == "Left" else -0.7)
			rot[side + "LowerArm"] = rot[side + "UpperArm"]
		for side in ["Left", "Right"]:
			rot[side + "Hand"] = rot[side + "LowerArm"]
	_solve(rot, bob)
	for bone: String in rot:
		_set_pose(_b[bone])
	_set_pose(_b["Hips"])


func _set_pose(i: int) -> void:
	var p := _parent[i]
	var local := (_g[p].affine_inverse() * _g[i]) if p >= 0 else _g[i]
	_sk.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())
	_sk.set_bone_pose_position(i, local.origin)


## Every bone's pose in skeleton space: bones in `rot` take that rotation on top
## of their rest orientation; the others follow their parent as at rest.
func _solve(rot: Dictionary, bob: float) -> void:
	for i in _g.size():
		var p := _parent[i]
		var g: Transform3D = _rest_g[i] if p < 0 else _g[p] * _rest_l[i]
		var bone := _names[i]
		if rot.has(bone):
			g.basis = (rot[bone] as Basis) * _rest_g[i].basis
		if bone == "Hips":
			g.origin.y += bob
		_g[i] = g


## A hand on the gun: knuckles at `grip`, pointing along `dir`, the arm reaching it.
func _hold(rot: Dictionary, side: String, grip: Vector3, dir: Vector3, pole: Vector3) -> void:
	var rest_dir: Vector3 = _hand[side][0]
	var length: float = _hand[side][1]
	_reach(rot, side, grip - dir * length, pole)
	rot[side + "Hand"] = Basis(Quaternion(rest_dir, dir))


## Two-bone IK: turns the upper and lower arm so the wrist lands on `target`,
## the elbow bending towards `pole`. Uses the current _g for the shoulder.
func _reach(rot: Dictionary, side: String, target: Vector3, pole: Vector3) -> void:
	var ua: int = _b[side + "UpperArm"]
	var la: int = _b[side + "LowerArm"]
	var hd: int = _b[side + "Hand"]
	var a := _g[ua].origin
	var l1: float = _arm_len[side][0]
	var l2: float = _arm_len[side][1]
	var to := target - a
	var d := clampf(to.length(), 0.05, (l1 + l2) * 0.999)
	var dir := to.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var bend := (pole - dir * pole.dot(dir)).normalized()
	var elbow := a + dir * (cos_a * l1) + bend * (sqrt(1.0 - cos_a * cos_a) * l1)
	var wrist := a + dir * d
	var rest_upper := (_rest_g[la].origin - _rest_g[ua].origin).normalized()
	var rest_lower := (_rest_g[hd].origin - _rest_g[la].origin).normalized()
	rot[side + "UpperArm"] = Basis(Quaternion(rest_upper, (elbow - a).normalized()))
	rot[side + "LowerArm"] = Basis(Quaternion(rest_lower, (wrist - elbow).normalized()))
