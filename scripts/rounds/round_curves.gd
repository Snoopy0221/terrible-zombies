class_name RoundCurves
extends Resource
## Difficulty curves for the round system. Every curve is a pure function of
## the round number (and player count where it matters) plus the tunables
## below, so they can be printed, tested and tuned without running a round.
## The live instance is Config.rounds; docs/DESIGN.md has a table of values.
##
## Shape (classic round-based survival): a short gentle ramp for the first ten
## rounds, then counts grow linearly, health compounds, zombies get faster and
## spawn faster. Rounds stay winnable but there is no ceiling on difficulty.

enum Speed { WALK, JOG, RUN }

# --- Zombie count -------------------------------------------------------
## Zombies in a "full" round for one player; each extra player adds more.
@export var count_base := 24
@export var count_per_extra_player := 6
## Fraction of the full round on round 1; it ramps linearly to 1.0 at ramp_end_round.
@export var count_round1_fraction := 0.25
@export var count_ramp_end_round := 10
## After the ramp, each round adds this fraction of a full round.
@export var count_growth_per_round := 0.15
## Hard ceiling so very high rounds stay finite (0 = no ceiling).
@export var count_max := 400

# --- Max alive at once --------------------------------------------------
@export var alive_base := 24
@export var alive_per_extra_player := 6

# --- Health (multiplier on ZombieDef.base_health) -----------------------
## Linear early: +this much of base HP per round until health_compound_round.
@export var health_linear_per_round := 0.35
## From this round on, health compounds instead.
@export var health_compound_round := 10
@export var health_compound_rate := 1.1

# --- Speed tiers --------------------------------------------------------
## Share of zombies at jog-or-faster ramps 0 -> 1 between these rounds.
@export var jog_start_round := 3
@export var jog_full_round := 10
## Share of zombies that run ramps 0 -> 1 between these rounds.
@export var run_start_round := 7
@export var run_full_round := 18
## Speed multipliers on ZombieDef.move_speed (shambler 1.59 m/s x the 0.85 game
## pace = 1.35 m/s base). Matched to the player (walk 4.25, sprint 6.8 m/s):
## walkers move at the player's walk, runners at the player's sprint / 1.1, so
## a sprinting player is about 10% faster than the fastest tier; joggers between.
## walk 1.35 x 3.145 = 4.25, jog x 3.86 = 5.22, run x 4.574 = 6.18 m/s.
@export var walk_multiplier := 3.145
@export var jog_multiplier := 3.86
@export var run_multiplier := 4.574
## Random +/- spread per zombie so a horde doesn't move in lockstep (kept small
## so the fastest runner, 6.43 m/s, is still slower than a sprinting player).
@export var speed_jitter := 0.04

# --- Spawning -----------------------------------------------------------
@export var spawn_delay_start := 2.0     ## seconds between spawns on round 1
@export var spawn_delay_decay := 0.95    ## multiplied in once per round
@export var spawn_delay_floor := 0.25

# --- Breaks -------------------------------------------------------------
@export var break_min := 5.0             ## shortest break between rounds, seconds
@export var break_max := 8.0             ## longest; each break is random in between
@export var first_round_delay := 3.0     ## seconds from map load to round 1


## Zombies to kill to clear this round.
func zombie_count(round_number: int, players: int = 1) -> int:
	var r := maxi(round_number, 1)
	var full := count_base + count_per_extra_player * (maxi(players, 1) - 1)
	var fraction: float
	if r <= count_ramp_end_round:
		var t := float(r - 1) / float(maxi(count_ramp_end_round - 1, 1))
		fraction = lerpf(count_round1_fraction, 1.0, t)
	else:
		fraction = 1.0 + count_growth_per_round * float(r - count_ramp_end_round)
	var count := maxi(roundi(full * fraction), 1)
	return mini(count, count_max) if count_max > 0 else count


## Most zombies alive at once (also capped by Config.max_active_zombies).
func max_alive(players: int = 1, hard_cap: int = 0) -> int:
	var n := alive_base + alive_per_extra_player * (maxi(players, 1) - 1)
	return mini(n, hard_cap) if hard_cap > 0 else n


## Multiplier on ZombieDef.base_health (and so on every body region).
func health_multiplier(round_number: int) -> float:
	var r := maxi(round_number, 1)
	var linear_rounds := mini(r, health_compound_round - 1) - 1
	var mult := 1.0 + health_linear_per_round * float(linear_rounds)
	if r >= health_compound_round:
		mult *= pow(health_compound_rate, float(r - health_compound_round + 1))
	return mult


## Share of each speed tier this round: [walk, jog, run], summing to 1.
func speed_weights(round_number: int) -> PackedFloat32Array:
	var r := float(maxi(round_number, 1))
	var fast := _ramp(r, jog_start_round, jog_full_round)
	var run := minf(_ramp(r, run_start_round, run_full_round), fast)
	return PackedFloat32Array([1.0 - fast, fast - run, run])


## Picks a tier for one zombie. roll is a uniform 0..1 random number.
func pick_speed(round_number: int, roll: float) -> Speed:
	var w := speed_weights(round_number)
	if roll < w[0]:
		return Speed.WALK
	if roll < w[0] + w[1]:
		return Speed.JOG
	return Speed.RUN


func speed_multiplier(tier: Speed) -> float:
	match tier:
		Speed.JOG:
			return jog_multiplier
		Speed.RUN:
			return run_multiplier
	return walk_multiplier


## Seconds between spawns while the round is filling.
func spawn_delay(round_number: int) -> float:
	var r := maxi(round_number, 1)
	return maxf(spawn_delay_start * pow(spawn_delay_decay, float(r - 1)), spawn_delay_floor)


## Seconds of break after clearing a round: anywhere from break_min to
## break_max. roll is a random 0..1 (the round manager rolls it); the
## default gives the middle, for the docs and the curve check.
func break_time(_round_number: int, roll: float = 0.5) -> float:
	return lerpf(break_min, break_max, clampf(roll, 0.0, 1.0))


static func _ramp(x: float, from: int, to: int) -> float:
	if to <= from:
		return 1.0 if x >= from else 0.0
	return clampf((x - float(from)) / float(to - from), 0.0, 1.0)


## One line per round, for docs and the curve check script.
func describe(round_number: int, players: int = 1) -> String:
	var w := speed_weights(round_number)
	return "round %d: zombies %d, max alive %d, health x%.2f, walk/jog/run %d/%d/%d%%, spawn %.2f s, break %.1f s" % [
			round_number, zombie_count(round_number, players), max_alive(players),
			health_multiplier(round_number), roundi(w[0] * 100.0), roundi(w[1] * 100.0),
			roundi(w[2] * 100.0), spawn_delay(round_number), break_time(round_number)]
