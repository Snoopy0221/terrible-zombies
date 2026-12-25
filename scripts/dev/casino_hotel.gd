extends "res://scripts/dev/casino_garage_levels.gd"
## The hotel, west of the parking garage, run by build_casino_map.gd after the
## garage decks. You get in from the garage's stair core, whose west wall has a
## door on P2 and one on P3 (casino_garage_levels.gd):
##   Lobby floor (P2's level): reception, the grand stair, the Last Call bar,
##     the laundry behind it.
##   Room floor (P3's level): a gallery round the stairwell, rooms 301 to 303
##     and the high roller suite. 301, 302 and the suite open into each other.
## Both doors and the grand stair make a loop, and so does every room but the
## bathrooms, so there's always a second way out.
## The street floor is shut: boarded up, with the hotel's sign over it.
##
## Coordinates are the map's (metres, x east, y north, z up). Built like the
## decks: floors, walls and the stair's slope are CSG in the navigation region,
## everything else goes into merged meshes.

const HX0 := -60.5        ## outer wall lines; the east one is the stair core's west wall
const HX1 := -30.5
const HY0 := -42.0
const HY1 := -21.0
const MID := -33.0        ## the wall between the lobby (or gallery) and the rooms south of it
const BAR_X := -46.0      ## between the laundry and the bar
const SUITE_X := -45.5    ## between the suite and 302
const R302_X := -38.0     ## between 302 and 301
const R303 := [-41.5, -25.9]   ## 303's west and south walls
const T := 0.15           ## half a wall's thickness
const ROOM_H := 3.1       ## ceiling in the rooms, the bar and the laundry
## The grand stair, rising west, and the opening over it.
const STAIR := [-47.0, -55.5]
const STAIR_W := [-28.8, -25.2]
const WELL := [-55.5, -46.6, -29.0, -25.0]   ## x0, x1, y0, y1: no wider than the stair, so the gallery round it is
const GRAND_STEPS := 18
## The top floor (casino_hotel_top.gd) and the roof over it. The spiral stair up to it
## stands in a round tower on the west wall, through an arch off the gallery; the
## service stair is on the north side.
const F4 := 12.75
const HROOF := 16.75         ## underside of the roof
const SKYLIGHT := [-56.0, -50.0, -38.4, -34.0]   ## x0, x1, y0, y1
const ARCH := [-28.85, -24.15, 3.4]            ## in the west wall, on both floors
const SERVICE_DOOR := [-52.6, -51.1, 2.3]    ## in the gallery's north wall
const SILL := 0.7
## Walls the mystery box can stand against (BOX_SPOTS): nothing hangs off them.
const BOX_WALLS := [Vector3(-49.0, -32.85, F2), Vector3(-45.65, -39.4, F3), Vector3(-57.2, -21.15, F4)]
const WINDOW_HEAD := 2.7
## Windows zombies climb in through, off scaffolds: x, y on the wall line,
## outward normal, floor.
const HOTEL_SPAWNS := [
	[-38.5, -42.0, Vector2(0, -1), F2],     # the bar
	[-60.5, -37.5, Vector2(-1, 0), F2],     # the laundry
	[-34.25, -42.0, Vector2(0, -1), F3],    # 301
	[-53.0, -42.0, Vector2(0, -1), F3],     # the suite
]

## More of them, added by casino_windows.gd. Last: where the random numbers stood after that
## wall before it had a window, so nothing else in the hotel moves.
const MORE_SPAWNS := [
	[-33.7, -21.0, Vector2(0, 1), F2, 8245425660137648631],     # the lobby, behind the reception desk
	[-54.7, -21.0, Vector2(0, 1), F3, 3297254225572728167],     # the gallery
	[-38.2, -21.0, Vector2(0, 1), F4, -8658935288637916502],     # the Sky Lounge
	[-30.5, -39.4, Vector2(1, 0), F4, -1782381161765952944],     # the owner's bedroom
]


func build() -> void:

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_DIR))
	rng.seed = 3033
	b._in("Garage")   # it stands with the garage, which the hallways left where it was
	_lamps = Node3D.new()
	_lamps.name = "HotelLamps"
	b._add(b._root, _lamps)
	_invisible = StandardMaterial3D.new()
	_invisible.resource_name = "InvisibleCollider"
	_invisible.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_invisible.albedo_color = Color(1, 1, 1, 0)
	_invisible.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_steps_kit = Kit.new()
	_steps_kit.name = "HotelStairSteps"
	_kits.append([_steps_kit, b._decor, true])
	_shell()
	_lobby_floor_walls()
	_room_floor_walls()
	_grand_stair()
	_hotel_ceilings()
	_reception()
	_bar()
	_laundry()
	_gallery()
	_room_301()
	_room_302()
	_room_303()
	_suite()
	_front()
	_hotel_spawns()
	_lz = 0.0
	_finish()


# --- Materials and small pieces ------------------------------------------------------------

func walnut() -> Material: return M("OvWalnut", Color(0.22, 0.12, 0.065), 0.45, 0.0, true)
func linen() -> Material: return M("HotelLinen", Color(0.47, 0.44, 0.37), 0.95, 0.0, true)
func dirty_linen() -> Material: return M("HotelLinenDirty", Color(0.33, 0.29, 0.22), 0.95, 0.0, true)
func curtain() -> Material: return M("HotelCurtain", Color(0.3, 0.04, 0.06), 0.95, 0.0, true)
func plank() -> Material: return M("HotelBoard", Color(0.36, 0.24, 0.13), 0.85, 0.0, true)


## The wallpaper of each kind of room: [ground, stripe].
func _wallpaper(style: String) -> Array:
	match style:
		"Bar": return [M("PaperBar", Color(0.05, 0.12, 0.1), 0.8, 0.0, true), M("PaperBarS", Color(0.06, 0.14, 0.115), 0.75, 0.0, true)]
		"Hall": return [M("PaperHall", Color(0.26, 0.07, 0.08), 0.85, 0.0, true), M("PaperHallS", Color(0.29, 0.085, 0.085), 0.8, 0.0, true)]
		"Room": return [M("PaperRoom", Color(0.3, 0.25, 0.16), 0.9, 0.0, true), M("PaperRoomS", Color(0.325, 0.268, 0.17), 0.85, 0.0, true)]
		"Suite": return [M("PaperSuite", Color(0.14, 0.05, 0.13), 0.8, 0.0, true), M("PaperSuiteS", Color(0.165, 0.063, 0.145), 0.75, 0.0, true)]
	return [M("PaperLobby", Color(0.24, 0.05, 0.06), 0.85, 0.0, true), M("PaperLobbyS", Color(0.265, 0.062, 0.066), 0.8, 0.0, true)]


## Dressing on one stretch of wall face, `length` long round `fc`: wainscot and
## striped wallpaper like the casino's rooms, tiles or a plain kick strip.
func _dress(style: String, fc: Vector2, nrm: Vector2, length: float, h: float) -> void:
	if style == "" or length < 0.2:
		return
	var f := X(fc.x, fc.y, 0.0, face(fc.x, fc.y, fc.x + nrm.x, fc.y + nrm.y))
	match style:
		"Bath":
			_strip(f, M("OvTile", Color(0.8, 0.82, 0.78), 0.25, 0.0, true), 0.0, length, 0.0, 1.9, 0.015)
			_strip(f, M("HotelTileBand", Color(0.12, 0.25, 0.24), 0.3, 0.0, true), 0.0, length, 1.9, 2.0, 0.02)
			return
		"Service":
			_strip(f, M("OvKick", Color(0.16, 0.17, 0.17), 0.6), 0.0, length, 0.0, 0.12, 0.02)
			_strip(f, M("HotelServiceGreen", Color(0.2, 0.28, 0.24), 0.7, 0.0, true), 0.0, length, 0.12, 1.4, 0.012)
			_strip(f, M("OvRailGrey", Color(0.3, 0.34, 0.32), 0.5), 0.0, length, 1.4, 1.46, 0.025)
			return
	var panel := panel_c("Lounge" if style == "Suite" else "Lobby")
	var paper_m := _wallpaper(style)
	var low := 0.75 if style == "Room" else 1.1
	_strip(f, base_c(), 0.0, length, 0.0, 0.2, 0.045)
	_strip(f, panel, 0.0, length, 0.2, low, 0.025)
	var np := maxi(int(length / 1.2), 1)
	for i in np:
		_strip(f, panel, -length * 0.5 + (i + 0.5) * length / np, length / np - 0.2, 0.3, low - 0.1, 0.04)
	_strip(f, brass() if style != "Room" else dark_wood(), 0.0, length, low, low + 0.06, 0.055)
	_strip(f, paper_m[0], 0.0, length, low + 0.06, h - 0.2, 0.01)
	var ns := int(length / 0.5)
	for i in ns:
		_strip(f, paper_m[1], -length * 0.5 + (i + 0.5) * length / ns, 0.2, low + 0.06, h - 0.2, 0.014)
	# Paper that has come away: a bare patch, the strip curling off below it.
	for i in int(length / 3.5):
		if rng.randf() < 0.6:
			var a := rng.randf_range(-0.42, 0.42) * length
			var at := f * Vector3(a, 0, 0)
			if BOX_WALLS.any(func(w: Vector3) -> bool: return at.distance_to(P(w.x, w.y, w.z - _lz)) < 1.8):
				continue
			var pw := rng.randf_range(0.25, 0.5)
			var pz := rng.randf_range(low + 0.5, h - 1.0)
			_strip(f, M("HotelPlaster", Color(0.4, 0.37, 0.31), 0.95, 0.0, true), a, pw, pz, h - 0.2, 0.018)
			_items.box(paper_m[0], f * Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(a, pz - 0.05, -0.07)), Vector3(pw, 0.3, 0.008))
	_strip(f, crown_c(), 0.0, length, h - 0.2, h, 0.09)
	_strip(f, gold(), 0.0, length, h - 0.24, h - 0.2, 0.055)


## A wall with openings, dressed on both faces. `gaps`: [from, to, head height]
## and, for a window, its sill height. `neg` and `pos` are the styles of the face
## towards south/west and north/east; `hh` the height each is dressed to.
func hwall(name: String, along_x: bool, line: float, a0: float, a1: float, f: float, h: float, gaps: Array, neg: String, pos: String, hh := 0.0) -> void:
	_lz = f
	var wall: Material = b._pbr("painted_wall")
	var top := hh if hh > 0.0 else h
	var at := a0
	for g: Array in gaps + [[a1, a1, 0.0]]:
		if g[0] - at > 0.02:
			_wall_piece(name, along_x, line, at, g[0], f, f + h, wall)
			for s in [-1.0, 1.0]:
				var nrm := Vector2(0, s) if along_x else Vector2(s, 0)
				var mid: float = (at + g[0]) * 0.5
				var c := Vector2(mid, line) if along_x else Vector2(line, mid)
				_dress(neg if s < 0.0 else pos, c + nrm * T, nrm, g[0] - at, top)
		if g[1] > g[0]:
			_wall_piece(name + "Head", along_x, line, g[0], g[1], f + g[2], f + h, wall)
			if g.size() > 3:
				_wall_piece(name + "Sill", along_x, line, g[0], g[1], f, f + g[3], wall)
			for s in [-1.0, 1.0]:
				var style := neg if s < 0.0 else pos
				if style in ["", "Bath", "Service"]:
					continue
				var nrm2 := Vector2(0, s) if along_x else Vector2(s, 0)
				var m2: float = (g[0] + g[1]) * 0.5
				var fc := (Vector2(m2, line) if along_x else Vector2(line, m2)) + nrm2 * T
				var fr := X(fc.x, fc.y, 0.0, face(fc.x, fc.y, fc.x + nrm2.x, fc.y + nrm2.y))
				var w: float = g[1] - g[0]
				if top - 0.2 > g[2]:
					_strip(fr, _wallpaper(style)[0], 0.0, w, g[2], top - 0.2, 0.01)
				_strip(fr, crown_c(), 0.0, w, top - 0.2, top, 0.09)
				_strip(fr, gold(), 0.0, w, top - 0.24, top - 0.2, 0.055)
				if g.size() > 3:
					_strip(fr, panel_c("Lounge" if style == "Suite" else "Lobby"), 0.0, w, 0.0, g[3] - 0.06, 0.025)
		at = g[1]


func _wall_piece(name: String, along_x: bool, line: float, a0: float, a1: float, z0: float, z1: float, m: Material) -> void:
	if along_x:
		gbox(name, a0, line - T, z0, a1, line + T, z1, m)
	else:
		gbox(name, line - T, a0, z0, line + T, a1, z1, m)


## A door frame round an opening, and a brass threshold.
func _frame(along_x: bool, line: float, a0: float, a1: float, head: float, m: Material) -> void:
	var d := T * 2.0 + 0.12
	var mid := (a0 + a1) * 0.5
	for e in [a0 - 0.05, a1 + 0.05]:
		if along_x:
			box(_furn, m, e, line, 0.0, 0.14, d, head + 0.12)
		else:
			box(_furn, m, line, e, 0.0, d, 0.14, head + 0.12)
	if along_x:
		box(_furn, m, mid, line, head, a1 - a0, d, 0.12)
		box(_items, brass(), mid, line, 0.0, a1 - a0, 0.3, 0.008)
	else:
		box(_furn, m, line, mid, head, d, a1 - a0, 0.12)
		box(_items, brass(), line, mid, 0.0, 0.3, a1 - a0, 0.008)


## A room door's leaf, swung in on its hinge (x, y), its free end towards `yaw`.
func _leaf(x: float, y: float, yaw: float, w: float) -> void:
	var f := X(x, y, 0.0, yaw)
	lbox(_items, walnut(), f, Vector3(0, 1.12, -w * 0.5), Vector3(0.05, 2.2, w))
	for z in [0.62, 1.62]:
		lbox(_items, dark_wood(), f, Vector3(0, z, -w * 0.5), Vector3(0.065, 0.75, w - 0.4))
	lbox(_items, brass(), f, Vector3(0, 1.05, -w + 0.1), Vector3(0.16, 0.04, 0.12))


## A room number beside its door, on the gallery side of a wall along x.
func _number(text: String, x: float, y: float, south := false) -> void:
	var s := -1.0 if south else 1.0
	box(_items, brass(), x, y + s * 0.03, 1.55, 0.4, 0.03, 0.24)
	label(text, x, y + s * 0.055, 1.67, PI if not south else 0.0, Color(0.1, 0.05, 0.03), 38)


func _suitcase(x: float, y: float, yaw: float, i: int, upright := false) -> void:
	var c: Color = [Color(0.35, 0.05, 0.08), Color(0.08, 0.1, 0.25), Color(0.6, 0.5, 0.35), Color(0.15, 0.15, 0.15)][i % 4]
	var m := M("Suitcase%d" % (i % 4), c, 0.5, 0.0, true)
	if upright:
		box(_items, m, x, y, 0.0, 0.5, 0.24, 0.72, yaw)
		box(_items, brass(), x, y, 0.72, 0.18, 0.04, 0.05, yaw)
	else:
		box(_items, m, x, y, 0.0, 0.5, 0.72, 0.24, yaw)
		box(_items, brass(), x, y, 0.09, 0.52, 0.06, 0.06, yaw)


## The brass birdcage cart bellhops push.
func _bell_cart(x: float, y: float, yaw: float) -> void:
	var f := X(x, y, 0.0, yaw)
	lbox(_furn, M("HotelCartRed", Color(0.35, 0.04, 0.05), 0.95, 0.0, true), f, Vector3(0, 0.25, 0), Vector3(0.7, 0.06, 1.3))
	for sx in [-0.32, 0.32]:
		for sz in [-0.6, 0.6]:
			lbox(_furn, brass(), f, Vector3(sx, 0.95, sz), Vector3(0.035, 1.5, 0.035))
			lbox(_items, black(), f, Vector3(sx, 0.1, sz), Vector3(0.05, 0.2, 0.2))
		lbox(_furn, brass(), f, Vector3(sx, 1.7, 0), Vector3(0.035, 0.035, 1.24))
	for sz in [-0.6, 0.6]:
		lbox(_furn, brass(), f, Vector3(0, 1.7, sz), Vector3(0.64, 0.035, 0.035))
	_furn.solid(f.translated_local(Vector3(0, 0.87, 0)), Vector3(0.75, 1.74, 1.3))


## A bed with its head at the back: `yaw` is the way someone sitting up in it
## looks. `w` wide, 2.1 long.
## Blood lying on something: like blood_mark(), at a frame.
func _blood_on(f: Transform3D, w: float, l: float, cell: int) -> void:
	_floor.quad(load("res://resources/materials/blood_floor.tres"), f * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO),
			w, l, Rect2(Vector2(cell % 4, cell / 4) * Vector2(0.25, 0.5), Vector2(0.25, 0.5)))


func _bed(x: float, y: float, yaw: float, w: float, cover: Material, bloody := false) -> void:
	var f := X(x, y, 0.0, yaw)
	lbox(_furn, null, f, Vector3(0, 0.42, 0), Vector3(w - 0.04, 0.24, 2.06))
	lbox(_items, null, f, Vector3(0.12, 0.56, -0.35), Vector3(w, 0.05, 1.3))
	lbox(_items, null, f, Vector3(w * 0.5 + 0.1, 0.32, -0.4), Vector3(0.04, 0.46, 1.1))
	lbox(_furn, null, f, Vector3(0, 0.17, 0), Vector3(w, 0.26, 2.1))
	lbox(_furn, null, f, Vector3(0, 0.65, 1.08), Vector3(w + 0.2, 1.3, 0.09))
	lbox(_furn, null, f, Vector3(0, 1.31, 1.08), Vector3(w + 0.24, 0.04, 0.12))
	_furn.rbox(dark_wood(), f.translated_local(Vector3(0, 0.22, -0.02)), Vector3(w, 0.18, 2.08), 0.02)
	for sx in [-1.0, 1.0]:
		leg(_furn, dark_wood(), f.translated_local(Vector3(sx * (w * 0.5 - 0.07), 0, -0.95)), 0.16, 0.045, 10)
		_furn.lathe(walnut(), f.translated_local(Vector3(sx * (w * 0.5 + 0.06), 0, 1.07)), [Vector2(0.035, 0), Vector2(0.05, 0.1), Vector2(0.045, 0.5), Vector2(0.052, 1.2), Vector2(0.03, 1.27),
				Vector2(0.05, 1.32), Vector2(0.045, 1.38), Vector2(0.02, 1.41), Vector2(0, 1.41)], 12)
	_furn.cushion(dirty_linen(), f.translated_local(Vector3(0, 0.42, -0.02)), Vector3(w - 0.03, 0.25, 2.04), piping(dirty_linen()), 0.035, 6)
	_furn.rbox(walnut(), f.translated_local(Vector3(0, 0.72, 1.09)), Vector3(w + 0.06, 1.05, 0.06), 0.012)
	_furn.rbox(gold(), f.translated_local(Vector3(0, 1.25, 1.08)), Vector3(w + 0.1, 0.04, 0.09), 0.015)
	_furn.tufted(velvet(), f.translated_local(Vector3(0, 0.93, 1.06)), w - 0.06, 0.56, int(round(w / 0.36)) * 2, 4, 0.045, piping(velvet()), 4)
	_drape(cover, f, w, 0.565, -1.03, 0.36)
	for e in ([-0.25, 0.25] if w > 1.3 else [0.0]):
		var turn := rng.randf_range(-0.3, 0.3)
		_items.cushion(linen(), f * Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.12), Vector3(e * w, 0.615, 0.74)), Vector3(0.58, 0.13, 0.38), piping(linen()), 0.03, 4)
	if bloody:
		_blood_on(f.translated_local(Vector3(-0.1, 0.612, -0.1)), 1.1, 1.2, 0)
		_blood_on(f.translated_local(Vector3(0.15, 0.614, -0.5)), 0.9, 0.9, 7)
	_furn.solid(f.translated_local(Vector3(0, 0.28, 0)), Vector3(w, 0.56, 2.15))


## A bedside table and its lamp.
func _nightstand(x: float, y: float, on := true) -> void:
	var f := X(x, y, 0.0)
	box(_furn, null, x, y, 0.0, 0.48, 0.45, 0.58)
	cyl(_items, null, x, y, 0.58, 0.07, 0.24, 10, 0.03)
	cyl(_items, null, x, y, 0.8, 0.17, 0.2, 14, 0.11)
	_furn.rbox(walnut(), f.translated_local(Vector3(0, 0.33, 0)), Vector3(0.44, 0.42, 0.41), 0.01)
	_furn.rbox(walnut(), f.translated_local(Vector3(0, 0.565, 0)), Vector3(0.48, 0.03, 0.45), 0.01)
	for e in [-1.0, 1.0]:
		_items.rbox(dark_wood(), f.translated_local(Vector3(0, 0.33 + e * 0.1, e * 0.0 - 0.207)), Vector3(0.38, 0.17, 0.012), 0.005)
		_items.rbox(dark_wood(), f.translated_local(Vector3(0, 0.33 + e * 0.1, 0.207)), Vector3(0.38, 0.17, 0.012), 0.005)
		for s in [-1.0, 1.0]:
			_items.lathe(brass(), f * Transform3D(Basis(Vector3.RIGHT, -s * PI * 0.5), Vector3(0, 0.33 + e * 0.1, -s * 0.213)), [Vector2(0.007, 0), Vector2(0.007, 0.012), Vector2(0.015, 0.02), Vector2(0.012, 0.028), Vector2(0, 0.031)], 10)
			leg(_furn, walnut(), f.translated_local(Vector3(e * 0.18, 0, s * 0.165)), 0.13, 0.03)
	_items.lathe(brass(), f, [Vector2(0.078, 0.58), Vector2(0.075, 0.592), Vector2(0.04, 0.605), Vector2(0.018, 0.63), Vector2(0.034, 0.68), Vector2(0.040, 0.715), Vector2(0.022, 0.755), Vector2(0.012, 0.79), Vector2(0.012, 0.85), Vector2(0, 0.85)], 14)
	shade(_items, f.translated_local(Vector3(0, 0.80, 0)), 0.17, 0.105, 0.21, on)
	solid(x, y, 0.0, 0.48, 0.45, 0.58)


## An old box television on a cabinet, facing `yaw`; static on it if it's on.
func _tv(x: float, y: float, yaw: float, on := false) -> void:
	var f := X(x, y, 0.0, yaw)
	lbox(_furn, walnut(), f, Vector3(0, 0.32, 0), Vector3(1.2, 0.64, 0.5))
	lbox(_items, brass(), f, Vector3(0, 0.34, -0.26), Vector3(0.3, 0.03, 0.02))
	lbox(_items, plastic(), f, Vector3(0, 0.92, 0.0), Vector3(0.78, 0.56, 0.46))
	lbox(_items, M("HotelStatic", Color(0.55, 0.75, 0.8), 0.3, 1.8) if on else black(), f, Vector3(-0.07, 0.93, -0.235), Vector3(0.54, 0.42, 0.01))
	lbox(_items, chrome(), f, Vector3(0.31, 0.95, -0.235), Vector3(0.05, 0.05, 0.02))
	_furn.solid(f.translated_local(Vector3(0, 0.6, 0)), Vector3(1.2, 1.2, 0.5))


## Curtains either side of a window on a wall along x (its inner face `y`),
## the left one torn off half its rings.
func _curtains(x: float, y: float) -> void:
	seg(_items, brass(), Vector3(x - 1.35, y + 0.12, 2.85), Vector3(x + 1.35, y + 0.12, 2.85), 0.04, 0.04)
	for i in 5:
		box(_items, curtain(), x + 0.88 + i * 0.1, y + (0.1 if i % 2 == 0 else 0.15), 0.05, 0.1, 0.05, 2.8)
	for i in 4:
		box(_items, curtain(), x - 1.25 + i * 0.1, y + (0.1 if i % 2 == 0 else 0.15), 0.05 + i * 0.4, 0.1, 0.05, 2.8 - i * 0.4)


## Boards nailed over a window that never opens, on a wall face at (x, y).
func _boarded(x: float, y: float, z: float, yaw: float, w := 1.5, h := 1.9, lit := false) -> void:
	var f := X(x, y, z, yaw)
	lbox(_items, M("HotelWindowLit", Color(1.0, 0.68, 0.3), 0.4, 1.6) if lit else black(), f, Vector3(0, h * 0.5, -0.01), Vector3(w, h, 0.02))
	for e in [-1.0, 1.0]:
		lbox(_items, dark_wood(), f, Vector3(e * w * 0.5, h * 0.5, -0.04), Vector3(0.1, h + 0.1, 0.08))
		lbox(_items, dark_wood(), f, Vector3(0, h * 0.5 + e * h * 0.5, -0.04), Vector3(w + 0.1, 0.1, 0.08))
	for i in 4:
		_items.box(plank(), f * Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.16, 0.16)), Vector3(0, h * (0.16 + i * 0.23), -0.1)), Vector3(w + 0.35, 0.2, 0.035))


# --- Structure -------------------------------------------------------------------------------

func _shell() -> void:
	var wall: Material = b._pbr("painted_wall")
	var top := HROOF + SLAB
	# The street floor: solid walls, nothing inside.
	gbox("HotelBaseS", HX0 - T, HY0 - T, -0.1, HX1 + T, HY0 + T, F2, wall)
	gbox("HotelBaseW", HX0 - T, HY0 - T, -0.1, HX0 + T, HY1 + T, F2, wall)
	gbox("HotelBaseE", HX1 - T, HY0 - T, -0.1, HX1 + T, AY0 - T, F2, wall)
	# North: the garage's own north wall carries on from x = -30.65, up to 4 m.
	gbox("HotelBaseN", HX0 - T, HY1 - T, -0.1, -30.65, HY1 + T, F2, wall)
	# Floors: carpet, the bar's planks, the laundry's concrete.
	var carpet: Material = b._pbr("casino_carpet")
	var planks: Material = b._pbr("dark_planks")
	var bare: Material = b._pbr("staff_floor")
	gbox("HotelFloor", HX0, MID, F2 - SLAB, HX1 - T, HY1, F2, carpet)
	gbox("HotelFloorBar", BAR_X, HY0, F2 - SLAB, HX1, MID, F2, planks)
	gbox("HotelFloorLaundry", HX0, HY0, F2 - SLAB, BAR_X, MID, F2, bare)
	gbox("HotelFloor3", HX0, MID, F3 - SLAB, WELL[0], HY1, F3, carpet)
	gbox("HotelFloor3", WELL[1], MID, F3 - SLAB, HX1 - T, HY1, F3, carpet)
	gbox("HotelFloor3", WELL[0], MID, F3 - SLAB, WELL[1], WELL[2], F3, carpet)
	gbox("HotelFloor3", WELL[0], WELL[3], F3 - SLAB, WELL[1], HY1, F3, carpet)
	gbox("HotelFloorSuite", HX0, HY0, F3 - SLAB, SUITE_X, MID, F3, planks)
	gbox("HotelFloorRooms", SUITE_X, HY0, F3 - SLAB, HX1, MID, F3, carpet)
	for f in [F2, F3]:
		gbox("HotelDoorstep", HX1 - T, DOOR0, f - SLAB, HX1 + T, DOOR1, f, deck_conc())
	# The roof: outside the navigation region, and it keeps the moon out.
	var roof := Kit.new()
	roof.name = "HotelRoof"
	_kits.append([roof, b._decor, true])
	var c := Vector2((HX0 + HX1) * 0.5, (HY0 + HY1) * 0.5)
	_lz = 0.0
	# With a hole for the ballroom's skylight.
	var k := SKYLIGHT
	for r in [[HX0 - 0.3, HY0 - 0.3, k[0], HY1 + 0.3], [k[1], HY0 - 0.3, HX1, HY1 + 0.3], [k[0], HY0 - 0.3, k[1], k[2]], [k[0], k[3], k[1], HY1 + 0.3]]:
		box(roof, slab_m(), (r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5, HROOF, r[2] - r[0], r[3] - r[1], SLAB + 0.15)
	box(roof, deck_conc(), c.x - 0.15, HY0 - 0.2, HROOF + 0.4, HX1 - HX0 + 0.3, 0.2, 0.7)
	box(roof, deck_conc(), HX0 - 0.2, c.y, HROOF + 0.4, 0.2, HY1 - HY0 + 0.6, 0.7)
	roof.solid(X(c.x, c.y, HROOF + 0.2), Vector3(HX1 - HX0, 0.4, HY1 - HY0))
	assert(top > HROOF)


func _window_gap(i: int, list := HOTEL_SPAWNS) -> Array:
	var s: Array = list[i]
	var c: float = s[0] if absf((s[2] as Vector2).y) > 0.5 else s[1]
	return [c - 0.8, c + 0.8, WINDOW_HEAD, SILL]


func _lobby_floor_walls() -> void:
	var h := F3 - F2          # up to the floor above
	use("HotelLobby")
	hwall("HotelW", false, HX0, MID, HY1, F2, h, [], "", "Lobby", DECK_H)
	hwall("HotelN", true, HY1, HX0, AX0 - T, F2, h, [_window_gap(0, MORE_SPAWNS)], "Lobby", "", DECK_H)
	rng.state = MORE_SPAWNS[0][4]
	hwall("HotelE", false, HX1, MID, AY0 - T, F2, h, [], "Lobby", "", DECK_H)
	_core_face("Lobby", F2)
	hwall("HotelMid", true, MID, BAR_X, HX1 - T, F2, h, [[-41.0, -36.5, 3.0]], "", "Lobby", DECK_H)
	hwall("HotelMid", true, MID, HX0 + T, BAR_X, F2, h, [[-57.0, -54.5, 2.6]], "", "Lobby", DECK_H)
	_frame(true, MID, -57.0, -54.5, 2.6, M("DoorSteel", Color(0.32, 0.35, 0.34), 0.5, 0.0, true))
	# The bar's way in: marble pillars and a gold band, like the casino's doors.
	for x in [-41.35, -36.15]:
		box(_furn, marble(), x, MID, 0.0, 0.7, 0.8, 3.0)
		box(_furn, dark_marble(), x, MID, 0.0, 0.78, 0.88, 0.4)
		box(_furn, gold(), x, MID, 2.6, 0.76, 0.86, 0.1)
		solid(x, MID, 0.0, 0.78, 0.88, 3.0)
	box(_furn, marble(), -38.75, MID, 3.0, 5.9, 0.8, 0.45)
	box(_furn, gold(), -38.75, MID, 2.96, 4.5, 0.82, 0.05)
	box(_items, dark_marble(), -38.75, MID, 0.0, 4.5, 1.1, 0.012)
	use("HotelBar")
	hwall("HotelBarS", true, HY0, BAR_X, HX1, F2, h, [_window_gap(0)], "", "Bar", ROOM_H)
	hwall("HotelBarE", false, HX1, HY0, MID, F2, h, [], "Bar", "", ROOM_H)
	hwall("HotelBarW", false, BAR_X, HY0, MID, F2, h - SLAB, [[-39.0, -36.5, 2.5]], "", "Bar", ROOM_H)
	_face_x("Bar", MID - T, -1.0, [[BAR_X + T, -41.75], [-35.75, HX1 - T]], ROOM_H)
	_frame(false, BAR_X, -39.0, -36.5, 2.5, walnut())
	use("HotelLaundry")
	hwall("HotelLaundryS", true, HY0, HX0, BAR_X, F2, h, [], "", "Service")
	hwall("HotelLaundryW", false, HX0, HY0, MID, F2, h, [_window_gap(1)], "", "Service")
	_face_x("Service", MID - T, -1.0, [[HX0 + T, -57.1], [-54.4, BAR_X - T]], ROOM_H)
	_face_y("Service", BAR_X - T, -1.0, [[HY0 + T, -39.1], [-36.4, MID - T]], ROOM_H)


func _room_floor_walls() -> void:
	var h := ROOF - F3
	use("HotelGallery")
	hwall("Hotel3W", false, HX0, MID, HY1, F3, h, [ARCH], "", "Hall", DECK_H)
	hwall("Hotel3N", true, HY1, HX0, R303[0], F3, h, [_window_gap(1, MORE_SPAWNS), SERVICE_DOOR], "Hall", "", DECK_H)
	rng.state = MORE_SPAWNS[1][4]
	hwall("Hotel3E", false, HX1, MID, AY0 - T, F3, h, [], "Hall", "", DECK_H)
	_core_face("Hall", F3)
	var doors := [[-58.7, -57.0, 2.4], [-49.0, -47.3, 2.4], [-42.5, -41.0, 2.3], [-35.0, -33.5, 2.3]]
	hwall("Hotel3Mid", true, MID, HX0 + T, HX1 - T, F3, h, doors, "", "Hall", DECK_H)
	for i in 4:
		_frame(true, MID, doors[i][0], doors[i][1], doors[i][2], gold() if i < 2 else walnut())
	hwall("Room303S", true, R303[1], R303[0] - T, HX1 - T, F3, h, [[-36.5, -35.0, 2.3]], "Hall", "", DECK_H)
	hwall("Room303W", false, R303[0], R303[1], HY1, F3, h, [[-24.2, -22.7, 2.3]], "Hall", "", DECK_H)
	_frame(true, R303[1], -36.5, -35.0, 2.3, walnut())
	_frame(false, R303[0], -24.2, -22.7, 2.3, walnut())
	# 303's inside, papered to its lower ceiling.
	use("Hotel303")
	_face_x("Room", R303[1] + T, 1.0, [[R303[0] + T, -36.6], [-34.9, AX0 - T]], ROOM_H)
	_face_y("Room", R303[0] + T, 1.0, [[R303[1] + T, -24.3], [-22.6, HY1 - T]], ROOM_H)
	hwall("Hotel3N", true, HY1, R303[0], AX0 - T, F3, h, [], "Room", "", ROOM_H)
	_face_y("Room", AX0 - T, -1.0, [[R303[1] + T, HY1 - T]], ROOM_H)
	use("HotelSuite")
	hwall("HotelSuiteS", true, HY0, HX0, SUITE_X, F3, h, [_window_gap(3)], "", "Suite", ROOM_H)
	hwall("HotelSuiteW", false, HX0, HY0, MID, F3, h, [], "", "Suite", ROOM_H)
	_face_x("Suite", MID - T, -1.0, [[HX0 + T, -58.8], [-56.9, -49.1], [-47.2, SUITE_X - T]], ROOM_H)
	hwall("HotelSuiteE", false, SUITE_X, HY0, MID, F3, h, [[-36.2, -34.7, 2.3]], "Suite", "", ROOM_H)
	_frame(false, SUITE_X, -36.2, -34.7, 2.3, walnut())
	use("Hotel302")
	hwall("Hotel302S", true, HY0, SUITE_X, R302_X, F3, h, [], "", "Room", ROOM_H)
	_face_x("Room", MID - T, -1.0, [[SUITE_X + T, -42.6], [-40.9, R302_X - T]], ROOM_H)
	_face_y("Room", SUITE_X + T, 1.0, [[HY0 + T, -36.3], [-34.6, MID - T]], ROOM_H)
	hwall("Hotel302E", false, R302_X, HY0, MID, F3, h, [[-39.7, -37.6, 2.3]], "Room", "", ROOM_H)
	hwall("Bath302N", true, -39.0, SUITE_X + T, -42.4 + T, F3, h, [], "Bath", "Room", ROOM_H)
	hwall("Bath302E", false, -42.4, HY0 + T, -39.0, F3, h, [[-41.0, -39.5, 2.2]], "Bath", "Room", ROOM_H)
	_frame(false, -42.4, -41.0, -39.5, 2.2, walnut())
	# The bathroom's outer walls, tiled over the paper.
	_dress("Bath", Vector2(-43.95, HY0 + T + 0.05), Vector2(0, 1), 2.8, ROOM_H)
	_dress("Bath", Vector2(SUITE_X + T + 0.05, -40.5), Vector2(1, 0), 2.7, ROOM_H)
	use("Hotel301")
	hwall("Hotel301S", true, HY0, R302_X, HX1, F3, h, [_window_gap(2)], "", "Room", ROOM_H)
	hwall("Hotel301E", false, HX1, HY0, MID, F3, h, [], "Room", "", ROOM_H)
	_face_x("Room", MID - T, -1.0, [[R302_X + T, -35.1], [-33.4, HX1 - T]], ROOM_H)
	_face_y("Room", R302_X + T, 1.0, [[HY0 + T, -39.7], [-37.6, MID - T]], ROOM_H)


## The stair core's west wall, seen from the hotel: its dressing and door frame.
func _core_face(style: String, f: float) -> void:
	_lz = f
	var x := AX0 - T
	_dress(style, Vector2(x, (DOOR1 + (HY1 - T if f == F2 else R303[1] - T)) * 0.5), Vector2(-1, 0), (HY1 - T if f == F2 else R303[1] - T) - DOOR1, DECK_H)
	_dress(style, Vector2(x, DOOR0 - 0.1), Vector2(-1, 0), 0.4, DECK_H)
	var fr := X(x, (DOOR0 + DOOR1) * 0.5, 0.0, PI * 0.5)
	_strip(fr, _wallpaper(style)[0], 0.0, DOOR1 - DOOR0, DOOR_H, DECK_H - 0.2, 0.01)
	_strip(fr, crown_c(), 0.0, DOOR1 - DOOR0 + 0.4, DECK_H - 0.2, DECK_H, 0.09)
	_frame(false, AX0, DOOR0, DOOR1, DOOR_H, M("DoorSteel", Color(0.32, 0.35, 0.34), 0.5, 0.0, true))
	box(_items, M("ExitGreen", Color(0.1, 0.9, 0.3), 0.4, 2.5), x - 0.06, (DOOR0 + DOOR1) * 0.5, DOOR_H + 0.2, 0.08, 0.8, 0.26)
	label("PARKING", x - 0.11, (DOOR0 + DOOR1) * 0.5, DOOR_H + 0.33, -PI * 0.5, Color(0.02, 0.12, 0.04), 40)


## Dress stretches of a wall that was built with that face left bare, and the
## wall over the doors between them.
func _face_x(style: String, y: float, s: float, runs: Array, h: float) -> void:
	for i in runs.size():
		var r: Array = runs[i]
		_dress(style, Vector2((r[0] + r[1]) * 0.5, y), Vector2(0, s), r[1] - r[0], h)
		if i > 0:
			_over_door(style, Vector2((runs[i - 1][1] + r[0]) * 0.5, y), Vector2(0, s), r[0] - runs[i - 1][1], h)


func _face_y(style: String, x: float, s: float, runs: Array, h: float) -> void:
	for i in runs.size():
		var r: Array = runs[i]
		_dress(style, Vector2(x, (r[0] + r[1]) * 0.5), Vector2(s, 0), r[1] - r[0], h)
		if i > 0:
			_over_door(style, Vector2(x, (runs[i - 1][1] + r[0]) * 0.5), Vector2(s, 0), r[0] - runs[i - 1][1], h)


func _over_door(style: String, fc: Vector2, nrm: Vector2, w: float, h: float) -> void:
	if style == "Service" or w > 4.0:   # the bar's way in has marble over it
		return
	var f := X(fc.x, fc.y, 0.0, face(fc.x, fc.y, fc.x + nrm.x, fc.y + nrm.y))
	_strip(f, _wallpaper(style)[0], 0.0, w, 2.42, h - 0.2, 0.01)
	_strip(f, crown_c(), 0.0, w, h - 0.2, h, 0.09)
	_strip(f, gold(), 0.0, w, h - 0.24, h - 0.2, 0.055)


## Marble steps over a smooth invisible slope, dark sides with a brass rail (like
## the lounge's stairs), the red runner up the middle.
func _grand_stair() -> void:
	_lz = 0.0
	var side: Material = b._mat("StairSide", Color(0.13, 0.12, 0.12), 0.3)
	wedge("HotelStairSlope", true, STAIR[0], STAIR[1], STAIR_W[0], STAIR_W[1], F2, F3, F2 - 0.1, F2 - 0.1, _invisible)
	for c in [[STAIR_W[0] - 0.18, STAIR_W[0]], [STAIR_W[1], STAIR_W[1] + 0.18]]:
		wedge("HotelStairSide", true, STAIR[0], STAIR[1], c[0], c[1], F2 + 0.95, F3 + 0.95, F2 - 0.1, F2 - 0.1, side)
		seg(_steps_kit, brass(), Vector3(STAIR[0], (c[0] + c[1]) * 0.5, F2 + 0.99), Vector3(STAIR[1], (c[0] + c[1]) * 0.5, F3 + 0.99), 0.24, 0.07)
	gbox("HotelStairBack", STAIR[1] - 0.08, STAIR_W[0] - 0.18, F2, STAIR[1], STAIR_W[1] + 0.18, F3 - 0.2, side)
	var run: float = (STAIR[1] - STAIR[0]) / GRAND_STEPS
	var rise := (F3 - F2) / GRAND_STEPS
	var cy: float = (STAIR_W[0] + STAIR_W[1]) * 0.5
	var w: float = STAIR_W[1] - STAIR_W[0]
	var red := M("OvRunner", Color(0.38, 0.04, 0.05), 0.95, 0.0, true)
	var trim := M("OvRunnerGold", Color(0.65, 0.5, 0.2), 0.7, 0.0, true)
	for i in GRAND_STEPS:
		var top := F2 + (i + 0.5) * rise
		var x: float = STAIR[0] + (i + 0.5) * run
		var face_x: float = STAIR[0] + i * run
		box(_steps_kit, marble(), x, cy, F2, absf(run), w, top - F2)
		box(_steps_kit, brass(), face_x - 0.02, cy, top, 0.05, w, 0.006)
		box(_steps_kit, red, x, cy, top, absf(run) + 0.01, 2.0, 0.01)
		box(_steps_kit, red, face_x + 0.006, cy, top - rise, 0.012, 2.0, rise)
		for e in [-0.9, 0.9]:
			box(_steps_kit, trim, x, cy + e, top, absf(run) + 0.02, 0.08, 0.013)
	# Newel posts with globes at the foot.
	_lz = F2
	use("HotelLobby")
	for y in [STAIR_W[0] - 0.09, STAIR_W[1] + 0.09]:
		box(_furn, dark_marble(), STAIR[0] + 0.2, y, 0.0, 0.42, 0.42, 1.25)
		box(_furn, gold(), STAIR[0] + 0.2, y, 1.25, 0.48, 0.48, 0.06)
		cyl(_items, bulb(y < -27.0), STAIR[0] + 0.2, y, 1.31, 0.08, 0.14, 14, 0.15)
		cyl(_items, bulb(y < -27.0), STAIR[0] + 0.2, y, 1.45, 0.15, 0.14, 14, 0.06)
		solid(STAIR[0] + 0.2, y, 0.0, 0.46, 0.46, 1.3)
	# The gallery's balustrade round the well.
	_lz = F3
	use("HotelGallery")
	var x0: float = WELL[0]
	var x1: float = WELL[1]
	for r in [[x0, WELL[2] - T, x1, WELL[2]], [x0, WELL[3], x1, WELL[3] + T], [x1, WELL[2] - T, x1 + T, WELL[3] + T],
			[x0 - T, WELL[2] - T, x0, STAIR_W[0] - 0.18], [x0 - T, STAIR_W[1] + 0.18, x0, WELL[3] + T]]:
		gbox("GalleryRail", r[0], r[1], F3, r[2], r[3], F3 + PARAPET, side)
		var cx: float = (r[0] + r[2]) * 0.5
		var ry: float = (r[1] + r[3]) * 0.5
		var sx: float = r[2] - r[0]
		var sy: float = r[3] - r[1]
		box(_furn, brass(), cx, ry, PARAPET, sx + 0.08, sy + 0.08, 0.06)
		var n := maxi(int(maxf(sx, sy) / 1.2), 1)
		for i in n:
			var t := (i + 0.5) / n - 0.5
			if sx > sy:
				box(_items, gold(), cx + t * sx, ry, 0.3, sx / n - 0.35, sy + 0.02, 0.5)
				box(_items, dark_marble(), cx + t * sx, ry, 0.34, sx / n - 0.43, sy + 0.03, 0.42)
			else:
				box(_items, gold(), cx, ry + t * sy, 0.3, sx + 0.02, sy / n - 0.35, 0.5)
				box(_items, dark_marble(), cx, ry + t * sy, 0.34, sx + 0.03, sy / n - 0.43, 0.42)
	# The floor's edge round the well, faced in gold.
	for e in [[x0, WELL[2], x1, WELL[2] + 0.02], [x0, WELL[3] - 0.02, x1, WELL[3]], [x1 - 0.02, WELL[2], x1, WELL[3]]]:
		box(_items, crown_c(), (e[0] + e[2]) * 0.5, (e[1] + e[3]) * 0.5, -SLAB - 0.06, e[2] - e[0], e[3] - e[1], SLAB + 0.06)
	blood_trail(-56.2, -27.6, -59.0, -31.0, 9, true)
	_lz = 0.0


func _hotel_ceilings() -> void:
	# The lobby: the floor above, with brown beams edged in gold.
	_lz = F2
	use("HotelLobby")
	var beam := M("HotelBeam", Color(0.19, 0.1, 0.06), 0.5, 0.0, true)
	var z := DECK_H
	for r in [[HX0, MID, WELL[0], HY1], [WELL[1], MID, HX1, HY1], [WELL[0], MID, WELL[1], WELL[2]], [WELL[0], WELL[3], WELL[1], HY1]]:
		box(_ceil, ceiling_c(), (r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5, z - 0.03, r[2] - r[0], r[3] - r[1], 0.02)
	for x in [-41.0, -37.6, -34.2]:
		box(_ceil, beam, x, -27.0, z - 0.3, 0.35, 12.0, 0.3)
		box(_ceil, gold(), x, -27.0, z - 0.32, 0.4, 12.0, 0.02)
	for y in [-30.0, -27.0, -24.0]:
		box(_ceil, beam, -37.2, y, z - 0.3, 13.3, 0.35, 0.3)
		box(_ceil, gold(), -37.2, y, z - 0.32, 13.3, 0.4, 0.02)
	# Lowered ceilings, solid, outside the navigation region.
	for r in [["HotelBar", F2, BAR_X, HY0, HX1, MID], ["HotelLaundry", F2, HX0, HY0, BAR_X, MID],
			["HotelSuite", F3, HX0, HY0, SUITE_X, MID], ["Hotel302", F3, SUITE_X, HY0, R302_X, MID],
			["Hotel301", F3, R302_X, HY0, HX1, MID], ["Hotel303", F3, R303[0], R303[1], HX1 - T, HY1]]:
		_lz = r[1]
		use(r[0])
		var cx: float = (r[2] + r[4]) * 0.5
		var cy: float = (r[3] + r[5]) * 0.5
		var w: float = r[4] - r[2]
		var d: float = r[5] - r[3]
		var m: StandardMaterial3D = ceiling_c()
		if r[0].begins_with("Hotel30"):
			m = M("HotelRoomCeiling", Color(0.3, 0.27, 0.22), 0.95, 0.0, true)
		box(_ceil, m, cx, cy, ROOM_H, w, d, 0.1)
		_ceil.solid(X(cx, cy, ROOM_H + 0.05), Vector3(w, 0.1, d))
		# Damp coming through.
		for i in 3:
			var s := rng.randf_range(0.25, 0.7)
			var at := Vector2(cx + rng.randf_range(-0.35, 0.35) * w, cy + rng.randf_range(-0.35, 0.35) * d)
			for k in 4:   # tide marks, each a little darker than the ceiling
				cyl(_ceil, M("%sDamp%d" % [m.resource_name.trim_prefix("Detail"), k], m.albedo_color.darkened(0.05 + 0.05 * k), 0.95, 0.0, true),
						at.x + 0.07 * s * k, at.y - 0.05 * s * k, ROOM_H - 0.004 - 0.001 * k, s * (1.0 - 0.19 * k), 0.004, 26)
	_lz = F3
	use("HotelGallery")
	box(_ceil, ceiling_c(), (HX0 + HX1) * 0.5, (MID + HY1) * 0.5, z - 0.02, HX1 - HX0, HY1 - MID, 0.02)
	for i in 9:
		var x := -58.0 + i * 3.4
		box(_ceil, beam, x, -27.0, z - 0.3, 0.3, 12.0, 0.28)
		box(_ceil, gold(), x, -27.0, z - 0.32, 0.35, 12.0, 0.02)
	_lz = 0.0


# --- Lobby floor --------------------------------------------------------------------------------

## A runner along x (the casino's _runner goes along y).
func _runner_x(x0: float, x1: float, y: float, w: float) -> void:
	var length := absf(x1 - x0)
	var cx := (x0 + x1) * 0.5
	box(_items, M("OvRunner", Color(0.38, 0.04, 0.05), 0.95, 0.0, true), cx, y, 0.0, length, w, 0.008)
	for e in [-1.0, 1.0]:
		box(_items, M("OvRunnerGold", Color(0.65, 0.5, 0.2), 0.7, 0.0, true), cx, y + e * (w * 0.5 - 0.12), 0.0, length, 0.1, 0.01)
	for i in int(length / 3.0):
		box(_items, M("OvTorn", Color(0.12, 0.08, 0.06), 1.0), cx + rng.randf_range(-0.45, 0.45) * length, y + rng.randf_range(-0.35, 0.35) * w, 0.0, rng.randf_range(0.3, 0.8), rng.randf_range(0.15, 0.4), 0.011, rng.randf() * TAU)


func _reception() -> void:
	_lz = F2
	use("HotelLobby")
	_runner_x(-30.9, -46.5, -27.0, 2.6)
	# The desk, twin to the casino's: walnut panels, brass, a cracked marble top.
	var dx := -37.8
	var dy := -23.9
	box(_furn, walnut(), dx, dy, 0.1, 7.5, 0.85, 0.94)
	box(_furn, black(), dx, dy, 0.0, 7.3, 0.75, 0.1)
	box(_furn, marble(), dx, dy, 1.04, 7.8, 1.05, 0.06)
	for i in 6:
		box(_furn, M("OvWalnutLight", Color(0.3, 0.17, 0.09), 0.45, 0.0, true), dx - 3.125 + i * 1.25, dy - 0.44, 0.22, 1.05, 0.03, 0.72)
		box(_furn, brass(), dx - 3.75 + i * 1.25, dy - 0.44, 0.12, 0.05, 0.035, 0.9)
	box(_furn, brass(), dx + 3.75, dy - 0.44, 0.12, 0.05, 0.035, 0.9)
	box(_items, M("OvDeskGlow", Color(1.0, 0.66, 0.32), 0.3, 0.45), dx, dy - 0.48, 0.97, 7.2, 0.02, 0.03)
	solid(dx, dy, 0.0, 7.5, 0.9, 1.1)
	computer(dx - 2.2, dy + 0.1, 1.1, 0.0)
	computer(dx + 1.6, dy + 0.1, 1.1, 0.3)
	cyl(_items, brass(), dx - 0.6, dy - 0.25, 1.1, 0.07, 0.05, 12, 0.02)     # the bell
	box(_items, leather(), dx + 0.3, dy - 0.1, 1.1, 0.5, 0.36, 0.05, 0.1)     # the register
	papers(dx + 0.3, dy - 0.1, 1.15, 2)
	papers(dx - 1.2, dy + 0.1, 1.1, 4)
	box(_items, crack(), dx + 2.6, dy, 1.1, 1.1, 0.008, 0.002, 0.5)
	blood_mark(dx - 3.0, dy, 1.1, 0.3, 0.9, 0.7, 1)
	handprint(dx - 2.8, dy - 0.47, 0.75, 0.0)
	# Pigeonholes and keys on the wall behind.
	box(_furn, dark_wood(), dx, HY1 - T - 0.13, 1.0, 5.2, 0.2, 1.7)
	for i in 10:
		for j in 4:
			var kx := dx - 2.34 + i * 0.52
			var kz := 1.08 + j * 0.4
			box(_items, black(), kx, HY1 - T - 0.235, kz, 0.44, 0.012, 0.33)
			if rng.randf() < 0.45:
				box(_items, brass(), kx, HY1 - T - 0.25, kz + 0.1, 0.05, 0.015, 0.14)
			elif rng.randf() < 0.4:
				box(_items, paper(), kx, HY1 - T - 0.245, kz + 0.02, 0.2, 0.01, 0.24, 0.0)
	label("RECEPTION", dx, HY1 - T - 0.12, 3.15, 0.0, Color(1.0, 0.82, 0.4), 110)
	neon(dx - 2.4, HY1 - T - 0.12, dx + 2.4, HY1 - T - 0.12, 2.82, Color(1.0, 0.7, 0.25))
	# Waiting for a room: a sofa, armchairs' worth of luggage, a dead plant.
	_sofa(-33.0, -32.2, 0.0, 2.9, 0.0)
	table(-33.0, -30.7, 1.3, 0.65, 0.42, marble(), brass())
	papers(-33.2, -30.7, 0.42, 3)
	cup(-32.7, -30.6, 0.42)
	plant(-31.2, -30.0)
	plant(-46.2, -30.2)
	plant(-46.2, -23.6)
	plant(-31.2, -21.8)
	_bell_cart(-43.6, -25.2, 0.5)
	for s in [[-43.6, -25.2, 0.5, 0, 0.29], [-43.5, -25.3, 0.7, 2, 0.53]]:
		_lz = F2 + s[4]
		_suitcase(s[0], s[1], s[2], s[3])
	_lz = F2
	for s in [[-42.6, -26.3, 1.1, 1, false], [-44.4, -24.0, 0.2, 3, true], [-34.8, -29.7, 2.0, 0, false], [-35.4, -30.3, 0.4, 2, true], [-32.0, -25.6, 0.9, 1, false]]:
		_suitcase(s[0], s[1], s[2], s[3], s[4])
	for i in 6:
		box(_items, M("Cloth%d" % (i % 3), [Color(0.8, 0.8, 0.75), Color(0.2, 0.3, 0.6), Color(0.6, 0.2, 0.25)][i % 3], 0.95), -42.6 + rng.randf_range(-0.8, 0.8), -26.5 + rng.randf_range(-0.8, 0.8), 0.0, 0.42, 0.3, 0.02, rng.randf() * TAU)
	# Signs over the ways through.
	label("LAST CALL BAR", -38.75, MID + 0.43, 3.24, PI, Color(1.0, 0.45, 0.25), 72)
	label("STAFF ONLY", -55.75, MID + T + 0.05, 2.95, PI, Color(0.85, 0.85, 0.8), 56)
	label("ROOMS 301 - 303     SUITE", HX0 + T + 0.04, -27.0, 3.3, PI * 0.5, Color(1.0, 0.82, 0.4), 64)
	# Behind the stair: three slots for guests who can't wait, payphones.
	for i in 3:
		b._prop("slot_machine", "HotelSlot%d" % i, HX0 + T + 0.42, -25.6 - i * 0.8, F2, PI * 0.5)
	for i in 3:
		var py := -29.6 - i * 0.9
		box(_furn, M("HotelPhone", Color(0.06, 0.06, 0.07), 0.35), HX0 + T + 0.14, py, 1.1, 0.2, 0.32, 0.6)
		box(_items, chrome(), HX0 + T + 0.25, py + 0.07, 1.42, 0.02, 0.12, 0.16)
		if i != 1:
			box(_items, black(), HX0 + T + 0.27, py - 0.1, 1.3, 0.06, 0.06, 0.26)
		else:       # off the hook
			seg(_items, black(), Vector3(HX0 + T + 0.26, py - 0.1, 1.2), Vector3(HX0 + T + 0.3, py - 0.12, 0.5), 0.015, 0.015)
			box(_items, black(), HX0 + T + 0.3, py - 0.12, 0.28, 0.06, 0.06, 0.24)
	painting(-51.5, MID + T + 0.02, 2.2, 0.0, 1.8, 1.2, Color(0.35, 0.4, 0.3), -0.1)
	painting(-51.0, HY1 - T - 0.02, 2.2, PI, 2.2, 1.4, Color(0.55, 0.3, 0.2))
	painting(-57.0, HY1 - T - 0.02, 2.2, PI, 1.4, 1.0, Color(0.3, 0.3, 0.5), 0.2)
	# What came through: from the garage to the desk, and away up the stairs.
	pool(-34.2, -26.2, 0.45)
	blood_trail(-34.4, -26.3, -46.0, -27.2, 24, true)
	for i in 6:
		_lz = F2 + (i * 2 + 1.5) * (F3 - F2) / GRAND_STEPS + 0.012
		box(_items, blood(), -47.0 - (i * 2 + 1.4) * 8.5 / GRAND_STEPS, -27.1 + rng.randf_range(-0.3, 0.3), 0.0, 0.34, rng.randf_range(0.2, 0.5), 0.004)
	_lz = F2
	litter(12, -45.0, -32.0, -31.5, -22.5)
	# Hung in the well, over the stair: seen from both floors.
	_lz = F3
	use("HotelGallery")
	chandelier(-49.4, -27.0, DECK_H, 2.0, 1.3)
	lamp("HotelWell", -49.4, -27.0, 1.6, Color(1.0, 0.78, 0.48), 2.6, 13.0)
	_lz = F2
	use("HotelLobby")
	for p in [[-39.3, -28.5], [-35.9, -25.5]]:
		pendant(p[0], p[1], DECK_H, 2.75, gold(), p[0] < -37.0)
	lamp("HotelReception", -37.8, -26.2, 2.9, Color(1.0, 0.78, 0.48), 2.3, 11.0)
	lamp("HotelBackLobby", -57.8, -28.5, 2.9, Color(1.0, 0.62, 0.35), 1.5, 8.0, "flicker_lamp")
	_lz = 0.0


func _bar() -> void:
	_lz = F2
	use("HotelBar")
	# The bar along the east wall, a mirror and lit shelves behind it.
	box(_furn, walnut(), -33.4, -38.0, 0.0, 0.7, 5.6, 1.02)
	box(_furn, dark_marble(), -33.4, -38.0, 1.02, 0.95, 5.9, 0.06)
	for i in 5:
		box(_furn, M("OvPanelLounge", Color(0.17, 0.028, 0.048), 0.9, 0.0, true), -33.76, -40.24 + i * 1.12, 0.2, 0.03, 0.92, 0.7)
	seg(_items, brass(), Vector3(-33.95, -40.8, 0.2), Vector3(-33.95, -35.2, 0.2), 0.05, 0.05)
	solid(-33.4, -38.0, 0.0, 0.75, 5.7, 1.08)
	box(_furn, walnut(), -30.85, -38.0, 0.0, 0.4, 5.6, 0.95)
	solid(-30.85, -38.0, 0.0, 0.4, 5.6, 0.95)
	box(_items, M("HotelMirror", Color(0.25, 0.27, 0.28), 0.05), -30.68, -38.0, 0.95, 0.02, 5.4, 1.75)
	for z in [1.2, 1.65, 2.1]:
		box(_furn, dark_wood(), -30.82, -38.0, z, 0.26, 5.4, 0.04)
		box(_items, M("HotelShelfGlow", Color(1.0, 0.45, 0.2), 0.3, 1.8), -30.7, -38.0, z - 0.03, 0.02, 5.3, 0.03)
		for i in 22:
			if rng.randf() < 0.72:
				bottle_(-30.82 + rng.randf_range(-0.04, 0.04), -40.5 + i * 0.24, z + 0.04, rng.randi() % 4)
	label("LAST CALL", -30.98, -38.0, 2.78, -PI * 0.5, Color(1.0, 0.3, 0.45), 100)
	for i in 6:
		stool(-34.35 if i != 3 else -35.1, -40.4 + i * 0.95, 0.0, velvet(), i == 3)
	for i in 9:
		var by := -40.6 + rng.randf() * 5.2
		if rng.randf() < 0.5:
			glass_(-33.4 + rng.randf_range(-0.25, 0.25), by, 1.08, rng.randf() < 0.4)
		else:
			bottle_(-33.4 + rng.randf_range(-0.2, 0.2), by, 1.08, rng.randi() % 4, rng.randf() < 0.4)
	blood_mark(-33.45, -36.4, 1.08, 0.2, 0.8, 1.1, 2)
	handprint(-33.78, -36.2, 0.75, PI * 0.5)
	pool(-31.9, -36.9, 0.4)
	for i in 24:
		box(_items, glass(), -31.9 + rng.randf_range(-0.6, 0.6), -38.5 + rng.randf_range(-1.8, 1.8), 0.0, 0.06, 0.04, 0.006, rng.randf() * TAU)
	# Tables.
	for t in [[-43.9, -40.4, 0.4], [-38.6, -36.4, 1.1]]:
		round_table(t[0], t[1], 0.55, 0.76, walnut(), brass())
		chairs_round(t[0], t[1], 0.95, 3, velvet(), dark_wood(), t[2], 0.35)
		glass_(t[0] + 0.2, t[1], 0.76)
		glass_(t[0] - 0.1, t[1] + 0.25, 0.76, true)
		cyl(_items, M("LanternGlow", Color(1.0, 0.75, 0.4), 0.3, 3.0), t[0], t[1], 0.76, 0.04, 0.09, 10)
		cards(t[0] - 0.25, t[1] - 0.15, 0.76, 0.4, 3)
	_piano(-43.7, -35.0)
	b._prop("slot_machine", "HotelSlot3", -41.9, HY0 + T + 0.42, F2, PI)
	painting(BAR_X + T + 0.02, -40.6, 2.0, -PI * 0.5, 1.2, 0.9, Color(0.3, 0.4, 0.35))
	neon(-35.4, HY0 + T + 0.06, -31.6, HY0 + T + 0.06, 2.6, Color(1.0, 0.25, 0.5))
	neon(-35.4, HY0 + T + 0.06, -31.6, HY0 + T + 0.06, 2.45, Color(0.3, 0.8, 1.0), false)
	for y in [-40.0, -38.0, -36.0]:
		pendant(-33.4, y, ROOM_H, 2.05, velvet(), y > -39.0)
	blood_trail(-38.5, -41.2, -36.0, -37.8, 8)
	litter(7, -45.0, -41.0, -35.5, -34.0)
	lamp("HotelBar", -34.2, -37.6, 2.3, Color(1.0, 0.5, 0.3), 2.0, 9.0)
	lamp("HotelBarTables", -42.0, -38.0, 2.4, Color(1.0, 0.62, 0.35), 1.3, 8.0, "flicker_lamp")
	_lz = 0.0


## A baby grand, lid up, one leg gone from the stool.
func _piano(x: float, y: float) -> void:
	var lacquer := M("HotelPiano", Color(0.025, 0.022, 0.025), 0.12)
	box(_furn, lacquer, x, y, 0.62, 1.5, 0.9, 0.32)
	cyl(_furn, lacquer, x + 0.1, y + 0.42, 0.62, 0.62, 0.32, 20)
	box(_furn, lacquer, x, y - 0.55, 0.62, 1.5, 0.28, 0.14)
	box(_items, ceramic(), x, y - 0.57, 0.76, 1.3, 0.16, 0.015)
	for i in 15:
		if i % 7 not in [2, 6]:
			box(_items, black(), x - 0.6 + i * 0.085, y - 0.53, 0.775, 0.035, 0.09, 0.015)
	for p in [[-0.62, -0.5], [0.62, -0.5], [0.1, 0.7]]:
		cyl(_furn, lacquer, x + p[0], y + p[1], 0.0, 0.06, 0.62, 8)
	var lid := X(x - 0.72, y + 0.1, 0.96) * Transform3D(Basis(Vector3.BACK, 0.7), Vector3.ZERO)
	_items.box(lacquer, lid.translated_local(Vector3(0.7, 0, 0)), Vector3(1.4, 0.03, 1.3))
	seg(_items, brass(), Vector3(x + 0.35, y - 0.3, 0.94), Vector3(x + 0.3, y - 0.3, 1.78), 0.02, 0.02)
	papers(x, y - 0.35, 0.95, 3)
	solid(x, y + 0.12, 0.0, 1.55, 1.7, 0.96)
	box(_furn, velvet(), x + 0.1, y - 1.15, 0.42, 0.7, 0.35, 0.08)
	for e in [-0.3, 0.3]:
		box(_furn, lacquer, x + 0.1 + e, y - 1.15, 0.0, 0.05, 0.3, 0.42)
	solid(x + 0.1, y - 1.15, 0.0, 0.7, 0.35, 0.5)


func _laundry() -> void:
	_lz = F2
	use("HotelLaundry")
	# Washers along the south wall, one door hanging open with red water in it.
	for i in 7:
		var x := -57.6 + i * 1.15
		box(_furn, M("HotelWasher", Color(0.62, 0.64, 0.62), 0.35, 0.0, true), x, -41.35, 0.0, 1.05, 0.95, 1.45)
		box(_items, black(), x, -40.87, 1.2, 0.95, 0.02, 0.18)
		var rf := X(x, -40.87, 0.68) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
		_items.cyl(chrome(), rf, 0.34, 0.34, 0.05, 20)
		_items.cyl(blood() if i == 3 else black(), rf, 0.27, 0.27, 0.06, 20)
		box(_items, M("HotelLed", Color(1.0, 0.2, 0.1), 0.3, 2.5) if i in [1, 3] else plastic(), x + 0.35, -40.85, 1.27, 0.05, 0.02, 0.04)
	solid(-54.15, -41.35, 0.0, 8.0, 0.95, 1.45)
	pool(-54.1, -40.2, 0.5)
	# Folding tables, stacks of sheets, bins of dirty ones.
	table(-52.6, -37.3, 2.6, 1.0, 0.9, steel(), steel())
	for i in 5:
		box(_items, linen() if i != 2 else dirty_linen(), -53.6 + i * 0.48, -37.3 + rng.randf_range(-0.15, 0.15), 0.9, 0.42, 0.5, rng.randf_range(0.1, 0.4))
	for c in [[-48.6, -40.6, 0.2], [-49.9, -35.0, 1.2], [-58.9, -34.6, 0.0]]:
		var f := X(c[0], c[1], 0.0, c[2])
		lbox(_furn, M("HotelCanvasBin", Color(0.25, 0.32, 0.4), 0.95, 0.0, true), f, Vector3(0, 0.5, 0), Vector3(0.8, 0.7, 1.2))
		for j in 5:
			lbox(_items, dirty_linen() if j % 2 == 0 else linen(), f, Vector3(rng.randf_range(-0.2, 0.2), 0.88 + j * 0.03, rng.randf_range(-0.35, 0.35)), Vector3(0.5, 0.14, 0.5))
		_furn.solid(f.translated_local(Vector3(0, 0.45, 0)), Vector3(0.8, 0.9, 1.2))
	# Shelves of towels on the north wall.
	for z in [0.1, 0.65, 1.2, 1.75]:
		box(_furn, steel(), -50.8, -33.42, z, 4.4, 0.45, 0.03)
		for i in 8:
			if rng.randf() < 0.65:
				box(_items, linen(), -52.7 + i * 0.54, -33.42, z + 0.03, 0.42, 0.36, rng.randf_range(0.12, 0.38))
	for x in [-53.0, -48.6]:
		box(_furn, steel(), x, -33.42, 0.0, 0.05, 0.45, 2.0)
	solid(-50.8, -33.42, 0.0, 4.5, 0.45, 2.0)
	# Sheets still on the line, one with a handprint: you can't see past them.
	for line_y in [-39.4, -35.9]:
		seg(_items, black(), Vector3(-58.6, line_y, 2.35), Vector3(-54.6, line_y, 2.35), 0.012, 0.012)
	for s in [[-57.4, -35.9, 1.5], [-55.6, -35.9, 1.4], [-56.4, -39.4, 1.7]]:
		box(_items, linen(), s[0], s[1], 0.55, s[2], 0.015, 1.8)
	handprint(-55.5, -35.89, 1.35, PI)
	handprint(-55.3, -35.89, 1.2, PI)
	box(_items, blood(), -56.4, -39.4, 0.55, 0.7, 0.02, 0.5)
	# Pipes, a leak.
	for y in [-41.4, -40.9]:
		seg(_ceil, M("Conduit", Color(0.5, 0.52, 0.5), 0.4), Vector3(HX0 + 0.2, y, 2.85), Vector3(BAR_X - 0.2, y, 2.85), 0.12, 0.12)
	puddle(_items, X(-49.4, -38.9, 0.0), 1.15)
	for t in [[-56.0, -37.6, true], [-50.0, -37.6, false]]:
		box(_ceil, M("OvFixture", Color(0.6, 0.6, 0.62), 0.5), t[0], t[1], ROOM_H - 0.1, 0.25, 1.3, 0.1)
		box(_items, tube(t[2]), t[0], t[1], ROOM_H - 0.14, 0.1, 1.2, 0.05)
	label("CLEAN SHEETS WON'T SAVE YOU", -47.9, HY0 + T + 0.05, 2.3, PI, Color(0.55, 0.02, 0.02), 40)
	blood_trail(-54.3, -39.6, -46.8, -37.7, 14, true)
	lamp("HotelLaundry", -54.5, -37.6, 2.6, Color(0.78, 0.95, 0.9), 2.0, 9.5, "flicker_lamp")
	_lz = 0.0


# --- Room floor -----------------------------------------------------------------------------------

## A wall lamp, its back at (x, y), facing `yaw`.
func _sconce(x: float, y: float, z: float, yaw: float, on := true) -> void:
	wall_lamp(X(x, y, z, yaw), on, 0.17)


## A flat half pillar on a wall, `h` tall, its back at (x, y).
func _pilaster(x: float, y: float, yaw: float, h: float) -> void:
	var f := X(x, y, 0.0, yaw)
	lbox(_furn, walnut(), f, Vector3(0, h * 0.5, -0.05), Vector3(0.36, h, 0.1))
	lbox(_furn, base_c(), f, Vector3(0, 0.15, -0.07), Vector3(0.44, 0.3, 0.14))
	for z in [0.34, h - 0.5]:
		lbox(_furn, gold(), f, Vector3(0, z, -0.06), Vector3(0.42, 0.05, 0.13))
	lbox(_furn, crown_c(), f, Vector3(0, h - 0.24, -0.08), Vector3(0.48, 0.46, 0.16))
	for e in [-0.09, 0.0, 0.09]:
		lbox(_furn, dark_wood(), f, Vector3(e, h * 0.5 - 0.05, -0.103), Vector3(0.035, h - 1.2, 0.01))


## A bench with a buttoned seat against a wall.
func _bench(x: float, y: float, yaw: float, w := 1.5) -> void:
	var f := X(x, y, 0.0, yaw)
	lbox(_furn, null, f, Vector3(0, 0.34, 0), Vector3(w + 0.03, 0.04, 0.45))
	padded_bench(f, w, 0.43, 0.48, velvet())
	_furn.solid(f.translated_local(Vector3(0, 0.25, 0)), Vector3(w, 0.5, 0.45))


## The wide hallways round the well: pillars and lamps along the walls, a medallion
## where they meet, benches in the corners.
func _gallery_dressing() -> void:
	var s := MID + T
	var n := HY1 - T
	var i := 0
	for x in [-60.0, -54.6, -50.4, -46.3, -43.6, -36.8]:
		_pilaster(x, s, 0.0, DECK_H)
		_sconce(x, s + 0.1, 1.95, 0.0, i != 2)
		i += 1
	for x in [-60.0, -57.2, -53.4, -46.8, -43.2]:
		_pilaster(x, n, PI, DECK_H)
		_sconce(x, n - 0.1, 1.95, PI, i != 7)
		i += 1
	# The medallion on the east landing, set in the carpet: the four suits' colours round a star.
	var c := Vector2(-44.1, -27.0)
	cyl(_items, gold(), c.x, c.y, 0.0, 1.75, 0.006, 40)
	cyl(_items, dark_marble(), c.x, c.y, 0.0, 1.68, 0.009, 40)
	cyl(_items, gold(), c.x, c.y, 0.0, 1.2, 0.011, 40)
	cyl(_items, M("HotelMedallion", Color(0.32, 0.03, 0.05), 0.4, 0.0, true), c.x, c.y, 0.0, 1.14, 0.013, 40)
	for k in 4:
		box(_items, gold() if k < 2 else marble(), c.x, c.y, 0.0, 0.16, 2.1 if k < 2 else 1.4, 0.015 + k * 0.001, k * PI * 0.5 if k < 2 else PI * 0.25 + k * PI * 0.5)
	_bench(-44.9, n - 0.3, 0.0)
	_bench(-52.0, s + 0.3, 0.0, 1.3)
	table(-56.45, n - 0.28, 0.9, 0.36, 0.8, walnut(), brass())
	cyl(_items, brass(), -56.45, n - 0.28, 0.8, 0.07, 0.3, 12, 0.03)


func _gallery() -> void:
	_lz = F3
	use("HotelGallery")
	_runner_x(-31.0, -59.8, -31.1, 2.2)
	_runner_x(-42.2, -59.8, -22.9, 2.2)
	_gallery_dressing()
	box(_furn, walnut(), R303[0] - T, R303[1] - T, 0.0, 0.14, 0.14, DECK_H)   # the corner of 303
	_number("301", -32.9, MID + T)
	_number("302", -40.4, MID + T)
	_number("SUITE", -49.6, MID + T)
	_number("SUITE", -56.4, MID + T)
	_number("303", -34.4, R303[1] - T, true)
	# Ice and drinks, against the east wall; the drinks machine still lit.
	box(_furn, steel(), -31.05, -30.5, 0.0, 0.75, 1.0, 1.7)
	box(_items, black(), -31.44, -30.5, 0.75, 0.02, 0.6, 0.5)
	label("ICE", -31.45, -30.5, 1.48, -PI * 0.5, Color(0.4, 0.75, 1.0), 72)
	box(_furn, M("HotelVending", Color(0.45, 0.04, 0.06), 0.35, 0.0, true), -31.05, -31.7, 0.0, 0.8, 1.05, 1.95)
	box(_items, M("HotelVendLit", Color(0.85, 0.95, 1.0), 0.3, 1.5), -31.46, -31.82, 0.75, 0.02, 0.7, 1.0)
	for i in 12:
		box(_items, M("Can%d" % (i % 3), [Color(0.7, 0.1, 0.1), Color(0.1, 0.3, 0.7), Color(0.75, 0.75, 0.7)][i % 3], 0.3), -31.48, -32.08 + (i % 4) * 0.17, 0.82 + (i / 4) * 0.3, 0.02, 0.07, 0.13)
	solid(-31.05, -31.1, 0.0, 0.8, 2.25, 1.95)
	# Housekeeping never finished: the cart, towels, a yellow sign.
	var f := X(-39.4, -26.55, 0.0, PI * 0.5 + 0.1)
	lbox(_furn, M("HotelCartGrey", Color(0.4, 0.42, 0.42), 0.6, 0.0, true), f, Vector3(0, 0.55, 0), Vector3(0.6, 0.9, 1.2))
	lbox(_furn, M("HotelCanvasBin", Color(0.25, 0.32, 0.4), 0.95, 0.0, true), f, Vector3(0, 0.6, 0.8), Vector3(0.55, 0.8, 0.4))
	for i in 4:
		lbox(_items, linen(), f, Vector3(-0.12 + (i % 2) * 0.26, 1.08, -0.35 + (i / 2) * 0.5), Vector3(0.24, 0.16 + 0.05 * i, 0.4))
	_furn.solid(f.translated_local(Vector3(0, 0.55, 0.2)), Vector3(0.65, 1.1, 1.65))
	for i in 5:
		box(_items, linen(), -39.2 + rng.randf_range(-1.2, 1.2), -27.6 + rng.randf_range(-0.6, 0.6), 0.0, 0.5, 0.35, 0.03, rng.randf() * TAU)
	var ws := M("HotelWetFloor", Color(0.9, 0.7, 0.05), 0.5)
	for e in [-1.0, 1.0]:
		_items.box(ws, X(-42.4, -28.6, 0.32, 0.6) * Transform3D(Basis(Vector3.RIGHT, e * -0.28), Vector3(0, 0, e * 0.1)), Vector3(0.3, 0.62, 0.02))
	# Room service, left outside the suite.
	box(_items, chrome(), -51.0, MID + 0.6, 0.0, 0.6, 0.4, 0.02, 0.15)
	plate(-51.15, MID + 0.6, 0.02)
	cyl(_items, chrome(), -50.85, MID + 0.62, 0.02, 0.13, 0.1, 14, 0.03)
	bottle_(-50.5, MID + 0.75, 0.0, 0, true)
	# Furniture: a console with a vase, a chair in the corner, paintings.
	table(-32.9, -26.35, 1.3, 0.4, 0.8, walnut(), brass())
	cyl(_items, ceramic(), -32.9, -26.35, 0.8, 0.07, 0.25, 12, 0.11)
	for i in 5:
		seg(_items, M("HotelDeadStem", Color(0.2, 0.15, 0.08), 0.9), Vector3(-32.9, -26.35, 1.0), Vector3(-32.9 + rng.randf_range(-0.25, 0.25), -26.4 + rng.randf_range(-0.05, 0.1), 1.45), 0.012, 0.012)
	chair(-59.6, -21.9, -2.3, velvet(), dark_wood())
	painting(-53.0, MID + T + 0.02, 2.0, 0.0, 1.5, 1.0, Color(0.5, 0.35, 0.2), 0.12)
	painting(-45.0, MID + T + 0.02, 2.0, 0.0, 1.2, 0.9, Color(0.3, 0.25, 0.45))
	painting(-49.0, HY1 - T - 0.02, 2.0, PI, 1.9, 1.2, Color(0.4, 0.2, 0.2))
	painting(-58.7, HY1 - T - 0.02, 2.0, PI, 1.4, 1.0, Color(0.25, 0.4, 0.4), -0.25)
	painting(HX0 + T + 0.02, -31.2, 2.1, -PI * 0.5, 2.2, 1.4, Color(0.55, 0.35, 0.2))
	for s in [[-37.4, -28.0, 0.7, 2, false], [-44.0 + 1.2, -26.7, 1.9, 0, true], [-58.8, -30.5, 0.3, 1, false]]:
		_suitcase(s[0], s[1], s[2], s[3], s[4])
	for y in [-32.0, -31.0]:
		handprint(-43.3 + (y + 32.0) * 0.4, MID + T + 0.03, 1.4, PI)
	pool(-36.0, -30.0, 0.5)
	blood_trail(-36.1, -30.2, -34.4, -33.6, 9, true)
	label("DON'T OPEN 303", -38.9, R303[1] - T - 0.04, 2.2, 0.0, Color(0.55, 0.02, 0.02), 64)
	litter(9, -43.0, -32.5, -32.0, -26.8)
	for p in [[-37.0, -29.5, true], [-57.9, -27.0, false]]:
		pendant(p[0], p[1], DECK_H, 2.85, gold(), p[2])
	lamp("HotelLanding", -37.0, -29.5, 2.7, Color(1.0, 0.77, 0.52), 3.0, 11.0)
	lamp("HotelGalleryW", -57.8, -27.0, 2.7, Color(1.0, 0.68, 0.44), 2.2, 9.5, "dying_lamp")
	lamp("HotelVending", -32.2, -31.8, 1.3, Color(0.8, 0.92, 1.0), 0.8, 4.0, "flicker_lamp")
	_lz = 0.0


## 301: someone tried to keep the window shut, then went through the wall.
func _room_301() -> void:
	_lz = F3
	use("Hotel301")
	var cover := M("HotelCover301", Color(0.12, 0.2, 0.3), 0.95, 0.0, true)
	_bed(-31.8, -36.4, PI * 0.5, 1.7, cover, true)
	_nightstand(-30.95, -35.1)
	_nightstand(-30.95, -37.7, false)
	_tv(-37.55, -35.4, -PI * 0.5)
	# The wardrobe that was against the window, pushed over.
	box(_furn, walnut(), -36.4, -41.3, 0.0, 1.1, 0.6, 2.05)
	box(_items, dark_wood(), -36.4, -40.98, 0.1, 0.04, 0.03, 1.85)
	solid(-36.4, -41.3, 0.0, 1.1, 0.6, 2.05)
	table(-31.6, -41.2, 1.4, 0.55, 0.76, walnut(), dark_wood())
	papers(-31.6, -41.2, 0.76, 4)
	cup(-31.2, -41.1, 0.76)
	chair(-31.7, -40.4, 2.9, velvet(), dark_wood(), true)
	_curtains(-34.25, HY0 + T)
	_leaf(-35.05, MID - T - 0.1, PI * 0.5 + 0.12, 1.35)
	_wall_hole()
	painting(-30.67, -36.4, 1.95, PI * 0.5, 1.2, 0.7, Color(0.4, 0.45, 0.5), 0.15)
	label("THEY CLIMB", -32.2, MID - T - 0.05, 2.4, 0.0, Color(0.55, 0.02, 0.02), 60)
	blood_trail(-32.8, -36.6, -37.0, -38.6, 9, true)
	litter(6, -37.0, -41.0, -32.0, -34.0)
	lamp("Hotel301", -32.6, -35.6, 1.7, Color(1.0, 0.7, 0.4), 1.7, 8.0)
	_lz = 0.0


## Smashed through between 301 and 302: studs, broken plaster, rubble.
func _wall_hole() -> void:
	var plaster := M("HotelPlaster", Color(0.4, 0.37, 0.31), 0.95, 0.0, true)
	for e in [[-39.7, 1.0], [-37.6, -1.0]]:
		for i in 7:
			var d := rng.randf_range(0.04, 0.2)
			box(_items, plaster, R302_X, e[0] + e[1] * d * 0.5, i * 0.33, T * 2.0 + 0.05, d, 0.34)
	for i in 6:
		var d := rng.randf_range(0.05, 0.22)
		box(_items, plaster, R302_X, -39.52 + i * 0.35, 2.3 - d, T * 2.0 + 0.05, 0.36, d)
	for i in 16:
		box(_items, plaster if i % 3 else wood(), R302_X + rng.randf_range(-1.1, 1.1), -38.65 + rng.randf_range(-0.9, 0.9), 0.0, rng.randf_range(0.08, 0.35), rng.randf_range(0.06, 0.25), rng.randf_range(0.03, 0.09), rng.randf() * TAU)


## 302: the television is still on, the bath has run over.
func _room_302() -> void:
	_lz = F3
	use("Hotel302")
	_bed(-39.3, -35.2, PI * 0.5, 1.7, M("HotelCover302", Color(0.3, 0.1, 0.08), 0.95, 0.0, true))
	_nightstand(-38.45, -36.5, false)
	_tv(-45.05, -37.7, -PI * 0.5, true)
	_boarded(-39.9, HY0 + T, 0.75, 0.0)
	table(-39.9, -41.35, 1.3, 0.5, 0.74, walnut(), dark_wood())
	bottle_(-39.6, -41.35, 0.74, 1)
	bottle_(-40.2, -41.3, 0.74, 2, true)
	chair(-41.2, -40.9, 0.6, velvet(), dark_wood())
	chair(-43.0, -37.7, PI * 0.5, velvet(), dark_wood())      # pulled up to the television
	_leaf(-42.55, MID - T - 0.1, PI * 0.5 + 0.12, 1.35)
	# The bathroom.
	box(_items, M("HotelBathFloor", Color(0.55, 0.57, 0.54), 0.3, 0.0, true), -43.95, -40.5, 0.0, 2.8, 2.7, 0.012)
	box(_furn, ceramic(), -44.9, -40.9, 0.0, 0.85, 1.8, 0.55)
	box(_items, blood(), -44.9, -40.9, 0.545, 0.65, 1.55, 0.012)
	solid(-44.9, -40.9, 0.0, 0.85, 1.8, 0.55)
	puddle(_items, X(-43.7, -40.4, 0.012), 1.2)
	box(_furn, ceramic(), -43.6, -39.45, 0.75, 0.6, 0.45, 0.16)
	cyl(_furn, ceramic(), -43.6, -39.45, 0.0, 0.08, 0.75, 10)
	box(_items, M("HotelMirror", Color(0.25, 0.27, 0.28), 0.05), -43.6, -39.18, 1.3, 0.7, 0.02, 0.9)
	box(_items, crack(), -43.6, -39.195, 1.7, 0.6, 0.006, 0.012)
	cyl(_furn, ceramic(), -43.3, -41.4, 0.0, 0.17, 0.4, 14, 0.2)
	box(_furn, ceramic(), -43.3, -41.7, 0.4, 0.42, 0.18, 0.38)
	solid(-43.3, -41.5, 0.0, 0.42, 0.6, 0.6)
	handprint(-42.2, -39.3, 1.2, -PI * 0.5)
	label("ROOM SERVICE NEVER CAME", -39.6, HY0 + T + 0.05, 2.85, PI, Color(0.55, 0.02, 0.02), 34)
	litter(6, -42.0, -41.0, -39.0, -36.5)
	lamp("Hotel302TV", -43.9, -37.6, 1.2, Color(0.55, 0.8, 0.95), 1.7, 7.5, "flicker_lamp")
	_lz = 0.0


## 303, which someone wrote not to open. The alarm's red light is all there is.
func _room_303() -> void:
	_lz = F3
	use("Hotel303")
	var cover := M("HotelCover303", Color(0.18, 0.2, 0.12), 0.95, 0.0, true)
	_bed(-32.4, -22.35, PI, 1.2, cover, true)
	_bed(-34.9, -22.35, PI, 1.2, cover)
	_nightstand(-33.65, -21.5, false)
	_tv(-32.4, -25.4, 0.0)
	box(_furn, walnut(), -38.2, -21.5, 0.0, 1.3, 0.6, 2.05)
	solid(-38.2, -21.5, 0.0, 1.3, 0.6, 2.05)
	# Days counted on the wall, then no more.
	var w := HY1 - T - 0.03
	for i in 23:
		if i % 5 == 4:
			_items.box(black(), X(-40.35 + (i / 5) * 0.32 + 0.09, w, 1.55, PI) * Transform3D(Basis(Vector3.BACK, 1.0), Vector3.ZERO), Vector3(0.012, 0.36, 0.006))
		else:
			box(_items, black(), -40.35 + (i / 5) * 0.32 + (i % 5) * 0.06, w, 1.43, 0.012, 0.006, 0.24)
	chair(-39.6, -25.0, 0.4, velvet(), dark_wood(), true)
	_leaf(-36.55, R303[1] + T + 0.1, PI * 0.5 - 0.12, 1.35)
	pool(-37.2, -23.7, 0.8)
	pool(-36.4, -24.4, 0.45)
	blood_trail(-37.0, -23.8, -41.0, -23.4, 10, true)
	for y in [-25.0, -24.6, -22.3, -21.9]:
		handprint(R303[0] + T + 0.03, y, rng.randf_range(0.8, 1.6), -PI * 0.5)
	_boarded(-36.7, HY1 - T, 0.9, PI, 0.9, 1.6)
	litter(6, -40.8, -25.4, -33.5, -23.4)
	box(_items, M("HotelAlarm", Color(1.0, 0.1, 0.06), 0.3, 3.0), -36.0, -23.6, ROOM_H - 0.08, 0.16, 0.16, 0.08)
	lamp("Hotel303", -36.0, -23.6, 2.7, Color(1.0, 0.12, 0.07), 1.9, 8.0, "alarm_lamp")
	_lz = 0.0


## The high roller suite: a round bed, a tub in the corner, a card game nobody
## finished.
func _suite() -> void:
	_lz = F3
	use("HotelSuite")
	# The bed on a step, a gold shell of a headboard.
	var bx := -58.7
	var by := -36.6
	cyl(_furn, dark_marble(), bx, by, 0.0, 1.5, 0.1, 32)
	cyl(_furn, M("OvPanelLounge", Color(0.17, 0.028, 0.048), 0.9, 0.0, true), bx, by, 0.1, 1.2, 0.3, 32)
	cyl(_items, null, bx + 0.12, by - 0.1, 0.58, 1.12, 0.03, 32)
	cyl(_furn, null, bx, by, 0.4, 1.17, 0.18, 32)
	_furn.lathe(linen(), X(bx, by, 0.0), [Vector2(1.13, 0.39), Vector2(1.18, 0.42), Vector2(1.19, 0.49), Vector2(1.17, 0.55), Vector2(1.08, 0.585), Vector2(0.6, 0.578), Vector2(0, 0.57)], 40)
	var pipe: Array = []
	for i in 40:
		pipe.append(P(bx + cos(TAU * i / 40.0) * 1.185, by + sin(TAU * i / 40.0) * 1.185, 0.545))
	_furn.tube(piping(linen()), pipe, 0.008, 5, true)
	_round_cover(X(bx + 0.12, by - 0.1, 0.0), 1.13)
	for i in 7:
		var a := -0.9 + i * 0.3
		_furn.box(gold(), X(HX0 + T + 0.08, by + a, 0.0) * Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3(0, 0.5 + 0.35 * (1.3 - absf(a)), 0)), Vector3(0.1, 1.0 + 0.7 * (1.3 - absf(a)), 0.27))
	for i in 4:
		var pm: Material = linen() if i % 2 else M("SuiteCushionVelvet", Color(0.36, 0.24, 0.09), 0.9, 0.0, true)
		_items.cushion(pm, X(bx - 0.65, by - 0.6 + i * 0.4, 0.67, rng.randf_range(-0.3, 0.3)) * Transform3D(Basis(Vector3.BACK, -0.25), Vector3.ZERO), Vector3(0.34, 0.15, 0.44), piping(pm), 0.02, 4)
	solid(bx, by, 0.0, 2.3, 2.3, 0.58)
	for i in 26:      # last night's winnings
		box(_items, M("OvBill", Color(0.45, 0.6, 0.42), 0.9), bx + rng.randf_range(-0.9, 2.2), by + rng.randf_range(-0.9, 0.9), 0.615 if i < 12 else 0.105, 0.16, 0.07, 0.003, rng.randf() * TAU)
	# The tub.
	var tx := -58.7
	var ty := -40.25
	ring(_furn, marble(), tx, ty, 0.0, 1.2, 1.2, 28, 0.3, 0.6)
	cyl(_items, dark_marble(), tx, ty, 0.0, 1.1, 0.48, 28)
	water(_items, X(tx, ty, 0.5), 1.08, Color(0.16, 0.022, 0.022), WATER_PLAIN)
	ring(_items, gold(), tx, ty, 0.6, 1.2, 1.2, 28, 0.08, 0.02)
	box(_items, gold(), tx - 1.2, ty, 0.6, 0.1, 0.1, 0.25)
	box(_items, gold(), tx - 1.08, ty, 0.82, 0.3, 0.06, 0.05)
	solid(tx, ty, 0.0, 2.5, 2.5, 0.6)
	cyl(_items, chrome(), tx + 0.9, ty + 0.85, 0.62, 0.1, 0.2, 12, 0.13)
	bottle_(tx + 0.92, ty + 0.87, 0.66, 0)
	for i in 4:
		cyl(_items, M("LanternGlow", Color(1.0, 0.75, 0.4), 0.3, 3.0) if i != 2 else ceramic(), tx + cos(-0.9 + i * 0.35) * 1.2, ty + sin(-0.9 + i * 0.35) * 1.2, 0.62, 0.035, 0.12, 8)
	# Sitting room.
	_sofa(-50.4, -35.9, 0.0, 3.0, PI)
	ring(_furn, gold(), -50.4, -38.4, 0.7, 0.85, 0.85, 24, 0.08, 0.06)
	cyl(_furn, M("PokerFeltHotel", Color(0.05, 0.3, 0.14), 1.0), -50.4, -38.4, 0.7, 0.84, 0.05, 24)
	cyl(_furn, walnut(), -50.4, -38.4, 0.0, 0.3, 0.7, 14, 0.12)
	solid(-50.4, -38.4, 0.0, 1.5, 1.5, 0.76)
	for i in 9:
		chips_(-50.4 + rng.randf_range(-0.5, 0.5), -38.4 + rng.randf_range(-0.5, 0.5), 0.75, rng.randi_range(3, 14), rng.randi() % 6)
	cards(-50.6, -38.7, 0.755, 0.2, 5)
	cards(-50.1, -38.1, 0.755, 2.9, 2)
	glass_(-49.9, -38.6, 0.75)
	chair(-49.3, -39.2, 0.95, velvet(), gold())
	chair(-51.7, -38.9, -1.2, velvet(), gold(), true)
	# A minibar between the doors, raided.
	box(_furn, walnut(), -53.2, -33.5, 0.0, 2.0, 0.55, 1.0)
	box(_furn, marble(), -53.2, -33.5, 1.0, 2.1, 0.62, 0.05)
	solid(-53.2, -33.5, 0.0, 2.0, 0.55, 1.05)
	for i in 8:
		bottle_(-54.0 + i * 0.22, -33.5 + rng.randf_range(-0.12, 0.12), 1.05, i, i in [2, 6])
	for i in 14:
		box(_items, glass(), -53.0 + rng.randf_range(-0.9, 0.9), -34.4 + rng.randf_range(-0.4, 0.4), 0.0, 0.06, 0.04, 0.006, rng.randf() * TAU)
	painting(-53.2, MID - T - 0.02, 2.1, 0.0 + PI, 1.6, 0.9, Color(0.6, 0.4, 0.2), 0.08)
	_curtains(-53.0, HY0 + T)
	box(_items, M("HotelRug", Color(0.35, 0.05, 0.08), 0.95, 0.0, true), -50.4, -38.0, 0.0, 4.4, 3.6, 0.01, 0.06)
	box(_items, M("HotelRugIn", Color(0.12, 0.05, 0.12), 0.95, 0.0, true), -50.4, -38.0, 0.002, 3.8, 3.0, 0.01, 0.06)
	chandelier(-50.4, -38.4, ROOM_H, 0.55, 0.7)
	_leaf(-58.75, MID - T - 0.1, PI * 0.5 + 0.12, 1.4)
	_leaf(-49.05, MID - T - 0.1, PI * 0.5 + 0.12, 1.55)
	pool(-55.0, -39.4, 0.45)
	blood_trail(-53.2, -41.0, -57.2, -39.4, 9, true)
	litter(5, -56.0, -41.0, -48.0, -34.0)
	lamp("HotelSuite", -50.4, -38.2, 2.7, Color(1.0, 0.78, 0.54), 2.8, 10.0)
	lamp("HotelSuiteBed", -57.6, -38.2, 2.4, Color(1.0, 0.40, 0.42), 2.3, 8.5, "flicker_lamp")
	_lz = 0.0


# --- Outside ----------------------------------------------------------------------------------------

## The front, seen from the garage decks and the street: the sign, the boarded
## entrance under its canopy, dark windows with one or two still lit.
func _front() -> void:
	_lz = 0.0
	use("HotelFront")
	box(_items, M("Pavement", Color(0.4, 0.4, 0.38), 0.9, 0.0, true), -45.5, -45.5, -0.06, 31.0, 6.0, 0.1)
	# Bands of stone at each floor.
	for z in [F2 - 0.15, F3 - 0.15]:
		box(_items, crown_c(), -45.5, HY0 - 0.22, z, 30.6, 0.16, 0.3)
		box(_items, crown_c(), HX1 + 0.22, -35.35, z, 0.16, 13.4, 0.3)
		box(_items, crown_c(), HX0 - 0.22, -31.5, z, 0.16, 21.3, 0.3)
	# Windows, off the ones zombies use.
	for x in [-57.5, -53.5, -37.5, -33.5]:
		_boarded(x, HY0 - T, 1.0, PI, 1.8, 2.2)
	for x in [-57.5, -53.0, -48.8, -43.5, -33.5]:
		_boarded(x, HY0 - T, F2 + 0.7, PI, 1.5, 2.0, is_equal_approx(x, -43.5))
	for x in [-57.8, -48.0, -43.5, -39.9]:
		_boarded(x, HY0 - T, F3 + 0.7, PI, 1.5, 2.0, is_equal_approx(x, -48.0))
	for y in [-40.0, -31.5]:
		for z in [1.0, F2 + 0.7, F3 + 0.7]:
			_boarded(HX1 + T, y, z, -PI * 0.5, 1.5, 2.0, z > F3 and y > -35.0)
	# The entrance: chained, boarded, a canopy with dying bulbs.
	var gold_m := gold()
	_boarded(-45.5, HY0 - T, 0.1, PI, 3.4, 2.7)
	box(_furn, M("HotelCanopy", Color(0.3, 0.04, 0.05), 0.6, 0.0, true), -45.5, HY0 - 1.5, 3.1, 7.0, 2.7, 0.45)
	box(_furn, gold_m, -45.5, HY0 - 2.86, 3.08, 7.1, 0.06, 0.08)
	box(_furn, gold_m, -45.5, HY0 - 2.86, 3.5, 7.1, 0.06, 0.08)
	for i in 18:
		box(_items, bulb(rng.randf() > 0.4), -48.8 + i * 0.39, HY0 - 2.88, 3.02, 0.07, 0.07, 0.07)
	for e in [-3.2, 3.2]:
		cyl(_furn, brass(), -45.5 + e, HY0 - 2.6, 0.0, 0.06, 3.1, 10)
	label("CASINO HOTEL", -45.5, HY0 - 2.92, 3.33, 0.0, Color(1.0, 0.85, 0.5), 84)
	label("NO VACANCY", -45.5, HY0 - 0.45, 2.45, 0.0, Color(1.0, 0.15, 0.1), 72)
	# The tall sign on the corner facing the garage, its T gone out.
	var sx := HX1 + 0.9
	var sy := -36.0
	box(_furn, M("HotelSignBack", Color(0.1, 0.03, 0.04), 0.5, 0.0, true), sx, sy, 4.6, 0.3, 1.5, 7.4)
	for z in [5.4, 11.0]:
		box(_furn, steel(), HX1 + 0.45, sy, z, 0.7, 0.12, 0.12)
	for i in 5:
		var on := i != 2
		var letter: String = ["H", "O", "T", "E", "L"][i]
		for s in [[0.17, PI * 0.5], [-0.17, -PI * 0.5]]:
			label(letter, sx + s[0], sy, 11.1 - i * 1.4, s[1], Color(1.0, 0.3, 0.35) if on else Color(0.2, 0.07, 0.07), 330)
	for e in [-0.76, 0.76]:
		box(_items, M("OvNeonGold", Color(1.0, 0.7, 0.25), 0.2, 3.0), sx, sy + e, 4.6, 0.32, 0.04, 7.4)
	lamp("HotelSign", sx + 1.2, sy, 7.6, Color(1.0, 0.35, 0.3), 2.0, 10.0, "flicker_lamp")
	lamp("HotelCanopy", -45.5, HY0 - 1.6, 2.8, Color(1.0, 0.7, 0.4), 1.5, 8.0, "dying_lamp")


# --- Zombies ------------------------------------------------------------------------------------------

## The windows they come in by: a frame with the boards torn off, a pane only
## the player bumps into, a scaffold outside and the spawn (as on the decks).
## `kit`: which meshes they go into; a pass may not reuse another's, or it overwrites them.
func _hotel_spawns(list := HOTEL_SPAWNS, first := 1, kit := "HotelFront") -> void:
	for i in list.size():
		var s: Array = list[i]
		var c := Vector2(s[0], s[1])
		var n: Vector2 = s[2]
		var f: float = s[3]
		use(kit)
		_climb_window("HotelPane%d" % (i + first - 1), c, n, f)
		_climb_scaffold("HotelScaffold%d" % (i + first - 1), c, n, f)
		_climb_spawn("Hotel%d" % (i + first), c, n, f)


## The window itself, in an opening already in the wall: `c` on the wall line, `n`
## pointing out, `f` the floor.
func _climb_window(pane_name: String, c: Vector2, n: Vector2, f: float) -> void:
	var along := Vector2(-n.y, n.x)
	var half := Vector2(absf(along.x) * 0.8 + absf(n.x) * T, absf(along.y) * 0.8 + absf(n.y) * T)
	pane(pane_name, c.x - half.x, c.y - half.y, f + SILL, c.x + half.x, c.y + half.y, f + WINDOW_HEAD)
	_lz = f
	for side in [-1.0, 1.0]:
		var fc: Vector2 = c + n * float(side) * (T + 0.03)
		var fr := X(fc.x, fc.y, 0.0, face(fc.x, fc.y, fc.x + n.x, fc.y + n.y))
		for e in [-1.0, 1.0]:
			lbox(_items, dark_wood(), fr, Vector3(e * 0.84, (SILL + WINDOW_HEAD) * 0.5, 0), Vector3(0.09, WINDOW_HEAD - SILL + 0.18, 0.06))
		for z in [SILL - 0.04, WINDOW_HEAD + 0.04]:
			lbox(_items, dark_wood(), fr, Vector3(0, z, 0), Vector3(1.77, 0.09, 0.06))
	var of := c + n * (T + 0.09)
	var bf := X(of.x, of.y, 0.0, face(of.x, of.y, of.x + n.x, of.y + n.y))
	_items.box(plank(), bf * Transform3D(Basis(Vector3.BACK, 0.12), Vector3(0, 2.5, 0)), Vector3(2.0, 0.2, 0.035))
	_items.box(plank(), bf * Transform3D(Basis(Vector3.BACK, 1.15), Vector3(-0.85, 1.6, 0)), Vector3(1.0, 0.2, 0.035))
	var inside := c - n * (T + 0.7)
	for j in 7:
		box(_items, glass() if j < 5 else plank(), inside.x + rng.randf_range(-0.6, 0.6), inside.y + rng.randf_range(-0.4, 0.4), 0.0, 0.07 if j < 5 else 0.5, 0.05 if j < 5 else 0.16, 0.012, rng.randf() * TAU)
	handprint(c.x - n.x * (T + 0.04) + along.x * 0.3, c.y - n.y * (T + 0.04) + along.y * 0.3, 0.5, face(c.x, c.y, c.x - n.x, c.y - n.y))
	_lz = 0.0


## The scaffold outside it, down to the street.
func _climb_scaffold(deck_name: String, c: Vector2, n: Vector2, f: float) -> void:
	var plank_m := M("Scaffold", Color(0.45, 0.33, 0.18), 0.8, 0.0, true)
	var pipe := M("ScaffoldPipe", Color(0.55, 0.56, 0.58), 0.4)
	var along := Vector2(-n.y, n.x)
	var lc := c + n * 1.25
	var ext := Vector2(absf(n.x) * 1.1 + absf(along.x) * 1.3, absf(n.y) * 1.1 + absf(along.y) * 1.3)
	gbox(deck_name, lc.x - ext.x, lc.y - ext.y, f - 0.3, lc.x + ext.x, lc.y + ext.y, f, plank_m)
	for e in [-1.25, 1.25]:
		for o in [0.25, 2.25]:
			var p := c + along * float(e) + n * float(o)
			seg(_items, pipe, Vector3(p.x, p.y, -0.07), Vector3(p.x, p.y, f + 1.1), 0.06, 0.06)
	for o in [0.25, 2.25]:
		for z in [f * 0.33, f * 0.66]:
			var p0 := c + along * -1.25 + n * float(o)
			var p1 := c + along * 1.25 + n * float(o)
			seg(_items, pipe, Vector3(p0.x, p0.y, z), Vector3(p1.x, p1.y, z), 0.05, 0.05)


## The spawn outside it: RoundManager stands a zombie there and it climbs in.
func _climb_spawn(marker_name: String, c: Vector2, n: Vector2, f: float) -> void:
	var m := Marker3D.new()
	m.name = marker_name
	var out := c + n * 1.3
	var land := c - n * 1.1
	m.position = b._p(out.x, out.y, f)
	m.set_meta("window_inside", b._p(land.x, land.y, f))
	m.set_meta("window_sill", SILL)
	b._add(b._root.get_node("ZombieSpawns"), m)


func _drape(m: Material, f: Transform3D, w: float, top: float, z0: float, z1: float) -> void:
	var rows: Array = []
	var h := w * 0.5 + 0.015
	for r in 15:
		var v := r / 14.0
		var row: Array = []
		for c in 25:
			var u := c / 24.0
			# Along the cloth's own width: 0.22 hangs on the left, 0.42 on the right.
			var s := lerpf(-h - 0.22, h + 0.42, u)
			var fold := 0.010 * sin(u * 15.0 + v * 7.0) + 0.007 * sin(v * 23.0 - u * 9.0)
			var z := lerpf(z0, z1 + 0.10 * sin(u * 5.0) + 0.05 * sin(u * 17.0), v)
			var over := absf(s) - h
			var p: Vector3
			if over <= 0.0:
				p = Vector3(s, top + 0.012 + fold * 0.6 - 0.018 * smoothstep(-0.12, 0.0, over), z)
			else:
				var flare := 0.02 + 0.03 * over + 0.016 * sin(z * 21.0 + 1.0) * smoothstep(0.0, 0.2, over)
				p = Vector3(signf(s) * (h + flare), top - 0.006 - over - 0.02 * sin(z * 3.0) * over, z)
			row.append(f * p)
		rows.append(row)
	_items.sheet(rows)
	_items.flush(m, f * Vector3(0, 0.0, -0.3), true)


func _round_cover(f: Transform3D, r: float) -> void:
	var rows: Array = []
	for i in 9:
		var row: Array = []
		var t := i / 8.0
		for c in 49:
			var a := TAU * (c % 48) / 48.0
			var hang := 0.10 + 0.13 * maxf(0.0, sin(a * 1.0 + 0.6)) + 0.03 * sin(a * 9.0)
			var fold := sin(a * 14.0) * 0.022 + sin(a * 5.0 + 1.0) * 0.015
			var d := (r + hang) * t
			if d <= r:
				row.append(f * Vector3(cos(a) * d, 0.592 + 0.006 * sin(d * 19.0 + a * 3.0) * t - 0.02 * smoothstep(r - 0.12, r, d), sin(a) * d))
			else:
				row.append(f * Vector3(cos(a) * (r + 0.03 + fold), 0.572 - (d - r), sin(a) * (r + 0.03 + fold)))
		rows.append(row)
	_items.sheet(rows)
	_items.flush(velvet(), f * Vector3(0, 0.1, 0), true)
