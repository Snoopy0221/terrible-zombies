class_name HitTurns
extends RefCounted
## Zombies take turns hitting one player: at most one hit every
## Config.player_hit_gap seconds, and whoever has waited longest goes next.
## Each player (and, on a co-op host, each guest's figure) has one.

const STALE := 15          ## physics frames without asking before a zombie loses its place

var _next := 0             # physics frame from which someone can hit again
var _waiting := {}         # zombie's instance id: [frame it started waiting, frame it last asked]


## `who` is ready to land a swipe. True: it's their turn, land it now.
func ask(who: Node) -> bool:
	var now := Engine.get_physics_frames()
	var id := who.get_instance_id()
	var since: int = _waiting[id][0] if _waiting.has(id) else now
	_waiting[id] = [since, now]
	if now < _next:
		return false
	for other: int in _waiting.keys():
		if now - int(_waiting[other][1]) > STALE:
			_waiting.erase(other)   # it fell, died or lost its reach
		elif other != id and int(_waiting[other][0]) < since:
			return false
	_waiting.erase(id)
	return true


## A hit landed: the next one has to wait.
func landed() -> void:
	_next = Engine.get_physics_frames() + roundi(Config.player_hit_gap * Engine.physics_ticks_per_second)
