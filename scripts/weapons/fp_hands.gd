class_name FPHands
extends RefCounted
## First-person hands, shared by every gun, the knife and the reload hand.
##
## The poses come from assets/models/weapons/fp_hands.glb (built by
## art/weapons/export_hands_glb.py): HandR on a pistol grip with the index finger
## on the trigger, HandL cupping a forend from below, FistR and FistL closed round
## a handle or magazine. Each pose's origin is the middle of what it holds, so a
## gun places a hand by saying where its grip / forend is (GunView.right_hand,
## GunView.left_hand).
##
## Every hand uses the same three materials, coloured for the character being
## played (PlayerPuppet.LOOKS): skin averaged from that character's own skin
## texture, nails a touch paler and pinker, and the sleeve of their outfit (the
## flapper's arms are bare, so hers are skin).

const POSES := "res://assets/models/weapons/fp_hands.glb"

## Skin of each look, in PlayerPuppet.LOOKS order (gentleman, flapper, newsboy,
## lady): the average skin colour of each character's body texture.
const SKINS := [Color(0.82, 0.64, 0.53), Color(0.78, 0.61, 0.51), Color(0.38, 0.24, 0.16), Color(0.8, 0.61, 0.49)]
## Looks whose arms are bare (the sleeve surfaces get the skin material).
const BARE_ARMS := [false, true, false, false]

static var _meshes := {}            ## pose name -> Mesh
static var _skin: StandardMaterial3D
static var _nail: StandardMaterial3D
static var _sleeve: StandardMaterial3D
static var _look := -1


## Colour every hand for this look (index into PlayerPuppet.LOOKS). The materials
## are shared, so hands already on screen change too.
static func set_look(look: int) -> void:
	_materials()
	if look == _look:
		return
	_look = look
	var i := clampi(look, 0, SKINS.size() - 1)
	var skin: Color = SKINS[i]
	_skin.albedo_color = skin
	_skin.subsurf_scatter_strength = 0.35 if skin.v > 0.5 else 0.22
	# nails: the skin lightened and cooled, more so on darker skin (paler nail beds)
	_nail.albedo_color = skin.lerp(Color(0.93, 0.8, 0.78), 0.45 if skin.v > 0.5 else 0.38)
	if BARE_ARMS[i]:   # bare arms: the "sleeve" is more skin
		_sleeve.albedo_color = skin
		_sleeve.roughness = _skin.roughness
		_sleeve.normal_scale = 0.1
	else:
		_sleeve.albedo_color = PlayerPuppet.SLEEVES[i] if i < PlayerPuppet.SLEEVES.size() else Color(0.1, 0.1, 0.1)
		_sleeve.roughness = 0.93
		_sleeve.normal_scale = 0.5


## A new hand in this pose ("HandR", "HandL", "FistR", "FistL"), its origin the
## middle of what it holds. Not shadow-casting (a viewmodel).
static func make(pose: String) -> MeshInstance3D:
	_materials()
	if _meshes.is_empty():
		var scene := (load(POSES) as PackedScene).instantiate()
		for m in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[m.name] = (m as MeshInstance3D).mesh
		scene.free()
	var mi := MeshInstance3D.new()
	mi.name = pose
	mi.mesh = _meshes.get(pose)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mi.mesh == null:
		push_warning("FPHands: no pose %s" % pose)
		return mi
	for s in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(s)
		var what := mat.resource_name if mat else "skin"
		if what.begins_with("sleeve"):
			mi.set_surface_override_material(s, _sleeve)
		elif what.begins_with("nail"):
			mi.set_surface_override_material(s, _nail)
		else:
			mi.set_surface_override_material(s, _skin)
	return mi


static func _materials() -> void:
	if _skin:
		return
	_skin = StandardMaterial3D.new()
	_skin.resource_name = "fp_skin"
	_skin.roughness = 0.52
	_skin.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_skin.subsurf_scatter_enabled = true
	_skin.subsurf_scatter_skin_mode = true
	_skin.rim_enabled = true          # a soft sheen at grazing angles, as skin has
	_skin.rim = 0.18
	_skin.rim_tint = 0.6
	# fine pores and creases, so the skin isn't plastic (mapped by position: the hands have no UVs)
	_skin.uv1_triplanar = true
	_skin.uv1_scale = Vector3(40, 40, 40)
	_skin.normal_enabled = true
	_skin.normal_texture = _noise_normal(0.06, 3.0)
	_skin.normal_scale = 0.3
	_nail = StandardMaterial3D.new()
	_nail.resource_name = "fp_nail"
	_nail.roughness = 0.28
	_nail.clearcoat_enabled = true
	_nail.clearcoat = 0.4
	_sleeve = StandardMaterial3D.new()
	_sleeve.resource_name = "fp_sleeve"
	_sleeve.roughness = 0.93
	_sleeve.uv1_triplanar = true
	_sleeve.uv1_scale = Vector3(60, 60, 60)
	_sleeve.normal_enabled = true
	_sleeve.normal_texture = _noise_normal(0.25, 2.0)   # cloth weave
	_sleeve.normal_scale = 0.5
	var look := _look
	_look = -2
	set_look(look)


static func _noise_normal(frequency: float, bump: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR if frequency > 0.05 else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = bump
	t.noise = n
	return t


## True for a hand made by make().
static func is_hand(node: MeshInstance3D) -> bool:
	return node.mesh != null and _meshes.values().has(node.mesh)
