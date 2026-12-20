extends CharacterBody3D
## First-person player: WASD to move, mouse to look, Shift to sprint, Space to jump.
## Left click fires the pistol, right click aims down the sights, V swings the bat.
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
@onready var _pistol: Node3D = $Head/Camera3D/Pistol
@onready var _muzzle_flash: Node3D = $Head/Camera3D/Pistol/MuzzleFlash
@onready var _pistol_slide: Node3D = $Head/Camera3D/Pistol/Slide
@onready var _bat_pivot: Node3D = $Head/Camera3D/BatPivot
@onready var _crosshair: CanvasItem = $Crosshair/Dot

# Viewmodel animation (graybox: driven from code, no AnimationPlayer yet).
const PISTOL_REST := Vector3(0.18, -0.16, -0.36)
## Aimed: the sight line (rear and front dots sit 0.0235 above the pistol's
## origin, at x = 0) lies on the camera's centre line, rear sight 0.17 m out.
const PISTOL_ADS := Vector3(0.0, -0.0235, -0.24)
const SWING_TIME := 0.28
var _recoil := 0.0
var _flash_time := 0.0
var _swing := -1.0   # 0..1 while the bat is swinging, -1 when idle
var _ads := 0.0      # 0 = hip, 1 = fully aimed down the sights
var _base_fov := 80.0


func _ready() -> void:
	add_to_group("player")
	_exclude.append(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_base_fov = camera.fov
	health.max_health = Config.player_max_health
	health.changed.connect(func(current: float, maximum: float) -> void:
		Events.player_health_changed.emit(current, maximum))
	health.died.connect(_on_died)
	health.reset()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Slower turning while zoomed in, so aim feels the same on screen.
		var sens := mouse_sensitivity * _zoom_ratio()
		rotate_y(-event.relative.x * sens)
		head.rotate_x(-event.relative.y * sens)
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
	var speed := walk_speed
	if is_aiming():
		speed = lerpf(walk_speed, walk_speed * Config.ads_move_multiplier, _ads)
	elif Input.is_action_pressed("sprint"):
		speed = sprint_speed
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
		Combat.fire_ray(self, origin, forward, primary_weapon, _exclude,
				lerpf(1.0, primary_weapon.ads_spread_multiplier, _ads))
		_recoil = 1.0
		_flash_time = 0.05
	if melee_weapon and _melee_cooldown <= 0.0 and Input.is_action_just_pressed("melee"):
		_melee_cooldown = 1.0 / melee_weapon.fire_rate
		Combat.melee(self, origin, forward, melee_weapon, _exclude)
		_swing = 0.0


func _process(delta: float) -> void:
	# Aim down the sights: slide the pistol onto the centre line and zoom in.
	var ads_time := primary_weapon.ads_time if primary_weapon else 0.18
	_ads = move_toward(_ads, 1.0 if is_aiming() else 0.0, delta / maxf(ads_time, 0.01))
	var aim := smoothstep(0.0, 1.0, _ads)
	var ads_fov := primary_weapon.ads_fov if primary_weapon else _base_fov
	camera.fov = lerpf(_base_fov, ads_fov, aim)
	_crosshair.modulate.a = 1.0 - aim

	# Pistol kicks back and up, then settles (less when aimed, so the sights
	# stay readable). It dips while the bat swings.
	_recoil = move_toward(_recoil, 0.0, delta * 6.0)
	var dip := 0.0
	if _swing >= 0.0:
		dip = sin(minf(_swing, 1.0) * PI) * 0.15
	var kick := lerpf(1.0, 0.4, aim)
	_pistol.position = PISTOL_REST.lerp(PISTOL_ADS, aim) \
			+ Vector3(0.0, -dip, _recoil * 0.08 * kick)
	_pistol.rotation.x = _recoil * 0.25 * kick
	# Slide snaps back on the shot and returns before the kick settles.
	_pistol_slide.position.z = clampf((_recoil - 0.4) * 2.0, 0.0, 1.0) * 0.022

	_flash_time -= delta
	_muzzle_flash.visible = _flash_time > 0.0

	# Bat sweeps from the right side of the screen to the left.
	if _swing >= 0.0:
		_swing += delta / SWING_TIME
		var t := minf(_swing, 1.0)
		_bat_pivot.visible = true
		_bat_pivot.rotation_degrees = Vector3(lerpf(-15.0, -75.0, sin(t * PI)), 0.0, lerpf(-70.0, 70.0, t))
		_bat_pivot.position = Vector3(lerpf(0.28, -0.2, t), -0.32, -0.3)
		if _swing >= 1.0:
			_swing = -1.0
			_bat_pivot.visible = false


func take_hit(hit: Hit) -> void:
	health.damage(hit.damage)
	var push := Vector3(hit.direction.x, 0.0, hit.direction.z)
	velocity += push * minf(hit.impulse, 10.0)


## True while the aim button is held and nothing stops it (bat swing, mouse
## free, dead). Sprinting is off while aiming.
func is_aiming() -> bool:
	return primary_weapon != null and Input.is_action_pressed("aim") and _swing < 0.0 \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not health.is_dead


func is_alive() -> bool:
	return not health.is_dead


## Hip FOV vs current FOV, for mouse sensitivity while zoomed.
func _zoom_ratio() -> float:
	return tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(_base_fov) * 0.5)


func _on_died() -> void:
	Events.player_died.emit()
	set_physics_process(false)
	set_process_unhandled_input(false)
	# Placeholder game over until the HUD in P6: restart after a moment.
	await get_tree().create_timer(2.0).timeout
	get_tree().reload_current_scene()
