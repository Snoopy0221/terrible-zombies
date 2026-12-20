class_name WeaponDef
extends Resource
## One weapon = one .tres file in res://resources/weapons/.
## Create one in the FileSystem dock: New Resource > WeaponDef.

enum Type { MELEE, GUN, THROWABLE }

@export var display_name := "Weapon"
@export var type: Type = Type.GUN
@export var hit_kind: Hit.Kind = Hit.Kind.BULLET
@export var damage := 25.0
@export var impulse := 3.0
@export var fire_rate := 4.0           ## shots or swings per second
@export var max_range := 60.0             ## metres (melee: reach)
@export var pellets := 1               ## shotguns > 1
@export var spread_degrees := 0.0        ## hip-fire spread
## Aiming down the sights (guns only).
@export var ads_fov := 65.0             ## camera FOV when fully aimed (hip FOV is the camera's own)
@export var ads_time := 0.18           ## seconds to go from hip to fully aimed
@export var ads_spread_multiplier := 0.2  ## spread when aimed = spread_degrees * this
@export var magazine_size := 12          ## rounds per magazine
@export var reserve_ammo := 60           ## spare rounds carried (not counting the loaded magazine)
@export var reload_time := 1.4
@export var stamina_cost := 0.0        ## melee swings and throws
@export var noise_radius := 30.0
@export var price := 0                 ## for the between-round shop
