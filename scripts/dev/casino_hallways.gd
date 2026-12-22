extends "res://scripts/dev/casino_overhaul.gd"
## The hallways between the casino's rooms, run by build_casino_map.gd last (with
## its own random numbers, so the rooms build the same without it).
##
## The builder's SHIFT moves the rooms apart; each hall here fills the gap between
## two or three doorways (DOORS there). A hall is a few rectangles: floors, walls
## and ceilings come from their outline, so bends and alcoves only need another
## rectangle, and a wall is left out wherever a doorway stands on it.
##
## Coordinates are the world's (x east, y north, z up), not the plan's. Dressing
## uses the hall's own: `a` metres along it from its first doorway, `s` metres to
## the right of its middle (see A()). Furniture stays against the walls: at least
## 2 m is clear everywhere (hallways_check.gd walks them).

const T := 0.3            ## wall thickness
const LIGHT := 1.7        ## every hall lamp, brighter or dimmer together

## name: rectangles [x0, y0, x1, y1], ceiling height, style, doorways it joins
## [room, index of the doorway among that room's], start, direction.
const HALLS := {
	# Parking to the lobby: the casino's front door.
	"Arrivals": {"rects": [[-2.35, -21.0, 2.35, -13.0]], "h": 3.7, "joins": ["Garage", "Lobby"], "walk": [Vector2(0, -23.0), Vector2(0, -11.4)]},
	# Lobby to the main floor: tall and wide, the grand way in.
	"Gallery": {"rects": [[-3.7, 8.0, 3.7, 17.0]], "h": 4.8, "joins": ["Lobby", "Main"], "walk": [Vector2(2.6, 6.4), Vector2(1.2, 19.0)]},
	"BuffetHall": {"rects": [[-19.0, -3.85, -12.0, 0.35]], "h": 3.6, "joins": ["Lobby", "Buffet"], "walk": [Vector2(-10.6, -1.75), Vector2(-20.8, -1.75)]},
	# A checkpoint, with the guard's alcove on its north side.
	"SecurityHall": {"rects": [[12.0, -3.65, 19.0, 0.15], [14.2, 0.15, 17.4, 1.4]], "h": 3.4, "joins": ["Lobby", "Security"], "walk": [Vector2(10.6, -1.75), Vector2(20.8, -1.75)]},
	"SlotsHall": {"rects": [[-27.0, 28.9, -18.0, 33.6]], "h": 3.7, "joins": ["Main", "Slots"], "walk": [Vector2(-16.2, 31.25), Vector2(-28.8, 31.25)]},
	"PitHall": {"rects": [[18.0, 28.9, 26.0, 33.6]], "h": 3.7, "joins": ["Main", "Pit"], "walk": [Vector2(16.2, 31.25), Vector2(27.8, 31.25)]},
	# Service corridors behind the scenes: three doors each, a bend on every way through.
	"ServiceWest": {"rects": [[-36.2, 8.0, -32.8, 10.4], [-44.5, 8.0, -41.7, 10.4], [-44.5, 10.4, -32.8, 13.8], [-41.65, 13.8, -37.85, 17.0]],
		"h": 3.3, "joins": ["Buffet", "Kitchen", "Slots"],
		"walk": [Vector2(-34.5, 6.4), Vector2(-34.5, 12.0), Vector2(-39.75, 12.0), Vector2(-39.75, 18.6)],
		"walk2": [Vector2(-43.1, 6.0), Vector2(-43.1, 12.0), Vector2(-39.75, 12.0), Vector2(-39.75, 18.6)]},
	"ServiceEast": {"rects": [[32.9, 8.0, 36.1, 10.2], [41.7, 8.0, 44.5, 10.2], [32.9, 10.2, 44.5, 13.4], [36.85, 13.4, 40.65, 17.0], [41.5, 13.4, 44.0, 14.5]],
		"h": 3.3, "joins": ["Security", "Offices", "Pit"],
		"walk": [Vector2(34.5, 6.0), Vector2(34.5, 11.6), Vector2(38.75, 11.6), Vector2(38.75, 18.0)],
		"walk2": [Vector2(43.1, 6.4), Vector2(43.1, 11.6), Vector2(38.75, 11.6), Vector2(38.75, 18.0)]},
	"KitchenPass": {"rects": [[-41.0, 1.15, -37.0, 4.35]], "h": 3.2, "joins": ["Buffet", "Kitchen"], "walk": [Vector2(-35.4, 2.75), Vector2(-42.6, 2.75)]},
	"OfficePass": {"rects": [[37.0, 1.15, 41.0, 4.35]], "h": 3.2, "joins": ["Security", "Offices"], "walk": [Vector2(35.4, 2.75), Vector2(42.6, 2.75)]},
}

var _name := ""
var _h := 3.6
var _org := Vector2.ZERO
var _dir := Vector2(0, 1)
var _hw := 2.0


func build() -> void:
	rng.seed = 5150
	b._in("Hallways")
	_lamps = Node3D.new()
	_lamps.name = "HallLamps"
	b._add(b._root, _lamps)
	_arrivals()
	_gallery()
	_buffet_hall()
	_security_hall()
	_slots_hall()
	_pit_hall()
	_service_west()
	_service_east()
	_kitchen_pass()
	_office_pass()
	_finish()


# --- Shell ------------------------------------------------------------------------------

## Starts a hall: its floor, walls and ceiling, then the frame A() works in.
func _hall(name: String, floor_m: Material, style: Dictionary, org: Vector2, dir: Vector2, hw: float) -> void:
	_name = name
	use("Hall" + name)
	var hall: Dictionary = HALLS[name]
	_h = hall["h"]
	_org = org
	_dir = dir
	_hw = hw
	var rects: Array = hall["rects"]
	for i in rects.size():
		var r: Array = rects[i]
		b._box("HallFloor%s" % name, r[0], r[1], -0.5, r[2], r[3], 0.0, floor_m)
		var g := 0.14   # the ceiling reaches over the walls
		var top := maxf(4.25, _h + 0.25)
		var cx: float = (r[0] + r[2]) * 0.5
		var cy: float = (r[1] + r[3]) * 0.5
		var size := Vector3(r[2] - r[0] + g * 2.0, top - _h, r[3] - r[1] + g * 2.0)
		box(_ceil, style["ceiling"], cx, cy, _h, size.x, size.z, size.y)
		_ceil.solid(X(cx, cy, _h + size.y * 0.5), size)
	var doors := _doors()
	var edges := _outline(rects)
	var wall: Material = b._pbr("painted_concrete")
	for e: Array in edges:
		var p0: Vector2 = e[0]
		var p1: Vector2 = e[1]
		var n: Vector2 = e[2]
		var d := (p1 - p0).normalized()
		var door := _door_on(e, doors)
		if door.size():
			if _h > 4.0:   # taller than the rooms' walls: close the end over them
				var q0 := p0 - n * 0.15
				var q1 := p1 + n * 0.15
				b._box("HallEnd%s" % name, minf(q0.x, q1.x), minf(q0.y, q1.y), 4.0, maxf(q0.x, q1.x), maxf(q0.y, q1.y), _h + 0.1, wall)
				var ef := _face_frame((p0 + p1) * 0.5 + n * 0.15, n)
				_strip(ef, style["upper"], 0.0, p0.distance_to(p1), 4.0, _h, 0.012)
				_strip(ef, crown_c(), 0.0, p0.distance_to(p1), _h - 0.25, _h, 0.1)
				_strip(ef, gold(), 0.0, p0.distance_to(p1), _h - 0.29, _h - 0.25, 0.06)
			continue
		var from := p0
		var to := p1
		var t0 := p0    # where the trim starts and ends
		var t1 := p1
		for k in 2:
			var p: Vector2 = [p0, p1][k]
			var away: Vector2 = -d if k == 0 else d
			var inset := 0.0
			var grow := 0.0
			for o: Array in edges:
				var od := _door_on(o, doors)
				if od.size() and _on_segment(p, o[0], o[1]):
					inset = 0.22 if od[5] == "staff" else 0.51   # up to the door frame
			if inset == 0.0:
				grow = -0.05 if _inside(rects, p + away * 0.05 + n * 0.05) else T
			if k == 0:
				from = p + away * maxf(grow, 0.0)
				t0 = p - away * inset + away * maxf(-grow, 0.0)
			else:
				to = p + away * maxf(grow, 0.0)
				t1 = p - away * inset + away * maxf(-grow, 0.0)
		var out := to - n * T
		b._box("HallWall%s" % name, minf(from.x, out.x), minf(from.y, out.y), -0.5, maxf(from.x, out.x), maxf(from.y, out.y), _h + 0.05, wall)
		_dress_wall(style, _face_frame((t0 + t1) * 0.5, n), t0.distance_to(t1))


## The doorways this hall joins, in world coordinates: DOORS entries with x and y moved.
func _doors() -> Array:
	var out := []
	for d: Array in b.DOORS:
		if d[0] in HALLS[_name]["joins"]:
			var w := d.duplicate()
			var s: Vector2 = b.SHIFT.get(d[0], Vector2.ZERO)
			w[1] += s.x
			w[2] += s.y
			out.append(w)
	return out


func _door_on(e: Array, doors: Array) -> Array:
	for d: Array in doors:
		if (absf(e[2].y) > 0.5) == d[3] and _on_segment(Vector2(d[1], d[2]), e[0], e[1]):
			return d
	return []


func _on_segment(p: Vector2, p0: Vector2, p1: Vector2) -> bool:
	return Geometry2D.get_closest_point_to_segment(p, p0, p1).distance_to(p) < 0.01


func _inside(rects: Array, p: Vector2) -> bool:
	for r: Array in rects:
		if p.x > r[0] and p.x < r[2] and p.y > r[1] and p.y < r[3]:
			return true
	return false


## The outline of a union of rectangles: [from, to, normal pointing in] for each side.
func _outline(rects: Array) -> Array:
	var cuts := [[], []]
	for r: Array in rects:
		for i in 4:
			if not cuts[i % 2].has(r[i]):
				cuts[i % 2].append(r[i])
	cuts[0].sort()
	cuts[1].sort()
	var out := []
	for axis in 2:   # lines at each x, then at each y
		var along: Array = cuts[1 - axis]
		for line: float in cuts[axis]:
			var open: Array = []   # the side being drawn: from, to, sign
			for i in along.size() - 1:
				var mid: float = (along[i] + along[i + 1]) * 0.5
				var lo := _inside(rects, Vector2(line - 0.01, mid) if axis == 0 else Vector2(mid, line - 0.01))
				var hi := _inside(rects, Vector2(line + 0.01, mid) if axis == 0 else Vector2(mid, line + 0.01))
				var sgn := 0.0 if lo == hi else (1.0 if hi else -1.0)
				if open.size() and open[2] == sgn:
					open[1] = along[i + 1]
				else:
					if open.size() and open[2] != 0.0:
						out.append(_side(axis, line, open))
					open = [along[i], along[i + 1], sgn]
			if open.size() and open[2] != 0.0:
				out.append(_side(axis, line, open))
	return out


func _side(axis: int, line: float, s: Array) -> Array:
	if axis == 0:
		return [Vector2(line, s[0]), Vector2(line, s[1]), Vector2(s[2], 0)]
	return [Vector2(s[0], line), Vector2(s[1], line), Vector2(0, s[2])]


func _face_frame(p: Vector2, n: Vector2, z := 0.0) -> Transform3D:
	return X(p.x, p.y, z, face(0, 0, n.x, n.y))


# --- The hall's own coordinates --------------------------------------------------------------

func A(a: float, s: float) -> Vector2:
	return _org + _dir * a + Vector2(_dir.y, -_dir.x) * s


func _yaw() -> float:
	return face(0, 0, _dir.x, _dir.y)


## Frame on the floor at (a, s), its -z along the hall, turned by `yaw`.
func F(a: float, s: float, z := 0.0, yaw := 0.0) -> Transform3D:
	var p := A(a, s)
	return X(p.x, p.y, z, _yaw() + yaw)


## Frame on a wall (side +1: right, -1: left), its -z into the hall.
func W(a: float, side: float, z := 0.0, hw := -1.0) -> Transform3D:
	return F(a, side * (hw if hw > 0.0 else _hw), z, side * PI * 0.5)


func wall_painting(a: float, side: float, z: float, w: float, h: float, hue: Color, tilt := 0.0) -> void:
	var p := A(a, side * (_hw - 0.03))
	painting(p.x, p.y, z, _yaw() + side * PI * 0.5, w, h, hue, tilt)


## A sign on a wall, reading from inside the hall.
func wall_label(text: String, a: float, side: float, z: float, color: Color, size := 64, off := 0.05) -> void:
	var p := A(a, side * (_hw - off))
	label(text, p.x, p.y, z, _yaw() - side * PI * 0.5, color, size)


func hall_lamp(a: float, s: float, z: float, color: Color, energy: float, reach: float, group := "") -> void:
	var p := A(a, s)
	lamp("%sLamp" % _name, p.x, p.y, z, color, energy * LIGHT, reach, group)


# --- Styles ------------------------------------------------------------------------------------

func style(room: String, upper: Color, ceiling: Material = null) -> Dictionary:
	return {"kind": "panel", "panel": panel_c(room), "ceiling": ceiling if ceiling else M("HallCeiling", Color(0.21, 0.17, 0.14), 0.9, 0.0, true),
			"upper": M("HallUpper" + room, upper, 0.85, 0.0, true)}


func staff_style(lower: Color, upper: Color, tiled := false) -> Dictionary:
	return {"kind": "staff", "ceiling": M("OvTileCeil", Color(0.55, 0.55, 0.52), 0.9, 0.0, true), "tiled": tiled,
			"panel": M("HallLower%s" % lower.to_html(false), lower, 0.3 if tiled else 0.7, 0.0, true),
			"upper": M("HallUpper%s" % upper.to_html(false), upper, 0.85, 0.0, true)}


## The trim on one wall, `length` long, `f` at its middle on the floor.
func _dress_wall(st: Dictionary, f: Transform3D, length: float) -> void:
	if length < 0.15:
		return
	var hw := length * 0.5
	if st["kind"] == "staff":
		_strip(f, st["upper"], 0.0, length, 1.3, _h, 0.012)
		_strip(f, st["panel"], 0.0, length, 0.12, 1.3, 0.016)
		_strip(f, M("OvKick", Color(0.16, 0.17, 0.17), 0.6), 0.0, length, 0.0, 0.14, 0.025)
		if st["tiled"]:   # grout lines
			var grout := M("HallGrout", Color(0.42, 0.42, 0.38), 0.9)
			for i in 5:
				_strip(f, grout, 0.0, length, 0.32 + i * 0.2, 0.328 + i * 0.2, 0.0175)
			var n := int(length / 0.4)
			for i in range(1, n):
				_strip(f, grout, -hw + i * length / n, 0.008, 0.14, 1.3, 0.0175)
		# A bumper rail for the trolleys, scuffed along the bottom of it.
		_strip(f, M("OvRailGrey", Color(0.3, 0.34, 0.32), 0.5), 0.0, length, 0.86, 1.0, 0.045)
		_strip(f, steel(), 0.0, length, 1.29, 1.32, 0.03)
		return
	_strip(f, st["upper"], 0.0, length, 1.2, _h, 0.012)
	_strip(f, base_c(), 0.0, length, 0.0, 0.2, 0.045)
	_strip(f, st["panel"], 0.0, length, 0.2, 1.15, 0.025)
	_strip(f, brass(), 0.0, length, 1.15, 1.22, 0.06)
	_strip(f, crown_c(), 0.0, length, _h - 0.25, _h, 0.09)
	_strip(f, gold(), 0.0, length, _h - 0.29, _h - 0.25, 0.055)
	# Bays: raised panels below, a gilt moulding above, pilasters between.
	var n := _bays(length)
	var w := length / n
	for i in n:
		var a := -hw + (i + 0.5) * w
		for e in [-1.0, 1.0]:
			_strip(f, st["panel"], a + e * w * 0.235, w * 0.43 - 0.12, 0.32, 1.03, 0.042)
		if w > 1.4:
			var fw := w - 0.75
			var z1 := _h - 0.5
			for e in [-1.0, 1.0]:
				_strip(f, gold(), a + e * fw * 0.5, 0.035, 1.42, z1, 0.03)
			_strip(f, gold(), a, fw + 0.035, 1.42, 1.455, 0.03)
			_strip(f, gold(), a, fw + 0.035, z1 - 0.035, z1, 0.03)
		if i > 0:
			_pilaster(f, st["panel"], a - w * 0.5, rng.randf() > 0.2)


func _bays(length: float) -> int:
	return maxi(1, int(round(length / 2.35)))


## A pilaster with a sconce on it.
func _pilaster(f: Transform3D, panel: Material, a: float, on: bool) -> void:
	_strip(f, panel, a, 0.42, 0.0, _h, 0.12)
	_strip(f, base_c(), a, 0.5, 0.0, 0.32, 0.15)
	_strip(f, gold(), a, 0.52, _h - 0.52, _h - 0.3, 0.16)
	lbox(_furn, brass(), f, Vector3(a, 2.3, -0.14), Vector3(0.14, 0.28, 0.04))
	lbox(_furn, brass(), f, Vector3(a, 2.35, -0.22), Vector3(0.03, 0.03, 0.15))
	lbox(_items, bulb(on), f, Vector3(a, 2.42, -0.28), Vector3(0.07, 0.12, 0.07))
	lbox(_items, (M("OvShadeOn", Color(0.9, 0.75, 0.55), 0.6, 0.6) if on else M("OvShadeOff", Color(0.9, 0.75, 0.55), 0.6)), f, Vector3(a, 2.5, -0.28), Vector3(0.16, 0.14, 0.16))


## Beams across a straight hall's ceiling over the pilasters, one along each side.
func _coffers(length: float, beam: Material) -> void:
	var n := _bays(length - 1.02)
	for i in range(0, n + 1):
		var a := 0.51 + i * (length - 1.02) / n
		var f := F(a, 0.0, _h)
		lbox(_ceil, beam, f, Vector3(0, -0.11, 0), Vector3(_hw * 2.0, 0.22, 0.3))
		lbox(_ceil, gold(), f, Vector3(0, -0.23, 0), Vector3(_hw * 2.0, 0.02, 0.08))
	for s in [-1.0, 1.0]:
		lbox(_ceil, beam, F(length * 0.5, s * _hw * 0.45, _h), Vector3(0, -0.08, 0), Vector3(0.2, 0.16, length))


## A dropped ceiling: the grid over every rectangle, fluorescent panels at `lights`
## ([x, y, on, turned along y?]), tiles missing at `holes`.
func _tile_ceiling(lights: Array, holes: Array) -> void:
	var grid := M("OvTBar", Color(0.75, 0.75, 0.73), 0.5)
	for r: Array in HALLS[_name]["rects"]:
		var gx := ceilf(r[0] / 0.6) * 0.6
		while gx < r[2]:
			box(_ceil, grid, gx, (r[1] + r[3]) * 0.5, _h - 0.015, 0.03, r[3] - r[1], 0.015)
			gx += 1.2
		var gy := ceilf(r[1] / 0.6) * 0.6
		while gy < r[3]:
			box(_ceil, grid, (r[0] + r[2]) * 0.5, gy, _h - 0.016, r[2] - r[0], 0.03, 0.016)
			gy += 0.6
	for l: Array in lights:
		var m: Material = M("OvPanelLight", Color(0.9, 0.97, 1.0), 0.3, 1.6) if l[2] else M("OvPanelDead", Color(0.45, 0.47, 0.48), 0.4)
		box(_items, m, l[0], l[1], _h - 0.03, 0.55 if l[3] else 1.15, 1.15 if l[3] else 0.55, 0.02)
	for h: Array in holes:
		box(_ceil, M("OvHole", Color(0.01, 0.01, 0.01), 1.0), h[0], h[1], _h - 0.02, 1.14, 0.57, 0.004)
		cyl(_items, black(), h[0] - 0.3, h[1], _h - 0.7, 0.008, 0.7, 4)
		cyl(_items, M("HallWireRed", Color(0.4, 0.05, 0.05), 0.6), h[0] - 0.24, h[1] + 0.05, _h - 0.45, 0.008, 0.45, 4)
		# The tile that was there, in pieces on the floor.
		for i in 5:
			box(_floor, M("OvTileCeil", Color(0.55, 0.55, 0.52), 0.9, 0.0, true), h[0] + rng.randf_range(-0.5, 0.5), h[1] + rng.randf_range(-0.4, 0.4), 0.0,
					rng.randf_range(0.1, 0.4), rng.randf_range(0.1, 0.3), 0.015, rng.randf() * TAU)


# --- Floors, doors, signs ---------------------------------------------------------------------------

## A runner down the hall with gilt edges, worn and torn.
func hall_runner(a0: float, a1: float, w: float, color: Color, s := 0.0) -> void:
	var m := M("HallRunner%s" % color.to_html(false), color, 0.95, 0.0, true)
	var f := F((a0 + a1) * 0.5, s)
	lbox(_items, m, f, Vector3(0, 0.004, 0), Vector3(w, 0.008, a1 - a0))
	for e in [-1.0, 1.0]:
		lbox(_items, M("OvRunnerGold", Color(0.65, 0.5, 0.2), 0.7, 0.0, true), f, Vector3(e * (w * 0.5 - 0.12), 0.005, 0), Vector3(0.08, 0.01, a1 - a0))
	for i in int((a1 - a0) / 2.0):
		var t := F(rng.randf_range(a0 + 0.4, a1 - 0.4), s + rng.randf_range(-w * 0.35, w * 0.35), 0.0, rng.randf() * TAU)
		lbox(_items, M("OvTorn", Color(0.12, 0.08, 0.06), 1.0), t, Vector3(0, 0.0055, 0), Vector3(rng.randf_range(0.2, 0.6), 0.011, rng.randf_range(0.1, 0.3)))


## A stone border along both walls, a brass line inside it.
func _border(length: float, w: float, m: Material) -> void:
	for e in [-1.0, 1.0]:
		var f := F(length * 0.5, e * (_hw - w * 0.5))
		lbox(_items, m, f, Vector3(0, 0.003, 0), Vector3(w, 0.006, length - 1.4))
		lbox(_items, brass(), f, Vector3(-e * w * 0.5, 0.004, 0), Vector3(0.03, 0.008, length - 1.4))


## A door leaf standing open against a wall: hinged at `a`, reaching along the hall
## (back along it if `back`), `ajar` radians off the wall. Kinds: "glass", "wood", "steel".
func leaf(a: float, side: float, w: float, h: float, kind: String, ajar := 0.06, back := false) -> void:
	var turn := side * ajar * (-1.0 if back else 1.0) + (PI if back else 0.0)
	var f := F(a, side * (_hw - 0.13), 0.0, turn).translated_local(Vector3(0, 0.02, -w * 0.5))
	_leaf(f, w, h, kind)
	_furn.solid(f.translated_local(Vector3(0, h * 0.5, 0)), Vector3(0.07, h, w))


func _leaf(f: Transform3D, w: float, h: float, kind: String) -> void:
	var frame: Material = {"glass": brass(), "wood": M("OvWalnut", Color(0.22, 0.12, 0.065), 0.45, 0.0, true),
			"steel": M("DoorSteel", Color(0.32, 0.35, 0.34), 0.5, 0.0, true)}[kind]
	if kind == "glass":
		for e in [-1.0, 1.0]:
			lbox(_furn, frame, f, Vector3(0, h * 0.5, e * (w * 0.5 - 0.05)), Vector3(0.05, h, 0.1))
		for z in [0.12, 1.05, h - 0.06]:
			lbox(_furn, frame, f, Vector3(0, z, 0), Vector3(0.05, 0.24 if z < 0.2 else 0.1, w - 0.1))
		lbox(_items, glass(), f, Vector3(0, 0.62, 0), Vector3(0.015, 0.78, w - 0.2))
		lbox(_items, glass(), f, Vector3(0, (h + 1.0) * 0.5, 0), Vector3(0.015, h - 1.2, w - 0.2))
	else:
		lbox(_furn, frame, f, Vector3(0, h * 0.5, 0), Vector3(0.05, h, w))
		lbox(_furn, steel() if kind == "steel" else brass(), f, Vector3(0, 0.16, 0), Vector3(0.056, 0.28, w - 0.12))
		if kind == "wood":
			for z in [0.72, h - 0.95]:
				var ph := 0.62 if z < 1.0 else h - 2.0
				for e in [-1.0, 1.0]:
					lbox(_furn, M("OvWalnutLight", Color(0.3, 0.17, 0.09), 0.45, 0.0, true), f, Vector3(0, z, e * w * 0.23), Vector3(0.066, ph, w * 0.36))
		else:
			lbox(_furn, black(), f, Vector3(0, 1.6, -w * 0.22), Vector3(0.056, 0.5, 0.26))
			lbox(_items, glass(), f, Vector3(0, 1.6, -w * 0.22), Vector3(0.06, 0.44, 0.2))
	for e in [-1.0, 1.0]:   # pulls, both faces
		lbox(_furn, brass() if kind != "steel" else chrome(), f, Vector3(e * 0.065, 1.15, -w * 0.5 + 0.16), Vector3(0.03, 0.45, 0.03))


## A lit sign across the hall, tight under the ceiling so it never hangs in front of
## the neon over the doorways (which ends at 3.34 m), from however far back you look:
## `ahead` reads walking on, `behind` walking back.
func hanging_sign(a: float, ahead: String, behind: String, c_ahead: Color, c_behind: Color, w := 2.2, z := -1.0) -> void:
	var low := 3.37
	var top := _h if z < 0.0 else z + 0.17
	if z > 0.0:
		low = z - 0.17
	var tall := top - low
	z = (top + low) * 0.5
	var f := F(a, 0.0, z)
	lbox(_furn, M("HallSignBack", Color(0.05, 0.04, 0.04), 0.5), f, Vector3.ZERO, Vector3(w, tall, 0.12))
	for e in [-1.0, 1.0]:
		lbox(_furn, brass(), f, Vector3(0, e * (tall * 0.5 - 0.012), 0), Vector3(w + 0.06, 0.03, 0.15))
		lbox(_furn, brass(), f, Vector3(e * (w * 0.5 + 0.015), 0, 0), Vector3(0.03, tall, 0.15))
		if top < _h:
			lbox(_furn, black(), f, Vector3(e * w * 0.4, (_h - z + tall * 0.5) * 0.5, 0), Vector3(0.02, _h - z - tall * 0.5, 0.02))
	var p := A(a - 0.065, 0.0)
	label(ahead, p.x, p.y, z, _yaw(), c_ahead, 48)
	p = A(a + 0.065, 0.0)
	label(behind, p.x, p.y, z, _yaw() + PI, c_behind, 48)


## A brass bowl light flush with the ceiling: nothing to hang in front of a sign.
func ceiling_light(a: float, on := true) -> void:
	var p := A(a, 0.0)
	cyl(_furn, brass(), p.x, p.y, _h - 0.05, 0.34, 0.05, 18)
	cyl(_items, M("HallBowl", Color(1.0, 0.8, 0.52), 0.4, 1.7) if on else bulb(false), p.x, p.y, _h - 0.17, 0.12, 0.12, 18, 0.29)
	cyl(_furn, brass(), p.x, p.y, _h - 0.2, 0.03, 0.03, 8)


# --- Furniture ---------------------------------------------------------------------------------------

func bench(a: float, side: float, w: float, seat: Material) -> void:
	var f := W(a, side)
	lbox(_furn, seat, f, Vector3(0, 0.42, -0.31), Vector3(w, 0.12, 0.46))
	lbox(_furn, dark_wood(), f, Vector3(0, 0.33, -0.31), Vector3(w + 0.04, 0.06, 0.5))
	for e in [-1.0, 1.0]:
		lbox(_furn, dark_wood(), f, Vector3(e * (w * 0.5 - 0.08), 0.15, -0.31), Vector3(0.08, 0.3, 0.42))
	for i in int(w / 0.3):
		lbox(_furn, brass(), f, Vector3(-w * 0.5 + 0.15 + i * 0.3, 0.42, -0.542), Vector3(0.02, 0.02, 0.01))
	_furn.solid(f.translated_local(Vector3(0, 0.24, -0.3)), Vector3(w, 0.48, 0.5))


## A console table with a vase of dead flowers, or a lamp.
func console(a: float, side: float, w: float, with_lamp: bool) -> void:
	var f := W(a, side)
	lbox(_furn, marble(), f, Vector3(0, 0.84, -0.25), Vector3(w, 0.04, 0.38))
	lbox(_furn, dark_wood(), f, Vector3(0, 0.76, -0.25), Vector3(w - 0.08, 0.12, 0.32))
	for e in [-1.0, 1.0]:
		lbox(_furn, dark_wood(), f, Vector3(e * (w * 0.5 - 0.09), 0.35, -0.37), Vector3(0.06, 0.7, 0.06))
		lbox(_furn, dark_wood(), f, Vector3(e * (w * 0.5 - 0.09), 0.35, -0.12), Vector3(0.06, 0.7, 0.06))
	lbox(_furn, dark_wood(), f, Vector3(0, 0.12, -0.25), Vector3(w - 0.12, 0.03, 0.28))
	_furn.solid(f.translated_local(Vector3(0, 0.43, -0.23)), Vector3(w, 0.86, 0.42))
	if with_lamp:
		var lf := f.translated_local(Vector3(w * 0.25, 0.86, -0.25))
		_items.cyl(brass(), lf, 0.09, 0.03, 0.05, 10)
		_items.cyl(brass(), lf, 0.018, 0.018, 0.3, 6)
		_items.cyl(M("OvShadeOn", Color(0.9, 0.75, 0.55), 0.6, 0.6), lf.translated_local(Vector3(0, 0.28, 0)), 0.15, 0.09, 0.2, 12)
	else:
		var vf := f.translated_local(Vector3(0, 0.86, -0.25))
		_items.cyl(M("HallVase", Color(0.12, 0.2, 0.32), 0.2), vf, 0.06, 0.11, 0.2, 12)
		_items.cyl(M("HallVase", Color(0.12, 0.2, 0.32), 0.2), vf.translated_local(Vector3(0, 0.2, 0)), 0.11, 0.05, 0.1, 12)
		for i in 9:
			var stem := vf.translated_local(Vector3(0, 0.28, 0)) * Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(0.2, 0.8)), Vector3.ZERO)
			var l := rng.randf_range(0.2, 0.34)
			_items.box(M("HallStem", Color(0.2, 0.17, 0.08), 0.9), stem.translated_local(Vector3(0, l * 0.5, 0)), Vector3(0.008, l, 0.008))
			_items.box(M("HallBloom", Color(0.3, 0.07, 0.06), 0.95), stem.translated_local(Vector3(0, l, 0)), Vector3(0.05, 0.05, 0.05))


func hall_plant(a: float, side: float, h := 1.5) -> void:
	var p := A(a, side * (_hw - 0.42))
	plant(p.x, p.y, 0.0, h)


## A plant knocked over: the pot on its side, soil spilled.
func fallen_plant(a: float, s: float, yaw: float) -> void:
	var f := F(a, s, 0.27, yaw) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	_floor.cyl(M("Pot", Color(0.45, 0.25, 0.15), 0.8, 0.0, true), f, 0.24, 0.3, 0.45, 12)
	_floor.cyl(M("Stem", Color(0.25, 0.18, 0.1), 0.8), f.translated_local(Vector3(0, 0.4, 0)), 0.03, 0.03, 0.9, 6)
	for i in 7:
		var lf := f.translated_local(Vector3(0, rng.randf_range(0.8, 1.3), 0)) * Transform3D(Basis(Vector3.UP, TAU * i / 7.0) * Basis(Vector3.RIGHT, 0.7), Vector3.ZERO)
		_floor.box(M("Leaf", Color(0.12, 0.3, 0.1), 0.7), lf.translated_local(Vector3(0, 0, -0.18)), Vector3(0.12, 0.02, 0.38))
	for i in 9:
		var g := f.translated_local(Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.4, 0.9), 0)).origin
		_floor.cyl(M("Soil", Color(0.12, 0.08, 0.05), 1.0), Transform3D(Basis(), Vector3(g.x, 0.0, g.z)), rng.randf_range(0.06, 0.18), 0.03, 0.02, 8)


## A service trolley: two decks, a push bar, `kind` "food" or "linen".
func trolley(a: float, side: float, kind: String, yaw := 0.0) -> void:
	var f := W(a, side) * Transform3D(Basis(Vector3.UP, yaw), Vector3(0, 0, -0.34))
	for z in [0.25, 0.82]:
		lbox(_furn, steel(), f, Vector3(0, z, 0), Vector3(1.0, 0.04, 0.5))
	for ex in [-1.0, 1.0]:
		for ez in [-1.0, 1.0]:
			lbox(_furn, chrome(), f, Vector3(ex * 0.47, 0.48, ez * 0.22), Vector3(0.03, 0.8, 0.03))
			lbox(_furn, black(), f, Vector3(ex * 0.44, 0.05, ez * 0.2), Vector3(0.04, 0.1, 0.1))
	lbox(_furn, chrome(), f, Vector3(0.52, 0.98, 0), Vector3(0.03, 0.03, 0.48))
	_furn.solid(f.translated_local(Vector3(0, 0.45, 0)), Vector3(1.08, 0.9, 0.52))
	if kind == "linen":
		for i in 5:
			lbox(_items, M("HallLinen%d" % (i % 2), [Color(0.8, 0.79, 0.74), Color(0.62, 0.58, 0.5)][i % 2], 0.95), f, Vector3(-0.2, 0.88 + i * 0.07, 0), Vector3(0.44, 0.065, 0.38))
		lbox(_items, M("HallLinen0", Color(0.8, 0.79, 0.74), 0.95), f, Vector3(0.05, 0.4, 0), Vector3(0.8, 0.26, 0.4))
		return
	for i in 4:
		var pf := f.translated_local(Vector3(-0.36 + i * 0.22, 0.84, -0.08 + (i % 2) * 0.18))
		_items.cyl(ceramic(), pf, 0.1, 0.1, 0.015, 12)
		if i % 2 == 0:
			_items.cyl(chrome(), pf.translated_local(Vector3(0, 0.015, 0)), 0.095, 0.03, 0.09, 12)   # a cloche
		else:
			_items.cyl(food(i), pf.translated_local(Vector3(0, 0.015, 0)), 0.06, 0.03, 0.03, 8)
	for i in 3:
		_items.cyl(bottle(i), f.translated_local(Vector3(0.36, 0.84, -0.12 + i * 0.11)), 0.035, 0.03, 0.24, 8)


func _crate_stack(a: float, side: float) -> void:
	var crate := M("Crate", Color(0.5, 0.38, 0.22), 0.8, 0.0, true)
	var f := W(a, side)
	for c in [[-0.3, 0.0, 0.05], [0.3, 0.0, -0.06], [0.02, 0.45, 0.2]]:
		var cf := f * Transform3D(Basis(Vector3.UP, c[2]), Vector3(c[0], c[1] + 0.225, -0.31))
		_furn.box(crate, cf, Vector3(0.55, 0.45, 0.45))
		for e in [-1.0, 1.0]:
			_furn.box(dark_wood(), cf.translated_local(Vector3(0, e * 0.15, -0.226)), Vector3(0.56, 0.05, 0.01))
	_furn.solid(f.translated_local(Vector3(0, 0.45, -0.3)), Vector3(1.2, 0.9, 0.55))


func _bucket_and_mop(a: float, side: float) -> void:
	var f := W(a, side).translated_local(Vector3(0, 0, -0.3))
	_furn.cyl(M("Mop", Color(0.85, 0.7, 0.1), 0.5), f, 0.18, 0.21, 0.34, 10)
	var mf := f * Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.0, 0.1, -0.06))
	_furn.cyl(wood(), mf, 0.014, 0.014, 1.5, 6)
	_furn.solid(f.translated_local(Vector3(0, 0.3, 0)), Vector3(0.42, 0.6, 0.42))
	_floor.cyl(M("Puddle", Color(0.03, 0.035, 0.04), 0.04), f.translated_local(Vector3(0.3, 0.001, -0.35)), 0.45, 0.45, 0.004, 14)


## Pipes along a wall just under the ceiling, brackets every metre and a half.
func _pipes(p0: Vector2, p1: Vector2, n: Vector2) -> void:
	var mid := (p0 + p1) * 0.5
	var f := _face_frame(mid, n)
	var length := p0.distance_to(p1)
	var ms := [M("SprinklerRed", Color(0.55, 0.06, 0.05), 0.5, 0.0, true), steel(), M("HallCopper", Color(0.5, 0.27, 0.14), 0.4)]
	for i in 3:
		var pf := f * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(length * 0.5, _h - 0.2 - i * 0.14, -0.12))
		_ceil.cyl(ms[i], pf, [0.05, 0.035, 0.025][i], [0.05, 0.035, 0.025][i], length, 8)
	for i in int(length / 1.5) + 1:
		lbox(_ceil, black(), f, Vector3(-length * 0.5 + 0.2 + i * 1.5, _h - 0.34, -0.09), Vector3(0.04, 0.42, 0.18))


## Plaster come off the wall: a hole down to the laths and the brick with cracks
## running out of it (assets/textures/casino_art/plaster.png), crumbs under it.
func broken_plaster(a: float, side: float, z: float, size: float, hw := -1.0) -> void:
	var m: StandardMaterial3D = b._mat("CasinoPlaster", Color.WHITE, 0.95, 0.0, false)
	m.albedo_texture = load("res://assets/textures/casino_art/plaster.png")
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/casino_art/plaster_normal.png")
	m.normal_scale = 1.3
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	var n := rng.randi() % 2
	var f := W(a, side, z, hw) * Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.2, 0.2)), Vector3(0, 0, -0.0145))
	_items.quad(m, f, size * 1.7, size * 1.7, Rect2(n * 0.5, 0, 0.5, 1))
	# What fell: dust, crumbs, bigger flakes with the wall's paint still on, a snapped lath.
	var g := A(a, side * ((hw if hw > 0.0 else _hw) - 0.24))
	cyl(_floor, M("HallDust", Color(0.4, 0.37, 0.32), 1.0, 0.0, true), g.x, g.y, 0.009, 0.24 * size, 0.003, 11)
	rubble(g.x, g.y, 0.2 * size + 0.05, 16, 0.5)
	rubble(g.x, g.y, 0.42 * size, 7)
	var lf := W(a + rng.randf_range(-0.3, 0.3), side, 0.03, hw).translated_local(Vector3(0, 0, -0.3)) * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.7, 0.7)), Vector3.ZERO)
	_floor.box(M("HallLathWood", Color(0.3, 0.21, 0.13), 0.95, 0.0, true), lf, Vector3(0.45, 0.012, 0.035))


func rubble(x: float, y: float, r: float, n: int, k := 1.0) -> void:
	var m := M("HallPlaster", Color(0.46, 0.43, 0.37), 0.95, 0.0, true)
	for i in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r
		var f := X(x + cos(a) * d, y + sin(a) * d, 0.012 * k, rng.randf() * TAU) * Transform3D(Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3)), Vector3.ZERO)
		_floor.box(m, f, Vector3(rng.randf_range(0.03, 0.14), rng.randf_range(0.015, 0.045), rng.randf_range(0.03, 0.1)) * k)


func shards(x: float, y: float, r: float, n: int) -> void:
	for i in n:
		box(_floor, glass(), x + rng.randf_range(-r, r), y + rng.randf_range(-r, r), 0.009, rng.randf_range(0.02, 0.1), rng.randf_range(0.02, 0.07), 0.005, rng.randf() * TAU)


## A picture that has come off its nail, leaning on the wall.
func leaning_painting(a: float, side: float, w: float, h: float, hue: Color) -> void:
	var f := W(a, side) * Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3(0, h * 0.5 + 0.08, -0.22)) * Transform3D(Basis(Vector3.BACK, 0.05), Vector3.ZERO)
	_picture(f, w, h, hue)


## Rope posts along a wall, one pulled over if `broken`.
func ropes(a0: float, a1: float, s: float, n: int, broken := -1) -> void:
	for i in n:
		var a := lerpf(a0, a1, float(i) / (n - 1))
		var f := F(a, s)
		if i == broken:
			var lf := F(a, s - signf(s) * 0.3, 0.05, 0.9) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
			_floor.cyl(brass(), lf, 0.15, 0.15, 0.03, 12)
			_floor.cyl(brass(), lf, 0.03, 0.03, 0.95, 8)
			continue
		_furn.cyl(brass(), f, 0.15, 0.15, 0.03, 12)
		_furn.cyl(brass(), f.translated_local(Vector3(0, 0.03, 0)), 0.03, 0.03, 0.9, 8)
		_furn.cyl(brass(), f.translated_local(Vector3(0, 0.93, 0)), 0.045, 0.03, 0.06, 10)
		if i + 1 < n and i + 1 != broken:
			var step := (a1 - a0) / (n - 1)
			for k in 8:   # a sagging rope
				var t := (k + 0.5) / 8.0
				var sag := sin(t * PI) * 0.16
				lbox(_furn, velvet(), F(a + step * t, s, 0.86 - sag), Vector3.ZERO, Vector3(0.04, 0.04, step / 8.0 + 0.02))
	_furn.solid(F((a0 + a1) * 0.5, s, 0.48), Vector3(0.3, 0.96, a1 - a0 + 0.3))


# --- Halls ----------------------------------------------------------------------------------------------

func _arrivals() -> void:
	_hall("Arrivals", b._mat("HallMarble", Color(0.5, 0.47, 0.42), 0.35), style("Lobby", Color(0.4, 0.31, 0.2)), Vector2(0, -21), Vector2(0, 1), 2.35)
	_coffers(8.0, panel_c("Lobby"))
	_border(8.0, 0.45, dark_marble())
	hall_runner(0.75, 7.2, 2.6, Color(0.38, 0.04, 0.05))
	# The front doors, brass and glass: one thrown open, the other off its top hinge.
	leaf(0.62, -1.0, 2.1, 3.2, "glass", 0.05)
	leaf(0.62, 1.0, 2.1, 3.2, "glass", 0.12)
	var g := A(1.6, 1.3)
	shards(g.x, g.y, 0.8, 45)
	hanging_sign(3.9, "WELCOME", "COME BACK SOON", Color(1.0, 0.8, 0.35), Color(1.0, 0.8, 0.35), 2.5)
	bench(4.0, -1.0, 1.6, velvet())
	wall_painting(4.0, 1.0, 2.25, 1.15, 0.85, Color(0.45, 0.35, 0.2))
	wall_painting(6.35, 1.0, 2.25, 1.15, 0.85, Color(0.25, 0.35, 0.45), -0.16)
	wall_painting(4.0, -1.0, 2.25, 1.0, 1.2, Color(0.5, 0.2, 0.15))
	hall_plant(6.95, -1.0, 1.6)
	fallen_plant(6.6, 1.75, 2.4)
	# Bags dropped on the way out.
	var bags := [M("Bag0", Color(0.35, 0.2, 0.1), 0.6), M("Bag1", Color(0.15, 0.2, 0.35), 0.6)]
	for i in 2:
		var bf := W(3.6 + i * 0.75, 1.0).translated_local(Vector3(0, 0, -0.28))
		lbox(_furn, bags[i], bf, Vector3(0, 0.3, 0), Vector3(0.55, 0.58, 0.26))
		lbox(_furn, black(), bf, Vector3(0, 0.63, 0), Vector3(0.24, 0.05, 0.04))
	_furn.solid(W(3.97, 1.0, 0.3).translated_local(Vector3(0, 0, -0.28)), Vector3(1.35, 0.6, 0.3))
	broken_plaster(6.2, -1.0, 2.3, 0.9)
	pool(-0.6, -19.2, 0.4, false)
	blood_trail(-1.6, -20.8, 0.9, -14.2, 26)
	for a in [2.2, 5.9]:
		ceiling_light(a)
	hall_lamp(2.2, 0.0, 2.7, Color(1.0, 0.74, 0.42), 1.5, 6.0, "flicker_lamp")
	hall_lamp(5.9, 0.0, 2.7, Color(1.0, 0.76, 0.46), 1.8, 6.5)


func _gallery() -> void:
	_hall("Gallery", b._pbr("casino_carpet"), style("Lobby", Color(0.27, 0.055, 0.06)), Vector2(0, 8), Vector2(0, 1), 3.7)
	_coffers(9.0, M("OvGrandBeam", Color(0.2, 0.06, 0.06), 0.5, 0.0, true))
	_border(9.0, 0.95, marble())
	hall_runner(0.75, 8.2, 3.4, Color(0.38, 0.04, 0.05))
	leaf(0.62, -1.0, 2.0, 3.2, "wood", 0.05)
	leaf(0.62, 1.0, 2.0, 3.2, "wood", 0.05)
	var hues := [Color(0.55, 0.3, 0.12), Color(0.2, 0.32, 0.42), Color(0.45, 0.14, 0.2), Color(0.3, 0.4, 0.2)]
	# Portraits of the house's big winners, a brass plate under each.
	for i in 4:
		var side := -1.0 if i < 2 else 1.0
		var a := 4.5 if i % 2 == 0 else 7.15
		if i == 2:
			continue   # that one is on the floor
		wall_painting(a, side, 2.95, 1.25, 1.75, hues[i], 0.1 if i == 3 else 0.0)
		lbox(_furn, brass(), W(a, side, 1.78), Vector3(0, 0, -0.03), Vector3(0.5, 0.12, 0.03))
	leaning_painting(4.75, 1.0, 1.25, 1.6, hues[2])
	lbox(_items, M("HallGhost", Color(0.31, 0.066, 0.07), 0.9, 0.0, true), W(4.5, 1.0, 2.95), Vector3(0, 0, -0.014), Vector3(1.35, 1.85, 0.004))   # where it hung
	console(4.5, -1.0, 1.4, true)
	bench(7.15, -1.0, 1.7, velvet())
	console(7.15, 1.0, 1.4, false)
	var p := A(4.75, 2.9)
	shards(p.x, p.y, 0.7, 30)
	hall_plant(8.15, -1.0, 1.8)
	hall_plant(8.15, 1.0, 1.8)
	hall_plant(3.1, 1.0, 1.7)
	hanging_sign(4.5, "SLOTS  -  TABLES", "BUFFET  -  EXIT", Color(1.0, 0.8, 0.35), Color(1.0, 0.8, 0.35), 2.1, 4.0)
	# A pair, either side of the sign: neither ever hangs in front of it or the neon.
	chandelier(-2.1, 12.5, _h, 0.95, 0.9)
	chandelier(2.1, 12.5, _h, 0.95, 0.9)
	for a in [1.6, 7.4]:
		ceiling_light(a)
	broken_plaster(2.0, 1.0, 3.9, 0.9)
	pool(1.9, 12.6, 0.45)
	blood_trail(1.9, 12.6, 0.6, 16.4, 14, true)
	for i in 16:
		var c := A(rng.randf_range(1.0, 8.0), rng.randf_range(-2.4, 2.4))
		box(_floor, M("OvCard", Color(0.92, 0.9, 0.86), 0.6) if i % 2 else M("OvCardBack", Color(0.55, 0.06, 0.08), 0.6), c.x, c.y, 0.009, 0.063, 0.088, 0.002, rng.randf() * TAU)
	hall_lamp(3.1, 0.0, 3.3, Color(1.0, 0.78, 0.48), 2.5, 8.5)
	hall_lamp(7.35, 0.0, 3.3, Color(1.0, 0.72, 0.42), 2.0, 7.5, "flicker_lamp")


func _buffet_hall() -> void:
	_hall("BuffetHall", b._pbr("dark_planks"), style("Buffet", Color(0.34, 0.27, 0.13)), Vector2(-12, -1.75), Vector2(-1, 0), 2.1)
	_coffers(7.0, panel_c("Buffet"))
	hall_runner(0.75, 6.25, 2.0, Color(0.12, 0.16, 0.08))
	leaf(0.62, -1.0, 1.8, 3.2, "wood", 0.05)
	leaf(0.62, 1.0, 1.8, 3.2, "wood", 0.1)
	hanging_sign(3.5, "OPEN 24 HOURS", "THANK YOU", Color(1.7, 1.35, 0.85), Color(1.7, 1.35, 0.85), 2.3)
	# The menu, in a gilt frame, and a trolley nobody came back for.
	var mf := W(3.5, 1.0, 2.15)
	lbox(_furn, M("HallSlate", Color(0.05, 0.06, 0.055), 0.8), mf, Vector3(0, 0, -0.04), Vector3(1.1, 1.3, 0.04))
	for e in [-1.0, 1.0]:
		lbox(_furn, gold(), mf, Vector3(0, e * 0.68, -0.05), Vector3(1.24, 0.07, 0.07))
		lbox(_furn, gold(), mf, Vector3(e * 0.585, 0, -0.05), Vector3(0.07, 1.3, 0.07))
	var lines := ["TONIGHT", "PRIME RIB", "LOBSTER TAIL", "ALL YOU CAN EAT", "$ 9.95"]
	for i in lines.size():
		wall_label(lines[i], 3.5, 1.0, 2.62 - i * 0.24, Color(0.95, 0.9, 0.75) if i else Color(1.0, 0.75, 0.3), 30 if i else 40, 0.07)
	trolley(5.4, 1.0, "food", 0.08)
	wall_painting(5.5, 1.0, 2.2, 0.9, 0.8, Color(0.4, 0.2, 0.1))
	bench(3.5, -1.0, 1.4, leather())
	wall_painting(3.5, -1.0, 2.2, 1.1, 0.8, Color(0.55, 0.4, 0.15), 0.12)
	hall_plant(6.1, -1.0, 1.4)
	broken_plaster(5.3, -1.0, 2.3, 0.8)
	for i in 5:
		var c := A(4.7 + rng.randf_range(-0.8, 0.9), 0.9 + rng.randf_range(-0.6, 0.4))
		plate(c.x, c.y, 0.009, i % 2 == 0)
	blood_trail(-13.2, -2.3, -18.2, -1.4, 14)
	for a in [1.9, 5.1]:
		ceiling_light(a)
	hall_lamp(5.1, 0.0, 2.6, Color(1.0, 0.72, 0.4), 1.7, 6.0)
	hall_lamp(1.9, 0.0, 2.6, Color(1.0, 0.72, 0.4), 1.5, 6.0, "flicker_lamp")


func _security_hall() -> void:
	_hall("SecurityHall", b._pbr("concrete_block"), staff_style(Color(0.16, 0.2, 0.19), Color(0.42, 0.44, 0.4)), Vector2(12, -1.75), Vector2(1, 0), 1.9)
	_tile_ceiling([[13.8, -1.8, true, false], [17.4, -1.8, false, false], [15.8, 0.75, true, false]], [[16.2, -2.7]])
	# The checkpoint: a scanner arch wall to wall, the guard's counter in the alcove.
	var arch := M("HallArch", Color(0.28, 0.3, 0.32), 0.4, 0.0, true)
	for e in [-1.0, 1.0]:
		var pf := F(1.35, e * (_hw - 0.13))
		lbox(_furn, arch, pf, Vector3(0, 1.25, 0), Vector3(0.24, 2.5, 0.6))
		lbox(_items, M("HallArchLed", Color(1.0, 0.12, 0.08), 0.3, 2.5), pf, Vector3(-e * 0.125, 1.5, 0), Vector3(0.01, 1.2, 0.03))
		_furn.solid(pf.translated_local(Vector3(0, 1.25, 0)), Vector3(0.24, 2.5, 0.6))
	lbox(_furn, arch, F(1.35, 0.0, 2.62), Vector3.ZERO, Vector3(_hw * 2.0, 0.26, 0.6))
	var p := A(1.04, 0.0)
	label("SECURITY CHECK", p.x, p.y, 2.62, _yaw(), Color(0.4, 1.0, 0.5), 44)
	p = A(1.66, 0.0)
	label("LOBBY", p.x, p.y, 2.62, _yaw() + PI, Color(1.7, 1.55, 1.2), 60)   # instead of neon over the doorway, which it would hide
	# Alcove: counter, monitors, a chair pushed back against the wall.
	var top := M("OvOfficeTop", Color(0.3, 0.2, 0.12), 0.5, 0.0, true)
	box(_furn, M("OvDeskPanel", Color(0.18, 0.19, 0.21), 0.5), 15.8, 0.34, 0.0, 3.1, 0.06, 1.0)
	box(_furn, top, 15.8, 0.46, 1.0, 3.15, 0.5, 0.05)
	solid(15.8, 0.45, 0.0, 3.15, 0.5, 1.05)
	solid(15.8, 1.05, 0.0, 3.15, 0.7, 1.0)   # nobody gets stuck behind it
	computer(15.2, 0.5, 1.05, 0.0)
	computer(16.4, 0.5, 1.05, 0.0)
	mug(15.8, 0.42, 1.05)
	papers(16.95, 0.45, 1.05, 4)
	label("ALL BAGS WILL BE SEARCHED", 15.8, 1.36, 2.35, 0.0, Color(0.9, 0.85, 0.5), 40)
	for i in 3:   # screens on the alcove's back wall
		box(_furn, black(), 14.9 + i * 0.9, 1.35, 1.45, 0.8, 0.06, 0.55)
		box(_items, screen() if i != 1 else M("OvStatic", Color(0.5, 0.55, 0.55), 0.4, 0.5), 14.9 + i * 0.9, 1.31, 1.49, 0.72, 0.01, 0.47)
	# Trays and a plastic bin tipped along the south wall.
	bench(3.4, 1.0, 1.5, M("HallBenchGrey", Color(0.2, 0.22, 0.23), 0.7))
	for i in 3:
		lbox(_items, M("HallTray", Color(0.35, 0.38, 0.42), 0.6), W(3.0 + i * 0.42, 1.0, 0.48), Vector3(0, 0.03, -0.3), Vector3(0.36, 0.06, 0.28))
	wall_label("NO WEAPONS  NO CAMERAS", 3.4, 1.0, 1.95, Color(0.9, 0.3, 0.2), 40)
	broken_plaster(5.6, 1.0, 1.95, 0.8)
	handprint(A(5.0, -1.86).x, A(5.0, -1.86).y + 0.0, 1.55, PI)
	blood_trail(12.2, -1.6, 18.6, -1.9, 22, true)
	pool(18.0, -1.7, 0.45)
	# A camera over the way in.
	var cf := F(6.3, -1.6, 3.0, 2.5)
	lbox(_furn, black(), cf, Vector3(0, 0.1, 0), Vector3(0.04, 0.3, 0.04))
	lbox(_furn, M("HallCamera", Color(0.7, 0.7, 0.68), 0.5), cf, Vector3(0, -0.06, -0.08), Vector3(0.12, 0.12, 0.3))
	lbox(_items, M("HallArchLed", Color(1.0, 0.12, 0.08), 0.3, 2.5), cf, Vector3(0.04, -0.03, -0.235), Vector3(0.015, 0.015, 0.01))
	hall_lamp(1.8, 0.0, 2.9, Color(0.85, 1.0, 0.92), 1.4, 5.5)
	hall_lamp(4.0, -1.4, 2.4, Color(0.55, 1.0, 0.75), 1.0, 5.0, "flicker_lamp")


func _slots_hall() -> void:
	_hall("SlotsHall", b._pbr("casino_carpet"), style("Slots", Color(0.16, 0.05, 0.19)), Vector2(-18, 31.25), Vector2(-1, 0), 2.35)
	_coffers(9.0, panel_c("Slots"))
	_border(9.0, 0.35, dark_marble())
	# Neon running the length of the hall over the rail and under the crown, a few dead.
	for side in [-1.0, 1.0]:
		for i in 9:
			var a0 := 0.6 + i * 0.87
			for z in [1.3, _h - 0.38]:
				if rng.randf() < 0.12 and z > 2.0:
					continue
				var q0 := A(a0, side * (_hw - 0.17 if z > 2.0 else _hw - 0.05))
				var q1 := A(a0 + 0.84, side * (_hw - 0.17 if z > 2.0 else _hw - 0.05))
				neon(q0.x, q0.y, q1.x, q1.y, z, Color(1.0, 0.2, 0.7) if i % 2 == 0 else Color(0.2, 0.85, 1.0), rng.randf() > 0.15)
	hanging_sign(4.5, "1000 WAYS TO WIN", "ROULETTE  -  CASHIER", Color(0.35, 0.9, 1.0), Color(1.0, 0.8, 0.35), 3.2)
	_prize_wheel(4.5, 1.0)
	_light_box(1.85, 1.0, "LOOSEST SLOTS", "IN TOWN", Color(1.0, 0.8, 0.25), true)
	_light_box(7.15, 1.0, "MEGA", "JACKPOT", Color(0.3, 0.9, 1.0), false)
	_light_box(4.5, -1.0, "PLAY", "ALL NIGHT", Color(1.0, 0.35, 0.75), true)
	broken_plaster(1.7, -1.0, 2.4, 0.8)
	bench(4.5, -1.0, 1.7, M("StoolSeat", Color(0.5, 0.05, 0.1), 0.8, 0.0, true))
	# A change machine, forced open, its coins down the hall.
	var cm := W(7.6, -1.0)
	lbox(_furn, M("ChangeMachine", Color(0.15, 0.35, 0.55), 0.4), cm, Vector3(0, 0.9, -0.29), Vector3(0.8, 1.8, 0.46))
	lbox(_items, M("ChangeLit", Color(1.0, 0.9, 0.5), 0.3, 1.5), cm, Vector3(0, 1.4, -0.53), Vector3(0.56, 0.35, 0.02))
	lbox(_items, black(), cm, Vector3(0, 0.6, -0.525), Vector3(0.6, 0.6, 0.02))
	_furn.solid(cm.translated_local(Vector3(0, 0.9, -0.28)), Vector3(0.8, 1.8, 0.5))
	for i in 60:
		var c := A(7.3 + rng.randfn(0.0, 0.8), -1.3 + rng.randfn(0.3, 0.45))
		if absf(c.y - 31.25) < 2.2 and c.x > -26.4:
			cyl(_floor, brass(), c.x, c.y, 0.0, 0.013, 0.003, 6)
	for s in [[2.3, 0.9], [6.4, 0.6]]:
		var c := A(s[0], s[1])
		stool(c.x, c.y, 0.0, M("StoolSeat", Color(0.5, 0.05, 0.1), 0.8, 0.0, true), true)
	pool(-21.0, 30.6, 0.4)
	blood_trail(-21.0, 30.6, -26.0, 31.4, 16, true)
	hall_lamp(2.3, 0.0, 2.8, Color(1.0, 0.32, 0.75), 1.7, 6.0)
	hall_lamp(6.8, 0.0, 2.8, Color(0.35, 0.8, 1.0), 1.6, 6.0, "flicker_lamp")


## A lit advertising panel in a bay.
func _light_box(a: float, side: float, line1: String, line2: String, color: Color, on: bool) -> void:
	var f := W(a, side, 2.15)
	lbox(_furn, black(), f, Vector3(0, 0, -0.05), Vector3(1.5, 1.05, 0.08))
	lbox(_furn, gold(), f, Vector3(0, 0, -0.04), Vector3(1.58, 1.13, 0.05))
	lbox(_items, M("HallBox%s%s" % [color.to_html(false), on], color.darkened(0.72), 0.4, 0.8 if on else 0.0), f, Vector3(0, 0, -0.092), Vector3(1.4, 0.95, 0.01))
	wall_label(line1, a, side, 2.33, color if on else color.darkened(0.55), 46, 0.11)
	wall_label(line2, a, side, 1.97, color if on else color.darkened(0.55), 60, 0.11)
	for i in 10:   # marquee bulbs along the top and bottom
		for e in [-1.0, 1.0]:
			lbox(_items, bulb(on and i % 3 != 2), f, Vector3(-0.68 + i * 0.151, e * 0.5, -0.11), Vector3(0.035, 0.035, 0.03))


## The house's prize wheel, hung on the wall, stopped for good.
func _prize_wheel(a: float, side: float) -> void:
	var f := W(a, side, 2.12) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)   # its Y points into the hall
	_furn.cyl(gold(), f, 1.02, 1.02, 0.06, 40)
	var n := 16
	for i in n:
		var c: Color = [Color(0.6, 0.05, 0.08), Color(0.06, 0.06, 0.07), Color(0.75, 0.55, 0.15), Color(0.1, 0.25, 0.5)][i % 4]
		var m := M("HallWedge%d" % (i % 4), c, 0.4)
		var a0 := TAU * (i + 0.5) / n + 0.12
		var spoke := f * Transform3D(Basis(Vector3.UP, -a0), Vector3.ZERO)
		var hub := f * Vector3(0, 0.075, 0)
		var st := _furn._tool(m)
		for k in 3:   # the wedge, a fan of three
			var b0 := TAU * (i + k / 3.0) / n + 0.12
			var b1 := TAU * (i + (k + 1) / 3.0) / n + 0.12
			_furn._face(st, f.basis.y.normalized(), hub, f * Vector3(cos(b0) * 0.94, 0.075, sin(b0) * 0.94), f * Vector3(cos(b1) * 0.94, 0.075, sin(b1) * 0.94))
		_furn.box(gold(), f * Transform3D(Basis(Vector3.UP, -TAU * i / n - 0.12), Vector3.ZERO) * Transform3D(Basis(), Vector3(0.5, 0.075, 0)), Vector3(0.9, 0.012, 0.012))
		_furn.cyl(brass(), spoke.translated_local(Vector3(0.95, 0.06, 0)) * Transform3D(Basis(), Vector3.ZERO), 0.02, 0.02, 0.09, 6)
		_items.cyl(bulb(i % 5 != 3), f * Transform3D(Basis(Vector3.UP, -a0 - PI / n), Vector3.ZERO) * Transform3D(Basis(), Vector3(0.98, 0.06, 0)), 0.03, 0.02, 0.04, 6)
	_furn.cyl(brass(), f.translated_local(Vector3(0, 0.06, 0)), 0.2, 0.14, 0.1, 16)
	lbox(_furn, M("HallArchLed", Color(1.0, 0.12, 0.08), 0.3, 2.5), W(a, side, 3.13), Vector3(0, 0, -0.14), Vector3(0.09, 0.2, 0.05))


func _pit_hall() -> void:
	_hall("PitHall", b._pbr("casino_carpet"), style("Pit", Color(0.05, 0.15, 0.09)), Vector2(18, 31.25), Vector2(1, 0), 2.35)
	_coffers(8.0, panel_c("Pit"))
	_border(8.0, 0.4, dark_marble())
	hall_runner(0.75, 7.25, 2.2, Color(0.05, 0.13, 0.08))
	# One door still hangs, the other lies in the hall where they broke it down.
	leaf(0.62, -1.0, 2.1, 3.2, "wood", 0.05)
	var df := F(2.6, 1.05, 0.03, 0.35) * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO)
	var keep := _furn
	_furn = _floor   # lying flat: no shadow, nothing to trip on
	_leaf(df.translated_local(Vector3(0, -1.0, 0)), 1.1, 2.0, "wood")
	_furn = keep
	hanging_sign(4.0, "HIGH LIMIT TABLES", "ROULETTE  -  CASHIER", Color(1.0, 0.8, 0.35), Color(1.0, 0.8, 0.35), 3.2)
	wall_painting(4.0, -1.0, 2.25, 1.5, 1.0, Color(0.15, 0.35, 0.22))
	wall_painting(6.3, -1.0, 2.25, 1.0, 1.0, Color(0.5, 0.25, 0.12), 0.2)
	console(4.0, -1.0, 1.3, true)
	ropes(4.6, 6.9, 1.9, 3, 1)
	_suits(4.0, 1.0)
	_suits(6.3, 1.0)
	hall_plant(7.0, -1.0, 1.6)
	broken_plaster(1.7, 1.0, 2.45, 0.9)
	pool(21.8, 31.9, 0.5)
	blood_trail(18.8, 30.8, 25.4, 32.0, 18, true)
	for i in 40:
		var c := A(rng.randf_range(0.8, 7.4), rng.randf_range(-1.6, 1.6))
		cyl(_floor, chip(rng.randi() % 6), c.x, c.y, 0.008, 0.02, 0.004, 8)
	for a in [2.2, 5.9]:
		ceiling_light(a)
	hall_lamp(2.2, 0.0, 2.6, Color(1.0, 0.82, 0.52), 1.6, 6.0)
	hall_lamp(5.9, 0.0, 2.6, Color(1.0, 0.82, 0.52), 1.6, 6.0, "flicker_lamp")


## Four gilt card suits in a bay (diamond and heart shapes from turned squares).
func _suits(a: float, side: float) -> void:
	var red := M("HallSuitRed", Color(0.5, 0.05, 0.06), 0.4)
	for i in 4:
		var f := W(a, side, 2.65 if i < 2 else 1.95).translated_local(Vector3(-0.36 if i % 2 == 0 else 0.36, 0, -0.03))
		lbox(_furn, gold(), f, Vector3(0, 0, 0.006), Vector3(0.58, 0.58, 0.02))
		lbox(_furn, black(), f, Vector3(0, 0, 0), Vector3(0.52, 0.52, 0.02))
		var m: Material = red if i in [0, 3] else gold()
		var sq := f * Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(0, 0, -0.012))
		if i == 0:
			_furn.box(m, sq, Vector3(0.24, 0.24, 0.02))
			continue
		var up := -1.0 if i == 3 else 1.0   # the heart is a spade the other way up
		for e in [-1.0, 1.0]:
			_furn.cyl(m, f * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(e * 0.075, -0.04 * up, -0.002)), 0.088, 0.088, 0.02, 14)
		if i == 2:
			_furn.cyl(m, f * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.09, -0.002)), 0.088, 0.088, 0.02, 14)
		else:
			_furn.box(m, sq * Transform3D(Basis(), Vector3(0.02, 0.02, 0) * up), Vector3(0.18, 0.18, 0.02))
		if i != 3:
			_furn.box(m, f.translated_local(Vector3(0, -0.14, -0.012)), Vector3(0.035, 0.12, 0.02))


func _service_west() -> void:
	_hall("ServiceWest", b._mat("HallLino", Color(0.33, 0.34, 0.3), 0.55), staff_style(Color(0.66, 0.67, 0.62), Color(0.46, 0.45, 0.38), true), Vector2(-32.8, 12.1), Vector2(-1, 0), 1.7)
	_tile_ceiling([[-34.5, 10.5, true, true], [-39.6, 12.3, true, false], [-43.2, 11.7, true, false], [-39.6, 15.6, false, true]], [[-37.2, 12.0]])
	_checker()
	_pipes(Vector2(-44.45, 13.8), Vector2(-41.7, 13.8), Vector2(0, -1))
	_pipes(Vector2(-37.8, 13.8), Vector2(-32.9, 13.8), Vector2(0, -1))
	# Along the south side of the cross corridor and in its far corners.
	trolley(2.6, 1.0, "linen", 0.05)
	_crate_stack(0.85, 1.0)
	_bucket_and_mop(10.9, 1.0)
	_shelf(5.9, -1.0)
	_fire_point(8.0, -1.0)
	# Swing doors: hooked back by the buffet and the slot hall.
	_door_leaf_at(Vector2(-36.08, 8.25), Vector2(0, 1), 1.5, "steel")
	_door_leaf_at(Vector2(-37.97, 16.45), Vector2(0, -1), 1.7, "steel")
	# Which way is which.
	_way_sign(Vector2(-39.75, 10.4), Vector2(0, 1), "< BUFFET      KITCHEN >")
	_way_sign(Vector2(-34.5, 13.8), Vector2(0, -1), "< KITCHEN  -  SLOTS")
	_way_sign(Vector2(-43.1, 13.8), Vector2(0, -1), "SLOTS  -  BUFFET >")
	handprint(-36.17, 10.05, 1.6, -PI * 0.5)
	handprint(-41.65, 15.2, 1.6, -PI * 0.5)
	blood_trail(-34.4, 8.8, -39.4, 12.2, 18)
	blood_trail(-39.4, 12.2, -39.9, 16.4, 12)
	pool(-39.5, 12.3, 0.45, false)
	for i in 14:
		plate(-37.0 + rng.randf_range(-1.6, 1.6), 12.4 + rng.randf_range(-0.9, 0.6), 0.004, false)
	hall_lamp(1.7, 1.2, 2.8, Color(0.88, 0.96, 1.0), 1.3, 5.5)
	hall_lamp(6.9, 0.0, 2.8, Color(0.88, 0.96, 1.0), 1.4, 5.5, "flicker_lamp")
	hall_lamp(10.4, 0.6, 2.8, Color(0.88, 0.96, 1.0), 1.1, 5.0)


## Worn checker tiles down a service corridor.
func _checker() -> void:
	var dark := M("HallTileDark", Color(0.13, 0.14, 0.13), 0.5, 0.0, true)
	for r: Array in HALLS[_name]["rects"]:
		var ix := int(ceilf((r[0] + 0.3) / 0.6))
		while ix * 0.6 + 0.29 < r[2]:
			var iy := int(ceilf((r[1] + 0.3) / 0.6))
			while iy * 0.6 + 0.29 < r[3]:
				if posmod(ix + iy, 2) == 0 and rng.randf() > 0.04:
					box(_floor, dark, ix * 0.6, iy * 0.6, 0.0, 0.59, 0.59, 0.003)
				iy += 1
			ix += 1


## A door leaf flat against a wall that isn't along the hall's main line.
func _door_leaf_at(hinge: Vector2, dir: Vector2, w: float, kind: String) -> void:
	var f := X(hinge.x, hinge.y, 0.02, face(0, 0, dir.x, dir.y)).translated_local(Vector3(0, 0, -w * 0.5))
	_leaf(f, w, 2.6, kind)
	_furn.solid(f.translated_local(Vector3(0, 1.3, 0)), Vector3(0.07, 2.6, w))


## A wall sign with arrows, lit, at the middle of a wall.
func _way_sign(p: Vector2, n: Vector2, text: String) -> void:
	var f := _face_frame(p, n, 2.25)
	lbox(_furn, M("HallSignBack", Color(0.05, 0.04, 0.04), 0.5), f, Vector3(0, 0, -0.03), Vector3(2.7, 0.4, 0.05))
	lbox(_furn, steel(), f, Vector3(0, 0, -0.025), Vector3(2.76, 0.46, 0.04))
	label(text, p.x + n.x * 0.07, p.y + n.y * 0.07, 2.25, face(0, 0, n.x, n.y) + PI, Color(0.95, 0.9, 0.7), 48)


func _shelf(a: float, side: float) -> void:
	var f := W(a, side)
	for z in [0.15, 0.7, 1.25, 1.8]:
		lbox(_furn, steel(), f, Vector3(0, z, -0.24), Vector3(1.6, 0.03, 0.4))
		for i in 5:
			if rng.randf() < 0.25 or z > 1.7:
				continue
			var m: Material = [M("Tin0", Color(0.7, 0.2, 0.1), 0.4), M("Sack", Color(0.75, 0.68, 0.5), 1.0, 0.0, true), M("HallLinen0", Color(0.8, 0.79, 0.74), 0.95)][rng.randi() % 3]
			lbox(_items, m, f, Vector3(-0.62 + i * 0.31, z + 0.13, -0.24), Vector3(0.24, 0.22, 0.28))
	for ex in [-0.78, 0.78]:
		for ez in [-0.06, -0.42]:
			lbox(_furn, chrome(), f, Vector3(ex, 0.95, ez), Vector3(0.03, 1.9, 0.03))
	_furn.solid(f.translated_local(Vector3(0, 0.95, -0.24)), Vector3(1.62, 1.9, 0.44))


func _fire_point(a: float, side: float) -> void:
	var f := W(a, side, 1.2)
	lbox(_furn, M("ExtRed", Color(0.65, 0.05, 0.04), 0.4, 0.0, true), f, Vector3(0, 0, -0.07), Vector3(0.45, 0.65, 0.12))
	lbox(_items, glass(), f, Vector3(0, 0, -0.135), Vector3(0.36, 0.55, 0.01))
	wall_label("FIRE", a, side, 1.65, Color(0.95, 0.4, 0.3), 36)


func _service_east() -> void:
	_hall("ServiceEast", b._pbr("concrete_block"), staff_style(Color(0.13, 0.21, 0.2), Color(0.47, 0.48, 0.42)), Vector2(32.9, 11.8), Vector2(1, 0), 1.6)
	_tile_ceiling([[34.5, 10.2, true, true], [38.4, 11.7, false, false], [42.6, 11.7, true, false], [38.7, 15.3, true, true]], [[36.6, 11.4]])
	_pipes(Vector2(33.0, 13.4), Vector2(36.8, 13.4), Vector2(0, -1))
	# Guide stripes on the floor: green to security, amber to the pit.
	for l in [[Color(0.15, 0.45, 0.25), 34.4, 8.4, 34.4, 11.6], [Color(0.15, 0.45, 0.25), 34.4, 11.6, 38.7, 11.6], [Color(0.65, 0.5, 0.1), 38.9, 11.4, 38.9, 16.4], [Color(0.65, 0.5, 0.1), 38.9, 11.4, 43.1, 11.4], [Color(0.65, 0.5, 0.1), 43.1, 8.4, 43.1, 11.4]]:
		var c: Color = l[0]
		box(_floor, M("HallStripe%s" % c.to_html(false), c, 0.8, 0.0, true), (l[1] + l[3]) * 0.5, (l[2] + l[4]) * 0.5, 0.0, maxf(absf(l[3] - l[1]), 0.0) + 0.1, absf(l[4] - l[2]) + 0.1, 0.003)
	# Staff lockers along the south wall, some hanging open.
	var locker := M("Locker", Color(0.2, 0.3, 0.45), 0.4, 0.0, true)
	for i in 8:
		var f := W(3.9 + i * 0.5, 1.0)
		var open := i in [2, 5]
		if open:
			lbox(_furn, black(), f, Vector3(0, 0.98, -0.22), Vector3(0.44, 1.84, 0.36))
			lbox(_furn, locker, f * Transform3D(Basis(Vector3.UP, 1.9), Vector3(-0.23, 0, -0.43)), Vector3(0.22, 0.98, 0), Vector3(0.44, 1.84, 0.02))
		for k in [[Vector3(0, 1.93, -0.21), Vector3(0.48, 0.04, 0.42)], [Vector3(-0.235, 0.97, -0.21), Vector3(0.02, 1.9, 0.42)], [Vector3(0.235, 0.97, -0.21), Vector3(0.02, 1.9, 0.42)]]:
			lbox(_furn, locker, f, k[0], k[1])
		if not open:
			lbox(_furn, locker, f, Vector3(0, 0.98, -0.41), Vector3(0.45, 1.84, 0.03))
			for v in 3:
				lbox(_items, black(), f, Vector3(0, 1.6 + v * 0.06, -0.428), Vector3(0.26, 0.015, 0.005))
			lbox(_items, chrome(), f, Vector3(0.17, 1.0, -0.435), Vector3(0.025, 0.1, 0.02))
	_furn.solid(W(5.65, 1.0, 0.97).translated_local(Vector3(0, 0, -0.21)), Vector3(4.0, 1.94, 0.44))
	# The break nook: two vending machines, one still humming.
	_vending(42.15, true)
	_vending(43.35, false)
	# Notice board, fuse box with its door open, chairs.
	var nf := _face_frame(Vector2(34.6, 13.4), Vector2(0, -1), 1.75)
	lbox(_furn, M("HallCork", Color(0.42, 0.28, 0.15), 0.95, 0.0, true), nf, Vector3(0, 0, -0.03), Vector3(1.6, 0.95, 0.03))
	for i in 9:
		lbox(_items, paper() if i % 3 else M("HallNote", Color(0.9, 0.8, 0.35), 0.9), nf * Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12)), Vector3(-0.62 + (i % 5) * 0.31, 0.22 - (i / 5) * 0.42, -0.048)), Vector3.ZERO, Vector3(0.2, 0.27, 0.003))
	label("DAYS SINCE LAST ACCIDENT:  0", 34.6, 13.34, 2.35, 0.0, Color(0.85, 0.8, 0.6), 30)
	var ff := _face_frame(Vector2(44.5, 12.2), Vector2(-1, 0), 1.5)
	lbox(_furn, M("Cabinet", Color(0.35, 0.38, 0.35), 0.4, 0.0, true), ff, Vector3(0, 0, -0.07), Vector3(0.6, 0.8, 0.12))
	for i in 10:
		lbox(_items, black() if i != 7 else M("HallArchLed", Color(1.0, 0.12, 0.08), 0.3, 2.5), ff, Vector3(-0.12 + (i % 2) * 0.24, 0.28 - (i / 2) * 0.13, -0.135), Vector3(0.1, 0.05, 0.02))
	_way_sign(Vector2(38.75, 10.2), Vector2(0, 1), "< OFFICES    SECURITY >")
	_door_leaf_at(Vector2(33.02, 8.25), Vector2(0, 1), 1.4, "steel")
	_door_leaf_at(Vector2(40.53, 16.45), Vector2(0, -1), 1.7, "steel")
	var c2 := A(9.4, -0.9)
	chair(c2.x, c2.y, 0.8, plastic(), chrome(), true)
	blood_trail(34.8, 8.8, 38.4, 11.8, 14, true)
	blood_trail(38.4, 11.8, 38.9, 16.6, 14, true)
	for i in 22:
		var x := rng.randf_range(33.4, 44.0)
		box(_floor, paper(), x, rng.randf_range(10.8, 12.9), 0.003 + i * 0.0002, 0.21, 0.297, 0.002, rng.randf() * TAU)
	hall_lamp(1.6, 0.9, 2.8, Color(0.85, 0.97, 0.92), 1.3, 5.5, "flicker_lamp")
	hall_lamp(5.8, -2.4, 2.8, Color(0.85, 0.97, 0.92), 1.3, 5.5)
	hall_lamp(9.9, -0.6, 2.3, Color(0.6, 0.82, 1.0), 1.5, 5.5)


func _vending(x: float, on: bool) -> void:
	var y := 14.1
	var body := M("HallVend%s" % on, Color(0.45, 0.06, 0.07) if on else Color(0.07, 0.14, 0.32), 0.4, 0.0, true)
	box(_furn, body, x, y, 0.0, 1.05, 0.74, 1.95)
	box(_items, M("HallVendLit", Color(0.55, 0.8, 1.0), 0.3, 1.1) if on else M("HallVendDark", Color(0.06, 0.07, 0.08), 0.2), x - 0.12, y - 0.375, 0.62, 0.68, 0.01, 1.15)
	for r in 4:
		box(_furn, black(), x - 0.12, y - 0.385, 0.7 + r * 0.27, 0.68, 0.03, 0.02)
		for k in 5:
			if rng.randf() < 0.3:
				continue
			box(_items, M("HallSnack%d" % ((r + k) % 4), [Color(0.8, 0.2, 0.1), Color(0.9, 0.7, 0.1), Color(0.15, 0.5, 0.2), Color(0.85, 0.85, 0.8)][(r + k) % 4], 0.6), x - 0.38 + k * 0.13, y - 0.385, 0.72 + r * 0.27, 0.08, 0.02, 0.15)
	box(_items, black(), x - 0.12, y - 0.38, 0.25, 0.6, 0.02, 0.2)
	box(_items, chrome(), x + 0.38, y - 0.38, 1.0, 0.14, 0.02, 0.4)
	label("SNACKS" if on else "COLD DRINKS", x, y - 0.385, 1.86, 0.0, Color(1.0, 0.95, 0.8) if on else Color(0.4, 0.45, 0.5), 28)
	solid(x, y, 0.0, 1.05, 0.76, 1.95)


func _kitchen_pass() -> void:
	_hall("KitchenPass", b._mat("HallLino", Color(0.33, 0.34, 0.3), 0.55), staff_style(Color(0.66, 0.67, 0.62), Color(0.46, 0.45, 0.38), true), Vector2(-37, 2.75), Vector2(-1, 0), 1.6)
	_tile_ceiling([[-39.0, 2.7, true, false]], [])
	_checker()
	leaf(0.35, -1.0, 1.45, 2.6, "steel", 0.05)
	leaf(0.35, 1.0, 1.45, 2.6, "steel", 0.08)
	trolley(2.95, 1.0, "food")
	wall_label("WASH YOUR HANDS", 2.8, -1.0, 2.0, Color(0.15, 0.3, 0.6), 36)
	blood_trail(-37.6, 2.4, -40.6, 2.9, 10)
	hall_lamp(2.0, 0.0, 2.7, Color(0.88, 0.96, 1.0), 1.3, 4.5)


func _office_pass() -> void:
	_hall("OfficePass", b._pbr("concrete_block"), staff_style(Color(0.13, 0.21, 0.2), Color(0.47, 0.48, 0.42)), Vector2(37, 2.75), Vector2(1, 0), 1.6)
	_tile_ceiling([[39.0, 2.7, true, false]], [])
	leaf(0.35, 1.0, 1.45, 2.6, "steel", 0.05)
	bench(2.75, 1.0, 1.4, M("HallBenchGrey", Color(0.2, 0.22, 0.23), 0.7))
	wall_label("OFFICE STAFF ONLY", 2.0, -1.0, 2.0, Color(0.85, 0.8, 0.6), 40)
	_fire_point(3.4, -1.0)
	broken_plaster(2.9, 1.0, 2.0, 0.7)
	for i in 8:
		var c := A(rng.randf_range(0.5, 3.6), rng.randf_range(-1.1, 0.8))
		box(_floor, paper(), c.x, c.y, 0.002 + i * 0.0003, 0.21, 0.297, 0.002, rng.randf() * TAU)
	blood_trail(37.6, 2.9, 40.6, 2.5, 9)
	hall_lamp(2.0, 0.0, 2.7, Color(0.85, 0.97, 0.92), 1.3, 4.5)
