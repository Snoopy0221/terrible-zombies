extends SceneTree
## Makes the zombies' own versions of the bodies, hair and gown in assets/models/zombies/*.glb.
## Only needed again after changing this or those models:
##   godot --headless --path . --script res://assets/models/zombies/bodies/make_bodies.gd
##   godot --headless --path . --import
## Written beside this file and worn by ZombieSkin.dress(); nothing is worked out in the game.
##
##   body    a jaw that opens (weighted to a "Jaw" bone, which ZombieRig adds to the skeleton),
##           teeth and gums, and torn flesh with the bone showing inside both shoulders and the
##           tops of both arms, out of sight until an arm comes off
##   hair    which way the strands run and how far they are from the hairline, and loose locks
##   gown    hangs on the thighs, so they don't come through it
##
## What isn't skin is marked in the body's texture coordinates, a whole number added to u:
## 2 teeth (sevenths of u: across one; v: 0 at the gum, 1 at the tip), 3 gums, 4 torn flesh (v: 0 in the middle, 1 at the rim),
## 5 bone. See shaders/zombie_skin.gdshader.

const FROM := "res://assets/models/zombies/"
const TO := "res://assets/models/zombies/bodies/"
const WHO := ["bloated", "construction_worker", "cop", "hospital_patient", "jogger", "office_worker"]
const LIPS := 0.9092                          ## u of the line between the lips, on every body
const INSIDE := Rect2(0.75, 0.86, 0.18, 0.135)  ## and where the inside of the mouth is
const JAW_AT := Vector3(0, 0.012, 0.022)       ## the jaw's hinge from the Head bone (ZombieRig.JAW_AT)

var rng := RandomNumberGenerator.new()

var v: PackedVector3Array
var n: PackedVector3Array
var t: PackedFloat32Array
var uv: PackedVector2Array
var uv2: PackedVector2Array
var col: PackedColorArray
var bones: PackedInt32Array
var weights: PackedFloat32Array
var index: PackedInt32Array


func _init() -> void:
	for who: String in WHO:
		rng.seed = hash(who)
		var model: Node = (load(FROM + who + ".glb") as PackedScene).instantiate()
		var sk := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var gown: MeshInstance3D = model.find_child("*_gown", true, false)
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if String(mi.name).ends_with("_body"):
				_take(mi.mesh)
				if gown:
					_clear_under(gown)
				_jaw(sk, mi.skin)
				_stumps(sk, mi.skin, model)
				_save(String(mi.name))
			elif mi == gown:
				_take(mi.mesh)
				_hang(sk, mi.skin)
				_save(String(mi.name))
			elif _is_hair(mi):
				_take(mi.mesh)
				_hair(sk, mi.skin, String(mi.name).contains("ponytail"), String(mi.name).contains("bob"))
				_save(String(mi.name))
		model.free()
	quit()


func _is_hair(mi: MeshInstance3D) -> bool:
	return ["short0", "bob0", "ponytail"].any(func(w: String) -> bool: return String(mi.name).contains(w))


# --- Reading and writing ----------------------------------------------------------------

func _take(mesh: Mesh) -> void:
	var a := mesh.surface_get_arrays(0)
	v = a[Mesh.ARRAY_VERTEX]
	n = a[Mesh.ARRAY_NORMAL]
	t = a[Mesh.ARRAY_TANGENT]
	uv = a[Mesh.ARRAY_TEX_UV]
	uv2 = PackedVector2Array()
	col = PackedColorArray()
	bones = a[Mesh.ARRAY_BONES]
	weights = a[Mesh.ARRAY_WEIGHTS]
	index = a[Mesh.ARRAY_INDEX]


func _save(name: String) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TANGENT] = t
	a[Mesh.ARRAY_TEX_UV] = uv
	if not uv2.is_empty():
		a[Mesh.ARRAY_TEX_UV2] = uv2
	if not col.is_empty():
		a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_WEIGHTS] = weights
	a[Mesh.ARRAY_INDEX] = index
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(60.0, 25.0, [])
	var mesh := im.get_mesh()
	mesh.resource_name = name
	ResourceSaver.save(mesh, TO + name + ".res", ResourceSaver.FLAG_COMPRESS)
	print("[bodies] ", name, ": ", v.size(), " points, ", index.size() / 3, " triangles, lods ", im.get_surface_lod_count(0))


## Adds a point with everything on it and gives its number. `on` is [[skin bind, weight], ...].
func _point(at: Vector3, normal: Vector3, where: Vector2, on: Array) -> int:
	v.append(at)
	n.append(normal)
	var side := (Vector3.RIGHT if absf(normal.x) < 0.7 else Vector3.BACK).slide(normal).normalized()
	t.append_array([side.x, side.y, side.z, 1.0])
	uv.append(where)
	for k in 4:
		bones.append(int(on[k][0]) if k < on.size() else 0)
		weights.append(float(on[k][1]) if k < on.size() else 0.0)
	return v.size() - 1


## A triangle facing `out`.
func _tri(a: int, b: int, c: int, out: Vector3) -> void:
	if (v[b] - v[a]).cross(v[c] - v[a]).dot(out) > 0.0:
		index.append_array([a, c, b])   # Godot's front faces are clockwise
	else:
		index.append_array([a, b, c])


func _bind(skin: Skin, sk: Skeleton3D, bone: String) -> int:
	for i in skin.get_bind_count():
		if skin.get_bind_name(i) == bone or (skin.get_bind_name(i) == &"" and sk.get_bone_name(skin.get_bind_bone(i)) == bone):
			return i
	return 0


## Where a bone is in the space the mesh is made in.
func _bone_at(skin: Skin, sk: Skeleton3D, bone: String) -> Transform3D:
	return skin.get_bind_pose(_bind(skin, sk, bone)).affine_inverse()


# --- The mouth --------------------------------------------------------------------------

func _jaw(sk: Skeleton3D, skin: Skin) -> void:
	var jaw := skin.get_bind_count()   # ZombieRig adds it after the others
	var head := _bind(skin, sk, "Head")
	# The lips, found by where they are on the texture.
	var upper := Vector3.ZERO
	var lower := Vector3.ZERO
	var best := [9.0, 9.0]
	var corner := 0.0
	for i in v.size():
		if uv[i].x > 0.903 and uv[i].x < 0.914 and absf(uv[i].y - 0.5155) < 0.03:
			var d := absf(uv[i].y - 0.5168) + absf(uv[i].x - LIPS) * 0.3
			var k := 0 if uv[i].x < LIPS else 1
			if d < best[k]:
				best[k] = d
				if k == 0: upper = v[i]
				else: lower = v[i]
	var chin := INF
	for i in v.size():
		if uv[i].x > 0.63 and uv[i].x < 1.01 and uv[i].y > 0.18 and uv[i].y < 0.86 and absf(v[i].x) < 0.006 and v[i].z < lower.z + 0.035:
			chin = minf(chin, v[i].y)
		if uv[i].x > 0.903 and uv[i].x < 0.916 and absf(uv[i].y - 0.5155) < 0.05 and absf(v[i].y - lower.y) < 0.006:
			corner = maxf(corner, absf(v[i].x))
	var hinge := _hinge(sk, skin)
	corner = minf(corner, 0.024)
	print("  lips ", upper, lower, " chin ", chin, " hinge ", hinge, " half as wide ", corner)
	var line := (lower - hinge)
	line.x = 0.0
	line = line.normalized()
	var under := Vector3(0, line.z, -line.y)   # square to it, downwards
	if under.y > 0.0:
		under = -under
	var lip_y := (upper.y + lower.y) * 0.5
	var share := PackedFloat32Array()
	share.resize(v.size())
	var rims := []   # [point, share] of the lips' inner edges
	for i in v.size():
		var p := v[i]
		var face := uv[i].x > 0.63 and uv[i].x < 1.01 and uv[i].y > 0.18 and uv[i].y < 0.86
		if not face:
			continue
		var d := (p - hinge).dot(under)
		var w := smoothstep(-0.004, 0.020, d)
		# At the lips it isn't gradual: one goes, the other stays.
		var near := smoothstep(corner + 0.007, corner - 0.004, absf(p.x)) * smoothstep(0.034, 0.018, absf(p.z - lower.z))
		if near > 0.0 and absf(p.y - lip_y) < 0.03:
			w = lerpf(w, 1.0 if uv[i].x > LIPS else 0.0, near)
		w *= smoothstep(hinge.z + 0.004, hinge.z - 0.035, p.z)
		w *= 1.0 - smoothstep(chin + 0.004, chin - 0.045, p.y) if p.y < chin + 0.004 else 1.0
		share[i] = w
		if absf(p.y - lip_y) < 0.012 and absf(uv[i].x - LIPS) < 0.006 and absf(p.x) < corner + 0.01:
			rims.append([p, w])
	for i in v.size():
		if not INSIDE.has_point(uv[i]) or absf(v[i].x) > 0.08:   # (a thumb is beside it on the texture)
			continue
		var p := v[i]
		var w := smoothstep(-0.004, 0.010, (p - hinge).dot(under)) * smoothstep(hinge.z + 0.012, hinge.z - 0.025, p.z)
		for r: Array in rims:
			if (r[0] as Vector3).distance_to(p) < 0.0006:
				w = r[1]
				break
		share[i] = w
	for i in v.size():
		if share[i] > 0.004:
			_give(i, jaw, share[i])
	_teeth(upper, lower, corner, head, jaw, hinge)


## Where the jaw turns, in the mesh's space.
func _hinge(sk: Skeleton3D, skin: Skin) -> Vector3:
	return _bone_at(skin, sk, "Head") * JAW_AT


## Moves a share of what a point is held by over to `bind`.
func _give(i: int, bind: int, w: float) -> void:
	var least := 0
	for k in 4:
		weights[i * 4 + k] *= 1.0 - w
		if weights[i * 4 + k] < weights[i * 4 + least]:
			least = k
	bones[i * 4 + least] = bind
	weights[i * 4 + least] = w
	var sum := 0.0
	for k in 4:
		sum += weights[i * 4 + k]
	for k in 4:
		weights[i * 4 + k] /= sum


## Two rows of worn teeth set in gums, just behind the lips.
func _teeth(upper: Vector3, lower: Vector3, corner: float, head: int, jaw: int, hinge: Vector3) -> void:
	var y := (upper.y + lower.y) * 0.5
	for row in 2:
		var down := -1.0 if row == 0 else 1.0        # which way the teeth point
		var on := [[head if row == 0 else jaw, 1.0]]
		var front := maxf(upper.z, lower.z) + (0.0045 if row == 0 else 0.0068)
		var half := minf(corner * 0.98, 0.0245) * (1.0 if row == 0 else 0.93)
		var deep := 0.036
		var gum_y := y - down * (0.0040 if row == 0 else 0.0092)   # the upper ones show under the lip
		var arch := func(s: float) -> Vector3:   # s: -1..1 from one back tooth to the other
			var a := s * 1.35
			return Vector3(sin(a) / sin(1.35) * half, 0.0, front + (1.0 - cos(a)) / (1.0 - cos(1.35)) * deep)
		# Widths: incisors, canine, premolars, molars.
		var wide := [1.0, 0.8, 0.95, 0.85, 0.85, 1.15] if row == 0 else [0.65, 0.72, 0.85, 0.85, 0.85, 1.2]
		var total := 0.0
		for w: float in wide:
			total += w
		for s: float in [-1.0, 1.0]:
			var from := 0.0
			for k in wide.size():
				var a := from / total
				from += float(wide[k])
				var b := from / total
				if rng.randf() < (0.05 if k < 3 else 0.12):
					continue   # knocked out
				var long: float = 0.0088 * [1.0, 0.92, 1.12, 0.9, 0.85, 0.75][k] * rng.randf_range(0.86, 1.06)
				if rng.randf() < 0.14:
					long *= rng.randf_range(0.45, 0.75)   # snapped off
				var gap := (b - a) * 0.02
				var p0: Vector3 = arch.call(s * (a + gap))
				var p1: Vector3 = arch.call(s * (b - gap))
				var out := (p1 - p0).cross(Vector3.UP).normalized()
				if out.dot((p0 + p1) * 0.5 - Vector3(0, 0, front + deep * 1.2)) < 0.0:
					out = -out
				_tooth(p0, p1, out, gum_y, down, long, on, k, k == 2, k >= 3)
		# The gums they stand in: a rounded ridge along the arch.
		var steps := 12
		var rings := []
		for i in steps + 1:
			var s := lerpf(-1.05, 1.05, float(i) / steps)
			var p: Vector3 = arch.call(clampf(s, -1.05, 1.05))
			var q: Vector3 = arch.call(clampf(s + 0.02, -1.05, 1.07))
			var out := (q - p).cross(Vector3.UP).normalized()
			if out.dot(p - Vector3(0, 0, front + deep * 1.2)) < 0.0:
				out = -out
			var ring := []
			for k in 5:
				var r := PI * k / 4.0   # from the outside, over the edge, to the inside
				var bulge := 0.0008 * sin(i * 2.6)
				var at := p + out * (cos(r) * (0.0040 + bulge) - 0.0014)
				at.y = gum_y + down * (sin(r) * 0.0034 + bulge) - down * (0.009 if k == 0 or k == 4 else 0.0)
				ring.append(_point(at, (out * cos(r) + Vector3(0, down * sin(r), 0)).normalized(), Vector2(3.0 + float(i) / steps * 0.9, float(k) / 4.0), on))
			rings.append(ring)
		for i in steps:
			for k in 4:
				var a: int = rings[i][k]
				var b: int = rings[i + 1][k]
				var c: int = rings[i + 1][k + 1]
				var d: int = rings[i][k + 1]
				var out := n[a] + n[c]
				_tri(a, b, c, out)
				_tri(a, c, d, out)


func _tooth(p0: Vector3, p1: Vector3, out: Vector3, gum_y: float, down: float, long: float, on: Array, which: int, canine: bool, molar: bool) -> void:
	var thick := 0.0055 if molar else 0.0030
	var skew := rng.randf_range(-0.0009, 0.0009)
	var tip := 0.55 if canine else (0.92 if molar else 0.96)
	var mid := (p0 + p1) * 0.5
	var pts := []
	# gum, bulge, tip: outside pair then inside pair
	for lvl in 3:
		var f: float = [0.0, 0.5, 1.0][lvl]
		var w: float = [0.86, 1.0, tip][lvl]
		var o: float = [0.0, 0.0007, -0.0006 if not molar else 0.0][lvl]
		var th: float = [thick, thick * 0.95, thick * (0.8 if molar else 0.35)][lvl]
		for side in 2:
			for e in 2:
				var p := mid + ((p0 if e == 0 else p1) - mid) * w + out * (o - (th if side == 1 else 0.0))
				p += (p1 - p0).normalized() * skew * f
				p.y = gum_y + down * (f * long - 0.001)
				pts.append(p)
	var along := (p1 - p0).normalized()
	var quad := func(a: int, b: int, c: int, d: int, normal: Vector3) -> void:
		var ids := []
		for q: int in [a, b, c, d]:
			var f: float = [0.0, 0.5, 1.0][q / 4]
			var e := along * (0.45 if q % 2 == 1 else -0.45) * absf(normal.dot(out))   # rounded, not flat
			ids.append(_point(pts[q], (normal + e).normalized(), Vector2(2.0 + (which + 0.05 + 0.9 * (q % 2)) / 7.0, f), on))
		_tri(ids[0], ids[1], ids[2], normal)
		_tri(ids[0], ids[2], ids[3], normal)
	quad.call(0, 1, 5, 4, out)
	quad.call(4, 5, 9, 8, out)
	quad.call(2, 3, 7, 6, -out)
	quad.call(6, 7, 11, 10, -out)
	quad.call(0, 2, 6, 4, -along)
	quad.call(4, 6, 10, 8, -along)
	quad.call(1, 3, 7, 5, along)
	quad.call(5, 7, 11, 9, along)
	quad.call(8, 9, 11, 10, Vector3(0, down, 0))


# --- Under the arms ----------------------------------------------------------------------

func _stumps(sk: Skeleton3D, skin: Skin, model: Node) -> void:
	for side: String in ["Left", "Right"]:
		var at := _bone_at(skin, sk, side + "UpperArm").origin
		var along := (_bone_at(skin, sk, side + "LowerArm").origin - at).normalized()
		var thick := _limb_radius(model, skin, sk, side + "UpperArm", at, along)
		var r := thick * 0.84
		_torn(at + along * 0.004, along, r * 0.92, _bind(skin, sk, side + "Shoulder"), 0.032)
		_torn(at + along * 0.045, -along, r, _bind(skin, sk, side + "UpperArm"), 0.028)
		print("  arm ", side, " radius ", thick)


## How thick a limb is a little below its joint, clothes and all.
func _limb_radius(model: Node, skin: Skin, sk: Skeleton3D, bone: String, at: Vector3, along: Vector3) -> float:
	var b := _bind(skin, sk, bone)
	var found := []
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var a := mi.mesh.surface_get_arrays(0)
		var ps: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bs: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		for i in ps.size():
			var d := (ps[i] - at).dot(along)
			if d < 0.03 or d > 0.10:
				continue
			for k in 4:
				if bs[i * 4 + k] == b and ws[i * 4 + k] > 0.5:
					found.append(((ps[i] - at) - along * d).length())
	found.sort()
	return found[found.size() / 5] if not found.is_empty() else 0.05


## Torn meat facing `out`, ragged round the edge, with the end of a snapped bone in it.
func _torn(at: Vector3, out: Vector3, r: float, bind: int, bone_long: float) -> void:
	var on := [[bind, 1.0]]
	var x := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	var y := out.cross(x)
	var sides := 18
	var rings := []
	var shape := [[0.34, 0.004], [0.66, 0.009], [0.93, -0.004], [1.04, -0.034]]   # [how far out, how far up]
	var jag := []
	for i in sides:
		jag.append(rng.randf())
	for q in shape.size():
		var ring := []
		for i in sides:
			var a := TAU * i / sides + q * 0.2
			var d := x * cos(a) + y * sin(a)
			var lump := (rng.randf() - 0.5) * 0.016 * (1.0 if q < 3 else 0.6)
			var up: float = shape[q][1] + lump
			if q == 2 and jag[i] > 0.55:
				up += 0.017 * float(jag[i])   # a shred standing up
			var p: Vector3 = at + d * r * float(shape[q][0]) * rng.randf_range(0.84, 1.08) + out * up
			ring.append(_point(p, (out + d * [0.0, 0.25, 0.9, 1.6][q]).normalized(), Vector2(4.0 + 0.95 * i / sides, float(shape[q][0])), on))
		rings.append(ring)
	var middle := _point(at - out * 0.008, out, Vector2(4.5, 0.0), on)
	for i in sides:
		var j := (i + 1) % sides
		_tri(middle, rings[0][i], rings[0][j], out)
		for q in 3:
			var face := n[rings[q][i]] + n[rings[q + 1][j]]
			_tri(rings[q][i], rings[q + 1][i], rings[q + 1][j], face)
			_tri(rings[q][i], rings[q + 1][j], rings[q][j], face)
	# The bone, off centre and split at an angle.
	var c := at + (x * 0.12 + y * 0.18) * r
	var br := r * 0.27
	var foot := []
	var top := []
	for i in 8:
		var a := TAU * i / 8.0
		var d := x * cos(a) + y * sin(a)
		foot.append(_point(c + d * br - out * 0.012, d, Vector2(5.0 + i * 0.11, 0.0), on))
		var h := bone_long * (0.62 + 0.38 * cos(a + 0.7)) + rng.randf_range(-0.004, 0.004)
		top.append(_point(c + d * br * 0.85 + out * h, (d + out * 0.4).normalized(), Vector2(5.0 + i * 0.11, 0.8), on))
	var marrow := _point(c + out * bone_long * 0.35, out, Vector2(4.5, 0.05), on)
	for i in 8:
		var j := (i + 1) % 8
		_tri(foot[i], top[i], top[j], n[foot[i]])
		_tri(foot[i], top[j], foot[j], n[foot[i]])
		_tri(marrow, top[i], top[j], out)


# --- The gown ------------------------------------------------------------------------------

## Skin well under the gown is taken away, and what's near its hem drawn in.
func _clear_under(gown: MeshInstance3D) -> void:
	var box := gown.mesh.get_aabb()
	var hem := box.position.y
	print("  gown from ", hem, " to ", box.end.y)
	var hips := hem + 0.42 * box.size.y
	var gone := PackedByteArray()
	gone.resize(v.size())
	for i in v.size():
		if uv[i].x > 0.63 or uv[i].y > 0.79 or absf(v[i].x) > 0.24:
			continue   # only the trunk and legs
		var up := v[i].y - hem
		if v[i].y > hem + 0.13 and v[i].y < hips + 0.1:
			gone[i] = 1
		var tight := smoothstep(0.0, 0.07, up) * (1.0 - smoothstep(hips, hips + 0.25, v[i].y))
		v[i] -= n[i] * 0.022 * tight
	var kept := PackedInt32Array()
	for k in range(0, index.size(), 3):
		if not (gone[index[k]] and gone[index[k + 1]] and gone[index[k + 2]]):
			kept.append_array([index[k], index[k + 1], index[k + 2]])
	print("  under the gown: ", (index.size() - kept.size()) / 3, " triangles away")
	index = kept


## The skirt goes with the thighs: more the lower it is, shared between them in the middle.
func _hang(sk: Skeleton3D, skin: Skin) -> void:
	var hips := _bind(skin, sk, "Hips")
	var l := _bind(skin, sk, "LeftUpperLeg")
	var r := _bind(skin, sk, "RightUpperLeg")
	var top := _bone_at(skin, sk, "LeftUpperLeg").origin
	var half := absf(top.x)
	var hem := INF
	for p in v:
		hem = minf(hem, p.y)
	for i in v.size():
		var legs := smoothstep(top.y + 0.06, top.y - 0.12, v[i].y) * 0.92
		if legs <= 0.0:
			continue
		# (their left is +x or -x as the model has it)
		var to_left := smoothstep(-half * 0.8, half * 0.8, v[i].x * signf(top.x))
		var add := [[l, legs * to_left], [r, legs * (1.0 - to_left)]]
		for k in 4:
			weights[i * 4 + k] = 0.0
			bones[i * 4 + k] = 0
		bones[i * 4] = hips
		weights[i * 4] = 1.0 - legs
		for k in 2:
			bones[i * 4 + 1 + k] = add[k][0]
			weights[i * 4 + 1 + k] = add[k][1]


# --- Hair ----------------------------------------------------------------------------------

## uv2: across the strands (whole numbers of times round the head) and along them from the crown
## (m). Colour: r how far in from the hairline (1 = 2.5 cm or more), g 1 on a loose lock, b how far
## along that is, a chance of its own for each lock.
func _hair(sk: Skeleton3D, skin: Skin, tied: bool, long: bool) -> void:
	var head := _bone_at(skin, sk, "Head")
	var middle := head * Vector3(0, 0.10, 0)
	var pole := Vector3(0, 0.35, 1.0).normalized() if tied else Vector3(0, 1.0, 0.45).normalized()
	var px := Vector3.RIGHT
	var py := pole.cross(px).normalized()
	# How far each point is from an open edge.
	var uses := {}
	var same := {}   # points that share a place count as one
	var one := PackedInt32Array()
	for i in v.size():
		var key := (v[i] * 20000.0).round()
		if not same.has(key):
			same[key] = i
		one.append(same[key])
	for k in range(0, index.size(), 3):
		for e in 3:
			var a := one[index[k + e]]
			var b := one[index[k + (e + 1) % 3]]
			var key := Vector2i(mini(a, b), maxi(a, b))
			uses[key] = int(uses.get(key, 0)) + 1
	var edge := []
	for key: Vector2i in uses:
		if uses[key] == 1:
			edge.append(v[key.x])
			edge.append(v[key.y])
			edge.append((v[key.x] + v[key.y]) * 0.5)
	for i in v.size():
		var d := v[i] - middle
		var angle := atan2(d.dot(py), d.dot(px)) / TAU + 0.5
		uv2.append(Vector2(angle, d.angle_to(pole) * 0.1))
		var near := 1.0
		for p: Vector3 in edge:
			near = minf(near, p.distance_to(v[i]))
		col.append(Color(clampf(near / 0.025, 0.0, 1.0), 0.0, 0.0, 0.0))
	# Across the seam at the back the strands would run round the whole head: those triangles get
	# points of their own.
	for k in index.size() / 3:
		var a := uv2[index[k * 3]].x
		var b := uv2[index[k * 3 + 1]].x
		var c := uv2[index[k * 3 + 2]].x
		if maxf(a, maxf(b, c)) - minf(a, minf(b, c)) > 0.5:
			for e in 3:
				var i := index[k * 3 + e]
				if uv2[i].x < 0.5:
					index[k * 3 + e] = _copy(i, uv2[i] + Vector2(1, 0), col[i])
	_locks(middle, pole, tied, long)


func _copy(i: int, where: Vector2, tint: Color) -> int:
	v.append(v[i])
	n.append(n[i])
	uv.append(uv[i])
	uv2.append(where)
	col.append(tint)
	for k in 4:
		t.append(t[i * 4 + k])
		bones.append(bones[i * 4 + k])
		weights.append(weights[i * 4 + k])
	return v.size() - 1


## Locks that have come loose: narrow strips that leave the head at a slant and droop.
func _locks(middle: Vector3, pole: Vector3, tied: bool, long: bool) -> void:
	var faces := index.size() / 3
	var areas := PackedFloat32Array()
	var sum := 0.0
	for k in faces:
		sum += (v[index[k * 3 + 1]] - v[index[k * 3]]).cross(v[index[k * 3 + 2]] - v[index[k * 3]]).length()
		areas.append(sum)
	var made := 0
	for tries in 1500:
		if made >= 150:
			break
		var k := areas.bsearch(rng.randf() * sum)
		var i := index[mini(k, faces - 1) * 3]
		var up := n[i]
		if up.dot(v[i] - middle) < 0.0 or col[i].r < 0.25 or (v[i] - middle).length() < 0.07:
			continue   # the inside of it, or where the hairline is broken
		made += 1
		var rim := 1.0 - col[i].r
		var down := (Vector3.DOWN * 1.0 + (v[i] - middle).slide(Vector3.UP).normalized() * 0.3)
		var flow := -(pole.slide(up)).normalized() if not tied else pole.slide(up).normalized()
		if long:
			flow = Vector3.DOWN.slide(up).normalized()
		var turn := up.rotated(Vector3.UP, 0.0)
		flow = flow.rotated(turn, rng.randfn(0.0, 0.45))
		var size := rng.randf_range(0.022, 0.05) * (1.7 if long else 1.0) * (1.0 + 0.3 * rim)
		var wide := rng.randf_range(0.0035, 0.008) * (1.3 if long else 1.0)
		var lift := rng.randf_range(0.05, 0.55) * (0.6 if long else 1.0)
		var at := v[i] - up * 0.002
		var dir := (flow + up * lift).normalized()
		var chance := rng.randf()
		var prev := []
		var hold := []
		for q in 4:
			hold.append([bones[i * 4 + q], weights[i * 4 + q]])
		for step in 4:
			var f := step / 3.0
			var across := dir.cross(up).normalized()
			var w: float = wide * [0.7, 1.0, 0.75, 0.12][step] * 0.5
			var now := []
			for s in [-1.0, 1.0]:
				var id := _point(at + across * s * w, (up + across * s * 0.5).normalized(), uv[i], hold)
				uv2.append(Vector2(chance * 7.0 + s * wide * 1.6, f * size))
				col.append(Color(1.0, 1.0, f, chance))
				now.append(id)
			if step > 0:
				_tri(prev[0], prev[1], now[1], up)
				_tri(prev[0], now[1], now[0], up)
			prev = now
			at += dir * size / 3.0
			dir = (dir + down.normalized() * 0.33 + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.12).normalized()
			up = up.slide(dir).normalized()
