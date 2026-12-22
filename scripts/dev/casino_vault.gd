extends "res://scripts/dev/casino_overhaul.gd"
## The vault behind the high rollers' lounge, run by build_casino_map.gd last:
## a round doorway cut in the lounge's north wall, its door hanging open into the
## lounge, and a strongroom with deposit boxes, cash and gold, where the
## Pack-a-Punch stands against the back wall. One way in, one way out.
##
## It has its own random numbers and goes last, so the rest of the map builds
## exactly as it does without it. Coordinates as in casino_overhaul.gd.

const X1 := 4.5           ## half its width
const Y0 := 54.0          ## the lounge's north wall
const Y1 := 63.0
const TOP := 3.4          ## ceiling, above the floor
const HOLE_R := 1.95      ## the round doorway...
const HOLE_Z := 1.75      ## ...its middle, above the floor
const HOLE_WALK := 1.2    ## half the width of its flat bottom
const GAP := 2.3          ## half the gap left for it in the lounge wall (build_casino_map.gd)
const DOOR_R := 1.7
const MACHINE := Vector2(0.0, 62.2)


func build() -> void:
	rng.seed = 777
	_lamps = b._root.get_node("OverhaulLamps")
	b._in("Vault")
	_off = b.SHIFT["Vault"]
	_shell()
	use("Vault")
	_doorway()
	_door()
	_boxes()
	_riches()
	_finish()


## Floor, walls (they collide and shape the navmesh) and ceiling.
func _shell() -> void:
	var wall := M("VaultWall", Color(0.34, 0.35, 0.38), 0.45, 0.0, true)
	b._box("VaultPodium", -X1 - 0.3, Y0, -0.5, X1 + 0.3, Y1 + 0.3, LZ, b._mat("Podium", Color(0.12, 0.11, 0.12), 0.6))
	b._box("VaultWest", -X1 - 0.3, Y0 + 0.1, LZ, -X1, Y1 + 0.3, LZ + TOP, wall)
	b._box("VaultEast", X1, Y0 + 0.1, LZ, X1 + 0.3, Y1 + 0.3, LZ + TOP, wall)
	b._box("VaultNorth", -X1, Y1, LZ, X1, Y1 + 0.3, LZ + TOP, wall)
	# The doorway: a steel block in the wall's gap, with the round hole through it.
	var frame := CSGCombiner3D.new()
	frame.name = "VaultDoorway"
	b._add(b._geo, frame)
	b._box("Block", -GAP, Y0 - 0.25, LZ, GAP, Y0 + 0.25, LZ + H, wall, frame)
	var hole := CSGCylinder3D.new()
	hole.name = "Hole"
	hole.radius = HOLE_R
	hole.height = 1.0
	hole.sides = 48
	hole.rotation.x = PI * 0.5
	hole.position = P(0.0, Y0, LZ + HOLE_Z)
	hole.operation = CSGShape3D.OPERATION_SUBTRACTION
	hole.material = wall
	b._add(frame, hole)
	var step: CSGBox3D = b._box("Step", -HOLE_WALK, Y0 - 0.5, LZ, HOLE_WALK, Y0 + 0.5, LZ + 1.0, wall, frame)
	step.operation = CSGShape3D.OPERATION_SUBTRACTION
	use("Vault")
	var cy := (Y0 + Y1) * 0.5 + 0.1
	box(_ceil, M("VaultCeiling", Color(0.2, 0.2, 0.22), 0.6, 0.0, true), 0.0, cy, LZ + TOP, X1 * 2.0 + 0.6, Y1 - Y0 + 0.2, 0.25)
	_ceil.solid(X(0.0, cy, LZ + TOP + 0.125), Vector3(X1 * 2.0 + 0.6, 0.25, Y1 - Y0 + 0.2))
	# Steel floor plates, seams between them, and ribs over the ceiling.
	box(_floor, M("VaultPlate", Color(0.23, 0.23, 0.25), 0.4, 0.0, true), 0.0, cy, LZ, X1 * 2.0, Y1 - Y0 - 0.45, 0.006)
	for i in 5:
		box(_floor, black(), -3.0 + i * 1.5, cy, LZ, 0.025, Y1 - Y0 - 0.45, 0.008)
	for i in 5:
		box(_floor, black(), 0.0, Y0 + 1.5 + i * 1.5, LZ, X1 * 2.0, 0.025, 0.008)
		box(_ceil, _steel_d(), 0.0, Y0 + 1.5 + i * 1.5, LZ + TOP - 0.16, X1 * 2.0, 0.22, 0.16)
	box(_floor, velvet(), 0.0, 57.9, LZ, 1.7, 6.6, 0.012)
	for e in [-1.0, 1.0]:
		box(_floor, gold(), e * 0.8, 57.9, LZ, 0.05, 6.6, 0.014)


func _steel_d() -> Material: return M("OvVaultSteel", Color(0.55, 0.56, 0.6), 0.2)
func _frame_c() -> Material: return M("OvVaultFrame", Color(0.3, 0.3, 0.33), 0.3)


## A steel ring round the hole on both sides, bolted.
func _doorway() -> void:
	for side in [-1.0, 1.0]:
		var y: float = Y0 + side * 0.27
		var n := 40
		for i in n:
			var a := TAU * (i + 0.5) / n
			var at := Vector3(cos(a) * (HOLE_R + 0.1), HOLE_Z + sin(a) * (HOLE_R + 0.1), 0.0)
			if at.y < 0.06:
				continue
			var xf := X(0.0, y, LZ) * Transform3D(Basis(Vector3.BACK, a), at)
			_furn.box(_steel_d(), xf, Vector3(0.2, TAU * (HOLE_R + 0.2) / n + 0.01, 0.08))
			if i % 2 == 0:
				_furn.cyl(brass(), xf * Transform3D(Basis(Vector3.RIGHT, -side * PI * 0.5), Vector3(0, 0, -side * 0.035)), 0.035, 0.035, 0.035, 8)
		for e in [-1.0, 1.0]:
			box(_furn, _frame_c(), e * (GAP - 0.02), y, LZ, 0.2, 0.1, H)
	box(_items, M("OvInlay", Color(1.0, 0.75, 0.25), 0.3, 0.8), 0.0, Y0 - 0.33, LZ, HOLE_WALK * 2.0, 0.05, 0.016)


## The door: a thick steel disc on its hinge west of the hole, swung open into
## the lounge. Its inside (seen as you walk in) shows the bolts that shot home.
func _door() -> void:
	var open := deg_to_rad(108.0)
	var hinge := X(-HOLE_R - 0.2, Y0 - 0.42, LZ + HOLE_Z)
	# Shut, it would reach east from the hinge; it turns towards the south.
	var door := hinge * Transform3D(Basis(Vector3.UP, -open), Vector3.ZERO) * Transform3D(Basis(), Vector3(DOOR_R + 0.2, 0, 0))
	var flat := door * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)   # its Y runs through the door
	_furn.cyl(_steel_d(), flat.translated_local(Vector3(0, -0.2, 0)), DOOR_R, DOOR_R, 0.28, 40)
	_furn.cyl(_frame_c(), flat.translated_local(Vector3(0, 0.08, 0)), DOOR_R - 0.12, DOOR_R - 0.2, 0.12, 40)
	for face_y: float in [-0.2, 0.2]:
		var s := signf(face_y)
		var f := flat.translated_local(Vector3(0, face_y, 0))
		if s < 0.0:
			f = f * Transform3D(Basis(Vector3.RIGHT, PI), Vector3.ZERO)
		_furn.cyl(brass(), f, 0.34, 0.3, 0.1, 20)
		for i in 5:   # the hand wheel's spokes
			_furn.box(chrome(), f * Transform3D(Basis(Vector3.UP, TAU * i / 5.0), Vector3.ZERO) * Transform3D(Basis(), Vector3(0.32, 0.14, 0)), Vector3(0.62, 0.05, 0.05))
		for i in 20:   # and its rim
			var a := TAU * i / 20.0
			_furn.box(chrome(), f * Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 0.62, 0.14, sin(a) * 0.62)), Vector3(0.05, 0.05, 0.21))
		for i in 16:
			var a := TAU * i / 16.0
			_furn.cyl(_steel_d(), f * Transform3D(Basis(), Vector3(cos(a) * 1.4, 0, sin(a) * 1.4)), 0.06, 0.06, 0.06, 8)
	for i in 12:   # the locking bolts, round the rim
		var a := TAU * i / 12.0
		var out := Basis(Vector3.UP, -a) * Basis(Vector3.BACK, -PI * 0.5)
		_furn.cyl(chrome(), flat * Transform3D(out, Vector3(cos(a), 0.0, sin(a)) * (DOOR_R - 0.02)), 0.07, 0.07, 0.1, 10)
	for z: float in [-0.7, 0.7]:   # hinges
		_furn.cyl(_frame_c(), hinge.translated_local(Vector3(0, z - 0.2, 0)), 0.13, 0.13, 0.4, 14)
		_furn.box(_frame_c(), hinge * Transform3D(Basis(Vector3.UP, -open), Vector3.ZERO) * Transform3D(Basis(), Vector3(0.3, z, 0)), Vector3(0.6, 0.24, 0.2))
	_furn.solid(door, Vector3(DOOR_R * 2.0, DOOR_R * 2.0, 0.45))


## Walls of deposit boxes, a few forced open.
func _boxes() -> void:
	var fronts := [M("VaultBoxA", Color(0.62, 0.5, 0.28), 0.3, 0.0, true), M("VaultBoxB", Color(0.55, 0.45, 0.26), 0.3, 0.0, true)]
	for side in [-1.0, 1.0]:
		var wall := X(side * X1, 0.0, LZ, face(side * X1, 0, 0, 0))   # -Z points into the room
		var from := Y0 + 1.0
		var n := 14
		var w := 0.5
		for i in n:
			var y := from + (i + 0.5) * w
			var a := (wall.affine_inverse() * P(side * X1, y, LZ)).x
			for r in 8:
				var h := 0.3 + r * 0.33
				var open := rng.randf() < 0.07
				if open:
					lbox(_furn, black(), wall, Vector3(a, h, -0.02), Vector3(w - 0.05, 0.28, 0.04))
					var leaf := wall * Transform3D(Basis(Vector3.UP, 1.2), Vector3(a - w * 0.45, h, -0.05))
					_items.box(fronts[r % 2], leaf * Transform3D(Basis(), Vector3(0.2, 0, 0)), Vector3(0.42, 0.28, 0.02))
				else:
					lbox(_furn, fronts[rng.randi() % 2], wall, Vector3(a, h, -0.03), Vector3(w - 0.03, 0.3, 0.06))
					lbox(_items, black(), wall, Vector3(a + 0.15, h, -0.065), Vector3(0.035, 0.05, 0.01))
					lbox(_items, brass(), wall, Vector3(a - 0.08, h + 0.05, -0.065), Vector3(0.14, 0.05, 0.01))
		var mid := (wall.affine_inverse() * P(side * X1, from + n * w * 0.5, LZ)).x
		for h in [0.09, 2.85]:
			lbox(_furn, _frame_c(), wall, Vector3(mid, h, -0.05), Vector3(n * w + 0.1, 0.12, 0.1))
	for e in [-1.0, 1.0]:   # steel panels each side of the machine
		for r in 3:
			box(_furn, _frame_c(), e * 2.9, Y1 - 0.02, LZ + 0.25 + r * 0.95, 2.6, 0.05, 0.85)
	# Warm light over the way in, colder at the back, one strip each side.
	for y in [56.25, 59.25]:
		box(_ceil, black(), 0.0, y, LZ + TOP - 0.24, 1.7, 0.3, 0.08)
		box(_items, bulb(true) if y < 58.0 else tube(true), 0.0, y, LZ + TOP - 0.26, 1.5, 0.16, 0.02)
	lamp("VaultFront", 0.0, 56.25, LZ + 2.6, Color(1.0, 0.78, 0.45), 1.5, 7.5, "flicker_lamp")
	lamp("VaultBack", 0.0, 59.25, LZ + 2.6, Color(0.8, 0.88, 1.0), 1.0, 6.5)


## Pallets of cash, gold on a trolley, a counting table, bags and loose notes.
func _riches() -> void:
	var cash := M("Cash", Color(0.45, 0.6, 0.4), 0.8)
	var bar := M("GoldBar", Color(1.0, 0.75, 0.2), 0.25, 0.15)
	# Two pallets in the back corners, clear of the machine.
	for e in [-1.0, 1.0]:
		var x: float = e * 3.3
		box(_furn, wood(), x, 61.6, LZ, 1.3, 1.1, 0.12)
		for i in 4:
			for j in 3:
				var tall := 3 + rng.randi() % 5
				for k in tall:
					box(_furn, cash, x - 0.46 + i * 0.31, 61.25 + j * 0.34, LZ + 0.12 + k * 0.13, 0.28, 0.3, 0.12, rng.randf_range(-0.04, 0.04))
					if k == tall - 1:
						box(_items, paper(), x - 0.46 + i * 0.31, 61.25 + j * 0.34, LZ + 0.125 + k * 0.13, 0.06, 0.31, 0.12)
		solid(x, 61.6, LZ, 1.35, 1.15, 1.0)
	# Gold, stacked crosswise on a low plinth on the west side.
	box(_furn, black(), -3.6, 57.6, LZ, 0.9, 1.7, 0.25)
	for k in 5:
		for i in 6 - k:
			box(_items, bar, -3.6, 57.0 + k * 0.12 + i * 0.24, LZ + 0.25 + k * 0.09, 0.6 - k * 0.04, 0.2, 0.085)
	solid(-3.6, 57.6, LZ, 0.95, 1.75, 0.6)
	# The counting table on the east side.
	table(3.6, 57.6, 0.8, 1.8, 0.85, dark_wood(), steel(), 0.0, LZ)
	box(_items, plastic(), 3.6, 57.2, LZ + 0.85, 0.32, 0.3, 0.22)
	box(_items, screen(), 3.43, 57.2, LZ + 0.95, 0.01, 0.16, 0.06)
	for i in 9:
		box(_items, cash, 3.45 + (i % 3) * 0.16, 57.75 + (i / 3) * 0.24, LZ + 0.85, 0.14, 0.2, 0.03 + rng.randf() * 0.12)
	for i in 34:
		box(_floor, cash, rng.randf_range(-2.8, 2.8), rng.randf_range(55.0, 61.0), LZ + 0.014, 0.16, 0.07, 0.003, rng.randf() * TAU)
	for s in [[2.6, 55.3], [-2.9, 59.7], [-3.4, 60.1]]:   # money bags
		cyl(_furn, M("VaultBag", Color(0.45, 0.38, 0.26), 0.9, 0.0, true), s[0], s[1], LZ, 0.24, 0.36, 12, 0.13)
		cyl(_furn, M("VaultBag", Color(0.45, 0.38, 0.26), 0.9, 0.0, true), s[0], s[1], LZ + 0.36, 0.06, 0.1, 10, 0.11)
	for p in [[1.3, 59.2, 0.45], [1.75, 58.75, 0.14], [0.8, 58.8, 0.1]]:
		cyl(_floor, blood(), p[0], p[1], LZ + 0.015, p[2], 0.004, 14)
