extends "res://scripts/map.gd"
## The casino map (scenes/casino.tscn). Built by scripts/dev/build_casino_map.gd
## from the Blender blockout: rebuild with
##   godot --headless --path . --script res://scripts/dev/build_casino_map.gd
## Same as map.gd, plus: drops the old map's street lamps from WorldLighting
## (the casino has its own, under CasinoLamps) and spreads the ground mist over
## the casino's footprint. Indoors the air is thinner and warmer than on the street
## map, so the far side of a big room still reads.


func _ready() -> void:
	var wl := get_node_or_null("WorldLighting")
	if wl:
		# Hidden, not freed: WorldLighting keeps driving them every frame.
		var old := wl.get_node_or_null("Lamps") as Node3D
		if old:
			old.visible = false
		var mist := wl.get_node_or_null("GroundMist") as FogVolume
		if mist:
			mist.size = Vector3(116, 2.2, 124)   # the casino with its hallways, garage to vault
			wl.set("_mist_home", Vector3(0, 0.6, -19))
			var thin := mist.material.duplicate() as FogMaterial
			thin.density = 0.22
			thin.albedo = Color(0.75, 0.72, 0.68)
			mist.material = thin
		var moon := wl.get_node_or_null("Moon") as DirectionalLight3D
		if moon:
			moon.light_volumetric_fog_energy = 1.2
		var we := wl.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we:
			var env := we.environment.duplicate() as Environment
			env.fog_density = 0.009
			env.fog_light_color = Color(0.06, 0.052, 0.048)
			env.fog_height_density = 0.15
			env.volumetric_fog_density = 0.014
			env.volumetric_fog_albedo = Color(0.72, 0.68, 0.64)
			env.sdfgi_bounce_feedback = 0.75
			env.sdfgi_energy = 1.6
			env.tonemap_exposure = 2.0
			we.environment = env
	super()
