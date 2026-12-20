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
	NavigationServer3D.region_set_navigation_mesh(_nav_region.get_rid(), _nav_region.navigation_mesh)
