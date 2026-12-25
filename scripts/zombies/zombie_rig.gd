class_name ZombieRig
extends RefCounted
## The rigged model of one zombie (assets/models/zombies/*.glb) and the glue
## between its skeleton and the 16 parts of its active ragdoll (ZombieBody).
##
## The parts are sized from the bones in the model's idle stance, so the
## physics body you shoot is the body you see. Every frame each bone is placed
## by the part it belongs to (bone = part * fixed offset): there is no
## animation, the physics is the animation.
##
## A severed arm shrinks to nothing on the zombie, and a second copy of the
## model, showing only that arm, follows the flying parts instead.

const SHRUNK := Vector3(0.001, 0.001, 0.001)
## The jaw's hinge, from the Head bone. The bodies are made to it (assets/models/zombies/bodies/make_bodies.gd).
const JAW_AT := Vector3(0, 0.012, 0.022)
const JAW_WIDE := 0.50       ## rad it opens with the hands up to strike
const JAW_SLACK := Vector2(0.06, 0.20)   ## rad it hangs open otherwise, each zombie its own way
## Bone name -> part. Bones not listed (fingers, jaw, Root) take their parent's part.
const BONE_PART := {
	"Hips": "pelvis",
	"Spine": "torso", "Chest": "torso", "UpperChest": "torso",
	"LeftShoulder": "torso", "RightShoulder": "torso",
	"Neck": "neck", "Head": "head",
	"LeftUpperArm": "arm_l", "LeftLowerArm": "forearm_l", "LeftHand": "hand_l",
	"RightUpperArm": "arm_r", "RightLowerArm": "forearm_r", "RightHand": "hand_r",
	"LeftUpperLeg": "thigh_l", "LeftLowerLeg": "shin_l", "LeftFoot": "foot_l", "LeftToes": "foot_l",
	"RightUpperLeg": "thigh_r", "RightLowerLeg": "shin_r", "RightFoot": "foot_r", "RightToes": "foot_r",
}
## Base masses (kg) from the plugin's mannequin (Subject.SKELETON).
const MASS := {
	"pelvis": 11.0, "torso": 22.0, "neck": 5.0, "head": 4.5,
	"arm": 2.4, "forearm": 1.7, "hand": 0.5, "thigh": 8.0, "shin": 5.0, "foot": 1.2,
}

var root: Node3D
var skeleton: Skeleton3D
## Pelvis height above the feet in the idle stance (Subject.stand_height).
var stand_height := 0.92

var _scene: PackedScene
var _owner: Node3D
var _who := randi()   ## what it looks like up close (ZombieSkin)
var _skel_xform := Transform3D()   # skeleton space -> zombie space
var _rest_bones := {}              # bone name -> Transform3D in zombie space (idle stance)
var _bone_part := {}               # bone index -> part name ("" = not driven)
var _offsets := {}                 # bone index -> Transform3D, bone relative to its part
var _order := PackedInt32Array()   # bone indices, parents before children
var _lost := {}                    # part name -> true (hidden on the zombie)
var _limbs := []                   # severed-arm copies: {root, skeleton, parts: {name: body}}
## How far each hand's fingers are curled, 0 = the model's own pose (nearly
## open), 1 = a fist. ZombieBody sets it every tick.
var grip := {"l": 0.0, "r": 0.0}
var _fingers := {"l": [], "r": []}  # side -> [{bone, base: Transform3D, axis: Vector3, max: float}]
## How far a grip has to change before the fingers are moved (Zombie sets it by distance).
var grip_step := 0.01
var _grip_shown := {"l": -1.0, "r": -1.0}
var _palm := {"l": Vector3.BACK, "r": Vector3.BACK}   # side -> palm direction in the hand bone's frame
var _jaw := -1
var _jaw_rest := 0.1
var _jaw_open := 0.1
var _jaw_shown := -1.0


func _init(scene: PackedScene, owner: Node3D) -> void:
	_scene = scene
	_owner = owner
	root = _instance(owner)
	root.name = "Model"
	skeleton = _find_skeleton(root)
	_jaw = skeleton.find_bone("Jaw")
	_jaw_rest = lerpf(JAW_SLACK.x, JAW_SLACK.y, fposmod(_who * 0.618034, 1.0))
	# The first idle frame is the stance the parts are built from.
	var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player and player.has_animation("idle"):
		player.play("idle")
		player.seek(0.0, true)
	var n: Node = skeleton
	while n != root:
		_skel_xform = (n as Node3D).transform * _skel_xform
		n = n.get_parent()
	_skel_xform = root.transform * _skel_xform

	var depth := {}
	for i in skeleton.get_bone_count():
		_bone_part[i] = _part_for_bone(i)
		var d := 0
		var p := skeleton.get_bone_parent(i)
		while p != -1:
			d += 1
			p = skeleton.get_bone_parent(p)
		depth[i] = d
		_rest_bones[skeleton.get_bone_name(i)] = _skel_xform * skeleton.get_bone_global_pose(i)
	var bones := depth.keys()
	bones.sort_custom(func(a: int, b: int) -> bool: return depth[a] < depth[b])
	_order = PackedInt32Array(bones)


## The 16 parts fitted to the model's idle stance, in zombie space:
## part name -> {pos, shape, shape_xform, joint, parent, mass, zone, region}.
func make_layout(look: ZombieLook) -> Dictionary:
	var gs := look.girth_scale
	var ls := look.limb_scale
	var hs := look.height_scale
	var trunk := gs * hs
	var limb := ls * hs
	var out := {}

	var hips := _pos("Hips")
	out["pelvis"] = _part(hips, _capsule_v(0.13 * gs, 0.06), "", hips, MASS.pelvis * trunk,
			HitZone.Zone.PELVIS, "axial")
	out["torso"] = _segment(_pos("Spine"), _pos("Neck"), 0.16 * gs, "pelvis", MASS.torso * trunk,
			HitZone.Zone.CHEST, "axial")
	out["neck"] = _segment(_pos("Neck"), _pos("Head"), 0.05 * gs, "torso", MASS.neck,
			HitZone.Zone.NECK, "axial")
	var head: Transform3D = _rest_bones["Head"]
	var head_c := head.origin + head.basis.y.normalized() * 0.11 * look.head_scale
	out["head"] = _part(head_c, _sphere(0.12 * look.head_scale), "neck", head.origin, MASS.head,
			HitZone.Zone.HEAD, "axial")

	for s in [["Left", "l", HitZone.Zone.ARM_L, HitZone.Zone.LEG_L],
			["Right", "r", HitZone.Zone.ARM_R, HitZone.Zone.LEG_R]]:
		var side: String = s[0]
		var sfx: String = s[1]
		out["arm_" + sfx] = _segment(_pos(side + "UpperArm"), _pos(side + "LowerArm"), 0.055 * ls,
				"torso", MASS.arm * limb, s[2], "arm")
		out["forearm_" + sfx] = _segment(_pos(side + "LowerArm"), _pos(side + "Hand"), 0.045 * ls,
				"arm_" + sfx, MASS.forearm * limb, s[2], "arm")
		var hand: Transform3D = _rest_bones[side + "Hand"]
		out["hand_" + sfx] = _part(hand.origin + hand.basis.y.normalized() * 0.07 * hs,
				_sphere(0.05 * ls), "forearm_" + sfx, hand.origin, MASS.hand * limb, s[2], "arm")

		out["thigh_" + sfx] = _segment(_pos(side + "UpperLeg"), _pos(side + "LowerLeg"), 0.08 * ls,
				"pelvis", MASS.thigh * limb, s[3], "leg")
		out["shin_" + sfx] = _segment(_pos(side + "LowerLeg"), _pos(side + "Foot"), 0.06 * ls,
				"thigh_" + sfx, MASS.shin * limb, s[3], "leg")
		var heel := _pos(side + "Foot")
		var toe: Vector3 = _pos(side + "Toes") if _rest_bones.has(side + "Toes") else heel + Vector3(0, 0, -0.14)
		var length := Vector2(toe.x - heel.x, toe.z - heel.z).length() + 0.1
		var box := BoxShape3D.new()
		box.size = Vector3(0.1 * ls, 0.06, length)
		var mid := (heel + toe) / 2.0
		out["foot_" + sfx] = _part(Vector3(mid.x, 0.035, mid.z), box, "shin_" + sfx, heel,
				MASS.foot * limb, s[3], "foot")

	stand_height = hips.y * 0.98   # knees just off locked, so the feet keep contact
	return out


## Ties every bone to its part. rest: part name -> Transform3D in zombie space.
func bind(rest: Dictionary) -> void:
	for i in skeleton.get_bone_count():
		var part: String = _bone_part[i]
		if part != "":
			_offsets[i] = (rest[part] as Transform3D).affine_inverse() \
					* _rest_bones[skeleton.get_bone_name(i)]
	# The physics is the animation from now on.
	var player := root.find_child("AnimationPlayer", true, false)
	if player:
		player.free()
	# Which bones update() sets: the top bone of each part. A bone under a bone
	# of the same part keeps a fixed local pose (its idle-stance one), set here.
	_top = PackedInt32Array()
	for i in _order:
		var part: String = _bone_part[i]
		if part == "":
			continue
		var q := skeleton.get_bone_parent(i)
		var qpart: String = _bone_part.get(q, "")
		if q != -1 and qpart == part:
			skeleton.set_bone_pose(i, (_offsets[q] as Transform3D).affine_inverse() * (_offsets[i] as Transform3D))
			continue
		_top.append(i)
		_top_parent[i] = q
		if q != -1 and qpart == "":
			_fixed_global[q] = skeleton.get_bone_global_pose(q)   # above the hips: never moves
	_bind_fingers()


## Every finger bone with the axis it curls about. Each finger's own rest bend
## shows which way is the palm: its tip sits a little toward it, so the curl
## axis is the one that carries the bone's length (+Y) further that way.
func _bind_fingers() -> void:
	for side in [["Left", "l"], ["Right", "r"]]:
		var hand := skeleton.find_bone(side[0] + "Hand")
		var palm := Vector3.ZERO
		for finger in ["Index", "Middle", "Ring", "Little", "Thumb"]:
			var chain: Array = ["Metacarpal", "Proximal", "Distal"] if finger == "Thumb" \
					else ["Proximal", "Intermediate", "Distal"]
			var first := skeleton.find_bone(side[0] + finger + chain[0])
			var last := skeleton.find_bone(side[0] + finger + chain[2])
			if first == -1 or last == -1:
				continue
			var tip := skeleton.get_bone_global_rest(first).affine_inverse() * skeleton.get_bone_global_rest(last).origin
			var bend := Vector3(tip.x, 0.0, tip.z)
			var axis := Vector3.RIGHT if bend.length() < 0.02 * tip.length() \
					else Vector3.UP.cross(bend.normalized()).normalized()
			if finger != "Thumb" and hand != -1:
				# This finger's curl direction, seen from the hand bone.
				var rel := skeleton.get_bone_global_rest(hand).basis.inverse() * skeleton.get_bone_global_rest(first).basis
				palm += (rel * axis.cross(Vector3.UP)).normalized()   # the way the fingertips curl
			for k in chain.size():
				var b := skeleton.find_bone(side[0] + finger + chain[k])
				if b == -1:
					continue
				# Knuckles bend about 80°, the middle joints 95°, the tips 60°; a thumb folds less.
				var most: float = [1.4, 1.65, 1.05][k] * (0.55 if finger == "Thumb" else 1.0)
				(_fingers[side[1]] as Array).append({"bone": b, "base": skeleton.get_bone_pose(b), "axis": axis, "max": most})
		if palm.length() > 0.1:
			_palm[side[1]] = palm.normalized()


## The hand part's palm and finger directions, in the part's own frame
## (palm = the side the fingers curl toward).
func hand_axes(side: String) -> Dictionary:
	var b := skeleton.find_bone(("Left" if side == "l" else "Right") + "Hand")
	if b == -1 or not _offsets.has(b):
		return {"palm": Vector3.FORWARD, "fingers": Vector3.DOWN}
	var basis := (_offsets[b] as Transform3D).basis.orthonormalized()
	return {"palm": (basis * (_palm[side] as Vector3)).normalized(), "fingers": (basis * Vector3.UP).normalized()}


func _pose_fingers() -> void:
	for side: String in _fingers:
		var g := clampf(float(grip[side]), 0.0, 1.0)
		if absf(g - float(_grip_shown[side])) < grip_step or _lost.has("hand_" + side):
			continue
		_grip_shown[side] = g
		for f: Dictionary in _fingers[side]:
			var base: Transform3D = f.base
			skeleton.set_bone_pose(f.bone, Transform3D(base.basis * Basis(f.axis, g * float(f.max)), base.origin))


## The mouth: hanging open, working now and then, wide as the hands come up to strike. It goes by
## where the parts are, so a zombie drawn from what the host sends (ZombiePuppet) does it too.
func _pose_jaw() -> void:
	if _jaw == -1 or grip_step > 0.02 and _jaw_shown >= 0.0 and Engine.get_process_frames() % 4 != _who % 4:
		return
	var torso: Transform3D = _shown[_part_index["torso"]]
	var up := torso.basis.y
	var neck := (_shown[_part_index["neck"]] as Transform3D).origin
	var high := -1.0
	for hand: int in [_part_index["hand_l"], _part_index["hand_r"]]:
		if not _part_lost[hand]:
			high = maxf(high, (_shown[hand].origin - neck).dot(up))
	var t := Time.get_ticks_msec() * 0.001 + _who % 97
	var goal := _jaw_rest
	if not _still:
		goal += 0.10 * maxf(0.0, sin(t * 1.1) + sin(t * 2.7) * 0.6 - 0.6)
	var strike := smoothstep(-0.02, 0.13, high)
	goal = lerpf(goal, JAW_WIDE + 0.04 * sin(t * 17.0), strike)
	_jaw_open = goal if _jaw_shown < 0.0 else lerpf(_jaw_open, goal, minf(skeleton.get_process_delta_time() * 9.0, 1.0))
	if absf(_jaw_open - _jaw_shown) > maxf(grip_step, 0.01) * 0.6:
		_jaw_shown = _jaw_open
		skeleton.set_bone_pose_rotation(_jaw, Quaternion(Vector3.RIGHT, _jaw_open))


const CULL_MARGIN := 0.4
const BROWS_RANGE := 9.0    ## m: brows and lashes are under a pixel thick past here
const EYES_RANGE := 16.0    ## m: and so are the eyes past here

var _part_nodes: Array[Node3D] = []     ## the driven parts, in PART order (see _index)
var _part_index := {}                   ## part name -> its place in the lists here
var _part_lost := PackedByteArray()     ## 1 = came off with an arm
var _prev: Array[Transform3D] = []      ## each part's transform one physics tick ago
var _curr: Array[Transform3D] = []      ## and at the last physics tick
var _shown: Array[Transform3D] = []     ## and as drawn this frame
var _captured := false
var _moved_last := true
## For each top bone: its part, its parent's part (-1 = the skeleton itself), and
## the fixed transforms either side of the two parts' poses.
var _bone_at := PackedInt32Array()
var _bone_over := PackedInt32Array()
var _bone_pre: Array[Transform3D] = []
var _bone_post: Array[Transform3D] = []
var _still := false             ## no part moved for the last two ticks
var _last_inv := Transform3D()  ## the skeleton's inverse when the skin was last placed
var _top := PackedInt32Array()  ## bones update() sets, parents before children
var _top_parent := {}           ## top bone -> its parent bone (-1 for the root)
var _fixed_global := {}         ## undriven parent bone -> its fixed skeleton-space pose


## Records where every part is this physics tick. Call once per physics frame.
## The skin is drawn between this and the tick before, so at a render rate
## above the physics rate it glides instead of stepping 60 times a second.
func capture(bodies: Dictionary) -> void:
	if _part_nodes.is_empty():
		_index(bodies)
	var before := _curr
	var now := _prev   # (written over)
	if not _captured:
		_captured = true
		for i in _part_nodes.size():
			if not _part_lost[i]:
				before[i] = _part_nodes[i].global_transform
	var moved := false
	for i in _part_nodes.size():
		if _part_lost[i]:
			continue
		now[i] = _part_nodes[i].global_transform
		if not moved and not before[i].is_equal_approx(now[i]):
			moved = true
	_prev = before
	_curr = now
	# Nothing moved for two ticks (a corpse at rest): the skin is already where it
	# would be drawn, so update() can skip it until something moves again.
	_still = not moved and not _moved_last
	_moved_last = moved


## Lists the parts and works out what never changes between them and the bones.
func _index(bodies: Dictionary) -> void:
	for part: String in bodies:
		_part_index[part] = _part_nodes.size()
		_part_nodes.append(bodies[part])
		_part_lost.append(1 if _lost.has(part) else 0)
		_prev.append(Transform3D())
		_curr.append(Transform3D())
		_shown.append(Transform3D())
	for i in _top:
		var q: int = _top_parent[i]
		var qpart: String = _bone_part.get(q, "")
		_bone_at.append(_part_index[_bone_part[i]])
		_bone_over.append(-1 if qpart == "" else int(_part_index[qpart]))
		_bone_pre.append((_fixed_global.get(q, Transform3D.IDENTITY) if qpart == "" else _offsets[q] as Transform3D).affine_inverse())
		_bone_post.append(_offsets[i])


## Places the skin on the parts. Call once per rendered frame.
##
## Only the top bone of each part is set (Hips, Spine, Neck, Head, the upper
## arms, forearms, hands, thighs, shins, feet): every other bone rides on a
## bone of the same part at a fixed offset, so its local pose never changes
## (bind() sets it once). Each top bone's local pose is worked out here from
## its parent's part rather than with set_bone_global_pose, which makes the
## skeleton recompute every bone on each call. The pose drawn is the same.
func update(bodies: Dictionary) -> void:
	if _part_nodes.is_empty():
		_index(bodies)
	var inv := skeleton.global_transform.affine_inverse()
	if not (_still and inv.is_equal_approx(_last_inv)):
		_last_inv = inv
		var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
		var teleported := _captured and _prev[0].origin.distance_squared_to(_curr[0].origin) > 1.0
		for p in _part_nodes.size():
			if _part_lost[p]:
				continue
			if not _captured:
				_shown[p] = _part_nodes[p].global_transform
			elif teleported:
				_shown[p] = _curr[p]   # don't smear it across the gap
			else:
				_shown[p] = _prev[p].interpolate_with(_curr[p], f)
		for n in _top.size():
			var at := _bone_at[n]
			if _part_lost[at]:
				continue
			var over := _bone_over[n]
			var parent_inv := inv if over < 0 else _shown[over].affine_inverse()
			skeleton.set_bone_pose(_top[n], _bone_pre[n] * parent_inv * _shown[at] * _bone_post[n])
	_pose_jaw()
	_pose_fingers()
	for part in _lost:
		var top := _top_bone(part)
		if top != -1:
			skeleton.set_bone_pose_scale(top, SHRUNK)
	for limb: Dictionary in _limbs:
		_update_limb(limb)


## Hides the given parts on the zombie and shows them on a separate copy that
## follows those (now loose) bodies. Returns the copy, for remove_limb().
func sever(parts: Array) -> Dictionary:
	var by_name := {}
	for body: RigidBody3D in parts:
		_lost[String(body.name)] = true
		if _part_index.has(String(body.name)):
			_part_lost[_part_index[String(body.name)]] = 1
		by_name[String(body.name)] = body
	var copy := _instance(_owner)
	copy.name = "SeveredLimb"
	copy.top_level = true
	copy.global_transform = Transform3D.IDENTITY
	var player := copy.find_child("AnimationPlayer", true, false)
	if player:
		player.free()
	var limb := {"root": copy, "skeleton": _find_skeleton(copy), "parts": by_name}
	_limbs.append(limb)
	_update_limb(limb)
	return limb


func remove_limb(limb: Dictionary) -> void:
	_limbs.erase(limb)
	if is_instance_valid(limb.root):
		(limb.root as Node).queue_free()


# --- Helpers -----------------------------------------------------------------

func _update_limb(limb: Dictionary) -> void:
	var sk: Skeleton3D = limb.skeleton
	var parts: Dictionary = limb.parts
	for p in parts.values():
		if not is_instance_valid(p):
			return
	var inv := sk.global_transform.affine_inverse()
	var anchor := inv * (parts.values()[0] as Node3D).global_position
	var shrunk := Transform3D(Basis.from_scale(SHRUNK), anchor)
	for i in _order:
		var part: String = _bone_part[i]
		if parts.has(part):
			sk.set_bone_global_pose(i, inv * (parts[part] as Node3D).global_transform * (_offsets[i] as Transform3D))
		else:
			sk.set_bone_global_pose(i, shrunk)


## The highest bone driven by `part` (shrinking it hides everything below).
func _top_bone(part: String) -> int:
	for i in _order:
		if _bone_part[i] == part:
			return i
	return -1


func _part_for_bone(bone: int) -> String:
	var bone_name := skeleton.get_bone_name(bone)
	if BONE_PART.has(bone_name):
		return BONE_PART[bone_name]
	var parent := skeleton.get_bone_parent(bone)
	return "" if parent == -1 else _part_for_bone(parent)


func _pos(bone_name: String) -> Vector3:
	return (_rest_bones[bone_name] as Transform3D).origin


func _instance(owner: Node3D) -> Node3D:
	var node := _scene.instantiate() as Node3D
	var sk := _find_skeleton(node)
	var jaw := sk.add_bone("Jaw")
	sk.set_bone_parent(jaw, sk.find_bone("Head"))
	sk.set_bone_rest(jaw, Transform3D(Basis.IDENTITY, JAW_AT))
	sk.set_bone_pose_position(jaw, JAW_AT)
	owner.add_child(node)
	ZombieSkin.dress(node, _who)
	# The renderer follows the bones for the skin's bounds; the margin covers a
	# frame's lag. (A wide one puts every zombie in shadow maps it isn't near.)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = CULL_MARGIN
		mi.layers = Gore.BODY_LAYER   # body blood paints only zombies, floor blood never does
		# Eyebrows, eyelashes and eyes cast shadows too small to see, but each
		# one is drawn again into every shadow map (six faces per lamp).
		var nm := String(mi.name)
		if nm.contains("eyebrow") or nm.contains("eyelash") or nm.ends_with("low-poly"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = EYES_RANGE if nm.ends_with("low-poly") else BROWS_RANGE
	return node


static func _part(pos: Vector3, shape: Shape3D, parent: String, joint: Vector3, mass: float,
		zone: int, part_region: String, shape_xform := Transform3D.IDENTITY) -> Dictionary:
	return {"pos": pos, "shape": shape, "shape_xform": shape_xform, "parent": parent,
			"joint": joint, "mass": mass, "zone": zone, "region": part_region}


## A capsule from a to b, jointed to its parent at a.
static func _segment(a: Vector3, b: Vector3, radius: float, parent: String, mass: float,
		zone: int, part_region: String) -> Dictionary:
	var dir := (b - a).normalized()
	if dir.y < 0.0:
		dir = -dir  # capsules are symmetric; keeps the rotation well defined for limbs hanging down
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = maxf((b - a).length() + radius, radius * 2.0 + 0.01)
	var xform := Transform3D(Basis(Quaternion(Vector3.UP, dir)), Vector3.ZERO)
	return _part((a + b) / 2.0, cap, parent, a, mass, zone, part_region, xform)


static func _capsule_v(radius: float, mid: float) -> CapsuleShape3D:
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = radius * 2.0 + mid
	return cap


static func _sphere(radius: float) -> SphereShape3D:
	var s := SphereShape3D.new()
	s.radius = radius
	return s


static func _find_skeleton(node: Node) -> Skeleton3D:
	return node.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
