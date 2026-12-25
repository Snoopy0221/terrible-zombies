extends CanvasLayer
## Call of Duty-style hit markers around the crosshair, pointing at the zombie
## (up = in front) and staying on it as you turn:
##  - amber chevron: a zombie in reach has its arms up and is about to swipe.
##    It closes in as the swipe comes; back off, or kill it, and it goes away;
##  - red arc with an arrow: it hit you. Pops in bright, fades after LIFE seconds.
## One of each per zombie.

const LIFE := 1.8          ## seconds a hit marker lasts
const FADE := 0.6          ## last seconds of it spent fading
const RADIUS := 140.0      ## px from the screen centre
const ARC := 0.55          ## radians the arc covers
const THICK := 13.0        ## px
const COLOR := Color(0.95, 0.06, 0.03)
const POP := 0.22          ## first seconds of it: starts bigger and brighter
const WARN_COLOR := Color(1.0, 0.68, 0.1)
const WARN_KEEP := 0.35    ## seconds a warning outlives the last word of it (guests hear 5 a second)
const WARN_IN := 0.12      ## seconds it takes to appear
const WARN_CLOSE := 0.65   ## seconds it takes to close in (Zombie.ATTACK_WINDUP)

var _marks: Array[Dictionary] = []   # {attacker: Node, from: Vector3, t: float}
var _warns := {}                     # zombie key: {who: Node3D, from: Vector3, t: seconds shown, left: seconds to go}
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
	if _marks.is_empty() and _warns.is_empty():
		return   # nothing drawn, nothing to redraw
	for m in _marks:
		m.t += delta
	_marks = _marks.filter(func(m: Dictionary) -> bool: return m.t < LIFE)
	for key: int in _warns.keys():
		var w: Dictionary = _warns[key]
		w.t += delta
		w.left -= delta
		if w.left <= 0.0:
			_warns.erase(key)
	_canvas.queue_redraw()


## The local player of this scene (its "Player" node), once.
func _hook_player() -> void:
	if is_instance_valid(_player):
		return
	var scene := get_tree().current_scene
	_player = scene.get_node_or_null("Player") if scene else null
	if _player and _player.has_signal("hurt"):
		_player.hurt.connect(_on_hurt)
		_player.swipe_coming.connect(_on_swipe_coming)


func _on_swipe_coming(who: Node3D, from: Vector3, key: int) -> void:
	if _warns.has(key):
		_warns[key].from = from
		_warns[key].left = WARN_KEEP
	else:
		_warns[key] = {who = who, from = from, t = 0.0, left = WARN_KEEP}


func _on_hurt(hit: Hit) -> void:
	if is_instance_valid(hit.attacker):
		_warns.erase(hit.attacker.get_instance_id())   # the red one takes over
	var from := _source(hit.attacker, hit)
	# One marker per attacker: a new hit restarts it.
	for m in _marks:
		if hit.attacker != null and m.attacker == hit.attacker:
			m.t = 0.0
			m.from = from
			return
	_marks.append({attacker = hit.attacker, from = from, t = 0.0})


## Where a hit came from: the attacker, or (no attacker, like a co-op hit from
## the host) back along the hit's direction.
func _source(attacker: Node, hit: Hit) -> Vector3:
	if is_instance_valid(attacker) and attacker is Node3D:
		return (attacker as Node3D).global_position
	return (_player as Node3D).global_position - hit.direction.normalized() * 2.0


## The way to `from` on screen, from the centre: up is ahead.
func _screen_dir(cam: Camera3D, from: Vector3) -> Vector2:
	# Flattened to the ground, so looking down at a zombie doesn't turn it round.
	var to := from - cam.global_position
	var right := cam.global_basis.x
	var ahead := Vector3.UP.cross(right)
	var d := Vector2(to.dot(right), -to.dot(ahead))
	return d.normalized() if d.length() > 0.01 else Vector2.UP


func _draw_marks() -> void:
	if not is_instance_valid(_player):
		return
	var cam: Camera3D = _player.get("camera")
	if cam == null:
		return
	var centre := _canvas.size * 0.5
	for w: Dictionary in _warns.values():
		_draw_warning(centre, _screen_dir(cam, _where(w.who, w.from)), w)
	for m in _marks:
		_draw_hit(centre, _screen_dir(cam, _where(m.attacker, m.from)), m.t)


## Follows the zombie while it's there.
func _where(who: Variant, from: Vector3) -> Vector3:
	return (who as Node3D).global_position if is_instance_valid(who) and who is Node3D else from


func _draw_warning(centre: Vector2, dir: Vector2, w: Dictionary) -> void:
	var alpha: float = clampf(w.t / WARN_IN, 0.0, 1.0) * clampf(w.left / 0.15, 0.0, 1.0)
	var close := smoothstep(0.0, 1.0, clampf(w.t / WARN_CLOSE, 0.0, 1.0))
	var side := Vector2(-dir.y, dir.x)
	# Two chevrons pointing in at you, closing in on where the hit marker will be.
	for i in 2:
		var tip := centre + dir * (RADIUS + 10.0 + 44.0 * (1.0 - close) + 20.0 * i)
		var points := PackedVector2Array([tip + dir * 15.0 + side * 24.0, tip, tip + dir * 15.0 - side * 24.0])
		_canvas.draw_polyline(points, Color(0.05, 0.02, 0.0, 0.6 * alpha), 13.0, true)
		_canvas.draw_polyline(points, Color(WARN_COLOR, (0.95 if i == 0 else 0.55) * alpha), 7.0, true)


func _draw_hit(centre: Vector2, dir: Vector2, t: float) -> void:
	var alpha := clampf((LIFE - t) / FADE, 0.0, 1.0)
	var pop := clampf(1.0 - t / POP, 0.0, 1.0)
	pop *= pop
	var c := Color(COLOR.lerp(Color(1.0, 0.75, 0.6), pop), 0.92 * alpha)
	var back := Color(0.05, 0.0, 0.0, 0.55 * alpha)   # a dark rim, so it reads on red carpet too
	var radius := RADIUS + 26.0 * pop
	var thick := THICK * (1.0 + 0.6 * pop)
	var a := dir.angle()
	var side := Vector2(-dir.y, dir.x)
	var base := centre + dir * (radius + thick * 0.5 + 1.0)
	_canvas.draw_arc(centre, radius, a - ARC * 0.5 - 0.02, a + ARC * 0.5 + 0.02, 24, back, thick + 6.0, true)
	_canvas.draw_colored_polygon(PackedVector2Array([
		base + dir * 25.0, base + side * 18.0, base - side * 18.0]), back)
	_canvas.draw_arc(centre, radius, a - ARC * 0.5, a + ARC * 0.5, 24, c, thick, true)
	_canvas.draw_colored_polygon(PackedVector2Array([
		base + dir * 20.0, base + side * 13.0, base - side * 13.0]), c)
