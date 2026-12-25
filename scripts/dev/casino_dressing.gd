extends "res://scripts/dev/casino_hallways.gd"
## More furniture and architecture for the big rooms, run by build_casino_map.gd
## after the hallways (with its own random numbers, so nothing else moves): columns,
## rugs, seating along the bare walls, a craps table, the prize car, security's racks
## and briefing table, the lounge's carpets.
##
## Coordinates are the plan's (x east, y north), like casino_overhaul.gd. On a wall,
## wall() sets where it starts and which way it runs, with the room on the left; then
## `a` is metres along it, as in the hallways; what hangs there is centred on
## the papered panels (_panels has them). Everything that collides leaves at least
## 2 m to pass on every side, or stands right against a wall.


func build() -> void:
	rng.seed = 7117
	_lamps = b._root.get_node("OverhaulLamps")
	_lobby_more()
	_main_more()
	_slots_more()
	_pit_more()
	_security_more()
	_offices_more()
	_lounge_more()
	_finish()


func room(name: String) -> void:
	use("Dress" + name)
	_off = b.SHIFT[name]
	_name = name
	_h = H


func wall(x: float, y: float, dir: Vector2) -> void:
	_org = Vector2(x, y) + Vector2(-dir.y, dir.x) * 0.15
	_dir = dir
	_hw = 0.0


# --- Pieces ----------------------------------------------------------------------------

## A free-standing column: marble with gilt bands, or (plain) painted concrete.
func column(x: float, y: float, h: float, plain := false) -> void:
	if plain:
		box(_furn, concrete(), x, y, 0.0, 0.6, 0.6, h)
		box(_furn, M("OvKick", Color(0.16, 0.17, 0.17), 0.6), x, y, 0.0, 0.64, 0.64, 0.14)
		for z in [0.9, 1.0]:
			box(_furn, M("OvHazardY", Color(0.85, 0.65, 0.05), 0.7, 0.0, true) if z < 0.95 else black(), x, y, z, 0.62, 0.62, 0.1)
		solid(x, y, 0.0, 0.62, 0.62, h)
		return
	box(_furn, dark_marble(), x, y, 0.0, 0.86, 0.86, 0.22)
	cyl(_furn, gold(), x, y, 0.22, 0.4, 0.07, 20, 0.36)
	cyl(_furn, marble(), x, y, 0.29, 0.32, h - 0.95, 20, 0.28)
	for i in 10:   # flutes
		var a := TAU * i / 10.0
		box(_furn, M("HallFlute", Color(0.42, 0.4, 0.37), 0.4, 0.0, true), x + cos(a) * 0.292, y + sin(a) * 0.292, 1.35, 0.045, 0.05, h - 2.3, a + PI * 0.5)
	cyl(_furn, gold(), x, y, 1.2, 0.335, 0.07, 20)
	cyl(_furn, gold(), x, y, h - 0.72, 0.31, 0.06, 20)
	cyl(_furn, marble(), x, y, h - 0.66, 0.29, 0.34, 20, 0.44)
	box(_furn, gold(), x, y, h - 0.32, 0.92, 0.92, 0.06)
	box(_furn, dark_marble(), x, y, h - 0.26, 0.98, 0.98, 0.26)
	solid(x, y, 0.0, 0.7, 0.7, h)
	solid(x, y, 0.0, 0.7, 0.7, h, PI * 0.25)


## A round velvet settee built round a column.
func settee(x: float, y: float) -> void:
	var f := X(x, y, 0.0)
	cyl(_furn, null, x, y, 0.0, 1.12, 0.12, 28)
	cyl(_furn, null, x, y, 0.12, 1.2, 0.26, 28)
	cyl(_furn, null, x, y, 0.38, 1.17, 0.07, 28, 1.08)
	cyl(_furn, null, x, y, 1.05, 0.54, 0.04, 28)
	cyl(_furn, null, x, y, 0.45, 0.66, 0.6, 28, 0.5)
	var v := velvet()
	var cord := piping(v)
	_furn.lathe(dark_wood(), f, [Vector2(1.10, 0.05), Vector2(1.14, 0.07), Vector2(1.14, 0.11), Vector2(1.17, 0.14)], 36)
	_furn.lathe(v, f, [Vector2(1.15, 0.13), Vector2(1.18, 0.16), Vector2(1.185, 0.30), Vector2(1.15, 0.33), Vector2(1.10, 0.335)], 36)
	for i in 12:   # a wedge of a cushion each
		var rows: Array = []
		for r in 8:
			var q: Vector2 = [Vector2(1.15, 0.33), Vector2(1.195, 0.355), Vector2(1.205, 0.395), Vector2(1.18, 0.44), Vector2(1.10, 0.465), Vector2(0.9, 0.468), Vector2(0.7, 0.45), Vector2(0.60, 0.43)][r]
			var row: Array = []
			for c in 6:
				var u := c / 5.0
				var a := TAU * (i + 0.012 + u * 0.976) / 12.0
				var puffed := 1.0 - pow(absf(u * 2.0 - 1.0), 5.0)
				row.append(f * Vector3(cos(a) * (q.x - 0.03 * (1.0 - puffed)), q.y - (0.05 if r > 2 else 0.0) * (1.0 - puffed), sin(a) * (q.x - 0.03 * (1.0 - puffed))))
			rows.append(row)
		_furn.sheet(rows)
		_furn.flush(v, f * Vector3(0, 0.2, 0))
	var pipe: Array = []
	for i in 48:
		pipe.append(f * Vector3(cos(TAU * i / 48.0) * 1.19, 0.338, sin(TAU * i / 48.0) * 1.19))
	_furn.tube(cord, pipe, 0.007, 4, true)
	var back: Array = []
	for r in 13:
		var row: Array = []
		var t := r / 12.0
		for c in 97:
			var a := TAU * (c % 96) / 96.0
			var p := c / 4.0
			var q := t * 3.0
			var fold := absf(sin(PI * (p + q) * 0.5)) * absf(sin(PI * (p - q) * 0.5))
			var rad := lerpf(0.635, 0.505, t) + 0.045 * pow(fold, 0.45) * smoothstep(0.0, 0.12, minf(t, 1.0 - t))
			row.append(f * Vector3(cos(a) * rad, lerpf(0.42, 1.05, t), sin(a) * rad))
		back.append(row)
	_furn.sheet(back)
	_furn.flush(v, f * Vector3(0, 0.7, 0))
	_furn.lathe(dark_wood(), f, [Vector2(0.54, 1.03), Vector2(0.565, 1.045), Vector2(0.565, 1.075), Vector2(0.54, 1.09), Vector2(0.36, 1.09)], 36)
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		_furn.lathe(brass(), f.translated_local(Vector3(cos(a) * 1.08, 0, sin(a) * 1.08)), [Vector2(0.02, 0), Vector2(0.036, 0.02), Vector2(0.036, 0.045), Vector2(0.022, 0.065), Vector2(0.03, 0.09)], 8)
	for k in 3:
		solid(x, y, 0.0, 2.0, 1.2, 0.47, PI * k / 3.0)


## A flat rug: a field, a wide border, a gilt line, medallions down the middle.
func rug(x: float, y: float, w: float, d: float, field: Color, edge: Color, z := 0.0) -> void:
	var line := M("OvRunnerGold", Color(0.65, 0.5, 0.2), 0.7, 0.0, true)
	box(_items, M("HallRug%s" % edge.to_html(false), edge, 0.95, 0.0, true), x, y, z, w, d, 0.005)
	box(_items, line, x, y, z, w - 0.7, d - 0.7, 0.0065)
	box(_items, M("HallRug%s" % field.to_html(false), field, 0.95, 0.0, true), x, y, z, w - 0.84, d - 0.84, 0.008)
	var along := w >= d
	var n := maxi(1, int(maxf(w, d) / 2.6))
	for i in n:
		var o := (i - (n - 1) * 0.5) * 2.6
		var mx := x + (o if along else 0.0)
		var my := y + (0.0 if along else o)
		var s := minf(1.5, minf(w, d) * 0.4)
		box(_items, line, mx, my, z, s, s, 0.0095, PI * 0.25)
		box(_items, M("HallRug%s" % edge.to_html(false), edge, 0.95, 0.0, true), mx, my, z, s - 0.12, s - 0.12, 0.011, PI * 0.25)
		box(_items, line, mx, my, z, s * 0.42, s * 0.42, 0.0125)
	for e in [-1.0, 1.0]:   # studs of colour along the border
		for i in int(w / 0.6):
			box(_items, line, x - w * 0.5 + 0.3 + i * 0.6, y + e * (d * 0.5 - 0.17), z, 0.1, 0.1, 0.0065, PI * 0.25)
		for i in int(d / 0.6):
			box(_items, line, x + e * (w * 0.5 - 0.17), y - d * 0.5 + 0.3 + i * 0.6, z, 0.1, 0.1, 0.0065, PI * 0.25)


## A longcase clock, stopped at ten past two.
func clock(a: float) -> void:
	var f := W(a, 1.0)
	var walnut := M("OvWalnut", Color(0.22, 0.12, 0.065), 0.45, 0.0, true)
	lbox(_furn, walnut, f, Vector3(0, 0.25, -0.2), Vector3(0.6, 0.5, 0.38))
	lbox(_furn, walnut, f, Vector3(0, 1.05, -0.18), Vector3(0.44, 1.1, 0.3))
	lbox(_furn, walnut, f, Vector3(0, 1.95, -0.2), Vector3(0.6, 0.7, 0.38))
	lbox(_furn, gold(), f, Vector3(0, 2.33, -0.2), Vector3(0.68, 0.06, 0.44))
	lbox(_furn, gold(), f, Vector3(0, 1.6, -0.2), Vector3(0.64, 0.04, 0.41))
	lbox(_items, black(), f, Vector3(0, 1.05, -0.335), Vector3(0.28, 0.86, 0.01))
	_items.cyl(brass(), f * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.05, 0.78, -0.33)), 0.08, 0.08, 0.02, 14)
	lbox(_items, brass(), f, Vector3(0.025, 1.1, -0.343), Vector3(0.012, 0.6, 0.006))
	_items.cyl(M("HallDial", Color(0.85, 0.8, 0.66), 0.6), f * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 1.97, -0.385)), 0.23, 0.23, 0.02, 24)
	for h in [[-1.13, 0.11, 0.022], [-1.05, 0.17, 0.014]]:
		lbox(_items, black(), f * Transform3D(Basis(Vector3.BACK, h[0]), Vector3(0, 1.97, -0.41)), Vector3(0, h[1] * 0.5, 0), Vector3(h[2], h[1], 0.004))
	_furn.solid(f.translated_local(Vector3(0, 1.15, -0.2)), Vector3(0.62, 2.3, 0.4))


## A gilt mirror, its glass cracked.
func mirror(a: float, z: float, w: float, h: float) -> void:
	var f := W(a, 1.0, z)
	lbox(_furn, M("HallMirror", Color(0.3, 0.33, 0.35), 0.06), f, Vector3(0, 0, -0.03), Vector3(w, h, 0.03))
	for e in [-1.0, 1.0]:
		lbox(_furn, gold(), f, Vector3(0, e * (h * 0.5 + 0.04), -0.05), Vector3(w + 0.18, 0.09, 0.07))
		lbox(_furn, gold(), f, Vector3(e * (w * 0.5 + 0.04), 0, -0.05), Vector3(0.09, h, 0.07))
	for i in 7:
		var t := rng.randf() * TAU
		var l := rng.randf_range(0.2, 0.5) * minf(w, h)
		lbox(_items, black(), f * Transform3D(Basis(Vector3.BACK, t), Vector3(w * 0.12, h * 0.1, -0.046)), Vector3(l * 0.5, 0, 0), Vector3(l, 0.005, 0.002))


## A craps table: a long felt tub on turned legs, its layout marked out.
func craps(x: float, y: float, yaw: float) -> void:
	var f := X(x, y, 0.0, yaw)
	var walnut := M("OvWalnut", Color(0.22, 0.12, 0.065), 0.45, 0.0, true)
	var line := M("OvFeltLine", Color(0.9, 0.88, 0.8), 0.8)
	lbox(_furn, walnut, f, Vector3(0, 0.62, 0), Vector3(3.5, 0.3, 1.5))
	lbox(_furn, M("HallFelt", Color(0.05, 0.3, 0.13), 1.0), f, Vector3(0, 0.775, 0), Vector3(3.4, 0.02, 1.4))
	for e in [-1.0, 1.0]:
		lbox(_furn, walnut, f, Vector3(0, 0.9, e * 0.74), Vector3(3.6, 0.32, 0.09))
		lbox(_furn, walnut, f, Vector3(e * 1.76, 0.9, 0), Vector3(0.09, 0.32, 1.5))
		lbox(_furn, leather(), f, Vector3(0, 1.08, e * 0.76), Vector3(3.72, 0.06, 0.17))
		lbox(_furn, leather(), f, Vector3(e * 1.78, 1.08, 0), Vector3(0.17, 0.06, 1.6))
		for ez in [-1.0, 1.0]:
			_furn.cyl(walnut, f.translated_local(Vector3(e * 1.45, 0, ez * 0.55)), 0.07, 0.11, 0.5, 10)
		for k in 3:   # the boxes at either end
			lbox(_items, line, f, Vector3(e * (0.5 + k * 0.4), 0.787, 0), Vector3(0.014, 0.004, 1.1))
		lbox(_items, line, f, Vector3(e * 0.9, 0.787, 0.55), Vector3(0.8, 0.004, 0.014))
		lbox(_items, line, f, Vector3(e * 0.9, 0.787, -0.1), Vector3(0.8, 0.004, 0.014))
		lbox(_items, line, f, Vector3(e * 0.9, 0.787, -0.55), Vector3(0.8, 0.004, 0.014))
	for i in 12:
		_items.cyl(chip(rng.randi() % 6), f.translated_local(Vector3(rng.randf_range(-1.5, 1.5), 0.785, rng.randf_range(-0.55, 0.55))), 0.02, 0.02, rng.randf_range(0.01, 0.07), 8)
	for i in 2:
		lbox(_items, M("HallDie", Color(0.7, 0.05, 0.06), 0.2), f * Transform3D(Basis(Vector3.UP, i * 0.9), Vector3(0.1 + i * 0.12, 0.8, 0.2)), Vector3.ZERO, Vector3(0.03, 0.03, 0.03))
	lbox(_items, M("Rake", Color(0.45, 0.3, 0.15), 0.6), f * Transform3D(Basis(Vector3.UP, 0.5), Vector3(-0.3, 0.8, 0)), Vector3.ZERO, Vector3(1.1, 0.02, 0.025))
	_furn.solid(f.translated_local(Vector3(0, 0.55, 0)), Vector3(3.75, 1.1, 1.65))


## An armchair against a wall.
func armchair(a: float, turn := 0.0) -> void:
	var f := W(a, 1.0) * Transform3D(Basis(Vector3.UP, turn), Vector3(0, 0, -0.5))
	lbox(_furn, null, f, Vector3(0, 0.06, 0), Vector3(0.7, 0.12, 0.66))
	lbox(_furn, null, f, Vector3(0, 0.29, -0.02), Vector3(0.82, 0.34, 0.76))
	lbox(_furn, null, f, Vector3(0, 0.75, 0.3), Vector3(0.82, 0.75, 0.16))
	for e in [-1.0, 1.0]:
		lbox(_furn, null, f, Vector3(e * 0.38, 0.52, -0.02), Vector3(0.14, 0.22, 0.74))
		_furn.cyl(null, f * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(e * 0.38, 0.63, -0.39)), 0.085, 0.085, 0.72, 8)
	couch(f, 0.94, velvet(), 1, 0.84, 1.08)
	_furn.solid(f.translated_local(Vector3(0, 0.5, 0)), Vector3(0.92, 1.0, 0.82))


## A 19-inch rack of recorders, a few lights still on.
func rack(a: float) -> void:
	var f := W(a, 1.0)
	lbox(_furn, black(), f, Vector3(0, 1.0, -0.4), Vector3(0.72, 2.0, 0.76))
	for i in 9:
		var z := 0.24 + i * 0.195
		if rng.randf() < 0.15:
			continue
		lbox(_furn, M("HallUnit%d" % (i % 2), [Color(0.2, 0.21, 0.22), Color(0.29, 0.3, 0.31)][i % 2], 0.5), f, Vector3(0, z, -0.785), Vector3(0.62, 0.16, 0.02))
		for k in 5:
			var on := rng.randf()
			var m: Material = M("HallLedG", Color(0.2, 1.0, 0.4), 0.3, 2.5) if on < 0.45 else (M("HallLedR", Color(1.0, 0.2, 0.1), 0.3, 2.5) if on < 0.6 else black())
			lbox(_items, m, f, Vector3(-0.24 + k * 0.05, z, -0.798), Vector3(0.018, 0.018, 0.006))
		lbox(_items, black(), f, Vector3(0.16, z, -0.797), Vector3(0.24, 0.07, 0.004))
	for i in 3:   # cables spilling from the foot of it
		_floor.cyl(black(), f * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(rng.randf_range(-0.25, 0.25), 0.012, -0.75)), 0.012, 0.012, rng.randf_range(0.3, 0.7), 5)
	_furn.solid(f.translated_local(Vector3(0, 1.0, -0.4)), Vector3(0.72, 2.0, 0.8))


# --- Rooms --------------------------------------------------------------------------------

func _lobby_more() -> void:
	room("Lobby")
	for x in [-7.5, 7.5]:
		for y in [-13.6, -6.4]:
			column(x, y, H)
		settee(x, -13.6)
	# South wall, either side of the way in; the west end is the mystery box's.
	wall(0, -21, Vector2(1, 0))
	console(4.69, 1.0, 1.4, true)
	mirror(4.69, 2.2, 1.1, 1.5)
	armchair(8.75, 0.25)
	armchair(10.35, -0.3)
	wall_painting(9.56, 1.0, 2.25, 1.6, 1.1, Color(0.3, 0.35, 0.3))
	broken_plaster(-9.56, 1.0, 2.6, 1.0)   # the panel nearer the door has a window
	# North wall, west of the way to the casino.
	wall(0, 0, Vector2(-1, 0))
	clock(5.25)
	bench(9.75, 1.0, 1.7, velvet())
	wall_painting(9.75, 1.0, 2.25, 1.7, 1.1, Color(0.5, 0.35, 0.2))
	# East and west walls, south of the side doors.
	wall(12, -21, Vector2(0, 1))
	console(7.09, 1.0, 1.3, false)
	wall_painting(2.36, 1.0, 2.3, 1.6, 1.1, Color(0.5, 0.3, 0.2))
	wall(-12, 0, Vector2(0, -1))
	broken_plaster(5.81, 1.0, 2.4, 1.1)
	console(14.06, 1.0, 1.3, true)
	rug(-7.5, -13.6, 4.6, 4.6, Color(0.09, 0.13, 0.12), Color(0.3, 0.035, 0.045))
	rug(7.5, -13.6, 4.6, 4.6, Color(0.09, 0.13, 0.12), Color(0.3, 0.035, 0.045))


func _main_more() -> void:
	room("Main")
	_h = HIGH
	for x in [-6.4, 6.4]:
		column(x, 10.5, HIGH - 0.45)
	# The bare north-west corner: a craps table on its own carpet.
	rug(-11.0, 22.4, 6.6, 4.4, Color(0.05, 0.13, 0.09), Color(0.33, 0.05, 0.05))
	craps(-11.0, 22.4, 0.0)
	for s in [[-12.6, 20.7, false], [-9.6, 24.2, true], [-11.6, 24.0, false]]:
		stool(s[0], s[1], 0.0, M("StoolSeat", Color(0.30, 0.035, 0.055), 0.8, 0.0, true), s[2])
	wall(-18, 30, Vector2(0, -1))
	armchair(3.56, 0.2)
	console(5.06, 1.0, 1.2, true)
	armchair(6.56, -0.25)
	wall_painting(5.06, 1.0, 2.35, 1.9, 1.3, Color(0.35, 0.25, 0.15))
	broken_plaster(11.81, 1.0, 2.4, 1.2)
	bench(19.5, 1.0, 1.8, velvet())
	wall_painting(19.5, 1.0, 2.35, 1.8, 1.2, Color(0.3, 0.3, 0.4))
	wall(-18, 0, Vector2(1, 0))
	for a in [5.63, 30.38]:
		bench(a, 1.0, 1.8, velvet())
		wall_painting(a, 1.0, 2.35, 1.8, 1.2, Color(0.4, 0.25, 0.2))
	console(9.38, 1.0, 1.4, false)
	mirror(9.38, 2.3, 1.2, 1.5)
	console(26.63, 1.0, 1.4, true)
	mirror(26.63, 2.3, 1.2, 1.5)
	broken_plaster(1.88, 1.0, 2.5, 1.1)
	wall(18, 0, Vector2(0, 1))
	bench(7.5, 1.0, 1.8, velvet())
	wall_painting(7.5, 1.0, 2.35, 1.8, 1.2, Color(0.25, 0.35, 0.3))
	broken_plaster(18.19, 1.0, 2.4, 1.2)
	pool(-14.2, 25.6, 0.4, false)
	blood_trail(-14.2, 25.6, -16.8, 18.0, 16)
	for i in 26:
		var x := -11.0 + rng.randfn(0.0, 1.6)
		var y := 22.4 + rng.randfn(0.0, 1.3)
		cyl(_floor, chip(rng.randi() % 6), x, y, 0.012, 0.02, 0.004, 8)


func _slots_more() -> void:
	room("Slots")
	# The prize car, still roped off by the east wall. Somebody tried to drive it out.
	rug(-21.4, 22.2, 4.4, 6.6, Color(0.05, 0.05, 0.08), Color(0.32, 0.04, 0.2))
	_car(-21.4, 22.2, 0.08, M("HallPrizePaint", Color(0.5, 0.02, 0.05), 0.2))
	wall(-18, 0, Vector2(0, 1))
	lamp("PrizeCar", -20.6, 21.6, 3.3, Color(1.0, 0.86, 0.66), 3.6, 8.5)
	_light_box(18.19, 1.0, "WIN", "THIS CAR", Color(1.0, 0.8, 0.25), true)
	_light_box(24.94, 1.0, "TONIGHT", "ONLY", Color(1.0, 0.35, 0.75), true)
	_light_box(4.5, 1.0, "PENNY", "PARADISE", Color(0.3, 0.9, 1.0), true)
	_light_box(7.5, 1.0, "HOT", "7s", Color(1.0, 0.4, 0.2), false)
	bench(4.5, 1.0, 1.8, M("StoolSeat", Color(0.30, 0.035, 0.055), 0.8, 0.0, true))
	bench(7.5, 1.0, 1.8, M("StoolSeat", Color(0.30, 0.035, 0.055), 0.8, 0.0, true))
	broken_plaster(28.31, 1.0, 2.4, 1.1)
	# The south and north walls.
	wall(-45, 0, Vector2(1, 0))
	_light_box(4.67, 1.0, "DOUBLE", "DIAMONDS", Color(0.3, 0.9, 1.0), true)
	_light_box(18.79, 1.0, "FREE", "SPINS", Color(1.0, 0.35, 0.75), false)
	hall_plant(8.6, 1.0, 1.6)
	wall(-18, 30, Vector2(-1, 0))
	bench(5.06, 1.0, 1.8, M("StoolSeat", Color(0.30, 0.035, 0.055), 0.8, 0.0, true))
	bench(21.94, 1.0, 1.8, M("StoolSeat", Color(0.30, 0.035, 0.055), 0.8, 0.0, true))
	hall_plant(8.2, 1.0, 1.6)
	pool(-22.0, 17.2, 0.45)
	blood_trail(-22.0, 17.2, -21.6, 20.0, 9, true)


func _pit_more() -> void:
	room("Pit")
	for c in [[27.75, 9.75], [35.25, 9.75], [22.0, 18.0], [40.4, 17.4]]:
		column(c[0], c[1], H)
	# Each game on its own carpet.
	for x in [24.0, 31.5, 39.0]:
		for y in [6.5, 14.0]:
			rug(x, y, 4.6, 3.6, Color(0.045, 0.13, 0.08), Color(0.28, 0.035, 0.04))
	for x in [26.25, 36.75]:
		rug(x, 22.5, 8.0, 5.6, Color(0.05, 0.07, 0.16), Color(0.28, 0.035, 0.04))
	wall(45, 0, Vector2(0, 1))
	armchair(3.0, 0.2)
	console(4.5, 1.0, 1.2, true)
	armchair(6.0, -0.2)
	broken_plaster(13.5, 1.0, 2.4, 1.2)
	bench(25.5, 1.0, 1.8, leather())
	wall_painting(25.5, 1.0, 2.25, 1.8, 1.2, Color(0.15, 0.3, 0.2))
	wall(18, 0, Vector2(1, 0))
	bench(2.74, 1.0, 1.8, leather())
	_suits(2.74, 1.0)
	console(8.21, 1.0, 1.4, false)
	mirror(8.21, 2.25, 1.2, 1.4)
	broken_plaster(19.22, 1.0, 2.4, 1.0)
	bench(25.44, 1.0, 1.8, leather())
	_suits(25.44, 1.0)
	wall(45, 30, Vector2(-1, 0))
	# A cocktail sideboard on the north wall.
	var f := W(5.06, 1.0)
	lbox(_furn, M("OvMahogany", Color(0.25, 0.08, 0.04), 0.25), f, Vector3(0, 0.48, -0.32), Vector3(3.0, 0.96, 0.58))
	lbox(_furn, marble(), f, Vector3(0, 0.98, -0.32), Vector3(3.1, 0.05, 0.64))
	for i in 5:
		lbox(_furn, M("OvWalnutLight", Color(0.3, 0.17, 0.09), 0.45, 0.0, true), f, Vector3(-1.2 + i * 0.6, 0.5, -0.615), Vector3(0.5, 0.74, 0.02))
		lbox(_furn, brass(), f, Vector3(-1.02 + i * 0.6, 0.55, -0.635), Vector3(0.03, 0.12, 0.02))
	for i in 13:
		_items.cyl(bottle(i), f.translated_local(Vector3(-1.35 + i * 0.21, 1.005, -0.2)), 0.04, 0.035, rng.randf_range(0.2, 0.3), 8)
	_furn.solid(f.translated_local(Vector3(0, 0.5, -0.32)), Vector3(3.1, 1.0, 0.64))
	mirror(5.06, 2.25, 1.9, 1.3)
	bench(21.94, 1.0, 1.8, leather())
	wall_painting(21.94, 1.0, 2.25, 1.8, 1.2, Color(0.35, 0.2, 0.15))
	wall(18, 30, Vector2(0, -1))
	bench(5.06, 1.0, 1.8, leather())
	wall_painting(5.06, 1.0, 2.25, 1.8, 1.2, Color(0.2, 0.25, 0.35))
	_suits(22.5, 1.0)


func _security_more() -> void:
	room("Security")
	for x in [17.4, 25.2]:
		column(x, -16.6, H, true)
	# The recorders, along the south wall between the cabinets and the gun rack.
	wall(12, -21, Vector2(1, 0))
	for i in 5:
		rack(4.4 + i * 0.76)
	# A briefing board: the floor plan, photographs, string.
	var f := W(14.0, 1.0, 1.8)
	lbox(_furn, M("HallCork", Color(0.42, 0.28, 0.15), 0.95, 0.0, true), f, Vector3(0, 0, -0.03), Vector3(2.8, 1.5, 0.03))
	for e in [-1.0, 1.0]:
		lbox(_furn, steel(), f, Vector3(0, e * 0.77, -0.035), Vector3(2.9, 0.05, 0.05))
		lbox(_furn, steel(), f, Vector3(e * 1.42, 0, -0.035), Vector3(0.05, 1.5, 0.05))
	lbox(_items, paper(), f, Vector3(0.55, 0.1, -0.048), Vector3(1.3, 0.95, 0.003))
	var ink := M("HallInk", Color(0.12, 0.2, 0.4), 0.9)
	for r in [[0.0, 0.25, 0.4, 0.26], [-0.38, 0.25, 0.28, 0.26], [0.38, 0.25, 0.28, 0.26], [0.0, -0.05, 0.28, 0.2], [-0.3, -0.05, 0.22, 0.2], [0.3, -0.05, 0.22, 0.2], [0.0, -0.32, 0.5, 0.2]]:
		for e in [-1.0, 1.0]:
			lbox(_items, ink, f, Vector3(0.55 + r[0], 0.1 + r[1] + e * r[3] * 0.5, -0.051), Vector3(r[2], 0.012, 0.002))
			lbox(_items, ink, f, Vector3(0.55 + r[0] + e * r[2] * 0.5, 0.1 + r[1], -0.051), Vector3(0.012, r[3], 0.002))
	for i in 8:
		var at := Vector3(-0.4 - (i % 3) * 0.36, 0.45 - (i / 3) * 0.45, -0.048)
		var pf := f * Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.15, 0.15)), at)
		lbox(_items, M("HallPhoto", Color(0.75, 0.73, 0.68), 0.5), pf, Vector3.ZERO, Vector3(0.24, 0.3, 0.003))
		lbox(_items, M("HallPhotoDark", Color(0.14, 0.13, 0.13), 0.5), pf, Vector3(0, 0.03, -0.002), Vector3(0.2, 0.2, 0.003))
		var to := Vector3(0.55 + rng.randf_range(-0.5, 0.5), 0.1 + rng.randf_range(-0.35, 0.35), -0.056)
		var d := to - at
		lbox(_items, M("HallString", Color(0.6, 0.04, 0.04), 0.8), f * Transform3D(Basis(Vector3.BACK, atan2(d.y, d.x)), at + d * 0.5 + Vector3(0, 0, -0.006)), Vector3.ZERO, Vector3(Vector2(d.x, d.y).length(), 0.006, 0.002))
	# The briefing table under the lights, chairs shoved back.
	rug(21.3, -11.6, 5.6, 3.8, Color(0.1, 0.115, 0.12), Color(0.06, 0.065, 0.07))
	table(21.3, -11.6, 3.2, 1.3, 0.76, M("OvOfficeTop", Color(0.3, 0.2, 0.12), 0.5, 0.0, true), steel())
	solid(21.3, -11.6, 0.0, 3.2, 1.3, 0.8)
	papers(20.6, -11.5, 0.76, 6)
	papers(21.9, -11.8, 0.76, 4)
	computer(22.4, -11.4, 0.76, 0.4)
	mug(20.2, -11.9, 0.76)
	mug(21.2, -11.2, 0.76)
	box(_items, black(), 21.4, -11.7, 0.76, 0.3, 0.08, 0.05, 0.7)   # a radio
	for c in [[20.2, -12.8, 0.1, false], [21.6, -13.0, -0.3, false], [22.8, -12.9, 0.7, true], [20.6, -10.4, 3.0, false], [22.2, -10.3, 3.5, false]]:
		chair(c[0], c[1], c[2], leather(), chrome(), c[3])
	# Shift lines on the floor from door to door, worn through.
	var amber := M("HallStripeWorn", Color(0.5, 0.39, 0.1), 0.85, 0.0, true)
	for i in 26:
		if rng.randf() < 0.8:
			box(_floor, amber, 13.2 + i * 0.62, -8.6, 0.0, 0.56, 0.09, 0.003)
	# Broken ceiling tiles under the hole.
	for i in 9:
		box(_floor, M("OvTileCeil", Color(0.38, 0.38, 0.355), 0.9, 0.0, true), 25.6 + rng.randf_range(-0.9, 0.9), -17.4 + rng.randf_range(-0.7, 0.7), 0.0, rng.randf_range(0.12, 0.45), rng.randf_range(0.1, 0.35), 0.015, rng.randf() * TAU)
	wall(12, 0, Vector2(0, -1))
	broken_plaster(4.4, 1.0, 2.2, 1.1)


func _offices_more() -> void:
	room("Offices")
	lamp("OfficeTubes", 37.5, -8.5, 3.3, Color(0.85, 0.97, 0.94), 1.7, 14.0)
	wall(45, -21, Vector2(0, 1))
	broken_plaster(12.6, 1.0, 2.2, 1.1)
	wall(30, -21, Vector2(1, 0))
	broken_plaster(3.0, 1.0, 2.1, 1.0)


func _lounge_more() -> void:
	room("Lounge")
	_h = HIGH - LZ
	var plum := Color(0.2, 0.035, 0.09)
	var ink := Color(0.055, 0.05, 0.1)
	rug(3.0, 37.5, 6.4, 6.4, plum, ink, LZ)
	rug(9.0, 43.5, 6.4, 5.6, plum, ink, LZ)
	rug(-6.8, 41.5, 5.2, 9.6, ink, plum, LZ)
	rug(0.0, 49.6, 3.4, 6.4, plum, ink, LZ)
