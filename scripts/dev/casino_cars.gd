extends RefCounted
## The cars on the garage decks, the prize car in the slot hall and the ambulance: a big
## saloon with curved panels, wheel arches, chrome and glass, all smooth sheets in the room's
## kits (casino_kit.gd). Only the paint and the glass have materials of their own; where the
## doors, bonnet and boot meet, the dirt and the rust are drawn by shaders/car_paint.gdshader
## from where on the car a spot is.
##
## A car's own space: metres, x to its right, y up, -z ahead; it stands on y = 0, its middle
## at the origin. No longer, wider or taller than the plain ones these took the place of,
## whose collision they keep.

const Kit := preload("res://scripts/dev/casino_kit.gd")
const PAINT := preload("res://resources/materials/car_paint.tres")
const GLASS := preload("res://resources/materials/car_glass.tres")

enum { SOUND, WRECKED, BURNT }

const HALF := 2.15           ## half its length, bumpers aside
const WIDE := 0.93           ## half its width
const AXLES := [-1.38, 1.38]
const WHEEL := 0.33
const ARCH := 0.405
const DOOR := [-0.62, 0.26]  ## the front doors, front to back
const ROOF_Z := 0.35

## The cabin's outline from the middle of the windscreen round the right side to the middle of
## the rear window: [x, z at the waist, x, z at the roof]. Glass between the first three, 4-6,
## 7-9 and the last three.
const CABIN := [[0.0, -0.98, 0.0, -0.33], [0.40, -0.965, 0.32, -0.32], [0.70, -0.92, 0.55, -0.295], [0.775, -0.86, 0.61, -0.26],
	[0.80, -0.78, 0.635, -0.20], [0.815, -0.20, 0.648, -0.05], [0.82, 0.22, 0.652, 0.22], [0.82, 0.30, 0.652, 0.30],
	[0.815, 0.70, 0.648, 0.62], [0.80, 1.02, 0.635, 0.84], [0.775, 1.28, 0.61, 0.94], [0.70, 1.38, 0.55, 0.98],
	[0.40, 1.43, 0.32, 1.01], [0.0, 1.45, 0.0, 1.02]]
const WAIST := 0.885
const EAVES := 1.335

var b: Object                ## who is asking: its materials (casino_overhaul.gd)
var k: Kit                   ## what casts shadows
var i: Kit                   ## what doesn't
var f: Transform3D
var state := SOUND
var rng := RandomNumberGenerator.new()   ## its own: the rooms' clutter stays where it was
var _hits: Array = []        ## dents: [where, how wide, which way and how deep]


func _init(room: Object, furn: Kit, items: Kit) -> void:
	b = room
	k = furn
	i = items


## Where a point of the car's own space is once it has been knocked about.
func at(p: Vector3) -> Vector3:
	for h: Array in _hits:
		var d: float = p.distance_squared_to(h[0]) / (h[1] * h[1])
		if d < 4.0:
			p += (h[2] as Vector3) * exp(-d * 1.6) * (0.75 + 0.35 * sin(p.x * 23.0 + p.y * 31.0) * sin(p.z * 19.0 + p.y * 11.0))
	return f * p


func car(frame: Transform3D, paint: Color, how := SOUND, seed := 0, flat := false) -> void:
	f = frame
	state = how
	rng.seed = 900 + seed
	_hits.clear()
	if state != SOUND:
		_hits.append([Vector3(-0.55, 0.75, -2.1), 0.55, Vector3(0.10, -0.06, 0.26)])
		_hits.append([Vector3(0.1, 0.92, -1.6), 0.32, Vector3(0.0, 0.10, 0.05)])
		_hits.append([Vector3(0.93, 0.62, 0.75), 0.40, Vector3(-0.11, 0.0, 0.0)])
		_hits.append([Vector3(0.4, 1.38, 0.5), 0.35, Vector3(0.0, -0.09, 0.0)])
	elif rng.randf() < 0.6:   # somebody's parking
		var s := -1.0 if rng.randf() < 0.5 else 1.0
		_hits.append([Vector3(s * 0.93, 0.55, rng.randf_range(-0.4, 1.6)), rng.randf_range(0.18, 0.3), Vector3(-s * rng.randf_range(0.02, 0.05), 0, 0)])
	k.into = f.affine_inverse()
	i.into = k.into
	k.paint = Color(paint, [0.0, 0.5, 1.0][state] + 0.09 * rng.randf())
	i.paint = Color(rng.randf(), rng.randf(), 0.0, k.paint.a)
	_body()
	_cabin()
	if state != BURNT:
		_inside()
	_trim()
	for z: float in AXLES:
		for s: float in [-1.0, 1.0]:
			_wheel(Vector3(s * (WIDE - 0.02), WHEEL, z), s, WHEEL, flat and s > 0.0 and z > 0.0)
	k.paint = Color.WHITE
	i.paint = Color.WHITE
	k.into = Transform3D.IDENTITY
	i.into = Transform3D.IDENTITY


# --- The body --------------------------------------------------------------------------------

## Half its width at z: a little narrower at the ends, its corners rounded.
static func _half(z: float) -> float:
	var w := WIDE - 0.045 * pow(absf(z) / HALF, 2.5)
	var d := absf(z) - (HALF - 0.17)
	if d > 0.0:
		w -= 0.17 - sqrt(maxf(0.17 * 0.17 - d * d, 0.0))
	return w


## The height of the bonnet, the waist and the boot along the middle.
static func _deck(z: float) -> float:
	var y: float
	if z < -0.9:
		y = lerpf(0.905, 0.815, pow((-0.9 - z) / (HALF - 0.9), 1.6))
	elif z < 1.3:
		y = lerpf(0.905, 0.90, (z + 0.9) / 2.2)
	else:
		y = lerpf(0.90, 0.845, pow((z - 1.3) / (HALF - 1.3), 1.5))
	var d := absf(z) - (HALF - 0.09)
	if d > 0.0:
		y -= 0.09 - sqrt(maxf(0.09 * 0.09 - d * d, 0.0))
	return y


static func _hem(z: float) -> float:
	var y := lerpf(0.215, 0.30, smoothstep(1.7, HALF, absf(z)))
	for a: float in AXLES:
		var d := absf(z - a)
		if d < ARCH:
			y = maxf(y, WHEEL + sqrt(ARCH * ARCH - d * d))
	return y


## Across one side from the middle of the top to the hem: 5 points over the top, 8 down the side.
static func _section(z: float) -> Array:
	var w := _half(z)
	var t := _deck(z)
	var out := [Vector2(0, t + 0.032), Vector2(w * 0.42, t + 0.027), Vector2(w * 0.72, t + 0.014), Vector2(w * 0.90, t - 0.004), Vector2(w * 0.972, t - 0.026)]
	var hem := _hem(z)
	var top := t - 0.07
	for n in 8:
		var y := lerpf(top, hem, n / 7.0)
		var x := w
		if y > 0.62:
			x *= 1.0 - 0.030 * pow((y - 0.62) / 0.25, 2.0)
		else:
			x *= 1.0 - 0.085 * pow((0.62 - y) / 0.42, 2.0)
		x += 0.012 * exp(-pow((y - 0.655) / 0.02, 2.0))   # the line pressed along its side
		for a: float in AXLES:                          # arches flare
			var r := Vector2(z - a, y - WHEEL).length()
			x += 0.030 * smoothstep(ARCH + 0.10, ARCH, r) * smoothstep(0.24, 0.40, y)
		out.append(Vector2(x, y))
	return out


func _body() -> void:
	var zs: Array = [-HALF, -HALF + 0.03, -HALF + 0.08, -HALF + 0.16, -1.86]
	var arch := func(c: float) -> void:
		zs.append(c - ARCH - 0.006)
		for n in 13:
			zs.append(c - ARCH * cos(PI * n / 12.0))
		zs.append(c + ARCH + 0.006)
	arch.call(AXLES[0])
	zs.append_array([-0.80, DOOR[0], -0.35, 0.0, DOOR[1], 0.6, 0.85])
	arch.call(AXLES[1])
	zs.append_array([1.88, HALF - 0.16, HALF - 0.08, HALF - 0.03, HALF])
	var sections: Array = zs.map(func(z: float) -> Array: return _section(z))
	var row_of := func(n: int, s: float, from: int, to: int) -> Array:
		var row: Array = []
		for c in range(from, to):
			row.append(at(Vector3(s * sections[n][c].x, sections[n][c].y, zs[n])))
		return row
	var open_from: int = zs.find(DOOR[0])
	var open_to: int = zs.find(DOOR[1])
	for s: float in [-1.0, 1.0]:
		var rows: Array = []
		for n in zs.size():
			rows.append(row_of.call(n, s, 0, 13))
		# The driver's door of a wreck hangs open: _door() has it.
		var gone := func(r: int, c: int) -> bool: return r >= open_from and r < open_to and c >= 4
		k.sheet(rows, false, [], gone if state != SOUND and s < 0.0 else Callable())
	# Nose and tail, closed across, bulging a little.
	for e in [0, zs.size() - 1]:
		var rows: Array = []
		for c in 13:
			var p: Vector2 = sections[e][c]
			var row: Array = []
			for n in 9:
				var x := lerpf(-p.x, p.x, n / 8.0)
				row.append(at(Vector3(x, p.y, zs[e] + signf(zs[e]) * 0.03 * (1.0 - pow(x / maxf(p.x, 0.01), 2.0)) * smoothstep(0.0, 0.3, p.x))))
			rows.append(row)
		k.sheet(rows)
	k.flush(PAINT, f * Vector3(0, 0.55, 0))
	# The lips of the arches turned in, dark wells behind them, the floor pan.
	var dark: Material = b.M("CarUnder", Color(0.025, 0.023, 0.021), 0.95)
	for a: float in AXLES:
		for s: float in [-1.0, 1.0]:
			var rows: Array = []
			for n in 13:
				var t := PI * n / 12.0
				var z := a - ARCH * cos(t)
				var y := maxf(WHEEL + ARCH * sin(t), _hem(z))
				var x: float = _section(z)[12].x
				rows.append([at(Vector3(s * x, y, z)), at(Vector3(s * (x - 0.05), y + 0.012, z)), at(Vector3(s * 0.45, y + 0.02, z)), at(Vector3(s * 0.45, WHEEL - 0.1, z))])
			k.sheet(rows)
			k.flush(dark, f * Vector3(s * 0.6, WHEEL + 3.0, a))   # seen from below and outside
	k.box(dark, f * Transform3D(Basis(), Vector3(0, 0.25, 0)), Vector3(1.2, 0.08, 4.0))
	k.box(dark, f * Transform3D(Basis(), Vector3(0, 0.24, 0)), Vector3(1.66, 0.06, 1.8))
	if state != SOUND:
		_door()


func _door() -> void:
	var hinge := Transform3D(Basis(Vector3.UP, -0.9), Vector3(-WIDE, 0, DOOR[0])) * Transform3D(Basis(), Vector3(WIDE, 0, -DOOR[0]))
	var rows: Array = []
	var back: Array = []
	for n in 5:
		var z := lerpf(DOOR[0] + 0.008, DOOR[1] - 0.008, n / 4.0)
		var s := _section(z)
		var row: Array = []
		var inner: Array = []
		for c in range(4, 13):
			row.append(f * (hinge * Vector3(-s[c].x, s[c].y, z)))
			inner.append(f * (hinge * Vector3(-s[c].x + 0.075, s[c].y, z)))
		rows.append(row)
		back.append(inner)
	k.sheet(rows)
	k.flush(PAINT, f * (hinge * Vector3(0, 0.6, -0.2)))
	k.sheet(back)
	var lining: Material = b.M("CarLeatherDoor", Color(0.10, 0.075, 0.055), 0.7, 0.0, true) if state == WRECKED else b.M("CarUnder", Color(0.025, 0.023, 0.021), 0.95)
	k.flush(lining, f * (hinge * Vector3(-3.0, 0.6, -0.2)))
	# Its edges, all the way round.
	var ring: Array = []
	for n in 5:
		ring.append([rows[n][0], back[n][0]])
	for c in 9:
		ring.append([rows[4][c], back[4][c]])
	for n in 5:
		ring.append([rows[4 - n][8], back[4 - n][8]])
	for c in 9:
		ring.append([rows[0][8 - c], back[0][8 - c]])
	k.sheet(ring)
	k.flush(PAINT, f * (hinge * Vector3(-WIDE + 0.04, 0.55, -0.2)))
	k.box(b.chrome(), f * hinge * Transform3D(Basis(), Vector3(-WIDE - 0.018, 0.78, DOOR[1] - 0.17)), Vector3(0.022, 0.026, 0.13))
	k.box(b.black(), f * hinge * Transform3D(Basis(), Vector3(-WIDE + 0.12, 0.66, -0.12)), Vector3(0.05, 0.04, 0.42))   # the armrest


# --- The cabin -------------------------------------------------------------------------------

func _cabin_point(n: int, s: float, v: float, glass := false) -> Vector3:
	var c: Array = CABIN[n]
	var p := Vector3(lerpf(c[0], c[2], v), lerpf(WAIST, EAVES, v), lerpf(c[1], c[3], v))
	var bow := sin(PI * v) * 0.016
	if n > 2 and n < 11:
		p.x += bow
	else:
		p.z += bow * (-1.0 if n < 5 else 1.0)
	if glass:   # set into its frame
		p = p.lerp(Vector3(0, p.y, 0.25), 0.012)
	return Vector3(p.x * s, p.y, p.z)


func _cabin() -> void:
	var vs := [0.0, 0.07, 0.3, 0.6, 0.915, 1.0]
	var panes := [[0, 2], [4, 6], [7, 9], [11, 13]]
	var is_glass := func(r: int, c: int) -> bool:
		if r == 0 or r == 4:
			return false
		for p in panes:
			if c >= p[0] and c < p[1]:
				return true
		return false
	for s: float in [-1.0, 1.0]:
		var rows: Array = []
		for v: float in vs:
			var row: Array = []
			for n in CABIN.size():
				row.append(at(_cabin_point(n, s, v)))
			rows.append(row)
		k.sheet(rows, false, [], is_glass)
	# The roof: over the gutters and up to the crown.
	var shrink := [[1.0, 0.0], [0.985, 0.018], [0.93, 0.034], [0.62, 0.05], [0.0, 0.055]]
	for s: float in [-1.0, 1.0]:
		var rows: Array = []
		for q in shrink:
			var row: Array = []
			for n in CABIN.size():
				var p := _cabin_point(n, s, 1.0)
				row.append(at(Vector3(p.x * q[0], EAVES + q[1], lerpf(ROOF_Z, p.z, q[0]))))
			rows.append(row)
		k.sheet(rows)
	k.flush(PAINT, f * Vector3(0, 1.0, 0.3))
	if state == BURNT:
		return   # the windows went in the heat
	for s: float in [-1.0, 1.0]:
		for p in panes:
			if state == WRECKED and s < 0.0 and p[0] == 4:
				continue   # that one went out with the door
			var rows: Array = []
			for v: float in vs.slice(1, 5):
				var row: Array = []
				for n in range(p[0], p[1] + 1):
					row.append(at(_cabin_point(n, s, v, true)))
				rows.append(row)
			i.sheet(rows)
	i.flush(GLASS, f * Vector3(0, 1.0, 0.3))
	# Rubber round the glass, chrome over the side windows, wipers.
	var rubber: Material = b.M("CarRubber", Color(0.02, 0.02, 0.02), 0.85)
	for ends in [[0, 2], [11, 13]]:
		var path: Array = []
		for s: float in [1.0, -1.0]:
			var side: Array = []
			var edge: int = ends[1] if ends[0] == 0 else ends[0]
			var other: int = ends[0] if ends[0] == 0 else ends[1]
			var mid := 1 if ends[0] == 0 else 12
			for q in [[other, 0.07], [mid, 0.07], [edge, 0.07], [edge, 0.5], [edge, 0.915], [mid, 0.915]]:
				side.append(at(_cabin_point(q[0], s, q[1])))
			if s < 0.0:
				side.append(at(_cabin_point(other, s, 0.915)))
				side.reverse()
				path.append_array(side.slice(0, 6))
			else:
				path.append_array(side)
		i.tube(rubber, path, 0.011, 5, true)
	for s: float in [-1.0, 1.0]:
		var gutter: Array = []
		for n in range(3, 11):
			gutter.append(at(_cabin_point(n, s, 0.97) + Vector3(s * 0.006, 0, 0)))
		i.tube(b.chrome(), gutter, 0.008, 5)
		i.tube(rubber, [at(Vector3(s * 0.12 - 0.12, 0.925, -0.985)), at(_cabin_point(1, s, 0.35) + Vector3(-0.1, 0.012, -0.012))], 0.006, 4)


func _inside() -> void:
	var leather: Material = b.M("CarLeather", Color(0.13, 0.085, 0.055), 0.6, 0.0, true)
	var black: Material = b.black()
	i.box(black, f * Transform3D(Basis(), Vector3(0, 0.44, 0.2)), Vector3(1.56, 0.04, 2.2))
	var dash := f * Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 0.80, -0.72))
	i.rbox(black, dash, Vector3(1.5, 0.2, 0.3), 0.05)
	for x: float in [-0.38, 0.38]:
		i.rbox(leather, f * Transform3D(Basis(), Vector3(x, 0.60, -0.05)), Vector3(0.58, 0.2, 0.56), 0.06)
		i.rbox(leather, f * Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(x, 0.90, 0.24)), Vector3(0.56, 0.56, 0.15), 0.06)
	i.rbox(leather, f * Transform3D(Basis(), Vector3(0, 0.60, 0.84)), Vector3(1.42, 0.22, 0.5), 0.06)
	i.rbox(leather, f * Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, 0.80, 1.0)), Vector3(1.40, 0.46, 0.15), 0.06)
	var wheel: Array = []
	var wf := f * Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(-0.38, 0.90, -0.48))
	for n in 16:
		wheel.append(wf * Vector3(cos(TAU * n / 16.0) * 0.18, sin(TAU * n / 16.0) * 0.18, 0))
	i.tube(black, wheel, 0.013, 5, true)
	i.box(black, wf, Vector3(0.35, 0.035, 0.02))
	i.tube(black, [wf.origin, f * Vector3(-0.38, 0.78, -0.72)], 0.025, 6)
	i.rbox(black, f * Transform3D(Basis(), Vector3(0, 1.25, -0.24)), Vector3(0.2, 0.055, 0.02), 0.01)


# --- Chrome, lamps and wheels ----------------------------------------------------------------

func _trim() -> void:
	var burnt := state == BURNT
	var chrome: Material = b.M("CarBurntSteel", Color(0.16, 0.10, 0.07), 0.9, 0.0, true) if burnt else b.M("CarChrome", Color(0.66, 0.66, 0.66), 0.22, 0.0, true)
	var black: Material = b.black()
	for e: float in [-1.0, 1.0]:
		# A bumper wrapped round each end, on two irons, with overriders.
		var rows: Array = []
		for q in [[0.35, 0.0], [0.375, 0.05], [0.42, 0.066], [0.47, 0.066], [0.515, 0.05], [0.54, 0.0]]:
			var row: Array = []
			for n in 13:
				var t := (n / 12.0 - 0.5) * 2.0
				var x := signf(t) * minf(absf(t) * 1.16, 0.93)
				var over := maxf(absf(t) * 1.16 - 0.93, 0.0) + 0.05 * pow(absf(x) / 0.93, 6.0)
				var push := Vector3(signf(t) * q[1] * smoothstep(0.6, 1.0, absf(t)), 0, q[1] * (1.0 - smoothstep(0.86, 1.0, absf(t))))
				row.append(at(Vector3(x + push.x, q[0], e * (2.19 - over * 1.2 - 0.02 * t * t + push.z))))
			rows.append(row)
		k.sheet(rows)
		k.flush(chrome, f * Vector3(0, 0.445, e * 1.2))
		for x: float in [-0.42, 0.42]:
			k.rbox(chrome, f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(x, 0.45, e * 2.235))), Vector3(0.05, 0.22, 0.05), 0.02)
			k.box(black, f * Transform3D(Basis(), Vector3(x, 0.42, e * 2.1)), Vector3(0.05, 0.08, 0.2))
		i.box(b.M("CarPlate%d" % (0 if e < 0.0 else 1), Color(0.52, 0.5, 0.42), 0.6, 0.0, true), f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(0, 0.44, e * 2.262))), Vector3(0.34, 0.12, 0.008))
	# The grille: a dark mouth, bars across it, a chrome surround.
	i.box(black, f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(0, 0.655, -2.172))), Vector3(1.06, 0.19, 0.03))
	for n in 5:
		i.box(chrome, f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(0, 0.585 + n * 0.035, -2.192))), Vector3(1.04, 0.009, 0.014))
	for n in 3:
		i.box(chrome, f * Transform3D(Basis(), f.affine_inverse() * at(Vector3((n - 1) * 0.34, 0.655, -2.196))), Vector3(0.012, 0.18, 0.014))
	for y: float in [0.553, 0.757]:
		i.rbox(chrome, f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(0, y, -2.180))), Vector3(1.5, 0.018, 0.045), 0.008)
	var forward := Basis(Vector3.RIGHT, -PI * 0.5)   # a lathe's axis pointing ahead
	for s: float in [-1.0, 1.0]:
		var broken := state != SOUND and s < 0.0
		var lamp := f * Transform3D(forward, f.affine_inverse() * at(Vector3(s * 0.65, 0.655, -2.135)))
		i.lathe(chrome, lamp, [Vector2(0.105, 0.0), Vector2(0.105, 0.045), Vector2(0.100, 0.058), Vector2(0.088, 0.058), Vector2(0.082, 0.045), Vector2(0.05, 0.02), Vector2(0.0, 0.012)], 18)
		if not broken:
			i.lathe(b.M("CarLens", Color(0.42, 0.42, 0.38), 0.12), lamp, [Vector2(0.087, 0.046), Vector2(0.06, 0.062), Vector2(0.03, 0.069), Vector2(0.0, 0.071)], 18)
		i.rbox(b.M("CarAmber", Color(0.42, 0.16, 0.02), 0.25), f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(s * 0.79, 0.655, -2.11))), Vector3(0.08, 0.12, 0.05), 0.014)
		# Tail lamps in chrome frames, their ribs, the reversing lamp.
		var tail := f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(s * 0.62, 0.68, 2.158)))
		i.rbox(chrome, tail, Vector3(0.40, 0.155, 0.05), 0.018)
		var red: Material = b.M("CarTailDead", Color(0.05, 0.03, 0.025), 0.9) if burnt else b.M("CarTail", Color(0.30, 0.012, 0.012), 0.2)
		i.rbox(red, tail.translated_local(Vector3(s * 0.035, 0, 0.022)), Vector3(0.29, 0.115, 0.03), 0.014)
		for n in 4:
			i.box(red, tail.translated_local(Vector3(s * 0.035, -0.036 + n * 0.024, 0.038)), Vector3(0.27, 0.007, 0.008))
		i.rbox(b.M("CarLens", Color(0.42, 0.42, 0.38), 0.12), tail.translated_local(Vector3(-s * 0.15, 0, 0.022)), Vector3(0.055, 0.105, 0.028), 0.012)
		# A chrome strip along the side, door handles, a mirror, the sill.
		var strip: Array = []
		for n in 9:
			var z := lerpf(-0.93, 0.93, n / 8.0)
			if state != SOUND and s < 0.0 and z > DOOR[0] - 0.02 and z < DOOR[1] + 0.02:
				continue
			strip.append(at(Vector3(s * (_side_x(z, 0.52) + 0.004), 0.52, z)))
		if state != SOUND and s < 0.0:
			strip = strip.slice(-3)
		i.tube(chrome, strip, 0.010, 5)
		for d in ([DOOR[1] - 0.17, 0.80] if state == SOUND or s > 0.0 else [0.80]):
			i.rbox(chrome, f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(s * (_side_x(d, 0.775) + 0.016), 0.775, d))), Vector3(0.018, 0.024, 0.13), 0.008)
			i.box(black, f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(s * (_side_x(d, 0.775) + 0.001), 0.775, d))), Vector3(0.012, 0.04, 0.10))
		if not burnt and not (state != SOUND and s < 0.0):
			var m := f * Transform3D(Basis(Vector3.UP, -s * 0.2), Vector3(s * 0.90, 0.965, -0.70))
			i.tube(chrome, [f * Vector3(s * 0.82, 0.905, -0.68), m.origin], 0.011, 5)
			i.rbox(chrome, m, Vector3(0.15, 0.095, 0.05), 0.022)
			i.box(b.M("CarMirror", Color(0.2, 0.22, 0.23), 0.05), m.translated_local(Vector3(0, 0, 0.026)), Vector3(0.12, 0.07, 0.003))
	i.rbox(chrome, f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(0, 0.80, 2.185))), Vector3(0.5, 0.02, 0.02), 0.007)   # the boot's handle
	i.lathe(b.M("CarPipe", Color(0.12, 0.09, 0.07), 0.9, 0.0, true), f * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.55, 0.26, 1.85)), [Vector2(0.027, 0), Vector2(0.027, 0.36), Vector2(0.021, 0.36), Vector2(0.021, 0.2), Vector2(0, 0.2)], 10)
	if not burnt:
		i.tube(chrome, [f * Vector3(0.70, 0.9, -0.95), f * Vector3(0.74, 1.62, -0.72)], [0.004, 0.0015], 4)


static func _side_x(z: float, y: float) -> float:
	var s := _section(z)
	for n in range(5, 12):
		if s[n + 1].y <= y:
			return lerpf(s[n].x, s[n + 1].x, clampf((s[n].y - y) / maxf(s[n].y - s[n + 1].y, 0.001), 0.0, 1.0))
	return s[12].x


## A tyre with rounded shoulders and grooves on a steel wheel with a chrome cap. `c` is the
## middle of its outer face; `s` the side of the car it's on.
func _wheel(c: Vector3, s: float, r: float, flat := false) -> void:
	var out := f * Transform3D(Basis(Vector3.BACK, -s * PI * 0.5) * Basis(Vector3.UP, rng.randf() * TAU), c + Vector3(0, -0.055 if flat else 0.0, 0))
	if flat:   # squashed under the rim
		out = f * Transform3D(Basis(Vector3.BACK, -s * PI * 0.5), c + Vector3(0, -0.05, 0))
	var steel: Material = b.M("CarBurntSteel", Color(0.16, 0.10, 0.07), 0.9, 0.0, true) if state == BURNT else b.M("CarWheel", Color(0.20, 0.20, 0.205), 0.45, 0.0, true)
	var rim := r * 0.62
	if state != BURNT:
		var tyre: Material = b.M("CarTyre", Color(0.032, 0.031, 0.030), 0.92, 0.0, true)
		var w := 0.21
		var outline := [Vector2(rim, -w + 0.012), Vector2(r * 0.80, -w - 0.004), Vector2(r * 0.94, -w + 0.012), Vector2(r * 0.99, -w + 0.034)]
		for g in 3:   # the tread's grooves
			var y := -w + 0.062 + g * 0.0415
			outline.append_array([Vector2(r, y - 0.006), Vector2(r - 0.010, y - 0.002), Vector2(r - 0.010, y + 0.004), Vector2(r, y + 0.008)])
		outline.append_array([Vector2(r * 0.99, -0.034), Vector2(r * 0.94, -0.012), Vector2(r * 0.80, 0.004), Vector2(r * 0.70, 0.002), Vector2(r * 0.685, -0.004), Vector2(rim, -0.012)])
		if flat:
			outline = outline.map(func(p: Vector2) -> Vector2: return Vector2(minf(p.x, r * 0.93), p.y * 1.12))
		k.lathe(tyre, out, outline, 26)
	k.lathe(steel, out, [Vector2(rim + 0.004, -0.20), Vector2(rim + 0.012, -0.012), Vector2(rim + 0.004, -0.004), Vector2(rim - 0.012, -0.008), Vector2(rim - 0.022, -0.045), Vector2(rim * 0.80, -0.055), Vector2(rim * 0.72, -0.030), Vector2(rim * 0.50, -0.022), Vector2(rim * 0.46, -0.03), Vector2(0, -0.03)], 22)
	for n in 10:   # the holes round it
		var a := TAU * n / 10.0
		i.lathe(b.black(), out * Transform3D(Basis(), Vector3(cos(a) * rim * 0.80, -0.0535, sin(a) * rim * 0.80)), [Vector2(0.016, 0.0), Vector2(0.016, 0.004), Vector2(0.0, 0.004)], 7)
	if state == BURNT:
		return
	var cap: Material = b.M("CarChrome", Color(0.66, 0.66, 0.66), 0.22, 0.0, true)
	i.lathe(cap, out, [Vector2(rim * 0.60, -0.030), Vector2(rim * 0.60, -0.018), Vector2(rim * 0.54, -0.006), Vector2(rim * 0.34, 0.006), Vector2(rim * 0.22, 0.008), Vector2(rim * 0.19, 0.020), Vector2(rim * 0.10, 0.026), Vector2(0, 0.027)], 20)


# --- The ambulance ---------------------------------------------------------------------------

## An old box ambulance: a cab with a bonnet, a tall body behind it. Same space as a car's.
func ambulance(frame: Transform3D, white: Color) -> void:
	f = frame
	state = WRECKED
	rng.seed = 77
	_hits = [[Vector3(0.7, 0.85, -2.45), 0.45, Vector3(-0.05, 0.0, 0.14)], [Vector3(-1.05, 1.0, 1.0), 0.5, Vector3(0.06, 0, 0)]]
	k.into = f.affine_inverse()
	i.into = k.into
	k.paint = Color(white, 0.25)
	i.paint = Color(0.3, 0.7, 0.0, 0.5)
	var dark: Material = b.M("CarUnder", Color(0.025, 0.023, 0.021), 0.95)
	var chrome: Material = b.M("CarChrome", Color(0.66, 0.66, 0.66), 0.22, 0.0, true)
	var black: Material = b.black()
	var arch := 0.46
	var axles := [-1.7, 1.6]
	# The body behind the cab: big rounded edges, arches cut over the rear wheels. Its back is open.
	var body := func(z0: float, z1: float, half: float, hem: float, tops: Callable, close_front: bool, close_back: bool) -> void:
		var zs: Array = [z0, z0 + 0.03, z0 + 0.10]
		for a: float in axles:
			if a - arch > z0 + 0.1 and a + arch < z1 - 0.1:
				zs.append(a - arch - 0.006)
				for n in 11:
					zs.append(a - arch * cos(PI * n / 10.0))
				zs.append(a + arch + 0.006)
		zs.append_array([z1 - 0.10, z1 - 0.03, z1])
		zs.sort()
		for s: float in [-1.0, 1.0]:
			var rows: Array = []
			for z: float in zs:
				var top: float = tops.call(z)
				var y0 := hem
				for a: float in axles:
					if absf(z - a) < arch:
						y0 = maxf(y0, 0.38 + sqrt(arch * arch - (z - a) * (z - a)))
				var end := 0.0
				if close_front:
					end = maxf(end, 0.08 - sqrt(maxf(0.0064 - pow(maxf(z0 + 0.08 - z, 0.0), 2.0), 0.0)))
				var w := half - end
				var row: Array = [Vector3(0, top + 0.03, z), Vector3(s * w * 0.6, top + 0.02, z), Vector3(s * (w - 0.12), top, z), Vector3(s * (w - 0.035), top - 0.035, z), Vector3(s * w, top - 0.12, z)]
				for n in range(1, 7):
					var y := lerpf(top - 0.12, y0, n / 6.0)
					row.append(Vector3(s * (w - 0.03 * smoothstep(0.7, 0.3, y)), y, z))
				rows.append(row.map(func(p: Vector3) -> Vector3: return at(p)))
			k.sheet(rows)
		for e in ([z0] if close_front else []) + ([z1] if close_back else []):
			var rows: Array = []
			var top: float = tops.call(e)
			var w := half - (0.08 if e == z0 else 0.0)
			for q in [[0.0, top + 0.03], [w * 0.6, top + 0.02], [w - 0.12, top], [w - 0.035, top - 0.035], [w, top - 0.12], [w, lerpf(top, hem, 0.5)], [w - 0.03, hem]]:
				var row: Array = []
				for n in 7:
					row.append(at(Vector3(lerpf(-q[0], q[0], n / 6.0), q[1], e)))
				rows.append(row)
			k.sheet(rows)
		k.flush(PAINT, f * Vector3(0, 0.9, (z0 + z1) * 0.5))
	body.call(-1.18, 2.40, 1.05, 0.42, func(_z: float) -> float: return 2.52, true, false)
	# The cab: bonnet up to the windscreen, then its roof.
	body.call(-2.5, -1.45, 0.98, 0.36, func(z: float) -> float: return lerpf(1.02, 1.12, clampf((z + 2.5) / 1.0, 0.0, 1.0)), true, false)
	var post := [[0.0, -1.62, 0.0, -1.22], [0.62, -1.60, 0.58, -1.21], [0.86, -1.55, 0.82, -1.18], [0.96, -1.46, 0.90, -1.12], [0.97, -1.40, 0.92, -1.06], [0.97, -1.0, 0.92, -0.95]]
	var up := [0.0, 0.08, 0.5, 0.9, 1.0]
	for s: float in [-1.0, 1.0]:
		var rows: Array = []
		var glass: Array = []
		for v: float in up:
			var row: Array = []
			for q: Array in post:
				row.append(at(Vector3(s * lerpf(q[0], q[2], v), lerpf(1.10, 1.90, v), lerpf(q[1], q[3], v))))
			rows.append(row)
			if v > 0.0 and v < 1.0:
				glass.append(row.slice(0, 3).map(func(p: Vector3) -> Vector3: return p + f.basis.z * 0.012))
		k.sheet(rows, false, [], func(r: int, c: int) -> bool: return r in [1, 2] and c < 2)
		i.sheet(glass)
		var cap: Array = []
		for q: Array in post:
			cap.append([at(Vector3(s * q[2], 1.90, q[3])), at(Vector3(s * q[2] * 0.96, 1.95, q[3] + 0.05)), at(Vector3(0, 1.99, q[3] + 0.09))])
		k.sheet(cap)
	k.flush(PAINT, f * Vector3(0, 1.3, -0.9))
	i.flush(GLASS, f * Vector3(0, 1.3, -0.9))
	i.box(black, f * Transform3D(Basis(), Vector3(0, 1.45, -1.19)), Vector3(1.7, 0.8, 0.02))   # the dark behind the glass
	i.rbox(black, f * Transform3D(Basis(), Vector3(0, 1.12, -1.38)), Vector3(1.7, 0.14, 0.24), 0.04)
	# Cab side windows and the doors' lines, windows in the body, vents.
	for s: float in [-1.0, 1.0]:
		i.rbox(black, f * Transform3D(Basis(Vector3.BACK, s * 0.055), Vector3(s * 0.945, 1.50, -1.18)), Vector3(0.02, 0.5, 0.30), 0.009)
		i.rbox(chrome, f * Transform3D(Basis(), Vector3(s * 1.06, 1.88, 0.75)), Vector3(0.03, 0.46, 1.06), 0.012)
		i.rbox(b.M("AmbFrosted", Color(0.24, 0.27, 0.27), 0.35, 0.0, true), f * Transform3D(Basis(), Vector3(s * 1.068, 1.88, 0.75)), Vector3(0.03, 0.38, 0.98), 0.01)
		i.box(black, f * Transform3D(Basis(), Vector3(s * 1.055, 1.5, -0.35)), Vector3(0.008, 1.7, 0.012))
		i.box(black, f * Transform3D(Basis(), Vector3(s * 1.055, 1.5, -1.0)), Vector3(0.008, 1.7, 0.012))
		i.rbox(chrome, f * Transform3D(Basis(), Vector3(s * 1.07, 1.22, -0.46)), Vector3(0.02, 0.03, 0.14), 0.008)
		var m := f * Transform3D(Basis(Vector3.UP, -s * 0.2), Vector3(s * 1.16, 1.45, -1.52))
		i.tube(black, [f * Vector3(s * 0.96, 1.40, -1.42), m.origin], 0.012, 5)
		i.rbox(black, m, Vector3(0.15, 0.24, 0.05), 0.02)
		var lamp := f * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), f.affine_inverse() * at(Vector3(s * 0.70, 0.80, -2.49)))
		i.lathe(chrome, lamp, [Vector2(0.115, 0.0), Vector2(0.115, 0.04), Vector2(0.108, 0.052), Vector2(0.09, 0.05), Vector2(0.05, 0.02), Vector2(0.0, 0.012)], 18)
		if s < 0.0:
			i.lathe(b.M("CarLens", Color(0.42, 0.42, 0.38), 0.12), lamp, [Vector2(0.094, 0.044), Vector2(0.06, 0.06), Vector2(0.0, 0.07)], 18)
		i.rbox(b.M("CarAmber", Color(0.42, 0.16, 0.02), 0.25), f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(s * 0.88, 0.80, -2.47))), Vector3(0.08, 0.13, 0.05), 0.014)
		i.rbox(b.M("CarTail", Color(0.30, 0.012, 0.012), 0.2), f * Transform3D(Basis(), Vector3(s * 0.93, 0.62, 2.41)), Vector3(0.12, 0.26, 0.04), 0.015)
		for z: float in axles:
			_wheel(Vector3(s * 0.97, 0.38, z), s, 0.38)
			var well: Array = []
			for n in 13:
				var t := PI * n / 12.0
				var p := Vector3(0, 0.38 + arch * sin(t), z - arch * cos(t))
				well.append([f * Vector3(s * 0.99, p.y, p.z), f * Vector3(s * 0.5, p.y + 0.02, p.z), f * Vector3(s * 0.5, 0.2, p.z)])
			k.sheet(well)
			k.flush(dark, f * Vector3(s * 0.6, 3.5, z))
	i.box(black, f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(0, 0.80, -2.515))), Vector3(1.05, 0.26, 0.04))
	for n in 6:
		i.box(chrome, f * Transform3D(Basis(), f.affine_inverse() * at(Vector3(0, 0.69 + n * 0.044, -2.54))), Vector3(1.03, 0.012, 0.014))
	k.rbox(chrome, f * Transform3D(Basis(), Vector3(0, 0.46, -2.57)), Vector3(1.98, 0.17, 0.10), 0.035)
	k.rbox(b.M("CarRubber", Color(0.02, 0.02, 0.02), 0.85), f * Transform3D(Basis(), Vector3(0, 0.44, 2.47)), Vector3(2.0, 0.12, 0.16), 0.03)
	k.box(dark, f * Transform3D(Basis(), Vector3(0, 0.36, 0)), Vector3(1.3, 0.12, 4.8))
	k.paint = Color.WHITE
	i.paint = Color.WHITE
	k.into = Transform3D.IDENTITY
	i.into = Transform3D.IDENTITY
