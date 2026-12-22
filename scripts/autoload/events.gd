extends Node
## Global signal bus (autoload: Events). Systems emit and listen here
## instead of holding references to each other.

# Combat
signal hit_applied(target: Node, hit: Hit)
signal zombie_knocked_down(zombie: Node)
signal zombie_killed(zombie: Node, hit: Hit)
signal limb_lost(zombie: Node, region: Hit.Region)

# Player
signal player_health_changed(current: float, maximum: float)
signal player_stamina_changed(current: float, maximum: float)
## Gun ammo changed (shot, reload started/finished, refill).
signal ammo_changed(in_magazine: int, reserve: int, reloading: bool)
signal player_died
## The player switched guns (also emitted once at the start). For the HUD.
signal weapon_changed(weapon: WeaponDef)

# Rounds
signal round_started(round_number: int, zombie_count: int)
## A round ended: every zombie in it is dead. next_in = seconds of break.
signal round_ended(round_number: int, next_in: float)
## Kills, alive count or remaining count changed (for the HUD).
signal round_progress(remaining: int, alive: int)

# World
## Loud actions call this; zombies inside the radius go Alert and path to it.
signal noise_emitted(position: Vector3, radius: float, source: Node)

# Points
## The player's points changed. delta > 0 earned, < 0 spent; reason for the HUD.
signal points_changed(total: int, delta: int, reason: StringName)

# Perks
## The player got or lost a perk (an id from PerkCard.PERKS). For the HUD.
signal perk_gained(id: StringName)
signal perk_lost(id: StringName)
