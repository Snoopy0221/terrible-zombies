extends SceneTree
## Checks the corpses in the casino: each is posed on its seat with its head on the
## table (or down on the floor), clear of the machines and the vault's buttons, bleeds
## when shot, earns no points, and doesn't get in the way.
##   godot --headless --fixed-fps 60 --path . --script res://scripts/dev/corpses_check.gd
## Exits with code 1 if a check fails.

var _failures := 0


func _initialize() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _run() -> void:
	await process_frame
	root.get_node("/root/Config").rounds_autostart = false
	root.get_node("/root/DevTools").ai_frozen = true
	change_scene_to_file("res://scenes/casino.tscn")
	for i in 90:
		await physics_frame
	var player: Node3D = get_first_node_in_group("player")
	var points: Node = get_first_node_in_group("points")
	var combat := root.get_node("/root/Combat")
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var all := get_nodes_in_group("corpse")
	await create_timer(1.0).timeout
	# The blood textures are painted in real time, however fast the game runs here.
	while not get_first_node_in_group("gore").ready_to_paint():
		await process_frame
	_check(all.size() == 13, "%d corpses" % all.size())
	var keep_clear := get_nodes_in_group("vault_button") + get_nodes_in_group("mystery_box_spot") + get_nodes_in_group("perk_machine") + get_nodes_in_group("pack_a_punch")
	for c: Node3D in all:
		var head: Vector3 = c._head_middle()
		var table: bool = c.pose == 0
		if table:
			_check(absf(head.y - c.table - 0.1) < 0.03, "%s: head on the table" % c.name)
		elif c.pose >= 3 and c.pose != 5:
			_check(head.y < 0.25, "%s: down on the floor (head at %.2f)" % [c.name, head.y])
		else:
			_check(head.y > c.seat + 0.35, "%s: sitting (head at %.2f)" % [c.name, head.y])
		var near := INF
		for k: Node3D in keep_clear:
			near = minf(near, k.global_position.distance_to(c.global_position))
		_check(near > 1.3, "%s: clear of the machines (%.1f m)" % [c.name, near])
		# Shot by the game's own code: from above, or from in front if they sit against something.
		var from := (-c.global_basis.z * 0.6 + Vector3.UP * 0.2) if c.pose == 2 else Vector3.UP * 0.8
		var part: Node3D = c._chest
		var marks := part.get_child_count()
		var before: int = points.total
		combat.fire_ray(player, part.global_position + from, -from.normalized(), player.primary_weapon)
		_check(part.get_child_count() > marks and points.total == before, "%s: bleeds when shot, for no points" % c.name)
		# Only what bullets hit; people walk past or through.
		var q := PhysicsPointQueryParameters3D.new()
		q.position = part.global_position
		q.collision_mask = 1 | 2 | 4
		_check(space.intersect_point(q).filter(func(r: Dictionary) -> bool: return c.is_ancestor_of(r.collider)).is_empty(), "%s: doesn't block anyone" % c.name)
	print("CORPSES CHECK: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)
