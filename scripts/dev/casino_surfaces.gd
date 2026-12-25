extends RefCounted
## What each of the casino's plain materials is made of, by its name: the sheet it's
## covered in (art/make_surfaces.py), how big that is, and how much it's metal. Used while
## build_casino_map.gd builds the map: `detail()` is the one material of the room dressing
## (the vertices carry the rest), `box()` makes one for a solid box.

enum {PAINT, WOOD, METAL, MARBLE, FABRIC, LEATHER, PLASTER, PAPER, CERAMIC, ROUGH_WOOD, RUST, STONE,
		CEILING_TILE, DAMASK, CONCRETE, PILE}

## Metres one repeat covers, along the grain and across it.
const TILE := [Vector2(1.3, 1.3), Vector2(1.7, 0.62), Vector2(0.9, 0.9), Vector2(2.2, 2.2), Vector2(0.32, 0.32),
		Vector2(0.5, 0.5), Vector2(2.4, 2.4), Vector2(1.6, 1.6), Vector2(1.1, 1.1), Vector2(1.5, 0.7), Vector2(1.4, 1.4),
		Vector2(1.8, 1.8),
		Vector2(1.2, 1.2), Vector2(1.0, 1.0), Vector2(2.4, 2.4), Vector2(1.6, 1.6)]

## The first of these found in the name wins: [words, kind, how much metal].
const RULES := [
	["Slate HotelPhoto HallPhoto Paint Balloon Medallion", PAINT, 0.0],
	["OvTileCeil", CEILING_TILE, 0.0],
	["PaperStripe PaperBarS PaperHallS PaperLobbyS PaperRoomS PaperSuiteS", PAPER, 0.0],
	["PaperBar PaperHall PaperLobby PaperRoom PaperSuite OvPaperLobby OvPaperBuffet OvPaperSlots OvPaperPit OvPaperLounge OvPaperMain HotelTowerWall", DAMASK, 0.0],
	["OvPaper HallUpper HotelTowerStripe HallGhost HotelNight", PAPER, 0.0],
	["Rug Runner Carpet", PILE, 0.0],
	["Felt TableCloth", FABRIC, 0.0],
	["Drum Dumpster Rebar Radiator ScaffoldPipe HotelCartGrey", RUST, 0.35],
	["VaultBag Velvet Cloth Curtain Linen Sofa PanelLounge Sheet Cover Uniform Suit0 Suit1 Suit2 Sack Sandbag SleepingBag Rope CotGreen Canvas Canopy HotelCartRed HallSeam Mop HotelSuit Napkins", FABRIC, 0.0],
	["Leather Seat Stool Bag Suitcase OvCase Bench Shoe DinerSeat", LEATHER, 0.0],
	["VaultPlate VaultWall VaultFrame VaultSteel VaultCeiling VaultBox Safe", METAL, 0.55],
	["Marble", MARBLE, 0.0],
	["GoldBar Gold Brass Chrome Steel CageBars Copper Gilt Till", METAL, 0.9],
	["Tin Tray OvMetal Fixture Conduit OvKick Pole Rail Register Duct HallArch HallUnit Hood Stretcher SinkHole Nosing Ashtray SkyIron OvCabinet Wheel OvTBar Cabinet LiftFrame Stove", METAL, 0.6],
	["Roulette", WOOD, 0.0],
	["Lath Crate Board Scaffold Cork Rake Sawhorse HotelBox WindowFrame", ROUGH_WOOD, 0.0],
	["Wood Oak Walnut Mahogany Beam Baseboard PanelBuffet PanelLobby PanelMain PanelPit UpperPanel RackBack OfficeTop Podium OvDoor Bar", WOOD, 0.0],
	["Concrete Pavement Jersey", CONCRETE, 0.0],
	["Tower Pot Step Tread Ledge Fountain Grout StairSide", STONE, 0.0],
	["Crown Plaster Ceiling Ceil StaffWall UpperWall LoungeWall Damp Dust", PLASTER, 0.0],
	["Tile Ceramic Mug Bath Washer Flute HallLower", CERAMIC, 0.0],
	["Paper Card Cash Bill Ticket Leaflet Note Book", PAPER, 0.0],
]
## Fabric seen big (curtains, sofas) shows a coarser weave than felt.
const COARSE := "Curtain Sofa Sack Sandbag Canvas"

static var _detail: ShaderMaterial
static var _of := {}


## [kind, how much metal, tile (m)] of a material of the builder's.
static func of(m: Material) -> Array:
	var name := m.resource_name.trim_prefix("Detail")
	if _of.has(name):
		return _of[name]
	var found := [PAINT, 0.0, TILE[PAINT]]
	for rule in RULES:
		if _has(name, rule[0]):
			found = [rule[1], rule[2], TILE[rule[1]] * (2.0 if rule[1] == FABRIC and _has(name, COARSE) else 1.0)]
			break
	_of[name] = found
	return found


static func _has(name: String, words: String) -> bool:
	for w in words.split(" "):
		if name.contains(w):
			return true
	return false


## Plain enough for these: solid, not glowing, no picture on it.
static func suits(m: Material) -> bool:
	var sm := m as StandardMaterial3D
	return sm != null and not sm.emission_enabled and sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED


static func detail() -> ShaderMaterial:
	if _detail == null:
		_detail = load("res://resources/materials/surface_detail.tres")
	return _detail


static func box(m: StandardMaterial3D) -> ShaderMaterial:
	var what := of(m)
	var s := (load("res://resources/materials/surface_box.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	s.resource_name = m.resource_name
	s.set_shader_parameter("tint", m.albedo_color)
	s.set_shader_parameter("kind", what[0])
	s.set_shader_parameter("metal", what[1])
	s.set_shader_parameter("tile", what[2])
	s.set_shader_parameter("roughness", m.roughness)
	s.set_shader_parameter("dirt", 1.0 if m.albedo_texture else 0.0)
	return s
