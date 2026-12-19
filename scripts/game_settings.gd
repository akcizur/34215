extends RefCounted
class_name GameSettings
## Persistent, audio-free game settings.

const SETTINGS_PATH := "user://34215_settings.cfg"

const DEFAULTS := {
	"camera_preset": "SHOULDER",
	"mouse_sensitivity": 0.0022,
	"invert_camera_y": false,
	"show_debug_hud": false,
	"fullscreen": false
}


static func load_settings() -> Dictionary:
	var values: Dictionary = DEFAULTS.duplicate(true)
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return values

	for key in DEFAULTS.keys():
		values[key] = config.get_value("game", key, DEFAULTS[key])
	return values


static func save_settings(values: Dictionary) -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)

	for key in DEFAULTS.keys():
		config.set_value("game", key, values.get(key, DEFAULTS[key]))

	config.save(SETTINGS_PATH)
