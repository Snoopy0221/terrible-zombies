extends "res://scripts/map.gd"
## The casino map (scenes/casino.tscn). Built by scripts/dev/build_casino_map.gd
## from the Blender blockout: rebuild with
##   godot --headless --path . --script res://scripts/dev/build_casino_map.gd
## Same as map.gd, plus: drops the old map's street lamps from WorldLighting
## (the casino has its own, under CasinoLamps) and spreads the ground mist over
## the casino's footprint. Indoors the air is thinner and warmer than on the street
## map, so the far side of a big room still reads.

## North of this (the main floor and beyond) the moon is switched off.
const MOON_UNTIL_Z := -18.0
## The moon's shadow map (Godot's default is 4096). Its patches are few and soft-edged.
const MOON_SHADOW_SIZE := 2048
const StaticShadows := preload("res://scripts/world/static_shadows.gd")

var _moon: DirectionalLight3D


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
			env.sdfgi_energy = 1.9
			# The fourth, widest ring of bounced light starts 50 m out: nothing you can see is lit by it.
			env.sdfgi_cascades = 3
			env.tonemap_exposure = 2.0
			we.environment = env
	super()
	_draw_less()


## The same picture for less work: walls that hide what's behind them, a moon whose
## shadows are drawn at the size they show at, StaticShadows, and the moon's switch below.
func _draw_less() -> void:
	if DisplayServer.get_name() == "headless":
		return
	get_viewport().use_occlusion_culling = true   # by WallOccluder, from build_casino_map.gd
	RenderingServer.directional_shadow_atlas_set_size(MOON_SHADOW_SIZE, true)
	# The walls (CSG) build their mesh, and the corpses take their poses, in the first frames.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var shadows := StaticShadows.new()
	shadows.name = "StaticShadows"
	add_child(shadows)
	shadows.build($NavigationRegion3D/Geometry, [$NavigationRegion3D/Props, $Decor, $Corpses] as Array[Node])
	_moon = get_node_or_null("WorldLighting/Moon")
	if _moon:
		_moon.shadow_caster_mask = 0xFFFFFFFF & ~StaticShadows.INDOORS


## The moon only shines into the garage. From the main floor on, nothing it lights can be
## seen, but it would still draw the shadows of the building and of every zombie each frame.
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d() if _moon else null
	if camera:
		_moon.visible = camera.global_position.z > MOON_UNTIL_Z
