extends RefCounted
## The shapes the casino's dressing is made of, merged into one mesh per kit with a surface
## per material (casino_details.gd says how the vertices are used). Boxes and cylinders, and
## for what people sit on, drive or grow: rounded boxes, cushions, tufted padding, turned
## legs, pipes and leaves, all from smooth sheets (`sheet` and `flush`).

const Surfaces := preload("res://scripts/dev/casino_surfaces.gd")

var name := ""
var tools := {}               ## Material -> SurfaceTool
var solids: Array = []        ## [Transform3D, Vector3 size]
var _color := Color.WHITE
var _what := Vector2.ZERO     ## the part being added: its kind of surface (+ 16: gets dirty) and roughness
var _tile := Vector2.ONE
var _plain := false           ## its material reads all that (else it needs none of these)
var _waiting: Array = []      ## sheets on their way in: see sheet() and flush()
var into := Transform3D.IDENTITY   ## world -> the thing being made, for materials that go by it (cars)
var walk := PackedVector3Array()   ## triangles: what the navmesh is baked round, see mesh_to_walk()
var _soft := false            ## what is being added is only for looks
var _ghost := SurfaceTool.new()
var paint := Color.WHITE      ## what the vertices of a material of its own shader say
var _spin := RandomNumberGenerator.new()   ## where on the sheet each part is cut from

func _tool(m: Material) -> SurfaceTool:
	var key: Material = m
	if m == null:   # nothing to see, but zombies walk round it
		_plain = false
		return _ghost
	if tools.is_empty():
		_spin.seed = hash(name)   # the same every build
	_color = Color.WHITE
	_plain = Surfaces.suits(m)
	if m is ShaderMaterial:
		_plain = true
		_color = paint
		_what = Vector2.ZERO
		_tile = Vector2.ONE
	elif _plain:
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
	if not _soft:
		walk.append(p)
	if st == _ghost:
		return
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

## A box of `size` centred on xf's origin. Cloth and leather come out stuffed.
func box(m: Material, xf: Transform3D, size: Vector3) -> void:
	var st := _tool(m)
	var thin := size[size.min_axis_index()]
	if m and _plain and int(_what.x) % 16 in [Surfaces.FABRIC, Surfaces.LEATHER] and thin >= 0.035 and thin < 1.0 and not m.resource_name.contains("Panel"):
		box(null, xf, size)
		rbox(m, xf, size, minf(thin * 0.42, 0.045))
		return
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
		walk.append(xf * Vector3((0.5 - k[0]) * w, (0.5 - k[1]) * h, 0))

func solid(xf: Transform3D, size: Vector3) -> void:
	solids.append([xf, size])

func mesh() -> ArrayMesh:
	var im := ImporterMesh.new()
	for m: Material in tools:
		var st := tools[m] as SurfaceTool
		st.index()
		var arrays := st.commit_to_arrays()
		var flags := 0
		if arrays[Mesh.ARRAY_CUSTOM0] != null:
			flags = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, m, m.resource_name, flags)
	im.generate_lods(60.0, 25.0, [])
	return im.get_mesh()


## The navmesh is baked round this instead: the plain boxes and cylinders, and for what the
## smooth shapes make, boxes given no material (null) as big as it. So where zombies can walk
## doesn't hang on the curl of a chair's leg.
func mesh_to_walk() -> ArrayMesh:
	var am := ArrayMesh.new()
	if walk.is_empty():
		return am
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = walk
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return am


# --- Smooth shapes ---------------------------------------------------------------------------

const FLAT_OUT := Color(0, 0, 1000, 1000)   ## `face` of a corner nowhere near an edge

## A smooth sheet: rows of points (world), all the same length. It isn't in the mesh until
## flush(), and is shaded as one with whatever else is waiting that it touches. The grain
## runs along the rows, or `across` them. `wear` (rows of 0..1) is where it has rubbed thin,
## `skip` (row, column) leaves quads out.
func sheet(rows: Array, across := false, wear: Array = [], skip := Callable()) -> void:
	_waiting.append([rows, across, wear, skip, 0.0])


## Puts the waiting sheets in. They face away from `inside` (world); `both` gives them a
## back too (leaves).
func flush(m: Material, inside: Vector3, both := false) -> void:
	var st := _tool(m)
	var normals := {}
	_soft = true
	for s: Array in _waiting:
		var rows: Array = s[0]
		var facing := 0.0
		var mine := {}
		for r in rows.size() - 1:
			for c in rows[r].size() - 1:
				if s[3].is_valid() and s[3].call(r, c):
					continue
				var p: Array = [rows[r][c], rows[r][c + 1], rows[r + 1][c + 1], rows[r + 1][c]]
				for t in [[0, 1, 2], [0, 2, 3]]:
					var n: Vector3 = (p[t[1]] - p[t[0]]).cross(p[t[2]] - p[t[0]])
					facing += n.dot((p[t[0]] + p[t[1]] + p[t[2]]) / 3.0 - inside)
					for k in t:
						var key := Vector3i((p[k] * 5000.0).round())
						mine[key] = mine.get(key, Vector3.ZERO) + n
		var way: float = s[4]
		if way == 0.0:
			way = 1.0 if facing >= 0.0 else -1.0
		s[4] = way
		for key in mine:
			normals[key] = normals.get(key, Vector3.ZERO) + mine[key] * way
	var from := Vector2(_spin.randf(), _spin.randf()) * 7.0
	for s: Array in _waiting:
		var rows: Array = s[0]
		var way: float = s[4]
		var wide: int = rows[0].size()
		# How far along each corner is, measured on the sheet itself.
		var ups: Array = []
		var run := PackedFloat32Array()
		run.resize(wide)
		for r in rows.size():
			var along_row := PackedFloat32Array([0.0])
			for c in range(1, wide):
				along_row.append(along_row[c - 1] + rows[r][c].distance_to(rows[r][c - 1]))
			var half := along_row[wide - 1] * 0.5
			var line := PackedVector2Array()
			for c in wide:
				if r > 0:
					run[c] += rows[r][c].distance_to(rows[r - 1][c])
				line.append(Vector2(along_row[c] - half, run[c]))
			ups.append(line)
		for r in rows.size() - 1:
			for c in wide - 1:
				if s[3].is_valid() and s[3].call(r, c):
					continue
				for t in [[[r, c], [r, c + 1], [r + 1, c + 1]], [[r, c], [r + 1, c + 1], [r + 1, c]]]:
					var a: Vector3 = rows[t[0][0]][t[0][1]]
					if (rows[t[1][0]][t[1][1]] - a).cross(rows[t[2][0]][t[2][1]] - a).length_squared() < 1e-13:
						continue
					for back in ([1.0, -1.0] if both else [1.0]):
						var order: Array = [t[0], t[2], t[1]] if way * back > 0.0 else t
						for q: Array in order:
							var p: Vector3 = rows[q[0]][q[1]]
							var n: Vector3 = (normals[Vector3i((p * 5000.0).round())] as Vector3).normalized() * back
							if n == Vector3.ZERO:   # folded back on itself
								n = Vector3.UP
							var u: Vector3 = rows[q[0]][mini(q[1] + 1, wide - 1)] - rows[q[0]][maxi(q[1] - 1, 0)]
							var v: Vector3 = rows[mini(q[0] + 1, rows.size() - 1)][q[1]] - rows[maxi(q[0] - 1, 0)][q[1]]
							if u.length_squared() < 1e-9:
								u = n.cross(v)
							if v.length_squared() < 1e-9:
								v = n.cross(u)
							var at: Vector2 = ups[q[0]][q[1]]
							if s[1]:
								var w := u
								u = v
								v = w
								at = Vector2(at.y, at.x)
							u = u.slide(n).normalized()
							if u.length_squared() < 0.5:
								u = n.cross(Vector3.RIGHT if absf(n.x) < 0.7 else Vector3.UP).normalized()
							var face := FLAT_OUT
							if m is ShaderMaterial:
								var l := into * p
								face = Color(l.x, l.y, l.z, paint.a)
							elif s[2].size() > 0:
								face = Color(0, 0, lerpf(0.03, 0.0045, s[2][q[0]][q[1]]), 1000)
							var side := n.cross(u)
							_corner(st, p, n, u, side if side.dot(v) >= 0.0 else -side, from + at, face)
	_waiting.clear()
	_soft = false


## A box with its edges rounded off by `r`; `puff` swells its faces like a cushion's.
func rbox(m: Material, xf: Transform3D, size: Vector3, r: float, seg := 1, puff := 0.0, mid := 1, dent := Callable()) -> void:
	var h := size * 0.5
	r = minf(r, h[h.min_axis_index()] * 0.999)
	var core := h - Vector3.ONE * r
	# Where the lines across a face run, -1..1 and how far round the edge: [side of the core, angle].
	var lines: Array = []
	for i in seg:
		lines.append([-1.0, tan(PI * 0.25 * (1.0 - float(i) / seg))])
	for i in mid + 1:
		lines.append([lerpf(-1.0, 1.0, float(i) / mid), 0.0])
	for i in seg:
		lines.append([1.0, tan(PI * 0.25 * float(i + 1) / seg)])
	for axis in 3:
		var i := (axis + 1) % 3
		var j := (axis + 2) % 3
		if size[j] > size[i]:
			i = (axis + 2) % 3
			j = (axis + 1) % 3
		for sgn: float in [-1.0, 1.0]:
			var rows: Array = []
			var wear: Array = []
			for b: Array in lines:
				var row: Array = []
				var worn: Array = []
				for a: Array in lines:
					var c := Vector3.ZERO
					c[axis] = core[axis] * sgn
					c[i] = core[i] * a[0]
					c[j] = core[j] * b[0]
					var d := Vector3.ZERO
					d[axis] = sgn
					d[i] = a[1] * signf(a[0])
					d[j] = b[1] * signf(b[0])
					var p := c + d.normalized() * r
					if puff != 0.0:
						# Every face swells from its edges in, the ones on the sides least.
						var q := p / h
						var swell := Vector3((1 - q.y * q.y) * (1 - q.z * q.z), (1 - q.x * q.x) * (1 - q.z * q.z), (1 - q.x * q.x) * (1 - q.y * q.y))
						p[axis] += sgn * puff * pow(maxf(swell[axis], 0.0), 0.6) * minf(1.0, 1.6 * size[size.min_axis_index()] / maxf(size[axis], 0.001))
					if dent.is_valid():
						p = dent.call(p)
					row.append(xf * p)
					worn.append(clampf(maxf(a[1], b[1]), 0.0, 1.0))
				rows.append(row)
				wear.append(worn)
			sheet(rows, false, wear)
	flush(m, xf.origin)


## Something turned: `profile` is (radius, height), up the outside, over the top and (for a
## bowl) down the inside. A point given twice in a row makes a hard edge there.
func lathe(m: Material, xf: Transform3D, profile: Array, sides := 14, arc := TAU) -> void:
	var parts: Array = [[]]
	var widest := 0.0
	for i in profile.size():
		if i > 0 and (profile[i] as Vector2).is_equal_approx(profile[i - 1]):
			parts.append([])
		parts.back().append(profile[i])
		widest = maxf(widest, profile[i].x)
	var tall := absf(profile.back().y - profile[0].y) > widest * 2.0
	for part: Array in parts:
		if part.size() < 2:
			continue
		var rows: Array = []
		for p: Vector2 in part:
			var row: Array = []
			for i in sides + 1:
				var a := arc * (float(i % sides) / sides if arc == TAU else float(i) / sides)
				row.append(xf * Vector3(cos(a) * p.x, p.y, sin(a) * p.x))
			rows.append(row)
		_waiting.append([rows, tall, [], Callable(), -1.0])
		flush(m, xf.origin)


## A pipe, wire or cord along `path` (world), `r` thick (or one for each point).
func tube(m: Material, path: Array, r: Variant, sides := 6, closed := false) -> void:
	var rows: Array = []
	var n := path.size()
	var side := Vector3.ZERO
	for i in (n + 1 if closed else n):
		var k := i % n
		var ahead: Vector3 = path[(k + 1) % n] if closed or k < n - 1 else path[k]
		var behind: Vector3 = path[(k - 1 + n) % n] if closed or k > 0 else path[k]
		var d := (ahead - behind).normalized()
		if side == Vector3.ZERO:
			side = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		side = side.slide(d).normalized()
		if closed and i == n:
			rows.append(rows[0])
			break
		var up := side.cross(d)
		var row: Array = []
		var thick: float = r[k] if r is Array else r
		for j in sides + 1:
			var a := TAU * (j % sides) / sides
			row.append(path[k] + (side * cos(a) + up * sin(a)) * thick)
		rows.append(row)
	if not closed:   # its ends
		var cap := func(at: Vector3) -> Array:
			var row: Array = []
			for j in sides + 1:
				row.append(at)
			return row
		rows.push_front(cap.call(path[0]))
		rows.append(cap.call(path[n - 1]))
	# side, up, d are right-handed so: the rows' triangles face the way (side x ... ) says.
	var c: Vector3 = path[0]
	var p0: Vector3 = rows[1][0]
	var p1: Vector3 = rows[1][1]
	var q1: Vector3 = rows[2][1]
	var way := signf((p1 - p0).cross(q1 - p0).dot((p0 + p1) * 0.5 - c))
	_waiting.append([rows, true, [], Callable(), way])
	flush(m, c)


## A cushion: a swollen rounded box with a cord sewn round its edge, its middle pressed in
## where people sat (`sat`, m). Lies flat: size.y is how thick.
func cushion(m: Material, xf: Transform3D, size: Vector3, piping: Material = null, sat := 0.0, mid := 4) -> void:
	var r := size.y * 0.42
	var h := size * 0.5
	var dent := func(p: Vector3) -> Vector3:
		if p.y > 0.0:
			var q := Vector2(p.x / h.x, p.z / h.z)
			p.y -= sat * exp(-q.length_squared() * 3.0) * p.y / h.y
		return p
	rbox(m, xf, size, r, 2, size.y * 0.16, mid, dent if sat > 0.0 else Callable())
	if piping:
		var path: Array = []
		var k := minf(0.05, minf(h.x, h.z) * 0.3)
		for c in [[1, 1, 0.0], [-1, 1, 1.0], [-1, -1, 2.0], [1, -1, 3.0]]:
			for i in 3:
				var a: float = (c[2] + i * 0.5) * PI * 0.5
				path.append(xf * Vector3(c[0] * (h.x - k) + cos(a) * k, h.y * 0.62, c[1] * (h.z - k) + sin(a) * k))
		tube(piping, path, 0.0065, 5, true)


## Buttoned padding on a frame's -z side, `w` x `h` round its origin: nx x ny diamonds, `deep`.
func tufted(m: Material, xf: Transform3D, w: float, h: float, nx: int, ny: int, deep := 0.045, button: Material = null, fine := 5) -> void:
	var rows: Array = []
	var nu := nx * fine
	var nv := ny * fine
	for r in nv + 1:
		var row: Array = []
		for c in nu + 1:
			var u := float(c) / fine
			var v := float(r) / fine
			var fold := absf(sin(PI * (u + v) * 0.5)) * absf(sin(PI * (u - v) * 0.5))
			var edge := minf(minf(float(c), float(nu - c)) / nu * w, minf(float(r), float(nv - r)) / nv * h)
			var rim := smoothstep(0.0, 0.05, edge)
			row.append(xf * Vector3((float(c) / nu - 0.5) * w, (float(r) / nv - 0.5) * h, -(0.012 + deep * pow(maxf(fold, 0.0), 0.45)) * sqrt(rim)))
		rows.append(row)
	sheet(rows)
	flush(m, xf * Vector3(0, 0, 1.0))
	if button:
		for r in range(1, ny):
			for c in range(1, nx):
				if (r + c) % 2 == 0:
					var at := Vector3((float(c) / nx - 0.5) * w, (float(r) / ny - 0.5) * h, -0.012)
					lathe(button, xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at), [Vector2(0.013, 0), Vector2(0.011, 0.008), Vector2(0, 0.011)], 8)


## A leaf or frond's blade: from `at` out along `dir`, `long` and `wide`, drooping by `droop`,
## folded a little along its middle.
func blade(m: Material, at: Vector3, dir: Vector3, long: float, wide: float, droop: float, n := 4) -> void:
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
	var left: Array = []
	var middle: Array = []
	var right: Array = []
	for i in n + 1:
		var t := float(i) / n
		var p := at + dir * long * t * (1.0 - 0.25 * droop * t) + Vector3.DOWN * droop * long * t * t * 0.7
		var w := wide * 0.5 * sin(PI * minf(0.12 + t * 0.88, 1.0)) if n > 1 else 0.0
		if n > 1:
			w = wide * 0.5 * pow(sin(PI * (0.06 + 0.94 * t) ** 0.8), 0.8) if t < 1.0 else 0.0
		var up := side.cross(dir) * w * 0.35
		left.append(p - side * w + up)
		middle.append(p)
		right.append(p + side * w + up)
	sheet([left, middle, right])
	flush(m, at + Vector3.DOWN * 100.0, true)
