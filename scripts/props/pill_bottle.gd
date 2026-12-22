class_name PillBottle
extends Node3D
## The pill bottle in your hand when you take a perk (PillView), built in code:
## amber glass full of pills in the perk's colours, a ribbed cap, and a label with
## the perk's card on it. It stands on its origin, label towards +Z, `height`
## metres tall with the cap on.

const LABEL_PIXELS := Vector2i(768, 556)
const BODY := 0.24            ## radius, as a share of the height
const LABEL_LOW := 0.13
const LABEL_HIGH := 0.6
const LABEL_ARC := 2.7        ## radians of the bottle the label wraps round
const PILL_LENGTH := 0.115
const PILL_RADIUS := 0.034

var perk := &"full_house"
var height := 1.0
var pill_count := 70

## The shapes, and what they're made of, are the same for every bottle: made once.
static var _glass_mesh: ArrayMesh
static var _lid_mesh: ArrayMesh
static var _label_mesh: ArrayMesh
static var _amber: StandardMaterial3D
static var _samples := []         ## kept: the engine drops a shader when its last material goes

var cap: Node3D
var _pills: MultiMeshInstance3D


static func make(id: StringName, tall: float, pills := 70) -> PillBottle:
	var b := PillBottle.new()
	b.perk = id
	b.height = tall
	b.pill_count = pills
	return b


## One pill, `length` metres long, lying along Y: half in the perk's colour, half cream.
static func make_pill(id: StringName, length: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _pill_mesh(id)
	mi.scale = Vector3.ONE * (length / PILL_LENGTH)
	return mi


func _ready() -> void:
	var body := Node3D.new()
	body.scale = Vector3.ONE * height   # everything below is built one metre tall
	add_child(body)

	var glass := MeshInstance3D.new()
	_make_shared()
	glass.mesh = _glass_mesh
	glass.material_override = _amber
	body.add_child(glass)

	cap = Node3D.new()
	cap.position.y = 0.79
	body.add_child(cap)
	var lid := MeshInstance3D.new()
	lid.mesh = _lid_mesh
	lid.material_override = _plastic(perk)
	cap.add_child(lid)

	_add_pills(body)
	_add_label(body)


## The pills lie in rough layers, filling the bottle to just under the neck.
func _add_pills(body: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _pill_mesh(perk)
	mm.instance_count = pill_count
	for i in pill_count:
		var tilt := rng.randf_range(-0.45, 0.45)
		var turn := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5 + tilt)
		var out := sqrt(rng.randf()) * (BODY - PILL_LENGTH * 0.5 - 0.025)
		var a := rng.randf() * TAU
		mm.set_instance_transform(i, Transform3D(turn,
				Vector3(cos(a) * out, 0.045 + 0.62 * i / pill_count, sin(a) * out)))
	_pills = MultiMeshInstance3D.new()
	_pills.multimesh = mm
	body.add_child(_pills)


## Paper wrapped round the front, printed by the same code that draws the HUD's cards.
func _add_label(body: Node3D) -> void:
	var view := SubViewport.new()
	view.size = LABEL_PIXELS
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var print_ := Control.new()
	print_.draw.connect(_draw_label.bind(print_))
	view.add_child(print_)

	var label := MeshInstance3D.new()
	label.mesh = _label_mesh
	label.material_override = _paper(view.get_texture())
	body.add_child(label)


static func _make_shared() -> void:
	if _glass_mesh:
		return
	_glass_mesh = _lathe([Vector2(0, 0), Vector2(0.21, 0), Vector2(BODY, 0.025), Vector2(BODY, 0.7),
			Vector2(0.225, 0.745), Vector2(0.19, 0.775), Vector2(0.19, 0.82)], 40)
	_lid_mesh = _lathe([Vector2(0.215, 0), Vector2(0.222, 0.01), Vector2(0.222, 0.17), Vector2(0.2, 0.2),
			Vector2(0.17, 0.2), Vector2(0.165, 0.19), Vector2(0, 0.19)], 72, 0.96)
	_label_mesh = _make_label_mesh()
	_amber = StandardMaterial3D.new()
	_amber.albedo_color = Color(1.0, 0.45, 0.08, 0.36)
	_amber.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_amber.roughness = 0.08
	_amber.metallic_specular = 0.7
	_amber.emission_enabled = true
	_amber.emission = Color(1.0, 0.4, 0.05)
	_amber.emission_energy_multiplier = 0.1


## What EffectWarmup shows the engine at load: [mesh, material] of everything here.
static func samples() -> Array:
	if not _samples.is_empty():
		return _samples
	_make_shared()
	_samples = [[_glass_mesh, _amber], [_lid_mesh, _plastic(&"full_house")], [_label_mesh, _paper(PlaceholderTexture2D.new())]]
	for id: StringName in PerkCard.PERKS:
		_samples.append([_pill_mesh(id), null])
	return _samples


static func _plastic(id: StringName) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()   # really the perk's colour, so you can tell them apart far off
	m.albedo_color = PerkCard.PERKS[id].ink
	m.roughness = 0.45
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _paper(picture: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = picture
	m.albedo_color = Color(0.5, 0.48, 0.44)   # or the flashlight burns it out
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true          # readable in the dark casino
	m.emission_texture = picture
	m.emission_energy_multiplier = 0.12
	return m


static func _make_label_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 24
	var r := BODY + 0.003
	for i in STEPS + 1:
		var u := float(i) / STEPS
		var a := (u - 0.5) * LABEL_ARC
		var n := Vector3(sin(a), 0, cos(a))
		for v in 2:
			st.set_normal(n)
			st.set_uv(Vector2(u, 1.0 - v))
			st.add_vertex(n * r + Vector3.UP * (LABEL_HIGH if v == 1 else LABEL_LOW))
	for i in STEPS:
		var k := i * 2
		for j: int in [k, k + 1, k + 2, k + 2, k + 1, k + 3]:
			st.add_index(j)
	return st.commit()


func _draw_label(c: Control) -> void:
	var info: Dictionary = PerkCard.PERKS[perk]
	var size := Vector2(LABEL_PIXELS)
	c.draw_rect(Rect2(Vector2.ZERO, size), HudStyle.CREAM)
	c.draw_rect(Rect2(0, 0, size.x, 74), info.ink)
	c.draw_rect(Rect2(0, size.y - 22, size.x, 22), info.ink)
	HudStyle.text(c, HudStyle.head_font(), Vector2(size.x * 0.5, 38), "LUCKY 7 CASINO PHARMACY", 42,
			HudStyle.CREAM, 0.5)
	PerkCard.draw_face(c, perk, Vector2(170, 302), 392)
	var x := 346.0
	var words := (info.name as String).split(" ")
	for i in words.size():
		HudStyle.text(c, HudStyle.title_font(), Vector2(x, 150.0 + 100.0 * i), words[i], 104, info.ink)
	var y := 170.0 + 100.0 * words.size()
	c.draw_line(Vector2(x, y - 14), Vector2(size.x - 40, y - 14), HudStyle.INK, 4.0)
	HudStyle.text(c, HudStyle.head_font(), Vector2(x, y + 24), "Take 1 pill.", 46, HudStyle.INK)
	HudStyle.text(c, HudStyle.head_font(), Vector2(x, y + 76), "Do not mix with zombies.", 38, HudStyle.INK)


static var _pill_meshes := {}


static func _pill_mesh(id: StringName) -> ArrayMesh:
	if _pill_meshes.has(id):
		return _pill_meshes[id]
	var info: Dictionary = PerkCard.PERKS[id]
	var mesh := ArrayMesh.new()
	for half in 2:
		var s := 1.0 if half == 0 else -1.0
		var straight := PILL_LENGTH * 0.5 - PILL_RADIUS
		var r := PILL_RADIUS if half == 0 else PILL_RADIUS * 0.94   # one shell slides over the other
		var profile: Array[Vector2] = [Vector2(r, 0.0), Vector2(r, straight)]
		for i in range(1, 6):
			var a := PI * 0.5 * i / 5
			profile.append(Vector2(cos(a) * r, straight + sin(a) * r))
		if half == 1:   # upside down, and in order from the bottom so it faces out
			for i in profile.size():
				profile[i].y *= s
			profile.reverse()
		_lathe(profile, 14, 1.0, mesh)
		var m := StandardMaterial3D.new()
		m.albedo_color = (info.glow as Color) if half == 0 else Color(0.95, 0.92, 0.86)
		m.roughness = 0.25
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = 0.25
		mesh.surface_set_material(half, m)
	_pill_meshes[id] = mesh
	return mesh


## A shape turned round the Y axis from (radius, height) points, bottom to top.
## `rib` < 1 pulls every other side in, for a ribbed cap.
static func _lathe(profile: Array, sides: int, rib := 1.0, into: ArrayMesh = null) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if rib < 1.0:
		st.set_smooth_group(-1)   # hard edges
	for i in sides:
		var corners := []
		for k in 2:
			var a := TAU * (i + k) / sides
			var pull := rib if (i + k) % 2 == 1 else 1.0
			corners.append(Vector3(sin(a), 0, cos(a)) * pull)
		for j in profile.size() - 1:
			var p: Vector2 = profile[j]
			var q: Vector2 = profile[j + 1]
			var a0: Vector3 = corners[0] * p.x + Vector3.UP * p.y
			var b0: Vector3 = corners[1] * p.x + Vector3.UP * p.y
			var a1: Vector3 = corners[0] * q.x + Vector3.UP * q.y
			var b1: Vector3 = corners[1] * q.x + Vector3.UP * q.y
			for v: Vector3 in [a0, a1, b0, b0, a1, b1]:
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit(into)
