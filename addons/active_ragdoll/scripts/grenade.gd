class_name Grenade
extends RigidBody3D
## Thrown frag. On fuse-out it delivers two effects with distance falloff:
##  1) blast overpressure on the head, chest and lungs
##  2) fragments as radial raycasts, each a small penetrating hit.

var fuse := 1.6
var kpa_at_1m := 900.0      ## peak overpressure 1 m from burst
var frag_count := 48
var frag_energy := 0.9
var blast_radius := 7.0

func _ready() -> void:
	mass = 0.4
	can_sleep = false
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new(); sp.radius = 0.06
	cs.shape = sp
	add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.06; sm.height = 0.12
	mi.mesh = sm
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.15, 0.17, 0.12)
	mi.material_override = m
	add_child(mi)

func _physics_process(delta: float) -> void:
	fuse -= delta
	if fuse <= 0.0:
		_explode()

func _explode() -> void:
	var center := global_position
	var world := get_parent()
	# 1. overpressure on every subject body in range
	for subject in get_tree().get_nodes_in_group("subject"):
		if subject is Subject:
			for nm in subject.bodies:
				var body: RigidBody3D = subject.bodies[nm]
				var dist := maxf(0.4, body.global_position.distance_to(center))
				if dist > blast_radius:
					continue
				var peak := kpa_at_1m / pow(dist, 1.6)
				var energy := clampf(peak / 80.0, 0.0, 3.0)
				if energy < 0.05:
					continue
				var dir := (body.global_position - center).normalized()
				var impulse := clampf(peak * 0.02, 0.0, 14.0)
				subject.apply_hit(body, body.global_position, dir, Wound.Kind.BLAST, energy, impulse)
				# close-range barotrauma: lungs/airway
				if peak > 150.0:
					subject.anatomy.airway_damage = clampf(subject.anatomy.airway_damage + 0.3, 0.0, 1.0)
	# 2. fragments (radial)
	for i in frag_count:
		var dir := Vector3(randfn(0,1), randfn(0,1), randfn(0,1)).normalized()
		var hit := Weapon.ray_body(world, center, center + dir * blast_radius)
		if hit.is_empty():
			continue
		var col = hit.collider
		if col is RigidBody3D and col.has_meta("subject"):
			var subj: Subject = col.get_meta("subject")
			subj.apply_hit(col, hit.position, dir, Wound.Kind.FRAG, frag_energy, 2.0)
	# flash + cleanup
	var blood := get_tree().get_first_node_in_group("blood") as BloodSystem
	if blood:
		blood.spray(center, Vector3.UP, 30)
	queue_free()
