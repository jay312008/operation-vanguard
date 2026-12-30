extends Control
## AAA Call of Duty–style Main Menu matching the user's reference layout:
## Left glass-slate button stack (01 CAMPAIGN, 02 MULTIPLAYER, 03 LOADOUT, 04 SETTINGS, 05 EXIT)
## leaving the tactical operator key art unobstructed on the right, with slide-out panels.

const THUMBS := {
	"m01_daybreak": "res://assets/ui/thumb_daybreak.png",
	"m02_ironclad": "res://assets/ui/thumb_ironclad.png",
	"m03_blackout": "res://assets/ui/thumb_blackout.png",
	"m04_sandstorm": "res://assets/ui/thumb_daybreak.png",
	"m05_frostbite": "res://assets/ui/thumb_ironclad.png",
}

@onready var campaign_panel: PanelContainer = %CampaignPanel
@onready var mission_cards_box: VBoxContainer = %MissionCards
@onready var difficulty_btn: OptionButton = %DifficultyOption
@onready var mp_panel: PanelContainer = %MultiplayerPanel
@onready var loadout_panel: PanelContainer = %LoadoutPanel
@onready var settings_panel: PanelContainer = %SettingsPanel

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
	AudioManager.play_music("menu_theme", -6.0)
	_close_all_panels()
	_populate_difficulty()
	_populate_touch_modes()
	_populate_mission_cards()
	_apply_menu_icons()
	_build_hud_size_customizer()
	_sync_settings_ui()
	_bind_hover_sfx(self)
	_build_aaa_menu()

	%CampaignBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		_toggle_panel(campaign_panel)
	)
	%MultiplayerBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		_toggle_panel(mp_panel)
	)
	%LoadoutBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		_toggle_panel(loadout_panel)
	)
	%SettingsBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		_toggle_panel(settings_panel)
	)
	%ExitBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		get_tree().quit()
	)

	%CloseCampaignBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		campaign_panel.visible = false
	)
	%CloseLoadoutBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		loadout_panel.visible = false
	)
	%CloseSettingsBtn.pressed.connect(func() -> void:
		SettingsManager.save_settings()
		settings_panel.visible = false
		AudioManager.play_ui("ui_click")
	)
	%CloseMpBtn.pressed.connect(func() -> void:
		mp_panel.visible = false
		AudioManager.play_ui("ui_click")
	)

	# Multiplayer Co-op actions
	%HostRoomBtn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		var code := MultiplayerManager.host_room()
		mp_code_display.text = "ROOM CODE: %s  (Copied!)" % code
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


func _apply_menu_icons() -> void:
	var icon_map := [
		[%CampaignBtn, "res://assets/ui/icons/aim.svg"],
		[%MultiplayerBtn, "res://assets/ui/icons/move_cmd.svg"],
		[%LoadoutBtn, "res://assets/ui/icons/fire.svg"],
		[%SettingsBtn, "res://assets/ui/icons/settings.svg"],
		[%ExitBtn, "res://assets/ui/icons/power.svg"],
	]
	for pair in icon_map:
		var btn := pair[0] as Button
		var ipath := str(pair[1])
		if btn and ResourceLoader.exists(ipath):
			btn.icon = load(ipath) as Texture2D
			btn.expand_icon = true
			btn.add_theme_constant_override("icon_max_width", 26)
			btn.add_theme_constant_override("h_separation", 12)


func _build_hud_size_customizer() -> void:
	var row_parent := touch_option.get_parent()
	var host := row_parent.get_parent() if row_parent else null
	if not host:
		return
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 6)

	var title_row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = "HUD BUTTON SIZE (LIVE PREVIEW)"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 14)
	var pct_lbl := Label.new()
	pct_lbl.text = "%d%%" % int(round(SettingsManager.hud_button_scale * 100.0))
	pct_lbl.add_theme_color_override("font_color", Color(0.96, 0.76, 0.26))
	pct_lbl.add_theme_font_size_override("font_size", 14)
	title_row.add_child(lbl)
	title_row.add_child(pct_lbl)
	wrap.add_child(title_row)

	var slider := HSlider.new()
	slider.min_value = 0.75
	slider.max_value = 1.65
	slider.step = 0.05
	slider.value = SettingsManager.hud_button_scale
	slider.custom_minimum_size = Vector2(0, 26)
	wrap.add_child(slider)

	# Live preview box showing actual circular gameplay buttons scaling in real time!
	var prev_box := PanelContainer.new()
	prev_box.custom_minimum_size = Vector2(0, 118)
	var prev_row := HBoxContainer.new()
	prev_row.alignment = BoxContainer.ALIGNMENT_CENTER
	prev_row.add_theme_constant_override("separation", 18)
	prev_box.add_child(prev_row)
	wrap.add_child(prev_box)

	host.add_child(wrap)
	if host.get_child_count() >= 2:
		host.move_child(wrap, host.get_child_count() - 2)

	var preview_btns: Array = []
	var specs := [
		["res://assets/ui/icons/fire.svg", 64, Color(0.55, 0.24, 0.08, 0.88)],
		["res://assets/ui/icons/aim.svg", 48, Color(0.08, 0.16, 0.22, 0.82)],
		["res://assets/ui/icons/reload.svg", 44, Color(0.08, 0.15, 0.20, 0.82)],
		["res://assets/ui/icons/jump.svg", 46, Color(0.08, 0.15, 0.20, 0.82)],
	]
	for sp in specs:
		var b := Button.new()
		b.disabled = true
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if ResourceLoader.exists(str(sp[0])):
			b.icon = load(str(sp[0])) as Texture2D
		var base_d: int = int(sp[1])
		var st := StyleBoxFlat.new()
		st.bg_color = sp[2]
		st.border_color = Color(0.82, 0.94, 0.98, 0.9)
		st.border_width_left = 2
		st.border_width_top = 2
		st.border_width_right = 2
		st.border_width_bottom = 2
		st.content_margin_left = 8
		st.content_margin_right = 8
		st.content_margin_top = 8
		st.content_margin_bottom = 8
		b.add_theme_stylebox_override("disabled", st)
		prev_row.add_child(b)
		preview_btns.append([b, base_d, st])

	var apply_preview := func(sc: float) -> void:
		pct_lbl.text = "%d%%" % int(round(sc * 100.0))
		for entry in preview_btns:
			var btn: Button = entry[0]
			var d := int(round(float(entry[1]) * sc))
			var st: StyleBoxFlat = entry[2]
			btn.custom_minimum_size = Vector2(d, d)
			st.corner_radius_top_left = d / 2
			st.corner_radius_top_right = d / 2
			st.corner_radius_bottom_right = d / 2
			st.corner_radius_bottom_left = d / 2

	apply_preview.call(SettingsManager.hud_button_scale)
	slider.value_changed.connect(func(v: float) -> void:
		SettingsManager.hud_button_scale = v
		apply_preview.call(v)
		SettingsManager.settings_changed.emit()
	)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_close_all_panels()


func _close_all_panels() -> void:
	campaign_panel.visible = false
	mp_panel.visible = false
	loadout_panel.visible = false
	settings_panel.visible = false


func _toggle_panel(target: PanelContainer) -> void:
	var will_show := not target.visible
	_close_all_panels()
	target.visible = will_show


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
	s.corner_radius_top_left = 2
	s.corner_radius_top_right = 2
	s.corner_radius_bottom_right = 2
	s.corner_radius_bottom_left = 2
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
		style.bg_color = Color(0.06, 0.08, 0.11, 0.90)
		style.border_color = Color(0.95, 0.72, 0.24, 0.88)
		style.border_width_left = 4
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		style.content_margin_left = 10
		style.content_margin_right = 12
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		card.add_theme_stylebox_override("panel", style)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var mid := str(m.get("mission_id"))
		var tp: String = THUMBS.get(mid, "")
		if not tp.is_empty() and ResourceLoader.exists(tp):
			var thumb := TextureRect.new()
			thumb.texture = load(tp) as Texture2D
			thumb.custom_minimum_size = Vector2(180, 102)
			thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			row.add_child(thumb)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)

		var header := Label.new()
		header.text = "0%d  //  %s  [%s]" % [i + 1, str(m.get("codename")), str(m.get("time_of_day"))]
		header.add_theme_color_override("font_color", Color(0.98, 0.78, 0.28))
		header.add_theme_font_size_override("font_size", 16)
		info.add_child(header)

		var loc := Label.new()
		loc.text = "%s — %s" % [str(m.get("location")), str(m.get("briefing"))]
		loc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		loc.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94))
		loc.add_theme_font_size_override("font_size", 12)
		info.add_child(loc)

		var btn := Button.new()
		btn.text = "DEPLOY ▶"
		btn.custom_minimum_size = Vector2(104, 46)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.add_theme_color_override("font_color", Color(0.05, 0.06, 0.08))
		btn.add_theme_stylebox_override("normal", _make_btn_style(Color(0.94, 0.68, 0.18), Color(1.0, 0.86, 0.45)))
		btn.add_theme_stylebox_override("hover", _make_btn_style(Color(1.0, 0.80, 0.30), Color(1.0, 0.95, 0.70)))
		btn.add_theme_stylebox_override("pressed", _make_btn_style(Color(0.78, 0.52, 0.12), Color(0.95, 0.75, 0.3)))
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


# ---------------------------------------------------------------- AAA menu (v6.5)
var _aaa_root: Control
var _aaa_main: Control
var _aaa_select: CampaignSelect
var _menu_btns: Array[Button] = []


func _menu_button(text: String, active: bool) -> Button:
	var b := Button.new()
	b.text = "   " + text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(340, 58)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", UIKit.TEXT if not active else Color.WHITE)
	b.add_theme_color_override("font_hover_color", UIKit.AMBER_HI)
	b.add_theme_color_override("font_pressed_color", UIKit.AMBER)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.96, 0.72, 0.2, 0.16) if active else Color(0, 0, 0, 0)
	normal.border_width_left = 6 if active else 0
	normal.border_color = UIKit.AMBER
	normal.content_margin_left = 16
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.96, 0.72, 0.2, 0.12)
	hover.border_width_left = 4
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _build_aaa_menu() -> void:
	for n in ["Background", "LeftVignette", "LeftRail", "CampaignPanel"]:
		var node := get_node_or_null(n) as CanvasItem
		if node:
			node.visible = false
	_aaa_root = Control.new()
	_aaa_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_aaa_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_aaa_root)
	move_child(_aaa_root, 0)

	# ---- main screen
	_aaa_main = Control.new()
	_aaa_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_aaa_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aaa_root.add_child(_aaa_main)
	_aaa_main.add_child(UIKit.cover_rect(load(UIKit.MENU_BG) as Texture2D))
	var sl := UIKit.scrim_left(0.9)
	sl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sl.anchor_right = 0.5
	_aaa_main.add_child(sl)
	var sb := UIKit.scrim_bottom(0.75)
	sb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sb.anchor_top = 0.8
	_aaa_main.add_child(sb)

	var col := VBoxContainer.new()
	col.position = Vector2(48, 32)
	col.add_theme_constant_override("separation", 4)
	_aaa_main.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	col.add_child(head)
	head.add_child(UIKit.chevron_logo(92))
	var tb := VBoxContainer.new()
	tb.add_theme_constant_override("separation", 0)
	head.add_child(tb)
	tb.add_child(UIKit.label("OPERATION", 38, Color.WHITE, true))
	tb.add_child(UIKit.label("VANGUARD", 38, Color.WHITE, true))
	col.add_child(UIKit.label("SQUAD OPERATIONAL COMMAND // v6.1", 13, UIKit.TEXT_DIM))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	col.add_child(gap)

	var defs := [
		["CAMPAIGN", func() -> void: _show_select(true)],
		["MULTIPLAYER", func() -> void: _toggle_panel(mp_panel)],
		["LOADOUT & CONTROLS", func() -> void: _toggle_panel(loadout_panel)],
		["SETTINGS", func() -> void: _toggle_panel(settings_panel)],
		["EXIT", func() -> void: get_tree().quit()],
	]
	for i in defs.size():
		var b := _menu_button(defs[i][0], i == 0)
		var cb: Callable = defs[i][1]
		b.pressed.connect(func() -> void:
			AudioManager.play_ui("ui_click")
			cb.call()
		)
		col.add_child(b)
		_menu_btns.append(b)

	var status := HBoxContainer.new()
	status.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	status.position = Vector2(48, 0)
	status.anchor_top = 1.0
	status.anchor_bottom = 1.0
	status.offset_top = -48
	status.offset_bottom = -16
	status.add_theme_constant_override("separation", 10)
	_aaa_main.add_child(status)
	var dot := ColorRect.new()
	dot.color = Color(0.2, 0.9, 0.35)
	dot.custom_minimum_size = Vector2(10, 10)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status.add_child(dot)
	status.add_child(UIKit.label("SERVER STATUS: ONLINE  //  TAC-NET READY", 13, UIKit.TEXT_DIM))
	var tap := UIKit.label("TAP TO SELECT", 13, UIKit.TEXT_DIM)
	tap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	tap.anchor_left = 1.0
	tap.anchor_top = 1.0
	tap.anchor_right = 1.0
	tap.anchor_bottom = 1.0
	tap.offset_left = -200
	tap.offset_top = -44
	tap.offset_right = -40
	tap.offset_bottom = -16
	tap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_aaa_main.add_child(tap)

	# ---- select screen (lazy-built once missions are available)
	_aaa_select = CampaignSelect.new()
	_aaa_select.visible = false
	_aaa_root.add_child(_aaa_select)
	_aaa_select.back_pressed.connect(func() -> void: _show_select(false))


func _show_select(on: bool) -> void:
	_close_all_panels()
	_aaa_select.visible = on
	_aaa_main.visible = not on
	if on:
		_aaa_select.modulate.a = 0.0
		create_tween().tween_property(_aaa_select, "modulate:a", 1.0, 0.25)
