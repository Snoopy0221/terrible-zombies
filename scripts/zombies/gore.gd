class_name Gore
extends Node3D
## Blood for the zombies: bullet holes with blood
## running down from them on the body, a spray out the back of every shot that
## lands as irregular splats on whatever it hits, drips that leave a trail
## behind a wounded zombie, smears where a bleeding body is dragged, and pools
## under one lying still.
##
## Everything on surfaces is a Decal, so it sits on floors, walls, props and the
## zombies' skinned bodies alike. Droplets in the air are one MultiMesh. All of
## it is pooled and capped (the oldest goes first), so it can't grow without end.
## The textures are drawn in code at startup; there are no image files.
##
## One Gore node per scene; Gore.find(tree) makes it on first use.

## Render layer of the zombies' meshes: body decals only paint this layer and
## floor decals never do (a splat on the floor shouldn't paint the zombie
## standing in it).
const BODY_LAYER := 2
const WORLD_LAYERS := 1

const MAX_DROPS := 500
const MAX_SPLATS := 900          ## floor and wall decals, recycled oldest first
const MAX_BODY_MARKS := 14       ## holes + streaks per body part
## Shots landing within this of an existing hole open that wound up instead of
## making a new one: each widens it, until it's a gaping crater.
const WOUND_MERGE_DIST := 0.07
const WOUND_GROWTH := 1.35
const MAX_WOUND_SIZE := 0.24
const DROP_LIFE := 3.0
const GRAVITY := 9.8
## Each droplet looks this many physics ticks ahead for something to land on, then
## flies that far without looking again: a third of the raycasts, and it lands on the
## same spot (gravity bends its path by about 3 mm meanwhile).
const LOOK_AHEAD := 3
const COLOR := Color(0.27, 0.008, 0.012)
const WET := 0.55   ## its roughness: any lower and thin marks mirror the lamps

static var _textures := {}        ## kind -> [Texture2D], once drawn
static var _wet: ImageTexture     ## how shiny blood is: the decals' ORM texture
static var _images := {}          ## kind -> [Image], drawn on a worker thread
static var _task := -1

var _drop_pos := PackedVector3Array()
var _drop_vel := PackedVector3Array()
var _drop_size := PackedFloat32Array()
var _drop_age := PackedFloat32Array()
var _drop_look := PackedInt32Array()       ## ticks until it looks ahead again, or lands
var _drop_lands := []                      ## what it lands on then: a ray's result, or null
var _ray: PhysicsRayQueryParameters3D      ## one, used for every droplet
var _multimesh: MultiMesh
var _splats: Array[Decal] = []
var _splat_next := 0
var _growing := []               ## [{decal, part, from, dir, length, t, time, width}]
var _pools := {}                 ## owner -> Decal
var _rng := RandomNumberGenerator.new()


static func find(tree: SceneTree) -> Gore:
	var g := tree.get_first_node_in_group("gore") as Gore
	if g == null and tree.current_scene:
		g = Gore.new()
		g.name = "Gore"
		g.add_to_group("gore")
		tree.current_scene.add_child(g)
	return g


func _ready() -> void:
	add_to_group("gore")
	_rng.randomize()
	if not _textures.is_empty():
		_keep_in_atlas()   # drawn in an earlier game
	elif _task < 0:
		_task = WorkerThreadPool.add_task(_draw_images, false, "Gore textures")   # ~0.25 s: off the main thread
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var drop := SphereMesh.new()
	drop.radius = 0.5
	drop.height = 1.0
	drop.radial_segments = 6
	drop.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR
	mat.roughness = 0.15
	drop.material = mat
	mm.mesh = drop
	mm.instance_count = MAX_DROPS
	mm.visible_instance_count = 0
	_multimesh = mm
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 1000.0
	add_child(mmi)


# --- What zombies call ---------------------------------------------------------

## A bullet (or blade, blast) hit `part` at `point`, travelling along `dir`;
## `normal` is the body surface there. A hole and a run of blood on the body,
## a puff back toward the shooter and a spray out the back.
func hit(part: Node3D, point: Vector3, dir: Vector3, normal: Vector3, energy: float) -> void:
	dir = dir.normalized()
	var back := clampi(roundi(5 + 5 * energy), 4, 14)
	var out := clampi(roundi(18 + 22 * energy), 14, 60)
	spray(point - dir * 0.02, -dir + Vector3.UP * 0.4, back, 1.2, 2.8, 0.45)
	spray(point + dir * 0.05, dir + Vector3.UP * 0.15, out, 2.5, 6.5, 0.35)
	if part and ready_to_paint():
		mark_body(part, point, normal, energy)


## Droplets flying out from `at` around `dir`. spread: cone half-width, 0..1.
func spray(at: Vector3, dir: Vector3, count: int, min_speed: float, max_speed: float, spread: float) -> void:
	var d := dir.normalized()
	for i in count:
		var jitter := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * spread
		var v := (d + jitter).normalized() * _rng.randf_range(min_speed, max_speed)
		_add_drop(at, v, _rng.randf_range(0.008, 0.022))


## A drop or two falling off a wound (call it now and then while it bleeds).
func drip(at: Vector3, carry: Vector3, size := 1.0) -> void:
	var v := carry * 0.6 + Vector3(_rng.randf_range(-0.15, 0.15), -0.3, _rng.randf_range(-0.15, 0.15))
	_add_drop(at, v, _rng.randf_range(0.012, 0.022) * size)


## A bullet hole and blood running down from it, painted on `part`'s skin
## (they stay on it as it moves).
func mark_body(part: Node3D, point: Vector3, normal: Vector3, energy: float) -> void:
	var n := normal.normalized()
	var near := _hole_near(part, point)
	if near:
		_widen(near, energy)
		if int(near.get_meta("hits")) % 2 == 0:
			_add_streak(part, near.global_position, n, near.size.x * 0.5, energy)
		return
	var marks := int(part.get_meta("gore_marks", 0))
	if marks >= MAX_BODY_MARKS:
		return
	part.set_meta("gore_marks", marks + 2)
	var hole := _decal("hole", BODY_LAYER)
	part.add_child(hole)
	var s := _rng.randf_range(0.035, 0.05) * clampf(0.8 + 0.2 * energy, 0.8, 1.4)
	hole.size = Vector3(s, 0.08, s)
	hole.global_transform = Transform3D(_basis_on(n, Vector3.ZERO), point)
	hole.set_meta("hits", 1)
	hole.add_to_group("gore_holes")
	_add_streak(part, point, n, s * 0.7, energy)


## Blood soaked into a body's clothes: a wide stain on `part`, for good.
func stain(part: Node3D, point: Vector3, normal: Vector3, width: float) -> void:
	var d := _decal("splat", BODY_LAYER)
	part.add_child(d)
	d.modulate = Color(0.42, 0.36, 0.36)   # dried
	d.size = Vector3(width, 0.3, width)
	d.global_transform = Transform3D(_basis_on(normal.normalized(), Vector3.ZERO), point)


## An existing hole on `part` close to `point`, if any.
func _hole_near(part: Node3D, point: Vector3) -> Decal:
	var best: Decal = null
	var best_d := WOUND_MERGE_DIST
	for c in part.get_children():
		if c is Decal and (c as Node).has_meta("hits"):
			var d := (c as Decal).global_position.distance_to(point)
			if d < maxf(best_d, (c as Decal).size.x * 0.45):
				best = c
				best_d = d
	return best


## Another hit in the same wound: it opens wider and goes ragged and raw.
func _widen(hole: Decal, energy: float) -> void:
	var hits := int(hole.get_meta("hits")) + 1
	hole.set_meta("hits", hits)
	var s := minf(hole.size.x * lerpf(1.15, WOUND_GROWTH, clampf(energy, 0.0, 1.0)) + 0.01, MAX_WOUND_SIZE)
	hole.size = Vector3(s, maxf(0.08, s * 0.8), s)
	if hits >= 3:
		hole.texture_albedo = _pick("crater")


## Blood running down the skin from a wound.
func _add_streak(part: Node3D, point: Vector3, n: Vector3, width: float, energy: float) -> void:
	# The run: along the skin, downhill.
	var down := Vector3.DOWN - n * Vector3.DOWN.dot(n)
	if down.length() < 0.2:
		down = (Vector3.FORWARD - n * Vector3.FORWARD.dot(n))   # hit square from above
	down = down.normalized()
	var streak := _decal("streak", BODY_LAYER)
	part.add_child(streak)
	streak.size = Vector3(width, 0.08, 0.01)
	streak.global_transform = Transform3D(_basis_on(n, down), point)
	_growing.append({"decal": streak, "part": part, "from": part.to_local(point),
			"dir": part.global_basis.inverse() * down, "normal": part.global_basis.inverse() * n,
			"length": _rng.randf_range(0.12, 0.3) * clampf(energy, 0.7, 1.6),
			"width": width, "t": 0.0, "time": _rng.randf_range(1.2, 2.5)})


## A smear from `from` to `to` on the floor (a bleeding body dragged along).
func smear(from: Vector3, to: Vector3, width: float, normal := Vector3.UP) -> void:
	var along := to - from
	along -= normal * along.dot(normal)
	if along.length() < 0.02 or not ready_to_paint():
		return
	var d := _next_splat("smear")
	d.size = Vector3(width, 0.25, along.length() + width * 0.5)
	d.global_transform = Transform3D(_basis_on(normal, along.normalized()), (from + to) * 0.5)
	d.modulate = Color(1, 1, 1, _rng.randf_range(0.7, 0.95))


## Grows a pool under a body lying still. Call repeatedly; `owner` keys the pool.
func pool(owner: Object, at: Vector3, max_radius: float, delta: float) -> void:
	if not ready_to_paint():
		return
	var d: Decal = _pools.get(owner)
	if d == null or not is_instance_valid(d):
		d = _decal("pool", WORLD_LAYERS)
		add_child(d)
		d.size = Vector3(0.1, 0.4, 0.1)
		d.global_transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at + Vector3.UP * 0.05)
		_pools[owner] = d
		if owner is Node:
			(owner as Node).tree_exiting.connect(func() -> void: _pools.erase(owner), CONNECT_ONE_SHOT)
	var r := minf(d.size.x + delta * 0.12, max_radius * 2.0)
	d.size = Vector3(r, 0.4, r * 1.15)


# --- Droplets ------------------------------------------------------------------

func _add_drop(at: Vector3, vel: Vector3, size: float) -> void:
	if _drop_pos.size() >= MAX_DROPS:
		_remove_drop(0)
	_drop_pos.append(at)
	_drop_vel.append(vel)
	_drop_size.append(size)
	_drop_age.append(0.0)
	_drop_look.append(0)
	_drop_lands.append(null)


func _remove_drop(i: int) -> void:
	_drop_pos.remove_at(i)
	_drop_vel.remove_at(i)
	_drop_size.remove_at(i)
	_drop_age.remove_at(i)
	_drop_look.remove_at(i)
	_drop_lands.remove_at(i)


func _physics_process(delta: float) -> void:
	if _drop_pos.is_empty():
		if _multimesh.visible_instance_count != 0:
			_multimesh.visible_instance_count = 0
		return
	var space := get_world_3d().direct_space_state
	var fall := Vector3.DOWN * GRAVITY * delta
	var i := 0
	while i < _drop_pos.size():
		var p := _drop_pos[i]
		var v := _drop_vel[i] + fall
		if _drop_look[i] <= 0:
			_look_ahead(space, i, p, v, fall, delta)
		_drop_look[i] -= 1
		_drop_age[i] += delta
		if _drop_look[i] == 0 and _drop_lands[i] != null:
			var hit_info: Dictionary = _drop_lands[i]
			_land(hit_info.position, hit_info.normal, v, _drop_size[i])
			_remove_drop(i)
			continue
		if _drop_age[i] > DROP_LIFE:
			_remove_drop(i)
			continue
		p += v * delta
		_drop_pos[i] = p
		_drop_vel[i] = v
		var speed := v.length()
		var s := _drop_size[i]
		var b: Basis
		if speed > 1.67:   # fast ones are drawn out along the way they fly
			b = Basis.looking_at(v, Vector3.UP if absf(v.y) < 0.99 * speed else Vector3.RIGHT)
			b = b.scaled(Vector3(s, s, s * (1.0 + minf(speed * 0.03, 1.5) * 2.0)))
		else:
			b = Basis.from_scale(Vector3(s, s, s))
		_multimesh.set_instance_transform(i, Transform3D(b, p))
		i += 1
	_multimesh.visible_instance_count = _drop_pos.size()


## Looks along droplet i's next LOOK_AHEAD ticks (v is its speed in the first of them)
## and notes what it runs into, and when.
func _look_ahead(space: PhysicsDirectSpaceState3D, i: int, p: Vector3, v: Vector3, fall: Vector3, delta: float) -> void:
	var there := p + (v * LOOK_AHEAD + fall * (LOOK_AHEAD * (LOOK_AHEAD - 1) * 0.5)) * delta
	if _ray == null:
		_ray = PhysicsRayQueryParameters3D.create(p, there, Combat.LAYER_WORLD | Combat.LAYER_PROPS)
	_ray.from = p
	_ray.to = there
	var hit_info := space.intersect_ray(_ray)
	if hit_info.is_empty():
		_drop_look[i] = LOOK_AHEAD
		_drop_lands[i] = null
	else:
		var share := p.distance_to(hit_info.position) / maxf(p.distance_to(there), 0.0001)
		_drop_look[i] = clampi(ceili(share * LOOK_AHEAD), 1, LOOK_AHEAD)
		_drop_lands[i] = hit_info


## A droplet hit a surface: a splat, longer the more slanted and faster it came in.
func _land(at: Vector3, normal: Vector3, vel: Vector3, size: float) -> void:
	if not ready_to_paint():
		return
	var along := vel - normal * vel.dot(normal)
	var slant := along.length() / maxf(vel.length(), 0.01)
	var d := _next_splat("splat")
	var s := size * _rng.randf_range(3.5, 7.5) * clampf(vel.length() * 0.35, 0.6, 1.8)
	var stretch := 1.0 + slant * 1.6
	d.size = Vector3(s, 0.12, s * stretch)
	var face := along.normalized() if along.length() > 0.05 else Vector3.ZERO
	d.global_transform = Transform3D(_basis_on(normal, face), at)
	d.modulate = Color(_rng.randf_range(0.8, 1.0), 1, 1, _rng.randf_range(0.85, 1.0))


# --- Body streaks run down over time -----------------------------------------

func _process(delta: float) -> void:
	var i := 0
	while i < _growing.size():
		var g: Dictionary = _growing[i]
		if not is_instance_valid(g.decal) or not is_instance_valid(g.part):   # zombie freed
			_growing.remove_at(i)
			continue
		var d: Decal = g.decal
		g.t = minf(float(g.t) + delta / float(g.time), 1.0)
		var length: float = float(g.length) * ease(g.t, 0.6)
		var dir: Vector3 = g.dir
		var from: Vector3 = g.from
		d.size = Vector3(g.width, 0.08, maxf(length, 0.01))
		d.transform = Transform3D(_basis_on(g.normal, dir), from + dir * length * 0.5)
		if g.t >= 1.0:
			_growing.remove_at(i)
			continue
		i += 1


# --- Helpers -------------------------------------------------------------------

## A decal basis that projects onto a surface with this normal; its long
## (texture v) axis lies along `along` when given, else a random direction.
func _basis_on(normal: Vector3, along: Vector3) -> Basis:
	var y := normal.normalized()
	var z := along
	if z.length() < 0.01:
		z = y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD).rotated(y, _rng.randf() * TAU)
	z = (z - y * z.dot(y)).normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, z)


func _next_splat(kind: String) -> Decal:
	var d: Decal
	if _splats.size() < MAX_SPLATS:
		d = _decal(kind, WORLD_LAYERS)
		add_child(d)
		_splats.append(d)
	else:
		d = _splats[_splat_next]
		_splat_next = (_splat_next + 1) % MAX_SPLATS
		d.texture_albedo = _pick(kind)
	return d


func _decal(kind: String, layers: int) -> Decal:
	var d := Decal.new()
	d.texture_orm = _wet
	d.texture_albedo = _pick(kind)
	d.cull_mask = layers
	d.albedo_mix = 1.0
	d.upper_fade = 0.15
	d.lower_fade = 0.15
	d.normal_fade = 0.4
	return d


func _pick(kind: String) -> Texture2D:
	var list: Array = _textures[kind]
	return list[_rng.randi() % list.size()]


# --- Textures, drawn once ------------------------------------------------------

## True once the textures exist; until then (a fraction of a second after the
## first zombie appears) no marks are made.
func ready_to_paint() -> bool:
	if not _textures.is_empty():
		return true
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		for kind: String in _images:
			_textures[kind] = (_images[kind] as Array).map(func(img: Image) -> Texture2D: return ImageTexture.create_from_image(img))
		_images.clear()
		var orm := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		orm.fill(Color(1.0, WET, 0.0, 1.0))
		_wet = ImageTexture.create_from_image(orm)
		_keep_in_atlas()
	return not _textures.is_empty()


## Decal textures share one big texture, drawn again whenever one it doesn't hold is
## used and with any that nothing uses thrown out: a hitch. A hidden decal of each
## keeps them all in it, from the start.
func _keep_in_atlas() -> void:
	for kind: String in _textures:
		for tex: Texture2D in _textures[kind]:
			var d := Decal.new()
			d.texture_albedo = tex
			d.texture_orm = _wet
			d.visible = false
			add_child(d, false, Node.INTERNAL_MODE_BACK)


static func _draw_images() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var out := {}
	out["splat"] = []
	for i in 6:
		out["splat"].append(_splat_texture(rng, 128, i % 2 == 0))
	out["pool"] = [_splat_texture(rng, 256, false, 0.42, 4), _splat_texture(rng, 256, false, 0.42, 6)]
	out["smear"] = [_smear_texture(rng), _smear_texture(rng)]
	out["hole"] = [_hole_texture(rng), _hole_texture(rng)]
	out["crater"] = [_crater_texture(rng), _crater_texture(rng)]
	out["streak"] = [_streak_texture(rng), _streak_texture(rng), _streak_texture(rng)]
	_images = out


## An irregular blob with a lumpy edge and droplets flung around it.
static func _splat_texture(rng: RandomNumberGenerator, px: int, satellites: bool,
		radius := 0.3, harmonics := 7) -> Image:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var amp := []
	var phase := []
	for h in harmonics:
		amp.append(rng.randf_range(0.02, 0.09) / (1.0 + h * 0.3))
		phase.append(rng.randf() * TAU)
	var dots := []
	if satellites:
		for k in rng.randi_range(5, 12):
			var a := rng.randf() * TAU
			var r := rng.randf_range(radius + 0.05, 0.47)
			dots.append([Vector2(cos(a), sin(a)) * r, rng.randf_range(0.015, 0.045)])
	for y in px:
		for x in px:
			var p := Vector2(x + 0.5, y + 0.5) / px - Vector2(0.5, 0.5)
			var ang := atan2(p.y, p.x)
			var edge := radius
			for h in harmonics:
				edge += float(amp[h]) * sin(ang * (h + 2) + float(phase[h]))
			var dist := p.length()
			var a := clampf((edge - dist) * px * 0.5, 0.0, 1.0)
			for dot: Array in dots:
				a = maxf(a, clampf(((dot[1] as float) - p.distance_to(dot[0])) * px * 0.5, 0.0, 1.0))
			if a > 0.0:
				var dark := clampf(1.0 - dist / maxf(edge, 0.01), 0.0, 1.0)
				img.set_pixel(x, y, Color(COLOR.r * (1.15 - 0.45 * dark), COLOR.g, COLOR.b, a))
	return img


## A dark entry hole with a ragged red rim.
static func _hole_texture(rng: RandomNumberGenerator) -> Image:
	var px := 64
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ph := rng.randf() * TAU
	for y in px:
		for x in px:
			var p := Vector2(x + 0.5, y + 0.5) / px - Vector2(0.5, 0.5)
			var d := p.length()
			var rim := 0.36 + 0.06 * sin(atan2(p.y, p.x) * 5.0 + ph) + 0.03 * sin(atan2(p.y, p.x) * 11.0)
			if d < 0.13:
				img.set_pixel(x, y, Color(0.06, 0.0, 0.0, 1.0))
			elif d < rim:
				var t := (d - 0.13) / (rim - 0.13)
				img.set_pixel(x, y, Color(lerpf(0.18, COLOR.r * 1.1, t), 0.01, 0.015, clampf((rim - d) * px * 0.5, 0.0, 1.0)))
	return img


## A wound opened up by several hits: a dark, deep middle, a wide band of raw
## red flesh with a lumpy edge, and torn bits around it.
static func _crater_texture(rng: RandomNumberGenerator) -> Image:
	var px := 128
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ph := []
	for k in 4:
		ph.append(rng.randf() * TAU)
	var bits := []
	for k in rng.randi_range(6, 11):
		var a := rng.randf() * TAU
		bits.append([Vector2(cos(a), sin(a)) * rng.randf_range(0.36, 0.47), rng.randf_range(0.015, 0.04)])
	for y in px:
		for x in px:
			var p := Vector2(x + 0.5, y + 0.5) / px - Vector2(0.5, 0.5)
			var d := p.length()
			var ang := atan2(p.y, p.x)
			var core := 0.15 + 0.035 * sin(ang * 3.0 + float(ph[0])) + 0.02 * sin(ang * 7.0 + float(ph[1]))
			var rim := 0.37 + 0.045 * sin(ang * 5.0 + float(ph[2])) + 0.025 * sin(ang * 11.0 + float(ph[3]))
			var col := Color(0, 0, 0, 0)
			if d < core:
				col = Color(0.08, 0.0, 0.005, 1.0)
			elif d < rim:
				var t := (d - core) / (rim - core)
				var fleck := 0.08 * sin(x * 1.7) * sin(y * 1.3)
				col = Color(lerpf(0.22, 0.62, t) + fleck, lerpf(0.0, 0.07, t), lerpf(0.01, 0.07, t),
						clampf((rim - d) * px * 0.5, 0.0, 1.0))
			for b: Array in bits:
				var a := clampf(((b[1] as float) - p.distance_to(b[0])) * px * 0.5, 0.0, 1.0)
				if a > col.a:
					col = Color(COLOR.r, COLOR.g, COLOR.b, a)
			if col.a > 0.0:
				img.set_pixel(x, y, col)
	return img


## Blood running down from a wound: a wobbly line that thins, with a bead at the end.
## Starts at the top edge of the texture (v = 0) and runs to the bottom.
static func _streak_texture(rng: RandomNumberGenerator) -> Image:
	var w := 32
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ph := rng.randf() * TAU
	var wobble := rng.randf_range(0.04, 0.1)
	for y in h:
		var v := float(y) / h
		var cx := 0.5 + wobble * sin(v * 9.0 + ph)
		var half := lerpf(0.32, 0.12, v)
		if v > 0.9:
			half = 0.12 + 0.14 * sin((v - 0.9) / 0.1 * PI)   # the bead
		for x in w:
			var u := (x + 0.5) / w
			var a := clampf((half - absf(u - cx)) * w * 0.6, 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(COLOR.r * lerpf(1.0, 0.8, v), COLOR.g, COLOR.b, a * 0.95))
	return img


## A drag mark: streaky lines along its length, fading at the ends.
static func _smear_texture(rng: RandomNumberGenerator) -> Image:
	var w := 64
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var lines := []
	for k in 10:
		lines.append([rng.randf_range(0.1, 0.9), rng.randf_range(0.01, 0.05), rng.randf_range(0.4, 1.0)])
	for y in h:
		var v := float(y) / h
		var end_fade := clampf(minf(v, 1.0 - v) * 6.0, 0.0, 1.0)
		for x in w:
			var u := (x + 0.5) / w
			var a := 0.0
			for l: Array in lines:
				a = maxf(a, clampf(((l[1] as float) - absf(u - (l[0] as float))) * w * 0.7, 0.0, 1.0) * (l[2] as float))
			a *= end_fade * clampf((0.5 - absf(u - 0.5)) * 6.0, 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(COLOR.r, COLOR.g, COLOR.b, a))
	return img
