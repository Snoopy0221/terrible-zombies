class_name ViewHand
extends Node3D
## The left hand for viewmodel moves (reloads: bringing a magazine, a shell, a
## capsule): a realistic closed hand (FPHands "FistL") coloured for the character
## being played, its forearm and sleeve running back towards the elbow.
## Top-level: place it in world space with place().

## The fist mesh's own frame: its forearm runs this way from the middle of what it
## holds, and what it holds points up (+Y) out of the thumb side.
const MESH_FOREARM := Vector3(0.17, -0.29, 0.94)

## Sleeve colour: the player's character's (set by Net from PlayerPuppet.SLEEVES).
## Kept for callers; FPHands colours the hand and sleeve.
static var sleeve := Color(0.46, 0.43, 0.33)

var hand: MeshInstance3D      ## the FPHands mesh
var _mesh_frame: Basis


func _ready() -> void:
	top_level = true
	hand = FPHands.make("FistL")
	add_child(hand)
	_mesh_frame = _frame(MESH_FOREARM, Vector3.UP)


## Hand closed round what it holds at `hand`, that thing pointing towards `grip`
## (where it goes: up into the gun), and the forearm running back towards `elbow`.
## All points in world space.
func place(at: Vector3, grip: Vector3, elbow: Vector3) -> void:
	var arm := elbow - at
	if arm.length_squared() < 0.000001:
		arm = Vector3.BACK
	var to_grip := grip - at
	if to_grip.length_squared() < 0.000001:
		to_grip = Vector3.UP
	global_transform = Transform3D(_frame(arm, to_grip) * _mesh_frame.inverse(), at)


## An orthonormal frame with +Z along `forearm` and +Y as near `up` as it can be.
static func _frame(forearm: Vector3, up: Vector3) -> Basis:
	var z := forearm.normalized()
	var y := (up - z * up.dot(z))
	if y.length_squared() < 0.000001:
		y = Vector3.UP - z * z.y
	y = y.normalized()
	return Basis(y.cross(z), y, z)
