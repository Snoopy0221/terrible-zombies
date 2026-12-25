class_name Zombie
extends Node3D
## One zombie. Its body is an active ragdoll (ZombieBody, built on
## addons/active_ragdoll) wearing the zombie's rigged model: 16 physical parts
## that balance, step, flinch, stumble, fall and get back up under their own
## muscle power. Nothing is animated; the physics is the animation.
##
## The game's rules stay as they were: six hit regions (head, torso, arms,
## legs) each with their own HP, scaled by the round. Head or torso at 0 kills
## it, an arm at 0 comes off, a leg at 0 stops working (both = it crawls).
## Knockdowns still come from impulse summed over a short window, not damage.
##
## This node is a handle: every physics frame it moves to the floor under the
## pelvis and turns to face where the body faces, so position, distance checks
## and the nav agent all work as before. Moving it by hand (spawning, dev tools)
## carries the whole body along.

enum State { IDLE, CHASE, ATTACK, STAGGERED, DOWN, GETTING_UP, DEAD, CLIMB }

const ATTACK_WINDUP := 0.65   ## seconds the arms are up before a swipe lands (the player is warned meanwhile)
## Looks without a model of their own wear this one (the body is fitted to a rig).
const FALLBACK_MODEL := "res://assets/models/zombies/office_worker.glb"
const STAGGER_TIME := 0.4
const CRAWL_SPEED_FACTOR := 0.35
const LIMP_SPEED_FACTOR := 0.5     ## one broken leg
## Steering. The navmesh path is followed toward a point this far ahead along
## it, so turns are rounded instead of zig-zagging corner to corner.
const PATH_LOOKAHEAD := 1.2
## Zombies closer than this ease apart so a crowd files through a doorway
## instead of jamming in it.
const SEPARATION_RADIUS := 0.9
const SEPARATION_WEIGHT := 0.8
## Stuck: less than STUCK_DISTANCE of progress in STUCK_TIME while chasing.
## It backs off at an angle for UNSTICK_TIME (arm free of the door frame),
## then asks for a fresh path.
const STUCK_TIME := 1.2
const STUCK_DISTANCE := 0.35
const UNSTICK_TIME := 0.7
## A new path is only asked for once the goal has moved this share of the way
## there (or REPATH_MIN metres), or the path is REPATH_MAX seconds old.
const REPATH_SHARE := 0.08
const REPATH_MIN := 0.3
const REPATH_MAX := 1.0
## Paths looked up in one physics frame, for all zombies together: each takes about
## 0.3 ms, and a crowd wants them all at once. The rest wait in line and walk on
## along the one they have. (Fewer than this and a crowd visibly weaves.)
const PATHS_PER_TICK := 3
## Only this many zombies, the nearest in view, get a full update every physics
## frame. The next ones get every second one, those behind them (or past MIDDLE)
## every third, and those out of view every fourth (third close by);
## they coast in between (ZombieBody._coast).
## Hits, falls and attacks always get them all.
const FULL_DETAIL := 8
const NEXT_DETAIL := 20
const DETAIL_EVERY := 10     ## physics frames between looks at who's nearest
const MIDDLE := 14.0         ## m
const CLOSE := 5.0           ## m
const FAR := 18.0            ## m: out of view and past this, the skin (only its shadow could show) moves less often
const FINGERS := 7.0         ## m: past this the fingers' twitching is only shown in coarser steps
const VIEW_BOX := AABB(Vector3(-1.6, -1.0, -1.6), Vector3(3.2, 3.6, 3.2))   ## round the node: covers it lying down

## Corpses lying around across all zombies (budget: Config.max_simultaneous_ragdolls;
## the oldest corpse goes first). Shown in the dev overlay.
static var active_ragdolls := 0
static var _corpses: Array[Zombie] = []

@export var def: ZombieDef
## Leave empty to pick one of def.looks at random when the zombie spawns.
@export var look: ZombieLook

## Per-round scaling, set by RoundManager through setup_for_round() before the
## zombie enters the tree. 1.0 = the archetype as written in its ZombieDef.
var health_multiplier := 1.0
var speed_multiplier := 1.0
var speed_tier: RoundCurves.Speed = RoundCurves.Speed.WALK
## Chase speed in m/s: def.move_speed * speed_multiplier, worked out in _ready().
var move_speed := 0.0

var state: State = State.IDLE
var body: ZombieBody

var _rig: ZombieRig
var _region_hp := {}       # Hit.Region -> float
var _lost := {}            # arms that have come off
var _broken_arms := {}     # arms at 0 HP: they hang limp until shot off
var _region_max := {}      # Hit.Region -> starting HP
var _arm_damage := {}      # Hit.Region -> damage taken by that arm in all
var _broken_legs := {}     # legs at 0 HP
var _impulses := []        # Vector2(time, impulse) inside the knockdown window
var _player: Node3D
var _retarget_at := 0.0
const RETARGET_TIME := 0.5   ## seconds between looks for the nearest player
var _lure: Node3D          # a ringing slot machine it's going for (group "zombie_lure")
var _lure_check_at := 0.0
var _deaf_until := 0.0     # shot: no lure before this
var _clock := 0.0
var _timer := 0.0          # time spent in the current state
var _repath_timer := 0.0
var _path_goal := Vector3(INF, INF, INF)   # where the current path leads
var _path_at := -INF                       # when it was asked for (_clock)
var _view: VisibleOnScreenNotifier3D
var _skin_every := 1                       # drawn frames between skin updates
var _frame := 0
# Every living zombie's position this physics frame, for keeping apart.
static var _crowd_frame := -1
static var _crowd := PackedVector3Array()
static var _detail_frame := -DETAIL_EVERY
static var _path_line: Array[Zombie] = []   # waiting for a path, first come first served
static var _path_frame := -1
static var _turns := 0
var _in_path_line := false
var _turn := 0              # which frames its full updates fall on: spread evenly over the crowd
var _every := 1             # physics frames per full update
var _owed := 0.0            # seconds coasted since the last one
var _skin_due := true       # a physics frame has moved it since the skin was last placed
var _stuck_timer := 0.0
var _stuck_from := Vector3.ZERO
var _unstick_timer := 0.0
var _unstick_dir := Vector3.ZERO
var _attack_done := false
var _last_impulse := 0.0
var _synced := Transform3D()   # where this node was put last frame (to spot outside moves)

@onready var _agent: NavigationAgent3D = $NavigationAgent3D


func _ready() -> void:
	if def == null:
		def = load("res://resources/zombies/shambler.tres")
	if look == null:
		look = _pick_look()
	add_to_group("zombies")
	_ensure_blood()
	move_speed = def.move_speed * speed_multiplier * Config.game_pace
	for region in Hit.Region.values():
		_region_hp[region] = def.base_health * health_multiplier \
				* float(Config.region_hp_fraction[region])
		_region_max[region] = _region_hp[region]

	_rig = ZombieRig.new(look.model if look.model else load(FALLBACK_MODEL), self)
	body = ZombieBody.new()
	body.name = "Body"
	body.rig = _rig
	body.look = look
	body.mass_multiplier = def.mass_multiplier
	body.owner_zombie = self
	body.strength = Config.zombie_strength
	body.walk_speed = move_speed
	# Crawling is hand over hand whatever the zombie's run: kept to the old
	# crawl speeds (0.45-1.1 m/s) now that walkers move at the player's walk.
	body.crawl_speed = clampf(move_speed * CRAWL_SPEED_FACTOR * 0.4, 0.45, 1.1)
	add_child(body)
	body.fell.connect(_on_body_fell)
	body.got_up.connect(_on_body_got_up)
	_synced = global_transform
	_view = VisibleOnScreenNotifier3D.new()
	_view.aabb = VIEW_BOX
	add_child(_view)
	_view.screen_entered.connect(_on_seen)
	_frame = randi() % 12   # they don't all skip the same frame
	_turns += 1
	_turn = _turns


## Round scaling: call before adding the zombie to the scene.
func setup_for_round(p_health_multiplier: float, p_speed_multiplier: float,
		p_tier: RoundCurves.Speed = RoundCurves.Speed.WALK) -> void:
	health_multiplier = p_health_multiplier
	speed_multiplier = p_speed_multiplier
	speed_tier = p_tier


func _exit_tree() -> void:
	_path_line.erase(self)
	if _corpses.has(self):
		_corpses.erase(self)
		active_ragdolls = _corpses.size()


# --- Damage --------------------------------------------------------------

func take_hit(hit: Hit) -> void:
	var region := hit.region
	if _lost.has(region):
		region = Hit.Region.TORSO
	var part := body.part_for(region, hit.point)
	var launch := hit.kind == Hit.Kind.BLAST and hit.impulse >= Config.blast_launch_threshold
	if state == State.DEAD:
		if launch:
			body.blast(part, hit)
		else:
			body.push(part, hit.impulse_vector() * Config.ragdoll_impulse_scale, hit.point)
		return
	if state == State.IDLE:
		_set_state(State.CHASE)
	_deaf_until = _clock + Config.slot_bait_deaf_time   # being shot beats any noise
	_lure = null

	body.on_hit(part, hit)
	var down := state == State.DOWN
	if launch:
		body.blast(part, hit)   # the whole body is thrown, limp, and lands where it lands
		body.knock_down(Config.ragdoll_min_time)
	else:
		var impulse_scale := Config.ragdoll_impulse_scale if down else Config.standing_hit_impulse_scale
		body.push(part, hit.impulse_vector() * impulse_scale, hit.point)

	_region_hp[region] = float(_region_hp[region]) - hit.damage
	if float(_region_hp[region]) <= 0.0:
		match region:
			Hit.Region.HEAD, Hit.Region.TORSO:
				_die(hit)
				return
			Hit.Region.ARM_L, Hit.Region.ARM_R:
				_break_arm(region)
			Hit.Region.LEG_L, Hit.Region.LEG_R:
				_break_leg(region)
	# An arm only comes off once it has taken several times its HP in all.
	if region in [Hit.Region.ARM_L, Hit.Region.ARM_R]:
		_arm_damage[region] = float(_arm_damage.get(region, 0.0)) + hit.damage
		if float(_arm_damage[region]) >= float(_region_max[region]) * Config.limb_sever_multiplier:
			_lose_arm(region, hit)

	if down:
		_timer = 0.0  # being hit while down keeps it down
		body.knock_down(Config.ragdoll_min_time)
		return

	_impulses.append(Vector2(_clock, hit.impulse))
	_impulses = _impulses.filter(func(e: Vector2) -> bool: return _clock - e.x <= Config.knockdown_window)
	var total := 0.0
	for e: Vector2 in _impulses:
		total += e.y
	_last_impulse = total

	var leg_hit := region in [Hit.Region.LEG_L, Hit.Region.LEG_R]
	if total >= Config.knockdown_threshold * def.mass_multiplier and not (leg_hit and hit.impulse < Config.knockdown_threshold):
		_knock_down()   # leg shots instead buckle it and drop it to its knees (ZombieBody)
	elif hit.impulse >= Config.stagger_threshold * def.mass_multiplier:
		_stagger()


func is_alive() -> bool:
	return state != State.DEAD


## HP left in a body region (its own pool: Config.region_hp_fraction).
func health_left(region: Hit.Region) -> float:
	return float(_region_hp.get(region, 0.0))


## A region's full HP for this zombie (its round's health).
func health_max(region: Hit.Region) -> float:
	return float(_region_max.get(region, 0.0))


func _knock_down() -> void:
	_impulses.clear()
	body.knock_down(Config.ragdoll_min_time)
	# The body notices on its next physics frame and emits fell -> DOWN.


func _stagger() -> void:
	if state not in [State.IDLE, State.CHASE, State.ATTACK, State.STAGGERED]:
		return
	_set_state(State.STAGGERED)


func _die(hit: Hit) -> void:
	_set_state(State.DEAD)
	body.kill()
	Events.zombie_killed.emit(self, hit)
	_corpses.append(self)
	while _corpses.size() > Config.max_simultaneous_ragdolls:
		_corpses[0]._despawn()
	active_ragdolls = _corpses.size()


## An arm at 0 HP: it drops and hangs limp, and the zombie hits weaker.
func _break_arm(region: Hit.Region) -> void:
	if _broken_arms.has(region):
		return
	_broken_arms[region] = true
	body.break_arm(region)


func _lose_arm(region: Hit.Region, _hit: Hit) -> void:
	if _lost.has(region):
		return
	_lost[region] = true
	_break_arm(region)
	var parts := body.sever_arm(region)
	if parts.is_empty():
		return
	var limb := _rig.sever(parts) if _rig else {}
	get_tree().create_timer(Config.debris_lifetime).timeout.connect(_drop_limb.bind(limb, parts))
	Events.limb_lost.emit(self, region)


## A severed arm has lain around for Config.debris_lifetime: clear it away.
func _drop_limb(limb: Dictionary, parts: Array) -> void:
	if _rig and not limb.is_empty():
		_rig.remove_limb(limb)
	body.discard(parts)


func _break_leg(region: Hit.Region) -> void:
	if _broken_legs.has(region):
		return
	_broken_legs[region] = true
	body.break_leg(region)   # it can't stand on it: down it goes, then it crawls


func _despawn() -> void:
	# P4 replaces this with returning the zombie to a pool.
	if _corpses.has(self):
		_corpses.erase(self)
		active_ragdolls = _corpses.size()
	queue_free()


# --- Update --------------------------------------------------------------

func _physics_process(tick: float) -> void:
	_clock += tick
	_timer += tick
	var frame := Engine.get_physics_frames()
	if absi(frame - _detail_frame) >= DETAIL_EVERY:
		_share_detail(get_tree())
	if frame != _path_frame:
		_path_frame = frame
		_look_up_paths()
	_follow_outside_moves()
	body.coast = _every > 1 and state == State.CHASE and (frame + _turn) % _every != 0 and body.can_coast()
	if body.coast:
		_owed += tick
		if _rig and _skin_every == 1:
			_rig.capture(body.bodies)
			_skin_due = true
		return
	var delta := tick + _owed   # for what it counts down itself: _clock and _timer are up to date
	_owed = 0.0
	body.travel_dir = Vector3.ZERO
	match state:
		State.DEAD:
			if _timer >= Config.corpse_time:
				_despawn()
		State.DOWN:
			# Like the old ragdoll: stay down a moment, then get up once settled.
			if _timer >= Config.ragdoll_min_time and body.is_lying_still():
				body.release()
				if _is_crawler():
					_set_state(State.CHASE)  # it can't stand: it crawls instead
			else:
				body.knock_down(0.1)
		State.GETTING_UP:
			if _timer >= Config.getup_time:
				_set_state(State.CHASE)
		State.IDLE:
			if _get_player():
				_set_state(State.CHASE)
		State.CHASE:
			_update_chase(delta)
		State.ATTACK:
			_update_attack()
		State.STAGGERED:
			if _timer >= STAGGER_TIME:
				_set_state(State.CHASE)
		State.CLIMB:
			_update_climb()
	if (body.pelvis().global_position.y < -20.0):
		_despawn()
		return
	_follow_body()
	if _rig:
		_rig.capture(body.bodies)
	_skin_due = true


func _process(_delta: float) -> void:
	_frame += 1
	if _rig and _frame % _skin_every == 0 and (_every == 1 or _skin_due):
		_skin_due = false
		_rig.update(body.bodies)


## Just came into view (the player turned round): it doesn't wait for the next look round.
func _on_seen() -> void:
	body.unseen = false
	_skin_every = 1
	_every = mini(_every, 2)


## Shares out the full updates: who's nearest to the camera and in view.
static func _share_detail(tree: SceneTree) -> void:
	_detail_frame = Engine.get_physics_frames()
	var camera := tree.root.get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var seen: Array = []
	var alive := 0
	var down := false
	var shared := tree.get_node_count_in_group("player") > 1   # someone else may be looking at the ones behind us
	for z: Zombie in tree.get_nodes_in_group("zombies"):
		if not z.body.is_standing() or not z.body.severed.is_empty():
			down = true
		if z.state == State.DEAD:
			z._every = 1   # its body rests by itself (ZombieBody._lie_dead)
			z._skin_every = 1
			continue
		alive += 1
		var d := eye.distance_squared_to(z.global_position)
		z._rig.grip_step = 0.01 if d < FINGERS * FINGERS else 0.06
		if z._view.is_on_screen():
			z._skin_every = 1
			z._every = 3
			z.body.unseen = false
			seen.append([d, z])
		else:
			z._skin_every = 2 if d < FAR * FAR else 4
			z._every = 3 if d < CLOSE * CLOSE or shared else 4
			z.body.unseen = not shared
	ZombieBody.anyone_down = down
	if alive <= FULL_DETAIL:
		for z: Zombie in tree.get_nodes_in_group("zombies"):
			z._every = 1   # a small group: all of them, seen or not
			z.body.unseen = false
		return
	seen.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(FULL_DETAIL + NEXT_DETAIL, seen.size()):
		if i < FULL_DETAIL:
			(seen[i][1] as Zombie)._every = 1
		elif seen[i][0] < MIDDLE * MIDDLE:
			(seen[i][1] as Zombie)._every = 2


func _update_chase(delta: float) -> void:
	if DevTools.ai_frozen:
		return
	var target := _get_target()
	if target == null:
		_set_state(State.IDLE)
		return
	if _still_outside:
		_back_to_window(delta)
		return
	var goal := _goal(target)
	var to_goal := goal - global_position
	to_goal.y = 0.0
	var dist := to_goal.length()
	if dist <= def.attack_range and (body.is_standing() or _is_crawler()):
		_set_state(State.ATTACK)
		return

	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = _ai_tick(dist)
		if _clock - _path_at >= REPATH_MAX or goal.distance_to(_path_goal) > maxf(REPATH_MIN, dist * REPATH_SHARE):
			if not _in_path_line:
				_in_path_line = true
				_path_line.append(self)
	body.walk_speed = move_speed * (LIMP_SPEED_FACTOR if not _broken_legs.is_empty() else 1.0)

	if _unstick_timer > 0.0:
		_unstick_timer -= delta
		body.travel_dir = _unstick_dir
		if _unstick_timer <= 0.0:
			_repath_timer = 0.0
			_path_at = -INF
			_reset_stuck()
		return

	var dir := _path_direction(to_goal)
	dir = (dir + _separation() * SEPARATION_WEIGHT).normalized()
	body.travel_dir = dir
	_face(dir)
	_check_stuck(delta, dir, dist)


## This physics frame's share of the paths asked for.
static func _look_up_paths() -> void:
	var left := PATHS_PER_TICK
	while left > 0 and not _path_line.is_empty():
		var z: Zombie = _path_line.pop_front()
		z._in_path_line = false
		var target := z._get_target() if z.state == State.CHASE else null
		if target == null:
			continue
		z._path_goal = z._goal(target)
		z._path_at = z._clock
		z._agent.target_position = z._path_goal
		z._agent.get_next_path_position()   # looks it up
		left -= 1


## Direction toward a point PATH_LOOKAHEAD along the navmesh path.
func _path_direction(to_player: Vector3) -> Vector3:
	_agent.get_next_path_position()   # advances the agent along its path
	var path := _agent.get_current_navigation_path()
	var i := _agent.get_current_navigation_path_index()
	if path.is_empty() or i >= path.size():
		return to_player.normalized()  # no navmesh yet, or path finished: walk straight at the player
	var here := global_position
	var left := PATH_LOOKAHEAD
	var aim := path[i]
	var from := here
	while i < path.size():
		var seg := Vector2(path[i].x - from.x, path[i].z - from.z).length()
		if seg >= left:
			aim = from.lerp(path[i], left / seg)
			break
		left -= seg
		from = path[i]
		aim = path[i]
		i += 1
	var dir := aim - here
	dir.y = 0.0
	if dir.length() < 0.05:
		dir = to_player
	return dir.normalized()


## Push away from zombies that are too close, stronger the closer they are.
func _separation() -> Vector3:
	var frame := Engine.get_physics_frames()
	if frame != _crowd_frame:
		_crowd_frame = frame
		_crowd.clear()
		for other: Zombie in get_tree().get_nodes_in_group("zombies"):
			if other.state != State.DEAD:
				_crowd.append(other.global_position)
	var push := Vector3.ZERO
	var here := global_position
	for at in _crowd:
		var x := here.x - at.x
		if x > SEPARATION_RADIUS or x < -SEPARATION_RADIUS:
			continue
		var z := here.z - at.z
		var l := sqrt(x * x + z * z)
		if l < SEPARATION_RADIUS and l > 0.05:   # nearer than that is itself
			push += Vector3(x, 0.0, z) / l * (1.0 - l / SEPARATION_RADIUS)
	return push


func _check_stuck(delta: float, dir: Vector3, dist: float) -> void:
	if not body.is_standing() or dist < def.attack_range + 1.0:
		_reset_stuck()
		return
	_stuck_timer += delta
	if _stuck_timer < STUCK_TIME:
		return
	var moved := Vector2(global_position.x - _stuck_from.x, global_position.z - _stuck_from.z).length()
	if moved < STUCK_DISTANCE:
		# Back off to one side of where it was trying to go.
		var side := Vector3(-dir.z, 0.0, dir.x) * (1.0 if randf() < 0.5 else -1.0)
		_unstick_dir = (side - dir * 0.6).normalized()
		_unstick_timer = UNSTICK_TIME
	_reset_stuck()


func _reset_stuck() -> void:
	_stuck_timer = 0.0
	_stuck_from = global_position


func _update_attack() -> void:
	var target := _get_target()
	if target == null:
		_set_state(State.IDLE)
		return
	if DevTools.ai_frozen:
		return
	var to := target.global_position - global_position
	to.y = 0.0
	_face(to)
	if not _attack_done:
		body.reach = clampf(_timer / ATTACK_WINDUP, 0.0, 1.0)   # arms come up for the swipe
		if target != _lure and target.has_method("warn_swipe") and to.length() <= def.attack_range + 0.5:
			target.warn_swipe(self)
	if not _attack_done and _timer >= ATTACK_WINDUP:
		var in_reach := to.length() <= def.attack_range + 0.5
		if in_reach and target.has_method("can_be_hit") and not target.can_be_hit(self):
			_timer = ATTACK_WINDUP   # arms up, waiting for its turn
			return
		_attack_done = true
		_lunge(to.normalized())
		if target != _lure and in_reach:
			# Every hit is one of Config.player_hits_to_die, whatever the zombie.
			var damage := ceilf(Config.player_max_health / maxf(Config.player_hits_to_die, 1))
			Combat.apply_hit(target, Hit.new(self, Hit.Kind.BLUNT, damage, 2.0,
					target.global_position + Vector3.UP, to.normalized()))
	if _timer >= def.attack_cooldown:
		_set_state(State.CHASE)


## The swipe: throw the hands and chest at the target.
func _lunge(dir: Vector3) -> void:
	for nm in ["hand_l", "hand_r", "forearm_l", "forearm_r"]:
		if not body.severed.has(nm):
			var b: RigidBody3D = body.bodies[nm]
			b.apply_central_impulse((dir + Vector3.UP * 0.2) * b.mass * 3.0)
	var torso: RigidBody3D = body.bodies["torso"]
	torso.apply_central_impulse(dir * torso.mass * 0.6)


func _on_body_fell() -> void:
	if state == State.DEAD or (_is_crawler() and state != State.DOWN and body._knockdown <= 0.0 and body.is_crawling()):
		return  # already crawling: a slump isn't a new fall
	_set_state(State.DOWN)
	Events.zombie_knocked_down.emit(self)


func _on_body_got_up() -> void:
	if state == State.DEAD:
		return
	var target := _get_target()
	if target:
		var d := target.global_position - global_position
		_face(d)
	_set_state(State.GETTING_UP)


# --- Following the body ----------------------------------------------------

## Keep this node on the floor under the pelvis, facing the body's heading.
func _follow_body() -> void:
	var pelvis := body.pelvis().global_position
	var floor_hit = body.floor_under()
	var y: float = (floor_hit as Vector3).y if floor_hit != null else pelvis.y - body.stand_height
	global_transform = Transform3D(Basis(Vector3.UP, body.heading), Vector3(pelvis.x, y, pelvis.z))
	_synced = global_transform


## Someone else moved or turned this node since last frame: bring the body along.
func _follow_outside_moves() -> void:
	if global_transform.is_equal_approx(_synced):
		return
	if state == State.CLIMB:
		_set_state(State.CHASE)   # placed somewhere else (tests, dev tools): no climb
	_still_outside = false
	body.teleport(global_transform * _synced.affine_inverse())
	_synced = global_transform


# --- Helpers -------------------------------------------------------------

## Both legs broken: it can't stand, so it drags itself along.
func _is_crawler() -> bool:
	return not _broken_legs.is_empty()


func _set_state(new_state: State) -> void:
	if state == State.CLIMB and new_state != State.CLIMB:
		_climb_ghost(false)   # shot or knocked off mid-climb: solid again
	state = new_state
	_timer = 0.0
	_attack_done = false


func _face(dir: Vector3) -> void:
	if Vector2(dir.x, dir.z).length() > 0.01:
		body.desired_heading = atan2(-dir.x, -dir.z)


## What it's after: a noise that has its attention, or else the nearest player.
func _get_target() -> Node3D:
	if is_instance_valid(_lure) and not _lure.is_in_group("zombie_lure"):
		_lure = null   # it stopped
	if _clock >= _lure_check_at:
		_lure_check_at = _clock + randf_range(0.3, 0.8)   # they don't all turn at once
		_lure = _find_lure()
	return _lure if is_instance_valid(_lure) else _get_player()


## The nearest lure in earshot, unless it was just shot or has a player at hand.
func _find_lure() -> Node3D:
	if _clock < _deaf_until:
		return null
	var best: Node3D = null
	var best_d := INF
	for l: Node3D in get_tree().get_nodes_in_group("zombie_lure"):
		var d := l.global_position.distance_to(global_position)
		if d <= l.lure_radius() and d < best_d:
			best = l
			best_d = d
	if best:
		var player := _get_player()
		if player and player.global_position.distance_to(global_position) < Config.slot_bait_ignore_distance:
			return null
	return best


## Where to walk to reach a target (a machine is reached from its front).
func _goal(target: Node3D) -> Vector3:
	return target.lure_point() if target == _lure else target.global_position


## The player to go after: the nearest one still standing (there's more than
## one in co-op), looked at again every RETARGET_TIME.
func _get_player() -> Node3D:
	var lost: bool = _player == null or not is_instance_valid(_player) \
			or (_player.has_method("is_alive") and not _player.is_alive())
	if lost or _clock >= _retarget_at:
		_retarget_at = _clock + RETARGET_TIME
		_player = _nearest_player()
	if _player and _player.has_method("is_alive") and not _player.is_alive():
		return null
	return _player


func _nearest_player() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for p: Node3D in get_tree().get_nodes_in_group("player"):
		if p.has_method("is_alive") and not p.is_alive():
			continue
		var d := p.global_position.distance_squared_to(global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


func _ai_tick(distance: float) -> float:
	if distance < Config.ai_near_distance:
		return 0.1
	if distance < Config.ai_mid_distance:
		return Config.ai_mid_tick
	return Config.ai_far_tick


func _pick_look() -> ZombieLook:
	if def.looks.is_empty():
		return ZombieLook.new()
	return def.looks[randi() % def.looks.size()]


## Blood (scripts/zombies/gore.gd) lives in one Gore node per scene; the
## first zombie adds it.
func _ensure_blood() -> void:
	if get_tree().get_first_node_in_group("gore") == null and get_tree().current_scene:
		var gore := Gore.new()
		gore.name = "Gore"
		gore.add_to_group("gore")  # now, not in its _ready, so the next zombie sees it
		get_tree().current_scene.add_child.call_deferred(gore)


func get_debug_text() -> String:
	var hp := PackedStringArray()
	for region in _region_hp:
		hp.append("%s %d" % [Hit.Region.keys()[region], maxf(float(_region_hp[region]), 0.0)])
	return "%s %s  %s  [%s]  impulse %.1f/%.1f" % [def.display_name,
			RoundCurves.Speed.keys()[speed_tier], State.keys()[state],
			", ".join(hp), _last_impulse, Config.knockdown_threshold * def.mass_multiplier]


# --- Climbing in through a window ----------------------------------------------
# Zombies spawned at a window marker (RoundManager) start outside on a ledge,
# wait a moment, then haul themselves over the sill and drop inside. The whole
# body is carried along an arc with gravity and world collisions off (so it
# can't snag on the frame); it becomes solid again on landing, or the moment
# a hit knocks it out of the climb.

const CLIMB_WAIT := 0.7     ## s standing on the ledge before climbing
const CLIMB_TIME := 1.4     ## s from the ledge to the floor inside
const CLIMB_CLEAR := 0.15   ## m the feet clear the sill by
const CLIMB_INSIDE := 0.8  ## m short of the landing it counts as inside
const OUTSIDE_MAX := 8.0   ## s it gets to walk back to the window after a knockdown

var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO
var _climb_sill := 0.0
var _climb_at := Vector3.ZERO      # where the carry has put the feet so far
var _climb_saved := {}             # part -> [collision_mask, gravity_scale]
var _still_outside := false        # hasn't landed inside yet
var _ledge := Vector3.ZERO         # where it first stood outside the window
var _outside_for := 0.0            # s trying to get back to it after being knocked off its feet


## Call right after adding the zombie: it climbs from where it stands, over a
## sill this high, and lands at `land` (feet, world space).
func climb_in(land: Vector3, sill_height: float) -> void:
	if not _still_outside:
		_ledge = global_position
		_outside_for = 0.0
	_still_outside = true
	_climb_from = global_position
	_climb_to = land
	_climb_sill = sill_height
	_climb_at = _climb_from
	_set_state(State.CLIMB)


func _update_climb() -> void:
	_face(_climb_to - _climb_from)
	if DevTools.ai_frozen or _timer < CLIMB_WAIT:
		return
	if _climb_saved.is_empty():
		_climb_ghost(true)
		_climb_snapshot()
	var t := clampf((_timer - CLIMB_WAIT) / CLIMB_TIME, 0.0, 1.0)
	# Where the body is carried: up onto the sill, across, down inside.
	var lift := (_climb_sill + CLIMB_CLEAR) * (_ease(t, 0.05, 0.4) - _ease(t, 0.72, 1.0))
	var across := _ease(t, 0.25, 0.92)
	var want := _climb_from.lerp(_climb_to, across) + Vector3.UP * lift
	body.teleport(Transform3D(Basis.IDENTITY, want - _climb_at))
	_climb_at = want
	_climb_pose(t, want - _climb_from)
	if t >= 1.0:
		_still_outside = false
		_set_state(State.CHASE)


## Knocked off its feet on the way in and up again: back to where it stood, and it climbs
## again. If it can't get there it's taken away, and RoundManager sends another. (There's no
## path in from out there: chasing the player it would stand at the wall for good.)
func _back_to_window(delta: float) -> void:
	var way := _climb_to - _ledge
	way.y = 0.0
	var across := (global_position - _ledge).dot(way.normalized())
	if across > way.length() - CLIMB_INSIDE and absf(global_position.y - _climb_to.y) < 0.5:
		_still_outside = false   # it fell in, not out
		return
	var to := _ledge - global_position
	if absf(to.y) < 0.5 and Vector2(to.x, to.z).length() < 0.35:
		climb_in(_climb_to, _climb_sill)
		return
	_outside_for += delta
	if _outside_for > OUTSIDE_MAX:
		_despawn()
		return
	to.y = 0.0
	body.walk_speed = move_speed
	body.travel_dir = to.normalized()
	_face(to)


func _ease(t: float, a: float, b: float) -> float:
	return smoothstep(a, b, t)


var _climb_rest := {}     # part -> its global transform when the climb started
var _climb_pivots := {}   # "pelvis", "arm_l", "thigh_l", ... -> pivot point then


func _climb_snapshot() -> void:
	_climb_rest.clear()
	for nm in body.bodies:
		var b := body.bodies[nm] as Node3D
		if is_instance_valid(b):
			_climb_rest[nm] = b.global_transform
	_climb_pivots = {"pelvis": body.pelvis().global_position}
	for nm in ["arm_l", "arm_r", "thigh_l", "thigh_r"]:
		if body.joints.has(nm) and is_instance_valid(body.joints[nm]):
			_climb_pivots[nm] = (body.joints[nm] as Node3D).global_position


## Poses the carried body: reach for the sill, haul up and lean over it on the
## belly, swing the legs through, then straighten up inside. Angles are in
## degrees; positive leans or swings toward the inside.
func _climb_pose(t: float, moved: Vector3) -> void:
	var dir := _climb_to - _climb_from
	dir.y = 0.0
	dir = dir.normalized()
	var axis := Vector3.UP.cross(dir).normalized()   # turning about this tips forward
	var lean := 70.0 * (_ease(t, 0.12, 0.45) - _ease(t, 0.62, 1.0))
	# Zombies hold their arms out forward already: lower them onto the sill,
	# press down while hauling up, then back to the reaching pose.
	var arms := -40.0 * _ease(t, 0.0, 0.18) - 25.0 * _ease(t, 0.3, 0.55) + 65.0 * _ease(t, 0.75, 1.0)
	var legs := -60.0 * (_ease(t, 0.55, 0.75) - _ease(t, 0.82, 1.0))   # swing through
	var pelvis: Vector3 = _climb_pivots["pelvis"]
	var whole := Transform3D(Basis.IDENTITY, moved) * _about(pelvis, axis, lean)
	var chains := {
		"arm_l": ["arm_l", "forearm_l", "hand_l"], "arm_r": ["arm_r", "forearm_r", "hand_r"],
		"thigh_l": ["thigh_l", "shin_l", "foot_l"], "thigh_r": ["thigh_r", "shin_r", "foot_r"],
	}
	var limb := {}
	for root_part in chains:
		if not _climb_pivots.has(root_part):
			continue
		var deg := arms if root_part.begins_with("arm") else legs
		for nm in chains[root_part]:
			limb[nm] = _about(_climb_pivots[root_part], axis, -deg if root_part.begins_with("arm") else deg)   # arms: forward is negative
	for nm in _climb_rest:
		var b := body.bodies.get(nm) as RigidBody3D
		if b == null or not is_instance_valid(b):
			continue
		var local: Transform3D = limb.get(nm, Transform3D.IDENTITY)
		b.global_transform = whole * local * (_climb_rest[nm] as Transform3D)
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO


## Turning by `deg` degrees about `axis` through `pivot`.
func _about(pivot: Vector3, axis: Vector3, deg: float) -> Transform3D:
	var r := Basis(axis, deg_to_rad(deg))
	return Transform3D(r, pivot - r * pivot)


## Ghost on: parts pass through walls and float. Off: back to normal.
func _climb_ghost(on: bool) -> void:
	if on:
		for b: RigidBody3D in body.bodies.values():
			if is_instance_valid(b):
				_climb_saved[b] = [b.collision_mask, b.gravity_scale]
				b.collision_mask &= ~Combat.LAYER_WORLD
				b.gravity_scale = 0.0
	else:
		for b in _climb_saved:
			if is_instance_valid(b):
				(b as RigidBody3D).collision_mask = _climb_saved[b][0]
				(b as RigidBody3D).gravity_scale = _climb_saved[b][1]
		_climb_saved.clear()
