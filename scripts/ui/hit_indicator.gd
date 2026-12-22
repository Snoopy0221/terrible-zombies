extends CanvasLayer
## Call of Duty-style hit markers. When something hurts you from outside your
## view, a red arc with an arrow appears around the crosshair, pointing to
## where it came from, and keeps pointing there as you turn. It fades after
## LIFE seconds. Hits from something you can see show nothing (the blood on
## the screen already tells you).

const LIFE := 1.8          ## seconds a marker lasts
const FADE := 0.6          ## last seconds of it spent fading
const RADIUS := 140.0      ## px from the screen centre
const ARC := 0.5           ## radians the arc covers
const THICK := 9.0         ## px
const COLOR := Color(0.85, 0.05, 0.03)

var _marks: Array[Dictionary] = []   # {attacker: Node, from: Vector3, t: float}
var _player: Node
var _canvas: Control


func _ready() -> void:
	layer = 6
	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_marks)
	add_child(_canvas)


func _process(delta: float) -> void:
	_hook_player()
	if _marks.is_empty():
		return   # nothing drawn, nothing to redraw
	for m in _marks:
		m.t += delta
	_marks = _marks.filter(func(m: Dictionary) -> bool: return m.t < LIFE)
	_canvas.queue_redraw()


## The local player of this scene (its "Player" node), once.
func _hook_player() -> void:
	if is_instance_valid(_player):
		return
	var scene := get_tree().current_scene
	_player = scene.get_node_or_null("Player") if scene else null
	if _player and _player.has_signal("hurt"):
		_player.hurt.connect(_on_hurt)


func _on_hurt(hit: Hit) -> void:
	var cam: Camera3D = _player.get("camera")
	if cam == null:
		return
	var from := _source(hit.attacker, hit)
	if cam.is_position_in_frustum(from):
		return   # you can see it
	# One marker per attacker: a new hit restarts it.
	for m in _marks:
		if hit.attacker != null and m.attacker == hit.attacker:
			m.t = 0.0
			m.from = from
			return
	_marks.append({attacker = hit.attacker, from = from, t = 0.0})


## Where a hit came from: the attacker's chest, or (no attacker, like a co-op
## hit from the host) back along the hit's direction.
func _source(attacker: Node, hit: Hit) -> Vector3:
	if is_instance_valid(attacker) and attacker is Node3D:
		return (attacker as Node3D).global_position + Vector3.UP * 1.2
	var p := _player as Node3D
	return p.global_position + Vector3.UP * 1.2 - hit.direction.normalized() * 2.0


func _draw_marks() -> void:
	if _marks.is_empty() or not is_instance_valid(_player):
		return
	var cam: Camera3D = _player.get("camera")
	if cam == null:
		return
	var centre := _canvas.size * 0.5
	for m in _marks:
		var from: Vector3 = m.from
		if is_instance_valid(m.attacker) and m.attacker is Node3D:
			from = (m.attacker as Node3D).global_position + Vector3.UP * 1.2   # follow it
		var local := cam.global_basis.inverse() * (from - cam.global_position)
		var a := atan2(local.x, -local.z)        # 0 ahead, + to the right
		var screen_a := a - PI * 0.5             # draw_arc: 0 is right, clockwise
		var alpha := clampf((LIFE - float(m.t)) / FADE, 0.0, 1.0)
		var c := Color(COLOR, 0.85 * alpha)
		_canvas.draw_arc(centre, RADIUS, screen_a - ARC * 0.5, screen_a + ARC * 0.5, 24, c, THICK, true)
		var dir := Vector2(cos(screen_a), sin(screen_a))
		var side := Vector2(-dir.y, dir.x)
		var base := centre + dir * (RADIUS + THICK * 0.5 + 2.0)
		_canvas.draw_colored_polygon(PackedVector2Array([
			base + dir * 16.0, base + side * 11.0, base - side * 11.0]), c)
