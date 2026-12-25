extends SceneTree
## Makes the player's slide (assets/audio/slide.wav): a thump as the hip goes down, then
## cloth and shoes scraping along the floor, slowing as the slide does. Synthesized here,
## so there's nothing to license. Run it, then import:
##   godot --headless --path . --script res://tools/make_slide_sound.gd
##   godot --headless --path . --import
## The same seed every time, so running it again gives the same file.

const RATE := 44100
const LENGTH := 0.85
const PEAK := 0.6


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var buf := PackedFloat32Array()
	buf.resize(int(LENGTH * RATE))
	var low := 0.0
	var lower := 0.0
	var rough := 0.0
	var rough_goal := 0.0
	for i in buf.size():
		var t := float(i) / RATE
		var p := t / LENGTH
		# The scrape: noise between two cutoffs that sink as it slows.
		var noise := rng.randf_range(-1.0, 1.0)
		var top := lerpf(3200.0, 900.0, p)
		low += (noise - low) * (1.0 - exp(-TAU * top / RATE))
		lower += (low - lower) * (1.0 - exp(-TAU * 260.0 / RATE))
		if i % 260 == 0:
			rough_goal = rng.randf_range(0.55, 1.0)   # a floor isn't even
		rough += (rough_goal - rough) * 0.004
		var body := smoothstep(0.0, 0.07, t) * pow(1.0 - p, 1.4)
		var v := (low - lower) * body * rough * 1.6
		# The hip and the heel land.
		v += sin(TAU * 74.0 * (t + 0.02 * (1.0 - exp(-t / 0.02)))) * exp(-t / 0.05) * minf(t / 0.003, 1.0) * 0.5
		buf[i] = v
	var most := 0.0001
	for v in buf:
		most = maxf(most, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		var fade := minf((buf.size() - i) / (0.03 * RATE), 1.0)
		bytes.encode_s16(i * 2, int(buf[i] / most * PEAK * fade * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	print("slide.wav ", error_string(wav.save_to_wav("res://assets/audio/slide.wav")))
	quit()
