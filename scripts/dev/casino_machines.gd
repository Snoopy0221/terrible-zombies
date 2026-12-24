extends "res://scripts/dev/casino_overhaul.gd"
## The meshes of the things that move or stand alone, made while the map is built and saved
## beside it: the vault's round door and its hand wheels and bolts (scripts/props/vault_door.gd),
## the Pack-a-Punch's cabinet, sign and gears (scripts/props/pack_a_punch.gd), and the bar
## stool (scenes/props/bar_stool.tscn). Each is in its own scene's space, and the scripts still
## make, move and light them.

const SLOT := Rect2(-0.68, 0.98, 1.36, 0.46)   ## as in pack_a_punch.gd, like the rest
const BACK := -0.6
const FRONT := 0.3
const WIDTH := 1.9
const FACING := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)   ## a lathe's axis along +Z


func build() -> void:
	_vault_door()
	_vault_wheel()
	_vault_bolt()
	_pack_cabinet()
	_pack_gear("PackGearGold", 0.17, 14, _gold_p(), 3)
	_pack_gear("PackGearSteel", 0.17, 14, _gunmetal(), 3)
	_pack_gear("PackFlywheel", 0.36, 20, _gold_p(), 5)
	_furn = _kit("BarStool")
	stool(0.0, 0.0, 0.0, M("StoolSeat", Color(0.30, 0.035, 0.055), 0.8, 0.0, true))
	b.seats.pop_back()   # each one that is placed has its own
	_save(_furn)


func _kit(name: String) -> Kit:
	var k := Kit.new()
	k.name = name
	return k


func _save(k: Kit) -> void:
	ResourceSaver.save(k.mesh(), MESH_DIR + k.name + ".res", ResourceSaver.FLAG_COMPRESS)


func _gold_p() -> Material: return M("GoldPack", Color(0.56, 0.40, 0.17), 0.5, 0.0, true)
func _gunmetal() -> Material: return M("OvVaultSteelDark", Color(0.19, 0.19, 0.205), 0.45, 0.0, true)
func _bright() -> Material: return M("OvVaultSteelBright", Color(0.46, 0.46, 0.47), 0.32, 0.0, true)
func _door_steel() -> Material: return M("OvVaultSteelDoor", Color(0.32, 0.325, 0.34), 0.42, 0.0, true)
func _door_brass() -> Material: return M("BrassVault", Color(0.52, 0.37, 0.16), 0.42, 0.0, true)


# --- The vault door ---------------------------------------------------------------------------

## Its middle at the origin, +Z the lounge's side: a stepped plug of turned steel, a ring of
## heavy bolts, straps, brass rings, a combination dial each side.
func _vault_door() -> void:
	var k := _kit("VaultDoorLeaf")
	var steel := _door_steel()
	k.lathe(steel, Transform3D(FACING, Vector3.ZERO), [Vector2(2.06, -0.20), Vector2(2.1, -0.17), Vector2(2.1, 0.05), Vector2(2.085, 0.075), Vector2(2.06, 0.08), Vector2(2.06, 0.08), Vector2(1.97, 0.08)], 72)
	for side: float in [1.0, -1.0]:
		var f := Transform3D(Basis(Vector3.RIGHT, 0.0 if side > 0.0 else PI) * FACING, Vector3.ZERO)
		var r0 := 1.97 if side > 0.0 else 2.06
		k.lathe(steel, f, [Vector2(r0, 0.08 if side > 0.0 else 0.2), Vector2(1.955, 0.17 if side > 0.0 else 0.2), Vector2(1.93, 0.2), Vector2(1.93, 0.2), Vector2(1.60, 0.2), Vector2(1.60, 0.2), Vector2(1.585, 0.172), Vector2(1.50, 0.172), Vector2(1.485, 0.2),
				Vector2(1.485, 0.2), Vector2(1.10, 0.2), Vector2(1.10, 0.2), Vector2(1.085, 0.215), Vector2(1.0, 0.222), Vector2(0.98, 0.21), Vector2(0.98, 0.21), Vector2(0.44, 0.21)], 72)
		k.lathe(_gunmetal(), f, [Vector2(1.588, 0.174), Vector2(1.545, 0.182), Vector2(1.50, 0.174)], 72)
		for r: float in [1.945, 1.09]:
			k.lathe(_door_brass(), f, [Vector2(r + 0.022, 0.195), Vector2(r + 0.018, 0.212), Vector2(r, 0.221), Vector2(r - 0.018, 0.212), Vector2(r - 0.022, 0.195)], 72)
		# The hub the wheel turns in.
		k.lathe(_door_brass(), f, [Vector2(0.45, 0.2), Vector2(0.45, 0.225), Vector2(0.43, 0.24), Vector2(0.36, 0.245), Vector2(0.34, 0.255), Vector2(0.30, 0.285), Vector2(0.20, 0.30), Vector2(0.19, 0.30), Vector2(0.10, 0.31), Vector2(0.10, 0.36), Vector2(0, 0.36)], 40)
		for i in 10:
			var a := TAU * i / 10.0
			_hex(k, _bright(), f.translated_local(Vector3(cos(a) * 0.395, 0.238, sin(a) * 0.395)), 0.022)
		for i in 24:   # bolts round the rim
			var a := TAU * (i + 0.5) / 24.0
			var at := f.translated_local(Vector3(cos(a) * 1.77, 0.2, sin(a) * 1.77))
			k.lathe(_gunmetal(), at, [Vector2(0.066, 0.0), Vector2(0.066, 0.008), Vector2(0.055, 0.012)], 14)
			k.lathe(_bright(), at, [Vector2(0.046, 0.008), Vector2(0.046, 0.026), Vector2(0.036, 0.042), Vector2(0.018, 0.05), Vector2(0, 0.052)], 12)
		for i in 8:   # straps from the hub to the ring, screwed down
			var a := TAU * (i + 0.5) / 8.0
			var strap := f * Transform3D(Basis(Vector3.UP, -a), Vector3.ZERO)
			k.rbox(_gunmetal(), strap.translated_local(Vector3(1.29, 0.208, 0)), Vector3(0.36, 0.03, 0.17), 0.01)
			for e in [-1.0, 1.0]:
				_hex(k, _bright(), strap.translated_local(Vector3(1.29 + e * 0.13, 0.222, 0)), 0.026)
		# The combination dial over the wheel and a maker's plate under it.
		var dial := Transform3D(f.basis, f.basis * Vector3(0, 0.0, 0) + Vector3(0, 0.83, 0.0))
		k.lathe(_door_brass(), dial, [Vector2(0.125, 0.2), Vector2(0.125, 0.232), Vector2(0.115, 0.24), Vector2(0.098, 0.24)], 28)
		k.lathe(black(), dial, [Vector2(0.098, 0.236), Vector2(0.092, 0.25), Vector2(0.062, 0.262), Vector2(0.05, 0.262)], 28)
		k.lathe(_bright(), dial, [Vector2(0.05, 0.258), Vector2(0.046, 0.29), Vector2(0.036, 0.298), Vector2(0, 0.298)], 18)
		for i in 20:
			var a := TAU * i / 20.0
			k.box(_bright(), dial * Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 0.079, 0.257, sin(a) * 0.079)), Vector3(0.016 if i % 5 == 0 else 0.009, 0.003, 0.0025))
		var plate_at := Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), Vector3(0, -0.84, 0.214 * side))
		k.rbox(_door_brass(), plate_at, Vector3(0.46, 0.15, 0.014), 0.006)
		for i in 3:
			k.box(black(), plate_at.translated_local(Vector3(0, 0.036 - i * 0.034, 0.0075)), Vector3([0.34, 0.26, 0.30][i], 0.012 if i else 0.02, 0.001))
		for e in [-1.0, 1.0]:
			_hex(k, _bright(), plate_at * Transform3D(FACING, Vector3(e * 0.205, 0, 0.006)), 0.011)
	_save(k)
	# The arms it hangs by, in the hinge's own space.
	k = _kit("VaultDoorHinge")
	for y: float in [-0.7, 0.7]:
		k.rbox(_gunmetal(), Transform3D(Basis(), Vector3(0.36, y, 0.06)), Vector3(0.78, 0.26, 0.17), 0.03, 2)
		k.lathe(_door_steel(), Transform3D(Basis(), Vector3(0, y - 0.19, 0.0)), [Vector2(0, 0), Vector2(0.10, 0), Vector2(0.125, 0.02), Vector2(0.125, 0.36), Vector2(0.10, 0.38), Vector2(0.05, 0.40), Vector2(0.045, 0.43), Vector2(0, 0.44)], 20)
		for x: float in [0.22, 0.42, 0.62]:
			for e in [-1.0, 1.0]:
				_hex(k, _bright(), Transform3D(FACING, Vector3(x, y + e * 0.075, 0.145)), 0.028)
	_save(k)


## A hexagon bolt's head on a frame's xz plane.
func _hex(k: Kit, m: Material, f: Transform3D, r: float) -> void:
	k.cyl(m, f, r, r * 0.93, r * 0.75, 6)


## The hand wheel, turning about Z: a round rim, five turned spokes with grips past it.
func _vault_wheel() -> void:
	var k := _kit("VaultDoorWheel")
	var rim: Array = []
	for i in 48:
		rim.append(Vector3(cos(TAU * i / 48.0), sin(TAU * i / 48.0), 0) * 0.62)
	k.tube(_bright(), rim, 0.034, 10, true)
	k.lathe(_door_brass(), Transform3D(FACING, Vector3(0, 0, -0.04)), [Vector2(0.12, 0), Vector2(0.13, 0.03), Vector2(0.12, 0.07), Vector2(0.07, 0.10), Vector2(0.05, 0.12), Vector2(0, 0.125)], 24)
	k.lathe(_door_brass(), Transform3D(Basis(Vector3.RIGHT, PI) * FACING, Vector3(0, 0, 0.04)), [Vector2(0.12, 0), Vector2(0.13, 0.03), Vector2(0.12, 0.07), Vector2(0.07, 0.10), Vector2(0.05, 0.12), Vector2(0, 0.125)], 24)
	for i in 5:
		var out := Transform3D(Basis(Vector3.BACK, TAU * i / 5.0 - PI * 0.5), Vector3.ZERO)
		k.lathe(_bright(), out, [Vector2(0.04, 0.10), Vector2(0.045, 0.14), Vector2(0.026, 0.18), Vector2(0.021, 0.35), Vector2(0.026, 0.52), Vector2(0.044, 0.56), Vector2(0.046, 0.60), Vector2(0.046, 0.65), Vector2(0.026, 0.68)], 12)
		k.lathe(_door_brass(), out, [Vector2(0.022, 0.67), Vector2(0.030, 0.70), Vector2(0.034, 0.75), Vector2(0.030, 0.80), Vector2(0.034, 0.815), Vector2(0.022, 0.835), Vector2(0, 0.84)], 12)
	_save(k)


## One of the twelve bolts, along Y, its middle at the origin.
func _vault_bolt() -> void:
	var k := _kit("VaultDoorBolt")
	k.lathe(_bright(), Transform3D(Basis(), Vector3(0, -0.15, 0)), [Vector2(0.07, 0), Vector2(0.07, 0.27), Vector2(0.066, 0.285), Vector2(0.052, 0.3), Vector2(0.052, 0.3), Vector2(0, 0.3)], 18)
	_save(k)


# --- The Pack-a-Punch -------------------------------------------------------------------------

func _pack_cabinet() -> void:
	var k := _kit("PackCabinet")
	var body := M("OvPackWood", Color(0.115, 0.016, 0.034), 0.32, 0.0, true)
	var bright := M("OvPackWoodRed", Color(0.22, 0.022, 0.040), 0.32, 0.0, true)
	var gold_m := _gold_p()
	var steel_m := _gunmetal()
	var depth := FRONT - BACK
	var mid := (FRONT + BACK) * 0.5
	var slot_top := SLOT.position.y + SLOT.size.y
	var side := (WIDTH - SLOT.size.x) * 0.5
	var put := func(m: Material, size: Vector3, at: Vector3, r: float) -> void:
		k.rbox(m, Transform3D(Basis(), at), size, r)
	# A stepped plinth, the lower and upper halves, and the sides: the slot is a real hole.
	put.call(gold_m, Vector3(WIDTH + 0.14, 0.055, depth + 0.1), Vector3(0, 0.0275, mid), 0.012)
	put.call(black(), Vector3(WIDTH + 0.10, 0.03, depth + 0.07), Vector3(0, 0.068, mid), 0.008)
	put.call(gold_m, Vector3(WIDTH + 0.06, 0.025, depth + 0.05), Vector3(0, 0.092, mid), 0.008)
	put.call(body, Vector3(WIDTH, SLOT.position.y - 0.1, depth), Vector3(0, (SLOT.position.y + 0.1) * 0.5, mid), 0.018)
	put.call(body, Vector3(WIDTH, 0.62, depth), Vector3(0, slot_top + 0.31, mid), 0.018)
	for x: float in [-1.0, 1.0]:
		put.call(body, Vector3(side, SLOT.size.y + 0.04, depth), Vector3(x * (WIDTH - side) * 0.5, SLOT.get_center().y, mid), 0.004)
		# Fluted columns up the corners, on turned feet.
		var post_at := Transform3D(Basis(), Vector3(x * (WIDTH * 0.5 - 0.03), 0.1, FRONT + 0.012))
		k.lathe(gold_m, post_at, [Vector2(0.062, 0), Vector2(0.062, 0.03), Vector2(0.05, 0.045), Vector2(0.056, 0.07), Vector2(0.04, 0.09)], 16)
		k.lathe(gold_m, post_at, [Vector2(0.036, 0.09), Vector2(0.036, 1.84), Vector2(0.05, 1.87), Vector2(0.056, 1.90), Vector2(0.06, 1.95)], 16)
		for i in 5:
			var a := PI * (0.14 + 0.18 * i)
			k.rbox(gold_m, post_at.translated_local(Vector3(cos(a) * 0.036, 0.97, sin(a) * 0.036)), Vector3(0.012, 1.7, 0.012), 0.005)
		# Side panels with vents.
		for i in 6:
			k.rbox(steel_m, Transform3D(Basis(Vector3.BACK, x * 0.35), Vector3(x * (WIDTH * 0.5 + 0.004), 1.66 + i * 0.045, -0.32)), Vector3(0.01, 0.028, 0.3), 0.004)
	put.call(black(), Vector3(SLOT.size.x, SLOT.size.y, 0.04), Vector3(0, SLOT.get_center().y, BACK + 0.08), 0.002)
	for i in 4:   # the rollers a gun rides on
		k.lathe(_bright(), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(SLOT.size.x * 0.5 - 0.02, SLOT.position.y + 0.02, FRONT - 0.08 - i * 0.18)),
				[Vector2(0, 0), Vector2(0.022, 0), Vector2(0.028, 0.01), Vector2(0.028, SLOT.size.x - 0.05), Vector2(0.022, SLOT.size.x - 0.04), Vector2(0, SLOT.size.x - 0.04)], 12)
	# The moulded frame round it, bolted at the corners, and the steel shelf.
	for step: Array in [[0.055, 0.045, 0.03], [0.022, 0.026, 0.054]]:
		var out: float = step[0]
		for y: float in [SLOT.position.y - out * 0.5, slot_top + out * 0.5]:
			put.call(gold_m, Vector3(SLOT.size.x + out * 2.0, step[0], step[1]), Vector3(0, y, FRONT + step[2] * 0.5), 0.009)
		for x: float in [-1.0, 1.0]:
			put.call(gold_m, Vector3(step[0], SLOT.size.y + 0.01, step[1]), Vector3(x * (SLOT.size.x * 0.5 + out * 0.5), SLOT.get_center().y, FRONT + step[2] * 0.5), 0.009)
	put.call(_bright(), Vector3(SLOT.size.x, 0.026, 0.2), Vector3(0, SLOT.position.y - 0.05, FRONT + 0.1), 0.009)
	for x: float in [-0.5, 0.0, 0.5]:   # brackets under it
		k.rbox(gold_m, Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(x, SLOT.position.y - 0.115, FRONT + 0.055)), Vector3(0.035, 0.14, 0.022), 0.006)
	# Rays fanned out behind the gears.
	for i in 13:
		var a := PI * (0.06 + 0.88 * i / 12.0)
		var long := 0.24 if i % 2 == 0 else 0.17
		k.rbox(gold_m, Transform3D(Basis(Vector3.BACK, a - PI * 0.5), Vector3(cos(a) * (0.42 + long * 0.5) * 1.35, 1.66 + sin(a) * (0.18 + long * 0.35), FRONT + 0.004)), Vector3(0.018, long, 0.014), 0.005)
	for x: float in [-0.19, 0.19]:   # bearings the gears turn on
		k.lathe(steel_m, Transform3D(FACING, Vector3(x, 1.77, FRONT - 0.005)), [Vector2(0.075, 0), Vector2(0.075, 0.012), Vector2(0.05, 0.02)], 18)
	# A pressure gauge each side of them.
	for x: float in [-0.72, 0.72]:
		var gauge := Transform3D(FACING, Vector3(x, 1.76, FRONT - 0.002))
		k.lathe(gold_m, gauge, [Vector2(0.095, 0), Vector2(0.095, 0.03), Vector2(0.086, 0.042), Vector2(0.074, 0.036), Vector2(0.072, 0.02)], 24)
		k.lathe(M("PackDial", Color(0.42, 0.38, 0.28), 0.5, 0.0, true), gauge, [Vector2(0.074, 0.02), Vector2(0, 0.02)], 24)
		for i in 9:
			var a := PI * (-0.15 + 1.3 * i / 8.0)
			k.box(black(), Transform3D(Basis(Vector3.BACK, a), Vector3(x + cos(a) * 0.058, 1.76 + sin(a) * 0.058, FRONT + 0.019)), Vector3(0.014, 0.004, 0.002))
		var needle := 2.2 if x < 0.0 else 1.1
		k.box(bright, Transform3D(Basis(Vector3.BACK, needle), Vector3(x + cos(needle) * 0.02, 1.76 + sin(needle) * 0.02, FRONT + 0.021)), Vector3(0.06, 0.006, 0.002))
		k.lathe(gold_m, gauge, [Vector2(0.01, 0.02), Vector2(0.008, 0.028), Vector2(0, 0.029)], 10)
	# The lower front: four stepped deco panels; the script puts a suit on each.
	for i in 4:
		var x := (i - 1.5) * 0.42
		for y: float in [0.5 - 0.3, 0.5 + 0.3]:
			put.call(gold_m, Vector3(0.36, 0.02, 0.022), Vector3(x, y, FRONT + 0.006), 0.007)
		for e: float in [-1.0, 1.0]:
			put.call(gold_m, Vector3(0.02, 0.6, 0.022), Vector3(x + e * 0.17, 0.5, FRONT + 0.006), 0.007)
			k.rbox(gold_m, Transform3D(Basis(), Vector3(x, 0.5 + e * 0.23, FRONT + 0.004)), Vector3(0.24, 0.012, 0.014), 0.005)
			k.rbox(gold_m, Transform3D(Basis(), Vector3(x, 0.5 + e * 0.205, FRONT + 0.004)), Vector3(0.16, 0.010, 0.012), 0.004)
		put.call(bright, Vector3(0.31, 0.56, 0.016), Vector3(x, 0.5, FRONT + 0.0), 0.006)
	# The sign's box, and the stepped crown over it.
	var z := FRONT - 0.16
	put.call(gold_m, Vector3(2.06, 0.42, 0.28), Vector3(0, 2.27, z), 0.016)
	put.call(bright, Vector3(1.98, 0.34, 0.31), Vector3(0, 2.27, z), 0.010)
	for i in 3:
		put.call(gold_m if i % 2 == 0 else bright, Vector3(1.4 - i * 0.42, 0.085, 0.22 - i * 0.05), Vector3(0, 2.515 + i * 0.08, z), 0.014)
	k.lathe(gold_m, Transform3D(FACING, Vector3(0, 2.60, z + 0.05)), [Vector2(0.10, 0.0), Vector2(0.10, 0.05), Vector2(0.085, 0.065), Vector2(0.06, 0.06), Vector2(0.03, 0.075), Vector2(0, 0.08)], 20)
	_save(k)


## A gear about Z: a toothed rim, spokes, a hub.
func _pack_gear(name: String, r: float, teeth: int, m: Material, spokes: int) -> void:
	var k := _kit(name)
	var t := 0.05
	var root := r * 0.86
	# The rim, its outline cut into teeth: front, back and the edge between.
	for s: float in [1.0, -1.0]:
		var rows: Array = [[], []]
		for i in teeth * 6 + 1:
			rows[0].append(_tooth(i, teeth, r, root, s * t * 0.5))
			var a := TAU * (i % (teeth * 6)) / (teeth * 6.0)
			rows[1].append(Vector3(sin(a) * r * 0.66, cos(a) * r * 0.66, s * t * 0.5))
		k.sheet(rows)
		k.flush(m, Vector3(0, 0, -s))
	for i in teeth * 6:   # flat-sided teeth
		k.sheet([[_tooth(i, teeth, r, root, t * 0.5), _tooth(i + 1, teeth, r, root, t * 0.5)], [_tooth(i, teeth, r, root, -t * 0.5), _tooth(i + 1, teeth, r, root, -t * 0.5)]])
		k.flush(m, Vector3.ZERO)
	var axis := Transform3D(FACING, Vector3(0, 0, -t * 0.5))
	k.lathe(m, axis, [Vector2(r * 0.66, t), Vector2(r * 0.66, 0)], 32)
	k.lathe(_gunmetal(), axis, [Vector2(0, -0.02), Vector2(r * 0.24, -0.02), Vector2(r * 0.28, -0.01), Vector2(r * 0.28, t + 0.01), Vector2(r * 0.24, t + 0.02), Vector2(r * 0.13, t + 0.022), Vector2(r * 0.12, t + 0.035), Vector2(0, t + 0.037)], 20)
	for i in spokes:
		var a := TAU * i / spokes
		k.rbox(m, Transform3D(Basis(Vector3.BACK, -a), Vector3(sin(a), cos(a), 0) * r * 0.47), Vector3(r * 0.16, r * 0.46, t * 0.72), 0.008)
	_save(k)


func _tooth(i: int, teeth: int, r: float, root: float, z: float) -> Vector3:
	var n := teeth * 6
	var a := TAU * (i % n) / float(n)
	var q: float = [root, root, r * 0.97, r * 1.08, r * 1.08, r * 0.97][i % 6]
	return Vector3(sin(a) * q, cos(a) * q, z)
