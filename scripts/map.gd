extends Node3D
## Map root. If the navmesh hasn't been baked in the editor, bake it at
## startup so zombies can still find their way around. Baking in the editor
## (select NavigationRegion3D > Bake NavigationMesh) is better: it's instant
## at runtime and you can see it.
## It also starts the rounds (RoundManager.begin), which spawn zombies at the
## ZombieSpawns markers.

@onready var _nav_region: NavigationRegion3D = $NavigationRegion3D


func _ready() -> void:
	RoundManager.begin(self)
	var nav_mesh := _nav_region.navigation_mesh
	# The navmesh is baked at 10 cm cells so the 1.4 m doorways stay open after
	# the agent margin. The map must use the same cell size, set before the mesh
	# reaches it: a map with coarser cells drops the mesh's polygons.
	var map := _nav_region.get_navigation_map()
	NavigationServer3D.map_set_cell_size(map, nav_mesh.cell_size)
	NavigationServer3D.map_set_cell_height(map, nav_mesh.cell_height)
	NavigationServer3D.map_force_update(map)
	if nav_mesh and nav_mesh.get_polygon_count() == 0:
		push_warning("Navmesh not baked; baking at runtime. Bake it in the editor to skip this.")
		# CSG builds its mesh late, so wait a couple of frames before baking.
		await get_tree().physics_frame
		await get_tree().physics_frame
		_nav_region.bake_navigation_mesh(false)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_hand_navmesh_to_server()


## The runtime bake fills in the region's NavigationMesh, but the navigation
## server keeps the empty one it was given at load (even when handed over the
## moment the bake finishes, hence the wait): every path query came back empty,
## so zombies went straight at the player, through tables and walls, and
## crawlers wedged themselves there. Hand the baked mesh over.
func _hand_navmesh_to_server() -> void:
	var nav_mesh := _nav_region.navigation_mesh
	NavigationServer3D.region_set_navigation_mesh(_nav_region.get_rid(), nav_mesh)
	# Baking fills the mesh in place, which the region doesn't pick up on its
	# own: without this the navigation server had no polygons at all and every
	# zombie walked straight at the player.
	_nav_region.navigation_mesh = null
	_nav_region.navigation_mesh = nav_mesh
