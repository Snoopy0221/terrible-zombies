extends "res://scripts/dev/casino_overhaul.gd"
## Third pass over the casino map, run by build_casino_map.gd after the windows:
## the parking garage's two upper decks.
##   P1  the ground floor (the player's start): now a ramp up along its north
##       wall, the stair core's door and the lifts, and its ceiling.
##   P2  valet overflow: cold fluorescent light, an evacuation gone wrong (a car
##       into a pillar, luggage left behind, a barricade knocked over).
##   P3  the top deck, reserved for high rollers: dying sodium light, a burned-
##       out car, an ambulance, the survivors' last stand by the stairs, a roof
##       that leaks and has partly come down.
## Decks connect by ramps along the north wall (P1 -> P2 rising east, P2 -> P3
## rising west) and by a stair core west of the garage (two flights a storey).
## The lifts are out of order. Deck edges are parapets, open above, with panes
## only the player bumps into; zombies come over the parapets from scaffolds
## (DECK_SPAWNS) as well as up from P1.
##
## Coordinates are the map's (metres, x east, y north, z up). Floors, walls,
## ramps and stairs are CSG in the navigation region, so zombies path between
## decks; dressing goes into merged meshes like the other passes.

const F2 := 4.25          ## P2 floor (top of the slab over P1)
const F3 := 8.5           ## P3 floor
const ROOF := 12.5        ## underside of the roof
const DECK_H := 4.0       ## floor to the slab above
const SLAB := 0.25
const GX0 := -24.0        ## garage wall lines
const GX1 := 24.0
const GY0 := -42.0
const GY1 := -21.0
const AX0 := -30.5        ## stair core: west wall line
const AY0 := -28.5        ## stair core: south wall line
const LANE0 := -24.4      ## ramp lanes along the north wall
const LANE1 := -21.15
const RAMP_A := [5.0, 21.0]     ## P1 -> P2, rising east
const RAMP_B := [-5.0, -21.0]   ## P2 -> P3, rising west
const HOLE_A := [11.5, 21.0]    ## opening in P2's floor over ramp A (x)
const HOLE_B := [-21.0, -11.5]  ## in P3's floor over ramp B
const DOOR0 := -28.35     ## stair door in the x = -24 wall (y)
const DOOR1 := -26.6
const DOOR_H := 2.4
const PARAPET := 1.1
const OPEN_TOP := 3.1     ## top of the open band along the deck edges
const PILLARS_X := [-15.0, -5.25, 5.25, 15.0]
const PILLARS_Y := [-36.0, -27.0]
## Zombies on the upper decks come up scaffolds outside and over the parapet:
## [x, y on the wall line, outward normal, deck floor].
const DECK_SPAWNS := [
	[24.0, -37.5, Vector2(1, 0), F2], [-9.0, -42.0, Vector2(0, -1), F2],
	[-24.0, -33.0, Vector2(-1, 0), F3], [9.0, -42.0, Vector2(0, -1), F3],
]
## Stairs: a west flight up north, a landing, an east flight up south.
const FLIGHT_Y := [-26.6, -22.9]
const FLIGHT_W := [-30.35, -27.45]
const FLIGHT_E := [-27.05, -24.15]
const STEPS := 12
const LIFT_Y := -22.8     ## the lifts, on the garage face of the stair core

var _lz := 0.0            ## the deck being dressed: added to every z
var _invisible: StandardMaterial3D
var _steps_kit: Kit


func P(x: float, y: float, z: float) -> Vector3:
	return Vector3(x + _shift.x + _off.x, z + _lz, -(y + _shift.y + _off.y))


func build() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_DIR))
	rng.seed = 4425
	b._in("Garage")
	_lamps = Node3D.new()
	_lamps.name = "GarageDeckLamps"
	b._add(b._root, _lamps)
	_invisible = StandardMaterial3D.new()
	_invisible.resource_name = "InvisibleCollider"
	_invisible.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_invisible.albedo_color = Color(1, 1, 1, 0)
	_invisible.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_steps_kit = Kit.new()
	_steps_kit.name = "GarageStairSteps"
	_kits.append([_steps_kit, b._decor, true])
	_structure()
	_ramps()
	_stairs()
	_deck_ceilings()
	_deck_p1()
	_deck_p2()
	_deck_p3()
	_outside()
	_deck_spawns()
	_lz = 0.0
	_finish()


# --- Helpers -----------------------------------------------------------------------------

func slab_m() -> Material: return b._mat("DeckSlab", Color(0.36, 0.36, 0.35), 0.9)
func deck_conc() -> Material: return b._mat("DeckConcrete", Color(0.47, 0.47, 0.45), 0.9)
func paint_w() -> Material: return M("DeckPaintWhite", Color(0.82, 0.82, 0.78), 0.8, 0.0, true)
func paint_y() -> Material: return M("DeckPaintYellow", Color(0.85, 0.68, 0.1), 0.8, 0.0, true)
func hazard(i: int) -> Material:
	return M("OvHazardY", Color(0.85, 0.65, 0.05), 0.7, 0.0, true) if i % 2 == 0 else M("OvHazardK", Color(0.04, 0.04, 0.04), 0.7, 0.0, true)


## A CSG box in the navigation region (collides, zombies path over it).
func gbox(name: String, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, m: Material) -> void:
	b._box(name, minf(x0, x1), minf(y0, y1), z0, maxf(x0, x1), maxf(y0, y1), z1, m)


## A CSG prism in the navigation region: a run along x (along_x) or y from a0 to
## a1, across c0..c1; its top goes from z0 to z1 along the run, its bottom from
## bot0 to bot1. Ramps, stair flights and the sloped walls beside them.
func wedge(name: String, along_x: bool, a0: float, a1: float, c0: float, c1: float, z0: float, z1: float, bot0: float, bot1: float, m: Material) -> void:
	var d2 := Vector2(signf(a1 - a0), 0.0) if along_x else Vector2(0.0, signf(a1 - a0))
	var dg := Vector3(d2.x, 0.0, -d2.y)           # the run, in Godot's axes
	var zax := dg.cross(Vector3.UP)
	var ext := Vector2(-zax.x, zax.z)             # where the polygon is extruded (-local z), map axes
	var lo := minf(c0, c1)
	var hi := maxf(c0, c1)
	var cs := lo if (ext.y if along_x else ext.x) > 0.0 else hi
	var start := Vector2(a0, cs) if along_x else Vector2(cs, a0)
	var length := absf(a1 - a0)
	var poly := CSGPolygon3D.new()
	poly.name = name
	poly.polygon = PackedVector2Array([Vector2(0, bot0), Vector2(length, bot1), Vector2(length, z1), Vector2(0, z0)])
	poly.depth = hi - lo
	poly.material = m
	poly.transform = Transform3D(Basis(dg, Vector3.UP, zax), Vector3(start.x, 0.0, -start.y))
	b._add(b._geo, poly)


## A flat plate of a partner material (deck asphalt), not colliding.
func deck_plate(name: String, x0: float, y0: float, x1: float, y1: float, z: float, m: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(absf(x1 - x0), 0.02, absf(y1 - y0))
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.position = b._p((x0 + x1) * 0.5, (y0 + y1) * 0.5, z + 0.01)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b._add(b._decor, mi)


## A pane only the player bumps into (layer 64, like the windows'): the open band
## along a deck edge. Bullets and zombies go through.
func pane(name: String, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float) -> void:
	var body := StaticBody3D.new()
	body.name = name
	body.collision_layer = 64
	body.collision_mask = 0
	body.position = b._p((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	b._add(b._root, body)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(absf(x1 - x0), absf(z1 - z0), absf(y1 - y0))
	cs.shape = shape
	b._add(body, cs)


## A bar from p0 to p1 (map coords, with _lz), `w` wide and `h` tall: handrails, pipes, rebar.
func seg(k: Kit, m: Material, p0: Vector3, p1: Vector3, w: float, h: float) -> void:
	var a := P(p0.x, p0.y, p0.z)
	var c := P(p1.x, p1.y, p1.z)
	var dz := (c - a).normalized()
	var xa := Vector3.UP.cross(dz)
	if xa.length() < 0.01:
		xa = Vector3.RIGHT
	xa = xa.normalized()
	var ya := dz.cross(xa)
	k.box(m, Transform3D(Basis(xa, ya, dz), (a + c) * 0.5), Vector3(w, h, a.distance_to(c)))


## Text painted flat on the floor, reading from the south when yaw is 0.
func floor_text(text: String, x: float, y: float, z: float, yaw: float, color: Color, size := 200) -> void:
	var l := Label3D.new()
	l.name = "Floor" + text.replace(" ", "")
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = color
	l.shaded = true
	l.double_sided = false
	l.position = P(x, y, z + 0.015)
	l.rotation = Vector3(-PI * 0.5, yaw, 0.0)
	b._add(b._decor, l)


func cone(x: float, y: float, fallen := false) -> void:
	var m := M("Cone", Color(1.0, 0.35, 0.05), 0.6)
	if fallen:
		var f := X(x, y, 0.12, rng.randf() * TAU) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.25, 0))
		_items.cyl(m, f, 0.13, 0.02, 0.5, 10)
	else:
		box(_items, black(), x, y, 0.0, 0.34, 0.34, 0.03)
		cyl(_items, m, x, y, 0.03, 0.13, 0.5, 10, 0.02)
		cyl(_items, M("ConeBand", Color(0.9, 0.9, 0.88), 0.5), x, y, 0.3, 0.085, 0.07, 10, 0.07)


func litter(n: int, x0: float, y0: float, x1: float, y1: float) -> void:
	for i in n:
		var x := rng.randf_range(x0, x1)
		var y := rng.randf_range(y0, y1)
		if rng.randf() < 0.55:
			box(_items, paper(), x, y, 0.0, 0.42, 0.3, 0.006, rng.randf() * TAU)
		else:
			var f := X(x, y, 0.035, rng.randf() * TAU) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.06, 0))
			_items.cyl(M("Can%d" % (i % 3), [Color(0.7, 0.1, 0.1), Color(0.1, 0.3, 0.7), Color(0.75, 0.75, 0.7)][i % 3], 0.3), f, 0.033, 0.033, 0.12, 8)


func oil(x: float, y: float, r: float) -> void:
	cyl(_items, M("Oil", Color(0.02, 0.02, 0.02), 0.15), x, y, 0.0, r, 0.006, 14)


# --- Structure ---------------------------------------------------------------------------

func _structure() -> void:
	var wall: Material = b._pbr("painted_wall")
	var conc := deck_conc()
	for f in [F2, F3]:
		var hole: Array = HOLE_A if f == F2 else HOLE_B
		gbox("DeckSlab", GX0, GY0, f - SLAB, GX1, LANE0, f, slab_m())
		gbox("DeckSlab", GX0, LANE0, f - SLAB, hole[0], GY1, f, slab_m())
		gbox("DeckSlab", hole[1], LANE0, f - SLAB, GX1, GY1, f, slab_m())
		var asphalt: Material = b._pbr("asphalt")
		deck_plate("DeckAsphalt", GX0, GY0, GX1, LANE0, f, asphalt)
		deck_plate("DeckAsphalt", GX0, LANE0, hole[0], GY1, f, asphalt)
		deck_plate("DeckAsphalt", hole[1], LANE0, GX1, GY1, f, asphalt)
		_edge(true, GY0, GX0, GX1, f)
		_edge(false, GX1, GY0, GY1, f)
		_edge(false, GX0, GY0, AY0, f)
		for px in PILLARS_X:
			for py in PILLARS_Y:
				gbox("DeckPillar", px - 0.4, py - 0.4, f, px + 0.4, py + 0.4, f + DECK_H, conc)
	# North: the casino's wall goes on up to the roof, over the stair core too.
	gbox("DeckNorthWall", AX0 - 0.15, GY1 - 0.15, DECK_H, GX1 + 0.15, GY1 + 0.15, ROOF + SLAB, wall)
	# The stair core: its walls, floor, and the wall it shares with the garage
	# (a door on each deck; P1's opening is in the builder's GarageWest wall).
	# Its west wall has the hotel's doors on P2 and P3 (casino_hotel.gd).
	gbox("StairWallW", AX0 - 0.15, DOOR1, 0.0, AX0 + 0.15, GY1, ROOF + SLAB, wall)
	gbox("StairWallW", AX0 - 0.15, AY0 - 0.15, 0.0, AX0 + 0.15, DOOR1, F2 - SLAB, wall)
	for f in [F2, F3]:
		gbox("StairWallWHead", AX0 - 0.15, AY0 - 0.15, f + DOOR_H, AX0 + 0.15, DOOR1, f + DECK_H + (SLAB if f == F3 else 0.0), wall)
	gbox("StairWallS", AX0 - 0.15, AY0 - 0.15, 0.0, GX0 + 0.15, AY0 + 0.15, ROOF + SLAB, wall)
	gbox("StairFloor", AX0, AY0, -0.5, GX0, GY1, 0.0, conc)
	gbox("StairWallE", GX0 - 0.15, DOOR1, DECK_H, GX0 + 0.15, GY1, ROOF + SLAB, wall)
	gbox("StairDoorHead", GX0 - 0.15, DOOR0, DOOR_H, GX0 + 0.15, DOOR1, F2, wall)
	for f in [F2, F3]:
		gbox("StairDoorHead", GX0 - 0.15, DOOR0, f + DOOR_H, GX0 + 0.15, DOOR1, f + DECK_H + SLAB, wall)
	# The roof: outside the navigation region, like the casino's ceilings.
	use("GarageRoof")
	for r in [[GX0 - 0.3, GY0 - 0.3, GX1 + 0.3, GY1], [AX0 - 0.15, AY0 - 0.15, GX0, GY1]]:
		var cx: float = (r[0] + r[2]) * 0.5
		var cy: float = (r[1] + r[3]) * 0.5
		var w: float = r[2] - r[0]
		var d: float = r[3] - r[1]
		box(_ceil, slab_m(), cx, cy, ROOF, w, d, SLAB + 0.15)
		_ceil.solid(X(cx, cy, ROOF).translated_local(Vector3(0, (SLAB + 0.15) * 0.5, 0)), Vector3(w, SLAB + 0.15, d))


## One edge of a deck: parapet, the open band above it (a player-only pane),
## a spandrel beam under the slab above, columns every 6 m or so.
func _edge(along_x: bool, line: float, a0: float, a1: float, f: float) -> void:
	var conc := deck_conc()
	var t := 0.15
	if along_x:
		gbox("DeckParapet", a0, line - t, f, a1, line + t, f + PARAPET, conc)
		gbox("DeckSpandrel", a0, line - t, f + OPEN_TOP, a1, line + t, f + DECK_H, conc)
		pane("DeckEdgePane", a0, line - t, f + PARAPET, a1, line + t, f + OPEN_TOP)
	else:
		gbox("DeckParapet", line - t, a0, f, line + t, a1, f + PARAPET, conc)
		gbox("DeckSpandrel", line - t, a0, f + OPEN_TOP, line + t, a1, f + DECK_H, conc)
		pane("DeckEdgePane", line - t, a0, f + PARAPET, line + t, a1, f + OPEN_TOP)
	var n := maxi(int(round(absf(a1 - a0) / 6.0)), 1)
	for i in n + 1:
		var c := lerpf(a0, a1, float(i) / n)
		if along_x:
			gbox("DeckColumn", c - 0.3, line - 0.3, f, c + 0.3, line + 0.3, f + DECK_H, conc)
		else:
			gbox("DeckColumn", line - 0.3, c - 0.3, f, line + 0.3, c + 0.3, f + DECK_H, conc)


func _ramps() -> void:
	var deck: Material = b._pbr("asphalt")
	var conc := deck_conc()
	wedge("RampP1P2", true, RAMP_A[0], RAMP_A[1], LANE0, LANE1, 0.0, F2, -0.1, -0.1, deck)
	wedge("RampP1P2Wall", true, RAMP_A[0], RAMP_A[1], LANE0 - 0.15, LANE0, 1.0, F2 + 1.0, -0.1, -0.1, conc)
	wedge("RampP2P3", true, RAMP_B[0], RAMP_B[1], LANE0, LANE1, F2, F3, F2 - 0.1, F2 - 0.1, deck)
	wedge("RampP2P3Wall", true, RAMP_B[0], RAMP_B[1], LANE0 - 0.15, LANE0, F2 + 1.0, F3 + 1.0, F2 - 0.1, F2 - 0.1, conc)
	# Rails round the openings the ramps come up through.
	gbox("RampRail", HOLE_A[0], LANE0 - 0.15, F2, HOLE_A[1], LANE0, F2 + PARAPET, conc)
	gbox("RampRail", HOLE_A[0] - 0.15, LANE0, F2, HOLE_A[0], LANE1, F2 + PARAPET, conc)
	gbox("RampRail", HOLE_B[0], LANE0 - 0.15, F3, HOLE_B[1], LANE0, F3 + PARAPET, conc)
	gbox("RampRail", HOLE_B[1], LANE0, F3, HOLE_B[1] + 0.15, LANE1, F3 + PARAPET, conc)
	# Paint: hazard chevrons where each ramp starts, a centre line up it,
	# kerb stripes on the walls beside them.
	use("GarageP1")
	for r in [[RAMP_A, 0.0, F2], [RAMP_B, F2, F3]]:
		var ra: Array = r[0]
		var z0: float = r[1]
		var z1: float = r[2]
		var dir := signf(ra[1] - ra[0])
		for i in 6:
			box(_items, hazard(i), ra[0] - dir * 0.3, LANE0 + 0.27 + i * 0.54, z0 + 0.004, 0.5, 0.54, 0.006)
		for i in 7:
			var t0 := (i * 2.0 + 0.5) / 16.0
			var t1 := (i * 2.0 + 1.5) / 16.0
			var xa: float = lerpf(ra[0], ra[1], t0)
			var xb: float = lerpf(ra[0], ra[1], t1)
			seg(_items, paint_y(), Vector3(xa, (LANE0 + LANE1) * 0.5, lerpf(z0, z1, t0) + 0.012), Vector3(xb, (LANE0 + LANE1) * 0.5, lerpf(z0, z1, t1) + 0.012), 0.12, 0.006)
		for i in 16:
			var ta := i / 16.0
			var tb := (i + 1) / 16.0
			var xa2: float = lerpf(ra[0], ra[1], ta)
			var xb2: float = lerpf(ra[0], ra[1], tb)
			seg(_items, hazard(i), Vector3(xa2, LANE0 + 0.01, lerpf(z0, z1, ta) + 0.25), Vector3(xb2, LANE0 + 0.01, lerpf(z0, z1, tb) + 0.25), 0.02, 0.3)


func _stairs() -> void:
	var conc := deck_conc()
	var half := F2 * 0.5
	# P1 -> P2: solid underneath (nothing below them). Collision is a smooth slope
	# (invisible), the steps are dressing.
	wedge("StairP1W", false, FLIGHT_Y[0], FLIGHT_Y[1], FLIGHT_W[0], FLIGHT_W[1], 0.0, half, -0.1, -0.1, _invisible)
	gbox("StairP1Landing", FLIGHT_W[0], FLIGHT_Y[1], -0.1, FLIGHT_E[1], LANE1, half, conc)
	wedge("StairP1E", false, FLIGHT_Y[1], FLIGHT_Y[0], FLIGHT_E[0], FLIGHT_E[1], half, F2, -0.1, -0.1, _invisible)
	gbox("StairP1EFace", FLIGHT_E[0], FLIGHT_Y[0] - 0.08, 0.0, FLIGHT_E[1], FLIGHT_Y[0], F2 - 0.2, conc)
	# P2 -> P3: slabs (P1's flights are under them).
	wedge("StairP2W", false, FLIGHT_Y[0], FLIGHT_Y[1], FLIGHT_W[0], FLIGHT_W[1], F2, F2 + half, F2 - 0.3, F2 + half - 0.3, _invisible)
	gbox("StairP2Landing", FLIGHT_W[0], FLIGHT_Y[1], F2 + half - 0.3, FLIGHT_E[1], LANE1, F2 + half, conc)
	wedge("StairP2E", false, FLIGHT_Y[1], FLIGHT_Y[0], FLIGHT_E[0], FLIGHT_E[1], F2 + half, F3, F2 + half - 0.3, F3 - 0.3, _invisible)
	for f in [F2, F3]:
		gbox("StairLandingS", FLIGHT_W[0], DOOR0, f - SLAB, GX0 + 0.05, DOOR1, f, conc)
	gbox("StairCore", FLIGHT_W[1], FLIGHT_Y[0], 0.0, FLIGHT_E[0], FLIGHT_Y[1], ROOF, conc)
	# P3: nothing above, so a rail where the west flight drops away below.
	gbox("StairRailP3", FLIGHT_W[0], DOOR1, F3, FLIGHT_W[1], DOOR1 + 0.08, F3 + PARAPET, conc)
	# The steps, nosings and handrails.
	var tread := M("StairTread", Color(0.5, 0.5, 0.48), 0.85, 0.0, true)
	_flight(FLIGHT_W, FLIGHT_Y[0], FLIGHT_Y[1], 0.0, half, 0.0, tread)
	_flight(FLIGHT_E, FLIGHT_Y[1], FLIGHT_Y[0], half, F2, 0.0, tread)
	_flight(FLIGHT_W, FLIGHT_Y[0], FLIGHT_Y[1], F2, F2 + half, -100.0, tread)
	_flight(FLIGHT_E, FLIGHT_Y[1], FLIGHT_Y[0], F2 + half, F3, -100.0, tread)
	var rail := M("StairRail", Color(0.75, 0.6, 0.08), 0.45)
	for f in [0.0, F2]:
		for x in [FLIGHT_W[0] + 0.06, FLIGHT_W[1] - 0.06]:
			seg(_steps_kit, rail, Vector3(x, FLIGHT_Y[0], f + 0.95), Vector3(x, FLIGHT_Y[1], f + half + 0.95), 0.05, 0.05)
		for x in [FLIGHT_E[0] + 0.06, FLIGHT_E[1] - 0.06]:
			seg(_steps_kit, rail, Vector3(x, FLIGHT_Y[1], f + half + 0.95), Vector3(x, FLIGHT_Y[0], f + F2 * 0.5 + half + 0.95), 0.05, 0.05)
	# Each deck's number on the core, a light, the green running man over the door.
	use("StairCore")
	for i in 3:
		var f: float = [0.0, F2, F3][i]
		var tag: String = ["P1", "P2", "P3"][i]
		if i == 0:
			label(tag, AX0 + 0.17, -27.5, f + 1.9, PI * 0.5, Color(0.9, 0.85, 0.3), 260)
		else:   # over the hotel's door
			label(tag, AX0 + 0.17, -27.5, f + 3.35, PI * 0.5, Color(0.9, 0.85, 0.3), 170)
			label("HOTEL", AX0 + 0.17, -27.5, f + 2.7, PI * 0.5, Color(1.0, 0.3, 0.35), 90)
		label("CASINO  P1" if i > 0 else "UP  P2 - P3", FLIGHT_W[1] - 0.22, -24.8, f + 1.6, PI * 0.5, Color(0.85, 0.85, 0.8), 56)
		box(_ceil, M("OvFixture", Color(0.6, 0.6, 0.62), 0.5), -27.25, -27.5, f + DECK_H - 0.1, 0.25, 1.3, 0.1)
		box(_items, tube(i != 1), -27.25, -27.5, f + DECK_H - 0.14, 0.1, 1.2, 0.05)
		lamp("StairLamp%d" % (i + 1), -27.25, -27.5, f + 3.3, Color(0.85, 0.95, 1.0), 1.1 if i != 1 else 0.5, 6.5, "flicker_lamp" if i == 1 else "")
		box(_items, M("ExitGreen", Color(0.1, 0.9, 0.3), 0.4, 2.5), GX0 + 0.2, (DOOR0 + DOOR1) * 0.5, f + DOOR_H + 0.12, 0.08, 0.6, 0.25)
		label("STAIRS", GX0 + 0.25, (DOOR0 + DOOR1) * 0.5, f + DOOR_H + 0.24, PI * 0.5, Color(0.9, 1.0, 0.9), 40)
		# The door: one leaf swung back against the core's south wall.
		var leaf := X(GX0 - 0.48, DOOR0 + 0.06, f, 0.0)
		lbox(_furn, M("DoorSteel", Color(0.32, 0.35, 0.34), 0.5, 0.0, true), leaf, Vector3(0, 1.05, 0), Vector3(0.9, 2.1, 0.05))
		lbox(_items, chrome(), leaf, Vector3(0.3, 1.0, -0.05), Vector3(0.25, 0.04, 0.04))
		# Frame on the garage side.
		for e in [DOOR0, DOOR1]:
			box(_furn, M("DoorSteel", Color(0.32, 0.35, 0.34), 0.5, 0.0, true), GX0 + 0.2, e, f, 0.1, 0.1, DOOR_H)
		box(_furn, M("DoorSteel", Color(0.32, 0.35, 0.34), 0.5, 0.0, true), GX0 + 0.2, (DOOR0 + DOOR1) * 0.5, f + DOOR_H, 0.1, DOOR1 - DOOR0 + 0.1, 0.1)
	# What happened on the stairs: a trail down from P2, a smear on the P1 landing.
	blood_trail(-28.9, -23.5, -28.9, -26.4, 9)
	_lz = F2
	blood_trail(-25.6, -27.4, -23.0, -28.2, 8, true)
	_lz = 0.0
	pool(-28.0, -22.0, 0.3, false)
	pool(-28.0, -22.0 , 0.25, false)


## One flight's steps (dressing over the collision slope): from y0 at z0 up to y1
## at z1, across xs. Solid down to `solid_from`, or slabs if it's below -50.
func _flight(xs: Array, y0: float, y1: float, z0: float, z1: float, solid_from: float, m: Material) -> void:
	var run := (y1 - y0) / STEPS
	var rise := (z1 - z0) / STEPS
	var nosing := M("StairNosing", Color(0.85, 0.7, 0.1), 0.6)
	var cx: float = (xs[0] + xs[1]) * 0.5
	var w: float = xs[1] - xs[0]
	for i in STEPS:
		var top := z0 + (i + 1) * rise - rise * 0.5
		var ya := y0 + i * run
		var bot := solid_from if solid_from > -50.0 else top - rise - 0.32
		box(_steps_kit, m, cx, ya + run * 0.5, bot, w, absf(run), top - bot)
		box(_steps_kit, nosing, cx, ya + signf(run) * 0.03, top, w, 0.06, 0.006)


# --- Ceilings ------------------------------------------------------------------------------

func _deck_ceilings() -> void:
	for lvl in 3:
		var fb: float = [0.0, F2, F3][lvl]
		var zc := fb + DECK_H
		var hole: Array = [HOLE_A, HOLE_B, []][lvl]
		use(["GarageP1", "GarageP2", "GarageP3"][lvl])
		var conc := concrete() if lvl == 0 else deck_conc()
		if lvl == 0:
			# P1 keeps its dark painted ceiling (now the underside of P2's slab).
			for r in [[GX0, GY0, GX1, LANE0], [GX0, LANE0, HOLE_A[0], GY1], [HOLE_A[1], LANE0, GX1, GY1]]:
				box(_ceil, ceiling_c(), (r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5, zc - 0.025, r[2] - r[0], r[3] - r[1], 0.02)
		for by in PILLARS_Y:
			box(_ceil, conc, 0.0, by, zc - 0.6, GX1 - GX0, 0.8, 0.6)
		for bx in PILLARS_X:
			if hole.size() == 2 and bx > hole[0] and bx < hole[1]:
				box(_ceil, conc, bx, (GY0 + LANE0) * 0.5, zc - 0.35, 0.5, LANE0 - GY0, 0.35)
			else:
				box(_ceil, conc, bx, (GY0 + GY1) * 0.5, zc - 0.35, 0.5, GY1 - GY0, 0.35)
		# Fluorescent tubes between the beams; more of them dead the higher you go.
		var dead_chance: float = [0.3, 0.35, 0.55][lvl]
		var xs: Array = [[-20.0, -10.0, 0.0, 10.0, 20.0], [-18.0, -9.0, 0.0, 9.0, 18.0], [-20.0, -10.0, 0.0, 10.0, 20.0]][lvl]
		for ty in [-39.0, -31.5, -24.0]:
			for tx: float in xs:
				if hole.size() == 2 and ty > LANE0 - 0.7 and tx > hole[0] - 0.7 and tx < hole[1] + 0.7:
					continue
				var on := rng.randf() > dead_chance
				if lvl == 1 and is_equal_approx(tx, 0.0) and is_equal_approx(ty, -31.5):
					# Come loose at one end: hangs at an angle over the aisle.
					var hf := X(tx, ty, zc - 0.1).translated_local(Vector3(0, 0, -0.6)) * Transform3D(Basis(Vector3.RIGHT, -0.9), Vector3.ZERO)
					_ceil.box(M("OvFixture", Color(0.6, 0.6, 0.62), 0.5), hf.translated_local(Vector3(0, 0, 0.65)), Vector3(0.25, 0.1, 1.3))
					seg(_ceil, black(), Vector3(tx, ty - 0.6, zc), Vector3(tx, ty - 0.6, zc - 0.25), 0.01, 0.01)
					continue
				box(_ceil, M("OvFixture", Color(0.6, 0.6, 0.62), 0.5), tx, ty, zc - 0.1, 0.25, 1.3, 0.1)
				box(_items, tube(on), tx, ty, zc - 0.14, 0.1, 1.2, 0.05)
		if lvl > 0:
			# Sprinkler main and a conduit along the deck, drop heads off it.
			var red := M("SprinklerRed", Color(0.55, 0.06, 0.05), 0.5, 0.0, true)
			seg(_ceil, red, Vector3(GX0 + 0.3, -33.5, zc - 0.8), Vector3(GX1 - 0.3, -33.5, zc - 0.8), 0.1, 0.1)
			seg(_ceil, M("Conduit", Color(0.5, 0.52, 0.5), 0.4), Vector3(GX0 + 0.3, -29.0, zc - 0.7), Vector3(GX1 - 0.3, -29.0, zc - 0.7), 0.05, 0.05)
			for i in 9:
				var sx := GX0 + 2.5 + i * 5.4
				seg(_ceil, red, Vector3(sx, -33.5, zc - 0.8), Vector3(sx, -33.5, zc - 0.95), 0.04, 0.04)
				cyl(_ceil, brass(), sx, -33.5, zc - 1.0, 0.04, 0.05, 8)


# --- P1 ------------------------------------------------------------------------------------

func _deck_p1() -> void:
	_lz = 0.0
	use("GarageP1")
	_lifts(0.0, false)
	# The way up: a sign over the ramp, a clearance bar on chains.
	label("RAMP UP  >  P2   P3", 8.5, LANE1 - 0.05, 2.7, 0.0, Color(0.95, 0.85, 0.35), 80)
	box(_items, M("SignBack", Color(0.08, 0.1, 0.14), 0.5), 8.5, LANE1 - 0.03, 2.45, 3.6, 0.04, 0.5)
	for i in 8:
		box(_furn, hazard(i), 4.3, LANE0 + 0.2 + i * 0.36, 2.25, 0.12, 0.36, 0.12)
	for e in [LANE0 + 0.3, LANE1 - 0.3]:
		seg(_items, steel(), Vector3(4.3, e, 2.37), Vector3(4.3, e, DECK_H - 0.02), 0.02, 0.02)
	label("CLEARANCE 2.1 M", 4.24, (LANE0 + LANE1) * 0.5, 2.31, 0.0, Color(0.05, 0.05, 0.05), 36)
	label("P1", -12.0, LANE1 - 0.05, 2.2, 0.0, Color(0.9, 0.85, 0.3), 320)
	label("CASINO ENTRANCE", -6.0, LANE1 - 0.05, 3.1, 0.0, Color(0.95, 0.9, 0.75), 60)


## The lifts on the garage face of the stair core: steel doors, a call panel,
## the floor indicator. Out of order; on P3 someone has forced the doors.
func _lifts(f: float, forced: bool) -> void:
	var fr := X(GX0 + 0.15, LIFT_Y, f, face(GX0 + 0.15, LIFT_Y, GX0 + 1.15, LIFT_Y))
	var st := M("LiftSteel", Color(0.6, 0.61, 0.6), 0.32, 0.0, true)
	var fm := M("LiftFrame", Color(0.22, 0.2, 0.18), 0.4, 0.0, true)
	for e in [-0.85, 0.85]:
		lbox(_furn, fm, fr, Vector3(e, 1.2, -0.05), Vector3(0.16, 2.4, 0.1))
	lbox(_furn, fm, fr, Vector3(0, 2.48, -0.05), Vector3(1.86, 0.16, 0.1))
	var open := 0.55 if forced else 0.0
	for e in [-1.0, 1.0]:
		lbox(_furn, st, fr, Vector3(e * (0.38 + open * 0.5), 1.12, -0.03), Vector3(0.76 - open * 0.25, 2.24, 0.04))
	if forced:
		lbox(_items, black(), fr, Vector3(0, 1.12, -0.004), Vector3(1.5, 2.24, 0.01))   # the shaft
		handprint(GX0 + 0.2, LIFT_Y - 0.5, f + 1.3, face(0, 0, 1, 0))
		handprint(GX0 + 0.2, LIFT_Y + 0.6, f + 1.0, face(0, 0, 1, 0))
		pool(GX0 + 0.9, LIFT_Y, 0.4)
	else:
		lbox(_items, paper(), fr, Vector3(0.38, 1.45, -0.055), Vector3(0.3, 0.4, 0.005))
		label("OUT OF ORDER", GX0 + 0.23, LIFT_Y + 0.38, f + 1.5, PI * 0.5, Color(0.6, 0.05, 0.05), 18)
	lbox(_furn, st, fr, Vector3(1.15, 1.15, -0.02), Vector3(0.14, 0.3, 0.03))
	lbox(_items, M("CallButton", Color(1.0, 0.3, 0.1), 0.3, 1.5 if not forced else 0.0), fr, Vector3(1.15, 1.18, -0.04), Vector3(0.05, 0.05, 0.02))
	lbox(_items, black(), fr, Vector3(0, 2.75, -0.03), Vector3(0.7, 0.22, 0.04))
	var tag := "P%d" % (1 + int(round((f + _lz) / F2)))
	label(tag if not forced else "--", GX0 + 0.25, LIFT_Y, f + 2.72, PI * 0.5, Color(1.0, 0.35, 0.1), 48)
	label("LIFTS", GX0 + 0.22, LIFT_Y, f + 3.2, PI * 0.5, Color(0.85, 0.85, 0.8), 56)


## Bands, caps and bay tags on a deck's pillars (like P1's).
func _pillar_dressing(level: int) -> void:
	var n := 0
	for px in PILLARS_X:
		for py in PILLARS_Y:
			for i in 4:
				box(_furn, hazard(i), px, py, i * 0.3, 0.84, 0.84, 0.3)
			box(_furn, deck_conc(), px, py, DECK_H - 0.35, 1.0, 1.0, 0.35)
			var tag := "P%d %s%d" % [level, "ABCD"[n % 4], 1 + n / 4]
			label(tag, px, py - 0.43, 2.2, 0.0, Color(0.9, 0.85, 0.6), 72)
			label(tag, px, py + 0.43, 2.2, PI, Color(0.9, 0.85, 0.6), 72)
			n += 1
	# A hazard band along the bottom of the north wall.
	for i in 80:
		var x := GX0 + 0.3 + i * 0.6
		if (level == 2 and x > RAMP_B[1] - 0.3 and x < RAMP_B[0]) or (level == 3 and x > HOLE_B[0] - 0.3 and x < HOLE_B[1]):
			continue
		if level == 2 and x > HOLE_A[0] - 0.3 and x < HOLE_A[1]:
			continue
		box(_items, hazard(i), x, LANE1 - 0.01, 0.0, 0.6, 0.02, 0.4)


## Stall lines: a south row against the south parapet, a north row where the
## north strip is free. Wheel stops at the heads of some.
func _stalls(north_xs: Array) -> void:
	for i in 16:
		var x := -22.5 + i * 3.0
		box(_items, paint_w(), x, -39.35, 0.0, 0.12, 5.0, 0.008)
	for i in 15:
		if rng.randf() < 0.6:
			box(_items, deck_conc(), -21.0 + i * 3.0, -41.4, 0.0, 1.6, 0.16, 0.12)
	for x: float in north_xs:
		box(_items, paint_w(), x, -23.9, 0.0, 0.12, 5.0, 0.008)
	# Aisle: a dashed centre line and arrows.
	for i in 22:
		box(_items, paint_y(), -21.0 + i * 2.0, -31.5, 0.0, 1.0, 0.12, 0.008)
	for ax in [-14.0, 0.0, 14.0]:
		box(_items, paint_w(), ax, -33.5, 0.0, 2.0, 0.3, 0.008)
		box(_items, paint_w(), ax + 0.85, -33.2, 0.0, 0.6, 0.18, 0.008, 0.75)
		box(_items, paint_w(), ax + 0.85, -33.8, 0.0, 0.6, 0.18, 0.008, -0.75)


func _deck_label(level: int) -> void:
	var c := Color(0.9, 0.85, 0.3) if level == 2 else Color(0.35, 0.85, 0.85)
	label("P%d" % level, 1.5 if level == 2 else -6.0, LANE1 - 0.05, 2.2, 0.0, c, 320)
	floor_text("P%d" % level, 0.0, -36.0, 0.0, 0.0, c.darkened(0.2), 500)
	label("P%d" % level, GX1 - 0.4, -31.5, 2.4, -PI * 0.5, c, 260)


# --- P2: valet overflow --------------------------------------------------------------------

func _deck_p2() -> void:
	_lz = F2
	use("GarageP2")
	_pillar_dressing(2)
	_stalls([-2.0, 1.0, 4.0, 7.0, 10.0])
	_deck_label(2)
	_lifts(0.0, false)
	var paints := [M("OvCarWhite", Color(0.5, 0.5, 0.48), 0.35), M("OvCarBlue", Color(0.12, 0.18, 0.45), 0.35),
			M("OvCarRed", Color(0.55, 0.08, 0.08), 0.35), M("CarBlack", Color(0.03, 0.03, 0.035), 0.3),
			M("CarGreen", Color(0.1, 0.25, 0.16), 0.35), M("CarSilver", Color(0.55, 0.57, 0.6), 0.3)]
	_car(-19.5, -39.3, PI, paints[0])
	_car(-13.5, -39.3, PI, paints[1])
	_car(7.5, -39.3, PI, paints[2])
	_car(16.5, -39.3, 0.08, paints[3], true)           # backed in, then gave up
	_car(3.5, -23.9, 0.0, paints[5])
	_car(9.0, -23.9, -0.05, paints[0])
	# Into a pillar, trying to get out: driver's door open, glass everywhere.
	_car(-13.45, -33.55, 2.56, paints[4], true)
	box(_items, black(), -14.6, -35.45, 0.3, 0.9, 0.05, 0.5, 2.56)         # crumpled bumper
	for i in 18:
		box(_items, glass(), -14.6 + rng.randf_range(-1.0, 1.0), -35.0 + rng.randf_range(-1.0, 1.0), 0.0, 0.04, 0.03, 0.006, rng.randf() * TAU)
	blood_trail(-15.0, -33.0, -23.0, -27.6, 22, true)
	# Luggage left by the lifts, the cart on its side.
	var cart := X(-21.6, -25.8, 0.0, 0.4)
	lbox(_furn, brass(), cart, Vector3(0, 0.25, 0), Vector3(1.0, 0.05, 1.6))
	for e in [-0.48, 0.48]:
		lbox(_furn, brass(), cart, Vector3(e, 0.95, -0.75), Vector3(0.04, 1.5, 0.04))
		lbox(_furn, brass(), cart, Vector3(e, 0.95, 0.75), Vector3(0.04, 1.5, 0.04))
	lbox(_furn, brass(), cart, Vector3(0, 1.7, 0), Vector3(1.0, 0.04, 1.6))
	solid(-21.6, -25.8, 0.0, 1.1, 1.7, 1.75, 0.4)
	var cases := [Color(0.35, 0.05, 0.08), Color(0.08, 0.1, 0.25), Color(0.6, 0.5, 0.35), Color(0.15, 0.15, 0.15)]
	for i in 7:
		var sx := -20.0 + rng.randf_range(-1.8, 2.2)
		var sy := -27.0 + rng.randf_range(-2.0, 1.2)
		var yaw := rng.randf() * TAU
		var sm := M("Suitcase%d" % (i % 4), cases[i % 4], 0.5, 0.0, true)
		box(_furn, sm, sx, sy, 0.0, 0.5, 0.75, 0.24, yaw)
		if i % 3 == 0:
			# Burst open: the lid back, clothes out.
			var lf := X(sx, sy, 0.24, yaw).translated_local(Vector3(0, 0, -0.37)) * Transform3D(Basis(Vector3.RIGHT, 1.9), Vector3.ZERO)
			_items.box(sm, lf.translated_local(Vector3(0, 0, -0.37)), Vector3(0.5, 0.05, 0.75))
			for j in 3:
				box(_items, M("Cloth%d" % j, [Color(0.8, 0.8, 0.75), Color(0.2, 0.3, 0.6), Color(0.6, 0.2, 0.25)][j], 0.95), sx + rng.randf_range(-0.6, 0.6), sy + rng.randf_range(-0.6, 0.6), 0.0, 0.4, 0.3, 0.03, rng.randf() * TAU)
	# A barricade across the ramp up, knocked aside, tape torn.
	var horse := M("Sawhorse", Color(0.85, 0.85, 0.82), 0.6, 0.0, true)
	for h in [[-4.2, -22.0, 0.25, false], [-3.2, -23.6, 1.3, true]]:
		var hf := X(h[0], h[1], 0.0, h[2])
		if h[3]:
			hf = hf * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.0, 0.1, 0.0))
		for i in 5:
			lbox(_furn, hazard(i + 1) if i % 2 == 0 else horse, hf, Vector3(-0.8 + i * 0.4, 0.9, 0), Vector3(0.4, 0.2, 0.05))
		for e in [-0.85, 0.85]:
			lbox(_furn, horse, hf, Vector3(e, 0.45, 0), Vector3(0.06, 0.9, 0.6))
	var tape := M("OvTape", Color(0.95, 0.8, 0.05), 0.6)
	seg(_items, tape, Vector3(-5.0, LANE1 - 0.1, 1.0), Vector3(-4.4, -22.6, 0.05), 0.07, 0.004)
	seg(_items, tape, Vector3(-5.0, LANE0 + 0.05, 1.0), Vector3(-4.0, -24.0, 0.02), 0.07, 0.004)
	label("THEY CAME UP THE RAMP", 4.0, LANE1 - 0.05, 3.35, 0.0, Color(0.55, 0.02, 0.02), 64)
	for c in [[-6.0, -30.0, false], [-5.0, -29.6, true], [12.0, -33.0, false], [20.0, -27.5, true], [-1.0, -36.5, false]]:
		cone(c[0], c[1], c[2])
	for s in [[-13.5, -39.3, 0.6], [7.5, -39.6, 0.45], [0.5, -39.0, 0.5], [22.0, -38.0, 0.4], [3.5, -24.0, 0.5]]:
		oil(s[0], s[1], s[2])
	litter(18, -22.0, -41.0, 22.0, -25.0)
	# Fire point on a pillar.
	box(_furn, M("ExtRed", Color(0.65, 0.05, 0.04), 0.4, 0.0, true), 5.25, -36.48, 1.0, 0.5, 0.12, 0.7)
	cyl(_items, M("ExtRed", Color(0.65, 0.05, 0.04), 0.4, 0.0, true), 4.5, -37.0, 0.0, 0.09, 0.5, 10)   # the extinguisher, dropped
	label("FIRE", 5.25, -36.56, 1.5, 0.0, Color(0.95, 0.9, 0.85), 48)
	lamp("DeckP2W", -12.0, -31.5, 3.4, Color(0.72, 0.95, 0.85), 2.2, 13.0, "flicker_lamp")
	lamp("DeckP2E", 10.0, -31.5, 3.4, Color(0.72, 0.95, 0.85), 2.4, 13.0)
	lamp("DeckP2S", 0.0, -39.0, 3.4, Color(0.7, 0.9, 0.85), 1.3, 9.0, "dying_lamp")
	_lz = 0.0


# --- P3: reserved for high rollers --------------------------------------------------------------

func _deck_p3() -> void:
	_lz = F3
	use("GarageP3")
	_pillar_dressing(3)
	_stalls([-8.0, 1.0, 10.0, 13.0, 16.0, 19.0, 22.0])
	_deck_label(3)
	_lifts(0.0, true)
	var gold_m := M("CarGold", Color(0.62, 0.48, 0.18), 0.25)
	var black_m := M("CarBlack", Color(0.03, 0.03, 0.035), 0.3)
	var char_m := M("Charred", Color(0.045, 0.04, 0.035), 0.95, 0.0, true)
	_car(14.5, -23.9, 0.0, gold_m)
	_car(20.5, -23.9, 0.0, black_m)
	_car(17.5, -39.3, PI, M("OvCarWhite", Color(0.5, 0.5, 0.48), 0.35))
	_car(-14.0, -39.3, PI, M("CarSilver", Color(0.55, 0.57, 0.6), 0.3))
	# "Reserved" signs at the north stalls.
	for x in [11.5, 17.5, 23.0]:
		cyl(_furn, steel(), x, -21.55, 0.0, 0.03, 1.5, 8)
		box(_furn, M("ReservedSign", Color(0.45, 0.06, 0.08), 0.5), x, -21.6, 1.35, 0.5, 0.03, 0.35)
		label("RESERVED", x, -21.64, 1.6, 0.0, Color(1.0, 0.85, 0.5), 22)
		label("HIGH ROLLER", x, -21.64, 1.42, 0.0, Color(1.0, 0.85, 0.5), 18)
	# Burned out, black, the deck scorched under it and the ceiling sooted over it.
	_car(-3.0, -39.3, PI + 0.12, char_m, true)
	cyl(_items, M("Scorch", Color(0.03, 0.025, 0.02), 0.95), -3.0, -39.3, 0.002, 3.0, 0.004, 18)
	box(_ceil, M("Soot", Color(0.02, 0.02, 0.02), 0.95), -3.0, -39.0, DECK_H - 0.04, 6.0, 4.5, 0.02)
	_ambulance(5.5, -31.0, 1.25)
	_camp()
	_cave_in(12.0, -30.0)
	# The roof leaks: puddles, stains overhead.
	for pz in [[0.0, -33.5, 1.4], [-9.0, -29.5, 0.9], [18.0, -34.0, 1.1], [9.0, -37.0, 0.7]]:
		puddle(_items, X(pz[0], pz[1], 0.0), pz[2] * 1.25)
		box(_ceil, M("RoofStain", Color(0.07, 0.065, 0.05), 0.9), pz[0], pz[1], DECK_H - 0.035, pz[2] * 1.6, pz[2] * 1.3, 0.02)
	label("NO WAY OUT", -2.0, LANE1 - 0.05, 3.3, 0.0, Color(0.55, 0.02, 0.02), 72)
	for c in [[2.0, -28.0, true], [-8.0, -36.0, false], [21.0, -30.0, false]]:
		cone(c[0], c[1], c[2])
	for s in [[14.5, -24.0, 0.4], [-14.0, -39.0, 0.5], [6.0, -38.0, 0.6]]:
		oil(s[0], s[1], s[2])
	litter(14, -16.0, -41.0, 22.0, -25.0)
	lamp("DeckP3W", -10.0, -33.0, 3.4, Color(1.0, 0.87, 0.68), 3.6, 14.0, "dying_lamp")
	lamp("DeckP3E", 15.0, -31.0, 3.4, Color(1.0, 0.87, 0.68), 3.0, 14.0)
	_lz = 0.0


func _ambulance(x: float, y: float, yaw: float) -> void:
	var f := X(x, y, 0.0, yaw)
	lbox(_furn, null, f, Vector3(0, 1.45, 0.6), Vector3(2.1, 2.2, 3.6))
	lbox(_furn, null, f, Vector3(0, 0.95, -1.75), Vector3(2.0, 1.3, 1.5))
	for sx in [-1.0, 1.0]:
		for sz in [-1.7, 1.6]:
			_furn.cyl(null, f * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.98 if sx > 0 else -0.76, 0.38, sz)), 0.38, 0.38, 0.22, 14)
	var white := M("AmbWhite", Color(0.42, 0.42, 0.39), 0.4, 0.0, true)
	var red := M("AmbRed", Color(0.42, 0.035, 0.03), 0.4, 0.0, true)
	Cars.new(self, _furn, _items).ambulance(f, (white as StandardMaterial3D).albedo_color)
	for e in [-1.056, 1.056]:
		lbox(_items, red, f, Vector3(e, 1.28, 0.6), Vector3(0.012, 0.26, 3.5))
	_items.rbox(M("CarLens", Color(0.42, 0.42, 0.38), 0.12), f.translated_local(Vector3(0, 2.6, -0.85)), Vector3(1.5, 0.05, 0.3), 0.02)
	for e in [-1.0, 1.0]:   # the light bar (dead)
		_items.rbox(M("CarTail", Color(0.30, 0.012, 0.012), 0.2), f.translated_local(Vector3(e * 0.5, 2.68, -0.85)), Vector3(0.46, 0.13, 0.24), 0.05)
	# Rear doors open, a stretcher pulled half out, nobody on it now.
	for e in [-1.0, 1.0]:
		var df := f * Transform3D(Basis(Vector3.UP, e * -1.4), Vector3(e * 1.05, 0.0, 2.42))
		_furn.box(null, df.translated_local(Vector3(-e * 0.52, 1.45, 0)), Vector3(1.04, 2.0, 0.05))
		_furn.rbox(white, df.translated_local(Vector3(-e * 0.52, 1.45, 0)), Vector3(1.04, 2.0, 0.05), 0.018)
	lbox(_items, black(), f, Vector3(0, 1.45, 2.41), Vector3(1.9, 1.9, 0.02))
	var sf := f * Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 0.55, 2.9))
	_furn.box(M("Stretcher", Color(0.7, 0.72, 0.75), 0.3), sf, Vector3(0.6, 0.08, 1.9))
	_furn.box(M("Sheet", Color(0.85, 0.85, 0.8), 0.9), sf.translated_local(Vector3(0, 0.07, 0.2)), Vector3(0.55, 0.06, 1.2))
	_furn.box(blood(), sf.translated_local(Vector3(0.05, 0.105, 0.0)), Vector3(0.3, 0.005, 0.5))
	_furn.solid(f.translated_local(Vector3(0, 1.3, 0.1)), Vector3(2.15, 2.6, 5.1))
	pool(x + 2.9 * sin(yaw), y - 2.9 * cos(yaw), 0.45, false)   # behind the open doors


## Survivors' last stand in the corner by the stairs: sandbags, a cot, crates,
## a lantern, a flare burning down on the deck.
func _camp() -> void:
	var bag := M("Sandbag", Color(0.45, 0.4, 0.3), 0.95, 0.0, true)
	for row in 3:
		for i in 9:
			var x := -23.4 + i * 0.6 + (0.3 if row % 2 == 1 else 0.0)
			if x > -18.4:
				continue
			box(_furn, bag, x, -31.2, row * 0.22, 0.58, 0.36, 0.22, rng.randf_range(-0.05, 0.05))
		for i in 4:
			var y := -31.0 + i * 0.6 + (0.3 if row % 2 == 1 else 0.0)
			box(_furn, bag, -18.3, y, row * 0.22, 0.36, 0.58, 0.22, rng.randf_range(-0.05, 0.05))
	solid(-20.9, -31.2, 0.0, 5.3, 0.4, 0.66)
	solid(-18.3, -29.85, 0.0, 0.4, 2.7, 0.66)
	# A cot, a sleeping bag, crates, cans.
	box(_furn, M("CotGreen", Color(0.2, 0.25, 0.15), 0.9), -22.6, -29.6, 0.35, 0.75, 1.9, 0.06)
	for e in [-0.85, 0.85]:
		box(_furn, steel(), -22.6, -29.6 + e, 0.0, 0.7, 0.04, 0.35)
	box(_items, M("SleepingBag", Color(0.15, 0.2, 0.35), 0.95), -22.6, -29.5, 0.41, 0.65, 1.5, 0.1)
	for c in [[-19.6, -30.3, 0.2], [-19.4, -29.6, -0.3], [-20.0, -27.4, 0.9]]:
		box(_furn, wood(), c[0], c[1], 0.0, 0.6, 0.45, 0.4, c[2])
		label("AMMO", c[0], c[1] - 0.24, 0.25, c[2], Color(0.85, 0.85, 0.7), 20)
	solid(-19.5, -29.95, 0.0, 0.8, 1.3, 0.4)
	for i in 8:
		cyl(_items, M("Tin", Color(0.6, 0.6, 0.58), 0.3), -21.0 + rng.randf_range(-0.8, 0.8), -28.6 + rng.randf_range(-0.6, 0.6), 0.0, 0.04, 0.11, 8)
	# Lantern on a crate, still burning.
	cyl(_items, black(), -19.6, -30.3, 0.4, 0.07, 0.03, 10)
	cyl(_items, M("LanternGlow", Color(1.0, 0.75, 0.4), 0.3, 3.0), -19.6, -30.3, 0.43, 0.05, 0.14, 10)
	cyl(_items, black(), -19.6, -30.3, 0.57, 0.06, 0.03, 10)
	lamp("CampLantern", -19.6, -30.3, 0.7, Color(1.0, 0.7, 0.35), 0.9, 6.0, "flicker_lamp")
	# The flare.
	cyl(_items, M("FlareRed", Color(1.0, 0.1, 0.05), 0.3, 6.0), -16.2, -27.6, 0.02, 0.025, 0.2, 8)
	lamp("CampFlare", -16.2, -27.6, 0.3, Color(1.0, 0.12, 0.08), 1.6, 7.0, "flicker_lamp")
	pool(-17.0, -29.0, 0.35)
	blood_trail(-17.5, -28.0, -12.0, -27.2, 10, true)
	# HELP, painted big on the outside of the south parapet.
	label("HELP", -6.0, GY0 - 0.17, 0.55, PI, Color(0.85, 0.85, 0.8), 260)


## Part of the roof has come down: a slab of concrete on the deck, rebar sticking
## out of it and out of the dark hole overhead.
func _cave_in(x: float, y: float) -> void:
	var c := deck_conc()
	box(_furn, c, x, y, 0.0, 2.6, 1.8, 0.35, 0.3)
	var tf := X(x + 0.8, y - 1.2, 0.2, -0.5) * Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3.ZERO)
	_furn.box(c, tf, Vector3(1.6, 0.3, 1.2))
	for i in 10:
		box(_items, c, x + rng.randf_range(-2.2, 2.2), y + rng.randf_range(-2.0, 2.0), 0.0, rng.randf_range(0.1, 0.35), rng.randf_range(0.1, 0.3), rng.randf_range(0.08, 0.2), rng.randf() * TAU)
	solid(x, y, 0.0, 2.7, 2.0, 0.5, 0.3)
	var rebar := M("Rebar", Color(0.3, 0.17, 0.1), 0.8)
	for i in 6:
		var a := Vector3(x + rng.randf_range(-1.0, 1.0), y + rng.randf_range(-0.7, 0.7), 0.3)
		seg(_items, rebar, a, a + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6), rng.randf_range(0.3, 0.9)), 0.025, 0.025)
	box(_ceil, black(), x, y, DECK_H - 0.04, 2.8, 2.0, 0.02)
	for i in 5:
		var a2 := Vector3(x + rng.randf_range(-1.3, 1.3), y + rng.randf_range(-0.9, 0.9), DECK_H - 0.02)
		seg(_ceil, rebar, a2, a2 + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), -rng.randf_range(0.4, 1.0)), 0.025, 0.025)


# --- Outside -------------------------------------------------------------------------------

## The street round the garage, seen from the decks and the windows: asphalt,
## a pavement, street lights (one dead), a police car that didn't make it.
func _outside() -> void:
	_lz = 0.0
	use("Outside")
	deck_plate("StreetAsphalt", -75.0, -95.0, 75.0, 95.0, -0.07, b._pbr("asphalt"))   # under the casino too: no void behind the garage
	var walk := M("Pavement", Color(0.4, 0.4, 0.38), 0.9, 0.0, true)
	box(_items, walk, 0.0, -45.5, -0.06, 60.0, 6.0, 0.1)
	for i in 30:
		box(_items, paint_w(), -72.0 + i * 5.0, -60.0, -0.05, 2.5, 0.15, 0.01)
	for sl in [[30.0, -47.5, true], [-34.0, -47.5, false], [0.0, -73.0, true]]:
		var x: float = sl[0]
		var y: float = sl[1]
		cyl(_items, M("Pole", Color(0.2, 0.21, 0.22), 0.5), x, y, 0.0, 0.12, 7.0, 10, 0.08)
		seg(_items, M("Pole", Color(0.2, 0.21, 0.22), 0.5), Vector3(x, y, 6.9), Vector3(x, y + 1.6, 6.9), 0.1, 0.1)
		box(_items, M("OvSodium", Color(1.0, 0.55, 0.22), 0.4, 6.0) if sl[2] else black(), x, y + 1.6, 6.7, 0.5, 0.8, 0.15)
		if sl[2]:
			lamp("StreetLight", x, y + 1.6, 6.4, Color(1.0, 0.58, 0.25), 1.8, 18.0, "dying_lamp" if y < -60 else "")
	# The police car: across the street, nose in a lamp post, lights still going.
	_car(14.0, -55.5, 1.1, M("PoliceBlack", Color(0.03, 0.03, 0.04), 0.3), true)
	var bar := X(14.0, -55.5, 0.0, 1.1)
	lbox(_items, M("PoliceRed", Color(1.0, 0.05, 0.05), 0.3, 4.0), bar, Vector3(-0.35, 1.45, 0.3), Vector3(0.6, 0.1, 0.22))
	lbox(_items, M("PoliceBlue", Color(0.1, 0.2, 1.0), 0.3, 4.0), bar, Vector3(0.35, 1.45, 0.3), Vector3(0.6, 0.1, 0.22))
	lamp("PoliceLights", 14.0, -55.5, 1.9, Color(0.25, 0.35, 1.0), 1.4, 9.0, "alarm_lamp")
	for i in 5:
		box(_items, M("Jersey", Color(0.6, 0.6, 0.57), 0.9, 0.0, true), -12.0 + i * 3.2, -50.0, 0.0, 3.0, 0.6, 0.8, rng.randf_range(-0.1, 0.1))


# --- Zombie spawns on the decks -------------------------------------------------------------

func _deck_spawns() -> void:
	_lz = 0.0
	use("Outside")
	var spawns: Node = b._root.get_node("ZombieSpawns")
	var plank := M("Scaffold", Color(0.45, 0.33, 0.18), 0.8, 0.0, true)
	var pipe := M("ScaffoldPipe", Color(0.55, 0.56, 0.58), 0.4)
	for i in DECK_SPAWNS.size():
		var s: Array = DECK_SPAWNS[i]
		var c := Vector2(s[0], s[1])
		var n: Vector2 = s[2]
		var f: float = s[3]
		var along := Vector2(-n.y, n.x)
		var lc := c + n * 1.25
		var ext := Vector2(absf(n.x) * 1.1 + absf(along.x) * 1.3, absf(n.y) * 1.1 + absf(along.y) * 1.3)
		gbox("DeckScaffold%d" % i, lc.x - ext.x, lc.y - ext.y, f - 0.3, lc.x + ext.x, lc.y + ext.y, f, plank)
		# Tube scaffold down to the street.
		for e in [-1.25, 1.25]:
			for o in [0.25, 2.25]:
				var p := c + along * float(e) + n * float(o)
				seg(_items, pipe, Vector3(p.x, p.y, -0.07), Vector3(p.x, p.y, f + 1.1), 0.06, 0.06)
		for o in [0.25, 2.25]:
			for z in [f * 0.33, f * 0.66, f + 1.0]:
				var p0 := c + along * -1.25 + n * float(o)
				var p1 := c + along * 1.25 + n * float(o)
				seg(_items, pipe, Vector3(p0.x, p0.y, z), Vector3(p1.x, p1.y, z), 0.05, 0.05)
		var po := c + n * 2.25
		seg(_items, pipe, Vector3(po.x - along.x * 1.25, po.y - along.y * 1.25, 0.0), Vector3(po.x + along.x * 1.25, po.y + along.y * 1.25, f), 0.05, 0.05)
		# Where they come over: hands on the parapet, blood on the deck.
		var wall_in := c - n * 0.16
		var yaw := face(wall_in.x, wall_in.y, wall_in.x - n.x, wall_in.y - n.y)
		_lz = f
		use("GarageP2" if f == F2 else "GarageP3")
		handprint(wall_in.x + along.x * 0.4, wall_in.y + along.y * 0.4, 0.8, yaw)
		pool(wall_in.x - n.x * 0.8, wall_in.y - n.y * 0.8, 0.3, false)
		_lz = 0.0
		use("Outside")
		# The spawn: stands on the scaffold and climbs over (RoundManager).
		var m := Marker3D.new()
		m.name = "Deck%d" % (i + 1)
		var out := c + n * 1.3
		var land := c - n * 1.1
		m.position = b._p(out.x, out.y, f)
		m.set_meta("window_inside", b._p(land.x, land.y, f))
		m.set_meta("window_sill", PARAPET)
		b._add(spawns, m)
