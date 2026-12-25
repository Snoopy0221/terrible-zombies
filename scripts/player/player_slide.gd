extends Node
## The player's slide (tap C while sprinting): down low, a quick burst forward that
## eases off, then a sprint or a walk again. player.gd calls before_move() and
## after_move() each physics tick, and speed() instead of its own while `active`.
## You can look, aim, shoot and reload all through it, and jump out of it.
##
## The body (its capsule) gets shorter from the top, feet where they are, and only
## stands up again where a standing body fits. Slide to a stop under something and you
## stay low, creeping, until you're out from under it (is_squeezed).
##
## The numbers are in Config (slide_*). Check: scripts/dev/slide_check.gd.

const SOUND := preload("res://assets/audio/slide.wav")
const PRESS_BUFFER := 0.15    ## s before you could slide that a press still counts (landing, say)
const PUSH_TIME := 0.1        ## s to reach full speed
const EASE := 1.35            ## how the speed runs out: higher holds on to it longer
const DOWN_TIME := 0.18       ## s for the eyes to go down...
const UP_TIME := 0.22         ## ...and back up
const STOPPED := 2.5          ## m/s: ran into something, so it's over
const SNAP := 0.3             ## m: keeps the feet on stairs and ramps going down at this speed
const BUMP := 0.03            ## m a standing body must clear on all sides
const STEP_OUT := 0.2         ## m: this near to where you could stand, you're moved there...
const STEP_OUT_SPEED := 3.5   ## ...at this speed (m/s), so the edge of a table can't hold you down
const VOLUME_DB := -9.0

var active := false
var drop := 0.0               ## m the eyes are below standing height
var blend := 0.0              ## 0 standing .. 1 down low, for the view and the gun

var _player: CharacterBody3D
var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _stand_height := 0.0
var _stand_eye := 0.0
var _stand_snap := 0.0
var _want := 0.0              ## s a press is still waiting to be used
var _rest := 0.0              ## s until the next slide
var _time := 0.0              ## s into this one
var _entry := 0.0             ## m/s it started at
var _down := 0.0              ## 0..1, evenly over DOWN_TIME / UP_TIME
var _sound: AudioStreamPlayer


func setup(player: CharacterBody3D, head: Node3D) -> void:
	_player = player
	_shape = player.get_node("CollisionShape3D")
	_capsule = _shape.shape.duplicate()   # this player's own: it changes height
	_shape.shape = _capsule
	_stand_height = _capsule.height
	_stand_eye = head.position.y
	_stand_snap = player.floor_snap_length
	_sound = AudioStreamPlayer.new()
	_sound.stream = SOUND
	_sound.volume_db = VOLUME_DB
	add_child(_sound)


## Down low: sliding, or not able to stand up yet.
func is_low() -> bool:
	return _capsule.height < _stand_height


## Low without sliding: something is overhead.
func is_squeezed() -> bool:
	return is_low() and not active


## Starts a slide if it was asked for and you're running fast enough. `sprinting` is
## a sprint with the feet on the ground.
func before_move(delta: float, sprinting: bool) -> void:
	_want = PRESS_BUFFER if Input.is_action_just_pressed("slide") else _want - delta
	_rest -= delta
	if _want > 0.0 and _rest <= 0.0 and sprinting and not is_low() \
			and _flat().length() >= _sprint_speed() * Config.slide_min_speed:
		_want = 0.0
		_time = 0.0
		_entry = _flat().length()
		active = true
		_player.floor_snap_length = SNAP
		_sound.pitch_scale = randf_range(0.94, 1.06)
		_sound.play()


## Next ground speed while sliding. It scales the speed there is, so what a wall takes
## stays gone. `way` (where the keys point) only bends it a little.
func speed(flat: Vector2, way: Vector2, delta: float) -> Vector2:
	var next := flat * (_speed_at(_time + delta) / _speed_at(_time))
	_time += delta
	if way != Vector2.ZERO and next.dot(way) > 0.0:
		var turn := deg_to_rad(Config.slide_steer) * delta
		next = next.rotated(clampf(next.angle_to(way), -turn, turn))
	return next


## Ends the slide when it's done, and moves the body and the eyes up or down.
func after_move(delta: float, airborne: bool) -> void:
	if active and airborne:
		_leave_ground()
	elif active and (_time >= Config.slide_time or _flat().length() < STOPPED):
		stop()
	if is_squeezed() and not has_headroom():
		_step_out(delta)
	if active or (is_low() and not has_headroom()):
		_down = move_toward(_down, 1.0, delta / DOWN_TIME)
		_set_height(minf(_capsule.height, lerpf(_stand_height, Config.slide_height, smoothstep(0.0, 1.0, _down))))
	else:
		_set_height(_stand_height)   # the body at once, the eyes follow
		_down = move_toward(_down, 0.0, delta / UP_TIME)
	_place_eyes()


## A jump is about to happen: out of the slide first. False if there's no room to stand.
func let_jump() -> bool:
	if not is_low() and not active:
		return true
	if not has_headroom():
		return false
	_set_height(_stand_height)
	if active:
		_leave_ground()
	return true


## Over, for whatever reason. The body stands up in after_move, when it can.
func stop() -> void:
	if not active:
		return
	active = false
	_rest = Config.slide_cooldown
	_player.floor_snap_length = _stand_snap


## Standing, straight away (a respawn).
func reset() -> void:
	stop()
	_want = 0.0
	_rest = 0.0
	_down = 0.0
	_set_height(_stand_height)
	_place_eyes()


## Would a standing body fit here? A zombie leaning over you doesn't hold you down.
func has_headroom(aside := Vector3.ZERO) -> bool:
	var body := CapsuleShape3D.new()
	body.radius = _capsule.radius - BUMP
	body.height = _stand_height - BUMP
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.transform = Transform3D(Basis(), _player.global_position + aside + Vector3.UP * ((_stand_height + BUMP) * 0.5 + BUMP))
	query.collision_mask = _player.collision_mask & ~(Combat.LAYER_ZOMBIE | Combat.LAYER_RAGDOLL)
	query.exclude = [_player.get_rid()]
	return _player.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Slid in only a little way: out to where there's room, if it's right beside you.
func _step_out(delta: float) -> void:
	for i in 8:
		var way := Vector3.FORWARD.rotated(Vector3.UP, i * PI * 0.25)
		if has_headroom(way * STEP_OUT):
			_player.move_and_collide(way * STEP_OUT_SPEED * delta)
			return


## Off the ground, by a jump or an edge: the burst doesn't carry you further than this.
func _leave_ground() -> void:
	stop()
	var flat := _flat().limit_length(_sprint_speed() * Config.slide_jump_speed)
	_player.velocity.x = flat.x
	_player.velocity.z = flat.y


## The slide's speed `t` seconds in: up quickly, then easing off.
func _speed_at(t: float) -> float:
	var top := maxf(_sprint_speed() * Config.slide_speed, _entry)
	if t < PUSH_TIME:
		return lerpf(_entry, top, smoothstep(0.0, 1.0, t / PUSH_TIME))
	var p := clampf((t - PUSH_TIME) / maxf(Config.slide_time - PUSH_TIME, 0.01), 0.0, 1.0)
	return lerpf(top, _sprint_speed() * Config.slide_end_speed, pow(p, EASE))


func _flat() -> Vector2:
	return Vector2(_player.velocity.x, _player.velocity.z)


func _sprint_speed() -> float:
	return _player.sprint_speed * Config.game_pace


func _set_height(height: float) -> void:
	if is_equal_approx(height, _capsule.height):
		return
	_capsule.height = height
	_shape.position.y = height * 0.5


func _place_eyes() -> void:
	blend = smoothstep(0.0, 1.0, _down)
	drop = (_stand_eye - Config.slide_eye_height) * blend
	_player.head.position.y = _stand_eye - drop
