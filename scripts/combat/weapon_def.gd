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
## > 0: a reload from an empty magazine takes this long instead (chambering a round).
@export var empty_reload_time := 0.0
@export var stamina_cost := 0.0        ## melee swings and throws
@export var noise_radius := 30.0
@export var price := 0                 ## for the between-round shop
## Hold the trigger to keep firing at fire_rate (Acid Spitter). false = one shot per click.
@export var automatic := false
## > 0: fires a projectile at this speed (m/s) instead of a hitscan ray (Meat Slinger).
@export var projectile_speed := 0.0
@export var projectile_gravity := 9.8    ## m/s² pulling the projectile down
## > 0: the projectile bursts on impact and hits everything within this radius (metres).
@export var blast_radius := 0.0
## Damage and impulse at the blast's edge, as a fraction of the centre (1 = no falloff).
@export var blast_edge_fraction := 0.3
## Viewmodel for guns with their own scene (a GunView); null = built into player.tscn (pistol).
@export var viewmodel: PackedScene
## Bloom (automatic guns): extra spread added while the trigger is held,
## reaching full after bloom_time seconds and easing off on release.
@export var bloom_spread_degrees := 0.0
@export var bloom_time := 0.5
## Wonder weapons: damage = damage * (zombie health multiplier ^ this).
## 0 = fixed damage; 1 = keeps pace with zombie health; above 1 = pulls further
## ahead every round (1.25: relative to zombie health, 1.4x at round 10,
## 1.8x at round 20, 2.3x at round 30).
@export var round_damage_scaling := 0.0
## Wonder weapons: damage only keeps pace with zombie health up to this round
## (same shots to kill), and pulls ahead by round_damage_scaling after it.
## 1 = pulls ahead from the start.
@export var outpace_from_round := 1
## Regular guns: damage grows with the rounds, damage * (zombie health
## multiplier ^ this). 0 = fixed. Lets a gun stay usable late without the
## wonder weapons' pace (0.31: about 2.8x by round 30). Ignored when
## round_damage_scaling is set.
@export var round_damage_growth := 0.0
## Damage multiplier for hits on the head region (1 = none). Zombies' heads also
## have their own, smaller HP pool (Config.region_hp_fraction).
@export var head_multiplier := 1.0
## Damage falloff with distance (hitscan): full damage up to falloff_start metres,
## then down linearly to falloff_min_fraction of it at falloff_end and beyond.
## falloff_end <= 0 = no falloff.
@export var falloff_start := 0.0
@export var falloff_end := 0.0
@export var falloff_min_fraction := 1.0
## Shotguns that load one shell at a time (Susie): reload_time is per shell, the
## reload keeps going until the magazine is full, and firing interrupts it.
@export var reload_per_round := false
## Energy wave (Susie): besides its pellets, each shot sends a wave straight
## ahead that throws every zombie inside it. A column wave_radius metres around
## the aim line, wave_range long; impulse fades to wave_edge_fraction at the end.
@export var wave_range := 0.0             ## metres; 0 = no wave
@export var wave_radius := 0.8
@export var wave_impulse := 0.0           ## N·s, a BLAST hit (launches at Config.blast_launch_threshold and up)
@export var wave_damage := 0.0            ## damage the wave does (unless wave_kill_rounds sets it per round)
@export var wave_edge_fraction := 0.4
## Energy wave vs zombies: shots to kill = ceil(round / this) anywhere in the
## wave (10: one shot rounds 1-10, two shots 11-20, three 21-30...). Each
## hit takes that share of the zombie's full torso HP. 0 = use wave_damage.
@export var wave_kill_rounds := 0
## What the Pack-a-Punch turns this gun into (<gun>_pap.tres), or null if it can't
## be upgraded (it already is, or it's a knife). It keeps the same view model,
## which gets PackCamo's finish.
@export var upgrade: WeaponDef
