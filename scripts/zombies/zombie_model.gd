class_name ZombieModel
extends RefCounted
## The rigged model of one zombie (assets/models/zombies/*.glb, built by
## art/zombies/build_zombies.py) and the glue between it and the zombie's six
## body regions.
##
## The zombie keeps its invisible capsule parts: they carry the hitboxes and
## become the ragdoll. Each region owns a few bones, fixed to its part:
##   - on its feet, the animation moves the bones and the parts follow them;
##   - ragdolled or getting up, the parts move and the bones follow them.
## A lost arm's bones shrink to nothing, and the debris is another copy of the
## model with only that arm showing.

const LOOPING := ["idle", "walk"]
## Metres a zombie covers in one second of the walk animation at speed 1.
const WALK_ANIM_SPEED := 1.07
const SHRUNK := Vector3(0.001, 0.001, 0.001)

var root: Node3D
var skeleton: Skeleton3D
var anim: AnimationPlayer

var _scene: PackedScene
var _skel_xform := Transform3D()       # skeleton space -> zombie space
var _bone_region := {}                 # bone index -> Hit.Region
var _primary := {}                     # Hit.Region -> bone index its part follows
var _offsets := {}                     # bone index -> Transform3D, bone relative to its region's part
var _order := PackedInt32Array()       # bone indices, parents before children
var _lost := {}                        # Hit.Region -> true


## The hit region a bone belongs to. Bones without a humanoid name of their
## own (fingers, a Root bone) take the region of their nearest named parent.
static func _region_for_bone(skel: Skeleton3D, bone: int) -> int:
	var named := _region_for_name(skel.get_bone_name(bone))
	if named != -1:
		return named
	var parent := skel.get_bone_parent(bone)
	return Hit.Region.TORSO if parent == -1 else _region_for_bone(skel, parent)


static func _region_for_name(bone_name: String) -> int:
	if bone_name in ["Neck", "Head"]:
		return Hit.Region.HEAD
	for part in ["UpperArm", "LowerArm", "Hand"]:
		if bone_name == "Left" + part:
			return Hit.Region.ARM_L
		if bone_name == "Right" + part:
			return Hit.Region.ARM_R
	for part in ["UpperLeg", "LowerLeg", "Foot", "Toes"]:
		if bone_name == "Left" + part:
			return Hit.Region.LEG_L
		if bone_name == "Right" + part:
			return Hit.Region.LEG_R
	if bone_name in ["Hips", "Spine", "Chest", "UpperChest", "LeftShoulder", "RightShoulder"]:
		return Hit.Region.TORSO
	return -1


func _init(scene: PackedScene, owner: Node3D) -> void:
	_scene = scene
	root = scene.instantiate() as Node3D
	root.name = "Model"
	owner.add_child(root)
	skeleton = _find_skeleton(root)
	anim = root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_prepare_meshes(root)

	var n: Node = skeleton
	while n != owner:
		_skel_xform = (n as Node3D).transform * _skel_xform
		n = n.get_parent()

	var depth := {}
	for i in skeleton.get_bone_count():
		_bone_region[i] = _region_for_bone(skeleton, i)
		var d := 0
		var p := skeleton.get_bone_parent(i)
		while p != -1:
			d += 1
			p = skeleton.get_bone_parent(p)
		depth[i] = d
	var bones := depth.keys()
	bones.sort_custom(func(a: int, b: int) -> bool: return depth[a] < depth[b])
	_order = PackedInt32Array(bones)
	_primary = {
		Hit.Region.TORSO: skeleton.find_bone("Spine"),
		Hit.Region.HEAD: skeleton.find_bone("Head"),
		Hit.Region.ARM_L: skeleton.find_bone("LeftUpperArm"),
		Hit.Region.ARM_R: skeleton.find_bone("RightUpperArm"),
		Hit.Region.LEG_L: skeleton.find_bone("LeftUpperLeg"),
		Hit.Region.LEG_R: skeleton.find_bone("RightUpperLeg"),
	}

	# The zombie drives the animation itself, so it can adjust bones afterwards.
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for anim_name in LOOPING:
		if anim.has_animation(anim_name):
			anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	# The first idle frame is the stance the hitbox layout is built from.
	anim.play("idle")
	anim.seek(0.0, true)


## Capsule layout (same format as Zombie._make_layout) fitted to the model's
## idle stance, so the hitboxes sit on the body you see.
func make_layout(look: ZombieLook) -> Dictionary:
	var gs := look.girth_scale
	var ls := look.limb_scale
	var hs := look.height_scale
	var head_r := 0.13 * look.head_scale
	var head := _bone_xform("Head")
	var head_c := head.origin + head.basis.y.normalized() * 0.11 * look.head_scale
	var layout := {}
	layout[Hit.Region.TORSO] = _capsule(_bone_xform("Hips").origin, _bone_xform("Neck").origin,
			0.16 * gs, 30.0 * gs * hs, null)
	layout[Hit.Region.HEAD] = {"radius": head_r, "height": 0.0, "pos": head_c, "rot": Vector3.ZERO,
			"mass": 5.0, "joint": _bone_xform("Neck").origin, "limit": 0.6}
	for side in [["Left", Hit.Region.ARM_L], ["Right", Hit.Region.ARM_R]]:
		var shoulder := _bone_xform(side[0] + "UpperArm").origin
		var hand := _bone_xform(side[0] + "Hand")
		var fingertips := hand.origin + hand.basis.y.normalized() * 0.15 * hs
		var arm := _capsule(shoulder, fingertips, 0.065 * ls, 4.0 * ls, shoulder)
		arm["limit"] = 1.2
		layout[side[1]] = arm
	for side in [["Left", Hit.Region.LEG_L], ["Right", Hit.Region.LEG_R]]:
		var hip := _bone_xform(side[0] + "UpperLeg").origin
		var ankle := _bone_xform(side[0] + "Foot").origin
		var leg := _capsule(hip, ankle - Vector3(0, 0.06, 0), 0.09 * ls, 10.0 * ls, hip)
		leg["limit"] = 0.9
		layout[side[1]] = leg
	return layout


## Ties every bone to its region's part. rest: Hit.Region -> Transform3D of the
## part in the idle stance, in zombie space.
func bind(rest: Dictionary) -> void:
	for i in skeleton.get_bone_count():
		var part: Transform3D = rest[_bone_region[i]]
		_offsets[i] = part.affine_inverse() * _skel_xform * skeleton.get_bone_global_pose(i)


## Plays an animation; restart begins it again even if it is already playing.
func play(anim_name: String, speed := 1.0, restart := false) -> void:
	anim.speed_scale = speed
	if anim.current_animation != anim_name or restart:
		anim.play(anim_name, 0.2)
		if restart:
			anim.seek(0.0, true)


func advance(delta: float) -> void:
	anim.advance(delta)
	_shrink_lost()


## Where region's part should be for the current animated pose, in zombie space.
func part_transform(region: int) -> Transform3D:
	var bone: int = _primary[region]
	return _skel_xform * skeleton.get_bone_global_pose(bone) * (_offsets[bone] as Transform3D).affine_inverse()


## Poses the skeleton from the parts. parts: Hit.Region -> Transform3D in zombie space.
func pose_from(parts: Dictionary) -> void:
	var to_skel := _skel_xform.affine_inverse()
	for i in _order:
		var region: int = _bone_region[i]
		if _lost.has(region) or not parts.has(region):
			continue
		skeleton.set_bone_global_pose(i, to_skel * (parts[region] as Transform3D) * (_offsets[i] as Transform3D))
	_shrink_lost()


func lose(region: int) -> void:
	_lost[region] = true
	_shrink_lost()


## A copy of the model showing only one region (a severed arm), placed so that
## the region's part sits at this node's origin.
func make_limb(region: int) -> Node3D:
	var limb := _scene.instantiate() as Node3D
	var sk := _find_skeleton(limb)
	var player := limb.find_child("AnimationPlayer", true, false)
	if player:
		player.queue_free()
	_prepare_meshes(limb)
	var to_skel := _skel_xform.affine_inverse()
	var anchor := (to_skel * (_offsets[_primary[region]] as Transform3D)).origin
	for i in _order:
		if _bone_region[i] == region:
			sk.set_bone_global_pose(i, to_skel * (_offsets[i] as Transform3D))
		else:
			sk.set_bone_global_pose(i, Transform3D(Basis.from_scale(SHRUNK), anchor))
	return limb


# --- Helpers ---------------------------------------------------------------

func _shrink_lost() -> void:
	for region in _lost:
		skeleton.set_bone_pose_scale(_primary[region], SHRUNK)


func _bone_xform(bone_name: String) -> Transform3D:
	return _skel_xform * skeleton.get_bone_global_pose(skeleton.find_bone(bone_name))


static func _capsule(a: Vector3, b: Vector3, radius: float, mass: float, joint: Variant) -> Dictionary:
	var dir := b - a
	if dir.y < 0.0:
		dir = -dir  # capsules are symmetric; keeps the rotation well defined for legs
	var basis := Basis(Quaternion(Vector3.UP, dir.normalized()))
	return {"radius": radius, "height": maxf((b - a).length() + radius, radius * 2.0 + 0.01),
			"pos": (a + b) / 2.0, "rot": basis.get_euler(), "mass": mass, "joint": joint, "limit": 0.0}


static func _find_skeleton(node: Node) -> Skeleton3D:
	return node.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


static func _prepare_meshes(node: Node) -> void:
	# Ragdolls carry the skin away from the zombie's origin: don't let the
	# renderer cull it by the rest-pose bounds.
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 3.0
