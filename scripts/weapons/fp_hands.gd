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
## The pistol's own right hand (art/weapons/pistol_hand_model.py): its origin is the middle of
## the pistol's grip. At the scale of the others; the pistol is life size, so it's scaled up on it.
const PISTOL_POSE := "res://assets/models/weapons/fp_pistol_hand.glb"

## Skin of each look, in PlayerPuppet.LOOKS order (gentleman, flapper, newsboy,
## lady): the average skin colour of each character's body texture.
const SKINS := [Color(0.82, 0.64, 0.53), Color(0.78, 0.61, 0.51), Color(0.38, 0.24, 0.16), Color(0.8, 0.61, 0.49)]
## Looks whose arms are bare (the sleeve surfaces get the skin material).
const BARE_ARMS := [false, true, false, false]

## Where each pose's wrist is and the way its forearm runs from there (measured on the mesh).
const WRISTS := {
	"HandL": [Vector3(-0.0168, -0.0477, 0.0483), Vector3(-0.066, -0.109, 0.2)],
	"HandR": [Vector3(0.0246, -0.0158, 0.0476), Vector3(0.031, -0.064, 0.2)],
	"FistL": [Vector3(-0.0246, -0.0158, 0.0476), Vector3(-0.031, -0.064, 0.2)],
	"FistR": [Vector3(0.0246, -0.0158, 0.0476), Vector3(0.031, -0.064, 0.2)],
	"HandPistol": [Vector3(0.017, -0.0075, 0.0734), Vector3(0.185, -0.333, 0.925)],
}
## The player's elbows, in the camera's space: out to the sides, below the view.
const ELBOW_L := Vector3(-0.25, -0.44, -0.2)
const ELBOW_R := Vector3(0.36, -0.46, 0.02)
## Holding the pistol out in one hand: further back, so the arm comes in straight behind the gun.
const ELBOW_PISTOL := Vector3(0.42, -0.4, 0.08)

static var _meshes := {}            ## pose name -> Mesh
static var _skin: ShaderMaterial
static var _nail: StandardMaterial3D
static var _sleeve: ShaderMaterial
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
	_skin.set_shader_parameter("tint", skin)
	_skin.set_shader_parameter("scatter", 0.35 if skin.v > 0.5 else 0.22)
	# nails: the skin lightened and cooled, more so on darker skin (paler nail beds)
	_nail.albedo_color = skin.lerp(Color(0.93, 0.8, 0.78), 0.45 if skin.v > 0.5 else 0.38)
	_sleeve.set_shader_parameter("cloth", not BARE_ARMS[i])
	_sleeve.set_shader_parameter("bare", BARE_ARMS[i])
	_skin.set_shader_parameter("bare", BARE_ARMS[i])
	_sleeve.set_shader_parameter("over", 0.0004 if BARE_ARMS[i] else 0.0035)
	if BARE_ARMS[i]:   # bare arms: the "sleeve" is more skin
		_sleeve.set_shader_parameter("tint", skin)
		_sleeve.set_shader_parameter("roughness", 0.52)
	else:
		_sleeve.set_shader_parameter("tint", PlayerPuppet.SLEEVES[i] if i < PlayerPuppet.SLEEVES.size() else Color(0.1, 0.1, 0.1))
		_sleeve.set_shader_parameter("roughness", 0.9)


## A new hand in this pose ("HandR", "HandL", "FistR", "FistL", "HandPistol"), its origin the
## middle of what it holds. Not shadow-casting (a viewmodel).
static func make(pose: String) -> MeshInstance3D:
	_materials()
	if _meshes.is_empty():
		for file: String in [POSES, PISTOL_POSE]:
			var scene := (load(file) as PackedScene).instantiate()
			for m in scene.find_children("*", "MeshInstance3D", true, false):
				_meshes[m.name] = (m as MeshInstance3D).mesh
			scene.free()
	var mi := MeshInstance3D.new()
	mi.name = pose
	mi.mesh = _meshes.get(pose)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bend: Array = WRISTS.get(pose, [Vector3.ZERO, Vector3.BACK])
	mi.set_instance_shader_parameter("wrist", bend[0])
	mi.set_instance_shader_parameter("arm", (bend[1] as Vector3).normalized())
	mi.set_instance_shader_parameter("toward", (bend[1] as Vector3).normalized())
	if pose == "HandL":   # modelled with its elbow bent up; straightened, that's off the screen
		mi.set_instance_shader_parameter("elbow", 0.237)
		mi.set_instance_shader_parameter("upper", Vector3(-0.035, 0.078, 0.3).normalized())
	mi.extra_cull_margin = 0.4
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
	_skin = _arm_material("fp_skin", _noise_normal(0.06, 3.0))
	_nail = StandardMaterial3D.new()
	_nail.resource_name = "fp_nail"
	_nail.roughness = 0.28
	_nail.clearcoat_enabled = true
	_nail.clearcoat = 0.4
	_sleeve = _arm_material("fp_sleeve", _noise_normal(0.25, 2.0))   # cloth weave
	var look := _look
	_look = -2
	set_look(look)


static func _arm_material(name: String, pores: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = name
	m.shader = preload("res://shaders/fp_arm.gdshader")
	m.set_shader_parameter("pores", pores)
	m.set_shader_parameter("patches", preload("res://resources/materials/grime_mask.tres"))
	return m


## Bends a hand's wrist so its forearm runs to the player's elbow. Every frame, once the gun
## it's on is placed; `camera` is where the player's eyes are.
static func reach(hand: MeshInstance3D, camera: Transform3D, elbow: Vector3) -> void:
	if hand == null or not hand.is_visible_in_tree() or not WRISTS.has(String(hand.name)):
		return
	var at: Vector3 = WRISTS[String(hand.name)][0]
	var to := hand.global_transform.affine_inverse() * (camera * elbow) - at
	hand.set_instance_shader_parameter("toward", to.normalized())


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
