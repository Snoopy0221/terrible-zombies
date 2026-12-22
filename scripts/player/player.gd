extends CharacterBody3D
## First-person player: WASD to move, mouse to look, Shift to sprint, Space to jump.
## Guns: you start with the pistol and carry up to Config.gun_slots guns; more
## come from the mystery box (give_weapon). 1 and 2 pick the guns carried, the
## mouse wheel cycles through them. Left click fires (hold it for automatic guns like the Acid
## Spitter), right click aims down the sights, R reloads, V slashes with the knife.
## Each gun keeps its own magazine and spare ammo.
## Esc frees the mouse; click the game window to capture it again.

## Something hurt this player (the hit-direction markers listen; co-op hits too).
signal hurt(hit: Hit)

@export var walk_speed := 5.0
@export var sprint_speed := 8.0
@export var jump_velocity := 4.5
@export var mouse_sensitivity := 0.002
## How quickly the player reaches target speed (higher = snappier).
@export var acceleration := 12.0
## Every gun the player can hold (the first is the starting gun). A gun with a
## viewmodel scene gets it instanced under the camera; one without uses the
## pistol built into player.tscn. Which ones are in hand is `carried`.
@export var weapons: Array[WeaponDef] = [
	preload("res://resources/weapons/pistol.tres"),
	preload("res://resources/weapons/meat_slinger.tres"),
	preload("res://resources/weapons/acid_spitter.tres"),
	preload("res://resources/weapons/mpl.tres"),
	preload("res://resources/weapons/ak74u.tres"),
	preload("res://resources/weapons/susie.tres"),
	preload("res://resources/weapons/spas12.tres"),
]
@export var melee_weapon: WeaponDef = preload("res://resources/weapons/knife.tres")

## The current gun (one of `weapons`).
var primary_weapon: WeaponDef
## Guns in hand, as indices into `weapons`, in slot order (key 1, key 2...).
## Starts with the first gun only, or every gun if Config.player_carries_all_guns.
var carried: Array[int] = []
## `weapons` as the game starts, before any upgrades. Pack-a-Punch swaps a gun in
## `weapons` for its upgrade; losing that gun puts the plain one back. The same
## list on every machine in co-op (Net sends guns as places in it).
var base_weapons: Array[WeaponDef] = []

var _fire_cooldown := 0.0
var _melee_cooldown := 0.0
var _exclude: Array[RID] = []   # don't let our own shots hit us

## Current gun's ammo: rounds in the loaded magazine and spare rounds carried.
## The other guns' ammo is kept in _magazines / _reserves while they're away.
var ammo_in_magazine := 0
var ammo_reserve := 0
var _reload_left := -1.0   # seconds until the reload finishes; < 0 = not reloading

## Weapon switching.
var _current := 0                    # index into weapons
var _magazines: Array[int] = []      # per gun, stored while it's not current
var _reserves: Array[int] = []
var _views: Array[GunView] = []      # per gun; null = the built-in pistol
var _switch_left := 0.0              # seconds until the new gun can fire; 0 = not switching
var _switch_from := 0                # gun shown while the old one dips out
var _bloom := 0.0                     # 0..1, extra spread built up by holding an automatic gun
var _reload_time := 1.0               # how long the current reload takes in all
var _away := -1                      # gun inside the Pack-a-Punch (index into weapons), -1 = none

## Perks: which ones are owned, and the pill being taken.
var perks: PlayerPerks
var _pill: PillView
var _pill_cost := 0                  # given back if you go down before swallowing it
var _mercy := 0.0                    # seconds nothing can hurt you (just got back up)
var _down := 0.0                     # 0..1 slumped on the floor (Rebuy)
var _down_goal := 0.0
const DOWN_DROP := 1.05              ## m the view sinks while down
const DOWN_ROLL := 0.5

## Where the body was at the last two physics ticks, for _smooth_camera.
var _tick_prev := Vector3.ZERO
var _tick_now := Vector3.ZERO
const CAMERA_SNAP := 1.5   ## m in one tick: a teleport, not a step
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
const SWING_TIME := 0.88    # knife slash, seconds (was 0.38)
const SLIDE_TRAVEL := 0.022
const MAG_DROP := 0.12      # how far the magazine falls out during a reload
# Where the pistol's right hand holds it (the middle of the grip, pistol space)
# and how big the hand is next to the SPAS-12 grip the hands were made for.
const PISTOL_GRIP := Vector3(0.0, -0.085, 0.05)
const PISTOL_HAND_SCALE := 0.9
# The knife hand's forearm direction (knife pivot space).
const KNIFE_FOREARM := Vector3(0.35, -0.9, 0.25)

# Pistol reload, left hand (camera space, metres): comes up from below the
# bottom-left of the view with the new magazine, pushes it home, drops away.
const RELOAD_HAND_FROM := Vector3(-0.16, -0.34, -0.3)
const RELOAD_HAND_ELBOW := Vector3(-0.3, -0.5, -0.1)
const RELOAD_HAND_UNDER := 0.035   # fist this far below the magazine base
## Weapon switch: how far the old gun dips out and the new one rises from (metres).
const SWITCH_DIP := 0.3
## Sprinting with the pistol: held up near the chest, muzzle tipped up and in.
const PISTOL_SPRINT_OFFSET := Vector3(-0.06, 0.1, 0.03)
const PISTOL_SPRINT_ROTATION := Vector3(0.55, 0.35, 0.3)
## Projectiles start this far along the aim line if the gun has no muzzle node.
const PROJECTILE_FALLBACK_OFFSET := 0.5
## Keys for the weapon_1..weapon_N actions, registered at runtime if missing.
const SWITCH_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]
var _recoil := 0.0
var _flash_time := 0.0
var _swing := -1.0   # 0..1 while the knife is slashing, -1 when idle
var _ads := 0.0      # 0 = hip, 1 = fully aimed down the sights
var _base_fov := 80.0
var _magazine_rest: Vector3
var _reload_hand: ViewHand

# Movement feel: camera bob, the sprint pose, look sway, landing dip.
## Metres walked per footstep, walking and sprinting (one bob cycle = two steps).
const STEP_WALK := 0.8
const STEP_SPRINT := 1.15
## Camera bob at full walking pace / full sprint: dip at each footfall (m),
## side to side (m), and roll (rad). Kept small: it should be felt, not seen.
const BOB_DIP := Vector2(0.016, 0.034)
const BOB_SIDE := Vector2(0.01, 0.018)
const BOB_ROLL := Vector2(0.004, 0.011)
## The gun's own bob (a figure eight), walking / sprinting.
const GUN_BOB := Vector2(0.007, 0.016)
## Sprinting arms: the jolt at each footfall (m down, m back), its muzzle dip
## (rad), and how far the arms pump forward and back with the stride (m).
const SPRINT_JOLT := Vector3(0.0, 0.009, 0.014)
const SPRINT_JOLT_PITCH := 0.035
const SPRINT_PUMP := 0.007
const GUN_BOB_TURN := Vector2(0.012, 0.04)
const SPRINT_IN := 0.3    ## s into the sprint pose
const SPRINT_OUT := 0.18  ## s back to ready (quicker: you want to shoot)
const SPRINT_FOV := 4.0   ## degrees wider at full sprint
const SPRINT_SHOT_HOLD := 0.4   ## s after a shot before the gun drops into the sprint pose
const LOOK_SWAY := 0.0006       ## gun lag per pixel of mouse movement
const LOOK_SWAY_MAX := 0.06
var _sprinting := false   ## this tick: sprint held, moving forward, on the ground
var _sprint := 0.0        ## 0..1 into the sprint pose
var _move := 0.0          ## smoothed ground speed / walking speed
var _phase := 0.0         ## bob phase (radians, PI per footstep)
var _since_shot := 10.0
var _look_sway := Vector2.ZERO
var _was_on_floor := true
var _land := 0.0          ## size of the last landing dip (m)
var _land_t := 1.0        ## 0..1 through it


func _ready() -> void:
	_tick_prev = global_position
	_tick_now = global_position
	add_to_group("player")
	_exclude.append(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.fov = GameSettings.fov                       # from the main menu's settings
	mouse_sensitivity *= GameSettings.sensitivity_scale()
	_base_fov = camera.fov
	_magazine_rest = _magazine.position
	_reload_hand = ViewHand.new()
	_reload_hand.name = "ReloadHand"
	_reload_hand.visible = false
	camera.add_child(_reload_hand)
	_add_hands()
	health.max_health = Config.player_max_health
	health.changed.connect(func(current: float, maximum: float) -> void:
		Events.player_health_changed.emit(current, maximum))
	health.died.connect(_on_died)
	health.reset()
	perks = PlayerPerks.new()
	perks.name = "Perks"
	perks.health = health
	add_child(perks)
	_pill = PillView.new()
	_pill.name = "PillView"
	camera.add_child(_pill)
	_pill.swallowed.connect(_on_pill_swallowed)
	_register_switch_actions()
	weapons = weapons.duplicate()   # Pack-a-Punch changes it: this player's own copy
	base_weapons = weapons.duplicate()
	_magazines.resize(weapons.size())
	_reserves.resize(weapons.size())
	_build_views()
	carried.clear()
	for i in weapons.size():
		if weapons[i] != null and (Config.player_carries_all_guns or carried.is_empty()):
			carried.append(i)
	_current = carried[0] if not carried.is_empty() else 0
	primary_weapon = weapons[_current] if _current < weapons.size() else null
	_switch_from = _current
	refill_ammo()
	var view := _current_view()
	if view != null:
		view.on_equipped()
	_emit_weapon_changed.call_deferred()  # deferred so HUDs that load after the player hear it
	Events.round_started.connect(_on_round_started)


## Adds weapon_1..weapon_N (keys 1..N) to the InputMap unless project.godot has them.
func _register_switch_actions() -> void:
	for i in mini(weapons.size(), SWITCH_KEYS.size()):
		var action := "weapon_%d" % (i + 1)
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var key := InputEventKey.new()
		key.physical_keycode = SWITCH_KEYS[i]
		InputMap.action_add_event(action, key)


## Instances each gun's viewmodel once under the camera, hidden until it's current.
func _build_views() -> void:
	_views.clear()
	for weapon in weapons:
		var view: GunView = null
		if weapon != null and weapon.viewmodel != null:
			var node := weapon.viewmodel.instantiate()
			view = node as GunView
			if view == null:
				push_warning("%s: viewmodel is not a GunView" % weapon.display_name)
				node.free()
			else:
				view.weapon = weapon
				view.visible = false
				camera.add_child(view)
		_views.append(view)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Slower turning while zoomed in, so aim feels the same on screen.
		var sens := mouse_sensitivity * _zoom_ratio()
		rotate_y(-event.relative.x * sens)
		_look_sway = (_look_sway + event.relative * LOOK_SWAY).limit_length(LOOK_SWAY_MAX)
		head.rotate_x(-event.relative.y * sens)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _handle_switch_input(event):
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


## Number keys pick a carried gun, the mouse wheel cycles. Returns true if it used the event.
func _handle_switch_input(event: InputEvent) -> bool:
	if is_taking_pill():
		return false   # both hands are busy
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if not button.pressed:
			return false
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			cycle_weapon(-1)
			return true
		if button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cycle_weapon(1)
			return true
		return false
	for i in mini(weapons.size(), SWITCH_KEYS.size()):
		if event.is_action_pressed("weapon_%d" % (i + 1)):
			if i < carried.size():
				switch_weapon(carried[i])
			return true
	return false


func _physics_process(delta: float) -> void:
	camera.position = Vector3.ZERO   # the true spot for this tick's aim and shots (see _smooth_camera)
	if not is_on_floor():
		velocity += get_gravity() * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	# Sprinting is running forward (or forward and to the side), not backwards.
	var sprint_held := Input.is_action_pressed("sprint") and input_dir.y < -0.3 and not is_aiming()
	var speed := walk_speed
	if is_aiming():
		speed = lerpf(walk_speed, walk_speed * Config.ads_move_multiplier, _ads)
	elif sprint_held:
		speed = sprint_speed
	speed *= Config.game_pace
	_sprinting = sprint_held and is_on_floor()
	var target := direction * speed
	var weight := clampf(acceleration * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, target.x, weight)
	velocity.z = lerpf(velocity.z, target.z, weight)
	var fall := -velocity.y
	move_and_slide()
	if is_on_floor() and not _was_on_floor and fall > 2.0:
		_land = clampf(fall * 0.012, 0.0, 0.07)   # a harder landing dips further
		_land_t = 0.0
	_was_on_floor = is_on_floor()
	_tick_prev = _tick_now
	_tick_now = global_position
	if _tick_prev.distance_to(_tick_now) > CAMERA_SNAP:
		_tick_prev = _tick_now   # teleported (respawn): don't glide across

	_update_weapons(delta)


## The body moves 60 times a second (physics), the screen draws more often: a
## camera that only moves on those ticks stands still for some frames and jumps
## on others, which judders, and in a dark room with bright lamp pools reads as
## the lighting flickering. Each drawn frame puts the camera where the body was
## that far between the last two ticks (one tick behind, as Godot's own physics
## interpolation is). Only its position: turning stays instant, straight from
## the mouse.
func _smooth_camera() -> void:
	var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var at := _tick_prev.lerp(_tick_now, f)
	camera.position = head.global_basis.orthonormalized().inverse() * (at - _tick_now)


## Weapons are polled here, in the physics step, so their physics queries are safe.
func _update_weapons(delta: float) -> void:
	_fire_cooldown -= delta
	_melee_cooldown -= delta
	_switch_left = maxf(_switch_left - delta, 0.0)
	if _reload_left >= 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_finish_reload()
	var view := _current_view()
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or is_taking_pill():
		if view != null:
			view.on_trigger(false)
		return
	var origin := camera.global_position
	var forward := -camera.global_basis.z
	if Input.is_action_just_pressed("reload"):
		start_reload()
	var weapon := primary_weapon
	# Shell-by-shell reloads (Susie): pulling the trigger with a shell loaded stops the reload.
	if weapon != null and weapon.reload_per_round and is_reloading() and ammo_in_magazine > 0 \
			and Input.is_action_just_pressed("fire"):
		cancel_reload()
	if weapon != null and _fire_cooldown <= 0.0 and not is_reloading() and not is_switching():
		var pulled := Input.is_action_pressed("fire") if weapon.automatic \
				else Input.is_action_just_pressed("fire")
		if pulled:
			_fire_cooldown = 1.0 / weapon.fire_rate
			if ammo_in_magazine > 0:
				ammo_in_magazine -= 1
				_since_shot = 0.0
				_shoot(weapon, origin, forward)
				_emit_ammo()
				if ammo_in_magazine == 0:
					start_reload()  # last round: reload straight away if there's spare ammo
			else:
				start_reload()  # dry fire
	var spraying := weapon != null and weapon.automatic and Input.is_action_pressed("fire") \
			and ammo_in_magazine > 0 and not is_reloading() and not is_switching()
	var bloom_time := maxf(weapon.bloom_time, 0.05) if weapon != null else 0.5
	_bloom = move_toward(_bloom, 1.0 if spraying else 0.0, delta / bloom_time)
	if view != null:
		view.on_trigger(Input.is_action_pressed("fire") and ammo_in_magazine > 0
				and not is_reloading() and not is_switching())
	if view != null:
		view.spread_now = _current_spread(weapon)
	if melee_weapon and _melee_cooldown <= 0.0 and Input.is_action_just_pressed("melee"):
		# Not before the slash animation has finished, so it never restarts mid-swing.
		_melee_cooldown = maxf(1.0 / melee_weapon.fire_rate, SWING_TIME)
		cancel_reload()  # the slash interrupts a reload; press R again after
		if not Net.relay_melee(self, origin, forward):   # co-op: the host swings it
			Combat.melee(self, origin, forward, melee_weapon, _exclude)
		_swing = 0.0


## One shot of the current gun: a hitscan ray, or a projectile from the muzzle.
## Call after taking the round from the magazine and before _emit_ammo().
func _shoot(weapon: WeaponDef, origin: Vector3, forward: Vector3) -> void:
	var base := maxf(weapon.spread_degrees, 0.001)
	var spread_scale := _current_spread(weapon) / base  # fire_ray scales spread_degrees by this
	var target_point := _aim_point(origin, forward, weapon.max_range)
	var view := _current_view()
	if weapon.projectile_speed > 0.0:
		_launch_projectile(weapon, origin, forward, target_point, spread_scale, view)
	elif not Net.relay_shot(self, weapon, origin, forward, spread_scale):   # co-op: the host fires it
		if weapon.wave_range > 0.0:
			Combat.energy_wave(self, origin, forward, weapon, _exclude)   # the wave is the shot
		else:
			Combat.fire_ray(self, origin, forward, weapon, _exclude, spread_scale)
	if view != null:
		view.on_fire(target_point)
	else:
		_recoil = 1.0
		_flash_time = 0.05


## Where the camera's aim line lands (no spread), or max range if it hits nothing.
func _aim_point(origin: Vector3, forward: Vector3, max_range: float) -> Vector3:
	var to := origin + forward * max_range
	var query := PhysicsRayQueryParameters3D.create(origin, to, Combat.MASK_ATTACK, _exclude)
	query.collide_with_areas = true
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return to
	var point: Vector3 = result.position
	return point


func _launch_projectile(weapon: WeaponDef, origin: Vector3, forward: Vector3,
		target_point: Vector3, spread_scale: float, view: GunView) -> void:
	var from := origin + forward * PROJECTILE_FALLBACK_OFFSET
	if view != null:
		from = view.get_muzzle().global_position
	# Gun poking into a wall: start at the camera so the ball hits the wall
	# instead of spawning on its far side.
	var wall_query := PhysicsRayQueryParameters3D.create(origin, from, Combat.LAYER_WORLD, _exclude)
	if not get_world_3d().direct_space_state.intersect_ray(wall_query).is_empty():
		from = origin
	var dir := target_point - from
	# Aim above the target by the drop over the flight time, so the arc lands on the crosshair.
	if weapon.projectile_speed > 0.0:
		var t := dir.length() / weapon.projectile_speed
		dir += Vector3.UP * (0.5 * weapon.projectile_gravity * t * t)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else forward
	dir = _spread(dir, weapon.spread_degrees * spread_scale)
	var parent: Node = get_tree().current_scene
	if parent == null:
		parent = get_parent()
	Net.relay_projectile(self, weapon, from, dir * weapon.projectile_speed)   # co-op: the host's one does the damage
	Meatball.launch(parent, from, dir * weapon.projectile_speed, weapon, self, _exclude)
	Events.noise_emitted.emit(origin, weapon.noise_radius, self)


## A random direction within `degrees` of forward (same cone as Combat's hitscan spread).
func _spread(forward: Vector3, degrees: float) -> Vector3:
	if degrees <= 0.0:
		return forward.normalized()
	var a := deg_to_rad(degrees)
	var up := Vector3.UP if absf(forward.normalized().dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var cone := Basis.looking_at(forward, up)
	return (cone * Vector3(randf_range(-a, a), randf_range(-a, a), -1.0)).normalized()


func _process(delta: float) -> void:
	_smooth_camera()
	var gun_bob := _update_motion(delta)
	_update_down(delta)
	# Aim down the sights: slide the gun onto the centre line and zoom in.
	var ads_time := primary_weapon.ads_time if primary_weapon else 0.18
	_ads = move_toward(_ads, 1.0 if is_aiming() else 0.0, delta / maxf(ads_time, 0.01))
	var aim := smoothstep(0.0, 1.0, _ads)
	var ads_fov := primary_weapon.ads_fov if primary_weapon else _base_fov
	camera.fov = lerpf(_base_fov, ads_fov, aim) + SPRINT_FOV * smoothstep(0.0, 1.0, _sprint)
	var sprint_pose := smoothstep(0.0, 1.0, _sprint)
	# The pistol aims with its iron sights, so the dot goes; guns without usable
	# sights keep it.
	var current_view := _current_view()
	var keep_crosshair := current_view != null and current_view.keep_crosshair_when_aiming
	_crosshair.modulate.a = 1.0 if keep_crosshair else 1.0 - aim

	# Pistol kicks back and up, then settles (less when aimed, so the sights
	# stay readable). Guns dip out / rise in when switching, and tip away out
	# of view while the knife slashes (_holster_amount).
	_recoil = move_toward(_recoil, 0.0, delta * 6.0)
	var dip := _switch_dip()
	var holster := maxf(_holster_amount(), _pill.holster())

	# Show only the gun in hand (the old one until it has dipped out).
	var shown := _shown_weapon_index()
	_pistol.visible = shown >= 0 and shown < _views.size() and _views[shown] == null
	for i in _views.size():
		var view := _views[i]
		if view == null:
			continue
		view.visible = i == shown
		view.aim = _ads
		view.dip = dip
		view.holster = holster
		view.sprint = sprint_pose
		view.motion_offset = gun_bob[0]
		view.motion_rotation = gun_bob[1]

	var kick := lerpf(1.0, 0.4, aim)
	# Reload: the gun rolls onto its side with the grip turned in towards the
	# middle of the view, the magazine drops out, the left hand brings a new one
	# up into the grip, then the gun settles back.
	var reload := _reload_progress()
	var lower := 0.0
	var mag_out := 0.0
	if reload >= 0.0:
		lower = smoothstep(0.0, 0.2, reload) * (1.0 - smoothstep(0.8, 1.0, reload))
		mag_out = smoothstep(0.2, 0.4, reload) * (1.0 - smoothstep(0.5, 0.7, reload))
	_pistol.position = PISTOL_REST.lerp(PISTOL_ADS, aim) \
			+ Vector3(-0.03 * lower, -dip + 0.07 * lower, _recoil * 0.08 * kick + 0.03 * lower) \
			+ GunView.HOLSTER_OFFSET * holster + PISTOL_SPRINT_OFFSET * sprint_pose + gun_bob[0]
	_pistol.rotation = Vector3(_recoil * 0.25 * kick + 0.3 * lower, 0.15 * lower, -1.05 * lower) \
			+ GunView.HOLSTER_ROTATION * holster + PISTOL_SPRINT_ROTATION * sprint_pose + gun_bob[1]
	_magazine.position = _magazine_rest + Vector3(0.0, -MAG_DROP * mag_out, 0.0)
	_magazine.visible = mag_out < 0.95 or reload > 0.45   # the new one, in the hand
	_update_reload_hand(reload if _pistol.visible and holster <= 0.0 else -1.0)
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


## Camera bob, the sprint blend, look sway and the landing dip. Moves the
## camera (on top of _smooth_camera) and returns the gun's bob and sway,
## [offset, rotation] in camera space. Steps follow the distance walked, so the
## bob slows with the pace and fades out smoothly when you stop.
func _update_motion(delta: float) -> Array:
	var flat := Vector2(velocity.x, velocity.z).length()
	var walk_pace := walk_speed * Config.game_pace
	var grounded := is_on_floor()
	_move = lerpf(_move, clampf(flat / walk_pace, 0.0, 1.0) if grounded else 0.0, 1.0 - exp(-delta * 7.0))
	_since_shot += delta
	var sprint_goal := 1.0 if _sprinting and flat > walk_pace * 0.9 and _since_shot > SPRINT_SHOT_HOLD \
			and not is_reloading() and not is_switching() and _swing < 0.0 else 0.0
	_sprint = move_toward(_sprint, sprint_goal, delta / (SPRINT_IN if sprint_goal > _sprint else SPRINT_OUT))
	var s := smoothstep(0.0, 1.0, _sprint)
	if grounded:
		_phase = fmod(_phase + flat * delta / lerpf(STEP_WALK, STEP_SPRINT, s) * PI, TAU)
	var calm := 1.0 - 0.8 * smoothstep(0.0, 1.0, _ads)   # aiming steadies it
	var w := _move * calm
	var dip := lerpf(BOB_DIP.x, BOB_DIP.y, s) * w * (0.5 - 0.5 * cos(_phase * 2.0))   # lowest at each footfall
	var side := lerpf(BOB_SIDE.x, BOB_SIDE.y, s) * w * sin(_phase)
	_land_t = minf(_land_t + delta / 0.32, 1.0)
	var land := _land * sin(_land_t * PI) * (1.0 - _land_t * 0.5)
	camera.position += Vector3(side, -dip - land, 0.0)
	camera.rotation.z = lerpf(BOB_ROLL.x, BOB_ROLL.y, s) * w * sin(_phase)
	# The gun: a figure eight a little behind the camera's beat, the look sway
	# (it lags the turn), and a dip of its own on landing.
	_look_sway = _look_sway.lerp(Vector2.ZERO, 1.0 - exp(-delta * 9.0))
	var g := lerpf(GUN_BOB.x, GUN_BOB.y, s) * w
	var r := lerpf(GUN_BOB_TURN.x, GUN_BOB_TURN.y, s) * w
	var lag := _phase - 0.5
	var sway := _look_sway * calm
	var offset := Vector3(sin(lag) * g - sway.x * 0.15, -(0.5 - 0.5 * cos(lag * 2.0)) * g * 0.8 - land * 0.6 + sway.y * 0.1, 0.0)
	var rot := Vector3(cos(lag * 2.0) * r * 0.35 - sway.y * 0.6, sin(lag) * r * 0.5 - sway.x * 0.8, sin(lag) * r)
	# Running, the arms are carried by the body: a short jolt at each footfall
	# (the gun knocks back toward the chest, muzzle dips, then recovers) and the
	# arms pump forward and back with the stride.
	var run := s * w
	var jolt := pow(0.5 + 0.5 * cos(lag * 2.0), 6.0) * run
	offset += Vector3(0.0, -jolt * SPRINT_JOLT.y, jolt * SPRINT_JOLT.z + sin(lag) * SPRINT_PUMP * run)
	rot.x -= jolt * SPRINT_JOLT_PITCH
	return [offset, rot]


func take_hit(hit: Hit) -> void:
	if _mercy > 0.0:
		return
	health.damage(hit.damage)
	if hit.damage > 0.0:
		hurt.emit(hit)
	var push := Vector3(hit.direction.x, 0.0, hit.direction.z)
	velocity += push * minf(hit.impulse, 10.0)


## True while the aim button is held and nothing stops it (knife slash, reload,
## weapon switch, mouse free, dead). Sprinting is off while aiming.
func is_aiming() -> bool:
	return primary_weapon != null and Input.is_action_pressed("aim") and _swing < 0.0 \
			and not is_reloading() and not is_switching() and not is_taking_pill() \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not health.is_dead


func is_alive() -> bool:
	return not health.is_dead


# --- Weapon switching ----------------------------------------------------

func is_switching() -> bool:
	return _switch_left > 0.0


## Makes weapons[index] the current gun: cancels a reload, drops the aim, keeps
## the old gun's ammo for later, and blocks firing for Config.weapon_switch_time
## while the old gun dips out and the new one rises in.
func switch_weapon(index: int) -> void:
	if index < 0 or index >= weapons.size() or weapons[index] == null or index == _current \
			or not carried.has(index) or health.is_dead:
		return
	cancel_reload()
	var old_view := _current_view()
	if old_view != null:
		old_view.on_trigger(false)
		old_view.on_holstered()
	_switch_from = _shown_weapon_index()
	_store_ammo()
	_current = index
	primary_weapon = weapons[index]
	ammo_in_magazine = _magazines[index]
	ammo_reserve = _reserves[index]
	_switch_left = Config.weapon_switch_time
	_recoil = 0.0
	_flash_time = 0.0
	var view := _current_view()
	if view != null:
		view.on_equipped()
	_emit_ammo()
	_emit_weapon_changed()


## Next (step = 1) or previous (step = -1) carried gun, wrapping around.
func cycle_weapon(step: int) -> void:
	var count := carried.size()
	if count < 2:
		return
	switch_weapon(carried[posmod(carried.find(_current) + step, count)])


## True if the player has this gun, in hand or in the Pack-a-Punch.
func carries(weapon: WeaponDef) -> bool:
	var index := weapons.find(weapon)
	return index >= 0 and (carried.has(index) or index == _away)


## Puts a gun in the player's hands with full ammo (the mystery box): into a
## free slot, or in place of the gun being held when every slot is full. The
## player switches to it.
func give_weapon(weapon: WeaponDef) -> void:
	var index := weapons.find(weapon)
	if index < 0 or health.is_dead:
		return
	_magazines[index] = weapon.magazine_size
	_reserves[index] = weapon.reserve_ammo
	if index < _views.size() and _views[index] != null:
		_views[index].on_ammo(weapon.magazine_size, weapon.magazine_size)
	if not carried.has(index):
		if carried.size() < maxi(Config.gun_slots, 1):
			carried.append(index)
		else:
			var slot := maxi(carried.find(_current), 0)
			_set_upgraded(carried[slot], false)   # the gun left behind loses its upgrade
			carried[slot] = index
	if index == _current:
		ammo_in_magazine = _magazines[index]
		ammo_reserve = _reserves[index]
		_emit_ammo()
		return
	switch_weapon(index)


# --- Pack-a-Punch --------------------------------------------------------

func is_upgraded(index: int) -> bool:
	return index >= 0 and weapons[index] != base_weapons[index]


## Hands the gun being held to the Pack-a-Punch. You're left with your other
## gun, or just the knife if you have none. Returns the gun, or null if this one
## can't be upgraded (or your hands are busy).
func hand_over_weapon() -> WeaponDef:
	if primary_weapon == null or primary_weapon.upgrade == null or _away >= 0 \
			or is_taking_pill() or is_switching() or health.is_dead:
		return null
	var weapon := primary_weapon
	var index := _current
	var slot := carried.find(index)
	if carried.size() > 1:
		switch_weapon(carried[posmod(slot + 1, carried.size())])
	else:
		_put_gun_down()
	_switch_left = Config.weapon_switch_time * 0.5   # gone from your hands at once: the machine shows it now
	carried.erase(index)
	_away = index
	return weapon


## Takes the upgraded gun out of the machine, loaded, and into your hands: in a
## free slot, or in place of the gun held if you picked up another meanwhile.
func take_back_weapon() -> void:
	if _away < 0 or health.is_dead:
		return
	var index := _away
	_away = -1
	_set_upgraded(index, true)
	give_weapon(weapons[index])


## The machine kept it: you left it there too long.
func lose_handed_over_weapon() -> void:
	_away = -1


func _set_upgraded(index: int, upgraded: bool) -> void:
	if index < 0 or is_upgraded(index) == upgraded:
		return
	weapons[index] = base_weapons[index].upgrade if upgraded else base_weapons[index]
	var view := _views[index]
	if view != null:
		view.weapon = weapons[index]
	PackCamo.apply(view if view != null else _pistol, upgraded)


## Nothing but the knife left: the gun dips out and none comes up.
func _put_gun_down() -> void:
	cancel_reload()
	var view := _current_view()
	if view != null:
		view.on_trigger(false)
		view.on_holstered()
	_store_ammo()
	_switch_from = _current
	_switch_left = Config.weapon_switch_time
	_current = -1
	primary_weapon = null
	ammo_in_magazine = 0
	ammo_reserve = 0
	_emit_ammo()
	_emit_weapon_changed()


## The gun in hand (its view model), or null. The flashlight hangs off its muzzle.
func current_view() -> GunView:
	return _current_view()


func _current_view() -> GunView:
	if _current < 0 or _current >= _views.size():
		return null
	return _views[_current]


## 0..1 through the current switch; 1 when not switching.
func _switch_progress() -> float:
	if not is_switching():
		return 1.0
	return clampf(1.0 - _switch_left / maxf(Config.weapon_switch_time, 0.001), 0.0, 1.0)


## Which gun is on screen: the old one for the first half of a switch.
func _shown_weapon_index() -> int:
	return _switch_from if _switch_progress() < 0.5 else _current


## How far the gun on screen is lowered by a switch: down, swap, back up.
## 0..1 how far the gun is tipped away for the knife slash. It goes quickly
## as the knife comes in (gone by the time the fist is on screen) and comes
## back as the knife leaves, fast at first and easing into place, so the two
## hand over without an empty frame or an overlap.
func _holster_amount() -> float:
	if _swing < 0.0:
		return 0.0
	var k := minf(_swing, 1.0)
	var away := smoothstep(0.0, 0.18, k)
	var back := 1.0 - pow(1.0 - clampf((k - 0.64) / 0.36, 0.0, 1.0), 3.0)
	return away * (1.0 - back)


func _switch_dip() -> float:
	var p := _switch_progress()
	if p >= 1.0:
		return 0.0
	if p < 0.5:
		return smoothstep(0.0, 0.5, p) * SWITCH_DIP
	return (1.0 - smoothstep(0.5, 1.0, p)) * SWITCH_DIP


func _store_ammo() -> void:
	if _current >= 0 and _current < _magazines.size():
		_magazines[_current] = ammo_in_magazine
		_reserves[_current] = ammo_reserve


func _emit_weapon_changed() -> void:
	Events.weapon_changed.emit(primary_weapon)


# --- Ammo ----------------------------------------------------------------

## Pistol reload: the left hand brings the new magazine up from below, pushes it
## into the grip, then drops back out of view. `reload` is 0..1, < 0 = none.
func _update_reload_hand(reload: float) -> void:
	if reload < 0.36 or reload > 0.86:
		_reload_hand.visible = false
		return
	var cam_t := camera.global_transform
	var up := (_magazine.get_parent() as Node3D).global_basis.y.normalized()   # the grip's axis
	var from := cam_t * RELOAD_HAND_FROM
	var under := _magazine.global_position - up * RELOAD_HAND_UNDER
	var hand := from.lerp(under, smoothstep(0.36, 0.46, reload))
	if reload > 0.72:
		hand = under.lerp(from, smoothstep(0.72, 0.86, reload))
	_reload_hand.visible = true
	_reload_hand.place(hand, _magazine.global_position + up * 0.05, cam_t * RELOAD_HAND_ELBOW)


func is_reloading() -> bool:
	return _reload_left >= 0.0


## Starts a reload if there's room in the magazine and spare ammo to fill it.
func start_reload() -> void:
	if primary_weapon == null or is_reloading() or ammo_reserve <= 0 \
			or ammo_in_magazine >= primary_weapon.magazine_size:
		return
	var duration := primary_weapon.reload_time
	if ammo_in_magazine == 0 and primary_weapon.empty_reload_time > 0.0:
		duration = primary_weapon.empty_reload_time
	duration *= perks.reload_scale()
	_reload_time = duration
	_reload_left = duration
	var view := _current_view()
	if view != null:
		view.on_reload_started(duration)
	_emit_ammo()


func cancel_reload() -> void:
	if is_reloading():
		_reload_left = -1.0
		var view := _current_view()
		if view != null:
			view.on_reload_cancelled()
		_emit_ammo()


## Tops the magazine up from the reserve (rounds left in the old magazine are kept).
func _finish_reload() -> void:
	_reload_left = -1.0
	var take := mini(primary_weapon.magazine_size - ammo_in_magazine, ammo_reserve)
	if primary_weapon.reload_per_round:
		take = mini(take, 1)
	ammo_in_magazine += take
	if not Config.unlimited_ammo:
		ammo_reserve -= take
	var view := _current_view()
	if view != null:
		view.on_reload_finished()
	_emit_ammo()
	if primary_weapon.reload_per_round:
		start_reload()   # next shell, until full (start_reload stops when it is)


## Every gun gets a full magazine and full reserve (game start, and each round
## if Config says so).
func refill_ammo() -> void:
	if is_reloading():
		_reload_left = -1.0
		var view := _current_view()
		if view != null:
			view.on_reload_cancelled()
	for i in weapons.size():
		var weapon := weapons[i]
		if weapon == null:
			continue
		_magazines[i] = weapon.magazine_size
		_reserves[i] = weapon.reserve_ammo
		if i < _views.size() and _views[i] != null:
			_views[i].on_ammo(weapon.magazine_size, weapon.magazine_size)
	if primary_weapon == null:
		return
	ammo_in_magazine = _magazines[_current]
	ammo_reserve = _reserves[_current]
	_emit_ammo.call_deferred()  # deferred so HUDs that load after the player hear it


## 0..1 through the current reload, or -1 when not reloading.
func _reload_progress() -> float:
	if not is_reloading() or primary_weapon == null:
		return -1.0
	return clampf(1.0 - _reload_left / maxf(_reload_time, 0.01), 0.0, 1.0)


func _emit_ammo() -> void:
	var view := _current_view()
	if view != null and primary_weapon != null:
		view.on_ammo(ammo_in_magazine, primary_weapon.magazine_size)
	Events.ammo_changed.emit(ammo_in_magazine, ammo_reserve, is_reloading())


func _on_round_started(_round_number: int, _zombie_count: int) -> void:
	if Config.refill_ammo_each_round:
		refill_ammo()


## Hip FOV vs current FOV, for mouse sensitivity while zoomed.
func _zoom_ratio() -> float:
	return tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(_base_fov) * 0.5)


func _on_died() -> void:
	var view := _current_view()
	if view != null:
		view.on_trigger(false)
	if _pill.cancel() and Points.find(get_tree()):
		Points.find(get_tree()).add(_pill_cost, &"perk_refund")
	var rebuy := perks.has(&"rebuy")
	perks.lose_all()
	if rebuy:
		_get_back_up()
		return
	Events.player_died.emit()
	set_physics_process(false)
	set_process_unhandled_input(false)
	if Net.is_online():
		_respawn_later()   # co-op: the game goes on; you're back after a wait
		return
	# Placeholder game over until the HUD in P6: restart after a moment.
	await get_tree().create_timer(2.0).timeout
	get_tree().reload_current_scene()


## Co-op: back on your feet at the player spawn after Config.net_respawn_time.
func _respawn_later() -> void:
	await get_tree().create_timer(Config.net_respawn_time).timeout
	if not is_inside_tree():
		return
	var spawn := get_tree().current_scene.get_node_or_null("PlayerSpawn") as Node3D
	if spawn:
		global_position = spawn.global_position
	velocity = Vector3.ZERO
	health.reset()
	set_physics_process(true)
	set_process_unhandled_input(true)


## Spread in degrees right now: hip or aimed, plus bloom from holding the trigger.
func _current_spread(weapon: WeaponDef) -> float:
	if weapon == null:
		return 0.0
	var spread := weapon.spread_degrees + weapon.bloom_spread_degrees * _bloom
	return spread * lerpf(1.0, weapon.ads_spread_multiplier, _ads)


## The pistol's right hand on its grip, and the knife held in a closed right fist
## (FPHands, coloured for the character being played). The knife's old box glove
## is hidden.
func _add_hands() -> void:
	var on_grip := FPHands.make("HandR")
	_pistol.add_child(on_grip)
	on_grip.transform = Transform3D(Basis().scaled(Vector3.ONE * PISTOL_HAND_SCALE), PISTOL_GRIP)
	for part in ["Fist", "KnucklePad", "Thumb", "Wrist", "Forearm"]:
		var n := _knife_pivot.get_node_or_null(part) as Node3D
		if n:
			n.visible = false
	var fist := FPHands.make("FistR")
	_knife_pivot.add_child(fist)
	# The handle runs forward (-Z) out of the thumb side; the forearm comes up from
	# below and a little behind (a hammer grip, wrist cocked).
	var mesh_frame := ViewHand._frame(Vector3(-0.17, -0.29, 0.94), Vector3.UP)
	fist.transform = Transform3D(ViewHand._frame(KNIFE_FOREARM, Vector3.FORWARD) * mesh_frame.inverse(),
			Vector3.ZERO).scaled_local(Vector3.ONE * 0.85)


# --- Perks -----------------------------------------------------------------

func is_taking_pill() -> bool:
	return _pill != null and _pill.is_active()


## Loaded Dice (Combat.apply_hit asks whoever made the hit).
func damage_scale() -> float:
	return perks.damage_scale()


## Takes this perk's pill: the gun goes away, a pill is shaken out of the
## bottle, and the perk starts when it's swallowed. `cost` is what was paid.
## Returns false if it can't be taken right now.
func take_pill(id: StringName, cost := 0) -> bool:
	if health.is_dead or is_taking_pill() or perks.has(id):
		return false
	cancel_reload()
	_pill_cost = cost
	_pill.start(id)
	return true


func _on_pill_swallowed(id: StringName) -> void:
	perks.gain(id)


## Rebuy: down where you fell for a moment (zombies lose interest), then back
## on your feet with full health, throwing back whatever is standing over you.
func _get_back_up() -> void:
	set_physics_process(false)
	set_process_unhandled_input(false)
	_down_goal = 1.0
	velocity = Vector3.ZERO
	var prompt := HudPrompt.create(self)
	var left := Config.perk_rebuy_time
	while left > 0.0:
		prompt.text = "Rebuy: back up in %d" % ceili(left)
		await get_tree().process_frame
		if not is_inside_tree():
			return   # the map was reloaded meanwhile
		left -= get_process_delta_time()
	prompt.get_parent().queue_free()
	_down_goal = 0.0
	_mercy = Config.perk_rebuy_mercy
	health.reset()
	for z: Node3D in get_tree().get_nodes_in_group("zombies"):
		var away := z.global_position - global_position
		if z is Zombie and (z as Zombie).is_alive() and away.length() < Config.perk_rebuy_push_radius:
			away.y = 0.0
			Combat.apply_hit(z, Hit.new(null, Hit.Kind.BLAST, 0.0, 10.0, z.global_position + Vector3.UP,
					away.normalized() if away.length() > 0.05 else Vector3.FORWARD))
	set_physics_process(true)
	set_process_unhandled_input(true)


## Sinks the view to the floor and back while Rebuy has you down.
func _update_down(delta: float) -> void:
	if _down_goal > 0.0:
		velocity = Vector3.ZERO
	_mercy = maxf(_mercy - delta, 0.0)
	_down = move_toward(_down, _down_goal, delta / 0.45)
	if _down > 0.0:
		var d := smoothstep(0.0, 1.0, _down)
		camera.position.y -= DOWN_DROP * d
		camera.rotation.z += DOWN_ROLL * d
