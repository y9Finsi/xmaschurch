extends Node
## UI preferences never enter GameState or any campaign save.
const FILE := "user://xmaschurch-ui.cfg"
const TEXT_SPEED_DEFAULT := 1.0
const TEXT_SPEED_MIN := .50
const TEXT_SPEED_MAX := 1.50
var sound := 1.0
var look := 1.0
var text_scale := 1.0
var text_speed := TEXT_SPEED_DEFAULT
var aim := true
var storage_path := FILE
signal changed


func _ready() -> void:
	load_preferences()


func load_preferences() -> void:
	var config := ConfigFile.new()
	if config.load(storage_path) == OK:
		sound = clampf(config.get_value("audio", "master", sound), 0.0, 1.0)
		look = clampf(config.get_value("input", "mouse", look), .5, 1.75)
		text_scale = clampf(config.get_value("display", "text", text_scale), .85, 1.3)
		text_speed = clampf(config.get_value("display", "text_speed", TEXT_SPEED_DEFAULT), TEXT_SPEED_MIN, TEXT_SPEED_MAX)
		aim = bool(config.get_value("display", "aim", aim))
		_apply_audio()


func save() -> void:
	_apply_audio()
	changed.emit()
	var config := ConfigFile.new()
	config.set_value("audio", "master", sound)
	config.set_value("input", "mouse", look)
	config.set_value("display", "text", text_scale)
	config.set_value("display", "text_speed", text_speed)
	config.set_value("display", "aim", aim)
	if config.save(storage_path) != OK:
		push_warning("UI preferences could not be saved")


func _apply_audio() -> void:
	var master := AudioServer.get_bus_index("Master")
	if master >= 0:
		AudioServer.set_bus_mute(master, sound < 0.005)
		AudioServer.set_bus_volume_db(master, linear_to_db(maxf(sound, .005)))
