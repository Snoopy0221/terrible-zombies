extends SceneTree
## Prints the round curves and checks their shape. Run from the project folder:
##   godot --headless --path . --script res://scripts/dev/round_curves_check.gd
## Exits with code 1 if a check fails. Paste the table into docs/DESIGN.md
## after changing the defaults in round_curves.gd.

const TABLE_ROUNDS := [1, 5, 10, 15, 20, 30, 50]


func _init() -> void:
	var c := RoundCurves.new()
	var failures := PackedStringArray()

	print("| Round | Zombies (1p) | Zombies (4p) | Health x | Shambler torso HP | Walk / jog / run | Spawn delay | Break after |")
	print("|---|---|---|---|---|---|---|---|")
	for r: int in TABLE_ROUNDS:
		var w := c.speed_weights(r)
		print("| %d | %d | %d | %.2f | %d | %d%% / %d%% / %d%% | %.2f s | %.1f s |" % [r,
				c.zombie_count(r, 1), c.zombie_count(r, 4), c.health_multiplier(r),
				roundi(100.0 * c.health_multiplier(r)), roundi(w[0] * 100.0),
				roundi(w[1] * 100.0), roundi(w[2] * 100.0), c.spawn_delay(r), c.break_time(r)])
	print("max alive: 1p %d, 2p %d, 4p %d" % [c.max_alive(1), c.max_alive(2), c.max_alive(4)])

	for r in range(1, 101):
		if c.zombie_count(r + 1) < c.zombie_count(r):
			failures.append("zombie count drops after round %d" % r)
		if c.zombie_count(r, 2) < c.zombie_count(r, 1):
			failures.append("2 players get fewer zombies than 1 on round %d" % r)
		if c.health_multiplier(r + 1) <= c.health_multiplier(r):
			failures.append("health doesn't rise after round %d" % r)
		if c.spawn_delay(r + 1) > c.spawn_delay(r) or c.spawn_delay(r) < c.spawn_delay_floor:
			failures.append("spawn delay wrong at round %d" % r)
		var w := c.speed_weights(r)
		if absf(w[0] + w[1] + w[2] - 1.0) > 0.001 or w[0] < 0.0 or w[1] < 0.0 or w[2] < 0.0:
			failures.append("speed weights don't sum to 1 at round %d" % r)
		if c.speed_weights(r + 1)[2] < w[2]:
			failures.append("run share drops after round %d" % r)
	# Compounding after the linear ramp: about +10% per round.
	var growth := c.health_multiplier(20) / c.health_multiplier(19)
	if absf(growth - c.health_compound_rate) > 0.0001:
		failures.append("health growth at round 20 is %.3f, not %.3f" % [growth, c.health_compound_rate])
	if c.zombie_count(1) != 6:
		failures.append("round 1 should have 6 zombies solo, has %d" % c.zombie_count(1))
	if c.speed_weights(1)[0] != 1.0:
		failures.append("round 1 should be all walkers")
	if c.pick_speed(1, 0.99) != RoundCurves.Speed.WALK or c.pick_speed(30, 0.0) != RoundCurves.Speed.RUN:
		failures.append("pick_speed tiers wrong")

	if failures.is_empty():
		print("ROUND CURVES OK")
		quit(0)
	else:
		for f in failures:
			printerr("FAIL: " + f)
		quit(1)
