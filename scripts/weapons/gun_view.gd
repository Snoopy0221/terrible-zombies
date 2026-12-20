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
@export var hip_position := Vector3(0.2, -0.22, -0.5)
@export var ads_position := Vector3(0.0, -0.17, -0.42)
## Slight inward cant at the hip (radians), straightened when aimed.
@export var hip_rotation := Vector3(0.0, 0.06, 0.0)
## These guns have no usable iron sights, so the crosshair stays while aiming.
@export var keep_crosshair_when_aiming := true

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

## Set by subclasses in _animate(): extra offset on top of the hip/aim pose.
var pose_offset := Vector3.ZERO
var pose_rotation := Vector3.ZERO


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


func _process(delta: float) -> void:
	_animate(delta)
	var a := smoothstep(0.0, 1.0, aim)
	position = hip_position.lerp(ads_position, a) + Vector3(0.0, -dip, 0.0) + pose_offset \
			+ HOLSTER_OFFSET * holster
	rotation = hip_rotation * (1.0 - a) + pose_rotation + HOLSTER_ROTATION * holster
