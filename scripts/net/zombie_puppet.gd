class_name ZombiePuppet
extends Node3D
## One of the host's zombies, as a joining player sees it (co-op prototype,
## see Net). There's no AI or physics here: the host sends where each of the
## zombie's 16 body parts is, 20 times a second, and this poses the same skin
## (ZombieRig) on them. It draws INTERP_DELAY behind the newest snapshot so it
## can blend between two of them instead of stepping.

const INTERP_DELAY := 0.1   ## seconds behind the newest snapshot
const KEEP := 6             ## snapshots kept

var look: ZombieLook

var _rig: ZombieRig
var _parts := {}            ## part name -> RigidBody3D (frozen, no collision: just a transform)
var _snaps: Array = []      ## [{t, seq, xf: {part: Transform3D}}], oldest first
var _last_seq := -1
var _clock := 0.0
var _limbs: Array = []


func _ready() -> void:
	if look == null:
		look = ZombieLook.new()
	_rig = ZombieRig.new(look.model if look.model else load(Zombie.FALLBACK_MODEL), self)
	var layout := _rig.make_layout(look)
	var rest := {}
	for nm: String in layout:
		var b := RigidBody3D.new()   # a RigidBody3D so ZombieRig.sever() takes it
		b.name = nm
		b.freeze = true
		b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		b.collision_layer = 0
		b.collision_mask = 0
		b.top_level = true
		add_child(b)
		var at := Transform3D(Basis.IDENTITY, layout[nm].pos)
		b.global_transform = global_transform * at
		rest[nm] = at
		_parts[nm] = b
	_rig.bind(rest)


## A snapshot: 16 parts from data[offset], 7 floats each (position, rotation).
func push(seq: int, data: PackedFloat32Array, offset: int) -> void:
	if seq <= _last_seq:
		return   # arrived late, out of order
	_last_seq = seq
	var xf := {}
	var i := offset
	for nm: String in Net.PARTS:
		if data[i] < Net.MISSING * 0.5:
			var q := Quaternion(data[i + 3], data[i + 4], data[i + 5], data[i + 6]).normalized()
			xf[nm] = Transform3D(Basis(q), Vector3(data[i], data[i + 1], data[i + 2]))
		i += 7
	_snaps.append({"t": _clock, "xf": xf})
	if _snaps.size() > KEEP:
		_snaps.pop_front()


## An arm came off on the host: give it its own skin, as the zombie does.
func sever(names: Array) -> void:
	var bodies: Array = []
	for nm in names:
		if _parts.has(nm):
			bodies.append(_parts[nm])
	if bodies.is_empty():
		return
	var limb := _rig.sever(bodies)
	_limbs.append(limb)
	get_tree().create_timer(Config.debris_lifetime).timeout.connect(func() -> void:
		if is_instance_valid(self) and _rig:
			_rig.remove_limb(limb))


func _physics_process(delta: float) -> void:
	_clock += delta
	if _snaps.is_empty():
		return
	var t := _clock - INTERP_DELAY
	var a: Dictionary = _snaps[0]
	var b: Dictionary = _snaps[0]
	for s: Dictionary in _snaps:
		if float(s.t) <= t:
			a = s
			b = s
		else:
			b = s
			break
	var span := float(b.t) - float(a.t)
	var f := clampf((t - float(a.t)) / span, 0.0, 1.0) if span > 0.0001 else 1.0
	var xa: Dictionary = a.xf
	var xb: Dictionary = b.xf
	for nm: String in _parts:
		if not xb.has(nm):
			continue
		var to: Transform3D = xb[nm]
		var from: Transform3D = xa.get(nm, to)
		(_parts[nm] as Node3D).global_transform = from.interpolate_with(to, f)
	_rig.capture(_parts)


func _process(_delta: float) -> void:
	if _rig:
		_rig.update(_parts)
