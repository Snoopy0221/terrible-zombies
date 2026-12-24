extends Node
## The player's level (autoload "Progress"). Kills and survived rounds are
## counted while a game runs and paid out as XP when it ends:
##   solo: when you die, with a summary on screen (XpSummary)
##   co-op: when the host leaves (with the summary), as a co-op game has no game over
##   either: when the window is closed mid-game, so quitting never loses XP
## The total is kept with the other records in GameSettings; the level is worked
## out from it, so the numbers in Config can change without breaking saves.

signal game_paid(earned: int, before: int, after: int)

## Points reasons (scripts/combat/points.gd) that mean this player killed a
## zombie. Counting these instead of Events.zombie_killed works for co-op
## guests too, whose kills happen on the host.
const KILLS := [&"kill", &"headshot", &"melee_kill"]

var _counts := {}           # kill reason -> how many this game
var _rounds := 0            # rounds survived this game
var _round_xp := 0


func _ready() -> void:
	Events.points_changed.connect(_on_points_changed)
	Events.round_started.connect(_on_round_started)
	Events.round_ended.connect(_on_round_ended)
	Events.player_died.connect(_on_player_died)
	multiplayer.server_disconnected.connect(_end_game)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		pay_out()


# --- Levels ----------------------------------------------------------------

## XP needed to go from `level` to the next one.
static func xp_for_next(level: int) -> int:
	return Config.xp_level_base + Config.xp_level_step * (level - 1)


## The level a total is worth, and how far into it: {level, into, needed}.
static func level_info(total: int) -> Dictionary:
	var level := 1
	var into := maxi(total, 0)
	while into >= xp_for_next(level):
		into -= xp_for_next(level)
		level += 1
	return {"level": level, "into": into, "needed": xp_for_next(level)}


# --- This game --------------------------------------------------------------

## What this game has earned so far, as [label, xp] lines.
func lines() -> Array:
	var headshots: int = _counts.get(&"headshot", 0)
	var melee: int = _counts.get(&"melee_kill", 0)
	var body: int = _counts.get(&"kill", 0)
	return [
		["Kills x %d" % body, body * Config.xp_kill],
		["Headshot kills x %d" % headshots, headshots * Config.xp_headshot_kill],
		["Melee kills x %d" % melee, melee * Config.xp_melee_kill],
		["Rounds survived x %d" % _rounds, _round_xp],
	]


func earned() -> int:
	var sum := 0
	for line: Array in lines():
		sum += int(line[1])
	return sum


## Adds this game's XP to the total, saves it and starts counting again.
func pay_out() -> int:
	var amount := earned()
	_reset()
	if amount > 0:
		var before: int = GameSettings.total_xp
		GameSettings.total_xp += amount
		GameSettings.save()
		game_paid.emit(amount, before, GameSettings.total_xp)
	return amount


func _reset() -> void:
	_counts.clear()
	_rounds = 0
	_round_xp = 0


func _end_game() -> void:
	if RoundManager.round_number <= 0:
		return   # no rounds were running: the menu, or a dev check
	var breakdown := lines()
	var before: int = GameSettings.total_xp
	pay_out()
	var scene := get_tree().current_scene
	if scene != null:
		scene.add_child(XpSummary.make(breakdown, before, GameSettings.total_xp))


func _on_points_changed(_total: int, _delta: int, reason: StringName) -> void:
	if reason in KILLS:
		_counts[reason] = int(_counts.get(reason, 0)) + 1


func _on_round_started(number: int, _count: int) -> void:
	if number == 1:
		_reset()   # a fresh game (after a dev restart there can be leftovers)


func _on_round_ended(number: int, _next_in: float) -> void:
	if number <= 0:
		return
	_rounds += 1
	_round_xp += Config.xp_round * number


func _on_player_died() -> void:
	if not Net.is_online():   # co-op: you come back, the game goes on
		_end_game()
