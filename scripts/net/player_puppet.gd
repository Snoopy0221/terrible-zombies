class_name PlayerPuppet
extends Node3D
## Another player, as this machine sees them (co-op prototype, see Net): a
## plain figure placed from that player's pose messages, smoothed. It's in the
## "player" group, so on the host zombies chase and swipe at it like the local
## player; take_hit() passes the damage on to that player's own game.

const SMOOTH := 18.0   ## how fast the figure catches up with the last pose (1/s)

var peer_id := 0
var alive := true

var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _target_pitch := 0.0
var _has_pose := false
var _head: Node3D
var _gun: MeshInstance3D
var _flash: OmniLight3D
var _flash_t := 0.0
var _body: MeshInstance3D
var _label: Label3D


func _ready() -> void:
	add_to_group("player")
	add_to_group("net_puppet")
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.16, 0.22, 0.3)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.75, 0.6, 0.5)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.08, 0.08, 0.09)
	metal.metallic = 0.6
	metal.roughness = 0.4

	_body = MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.32
	capsule.height = 1.5
	capsule.material = cloth
	_body.mesh = capsule
	_body.position = Vector3(0, 0.75, 0)
	add_child(_body)

	_head = Node3D.new()
	_head.position = Vector3(0, 1.6, 0)
	add_child(_head)
	var head_mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	sphere.material = skin
	head_mesh.mesh = sphere
	_head.add_child(head_mesh)

	_gun = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.07, 0.12, 0.5)
	box.material = metal
	_gun.mesh = box
	_gun.position = Vector3(0.22, -0.25, -0.35)
	_head.add_child(_gun)

	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.8, 0.45)
	_flash.omni_range = 4.0
	_flash.light_energy = 0.0
	_flash.position = Vector3(0.22, -0.22, -0.7)
	_head.add_child(_flash)

	_label = Label3D.new()
	_label.text = "Host" if peer_id == 1 else "Player %d" % peer_id
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, 2.05, 0)
	_label.font_size = 40
	_label.outline_size = 8
	_label.no_depth_test = true
	add_child(_label)


func set_pose(pos: Vector3, yaw: float, pitch: float, _weapon: WeaponDef, p_alive: bool) -> void:
	_target_pos = pos
	_target_yaw = yaw
	_target_pitch = pitch
	alive = p_alive
	if not _has_pose:
		_has_pose = true
		global_position = pos
		rotation.y = yaw


func is_alive() -> bool:
	return alive


## On the host, zombies swipe at this figure: the real player takes the hit.
func take_hit(hit: Hit) -> void:
	Net.hurt_peer(peer_id, hit)


## A shot was fired from here (seen on the host).
func flash() -> void:
	_flash_t = 0.06


func _process(delta: float) -> void:
	var k := 1.0 - exp(-SMOOTH * delta)
	global_position = global_position.lerp(_target_pos, k)
	rotation.y = lerp_angle(rotation.y, _target_yaw, k)
	_head.rotation.x = lerpf(_head.rotation.x, _target_pitch, k)
	# Down: lie flat until they're back up.
	_body.rotation.x = lerpf(_body.rotation.x, 0.0 if alive else -PI / 2.0, k)
	_body.position.y = lerpf(_body.position.y, 0.75 if alive else 0.3, k)
	_head.visible = alive
	_flash_t -= delta
	_flash.light_energy = 3.0 if _flash_t > 0.0 else 0.0
