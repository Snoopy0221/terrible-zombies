class_name ZombieDef
extends Resource
## One zombie archetype = one .tres file in res://resources/zombies/
## (Shambler, Runner, Brute to start).

@export var display_name := "Shambler"
@export var mass_multiplier := 1.0     ## scales knockdown threshold and crush resistance
@export var base_health := 100.0       ## split across body regions via Config.region_hp_fraction
@export var move_speed := 2.2
@export var attack_damage := 15.0      ## unused: every hit is 1 / Config.player_hits_to_die of max health
@export var attack_range := 1.4
@export var attack_cooldown := 1.2
@export var can_throw_props := false   ## Brute
@export var points_on_kill := 60
## Looks this archetype spawns with, one picked at random per zombie
## (res://resources/zombies/looks/). Empty = the plain graybox look.
@export var looks: Array[ZombieLook] = []
