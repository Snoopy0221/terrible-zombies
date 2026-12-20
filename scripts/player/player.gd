extends CharacterBody3D
## First-person player: WASD to move, mouse to look, Shift to sprint, Space to jump.
## Left click fires the pistol, right click aims down the sights, R reloads,
## V slashes with the knife.
## Esc frees the mouse; click the game window to capture it again.

@export var walk_speed := 5.0
@export var sprint_speed := 8.0
@export var jump_velocity := 4.5
@export var mouse_sensitivity := 0.002
## How quickly the player reaches target speed (higher = snappier).
@export var acceleration := 12.0
@export var primary_weapon: WeaponDef = preload("res://resources/weapons/pistol.tres")
@export var melee_weapon: WeaponDef = preload("res://resources/weapons/knife.tres")

var _fire_cooldown := 0.0
var _melee_cooldown := 0.0
var _exclude: Array[RID] = []   # don't let our own shots hit us

## Gun ammo: rounds in the loaded magazine and spare rounds carried.
var ammo_in_magazine := 0
var ammo_reserve := 0
var _reload_left := -1.0   # seconds until the reload finishes; < 0 = not reloading

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var health: Health = $Health
@onready var _pistol: Node3D = $Head/Camera3D/Pistol
@onready var _muzzle_flash: Node3D = $Head/Camera3D/Pistol/MuzzleFlash
@onready var _pistol_slide: Node3D = $Head/Camera3D/Pistol/Slide
@onready var _knife_pivot: Node3D = $Head/Camera3D/KnifePivot
@onready var _crosshair: CanvasItem = $Crosshair/Dot
@onready var _magazine: Node3D = $Head/Camera3D/Pistol/Frame/MagBase

# Viewmodel animation (graybox: driven from code, no AnimationPlayer yet).
const PISTOL_REST := Vector3(0.18, -0.16, -0.36)
## Aimed: the sight line (rear and front dots sit 0.0235 above the pistol's
## origin, at x = 0) lies on the camera's centre line, rear sight 0.17 m out.
const PISTOL_ADS := Vector3(0.0, -0.0235, -0.24)
const SWING_TIME := 0.38    # knife slash, seconds
const SLIDE_TRAVEL := 0.022
const MAG_DROP := 0.12      # how far the magazine falls out during a reload
var _recoil := 0.0
var _flash_time := 0.0
var _swing := -1.0   # 0..1 while the knife is slashing, -1 when idle
var _ads := 0.0      # 0 = hip, 1 = fully aimed down the sights
var _base_fov := 80.0
var _magazine_rest: Vector3


func _ready() -> void:
	add_to_group("player")
	_exclude.append(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_base_fov = camera.fov
	_magazine_rest = _magazine.position
	health.max_health = Config.player_max_health
	health.changed.connect(func(current: float, maximum: float) -> void:
		Events.player_health_changed.emit(current, maximum))
	health.died.connect(_on_died)
	health.reset()
	refill_ammo()
	Events.round_started.connect(_on_round_started)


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
func _update_weapons(delta: float) -> void:
	_fire_cooldown -= delta
	_melee_cooldown -= delta
	if _reload_left >= 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_finish_reload()
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var origin := camera.global_position
	var forward := -camera.global_basis.z
	if Input.is_action_just_pressed("reload"):
		start_reload()
	if primary_weapon and _fire_cooldown <= 0.0 and Input.is_action_just_pressed("fire") \
			and not is_reloading():
		_fire_cooldown = 1.0 / primary_weapon.fire_rate
		if ammo_in_magazine > 0:
			ammo_in_magazine -= 1
			Combat.fire_ray(self, origin, forward, primary_weapon, _exclude,
					lerpf(1.0, primary_weapon.ads_spread_multiplier, _ads))
			_recoil = 1.0
			_flash_time = 0.05
			_emit_ammo()
			if ammo_in_magazine == 0:
				start_reload()  # last round: reload straight away if there's spare ammo
		else:
			start_reload()  # dry fire
	if melee_weapon and _melee_cooldown <= 0.0 and Input.is_action_just_pressed("melee"):
		_melee_cooldown = 1.0 / melee_weapon.fire_rate
		cancel_reload()  # the slash interrupts a reload; press R again after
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
	# stay readable). It drops out of view while the knife slashes.
	_recoil = move_toward(_recoil, 0.0, delta * 6.0)
	var dip := 0.0
	if _swing >= 0.0:
		var k := minf(_swing, 1.0)
		dip = smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(0.75, 1.0, k)) * 0.35
	var kick := lerpf(1.0, 0.4, aim)
	# Reload: tilt the gun in and down, drop the magazine, seat a new one, raise it.
	var reload := _reload_progress()
	var lower := 0.0
	var mag_out := 0.0
	if reload >= 0.0:
		lower = smoothstep(0.0, 0.2, reload) * (1.0 - smoothstep(0.8, 1.0, reload))
		mag_out = smoothstep(0.2, 0.4, reload) * (1.0 - smoothstep(0.5, 0.7, reload))
	_pistol.position = PISTOL_REST.lerp(PISTOL_ADS, aim) \
			+ Vector3(-0.04 * lower, -dip - 0.07 * lower, _recoil * 0.08 * kick + 0.03 * lower)
	_pistol.rotation = Vector3(_recoil * 0.25 * kick + 0.35 * lower, 0.0, 0.6 * lower)
	_magazine.position = _magazine_rest + Vector3(0.0, -MAG_DROP * mag_out, 0.0)
	_magazine.visible = mag_out < 0.95
	# Slide snaps back on the shot and returns before the kick settles. On the
	# last round it locks back until a reload releases it near the end.
	var slide := clampf((_recoil - 0.4) * 2.0, 0.0, 1.0)
	if ammo_in_magazine == 0 and (reload < 0.0 or reload < 0.85):
		slide = 1.0
	_pistol_slide.position.z = slide * SLIDE_TRAVEL

	_flash_time -= delta
	_muzzle_flash.visible = _flash_time > 0.0

	# Quick knife: the gun drops away, the fist comes in low from the right edge,
	# sweeps hard right-to-left across the lower third (knuckles leading, edge
	# first), then snaps back out down and to the right.
	if _swing >= 0.0:
		_swing += delta / SWING_TIME
		var t := minf(_swing, 1.0)
		var enter := smoothstep(0.0, 0.22, t)
		var sweep := ease(clampf((t - 0.22) / 0.3, 0.0, 1.0), 0.6)  # fast start, slows at the end
		var leave := smoothstep(0.62, 1.0, t)
		_knife_pivot.visible = true
		_knife_pivot.position = Vector3(
				lerpf(lerpf(0.6, 0.32, enter), -0.2, sweep) + 0.25 * leave,
				-0.32 + 0.1 * enter - 0.3 * leave,
				-0.25 - 0.1 * sweep + 0.1 * leave)
		_knife_pivot.rotation = Vector3(0.12, lerpf(-0.45, 0.85, sweep), lerpf(0.25, -0.2, sweep))
		if _swing >= 1.0:
			_swing = -1.0
			_knife_pivot.visible = false


func take_hit(hit: Hit) -> void:
	health.damage(hit.damage)
	var push := Vector3(hit.direction.x, 0.0, hit.direction.z)
	velocity += push * minf(hit.impulse, 10.0)


## True while the aim button is held and nothing stops it (knife slash, reload,
## mouse free, dead). Sprinting is off while aiming.
func is_aiming() -> bool:
	return primary_weapon != null and Input.is_action_pressed("aim") and _swing < 0.0 \
			and not is_reloading() \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not health.is_dead


func is_alive() -> bool:
	return not health.is_dead


# --- Ammo ----------------------------------------------------------------

func is_reloading() -> bool:
	return _reload_left >= 0.0


## Starts a reload if there's room in the magazine and spare ammo to fill it.
func start_reload() -> void:
	if primary_weapon == null or is_reloading() or ammo_reserve <= 0 \
			or ammo_in_magazine >= primary_weapon.magazine_size:
		return
	_reload_left = primary_weapon.reload_time
	_emit_ammo()


func cancel_reload() -> void:
	if is_reloading():
		_reload_left = -1.0
		_emit_ammo()


## Tops the magazine up from the reserve (rounds left in the old magazine are kept).
func _finish_reload() -> void:
	_reload_left = -1.0
	var take := mini(primary_weapon.magazine_size - ammo_in_magazine, ammo_reserve)
	ammo_in_magazine += take
	ammo_reserve -= take
	_emit_ammo()


## Full magazine and full reserve (game start, and each round if Config says so).
func refill_ammo() -> void:
	if primary_weapon == null:
		return
	_reload_left = -1.0
	ammo_in_magazine = primary_weapon.magazine_size
	ammo_reserve = primary_weapon.reserve_ammo
	_emit_ammo.call_deferred()  # deferred so HUDs that load after the player hear it


## 0..1 through the current reload, or -1 when not reloading.
func _reload_progress() -> float:
	if not is_reloading() or primary_weapon == null:
		return -1.0
	return clampf(1.0 - _reload_left / maxf(primary_weapon.reload_time, 0.01), 0.0, 1.0)


func _emit_ammo() -> void:
	Events.ammo_changed.emit(ammo_in_magazine, ammo_reserve, is_reloading())


func _on_round_started(_round_number: int, _zombie_count: int) -> void:
	if Config.refill_ammo_each_round:
		refill_ammo()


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
