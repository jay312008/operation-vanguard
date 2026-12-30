class_name CampaignSelect
extends Control
## "SELECT OPERATION" screen: full-bleed crossfading mission background, briefing panel, 5 mission cards.

signal back_pressed

var _sel: int = 0
var _bg_a: TextureRect
var _bg_b: TextureRect
var _front_is_a: bool = true
var _eyebrow: Label
var _headline: Label
var _desc: Label
var _cards: Array[PanelContainer] = []
var _fade_tween: Tween
var _text_box: Control
var difficulty_opt: OptionButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	_select(0, false)


func _missions() -> Array:
	return GameManager.missions


func _mid(i: int) -> String:
	return str(_missions()[i].get("mission_id"))


func _build() -> void:
	_bg_a = UIKit.cover_rect(null)
	_bg_b = UIKit.cover_rect(null)
	_bg_b.modulate.a = 0.0
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	holder.add_child(_bg_a)
	holder.add_child(_bg_b)
	var sl := UIKit.scrim_left(0.88)
	sl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sl.anchor_right = 0.58
	add_child(sl)
	var sb := UIKit.scrim_bottom(0.92)
	sb.anchor_top = 0.55
	sb.anchor_right = 1.0
	sb.anchor_bottom = 1.0
	add_child(sb)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + s, 44)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	# ---- Top bar
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	root.add_child(top)
	var back := Button.new()
	back.text = "<  BACK"
	back.flat = true
	back.custom_minimum_size = Vector2(120, 56)
	back.add_theme_font_size_override("font_size", 20)
	back.add_theme_color_override("font_color", UIKit.TEXT)
	back.add_theme_color_override("font_hover_color", UIKit.AMBER_HI)
	back.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		back_pressed.emit()
	)
	top.add_child(back)
	var title := UIKit.label("SELECT OPERATION", 28, UIKit.TEXT)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(title)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UIKit.flat(Color(0.96, 0.72, 0.2, 0.18), UIKit.AMBER, 1, 10))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_child(UIKit.label("5-MISSION CAMPAIGN", 14, UIKit.AMBER_HI))
	top.add_child(badge)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	difficulty_opt = OptionButton.new()
	difficulty_opt.custom_minimum_size = Vector2(300, 52)
	difficulty_opt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	difficulty_opt.add_theme_font_size_override("font_size", 16)
	difficulty_opt.add_theme_stylebox_override("normal", UIKit.flat(Color(0.06, 0.07, 0.09, 0.85), Color(0.5, 0.52, 0.55, 0.7), 1, 12))
	difficulty_opt.add_theme_stylebox_override("hover", UIKit.flat(Color(0.1, 0.11, 0.13, 0.95), UIKit.AMBER, 1, 12))
	difficulty_opt.add_theme_stylebox_override("pressed", UIKit.flat(Color(0.1, 0.11, 0.13, 0.95), UIKit.AMBER, 1, 12))
	var names := ["RECRUIT (EASY)", "REGULAR (NORMAL)", "VETERAN (HARD)"]
	for i in names.size():
		difficulty_opt.add_item("DIFFICULTY: " + names[i], i)
	difficulty_opt.selected = SettingsManager.difficulty
	difficulty_opt.item_selected.connect(func(idx: int) -> void:
		SettingsManager.difficulty = idx
		SettingsManager.save_settings()
		AudioManager.play_ui("ui_click")
	)
	top.add_child(difficulty_opt)

	# ---- Briefing panel
	_text_box = VBoxContainer.new()
	_text_box.add_theme_constant_override("separation", 8)
	_text_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_text_box)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, 14)
	_text_box.add_child(pad)
	_eyebrow = UIKit.label("", 16, UIKit.AMBER)
	_text_box.add_child(_eyebrow)
	_headline = UIKit.label("", 60, Color.WHITE, true)
	_text_box.add_child(_headline)
	_desc = UIKit.label("", 17, UIKit.TEXT)
	_desc.custom_minimum_size = Vector2(520, 0)
	_desc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_text_box.add_child(_desc)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	_text_box.add_child(gap)
	var deploy := Button.new()
	deploy.text = "DEPLOY  >"
	deploy.custom_minimum_size = Vector2(240, 64)
	deploy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	deploy.add_theme_font_size_override("font_size", 24)
	deploy.add_theme_color_override("font_color", Color(0.08, 0.06, 0.02))
	deploy.add_theme_color_override("font_hover_color", Color.BLACK)
	deploy.add_theme_stylebox_override("normal", _bevel(Color(0.92, 0.66, 0.16)))
	deploy.add_theme_stylebox_override("hover", _bevel(Color(1.0, 0.80, 0.32)))
	deploy.add_theme_stylebox_override("pressed", _bevel(Color(0.74, 0.50, 0.10)))
	deploy.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		GameManager.start_mission(_sel)
	)
	_text_box.add_child(deploy)

	# ---- Mission card row
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size = Vector2(0, 150)
	root.add_child(row)
	for i in _missions().size():
		var mid := _mid(i)
		var m: Dictionary = UIKit.meta(mid)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 140)
		card.clip_contents = true
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 0)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(vb)
		var th := TextureRect.new()
		th.texture = UIKit.bg_texture(mid)
		th.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		th.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		th.size_flags_vertical = Control.SIZE_EXPAND_FILL
		th.custom_minimum_size = Vector2(0, 92)
		th.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(th)
		var cap := PanelContainer.new()
		cap.add_theme_stylebox_override("panel", UIKit.flat(Color(0.04, 0.05, 0.07, 0.96), Color(0, 0, 0, 0), 0, 8))
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cl := UIKit.label("%02d // %s" % [i + 1, str(m["short"])], 14, UIKit.TEXT)
		cl.clip_text = true
		cap.add_child(cl)
		vb.add_child(cap)
		var idx := i
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) \
					or (ev is InputEventScreenTouch and ev.pressed):
				AudioManager.play_ui("ui_click")
				_select(idx, true)
		)
		row.add_child(card)
		_cards.append(card)


func _bevel(c: Color) -> StyleBoxFlat:
	var s := UIKit.flat(c, UIKit.AMBER_HI, 1, 14)
	s.corner_detail = 1
	s.set_corner_radius_all(0)
	s.corner_radius_top_right = 12
	s.corner_radius_bottom_left = 12
	return s


func _card_style(active: bool) -> StyleBoxFlat:
	var s := UIKit.flat(Color(0.05, 0.06, 0.08), UIKit.AMBER if active else Color(0.35, 0.38, 0.42, 0.7), 3 if active else 1, 0)
	s.set_content_margin_all(3)
	if active:
		s.shadow_color = Color(0.96, 0.72, 0.2, 0.55)
		s.shadow_size = 10
	return s


func _select(i: int, animate: bool) -> void:
	_sel = clampi(i, 0, _missions().size() - 1)
	var mid := _mid(_sel)
	var m: Dictionary = UIKit.meta(mid)
	var data: Resource = _missions()[_sel]
	for k in _cards.size():
		_cards[k].add_theme_stylebox_override("panel", _card_style(k == _sel))
	var tex := UIKit.bg_texture(mid)
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	var front := _bg_a if _front_is_a else _bg_b
	var back := _bg_b if _front_is_a else _bg_a
	if animate:
		back.texture = tex
		back.modulate.a = 0.0
		back.get_parent().move_child(back, 1)
		_fade_tween = create_tween().set_parallel(true)
		_fade_tween.tween_property(back, "modulate:a", 1.0, 0.45)
		_fade_tween.tween_property(_text_box, "modulate:a", 0.0, 0.15)
		_fade_tween.chain().tween_callback(_apply_text.bind(i, data, m))
		_fade_tween.chain().tween_property(_text_box, "modulate:a", 1.0, 0.25)
		_front_is_a = not _front_is_a
	else:
		front.texture = tex
		front.modulate.a = 1.0
		_apply_text(i, data, m)


func _apply_text(i: int, data: Resource, m: Dictionary) -> void:
	_eyebrow.text = "OPERATION %02d // %s" % [i + 1, str(m["tag"])]
	_headline.text = str(data.get("codename")).to_upper()
	_desc.text = str(m["desc"])
