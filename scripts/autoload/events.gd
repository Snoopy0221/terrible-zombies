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
signal player_died

# Rounds
signal round_started(round_number: int, zombie_count: int)
signal round_cleared(round_number: int)

# World
## Loud actions call this; zombies inside the radius go Alert and path to it.
signal noise_emitted(position: Vector3, radius: float, source: Node)
