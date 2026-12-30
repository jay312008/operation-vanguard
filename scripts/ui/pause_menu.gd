extends CanvasLayer
## Pause overlay with resume, restart, inline sensitivity/FOV/volume settings, and main menu exit.

@onready var root_panel: Control = %PauseRoot
@onready var sens_slider: HSlider = %SensSlider
@onready var fov_slider: HSlider = %FovSlider
@onready var sfx_slider: HSlider = %SfxSlider


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root_panel.visible = false
	sens_slider.value = SettingsManager.mouse_sensitivity
	fov_slider.value = SettingsManager.fov
	sfx_slider.value = SettingsManager.sfx_volume

	%ResumeBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		SettingsManager.save_settings()
		_set_open(false)
	)
	%RestartBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		_set_open(false)
		GameManager.restart_current_mission()
	)
	%MenuBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		SettingsManager.save_settings()
		_set_open(false)
		GameManager.return_to_main_menu()
	)
	sens_slider.value_changed.connect(func(v: float) -> void:
		SettingsManager.mouse_sensitivity = v
	)
	fov_slider.value_changed.connect(func(v: float) -> void:
		SettingsManager.fov = v
		SettingsManager.settings_changed.emit()
	)
	sfx_slider.value_changed.connect(func(v: float) -> void:
		SettingsManager.sfx_volume = v
		SettingsManager.apply_audio_settings()
	)


func _unhandled_input(event: InputEvent) -> void:
	if not GameManager.is_mission_active:
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_set_open(not GameManager.is_paused)


func toggle_pause() -> void:
	_set_open(not root_panel.visible)


func _set_open(open: bool) -> void:
	root_panel.visible = open
	GameManager.set_paused(open)
