class_name PlayerPerks
extends Node
## The perks this machine's player has (ids from PerkCard.PERKS), and what they do:
##   full_house   more health: Config.perk_full_house_hits zombie hits to go down
##   quick_deal   reloads take Config.perk_reload_scale of the time
##   loaded_dice  every hit on a zombie does Config.perk_damage_scale times the damage
##   rebuy        going down isn't the end: you get back up by yourself (Player)
## You lose them all when you go down. The player makes one of these as its
## child "Perks". The HUD and co-op follow Events.perk_gained / perk_lost.

var _owned := {}             ## id -> true
var health: Health


func has(id: StringName) -> bool:
	return _owned.has(id)


func gain(id: StringName) -> void:
	if not PerkCard.PERKS.has(id) or has(id):
		return
	_owned[id] = true
	if id == &"full_house":
		_update_health()
	Events.perk_gained.emit(id)


func lose_all() -> void:
	var had := _owned.keys()
	_owned.clear()
	if had.has(&"full_house"):
		_update_health()
	for id: StringName in had:
		Events.perk_lost.emit(id)


func reload_scale() -> float:
	return Config.perk_reload_scale if has(&"quick_deal") else 1.0


func damage_scale() -> float:
	return Config.perk_damage_scale if has(&"loaded_dice") else 1.0


## Every zombie hit does the same damage (Config.player_hits_to_die), so the
## perk's health is worked out from how many of those it should take.
func _update_health() -> void:
	var maximum := Config.player_max_health
	if has(&"full_house"):
		var per_hit := ceilf(Config.player_max_health / maxf(Config.player_hits_to_die, 1))
		maximum = maxf(per_hit * Config.perk_full_house_hits, maximum)
	health.set_maximum(maximum)
