extends "res://tools/make_perk_sounds.gd"
## Makes the Pack-a-Punch's and the vault's sounds (assets/audio/pack_*.wav, vault_*.wav),
## synthesized with the perk machines' building blocks. Run it, then import:
##   godot --headless --path . --script res://tools/make_pack_sounds.gd
##   godot --headless --path . --import

## As in pack_a_punch.gd: change them together.
const INSERT_TIME := 0.9
const WORK_TIME := 3.2
## As in vault_door.gd.
const UNLOCK_TIME := 1.6
const SWING_TIME := 4.0


func _initialize() -> void:
	_rng.seed = 11
	_work()
	_ready_tune()
	_button()
	_vault()
	quit()


## The gun rolls in, the shutter slams, gears grind and a hammer stamps faster and
## faster, then it winds down and the shutter opens.
func _work() -> void:
	_new(INSERT_TIME + WORK_TIME + 0.4)
	for i in 7:
		_tick(0.5 + i * 0.05, 1100.0 + i * 60.0, 0.01, 0.2)
	_thunk(INSERT_TIME, 80.0, 0.8)
	_ring(INSERT_TIME + 0.01, 520.0, 0.2, 0.14)
	var length := WORK_TIME - 0.3
	_each(INSERT_TIME + 0.1, length, func(t: float) -> float:
		var edge := minf(minf(t / 0.4, (length - t) / 0.5), 1.0)
		var turn := TAU * (52.0 * t + 6.0 * sin(t * 1.7))
		return (sin(turn) + 0.5 * sin(turn * 2.02) + 0.25 * sin(turn * 5.1)) * (0.75 + 0.25 * sin(TAU * 11.0 * t)) * 0.2 * edge)
	var at := 0.35
	var gap := 0.36
	while at < WORK_TIME - 0.45:
		_thunk(INSERT_TIME + at, 120.0, 0.55)
		_ring(INSERT_TIME + at, 1250.0 + _rng.randf_range(-60.0, 60.0), 0.07, 0.16)
		for i in 3:
			_tick(INSERT_TIME + at + (i + 1) * gap * 0.25, 2100.0 + i * 150.0, 0.006, 0.16)
		at += gap
		gap = maxf(gap * 0.88, 0.14)
	_hush(INSERT_TIME + WORK_TIME - 0.4, 0.16, 5000.0, 0.22)   # steam
	_thunk(INSERT_TIME + WORK_TIME, 110.0, 0.6)
	_save("pack_work", 0.7)


## A fanfare up to a big chord.
func _ready_tune() -> void:
	_new(2.2)
	for n: Array in [[-2, 0.0, 0.3], [3, 0.11, 0.3], [7, 0.22, 0.3], [10, 0.33, 0.35], [15, 0.48, 1.3], [10, 0.48, 1.3], [3, 0.48, 1.3]]:
		_bell(n[1], 440.0 * pow(2.0, n[0] / 12.0), n[2], 0.3)
	_save("pack_ready", 0.55)


## A hidden button: a heavy click, a relay, and a bell somewhere in the wall.
func _button() -> void:
	_new(1.2)
	_tick(0.0, 900.0, 0.02, 0.5)
	_thunk(0.02, 140.0, 0.7)
	_tick(0.16, 1700.0, 0.008, 0.3)
	_bell(0.2, 880.0, 0.7, 0.25)
	_save("vault_button", 0.6)


## The vault: the wheel ratchets round, the bolts draw, the door groans open and
## stops with a boom.
func _vault() -> void:
	_new(UNLOCK_TIME + SWING_TIME + 1.0)
	for i in 16:
		_tick(0.1 + i * (UNLOCK_TIME - 0.6) / 16.0, 1300.0 + (i % 2) * 200.0, 0.012, 0.3)
	for i in 4:
		_thunk(UNLOCK_TIME - 0.5 + i * 0.1, 95.0 + i * 8.0, 0.7)
	_ring(UNLOCK_TIME - 0.2, 410.0, 0.3, 0.12)
	_each(UNLOCK_TIME, SWING_TIME, func(t: float) -> float:
		var k := t / SWING_TIME
		var edge := minf(minf(t / 0.5, (SWING_TIME - t) / 0.6), 1.0)
		var groan := TAU * (62.0 * t + 1.6 * sin(t * 2.3) + 0.5 * sin(t * 7.1))
		return (sin(groan) + 0.6 * sin(groan * 2.01) + 0.35 * sin(groan * 3.98) * (0.5 + 0.5 * sin(t * 5.0))) * 0.24 * edge * (1.0 - 0.3 * k))
	_thunk(UNLOCK_TIME + SWING_TIME - 0.1, 60.0, 1.0)
	_ring(UNLOCK_TIME + SWING_TIME - 0.1, 230.0, 0.25, 0.14)
	_save("vault_open", 0.75)
