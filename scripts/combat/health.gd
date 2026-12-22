class_name Health
extends Node
## Reusable health pool for the player, barricades and props.
## (Zombies use per-region HP instead; see zombie.gd.)

signal changed(current: float, maximum: float)
signal died

@export var max_health := 100.0

var current := 0.0
var is_dead := false


func _ready() -> void:
	reset()


func reset() -> void:
	current = max_health
	is_dead = false
	changed.emit(current, max_health)


func damage(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current = maxf(current - amount, 0.0)
	changed.emit(current, max_health)
	if current <= 0.0:
		is_dead = true
		died.emit()


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current = minf(current + amount, max_health)
	changed.emit(current, max_health)


## A new maximum: a higher one adds the difference, a lower one caps what's left.
func set_maximum(maximum: float) -> void:
	var extra := maximum - max_health
	max_health = maximum
	if not is_dead:
		current = clampf(current + maxf(extra, 0.0), 0.0, max_health)
	changed.emit(current, max_health)
