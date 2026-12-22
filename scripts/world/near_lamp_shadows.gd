class_name NearLampShadows
extends Node
## The casino's lamps don't cast shadows (all of them would cost too much), so
## the few nearest the local player do, handed on as they move. That's what
## throws the player's own shadow (PlayerPuppet, shadow_only) and everything
## around them onto the floor and walls. Net adds one to each map.

const COUNT := 3            ## lamps casting shadows at once
const REACH := 4.0          ## a lamp counts if the player is within its range plus this
const CHECK_EVERY := 0.4    ## seconds between re-picks

var _lamps: Array[Light3D] = []
var _t := 0.0


func _ready() -> void:
	for l: Light3D in get_parent().find_children("*", "Light3D", true, false):
		# The map's own lamps: not ones that already cast shadows (flashlights,
		# the moon), not small glows.
		if l is DirectionalLight3D or l.shadow_enabled:
			continue
		var reach: float = l.omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
		if reach >= 3.0:
			l.shadow_bias = 0.08
			_lamps.append(l)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = CHECK_EVERY
	var p := Net.local_player()
	if p == null:
		return
	var at := p.global_position + Vector3.UP
	var near: Array = []
	for l in _lamps:
		if not is_instance_valid(l) or not l.is_visible_in_tree():
			continue
		var reach: float = l.omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
		var d := l.global_position.distance_to(at)
		if d < reach + REACH:
			near.append([d, l])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var on := {}
	for i in mini(COUNT, near.size()):
		on[near[i][1]] = true
	for l in _lamps:
		# Only on a change: setting it again makes the renderer look up afresh what the lamp
		# lights and draw its shadow anew, for every lamp in the casino at once.
		if is_instance_valid(l) and l.shadow_enabled != on.has(l):
			l.shadow_enabled = on.has(l)
