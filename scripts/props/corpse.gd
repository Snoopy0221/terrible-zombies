class_name Corpse
extends Node3D
## Someone who didn't make it out,
## posed once when the map loads. They bleed when hit, but nothing bumps into them.
##
## The origin is on the floor under the hips; they face -Z. `seat` and `table` are
## heights above it: the pose is worked out from them (the back bends until the
## head rests on the table, hands and feet reach for real surfaces).

enum Pose {
	TABLE,       ## sitting, slumped forward, a cheek on the table or bar
	SLUMPED,     ## sitting, sunk back in an armchair or sofa
	WALL,        ## on the floor, back against something
	FACE_DOWN,   ## on the floor
	ON_BACK,     ## on the floor
	SPRAWLED,    ## sitting, head thrown back over a sofa
}
const HATS := ["fedora", "cloche", "cap", "hard_hat", "headband", "feather"]
const HEAD_RADIUS := 0.1
const SKIN := Color(0.66, 0.7, 0.66)      ## what their colours are multiplied by
const CLOTHES := Color(0.6, 0.56, 0.54)

## A model in assets/models: one of the 1920s people, or someone the zombies also look like.
## Dresses don't survive sitting down: seat people in trousers.
@export var person := "humans/gentleman"
@export var clothes := Color.WHITE        ## tints what they wear, so no two look alike
@export var pose := Pose.TABLE
@export var seat := 0.48
@export var table := 0.8
@export_enum("Left:-1", "Right:1") var side := 1   ## the way the face turns

static var _materials := {}   ## the dead version of each material

var _sk: Skeleton3D
var _chest: Area3D


## Passes hits on it to the corpse (Combat looks for take_hit on what it hits).
class Part extends Area3D:
	func take_hit(hit: Hit) -> void:
		var gore := Gore.find(get_tree())
		if gore:
			gore.hit(self, hit.point, hit.direction, -hit.direction, 1.0)


func _ready() -> void:
	add_to_group("corpse")
	var model: Node3D = (load("res://assets/models/%s.glb" % person) as PackedScene).instantiate()
	add_child(model)
	_sk = model.find_children("*", "Skeleton3D", true, false)[0]
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var part := String(mi.name).trim_prefix(person.get_file() + "_")
		if pose in [Pose.TABLE, Pose.FACE_DOWN, Pose.ON_BACK, Pose.SPRAWLED] and HATS.any(func(h: String) -> bool: return part.contains(h)):
			mi.visible = false   # it fell off
		mi.layers = Gore.BODY_LAYER
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _dead(mi.get_active_material(i), SKIN if part.contains("body") else CLOTHES * clothes))
	match pose:
		Pose.TABLE: _pose_table()
		Pose.SLUMPED, Pose.SPRAWLED: _pose_slumped(pose == Pose.SPRAWLED)
		Pose.WALL: _pose_wall()
		_: _pose_lying(pose == Pose.FACE_DOWN)
	_add_hitboxes()
	_stain()


static func _dead(m: Material, tint: Color) -> Material:
	if not m is BaseMaterial3D:
		return m
	var key := [m, tint]
	if not _materials.has(key):
		var d := m.duplicate() as BaseMaterial3D
		d.albedo_color = Color(m.albedo_color * tint, m.albedo_color.a)
		_materials[key] = d
	return _materials[key]


# --- Poses (x right, y up, -z forward, metres) ---------------------------------------

func _pose_table() -> void:
	var s := float(side)
	# Bend until the head comes down to the table.
	var low := 0.0
	var high := deg_to_rad(100.0)
	for i in 14:
		var lean := (low + high) * 0.5
		_sk.reset_bone_poses()
		_hips(Vector3(0, seat + 0.1, 0.05), Basis(Vector3.RIGHT, -lean * 0.3))
		_bend(-lean * 0.7, 0.0)
		_head(Vector3(s * 0.25, 0.1, -1.0), Vector3(s, -0.55, 0.1))
		if _head_middle().y > table + HEAD_RADIUS:
			low = lean
		else:
			high = lean
	var head := _head_middle()
	# One arm on the table past the head, the other hanging.
	_arm(_name(s), Vector3(s * 0.24, table + 0.045, head.z - 0.2), Vector3(s, 0.35, 0.3), Vector3(-s * 0.4, -0.05, -1))
	var hang := _at(_name(-s) + "UpperArm")
	_arm(_name(-s), Vector3(hang.x - s * 0.06, hang.y - 0.6, hang.z + 0.08), Vector3(-s * 0.3, 0, 1), Vector3(0, -1, -0.1))
	var foot := maxf(0.08, seat - 0.4)
	_leg("Left", Vector3(-0.17, foot, -0.38), Vector3(-0.2, 1, -1), Vector3(-0.2, -0.15, -1))
	_leg("Right", Vector3(0.15, foot, -0.28), Vector3(0.1, 1, -1), Vector3(0.1, -0.15, -1))


func _pose_slumped(head_back: bool) -> void:
	var s := float(side)
	_hips(Vector3(0, seat + 0.11, -0.12), Basis(Vector3.RIGHT, 0.32))
	if head_back:
		_bend(0.08, -s * 0.2)
		_head(Vector3(s * 0.45, 0.35, 0.8), Vector3(s * 0.35, 0.85, -0.4))
	else:
		_bend(-0.12, -s * 0.42)
		_head(Vector3(s * 0.75, 0.45, -0.5), Vector3(s * 0.15, -0.85, -0.5))
	_arm(_name(s), Vector3(s * 0.33, seat + 0.09, -0.2), Vector3(s, 0, 0.6), Vector3(s * 0.1, -0.15, -1))
	_arm(_name(-s), Vector3(-s * 0.08, seat + 0.24, -0.22), Vector3(-s, -0.2, 0.5), Vector3(s * 0.6, -0.3, -0.7))
	_leg("Left", Vector3(-0.24, 0.08, -0.66), Vector3(-0.35, 1, -0.6), Vector3(-0.35, 0.25, -1))
	_leg("Right", Vector3(0.2, 0.08, -0.56), Vector3(0.3, 1, -0.6), Vector3(0.3, 0.1, -1))


func _pose_wall() -> void:
	var s := float(side)
	_hips(Vector3(0, 0.11, -0.12), Basis(Vector3.RIGHT, 0.22))
	_bend(-0.12, -s * 0.12)
	_head(Vector3(s * 0.45, 0.75, -0.55), Vector3(s * 0.2, -0.8, -0.6))
	_arm("Left", Vector3(-0.4, 0.05, -0.18), Vector3(-1, 0, 0.5), Vector3(-0.4, -0.05, -1))
	_arm("Right", Vector3(0.38, 0.05, -0.28), Vector3(1, 0, 0.5), Vector3(0.3, -0.05, -1))
	_leg("Left", Vector3(-0.22, 0.08, -0.9), Vector3(-0.3, 1, 0), Vector3(-0.6, 0.8, -0.3))
	_leg("Right", Vector3(0.24, 0.08, -0.62), Vector3(0.5, 1, 0), Vector3(0.6, 0.3, -0.9))


func _pose_lying(face_down: bool) -> void:
	var s := float(side)
	var ahead := -1.0 if face_down else 1.0   # which way along z the head is
	_hips(Vector3(0, 0.12, 0), Basis(Vector3.RIGHT, PI * 0.5 * ahead))
	_bend(0.0, 0.0)
	_turn("Spine", Vector3.UP, s * 0.16)
	_head(Vector3(s * 0.2, -0.05, ahead), Vector3(s, -0.3, 0) if face_down else Vector3(s * 0.8, 0.6, 0))
	_arm(_name(s), Vector3(s * 0.42, 0.05, ahead * 0.82), Vector3(s, 0, -ahead * 0.4), Vector3(s * 0.2, -0.05, ahead))
	_arm(_name(-s), Vector3(-s * 0.46, 0.05, ahead * 0.08), Vector3(-s, 0, 0), Vector3(-s * 0.3, -0.05, -ahead))
	var toes := Vector3(0, -0.25, 1) if face_down else Vector3(0, 0.7, -0.7)
	var k := 0.35 if person in ["humans/lady", "humans/flapper"] else 1.0   # a skirt keeps the legs together
	_leg(_name(s), Vector3(s * lerpf(0.09, 0.2, k), 0.08, -ahead * 0.85), Vector3(s, 0.2, 0), toes + Vector3(s * 0.5 * k, 0, 0))
	_leg(_name(-s), Vector3(-s * lerpf(0.1, 0.26, k), 0.08, -ahead * (0.6 if k == 1.0 else 0.8)), Vector3(-s, 0.15, 0), toes + Vector3(-s * 0.7 * k, 0, 0))


# --- Posing the skeleton --------------------------------------------------------------

static func _name(s: float) -> String:
	return "Right" if s > 0.0 else "Left"


func _where(bone: int) -> Transform3D:
	var t := _sk.get_bone_pose(bone)
	var p := _sk.get_bone_parent(bone)
	while p >= 0:
		t = _sk.get_bone_pose(p) * t
		p = _sk.get_bone_parent(p)
	return t


func _at(bone: String) -> Vector3:
	return _where(_sk.find_bone(bone)).origin


func _put(bone: int, t: Transform3D) -> void:
	_sk.set_bone_pose(bone, _where(_sk.get_bone_parent(bone)).affine_inverse() * t)


## Turns a bone, and all that hangs from it, about an axis through its joint.
func _turn(bone: String, axis: Vector3, angle: float) -> void:
	var i := _sk.find_bone(bone)
	var t := _where(i)
	_put(i, Transform3D(Basis(axis.normalized(), angle) * t.basis, t.origin))


## Turns a bone so that `child` lies along `dir` from it.
func _aim(bone: String, child: String, dir: Vector3) -> void:
	var i := _sk.find_bone(bone)
	var t := _where(i)
	var now := (_at(child) - t.origin).normalized()
	_put(i, Transform3D(Basis(Quaternion(now, dir.normalized())) * t.basis, t.origin))


func _hips(at: Vector3, turned: Basis) -> void:
	var i := _sk.find_bone("Hips")
	_put(i, Transform3D(turned * _sk.get_bone_global_rest(i).basis, at))


## Bends the back: `forward` about x (negative = forwards), `sideways` about z.
func _bend(forward: float, sideways: float) -> void:
	for bone: String in ["Spine", "Chest", "UpperChest"]:
		_turn(bone, Vector3.RIGHT, forward / 3.0)
		_turn(bone, Vector3.BACK, sideways / 3.0)


## The crown of the head points along `up`, the face towards `face`; the neck goes halfway.
func _head(up: Vector3, face: Vector3) -> void:
	var z := -(face - up.normalized() * face.dot(up.normalized())).normalized()
	var want := Basis(up.normalized().cross(z), up.normalized(), z)
	for bone: String in ["Neck", "Head"]:
		var i := _sk.find_bone(bone)
		var t := _where(i)
		var goal := (want * _sk.get_bone_global_rest(i).basis).orthonormalized()
		if bone == "Neck":
			goal = Basis(t.basis.get_rotation_quaternion().slerp(goal.get_rotation_quaternion(), 0.5))
		_put(i, Transform3D(goal, t.origin))


func _head_middle() -> Vector3:
	var i := _sk.find_bone("Head")
	var t := _where(i)
	return t.origin + (t.basis * _sk.get_bone_global_rest(i).basis.inverse()) * Vector3(0, 0.08, -0.02)


## Two bones reaching for `goal`, the joint between them pushed towards `pole`.
func _reach(upper: String, lower: String, end: String, goal: Vector3, pole: Vector3) -> void:
	var from := _at(upper)
	var a := from.distance_to(_at(lower))
	var c := _at(lower).distance_to(_at(end))
	var to := goal - from
	var d := clampf(to.length(), absf(a - c) + 0.01, a + c - 0.005)
	to = to.normalized()
	var out := (pole - to * pole.dot(to)).normalized()
	var along := (a * a - c * c + d * d) / (2.0 * d)
	var joint := from + to * along + out * sqrt(maxf(0.0, a * a - along * along))
	_aim(upper, lower, joint - from)
	_aim(lower, end, from + to * d - joint)


func _arm(s: String, goal: Vector3, pole: Vector3, hand: Vector3) -> void:
	_reach(s + "UpperArm", s + "LowerArm", s + "Hand", goal, pole)
	_aim(s + "Hand", s + "MiddleProximal", hand)


func _leg(s: String, goal: Vector3, pole: Vector3, toes: Vector3) -> void:
	_reach(s + "UpperLeg", s + "LowerLeg", s + "Foot", goal, pole)
	_aim(s + "Foot", s + "Toes", toes)


# --- Blood ------------------------------------------------------------------------------

func _add_hitboxes() -> void:
	for p: Array in [["Hips", "Neck", 0.15], ["LeftUpperLeg", "LeftLowerLeg", 0.08], ["RightUpperLeg", "RightLowerLeg", 0.08],
			["LeftLowerLeg", "LeftFoot", 0.06], ["RightLowerLeg", "RightFoot", 0.06], ["Head", "", 0.11]]:
		var from := _at(p[0])
		var to: Vector3 = _at(p[1]) if p[1] != "" else _head_middle()
		var part := Part.new()
		part.collision_layer = Combat.LAYER_HITBOX
		part.collision_mask = 0
		part.monitoring = false
		var shape := CapsuleShape3D.new()
		shape.radius = p[2]
		shape.height = from.distance_to(to) + p[2]
		var cs := CollisionShape3D.new()
		cs.shape = shape
		part.add_child(cs)
		part.transform = Transform3D(Basis(Quaternion(Vector3.UP, (to - from).normalized())), (from + to) * 0.5)
		add_child(part)
		if _chest == null:
			_chest = part


## Old blood soaked into their clothes, once the textures are drawn.
func _stain() -> void:
	await get_tree().process_frame   # the scene is still being put together
	if not is_inside_tree():
		return
	var gore := Gore.find(get_tree())
	if gore == null:   # no current scene (a check that adds the map by hand)
		return
	while not gore.ready_to_paint():
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var back := pose == Pose.TABLE or pose == Pose.FACE_DOWN
	var up := (_at("Neck") - _at("Spine")).normalized()
	var out := up.cross(Vector3.RIGHT).normalized() * (-1.0 if back else 1.0)
	out = out if (out.y > 0.0 or pose in [Pose.WALL, Pose.SLUMPED, Pose.SPRAWLED]) else -out
	var middle := _at("Chest").lerp(_at("Neck"), 0.35)
	gore.stain(_chest, to_global(middle + out * 0.1 + Vector3.RIGHT * side * 0.05), global_basis * out, 0.34)
