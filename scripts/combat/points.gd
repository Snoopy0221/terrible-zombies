class_name Points
extends Node
## The player's points, Black Ops 3 zombies style: 500 to start, +10 for
## every hit on a living zombie, and on the killing hit +50 (body), +100
## (headshot) or +130 (knife). Shooting a corpse earns nothing.
## A hit pays once per shot: a shotgun blast's pellets (or the Acid Spitter's
## spray) on one zombie are one hit, not eight (Config.points_hit_gap).
## Instanced in the map scene (casino.tscn); find it with Points.find(get_tree()). Spending
## (doors, wall buys, perks) goes through spend().

const GROUP := "points"

var total := 0

var _kill_hit: Hit = null   # the hit that just killed a zombie (its hit_applied must not add +10 too)
var _last_paid := {}        # zombie instance id -> time (s) its last hit paid


static func find(tree: SceneTree) -> Points:
	return tree.get_first_node_in_group(GROUP) as Points


func _ready() -> void:
	add_to_group(GROUP)
	total = Config.points_start
	Events.zombie_killed.connect(_on_zombie_killed)
	Events.hit_applied.connect(_on_hit_applied)
	Events.points_changed.emit.call_deferred(total, 0, &"start")


func add(amount: int, reason: StringName) -> void:
	if amount == 0:
		return
	total += amount
	Events.points_changed.emit(total, amount, reason)


## Takes `amount` if the player has it. Returns whether it was paid.
func spend(amount: int, reason: StringName = &"spend") -> bool:
	if amount > total:
		return false
	total -= amount
	Events.points_changed.emit(total, -amount, reason)
	return true


static func is_melee(hit: Hit) -> bool:
	return hit.kind == Hit.Kind.SHARP or hit.kind == Hit.Kind.BLUNT


func _by_player(hit: Hit) -> bool:
	return hit != null and is_instance_valid(hit.attacker) and (hit.attacker as Node).is_in_group("player")


## Pays the player who made the hit: this one, or (co-op, on the host) another
## player's puppet, whose points go to that player's game.
func _pay(hit: Hit, amount: int, reason: StringName) -> void:
	if hit.attacker is PlayerPuppet:
		Net.award((hit.attacker as PlayerPuppet).peer_id, amount, reason)
	else:
		add(amount, reason)


# Emitted inside Combat.apply_hit, before hit_applied for the same hit.
func _on_zombie_killed(_zombie: Node, hit: Hit) -> void:
	if not _by_player(hit):
		return
	_kill_hit = hit
	if is_melee(hit):
		_pay(hit, Config.points_melee_kill, &"melee_kill")
	elif hit.region == Hit.Region.HEAD:
		_pay(hit, Config.points_headshot_kill, &"headshot")
	else:
		_pay(hit, Config.points_kill, &"kill")


func _on_hit_applied(target: Node, hit: Hit) -> void:
	if hit == _kill_hit:
		_kill_hit = null
		return
	if not (target is Zombie) or not _by_player(hit):
		return
	if not (target as Zombie).is_alive():
		return   # corpses are worth nothing
	# Pellets of one shot land together: pay the first, skip the rest.
	var now := float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second   # game time
	var id := target.get_instance_id()
	if now - float(_last_paid.get(id, -1.0)) < Config.points_hit_gap:
		return
	_last_paid[id] = now
	if _last_paid.size() > 64:
		_forget_old(now)
	_pay(hit, Config.points_per_hit, &"hit")


func _forget_old(now: float) -> void:
	for id in _last_paid.keys():
		if now - float(_last_paid[id]) > 1.0:
			_last_paid.erase(id)
