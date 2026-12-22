class_name SlotMachine
extends StaticBody3D
## A slot machine that can hit the jackpot: bells, flashing lights, spinning
## reels and coins pouring out. While it rings it's in the group "zombie_lure",
## and zombies in earshot go for it instead of the player (Zombie._find_lure).
##
## Jackpots (scripts/props/jackpots.gd) decides when: a player pays to rig one.
## Only the few it picked for this game can be, from those with `slots_room`; they
## have a JACKPOT sign on top, lit while one is to be had. The first machine in a
## scene adds that node.
## A machine lying on its side is broken and never rings.
##
## Anything else that should draw zombies can do the same: join "zombie_lure"
## and have lure_point() and lure_radius().

const GROUP := "slot_machine"
const LURE_GROUP := "zombie_lure"
const SOUND := "res://assets/audio/jackpot.wav"   # loaded on use: scripts still work before its first import
const SOUND_NEAR := 3.0        ## metres: full volume here, fading from here on
const SOUND_RANGE := 90.0      ## metres: silent past this
const SOUND_PANNING := 1.6     ## how far it leans to one ear (1 = Godot's usual)
## Walls between the listener and the machine muffle it: the highs go (a low-pass
## on its own audio bus), which also makes it quieter. Lines are cast above head height,
## so machines, tables and people don't count, and an open doorway lets it through.
const BUS := &"Jackpot"
const WALL_CUTOFF := 900.0     ## Hz left when fully behind a wall
const OPEN_CUTOFF := 20000.0
const WALL_LAYER := 1          ## the "world" physics layer
const EAR_RAISE := 0.8         ## metres above the camera the lines start
const SOURCE_HEIGHT := 2.4     ## metres above the machine's foot they end
const EAR_SPREAD := [0.0, -0.7, 0.7, -1.4, 1.4]   ## sideways starts: a doorway opens up gradually
const MUFFLE_EVERY := 0.1      ## seconds between looks
const MUFFLE_SPEED := 5.0      ## how fast the sound follows, per second
const FRONT := 0.75            ## metres from the machine's middle to where zombies gather (local +Z)
const WIND_DOWN := 1.6         ## last seconds: the bells slow and sag, the lights die
const FLASH_RATE := 7.0        ## light flashes a second
const REEL_SPEED := 2.3        ## reel strips a second
const LIGHT_ENERGY := 1.8
const LIT := ["slot_sign", "slot_buttons", "slot_reel_glass"]   ## materials that flash

const SIGN_HEIGHT := 1.72      ## metres: the foot of the JACKPOT sign

@export var slots_room := false   ## one of those Jackpots can pick (the map builder sets it)

var sells_jackpots := false       ## picked for this game
var _sign: Node3D

var _sign_face: StandardMaterial3D
var _sign_text: Label3D
var _sign_lit := true
var _left := 0.0               # seconds of jackpot to go
var _t := 0.0
var _rest_until := 0.0         # ms: can't be rigged again before this
var _muffle := 0.0             # 0 = open air, 1 = fully behind a wall
var _muffle_goal := 0.0
var _muffle_t := 0.0
var _light: OmniLight3D
var _sound: AudioStreamPlayer3D
var _coins: CPUParticles3D
var _mesh: MeshInstance3D
var _mats := {}                # surface -> this machine's own copy of a LIT material
var _base_energy := {}         # surface -> its normal glow


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	add_to_group(GROUP)
	Jackpots.ensure(self)


## Picked to sell jackpots this game, or not: puts up the sign or takes it down.
func set_sells_jackpots(on: bool) -> void:
	if on == sells_jackpots:
		return
	sells_jackpots = on
	if on:
		_build_sign()
	else:
		_sign.queue_free()
		_sign = null
		_sign_face = null
		_sign_text = null


## The sign on a machine that sells jackpots: red in a gold frame.
func _build_sign() -> void:
	_sign = Node3D.new()
	add_child(_sign)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.85, 0.65, 0.28)
	gold.roughness = 0.3
	_sign_face = StandardMaterial3D.new()
	_sign_face.albedo_color = Color(0.45, 0.03, 0.05)
	_sign_face.emission_enabled = true
	_sign_face.emission = Color(1.0, 0.1, 0.12)
	for part: Array in [[Vector3(0.62, 0.24, 0.1), 0.0, gold], [Vector3(0.57, 0.19, 0.012), 0.052, _sign_face]]:
		var box := BoxMesh.new()
		box.size = part[0]
		box.material = part[2]
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.position = Vector3(0.0, SIGN_HEIGHT + 0.12, part[1])
		_sign.add_child(mi)
	_sign_text = Label3D.new()
	_sign_text.text = "JACKPOT"
	_sign_text.font_size = 64
	_sign_text.pixel_size = 0.0019
	_sign_text.outline_size = 0
	_sign_text.double_sided = false
	_sign_text.position = Vector3(0.0, SIGN_HEIGHT + 0.12, 0.062)
	_sign.add_child(_sign_text)
	_sign_lit = false
	light_sign(true)


func light_sign(on: bool) -> void:
	if on == _sign_lit or _sign_face == null:
		return
	_sign_lit = on
	_sign_face.emission_energy_multiplier = 0.9 if on else 0.0
	_sign_text.modulate = Color(1.0, 0.88, 0.5) if on else Color(0.2, 0.15, 0.1)


func is_ringing() -> bool:
	return _left > 0.0


func is_upright() -> bool:
	return global_transform.basis.y.normalized().dot(Vector3.UP) > 0.9


## Upright, quiet and rested since its last jackpot.
func is_ready_to_ring() -> bool:
	return is_upright() and not is_ringing() and Time.get_ticks_msec() >= _rest_until


## Where zombies head for: the floor in front of the machine.
func lure_point() -> Vector3:
	return global_position + global_transform.basis.z.normalized() * FRONT


func lure_radius() -> float:
	return Config.slot_bait_radius


func ring(seconds: float) -> void:
	_build_effects()
	_left = seconds
	_t = 0.0
	add_to_group(LURE_GROUP)
	_sound.pitch_scale = 1.0
	_muffle_goal = _wall_share()
	_muffle = _muffle_goal
	_muffle_t = 0.0
	_apply_muffle()
	_sound.play()
	_coins.emitting = true
	set_process(true)
	set_physics_process(true)


func stop() -> void:
	_left = 0.0
	remove_from_group(LURE_GROUP)
	_rest_until = Time.get_ticks_msec() + Config.slot_bait_rest_time * 1000.0
	set_process(false)
	set_physics_process(false)
	for node: Node in [_light, _sound, _coins]:
		if node:
			node.queue_free()
	_light = null
	_sound = null
	_coins = null
	for i: int in _mats:
		_mesh.set_surface_override_material(i, null)
	_mats.clear()


func _process(delta: float) -> void:
	_t += delta
	_left -= delta
	if _left <= 0.0:
		stop()
		return
	var power := clampf(_left / WIND_DOWN, 0.0, 1.0)
	var flash := 0.5 + 0.5 * sin(_t * TAU * FLASH_RATE * lerpf(0.4, 1.0, power))
	_light.light_energy = LIGHT_ENERGY * power * lerpf(0.35, 1.0, flash)
	_light.light_color = Color(1.0, 0.72, 0.25).lerp(Color(1.0, 0.15, 0.2), 0.5 + 0.5 * sin(_t * 5.0))
	_sound.pitch_scale = lerpf(0.45, 1.0, power)
	_coins.emitting = power >= 1.0
	for i: int in _mats:
		var mat: StandardMaterial3D = _mats[i]
		mat.emission_energy_multiplier = float(_base_energy[i]) * lerpf(1.0, 1.0 + 4.0 * flash, power)
		if mat.resource_name == "slot_reel_glass":
			mat.uv1_offset.y = fposmod(mat.uv1_offset.y + REEL_SPEED * power * delta, 1.0)


func _physics_process(delta: float) -> void:
	_muffle_t -= delta
	if _muffle_t <= 0.0:
		_muffle_t = MUFFLE_EVERY
		_muffle_goal = _wall_share()
	_muffle = lerpf(_muffle, _muffle_goal, 1.0 - exp(-MUFFLE_SPEED * delta))
	_apply_muffle()


## How much of the way to the listener (the camera) is walled off, 0..1.
func _wall_share() -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var space := get_world_3d().direct_space_state
	var ear := camera.global_position + Vector3.UP * EAR_RAISE
	var source := lure_point() + Vector3.UP * SOURCE_HEIGHT
	var side := (source - ear).cross(Vector3.UP).normalized()
	var cast := 0
	var blocked := 0
	for offset: float in EAR_SPREAD:
		var from := ear + side * offset
		if offset != 0.0 and _wall_between(space, ear, from):
			continue   # that start is on the other side of a wall beside the listener
		cast += 1
		if _wall_between(space, from, source):
			blocked += 1
	return float(blocked) / cast


func _wall_between(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WALL_LAYER)).is_empty()


func _apply_muffle() -> void:
	var low_pass: AudioEffectLowPassFilter = AudioServer.get_bus_effect(_bus(), 0)
	low_pass.cutoff_hz = OPEN_CUTOFF * pow(WALL_CUTOFF / OPEN_CUTOFF, _muffle)   # even steps to the ear


## The jackpot's audio bus, made the first time. One machine rings at a time
## (Jackpots), so they share it.
static func _bus() -> int:
	var i := AudioServer.get_bus_index(BUS)
	if i < 0:
		i = AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, &"Master")
		AudioServer.add_bus_effect(i, AudioEffectLowPassFilter.new())
	return i


## Made when it first rings, freed after: there are over a hundred machines.
func _build_effects() -> void:
	if _light:
		return
	_light = OmniLight3D.new()
	_light.omni_range = 7.0
	_light.position = Vector3(0.0, 1.75, 0.42)   # by the sign, so a crowd in front is lit from behind
	_light.shadow_enabled = true
	add_child(_light)

	_bus()   # it has to exist before the player is pointed at it
	_sound = AudioStreamPlayer3D.new()
	var loop: AudioStreamWAV = load(SOUND).duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	_sound.stream = loop
	# Heard from the machine: full volume only right at it, half as loud each time
	# the distance doubles, gone at SOUND_RANGE, and clearly on its own side.
	_sound.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_sound.bus = BUS
	_sound.unit_size = SOUND_NEAR
	_sound.max_distance = SOUND_RANGE
	_sound.panning_strength = SOUND_PANNING
	_sound.position = Vector3(0.0, 1.4, 0.3)
	add_child(_sound)

	_coins = CPUParticles3D.new()
	var coin := CylinderMesh.new()
	coin.top_radius = 0.022
	coin.bottom_radius = 0.022
	coin.height = 0.006
	coin.radial_segments = 10
	coin.rings = 0
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.7, 0.25)
	gold.metallic = 0.5
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = Color(0.9, 0.55, 0.12)
	gold.emission_energy_multiplier = 0.6   # they catch the light even in the dark
	coin.material = gold
	_coins.mesh = coin
	_coins.amount = 70
	_coins.lifetime = 0.6
	_coins.position = Vector3(0.0, 0.55, 0.38)
	_coins.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_coins.emission_box_extents = Vector3(0.16, 0.02, 0.02)
	_coins.direction = Vector3(0.0, 1.0, 1.0)
	_coins.spread = 28.0
	_coins.initial_velocity_min = 1.0
	_coins.initial_velocity_max = 2.4
	_coins.angle_min = -180.0
	_coins.angle_max = 180.0
	_coins.angular_velocity_min = -700.0
	_coins.angular_velocity_max = 700.0
	_coins.particle_flag_rotate_y = true
	add_child(_coins)

	_mesh = find_children("*", "MeshInstance3D", true, false).front()
	for i in _mesh.mesh.get_surface_count():
		var mat := _mesh.mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or not LIT.has(mat.resource_name):
			continue
		var own: StandardMaterial3D = mat.duplicate()
		_mats[i] = own
		_base_energy[i] = own.emission_energy_multiplier
		_mesh.set_surface_override_material(i, own)
