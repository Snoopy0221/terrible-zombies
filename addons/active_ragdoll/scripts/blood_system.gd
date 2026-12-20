class_name BloodSystem
extends Node3D
## Gore visuals: a short fast spray of small droplets that fall and MERGE into a
## few small floor pools near the body, plus small flat wound decals. Tuned to the
## original's restrained look — a localized splatter, not a floor of lily-pads.

const MAX_DROPLETS := 220
const MAX_POOLS := 90
const GROUND_Y := 0.008        ## sits flat on the floor, not hovering above it
const MERGE_DIST := 0.32       ## landed droplets within this join an existing pool
const POOL_BASE := 0.028       ## new pool radius
const POOL_MAX := 0.11         ## a pool never grows past this (no giant lily-pads)
const POOL_GROW := 0.004
const DROP_LIFE := 2.5

var _droplets: Array = []       ## [{node, vel, age}]
var _pools: Array = []          ## [{node, r}]
var _drop_mesh: SphereMesh
var _mat: StandardMaterial3D
var _pool_mat: StandardMaterial3D

func _ready() -> void:
	add_to_group("blood")
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.38, 0.015, 0.02)
	_mat.roughness = 0.2
	_pool_mat = StandardMaterial3D.new()
	_pool_mat.albedo_color = Color(0.3, 0.01, 0.015)
	_pool_mat.roughness = 0.15
	_pool_mat.metallic = 0.2
	_drop_mesh = SphereMesh.new()
	_drop_mesh.radius = 0.013
	_drop_mesh.height = 0.026
	_drop_mesh.radial_segments = 5
	_drop_mesh.rings = 2

## A quick spray: droplets launched mostly along dir (plus a little lateral/up),
## then gravity drops them fast. amount is kept small.
func spray(world_pos: Vector3, dir: Vector3, amount: int) -> void:
	amount = clampi(amount, 1, 14)
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	for i in amount:
		if _droplets.size() >= MAX_DROPLETS:
			_retire_oldest_droplet()
		var m := MeshInstance3D.new()
		m.mesh = _drop_mesh
		m.material_override = _mat
		add_child(m)
		m.global_position = world_pos
		var lat := Vector3(randf_range(-1, 1), randf_range(-0.1, 0.5), randf_range(-1, 1))
		var vel: Vector3 = d * randf_range(1.8, 3.6) + lat * 0.6   ## stays near the wound
		_droplets.append({"node": m, "vel": vel, "age": 0.0})

func _physics_process(delta: float) -> void:
	var g := Vector3.DOWN * 9.8 * delta
	var alive := []
	for dp in _droplets:
		var node: MeshInstance3D = dp.node
		if not is_instance_valid(node):
			continue
		dp.age += delta
		dp.vel += g
		node.global_position += dp.vel * delta
		if node.global_position.y <= GROUND_Y:
			_land(node.global_position)
			node.queue_free()
		elif dp.age > DROP_LIFE:
			node.queue_free()
		else:
			alive.append(dp)
	_droplets = alive

## A landed droplet grows the nearest pool, or starts a small new one.
func _land(pos: Vector3) -> void:
	var p2 := Vector3(pos.x, GROUND_Y, pos.z)
	var best = null
	var best_d := MERGE_DIST
	for pl in _pools:
		if not is_instance_valid(pl.node):
			continue
		var dist := Vector2(pl.node.global_position.x - p2.x, pl.node.global_position.z - p2.z).length()
		if dist < best_d:
			best_d = dist; best = pl
	if best != null:
		best.r = minf(best.r + POOL_GROW, POOL_MAX)
		var s: float = best.r / POOL_BASE
		best.node.scale = Vector3(s, 1.0, s)
		return
	if _pools.size() >= MAX_POOLS:
		var old = _pools.pop_front()
		if is_instance_valid(old.node):
			old.node.queue_free()
	var cyl := CylinderMesh.new()
	cyl.top_radius = POOL_BASE; cyl.bottom_radius = POOL_BASE; cyl.height = 0.012
	cyl.radial_segments = 10
	var m := MeshInstance3D.new()
	m.mesh = cyl
	m.material_override = _pool_mat
	add_child(m)
	m.global_position = p2
	m.rotate_y(randf() * TAU)
	_pools.append({"node": m, "r": POOL_BASE})

func _retire_oldest_droplet() -> void:
	if _droplets.is_empty():
		return
	var d = _droplets.pop_front()
	if is_instance_valid(d.node):
		d.node.queue_free()

## Small flat splotch stuck at the wound site on the body.
func wound_decal(parent: Node3D, local_pos: Vector3) -> void:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.035
	sm.height = 0.07
	sm.radial_segments = 6
	sm.rings = 3
	m.mesh = sm
	m.material_override = _mat
	parent.add_child(m)
	m.position = local_pos
	m.scale = Vector3(1.0, 0.25, 1.0)   ## flattened against the skin
