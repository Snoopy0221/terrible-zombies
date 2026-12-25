extends SceneTree
## Builds scenes/casino.tscn: the casino zombies map, from the Blender blockout
## (Documents/Terrible Zombies Weapons/Casino Map/casino_blockout.py).
##   godot --headless --path . --script res://scripts/dev/build_casino_map.gd
##
## Layout numbers are the blockout's: metres, x east, y NORTH, z up. Godot is
## x east, y up, -z north, so (x, y, z) -> Vector3(x, z, -y).
##
## Rooms: Parking garage (player start) -> Lobby -> Main casino floor -> stairs
## -> High rollers lounge (raised 3 m) -> the vault (Pack-a-Punch). Lobby west: Buffet & kitchen. Lobby
## east: Security & back offices. Main floor west: Slot hall. East: Blackjack
## & poker pit. Service corridors join the buffet and kitchen to the slot hall,
## and security and the offices to the pit. Doorways are open for now; gold
## floor strips mark where buyable doors go.
##
## Expanded 1.5x (K) from the blockout: every room, doorway and flight of stairs is K
## times bigger across, walls are 4 m tall. Furniture keeps its size: each
## group (a table and its chairs and chips, a bar and its stools...) moves out
## to K times where it stood, as one piece (see _g), so the rooms get more
## floor between things but every arrangement is the original one.
##
## Then the rooms move apart (SHIFT) and hallways join them (casino_hallways.gd).
## Everything in a room, doorways included, is still written in the "plan": the
## map as it was with the rooms wall to wall (ROOMS). _in(room) picks whose shift
## applies to what follows. World position = plan position + SHIFT[room].

const OUT := "res://scenes/casino.tscn"
const K := 1.5            ## layout scale from the blockout
const WALL_H := 4.0
const WALL_T := 0.3
const LOUNGE_Z := 3.0
const LAMP_LIFT := 0.3    ## lamps hang this much higher than in the 3 m blockout: just under the beams
const LAMP_POWER := 5.0   ## every room lamp, brighter or dimmer together
const BOUNCE := 0.5       ## see _lamps
## Lamps fade slowly over the room and don't burn out what's right beside them.
const LAMP_FADE := 0.85
const LAMP_EVEN := 0.72
const LAMP_FOG := 0.25    ## how much the lamps light the fog round them: warm pools in the dark
const PLAYER_START := Vector2(0.0, -32.25)   # x, y (already scaled)
const WINDOW_W := 1.6     ## m wide
const WINDOW_SILL := 0.7  ## m from the floor to the sill
const WINDOW_TOP := 2.7   ## m from the floor to the top of the opening
## Zombie windows (centre x, y on the wall line; outward normal), from the
## spots marked in game with F8 (scaled with the walls). Zombies spawn outside
## and climb in.
const WINDOWS := [
	[24.0, -31.43, Vector2(1, 0)],     # garage east wall
	[-24.0, -32.07, Vector2(-1, 0)],   # garage west wall
	[4.76, -42.0, Vector2(0, -1)],     # garage south wall, right of the valet booth
	[-15.93, -42.0, Vector2(0, -1)],   # garage south wall, between the cars
]
## The same in the casino's rooms (casino_windows.gd): room, centre x, y on the plan;
## outward normal. Where the walls are papered each sits in the middle of a panel, on a
## stretch with nothing hanging or standing. Outside each is the dark between the buildings.
const ROOM_WINDOWS := [
	["Lobby", -4.69, -21.0, Vector2(0, -1)],     # south, by the way in from the garage
	["Buffet", -22.5, -21.0, Vector2(0, -1)],
	["Kitchen", -45.0, -2.7, Vector2(-1, 0)],
	["Security", 14.6, 0.0, Vector2(0, 1)],
	["Offices", 45.0, -5.2, Vector2(1, 0)],
	["Slots", -45.0, 1.5, Vector2(-1, 0)], ["Slots", -33.19, 30.0, Vector2(0, 1)],
	["Main", -18.0, 7.5, Vector2(-1, 0)], ["Main", 18.0, 21.56, Vector2(1, 0)],
	["Pit", 40.33, 0.0, Vector2(0, -1)], ["Pit", 26.44, 30.0, Vector2(0, 1)],
	["Lounge", -15.0, 34.5, Vector2(-1, 0)], ["Lounge", 15.0, 46.5, Vector2(1, 0)],
]

## The rooms on the plan: x0, y0, x1, y1 (scaled wall lines).
const ROOMS := {
	"Garage": [-24.0, -42.0, 24.0, -21.0], "Lobby": [-12.0, -21.0, 12.0, 0.0],
	"Buffet": [-30.0, -21.0, -12.0, 0.0], "Kitchen": [-45.0, -21.0, -30.0, 0.0],
	"Security": [12.0, -21.0, 30.0, 0.0], "Offices": [30.0, -21.0, 45.0, 0.0],
	"Slots": [-45.0, 0.0, -18.0, 30.0], "Main": [-18.0, 0.0, 18.0, 30.0],
	"Pit": [18.0, 0.0, 45.0, 30.0], "Lounge": [-15.0, 30.0, 15.0, 54.0],
}
## How far each room stands from its place on the plan (x east, y north): the
## gaps are the hallways' lengths. A room that isn't listed doesn't move.
const SHIFT := {
	"Lobby": Vector2(0, 8), "Main": Vector2(0, 17), "MainFloor": Vector2(0, 17),
	"Lounge": Vector2(0, 17), "Vault": Vector2(0, 17),
	"Buffet": Vector2(-7, 8), "Kitchen": Vector2(-11, 8),
	"Security": Vector2(7, 8), "Offices": Vector2(11, 8),
	"Slots": Vector2(-9, 17), "Pit": Vector2(8, 17),
}
## Doorways, on the plan: room, centre x, y; the wall runs along x?; opening
## width; frame ("marble", "open": marble without a header, "staff": steel);
## neon sign read from inside the room (where it leads), from the hall (the room).
const DOORS := [
	["Garage", 0.0, -21.0, true, 4.5, "marble", "LOBBY", "PARKING"],
	["Lobby", 0.0, -21.0, true, 4.5, "marble", "PARKING", "LOBBY"],
	["Lobby", 0.0, 0.0, true, 6.0, "marble", "CASINO", "LOBBY"],
	["Lobby", -12.0, -9.75, false, 4.0, "marble", "BUFFET", "LOBBY"],
	["Lobby", 12.0, -9.75, false, 3.6, "marble", "SECURITY", ""],
	["Main", 0.0, 0.0, true, 6.0, "marble", "LOBBY", "CASINO"],
	["Main", -18.0, 14.25, false, 4.5, "marble", "SLOTS", "CASINO"],
	["Main", 18.0, 14.25, false, 4.5, "marble", "BLACKJACK", "CASINO"],
	["Main", 0.0, 30.0, true, 9.0, "open", "", ""],
	["Slots", -18.0, 14.25, false, 4.5, "marble", "CASINO", "SLOTS"],
	["Slots", -30.75, 0.0, true, 3.6, "marble", "BUFFET", "SLOTS"],
	["Pit", 18.0, 14.25, false, 4.5, "marble", "CASINO", "BLACKJACK"],
	["Pit", 30.75, 0.0, true, 3.6, "marble", "SECURITY", "BLACKJACK"],
	["Buffet", -12.0, -9.75, false, 4.0, "marble", "LOBBY", "BUFFET"],
	["Buffet", -27.5, 0.0, true, 3.2, "marble", "SLOTS", "BUFFET"],
	["Buffet", -30.0, -5.25, false, 3.0, "staff", "KITCHEN", "BUFFET"],
	["Kitchen", -30.0, -5.25, false, 3.0, "staff", "BUFFET", "KITCHEN"],
	["Kitchen", -32.1, 0.0, true, 2.6, "staff", "SLOTS", "KITCHEN"],
	["Security", 12.0, -9.75, false, 3.6, "marble", "LOBBY", "SECURITY"],
	["Security", 27.5, 0.0, true, 3.0, "staff", "BLACKJACK", "SECURITY"],
	["Security", 30.0, -5.25, false, 3.0, "staff", "OFFICES", "SECURITY"],
	["Offices", 30.0, -5.25, false, 3.0, "staff", "SECURITY", "OFFICES"],
	["Offices", 32.1, 0.0, true, 2.6, "staff", "BLACKJACK", "OFFICES"],
]
const SIGN_COLORS := {
	"LOBBY": Color(0.9, 0.9, 0.9), "PARKING": Color(0.9, 0.9, 0.9), "CASINO": Color(1.0, 0.42, 0.36),
	"BUFFET": Color(1.0, 0.7, 0.3), "KITCHEN": Color(0.85, 0.95, 1.0), "SECURITY": Color(0.4, 1.0, 0.5),
	"OFFICES": Color(0.4, 1.0, 0.5), "SLOTS": Color(1.0, 0.3, 0.8), "BLACKJACK": Color(0.3, 1.0, 0.6),
}

const OCCLUDER_GAP := 0.02   ## m: how much smaller the walls are for hiding things than for drawing

var _root: Node3D
var _nav: NavigationRegion3D
var to_walk := {}          ## MeshInstance3D of the dressing -> the plain mesh the navmesh is baked round
var _geo: CSGCombiner3D
var _decor: Node3D
var seats: Array[Vector3] = []   # chairs and stools left standing, where they stand on the floor (casino_corpses.gd)
var _mats := {}
var _grime: Texture2D
var _props: Node3D   # partner props (slot machines, tables, the mystery box), carved into the navmesh
var _shift := Vector2.ZERO   # see _g
var _off := Vector2.ZERO     # see _in
var wall_room := {}          # wall box -> the room it belongs to (casino_overhaul.gd trims it)


func _initialize() -> void:
	_run()


func _run() -> void:
	_grime = load("res://resources/materials/grime_noise.tres")
	_root = Node3D.new()
	_root.name = "Casino"
	_nav = NavigationRegion3D.new()
	_nav.name = "NavigationRegion3D"
	var nm := NavigationMesh.new()
	nm.cell_size = 0.1
	nm.cell_height = 0.1
	nm.agent_height = 1.8
	nm.agent_radius = 0.35
	nm.agent_max_climb = 0.3
	_nav.navigation_mesh = nm
	_add(_root, _nav)
	_geo = CSGCombiner3D.new()
	_geo.name = "Geometry"
	_geo.use_collision = true
	_add(_nav, _geo)
	_props = Node3D.new()
	_props.name = "Props"
	_add(_nav, _props)
	_decor = Node3D.new()
	_decor.name = "Decor"
	_add(_root, _decor)

	_floors()
	_walls()
	_lounge_stairs()
	for r in [["Garage", _garage], ["Lobby", _lobby], ["Main", _main_floor], ["Slots", _slot_hall], ["Pit", _pit],
			["Buffet", _buffet], ["Security", _security], ["Lounge", _lounge]]:
		_in(r[0])
		(r[1] as Callable).call()
	_in("Garage")
	load("res://scripts/dev/casino_machines.gd").new(self).build()   # the vault door, Pack-a-Punch and bar stool, for their own scenes
	load("res://scripts/dev/casino_details.gd").new(self).build()   # furniture and clutter in every room
	_signs()
	_lamps()
	load("res://scripts/dev/casino_overhaul.gd").new(self).build()   # architecture, detailed pieces, fixtures, decay
	_in("Garage")
	_zombie_spawns()
	_windows()
	load("res://scripts/dev/casino_garage_levels.gd").new(self).build()   # garage decks P2 and P3, stairs, outside
	load("res://scripts/dev/casino_hotel.gd").new(self).build()   # the hotel, off the garage stairs
	load("res://scripts/dev/casino_hotel_top.gd").new(self).build()   # its top floor and the spiral stair
	load("res://scripts/dev/casino_hotel_detail.gd").new(self).build()   # more in its older rooms
	load("res://scripts/dev/casino_vault.gd").new(self).build()   # the vault behind the lounge
	load("res://scripts/dev/casino_lounge_stairs.gd").new(self).build()   # the steps up to the lounge
	load("res://scripts/dev/casino_hallways.gd").new(self).build()   # the hallways between the rooms
	load("res://scripts/dev/casino_dressing.gd").new(self).build()   # more in the big rooms
	load("res://scripts/dev/casino_windows.gd").new(self).build()   # the windows zombies use in the casino's rooms, more in the hotel
	_in("Garage")
	_occluder()

	# Bake the navmesh now, so the map loads with it.
	root.add_child(_root)
	var looks := {}
	for mi: MeshInstance3D in to_walk:
		looks[mi] = mi.mesh
		mi.mesh = to_walk[mi]
	for i in 4:
		await physics_frame
	_nav.bake_navigation_mesh(false)   # synchronous: done when it returns
	for mi: MeshInstance3D in looks:
		mi.mesh = looks[mi]
	print("[casino] navmesh polygons: %d" % nm.get_polygon_count())
	root.remove_child(_root)
	load("res://scripts/dev/casino_corpses.gd").new(self).build()   # the dead (not before: they pose themselves in the tree)

	_surface_boxes()
	_add_game_nodes()
	var packed := PackedScene.new()
	var err := packed.pack(_root)
	if err == OK:
		err = ResourceSaver.save(packed, OUT)
	print("[casino] saved %s: %s" % [OUT, error_string(err)])
	_root.free()
	quit(0 if err == OK else 1)


## What the walls and floors hide isn't drawn: one shape of all the plain solid boxes, a touch
## smaller than they are so nothing standing against them goes missing. Boxes with a hole cut
## in them (the vault's doorway) and the unseen slopes under the stairs hide nothing.
## casino_map.gd turns it on.
func _occluder() -> void:
	var vertices := PackedVector3Array()
	var order := PackedInt32Array()
	for n in _geo.get_children():
		var b := n as CSGBox3D
		if b == null or b.operation != CSGShape3D.OPERATION_UNION:
			continue
		var m := b.material as BaseMaterial3D
		if m and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var s := b.size
		var sides := [s.x, s.y, s.z]
		sides.sort()
		if sides[1] < 1.0 or sides[2] < 1.5 or sides[0] < 0.1:
			continue   # too small to hide anything
		var first := vertices.size()
		var box := BoxMesh.new()
		box.size = s - Vector3.ONE * OCCLUDER_GAP * 2.0
		var a := box.get_mesh_arrays()
		for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
			vertices.append(b.transform * v)
		for i: int in a[Mesh.ARRAY_INDEX]:
			order.append(first + i)
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(vertices, order)
	var o := OccluderInstance3D.new()
	o.name = "WallOccluder"
	o.occluder = shape
	_add(_root, o)


## The plain solid boxes get real surfaces too (casino_surfaces.gd), last of all: what goes
## before reads their colours.
func _surface_boxes() -> void:
	var surfaces := load("res://scripts/dev/casino_surfaces.gd")
	var made := {}
	var mine := _mats.values()
	for n in _geo.get_children() + _props.get_children() + _decor.get_children():
		var of: Object = n
		if n is MeshInstance3D:
			of = (n as MeshInstance3D).mesh as PrimitiveMesh
		elif not n is CSGPrimitive3D:
			continue
		var m := of.get("material") as Material if of else null
		if m in mine and surfaces.suits(m):
			if not made.has(m):
				made[m] = surfaces.box(m)
			of.set("material", made[m])


# --- Scene helpers -------------------------------------------------------------

func _add(parent: Node, n: Node) -> Node:
	parent.add_child(n)
	n.owner = _root
	return n


func _p(x: float, y: float, z: float) -> Vector3:
	return Vector3(x + _shift.x + _off.x, z, -(y + _shift.y + _off.y))


## What follows is in `room`: it moves with it (SHIFT).
func _in(room: String) -> void:
	_off = SHIFT.get(room, Vector2.ZERO)
	_shift = Vector2.ZERO


## The room at a point on the plan, "" outside them all.
static func plan_room(x: float, y: float) -> String:
	for room: String in ROOMS:
		var r: Array = ROOMS[room]
		if x > r[0] and x < r[2] and y > r[1] and y < r[3]:
			return room
	return ""


## How far the room at a point on the plan has moved.
static func shift_at(x: float, y: float) -> Vector2:
	return SHIFT.get(plan_room(x, y), Vector2.ZERO)


## Places what follows as one group: (x, y) is where the group stood in the
## blockout; it lands at K times that and everything in it keeps its place round
## it, at its own size. A group against a wall takes the wall's line as its x or
## y, so it stays against the wall.
func _g(x: float, y: float) -> void:
	_shift = Vector2(x, y) * (K - 1.0)


func _g0() -> void:
	_shift = Vector2.ZERO


func _mat(key: String, color: Color, rough := 0.8, emit := 0.0, grime := true) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = color
	m.roughness = rough
	if grime:
		m.albedo_texture = _grime
		m.uv1_scale = Vector3(0.4, 0.4, 0.4)
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emit
	_mats[key] = m
	return m


## A solid box (collides, cuts the navmesh) between two corners, blockout coords.
func _box(name: String, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, m: Material, parent: Node = null) -> CSGBox3D:
	var b := CSGBox3D.new()
	b.name = name
	b.size = Vector3(absf(x1 - x0), absf(z1 - z0), absf(y1 - y0))
	b.position = _p((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	b.material = m
	_add(parent if parent else _geo, b)
	return b


func _cyl(name: String, x: float, y: float, z0: float, r: float, h: float, m: Material, sx := 1.0, sy := 1.0) -> CSGCylinder3D:
	var c := CSGCylinder3D.new()
	c.name = name
	c.radius = r
	c.height = h
	c.sides = 24
	c.position = _p(x, y, z0 + h * 0.5)
	c.scale = Vector3(sx, 1.0, sy)
	c.material = m
	_add(_geo, c)
	return c


## A flat, non-colliding strip of glowing floor paint (door markers).
func _paint(name: String, x0: float, y0: float, x1: float, y1: float, m: Material, z := 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(absf(x1 - x0), 0.02, absf(y1 - y0))
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.position = _p((x0 + x1) * 0.5, (y0 + y1) * 0.5, z + 0.011)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(_decor, mi)


# --- Layout ----------------------------------------------------------------------

func _floors() -> void:
	var stuff := {"Garage": "asphalt", "Lobby": "casino_carpet", "Buffet": "dark_planks", "Kitchen": "dark_planks",
			"Security": "staff_floor", "Offices": "staff_floor", "Slots": "casino_carpet", "Main": "casino_carpet",
			"Pit": "casino_carpet"}
	for room: String in stuff:
		var r: Array = ROOMS[room]
		_in(room)
		_box("Floor" + room, r[0], r[1], -0.5, r[2], r[3], 0.0, _pbr(stuff[room]))
	# The lounge sits on a solid podium north of the main floor.
	_in("Lounge")
	_box("LoungePodium", -10 * K, 20 * K, -0.5, 10 * K, 36 * K, LOUNGE_Z, _pbr("dark_planks"))


func _wall_x(name: String, y: float, x0: float, x1: float, gaps := [], z0 := 0.0, h := WALL_H, m: Material = null) -> void:
	m = m if m else _pbr("painted_wall")
	var cuts := [x0]
	for g in gaps:
		cuts.append(g[0])
		cuts.append(g[1])
	cuts.append(x1)
	for i in range(0, cuts.size(), 2):
		if cuts[i + 1] - cuts[i] > 0.05:
			_box("%s_%d" % [name, i / 2], cuts[i], y - WALL_T * 0.5, z0, cuts[i + 1], y + WALL_T * 0.5, z0 + h, m)


func _wall_y(name: String, x: float, y0: float, y1: float, gaps := [], z0 := 0.0, h := WALL_H, m: Material = null) -> void:
	m = m if m else _pbr("painted_wall")
	var cuts := [y0]
	for g in gaps:
		cuts.append(g[0])
		cuts.append(g[1])
	cuts.append(y1)
	for i in range(0, cuts.size(), 2):
		if cuts[i + 1] - cuts[i] > 0.05:
			_box("%s_%d" % [name, i / 2], x - WALL_T * 0.5, cuts[i], z0, x + WALL_T * 0.5, cuts[i + 1], z0 + h, m)


## Blockout numbers, K times bigger.
func _k(v: Array) -> Array:
	var out := []
	for e in v:
		out.append(_k(e) if e is Array else float(e) * K)
	return out


## Openings in a wall for the WINDOWS on it (`line` is the wall's scaled x or y).
func _window_gaps(line: float, along_x: bool) -> Array:
	var gaps := []
	for w in WINDOWS:
		var n: Vector2 = w[2]
		if (absf(n.y) > 0.5) == along_x and is_equal_approx(w[1] if along_x else w[0], line):
			var c: float = w[0] if along_x else w[1]
			gaps.append([c - WINDOW_W * 0.5, c + WINDOW_W * 0.5])
	gaps.sort_custom(func(a, b): return a[0] < b[0])
	return gaps


## The four walls of a room on the ground floor, open at its DOORS.
func _room_walls(room: String) -> void:
	_in(room)
	var r: Array = ROOMS[room]
	for side in ["S", "N", "W", "E"]:
		var along_x: bool = side == "S" or side == "N"
		var line: float = {"S": r[1], "N": r[3], "W": r[0], "E": r[2]}[side]
		var a0: float = r[0] if along_x else r[1]
		var a1: float = r[2] if along_x else r[3]
		var gaps := []
		for d in DOORS:
			if d[0] == room and d[3] == along_x and is_equal_approx(d[2] if along_x else d[1], line):
				var c: float = d[1] if along_x else d[2]
				gaps.append([c - d[4] * 0.5, c + d[4] * 0.5])
		if room == "Garage":
			gaps += _window_gaps(line, along_x)
			if side == "W":
				gaps.append([-28.35, -26.6])   # the stair core's door (casino_garage_levels.gd)
			elif side == "N":
				a0 = -30.65                    # it's the stair core's north wall too
		gaps.sort_custom(func(a, b): return a[0] < b[0])
		var before := _geo.get_child_count()
		if along_x:
			_wall_x("Wall%s%s" % [room, side], line, a0, a1, gaps)
		else:
			_wall_y("Wall%s%s" % [room, side], line, a0, a1, gaps)
		for i in range(before, _geo.get_child_count()):
			wall_room[_geo.get_child(i)] = room


func _walls() -> void:
	for room: String in ROOMS:
		if room != "Lounge":
			_room_walls(room)
	_in("Lounge")
	var from := _geo.get_child_count()
	var lw := _mat("LoungeWall", Color(0.32, 0.26, 0.16), 0.6)
	_wall_x("LoungeNorth", 36 * K, -10 * K, 10 * K, [[-2.3, 2.3]], LOUNGE_Z, WALL_H, lw)
	_wall_y("LoungeWest", -10 * K, 20 * K, 36 * K, [], LOUNGE_Z, WALL_H, lw)
	_wall_y("LoungeEast", 10 * K, 20 * K, 36 * K, [], LOUNGE_Z, WALL_H, lw)
	for i in range(from, _geo.get_child_count()):
		wall_room[_geo.get_child(i)] = "Lounge"
	_wall_x("LoungeRail", 20 * K + 0.15, -10 * K, 10 * K, _k([[-3, 3]]), LOUNGE_Z, 1.0, lw)
	# Where the buyable doors will go: marble thresholds with brass inlays, in
	# casino_overhaul.gd's framed entrances.


## The stairs from the main floor up to the lounge (blockout y 12 -> 20, scaled;
## z 0 -> 3): the smooth slope you walk on, and the sides. The slope is invisible;
## casino_lounge_stairs.gd builds the steps you see over it.
func _lounge_stairs() -> void:
	_in("Main")
	var run := 8.0 * K
	var ang := atan2(LOUNGE_Z, run)
	var b := CSGBox3D.new()
	b.name = "LoungeStairSlope"
	b.size = Vector3(6.0 * K, 0.4, sqrt(run * run + LOUNGE_Z * LOUNGE_Z))
	b.rotation.x = ang
	b.position = _p(0.0, 16.0 * K, LOUNGE_Z * 0.5) + Vector3(0, -0.2 * cos(ang), -0.2 * sin(ang))
	var unseen := StandardMaterial3D.new()
	unseen.resource_name = "InvisibleCollider"
	unseen.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	unseen.albedo_color = Color(1, 1, 1, 0)
	unseen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	b.material = unseen
	_add(_geo, b)
	var side := _mat("StairSide", Color(0.13, 0.12, 0.12), 0.3)
	for x in [-3.0 * K - 0.1, 3.0 * K + 0.1]:
		var r := CSGBox3D.new()
		r.name = "LoungeStairSide"
		r.size = Vector3(0.15, 1.0, b.size.z)
		r.rotation.x = ang
		r.position = _p(x, 16.0 * K, LOUNGE_Z * 0.5 + 0.5)
		r.material = side
		_add(_geo, r)


func _garage() -> void:
	var concrete := _mat("Concrete", Color(0.5, 0.5, 0.5))
	for x in [-10.0, -3.5, 3.5, 10.0]:
		for y in [-24.0, -18.0]:
			_g(x, y)
			_box("Pillar", x - 0.4, y - 0.4, 0, x + 0.4, y + 0.4, WALL_H, concrete)
	_g0()
	# The cars and the valet booth are built in casino_overhaul.gd.
	# Spawn marker on the floor, just ahead of the start.
	var green := _mat("SpawnPaint", Color(0.1, 1.0, 0.3), 0.4, 1.2, false)
	for i in 4:
		var y := PLAYER_START.y + 0.9 + i * 0.6
		_paint("SpawnArrow", -0.25, y, 0.25, y + 0.3, green)


func _lobby() -> void:
	# The reception desk is built in casino_overhaul.gd.
	_g(0, -9)
	_cyl("Fountain", 0, -9, 0, 1.8, 0.6, _mat("Fountain", Color(0.55, 0.55, 0.6), 0.4))
	# Solid as ever; the water itself lies on it (casino_details.gd, _fountain).
	_cyl("FountainWater", 0, -9, 0.6, 1.6, 0.02, _mat("FountainFloor", Color(0.16, 0.16, 0.15), 0.6))
	_g(8, 0)
	_box("ATM", 6.5, -1.5, 0, 7.5, -0.7, 1.8, _mat("ATM", Color(0.15, 0.5, 0.25), 0.4, 0.6, false))


func _main_floor() -> void:
	var felt := _mat("Felt", Color(0.05, 0.35, 0.14), 1.0, 0.0, false)
	var wood := _mat("TableWood", Color(0.3, 0.15, 0.08), 0.5)
	var wheel := _mat("RouletteBowl", Color(0.3, 0.14, 0.06), 0.3, 0.0, false)
	for t in [[-7, 4], [7, 4], [-7, 10], [7, 10]]:
		_g(t[0], t[1])
		_cyl("RouletteTable", t[0], t[1], 0, 1.6, 0.9, wood, 1.6, 0.9)
		_cyl("RouletteFelt", t[0], t[1], 0.9, 1.5, 0.03, felt, 1.6, 0.9)
		_cyl("RouletteWheel", t[0] - 1.6, t[1], 0.9, 0.6, 0.15, wheel)
	# The cashier is built in casino_overhaul.gd.
	_g0()   # the roulette tables above moved the origin; the spots are map coordinates
	_mystery_box()
	_perk_machines()
	_pack_a_punch()
	_vault_lock()


## Where the slot machines stand along each row (scaled y): two runs of 12 with
## a cross aisle between them, in line with the door from the main floor.
const SLOT_YS := [3.4, 16.6]
const SLOTS_PER_RUN := 12


func _slot_hall() -> void:
	# Rows of real slot machines, back to back, facing the aisles: the rows sit
	# K times further apart and run the length of the bigger hall, in two runs.
	# Jackpots picks a few of them each game to sell jackpots (slots_room).
	var n := 0
	for x in [-27.0, -22.5, -18.0]:
		_g(x, 0)
		for y0 in SLOT_YS:
			for i in SLOTS_PER_RUN:
				var y: float = y0 + i * 0.8
				_prop("slot_machine", "Slot%d" % n, x + 0.31, y, 0.0, PI * 0.5).set("slots_room", true)
				_prop("slot_machine", "Slot%d" % (n + 1), x - 0.31, y, 0.0, -PI * 0.5).set("slots_room", true)
				n += 2
	# One toppled machine by the door to the main floor.
	_g(-14.0, 6.0)
	var t := _prop("slot_machine", "SlotToppled", -14.0, 6.0, 0.3, 0.0)
	t.rotation = Vector3(-PI * 0.5, 0.35, 0.0)
	# Neon sign on the west wall, facing the hall.
	_g(-30, 10)
	_prop("neon_sign", "NeonSign", -29.8, 10.0, 2.3, -PI * 0.5)


func _pit() -> void:
	var felt := _mat("Felt", Color(0.05, 0.35, 0.14), 1.0, 0.0, false)
	var wood := _mat("TableWood", Color(0.3, 0.15, 0.08), 0.5)
	for x in [16.0, 21.0, 26.0]:
		for y in [4.0, 9.0]:
			_g(x, y)
			_prop("blackjack_table", "BlackjackTable", x, y, 0.0, PI)
			_prop("bar_stool", "Stool", x - 0.6, y + 1.35, 0.0, 0.0)
			_prop("bar_stool", "Stool", x + 0.6, y + 1.35, 0.0, 0.0)
	var poker := _mat("PokerFelt", Color(0.07, 0.13, 0.3), 1.0, 0.0, false)
	for x in [17.5, 24.5]:
		_g(x, 15)
		_cyl("PokerTable", x, 15, 0, 1.4, 0.85, wood, 1.8)
		_cyl("PokerFelt", x, 15, 0.85, 1.3, 0.03, poker, 1.8)


func _buffet() -> void:
	var steel := _mat("Steel", Color(0.68, 0.7, 0.72), 0.3)
	for y in [-3.0, -11.0]:
		_g(-14, y)
		_box("BuffetLine", -18, y - 0.5, 0, -10, y + 0.5, 1.0, steel)
	for t in [[-16, -7], [-12, -7]]:
		_g(t[0], t[1])
		_cyl("DinerTable", t[0], t[1], 0, 0.9, 0.8, _mat("DinerTable", Color(0.55, 0.45, 0.32), 0.6))
	_in("Kitchen")
	_g(-30, -7.25)
	_box("KitchenCounter", -29.5, -13.5, 0, -28.5, -1, 1.0, steel)
	var stove := _mat("Stove", Color(0.18, 0.18, 0.2), 0.5)
	_g(-24, -7.25)
	_box("Stove", -26, -8, 0, -22, -6.5, 1.0, stove)
	_g(-24, -11.25)
	_box("Stove", -26, -12, 0, -22, -10.5, 1.0, stove)
	_g(-30, 0)
	_box("Freezer", -29.5, -0.85, 0, -25, -0.15, 2.6, steel)


func _security() -> void:
	var desk := _mat("OfficeDesk", Color(0.25, 0.25, 0.28), 0.5)
	_g(14, 0)
	_box("SecurityDesk", 10, -1.5, 0, 18, -0.7, 1.0, desk)
	var screen := _mat("Monitor", Color(0.3, 1.0, 0.5), 0.2, 2.0, false)
	for i in 8:
		var x := 10.5 + i
		_box("Monitor", x - 0.4, -0.6, 1.0, x + 0.4, -0.45, 1.6, screen)
	# The office desks are built in casino_overhaul.gd.
	_in("Offices")
	_g(30, -12.5)
	_box("PowerSwitch", 29.4, -13, 0.8, 29.85, -12, 2.0, _mat("Power", Color(1.0, 0.85, 0.0), 0.3, 2.5, false))


func _lounge() -> void:
	var z := LOUNGE_Z
	var bar := _mat("Bar", Color(0.42, 0.22, 0.09), 0.4)
	_g(-10, 30)
	_box("Bar", -9.5, 26, z, -8, 34, z + 1.1, bar)
	_box("BarShelves", -9.85, 26, z + 1.1, -9.6, 34, z + 2.8, _mat("Bottles", Color(0.30, 0.14, 0.05), 0.4, 0.16, false))
	for i in 6:
		_prop("bar_stool", "BarStool", -7.3, 26.8 + i * 1.3, z, 0.0)
	var felt := _mat("VipFelt", Color(0.4, 0.05, 0.1), 1.0, 0.0, false)
	for t in [[2, 25], [6, 29]]:
		_g(t[0], t[1])
		_cyl("VipTable", t[0], t[1], z, 1.4, 0.9, bar)
		_cyl("VipFelt", t[0], t[1], z + 0.9, 1.3, 0.03, felt)
	var sofa := _mat("Sofa", Color(0.45, 0.08, 0.35), 0.9)
	# The sofas are built in casino_overhaul.gd.
	# The vault behind the north wall, and its door, are built in casino_vault.gd.


## Neon signs in the doorways, one per side: inside a room, where the hall leads;
## in the hall, the room you'd walk into (single-sided, so neither reads mirrored).
func _signs() -> void:
	for d in DOORS:
		var r: Array = ROOMS[d[0]]
		_in(d[0])
		# Which way into the room from the doorway: +1 east or north.
		var inward := signf((r[1] + r[3]) * 0.5 - d[2]) if d[3] else signf((r[0] + r[2]) * 0.5 - d[1])
		for side in [0, 1]:
			var text: String = d[6 + side]
			if text != "":
				# Staff doors are lower, and so are the halls behind them.
				var staff: bool = d[5] == "staff"
				_sign(text, d[1], d[2], 2.98 if staff else 3.15, d[3], inward if side == 0 else -inward, SIGN_COLORS[text], 64 if staff else 96)
	_in("Lounge")
	_sign("HIGH ROLLERS", 0.0, 20.13 * K, LOUNGE_Z + 3.0, true, -1.0, Color(1.0, 0.8, 0.3))


## One neon sign on a wall line, read from its `toward` side (+1: north or east).
func _sign(text: String, x: float, y: float, z: float, along_x: bool, toward: float, color: Color, size := 96) -> void:
	var l := Label3D.new()
	l.name = "Sign" + text.replace(" ", "")
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = color
	l.shaded = false
	l.double_sided = false
	if along_x:
		l.position = _p(x, y + 0.2 * toward, z)
		l.rotation.y = 0.0 if toward < 0.0 else PI
	else:
		l.position = _p(x + 0.2 * toward, y, z)
		l.rotation.y = -PI * 0.5 if toward < 0.0 else PI * 0.5
	_add(_decor, l)


func _lamp(name: String, x: float, y: float, z: float, color: Color, energy: float, rng: float, group := "") -> void:
	var l := OmniLight3D.new()
	l.name = name
	l.light_color = color
	l.light_energy = energy * LAMP_POWER * LAMP_EVEN
	l.omni_range = rng * K * 1.2
	l.omni_attenuation = LAMP_FADE
	l.light_volumetric_fog_energy = LAMP_FOG
	l.light_specular = 0.22
	_off = shift_at(x * K, y * K)
	l.position = _p(x * K, y * K, z + LAMP_LIFT)
	_add(_root.get_node("CasinoLamps"), l)
	if group != "":
		l.add_to_group(group, true)


func _lamps() -> void:
	var lamps := Node3D.new()
	lamps.name = "CasinoLamps"
	_add(_root, lamps)
	# What bounces off the floors: two faint lights from below, no shadows, so the
	# ceilings and the walls the lamps don't reach aren't plain black.
	for i in 2:
		var d := DirectionalLight3D.new()
		d.name = "Bounce%d" % i
		d.rotation = Vector3(0.75, [0.6, 0.6 + PI][i], 0.0)
		d.light_color = Color(1.0, 0.8, 0.62) if i == 0 else Color(0.72, 0.78, 1.0)
		d.light_energy = BOUNCE
		d.light_specular = 0.0
		d.light_volumetric_fog_energy = 0.0
		d.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		_add(lamps, d)
	_lamp("GarageW", -8, -21, 2.8, Color(1.0, 0.76, 0.5), 2.5, 12, "flicker_lamp")
	_lamp("GarageE", 8, -21, 2.8, Color(1.0, 0.76, 0.5), 2.5, 12, "dying_lamp")
	_lamp("Lobby", 0, -7, 2.8, Color(1.0, 0.85, 0.6), 2.5, 12)
	_lamp("Buffet", -14, -7, 2.8, Color(1.0, 0.8, 0.55), 2.0, 10)
	_lamp("Kitchen", -25, -7, 2.8, Color(0.85, 0.95, 1.0), 1.8, 9, "flicker_lamp")
	_lamp("Security", 14, -7, 2.6, Color(0.78, 1.0, 0.84), 1.5, 10)
	_lamp("Alarm", 25, -7, 2.6, Color(1.0, 0.1, 0.05), 1.4, 10, "alarm_lamp")
	_lamp("SlotsPink", -21, 6, 2.6, Color(1.0, 0.3, 0.75), 2.5, 11, "flicker_lamp")
	_lamp("SlotsCyan", -21, 15, 2.6, Color(0.3, 0.8, 1.0), 2.5, 11)
	_lamp("MainW", -6, 7, 3.5, Color(1.0, 0.8, 0.56), 2.5, 12)
	_lamp("MainE", 6, 7, 3.5, Color(1.0, 0.8, 0.56), 2.5, 12, "dying_lamp")
	_lamp("MainN", 0, 16, 4.6, Color(1.0, 0.8, 0.5), 2.0, 10)
	_lamp("PitS", 21, 6, 2.8, Color(1.0, 0.85, 0.6), 2.2, 11)
	_lamp("PitN", 21, 14, 2.8, Color(1.0, 0.85, 0.6), 2.2, 11, "flicker_lamp")
	_lamp("Lounge", 0, 28, LOUNGE_Z + 2.7, Color(1.0, 0.78, 0.52), 3.0, 14)
	# The bigger lounge gets two more of the same lamp: over the bar and the VIP tables.
	_lamp("LoungeBar", -7.5, 30, LOUNGE_Z + 2.7, Color(1.0, 0.78, 0.52), 2.2, 10)
	_lamp("LoungeVip", 5, 27, LOUNGE_Z + 2.7, Color(1.0, 0.78, 0.52), 2.2, 10, "flicker_lamp")


func _zombie_spawns() -> void:
	var spawns := Node3D.new()
	spawns.name = "ZombieSpawns"
	_add(_root, spawns)
	# Every zombie comes in through a window: see _windows().


## The player, HUD, lighting and scoring nodes every map needs.
func _add_game_nodes() -> void:
	_root.set_script(load("res://scripts/casino_map.gd"))
	var lighting: Node = load("res://scenes/world_lighting.tscn").instantiate()
	_add(_root, lighting)
	var spawn := Marker3D.new()
	spawn.name = "PlayerSpawn"
	spawn.position = _p(PLAYER_START.x, PLAYER_START.y, 0)
	_add(_root, spawn)
	var player: Node3D = load("res://scenes/player.tscn").instantiate()
	player.position = spawn.position
	_add(_root, player)
	for s in ["RoundHud:res://scenes/ui/round_hud.tscn", "AmmoHud:res://scenes/ui/ammo_hud.tscn",
			"DamageOverlay:res://scenes/ui/damage_overlay.tscn", "HitIndicator:res://scenes/ui/hit_indicator.tscn"]:
		var parts: PackedStringArray = String(s).split(":", true, 1)
		var n: Node = load(parts[1]).instantiate()
		n.name = parts[0]
		_add(_root, n)
	var regen := Node.new()
	regen.name = "PlayerRegen"
	regen.set_script(load("res://scripts/combat/player_regen.gd"))
	_add(_root, regen)
	var points := Node.new()
	points.name = "Points"
	points.set_script(load("res://scripts/combat/points.gd"))
	_add(_root, points)
	var phud: Node = load("res://scenes/ui/points_hud.tscn").instantiate()
	phud.name = "PointsHud"
	_add(_root, phud)
	var perk_hud: Node = load("res://scenes/ui/perk_hud.tscn").instantiate()
	perk_hud.name = "PerkHud"
	_add(_root, perk_hud)


## A Zombies-style window at each WINDOWS spot: the wall below the sill and
## above the opening, a wooden frame, a ledge outside to spawn on, an
## invisible pane only the player bumps into, and a spawn marker that tells
## RoundManager where the zombie lands inside.
func _windows() -> void:
	var trim := _mat("WindowFrame", Color(0.28, 0.18, 0.1), 0.7)
	var ledge := _mat("Ledge", Color(0.25, 0.25, 0.27), 0.95)
	var wall := _pbr("painted_wall")
	var spawns := _root.get_node("ZombieSpawns")
	for i in WINDOWS.size():
		var cx: float = WINDOWS[i][0]
		var cy: float = WINDOWS[i][1]
		var n: Vector2 = WINDOWS[i][2]
		var along_x := absf(n.y) > 0.5   # the wall runs along x
		var hw := WINDOW_W * 0.5
		var ht := WALL_T * 0.5
		var ax := hw if along_x else ht    # half extents of the opening, x and y
		var ay := ht if along_x else hw
		_box("WindowSill%d" % i, cx - ax, cy - ay, 0.0, cx + ax, cy + ay, WINDOW_SILL, wall)
		_box("WindowLintel%d" % i, cx - ax, cy - ay, WINDOW_TOP, cx + ax, cy + ay, WALL_H, wall)
		# Frame: thin trim around the opening, both faces (decor only).
		for side in [-1.0, 1.0]:
			var off: Vector2 = n * float(side) * (ht + 0.03)
			var t := 0.08
			var fx: float = cx + off.x
			var fy: float = cy + off.y
			var tx := hw + t if along_x else 0.03
			var ty := 0.03 if along_x else hw + t
			_trim("WindowFrameSill", fx - tx, fy - ty, WINDOW_SILL - t, fx + tx, fy + ty, WINDOW_SILL, trim)
			_trim("WindowFrameTop", fx - tx, fy - ty, WINDOW_TOP, fx + tx, fy + ty, WINDOW_TOP + t, trim)
			for e in [-1.0, 1.0]:
				var ex: float = fx + (float(e) * (hw + t * 0.5) if along_x else 0.0)
				var ey: float = fy + (0.0 if along_x else float(e) * (hw + t * 0.5))
				var sx := t * 0.5 if along_x else 0.03
				var sy := 0.03 if along_x else t * 0.5
				_trim("WindowFrameSide", ex - sx, ey - sy, WINDOW_SILL, ex + sx, ey + sy, WINDOW_TOP, trim)
		# Ledge outside to stand on.
		var lc := Vector2(cx, cy) + n * (ht + 1.25)
		var lx := 1.5 if along_x else 1.25
		var ly := 1.25 if along_x else 1.5
		_box("WindowLedge%d" % i, lc.x - lx, lc.y - ly, -0.5, lc.x + lx, lc.y + ly, 0.0, ledge)
		# Invisible pane: blocks the player (layer 64), not zombies or bullets.
		var pane := StaticBody3D.new()
		pane.name = "WindowPane%d" % i
		pane.collision_layer = 64
		pane.collision_mask = 0
		pane.position = _p(cx, cy, (WINDOW_SILL + WINDOW_TOP) * 0.5)
		_add(_root, pane)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(WINDOW_W if along_x else WALL_T, WINDOW_TOP - WINDOW_SILL + 2.0, WALL_T if along_x else WINDOW_W)
		shape.shape = box
		_add(pane, shape)
		# Spawn marker on the ledge, with where to land inside.
		var m := Marker3D.new()
		m.name = "Window%d" % (i + 1)
		var out := Vector2(cx, cy) + n * 1.3
		var land := Vector2(cx, cy) - n * 1.1
		m.position = _p(out.x, out.y, 0.0)
		m.set_meta("window_inside", _p(land.x, land.y, 0.0))
		m.set_meta("window_sill", WINDOW_SILL)
		_add(spawns, m)


## Non-colliding box (window trim).
func _trim(name: String, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, m: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(absf(x1 - x0), absf(z1 - z0), absf(y1 - y0))
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.position = _p((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	_add(_decor, mi)


## A partner material from resources/materials (world-space PBR).
func _pbr(name: String) -> Material:
	return load("res://resources/materials/%s.tres" % name)


## A partner prop scene from scenes/props, placed at blockout (x, y, z) and
## turned `yaw` radians about up.
func _prop(scene: String, name: String, x: float, y: float, z: float, yaw: float) -> Node3D:
	var n: Node3D = (load("res://scenes/props/%s.tscn" % scene) as PackedScene).instantiate()
	n.name = name
	n.position = _p(x, y, z)
	n.rotation.y = yaw
	_add(_props, n)
	if scene == "bar_stool":
		seats.append(n.position)
	return n


## Spots the mystery box can sit at (x, y on the plan, z; the way its front faces),
## each against a wall. It starts each game on a random one and moves between
## them (mystery_box.gd).
const BOX_SPOTS := [
	["MainFloor", -13.5, 29.1, 0.0, Vector2(0, -1)],
	["Pit", 44.2, 18.75, 0.0, Vector2(-1, 0)],
	["Buffet", -12.8, -2.4, 0.0, Vector2(-1, 0)],
	["Security", 37.5, -20.2, 0.0, Vector2(0, 1)],
	["Lounge", 14.2, 36.0, LOUNGE_Z, Vector2(-1, 0)],
	["GarageP3", 4.0, -21.8, 8.5, Vector2(0, -1)],
	["GarageP2", 23.1, -30.0, 4.25, Vector2(-1, 0)],
	["Lobby", -8.0, -20.1, 0.0, Vector2(0, 1)],
	["SlotHall", -44.1, 8.0, 0.0, Vector2(1, 0)],
	["Kitchen", -37.0, -0.9, 0.0, Vector2(0, -1)],
	["HotelLobby", -49.0, -32.2, 4.25, Vector2(0, 1)],
	["HotelSuite", -46.3, -39.4, 8.5, Vector2(-1, 0)],
	["HotelTop", -57.2, -21.8, 12.75, Vector2(0, -1)],
]


## The perk machines: position on the plan (Godot axes), the way the front faces.
## Against walls, one to a room. Outside the navmesh region like the box, so
## zombies just brush past.
const PERK_SPOTS := {
	&"full_house": [Vector3(11.23, 0, 4.0), Vector3.LEFT],      # lobby
	&"quick_deal": [Vector3(29.23, 0, 12.0), Vector3.LEFT],     # security
	&"rebuy": [Vector3(-29.23, 0, 14.0), Vector3.RIGHT],        # buffet
	&"loaded_dice": [Vector3(30.0, 0, -29.23), Vector3.BACK],   # high rollers
}


func _perk_machines() -> void:
	var all := Node3D.new()
	all.name = "PerkMachines"
	_add(_root, all)
	for id: StringName in PERK_SPOTS:
		var m: Node3D = (load("res://scenes/props/perk_machine.tscn") as PackedScene).instantiate()
		m.name = String(id).to_pascal_case()
		m.set("perk", id)
		var at: Vector3 = PERK_SPOTS[id][0]
		var by := shift_at(at.x, -at.z)
		m.position = at + Vector3(by.x, 0.0, -by.y)
		var d: Vector3 = PERK_SPOTS[id][1]
		m.rotation.y = atan2(d.x, d.z)
		_add(all, m)


## The Pack-a-Punch, against the vault's back wall, facing the way in. Outside the
## navmesh region like the perk machines.
func _pack_a_punch() -> void:
	var m: Node3D = (load("res://scenes/props/pack_a_punch.tscn") as PackedScene).instantiate()
	m.name = "PackAPunch"
	var at: Vector2 = load("res://scripts/dev/casino_vault.gd").MACHINE
	_in("Vault")
	m.position = _p(at.x, at.y, LOUNGE_Z)
	_add(_root, m)


## The hidden buttons that unlock the vault: map x, y (on the wall's face), the
## floor they're on, the way they face. One to a room, spread over the map.
const VAULT_BUTTONS := [
	["GarageTopDeck", 9.0, -21.15, 8.5, Vector2(0, -1)],
	["Kitchen", -44.85, -18.5, 0.0, Vector2(1, 0)],
	["Offices", 40.0, -20.85, 0.0, Vector2(0, 1)],
	["SlotHall", -38.5, 29.85, 0.0, Vector2(0, -1)],
	["Pit", 44.85, 24.0, 0.0, Vector2(-1, 0)],
]
const BUTTON_HEIGHT := 1.5


func _vault_lock() -> void:
	var all := Node3D.new()
	all.name = "VaultButtons"
	_add(_root, all)
	for i in VAULT_BUTTONS.size():
		var s: Array = VAULT_BUTTONS[i]
		var m: Node3D = (load("res://scenes/props/vault_button.tscn") as PackedScene).instantiate()
		m.name = s[0]
		m.set("index", i)
		var d: Vector2 = s[4]
		_off = shift_at(s[1], s[2])   # it moves with its room
		m.position = _p(s[1], s[2], s[3] + BUTTON_HEIGHT) + Vector3(d.x, 0, -d.y) * 0.02
		m.rotation.y = atan2(d.x, -d.y)
		_add(all, m)
	var vault: Script = load("res://scripts/dev/casino_vault.gd")
	var door: Node3D = (load("res://scenes/props/vault_door.tscn") as PackedScene).instantiate()
	door.name = "VaultDoor"
	_in("Vault")
	door.position = _p(vault.HINGE.x, vault.HINGE.y, LOUNGE_Z + vault.HOLE_Z)
	_add(_root, door)
	_in("Main")


## The mystery box and its spots. The box is outside the navmesh region (it
## moves, so it mustn't be baked in): zombies just bump around it.
func _mystery_box() -> void:
	var spots := Node3D.new()
	spots.name = "MysteryBoxSpots"
	_add(_root, spots)
	for s in BOX_SPOTS:
		var m := Marker3D.new()
		m.name = s[0]
		_off = shift_at(s[1], s[2])
		m.position = _p(s[1], s[2], s[3])
		var d: Vector2 = s[4]
		m.rotation.y = atan2(d.x, -d.y)
		m.add_to_group("mystery_box_spot", true)
		_add(spots, m)
	var box: Node3D = (load("res://scenes/props/mystery_box.tscn") as PackedScene).instantiate()
	box.name = "MysteryBox"
	box.transform = (spots.get_child(0) as Node3D).transform
	_add(_root, box)
