extends "res://scripts/map.gd"
## The casino map (scenes/casino.tscn). Built by scripts/dev/build_casino_map.gd
## from the Blender blockout: rebuild with
##   godot --headless --path . --script res://scripts/dev/build_casino_map.gd
## Same as map.gd, plus: drops the old map's street lamps from WorldLighting
## (the casino has its own, under CasinoLamps) and spreads the ground mist over
## the casino's footprint.


func _ready() -> void:
	var wl := get_node_or_null("WorldLighting")
	if wl:
		# Hidden, not freed: WorldLighting keeps driving them every frame.
		var old := wl.get_node_or_null("Lamps") as Node3D
		if old:
			old.visible = false
		var mist := wl.get_node_or_null("GroundMist") as FogVolume
		if mist:
			mist.size = Vector3(99, 2.2, 105)   # the casino, expanded 1.5x
			wl.set("_mist_home", Vector3(0, 0.6, -6))
	super()
