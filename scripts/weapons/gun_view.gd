class_name GunView
extends Node3D
## Base for gun viewmodels that live in their own scene (Meat Slinger, Acid Spitter).
## The player instances WeaponDef.viewmodel under its Camera3D, shows only the
## current gun, and calls the on_* hooks below. Subclasses animate their own
## parts in _animate() and add recoil/reload motion through pose_offset and
## pose_rotation; this base places the gun between the hip and aimed poses.
##
## Model conventions (.glb exported from Blender by art/weapons/export_weapons_glb.py):
## the gun points along -Z, +Y is up, units are metres. Part nodes keep their
## Blender names; find them with find_child(name, true, false).

## Gun position relative to the camera at the hip and fully aimed.
const GunFinish := preload("res://scripts/weapons/gun_finish.gd")

@export var hip_position := Vector3(0.2, -0.22, -0.5)
@export var ads_position := Vector3(0.0, -0.17, -0.42)
## Slight inward cant at the hip (radians), straightened when aimed.
@export var hip_rotation := Vector3(0.0, 0.06, 0.0)
## These guns have no usable iron sights, so the crosshair stays while aiming.
@export var keep_crosshair_when_aiming := true

## First-person hands (FPHands), in the model's own space: where the middle of
## the pistol grip is for the right hand and the middle of the forend for the
## left (rotation tilts the hand with the grip, scale fits it to the grip's size).
## The defaults are the SPAS-12's.
@export var hands := true
@export var right_hand := Transform3D(Basis(), Vector3(0.0, -0.0422, 0.1074))
@export var right_pose := "HandR"
@export var left_hand := Transform3D(Basis(), Vector3(0.0, 0.0194, -0.2224))
@export var left_pose := "HandL"
## The model part the left hand rides on (a pump moves it), or "" for the gun itself.
@export var left_hand_on := ""

## Where a gun goes while the knife slashes: down, a little right and back,
## tipped nose-down and rolled outwards, so it leaves (and returns) along an arc.
const HOLSTER_OFFSET := Vector3(0.08, -0.55, 0.12)
const HOLSTER_ROTATION := Vector3(-1.1, 0.25, -0.45)

## Set by the player every frame.
var aim := 0.0     ## 0 = hip, 1 = fully aimed (already smoothed)
var dip := 0.0     ## metres the gun is lowered (weapon switch)
## 0..1: the gun tipped nose-down and swung out of view under the knife slash.
var holster := 0.0
var weapon: WeaponDef
## Current spread in degrees (hip/aim and bloom included), for spray effects.
var spread_now := 0.0

## Set by the player every frame: 0..1 how far into the sprint pose (already
## eased), and the walk bob / look sway on top (camera space, metres and radians).
var sprint := 0.0
var motion_offset := Vector3.ZERO
var motion_rotation := Vector3.ZERO

## Sprinting: the gun comes down and in, muzzle angled across the body and down,
## canted, the way it's carried running (the hands go with it).
const SPRINT_OFFSET := Vector3(-0.045, -0.03, 0.045)
const SPRINT_ROTATION := Vector3(-0.11, 0.46, 0.3)

## Set by subclasses in _animate(): extra offset on top of the hip/aim pose.
var pose_offset := Vector3.ZERO
var pose_rotation := Vector3.ZERO

## Seconds after it's put away that a gun stops: long enough for its springs, glow
## and drips to settle, so it's found as it would have been.
const SLEEP_AFTER := 2.0
var _put_away := 0.0
var _slept_at := Transform3D.IDENTITY

var _hand_r: MeshInstance3D
var _hand_l: MeshInstance3D


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		GunFinish.apply(self)
	if what == NOTIFICATION_READY and hands:
		_add_hands()


## Puts both hands on the gun: the right on the grip under the model's root and
## the left on the forend, under the part named by left_hand_on so it moves with it.
func _add_hands() -> void:
	var model := get_node_or_null("Model") as Node3D
	if model == null:
		return
	var root := model.get_child(0) as Node3D if model.get_child_count() > 0 else model
	_hand_r = FPHands.make(right_pose)
	root.add_child(_hand_r)
	_hand_r.transform = _model_to(root, model).affine_inverse() * right_hand
	_hand_l = FPHands.make(left_pose)
	var on := root.find_child(left_hand_on, true, false) as Node3D if left_hand_on != "" else null
	if on == null:
		on = root
	on.add_child(_hand_l)
	_hand_l.transform = _model_to(on, model).affine_inverse() * left_hand
	_hand_l.name = "HandL"
	_hand_r.name = "HandR"


## The transform from `node`'s space to the model's (its rest pose).
func _model_to(node: Node, model: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while node != model and node != null:
		if node is Node3D:
			t = (node as Node3D).transform * t
		node = node.get_parent()
	return t


## The player, every frame this gun isn't in hand: after a while it stops animating,
## and stops being carried along by the camera (its dozens of parts were moved with
## it several times a frame).
func rest(delta: float) -> void:
	if not is_processing():
		return
	_put_away += delta
	if _put_away > SLEEP_AFTER:
		set_process(false)
		_slept_at = transform
		top_level = true


## The player, before this gun is used or its ammo changes. True if it was asleep.
func wake() -> bool:
	_put_away = 0.0
	if not top_level:
		return false
	top_level = false
	transform = _slept_at
	set_process(true)
	return true


## Called when this gun becomes the current weapon / stops being it.
func on_equipped() -> void:
	pass


func on_holstered() -> void:
	pass


## One shot fired. target_point is where the camera's aim ray landed (or max range).
func on_fire(_target_point: Vector3) -> void:
	pass


## Every physics frame while this gun is current: is the trigger held with ammo
## and nothing blocking (reloading, switching)? Continuous effects use this.
func on_trigger(_held: bool) -> void:
	pass


func on_reload_started(_duration: float) -> void:
	pass


func on_reload_cancelled() -> void:
	pass


func on_reload_finished() -> void:
	pass


## Rounds left in the magazine changed (shot, reload, refill, equip).
func on_ammo(_in_magazine: int, _magazine_size: int) -> void:
	pass


## The node at the end of the barrel (the model's "Muzzle" empty).
func get_muzzle() -> Node3D:
	var m := find_child("Muzzle", true, false) as Node3D
	return m if m != null else self


## Subclasses: animate parts and set pose_offset / pose_rotation.
func _animate(_delta: float) -> void:
	pass


## Subclasses: the gun is placed for this frame, so what follows it goes here (the
## left hand and whatever it carries).
func _after_pose(_delta: float) -> void:
	pass


func _process(delta: float) -> void:
	_animate(delta)
	var a := smoothstep(0.0, 1.0, aim)
	position = hip_position.lerp(ads_position, a) + Vector3(0.0, -dip, 0.0) + pose_offset \
			+ HOLSTER_OFFSET * holster + SPRINT_OFFSET * sprint + motion_offset
	rotation = hip_rotation * (1.0 - a) + pose_rotation + HOLSTER_ROTATION * holster \
			+ SPRINT_ROTATION * sprint + motion_rotation
	_after_pose(delta)
	var camera := (get_parent() as Node3D).global_transform
	FPHands.reach(_hand_l, camera, FPHands.ELBOW_L)
	FPHands.reach(_hand_r, camera, FPHands.ELBOW_R)
