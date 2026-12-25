extends "res://scripts/dev/casino_details.gd"
## Second pass over the casino, run by build_casino_map.gd after the room
## dressing (casino_details.gd) and the lamps:
##   - architecture: baseboards, wainscot, chair rails, crown, pilasters with
##     sconces, marble-framed entrances with thresholds, ceilings (coffered,
##     concrete, drop tiles) and the main floor's double-height hall;
##   - detailed versions of the builder's plain blocks, at the same footprints:
##     cars, the valet booth, the reception desk, the cashier, office desks and
##     the lounge sofas; trim on the blocks that stay (buffet lines, the bar,
##     stoves, counters, tables, pillars, the fountain, the ATM);
##   - light fixtures (chandeliers, pendants, neon, fluorescent tubes) and a few
##     lamps that give each room its own mood;
##   - decay that tells the story: a fallen chandelier, torn carpet, blood,
##     cracked marble, shattered glass, a barricade, missing ceiling tiles.
## The partner's props (slot machines, blackjack tables, stools, the neon sign)
## and every material from resources/materials are left exactly as they are.
##
## Coordinates are the builder's plan (already K times the blockout): metres, x
## east, y north, z up; use(room) moves what follows to where that room stands. Everything goes into the same kind of merged meshes as the room
## dressing: furniture collides and cuts the navmesh, items and ceilings don't
## (ceilings collide, but outside the navigation region).

const H := 4.0            ## wall top
const Cars := preload("res://scripts/dev/casino_cars.gd")
const HIGH := 7.0         ## ceiling of the main floor and the lounge
const LZ := 3.0           ## lounge floor

## Spots on the walls kept clear of pilasters (things mounted or standing there).
const WALL_KEEP := [
	Vector2(-45, 15), Vector2(-45, 28), Vector2(6.3, 0), Vector2(11, -1), Vector2(12, -17.7), Vector2(-12, -17.7),
	Vector2(-12, -19), Vector2(15, 30), Vector2(18, 27), Vector2(-13.5, 30), Vector2(45, 18.75),
	Vector2(-12.8, -2.4), Vector2(37.5, -21), Vector2(-15, 39), Vector2(-15, 43), Vector2(12, 54), Vector2(14.2, 36),
	Vector2(0, 54), Vector2(-5.5, 54), Vector2(5.5, 54), Vector2(-45, -10), Vector2(-45, -15), Vector2(-45, -5),
]

const ROOMS_RNG := 2853352553519960869

var _sets := {}
var _holes: Array[Rect2] = []   ## openings in the wall face being trimmed: along it from its middle, up from its foot
var _ceil: Kit
var _lamps: Node3D
static var _panels: Array[Vector3] = []   ## the foot of the wall under each papered panel
static var _art_n := 0        ## pictures hung so far (they take turns)


func build() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_DIR))
	rng.seed = 1931
	_lamps = Node3D.new()
	_lamps.name = "OverhaulLamps"
	b._add(b._root, _lamps)
	_trim_walls()
	_doorways()
	rng.state = ROOMS_RNG   # the walls above can change without moving the clutter below
	_ceilings()
	_garage_ov()
	_lobby_ov()
	_buffet_ov()
	_kitchen_ov()
	_security_ov()
	_slots_ov()
	_main_ov()
	_pit_ov()
	_lounge_ov()
	_detail_pass()
	_detail_pass_2()
	_finish()


# --- Kits, lamps, labels ------------------------------------------------------------

## Switch the kits things go into (one set per room, so each room is culled on its own).
func use(room: String) -> void:
	_shift = Vector2.ZERO
	_off = b.SHIFT.get(room, Vector2.ZERO)
	if not _sets.has(room):
		var f := Kit.new()
		f.name = "Ov%sFurniture" % room
		var i := Kit.new()
		i.name = "Ov%sItems" % room
		var c := Kit.new()
		c.name = "Ov%sCeiling" % room
		_kits.append([f, b._props, true])
		_kits.append([i, b._decor, false])
		_kits.append([c, b._decor, true])   # or the moon shines in through the roof
		_sets[room] = [f, i, c]
	var s: Array = _sets[room]
	_furn = s[0]
	_items = s[1]
	_floor = s[1]
	_ceil = s[2]


func lamp(name: String, x: float, y: float, z: float, color: Color, energy: float, reach: float, group := "") -> void:
	var l := OmniLight3D.new()
	l.name = name
	l.light_color = color
	l.light_energy = energy * b.LAMP_EVEN
	l.omni_range = reach
	l.omni_attenuation = b.LAMP_FADE
	l.light_volumetric_fog_energy = b.LAMP_FOG
	l.light_specular = 0.22   # a full one is a white ball on every polished floor
	l.position = P(x, y, z)
	b._add(_lamps, l)
	if group != "":
		l.add_to_group(group, true)


## A sign that reads from the side `yaw` turns it to (0: from the south, PI: north,
## -PI/2: west, PI/2: east).
func label(text: String, x: float, y: float, z: float, yaw: float, color: Color, size := 64) -> void:
	var l := Label3D.new()
	l.name = "Sign" + text.replace(" ", "")
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = color
	l.shaded = false
	l.double_sided = false
	l.position = P(x, y, z)
	l.rotation.y = yaw
	b._add(b._decor, l)


## Boxes round an ellipse (table rails, fountain rims): `w` wide, `h` tall.
func ring(k: Kit, m: Material, cx: float, cy: float, z: float, rx: float, ry: float, n: int, w: float, h: float) -> void:
	for i in n:
		var p0 := Vector2(cx + cos(TAU * i / n) * rx, cy + sin(TAU * i / n) * ry)
		var p1 := Vector2(cx + cos(TAU * (i + 1) / n) * rx, cy + sin(TAU * (i + 1) / n) * ry)
		var q := (p0 + p1) * 0.5
		box(k, null, q.x, q.y, z, p0.distance_to(p1) + 0.03, w, h, (p1 - p0).angle())
	var f := X(cx, cy, z)
	var e := minf(minf(w, h) * 0.3, 0.02)
	var o := w * 0.5
	var outline := [Vector2(o, 0), Vector2(o, h - e), Vector2(o - e * 0.3, h - e * 0.3), Vector2(o - e, h), Vector2(e - o, h), Vector2(e * 0.3 - o, h - e * 0.3), Vector2(-o, h - e), Vector2(-o, 0)]
	var rows: Array = []
	var sides := maxi(n, 40)
	for p: Vector2 in outline:
		var row: Array = []
		for i in sides + 1:
			var a := TAU * (i % sides) / sides
			row.append(f * Vector3(cos(a) * (rx + p.x), p.y, -sin(a) * (ry + p.x)))
		rows.append(row)
	k.sheet(rows.slice(0, 4))
	k.sheet(rows.slice(4, 8))
	k.sheet(rows.slice(3, 5))
	k._waiting[0][4] = 1.0
	k._waiting[1][4] = 1.0
	k._waiting[2][4] = 1.0
	k.flush(m, f.origin)


# --- Materials ------------------------------------------------------------------------

func marble() -> Material: return M("OvMarble", Color(0.58, 0.56, 0.52), 0.42, 0.0, true)
func dark_marble() -> Material: return M("OvDarkMarble", Color(0.13, 0.12, 0.12), 0.2, 0.0, true)
func gold() -> Material: return M("OvGold", Color(0.78, 0.6, 0.29), 0.42)
func crown_c() -> Material: return M("OvCrown", Color(0.72, 0.6, 0.42), 0.5, 0.0, true)
func base_c() -> Material: return M("OvBaseboard", Color(0.06, 0.04, 0.03), 0.5, 0.0, true)
func concrete() -> Material: return M("OvConcrete", Color(0.42, 0.42, 0.41), 0.9, 0.0, true)
func ceiling_c() -> Material: return M("OvCeiling", Color(0.24, 0.2, 0.17), 0.9, 0.0, true)
func blood() -> Material: return M("OvBlood", Color(0.22, 0.015, 0.015), 0.3)
func old_blood() -> Material: return M("OvOldBlood", Color(0.16, 0.05, 0.035), 0.8)
func crack() -> Material: return M("OvCrack", Color(0.05, 0.045, 0.045), 0.9)
func bulb(on := true) -> Material:
	return M("OvBulb", Color(1.0, 0.78, 0.45), 0.3, 3.0) if on else M("OvBulbDead", Color(0.35, 0.32, 0.28), 0.3)
func tube(on := true) -> Material:
	return M("OvTube", Color(0.85, 0.95, 1.0), 0.2, 2.2) if on else M("OvTubeDead", Color(0.4, 0.42, 0.44), 0.3)


func panel_c(room: String) -> Material:
	match room:
		"Lobby": return M("OvPanelLobby", Color(0.2, 0.11, 0.065), 0.45, 0.0, true)
		"Buffet": return M("OvPanelBuffet", Color(0.33, 0.21, 0.11), 0.55, 0.0, true)
		"Slots": return M("OvPanelSlots", Color(0.05, 0.04, 0.05), 0.2, 0.0, true)
		"Pit": return M("OvPanelPit", Color(0.25, 0.08, 0.05), 0.45, 0.0, true)
		"Lounge": return M("OvPanelLounge", Color(0.17, 0.028, 0.048), 0.9, 0.0, true)
	return M("OvPanelMain", Color(0.17, 0.042, 0.042), 0.5, 0.0, true)


# --- Walls --------------------------------------------------------------------------------

func _trim_walls() -> void:
	for w: CSGBox3D in b.wall_room:
		var room: String = b.wall_room[w]
		use(room)
		var along_x := w.size.x > w.size.z
		var c := Vector2(w.position.x, -w.position.z) - _off
		var length: float = w.size.x if along_x else w.size.z
		var t: float = w.size.z if along_x else w.size.x
		var z0: float = w.position.y - w.size.y * 0.5
		var z1: float = w.position.y + w.size.y * 0.5
		for sgn in [-1.0, 1.0]:
			var nrm := Vector2(0.0, sgn) if along_x else Vector2(sgn, 0.0)
			var fc: Vector2 = c + nrm * (t * 0.5)
			var probe: Vector2 = fc + nrm * 0.6
			if b.plan_room(probe.x, probe.y) == room:
				_trim_face(room, fc, nrm, length, z0, z1)


## One face of a wall segment: `fc` is the middle of the face, `nrm` points into the room.
func _trim_face(room: String, fc: Vector2, nrm: Vector2, length: float, z0: float, z1: float) -> void:
	var f := X(fc.x, fc.y, z0, face(fc.x, fc.y, fc.x + nrm.x, fc.y + nrm.y))
	var hw := length * 0.5
	var wall_h := z1 - z0
	_holes = _window_holes(room, f, nrm, hw)
	match room:
		"Garage":
			# Hazard stripes along the bottom, a grey band over them.
			var n := int(length / 0.6)
			for i in n:
				var m := M("OvHazardY", Color(0.85, 0.65, 0.05), 0.7, 0.0, true) if i % 2 == 0 else M("OvHazardK", Color(0.04, 0.04, 0.04), 0.7, 0.0, true)
				_strip(f, m, -hw + (i + 0.5) * length / n, length / n, 0.0, 0.4, 0.025)
			_strip(f, M("OvGarageBand", Color(0.3, 0.3, 0.32), 0.8, 0.0, true), 0.0, length, 0.4, 0.5, 0.02)
		"Kitchen":
			_strip(f, M("OvTile", Color(0.8, 0.82, 0.78), 0.25, 0.0, true), 0.0, length, 0.1, 1.6, 0.015)
			_strip(f, steel(), 0.0, length, 1.6, 1.66, 0.03)
			_strip(f, base_c(), 0.0, length, 0.0, 0.12, 0.025)
		"Security", "Offices":
			_strip(f, M("OvKick", Color(0.16, 0.17, 0.17), 0.6), 0.0, length, 0.0, 0.12, 0.02)
			_strip(f, M("OvRailGrey", Color(0.3, 0.34, 0.32), 0.5), 0.0, length, 0.95, 1.0, 0.03)
		_:
			var panel := panel_c(room)
			var lift := 0.15 if room == "Lounge" else 0.0
			_strip(f, base_c(), 0.0, length, 0.0, 0.2, 0.045)
			_strip(f, panel, 0.0, length, 0.2, 1.15 + lift, 0.025)
			# Raised panels in the wainscot.
			var np := int(length / 1.2)
			for i in np:
				_strip(f, panel, -hw + (i + 0.5) * length / np, length / np - 0.2, 0.32, 1.03 + lift, 0.04)
			_strip(f, brass(), 0.0, length, 1.15 + lift, 1.22 + lift, 0.06)
			_strip(f, crown_c(), 0.0, length, wall_h - 0.25, wall_h, 0.1)
			_strip(f, gold(), 0.0, length, wall_h - 0.29, wall_h - 0.25, 0.06)
			# Pilasters with a sconce on every other one (a few dead).
			var count := int(length / 6.0)
			_wall_panels(f, room, length, count, wall_h)
			for i in count:
				var a := -hw + (i + 0.5) * length / count
				if absf(a) > hw - 1.0:
					continue
				var at: Vector2 = fc + Vector2(-nrm.y, nrm.x) * a
				var blocked := false
				for k in WALL_KEEP:
					if at.distance_to(k) < 1.8:
						blocked = true
				for d in b.DOORS:
					if d[0] == room and at.distance_to(Vector2(d[1], d[2])) < float(d[4]) * 0.5 + 1.2:
						blocked = true
				if blocked:
					continue
				_strip(f, panel, a, 0.5, 0.0, wall_h, 0.14)
				_strip(f, base_c(), a, 0.6, 0.0, 0.32, 0.18)
				_strip(f, gold(), a, 0.62, wall_h - 0.55, wall_h - 0.3, 0.2)
				if i % 2 == 0:
					var on := rng.randf() > 0.25
					var sz := 2.5 if wall_h < 4.5 else 2.6
					wall_lamp(f.translated_local(Vector3(a, sz + 0.02, -0.14)), on, 0.2)

	_holes = []


## The ROOM_WINDOWS on this face, frame included: the trim stops round them. (The wall
## itself is still whole here; casino_windows.gd cuts it.)
func _window_holes(room: String, f: Transform3D, nrm: Vector2, hw: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var edge := 0.08
	for w: Array in b.ROOM_WINDOWS:
		if w[0] != room or (w[3] as Vector2).dot(nrm) > -0.5:
			continue
		var at := f.affine_inverse() * P(w[1], w[2], 0.0)
		if absf(at.x) < hw and absf(at.z) < 0.5:
			out.append(Rect2(at.x - b.WINDOW_W * 0.5 - edge, b.WINDOW_SILL - edge, b.WINDOW_W + edge * 2.0, b.WINDOW_TOP - b.WINDOW_SILL + edge * 2.0))
	return out


## Papered panels in gilt mouldings over the wainscot, two between pilasters.
func _wall_panels(f: Transform3D, room: String, length: float, count: int, wall_h: float) -> void:
	var paper := M("OvPaper" + room, {"Lobby": Color(0.52, 0.39, 0.23), "Buffet": Color(0.55, 0.42, 0.2), "Slots": Color(0.32, 0.15, 0.37),
			"Pit": Color(0.16, 0.34, 0.23), "Lounge": Color(0.27, 0.115, 0.15)}.get(room, Color(0.32, 0.125, 0.105)), 0.85, 0.0, true)
	var stripe := M("OvPaperStripe" + room, (paper as StandardMaterial3D).albedo_color.darkened(0.1), 0.85, 0.0, true)
	var n := count * 2 if count else maxi(1, int(round(length / 3.0)))
	var pitch := length / n
	var w := pitch - 1.15
	if w < 0.5:
		return
	for i in n:
		var a := -length * 0.5 + (i + 0.5) * pitch
		_panels.append(f * Vector3(a, 0, 0))
		if _holes.any(func(o: Rect2) -> bool: return absf(o.get_center().x - a) < w * 0.5 and o.size.x > w - 0.6):
			continue   # a window takes its place
		var z0 := 1.5
		var z1 := wall_h - 0.5
		_strip(f, paper, a, w, z0, z1, 0.008)
		var ns := int(w / 0.3)
		for k in ns:
			_strip(f, stripe, a + (k - (ns - 1) * 0.5) * w / ns, 0.11, z0, z1, 0.0095)
		for e in [-1.0, 1.0]:
			_strip(f, gold(), a + e * w * 0.5, 0.045, z0, z1, 0.03)
			_strip(f, gold(), a + e * (w * 0.5 - 0.1), 0.012, z0 + 0.1, z1 - 0.1, 0.014)
		for z in [z0, z1]:
			_strip(f, gold(), a, w + 0.045, z - 0.0225, z + 0.0225, 0.03)


## A strip on a wall face, from along-wall `a` (centre) `w` long, z0..z1 up, `d` proud.
func _strip(f: Transform3D, m: Material, a: float, w: float, z0: float, z1: float, d: float) -> void:
	if _holes.is_empty():
		lbox(_furn, m, f, Vector3(a, (z0 + z1) * 0.5, -d * 0.5), Vector3(w, z1 - z0, d))
		return
	var parts: Array[Rect2] = [Rect2(a - w * 0.5, z0, w, z1 - z0)]
	for o in _holes:
		var left: Array[Rect2] = []
		for r in parts:
			if not r.intersects(o):
				left.append(r)
				continue
			for q: Rect2 in [Rect2(r.position, Vector2(o.position.x - r.position.x, r.size.y)), Rect2(o.end.x, r.position.y, r.end.x - o.end.x, r.size.y)]:
				if q.size.x > 0.02:
					left.append(q)
			var x0 := maxf(r.position.x, o.position.x)
			var x1 := minf(r.end.x, o.end.x)
			for q: Rect2 in [Rect2(x0, r.position.y, x1 - x0, o.position.y - r.position.y), Rect2(x0, o.end.y, x1 - x0, r.end.y - o.end.y)]:
				if q.size.y > 0.01:
					left.append(q)
		parts = left
	for r in parts:
		lbox(_furn, m, f, Vector3(r.get_center().x, r.get_center().y, -d * 0.5), Vector3(r.size.x, r.size.y, d))


func _doorways() -> void:
	for d in b.DOORS:
		var x: float = d[1]
		var y: float = d[2]
		var along_x: bool = d[3]
		var w: float = d[4]
		var side := Vector2(1, 0) if along_x else Vector2(0, 1)    # along the wall
		var nrm := Vector2(0, 1) if along_x else Vector2(1, 0)
		use(d[0])
		if d[5] == "staff":
			_staff_door(x, y, along_x, w)
			continue
		var depth := 1.0
		var fz := LZ if y >= 29.0 else 0.0   # the stairs open onto the lounge floor
		for e in [-1.0, 1.0]:
			var p: Vector2 = Vector2(x, y) + side * e * (w * 0.5 + 0.35)
			var sx := 0.7 if along_x else depth
			var sy := depth if along_x else 0.7
			box(_furn, marble(), p.x, p.y, fz, sx, sy, H)
			box(_furn, dark_marble(), p.x, p.y, fz, sx + 0.08, sy + 0.08, 0.4)
			box(_furn, gold(), p.x, p.y, fz + 3.1, sx + 0.06, sy + 0.06, 0.12)
			box(_furn, dark_marble(), p.x, p.y, fz + 3.22, sx + 0.1, sy + 0.1, 0.25)
			solid(p.x, p.y, fz, sx + 0.08, sy + 0.08, H)
			# Sconces on both faces of each pillar.
			for s in [-1.0, 1.0]:
				var q: Vector2 = p + nrm * s * (depth * 0.5 + 0.05)
				var on := rng.randf() > 0.2
				wall_lamp(X(q.x, q.y, fz + 2.45, face(q.x, q.y, q.x + nrm.x * s, q.y + nrm.y * s)).translated_local(Vector3(0, 0, 0.05)), on, 0.16)
		if d[5] != "open":
			var span := w + 1.4
			solid(x, y, 3.5, span if along_x else depth, depth if along_x else span, H - 3.5)
			box(_furn, marble(), x, y, 3.55, span if along_x else depth, depth if along_x else span, H - 3.55)
			box(_furn, gold(), x, y, 3.5, (w if along_x else depth + 0.02), (depth + 0.02 if along_x else w), 0.05)
		# Marble threshold with brass edges: where the buyable doors go.
		var tw := w if along_x else depth + 0.4
		var td := depth + 0.4 if along_x else w
		var z := fz
		box(_items, M("OvDoorDark", Color(0.13, 0.12, 0.12), 0.6, 0.0, true), x, y, z, tw, td, 0.012)
		for e in [-1.0, 1.0]:
			var q: Vector2 = Vector2(x, y) + nrm * e * (depth * 0.5 + 0.2)
			box(_items, M("OvInlay", Color(1.0, 0.75, 0.25), 0.3, 0.8), q.x, q.y, z, w if along_x else 0.05, 0.05 if along_x else w, 0.016)
			# A band of light stone inside each edge.
			var r: Vector2 = Vector2(x, y) + nrm * e * (depth * 0.5 + 0.02)
			box(_items, M("OvDoorLight", Color(0.6, 0.57, 0.52), 0.6, 0.0, true), r.x, r.y, z, w - 0.1 if along_x else 0.13, 0.13 if along_x else w - 0.1, 0.0145)
		# Diamonds of light and red marble down the middle, brass between, some cracked.
		var n := int(w / 0.75)
		for i in n:
			var c: Vector2 = Vector2(x, y) + side * (i - (n - 1) * 0.5) * (w - 0.2) / n
			box(_items, M("OvDoorBrass", Color(0.6, 0.45, 0.2), 0.7), c.x, c.y, z, 0.53, 0.53, 0.0135, PI * 0.25)
			box(_items, M("OvDoorLight", Color(0.6, 0.57, 0.52), 0.6, 0.0, true) if i % 2 == 0 else M("OvRedMarble", Color(0.36, 0.1, 0.08), 0.6, 0.0, true), c.x, c.y, z, 0.49, 0.49, 0.0145, PI * 0.25)
			box(_items, M("OvDoorDark", Color(0.13, 0.12, 0.12), 0.6, 0.0, true), c.x, c.y, z, 0.17, 0.17, 0.0155, PI * 0.25)
			if (i * 7 + n) % 5 == 0:
				box(_items, crack(), c.x, c.y, z, 0.55, 0.008, 0.017, 0.5 + i)
		# The neon over it hangs on a dark board, so nothing behind muddles it.
		var words := maxi(String(d[6]).length(), String(d[7]).length())
		if words:
			var bw := words * 0.25 + 0.35
			box(_furn, M("HallSignBack", Color(0.05, 0.04, 0.04), 0.5), x, y, 2.9, bw if along_x else 0.34, 0.34 if along_x else bw, 0.6)
			for bz in [2.88, 3.44]:
				box(_furn, gold(), x, y, bz, bw + 0.06 if along_x else 0.38, 0.38 if along_x else bw + 0.06, 0.04)


## A service doorway: a steel frame, plain wall over it, a kick-worn threshold.
func _staff_door(x: float, y: float, along_x: bool, w: float) -> void:
	var st := M("DoorSteel", Color(0.32, 0.35, 0.34), 0.5, 0.0, true)
	var yaw := 0.0 if along_x else PI * 0.5
	var f := X(x, y, 0.0, yaw)
	for e in [-1.0, 1.0]:
		lbox(_furn, st, f, Vector3(e * (w * 0.5 - 0.02), 1.35, 0), Vector3(0.12, 2.7, 0.42))
		_furn.solid(f.translated_local(Vector3(e * (w * 0.5 - 0.02), 1.35, 0)), Vector3(0.12, 2.7, 0.42))
	lbox(_furn, st, f, Vector3(0, 2.75, 0), Vector3(w + 0.08, 0.1, 0.42))
	lbox(_furn, M("StaffWall", Color(0.5, 0.52, 0.48), 0.85, 0.0, true), f, Vector3(0, 3.4, 0), Vector3(w + 0.02, 1.2, 0.28))
	_furn.solid(f.translated_local(Vector3(0, 3.35, 0)), Vector3(w, 1.3, 0.3))
	lbox(_items, steel(), f, Vector3(0, 0.005, 0), Vector3(w - 0.14, 0.01, 0.5))
	for e in [-1.0, 1.0]:
		lbox(_items, M("OvInlay", Color(1.0, 0.75, 0.25), 0.3, 0.8), f, Vector3(0, 0.007, e * 0.27), Vector3(w - 0.14, 0.014, 0.04))


# --- Ceilings -----------------------------------------------------------------------------------

func _ceilings() -> void:
	# [room, x0, y0, x1, y1, height, style]
	var rooms := [
		["Lobby", -12, -21, 12, 0, H, "coffer"],   # the garage's ceilings: casino_garage_levels.gd
		["Buffet", -30, -21, -12, 0, H, "coffer"], ["Kitchen", -45, -21, -30, 0, H, "tiles"],
		["Security", 12, -21, 30, 0, H, "tiles"], ["Offices", 30, -21, 45, 0, H, "tiles"],
		["Slots", -45, 0, -18, 30, H, "coffer"], ["Pit", 18, 0, 45, 30, H, "coffer"],
		["Main", -18, 0, 18, 30, HIGH, "grand"], ["Lounge", -15, 30, 15, 54, HIGH, "grand"],
	]
	for r in rooms:
		use(r[0])
		var x0: float = r[1]
		var y0: float = r[2]
		var x1: float = r[3]
		var y1: float = r[4]
		var z: float = r[5]
		var cx := (x0 + x1) * 0.5
		var cy := (y0 + y1) * 0.5
		box(_ceil, ceiling_c() if r[6] != "tiles" else M("OvTileCeil", Color(0.38, 0.38, 0.355), 0.9, 0.0, true), cx, cy, z, x1 - x0, y1 - y0, 0.25)
		_ceil.solid(X(cx, cy, z).translated_local(Vector3(0, 0.125, 0)), Vector3(x1 - x0, 0.25, y1 - y0))
		match r[6]:
			"concrete":
				for by in [-36.0, -27.0]:
					box(_ceil, concrete(), cx, by, z - 0.6, x1 - x0, 0.8, 0.6)
				for bx in [-15.0, -5.25, 5.25, 15.0]:
					box(_ceil, concrete(), bx, cy, z - 0.35, 0.5, y1 - y0, 0.35)
				# Fluorescent tubes in rows between the beams, some dead.
				for ty in [-39.0, -31.5, -24.0]:
					for tx in [-20.0, -10.0, 0.0, 10.0, 20.0]:
						var on := rng.randf() > 0.3
						box(_ceil, M("OvFixture", Color(0.6, 0.6, 0.62), 0.5), tx, ty, z - 0.1, 0.25, 1.3, 0.1)
						box(_items, tube(on), tx, ty, z - 0.14, 0.1, 1.2, 0.05)
			"coffer":
				var beam := panel_c(r[0])
				var nx := int((x1 - x0) / 3.0)
				for i in range(1, nx):
					box(_ceil, beam, x0 + i * (x1 - x0) / nx, cy, z - 0.3, 0.3, y1 - y0, 0.3)
				var ny := int((y1 - y0) / 3.0)
				for i in range(1, ny):
					box(_ceil, beam, cx, y0 + i * (y1 - y0) / ny, z - 0.3, x1 - x0, 0.3, 0.3)
				for i in range(1, nx):
					box(_ceil, gold(), x0 + i * (x1 - x0) / nx, cy, z - 0.32, 0.06, y1 - y0, 0.02)
			"tiles":
				var grid := M("OvTBar", Color(0.75, 0.75, 0.73), 0.5)
				var xi := x0 + 0.6
				while xi < x1:
					box(_ceil, grid, xi, cy, z - 0.02, 0.03, y1 - y0, 0.02)
					xi += 1.2
				var yi := y0 + 0.6
				while yi < y1:
					box(_ceil, grid, cx, yi, z - 0.02, x1 - x0, 0.03, 0.02)
					yi += 1.2
				# Light panels, some dead; a few missing tiles, one hanging down by a wire.
				var px := x0 + 2.4
				while px < x1 - 1.0:
					var py := y0 + 2.4
					while py < y1 - 1.0:
						var on := rng.randf() > 0.25
						box(_items, M("OvPanelLight", Color(0.9, 0.97, 1.0), 0.3, 1.6) if on else M("OvPanelDead", Color(0.45, 0.47, 0.48), 0.4), px, py, z - 0.025, 1.1, 0.55, 0.02)
						py += 4.2
					px += 3.6
				for i in 4:
					var hx := snappedf(rng.randf_range(x0 + 1.5, x1 - 1.5), 1.2) + 0.0
					var hy := snappedf(rng.randf_range(y0 + 1.5, y1 - 1.5), 1.2) + 0.0
					box(_ceil, M("OvHole", Color(0.01, 0.01, 0.01), 1.0), hx, hy, z - 0.005, 1.14, 1.14, 0.004)
					if i == 0:
						var hf := X(hx + 0.3, hy, z - 0.7, 0.3) * Transform3D(Basis(Vector3.RIGHT, 1.1), Vector3.ZERO)
						_items.box(M("OvTileCeil", Color(0.38, 0.38, 0.355), 0.9, 0.0, true), hf, Vector3(1.15, 0.02, 1.15))
						cyl(_items, black(), hx - 0.2, hy, z - 1.1, 0.008, 1.1, 4)
			"grand":
				# Deep coffers with gold edges.
				var gb := M("OvGrandBeam", Color(0.2, 0.06, 0.06), 0.5, 0.0, true)
				var nx := int((x1 - x0) / 4.5)
				for i in range(1, nx):
					var bx := x0 + i * (x1 - x0) / nx
					box(_ceil, gb, bx, cy, z - 0.45, 0.45, y1 - y0, 0.45)
					box(_ceil, gold(), bx, cy, z - 0.47, 0.5, y1 - y0, 0.03)
				var ny := int((y1 - y0) / 4.5)
				for i in range(1, ny):
					var by := y0 + i * (y1 - y0) / ny
					box(_ceil, gb, cx, by, z - 0.45, x1 - x0, 0.45, 0.45)
					box(_ceil, gold(), cx, by, z - 0.47, x1 - x0, 0.5, 0.03)
	_clerestory()


## The main floor is a double-height hall: its walls go on up to the ceiling
## above the 4 m rooms around it, panelled, with a cornice at 4 m. The lounge
## looks out over it from its balcony.
func _clerestory() -> void:
	use("Main")
	var upper := M("OvUpperWall", Color(0.16, 0.05, 0.05), 0.7, 0.0, true)
	var faces := [
		# [x0, y0, x1, y1 of the wall, inward normal]
		[-18.15, 0.0, -17.85, 30.0, Vector2(1, 0)], [17.85, 0.0, 18.15, 30.0, Vector2(-1, 0)],
		[-18.0, -0.15, 18.0, 0.15, Vector2(0, 1)],
		[-18.0, 29.85, -15.0, 30.15, Vector2(0, -1)], [15.0, 29.85, 18.0, 30.15, Vector2(0, -1)],
	]
	for fw in faces:
		var x0: float = fw[0]
		var y0: float = fw[1]
		var x1: float = fw[2]
		var y1: float = fw[3]
		var nrm: Vector2 = fw[4]
		var cx := (x0 + x1) * 0.5
		var cy := (y0 + y1) * 0.5
		box(_ceil, upper, cx, cy, H, x1 - x0, y1 - y0, HIGH - H)
		var length := maxf(x1 - x0, y1 - y0)
		var fc := Vector2(cx, cy) + nrm * 0.15
		var f := X(fc.x, fc.y, H, face(fc.x, fc.y, fc.x + nrm.x, fc.y + nrm.y))
		lbox(_ceil, crown_c(), f, Vector3(0, 0.15, -0.15), Vector3(length, 0.3, 0.3))
		lbox(_ceil, gold(), f, Vector3(0, 0.32, -0.12), Vector3(length, 0.04, 0.24))
		# Tall panels framed in gold between pilasters.
		var n := int(length / 4.5)
		for i in n:
			var a := -length * 0.5 + (i + 0.5) * length / n
			lbox(_ceil, M("OvUpperPanel", Color(0.1, 0.03, 0.04), 0.4, 0.0, true), f, Vector3(a, 1.6, -0.03), Vector3(length / n - 1.0, 2.0, 0.04))
			for e in [-1.0, 1.0]:
				lbox(_ceil, gold(), f, Vector3(a + e * (length / n - 1.0) * 0.5, 1.6, -0.05), Vector3(0.05, 2.05, 0.05))
			lbox(_ceil, gold(), f, Vector3(a, 0.58, -0.05), Vector3(length / n - 0.95, 0.05, 0.05))
			lbox(_ceil, gold(), f, Vector3(a, 2.62, -0.05), Vector3(length / n - 0.95, 0.05, 0.05))


# --- Fixtures ----------------------------------------------------------------------------------------

## A crystal chandelier hanging from `top`, its middle `drop` below it. Fallen:
## lying on its side on the floor, with debris round it.
func chandelier(x: float, y: float, top: float, drop: float, size := 1.0, fallen := false) -> void:
	var base: Transform3D
	if fallen:
		base = X(x, y, 0.35 * size, 0.6) * Transform3D(Basis(Vector3.FORWARD, 1.25), Vector3.ZERO)
	else:
		base = X(x, y, top - drop, 0.0)
		cyl(_furn, gold(), x, y, top - drop + 0.3 * size, 0.012, drop - 0.3 * size, 6)   # chain
		cyl(_furn, gold(), x, y, top - 0.06, 0.18, 0.06, 12)                              # ceiling rose
	_furn.cyl(gold(), base.translated_local(Vector3(0, -0.35 * size, 0)), 0.05 * size, 0.05 * size, 0.7 * size, 8)
	_furn.cyl(gold(), base.translated_local(Vector3(0, -0.42 * size, 0)), 0.02, 0.1 * size, 0.08 * size, 8)
	for tier in 2:
		var n := 10 if tier == 0 else 6
		var r := (0.75 if tier == 0 else 0.45) * size
		var hz := (0.0 if tier == 0 else 0.3) * size
		_furn.cyl(gold(), base.translated_local(Vector3(0, hz - 0.02, 0)), r * 0.25, r * 0.2, 0.05, 12)
		for i in n:
			var a := TAU * i / n + tier * 0.3
			if fallen and rng.randf() < 0.3:
				continue   # snapped off
			var dir := Vector3(cos(a), 0, sin(a))
			var arm := base * Transform3D(Basis(Vector3.UP, -a), dir * r * 0.5 + Vector3(0, hz, 0))
			_furn.box(gold(), arm, Vector3(r, 0.025, 0.025))
			var tip := base.translated_local(dir * r + Vector3(0, hz, 0))
			_furn.cyl(gold(), tip, 0.035, 0.045, 0.05, 8)
			_items.cyl(bulb(not fallen and rng.randf() > 0.15), tip.translated_local(Vector3(0, 0.05, 0)), 0.02, 0.012, 0.1, 6)
			_items.box(glass(), tip.translated_local(Vector3(0, -0.12, 0)), Vector3(0.03, 0.14, 0.03))
			_items.box(glass(), base.translated_local(dir * r * 0.6 + Vector3(0, hz - 0.18, 0)), Vector3(0.025, 0.2, 0.025))
	if fallen:
		solid(x, y, 0.0, 1.8 * size, 1.8 * size, 0.8)
		for i in 40:
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.5, 2.6) * size
			box(_floor, glass(), x + cos(a) * d, y + sin(a) * d, 0.0, rng.randf_range(0.02, 0.07), rng.randf_range(0.02, 0.06), 0.008, rng.randf() * TAU)
		for i in 6:
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.8, 2.0) * size
			box(_floor, gold(), x + cos(a) * d, y + sin(a) * d, 0.0, 0.35, 0.025, 0.025, rng.randf() * TAU)
		# The chain still hangs from the ceiling, snapped.
		cyl(_furn, gold(), x, y, top - 0.06, 0.18, 0.06, 12)
		cyl(_furn, gold(), x, y, top - 1.6, 0.012, 1.55, 6)


## A pendant lamp: a cord from the ceiling, a shade, a glowing underside.
func pendant(x: float, y: float, top: float, low: float, shade_m: Material, on := true) -> void:
	var f := X(x, y, low)
	cyl(_furn, black(), x, y, low + 0.27, 0.008, top - low - 0.27, 5)
	_furn.lathe(shade_m, f, [Vector2(0.325, 0.0), Vector2(0.318, 0.02), Vector2(0.27, 0.10), Vector2(0.17, 0.175), Vector2(0.08, 0.215), Vector2(0.055, 0.235), Vector2(0.05, 0.28), Vector2(0.02, 0.30), Vector2(0, 0.30)], 22)
	_items.lathe(M("OvShadeInside", Color(0.55, 0.52, 0.45), 0.6), f, [Vector2(0.03, 0.20), Vector2(0.16, 0.165), Vector2(0.26, 0.093), Vector2(0.310, 0.017), Vector2(0.325, 0.0)], 22)
	_items.lathe(bulb(on), f, [Vector2(0, 0.055), Vector2(0.03, 0.063), Vector2(0.045, 0.095), Vector2(0.038, 0.13), Vector2(0.02, 0.165), Vector2(0.018, 0.2)], 12)


func neon(x0: float, y0: float, x1: float, y1: float, z: float, color: Color, on := true) -> void:
	var m := M("OvNeon%s%s" % [color.to_html(false), "" if on else "Dead"], color if on else color.darkened(0.7), 0.2, 3.5 if on else 0.0)
	var d := Vector2(x1 - x0, y1 - y0)
	box(_items, m, (x0 + x1) * 0.5, (y0 + y1) * 0.5, z, d.length(), 0.05, 0.05, atan2(d.y, d.x))


## A framed picture: one of the eight in assets/textures/casino_art/paintings.png
## (make_casino_art.gd), taking turns. `hue` is only the sliver of mount round it.
func painting(x: float, y: float, z: float, yaw: float, w: float, h: float, hue: Color, tilt := 0.0) -> void:
	_picture(X(x, y, z, yaw) * Transform3D(Basis(Vector3.BACK, tilt), Vector3.ZERO), w, h, hue)


func _picture(f: Transform3D, w: float, h: float, hue: Color) -> void:
	var art: StandardMaterial3D = b._mat("CasinoPaintings", Color(0.9, 0.9, 0.9), 0.55, 0.0, false)
	art.albedo_texture = load("res://assets/textures/casino_art/paintings.png")
	var n: int = [0, 4, 6, 2, 7, 1, 5, 3][_art_n % 8]
	_art_n += 1
	# Cropped from the middle to the frame's shape, a little in from the cell's edge.
	var cell := Vector2(0.25, 0.5)
	var part := Vector2(1.0, h / w) if w > h else Vector2(w / h, 1.0)
	part *= 0.97
	var uv := Rect2(Vector2(n % 4, n / 4) * cell + cell * (Vector2.ONE - part) * 0.5, cell * part)
	lbox(_furn, M("OvCanvas%s" % hue.to_html(false), hue.darkened(0.55), 0.9), f, Vector3(0, 0, -0.03), Vector3(w, h, 0.03))
	_furn.quad(art, f.translated_local(Vector3(0, 0, -0.047)), w - 0.05, h - 0.05, uv)
	for e in [-1.0, 1.0]:
		lbox(_furn, gold(), f, Vector3(0, e * (h * 0.5 + 0.04), -0.05), Vector3(w + 0.16, 0.08, 0.06))
		lbox(_furn, gold(), f, Vector3(e * (w * 0.5 + 0.04), 0, -0.05), Vector3(0.08, h, 0.06))
		# A bead inside the frame, darker gilt.
		lbox(_furn, M("OvGiltDark", Color(0.42, 0.29, 0.11), 0.4), f, Vector3(0, e * (h * 0.5 - 0.012), -0.053), Vector3(w, 0.025, 0.02))
		lbox(_furn, M("OvGiltDark", Color(0.42, 0.29, 0.11), 0.4), f, Vector3(e * (w * 0.5 - 0.012), 0, -0.053), Vector3(0.025, h, 0.02))


## A mark cut from the sheet of blood (assets/textures/zombies/make_blood.py), `w` x `l` m, its top
## towards -y before it's turned. `cell`: 0-2 pools, 3 spatter, 4-5 drag marks, 6 footprints, 7 drops.
## (8 mm up: over the carpet runners.)
func blood_mark(x: float, y: float, z: float, yaw: float, w: float, l: float, cell: int) -> void:
	_floor.quad(load("res://resources/materials/blood_floor.tres"), X(x, y, z + 0.008, yaw) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO),
			w, l, Rect2(Vector2(cell % 4, cell / 4) * Vector2(0.25, 0.5), Vector2(0.25, 0.5)))


## Someone was dragged along here: streaks, with drops and footprints beside them.
func blood_trail(x0: float, y0: float, x1: float, y1: float, n: int, fresh := false) -> void:
	var gap := Vector2(x1 - x0, y1 - y0).length() / maxi(n - 1, 1)
	for i in n:
		var t := float(i) / float(maxi(n - 1, 1))
		var x := lerpf(x0, x1, t) + rng.randf_range(-0.15, 0.15)
		var y := lerpf(y0, y1, t) + rng.randf_range(-0.15, 0.15)
		var long := rng.randf_range(0.25, 0.5)
		var wide := rng.randf_range(0.12, 0.3)
		var yaw := atan2(y1 - y0, x1 - x0) + rng.randf_range(-0.4, 0.4)
		var z := 0.0045 + i * 0.0002
		if i % 3 == 0:
			blood_mark(x, y, z, lerp_angle(atan2(y1 - y0, x1 - x0), yaw, 0.35) + PI * 0.5, 0.35 + wide, maxf(gap * 3.0, 0.4) + long * 1.6, 4 if fresh else 5)
		elif i % 6 == 1:
			blood_mark(x, y, z, yaw, 0.9, 0.9, 3 if fresh else 7)
		elif i % 6 == 4:
			blood_mark(x, y, z, yaw - PI * 0.5, 1.0, 1.0, 6)


func pool(x: float, y: float, r: float, fresh := true) -> void:
	var turn := 0.0
	for i in 5:
		var a := rng.randf() * TAU
		turn = a + rng.randf_range(0.15, 0.35)
	blood_mark(x, y, 0.0055, turn, r * 3.6, r * 3.6, int(turn * 10.0) % (3 if fresh else 2))
	blood_mark(x, y, 0.005, turn * 2.0, r * 5.0, r * 5.0, 3 if fresh else 7)


func handprint(x: float, y: float, z: float, yaw: float) -> void:
	var f := X(x, y, z, yaw)
	lbox(_items, blood(), f, Vector3(0, 0, -0.005), Vector3(0.1, 0.12, 0.004))
	for i in 4:
		lbox(_items, blood(), f, Vector3(-0.04 + i * 0.027, 0.11, -0.005), Vector3(0.018, 0.08, 0.004))
	lbox(_items, blood(), f, Vector3(0, -0.2, -0.005), Vector3(0.05, 0.3, 0.003))   # a run


# --- Rooms ---------------------------------------------------------------------------------------------

func _garage_ov() -> void:
	use("Garage")
	# Cars (were plain blocks): same spots, sizes and colours.
	var paints := [M("OvCarRed", Color(0.55, 0.08, 0.08), 0.35), M("OvCarBlue", Color(0.12, 0.18, 0.45), 0.35),
			M("OvCarWhite", Color(0.5, 0.5, 0.48), 0.35)]
	# The last one moved south, off the ramp up to P2 (casino_garage_levels.gd).
	var spots := [[-19.5, -37.5], [-10.5, -39.0], [10.5, -38.25], [19.5, -36.75], [-19.5, -26.25], [19.5, -29.6]]
	for i in spots.size():
		var yaw := (0.0 if i % 2 == 0 else PI) + (0.14 if i == 4 else 0.0)
		_car(spots[i][0], spots[i][1], yaw, paints[i % 3], i == 4)
	# Concrete pillars: hazard bands, caps, bay letters.
	var n := 0
	for px in [-15.0, -5.25, 5.25, 15.0]:
		for py in [-36.0, -27.0]:
			for i in 4:
				var m := M("OvHazardY", Color(0.85, 0.65, 0.05), 0.7, 0.0, true) if i % 2 == 0 else M("OvHazardK", Color(0.04, 0.04, 0.04), 0.7, 0.0, true)
				box(_furn, m, px, py, i * 0.3, 0.84, 0.84, 0.3)
			box(_furn, concrete(), px, py, H - 0.35, 1.0, 1.0, 0.35)
			var letter := "ABCD"[n % 4] + str(1 + n / 4)
			label(letter, px, py - 0.43, 2.2, 0.0, Color(0.9, 0.85, 0.6), 96)
			label(letter, px, py + 0.43, 2.2, PI, Color(0.9, 0.85, 0.6), 96)
			n += 1
	_valet_booth()
	# Lane arrows painted toward the casino entrance.
	var paint := M("OvLanePaint", Color(0.85, 0.85, 0.8), 0.8, 0.0, true)
	for ay in [-38.0, -30.0]:
		box(_floor, paint, 0.0, ay, 0.004, 0.3, 2.0, 0.005)
		box(_floor, paint, -0.3, ay + 0.85, 0.004, 0.6, 0.18, 0.005, 0.75)
		box(_floor, paint, 0.3, ay + 0.85, 0.004, 0.6, 0.18, 0.005, -0.75)
	# A red glow over the way into the casino.
	lamp("GarageExit", 0.0, -22.2, 3.0, Color(1.0, 0.15, 0.1), 0.7, 4.5)
	# What happened: blood under the windows they came through, handprints on the
	# walls, torn tape on the door into the casino, a trail toward it.
	for wv in b.WINDOWS:
		var wn: Vector2 = wv[2]
		var inside := Vector2(wv[0], wv[1]) - wn * 0.8
		pool(inside.x, inside.y, 0.35, rng.randf() < 0.5)
		var along := Vector2(-wn.y, wn.x)
		var wall := Vector2(wv[0], wv[1]) - wn * 0.16
		for s in [-1.0, 1.0]:
			var hp: Vector2 = wall + along * s * rng.randf_range(1.0, 1.4)
			handprint(hp.x, hp.y, rng.randf_range(1.2, 1.7), face(hp.x, hp.y, hp.x - wn.x, hp.y - wn.y))
	blood_trail(-19.0, -31.8, -2.0, -22.0, 26)
	var tape := M("OvTape", Color(0.95, 0.8, 0.05), 0.6)
	for e in [-1.0, 1.0]:
		var f := X(e * 2.6, -21.55, 1.3, 0.0) * Transform3D(Basis(Vector3.BACK, e * 1.2), Vector3.ZERO)
		_items.box(tape, f.translated_local(Vector3(-e * 0.4, 0, 0)), Vector3(0.9, 0.07, 0.004))


func _car(x: float, y: float, yaw: float, paint: Material, wrecked := false) -> void:
	var f := X(x, y, 0.0, yaw)
	# As plain as can be for the navmesh: body, roof, bumpers, wheels.
	lbox(_furn, null, f, Vector3(0, 0.6, 0), Vector3(1.86, 0.5, 4.3))
	lbox(_furn, null, f, Vector3(0, 0.88, -1.45), Vector3(1.8, 0.08, 1.2))
	lbox(_furn, null, f, Vector3(0, 1.08, 0.25), Vector3(1.58, 0.46, 1.86))
	lbox(_furn, null, f, Vector3(0, 1.34, 0.25), Vector3(1.6, 0.07, 1.9))
	for sz in [-1.0, 1.0]:
		lbox(_furn, null, f, Vector3(0, 0.42, sz * 2.18), Vector3(1.9, 0.16, 0.12))
		for sx in [-1.0, 1.0]:
			var wheel := Vector3(0.98 if sx > 0 else -0.76, 0.33 if not (wrecked and sx > 0 and sz > 0) else 0.27, sz * 1.38)
			_furn.cyl(null, f * Transform3D(Basis(Vector3.BACK, PI * 0.5), wheel), 0.33, 0.33, 0.22, 14)
	if wrecked:
		_furn.box(null, f * Transform3D(Basis(Vector3.UP, -0.9), Vector3(-0.93, 0.0, -0.5)) * Transform3D(Basis(), Vector3(0.0, 0.75, 0.55)), Vector3(0.06, 0.65, 1.1))
	var burnt := paint.resource_name.contains("Charred")
	var how := Cars.BURNT if burnt else (Cars.WRECKED if wrecked else Cars.SOUND)
	Cars.new(self, _furn, _items).car(f, (paint as StandardMaterial3D).albedo_color, how, int(absf(x * 13.0 + y * 7.0)), wrecked)
	_furn.solid(f.translated_local(Vector3(0, 0.72, 0)), Vector3(1.95, 1.44, 4.4))
	if wrecked:
		# Glass on the ground under the driver's door, blood on the seat side.
		for i in 25:
			var gx := x - 1.2 + rng.randf_range(-0.6, 0.6)
			var gy := y + rng.randf_range(-1.5, 0.5)
			box(_floor, glass(), gx, gy, 0.0, 0.04, 0.03, 0.006, rng.randf() * TAU)
		pool(x - 1.5, y - 0.2, 0.3)


func _valet_booth() -> void:
	var wood_m := M("OvBoothWood", Color(0.55, 0.45, 0.22), 0.6, 0.0, true)
	var cx := 0.0
	var cy := -40.85
	for e in [-1.0, 1.0]:
		box(_furn, wood_m, cx + e * 1.95, cy, 0.0, 0.1, 1.7, 1.1)
		box(_furn, glass(), cx + e * 1.95, cy, 1.1, 0.04, 1.6, 1.0)
		box(_furn, brass(), cx + e * 1.95, cy + 0.82, 0.0, 0.1, 0.06, 2.15)
	box(_furn, wood_m, cx, cy + 0.8, 0.0, 3.8, 0.1, 1.05)                    # counter wall
	box(_furn, dark_wood(), cx, cy + 0.85, 1.05, 4.0, 0.35, 0.05)            # counter top
	box(_furn, M("OvValetRed", Color(0.65, 0.08, 0.07), 0.5, 0.0, true), cx, cy + 0.2, 2.15, 4.4, 2.2, 0.2)   # roof
	box(_furn, brass(), cx, cy + 1.3, 2.13, 4.4, 0.04, 0.24)
	label("VALET", cx, cy + 1.33, 2.25, 0.0, Color(1.0, 0.9, 0.6), 72)
	solid(cx, cy, 0.0, 4.0, 1.7, 2.35)


func _lobby_ov() -> void:
	use("Lobby")
	# Reception desk (was a plain block): walnut, raised panels, brass, a marble
	# top with cracks across it. Same footprint as before.
	var walnut := M("OvWalnut", Color(0.22, 0.12, 0.065), 0.45, 0.0, true)
	var walnut_l := M("OvWalnutLight", Color(0.3, 0.17, 0.09), 0.45, 0.0, true)
	box(_furn, walnut, 0.0, -5.25, 0.1, 10.0, 0.95, 0.94)
	box(_furn, black(), 0.0, -5.25, 0.0, 9.8, 0.85, 0.1)
	box(_furn, null, 0.0, -5.25, 1.04, 10.3, 1.15, 0.06)
	_furn.rbox(marble(), X(0.0, -5.25, 1.07), Vector3(10.3, 0.06, 1.15), 0.022, 2)
	for i in 8:
		box(_furn, walnut_l, -4.375 + i * 1.25, -5.74, 0.22, 1.05, 0.03, 0.72)
		box(_furn, brass(), -5.0 + i * 1.25, -5.74, 0.12, 0.05, 0.035, 0.9)
	box(_furn, brass(), 5.0, -5.74, 0.12, 0.05, 0.035, 0.9)
	box(_items, M("OvDeskGlow", Color(1.0, 0.66, 0.32), 0.3, 0.45), 0.0, -5.78, 0.97, 9.6, 0.02, 0.03)
	solid(0.0, -5.25, 0.0, 10.0, 1.0, 1.1)   # the old desk's footprint: the top's overhang is visual only
	for c in [[-3.6, -5.3, 0.4, 1.4], [1.2, -5.1, -0.2, 0.9], [2.0, -5.5, 0.9, 0.6]]:
		box(_items, crack(), c[0], c[1], 1.1, c[3], 0.008, 0.002, c[2])
	# Fountain: a marble rim and step round the basin, a cracked marble ring in the floor.
	cyl(_furn, null, 0.0, -13.5, 0.55, 1.94, 0.12, 28)
	_furn.lathe(marble(), X(0.0, -13.5, 0.0), [Vector2(2.0, 0.05), Vector2(2.0, 0.09), Vector2(1.93, 0.13), Vector2(1.85, 0.16), Vector2(1.82, 0.22), Vector2(1.82, 0.42), Vector2(1.85, 0.47), Vector2(1.90, 0.52),
			Vector2(1.94, 0.55), Vector2(1.955, 0.59), Vector2(1.955, 0.64), Vector2(1.94, 0.665), Vector2(1.915, 0.675), Vector2(1.74, 0.675), Vector2(1.715, 0.66), Vector2(1.70, 0.63), Vector2(1.70, 0.5)], 56)
	cyl(_items, dark_marble(), 0.0, -13.5, 0.0, 2.1, 0.06, 28)
	ring(_items, marble(), 0.0, -13.5, 0.0, 2.9, 2.9, 36, 0.5, 0.008)
	ring(_items, brass(), 0.0, -13.5, 0.0, 3.17, 3.17, 36, 0.04, 0.01)
	for i in 6:
		var a := rng.randf() * TAU
		box(_items, crack(), cos(a) * 2.9, -13.5 + sin(a) * 2.9, 0.008, 0.5, 0.01, 0.002, a + rng.randf_range(-0.5, 0.5))
	# Grand entrance: a red runner from the garage door to the fountain ring, torn.
	_runner(0.0, -21.2, 0.0, -16.7, 3.2)
	# The ATM: a steel casing with a lit screen.
	box(_furn, M("OvATMCase", Color(0.2, 0.21, 0.23), 0.35), 11.0, -1.1, 0.0, 1.06, 0.86, 1.84)
	box(_items, M("OvATMScreen", Color(0.3, 0.75, 1.0), 0.2, 1.4), 11.0, -1.54, 1.15, 0.6, 0.02, 0.4)
	box(_items, black(), 11.0, -1.56, 0.85, 0.35, 0.04, 0.2)
	box(_items, black(), 11.0, -1.55, 1.62, 0.9, 0.02, 0.18)
	label("ATM", 11.0, -1.57, 1.7, 0.0, Color(0.5, 0.85, 1.0), 48)
	# Paintings, one knocked crooked; a display case smashed open.
	painting(-11.84, -3.5, 2.2, -PI * 0.5, 2.0, 1.3, Color(0.6, 0.35, 0.2))
	painting(-11.84, -17.7, 2.3, -PI * 0.5, 1.6, 1.0, Color(0.3, 0.4, 0.55), 0.18)
	painting(11.84, -4.5, 2.2, PI * 0.5, 2.0, 1.3, Color(0.45, 0.2, 0.3))
	box(_furn, walnut, -9.2, -3.3, 0.0, 1.4, 0.7, 0.85)
	solid(-9.2, -3.3, 0.0, 1.4, 0.7, 0.85)
	for e in [-1.0, 1.0]:
		box(_furn, brass(), -9.2 + e * 0.68, -3.3, 0.85, 0.04, 0.68, 0.6)
	box(_furn, glass(), -9.2, -3.3, 1.43, 1.4, 0.7, 0.02)
	box(_items, M("OvVelvetPad", Color(0.35, 0.03, 0.06), 0.95), -9.2, -3.3, 0.85, 1.3, 0.6, 0.02)
	for i in 30:
		box(_floor, glass(), -9.2 + rng.randf_range(-1.2, 1.2), -3.3 + rng.randf_range(-1.4, 0.6), 0.0, 0.05, 0.04, 0.006, rng.randf() * TAU)
	# Blood: someone dragged from the desk to the security door.
	pool(3.5, -7.2, 0.45)
	blood_trail(3.8, -7.4, 11.0, -9.5, 22, true)
	# A suitcase burst open, clothes spilled.
	var case_m := M("OvSuitcase", Color(0.35, 0.22, 0.12), 0.5)
	box(_floor, case_m, -4.8, -15.8, 0.0, 0.8, 0.55, 0.12, 0.4)
	var lid := X(-4.8, -15.8, 0.0, 0.4) * Transform3D(Basis(Vector3.RIGHT, -1.9), Vector3(0, 0.12, 0.27))
	_floor.box(case_m, lid.translated_local(Vector3(0, 0, -0.27)), Vector3(0.8, 0.04, 0.55))
	for i in 5:
		box(_floor, M("OvCloth%d" % (i % 3), [Color(0.7, 0.7, 0.75), Color(0.2, 0.25, 0.45), Color(0.5, 0.1, 0.12)][i % 3], 0.95), -4.8 + rng.randf_range(-1.0, 0.6), -15.8 + rng.randf_range(-0.8, 0.8), 0.0, rng.randf_range(0.3, 0.5), rng.randf_range(0.2, 0.4), 0.02, rng.randf() * TAU)
	chandelier(0.0, -10.5, H, 0.75, 0.9)


## A torn red runner with a gold border, (x0, y0) to (x1, y1) along y, `w` wide.
func _runner(x0: float, y0: float, x1: float, y1: float, w: float) -> void:
	var red := M("OvRunner", Color(0.38, 0.04, 0.05), 0.95, 0.0, true)
	var cy := (y0 + y1) * 0.5
	var length := absf(y1 - y0)
	box(_items, red, x0, cy, 0.0, w, length, 0.008)
	for e in [-1.0, 1.0]:
		box(_items, M("OvRunnerGold", Color(0.65, 0.5, 0.2), 0.7, 0.0, true), x0 + e * (w * 0.5 - 0.12), cy, 0.0, 0.1, length, 0.01)
	for i in int(length / 3.0):
		var ty := minf(y0, y1) + rng.randf_range(0.5, length - 0.5)
		box(_items, M("OvTorn", Color(0.12, 0.08, 0.06), 1.0), x0 + rng.randf_range(-w * 0.35, w * 0.35), ty, 0.0, rng.randf_range(0.3, 0.8), rng.randf_range(0.15, 0.4), 0.011, rng.randf() * TAU)


func _buffet_ov() -> void:
	use("Buffet")
	# Serving lines: oak front panels on the customer side, brass, a tray rail.
	var oak := M("OvOak", Color(0.4, 0.26, 0.13), 0.5, 0.0, true)
	for ln in [[-4.5, -1.0], [-16.5, 1.0]]:
		var ly: float = ln[0]
		var s: float = ln[1]
		var fy := ly + s * 0.5
		box(_furn, black(), -21.0, fy + s * 0.01, 0.0, 8.0, 0.02, 0.12)
		for i in 6:
			var px := -21.0 - 4.0 + (i + 0.5) * 8.0 / 6.0
			box(_furn, oak, px, fy + s * 0.015, 0.16, 1.2, 0.03, 0.7)
			box(_furn, brass(), -25.0 + i * 8.0 / 6.0, fy + s * 0.02, 0.12, 0.04, 0.04, 0.85)
		box(_furn, chrome(), -21.0, fy + s * 0.28, 0.82, 8.0, 0.05, 0.04)
		box(_furn, chrome(), -21.0, fy + s * 0.28, 0.72, 8.0, 0.05, 0.04)
		for i in 5:
			box(_furn, chrome(), -25.0 + i * 2.0, fy + s * 0.15, 0.7, 0.03, 0.28, 0.03)
		solid(-21.0, fy + s * 0.15, 0.0, 8.0, 0.3, 0.86)
	# Pendant lamps over the dining tables, a warm pool of light.
	for t in [[-24.0, -10.5], [-18.0, -10.5]]:
		pendant(t[0], t[1], H, 2.4, M("OvBrassShade", Color(0.7, 0.5, 0.2), 0.3))
	lamp("BuffetPendants", -21.0, -10.5, 2.3, Color(1.0, 0.72, 0.4), 1.3, 7.0)
	# A tipped-over tray cart, food across the floor.
	var cf := X(-15.0, -12.5, 0.0, 0.4) * Transform3D(Basis(Vector3.FORWARD, 1.5), Vector3(0.0, 0.45, 0.0))
	_floor.box(steel(), cf, Vector3(0.9, 0.04, 0.55))
	_floor.box(steel(), cf.translated_local(Vector3(0, -0.4, 0)), Vector3(0.9, 0.04, 0.55))
	for i in 4:
		plate(-14.4 + rng.randf_range(-0.6, 0.8), -12.5 + rng.randf_range(-0.8, 0.8), 0.0)
	painting(-12.16, -14.0, 2.2, PI * 0.5, 1.8, 1.1, Color(0.5, 0.45, 0.2))
	pool(-26.0, -7.0, 0.5, false)


func _kitchen_ov() -> void:
	use("Kitchen")
	# Counter fronts: cabinet doors with handles.
	var door := M("OvCabinet", Color(0.62, 0.64, 0.66), 0.35, 0.0, true)
	var yy := -17.0
	while yy < -4.8:
		box(_furn, door, -43.48, yy + 0.3, 0.12, 0.03, 0.56, 0.76)
		box(_furn, chrome(), -43.45, yy + 0.5, 0.72, 0.03, 0.12, 0.03)
		yy += 0.62
	box(_furn, black(), -43.49, -10.85, 0.0, 0.02, 12.5, 0.12)
	# Ovens under both ranges, knobs along the front.
	for sy in [-10.875, -16.875]:
		for s in [-1.0, 1.0]:
			var fy: float = sy + s * 0.765
			for ox in [-37.0, -35.0]:
				box(_furn, steel(), ox, fy, 0.15, 1.6, 0.03, 0.55)
				box(_furn, glass(), ox, fy + s * 0.01, 0.3, 1.0, 0.02, 0.3)
				box(_furn, chrome(), ox, fy + s * 0.04, 0.76, 1.2, 0.04, 0.04)
			for k in 8:
				cyl(_items, black(), -37.75 + k * 0.5, fy + s * 0.02, 0.84, 0.03, 0.04, 8)
	# Walk-in freezer door, a bloody handprint on it.
	box(_furn, M("OvFreezerDoor", Color(0.72, 0.74, 0.76), 0.3, 0.0, true), -42.25, -0.88, 0.0, 1.3, 0.05, 2.2)
	box(_furn, chrome(), -41.75, -0.93, 0.9, 0.08, 0.06, 0.5)
	box(_items, M("OvFreezerSign", Color(0.2, 0.4, 0.75), 0.5), -42.25, -0.92, 2.25, 0.8, 0.01, 0.2)
	label("WALK-IN", -42.25, -0.93, 2.35, 0.0, Color(0.9, 0.95, 1.0), 40)
	handprint(-42.55, -0.93, 1.4, 0.0)
	handprint(-42.3, -0.93, 1.1, 0.0)
	# Knives, a cleaver in the prep island, blood on the floor under it.
	box(_items, chrome(), -38.5, -5.6, 0.92, 0.3, 0.04, 0.12, 0.3)
	pool(-37.7, -7.2, 0.4, false)
	blood_trail(-37.7, -7.2, -33.0, -4.2, 14)


func _security_ov() -> void:
	use("Security")
	# Security desk front panel; bezels behind the monitors; one screen smashed.
	box(_furn, M("OvDeskPanel", Color(0.18, 0.19, 0.21), 0.5), 21.0, -1.52, 0.1, 7.9, 0.03, 0.85)
	for i in 8:
		var x := 17.5 + i
		box(_furn, black(), x, -0.38, 0.95, 0.9, 0.06, 0.72)
		box(_furn, black(), x, -0.3, 0.0, 0.08, 0.08, 0.95)
		if i == 5:
			box(_items, black(), x, -0.62, 1.02, 0.8, 0.01, 0.6)
			for c in 3:
				box(_items, M("OvGlassCrack", Color(0.75, 0.8, 0.8), 0.2), x + rng.randf_range(-0.2, 0.2), -0.63, 1.1 + c * 0.15, 0.4, 0.004, 0.006, rng.randf_range(-0.8, 0.8))
	# Office desks (were plain blocks): top, drawer pedestal, legs, modesty panel.
	var top := M("OvOfficeTop", Color(0.3, 0.2, 0.12), 0.5, 0.0, true)
	var grey := M("OvOfficeGrey", Color(0.3, 0.31, 0.33), 0.4)
	use("Offices")
	for d in [[34.5, -4.5], [40.5, -4.5], [34.5, -12.0], [40.5, -12.0]]:
		var x: float = d[0]
		var y: float = d[1]
		box(_furn, top, x, y, 0.76, 2.0, 1.2, 0.04)
		box(_furn, grey, x + 0.72, y, 0.0, 0.5, 1.1, 0.76)
		for k in 3:
			box(_furn, chrome(), x + 0.72, y - 0.56, 0.18 + k * 0.24, 0.16, 0.02, 0.025)
			box(_furn, M("OvDrawerLine", Color(0.2, 0.2, 0.22), 0.5), x + 0.72, y - 0.555, 0.25 + k * 0.24, 0.48, 0.01, 0.008)
		box(_furn, grey, x - 0.95, y, 0.0, 0.05, 1.1, 0.76)
		box(_furn, grey, x, y + 0.55, 0.25, 1.9, 0.03, 0.5)
		solid(x, y, 0.0, 2.0, 1.2, 0.8)
	# Someone barricaded the office door from inside, then it gave way.
	var bf := X(32.2, -8.6, 0.0, 1.2) * Transform3D(Basis(Vector3.FORWARD, 1.45), Vector3(0, 0.4, 0))
	_floor.box(grey, bf, Vector3(1.6, 0.04, 0.8))
	box(_floor, M("OvMetal", Color(0.4, 0.4, 0.42), 0.4), 32.6, -2.2, 0.0, 0.6, 0.5, 1.2, 0.5)
	pool(36.5, -16.0, 0.5, false)
	painting(30.16, -14.5, 2.0, PI * 0.5, 1.2, 0.8, Color(0.3, 0.45, 0.35), -0.12)


func _slots_ov() -> void:
	use("Slots")
	# Neon along the tops of the walls, pink and cyan, a few tubes dead.
	for seg in [[-44.8, 0.3, -44.8, 29.7], [-44.7, 29.8, -18.4, 29.8], [-44.7, 0.2, -33.5, 0.2], [-28.0, 0.2, -18.4, 0.2]]:
		var n := 8
		for i in n:
			var t0 := float(i) / n
			var t1 := float(i + 1) / n - 0.01
			var on := rng.randf() > 0.15
			var col := Color(1.0, 0.2, 0.7) if i % 2 == 0 else Color(0.2, 0.85, 1.0)
			neon(lerpf(seg[0], seg[2], t0), lerpf(seg[1], seg[3], t0), lerpf(seg[0], seg[2], t1), lerpf(seg[1], seg[3], t1), 3.55, col, on)
	lamp("SlotsNeonN", -31.5, 28.5, 3.3, Color(1.0, 0.25, 0.7), 1.1, 9.0, "flicker_lamp")
	lamp("SlotsNeonS", -31.5, 1.5, 3.3, Color(0.25, 0.8, 1.0), 1.0, 9.0)
	label("JACKPOT", -31.5, 29.82, 3.1, PI, Color(1.0, 0.85, 0.2), 160)
	# Coins spilling from the toppled machine, its glass in pieces.
	for i in 25:
		box(_floor, glass(), -21.0 + rng.randf_range(-1.2, 1.2), 9.0 + rng.randf_range(-1.2, 1.2), 0.0, 0.05, 0.04, 0.006, rng.randf() * TAU)
	for i in 30:
		cyl(_floor, brass(), -20.0 + rng.randf_range(-1.5, 1.5), 9.5 + rng.randf_range(-1.5, 1.5), 0.0, 0.013, 0.003, 6)
	pool(-30.5, 14.0, 0.45)
	blood_trail(-30.5, 14.0, -30.5, 24.0, 18, true)


func _main_ov() -> void:
	use("Main")
	# Roulette tables: padded rails, a betting layout, a proper wheel.
	var rail := M("OvRail", Color(0.08, 0.05, 0.04), 0.4)
	var line := M("OvFeltLine", Color(0.9, 0.88, 0.8), 0.8)
	for t in [[-10.5, 6.0], [10.5, 6.0], [-10.5, 15.0], [10.5, 15.0]]:
		var cx: float = t[0]
		var cy: float = t[1]
		ring(_furn, rail, cx, cy, 0.92, 2.47, 1.39, 32, 0.14, 0.07)
		for c in 13:
			box(_items, line, cx - 0.6 + c * 0.2, cy, 0.931, 0.012, 1.3, 0.002)
		for r in 4:
			box(_items, line, cx + 0.6, cy - 0.65 + r * 0.433, 0.931, 2.4, 0.012, 0.002)
		var wx := cx - 1.6
		for k in 18:
			var a := TAU * k / 18.0
			box(_items, M("OvPocketR", Color(0.6, 0.05, 0.05), 0.4) if k % 2 == 0 else black(), wx + cos(a) * 0.46, cy + sin(a) * 0.46, 1.05, 0.14, 0.06, 0.01, a + PI * 0.5)
		cyl(_items, brass(), wx, cy, 1.05, 0.2, 0.12, 12, 0.04)
		box(_items, brass(), wx, cy, 1.15, 0.5, 0.025, 0.025, 0.3)
		box(_items, brass(), wx, cy, 1.15, 0.5, 0.025, 0.025, 0.3 + PI * 0.5)
	# Chandeliers in the double-height hall; one has come down beside the stairs.
	chandelier(-9.0, 10.5, HIGH, 3.1, 1.3)
	chandelier(9.0, 10.5, HIGH, 3.1, 1.3)
	chandelier(0.0, 6.0, HIGH, 3.0, 1.1)
	chandelier(8.0, 21.5, HIGH, 0.0, 1.3, true)
	lamp("MainMoon", 0.0, 15.0, 6.4, Color(0.55, 0.65, 1.0), 0.8, 22.0)
	# Runner from the lobby to the stairs, torn and stained.
	_runner(0.0, 0.3, 0.0, 17.8, 4.0)
	pool(1.2, 13.0, 0.5)
	blood_trail(1.2, 13.0, 1.0, 18.0, 10, true)
	# Cashier (was a solid block): counter, back walls, roof with signs, shelves of
	# cash trays inside. The bars and the west counter come from the room dressing.
	var walnut := M("OvWalnut", Color(0.22, 0.12, 0.065), 0.45, 0.0, true)
	box(_furn, walnut, 15.25, 29.42, 0.0, 4.6, 0.16, 2.5)
	box(_furn, walnut, 17.42, 27.25, 0.0, 0.16, 4.5, 2.5)
	box(_furn, walnut, 15.25, 25.1, 0.0, 4.5, 0.2, 1.05)
	box(_furn, marble(), 15.25, 25.05, 1.05, 4.6, 0.4, 0.05)
	box(_furn, walnut, 15.1, 27.2, 2.5, 5.0, 4.9, 0.18)
	box(_furn, gold(), 15.1, 24.74, 2.48, 5.0, 0.04, 0.24)
	box(_furn, gold(), 12.6, 27.2, 2.48, 0.04, 4.9, 0.24)
	cyl(_furn, brass(), 12.75, 24.85, 0.0, 0.06, 2.5, 8)
	label("CASHIER", 15.1, 24.7, 2.6, 0.0, Color(1.0, 0.85, 0.45), 72)
	label("CASHIER", 12.56, 27.2, 2.6, -PI * 0.5, Color(1.0, 0.85, 0.45), 72)
	for sz in [1.0, 1.5]:
		box(_furn, dark_wood(), 15.25, 29.2, sz, 4.2, 0.3, 0.03)
		for i in 7:
			box(_items, M("Cash", Color(0.45, 0.6, 0.4), 0.8), 13.6 + i * 0.55, 29.2, sz + 0.03, 0.3, 0.14, 0.06)
	box(_furn, M("OvSafe", Color(0.15, 0.16, 0.17), 0.3), 16.8, 27.5, 0.0, 0.7, 0.7, 0.9)
	solid(15.1, 27.2, 0.0, 4.9, 4.8, 2.6)


func _pit_ov() -> void:
	use("Pit")
	var rail := M("OvRail", Color(0.08, 0.05, 0.04), 0.4)
	for t in [[26.25, 22.5], [36.75, 22.5]]:
		ring(_furn, rail, t[0], t[1], 0.86, 2.43, 1.35, 32, 0.16, 0.08)
		box(_items, black(), t[0], t[1] - 1.05, 0.88, 0.7, 0.2, 0.05)
		pendant(t[0] - 1.0, t[1], H, 2.3, M("OvGreenShade", Color(0.1, 0.35, 0.15), 0.3))
		pendant(t[0] + 1.0, t[1], H, 2.3, M("OvGreenShade", Color(0.1, 0.35, 0.15), 0.3), t[0] < 30.0)
	lamp("PitPokerW", 26.25, 22.5, 2.2, Color(1.0, 0.85, 0.55), 1.2, 5.5)
	lamp("PitPokerE", 36.75, 22.5, 2.2, Color(1.0, 0.85, 0.55), 1.2, 5.5, "flicker_lamp")
	for t in [[24.0, 6.0], [31.5, 6.0], [39.0, 6.0], [24.0, 13.5], [31.5, 13.5], [39.0, 13.5]]:
		pendant(t[0], t[1] + 0.3, H, 2.5, M("OvGreenShade", Color(0.1, 0.35, 0.15), 0.3), rng.randf() > 0.2)
	# A barricade by the door to security: a flipped table, chairs piled on it.
	var tf := X(35.5, 2.0, 0.0, 0.15) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.45, 0))
	_furn.box(dark_wood(), tf, Vector3(1.8, 0.05, 0.9))
	solid(35.5, 2.0, 0.0, 1.9, 0.5, 0.95, 0.15)
	for i in 3:
		chair(34.6 + i * 0.8, 2.9 + rng.randf_range(-0.2, 0.2), rng.randf() * TAU, velvet(), dark_wood(), true)
	# Chips spilled from a dropped rack across the carpet.
	for i in 60:
		cyl(_floor, chip(rng.randi() % 6), 28.0 + rng.randf_range(-1.8, 1.8), 17.5 + rng.randf_range(-1.2, 1.2), 0.0, 0.02, 0.004, 8)
	box(_floor, black(), 28.3, 17.0, 0.0, 0.7, 0.18, 0.04, 0.7)
	painting(44.84, 9.75, 2.2, PI * 0.5, 2.2, 1.4, Color(0.5, 0.3, 0.15))
	pool(41.0, 26.0, 0.4, false)


func _lounge_ov() -> void:
	use("Lounge")
	var z := LZ
	# The bar: tufted leather front, brass foot rail, a mahogany top that overhangs.
	var bf := X(-13.75, 41.0, z, face(0, 0, 1, 0))
	var leather_r := M("OvBarLeather", Color(0.3, 0.05, 0.05), 0.6, 0.0, true)
	for i in 6:
		var a := -4.0 + (i + 0.5) * 8.0 / 6.0
		_furn.tufted(leather_r, bf.translated_local(Vector3(a, 0.6, -0.75)), 1.27, 0.82, 6, 4, 0.05, black(), 4)
		lbox(_furn, brass(), bf, Vector3(-4.0 + i * 8.0 / 6.0, 0.55, -0.78), Vector3(0.04, 1.0, 0.05))
	lbox(_furn, null, bf, Vector3(0, 1.08, -0.1), Vector3(8.2, 0.04, 1.8))
	lbox(_furn, null, bf, Vector3(0, 0.22, -1.0), Vector3(8.0, 0.05, 0.05))
	_furn.rbox(M("OvMahogany", Color(0.25, 0.08, 0.04), 0.25), bf.translated_local(Vector3(0, 1.08, -0.1)), Vector3(8.2, 0.055, 1.8), 0.022, 2)
	_furn.tube(brass(), [bf * Vector3(-4.0, 0.22, -1.0), bf * Vector3(4.0, 0.22, -1.0)], 0.026, 10)
	for i in 5:
		lbox(_furn, brass(), bf, Vector3(-4.0 + i * 2.0, 0.12, -0.9), Vector3(0.03, 0.22, 0.22))
	# VIP tables: padded rails.
	for t in [[3.0, 37.5], [9.0, 43.5]]:
		ring(_furn, M("OvRail", Color(0.08, 0.05, 0.04), 0.4), t[0], t[1], z + 0.92, 1.36, 1.36, 24, 0.12, 0.07)
	# Sofas (were blocks): velvet, cushions, tufted backs, rolled arms, wooden feet.
	_sofa(-6.0, 33.0, z, 4.0, 0.0)
	_sofa(12.0, 52.0, z, 4.0, PI)
	# Chandelier, paintings, champagne spilled, glass everywhere near the bar.
	chandelier(0.0, 42.0, HIGH, 1.5, 1.6)
	painting(-8.0, 53.84, z + 2.3, PI, 2.4, 1.6, Color(0.55, 0.3, 0.1))
	painting(8.0, 53.84, z + 2.3, PI, 2.4, 1.6, Color(0.3, 0.2, 0.45), -0.08)
	painting(14.84, 42.0, z + 2.2, PI * 0.5, 2.0, 1.3, Color(0.2, 0.4, 0.3))
	for i in 40:
		box(_floor, glass(), -11.5 + rng.randf_range(-1.2, 1.2), 41.0 + rng.randf_range(-3.5, 3.5), z, 0.04, 0.03, 0.006, rng.randf() * TAU)
	var wine: StandardMaterial3D = M("OvChampagne", Color(0.3, 0.24, 0.1, 0.35), 0.06)   # only a wet shine
	wine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cyl(_floor, wine, -11.0, 39.0, z + 0.002, 0.6, 0.003, 26)
	pool(5.0, 48.0, 0.6)
	blood_trail(5.0, 48.0, 1.5, 52.5, 12, true)
	lamp("LoungeBalcony", 0.0, 31.0, z + 2.6, Color(1.0, 0.7, 0.35), 1.0, 8.0, "dying_lamp")


# --- Detail pass (2026-12-21): art, wear, spilled cash and cards, bar stock ---------------

func _detail_pass() -> void:
	var paper := M("OvTicket", Color(0.86, 0.84, 0.74), 0.9)
	var card := M("OvCard", Color(0.92, 0.9, 0.86), 0.6)
	var card_back := M("OvCardBack", Color(0.55, 0.06, 0.08), 0.6)
	var bill := M("OvBill", Color(0.5, 0.62, 0.45), 0.85)


	# Slots: gilt paintings above the machines on the west wall, either side of the
	# board, and cash-out tickets drifted across the floor.
	use("Slots")
	painting(-44.84, 6.0, 2.7, -PI * 0.5, 1.6, 0.9, Color(0.6, 0.15, 0.4))

	painting(-44.84, 24.0, 2.7, -PI * 0.5, 1.6, 0.9, Color(0.55, 0.45, 0.15))
	for i in 45:
		box(_floor, paper, rng.randf_range(-42.0, -21.0), rng.randf_range(2.0, 28.0), 0.0, 0.16, 0.07, 0.003, rng.randf() * TAU)

	# Main hall: playing cards and chips kicked across the floor round the roulette tables.
	use("Main")
	for t in [[-10.5, 6.0], [10.5, 6.0], [-10.5, 15.0], [10.5, 15.0]]:
		for i in 18:
			var a := rng.randf() * TAU
			var d := rng.randf_range(2.8, 4.2)
			box(_floor, card if rng.randf() < 0.5 else card_back, t[0] + cos(a) * d, t[1] + sin(a) * d, 0.0, 0.063, 0.088, 0.002, rng.randf() * TAU)
		for i in 12:
			var a := rng.randf() * TAU
			var d := rng.randf_range(2.7, 3.8)
			cyl(_floor, chip(rng.randi() % 6), t[0] + cos(a) * d, t[1] + sin(a) * d, 0.0, 0.02, 0.004, 8)

	# Cashier: bills blown out of the window and across the floor, a dropped cash tray.
	for i in 70:
		var x := rng.randf_range(12.6, 17.6)
		var y := rng.randf_range(21.5, 24.8) - absf(x - 15.0) * 0.3
		box(_floor, bill, x, y, 0.0, 0.156, 0.066, 0.002, rng.randf() * TAU)
	box(_floor, dark_wood(), 14.2, 23.7, 0.0, 0.5, 0.3, 0.05, 0.4)
	for i in 5:
		box(_floor, bill, 14.2 + rng.randf_range(-0.15, 0.15), 23.7 + rng.randf_range(-0.08, 0.08), 0.05 + i * 0.006, 0.156, 0.066, 0.006, 0.4 + rng.randf_range(-0.2, 0.2))

	# Lounge bar: bottles along the back of the bar top, some knocked over; broken
	# bottles and a tipped ice bucket on the floor in front.
	use("Lounge")
	var z := LZ
	var bf := X(-13.75, 41.0, z, face(0, 0, 1, 0))
	var bottle_m := [M("OvBottleGreen", Color(0.08, 0.25, 0.1), 0.1), M("OvBottleAmber", Color(0.4, 0.18, 0.05), 0.1),
			M("OvBottleClear", Color(0.7, 0.75, 0.75), 0.05), M("OvBottleBlue", Color(0.08, 0.15, 0.4), 0.1)]
	for i in 22:
		var m: Material = bottle_m[rng.randi() % bottle_m.size()]
		var lx := -3.8 + i * 0.36 + rng.randf_range(-0.06, 0.06)
		if rng.randf() < 0.18:
			_items.box(m, bf * Transform3D(Basis(Vector3.FORWARD, PI * 0.5) * Basis(Vector3.UP, rng.randf() * TAU), Vector3(lx, 1.14, 0.35)), Vector3(0.3, 0.07, 0.07))
			continue
		var h := rng.randf_range(0.26, 0.34)
		_items.cyl(m, bf.translated_local(Vector3(lx, 1.1, 0.45)), 0.04, 0.04, h, 8)
		_items.cyl(m, bf.translated_local(Vector3(lx, 1.1 + h, 0.45)), 0.04, 0.014, 0.08, 8)
		_items.cyl(m, bf.translated_local(Vector3(lx, 1.18 + h, 0.45)), 0.014, 0.014, 0.06, 6)
	for i in 6:
		var p := bf.translated_local(Vector3(rng.randf_range(-3.5, 3.5), 0.0, rng.randf_range(-2.0, -1.3)))
		for k in 5:
			box(_floor, bottle_m[i % bottle_m.size()], p.origin.x - _off.x + rng.randf_range(-0.25, 0.25), -p.origin.z - _off.y + rng.randf_range(-0.25, 0.25), z, 0.06, 0.04, 0.008, rng.randf() * TAU)
	var ice := bf.translated_local(Vector3(1.5, 0.12, -1.6)) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	_items.cyl(chrome(), ice, 0.12, 0.14, 0.24, 12)


## Detail pass 2: high rollers, lobby, buffet, security.
func _detail_pass_2() -> void:
	var flute := M("OvFlute", Color(0.85, 0.9, 0.88), 0.1)
	var bubbly := M("OvBubbly", Color(0.85, 0.7, 0.3), 0.2)
	var rope := M("OvRope", Color(0.5, 0.04, 0.07), 0.9)
	var plaque := M("OvPlaque", Color(0.9, 0.88, 0.8), 0.4)
	var plaque_b := M("OvPlaqueGold", Color(0.85, 0.65, 0.2), 0.3)

	# High rollers: champagne flutes knocked over round the poker tables and a
	# spilled ice bucket; a velvet-rope stanchion pulled over; high-value plaques
	# dropped on the carpet.
	use("Pit")
	for t in [[26.25, 22.5], [36.75, 22.5]]:
		for i in 7:
			var a := rng.randf() * TAU
			var d := rng.randf_range(2.9, 3.6)
			var fx: float = t[0] + cos(a) * d * 1.3
			var fy: float = t[1] + sin(a) * d * 0.8
			if rng.randf() < 0.3:
				cyl(_items, flute, fx, fy, 0.0, 0.03, 0.006, 10)
				cyl(_items, flute, fx, fy, 0.006, 0.004, 0.09, 6)
				cyl(_items, flute, fx, fy, 0.096, 0.012, 0.1, 10, 0.03)
			else:
				var lf := X(fx, fy, 0.03, rng.randf() * TAU) * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO)
				_items.cyl(flute, lf, 0.025, 0.012, 0.19, 8)
				cyl(_floor, bubbly, fx + rng.randf_range(-0.2, 0.2), fy + rng.randf_range(-0.2, 0.2), 0.002, rng.randf_range(0.12, 0.25), 0.002, 10)
	var ib := X(31.4, 24.6, 0.14, 0.7) * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO)
	_items.cyl(chrome(), ib, 0.13, 0.15, 0.26, 14)
	_items.cyl(M("OvBottleGreen", Color(0.08, 0.25, 0.1), 0.1), X(31.9, 24.1, 0.05, 2.0) * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO), 0.045, 0.045, 0.32, 8)
	for i in 10:
		box(_floor, flute, 31.0 + rng.randf_range(-0.6, 0.9), 24.6 + rng.randf_range(-0.5, 0.5), 0.002, 0.05, 0.04, 0.02, rng.randf() * TAU)

	# A stanchion pair by the poker tables: one standing, one pulled over, its rope on the floor.
	cyl(_furn, brass(), 30.0, 19.0, 0.0, 0.16, 0.03, 14)
	cyl(_furn, brass(), 30.0, 19.0, 0.03, 0.025, 0.95, 8)
	cyl(_furn, brass(), 30.0, 19.0, 0.98, 0.045, 0.06, 10)
	cyl(_items, brass(), 31.6, 18.4, 0.0, 0.16, 0.03, 14)
	_items.cyl(brass(), X(31.6, 18.4, 0.16, 2.6) * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO), 0.025, 0.025, 0.95, 8)
	for i in 8:
		var t := float(i) / 7.0
		box(_floor, rope, lerpf(30.0, 30.9, t), lerpf(18.85, 18.1, t) + sin(t * PI) * 0.15, 0.003, 0.16, 0.05, 0.04, -0.7)
	for i in 14:
		var px := 33.5 + rng.randf_range(-1.6, 1.6)
		var py := 19.2 + rng.randf_range(-1.0, 1.0)
		box(_floor, plaque if i % 3 else plaque_b, px, py, 0.002 + (i % 3) * 0.006, 0.09, 0.06, 0.006, rng.randf() * TAU)

	# Lobby: luggage dropped by the desk, room keycards, a toppled brochure stand,
	# and bloody footprints from the fountain toward the garage doors.
	use("Lobby")
	var case_m := [M("OvCaseNavy", Color(0.08, 0.1, 0.22), 0.5), M("OvCaseTan", Color(0.5, 0.35, 0.18), 0.6), M("OvCaseRed", Color(0.4, 0.05, 0.06), 0.5)]
	for s in [[7.2, -7.4, 0.3, false], [8.1, -8.2, 1.4, true], [6.6, -8.6, 2.6, true], [-7.4, -7.0, -0.4, false]]:
		var m: Material = case_m[rng.randi() % 3]
		if s[3]:
			box(_furn, m, s[0], s[1], 0.0, 0.7, 0.45, 0.25, s[2])
			box(_items, black(), s[0], s[1], 0.25, 0.3, 0.04, 0.03, s[2])
		else:
			box(_furn, m, s[0], s[1], 0.06, 0.45, 0.25, 0.68, s[2])
			box(_items, black(), s[0], s[1], 0.0, 0.42, 0.22, 0.06, s[2])
			box(_items, chrome(), s[0], s[1], 0.74, 0.3, 0.03, 0.03, s[2])
	var key_m := M("OvKeycard", Color(0.85, 0.7, 0.25), 0.3)
	for i in 9:
		box(_floor, key_m, rng.randf_range(-4.5, 4.5), rng.randf_range(-7.2, -6.2), 0.002, 0.085, 0.054, 0.002, rng.randf() * TAU)
	# Brochure stand: a brass frame on its side, leaflets fanned across the marble.
	var bs := X(-8.2, -9.6, 0.03, 0.9)
	_items.box(brass(), bs, Vector3(0.42, 0.05, 1.4))
	_items.box(M("OvRackBack", Color(0.12, 0.1, 0.08), 0.6), bs.translated_local(Vector3(0, 0.035, 0)), Vector3(0.36, 0.02, 1.3))
	_items.box(brass(), bs.translated_local(Vector3(0, 0.17, 0.72)), Vector3(0.5, 0.34, 0.05))
	var leaflet := [M("OvLeafletA", Color(0.75, 0.2, 0.25), 0.8), M("OvLeafletB", Color(0.2, 0.45, 0.7), 0.8), M("OvLeafletC", Color(0.9, 0.8, 0.4), 0.8)]
	for i in 16:
		box(_floor, leaflet[i % 3], -8.0 + rng.randf_range(-1.2, 1.2), -9.4 + rng.randf_range(-1.0, 1.0), 0.002 + i * 0.0003, 0.1, 0.21, 0.002, rng.randf() * TAU)
	for i in 12:
		var t := float(i) / 11.0
		var side := 0.13 if i % 2 else -0.13
		box(_floor, M("OvPrint", Color(0.06, 0.012, 0.01), 0.4), 3.9 + t * -2.6 + side, -11.0 - t * 9.0, 0.014, 0.11, 0.27, 0.002, 0.28)

	# Buffet: trays and plates knocked off the serving lines, food on the floor, the
	# sneeze guard over one line smashed into glass on the floor.
	use("Buffet")
	var tray := M("OvTray", Color(0.25, 0.12, 0.08), 0.5)
	for ln in [[-6.0], [-15.0]]:
		for i in 6:
			var tx := rng.randf_range(-24.5, -17.5)
			var ty: float = ln[0] + rng.randf_range(-0.5, 0.5)
			box(_floor, tray, tx, ty, 0.002, 0.45, 0.35, 0.02, rng.randf() * TAU)
			plate(tx + rng.randf_range(-0.6, 0.6), ty + rng.randf_range(-0.6, 0.6), 0.0)
			plate(tx + rng.randf_range(-0.8, 0.8), ty + rng.randf_range(-0.6, 0.6), 0.0, false)
		for i in 10:
			cyl(_floor, food(rng.randi() % 6), rng.randf_range(-25.0, -17.0), ln[0] + rng.randf_range(-0.8, 0.8), 0.0, rng.randf_range(0.03, 0.08), 0.015, 7, 0.02)
	var shard := M("OvGuardGlass", Color(0.7, 0.85, 0.85), 0.05)
	for i in 40:
		box(_floor, shard, rng.randf_range(-23.0, -19.0), rng.randf_range(-6.3, -5.4), 0.002, rng.randf_range(0.04, 0.16), rng.randf_range(0.03, 0.1), 0.004, rng.randf() * TAU)

	# Security: papers everywhere, a cold cup of coffee on the desk (the monitor
	# wall is already lit).
	use("Security")
	var paper := M("OvPaper", Color(0.88, 0.87, 0.82), 0.9)
	for i in 30:
		box(_floor, paper, rng.randf_range(16.0, 26.0), rng.randf_range(-6.0, -1.8), 0.002 + (i % 4) * 0.0004, 0.21, 0.3, 0.002, rng.randf() * TAU)
	cup(19.2, -1.1, 1.0, M("OvMug", Color(0.15, 0.25, 0.4), 0.5))
	cyl(_items, M("OvCoffee", Color(0.12, 0.06, 0.03), 0.1), 19.2, -1.1, 1.08, 0.036, 0.004, 10)


## A sofa facing `yaw`, `length` long, standing on z.
func _sofa(x: float, y: float, z: float, length: float, yaw: float) -> void:
	var f := X(x, y, z, yaw)
	lbox(_furn, null, f, Vector3(0, 0.08, 0), Vector3(length, 0.08, 0.95))
	lbox(_furn, null, f, Vector3(0, 0.25, 0.0), Vector3(length - 0.3, 0.26, 0.9))
	lbox(_furn, null, f, Vector3(0, 0.44, -0.06), Vector3(length - 0.4, 0.13, 0.76))
	lbox(_furn, null, f, Vector3(0, 0.7, 0.24), Vector3(length - 0.4, 0.38, 0.16))
	lbox(_furn, null, f, Vector3(0, 0.66, 0.38), Vector3(length - 0.3, 0.6, 0.2))
	for sx in [-1.0, 1.0]:
		lbox(_furn, null, f, Vector3(sx * (length * 0.5 - 0.1), 0.42, 0), Vector3(0.2, 0.5, 0.95))
		_furn.cyl(null, f * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(sx * (length * 0.5 - 0.1), 0.68, -0.47)), 0.11, 0.11, 0.95, 10)
	couch(f, length, M("OvSofa", Color(0.20, 0.045, 0.145), 0.9, 0.0, true), 3, 0.95, 0.96)
	_furn.solid(f.translated_local(Vector3(0, 0.47, 0)), Vector3(length, 0.95, 1.0))
