extends CharacterBody3D
## First-person player: WASD to move, mouse to look, Shift to sprint, Space to jump.
## Left click fires the pistol, right click (or V) swings the bat.
## Esc frees the mouse; click the game window to capture it again.

@export var walk_speed := 5.0
@export var sprint_speed := 8.0
@export var jump_velocity := 4.5
@export var mouse_sensitivity := 0.002
## How quickly the player reaches target speed (higher = snappier).
@export var acceleration := 12.0
@export var primary_weapon: WeaponDef = preload("res://resources/weapons/pistol.tres")
@export var melee_weapon: WeaponDef = preload("res://resources/weapons/bat.tres")

var _fire_cooldown := 0.0
var _melee_cooldown := 0.0
var _exclude: Array[RID] = []   # don't let our own shots hit us

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var health: Health = $Health


func _ready() -> void:
	add_to_group("player")
	_exclude.append(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	health.max_health = Config.player_max_health
	health.changed.connect(func(current: float, maximum: float) -> void:
		Events.player_health_changed.emit(current, maximum))
	health.died.connect(_on_died)
	health.reset()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var target := direction * speed
	var weight := clampf(acceleration * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, target.x, weight)
	velocity.z = lerpf(velocity.z, target.z, weight)
	move_and_slide()

	_update_weapons(delta)


## Weapons are polled here, in the physics step, so their physics queries are safe.
## Ammo and reloading come in P2.
func _update_weapons(delta: float) -> void:
	_fire_cooldown -= delta
	_melee_cooldown -= delta
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var origin := camera.global_position
	var forward := -camera.global_basis.z
	if primary_weapon and _fire_cooldown <= 0.0 and Input.is_action_just_pressed("fire"):
		_fire_cooldown = 1.0 / primary_weapon.fire_rate
		Combat.fire_ray(self, origin, forward, primary_weapon, _exclude)
	if melee_weapon and _melee_cooldown <= 0.0 and Input.is_action_just_pressed("melee"):
		_melee_cooldown = 1.0 / melee_weapon.fire_rate
		Combat.melee(self, origin, forward, melee_weapon, _exclude)


func take_hit(hit: Hit) -> void:
	health.damage(hit.damage)
	var push := Vector3(hit.direction.x, 0.0, hit.direction.z)
	velocity += push * minf(hit.impulse, 10.0)


func is_alive() -> bool:
	return not health.is_dead


func _on_died() -> void:
	Events.player_died.emit()
	set_physics_process(false)
	set_process_unhandled_input(false)
	# Placeholder game over until the HUD in P6: restart after a moment.
	await get_tree().create_timer(2.0).timeout
	get_tree().reload_current_scene()
