extends Node3D
## Gets everything the guns and perks conjure up in play ready while the map is
## still loading: a mesh of each kind, hidden, long enough for the engine to
## build its shaders. Otherwise the first shot, burst or pill waits for them.
## The player adds one; it removes itself.

const GunFinish := preload("res://scripts/weapons/gun_finish.gd")
const TIME := 2.0                  ## seconds it stays


func _ready() -> void:
	visible = false
	for sample: Array in Meatball.samples() + Splat.samples() + EnergyWave.samples() \
			+ PillBottle.samples() + PackCamo.samples() + GunFinish.samples() + AcidStream.samples():
		var mi := MeshInstance3D.new()
		mi.mesh = sample[0]
		mi.material_override = sample[1]
		add_child(mi)
	get_tree().create_timer(TIME).timeout.connect(queue_free)
