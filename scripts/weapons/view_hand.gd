class_name ViewHand
extends Node3D
## Graybox gloved hand and sleeve for viewmodel moves, matching the knife glove
## in scenes/player.tscn. Top-level: place it in world space with place().

const GLOVE_COLOR := Color(0.5, 0.42, 0.3)
const KNUCKLE_COLOR := Color(0.13, 0.13, 0.13)
const SLEEVE_COLOR := Color(0.46, 0.43, 0.33)
const FIST_SIZE := Vector3(0.085, 0.075, 0.07)
const KNUCKLE_SIZE := Vector3(0.088, 0.02, 0.05)
const THUMB_SIZE := Vector3(0.03, 0.03, 0.06)
const SLEEVE_WIDTH := 0.06

## Sleeve colour: the player's character's (set by Net from PlayerPuppet.SLEEVES).
static var sleeve := SLEEVE_COLOR

var _sleeve: MeshInstance3D
var _sleeve_mat: StandardMaterial3D


func _ready() -> void:
	top_level = true
	var glove := _material(GLOVE_COLOR, 0.85)
	_part(BoxMesh.new(), FIST_SIZE, Vector3.ZERO, glove)
	_part(BoxMesh.new(), KNUCKLE_SIZE, Vector3(0.0, 0.04, -0.008), _material(KNUCKLE_COLOR, 0.7))
	_part(BoxMesh.new(), THUMB_SIZE, Vector3(0.0, 0.012, 0.035), glove)
	_sleeve_mat = _material(sleeve, 0.95)
	_sleeve = _part(BoxMesh.new(), Vector3.ONE, Vector3.ZERO, _sleeve_mat)
	_sleeve.top_level = true


## Fist at `hand` with its palm side (-Z) toward `grip` (what it holds), and the
## sleeve running from the wrist back to `elbow`. All points in world space.
func place(hand: Vector3, grip: Vector3, elbow: Vector3) -> void:
	if _sleeve_mat.albedo_color != sleeve:
		_sleeve_mat.albedo_color = sleeve
	var to_grip := grip - hand
	var fwd := to_grip.normalized() if to_grip.length_squared() > 0.000001 else Vector3.RIGHT
	var up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.95 else Vector3.BACK
	global_transform = Transform3D(Basis.looking_at(fwd, up), hand)
	var arm := elbow - hand
	var length := arm.length()
	if length < 0.001:
		_sleeve.visible = false
		return
	_sleeve.visible = true
	var dir := arm / length
	var aup := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.BACK
	var b := Basis.looking_at(dir, aup)
	_sleeve.global_transform = Transform3D(
			Basis(b.x * SLEEVE_WIDTH, b.y * SLEEVE_WIDTH, b.z * length), hand + arm * 0.5)


func _part(mesh: BoxMesh, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	mesh.size = size
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = at
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat
