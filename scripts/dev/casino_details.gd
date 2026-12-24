extends RefCounted
## Room dressing for the casino map: furniture and the clutter on it, called by
## build_casino_map.gd while it builds scenes/casino.tscn.
##
## Everything is simple boxes and cylinders, merged per room into a few meshes
## (one surface per material), so a room costs a handful of draw calls:
##   - furniture (tables, chairs, counters, shelves): casts shadows, collides
##     (box shapes) and is inside the navigation region, so the navmesh is cut
##     around it and zombies walk round;
##   - items (plates, food, glasses, chips, papers...) and floor clutter
##     (fallen chairs, cones, litter): no collision, no shadows, not baked into
##     the navmesh.
## Plain materials are folded into one shared one (shaders/surface_detail.gdshader): the
## vertices say what colour and kind of surface each part is (casino_surfaces.gd), which
## way its grain runs and where its edges are, so each mesh is only a handful of surfaces;
## glass and glowing parts keep their own.
## Placement is fixed (a seeded RNG), so every build makes the same map.
##
## Coordinates are the builder's blockout ones: metres, x east, y north, z up.
## The map is K times bigger than the blockout (build_casino_map.gd): g(x, y)
## moves everything placed after it out as one group, keeping its size and
## arrangement (a group against a wall gives the wall's line, to stay on it).

const Surfaces := preload("res://scripts/dev/casino_surfaces.gd")
const MESH_DIR := "res://assets/models/casino_details/"

var b: Object                     ## the builder (its _mat, _add, _props, _decor)
var rng := RandomNumberGenerator.new()
var _shift := Vector2.ZERO        ## see g()
var _off := Vector2.ZERO          ## how far the current room stands from the plan (the builder's SHIFT)

var _kits: Array = []             ## [Kit, parent node, shadows]
var _furn: Kit                    ## the current room's
var _items: Kit
var _floor: Kit


class Kit:
	var name := ""
	var tools := {}               ## Material -> SurfaceTool
	var solids: Array = []        ## [Transform3D, Vector3 size]
	var _color := Color.WHITE
	var _what := Vector2.ZERO     ## the part being added: its kind of surface (+ 16: gets dirty) and roughness
	var _tile := Vector2.ONE
	var _plain := false           ## it's in the shared material (else it needs none of these)
	var _spin := RandomNumberGenerator.new()   ## where on the sheet each part is cut from

	func _tool(m: Material) -> SurfaceTool:
		var key: Material = m
		_color = Color.WHITE
		_plain = Surfaces.suits(m)
		if _plain:
			var sm := m as StandardMaterial3D
			var of: Array = Surfaces.of(m)
			# No two parts quite the same shade.
			_color = sm.albedo_color * _spin.randf_range(0.93, 1.06)
			_color.a = of[1]
			_what = Vector2(of[0] + (16.0 if sm.albedo_texture else 0.0), sm.roughness)
			_tile = of[2]
			key = Surfaces.detail()
		if not tools.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			if _plain:
				st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
			tools[key] = st
		return tools[key]

	## One corner: `along` and `across` are the face's directions (the grain runs along),
	## `at` where the corner is on the sheet and `face` on the face (m; see the shader).
	func _corner(st: SurfaceTool, p: Vector3, n: Vector3, along: Vector3, across: Vector3, at: Vector2, face: Color) -> void:
		st.set_color(_color)
		st.set_normal(n)
		if _plain:
			st.set_tangent(Plane(along, 1.0 if n.cross(along).dot(across) >= 0.0 else -1.0))
			st.set_uv(Vector2(at.x, -at.y) / _tile)
			st.set_uv2(_what)
			st.set_custom(0, face)
		st.add_vertex(p)

	## A loose triangle: laid on the sheet by where it is, no edges to round.
	func _tri(st: SurfaceTool, n: Vector3, a: Vector3, c: Vector3, d: Vector3) -> void:
		# Godot's front faces are clockwise seen from outside.
		var along := (Vector3.RIGHT if absf(n.x) < 0.7 else Vector3.BACK).slide(n).normalized()
		var across := n.cross(along)
		for p in [a, c, d]:
			_corner(st, p, n, along, across, Vector2(p.dot(along), p.dot(across)), Color(0, 0, 1000, 1000))

	## A box of `size` centred on xf's origin.
	func box(m: Material, xf: Transform3D, size: Vector3) -> void:
		var st := _tool(m)
		var h := size * 0.5
		var from := Vector2(_spin.randf(), _spin.randf()) * 7.0
		for axis in 3:
			# The grain runs along the longer way of each face.
			var i := (axis + 1) % 3
			var j := (axis + 2) % 3
			if size[j] > size[i]:
				i = (axis + 2) % 3
				j = (axis + 1) % 3
			for sgn in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[axis] = sgn
				var u := Vector3.ZERO
				u[i] = h[i]
				var v := Vector3.ZERO
				v[j] = h[j]
				var c := n * h[axis]
				var wn := (xf.basis * n).normalized()
				var along := (xf.basis * u).normalized()
				var across := (xf.basis * v).normalized()
				var real := Vector2((xf.basis * u).length(), (xf.basis * v).length())
				var off := from + Vector2(axis * 0.37, axis * 0.61 + sgn * 0.19)
				var k := []
				for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					k.append([xf * (c + u * s.x + v * s.y), off + real * s, Color(real.x * s.x, real.y * s.y, real.x, real.y)])
				var turn: bool = (k[1][0] - k[0][0]).cross(k[2][0] - k[0][0]).dot(wn) > 0.0
				for q in ([0, 2, 1, 0, 3, 2] if turn else [0, 1, 2, 0, 2, 3]):
					_corner(st, k[q][0], wn, along, across, k[q][1], k[q][2])

	## A cylinder (or cone, r1 != r0) standing on xf's origin, `h` tall. With enough sides
	## it's shaded as round; with few it's meant to have corners.
	func cyl(m: Material, xf: Transform3D, r0: float, r1: float, h: float, sides := 12) -> void:
		var st := _tool(m)
		var top := xf * Vector3(0, h, 0)
		var bot := xf * Vector3.ZERO
		var up := (xf.basis * Vector3.UP).normalized()
		var from := Vector2(_spin.randf(), _spin.randf()) * 7.0
		var lean := Vector3(0, (r0 - r1) / maxf(h, 0.001), 0)
		var tall := h * xf.basis.y.length()
		var girth := TAU * maxf(r0, r1) * xf.basis.x.length()
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var b0 := xf * (d0 * r0)
			var b1 := xf * (d1 * r0)
			var t0 := xf * (d0 * r1 + Vector3(0, h, 0))
			var t1 := xf * (d1 * r1 + Vector3(0, h, 0))
			var flat := (xf.basis * ((d0 + d1) * 0.5 + lean)).normalized()
			var n0 := (xf.basis * (d0 + lean)).normalized() if sides >= 7 else flat
			var n1 := (xf.basis * (d1 + lean)).normalized() if sides >= 7 else flat
			var x0 := girth * i / sides
			var x1 := girth * (i + 1) / sides
			var e := tall * 0.5
			var k := [[b0, n0, Vector2(0, x0), -e], [b1, n1, Vector2(0, x1), -e], [t1, n1, Vector2(tall, x1), e], [t0, n0, Vector2(tall, x0), e]]
			var turn: bool = (b1 - b0).cross(t1 - b0).dot(flat) > 0.0 if r0 > 0.0 else (t1 - b0).cross(t0 - b0).dot(flat) > 0.0
			for q in ([0, 2, 1, 0, 3, 2] if turn else [0, 1, 2, 0, 2, 3]):
				var n: Vector3 = k[q][1]
				var across := up.cross(n).normalized()
				_corner(st, k[q][0], n, across.cross(n).normalized() * signf(across.cross(n).dot(up)), across, from + k[q][2],
						Color(k[q][3], 0, e, 1000))
			if r1 > 0.0:
				_face(st, up, top, t0, t1)
			if r0 > 0.0:
				_face(st, -up, bot, b1, b0)

	func _face(st: SurfaceTool, n: Vector3, a: Vector3, c: Vector3, d: Vector3) -> void:
		if (c - a).cross(d - a).dot(n) > 0.0:
			_tri(st, n, a, d, c)
		else:
			_tri(st, n, a, c, d)

	## A picture on a wall: a w x h quad at xf facing its -z, showing the part `uv` of
	## a material with a texture (which must only be used for these).
	func quad(m: Material, xf: Transform3D, w: float, h: float, uv: Rect2) -> void:
		if not tools.has(m):
			tools[m] = SurfaceTool.new()
			tools[m].begin(Mesh.PRIMITIVE_TRIANGLES)
		var st: SurfaceTool = tools[m]
		var n := -xf.basis.z.normalized()
		var t := -xf.basis.x.normalized()
		for k in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:   # clockwise from the top left, as seen
			st.set_normal(n)
			st.set_tangent(Plane(t, 1.0))
			st.set_uv(uv.position + uv.size * Vector2(k[0], k[1]))
			st.add_vertex(xf * Vector3((0.5 - k[0]) * w, (0.5 - k[1]) * h, 0))

	func solid(xf: Transform3D, size: Vector3) -> void:
		solids.append([xf, size])

	func mesh() -> ArrayMesh:
		var am := ArrayMesh.new()
		for m: Material in tools:
			(tools[m] as SurfaceTool).commit(am)
			am.surface_set_material(am.get_surface_count() - 1, m)
		return am


func _init(builder: Object) -> void:
	b = builder
	rng.seed = 1920


func build() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_DIR))
	_room("Garage")
	_garage()
	_room("Lobby")
	_lobby()
	_room("Buffet")
	_buffet()
	_room("Kitchen")
	_kitchen()
	_room("Security")
	_security()
	_room("Slots")
	_slots()
	_room("MainFloor")
	_main_floor()
	_room("Pit")
	_pit()
	_room("Lounge")
	_lounge()
	_finish()


func _room(name: String) -> void:
	_shift = Vector2.ZERO
	_off = b.SHIFT.get(name, Vector2.ZERO)
	_furn = Kit.new()
	_furn.name = name + "Furniture"
	_items = Kit.new()
	_items.name = name + "Items"
	_floor = _items
	_kits.append([_furn, b._props, true])
	_kits.append([_items, b._decor, false])


func _finish() -> void:
	for k in _kits:
		var kit: Kit = k[0]
		if kit.tools.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = kit.name
		# Saved beside the map as binary meshes, so casino.tscn stays small.
		var path := MESH_DIR + kit.name + ".res"
		ResourceSaver.save(kit.mesh(), path, ResourceSaver.FLAG_COMPRESS)
		mi.mesh = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k[2] \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b._add(k[1], mi)
		if kit.solids.is_empty():
			continue
		var body := StaticBody3D.new()
		body.name = kit.name + "Body"
		b._add(k[1], body)
		for s in kit.solids:
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = s[1]
			cs.shape = shape
			cs.transform = s[0]
			b._add(body, cs)


# --- Placement helpers (blockout coords) ---------------------------------------------

func P(x: float, y: float, z: float) -> Vector3:
	return Vector3(x + _shift.x + _off.x, z, -(y + _shift.y + _off.y))


## What follows is one group that stood round (x, y) in the blockout: it lands
## round K times that.
func g(x: float, y: float) -> void:
	_shift = Vector2(x, y) * (b.K - 1.0)


## Yaw 0 faces north (+y); positive turns towards west (Godot's convention).
func X(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), P(x, y, z))


## Yaw that faces from (x, y) towards (tx, ty).
func face(x: float, y: float, tx: float, ty: float) -> float:
	var d := P(tx, ty, 0) - P(x, y, 0)
	return atan2(-d.x, -d.z)


## Box with its bottom centre at (x, y, z): sx east-west, sy north-south, sz tall
## (before turning by yaw).
func box(k: Kit, m: Material, x: float, y: float, z: float, sx: float, sy: float, sz: float, yaw := 0.0) -> void:
	k.box(m, X(x, y, z, yaw).translated_local(Vector3(0, sz * 0.5, 0)), Vector3(sx, sz, sy))


## A box placed in another transform's frame (local x right, y up, -z forward).
func lbox(k: Kit, m: Material, frame: Transform3D, at: Vector3, size: Vector3) -> void:
	k.box(m, frame * Transform3D(Basis(), at), size)


func cyl(k: Kit, m: Material, x: float, y: float, z: float, r: float, h: float, sides := 12, r_top := -1.0) -> void:
	k.cyl(m, X(x, y, z), r, r if r_top < 0.0 else r_top, h, sides)


func solid(x: float, y: float, z: float, sx: float, sy: float, sz: float, yaw := 0.0) -> void:
	_furn.solid(X(x, y, z, yaw).translated_local(Vector3(0, sz * 0.5, 0)), Vector3(sx, sz, sy))


func M(key: String, color: Color, rough := 0.7, emit := 0.0, grime := false) -> Material:
	return b._mat("Detail" + key, color, rough, emit, grime)


# --- Materials --------------------------------------------------------------------------

func wood() -> Material: return M("Wood", Color(0.32, 0.18, 0.09), 0.6, 0.0, true)
func dark_wood() -> Material: return M("DarkWood", Color(0.16, 0.09, 0.05), 0.5, 0.0, true)
func steel() -> Material: return M("Steel", Color(0.62, 0.64, 0.66), 0.3, 0.0, true)
func chrome() -> Material: return M("Chrome", Color(0.8, 0.8, 0.82), 0.15)
func black() -> Material: return M("Black", Color(0.04, 0.04, 0.045), 0.5)
func plastic() -> Material: return M("Plastic", Color(0.15, 0.15, 0.16), 0.6)
func ceramic() -> Material: return M("Ceramic", Color(0.9, 0.9, 0.87), 0.25)
func paper() -> Material: return M("Paper", Color(0.86, 0.84, 0.76), 0.9)
func brass() -> Material: return M("Brass", Color(0.75, 0.57, 0.27), 0.4)
func velvet() -> Material: return M("Velvet", Color(0.42, 0.05, 0.08), 0.95, 0.0, true)
func leather() -> Material: return M("Leather", Color(0.2, 0.1, 0.06), 0.6, 0.0, true)
## Shallow water on the floor: what is under it shows.
func puddle() -> Material:
	var m: StandardMaterial3D = M("Puddle", Color(0.03, 0.035, 0.04, 0.5), 0.05)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
func glass() -> Material:
	var m: StandardMaterial3D = M("Glass", Color(0.7, 0.85, 0.9), 0.05)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color.a = 0.3
	return m
func bottle(i: int) -> Material:
	var c: Color = [Color(0.12, 0.35, 0.12), Color(0.35, 0.18, 0.05), Color(0.6, 0.6, 0.65), Color(0.45, 0.08, 0.12)][i % 4]
	return M("Bottle%d" % (i % 4), c, 0.1)
func food(i: int) -> Material:
	var c: Color = [Color(0.92, 0.85, 0.6), Color(0.25, 0.5, 0.15), Color(0.6, 0.12, 0.06), Color(0.42, 0.22, 0.1),
			Color(0.95, 0.55, 0.1), Color(0.85, 0.75, 0.35)][i % 6]
	return M("Food%d" % (i % 6), c, 0.8)
func chip(i: int) -> Material:
	var c: Color = [Color(0.75, 0.1, 0.1), Color(0.1, 0.2, 0.7), Color(0.1, 0.5, 0.2), Color(0.08, 0.08, 0.08),
			Color(0.9, 0.9, 0.9), Color(0.85, 0.65, 0.1)][i % 6]
	return M("Chip%d" % (i % 6), c, 0.5)
func screen() -> Material: return M("Screen", Color(0.35, 0.9, 1.0), 0.2, 1.6)


# --- Furniture ----------------------------------------------------------------------------

## Rectangular table: top `w` x `d` at height `h`, four legs.
func table(x: float, y: float, w: float, d: float, h: float, top: Material, leg: Material, yaw := 0.0, z := 0.0) -> void:
	var f := X(x, y, z, yaw)
	lbox(_furn, top, f, Vector3(0, h - 0.025, 0), Vector3(w, 0.05, d))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			lbox(_furn, leg, f, Vector3(sx * (w * 0.5 - 0.06), (h - 0.05) * 0.5, sz * (d * 0.5 - 0.06)), Vector3(0.06, h - 0.05, 0.06))
	_furn.solid(f.translated_local(Vector3(0, h * 0.5, 0)), Vector3(w, h, d))


## Round café table on a pedestal.
func round_table(x: float, y: float, r: float, h: float, top: Material, leg: Material) -> void:
	cyl(_furn, top, x, y, h - 0.04, r, 0.04, 20)
	cyl(_furn, leg, x, y, 0, 0.05, h - 0.04, 8)
	cyl(_furn, leg, x, y, 0, r * 0.45, 0.03, 12)
	solid(x, y, 0, r * 1.6, r * 1.6, h)


## Chair facing `yaw` (its back behind). Fallen chairs lie on their back, in the clutter.
func chair(x: float, y: float, yaw: float, seat: Material, frame: Material, fallen := false) -> void:
	var k := _floor if fallen else _furn
	var f := X(x, y, 0, yaw)
	if fallen:
		f = X(x, y, 0.23, yaw) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, 0.2))
	lbox(k, seat, f, Vector3(0, 0.45, 0), Vector3(0.44, 0.06, 0.44))
	lbox(k, seat, f, Vector3(0, 0.72, 0.2), Vector3(0.44, 0.5, 0.05))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			lbox(k, frame, f, Vector3(sx * 0.19, 0.21, sz * 0.19), Vector3(0.04, 0.42, 0.04))
	if not fallen:
		b.seats.append(P(x, y, 0))
		_furn.solid(f.translated_local(Vector3(0, 0.45, 0)), Vector3(0.46, 0.9, 0.46))


## `n` chairs evenly round a centre at `dist`, a few knocked over.
func chairs_round(cx: float, cy: float, dist: float, n: int, seat: Material, frame: Material, start := 0.0, fall_chance := 0.15) -> void:
	for i in n:
		var a := start + TAU * i / n
		var x := cx + cos(a) * dist
		var y := cy + sin(a) * dist
		var fallen := rng.randf() < fall_chance
		if fallen:
			x += cos(a) * 0.4
			y += sin(a) * 0.4
		chair(x, y, face(x, y, cx, cy) + rng.randf_range(-0.25, 0.25), seat, frame, fallen)


func stool(x: float, y: float, z: float, seat: Material, fallen := false) -> void:
	if fallen:
		var f := X(x, y, z + 0.17, rng.randf() * TAU) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		_floor.cyl(chrome(), f.translated_local(Vector3(0, -0.35, 0)), 0.03, 0.03, 0.7, 8)
		_floor.cyl(seat, f.translated_local(Vector3(0, 0.35, 0)), 0.17, 0.17, 0.08, 14)
		return
	cyl(_furn, chrome(), x, y, z, 0.2, 0.03, 12)
	cyl(_furn, chrome(), x, y, z, 0.03, 0.66, 8)
	cyl(_furn, seat, x, y, z + 0.66, 0.17, 0.08, 14)
	solid(x, y, z, 0.36, 0.36, 0.74)
	b.seats.append(P(x, y, z))


func plant(x: float, y: float, z := 0.0, h := 1.4) -> void:
	cyl(_furn, M("Pot", Color(0.45, 0.25, 0.15), 0.8, 0.0, true), x, y, z, 0.24, 0.45, 12, 0.3)
	cyl(_furn, M("Soil", Color(0.12, 0.08, 0.05), 1.0), x, y, z + 0.4, 0.28, 0.04, 12)
	var leaf := M("Leaf", Color(0.12, 0.3, 0.1), 0.7)
	cyl(_furn, M("Stem", Color(0.25, 0.18, 0.1), 0.8), x, y, z + 0.4, 0.03, h - 0.4, 6)
	for i in 7:
		var a := TAU * i / 7.0 + rng.randf() * 0.4
		var f := X(x, y, z + h * rng.randf_range(0.55, 0.95), a) * Transform3D(Basis(Vector3.RIGHT, 0.9), Vector3.ZERO)
		_furn.box(leaf, f.translated_local(Vector3(0, 0, -0.22)), Vector3(0.12, 0.02, 0.45))
	solid(x, y, z, 0.6, 0.6, h)


# --- Things on tables ----------------------------------------------------------------------

func plate(x: float, y: float, z: float, with_food := true) -> void:
	cyl(_items, ceramic(), x, y, z, 0.11, 0.015, 14)
	if with_food and rng.randf() < 0.7:
		cyl(_items, food(rng.randi() % 6), x + rng.randf_range(-0.03, 0.03), y + rng.randf_range(-0.03, 0.03), z + 0.015,
				0.05, 0.025, 8, 0.03)


func cup(x: float, y: float, z: float, m: Material = null) -> void:
	cyl(_items, m if m else ceramic(), x, y, z, 0.04, 0.09, 10)


func glass_(x: float, y: float, z: float, tall := false) -> void:
	cyl(_items, glass(), x, y, z, 0.035, 0.15 if tall else 0.09, 10, 0.04)


func bottle_(x: float, y: float, z: float, i: int, fallen := false) -> void:
	var m := bottle(i)
	if fallen:
		var f := X(x, y, z + 0.04, rng.randf() * TAU) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.13, 0))
		_items.cyl(m, f, 0.04, 0.04, 0.2, 8)
		_items.cyl(m, f.translated_local(Vector3(0, 0.2, 0)), 0.04, 0.015, 0.08, 8)
		return
	cyl(_items, m, x, y, z, 0.04, 0.2, 8)
	cyl(_items, m, x, y, z + 0.2, 0.04, 0.08, 8, 0.015)


func chips_(x: float, y: float, z: float, n: int, i: int) -> void:
	cyl(_items, chip(i), x, y, z, 0.02, 0.0035 * n, 10)


func cards(x: float, y: float, z: float, yaw: float, spread := 1) -> void:
	for i in spread:
		box(_items, M("Card", Color(0.95, 0.95, 0.93), 0.5), x + i * 0.04, y + i * 0.01, z + i * 0.001, 0.063, 0.088, 0.002, yaw + i * 0.1)


func papers(x: float, y: float, z: float, n := 3) -> void:
	for i in n:
		box(_items, paper(), x + rng.randf_range(-0.05, 0.05), y + rng.randf_range(-0.05, 0.05), z + i * 0.002,
				0.21, 0.297, 0.002, rng.randf_range(-0.5, 0.5))


## Computer monitor (screen glowing) with a keyboard in front, facing `yaw`.
func computer(x: float, y: float, z: float, yaw: float) -> void:
	var f := X(x, y, z, yaw)
	lbox(_items, plastic(), f, Vector3(0, 0.01, 0.05), Vector3(0.2, 0.02, 0.15))
	lbox(_items, plastic(), f, Vector3(0, 0.12, 0.08), Vector3(0.04, 0.22, 0.03))
	lbox(_items, plastic(), f, Vector3(0, 0.32, 0.06), Vector3(0.5, 0.32, 0.04))
	lbox(_items, screen(), f, Vector3(0, 0.32, 0.039), Vector3(0.46, 0.28, 0.005))
	lbox(_items, plastic(), f, Vector3(0, 0.012, -0.22), Vector3(0.44, 0.025, 0.15))


func mug(x: float, y: float, z: float) -> void:
	cup(x, y, z, M("Mug", Color(0.7, 0.2, 0.15), 0.4))


# --- Rooms -------------------------------------------------------------------------------------

func _garage() -> void:
	var paint := M("LinePaint", Color(0.9, 0.8, 0.2), 0.8)
	# Parking bay lines either side of each car.
	for c in [[-13, -25], [-7, -26], [7, -25.5], [13, -24.5], [-13, -17.5], [13, -19.75]]:
		g(c[0], c[1])
		for side in [-1.0, 1.0]:
			box(_floor, paint, c[0] + side * 1.4, c[1], 0.0, 0.1, 5.0, 0.01)
	# Oil stains under the cars, and the odd one in an empty bay.
	var oil := M("Oil", Color(0.02, 0.02, 0.02), 0.15)
	for s in [[-13, -25], [7, -25.5], [13, -19.75], [0.5, -17.5], [-6.5, -19.5]]:
		g(s[0], s[1])
		cyl(_floor, oil, s[0] + rng.randf_range(-0.3, 0.3), s[1], 0.0, rng.randf_range(0.35, 0.7), 0.006, 12)
	# Traffic cones, some knocked over.
	var cone := M("Cone", Color(1.0, 0.35, 0.05), 0.6)
	for c in [[-5.5, -15.2], [-4.6, -15.4], [5.2, -15.3], [-14.5, -15], [15.3, -23.6], [-1, -25.3], [1.2, -25.2]]:
		g(c[0], c[1])
		if rng.randf() < 0.3:
			var f := X(c[0], c[1], 0.12, rng.randf() * TAU) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.25, 0))
			_floor.cyl(cone, f, 0.13, 0.02, 0.5, 10)
		else:
			box(_floor, black(), c[0], c[1], 0, 0.34, 0.34, 0.03)
			cyl(_floor, cone, c[0], c[1], 0.03, 0.13, 0.5, 10, 0.02)
	# Oil drums and a dumpster against the walls.
	var drum := M("Drum", Color(0.15, 0.3, 0.45), 0.5, 0.0, true)
	for d in [[-15.4, -27.4], [-14.7, -27.4], [-15.4, -26.7], [15.4, -15.6]]:
		g(-16 if d[0] < 0 else 16, -28 if d[1] < -20 else -14)   # in the corners
		cyl(_furn, drum, d[0], d[1], 0, 0.29, 0.88, 14)
		solid(d[0], d[1], 0, 0.58, 0.58, 0.88)
	g(-4.5, -28)
	box(_furn, M("Dumpster", Color(0.12, 0.3, 0.15), 0.6, 0.0, true), -4.5, -27.2, 0, 2.2, 1.1, 1.3)
	box(_furn, M("Dumpster", Color(0.12, 0.3, 0.15), 0.6, 0.0, true), -4.5, -27.2, 1.3, 2.3, 1.2, 0.08)
	solid(-4.5, -27.2, 0, 2.3, 1.2, 1.38)
	# Valet booth: key cabinet, a podium with a sign, a stool.
	g(0, -28)
	box(_items, M("KeyBoard", Color(0.3, 0.2, 0.1), 0.6), 0, -26.05, 1.3, 1.2, 0.04, 0.8)
	for i in 12:
		cyl(_items, brass(), -0.5 + (i % 6) * 0.2, -26.0, 1.45 + (i / 6) * 0.35, 0.015, 0.04, 6)
	box(_furn, dark_wood(), 0, -25.3, 0, 0.6, 0.45, 1.05)
	box(_items, paper(), 0, -25.3, 1.05, 0.3, 0.22, 0.01, 0.2)
	solid(0, -25.3, 0, 0.6, 0.45, 1.05)
	var sign := M("ValetSign", Color(0.85, 0.1, 0.1), 0.5)
	box(_furn, sign, -2.6, -25.4, 0, 0.6, 0.06, 1.2, -0.3)
	# Litter: newspapers and cans.
	for i in 14:
		var x := rng.randf_range(-15, 15)
		var y := rng.randf_range(-27.5, -14.5)
		if absf(x) < 2.0 and y > -23.0:
			continue   # the spawn
		g(x, y)
		if rng.randf() < 0.5:
			box(_floor, paper(), x, y, 0.0, 0.42, 0.3, 0.006, rng.randf() * TAU)
		else:
			var f := X(x, y, 0.035, rng.randf() * TAU) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.06, 0))
			_floor.cyl(M("Can%d" % (i % 3), [Color(0.7, 0.1, 0.1), Color(0.1, 0.3, 0.7), Color(0.75, 0.75, 0.7)][i % 3], 0.3), f, 0.033, 0.033, 0.12, 8)


func _lobby() -> void:
	# Front desk top: bell, computers, papers, phone, pen cup, guest book.
	g(0, -3.5)
	var z := 1.1
	computer(-3.2, -3.4, z, 0.0)
	computer(2.8, -3.4, z, 0.0)
	cyl(_items, brass(), 0, -3.3, z, 0.05, 0.05, 12, 0.01)
	box(_items, dark_wood(), 0.6, -3.35, z, 0.35, 0.25, 0.04, 0.15)
	papers(-1.2, -3.5, z, 4)
	papers(1.6, -3.4, z, 2)
	box(_items, black(), 4.2, -3.5, z, 0.2, 0.18, 0.06, -0.3)
	cyl(_items, plastic(), -4.4, -3.4, z, 0.04, 0.1, 8)
	glass_(-0.7, -3.25, z)
	# Behind the desk: two office chairs and a key cabinet on the wall.
	for x in [-3.0, 2.8]:
		chair(x, -2.4, PI, leather(), chrome())
	g(4.2, 0)   # key cabinet on the north wall
	box(_furn, dark_wood(), 4.2, -0.35, 1.0, 2.4, 0.2, 1.3)
	for i in 24:
		box(_items, brass(), 3.15 + (i % 8) * 0.3, -0.48, 1.15 + (i / 8) * 0.4, 0.06, 0.02, 0.1)
	# Seating along the walls, plants in the corners, luggage carts and bags.
	for s in [[-7.25, -11.8, -PI * 0.5], [7.25, -11.8, PI * 0.5]]:
		g(signf(s[0]) * 8, s[1])
		var f := X(s[0], s[1], 0, s[2])
		lbox(_furn, velvet(), f, Vector3(0, 0.22, 0), Vector3(2.0, 0.44, 0.8))
		lbox(_furn, velvet(), f, Vector3(0, 0.6, 0.32), Vector3(2.0, 0.7, 0.18))
		lbox(_furn, dark_wood(), f, Vector3(-1.05, 0.32, 0), Vector3(0.12, 0.64, 0.8))
		lbox(_furn, dark_wood(), f, Vector3(1.05, 0.32, 0), Vector3(0.12, 0.64, 0.8))
		_furn.solid(f.translated_local(Vector3(0, 0.45, 0.05)), Vector3(2.2, 0.9, 0.85))
	for p in [[-7.3, -13.3], [7.3, -13.3], [-7.3, -0.7], [-5.6, -0.6]]:
		g(signf(p[0]) * 8 if absf(p[0]) > 7 else p[0], -14 if p[1] < -7 else 0)
		plant(p[0], p[1])
	for c in [[-4.5, -11.5, 0.3], [4.8, -12.2, -0.2]]:
		g(c[0], c[1])
		var f := X(c[0], c[1], 0, c[2])
		lbox(_furn, brass(), f, Vector3(0, 0.25, 0), Vector3(1.1, 0.05, 0.6))
		for sx in [-1.0, 1.0]:
			lbox(_furn, brass(), f, Vector3(sx * 0.53, 0.95, 0), Vector3(0.04, 1.4, 0.04))
		lbox(_furn, brass(), f, Vector3(0, 1.65, 0), Vector3(1.1, 0.04, 0.04))
		for wheel in [[-0.45, -0.25], [0.45, -0.25], [-0.45, 0.25], [0.45, 0.25]]:
			lbox(_furn, black(), f, Vector3(wheel[0], 0.06, wheel[1]), Vector3(0.05, 0.12, 0.12))
		var bag := [M("Bag0", Color(0.35, 0.2, 0.1), 0.6), M("Bag1", Color(0.15, 0.2, 0.35), 0.6), M("Bag2", Color(0.4, 0.05, 0.05), 0.6)]
		lbox(_furn, bag[0], f, Vector3(-0.2, 0.5, 0), Vector3(0.6, 0.45, 0.3))
		lbox(_furn, bag[1], f, Vector3(0.25, 0.42, 0.05), Vector3(0.45, 0.3, 0.35))
		lbox(_furn, bag[2], f, Vector3(0.0, 0.88, 0), Vector3(0.5, 0.32, 0.28))
		_furn.solid(f.translated_local(Vector3(0, 0.85, 0)), Vector3(1.15, 1.7, 0.65))
	for s in [[-2.5, -12.8, 0.6], [3.0, -6.2, 1.9], [-5.8, -6.0, 2.6]]:
		g(s[0], s[1])
		var f := X(s[0], s[1], 0.0, s[2]) * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0, 0.15, 0))
		_floor.box(M("Bag%d" % (rng.randi() % 3), [Color(0.35, 0.2, 0.1), Color(0.15, 0.2, 0.35), Color(0.4, 0.05, 0.05)][rng.randi() % 3], 0.6), f, Vector3(0.3, 0.6, 0.45))
	# Fountain: a spout column and coins.
	g(0, -9)
	cyl(_furn, M("Marble", Color(0.58, 0.58, 0.6), 0.42), 0, -9, 0.6, 0.25, 1.1, 14)
	cyl(_furn, M("Marble", Color(0.58, 0.58, 0.6), 0.42), 0, -9, 1.7, 0.6, 0.12, 16, 0.3)
	for i in 30:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.4, 1.5)
		cyl(_items, brass(), cos(a) * r, -9 + sin(a) * r, 0.62, 0.012, 0.003, 6)
	# Velvet rope posts in front of the desk.
	g(0, -3.5)
	for i in 5:
		var x := -4.0 + i * 2.0
		cyl(_furn, brass(), x, -5.0, 0, 0.15, 0.03, 10)
		cyl(_furn, brass(), x, -5.0, 0.03, 0.03, 0.9, 8)
		if i < 4:
			box(_furn, velvet(), x + 1.0, -5.0, 0.78, 1.9, 0.04, 0.04)
	solid(0, -5.0, 0, 8.3, 0.3, 0.95)
	# A wet floor sign.
	var sign := M("WetSign", Color(1.0, 0.85, 0.05), 0.5)
	g(-1.8, -11.5)
	var f2 := X(-1.8, -11.5, 0, 0.4)
	_floor.box(sign, f2 * Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0, 0.32, -0.08)), Vector3(0.3, 0.65, 0.02))
	_floor.box(sign, f2 * Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, 0.32, 0.08)), Vector3(0.3, 0.65, 0.02))


func _buffet() -> void:
	# Both serving lines: sneeze guards, food pans, ladles, heat lamps, plates.
	for line_y in [-3.0, -11.0]:
		g(-14, line_y)
		var z := 1.0
		for x in [-18.0, -14.0, -10.0]:
			for side in [-0.35, 0.35]:
				cyl(_items, chrome(), x + (0.0 if x == -14.0 else (0.05 if x < -14 else -0.05)), line_y + side, z, 0.015, 0.45, 6)
		box(_items, glass(), -14, line_y, z + 0.45, 7.9, 0.8, 0.01)
		for i in 7:
			var x := -17.3 + i * 1.08
			box(_items, steel(), x, line_y, z, 0.62, 0.42, 0.06)
			box(_items, food(i + (0 if line_y > -5 else 3)), x, line_y, z + 0.02, 0.56, 0.36, 0.05)
			var f := X(x + 0.2, line_y + 0.05, z + 0.07, 0.4) * Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3.ZERO)
			_items.box(chrome(), f.translated_local(Vector3(0, 0.08, 0)), Vector3(0.02, 0.2, 0.02))
			box(_items, M("HeatLamp", Color(1.0, 0.45, 0.15), 0.4, 2.5), x, line_y, z + 0.43, 0.4, 0.12, 0.02)
		for i in 6:
			cyl(_items, ceramic(), -17.75, line_y + 0.15, z + i * 0.015, 0.11, 0.015, 14)
		for i in 5:
			cyl(_items, ceramic(), -10.3, line_y - 0.15, z + i * 0.015, 0.11, 0.015, 14)
		# Spilled food and dropped plates in front of the line.
		for i in 3:
			var x := rng.randf_range(-17, -11)
			var y: float = line_y + (-0.9 if line_y > -5 else 0.9) + rng.randf_range(-0.2, 0.2)
			cyl(_floor, ceramic(), x, y, 0.0, 0.11, 0.015, 14)
			cyl(_floor, food(rng.randi() % 6), x + 0.15, y, 0.0, rng.randf_range(0.12, 0.25), 0.01, 10)
	# The two round tables: chairs and place settings.
	var cloth := M("TableCloth", Color(0.85, 0.83, 0.78), 0.9, 0.0, true)
	for t in [[-16.0, -7.0], [-12.0, -7.0]]:
		g(t[0], t[1])
		cyl(_items, cloth, t[0], t[1], 0.8, 0.92, 0.012, 20)
		chairs_round(t[0], t[1], 1.25, 4, M("DinerSeat", Color(0.5, 0.15, 0.1), 0.8, 0.0, true), dark_wood(), PI * 0.25)
		for i in 4:
			var a := PI * 0.25 + TAU * i / 4.0
			plate(t[0] + cos(a) * 0.6, t[1] + sin(a) * 0.6, 0.812)
			glass_(t[0] + cos(a + 0.35) * 0.62, t[1] + sin(a + 0.35) * 0.62, 0.812)
		bottle_(t[0] + 0.1, t[1] - 0.05, 0.812, rng.randi() % 4, rng.randf() < 0.4)
		cyl(_items, M("Napkins", Color(0.95, 0.95, 0.95), 0.9), t[0] - 0.15, t[1] + 0.1, 0.812, 0.06, 0.1, 8)
	# Two small square tables at the south end.
	for t in [[-18.6, -12.9], [-11.6, -12.9]]:
		g(t[0], -14)
		table(t[0], t[1], 0.85, 0.85, 0.76, wood(), dark_wood())
		chair(t[0] - 0.75, t[1], -PI * 0.5, M("DinerSeat", Color(0.5, 0.15, 0.1), 0.8, 0.0, true), dark_wood())
		chair(t[0] + 0.75, t[1], PI * 0.5, M("DinerSeat", Color(0.5, 0.15, 0.1), 0.8, 0.0, true), dark_wood(), rng.randf() < 0.5)
		plate(t[0] - 0.18, t[1], 0.76)
		plate(t[0] + 0.2, t[1] + 0.1, 0.76)
		cup(t[0], t[1] - 0.25, 0.76)
	# Drinks station against the lobby wall, south of the door.
	g(-8, -14)
	box(_furn, steel(), -8.55, -12.6, 0, 0.8, 1.6, 0.95)
	solid(-8.55, -12.6, 0, 0.8, 1.6, 0.95)
	box(_furn, M("SodaMachine", Color(0.55, 0.08, 0.08), 0.4), -8.5, -12.6, 0.95, 0.6, 1.2, 0.75)
	box(_items, M("SodaLit", Color(1.0, 0.85, 0.7), 0.3, 1.2), -8.81, -12.6, 1.35, 0.02, 1.0, 0.3)
	for i in 5:
		cup(-8.75, -13.2 + i * 0.12, 0.95, M("SodaCup", Color(0.9, 0.9, 0.95), 0.4))


func _kitchen() -> void:
	# West counter: boards with chopped food, knives, bowls, a mixer, a microwave.
	g(-30, -7.25)
	var z := 1.0
	for y in [-12.0, -8.5, -5.0, -2.0]:
		box(_items, M("Board", Color(0.6, 0.45, 0.28), 0.7), -29.0, y, z, 0.4, 0.6, 0.025, 0.1)
		for i in 4:
			box(_items, food(rng.randi() % 6), -29.0 + rng.randf_range(-0.12, 0.12), y + rng.randf_range(-0.2, 0.2), z + 0.025, 0.04, 0.04, 0.03, rng.randf() * TAU)
		box(_items, chrome(), -28.85, y + 0.38, z, 0.03, 0.25, 0.01, 0.3)
	for y in [-10.3, -6.8, -3.4]:
		cyl(_items, steel(), -29.0, y, z, 0.16, 0.1, 14, 0.2)
	box(_items, M("Microwave", Color(0.85, 0.85, 0.85), 0.4), -29.05, -1.6, z, 0.4, 0.55, 0.32)
	box(_items, black(), -28.84, -1.65, z + 0.05, 0.01, 0.38, 0.22)
	box(_items, M("Mixer", Color(0.7, 0.1, 0.1), 0.3), -29.1, -13.0, z, 0.2, 0.3, 0.38)
	# Shelves above the counter, stocked with cans and jars.
	for sz in [1.55, 2.05]:
		box(_furn, steel(), -29.65, -7.0, sz, 0.35, 11.0, 0.03)
		for i in 34:
			var y := -12.3 + i * 0.32 + rng.randf_range(-0.04, 0.04)
			if rng.randf() < 0.2:
				continue
			cyl(_items, M("Tin%d" % (i % 4), [Color(0.7, 0.2, 0.1), Color(0.8, 0.7, 0.2), Color(0.2, 0.4, 0.2), Color(0.75, 0.75, 0.72)][i % 4], 0.4),
					-29.62, y, sz + 0.03, 0.06, 0.13, 10)
	# Stoves: burners, pots and pans, a hood over each.
	for sy in [-7.25, -11.25]:
		g(-24, sy)
		for i in 4:
			var bx := -25.5 + i * 1.0
			cyl(_items, black(), bx, sy - 0.35, 1.0, 0.13, 0.015, 12)
			cyl(_items, black(), bx, sy + 0.35, 1.0, 0.13, 0.015, 12)
		cyl(_items, steel(), -25.5, sy - 0.35, 1.015, 0.2, 0.32, 16)
		cyl(_items, food(2), -25.5, sy - 0.35, 1.3, 0.18, 0.01, 16)
		cyl(_items, black(), -24.5, sy + 0.35, 1.015, 0.15, 0.05, 14)
		box(_items, black(), -24.2, sy + 0.35, 1.04, 0.3, 0.035, 0.02)
		cyl(_items, steel(), -23.5, sy - 0.35, 1.015, 0.14, 0.18, 14)
		box(_furn, M("Hood", Color(0.22, 0.23, 0.24), 0.4, 0.0, true), -24, sy, 2.3, 4.0, 1.2, 0.18)
		for hx in [-26.0, -22.0]:
			box(_furn, M("Hood", Color(0.22, 0.23, 0.24), 0.4, 0.0, true), hx, sy, 2.48, 0.06, 0.06, 0.5)
	# Prep island with a big bowl and a sack beside it.
	g(-25.8, -3.7)
	table(-25.8, -3.7, 2.2, 0.9, 0.92, steel(), steel())
	cyl(_items, steel(), -26.2, -3.7, 0.92, 0.25, 0.14, 16, 0.32)
	box(_items, M("Board", Color(0.6, 0.45, 0.28), 0.7), -25.3, -3.7, 0.92, 0.5, 0.35, 0.03)
	box(_items, food(3), -25.3, -3.7, 0.95, 0.2, 0.12, 0.08, 0.4)
	var sack := M("Sack", Color(0.75, 0.68, 0.5), 1.0, 0.0, true)
	for s in [[-27.5, -2.6], [-27.9, -2.9], [-21.4, -13.3]]:
		if s[1] < -10:
			g(-20, -14)
		cyl(_floor, sack, s[0], s[1], 0, 0.24, 0.6, 8, 0.18)
	# Sink unit on the south wall with a stack of dirty plates.
	g(-25.7, -14)
	box(_furn, steel(), -25.7, -13.45, 0, 2.6, 0.7, 0.95)
	solid(-25.7, -13.45, 0, 2.6, 0.7, 0.95)
	box(_items, M("SinkHole", Color(0.25, 0.25, 0.27), 0.2), -26.2, -13.45, 0.951, 0.9, 0.45, 0.005)
	box(_items, M("SinkHole", Color(0.25, 0.25, 0.27), 0.2), -25.1, -13.45, 0.951, 0.9, 0.45, 0.005)
	cyl(_items, chrome(), -25.65, -13.72, 0.95, 0.02, 0.35, 6)
	for i in 8:
		cyl(_items, ceramic(), -24.6 + rng.randf_range(-0.02, 0.02), -13.4, 0.95 + i * 0.016, 0.11, 0.015, 14)
	# Bins, crates and a mop bucket.
	g(-20, -14)
	cyl(_furn, M("Bin", Color(0.2, 0.25, 0.2), 0.7), -20.6, -13.4, 0, 0.3, 0.75, 12)
	solid(-20.6, -13.4, 0, 0.6, 0.6, 0.75)
	g(-22.9, -14)
	var crate := M("Crate", Color(0.5, 0.38, 0.22), 0.8, 0.0, true)
	for c in [[-23.2, -13.4, 0.0], [-22.6, -13.45, 0.0], [-22.9, -13.4, 0.5]]:
		box(_furn, crate, c[0], c[1], c[2], 0.55, 0.5, 0.5, rng.randf_range(-0.2, 0.2))
	solid(-22.9, -13.4, 0, 1.2, 0.6, 1.0)
	g(-21.6, -9.0)
	cyl(_floor, M("Mop", Color(0.85, 0.7, 0.1), 0.5), -21.6, -9.0, 0, 0.2, 0.32, 10, 0.22)


func _security() -> void:
	# Security desk: keyboards, a radio, mugs, a donut box, papers, chairs.
	g(14, 0)
	var z := 1.0
	for i in 4:
		var x := 11.0 + i * 2.0
		box(_items, plastic(), x, -1.3, z, 0.45, 0.15, 0.025)
		chair(x, -2.2, PI, leather(), chrome(), rng.randf() < 0.2)
	box(_items, black(), 12.2, -1.2, z, 0.08, 0.05, 0.2)
	mug(13.0, -1.15, z)
	mug(16.4, -1.25, z)
	box(_items, M("DonutBox", Color(0.95, 0.6, 0.75), 0.6), 14.7, -1.2, z, 0.35, 0.35, 0.08, 0.2)
	papers(17.5, -1.15, z)
	# Filing cabinets and lockers.
	var cab := M("Cabinet", Color(0.35, 0.38, 0.35), 0.4, 0.0, true)
	g(8, -14)
	for i in 4:
		box(_furn, cab, 9.0 + i * 0.55, -13.55, 0, 0.5, 0.6, 1.3)
		for d in 3:
			box(_items, chrome(), 9.0 + i * 0.55, -13.24, 0.3 + d * 0.4, 0.15, 0.02, 0.03)
	solid(9.83, -13.55, 0, 2.2, 0.6, 1.3)
	papers(9.6, -13.5, 1.3)
	var locker := M("Locker", Color(0.2, 0.3, 0.45), 0.4, 0.0, true)
	g(20, -14)
	for i in 6:
		box(_furn, locker, 19.5, -13.3 + i * 0.5, 0, 0.5, 0.46, 1.9)
		box(_items, black(), 19.24, -13.3 + i * 0.5, 1.6, 0.01, 0.3, 0.05)
	solid(19.5, -12.05, 0, 0.5, 3.0, 1.9)
	# Water cooler and a gun rack with a shotgun missing.
	g(8, -10.5)
	box(_furn, M("Cooler", Color(0.85, 0.85, 0.85), 0.4), 8.5, -10.5, 0, 0.35, 0.35, 1.0)
	cyl(_furn, M("Water", Color(0.3, 0.55, 0.9), 0.05), 8.5, -10.5, 1.0, 0.15, 0.4, 12)
	solid(8.5, -10.5, 0, 0.4, 0.4, 1.4)
	g(15, -14)
	box(_furn, dark_wood(), 15.0, -13.75, 1.0, 1.4, 0.2, 1.2)
	for i in 3:
		box(_items, black(), 14.6 + i * 0.4, -13.62, 1.1, 0.05, 0.06, 0.95)
	# Back offices: each desk with a computer, papers, a lamp and a chair.
	_off = b.SHIFT["Offices"]
	for d in [[23.0, -3.0], [27.0, -3.0], [23.0, -8.0], [27.0, -8.0]]:
		g(d[0], d[1])
		computer(d[0] - 0.3, d[1] + 0.25, 0.8, PI)
		papers(d[0] + 0.6, d[1] - 0.1, 0.8, rng.randi_range(2, 5))
		mug(d[0] + 0.75, d[1] + 0.35, 0.8)
		cyl(_items, black(), d[0] - 0.85, d[1] + 0.35, 0.8, 0.08, 0.02, 10)
		cyl(_items, black(), d[0] - 0.85, d[1] + 0.35, 0.82, 0.015, 0.35, 6)
		cyl(_items, M("LampShade", Color(0.2, 0.45, 0.25), 0.5, 0.3), d[0] - 0.85, d[1] + 0.35, 1.12, 0.12, 0.12, 12, 0.05)
		chair(d[0] - 0.2, d[1] - 0.95, 0.0 + rng.randf_range(-0.4, 0.4), leather(), chrome(), rng.randf() < 0.25)
	for p in [[29.4, -0.6], [20.6, -13.4]]:
		g(30 if p[0] > 25 else 20, 0 if p[1] > -5 else -14)
		plant(p[0], p[1])
	g(30, -9.95)
	for i in 3:
		box(_furn, cab, 29.55, -10.5 + i * 0.55, 0, 0.6, 0.5, 1.3)
	solid(29.55, -9.95, 0, 0.6, 1.7, 1.3)
	# Papers blown across the floor.
	for i in 10:
		var px := rng.randf_range(21, 29)
		var py := rng.randf_range(-12, -1)
		g(px, py)
		box(_floor, paper(), px, py, 0.0, 0.21, 0.297, 0.002, rng.randf() * TAU)


func _slots() -> void:
	# A stool in front of most machines, some knocked over; coin buckets about.
	var seat := M("StoolSeat", Color(0.5, 0.05, 0.1), 0.8, 0.0, true)
	var bucket := M("CoinBucket", Color(0.8, 0.15, 0.1), 0.5)
	for x in [-27.0, -22.5, -18.0]:
		g(x, 0)
		for i in b.SLOTS_PER_RUN * b.SLOT_YS.size():
			var y: float = b.SLOT_YS[i / b.SLOTS_PER_RUN] + (i % b.SLOTS_PER_RUN) * 0.8
			for side in [-1.0, 1.0]:
				var r := rng.randf()
				if r < 0.15:
					continue
				var sx: float = x + side * 1.08
				if sx > -13.2:
					continue
				stool(sx, y, 0.0, seat, r < 0.27)
				if r > 0.85:
					cyl(_items, bucket, sx + rng.randf_range(-0.05, 0.05), y, 0.74, 0.08, 0.12, 10, 0.09)
	for i in 18:
		var x: float = [-24.75, -20.25, -15.5][rng.randi() % 3] + rng.randf_range(-0.8, 0.8)
		var y := rng.randf_range(3, 18)
		g(x, y)
		if rng.randf() < 0.5:
			var f := X(x, y, 0.05, rng.randf() * TAU) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.06, 0))
			_floor.cyl(bucket, f, 0.08, 0.09, 0.12, 10)
		for j in rng.randi_range(2, 6):
			cyl(_floor, brass(), x + rng.randf_range(-0.3, 0.3), y + rng.randf_range(-0.3, 0.3), 0.0, 0.013, 0.003, 6)
	# Change machine and bins at the row ends.
	g(-30, 20)
	box(_furn, M("ChangeMachine", Color(0.15, 0.35, 0.55), 0.4), -29.5, 18.6, 0, 0.7, 0.9, 1.8)
	box(_items, M("ChangeLit", Color(1.0, 0.9, 0.5), 0.3, 1.5), -29.13, 18.6, 1.2, 0.02, 0.6, 0.35)
	solid(-29.5, 18.6, 0, 0.7, 0.9, 1.8)
	for p in [[-24.75, 1.3], [-20.25, 18.6], [-15.5, 1.3]]:
		g(p[0], 0 if p[1] < 10 else 20)
		cyl(_furn, chrome(), p[0], p[1], 0, 0.22, 0.85, 12)
		solid(p[0], p[1], 0, 0.45, 0.45, 0.85)


func _main_floor() -> void:
	# Roulette tables: chip stacks and a rake on the felt, stools round the edge.
	var seat := M("StoolSeat", Color(0.5, 0.05, 0.1), 0.8, 0.0, true)
	for t in [[-7.0, 4.0], [7.0, 4.0], [-7.0, 10.0], [7.0, 10.0]]:
		g(t[0], t[1])
		var z := 0.93
		for i in 8:
			chips_(t[0] + rng.randf_range(-0.7, 2.0), t[1] + rng.randf_range(-0.8, 0.8), z, rng.randi_range(3, 14), rng.randi() % 6)
		for i in 6:
			chips_(t[0] + 0.6 + i * 0.07, t[1] + 0.95, z, 20, i)   # the dealer's float
		box(_items, M("Rake", Color(0.45, 0.3, 0.15), 0.6), t[0] + 0.4, t[1] - 0.6, z, 0.9, 0.03, 0.02, 0.3)
		cyl(_items, ceramic(), t[0] - 1.6, t[1] + 0.3, z + 0.15, 0.02, 0.02, 8)   # the ball
		for i in 4:
			var x: float = t[0] - 1.2 + i * 1.1
			stool(x, t[1] - 1.75, 0, seat, rng.randf() < 0.25)
		glass_(t[0] + 1.9, t[1] - 0.4, z, true)
	# Cashier cage: bars on the open sides, a counter with cash and a bell.
	g(12, 20)
	var bars := M("CageBars", Color(0.75, 0.62, 0.25), 0.3)
	for i in 10:
		box(_furn, bars, 6.85, 15.2 + i * 0.45, 1.1, 0.03, 0.03, 1.5)
	for i in 10:
		box(_furn, bars, 7.2 + i * 0.45, 14.85, 1.1, 0.03, 0.03, 1.5)
	box(_furn, dark_wood(), 6.75, 17.25, 0.0, 0.3, 4.5, 1.1)
	var cash := M("Cash", Color(0.45, 0.6, 0.4), 0.8)
	for i in 6:
		box(_items, cash, 6.75, 15.6 + i * 0.6, 1.1, 0.16, 0.07, 0.03 + rng.randf() * 0.05, rng.randf_range(-0.3, 0.3))
	cyl(_items, brass(), 6.75, 17.0, 1.1, 0.05, 0.05, 12, 0.01)
	# Planters along the walls, a cocktail tray dropped on the floor, a drinks cart.
	for p in [[-11.3, 0.8], [11.3, 0.8], [-11.3, 19.2], [-3.6, 12.3], [3.6, 12.3]]:
		if absf(p[0]) > 11:
			g(signf(p[0]) * 12, 0 if p[1] < 10 else 20)   # corners
		else:
			g(p[0], p[1])   # either side of the ramp's foot
		plant(p[0], p[1], 0.0, 1.6)
	g(-2.0, 6.5)
	cyl(_floor, chrome(), -2.0, 6.5, 0.0, 0.2, 0.01, 16)
	for i in 3:
		glass_(-2.0 + rng.randf_range(-0.5, 0.5), 6.5 + rng.randf_range(-0.5, 0.5), 0.0)
	g(3.2, 2.0)
	table(3.2, 2.0, 0.9, 0.5, 0.85, chrome(), chrome(), 0.3)
	for i in 6:
		bottle_(2.9 + i * 0.12, 2.0, 0.85, i)
	for i in 4:
		glass_(3.0 + i * 0.13, 1.85, 0.85)


func _pit() -> void:
	# Poker tables: chairs, chips, cards and an ashtray at each.
	for t in [[17.5, 15.0], [24.5, 15.0]]:
		g(t[0], t[1])
		for i in 6:
			var a := TAU * i / 6.0 + PI / 6.0
			var x: float = t[0] + cos(a) * 2.95
			var y: float = t[1] + sin(a) * 1.85
			var fallen := rng.randf() < 0.2
			chair(x, y, face(x, y, t[0], t[1]), velvet(), dark_wood(), fallen)
			var px: float = t[0] + cos(a) * 1.5
			var py: float = t[1] + sin(a) * 0.95
			chips_(px, py, 0.88, rng.randi_range(4, 15), rng.randi() % 6)
			chips_(px + 0.06, py + 0.03, 0.88, rng.randi_range(2, 9), rng.randi() % 6)
			cards(px - 0.12, py, 0.88, a, 2)
		for i in 5:
			cards(t[0] - 0.4 + i * 0.12, t[1], 0.88, 0.0)
		chips_(t[0] + 0.3, t[1] + 0.2, 0.88, 25, 5)
		cyl(_items, M("Ashtray", Color(0.3, 0.3, 0.32), 0.3), t[0] + 1.1, t[1] - 0.3, 0.88, 0.07, 0.025, 10)
		glass_(t[0] - 1.3, t[1] + 0.5, 0.88, true)
	# Blackjack: chip racks, card shoes and bets at each table.
	for x in [16.0, 21.0, 26.0]:
		for y in [4.0, 9.0]:
			g(x, y)
			var z := 0.92
			box(_items, black(), x, y + 0.15, z, 0.7, 0.18, 0.04)
			for i in 6:
				chips_(x - 0.3 + i * 0.12, y + 0.15, z + 0.01, 24, i)
			box(_items, M("Shoe", Color(0.6, 0.1, 0.1), 0.4), x + 0.65, y + 0.2, z, 0.18, 0.12, 0.1, 0.4)
			for i in 3:
				chips_(x - 0.6 + i * 0.6, y + 0.8, z, rng.randi_range(3, 10), rng.randi() % 6)
				cards(x - 0.6 + i * 0.6, y + 0.6, z, 0.2, 2)
	# Pit boss podium in the middle and a couple of fallen stools.
	g(21.0, 12.2)
	box(_furn, dark_wood(), 21.0, 12.2, 0, 0.7, 0.5, 1.15)
	solid(21.0, 12.2, 0, 0.7, 0.5, 1.15)
	papers(21.0, 12.2, 1.15, 2)
	computer(21.0, 12.1, 1.15, 0.0)
	for p in [[12.7, 1.0], [29.3, 1.0], [12.7, 19.2]]:
		g(12 if p[0] < 20 else 30, 0 if p[1] < 10 else 20)
		plant(p[0], p[1], 0.0, 1.5)


func _lounge() -> void:
	var z := 3.0
	# Bar top: bottles, glasses, taps, a register, an ice bucket.
	g(-10, 30)
	for i in 10:
		var y := 26.4 + i * 0.75
		if rng.randf() < 0.6:
			bottle_(-8.8 + rng.randf_range(-0.2, 0.2), y, z + 1.1, rng.randi() % 4, rng.randf() < 0.25)
		glass_(-8.4, y + 0.3, z + 1.1, rng.randf() < 0.5)
	for i in 3:
		cyl(_items, chrome(), -9.2, 30.0 + i * 0.25, z + 1.1, 0.025, 0.4, 8)
		box(_items, black(), -9.05, 30.0 + i * 0.25, z + 1.35, 0.15, 0.03, 0.08)
	box(_items, M("Register", Color(0.2, 0.2, 0.22), 0.4), -8.9, 33.3, z + 1.1, 0.4, 0.4, 0.25)
	cyl(_items, chrome(), -8.75, 27.5, z + 1.1, 0.12, 0.2, 14, 0.14)
	# Bottles lined up on the back shelves.
	for row in 3:
		for i in 22:
			if rng.randf() < 0.15:
				continue
			bottle_(-9.5, 26.2 + i * 0.36, z + 1.2 + row * 0.55, rng.randi() % 4)
		box(_furn, dark_wood(), -9.5, 30.0, z + 1.18 + row * 0.55, 0.25, 8.0, 0.02)
	# VIP tables: armchairs, chips, cards and drinks.
	for t in [[2.0, 25.0], [6.0, 29.0]]:
		g(t[0], t[1])
		for i in 4:
			var a := TAU * i / 4.0 + PI * 0.25
			var x: float = t[0] + cos(a) * 1.95
			var y: float = t[1] + sin(a) * 1.95
			if x > 8.6 or y < 21.2:
				continue
			var f := X(x, y, z, face(x, y, t[0], t[1]))
			b.seats.append(f.origin)
			lbox(_furn, velvet(), f, Vector3(0, 0.22, 0), Vector3(0.75, 0.44, 0.7))
			lbox(_furn, velvet(), f, Vector3(0, 0.6, 0.3), Vector3(0.75, 0.7, 0.15))
			lbox(_furn, velvet(), f, Vector3(-0.33, 0.55, 0), Vector3(0.12, 0.25, 0.7))
			lbox(_furn, velvet(), f, Vector3(0.33, 0.55, 0), Vector3(0.12, 0.25, 0.7))
			_furn.solid(f.translated_local(Vector3(0, 0.47, 0)), Vector3(0.8, 0.95, 0.75))
			chips_(t[0] + cos(a) * 0.95, t[1] + sin(a) * 0.95, z + 0.93, rng.randi_range(8, 20), rng.randi() % 6)
			cards(t[0] + cos(a) * 0.75, t[1] + sin(a) * 0.75, z + 0.93, a, 2)
			glass_(t[0] + cos(a + 0.3) * 1.05, t[1] + sin(a + 0.3) * 1.05, z + 0.93, true)
		chips_(t[0], t[1], z + 0.93, 30, 5)
		chips_(t[0] + 0.1, t[1] + 0.05, z + 0.93, 22, 3)
	# Coffee tables by the sofas, with drinks and an ashtray.
	for c in [[-4.0, 24.4], [7.0, 32.6]]:
		if c[0] < 0:
			g(-4, 20)    # with its sofa (build_casino_map.gd)
		else:
			g(10, 36)
		table(c[0], c[1], 1.4, 0.6, 0.42, dark_wood(), dark_wood(), 0.0, z)
		for i in 3:
			glass_(c[0] - 0.4 + i * 0.35, c[1] + rng.randf_range(-0.15, 0.15), z + 0.42, rng.randf() < 0.5)
		bottle_(c[0] + 0.5, c[1], z + 0.42, rng.randi() % 4, true)
		cyl(_items, M("Ashtray", Color(0.3, 0.3, 0.32), 0.3), c[0] + 0.25, c[1] - 0.15, z + 0.42, 0.07, 0.025, 10)
	# Grand piano in the north-west corner, a bench in front.
	g(-4.0, 33.0)
	var piano := M("Piano", Color(0.03, 0.03, 0.035), 0.15)
	var pf := X(-4.0, 33.0, z, 0.35)
	lbox(_furn, piano, pf, Vector3(0, 0.82, 0), Vector3(1.5, 0.3, 1.9))
	lbox(_furn, piano, pf, Vector3(0, 1.25, -0.2), Vector3(1.45, 0.05, 1.3) )
	for leg in [[-0.65, 0.85], [0.65, 0.85], [0, -0.85]]:
		lbox(_furn, piano, pf, Vector3(leg[0], 0.34, leg[1]), Vector3(0.1, 0.68, 0.1))
	lbox(_furn, M("Keys", Color(0.92, 0.92, 0.88), 0.3), pf, Vector3(0, 0.95, 1.0), Vector3(1.3, 0.03, 0.18))
	lbox(_furn, piano, pf, Vector3(0, 0.25, 1.65), Vector3(0.9, 0.5, 0.35))
	_furn.solid(pf.translated_local(Vector3(0, 0.6, 0.2)), Vector3(1.55, 1.2, 2.4))
	# Money near the vault: a cart of gold bars and a few dropped bills.
	g(0, 36)   # by the vault door
	var cart := X(2.6, 34.7, z, -0.2)
	lbox(_furn, chrome(), cart, Vector3(0, 0.45, 0), Vector3(1.0, 0.05, 0.6))
	for wheel in [[-0.45, -0.25], [0.45, -0.25], [-0.45, 0.25], [0.45, 0.25]]:
		lbox(_furn, chrome(), cart, Vector3(wheel[0], 0.22, wheel[1]), Vector3(0.04, 0.45, 0.04))
	var gold := M("GoldBar", Color(1.0, 0.75, 0.2), 0.25, 0.15)
	for i in 9:
		lbox(_items, gold, cart, Vector3(-0.3 + (i % 3) * 0.3, 0.5 + (i / 3) * 0.06, -0.12 + ((i / 3) % 2) * 0.1), Vector3(0.25, 0.05, 0.1))
	_furn.solid(cart.translated_local(Vector3(0, 0.4, 0)), Vector3(1.05, 0.8, 0.65))
	var cash := M("Cash", Color(0.45, 0.6, 0.4), 0.8)
	for i in 14:
		box(_floor, cash, rng.randf_range(-3.5, 3.5), rng.randf_range(32.5, 35.3), z, 0.16, 0.07, 0.003, rng.randf() * TAU)
	for p in [[-9.4, 21.0], [9.3, 35.3], [-9.4, 35.3], [9.4, 21.5]]:
		g(signf(p[0]) * 10, 20 if p[1] < 28 else 36)
		plant(p[0], p[1], z, 1.7)
