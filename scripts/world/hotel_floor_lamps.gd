extends Node3D
## The hotel's lamps don't cast shadows, so they shine (and cost) through floors and
## ceilings. While the camera is inside the hotel this switches off the groups on
## floors it can't see. From outside they're all on: windows show them.
##
## Each child is a group of lamps with the camera heights it shows between: "from"
## and "to", set by casino_hotel_detail.gd.

const CHECK_EVERY := 0.15

## The hotel and its round tower, seen from above (x, z).
@export var footprint := Rect2()

var _t := 0.0


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = CHECK_EVERY
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var inside := footprint.has_point(Vector2(at.x, at.z))
	for group: Node3D in get_children():
		var on: bool = not inside or (at.y > float(group.get_meta("from")) and at.y < float(group.get_meta("to")))
		if group.visible != on:
			group.visible = on
