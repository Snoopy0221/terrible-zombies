extends SceneTree
## Paints the casino's pictures and its broken plaster from noise and simple shapes
## (nothing here copies an existing artwork). Only needed again after changing it:
##   godot --headless --path . --script res://scripts/dev/make_casino_art.gd
##   godot --headless --path . --import
## Writes to assets/textures/casino_art/:
##   paintings.png        8 pictures, 4 across and 2 down (painting() in casino_overhaul.gd)
##   plaster.png          2 holes in a plaster wall side by side, alpha cut out
##   plaster_normal.png   their relief (broken_plaster() in casino_hallways.gd)

const OUT := "res://assets/textures/casino_art/"
const CELL := 512

var _big := FastNoiseLite.new()     ## slow shapes
var _fine := FastNoiseLite.new()    ## brush and grain


func _initialize() -> void:
	_big.seed = 77
	_big.frequency = 1.0
	_big.fractal_octaves = 4
	_fine.seed = 12
	_fine.frequency = 1.0
	_fine.fractal_octaves = 2
	var art := Image.create(CELL * 4, CELL * 2, false, Image.FORMAT_RGB8)
	var painters := [_lake, _mesas, _storm, _birches, _circles, _marbled, _lone_tree, _night_city]
	for i in painters.size():
		_paint(art, Vector2i(i % 4, i / 4) * CELL, painters[i], i)
	art.save_png(OUT + "paintings.png")
	_plaster()
	print("painted ", OUT)
	quit()


# --- Paintings: each takes u, v (0..1, v down) and returns a colour ----------------------

func _paint(img: Image, at: Vector2i, painter: Callable, n: int) -> void:
	for y in CELL:
		for x in CELL:
			var u := float(x) / CELL
			var v := float(y) / CELL
			# Brushwork: the picture is read a little off, along short strokes.
			var ang := _big.get_noise_3d(u * 2.0, v * 2.0, n * 9.0) * 5.0
			var along := u * cos(ang) + v * sin(ang)
			var across := v * cos(ang) - u * sin(ang)
			var stroke := _fine.get_noise_3d(along * 9.0, across * 70.0, n * 5.0)
			var c: Color = painter.call(u + stroke * 0.007 * cos(ang), v + stroke * 0.007)
			c = c * (1.0 + stroke * 0.22)
			# Old varnish: browner and darker toward the edges.
			var edge := smoothstep(0.0, 0.16, minf(minf(u, 1.0 - u), minf(v, 1.0 - v)))
			c = (c * Color(0.98, 0.9, 0.74)).lerp(Color(0.12, 0.08, 0.05), 0.45 * (1.0 - edge) + 0.06)
			c.a = 1.0
			img.set_pixel(at.x + x, at.y + y, c.clamp())


func _ridge(u: float, seed: float, freq: float) -> float:
	return _big.get_noise_2d(u * freq, seed * 31.0)


func _mix(stops: Array, t: float) -> Color:
	for i in range(1, stops.size()):
		if t <= stops[i][0]:
			return (stops[i - 1][1] as Color).lerp(stops[i][1], clampf((t - stops[i - 1][0]) / (stops[i][0] - stops[i - 1][0]), 0.0, 1.0))
	return stops[-1][1]


## A mountain lake at dusk.
func _lake(u: float, v: float) -> Color:
	var water := 0.62
	var w := v if v < water else water - (v - water) * 0.9 + _fine.get_noise_2d(u * 6.0, v * 60.0) * 0.012
	var c := _mix([[0.0, Color(0.2, 0.25, 0.4)], [0.35, Color(0.72, 0.46, 0.4)], [0.6, Color(0.96, 0.75, 0.42)]], w)
	c = c.lerp(Color(1.0, 0.92, 0.68), smoothstep(0.075, 0.05, Vector2(u - 0.66, w - 0.47).length()))
	for i in 3:
		if w > 0.36 + i * 0.09 + _ridge(u, i + 1.0, 2.0 + i) * (0.26 - i * 0.05):
			c = [Color(0.45, 0.4, 0.5), Color(0.28, 0.28, 0.38), Color(0.12, 0.17, 0.2)][i]
	if v > water:
		c = c.darkened(0.22).lerp(Color(0.2, 0.28, 0.36), 0.25)
	if v > 0.9 + _ridge(u, 8.0, 5.0) * 0.12:
		c = Color(0.09, 0.09, 0.07)
	return c


## Mesas in the desert, a long evening shadow.
func _mesas(u: float, v: float) -> Color:
	var c := _mix([[0.0, Color(0.2, 0.42, 0.5)], [0.3, Color(0.6, 0.66, 0.55)], [0.55, Color(0.95, 0.72, 0.45)]], v)
	for m in [[0.24, 0.13, 0.27], [0.62, 0.09, 0.36], [0.86, 0.17, 0.31]]:
		var off: float = absf(u - m[0]) + _ridge(v, m[0] * 9.0, 9.0) * 0.02
		var top: float = m[2] + _ridge(u, m[0] * 5.0, 8.0) * 0.02
		if v > top and off < m[1] + maxf(v - top - 0.12, 0.0) * 0.6:
			c = Color(0.72, 0.31, 0.17) if u > m[0] - 0.03 else Color(0.36, 0.15, 0.16)
			c = c.lightened(0.12 * float(fmod(v * 22.0 + _ridge(u, 2.0, 4.0), 1.0) > 0.6))
	if v > 0.6 + _ridge(u, 3.0, 2.0) * 0.03:
		c = _mix([[0.6, Color(0.8, 0.5, 0.28)], [1.0, Color(0.45, 0.24, 0.16)]], v)
		if fmod(v * 9.0 + _ridge(u, 6.0, 3.0) * 1.6, 1.0) > 0.72:
			c = c.darkened(0.3)
	return c


## Heavy sea under a storm, one small sail.
func _storm(u: float, v: float) -> Color:
	var cloud := _big.get_noise_2d(u * 3.0, v * 6.0)
	var c := Color(0.2, 0.25, 0.28).lerp(Color(0.68, 0.7, 0.62), clampf(cloud * 1.4 + 0.35, 0.0, 1.0))
	if absf(u - 0.35 - (0.52 - v) * 0.16) < 0.055 * (v - 0.36) / 0.16 and v > 0.36 and v < 0.52:
		c = Color(0.85, 0.78, 0.62)
	if v > 0.52 + _ridge(u, 4.0, 5.0) * 0.03:
		var t := (v - 0.5) * 2.0
		var swell := sin((v * v * 38.0) + _big.get_noise_2d(u * 4.0, v * 5.0) * 7.0)
		c = Color(0.07, 0.17, 0.2).lerp(Color(0.2, 0.4, 0.4), clampf(swell * 0.5 + 0.4, 0.0, 1.0))
		if swell > 0.86 - t * 0.1:
			c = Color(0.78, 0.82, 0.76)
	return c


## Birches in autumn.
func _birches(u: float, v: float) -> Color:
	var leaves := _fine.get_noise_2d(u * 22.0, v * 22.0) + _big.get_noise_2d(u * 4.0, v * 4.0)
	var c := Color(0.42, 0.26, 0.1).lerp(Color(0.9, 0.62, 0.18), clampf(leaves + 0.4, 0.0, 1.0)).lerp(Color(0.6, 0.62, 0.5), smoothstep(0.55, 0.3, v) * 0.35)
	if v > 0.76 + _ridge(u, 5.0, 3.0) * 0.06:
		c = Color(0.3, 0.13, 0.07).lerp(Color(0.68, 0.34, 0.1), clampf(leaves + 0.3, 0.0, 1.0))
	for t in [[0.1, 0.02, 0.82], [0.27, 0.032, 0.92], [0.44, 0.016, 0.8], [0.6, 0.038, 0.95], [0.78, 0.02, 0.83], [0.91, 0.028, 0.9]]:
		var mid: float = t[0] + _ridge(v, t[0] * 40.0, 1.2) * 0.05
		if absf(u - mid) < t[1] and v < t[2]:
			c = Color(0.86, 0.84, 0.76).lerp(Color(0.42, 0.42, 0.44), smoothstep(-0.2, 1.0, (u - mid) / t[1]))
			if _fine.get_noise_2d(u * 14.0 + t[0] * 50.0, v * 40.0) > 0.32:
				c = Color(0.13, 0.11, 0.1)
	return c


## Abstract: worn discs adrift on ochre.
func _circles(u: float, v: float) -> Color:
	var c := Color(0.72, 0.52, 0.24).lerp(Color(0.5, 0.3, 0.16), clampf(_big.get_noise_2d(u * 3.0, v * 3.0) + 0.4, 0.0, 1.0))
	for d in [[0.34, 0.42, 0.27, Color(0.12, 0.22, 0.3)], [0.62, 0.3, 0.16, Color(0.75, 0.22, 0.13)], [0.6, 0.68, 0.2, Color(0.86, 0.78, 0.58)], [0.28, 0.74, 0.1, Color(0.6, 0.14, 0.12)], [0.8, 0.56, 0.08, Color(0.1, 0.1, 0.12)]]:
		var r := Vector2(u - d[0], v - d[1]).length() + _fine.get_noise_2d(u * 9.0, v * 9.0) * 0.015
		if r < d[2]:
			c = c.lerp(d[3], 0.86)
			if r > d[2] * 0.62 and r < d[2] * 0.7:
				c = c.lightened(0.25)
	if absf(v - 0.55 - (u - 0.5) * 0.45) < 0.008:
		c = Color(0.1, 0.07, 0.06)
	return c


## Abstract: poured colour, folded over itself.
func _marbled(u: float, v: float) -> Color:
	var a := sin(u * 5.0 + v * 2.0) * 0.5 + _big.get_noise_2d(u * 1.3, v * 1.3) * 0.7
	var b := sin(v * 6.0 + a * 2.2) * 0.4 + _big.get_noise_2d(u * 1.1 + a * 0.5, v * 1.1) * 0.6
	var t := fposmod(b * 1.5 + a * 0.5 + v * 0.7, 1.0)
	var c := _mix([[0.0, Color(0.08, 0.16, 0.18)], [0.3, Color(0.13, 0.4, 0.38)], [0.5, Color(0.82, 0.74, 0.54)], [0.62, Color(0.7, 0.3, 0.16)], [0.8, Color(0.34, 0.07, 0.11)], [1.0, Color(0.08, 0.16, 0.18)]], t)
	return c.lerp(Color(0.9, 0.7, 0.3), smoothstep(0.03, 0.0, absf(t - 0.55)) * 0.8)


## A road over the hills to one tree.
func _lone_tree(u: float, v: float) -> Color:
	var c := _mix([[0.0, Color(0.3, 0.42, 0.52)], [0.5, Color(0.84, 0.8, 0.62)]], v)
	c = c.lerp(Color(0.92, 0.88, 0.78), clampf(_big.get_noise_2d(u * 3.0, v * 9.0) * 1.6, 0.0, 0.8))
	for i in 4:
		var top := 0.46 + i * 0.12 + sin(u * (4.0 + i) + i * 1.9) * 0.05
		if v > top:
			c = [Color(0.45, 0.53, 0.46), Color(0.36, 0.46, 0.26), Color(0.55, 0.5, 0.2), Color(0.2, 0.28, 0.12)][i].lightened(clampf(0.25 - (v - top) * 2.0, 0.0, 0.25))
	if v > 0.6 and absf(u - 0.45 - sin(v * 9.0) * 0.12 * (1.2 - v)) < (v - 0.57) * 0.13:
		c = Color(0.72, 0.62, 0.44)
	if absf(u - 0.7 - _ridge(v, 7.0, 4.0) * 0.02) < 0.012 and v > 0.36 and v < 0.6:
		c = Color(0.16, 0.1, 0.07)
	var crown := Vector2((u - 0.7) * 0.95, v - 0.31).length() + _fine.get_noise_2d(u * 13.0, v * 13.0) * 0.06
	if crown < 0.13:
		c = Color(0.12, 0.2, 0.1).lerp(Color(0.42, 0.48, 0.17), clampf((0.36 - v) * 5.0 + (0.7 - u) * 2.0, 0.0, 1.0))
	return c


## A city across the water at night.
func _night_city(u: float, v: float) -> Color:
	var shore := 0.64
	var w := v if v < shore else shore - (v - shore) * 1.15
	var uu := u + (_fine.get_noise_2d(u * 3.0, v * 50.0) * 0.03 if v > shore else 0.0)
	var c := _mix([[0.0, Color(0.05, 0.07, 0.15)], [0.64, Color(0.34, 0.24, 0.32)]], w)
	for layer in 2:
		var n := 9.0 + layer * 5.0
		var i := floorf(uu * n + layer * 0.4)
		var tall := 0.3 + 0.3 * absf(sin(i * 12.99 + layer * 4.1)) - layer * 0.06
		if w > shore - tall:
			c = [Color(0.14, 0.13, 0.22), Color(0.06, 0.06, 0.1)][layer]
			var cell := Vector2(floorf(uu * n * 5.0), floorf(w * 48.0))
			var on := fposmod(sin(cell.x * 78.2 + cell.y * 37.7 + layer) * 43758.5, 1.0) > 0.74
			if on and fposmod(uu * n * 5.0, 1.0) > 0.35 and fposmod(w * 48.0, 1.0) > 0.4:
				c = Color(0.98, 0.76, 0.36) if int(cell.x + cell.y) % 4 else Color(0.9, 0.45, 0.25)
	if v > shore:
		c = c.darkened(0.3).lerp(Color(0.06, 0.1, 0.18), 0.35)
	return c


# --- Broken plaster ------------------------------------------------------------------------

func _plaster() -> void:
	var col := Image.create(CELL * 2, CELL, false, Image.FORMAT_RGBA8)
	var high := PackedFloat32Array()
	high.resize(CELL * 2 * CELL)
	for n in 2:
		for y in CELL:
			for x in CELL:
				var u := float(x) / CELL
				var v := float(y) / CELL
				var r := _hole(col, n, x, y, u, v)
				high[y * CELL * 2 + n * CELL + x] = r
	col.save_png(OUT + "plaster.png")
	# Relief from the heights.
	var nrm := Image.create(CELL * 2, CELL, false, Image.FORMAT_RGB8)
	var w := CELL * 2
	for y in CELL:
		for x in w:
			var dx := high[y * w + mini(x + 1, w - 1)] - high[y * w + maxi(x - 1, 0)]
			var dy := high[mini(y + 1, CELL - 1) * w + x] - high[maxi(y - 1, 0) * w + x]
			var v3 := Vector3(-dx * 3.0, dy * 3.0, 1.0).normalized()
			nrm.set_pixel(x, y, Color(v3.x * 0.5 + 0.5, v3.y * 0.5 + 0.5, v3.z * 0.5 + 0.5))
	nrm.save_png(OUT + "plaster_normal.png")


## How far inside the hole a point is (over 0), chipped along its edge.
func _depth(n: int, u: float, v: float) -> float:
	var p := Vector2(u - 0.5, (v - 0.5) * (1.25 if n == 0 else 1.0))
	var a := _big.get_noise_3d(u * 2.3, v * 2.3, n * 40.0) * 0.36
	var chips := _big.get_noise_3d(u * 9.0, v * 9.0, n * 40.0 + 7.0) * 0.1 + _fine.get_noise_3d(u * 34.0, v * 34.0, n * 9.0) * 0.022
	return 0.24 + a + chips - p.length()


func _crack(n: int, u: float, v: float) -> float:
	# The lines where a slow noise crosses zero, broken up and thinning outward.
	var out := Vector2(u - 0.5, v - 0.5).length()
	var line := absf(_big.get_noise_3d(u * 3.1 + 20.0, v * 3.1, n * 13.0 + 3.0) + _fine.get_noise_2d(u * 26.0, v * 26.0) * 0.018)
	return smoothstep(0.024 * clampf(1.35 - out * 2.7, 0.0, 1.0), 0.0, line) if out < 0.49 else 0.0


## Colours one point; returns its height (1: the wall's face).
func _hole(img: Image, n: int, x: int, y: int, u: float, v: float) -> float:
	var px := n * CELL + x
	var d := _depth(n, u, v)
	var grain := _fine.get_noise_2d(u * 60.0, v * 60.0 + n * 50.0)
	if d <= 0.0:
		var crack := _crack(n, u, v)
		img.set_pixel(px, y, Color(0.05, 0.043, 0.038, 1.0 if crack > 0.45 else 0.0))
		return 1.0 - crack * 0.5
	# The broken edge of the plaster: sloping in, wide in places, hardly there in others.
	var lip := 0.012 + 0.05 * clampf(_big.get_noise_2d(u * 7.0 + 60.0, v * 7.0 + n * 11.0) + 0.22, 0.0, 1.0)
	if d < lip:
		var t := d / lip
		var g := (0.4 - t * 0.17) * (1.0 + grain * 0.4)
		img.set_pixel(px, y, Color(g, g * 0.92, g * 0.8))
		return 1.0 - t * 0.55
	# Behind it: laths across one part, brick where they've gone too.
	var brick := _big.get_noise_2d(u * 2.6 + 9.0, v * 2.6 + n * 21.0) + (u - 0.5) * (1.0 if n == 0 else -1.0) > 0.02
	var c: Color
	var h := 0.2
	var row := floorf(v * 13.0)
	var bu := u * 5.6 + (0.5 if int(row) % 2 else 0.0)
	var fu := fposmod(bu, 1.0) + grain * 0.03
	var fv := fposmod(v * 13.0, 1.0) + grain * 0.05
	if fu < 0.05 or fv < 0.13:
		c = Color(0.2, 0.18, 0.155)
		h = 0.08
	else:
		var tone := absf(sin(floorf(bu) * 41.3 + row * 17.7))
		c = Color(0.27, 0.115, 0.075).lerp(Color(0.16, 0.075, 0.06), tone) * (1.0 + grain * 0.5)
	if not brick:
		var lv := v * 17.0 + _ridge(u, floorf(v * 17.0), 1.5) * 0.25
		var fl := fposmod(lv, 1.0)
		var gone := absf(sin(floorf(lv) * 5.3 + n)) > 0.9
		if fl > 0.3 and not gone:
			c = Color(0.27, 0.185, 0.11) * (0.85 + _fine.get_noise_2d(u * 7.0, floorf(lv) * 9.0 + fl * 5.0) * 0.6)
			h = 0.45
		else:
			c = c * 0.4
	# Shade under the upper lip, and all round close to the edge.
	var above := _depth(n, u, v - 0.035)
	var shade := clampf((d - lip) / 0.05, 0.0, 1.0) * 0.5 + 0.5
	if above < 0.01:
		shade *= 0.45
	c = c * shade
	c.a = 1.0
	img.set_pixel(px, y, c.clamp())
	return h
