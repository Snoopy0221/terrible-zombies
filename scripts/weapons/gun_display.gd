class_name GunDisplay
extends RefCounted
## A gun's first-person model as a thing to look at: no hands, not animated,
## pointing left, centred on its parent and no longer than `longest` metres.

static func make(weapon: WeaponDef, parent: Node3D, longest: float, player: Node3D) -> Node3D:
	var node: Node3D
	if weapon.viewmodel != null:
		node = weapon.viewmodel.instantiate() as Node3D
	elif player != null:   # the pistol is part of player.tscn
		node = player.get_node("Head/Camera3D/Pistol").duplicate(0) as Node3D
		node.get_node("MuzzleFlash").free()
		node.visible = true
		for hand: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			if FPHands.is_hand(hand):
				hand.free()
	if node == null:
		return null
	node.process_mode = Node.PROCESS_MODE_DISABLED   # no hip pose, recoil or sway
	if node is GunView:
		(node as GunView).weapon = weapon
		(node as GunView).hands = false
	node.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	parent.add_child(node)
	var box := _bounds(node, parent)
	if box.size.x > 0.0:
		node.scale = Vector3.ONE * minf(longest / box.size.x, 1.6)
		node.position = -_bounds(node, parent).get_center()
	return node


## The bounds of the meshes on show, in `space`'s own coordinates.
static func _bounds(node: Node3D, space: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var back := space.global_transform.affine_inverse()
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var b := back * mi.global_transform * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out
