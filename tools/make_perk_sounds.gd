extends SceneTree
## Makes the perk machines' sounds and the pill bottle's rattle (assets/audio/perk_*.wav,
## pill_rattle.wav). The other pill sounds are recordings: assets/audio/SOURCES.md.
## Everything is synthesized here, so there's nothing to license. Run it, then import:
##   godot --headless --path . --script res://tools/make_perk_sounds.gd
##   godot --headless --path . --import
## The same seed every time, so running it again gives the same files.

const RATE := 44100
const DIR := "res://assets/audio/"
## As in perk_machine.gd: change them together, or sound and reels drift apart.
const SPIN_TIMES := [0.9, 1.25, 1.6]
const LEVER_TIME := 0.8
const FACES := 8

var _rng := RandomNumberGenerator.new()
var _buf: PackedFloat32Array


func _initialize() -> void:
	_rng.seed = 7
	_spin()
	# A little tune each: [note (semitones from A4), start, seconds]
	_win("full_house", [[3, 0.0, 0.5], [7, 0.12, 0.5], [10, 0.24, 0.5], [15, 0.36, 1.1], [7, 0.36, 1.1]])
	_win("quick_deal", [[7, 0.0, 0.25], [12, 0.07, 0.25], [7, 0.14, 0.25], [12, 0.21, 0.25], [16, 0.28, 0.3], [19, 0.36, 1.0]])
	_win("rebuy", [[0, 0.0, 0.4], [-5, 0.13, 0.4], [0, 0.28, 0.5], [4, 0.4, 0.5], [7, 0.52, 1.0], [12, 0.52, 1.0]])
	_win("loaded_dice", [[0, 0.0, 0.35], [3, 0.1, 0.35], [6, 0.2, 0.35], [9, 0.3, 0.4], [12, 0.44, 1.1], [3, 0.44, 1.1]])
	_deny()
	_rattle()
	quit()


# --- The machine --------------------------------------------------------------------

## The lever's ratchet, the reels ticking past their suits as they slow, and a
## clunk as each one stops.
func _spin() -> void:
	_new(2.0)
	for i in 6:
		_tick(0.03 + i * 0.055, 1500.0 + i * 90.0, 0.012, 0.35)
	_thunk(0.4, 95.0, 0.5)              # the lever's bottom
	_ring(0.41, 740.0, 0.18, 0.1)
	_thunk(LEVER_TIME, 150.0, 0.3)      # ...and back up
	for reel in 3:
		var last := -1
		for s in int(SPIN_TIMES[reel] * 1000.0):
			var left: float = 1.0 - s / (SPIN_TIMES[reel] * 1000.0)
			var turned := int((3 + reel) * left * (0.6 + 0.4 * left) * FACES)
			if turned != last and last >= 0:
				_tick(s / 1000.0, 2300.0 + reel * 260.0, 0.007, 0.26)
			last = turned
		_thunk(SPIN_TIMES[reel], 170.0 + reel * 25.0, 0.6)
		_tick(SPIN_TIMES[reel], 900.0 + reel * 120.0, 0.03, 0.4)
	_save("perk_spin", 0.7)


## Bells, with a few coins dropping into the tray under them.
func _win(id: String, notes: Array) -> void:
	_new(2.0)
	for n: Array in notes:
		_bell(n[1], 440.0 * pow(2.0, n[0] / 12.0), n[2], 0.3)
	for i in 7:
		_ring(0.45 + i * 0.075 + _rng.randf() * 0.04, _rng.randf_range(3400.0, 5200.0), 0.05, 0.07)
	_save("perk_win_" + id, 0.5)


## Two flat buzzes: not enough points.
func _deny() -> void:
	_new(0.45)
	for k in 2:
		var from := 0.19 * k
		var f := 165.0 - 35.0 * k
		_each(from, 0.17, func(t: float) -> float:
			var edge := minf(minf(t / 0.005, (0.17 - t) / 0.02), 1.0)
			var v := 0.0
			for h: int in [1, 3, 5, 7]:
				v += sin(TAU * f * h * t) / h
			return v * 0.4 * edge)
	_save("perk_deny", 0.2)


# --- The pill bottle -----------------------------------------------------------------

## The bottle comes up: a loose shake of pills in plastic.
func _rattle() -> void:
	_new(0.6)
	for burst: Array in [[0.02, 12], [0.16, 14], [0.31, 9]]:
		_pills(burst[0], 0.09, burst[1], 0.3)
	_room()
	_save("pill_rattle", 0.6)


# --- Building blocks ------------------------------------------------------------------

## A few faint, dulled echoes off you and the walls: bone-dry sounds seem fake.
func _room() -> void:
	var dry := _buf.duplicate()
	for e: Array in [[0.0067, 0.16], [0.0113, 0.12], [0.0191, 0.09], [0.0293, 0.06], [0.0431, 0.035]]:
		var late := int(e[0] * RATE)
		var low := 0.0
		for i in _buf.size() - late:
			low += (dry[i] - low) * 0.3
			_buf[i + late] += low * e[1]


func _new(seconds: float) -> void:
	_buf = PackedFloat32Array()
	_buf.resize(int(seconds * RATE))


## Adds f(seconds since `at`) for `length` seconds.
func _each(at: float, length: float, f: Callable) -> void:
	var from := int(at * RATE)
	for i in mini(int(length * RATE), _buf.size() - from):
		_buf[from + i] += f.call(float(i) / RATE)


## A hard little click with a pitch to it.
func _tick(at: float, freq: float, decay: float, amp: float) -> void:
	_each(at, decay * 6.0, func(t: float) -> float:
		return (sin(TAU * freq * t) * 0.7 + _rng.randf_range(-1.0, 1.0) * 0.5 * exp(-t / 0.0015)) * exp(-t / decay) * amp)


## Something heavy landing.
func _thunk(at: float, freq: float, amp: float) -> void:
	_each(at, 0.2, func(t: float) -> float:
		return sin(TAU * freq * (t + 0.012 * (1.0 - exp(-t / 0.012)))) * exp(-t / 0.035) * minf(t / 0.001, 1.0) * amp)
	_hush(at, 0.012, 2200.0, amp * 0.6)


## Metal ringing.
func _ring(at: float, freq: float, decay: float, amp: float) -> void:
	_each(at, decay * 6.0, func(t: float) -> float:
		return (sin(TAU * freq * t) + 0.6 * sin(TAU * freq * 1.51 * t) + 0.4 * sin(TAU * freq * 2.3 * t)) \
				* exp(-t / decay) * minf(t / 0.0008, 1.0) * amp)


func _bell(at: float, freq: float, length: float, amp: float) -> void:
	_each(at, length * 1.6, func(t: float) -> float:
		var v := 0.0
		for p: Array in [[1.0, 1.0, 1.0], [2.0, 0.5, 0.7], [3.0, 0.25, 0.45], [4.2, 0.18, 0.25]]:
			v += sin(TAU * freq * p[0] * t) * p[1] * exp(-t / (length * 0.32 * p[2]))
		return v * minf(t / 0.002, 1.0) * amp)


## Soft noise: everything above `cutoff` taken off.
func _hush(at: float, decay: float, cutoff: float, amp: float) -> void:
	var k := 1.0 - exp(-TAU * cutoff / RATE)
	var low := [0.0]
	_each(at, decay * 6.0, func(t: float) -> float:
		low[0] += (_rng.randf_range(-1.0, 1.0) - low[0]) * k
		return low[0] * exp(-t / decay) * amp * 3.0)


## Pills knocking about in a plastic bottle.
func _pills(at: float, spread: float, count: int, amp: float) -> void:
	for i in count:
		var when := at + _rng.randf() * spread
		_tick(when, _rng.randf_range(1900.0, 4300.0), _rng.randf_range(0.002, 0.005), amp * _rng.randf_range(0.4, 1.0))
		_tick(when, _rng.randf_range(750.0, 1050.0), 0.006, amp * 0.35)


## Saves it with its loudest point at `peak`, and no click at the end.
func _save(file: String, peak: float) -> void:
	var top := 0.0001
	for v in _buf:
		top = maxf(top, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(_buf.size() * 2)
	for i in _buf.size():
		var fade := minf((_buf.size() - i) / (0.02 * RATE), 1.0)
		bytes.encode_s16(i * 2, int(_buf[i] / top * peak * fade * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	print(file, ".wav ", snappedf(_buf.size() / float(RATE), 0.01), " s ", error_string(wav.save_to_wav(DIR + file + ".wav")))
