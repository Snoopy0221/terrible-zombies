extends GunView
## Meat Slinger viewmodel. Ports the approved Blender animation
## (Terrible Zombies Weapons/meat_slinger_anim.py, MeatSlinger_anim_roblox.md):
##   FIRE: hard kick back and up then a damped settle, the crank jolts a part-turn,
##     the top hopper meatball sinks into the grinder, the muzzle meatball shoots
##     out (a fresh one squeezes back in if there's ammo), sauce bursts from the muzzle.
##   RELOAD: the gun tilts toward the player and the missing meatballs drop into
##     the hopper one by one (fall, squash, bounce, settle), one crank turn per
##     ball and a small dip as each lands, then back to aim.
##   IDLE: gentle sway.
## The hopper always shows exactly as many meatballs as are in the magazine.
##
## Keyframes are in model units (Blender units) and degrees, axes already in
## Godot's (+X right, +Y up, -Z = muzzle). Whole-gun rows already include the
## pivot about the pistol grip; they're scaled by the glb root's scale into metres.

const MODEL_ROOT := "MeatSlinger"
const BALL_NAMES: Array[String] = ["HopperBall1", "HopperBall2", "HopperBall3", "HopperBall4"]
## Fallback if the glb root isn't found: model units -> metres.
const DEFAULT_MODEL_SCALE := 0.2
## Below this a part's scale counts as zero: hide it instead (no singular bases).
const MIN_PART_SCALE := 0.02
## How much of the fire kick and idle sway is left when fully aimed.
const AIMED_KICK := 0.5
const AIMED_SWAY := 0.3

# --- Fire (times in s on the Blender clock; the shot happens at FIRE_START) --
const FIRE_START := 0.167
const FIRE_END := 0.792
## [t, position offset, rotation offset (deg)] for the whole gun.
const FIRE_ROOT := [
	[0.167, Vector3.ZERO, Vector3.ZERO],
	[0.208, Vector3(-0.021, 0.103, 0.453), Vector3(9.0, 2.0, 2.7)],
	[0.292, Vector3(0.063, 0.151, 0.448), Vector3(14.0, -2.4, -3.5)],
	[0.417, Vector3(-0.019, 0.05, 0.14), Vector3(4.0, 0.6, 1.5)],
	[0.542, Vector3(0.006, -0.022, -0.049), Vector3(-1.5, 0.0, -0.6)],
	[0.667, Vector3(0.0, 0.003, 0.014), Vector3(0.4, 0.0, 0.0)],
	[0.792, Vector3.ZERO, Vector3.ZERO],
]
## [t, crank angle about X (deg)]: a jolt of two thirds of a turn with overshoot.
const FIRE_CRANK := [
	[0.167, 0.0],
	[0.25, -210.0],
	[0.333, -260.0],
	[0.458, -235.0],
	[0.583, -240.0],
]
## [t, position offset, scale] for the whole hopper pile: drops and jiggles.
const FIRE_PILE := [
	[0.167, Vector3.ZERO, Vector3.ONE],
	[0.292, Vector3(0.0, -0.09, 0.0), Vector3(1.1, 0.82, 1.1)],
	[0.417, Vector3(0.0, 0.025, 0.0), Vector3(0.95, 1.08, 0.95)],
	[0.542, Vector3(0.0, -0.01, 0.0), Vector3(1.02, 0.97, 1.02)],
	[0.667, Vector3.ZERO, Vector3.ONE],
]
## [t, position offset, scale] for the fired hopper ball: sinks into the grinder.
const FIRE_SINK := [
	[0.167, Vector3.ZERO, Vector3.ONE],
	[0.21, Vector3(0.0, -0.06, 0.0), Vector3(1.1, 0.85, 1.1)],
	[0.29, Vector3(0.0, -0.22, 0.0), Vector3(0.7, 0.9, 0.7)],
	[0.37, Vector3(0.0, -0.32, 0.0), Vector3.ZERO],
]
## [t, position offset, scale] for the muzzle meatball: gone on the shot, then
## a fresh one squeezes out (stretched), pops (squashed) and settles.
const FIRE_LOADED := [
	[0.167, Vector3(0.0, 0.0, 0.18), Vector3.ZERO],
	[0.333, Vector3(0.0, 0.0, 0.18), Vector3.ZERO],
	[0.458, Vector3(0.0, 0.0, 0.06), Vector3(0.75, 0.75, 1.35)],
	[0.583, Vector3(0.0, 0.0, -0.02), Vector3(1.12, 1.12, 0.9)],
	[0.708, Vector3.ZERO, Vector3(0.97, 0.97, 1.03)],
	[0.792, Vector3.ZERO, Vector3.ONE],
]
## The muzzle meatball waits here (hidden) while the magazine is empty.
const LOADED_HOLD := 0.333

# --- Reload (Blender: 6 frames tilt, 11 per ball, 12 back to aim, at 24 fps) --
const RELOAD_TILT_IN := 0.25
const RELOAD_PER_BALL := 0.458
const RELOAD_TILT_OUT := 0.5
## Tilt / ease-out as a fraction of the reload at most (short reloads).
const RELOAD_TILT_IN_FRACTION := 0.12
const RELOAD_TILT_OUT_FRACTION := 0.2
const RELOAD_TILT_POS := Vector3(-0.289, 0.231, 0.305)
const RELOAD_TILT_ROT := Vector3(11.6, 11.5, 16.0)
const RELOAD_LAND_POS := Vector3(-0.267, 0.17, 0.269)     # small dip as a ball lands
const RELOAD_LAND_ROT := Vector3(8.8, 10.4, 14.6)
const RELOAD_OVERSHOOT := [   # [fraction of the tilt-out, position, rotation]
	[5.0 / 12.0, Vector3(0.027, -0.05, -0.063), Vector3(-2.5, -0.9, -2.0)],
	[9.0 / 12.0, Vector3(-0.004, 0.01, 0.016), Vector3(0.6, 0.0, 0.4)],
]
## One ball's drop, as [fraction of the drop, position offset, scale].
const DROP := [
	[0.0, Vector3(0.0, 0.6, 0.0), Vector3.ONE],                          # in the hand, above the hopper
	[1.0 / 11.0, Vector3(0.0, 0.56, 0.0), Vector3(0.9, 1.1, 0.9)],
	[5.0 / 11.0, Vector3(0.0, 0.12, 0.0), Vector3(0.85, 1.3, 0.85)],   # falling, stretched
	[6.0 / 11.0, Vector3(0.0, -0.04, 0.0), Vector3(1.3, 0.65, 1.3)],   # impact squash
	[8.0 / 11.0, Vector3(0.0, 0.09, 0.0), Vector3(0.94, 1.1, 0.94)],   # bounce
	[10.0 / 11.0, Vector3(0.0, -0.01, 0.0), Vector3(1.06, 0.95, 1.06)],
	[1.0, Vector3.ZERO, Vector3.ONE],
]
const DROP_LAND := 6.0 / 11.0
## Left hand: brings each meatball in, lets go over the hopper, pulls back out.
## Times are fractions of one drop (negative = before the drop starts).
const HAND_LEAD := 0.35            ## hand reaches in with the ball over this much of a drop
const HAND_RELEASE := 1.0 / 11.0    ## lets go (the DROP key where the fall starts)
const HAND_EXIT_END := 0.42        ## back out of view (before the next ball comes in)
## Camera-space (metres): where the hand picks the ball up from, off the left edge.
const HAND_FROM := Vector3(-0.36, -0.04, -0.38)
const HAND_ABOVE := 0.045          ## metres the fist sits above the ball it holds
## Camera-space (metres): elbow off the left edge of the view; where the hand goes after.
const HAND_ELBOW := Vector3(-0.42, -0.3, -0.2)
const HAND_OUT := Vector3(-0.36, -0.12, -0.3)
const DROP_CRANK_START := 2.0 / 11.0     # crank: +40 deg here, full turn done at DROP_CRANK_END
const DROP_CRANK_END := 9.0 / 11.0
const DROP_CRANK_LEAD := -40.0
const LAND_WOBBLE_POS := Vector3(0.0, -0.03, 0.0)
const LAND_WOBBLE_SCALE := Vector3(1.06, 0.92, 1.06)

# --- Idle sway --------------------------------------------------------------
const IDLE_PERIOD := 2.4                 # seconds per sway cycle
const IDLE_POS := Vector3(0.008, 0.03, 0.0)
const IDLE_ROT := Vector3(1.2, 0.6, -0.8)
const IDLE_PILE_LAG := 0.012

# --- Muzzle sauce -----------------------------------------------------------
const SAUCE_COLOR := Color(0.34, 0.015, 0.006)
const SAUCE_DROPS := 24
const SAUCE_LIFETIME := 0.5
const SAUCE_DROP_RADIUS := 0.012
const SAUCE_SPEED_MIN := 2.0
const SAUCE_SPEED_MAX := 4.5
const SAUCE_SPREAD := 18.0
const RING_TIME := 0.2
const RING_INNER := 0.02
const RING_OUTER := 0.03
const RING_GROW := 3.0

var _unit := DEFAULT_MODEL_SCALE
var _crank: Node3D
var _pile: Node3D
var _loaded: Node3D
var _balls: Array[Node3D] = []
var _rest := {}               # Node3D -> [position, rotation, scale]
var _crank_angle := 0.0       # degrees, accumulates; wrapped
var _shown := 0               # balls in the hopper (= rounds in the magazine)

var _fire_t := -1.0           # fire clock (FIRE_START..FIRE_END), -1 = idle
var _sink_index := -1         # hopper ball currently sinking from the last shot
var _loaded_t := -1.0         # muzzle meatball clock (same timeline), -1 = at rest
var _loaded_hold := false     # magazine empty: keep the muzzle meatball hidden

var _reloading := false
var _reload_t := 0.0
var _reload_root: Array = []  # [t, pos, rot]
var _reload_crank: Array = [] # [t, deg]
var _reload_pile: Array = []  # [t, pos, scale]
var _drops: Array = []        # [ball index, start time, drop length]
var _reload_drops_end := 0.0

var _idle_t := 0.0
var _hand: ViewHand
var _sauce: CPUParticles3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _ring_t := -1.0


func _ready() -> void:
	var root := find_child(MODEL_ROOT, true, false) as Node3D
	if root != null and root.scale.x > 0.0:
		_unit = root.scale.x
	_crank = _part("Crank")
	_pile = _part("HopperMeat")
	_loaded = _part("LoadedMeat")
	for ball_name in BALL_NAMES:
		var ball := _part(ball_name)
		if ball != null:
			_balls.append(ball)
	if weapon != null:
		_shown = mini(weapon.magazine_size, _balls.size())
	else:
		_shown = _balls.size()
	_build_sauce()
	_hand = ViewHand.new()
	_hand.name = "LeftHand"
	_hand.visible = false
	add_child(_hand)


func _part(part_name: String) -> Node3D:
	var node := find_child(part_name, true, false) as Node3D
	if node == null:
		push_warning("MeatSlingerView: model has no node '%s'" % part_name)
		return null
	_rest[node] = [node.position, node.rotation, node.scale]
	return node


func _build_sauce() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SAUCE_COLOR
	mat.roughness = 0.15
	var drop := SphereMesh.new()
	drop.radius = SAUCE_DROP_RADIUS
	drop.height = SAUCE_DROP_RADIUS * 2.0
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = mat
	_sauce = CPUParticles3D.new()
	_sauce.emitting = false
	_sauce.one_shot = true
	_sauce.explosiveness = 0.9
	_sauce.local_coords = false
	_sauce.amount = SAUCE_DROPS
	_sauce.lifetime = SAUCE_LIFETIME
	_sauce.mesh = drop
	_sauce.direction = Vector3.FORWARD
	_sauce.spread = SAUCE_SPREAD
	_sauce.initial_velocity_min = SAUCE_SPEED_MIN
	_sauce.initial_velocity_max = SAUCE_SPEED_MAX
	_sauce.scale_amount_min = 0.5
	_sauce.scale_amount_max = 1.5
	add_child(_sauce)

	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = RING_INNER
	torus.outer_radius = RING_OUTER
	torus.rings = 16
	torus.ring_segments = 6
	_ring.mesh = torus
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = SAUCE_COLOR
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)


# --- Hooks ------------------------------------------------------------------

func on_equipped() -> void:
	_fire_t = -1.0
	_sink_index = -1
	_ring_t = -1.0
	_ring.visible = false


func on_holstered() -> void:
	_reloading = false


## Called before the player reports the new ammo count (on_ammo), so the top
## ball still counts as shown here.
func on_fire(_target_point: Vector3) -> void:
	_fire_t = FIRE_START
	_loaded_t = FIRE_START
	_sink_index = mini(_shown, _balls.size()) - 1
	var muzzle := get_muzzle()
	_sauce.global_transform = Transform3D(global_basis.orthonormalized(), muzzle.global_position)
	_sauce.restart()
	_sauce.emitting = true
	_ring_t = 0.0


func on_reload_started(duration: float) -> void:
	_reloading = true
	_reload_t = 0.0
	_build_reload(maxf(duration, 0.1))


func on_reload_cancelled() -> void:
	_reloading = false


func on_reload_finished() -> void:
	_reloading = false


func on_ammo(in_magazine: int, _magazine_size: int) -> void:
	_shown = clampi(in_magazine, 0, _balls.size())
	if in_magazine <= 0:
		_loaded_hold = true
		if _loaded_t < 0.0 or _loaded_t > LOADED_HOLD:
			_loaded_t = LOADED_HOLD
	else:
		_loaded_hold = false


# --- Reload timeline --------------------------------------------------------

## Lays out the reload: tilt in, the missing balls dropping one by one spread
## over the reload, then back to aim. Times are seconds from the reload start.
func _build_reload(duration: float) -> void:
	var missing: Array[int] = []
	for i in range(_shown, _balls.size()):
		missing.append(i)
	var t_in := minf(RELOAD_TILT_IN, duration * RELOAD_TILT_IN_FRACTION)
	var t_out := minf(RELOAD_TILT_OUT, duration * RELOAD_TILT_OUT_FRACTION)
	var slots := maxi(missing.size(), 1)
	var per := maxf(duration - t_in - t_out, 0.0) / float(slots)
	var drop_len := minf(per, RELOAD_PER_BALL)
	_reload_drops_end = t_in + per * float(slots)

	_reload_root = [[0.0, Vector3.ZERO, Vector3.ZERO], [t_in, RELOAD_TILT_POS, RELOAD_TILT_ROT]]
	_reload_crank = [[0.0, 0.0]]
	_reload_pile = [[0.0, Vector3.ZERO, Vector3.ONE]]
	_drops = []
	for n in slots:
		var start := t_in + per * float(n)
		var land := start + drop_len * DROP_LAND
		_reload_root.append([land, RELOAD_LAND_POS, RELOAD_LAND_ROT])
		_reload_root.append([land + drop_len * 3.0 / 11.0, RELOAD_TILT_POS, RELOAD_TILT_ROT])
		_reload_crank.append([start + drop_len * DROP_CRANK_START, -360.0 * n + DROP_CRANK_LEAD])
		_reload_crank.append([start + drop_len * DROP_CRANK_END, -360.0 * (n + 1)])
		if n < missing.size():
			_drops.append([missing[n], start, drop_len])
			_reload_pile.append([land, Vector3.ZERO, Vector3.ONE])
			_reload_pile.append([land + drop_len / 11.0, LAND_WOBBLE_POS, LAND_WOBBLE_SCALE])
			_reload_pile.append([land + drop_len * 4.0 / 11.0, Vector3.ZERO, Vector3.ONE])
	_reload_root.append([_reload_drops_end, RELOAD_TILT_POS, RELOAD_TILT_ROT])
	for key in RELOAD_OVERSHOOT:
		_reload_root.append([_reload_drops_end + t_out * float(key[0]), key[1], key[2]])
	_reload_root.append([duration, Vector3.ZERO, Vector3.ZERO])


# --- Animation --------------------------------------------------------------

func _animate(delta: float) -> void:
	var root_pos := Vector3.ZERO
	var root_rot := Vector3.ZERO
	var pile_pos := Vector3.ZERO
	var pile_scale := Vector3.ONE
	var crank_delta := 0.0

	# Idle sway (and the soft hopper pile lagging behind it).
	_idle_t = fmod(_idle_t + delta / IDLE_PERIOD, 1.0)
	var phase := _idle_t * TAU
	var sway := lerpf(1.0, AIMED_SWAY, clampf(aim, 0.0, 1.0))
	root_pos += Vector3(IDLE_POS.x * sin(phase), IDLE_POS.y * sin(phase), 0.0) * sway
	root_rot += Vector3(IDLE_ROT.x * sin(phase), IDLE_ROT.y * sin(phase * 0.5 + 0.4),
			IDLE_ROT.z * sin(phase + 1.3)) * sway
	var lag := -IDLE_PILE_LAG * sin(phase - 0.9)
	pile_pos.y += lag
	pile_scale.y += lag * 1.5

	# Fire.
	if _fire_t >= 0.0:
		var prev := _fire_t
		_fire_t = minf(_fire_t + delta, FIRE_END)
		var kick := lerpf(1.0, AIMED_KICK, clampf(aim, 0.0, 1.0))
		root_pos += _sample(FIRE_ROOT, _fire_t, 1) * kick
		root_rot += _sample(FIRE_ROOT, _fire_t, 2) * kick
		pile_pos += _sample(FIRE_PILE, _fire_t, 1)
		pile_scale *= _sample(FIRE_PILE, _fire_t, 2)
		crank_delta += float(_sample(FIRE_CRANK, _fire_t, 1)) - float(_sample(FIRE_CRANK, prev, 1))
		if _fire_t >= FIRE_END:
			_fire_t = -1.0
			_sink_index = -1

	# Reload.
	if _reloading:
		var prev_r := _reload_t
		_reload_t += delta
		root_pos += _sample(_reload_root, _reload_t, 1)
		root_rot += _sample(_reload_root, _reload_t, 2)
		pile_pos += _sample(_reload_pile, _reload_t, 1)
		pile_scale *= _sample(_reload_pile, _reload_t, 2)
		crank_delta += float(_sample(_reload_crank, _reload_t, 1)) \
				- float(_sample(_reload_crank, prev_r, 1))
		# A fresh muzzle meatball squeezes out once the hopper is full again.
		if _loaded_hold and _reload_t >= _reload_drops_end:
			_loaded_hold = false

	# Whole gun.
	pose_offset = root_pos * _unit
	pose_rotation = Vector3(deg_to_rad(root_rot.x), deg_to_rad(root_rot.y), deg_to_rad(root_rot.z))

	# Crank.
	if _crank != null:
		_crank_angle = fmod(_crank_angle + crank_delta, 360.0)
		var crank_rest: Vector3 = _rest[_crank][1]
		_crank.rotation = crank_rest + Vector3(deg_to_rad(_crank_angle), 0.0, 0.0)

	# Hopper pile.
	if _pile != null:
		_pose_part(_pile, pile_pos, pile_scale)

	# Hopper balls.
	for i in _balls.size():
		_pose_ball(i)

	# Muzzle meatball.
	if _loaded != null:
		if _loaded_t >= 0.0:
			_loaded_t += delta
			if _loaded_hold:
				_loaded_t = minf(_loaded_t, LOADED_HOLD)
			if _loaded_t >= FIRE_END:
				_loaded_t = -1.0
		if _loaded_t >= 0.0:
			_pose_part(_loaded, _sample(FIRE_LOADED, _loaded_t, 1), _sample(FIRE_LOADED, _loaded_t, 2))
		else:
			_pose_part(_loaded, Vector3.ZERO, Vector3.ONE)

	# Muzzle sauce ring: follows the muzzle, swells and fades.
	if _ring_t >= 0.0:
		_ring_t += delta
		var k := clampf(_ring_t / RING_TIME, 0.0, 1.0)
		var muzzle := get_muzzle()
		_ring.visible = k < 1.0
		_ring.global_transform = Transform3D(
				global_basis.orthonormalized() * Basis(Vector3.RIGHT, PI * 0.5),
				muzzle.global_position)
		_ring.scale = Vector3.ONE * lerpf(1.0, RING_GROW, ease(k, 0.5))
		_ring_mat.albedo_color.a = 1.0 - k
		if k >= 1.0:
			_ring_t = -1.0


func _pose_ball(i: int) -> void:
	var ball := _balls[i]
	# Dropping in during a reload?
	if _reloading:
		for drop in _drops:
			if int(drop[0]) != i:
				continue
			var u := (_reload_t - float(drop[1])) / maxf(float(drop[2]), 0.001)
			if u >= -HAND_LEAD and u < 0.0:
				var k := smoothstep(-HAND_LEAD, 0.0, u)
				var rest: Array = _rest[ball]
				var over: Vector3 = rest[0] + _sample(DROP, 0.0, 1)
				var cam := get_parent() as Node3D
				var from := over
				if cam != null:
					from = ball.get_parent().to_local(cam.global_transform * HAND_FROM)
				ball.position = from.lerp(over, k)
				ball.scale = rest[2]
				ball.visible = true
				return
			if u >= 0.0:
				var k := minf(u, 1.0)
				_pose_part(ball, _sample(DROP, k, 1), _sample(DROP, k, 2))
				return
	# Sinking after a shot?
	if i == _sink_index and _fire_t >= 0.0:
		_pose_part(ball, _sample(FIRE_SINK, _fire_t, 1), _sample(FIRE_SINK, _fire_t, 2))
		return
	if i < _shown:
		_pose_part(ball, Vector3.ZERO, Vector3.ONE)
	else:
		ball.visible = false


## Places a part at its rest pose plus an offset (model units) and a scale factor.
func _pose_part(node: Node3D, offset: Vector3, scale_factor: Vector3) -> void:
	var rest: Array = _rest[node]
	var rest_pos: Vector3 = rest[0]
	var rest_scale: Vector3 = rest[2]
	node.position = rest_pos + offset
	if scale_factor.x < MIN_PART_SCALE or scale_factor.y < MIN_PART_SCALE \
			or scale_factor.z < MIN_PART_SCALE:
		node.visible = false
		node.scale = rest_scale
	else:
		node.visible = true
		node.scale = rest_scale * scale_factor


## Samples a keyframe track: keys = [[t, value1, value2, ...], ...] sorted by t.
## Returns keys[..][field] eased between neighbouring keys, held at the ends.
static func _sample(keys: Array, t: float, field: int) -> Variant:
	var first: Array = keys[0]
	if t <= float(first[0]):
		return first[field]
	for i in range(1, keys.size()):
		var b: Array = keys[i]
		if t <= float(b[0]):
			var a: Array = keys[i - 1]
			var span := float(b[0]) - float(a[0])
			var w := 1.0 if span <= 0.0 else (t - float(a[0])) / span
			return lerp(a[field], b[field], smoothstep(0.0, 1.0, w))
	var last: Array = keys[keys.size() - 1]
	return last[field]


func _process(delta: float) -> void:
	super(delta)
	_update_hand()


# ---------------------------------------------------------------- left hand
## During a reload the left hand carries each meatball in from the upper left,
## lets go over the hopper so it drops in, and pulls back out for the next one.
func _update_hand() -> void:
	if _hand == null:
		return
	var cam := get_parent() as Node3D
	var active: Array = []
	var u := 0.0
	if _reloading and cam != null:
		for drop in _drops:
			u = (_reload_t - float(drop[1])) / maxf(float(drop[2]), 0.001)
			if u >= -HAND_LEAD and u < HAND_EXIT_END:
				active = drop
				break
	if active.is_empty():
		_hand.visible = false
		return
	var ball := _balls[int(active[0])]
	var cam_t := cam.global_transform
	var up := cam_t.basis.y
	var grip: Vector3
	var hand: Vector3
	if u < HAND_RELEASE:
		grip = ball.global_position
		hand = grip + up * HAND_ABOVE
	else:
		var rest: Vector3 = _rest[ball][0]
		var release_offset: Vector3 = _sample(DROP, HAND_RELEASE, 1)
		grip = ball.get_parent().to_global(rest + release_offset)
		var held := cam_t.affine_inverse() * (grip + up * HAND_ABOVE)
		hand = cam_t * held.lerp(HAND_OUT, smoothstep(HAND_RELEASE, HAND_EXIT_END, u))
	_hand.visible = true
	_hand.place(hand, grip, cam_t * HAND_ELBOW)
