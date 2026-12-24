class_name CasinoCabinet
extends Node3D
## What the casino's own machines (PerkMachine, PackAPunch) are made with: boxes,
## cylinders, lit pictures, running marquee bulbs and their speakers.

const BULB_STEP := 0.16            ## seconds per step of the running lights
const SOUNDS := "res://assets/audio/"
const SOUND_NEAR := 3.5            ## metres: full volume here, half as loud each time that doubles
const SOUND_RANGE := 30.0          ## metres: silent past this


## The machines' sounds, kept once loaded: reading one from disk as it's first
## played stops the game for several ms.
static var _streams := {}          ## name -> AudioStream, or null while it's still loading


## Loads these in the background, ready for when they're played.
static func want_sounds(names: Array) -> void:
	for sound: String in names:
		var path := SOUNDS + sound + ".wav"
		if not _streams.has(sound) and ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			_streams[sound] = null


static func stream(sound: String) -> AudioStream:
	var s: AudioStream = _streams.get(sound)
	if s == null:
		var path := SOUNDS + sound + ".wav"
		s = ResourceLoader.load_threaded_get(path) if _streams.has(sound) else load(path)
		_streams[sound] = s
	return s


## The E key, unless the project already has the action.
static func add_interact_key() -> void:
	if InputMap.has_action("interact"):
		return
	InputMap.add_action("interact")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	InputMap.action_add_event("interact", key)


## Bulbs at these spots, in three sets to be lit in turn: returns their materials.
func add_bulbs(spots: Array[Vector3]) -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	var glass := SphereMesh.new()
	glass.radius = 0.017
	glass.height = 0.034
	glass.radial_segments = 10
	glass.rings = 5
	for k in 3:
		var m := _mat(Color("b98a3a"), 0.3)
		m.emission_enabled = true
		m.emission = Color("ffd98a")
		out.append(m)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = glass
		var mine := range(k, spots.size(), 3)
		mm.instance_count = mine.size()
		for j in mine.size():
			mm.set_instance_transform(j, Transform3D(Basis.IDENTITY, spots[mine[j]]))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	return out


## Points evenly round a rectangle, in order, about `gap` apart.
func _ring(into: Array[Vector3], size: Vector2, at: Vector3, gap: float) -> void:
	var around := (size.x + size.y) * 2.0
	var n := roundi(around / gap / 3.0) * 3   # so the lights run on without a hitch
	for i in n:
		var d := around * i / n
		var p := Vector2(d, 0)
		if d > size.x * 2.0 + size.y:
			p = Vector2(0, around - d)
		elif d > size.x + size.y:
			p = Vector2(size.x * 2.0 + size.y - d, size.y)
		elif d > size.x:
			p = Vector2(size.x, d - size.x)
		into.append(at + Vector3(p.x - size.x * 0.5, size.y * 0.5 - p.y, 0))


func _mat(color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _box(size: Vector3, at: Vector3, m: Material, parent: Node = self) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)
	return mi


## A mesh from casino_machines.gd, which makes them with the map.
func _model(name: String, parent: Node = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/models/casino_details/%s.res" % name)
	parent.add_child(mi)
	return mi


func _cylinder(radius: float, length: float, at: Vector3, m: Material, parent: Node = self) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 20
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)
	return mi


## Something drawn once with the HUD's code, as a texture.
func _picture(size: Vector2i, draw_fn: Callable) -> Texture2D:
	var view := SubViewport.new()
	view.size = size
	view.transparent_bg = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var c := Control.new()
	c.draw.connect(draw_fn.bind(c))
	view.add_child(c)
	return view.get_texture()


## Printed paper with a light behind it: toned down, or the flashlight burns it out.
func _lit(texture: Texture2D, glow: float) -> StandardMaterial3D:
	var m := _mat(Color(0.55, 0.53, 0.5), 0.7)
	m.albedo_texture = texture
	m.emission_enabled = true
	m.emission_texture = texture
	m.emission_energy_multiplier = glow
	return m


func _panel(size: Vector2, at: Vector3, texture: Texture2D, glow: float, see_through := false) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	var m := _lit(texture, glow)
	if see_through:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	quad.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.position = at
	add_child(mi)


func _speaker(at: Vector3) -> AudioStreamPlayer3D:
	var s := AudioStreamPlayer3D.new()
	s.unit_size = SOUND_NEAR
	s.max_distance = SOUND_RANGE
	s.position = at
	add_child(s)
	return s


func _play(speaker: AudioStreamPlayer3D, sound: String) -> void:
	speaker.stream = stream(sound)
	speaker.play()
