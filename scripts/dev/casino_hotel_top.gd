extends "res://scripts/dev/casino_hotel.gd"
## The hotel's top floor and the ways up to it, run by build_casino_map.gd after
## casino_hotel.gd (which builds the walls below, with the openings for them):
##   The spiral stair: a round tower on the west wall, off the gallery's west end.
##     Marble steps wind round a column, most of a turn, up to the same side.
##   The top floor (F4): the Sky Lounge along the north, and south of it the
##     ballroom, the owner's office and his bedroom, each open to the next.
##   The service stair: straight, on the north side, from the gallery to the lounge.
##     Together the two stairs make a loop.
##
## The tower is written in its own polar coordinates: degrees anticlockwise from
## east round (TX, TY), and metres out. Everything curved is made of arcs (_arc).
## You walk on a smooth hidden spiral, the steps are only drawn (as on the grand stair).

const TX := -65.4            ## the tower's centre
const TY := -26.5
const CORE := 0.9            ## radius of the column
const RIM := 5.6             ## where the steps meet the wall: 4.7 m of stair, as wide as the casino's hallways
const WALL_R := 5.95         ## the wall's outside
const FLAT := 4.9            ## centre to the hotel's wall line: nothing goes east of it
const FROM := 30.0           ## the stair starts here (degrees) and winds up to TO
const TO := 330.0
const SPIRAL_STEPS := 30
const DEG := 0.017453292519943295

const MID4 := -29.5          ## between the Sky Lounge and the rooms south of it
const BALL_X := -45.2        ## between the ballroom and the office
const OFFICE_X := -37.8      ## between the office and the bedroom
const H4 := HROOF - F4

## The service stair's box: x, outer north wall; and its flight, rising east.
const SX := [-53.0, -40.6]
const SY := -18.6
const SERVICE_RUN := [-50.9, -42.6]
const SERVICE_TOP := [-42.4, -40.8, 2.4]    ## its door on the top floor

## Windows zombies climb in through: x, y on the wall line, outward normal, floor.
const TOP_SPAWNS := [
	[-56.6, -42.0, Vector2(0, -1), F4],     # the ballroom
	[-40.6, -42.0, Vector2(0, -1), F4],     # the office
]

var _walk: StaticBody3D       ## collision for everything curved


func build() -> void:
	rng.seed = 4404
	b._in("Garage")   # it stands with the garage, like the hotel
	_lamps = Node3D.new()
	_lamps.name = "HotelTopLamps"
	b._add(b._root, _lamps)
	_invisible = StandardMaterial3D.new()
	_invisible.resource_name = "InvisibleCollider"
	_invisible.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_invisible.albedo_color = Color(1, 1, 1, 0)
	_invisible.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_steps_kit = Kit.new()
	_steps_kit.name = "HotelSpiralSteps"
	_kits.append([_steps_kit, b._decor, true])
	_walk = StaticBody3D.new()
	_walk.name = "HotelTowerBody"
	b._add(b._props, _walk)
	_tower()
	_spiral()
	_tower_art()
	_service_stair()
	_top_walls()
	_top_ceilings()
	_sky_lounge()
	_ballroom()
	_office()
	_bedroom()
	_top_front()
	_hotel_spawns(TOP_SPAWNS, HOTEL_SPAWNS.size() + 1, "HotelFrontTop")
	_lz = 0.0
	_finish()


# --- Curved pieces ---------------------------------------------------------------------------

## A point in the tower: degrees, metres out (cut off at the hotel's wall), height.
func _tp(a: float, r: float, z: float) -> Vector3:
	var c := cos(a * DEG)
	if c > 0.0:
		r = minf(r, FLAT / c)
	return P(TX + c * r, TY + sin(a * DEG) * r, z)


## A frame on the tower's wall at `a`, facing its middle (for paintings, lamps).
func _tf(a: float, r: float, z: float) -> Transform3D:
	var x := TX + cos(a * DEG) * r
	var y := TY + sin(a * DEG) * r
	return X(x, y, z, face(x, y, TX, TY))


## A curved block from angle a0 to a1 and r0 to r1. Its bottom goes from b0 to b1
## along the way and its top from t0 to t1, so it can climb. `solid_too` makes it
## collide; `k` null makes it only collide. `ends` closes it at both ends.
func _arc(k: Kit, m: Material, r0: float, r1: float, a0: float, a1: float, b0: float, b1: float, t0: float, t1: float, solid_too := false, step := 7.5, ends := true) -> void:
	var n := maxi(ceili((a1 - a0) / step - 0.01), 1)
	for i in n:
		var u := float(i) / n
		var v := float(i + 1) / n
		var a := lerpf(a0, a1, u)
		var c := lerpf(a0, a1, v)
		var p := [
			_tp(a, r0, lerpf(b0, b1, u)), _tp(a, r1, lerpf(b0, b1, u)), _tp(c, r1, lerpf(b0, b1, v)), _tp(c, r0, lerpf(b0, b1, v)),
			_tp(a, r0, lerpf(t0, t1, u)), _tp(a, r1, lerpf(t0, t1, u)), _tp(c, r1, lerpf(t0, t1, v)), _tp(c, r0, lerpf(t0, t1, v))]
		if k:
			var st := k._tool(m)
			var out := (_tp((a + c) * 0.5, 1.0, 0.0) - _tp(0.0, 0.0, 0.0)).normalized()
			var side := (_tp(c, 1.0, 0.0) - _tp(a, 1.0, 0.0)).normalized()
			_quad(k, st, [p[4], p[5], p[6], p[7]], Vector3.UP)
			_quad(k, st, [p[0], p[1], p[2], p[3]], Vector3.DOWN)
			_quad(k, st, [p[1], p[2], p[6], p[5]], out)
			if r0 > 0.01:
				_quad(k, st, [p[0], p[3], p[7], p[4]], -out)
			if ends and i == 0:
				_quad(k, st, [p[0], p[1], p[5], p[4]], -side)
			if ends and i == n - 1:
				_quad(k, st, [p[3], p[2], p[6], p[7]], side)
		if solid_too:
			var cs := CollisionShape3D.new()
			var shape := ConvexPolygonShape3D.new()
			shape.points = PackedVector3Array(p)
			cs.shape = shape
			b._add(_walk, cs)


## Two triangles facing roughly `toward`.
func _quad(k: Kit, st: SurfaceTool, p: Array, toward: Vector3) -> void:
	for t in [[p[0], p[1], p[2]], [p[0], p[2], p[3]]]:
		var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0])
		if n.length() < 1e-7:
			continue
		n = n.normalized()
		k._face(st, n if n.dot(toward) >= 0.0 else -n, t[0], t[1], t[2])


## How high the stair is at an angle, above the lower floor.
func _rise(a: float) -> float:
	return (a - FROM) / (TO - FROM) * (F4 - F3)


# --- The tower ----------------------------------------------------------------------------------

func _tower() -> void:
	_lz = 0.0
	use("HotelTower")
	var stone := M("HotelTowerStone", Color(0.46, 0.43, 0.38), 0.9, 0.0, true)
	var wall_m := M("HotelTowerWall", Color(0.13, 0.05, 0.12), 0.85, 0.0, true)
	var stripe := M("HotelTowerStripe", Color(0.18, 0.085, 0.16), 0.78, 0.0, true)
	# The drum: solid from the street to the gallery's floor, hollow above.
	_arc(_ceil, stone, RIM + 0.05, WALL_R, 27.0, 333.0, -0.1, -0.1, HROOF + 0.4, HROOF + 0.4, true, 6.5)
	for z in [0.0, F2 - 0.15, F3 - 0.15, F4 - 0.15, HROOF - 0.1]:
		_arc(_items, crown_c(), WALL_R, WALL_R + 0.12, 36.0, 324.0, z, z, z + 0.32, z + 0.32, false, 6.4)
	# Its floors: a marble star on the gallery's level, the landing at the top.
	_arc(null, null, 0.0, RIM + 0.05, 0.0, 360.0, F3 - SLAB, F3 - SLAB, F3, F3, true, 15.0)
	for i in 16:
		var a := i * 22.5
		_arc(_furn, marble() if i % 2 == 0 else dark_marble(), CORE - 0.05, 4.2, a, a + 22.5, F3 - 0.1, F3 - 0.1, F3, F3)
	_arc(_furn, dark_marble(), 4.2, RIM + 0.05, 0.0, 360.0, F3 - 0.1, F3 - 0.1, F3, F3)
	_arc(_items, gold(), 4.15, 4.24, 0.0, 360.0, F3, F3, F3 + 0.004, F3 + 0.004)
	_arc(_furn, crown_c(), CORE - 0.05, RIM + 0.05, -30.0, 30.0, F4 - SLAB, F4 - SLAB, F4 - 0.02, F4 - 0.02, true, 6.0)
	for i in 6:
		var a := -30.0 + i * 10.0
		_arc(_furn, marble() if i % 2 == 0 else dark_marble(), CORE - 0.05, RIM + 0.05, a, a + 10.0, F4 - 0.02, F4 - 0.02, F4, F4, true, 5.0)
	_arc(_items, gold(), CORE, RIM, 29.5, 30.0, F4 - SLAB - 0.03, F4 - SLAB - 0.03, F4 + 0.003, F4 + 0.003)
	# Inside: striped paper, base boards, a crown.
	_arc(_furn, wall_m, RIM + 0.02, RIM + 0.06, 28.0, 332.0, F3, F3, HROOF, HROOF)
	for i in 71:
		var a := 40.0 + i * 4.0
		_arc(_items, stripe, RIM + 0.012, RIM + 0.03, a - 0.95, a + 0.95, F3 + _paper_from(a), F3 + _paper_from(a), HROOF - 0.3, HROOF - 0.3)
	_arc(_items, crown_c(), RIM - 0.1, RIM + 0.03, 32.0, 328.0, HROOF - 0.25, HROOF - 0.25, HROOF, HROOF)
	_arc(_items, gold(), RIM - 0.05, RIM + 0.03, 32.0, 328.0, HROOF - 0.31, HROOF - 0.31, HROOF - 0.25, HROOF - 0.25)
	_arc(_items, base_c(), RIM - 0.02, RIM + 0.03, 165.0, 329.0, F3, F3, F3 + 0.22, F3 + 0.22)
	# The roof: a slate cone with a gold spike, and the ceiling under it with a gold sun.
	_ceil.cyl(M("HotelSlate", Color(0.1, 0.11, 0.14), 0.6, 0.0, true), X(TX, TY, HROOF + 0.4), WALL_R + 0.4, 0.14, 5.2, 32)
	_ceil.cyl(gold(), X(TX, TY, HROOF + 5.5), 0.14, 0.0, 1.8, 10)
	_arc(_ceil, M("HotelNight", Color(0.05, 0.06, 0.14), 0.8, 0.0, true), 0.0, RIM + 0.05, 0.0, 360.0, HROOF, HROOF, HROOF + 0.2, HROOF + 0.2, true, 15.0)
	for i in 24:
		var a := i * 15.0
		_arc(_items, gold(), 0.7, 2.6 if i % 2 else 4.0, a - 0.8, a + 0.8, HROOF - 0.03, HROOF - 0.03, HROOF, HROOF)
	_arc(_items, gold(), 0.45, 0.6, 0.0, 360.0, HROOF - 0.05, HROOF - 0.05, HROOF, HROOF, false, 15.0)
	for i in 90:      # stars
		var sa := rng.randf() * 360.0
		var sr := rng.randf_range(2.0, 5.3)
		_arc(_items, bulb(), sr, sr + 0.035, sa, sa + 0.7, HROOF - 0.012, HROOF - 0.012, HROOF, HROOF)
	# The arch on each floor: marble pillars and a gold band.
	for f: float in [F3, F4]:
		_lz = f
		for y in [ARCH[0] - 0.3, ARCH[1] + 0.3]:
			box(_furn, _tower_marble(), HX0 + 0.02, y, 0.0, 0.62, 0.66, ARCH[2])
			box(_furn, dark_marble(), HX0 + 0.02, y, 0.0, 0.7, 0.72, 0.4)
			box(_furn, gold(), HX0 + 0.02, y, ARCH[2] - 0.4, 0.68, 0.7, 0.09)
			solid(HX0 + 0.02, y, 0.0, 0.68, 0.7, ARCH[2])
		box(_furn, _tower_marble(), HX0 + 0.02, TY, ARCH[2], 0.62, 5.9, 0.42)
		box(_furn, gold(), HX0 + 0.02, TY, ARCH[2] - 0.04, 0.68, 4.75, 0.05)
		box(_items, dark_marble(), HX0, TY, 0.0, 0.5, 4.7, 0.008)
		box(_items, gold(), HX0 + 0.27, TY, 0.0, 0.04, 4.7, 0.01)
	_lz = 0.0


## Where the striped paper starts, over the panelling that climbs with the steps.
func _paper_from(a: float) -> float:
	return _rise(a) + 1.1


func _spiral() -> void:
	_lz = F3
	use("HotelTower")
	var up := F4 - F3
	var rise := up / SPIRAL_STEPS
	var turn := (TO - FROM) / SPIRAL_STEPS
	var red := M("OvRunner", Color(0.38, 0.04, 0.05), 0.95, 0.0, true)
	var trim := M("OvRunnerGold", Color(0.65, 0.5, 0.2), 0.7, 0.0, true)
	# What you walk on, and hit your head on.
	_arc(null, null, CORE - 0.05, RIM + 0.05, FROM, TO, -0.3, up - 0.3, 0.0, up, true)
	# The column, up past the landing's rail, with a gold vine and an urn on top.
	cyl(_furn, dark_marble(), TX, TY, 0.0, CORE + 0.1, 0.3, 32)
	cyl(_furn, _tower_marble(), TX, TY, 0.3, CORE, up + 0.75, 32, CORE)
	cyl(_furn, gold(), TX, TY, 0.3, CORE + 0.07, 0.06, 32)
	cyl(_furn, dark_marble(), TX, TY, up + 1.05, CORE + 0.1, 0.12, 32)
	cyl(_furn, gold(), TX, TY, up + 1.0, CORE + 0.06, 0.05, 32)
	cyl(_furn, gold(), TX, TY, up + 1.17, 0.16, 0.12, 16, 0.08)
	cyl(_furn, gold(), TX, TY, up + 1.29, 0.1, 0.34, 16, 0.36)
	cyl(_furn, gold(), TX, TY, up + 1.63, 0.4, 0.05, 16)
	for i in 7:
		var a := TAU * i / 7.0
		_items.cyl(bulb(i != 4), X(TX + cos(a) * 0.27, TY + sin(a) * 0.27, up + 1.68), 0.03, 0.02, 0.22, 8)
	_arc(null, null, 0.0, CORE, 0.0, 360.0, 0.0, 0.0, up + 1.17, up + 1.17, true, 30.0)
	for i in SPIRAL_STEPS:
		var a := FROM + i * turn
		var top := (i + 0.5) * rise
		# The marble tread and its riser, then the smooth underside.
		_arc(_steps_kit, marble(), CORE - 0.02, RIM + 0.05, a, a + turn, top - 0.2, top - 0.2, top, top, false, 6.0)
		_arc(_steps_kit, brass(), CORE, RIM, a - 0.35, a + 0.35, top - 0.03, top - 0.03, top + 0.005, top + 0.005)
		_arc(_steps_kit, red, 1.8, 4.7, a + 0.35, a + turn, top, top, top + 0.01, top + 0.01, false, 6.0)
		_arc(_steps_kit, red, 1.8, 4.7, a - 0.12, a, top - rise, top - rise, top - 0.03, top - 0.03)
		for r in [1.85, 4.58]:
			_arc(_steps_kit, trim, r, r + 0.07, a + 0.35, a + turn, top + 0.01, top + 0.01, top + 0.013, top + 0.013, false, 6.0)
	_arc(_steps_kit, crown_c(), CORE - 0.02, RIM + 0.05, FROM, TO, -0.32, up - 0.32, -0.1, up - 0.1)
	for r in [CORE, 2.4, 4.0, RIM - 0.12]:
		_arc(_steps_kit, gold(), r, r + 0.1, FROM + 12.0, TO, _rise(FROM + 12.0) - 0.35, up - 0.35, _rise(FROM + 12.0) - 0.31, up - 0.31)
	# Panelling up the wall with the steps, its brass rail, and one round the column.
	_arc(_furn, panel_c("Lounge"), RIM - 0.005, RIM + 0.04, FROM, TO, 0.0, up, 1.05, up + 1.05)
	_arc(_items, base_c(), RIM - 0.03, RIM + 0.04, FROM, TO, 0.05, up + 0.05, 0.28, up + 0.28)
	for i in SPIRAL_STEPS:
		var a := FROM + (i + 0.5) * turn
		_arc(_items, M("OvPanelLoungeB", Color(0.4, 0.06, 0.12), 0.9, 0.0, true), RIM - 0.025, RIM, a - turn * 0.38, a + turn * 0.38, _rise(a) + 0.38, _rise(a) + 0.38, _rise(a) + 0.92, _rise(a) + 0.92)
	_arc(_items, gold(), RIM - 0.035, RIM + 0.04, FROM, TO, 1.03, up + 1.03, 1.1, up + 1.1)
	_arc(_furn, brass(), RIM - 0.13, RIM - 0.08, FROM, TO, 0.88, up + 0.88, 0.93, up + 0.93)
	_arc(_furn, brass(), CORE + 0.05, CORE + 0.1, FROM, TO, 0.88, up + 0.88, 0.93, up + 0.93)
	for i in 20:
		var a := FROM + 6.0 + i * 15.1
		_arc(_items, gold(), RIM - 0.1, RIM, a - 0.5, a + 0.5, _rise(a) + 0.88, _rise(a) + 0.88, _rise(a) + 0.91, _rise(a) + 0.91)
		_arc(_items, gold(), CORE, CORE + 0.07, a - 1.5, a + 1.5, _rise(a) + 0.88, _rise(a) + 0.88, _rise(a) + 0.91, _rise(a) + 0.91)
	# A gold ribbon winds up the column between the rails.
	_arc(_items, gold(), CORE, CORE + 0.025, FROM, TO, 1.7, up + 0.2, 1.8, up + 0.3)
	# The landing's balustrade, over the start of the stair.
	var a0 := FROM
	_arc(_furn, dark_marble(), CORE, RIM + 0.02, a0 - 1.8, a0, up, up, up + 1.05, up + 1.05, true)
	_arc(_furn, brass(), CORE, RIM + 0.02, a0 - 2.2, a0 + 0.4, up + 1.05, up + 1.05, up + 1.12, up + 1.12)
	for r in [1.15, 2.0, 2.85, 3.7, 4.55]:
		_arc(_items, gold(), r, r + 0.7, a0 - 1.95, a0 + 0.12, up + 0.28, up + 0.28, up + 0.84, up + 0.84)
		_arc(_items, dark_marble(), r + 0.05, r + 0.65, a0 - 2.05, a0 + 0.2, up + 0.33, up + 0.33, up + 0.79, up + 0.79)
	# Newel posts with globes at the foot of the stair.
	for r in [CORE + 0.3, RIM - 0.25]:
		var q := Vector2(TX + cos(FROM * DEG) * r, TY + sin(FROM * DEG) * r)
		cyl(_furn, dark_marble(), q.x, q.y, 0.0, 0.12, 1.1, 14)
		cyl(_furn, gold(), q.x, q.y, 1.1, 0.15, 0.05, 14)
		cyl(_items, bulb(), q.x, q.y, 1.15, 0.06, 0.1, 14, 0.12)
		cyl(_items, bulb(), q.x, q.y, 1.25, 0.12, 0.1, 14, 0.05)
	_tower_ring(up)
	_wishing_pool()
	lamp("HotelTowerTop", TX - 3.0, TY, up + 2.4, Color(1.0, 0.76, 0.46), 2.4, 12.0)
	lamp("HotelTowerFoot", TX + 3.2, TY + 0.6, 2.9, Color(1.0, 0.7, 0.42), 1.3, 8.0)
	_lz = 0.0


## Stained glass up the stair: the four suits, one window each, lit from outside.
func _tower_art() -> void:
	_lz = F3
	use("HotelTower")
	var colors := [Color(0.75, 0.08, 0.1), Color(0.1, 0.3, 0.75), Color(0.8, 0.5, 0.08), Color(0.08, 0.5, 0.25)]
	for i in 5:
		var a := 68.0 + i * 51.0
		var z0 := _rise(a) + 1.65
		var h := minf(3.4, H4 + F4 - F3 - 0.55 - z0)
		var f := _tf(a, RIM + 0.02, z0)
		var w := 1.5
		lbox(_furn, dark_wood(), f, Vector3(0, h * 0.5, -0.02), Vector3(w + 0.2, h + 0.2, 0.1))
		for e in [-1.0, 1.0]:
			lbox(_furn, gold(), f, Vector3(e * (w * 0.5 + 0.09), h * 0.5, -0.08), Vector3(0.04, h + 0.24, 0.04))
			lbox(_furn, gold(), f, Vector3(0, h * 0.5 + e * (h * 0.5 + 0.1), -0.08), Vector3(w + 0.22, 0.04, 0.04))
		var nx := 5
		var nz := int(h / 0.28)
		for u in nx:
			for v in nz:
				var c: Color = colors[(i + (1 if (u + v) % 2 else 0)) % 4]
				if (u + v * 3 + i) % 5 == 0:
					c = Color(0.85, 0.75, 0.5)
				var dead: bool = rng.randf() < 0.06
				var m := M("HotelGlass%s" % c.to_html(false), c, 0.2, 0.3) if not dead else black()
				lbox(_items, m, f, Vector3((u + 0.5) * w / nx - w * 0.5, (v + 0.5) * h / nz, -0.075), Vector3(w / nx - 0.025, h / nz - 0.025, 0.012))
		var back := M("HotelGlassPale", Color(0.8, 0.7, 0.5), 0.2, 0.35)
		var at := f.translated_local(Vector3(0, h * 0.56, -0.085))
		_items.cyl(back, at * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), 0.44, 0.44, 0.012, 24)
		_suit(at.translated_local(Vector3(0, 0, -0.014)), i % 4, 0.3)
	_lz = 0.0


## A card suit, flat on a frame's -z side: 0 heart, 1 spade, 2 diamond, 3 club.
func _suit(f: Transform3D, suit: int, s: float) -> void:
	var m := M("HotelSuitRed", Color(0.7, 0.03, 0.05), 0.3, 0.3) if suit in [0, 2] else M("HotelSuitBlack", Color(0.02, 0.02, 0.03), 0.3)
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	var turned := Basis(Vector3.BACK, PI * 0.25)
	match suit:
		0:
			_items.box(m, f * Transform3D(turned, Vector3.ZERO), Vector3(s, s, 0.012))
			for e in [-1.0, 1.0]:
				_items.cyl(m, f * Transform3D(flat, Vector3(e * s * 0.354, s * 0.354, 0.006)), s * 0.5, s * 0.5, 0.012, 20)
		1:
			_items.box(m, f * Transform3D(turned, Vector3(0, s * 0.15, 0)), Vector3(s, s, 0.012))
			for e in [-1.0, 1.0]:
				_items.cyl(m, f * Transform3D(flat, Vector3(e * s * 0.354, -s * 0.2, 0.006)), s * 0.5, s * 0.5, 0.012, 20)
			_items.box(m, f.translated_local(Vector3(0, -s * 0.7, 0)), Vector3(s * 0.2, s * 0.7, 0.012))
		2:
			_items.box(m, f * Transform3D(Basis(Vector3.BACK, 0.0).scaled(Vector3(0.75, 1.15, 1)) * turned, Vector3.ZERO), Vector3(s * 1.2, s * 1.2, 0.012))
		3:
			for c in [[0.0, 0.42], [-0.45, -0.15], [0.45, -0.15]]:
				_items.cyl(m, f * Transform3D(flat, Vector3(c[0] * s, c[1] * s, 0.006)), s * 0.44, s * 0.44, 0.012, 20)
			_items.box(m, f.translated_local(Vector3(0, -s * 0.5, 0)), Vector3(s * 0.2, s * 1.0, 0.012))


## A darker marble: the lamps are close to it.
func _tower_marble() -> Material: return M("HotelTowerMarble", Color(0.42, 0.38, 0.35), 0.35, 0.0, true)


## A ring of lamps hung round the column from the night ceiling.
func _tower_ring(up: float) -> void:
	var z := up + 2.75
	_arc(_furn, gold(), 2.5, 2.6, 0.0, 360.0, z, z, z + 0.09, z + 0.09)
	_arc(_furn, gold(), 1.55, 1.62, 0.0, 360.0, z + 0.35, z + 0.35, z + 0.42, z + 0.42)
	for i in 20:
		var a := i * 18.0 * DEG
		var f := X(TX + cos(a) * 2.55, TY + sin(a) * 2.55, z + 0.09)
		_items.cyl(gold(), f, 0.04, 0.055, 0.05, 8)
		_items.cyl(bulb(i % 7 != 3), f.translated_local(Vector3(0, 0.05, 0)), 0.025, 0.014, 0.14, 6)
		_items.box(glass(), f.translated_local(Vector3(0, -0.24, 0)), Vector3(0.035, 0.24, 0.035))
		if i % 5 == 0:
			seg(_items, gold(), Vector3(TX + cos(a) * 2.55, TY + sin(a) * 2.55, z + 0.09), Vector3(TX + cos(a) * 1.0, TY + sin(a) * 1.0, H4 + up), 0.02, 0.02)


## Under the high end of the stair: a wishing pool, full of chips and one shoe.
func _wishing_pool() -> void:
	var x := TX + cos(270.0 * DEG) * 3.6
	var y := TY + sin(270.0 * DEG) * 3.6
	ring(_furn, _tower_marble(), x, y, 0.0, 1.15, 1.15, 24, 0.28, 0.5)
	ring(_items, gold(), x, y, 0.5, 1.15, 1.15, 24, 0.32, 0.03)
	cyl(_items, dark_marble(), x, y, 0.0, 1.05, 0.34, 24)
	water(_items, X(x, y, 0.36), 1.03, Color(0.035, 0.075, 0.075))
	cyl(_furn, _tower_marble(), x, y, 0.0, 0.14, 0.95, 12, 0.09)
	cyl(_furn, _tower_marble(), x, y, 0.95, 0.1, 0.16, 18, 0.46)
	cyl(_furn, gold(), x, y, 1.11, 0.48, 0.03, 18)
	for i in 30:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.95
		cyl(_items, chip(i % 6), x + cos(a) * d, y + sin(a) * d, 0.355, 0.025, 0.008, 8)
	box(_items, black(), x + 0.6, y - 0.4, 0.34, 0.1, 0.26, 0.09, 0.7)
	solid(x, y, 0.0, 2.2, 2.2, 0.5)
	pool(x + 1.5, y + 0.7, 0.35)
	lamp("HotelPool", x, y, 1.7, Color(0.45, 0.9, 0.85), 0.9, 5.0)


# --- The service stair ------------------------------------------------------------------------------

func _service_stair() -> void:
	var wall: Material = b._pbr("painted_wall")
	var bare: Material = b._pbr("staff_floor")
	var y0 := HY1 + T
	var y1 := SY - T
	gbox("ServiceBase", SX[0] - T, y0, -0.1, SX[1] + T, SY + T, F3, wall)
	gbox("ServiceN", SX[0] - T, y1, F3, SX[1] + T, SY + T, HROOF, wall)
	gbox("ServiceW", SX[0] - T, y0, F3, SX[0] + T, y1, HROOF, wall)
	gbox("ServiceE", SX[1] - T, y0, F3, SX[1] + T, y1, HROOF, wall)
	gbox("ServiceLanding", SERVICE_RUN[1], y0, F3, SX[1] - T, y1, F4, bare)
	wedge("ServiceSlope", true, SERVICE_RUN[0], SERVICE_RUN[1], y0, y1, F3, F4, F3 - 0.1, F3 - 0.1, _invisible)
	for f: float in [F3, F4]:      # sills through the wall
		var d: Array = SERVICE_DOOR if f == F3 else SERVICE_TOP
		gbox("ServiceSill", d[0], HY1 - T, f - SLAB, d[1], y0, f, bare)
	_lz = 0.0
	use("HotelService")
	var conc := M("ServiceStep", Color(0.33, 0.34, 0.33), 0.9, 0.0, true)
	var yellow := M("DeckPaintYellow", Color(0.85, 0.68, 0.1), 0.8, 0.0, true)
	var n := 24
	var cy := (y0 + y1) * 0.5
	for i in n:
		var run: float = (SERVICE_RUN[1] - SERVICE_RUN[0]) / n
		var top := F3 + (i + 0.5) * (F4 - F3) / n
		var x: float = SERVICE_RUN[0] + (i + 0.5) * run
		box(_steps_kit, conc, x, cy, F3, run, y1 - y0, top - F3)
		box(_steps_kit, yellow, x - run * 0.5 + 0.03, cy, top, 0.06, y1 - y0 - 0.1, 0.004)
	var pipe := M("Conduit", Color(0.5, 0.52, 0.5), 0.4)
	for y in [y0 + 0.08, y1 - 0.08]:
		seg(_items, steel(), Vector3(SERVICE_RUN[0], y, F3 + 0.95), Vector3(SERVICE_RUN[1], y, F4 + 0.95), 0.05, 0.05)
		seg(_items, M("HotelServiceGreen", Color(0.2, 0.28, 0.24), 0.7, 0.0, true), Vector3(SERVICE_RUN[0], y - 0.07 * signf(y - cy) + 0.14 * signf(y - cy), F3 + 0.45), Vector3(SERVICE_RUN[1], y - 0.07 * signf(y - cy) + 0.14 * signf(y - cy), F4 + 0.45), 0.02, 0.9)
	seg(_items, pipe, Vector3(SX[0] + 0.3, y1 - 0.12, HROOF - 0.5), Vector3(SX[1] - 0.3, y1 - 0.12, HROOF - 0.5), 0.12, 0.12)
	seg(_items, pipe, Vector3(SX[0] + 0.3, y1 - 0.12, F3), Vector3(SX[0] + 0.3, y1 - 0.12, HROOF - 0.5), 0.12, 0.12)
	box(_ceil, slab_m(), (SX[0] + SX[1]) * 0.5, (HY1 + SY) * 0.5 + 0.1, HROOF, SX[1] - SX[0] + 0.5, SY - HY1 + 0.4, 0.4)
	label("STAIR B", SX[0] + T + 0.02, cy, F3 + 2.2, PI * 0.5, Color(0.85, 0.85, 0.8), 64)
	label("SKY LOUNGE", SX[0] + T + 0.02, cy, F3 + 1.9, PI * 0.5, Color(0.85, 0.68, 0.2), 40)
	label("NOT THIS WAY", SX[1] - T - 0.02, cy, F4 + 1.9, -PI * 0.5, Color(0.55, 0.02, 0.02), 56)
	_lz = F3
	_frame(true, HY1, SERVICE_DOOR[0], SERVICE_DOOR[1], SERVICE_DOOR[2], M("DoorSteel", Color(0.32, 0.35, 0.34), 0.5, 0.0, true))
	box(_items, tube(true), SX[0] + 1.1, y1 - 0.06, 2.7, 1.2, 0.06, 0.08)
	blood_trail(-52.0, -20.3, -51.0, -19.5, 6, true)
	litter(3, -52.7, -20.6, -51.2, -19.0)
	lamp("HotelServiceFoot", -51.6, -19.6, 2.6, Color(0.78, 0.95, 0.9), 1.4, 6.5, "flicker_lamp")
	_lz = F4
	_frame(true, HY1, SERVICE_TOP[0], SERVICE_TOP[1], SERVICE_TOP[2], M("DoorSteel", Color(0.32, 0.35, 0.34), 0.5, 0.0, true))
	box(_items, M("HotelAlarm", Color(1.0, 0.1, 0.06), 0.3, 3.0), -41.6, y1 - 0.1, 2.9, 0.16, 0.14, 0.12)
	lamp("HotelServiceTop", -41.6, -19.8, 2.6, Color(1.0, 0.25, 0.15), 1.5, 6.5, "alarm_lamp")
	_lz = 0.0


# --- The top floor's shell ----------------------------------------------------------------------------

func _top_walls() -> void:
	# The outer walls across the floor's edge.
	var edge: Material = b._pbr("painted_wall")
	for r in [[HX0 - T, HY0 - T, HX0, HY1 + T], [HX1, HY0 - T, HX1 + T, HY1 + T], [HX0 - T, HY0 - T, HX1 + T, HY0], [HX0 - T, HY1, HX1 + T, HY1 + T]]:
		gbox("Hotel4Edge", r[0], r[1], F4 - SLAB, r[2], r[3], F4, edge)
	gbox("Hotel4Floor", HX0, MID4, F4 - SLAB, HX1, HY1, F4, b._pbr("casino_carpet"))
	gbox("Hotel4FloorBall", HX0, HY0, F4 - SLAB, OFFICE_X, MID4, F4, b._pbr("dark_planks"))
	gbox("Hotel4FloorBed", OFFICE_X, HY0, F4 - SLAB, HX1, MID4, F4, b._pbr("casino_carpet"))
	use("HotelSky")
	hwall("Hotel4W", false, HX0, MID4, HY1, F4, H4, [ARCH], "", "Bar", DECK_H)
	hwall("Hotel4N", true, HY1, HX0, HX1, F4, H4, [SERVICE_TOP, _window_gap(2, MORE_SPAWNS)], "Bar", "", DECK_H)
	rng.state = MORE_SPAWNS[2][4]
	hwall("Hotel4E", false, HX1, MID4, HY1, F4, H4, [], "Bar", "", DECK_H)
	hwall("Hotel4Mid", true, MID4, HX0 + T, HX1 - T, F4, H4,
			[[-57.2, -54.2, 3.0], [-49.2, -47.6, 2.4], [-42.4, -40.8, 2.4], [-34.6, -33.0, 2.4]], "", "Bar", DECK_H)
	use("HotelBallroom")
	hwall("Hotel4S", true, HY0, HX0, BALL_X, F4, H4, [_window_gap(0, TOP_SPAWNS)], "", "Lobby", DECK_H)
	hwall("Hotel4W", false, HX0, HY0, MID4, F4, H4, [], "", "Lobby", DECK_H)
	hwall("Hotel4BallE", false, BALL_X, HY0, MID4, F4, H4, [[-33.6, -32.0, 2.4]], "Lobby", "", DECK_H)
	_face_x("Lobby", MID4 - T, -1.0, [[HX0 + T, -57.3]], DECK_H)
	_face_x("Lobby", MID4 - T, -1.0, [[-54.1, -49.3], [-47.5, BALL_X - T]], DECK_H)
	# The way in: marble, like the bar's, with the room's name in lights over it.
	for x in [-57.45, -53.95]:
		box(_furn, marble(), x, MID4, 0.0, 0.5, 0.6, 3.0)
		box(_furn, dark_marble(), x, MID4, 0.0, 0.58, 0.68, 0.4)
		box(_furn, gold(), x, MID4, 2.6, 0.56, 0.66, 0.1)
		solid(x, MID4, 0.0, 0.56, 0.66, 3.0)
	box(_furn, marble(), -55.7, MID4, 3.0, 4.1, 0.6, 0.42)
	box(_furn, gold(), -55.7, MID4, 2.96, 3.0, 0.62, 0.05)
	box(_furn, _wallpaper("Lobby")[0], -55.7, MID4 - T - 0.01, 3.42, 3.2, 0.03, 0.4)
	box(_items, dark_marble(), -55.7, MID4, 0.0, 3.0, 0.7, 0.012)
	_frame(true, MID4, -49.2, -47.6, 2.4, gold())
	_frame(false, BALL_X, -33.6, -32.0, 2.4, walnut())
	use("HotelOffice")
	hwall("Hotel4S", true, HY0, BALL_X, OFFICE_X, F4, H4, [_window_gap(1, TOP_SPAWNS)], "", "Room", ROOM_H)
	_face_y("Room", BALL_X + T, 1.0, [[HY0 + T, -33.7], [-31.9, MID4 - T]], ROOM_H)
	_face_x("Room", MID4 - T, -1.0, [[BALL_X + T, -42.5], [-40.7, OFFICE_X - T]], ROOM_H)
	hwall("Hotel4OfficeE", false, OFFICE_X, HY0, MID4, F4, H4, [[-39.4, -37.8, 2.3]], "Room", "", ROOM_H)
	_frame(true, MID4, -42.4, -40.8, 2.4, walnut())
	_frame(false, OFFICE_X, -39.4, -37.8, 2.3, walnut())
	use("HotelOwner")
	hwall("Hotel4S", true, HY0, OFFICE_X, HX1, F4, H4, [], "", "Suite", ROOM_H)
	hwall("Hotel4E", false, HX1, HY0, MID4, F4, H4, [_window_gap(3, MORE_SPAWNS)], "Suite", "", ROOM_H)
	rng.state = MORE_SPAWNS[3][4]
	_face_y("Suite", OFFICE_X + T, 1.0, [[HY0 + T, -39.5], [-37.7, MID4 - T]], ROOM_H)
	_face_x("Suite", MID4 - T, -1.0, [[OFFICE_X + T, -34.7], [-32.9, HX1 - T]], ROOM_H)
	_frame(true, MID4, -34.6, -33.0, 2.4, gold())
	_lz = 0.0


func _top_ceilings() -> void:
	_lz = F4
	var beam := M("HotelBeam", Color(0.19, 0.1, 0.06), 0.5, 0.0, true)
	var z := H4
	# The lounge: coffers in gold.
	use("HotelSky")
	box(_ceil, M("HotelSkyCeiling", Color(0.06, 0.1, 0.1), 0.85, 0.0, true), (HX0 + HX1) * 0.5, (MID4 + HY1) * 0.5, z - 0.03, HX1 - HX0, HY1 - MID4, 0.03)
	for i in 9:
		var x := -58.9 + i * 3.4
		box(_ceil, beam, x, (MID4 + HY1) * 0.5, z - 0.3, 0.3, HY1 - MID4, 0.28)
		box(_ceil, gold(), x, (MID4 + HY1) * 0.5, z - 0.32, 0.36, HY1 - MID4, 0.02)
	for y in [-24.4]:
		box(_ceil, beam, (HX0 + HX1) * 0.5, y, z - 0.36, HX1 - HX0, 0.4, 0.34)
		box(_ceil, gold(), (HX0 + HX1) * 0.5, y, z - 0.38, HX1 - HX0, 0.46, 0.02)
	# The ballroom: a broken skylight over the dance floor.
	use("HotelBallroom")
	var k := SKYLIGHT
	var cream := M("HotelBallCeiling", Color(0.33, 0.27, 0.2), 0.9, 0.0, true)
	for r in [[HX0, HY0, k[0], MID4], [k[1], HY0, BALL_X, MID4], [k[0], HY0, k[1], k[2]], [k[0], k[3], k[1], MID4]]:
		box(_ceil, cream, (r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5, z - 0.03, r[2] - r[0], r[3] - r[1], 0.03)
	var iron := M("HotelSkyIron", Color(0.1, 0.1, 0.1), 0.5)
	for x in 5:
		box(_ceil, iron, lerpf(k[0], k[1], x / 4.0), (k[2] + k[3]) * 0.5, z + 0.1, 0.07, k[3] - k[2], 0.1)
	for y in 4:
		box(_ceil, iron, (k[0] + k[1]) * 0.5, lerpf(k[2], k[3], y / 3.0), z + 0.1, k[1] - k[0], 0.07, 0.1)
	for e in [[k[0], (k[2] + k[3]) * 0.5, 0.16, k[3] - k[2] + 0.3], [k[1], (k[2] + k[3]) * 0.5, 0.16, k[3] - k[2] + 0.3],
			[(k[0] + k[1]) * 0.5, k[2], k[1] - k[0] + 0.3, 0.16], [(k[0] + k[1]) * 0.5, k[3], k[1] - k[0] + 0.3, 0.16]]:
		box(_ceil, gold(), e[0], e[1], z - 0.12, e[2], e[3], 0.12)
	for x in [-58.2, -47.6]:
		box(_ceil, beam, x, (HY0 + MID4) * 0.5, z - 0.3, 0.35, MID4 - HY0, 0.28)
		box(_ceil, gold(), x, (HY0 + MID4) * 0.5, z - 0.32, 0.4, MID4 - HY0, 0.02)
	for y in [-40.2, -32.0]:
		box(_ceil, beam, (HX0 + BALL_X) * 0.5, y, z - 0.3, BALL_X - HX0, 0.35, 0.28)
		box(_ceil, gold(), (HX0 + BALL_X) * 0.5, y, z - 0.32, BALL_X - HX0, 0.4, 0.02)
	# The owner's rooms, lower.
	for r in [["HotelOffice", BALL_X, OFFICE_X, Color(0.2, 0.13, 0.08)], ["HotelOwner", OFFICE_X, HX1, Color(0.16, 0.09, 0.14)]]:
		use(r[0])
		var cx: float = (r[1] + r[2]) * 0.5
		var cy := (HY0 + MID4) * 0.5
		box(_ceil, M(r[0] + "Ceiling", r[3], 0.7, 0.0, true), cx, cy, ROOM_H, r[2] - r[1], MID4 - HY0, 0.1)
		_ceil.solid(X(cx, cy, ROOM_H + 0.05), Vector3(r[2] - r[1], 0.1, MID4 - HY0))
		for y in [-39.0, -35.8, -32.6]:
			box(_ceil, beam, cx, y, ROOM_H - 0.14, r[2] - r[1], 0.25, 0.14)
	_lz = 0.0


# --- The rooms ------------------------------------------------------------------------------------------

## A marble column on the top floor.
func _column(x: float, y: float) -> void:
	box(_furn, dark_marble(), x, y, 0.0, 0.8, 0.8, 0.3)
	cyl(_furn, gold(), x, y, 0.3, 0.36, 0.08, 20)
	cyl(_furn, marble(), x, y, 0.38, 0.3, H4 - 1.1, 20, 0.27)
	cyl(_furn, gold(), x, y, H4 - 0.72, 0.29, 0.08, 20, 0.38)
	box(_furn, dark_marble(), x, y, H4 - 0.64, 0.78, 0.78, 0.26)
	solid(x, y, 0.0, 0.7, 0.7, H4 - 0.4)


## The Sky Lounge: sofas between the columns, a bar that ran dry, the house's first chip.
func _sky_lounge() -> void:
	_lz = F4
	use("HotelSky")
	_runner_x(-60.0, -31.2, -27.0, 2.6)
	for x in [-53.2, -46.4, -38.4]:
		_column(x, -24.4)
	# Sofas facing each other over low tables, along the north side.
	for g in [[-50.0, 0], [-35.6, 1]]:
		var x: float = g[0]
		_sofa(x, -21.75, 0.0, 2.8, PI)
		table(x, -23.0, 1.3, 0.65, 0.42, dark_marble(), brass())
		glass_(x - 0.3, -23.0, 0.42)
		glass_(x + 0.35, -22.9, 0.42, true)
		bottle_(x + 0.1, -23.1, 0.42, g[1])
		papers(x - 0.1, -22.9, 0.42, 1)
		box(_items, M("HotelRugGreen", Color(0.04, 0.14, 0.11), 0.95, 0.0, true), x, -23.0, 0.0, 3.6, 2.2, 0.01)
		box(_items, gold(), x, -23.0, 0.002, 3.3, 1.9, 0.0095)
		box(_items, M("HotelRugGreenIn", Color(0.07, 0.2, 0.16), 0.95, 0.0, true), x, -23.0, 0.003, 3.2, 1.8, 0.0105)
	# The little bar on the south wall between the doors, bottles lit from behind.
	var bx := -45.0
	box(_furn, walnut(), bx, MID4 + T + 0.2, 0.0, 3.6, 0.4, 0.95)
	box(_furn, dark_marble(), bx, MID4 + T + 0.22, 0.95, 3.7, 0.46, 0.05)
	for z in [1.3, 1.75, 2.2]:
		box(_furn, dark_wood(), bx, MID4 + T + 0.12, z, 3.4, 0.24, 0.04)
		box(_items, M("HotelSkyGlow", Color(0.2, 0.9, 0.6), 0.3, 1.2), bx, MID4 + T + 0.03, z - 0.03, 3.3, 0.02, 0.03)
		for i in 14:
			if rng.randf() < 0.6:
				bottle_(bx - 1.55 + i * 0.24, MID4 + T + 0.13, z + 0.04, rng.randi() % 4)
	solid(bx, MID4 + T + 0.22, 0.0, 3.7, 0.46, 1.0)
	for i in 5:
		glass_(bx - 1.4 + i * 0.5, MID4 + T + 0.25, 1.0, i % 2 == 0)
	# The house's first million, under glass by the east wall.
	var cx := -32.3
	box(_furn, dark_marble(), cx, -27.0, 0.0, 1.0, 1.0, 0.95)
	box(_furn, gold(), cx, -27.0, 0.95, 1.06, 1.06, 0.05)
	for i in 4:
		for j in 4 - i:
			for l in 4 - i:
				cyl(_items, gold() if (j + l) % 2 == 0 else chip(i), cx - (3 - i) * 0.09 + j * 0.18, -27.0 - (3 - i) * 0.09 + l * 0.18, 1.0 + i * 0.13, 0.075, 0.125, 12)
	box(_items, glass(), cx, -27.0, 1.0, 0.96, 0.96, 0.8)
	solid(cx, -27.0, 0.0, 1.05, 1.05, 1.8)
	label("OUR FIRST MILLION", cx - 0.52, -27.0, 0.62, -PI * 0.5, Color(0.95, 0.75, 0.3), 26)
	painting(HX1 - T - 0.02, -27.0, 2.5, PI * 0.5, 2.6, 1.3, Color(0.4, 0.3, 0.2))
	# The clock stopped at midnight.
	box(_furn, walnut(), -31.0, -22.0, 0.0, 0.5, 0.7, 2.5)
	box(_furn, gold(), -31.27, -22.0, 0.5, 0.02, 0.4, 1.0)
	_items.cyl(ceramic(), X(-31.26, -22.0, 2.05) * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO), 0.24, 0.24, 0.02, 24)
	box(_items, black(), -31.29, -22.0, 2.05, 0.01, 0.02, 0.19)
	box(_items, black(), -31.292, -21.985, 2.05, 0.01, 0.03, 0.13)
	solid(-31.0, -22.0, 0.0, 0.5, 0.7, 2.5)
	b._prop("slot_machine", "HotelSlot4", -31.07, -24.6, F4, -PI * 0.5)
	b._prop("slot_machine", "HotelSlot5", -31.07, -25.45, F4, -PI * 0.5)
	for p in [[-44.6, -21.7], [-59.8, -21.8], [-37.6, -28.9]]:
		plant(p[0], p[1])
	painting(-51.7, MID4 + T + 0.02, 2.1, 0.0, 2.2, 1.3, Color(0.2, 0.35, 0.3), 0.06)
	painting(-37.6, MID4 + T + 0.02, 2.2, 0.0, 1.5, 1.0, Color(0.5, 0.35, 0.2))
	painting(-47.4, HY1 - T - 0.02, 2.2, PI, 1.4, 1.0, Color(0.3, 0.25, 0.45), -0.12)
	for x in [-59.4, -52.4, -43.2, -39.4, -33.0]:
		_pilaster(x, HY1 - T, PI, DECK_H)
		_sconce(x, HY1 - T - 0.1, 2.0, PI, rng.randf() > 0.25)
	for x in [-53.2, -50.0, -39.2, -36.4, -31.6]:
		_pilaster(x, MID4 + T, 0.0, DECK_H)
		_sconce(x, MID4 + T + 0.1, 2.0, 0.0, rng.randf() > 0.25)
	for x in [-50.0, -35.6]:
		_boarded(x, HY1 - T, 1.3, PI, 1.6, 1.9)
	label("THE BALLROOM", -55.7, MID4 + 0.33, 3.21, PI, Color(1.0, 0.82, 0.4), 80)
	_number("PRIVATE", -43.0, MID4 + T)
	label("ONLY WINNERS LEAVE", -47.0, MID4 + T + 0.05, 3.1, PI, Color(0.55, 0.02, 0.02), 60)
	chandelier(-49.4, -27.0, H4 - 0.3, 0.7, 1.0)
	chandelier(-37.4, -27.0, H4 - 0.3, 0.7, 1.0)
	pool(-42.6, -26.2, 0.5)
	blood_trail(-42.6, -26.4, -41.7, -29.2, 8, true)
	for y in [-22.6, -23.0]:
		handprint(-41.6 + (y + 22.6), HY1 - T - 0.03, 1.3, PI)
	for s in [[-54.8, -22.4, 0.8, 0, true], [-44.0, -25.6, 2.2, 3, false]]:
		_suitcase(s[0], s[1], s[2], s[3], s[4])
	litter(9, -58.0, -28.6, -33.0, -23.0)
	lamp("HotelSkyW", -49.4, -26.6, 2.9, Color(1.0, 0.78, 0.48), 2.3, 11.0)
	lamp("HotelSkyE", -37.4, -26.6, 2.9, Color(1.0, 0.72, 0.42), 2.0, 10.5, "flicker_lamp")
	_lz = 0.0


## The ballroom: New Year's Eve, and nobody got to midnight.
func _ballroom() -> void:
	_lz = F4
	use("HotelBallroom")
	var k := SKYLIGHT
	# The dance floor, in squares, with a gold border.
	var x0 := -57.5
	var y0 := -39.6
	box(_items, gold(), x0 + 4.5, y0 + 3.5, 0.0, 9.3, 7.3, 0.006)
	for i in 9:
		for j in 7:
			box(_items, marble() if (i + j) % 2 == 0 else dark_marble(), x0 + i + 0.5, y0 + j + 0.5, 0.0, 0.99, 0.99, 0.01)
	# The chandelier came down through the skylight's light.
	chandelier(-53.2, -36.2, H4 + 0.1, 1.0, 1.35, true)
	for i in 36:
		box(_items, glass(), rng.randf_range(k[0], k[1]), rng.randf_range(k[2], k[3]), 0.01, rng.randf_range(0.05, 0.22), rng.randf_range(0.04, 0.16), 0.008, rng.randf() * TAU)
	# Tables round the floor, still laid.
	var cloth := M("HotelCloth", Color(0.46, 0.42, 0.35), 0.95, 0.0, true)
	for t in [[-59.0, -31.6, 0.3], [-51.6, -31.0, 1.2], [-46.9, -36.4, 2.0], [-46.9, -40.4, 0.8], [-51.8, -40.9, 1.6]]:
		round_table(t[0], t[1], 0.62, 0.76, cloth, gold())
		cyl(_furn, null, t[0], t[1], 0.42, 0.66, 0.32, 20, 0.62)
		round_cloth(_furn, cloth, X(t[0], t[1], 0.0), 0.63, 0.757, 0.34)
		chairs_round(t[0], t[1], 1.0, 3, velvet(), gold(), t[2], 0.35)
		for i in 3:
			plate(t[0] + cos(t[2] + i * TAU / 3) * 0.38, t[1] + sin(t[2] + i * TAU / 3) * 0.38, 0.76)
			glass_(t[0] + cos(t[2] + 0.6 + i * TAU / 3) * 0.3, t[1] + sin(t[2] + 0.6 + i * TAU / 3) * 0.3, 0.76, true)
		cyl(_items, gold(), t[0], t[1], 0.76, 0.05, 0.16, 10, 0.02)
		cyl(_items, M("LanternGlow", Color(1.0, 0.75, 0.4), 0.3, 3.0), t[0], t[1], 0.92, 0.02, 0.06, 8)
	# The band's corner: a gold floor, curtains, a grand piano, a microphone.
	for i in 16:
		box(_furn, curtain(), HX0 + T + (0.06 if i % 2 else 0.11), -40.9 + i * 0.3, 0.0, 0.08, 0.31, 3.3)
	box(_furn, gold(), HX0 + T + 0.12, -38.6, 3.3, 0.24, 5.0, 0.12)
	_piano(-59.0, -39.0)
	cyl(_furn, black(), -58.3, -36.6, 0.0, 0.16, 0.03, 12)
	cyl(_furn, chrome(), -58.3, -36.6, 0.03, 0.014, 1.5, 6)
	cyl(_items, black(), -58.3, -36.6, 1.53, 0.04, 0.12, 8, 0.05)
	# Banners, streamers, balloons, confetti.
	label("HAPPY NEW YEAR", HX0 + T + 0.26, -38.6, 2.75, PI * 0.5, Color(1.0, 0.82, 0.35), 120)
	var party := [Color(0.75, 0.1, 0.15), Color(0.85, 0.65, 0.25), Color(0.15, 0.3, 0.6), Color(0.6, 0.6, 0.62)]
	for i in 26:
		var up := i < 16
		var px := rng.randf_range(HX0 + 0.6, BALL_X - 0.6)
		var py := rng.randf_range(HY0 + 0.7, MID4 - 0.7)
		if up and px > k[0] - 0.3 and px < k[1] + 0.3 and py > k[2] - 0.3 and py < k[3] + 0.3:
			continue   # it went out of the skylight
		var pz := H4 - 0.36 if up else 0.0
		var pm := M("HotelBalloon%d" % (i % 4), party[i % 4], 0.3)
		cyl(_items, pm, px, py, pz, 0.05, 0.07, 10, 0.13)
		cyl(_items, pm, px, py, pz + 0.07, 0.13, 0.1, 10, 0.14)
		cyl(_items, pm, px, py, pz + 0.17, 0.14, 0.1, 10, 0.06)
		if up:
			box(_items, paper(), px, py, pz - 0.7, 0.008, 0.008, 0.7)
	for i in 110:
		box(_items, M("HotelBalloon%d" % (i % 4), party[i % 4], 0.3), rng.randf_range(HX0 + 0.5, BALL_X - 0.5), rng.randf_range(HY0 + 0.5, MID4 - 0.5), 0.011, 0.05, 0.03, 0.002, rng.randf() * TAU)
	for i in 5:
		var sx := -59.0 + i * 3.2
		for j in 6:
			var t0 := j / 6.0
			var t1 := (j + 1) / 6.0
			seg(_items, M("HotelBalloon%d" % (i % 4), party[i % 4], 0.3), Vector3(sx + t0 * 2.6, MID4 - T - 0.08, 3.5 - 2.0 * t0 * (1.0 - t0)), Vector3(sx + t1 * 2.6, MID4 - T - 0.08, 3.5 - 2.0 * t1 * (1.0 - t1)), 0.012, 0.09)
	painting(BALL_X - T - 0.02, -38.4, 2.1, PI * 0.5, 3.0, 1.6, Color(0.5, 0.35, 0.2), 0.05)
	for y in [-41.4, -35.6, -34.4, -30.6]:
		_pilaster(BALL_X - T, y, PI * 0.5, DECK_H)
		_sconce(BALL_X - T - 0.1, y, 2.0, PI * 0.5, rng.randf() > 0.3)
	for x in [-59.4, -54.4, -49.8, -46.0]:
		_pilaster(x, HY0 + T, 0.0, DECK_H)
		_sconce(x, HY0 + T + 0.1, 2.0, 0.0, rng.randf() > 0.3)
	_curtains(-56.6, HY0 + T)
	_boarded(-52.0, HY0 + T, 0.9, 0.0, 1.7, 2.2)
	_boarded(-47.9, HY0 + T, 0.9, 0.0, 1.7, 2.2)
	label("10  9  8  7", -49.9, HY0 + T + 0.05, 3.35, PI, Color(0.55, 0.02, 0.02), 64)
	pool(-55.6, -33.4, 0.7)
	pool(-50.8, -37.6, 0.5, false)
	blood_trail(-55.6, -33.4, -55.7, -30.2, 9, true)
	blood_trail(-56.4, -41.2, -54.0, -38.2, 8)
	lamp("HotelBallroom", -48.4, -34.4, 2.9, Color(1.0, 0.7, 0.4), 2.2, 10.5)
	lamp("HotelBallroomBand", -58.4, -36.6, 2.7, Color(1.0, 0.35, 0.3), 1.7, 8.5, "flicker_lamp")
	lamp("HotelSkylight", -53.0, -36.2, 3.4, Color(0.55, 0.7, 1.0), 1.4, 7.5)
	_lz = 0.0


## The owner's office: he watched every table from here, and kept what he took.
func _office() -> void:
	_lz = F4
	use("HotelOffice")
	var x := -41.5
	box(_items, M("HotelRug", Color(0.35, 0.05, 0.08), 0.95, 0.0, true), x, -36.4, 0.0, 4.6, 3.8, 0.01)
	box(_items, gold(), x, -36.4, 0.002, 4.2, 3.4, 0.0095)
	box(_items, M("HotelRugIn", Color(0.12, 0.05, 0.12), 0.95, 0.0, true), x, -36.4, 0.003, 4.1, 3.3, 0.0105)
	# The desk, facing the door.
	box(_furn, walnut(), x, -37.0, 0.0, 2.6, 1.1, 0.76)
	box(_furn, dark_marble(), x, -37.0, 0.76, 2.75, 1.25, 0.05)
	for e in [-0.85, 0.0, 0.85]:
		box(_furn, dark_wood(), x + e, -36.43, 0.12, 0.72, 0.03, 0.54)
		box(_items, gold(), x + e, -36.4, 0.36, 0.2, 0.03, 0.03)
	solid(x, -37.0, 0.0, 2.7, 1.2, 0.81)
	computer(x - 0.7, -37.1, 0.81, PI)
	papers(x + 0.2, -36.9, 0.81, 4)
	box(_items, leather(), x + 0.2, -37.1, 0.81, 0.55, 0.38, 0.02)
	cyl(_items, brass(), x + 0.95, -36.9, 0.81, 0.09, 0.03, 12)
	cyl(_items, brass(), x + 0.95, -36.9, 0.84, 0.012, 0.3, 6)
	box(_items, M("HotelDeskLamp", Color(0.1, 0.75, 0.35), 0.2, 1.3), x + 0.95, -36.9, 1.12, 0.32, 0.16, 0.1)
	bottle_(x + 0.55, -37.3, 0.81, 1)
	glass_(x + 0.7, -37.2, 0.81)
	chair(x + 0.1, -38.1, 0.2, leather(), gold())
	for e in [-0.8, 0.8]:
		chair(x + e, -35.4, PI + e * 0.3, velvet(), dark_wood(), e > 0.0)
	# His wall of screens: six still see the casino.
	box(_furn, dark_wood(), BALL_X + T + 0.12, -37.6, 0.7, 0.24, 3.6, 2.0)
	for i in 4:
		for j in 3:
			var on := (i * 5 + j * 3) % 4 != 1
			box(_items, plastic(), BALL_X + T + 0.26, -38.95 + i * 0.9, 0.8 + j * 0.62, 0.06, 0.8, 0.54)
			box(_items, M("HotelMonitor%d" % (j % 2), [Color(0.3, 0.6, 0.55), Color(0.4, 0.5, 0.6)][j % 2], 0.3, 0.9) if on else black(), BALL_X + T + 0.295, -38.95 + i * 0.9, 0.84 + j * 0.62, 0.01, 0.72, 0.46)
			if on:
				for q in 3:
					box(_items, black(), BALL_X + T + 0.302, -39.15 + i * 0.9 + q * 0.18, 0.86 + j * 0.62, 0.004, 0.1, rng.randf_range(0.1, 0.3))
	solid(BALL_X + T + 0.18, -37.6, 0.0, 0.36, 3.6, 2.7)
	# Books and trophies along the east wall.
	for s in [-34.6, -32.2]:
		box(_furn, walnut(), OFFICE_X - T - 0.18, s, 0.0, 0.36, 2.1, 0.1)
		for e in [-1.05, 0.0, 1.05]:
			box(_furn, walnut(), OFFICE_X - T - 0.18, s + e, 0.0, 0.36, 0.05, 2.4)
		for z in 5:
			box(_furn, walnut(), OFFICE_X - T - 0.18, s, 0.5 + z * 0.47, 0.36, 2.1, 0.04)
			for i in 18:
				if rng.randf() < 0.75:
					box(_items, M("Book%d" % (i % 5), [Color(0.3, 0.05, 0.05), Color(0.06, 0.15, 0.1), Color(0.1, 0.1, 0.25), Color(0.4, 0.28, 0.1), Color(0.12, 0.08, 0.06)][i % 5], 0.8), OFFICE_X - T - 0.16, s - 0.96 + i * 0.112, 0.1 + z * 0.47, 0.22, 0.07, rng.randf_range(0.24, 0.36))
		solid(OFFICE_X - T - 0.18, s, 0.0, 0.36, 2.1, 2.45)
	# The safe stands open; most of it is on the floor.
	box(_furn, steel(), -44.3, -31.0, 0.0, 1.0, 0.9, 0.08)
	for e in [[-44.77, -31.0, 0.06, 0.9], [-43.83, -31.0, 0.06, 0.9], [-44.3, -30.58, 1.0, 0.06]]:
		box(_furn, steel(), e[0], e[1], 0.0, e[2], e[3], 1.4)
	box(_furn, steel(), -44.3, -31.0, 1.4, 1.0, 0.9, 0.08)
	box(_furn, steel(), -43.8, -31.85, 0.05, 0.08, 0.85, 1.38, -0.35)
	box(_items, gold(), -44.3, -30.95, 0.08, 0.6, 0.35, 0.25)
	box(_furn, steel(), -44.3, -31.0, 0.7, 0.9, 0.8, 0.03)
	solid(-44.3, -31.0, 0.0, 1.0, 0.9, 1.48)
	for i in 34:
		box(_items, M("OvBill", Color(0.45, 0.6, 0.42), 0.9), -43.8 + rng.randf_range(-0.9, 1.8), -32.4 + rng.randf_range(-1.0, 0.8), 0.011 + i * 0.0002, 0.16, 0.07, 0.003, rng.randf() * TAU)
	# Himself, in oils, over the window's side; a wheel from the first table.
	painting(-43.4, HY0 + T + 0.02, 1.95, 0.0, 1.5, 1.6, Color(0.35, 0.25, 0.15))
	var wheel := X(OFFICE_X - T - 0.03, -40.7, 1.8, PI * 0.5) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	_items.cyl(walnut(), wheel, 0.55, 0.55, 0.05, 28)
	_items.cyl(gold(), wheel, 0.44, 0.44, 0.06, 28)
	for i in 24:
		var a := TAU * i / 24.0
		_items.box(M("OvRed", Color(0.5, 0.03, 0.04), 0.5) if i % 2 else black(), wheel * Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 0.36, 0.055, sin(a) * 0.36)), Vector3(0.14, 0.03, 0.085))
	_items.cyl(gold(), wheel, 0.1, 0.04, 0.12, 12)
	_curtains(-40.6, HY0 + T)
	label("THE HOUSE ALWAYS WINS", -41.6, MID4 - T - 0.05, 2.7, 0.0, Color(0.55, 0.02, 0.02), 44)
	pool(-41.0, -38.6, 0.55)
	blood_trail(-41.0, -38.6, -38.4, -38.6, 8, true)
	handprint(x - 0.3, -36.39, 0.62, 0.0)
	litter(6, -44.5, -41.0, -38.8, -33.0)
	pendant(x, -36.6, ROOM_H, 2.25, M("HotelShadeGreen", Color(0.03, 0.2, 0.12), 0.4))
	lamp("HotelOffice", x, -36.4, 2.1, Color(1.0, 0.78, 0.5), 1.8, 8.5)
	lamp("HotelScreens", -43.6, -37.6, 1.7, Color(0.5, 0.85, 0.85), 0.9, 4.5, "flicker_lamp")
	_lz = 0.0


## His bedroom: four posts, a dressing table, and the door he didn't get shut.
func _bedroom() -> void:
	_lz = F4
	use("HotelOwner")
	var cover := M("HotelCoverOwner", Color(0.25, 0.03, 0.12), 0.95, 0.0, true)
	var bx := -31.9
	var by := -36.0
	_bed(bx, by, PI * 0.5, 2.0, cover, true)
	for ex in [-1.02, 1.02]:
		for ey in [-1.05, 1.05]:
			cyl(_furn, dark_wood(), bx + ex, by + ey, 0.0, 0.06, 2.5, 10, 0.045)
			cyl(_furn, gold(), bx + ex, by + ey, 2.5, 0.07, 0.1, 10, 0.0)
	for ey in [-1.05, 1.05]:
		box(_furn, dark_wood(), bx, by + ey, 2.38, 2.1, 0.07, 0.08)
		for i in 4:
			box(_items, cover, bx + 0.6 + i * 0.12, by + ey + (0.03 if i % 2 else -0.03), 0.35, 0.1, 0.05, 2.03)
	for ex in [-1.02, 1.02]:
		box(_furn, dark_wood(), bx + ex, by, 2.38, 0.07, 2.1, 0.08)
	box(_items, cover, bx, by, 2.46, 2.1, 2.16, 0.025)
	_nightstand(-30.95, -34.4)
	_nightstand(-30.95, -37.6, false)
	box(_items, M("HotelRug", Color(0.35, 0.05, 0.08), 0.95, 0.0, true), -33.9, -36.0, 0.0, 3.4, 4.0, 0.01, 0.05)
	# Dressing table and its mirror, wardrobe with the suits still in it.
	table(-36.0, -41.45, 1.7, 0.55, 0.78, walnut(), gold())
	_items.cyl(M("HotelMirror", Color(0.25, 0.27, 0.28), 0.05), X(-36.0, -41.72, 1.55, 0.0) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), 0.5, 0.5, 0.03, 28)
	for i in 10:
		var a := -0.3 + i * 0.415
		_items.cyl(bulb(i % 4 != 1), X(-36.0 + cos(a) * 0.58, -41.7, 1.55 + sin(a) * 0.58), 0.035, 0.035, 0.05, 8)
	for i in 5:
		bottle_(-36.6 + i * 0.22, -41.5, 0.78, i, i == 3)
	chair(-36.0, -40.7, PI, velvet(), gold())
	box(_furn, walnut(), -32.6, -41.45, 0.0, 2.4, 0.08, 2.3)
	for e in [-1.2, 0.0, 1.2]:
		box(_furn, walnut(), -32.6 + e, -41.4, 0.0, 0.06, 0.7, 2.3)
	box(_furn, walnut(), -32.6, -41.4, 2.25, 2.5, 0.75, 0.08)
	seg(_items, brass(), Vector3(-33.8, -41.4, 1.95), Vector3(-31.4, -41.4, 1.95), 0.03, 0.03)
	for i in 9:
		box(_items, M("HotelSuit%d" % (i % 3), [Color(0.05, 0.05, 0.07), Color(0.18, 0.18, 0.2), Color(0.3, 0.05, 0.08)][i % 3], 0.95), -33.65 + i * 0.25, -41.4, 0.85, 0.1, 0.5, 1.05)
	solid(-32.6, -41.4, 0.0, 2.5, 0.75, 2.3)
	# A chaise by the door, his cases packed.
	_bench(-36.9, -33.6, PI * 0.5, 1.7)
	for s in [[-36.6, -31.6, 0.2, 1, true], [-36.0, -31.2, 0.9, 3, false], [-32.0, -31.0, 1.9, 0, false]]:
		_suitcase(s[0], s[1], s[2], s[3], s[4])
	_leaf(-34.65, MID4 - T - 0.1, PI * 0.5 + 0.12, 1.45)
	painting(OFFICE_X + T + 0.02, -36.0, 1.95, -PI * 0.5, 1.6, 1.1, Color(0.4, 0.2, 0.3), -0.08)
	_boarded(HX1 - T, -32.0, 0.8, PI * 0.5, 1.4, 1.9)
	plant(-31.2, -30.4)
	pool(-34.6, -38.6, 0.5)
	blood_trail(-34.6, -38.6, -33.9, -30.4, 14, true)
	handprint(-34.75, MID4 - T - 0.03, 1.25, PI)
	litter(4, -36.5, -40.0, -33.5, -32.0)
	pendant(-34.2, -33.6, ROOM_H, 2.3, velvet())
	lamp("HotelOwner", -34.0, -35.0, 2.0, Color(1.0, 0.6, 0.45), 1.8, 8.5)
	lamp("HotelVanity", -36.0, -40.6, 1.7, Color(1.0, 0.82, 0.6), 0.9, 4.5, "dying_lamp")
	_lz = 0.0


# --- Outside -----------------------------------------------------------------------------------------------

func _top_front() -> void:
	_lz = 0.0
	use("HotelFrontTop")   # not HotelFront: casino_hotel.gd's meshes have that name
	var z := F4 - 0.15
	box(_items, crown_c(), -45.5, HY0 - 0.22, z, 30.6, 0.16, 0.3)
	box(_items, crown_c(), HX1 + 0.22, -31.5, z, 0.16, 21.0, 0.3)
	for x in [-52.0, -47.9, -36.0, -33.0]:
		_boarded(x, HY0 - T, F4 + 0.7, PI, 1.5, 2.0, is_equal_approx(x, -47.9))
	for y in [-35.4, -32.0, -25.0]:   # a real one is at -39.4
		_boarded(HX1 + T, y, F4 + 0.8, -PI * 0.5, 1.5, 2.0, is_equal_approx(y, -25.0))

