extends Node
## The player's own settings and records (autoload "GameSettings"), kept in
## user://settings.cfg between games. The main menu changes them; the player
## reads sensitivity and field of view when it spawns, WorldLighting the quality
## when a map loads.

const PATH := "user://settings.cfg"
const BASE_SENSITIVITY := 4.0   ## the slider value that means "as the game was tuned"

## What the menu offers as frames a second at most; 0 = as many as the screen shows.
const FPS_LIMITS: Array[int] = [60, 90, 120, 0]

var sensitivity := BASE_SENSITIVITY   ## 1..10
var fov := 80.0                       ## degrees, 60..110
var fps_limit := 90                   ## one of FPS_LIMITS: past it the graphics card rests
var quality := 2                      ## WorldLighting.Quality: 0 low, 1 medium, 2 high
var volume := 80.0                    ## master volume, 0..100
var path := PATH                      ## dev checks point this elsewhere
var best_round := 0                   ## highest round reached, any mode
var total_xp := 0                     ## all XP ever earned (levels: Progress)
var last_ip := "127.0.0.1"            ## the last host joined from the menu


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		sensitivity = cfg.get_value("controls", "sensitivity", sensitivity)
		fov = cfg.get_value("video", "fov", fov)
		fps_limit = cfg.get_value("video", "fps_limit", fps_limit)
		if not FPS_LIMITS.has(fps_limit):
			fps_limit = 90
		quality = clampi(cfg.get_value("video", "quality", quality), 0, 2)
		volume = cfg.get_value("audio", "volume", volume)
		best_round = cfg.get_value("records", "best_round", best_round)
		total_xp = cfg.get_value("records", "total_xp", total_xp)
		last_ip = cfg.get_value("coop", "last_ip", last_ip)
	apply_volume()
	apply_fps_limit()
	Events.round_started.connect(func(number: int, _count: int) -> void:
		if number > best_round:
			best_round = number
			save())


## Multiplier for the player's mouse sensitivity.
func sensitivity_scale() -> float:
	return sensitivity / BASE_SENSITIVITY


func apply_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.001) / 100.0))
	AudioServer.set_bus_mute(bus, volume <= 0.0)


func apply_fps_limit() -> void:
	Engine.max_fps = fps_limit


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "fps_limit", fps_limit)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("records", "best_round", best_round)
	cfg.set_value("records", "total_xp", total_xp)
	cfg.set_value("coop", "last_ip", last_ip)
	cfg.save(path)
