extends Node
## Player health regen: once the player has gone Config.player_regen_delay
## seconds without taking damage, they heal Config.player_regen_per_sec HP a
## second until full. Any damage restarts the wait. Instanced in the map; it
## finds the player by group, so the player script needs no changes.

var _health: Health
var _last := -1.0           # health seen last frame, to spot damage
var _since_damage := 0.0


func _physics_process(delta: float) -> void:
	if _health == null or not is_instance_valid(_health):
		var player := get_tree().get_first_node_in_group("player")
		_health = player.get_node_or_null("Health") as Health if player else null
		_last = -1.0
		_since_damage = 0.0
		if _health == null:
			return

	if _health.is_dead:
		_since_damage = 0.0
		_last = _health.current
		return
	if _last >= 0.0 and _health.current < _last:
		_since_damage = 0.0   # hurt: start the wait again
	else:
		_since_damage += delta

	if _since_damage >= Config.player_regen_delay and _health.current < _health.max_health:
		_health.heal(Config.player_regen_per_sec * delta)
	_last = _health.current
