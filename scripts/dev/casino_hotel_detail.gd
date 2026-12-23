extends "res://scripts/dev/casino_hotel.gd"
## More in the hotel's older rooms: the lobby, the bar, the laundry, 301 to 303 and
## the suite. Run by build_casino_map.gd after casino_hotel_top.gd, with its own
## random numbers and meshes, so those rooms build the same without it. Nothing
## here stands in a way through: it's on walls, ceilings, in corners or flat.


func build() -> void:
	rng.seed = 2112
	b._in("Garage")   # it stands with the garage, like the hotel
	_lamps = Node3D.new()
	_lamps.name = "HotelMoreLamps"
	b._add(b._root, _lamps)
	_lobby_more()
	_bar_more()
	_laundry_more()
	_301_more()
	_302_more()
	_303_more()
	_suite_more()
	_lz = 0.0
	_finish()
	_cull_far()
	_floor_lamps()


# --- Pieces -----------------------------------------------------------------------------

func _fan(x: float, y: float, top: float, turn: float, broken := false) -> void:
	cyl(_items, brass(), x, y, top - 0.32, 0.025, 0.32, 8)
	cyl(_items, brass(), x, y, top - 0.42, 0.1, 0.14, 14, 0.13)
	cyl(_items, bulb(not broken), x, y, top - 0.52, 0.05, 0.1, 12, 0.09)
	for i in 4:
		if broken and i == 2:
			continue
		var f := X(x, y, top - 0.34, turn + i * PI * 0.5) * Transform3D(Basis(Vector3.BACK, 0.18) * Basis(Vector3.RIGHT, -0.35 if broken and i == 1 else 0.0), Vector3.ZERO)
		lbox(_items, walnut(), f, Vector3(0, 0, -0.46), Vector3(0.15, 0.012, 0.66))


## An old iron radiator against a wall, facing `yaw`.
func _radiator(x: float, y: float, yaw: float, w := 1.0) -> void:
	var f := X(x, y, 0.0, yaw)
	var iron := M("HotelRadiator", Color(0.5, 0.47, 0.4), 0.55, 0.0, true)
	var n := int(w / 0.1)
	for i in n:
		lbox(_furn, iron, f, Vector3(-w * 0.5 + (i + 0.5) * w / n, 0.38, 0), Vector3(0.065, 0.6, 0.15))
	for z in [0.14, 0.62]:
		lbox(_furn, iron, f, Vector3(0, z, 0), Vector3(w, 0.05, 0.07))
	lbox(_items, brass(), f, Vector3(w * 0.5 + 0.06, 0.14, 0), Vector3(0.12, 0.05, 0.05))
	_furn.solid(f.translated_local(Vector3(0, 0.35, 0)), Vector3(w, 0.7, 0.17))


func _rug(x: float, y: float, w: float, d: float, outer: Color, inner: Color, yaw := 0.0) -> void:
	box(_items, M("HotelRug%s" % outer.to_html(false), outer, 0.95, 0.0, true), x, y, 0.0, w, d, 0.009, yaw)
	box(_items, M("OvRunnerGold", Color(0.65, 0.5, 0.2), 0.7, 0.0, true), x, y, 0.0, w - 0.3, d - 0.3, 0.0105, yaw)
	box(_items, M("HotelRug%s" % inner.to_html(false), inner, 0.95, 0.0, true), x, y, 0.0, w - 0.4, d - 0.4, 0.012, yaw)
	for e in [-1.0, 1.0]:      # the fringe
		for i in int(d / 0.12):
			var f := X(x, y, 0.0, yaw)
			lbox(_items, linen(), f, Vector3(e * (w * 0.5 + 0.05), 0.004, -d * 0.5 + 0.06 + i * 0.12), Vector3(0.1, 0.006, 0.02))


## A round clock on a wall, stopped at an hour.
func _clock(x: float, y: float, z: float, yaw: float, hour: float, r := 0.26) -> void:
	var f := X(x, y, z, yaw)
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	_items.cyl(gold(), f * Transform3D(flat, Vector3.ZERO), r + 0.04, r + 0.04, 0.05, 24)
	_items.cyl(ceramic(), f * Transform3D(flat, Vector3(0, 0, -0.045)), r, r, 0.012, 24)
	for i in 12:
		var a := TAU * i / 12.0
		lbox(_items, black(), f, Vector3(sin(a) * r * 0.85, cos(a) * r * 0.85, -0.06), Vector3(0.02, 0.02, 0.006))
	for hand in [[hour / 12.0, 0.55, 0.028], [fmod(hour, 1.0), 0.8, 0.016]]:
		_items.box(black(), f * Transform3D(Basis(Vector3.BACK, TAU * hand[0]), Vector3(0, 0, -0.064)).translated_local(Vector3(0, r * hand[1] * 0.45, 0)), Vector3(hand[2], r * hand[1], 0.006))


## A framed mirror on a wall; `broken` leaves cracks across it.
func _mirror(x: float, y: float, z: float, yaw: float, w: float, h: float, broken := false) -> void:
	var f := X(x, y, z, yaw)
	lbox(_items, gold(), f, Vector3(0, 0, -0.02), Vector3(w + 0.14, h + 0.14, 0.04))
	lbox(_items, M("HotelMirror", Color(0.25, 0.27, 0.28), 0.05), f, Vector3(0, 0, -0.045), Vector3(w, h, 0.012))
	if broken:
		for i in 6:
			_items.box(crack(), f * Transform3D(Basis(Vector3.BACK, i * 0.55), Vector3(0.1 * w, 0.08 * h, -0.053)).translated_local(Vector3(0, h * 0.17, 0)), Vector3(0.006, h * 0.34, 0.003))


func _floor_lamp(x: float, y: float, on := true) -> void:
	cyl(_furn, brass(), x, y, 0.0, 0.16, 0.03, 14)
	cyl(_furn, brass(), x, y, 0.03, 0.016, 1.45, 8)
	cyl(_items, M("OvShadeOn", Color(0.9, 0.75, 0.55), 0.6, 0.6) if on else M("OvShadeOff", Color(0.9, 0.75, 0.55), 0.6), x, y, 1.4, 0.24, 0.28, 16, 0.15)


func _candle(x: float, y: float, z: float, h: float, lit := true) -> void:
	cyl(_items, ceramic(), x, y, z, 0.035, h, 8)
	if lit:
		cyl(_items, M("LanternGlow", Color(1.0, 0.75, 0.4), 0.3, 3.0), x, y, z + h, 0.014, 0.05, 6, 0.0)


# --- Lobby floor ------------------------------------------------------------------------------

func _lobby_more() -> void:
	_lz = F2
	use("HotelLobbyMore")
	var s := MID + T
	var n := HY1 - T
	for x in [-60.0, -53.4, -46.4, -42.8, -34.8]:
		_pilaster(x, s, 0.0, DECK_H)
		_sconce(x, s + 0.1, 2.0, 0.0, x != -53.4)
	for x in [-60.0, -54.6, -47.6, -42.6, -32.4]:
		_pilaster(x, n, PI, DECK_H)
		_sconce(x, n - 0.1, 2.0, PI, x != -42.6)
	# The time everywhere else, over the end of the desk.
	for c in [[-46.0, "PARIS", 6.8], [-45.1, "TOKYO", 2.8], [-44.2, "HERE", 11.98]]:
		_clock(c[0], n - 0.03, 2.55, PI, c[2])
		label(c[1], c[0], n - 0.06, 2.1, 0.0, Color(0.95, 0.75, 0.3), 26)
	# Brass posts and red rope in front of the desk; one's down.
	for i in 5:
		var px := -41.2 + i * 1.5
		if i == 3:
			_items.cyl(brass(), X(px, -25.2, 0.05, 0.6) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), 0.02, 0.02, 0.95, 8)
			continue
		cyl(_items, brass(), px, -25.2, 0.0, 0.15, 0.03, 14)
		cyl(_items, brass(), px, -25.2, 0.03, 0.022, 0.92, 8)
		cyl(_items, brass(), px, -25.2, 0.95, 0.045, 0.06, 10, 0.02)
		if i < 2:
			for j in 6:
				var a := j / 6.0
				var c := (j + 1) / 6.0
				seg(_items, velvet(), Vector3(px + a * 1.5, -25.2, 0.88 - 1.1 * a * (1.0 - a)), Vector3(px + c * 1.5, -25.2, 0.88 - 1.1 * c * (1.0 - c)), 0.045, 0.045)
	# What's where, by the way in; a rack of leaflets.
	var f := X(-31.0, -23.6, 0.0, PI * 0.5)
	lbox(_furn, walnut(), f, Vector3(0, 1.75, 0.27), Vector3(1.5, 1.5, 0.06))
	lbox(_furn, gold(), f, Vector3(0, 2.52, 0.25), Vector3(1.6, 0.05, 0.1))
	var lines := ["SKY LOUNGE  4", "BALLROOM  4", "ROOMS  3", "SUITE  3", "LAST CALL BAR  2", "RECEPTION  2"]
	for i in lines.size():
		label(lines[i], -30.79, -23.6, 2.33 - i * 0.22, -PI * 0.5, Color(0.95, 0.8, 0.45), 34)
	# A marble compass set in the carpet, half under the runner.
	for r in [[1.9, gold(), 0.004], [1.82, dark_marble(), 0.005]]:
		cyl(_items, r[1], -44.6, -27.0, 0.0, r[0], r[2], 40)
	_rug(-33.0, -30.9, 3.8, 2.4, Color(0.3, 0.05, 0.07), Color(0.1, 0.05, 0.08))
	_floor_lamp(-34.9, -32.2)
	# Post nobody collected, and keys on the floor behind the desk.
	for i in 14:
		box(_items, paper(), -37.8 + rng.randf_range(-2.6, 2.6), -22.4 + rng.randf_range(-0.6, 0.6), 0.0, 0.22, 0.12, 0.006, rng.randf() * TAU)
	for i in 6:
		box(_items, brass(), -37.8 + rng.randf_range(-2.2, 2.2), -22.5 + rng.randf_range(-0.5, 0.5), 0.0, 0.05, 0.14, 0.012, rng.randf() * TAU)
	# The back lobby: beams like the front's, a bench by the telephones.
	var beam := M("HotelBeam", Color(0.19, 0.1, 0.06), 0.5, 0.0, true)
	for y in [-31.0, -27.0, -23.0]:
		box(_ceil, beam, -58.0, y, DECK_H - 0.3, 4.8, 0.35, 0.27)
		box(_ceil, gold(), -58.0, y, DECK_H - 0.32, 4.8, 0.4, 0.02)
	_mirror(-48.9, n - 0.02, 2.0, PI, 1.0, 1.5, true)
	_radiator(-52.4, n - 0.12, PI, 1.4)
	_lz = 0.0


func _bar_more() -> void:
	_lz = F2
	use("HotelBarMore")
	var s := HY0 + T
	var n := MID - T
	var beam := M("HotelBeam", Color(0.19, 0.1, 0.06), 0.5, 0.0, true)
	for y in [-40.6, -37.4, -34.4]:
		box(_ceil, beam, (BAR_X + HX1) * 0.5, y, ROOM_H - 0.16, HX1 - BAR_X - 0.3, 0.22, 0.16)
	for x in [-45.4, -43.0]:
		_pilaster(x, s, 0.0, ROOM_H)
		_sconce(x, s + 0.1, 1.95, 0.0)
	for x in [-45.4, -35.4, -32.0]:
		_pilaster(x, n, PI, ROOM_H)
		_sconce(x, n - 0.1, 1.95, PI, x != -35.4)
	# The jukebox, still glowing.
	var jf := X(-40.2, s + 0.32, 0.0, 0.0)
	lbox(_furn, walnut(), jf, Vector3(0, 0.55, 0), Vector3(0.9, 1.1, 0.55))
	_furn.cyl(walnut(), jf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 1.1, 0.275)), 0.45, 0.45, 0.55, 24)
	for g in [[0.41, Color(1.0, 0.35, 0.15)], [0.35, Color(1.0, 0.75, 0.2)]]:
		_items.cyl(M("HotelJuke%s" % (g[1] as Color).to_html(false), g[1], 0.3, 1.6), jf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 1.1, -0.27)), g[0], g[0], 0.02 + (0.41 - g[0]) * 0.2, 24)
	_items.cyl(black(), jf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 1.1, -0.27)), 0.29, 0.29, 0.04, 24)
	for i in 5:
		lbox(_items, chrome(), jf, Vector3(-0.28 + i * 0.14, 0.45, -0.285), Vector3(0.03, 0.6, 0.02))
	lbox(_items, M("HotelJukeKeys", Color(1.0, 0.9, 0.7), 0.4, 0.8), jf, Vector3(0, 0.86, -0.29), Vector3(0.7, 0.1, 0.02))
	_furn.solid(jf.translated_local(Vector3(0, 0.77, 0)), Vector3(0.9, 1.54, 0.55))
	# Regulars, in frames by the door to the laundry; darts, thrown badly.
	for i in 6:
		var y := -35.4 + (i % 3) * 0.6
		var z := 1.65 + (i / 3) * 0.55
		var pf := X(BAR_X + T + 0.02, y, z, -PI * 0.5)
		lbox(_items, dark_wood(), pf, Vector3(0, 0, -0.015), Vector3(0.42, 0.46, 0.03))
		lbox(_items, M("HotelPhoto%d" % (i % 2), [Color(0.45, 0.4, 0.32), Color(0.35, 0.33, 0.3)][i % 2], 0.6), pf, Vector3(0, 0, -0.032), Vector3(0.34, 0.38, 0.006))
		lbox(_items, black(), pf, Vector3(0, -0.06, -0.036), Vector3(0.14, 0.2, 0.004))
		lbox(_items, black(), pf, Vector3(0, 0.09, -0.036), Vector3(0.09, 0.1, 0.004))
	var df := X(-33.7, n - 0.02, 1.75, PI) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	for r in [[0.3, black(), 0.03], [0.23, linen(), 0.034], [0.16, black(), 0.037], [0.1, M("OvRed", Color(0.5, 0.03, 0.04), 0.5), 0.04], [0.03, gold(), 0.044]]:
		_items.cyl(r[1], df, r[0], r[0], r[2], 24)
	for i in 4:
		lbox(_items, brass(), X(-33.7 + rng.randf_range(-0.4, 0.4), n - 0.02, 1.75 + rng.randf_range(-0.35, 0.3), PI), Vector3(0, 0, -0.09), Vector3(0.012, 0.012, 0.14))
	# A till with its drawer out, beer taps, the slate.
	box(_furn, M("HotelTill", Color(0.3, 0.25, 0.16), 0.35, 0.0, true), -30.85, -36.0, 0.95, 0.36, 0.5, 0.34)
	box(_items, black(), -31.12, -36.0, 0.98, 0.25, 0.42, 0.08)
	for i in 3:
		cyl(_items, chrome(), -33.35, -38.4 + i * 0.22, 1.08, 0.025, 0.26, 8)
		box(_items, [velvet(), gold(), black()][i], -33.35, -38.4 + i * 0.22, 1.34, 0.05, 0.05, 0.18)
	box(_items, black(), -33.0, s + 0.03, 1.5, 1.5, 0.03, 0.75)
	label("TONIGHT: EVERYTHING MUST GO", -33.0, s + 0.05, 1.9, PI, Color(0.85, 0.85, 0.8), 22)
	_rug(-41.2, -36.6, 2.6, 2.0, Color(0.05, 0.14, 0.11), Color(0.08, 0.2, 0.16), 0.15)
	lamp("HotelJukebox", -40.2, s + 1.1, 1.2, Color(1.0, 0.5, 0.2), 0.9, 4.0)
	_lz = 0.0


func _laundry_more() -> void:
	_lz = F2
	use("HotelLaundryMore")
	var n := MID - T
	var duct := M("HotelDuct", Color(0.55, 0.57, 0.58), 0.4, 0.0, true)
	# A square duct along the ceiling with vents, sprinklers.
	box(_ceil, duct, -53.2, -34.6, ROOM_H - 0.42, 13.6, 0.5, 0.4)
	for i in 8:
		box(_ceil, steel(), -59.4 + i * 1.75, -34.6, ROOM_H - 0.43, 0.06, 0.54, 0.43)
		box(_items, black(), -58.5 + i * 1.75, -34.86, ROOM_H - 0.34, 0.6, 0.02, 0.22)
	# A rail of uniforms that nobody will wear on Monday.
	seg(_items, chrome(), Vector3(-47.6, -34.9, 1.75), Vector3(-47.6, -33.4, 1.75), 0.035, 0.035)
	for y in [-34.9, -33.4]:
		cyl(_items, chrome(), -47.6, y, 0.0, 0.018, 1.75, 6)
	for i in 9:
		box(_items, M("HotelUniform%d" % (i % 2), [Color(0.35, 0.04, 0.06), Color(0.08, 0.08, 0.1)][i % 2], 0.95), -47.6, -34.8 + i * 0.16, 0.75, 0.46, 0.08, 0.95)
	# An ironing board, burnt through; powder and bleach on the wall by the machines.
	box(_items, linen(), -57.8, -33.7, 0.86, 1.3, 0.36, 0.04)
	box(_items, black(), -57.6, -33.7, 0.9, 0.24, 0.14, 0.006)
	box(_items, steel(), -57.55, -33.7, 0.905, 0.22, 0.12, 0.1)
	for e in [-0.4, 0.4]:
		seg(_items, steel(), Vector3(-57.8 + e, -33.7, 0.0), Vector3(-57.8 - e, -33.7, 0.86), 0.03, 0.03)
	box(_furn, steel(), -48.6, HY0 + T + 0.2, 1.7, 2.6, 0.36, 0.03)
	for i in 9:
		box(_items, M("HotelSoap%d" % (i % 3), [Color(0.7, 0.35, 0.1), Color(0.15, 0.35, 0.6), Color(0.75, 0.75, 0.7)][i % 3], 0.6), -49.7 + i * 0.27, HY0 + T + 0.2, 1.73, 0.2, 0.14, rng.randf_range(0.22, 0.34))
	# The clock they punched, cards still in the rack.
	box(_furn, M("HotelCartGrey", Color(0.4, 0.42, 0.42), 0.6, 0.0, true), -53.7, n - 0.1, 1.2, 0.36, 0.2, 0.46)
	_clock(-53.7, n - 0.2, 1.52, PI, 11.98, 0.1)
	for i in 10:
		box(_items, paper(), -53.95 - (i % 2) * 0.12, n - 0.03, 1.15 + (i / 2) * 0.12, 0.09, 0.02, 0.1)
	# Drains, a wet trail between them, yellow lines round the machines.
	for x in [-56.5, -51.0]:
		box(_items, black(), x, -38.6, 0.0, 0.4, 0.4, 0.006)
		for i in 5:
			box(_items, steel(), x - 0.16 + i * 0.08, -38.6, 0.0, 0.03, 0.38, 0.009)
	box(_items, M("DeckPaintYellow", Color(0.85, 0.68, 0.1), 0.8, 0.0, true), -54.1, -40.5, 0.0, 8.2, 0.08, 0.004)
	for i in 9:
		box(_items, dirty_linen(), rng.randf_range(-58.5, -48.0), rng.randf_range(-39.8, -36.0), 0.0, 0.6, 0.45, 0.03, rng.randf() * TAU)
	_lz = 0.0


# --- Room floor ----------------------------------------------------------------------------------

func _301_more() -> void:
	_lz = F3
	use("Hotel301More")
	_rug(-34.0, -37.4, 2.6, 3.4, Color(0.1, 0.14, 0.22), Color(0.2, 0.16, 0.1), 0.05)
	_fan(-34.2, -37.6, ROOM_H, 0.4)
	_radiator(-32.6, HY0 + T + 0.12, 0.0, 0.7)
	_mirror(-36.6, MID - T - 0.02, 1.7, PI, 0.6, 1.2, true)
	_floor_lamp(-37.3, -34.0, false)
	# Boards, a hammer and nails: he ran out of time.
	for i in 5:
		box(_items, plank(), -35.6 + rng.randf_range(-0.3, 0.3), -39.8 + i * 0.05, 0.01 + i * 0.036, 1.5, 0.18, 0.034, rng.randf_range(-0.3, 0.3))
	box(_items, walnut(), -33.0, -40.2, 0.0, 0.32, 0.035, 0.03, 0.7)
	box(_items, steel(), -32.88, -40.1, 0.0, 0.05, 0.14, 0.045, 0.7)
	for i in 14:
		box(_items, steel(), -33.2 + rng.randf_range(-0.6, 0.6), -40.0 + rng.randf_range(-0.4, 0.4), 0.0, 0.05, 0.006, 0.006, rng.randf() * TAU)
	_lz = 0.0


func _302_more() -> void:
	_lz = F3
	use("Hotel302More")
	_rug(-41.8, -36.4, 3.2, 2.4, Color(0.32, 0.1, 0.06), Color(0.16, 0.1, 0.06), -0.06)
	_fan(-41.0, -36.4, ROOM_H, 1.1, true)
	_radiator(-39.9, HY0 + T + 0.12, 0.0, 1.0)
	painting(-39.6, MID - T - 0.02, 1.9, PI, 1.1, 0.7, Color(0.4, 0.35, 0.3), -0.1)
	# Weeks of room service round the chair.
	for i in 5:
		var x := -43.4 + rng.randf_range(-0.8, 1.2)
		var y := -36.7 + rng.randf_range(-0.5, 0.6)
		box(_items, M("HotelBox", Color(0.55, 0.42, 0.26), 0.9, 0.0, true), x, y, 0.013, 0.36, 0.36, 0.045, rng.randf() * TAU)
	for i in 4:
		plate(-42.4 + rng.randf_range(-0.7, 0.7), -38.0 + rng.randf_range(-0.4, 0.4), 0.0)
	# Tiles off the bathroom wall, a curtain half down.
	seg(_items, chrome(), Vector3(-44.45, -41.85, 2.1), Vector3(-44.45, -39.9, 2.1), 0.03, 0.03)
	for i in 6:
		box(_items, M("HotelShowerCurtain", Color(0.6, 0.64, 0.6), 0.7, 0.0, true), -44.43 + (0.03 if i % 2 else -0.03), -41.7 + i * 0.13, 0.5 + i * 0.12, 0.02, 0.14, 1.58 - i * 0.12)
	_lz = 0.0


## 303: whoever was in here was waiting for something.
func _303_more() -> void:
	_lz = F3
	use("Hotel303More")
	var c := Vector2(-38.4, -23.9)
	var chalk := M("HotelChalk", Color(0.62, 0.6, 0.55), 1.0)
	ring(_items, chalk, c.x, c.y, 0.0, 1.05, 1.05, 32, 0.04, 0.007)
	ring(_items, chalk, c.x, c.y, 0.0, 0.85, 0.85, 32, 0.025, 0.007)
	for i in 4:
		var a := PI * 0.25 + i * PI * 0.5
		var a2 := a + PI * 0.5
		var p := c + Vector2(cos(a), sin(a)) * 0.85
		var q := c + Vector2(cos(a2), sin(a2)) * 0.85
		box(_items, chalk, (p.x + q.x) * 0.5, (p.y + q.y) * 0.5, 0.0, p.distance_to(q), 0.025, 0.007, atan2(q.y - p.y, q.x - p.x))
	for i in 9:
		var a := TAU * i / 9.0
		_candle(c.x + cos(a) * 1.05, c.y + sin(a) * 1.05, 0.0, rng.randf_range(0.05, 0.2), i % 3 != 1)
	cards(c.x - 0.05, c.y, 0.008, 0.3, 4)
	_fan(-34.6, -23.8, ROOM_H, 0.2, true)
	_radiator(-36.7, HY1 - T - 0.12, PI, 0.8)
	label("IT KNOCKS FROM INSIDE", -33.4, R303[1] + T + 0.05, 2.2, PI, Color(0.55, 0.02, 0.02), 34)
	_lz = 0.0


func _suite_more() -> void:
	_lz = F3
	use("HotelSuiteMore")
	var s := HY0 + T
	var n := MID - T
	var beam := M("HotelBeam", Color(0.19, 0.1, 0.06), 0.5, 0.0, true)
	for y in [-40.4, -36.4]:
		box(_ceil, beam, (HX0 + SUITE_X) * 0.5, y, ROOM_H - 0.16, SUITE_X - HX0 - 0.3, 0.25, 0.16)
		box(_ceil, gold(), (HX0 + SUITE_X) * 0.5, y, ROOM_H - 0.18, SUITE_X - HX0 - 0.3, 0.3, 0.02)
	for x in [-56.2, -50.0, -46.4]:
		_pilaster(x, s, 0.0, ROOM_H)
		_sconce(x, s + 0.1, 1.95, 0.0, x != -50.0)
	for x in [-56.3, -51.4, -46.2]:
		_pilaster(x, n, PI, ROOM_H)
		_sconce(x, n - 0.1, 1.95, PI)
	# Marble round the tub, a mirror on the ceiling over the bed (it would be).
	box(_items, _suite_marble(), -58.7, -40.25, 0.0, 3.1, 3.1, 0.008)
	box(_items, gold(), -58.7, -38.68, 0.0, 3.1, 0.05, 0.011)
	box(_items, gold(), -57.13, -40.25, 0.0, 0.05, 3.1, 0.011)
	cyl(_items, gold(), -58.7, -36.6, ROOM_H - 0.03, 1.2, 0.03, 32)
	cyl(_items, M("HotelMirror", Color(0.25, 0.27, 0.28), 0.05), -58.7, -36.6, ROOM_H - 0.04, 1.12, 0.03, 32)
	_mirror(HX0 + T + 0.02, -40.25, 1.75, -PI * 0.5, 1.6, 1.2, true)
	_boarded(-48.0, s, 0.7, 0.0, 1.5, 2.0)
	# Glasses in a tower on the bar, the top ones gone.
	for lvl in 3:
		for i in 4 - lvl:
			for j in 4 - lvl:
				if lvl == 2 and i + j > 1:
					continue
				cyl(_items, glass(), -52.55 + (i + lvl * 0.5) * 0.08, -33.62 + (j + lvl * 0.5) * 0.08, 1.05 + lvl * 0.1, 0.015, 0.1, 8, 0.036)
	_floor_lamp(-46.0, -33.6)
	_radiator(SUITE_X - T - 0.12, -36.6, PI * 0.5, 0.9)
	painting(SUITE_X - T - 0.02, -33.9, 1.9, PI * 0.5, 1.0, 0.8, Color(0.4, 0.3, 0.5))
	_lz = 0.0


func _suite_marble() -> Material: return M("HotelTowerMarble", Color(0.42, 0.38, 0.35), 0.35, 0.0, true)


## The hotel's rooms can't be seen from the far side of the map, so they aren't drawn
## there. Its front, roof and tower always are.
func _cull_far() -> void:
	for parent: Node in [b._props, b._decor]:
		for n in parent.get_children():
			var mi := n as MeshInstance3D
			var name := String(n.name)
			if mi and name.begins_with("OvHotel") and not name.begins_with("OvHotelFront") and not name.begins_with("OvHotelTower"):
				mi.visibility_range_end = 48.0
				mi.visibility_range_end_margin = 2.0


## Lamps sorted by floor, for hotel_floor_lamps.gd to switch off where nobody can see
## them. "from" and "to" are the camera heights they show between; the stairwell shows
## the lobby to the gallery, and the spiral shows the top floor to whoever is on it.
## Lamps on the stairs themselves stay out of this.
func _floor_lamps() -> void:
	var eye := 1.7
	var groups := {
		"LowRooms": [-100.0, F2 + 2.6 + eye, ["HotelBar", "HotelBarTables", "HotelLaundry", "HotelJukebox", "HotelBackLobby"]],
		"Lobby": [-100.0, F3 + 1.0 + eye, ["HotelReception"]],
		"Rooms": [F2 + 1.0 + eye, F4 - 1.0 + eye, ["Hotel301", "Hotel302TV", "Hotel303", "HotelSuite", "HotelSuiteBed", "HotelVending"]],
		"Gallery": [-100.0, F4 - 1.0 + eye, ["HotelLanding", "HotelGalleryW"]],
		"TopFloor": [F3 + 1.0 + eye, 100.0, ["HotelSkyW", "HotelSkyE", "HotelBallroom", "HotelBallroomBand", "HotelSkylight", "HotelOffice", "HotelScreens", "HotelOwner", "HotelVanity"]],
	}
	var top := Node3D.new()
	top.name = "HotelFloorLamps"
	top.set_script(load("res://scripts/world/hotel_floor_lamps.gd"))
	b._add(b._root, top)
	top.set("footprint", Rect2(-71.6, -HY1 - 0.2, HX1 + 71.6, HY1 - HY0 + 0.4))
	for g: String in groups:
		var node := Node3D.new()
		node.name = g
		node.set_meta("from", groups[g][0])
		node.set_meta("to", groups[g][1])
		b._add(top, node)
		for n: String in groups[g][2]:
			var found: Array[Node] = b._root.find_children(n, "OmniLight3D", true, false)
			var l: Node = found[0] if found else null
			if l == null:
				push_error("no lamp %s" % n)
				continue
			l.owner = null
			l.get_parent().remove_child(l)
			b._add(node, l)
