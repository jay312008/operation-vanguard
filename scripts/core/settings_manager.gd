extends Node
## Persistent user settings (mouse sensitivity, FOV, audio buses, difficulty).

signal settings_changed()

const CONFIG_PATH := "user://settings.cfg"

var mouse_sensitivity: float = 0.0022
var ads_sensitivity_mult: float = 0.55
var fov: float = 75.0
var invert_y: bool = false
var master_volume: float = 0.85
var sfx_volume: float = 0.90
var ui_volume: float = 0.80
var difficulty: int = 1  # 0 = Recruit, 1 = Regular, 2 = Veteran
var third_person_default: bool = false
var touch_controls_mode: int = 0  # 0 = Auto, 1 = Always On, 2 = Off
var hud_button_scale: float = 1.25


func _ready() -> void:
	load_settings()
	apply_audio_settings()


func apply_audio_settings() -> void:
	_set_bus_linear("Master", master_volume)
	_set_bus_linear("SFX", sfx_volume)
	_set_bus_linear("Weapons", 1.0)
	_set_bus_linear("UI", ui_volume)


func _set_bus_linear(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped := clampf(linear, 0.0001, 1.0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(clamped))
	AudioServer.set_bus_mute(idx, linear <= 0.001)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "ads_sensitivity_mult", ads_sensitivity_mult)
	cfg.set_value("controls", "invert_y", invert_y)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "ui_volume", ui_volume)
	cfg.set_value("gameplay", "difficulty", difficulty)
	cfg.set_value("gameplay", "third_person_default", third_person_default)
	cfg.set_value("gameplay", "touch_controls_mode", touch_controls_mode)
	cfg.set_value("gameplay", "hud_button_scale", hud_button_scale)
	cfg.save(CONFIG_PATH)
	apply_audio_settings()
	settings_changed.emit()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	mouse_sensitivity = float(cfg.get_value("controls", "mouse_sensitivity", mouse_sensitivity))
	ads_sensitivity_mult = float(cfg.get_value("controls", "ads_sensitivity_mult", ads_sensitivity_mult))
	invert_y = bool(cfg.get_value("controls", "invert_y", invert_y))
	fov = clampf(float(cfg.get_value("video", "fov", fov)), 60.0, 105.0)
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", master_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
	ui_volume = clampf(float(cfg.get_value("audio", "ui_volume", ui_volume)), 0.0, 1.0)
	difficulty = clampi(int(cfg.get_value("gameplay", "difficulty", difficulty)), 0, 2)
	third_person_default = bool(cfg.get_value("gameplay", "third_person_default", false))
	touch_controls_mode = clampi(int(cfg.get_value("gameplay", "touch_controls_mode", 0)), 0, 2)
	hud_button_scale = clampf(float(cfg.get_value("gameplay", "hud_button_scale", 1.25)), 0.75, 1.65)


func get_difficulty_label() -> String:
	match difficulty:
		0:
			return "RECRUIT"
		2:
			return "VETERAN"
		_:
			return "REGULAR"
