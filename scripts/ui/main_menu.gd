extends Control
## Studio Tactical Main Menu with key art, mission preview thumbnails, Internet Co-op Lobby,
## styled military buttons with audio feedback, settings, and controls.

const THUMBS := {
	"m01_daybreak": "res://assets/ui/thumb_daybreak.png",
	"m02_ironclad": "res://assets/ui/thumb_ironclad.png",
	"m03_blackout": "res://assets/ui/thumb_blackout.png",
}

@onready var mission_cards_box: VBoxContainer = %MissionCards
@onready var play_btn: Button = %PlayButton
@onready var mp_btn: Button = %MultiplayerButton
@onready var difficulty_btn: OptionButton = %DifficultyOption
@onready var settings_panel: PanelContainer = %SettingsPanel
@onready var controls_panel: PanelContainer = %ControlsPanel
@onready var mp_panel: PanelContainer = %MultiplayerPanel

@onready var sens_slider: HSlider = %SensSlider
@onready var sens_val: Label = %SensValue
@onready var fov_slider: HSlider = %FovSlider
@onready var fov_val: Label = %FovValue
@onready var master_slider: HSlider = %MasterSlider
@onready var sfx_slider: HSlider = %SfxSlider
@onready var invert_check: CheckButton = %InvertYCheck
@onready var third_person_check: CheckButton = %ThirdPersonCheck
@onready var touch_option: OptionButton = %TouchOption

@onready var mp_status_label: Label = %MpStatusLabel
@onready var mp_room_input: LineEdit = %MpRoomInput
@onready var mp_code_display: Label = %MpCodeDisplay


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	settings_panel.visible = false
	controls_panel.visible = false
	mp_panel.visible = false
	_populate_difficulty()
	_populate_touch_modes()
	_populate_mission_cards()
	_sync_settings_ui()
	_bind_hover_sfx(self)

	play_btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		GameManager.start_mission(0)
	)
	mp_btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		settings_panel.visible = false
		controls_panel.visible = false
		mp_panel.visible = not mp_panel.visible
	)
	%SettingsButton.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		controls_panel.visible = false
		mp_panel.visible = false
		settings_panel.visible = not settings_panel.visible
	)
	%ControlsButton.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		settings_panel.visible = false
		mp_panel.visible = false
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
	%CloseMpBtn.pressed.connect(func() -> void:
		mp_panel.visible = false
		AudioManager.play_ui("ui_click")
	)

	# Multiplayer lobby actions
	%HostRoomBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		var code := MultiplayerManager.host_room()
		mp_code_display.text = "ROOM CODE: %s  (Share with friend!)" % code
		DisplayServer.clipboard_set(code)
	)
	%JoinRoomBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		var code := mp_room_input.text.strip_edges()
		if not code.is_empty():
			MultiplayerManager.join_room(code)
	)
	%DisconnectMpBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		MultiplayerManager.disconnect_mp()
		mp_code_display.text = "ROOM CODE: —"
	)
	%DeployCoopBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		GameManager.start_mission(0)
	)
	MultiplayerManager.status_changed.connect(func(st: String, code: String, _peers: int) -> void:
		mp_status_label.text = "STATUS: " + st
		if not code.is_empty():
			mp_code_display.text = "ROOM CODE: %s" % code
	)

	# Settings bindings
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
	third_person_check.toggled.connect(func(pressed: bool) -> void:
		SettingsManager.third_person_default = pressed
	)
	touch_option.item_selected.connect(func(idx: int) -> void:
		SettingsManager.touch_controls_mode = idx
		SettingsManager.settings_changed.emit()
	)


func _bind_hover_sfx(n: Node) -> void:
	if n is Button:
		(n as Button).mouse_entered.connect(func() -> void:
			AudioManager.play_ui("ui_hover", -8.0, 0.04)
		)
	for c in n.get_children():
		_bind_hover_sfx(c)


func _populate_difficulty() -> void:
	difficulty_btn.clear()
	difficulty_btn.add_item("RECRUIT (EASY)", 0)
	difficulty_btn.add_item("REGULAR (NORMAL)", 1)
	difficulty_btn.add_item("VETERAN (HARD)", 2)
	difficulty_btn.selected = SettingsManager.difficulty


func _populate_touch_modes() -> void:
	touch_option.clear()
	touch_option.add_item("AUTO (MOBILE / TOUCH)", 0)
	touch_option.add_item("ALWAYS ON", 1)
	touch_option.add_item("OFF", 2)
	touch_option.selected = SettingsManager.touch_controls_mode


func _make_btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = 3
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.corner_radius_top_left = 3
	s.corner_radius_top_right = 3
	s.corner_radius_bottom_right = 3
	s.corner_radius_bottom_left = 3
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _populate_mission_cards() -> void:
	for c in mission_cards_box.get_children():
		c.queue_free()

	for i in range(GameManager.missions.size()):
		var m := GameManager.missions[i]
		var card := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.07, 0.09, 0.12, 0.88)
		style.border_color = Color(0.94, 0.70, 0.22, 0.9)
		style.border_width_left = 4
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		style.content_margin_left = 12
		style.content_margin_right = 14
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		style.corner_radius_top_right = 4
		style.corner_radius_bottom_right = 4
		card.add_theme_stylebox_override("panel", style)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		# Mission preview thumbnail
		var mid := str(m.get("mission_id"))
		var tp: String = THUMBS.get(mid, "")
		if not tp.is_empty() and ResourceLoader.exists(tp):
			var thumb := TextureRect.new()
			thumb.texture = load(tp) as Texture2D
			thumb.custom_minimum_size = Vector2(168, 94)
			thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			row.add_child(thumb)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)

		var header := Label.new()
		header.text = "0%d  //  %s  [%s]" % [i + 1, str(m.get("codename")), str(m.get("time_of_day"))]
		header.add_theme_color_override("font_color", Color(0.98, 0.76, 0.28))
		header.add_theme_font_size_override("font_size", 17)
		info.add_child(header)

		var loc := Label.new()
		loc.text = "%s — %s" % [str(m.get("location")), str(m.get("briefing"))]
		loc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		loc.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94))
		loc.add_theme_font_size_override("font_size", 12)
		info.add_child(loc)

		var btn := Button.new()
		btn.text = "DEPLOY ▶"
		btn.custom_minimum_size = Vector2(108, 48)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.add_theme_color_override("font_color", Color(0.06, 0.07, 0.09))
		btn.add_theme_stylebox_override("normal", _make_btn_style(Color(0.92, 0.66, 0.18), Color(1.0, 0.85, 0.42)))
		btn.add_theme_stylebox_override("hover", _make_btn_style(Color(1.0, 0.78, 0.28), Color(1.0, 0.94, 0.65)))
		btn.add_theme_stylebox_override("pressed", _make_btn_style(Color(0.76, 0.50, 0.12), Color(0.95, 0.75, 0.3)))
		var idx := i
		btn.mouse_entered.connect(func() -> void: AudioManager.play_ui("ui_hover", -8.0, 0.04))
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
	third_person_check.button_pressed = SettingsManager.third_person_default
	touch_option.selected = SettingsManager.touch_controls_mode
