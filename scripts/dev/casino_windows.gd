extends "res://scripts/dev/casino_hotel.gd"
## The windows zombies climb in through in the casino's rooms (ROOM_WINDOWS in
## build_casino_map.gd) and four more in the hotel (MORE_SPAWNS in casino_hotel.gd), run by
## build_casino_map.gd last. They look like the hotel's older ones: a wooden frame with the
## boards torn off, broken glass, a bloody hand.
##
## In the casino this cuts the opening: the wall comes out and four pieces go back in, so
## _occluder() hides nothing you can see through it. The trim on the wall already stops
## round the opening (_window_holes in casino_overhaul.gd). Outside there's a concrete ledge
## to stand on, or, at the high rollers' lounge, a scaffold.
##
## To add one: a line in ROOM_WINDOWS, rebuild, then run room_windows_check.gd.


func build() -> void:
	rng.seed = 1313
	var count := {}
	for w: Array in b.ROOM_WINDOWS:
		var room: String = w[0]
		var c := Vector2(w[1], w[2])
		var n: Vector2 = w[3]
		var f := LZ if room == "Lounge" else 0.0
		count[room] = count.get(room, 0) + 1
		var name := "%s%d" % [room, count[room]]
		b._in(room)
		use("Window" + room)
		_off = b.SHIFT[room]   # it stands with its room
		_cut(room, c, n, f)
		_climb_window("Pane" + name, c, n, f)
		if f > 0.0:
			_climb_scaffold("Scaffold" + name, c, n, f)
		else:
			var along := Vector2(absf(n.y), absf(n.x))
			var lc := c + n * (T + 1.25)
			var ext := along * 1.5 + n.abs() * 1.25
			gbox("Ledge" + name, lc.x - ext.x, lc.y - ext.y, -0.5, lc.x + ext.x, lc.y + ext.y, 0.0, b._mat("Ledge", Color(0.25, 0.25, 0.27), 0.95))
		_climb_spawn(name, c, n, f)
	b._in("Garage")
	_hotel_spawns(MORE_SPAWNS, 7, "HotelWindows")
	_finish()


## Takes the opening out of the wall it's in.
func _cut(room: String, c: Vector2, n: Vector2, f: float) -> void:
	var along_x := absf(n.y) > 0.5
	var at: Vector3 = b._p(c.x, c.y, f + 1.0)
	for w: CSGBox3D in b.wall_room:
		if b.wall_room[w] != room or not AABB(w.position - w.size * 0.5, w.size).has_point(at):
			continue
		var line := c.y if along_x else c.x
		var mid := c.x if along_x else c.y
		var len: float = w.size.x if along_x else w.size.z
		var wall_mid := mid + (w.position.x - at.x if along_x else at.z - w.position.z)
		var h: float = w.size.y
		var m: Material = w.material
		var name := String(w.name)
		b.wall_room.erase(w)
		b._geo.remove_child(w)
		w.free()
		var a0 := mid - 0.8
		var a1 := mid + 0.8
		_wall_piece(name + "A", along_x, line, wall_mid - len * 0.5, a0, f, f + h, m)
		_wall_piece(name + "B", along_x, line, a1, wall_mid + len * 0.5, f, f + h, m)
		_wall_piece(name + "Sill", along_x, line, a0, a1, f, f + SILL, m)
		_wall_piece(name + "Lintel", along_x, line, a0, a1, f + WINDOW_HEAD, f + h, m)
		return
	push_error("no wall for the window at %s in %s" % [c, room])
