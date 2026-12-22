extends "res://scripts/dev/casino_overhaul.gd"
## The dead: people who were in the casino when it happened (scenes/props/corpse.tscn),
## in the chairs, at the bar and on the floor, with their blood. Run by
## build_casino_map.gd. The seated ones take the nearest chair that's still
## standing (build_casino_map.gd `seats`). Coordinates as in casino_overhaul.gd.

enum { TABLE, SLUMPED, WALL, FACE_DOWN, ON_BACK, SPRAWLED }   ## as Corpse.Pose, which needs the autoloads

## Sitting: name, who, near x, y, floor, facing x, y, seat height, table height
## (0 = sunk back in the chair), the side their
## face turns to, a tint for their clothes.
const SEATED := [
	["Poker1", "zombies/office_worker", 26.25, 24.4, 0.0, 26.25, 22.5, 0.48, 0.88, 1, Color.WHITE],
	["Poker2", "humans/newsboy", 36.75, 24.4, 0.0, 36.75, 22.5, 0.48, 0.88, -1, Color.WHITE],
	["Blackjack", "humans/gentleman", 30.9, 14.85, 0.0, 31.1, 13.5, 0.785, 0.95, 1, Color.WHITE],
	["Roulette", "zombies/office_worker", -10.6, 4.25, 0.0, -10.6, 6.0, 0.74, 0.94, -1, Color(0.8, 0.7, 0.55)],
	["Diner1", "humans/newsboy", -23.1, -9.6, 0.0, -24.0, -10.5, 0.48, 0.82, 1, Color(0.75, 0.6, 0.45)],
	["Diner2", "humans/gentleman", -18.9, -11.4, 0.0, -18.0, -10.5, 0.48, 0.0, -1, Color(1.3, 1.0, 0.75)],
	["Bar1", "humans/gentleman", -12.3, 43.1, 3.0, -13.75, 43.1, 0.785, 1.1, 1, Color(0.75, 0.9, 1.3)],
	["Bar2", "humans/newsboy", -12.3, 45.7, 3.0, -13.75, 45.7, 0.785, 1.1, -1, Color(0.6, 0.75, 0.6)],
	["VipTable", "humans/gentleman", 4.4, 38.9, 3.0, 3.0, 37.5, 0.44, 0.0, 1, Color(1.4, 0.75, 0.75)],
]
## Not in a chair: name, who, pose, x, y, floor, facing x, y, seat height, side, tint.
const OTHERS := [
	["Sofa", "zombies/office_worker", SPRAWLED, -7.0, 33.0, 3.0, -7.0, 34.0, 0.53, -1, Color(0.65, 0.7, 0.85)],
	["Reception", "zombies/cop", WALL, 3.0, -5.95, 0.0, 3.0, -7.0, 0.0, 1, Color.WHITE],
	["SlotHall", "humans/lady", FACE_DOWN, -37.0, 22.0, 0.0, -36.0, 24.0, 0.0, -1, Color.WHITE],
	["Kitchen", "zombies/bloated", ON_BACK, -38.3, -8.2, 0.0, -38.0, -6.0, 0.0, 1, Color(1.2, 1.15, 1.1)],
]


func build() -> void:
	rng.seed = 1313
	use("Corpses")
	var all := Node3D.new()
	all.name = "Corpses"
	b._add(b._root, all)
	for c: Array in SEATED:
		var at := _seat(_at(c[2], c[3], c[4]))
		var to := _at(c[5], c[6], c[4]) - at
		var slumped: bool = c[8] == 0.0
		_corpse(all, c[0], c[1], SLUMPED if slumped else TABLE, at, to, c[7], c[8], c[9], c[10])
		_blood(at.x, -at.z, c[4], 0.3)
		if not slumped:   # and on the table, by the head
			var head := at + to.normalized() * 0.62
			for i in 4:
				var a := rng.randf() * TAU
				var r := 0.0 if i == 0 else rng.randf_range(0.12, 0.2)
				cyl(_items, blood(), head.x + cos(a) * r, -head.z + sin(a) * r, c[4] + c[8] + 0.003, 0.13 if i == 0 else rng.randf_range(0.02, 0.06), 0.003, 14)
	for c: Array in OTHERS:
		var at := _at(c[3], c[4], c[5])
		_corpse(all, c[0], c[1], c[2], at, _at(c[6], c[7], c[5]) - at, c[8], 0.0, c[9], c[10])
		_blood(at.x, -at.z, c[5], 0.45)
	_finish()


## A spot on the plan, moved with its room (build_casino_map.gd SHIFT). The rest of
## this script works in world positions.
func _at(x: float, y: float, z: float) -> Vector3:
	var by: Vector2 = b.shift_at(x, y)
	return P(x + by.x, y + by.y, z)


## The upright seat nearest to a spot.
func _seat(near: Vector3) -> Vector3:
	var best := Vector3.INF
	for s: Vector3 in b.seats:
		if s.distance_to(near) < best.distance_to(near):
			best = s
	if best.distance_to(near) > 1.0:
		print("[casino] corpse: that seat has fallen over; using one %.1f m away" % best.distance_to(near))
	return best


func _corpse(parent: Node3D, name: String, who: String, pose: int, at: Vector3, to: Vector3, seat: float, table_z: float, side: int, clothes: Color) -> void:
	var c: Node3D = (load("res://scenes/props/corpse.tscn") as PackedScene).instantiate()
	c.name = name
	c.set("person", who)
	c.set("pose", pose)
	c.set("clothes", clothes)
	c.set("seat", seat)
	c.set("table", table_z)
	c.set("side", side)
	c.position = at
	c.rotation.y = atan2(-to.x, -to.z)
	b._add(parent, c)


func _blood(x: float, y: float, floor_z: float, r: float) -> void:
	for i in 12:   # a pool of overlapping blobs, then drops round it
		var a := rng.randf() * TAU
		var inside := i < 6
		var d := r * (rng.randf_range(0.2, 0.65) if inside else rng.randf_range(1.1, 1.7))
		cyl(_floor, blood() if inside else old_blood(), x + cos(a) * d, y + sin(a) * d, floor_z + 0.003 + i * 0.0004,
				r * (rng.randf_range(0.35, 0.65) if inside else rng.randf_range(0.06, 0.18)), 0.003, 14)
