extends Control
## Tactical military Main Menu with campaign mission select, difficulty, settings, and controls.

@onready var mission_cards_box: VBoxContainer = %MissionCards
@onready var play_btn: Button = %PlayButton
@onready var difficulty_btn: OptionButton = %DifficultyOption
@onready var settings_panel: PanelContainer = %SettingsPanel
@onready var controls_panel: PanelContainer = %ControlsPanel
@onready var sens_slider: HSlider = %SensSlider
@onready var sens_val: Label = %SensValue
@onready var fov_slider: HSlider = %FovSlider
@onready var fov_val: Label = %FovValue
@onready var master_slider: HSlider = %MasterSlider
@onready var sfx_slider: HSlider = %SfxSlider
@onready var invert_check: CheckButton = %InvertYCheck


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	settings_panel.visible = false
	controls_panel.visible = false
	_populate_difficulty()
	_populate_mission_cards()
	_sync_settings_ui()

	play_btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		GameManager.start_mission(0)
	)
	%SettingsButton.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		controls_panel.visible = false
		settings_panel.visible = not settings_panel.visible
	)
	%ControlsButton.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		settings_panel.visible = false
		controls_panel.visible = not controls_panel.visible
	)
	%QuitButton.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		get_tree().quit()
	)
	%CloseSettingsBtn.pressed.connect(func() -> void:
		SettingsManager.save_settings()
		settings_panel.visible = false
		AudioManager.play_ui("ui_click")
	)
	%CloseControlsBtn.pressed.connect(func() -> void:
		controls_panel.visible = false
		AudioManager.play_ui("ui_click")
	)

	difficulty_btn.item_selected.connect(func(idx: int) -> void:
		SettingsManager.difficulty = idx
		SettingsManager.save_settings()
		AudioManager.play_ui("ui_click")
	)
	sens_slider.value_changed.connect(func(val: float) -> void:
		SettingsManager.mouse_sensitivity = val
		sens_val.text = "%.4f" % val
	)
	fov_slider.value_changed.connect(func(val: float) -> void:
		SettingsManager.fov = val
		fov_val.text = "%d°" % int(val)
	)
	master_slider.value_changed.connect(func(val: float) -> void:
		SettingsManager.master_volume = val
		SettingsManager.apply_audio_settings()
	)
	sfx_slider.value_changed.connect(func(val: float) -> void:
		SettingsManager.sfx_volume = val
		SettingsManager.apply_audio_settings()
	)
	invert_check.toggled.connect(func(pressed: bool) -> void:
		SettingsManager.invert_y = pressed
	)


func _populate_difficulty() -> void:
	difficulty_btn.clear()
	difficulty_btn.add_item("RECRUIT (EASY)", 0)
	difficulty_btn.add_item("REGULAR (NORMAL)", 1)
	difficulty_btn.add_item("VETERAN (HARD)", 2)
	difficulty_btn.selected = SettingsManager.difficulty


func _populate_mission_cards() -> void:
	for c in mission_cards_box.get_children():
		c.queue_free()

	for i in range(GameManager.missions.size()):
		var m := GameManager.missions[i]
		var card := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.11, 0.13, 0.16, 0.92)
		style.border_color = Color(0.88, 0.66, 0.22, 0.85) if i <= GameManager.unlocked_mission_index else Color(0.32, 0.36, 0.42, 0.6)
		style.border_width_left = 4
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		style.content_margin_left = 14
		style.content_margin_right = 14
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		style.corner_radius_top_right = 4
		style.corner_radius_bottom_right = 4
		card.add_theme_stylebox_override("panel", style)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)

		var header := Label.new()
		header.text = "0%d  //  %s  [%s]" % [i + 1, str(m.get("codename")), str(m.get("time_of_day"))]
		header.add_theme_color_override("font_color", Color(0.95, 0.74, 0.28))
		header.add_theme_font_size_override("font_size", 18)
		info.add_child(header)

		var loc := Label.new()
		loc.text = "%s — %s" % [str(m.get("location")), str(m.get("briefing"))]
		loc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		loc.add_theme_color_override("font_color", Color(0.82, 0.86, 0.90))
		loc.add_theme_font_size_override("font_size", 12)
		info.add_child(loc)

		var btn := Button.new()
		btn.text = "DEPLOY"
		btn.custom_minimum_size = Vector2(96, 44)
		var locked := false  # Allow direct deployment to any mission for testing & replayability
		btn.disabled = locked
		var idx := i
		btn.pressed.connect(func() -> void:
			AudioManager.play_ui("ui_click")
			GameManager.start_mission(idx)
		)
		row.add_child(btn)
		mission_cards_box.add_child(card)


func _sync_settings_ui() -> void:
	sens_slider.value = SettingsManager.mouse_sensitivity
	sens_val.text = "%.4f" % SettingsManager.mouse_sensitivity
	fov_slider.value = SettingsManager.fov
	fov_val.text = "%d°" % int(SettingsManager.fov)
	master_slider.value = SettingsManager.master_volume
	sfx_slider.value = SettingsManager.sfx_volume
	invert_check.button_pressed = SettingsManager.invert_y
