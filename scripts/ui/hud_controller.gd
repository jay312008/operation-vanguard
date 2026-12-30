extends CanvasLayer
## CoD-style tactical HUD: dynamic crosshair, hitmarker X, compass, 3D objective waypoint,
## radio comms, killfeed, boss HP bar, interact progress bar, damage vignette, and NVG overlay.

@onready var nvg_overlay: ColorRect = %NvgOverlay
@onready var damage_vignette: ColorRect = %DamageVignette
@onready var damage_arc: Label = %DamageArc
@onready var crosshair_root: Control = %Crosshair
@onready var ch_top: ColorRect = %ChTop
@onready var ch_bot: ColorRect = %ChBot
@onready var ch_left: ColorRect = %ChLeft
@onready var ch_right: ColorRect = %ChRight
@onready var hitmarker: Control = %Hitmarker
@onready var hm_lines: Array[ColorRect] = []

@onready var compass_label: Label = %CompassLabel
@onready var obj_title: Label = %ObjTitle
@onready var obj_sub: Label = %ObjSub
@onready var obj_progress: Label = %ObjProgress
@onready var waypoint_label: Label = %WaypointMarker

@onready var radio_box: PanelContainer = %RadioBox
@onready var radio_callsign: Label = %RadioCallsign
@onready var radio_text: Label = %RadioText

@onready var killfeed_box: VBoxContainer = %Killfeed
@onready var boss_box: VBoxContainer = %BossBox
@onready var boss_name_label: Label = %BossName
@onready var boss_bar: ProgressBar = %BossBar

@onready var interact_box: VBoxContainer = %InteractBox
@onready var interact_label: Label = %InteractLabel
@onready var interact_bar: ProgressBar = %InteractBar

@onready var extraction_banner: PanelContainer = %ExtractionBanner
@onready var extraction_label: Label = %ExtractionLabel

@onready var health_bar: ProgressBar = %HealthBar
@onready var health_label: Label = %HealthLabel
@onready var stance_label: Label = %StanceLabel
@onready var nvg_badge: Label = %NvgBadge

@onready var weapon_name_label: Label = %WeaponName
@onready var ammo_label: Label = %AmmoLabel
@onready var frag_label: Label = %FragLabel
@onready var reload_bar: ProgressBar = %ReloadBar

var _hitmarker_timer: float = 0.0
var _damage_flash: float = 0.0
var _damage_source: Vector3 = Vector3.ZERO
var _damage_arc_timer: float = 0.0
var _radio_timer: float = 0.0
var _health_ratio: float = 1.0
var _world_target: Vector3 = Vector3.ZERO
var _has_target: bool = false
var _is_reloading: bool = false
var _reload_elapsed: float = 0.0
var _reload_dur: float = 1.0
var _target_spread: float = 12.0
var _current_spread: float = 12.0
var _is_ads: bool = false
var _player_ref: Node3D = null


func _ready() -> void:
	for c in hitmarker.get_children():
		if c is ColorRect:
			hm_lines.append(c)
	hitmarker.visible = false
	radio_box.visible = false
	boss_box.visible = false
	interact_box.visible = false
	extraction_banner.visible = false
	waypoint_label.visible = false
	nvg_overlay.visible = false
	reload_bar.visible = false
	damage_arc.visible = false

	EventBus.player_health_changed.connect(_on_health_changed)
	EventBus.player_damaged_from.connect(_on_damaged_from)
	EventBus.player_stance_changed.connect(_on_stance_changed)
	EventBus.ammo_updated.connect(_on_ammo_updated)
	EventBus.reloading_state_changed.connect(_on_reloading_changed)
	EventBus.grenade_count_changed.connect(_on_grenades_changed)
	EventBus.crosshair_spread_changed.connect(_on_spread_changed)
	EventBus.hit_confirmed.connect(_on_hit_confirmed)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.objective_updated.connect(_on_objective_updated)
	EventBus.radio_message.connect(_on_radio_message)
	EventBus.interact_prompt_changed.connect(_on_interact_changed)
	EventBus.extraction_timer_updated.connect(_on_extraction_timer)
	EventBus.nvg_toggled.connect(_on_nvg_toggled)
	EventBus.boss_health_changed.connect(_on_boss_health)
	EventBus.revive_progress_changed.connect(_on_revive_progress)
	EventBus.killstreak_banner.connect(_on_killstreak_banner)
	EventBus.weapon_equipped.connect(func(wd: Resource, _idx: int) -> void:
		if wd:
			_active_weapon_id = str(wd.get("weapon_id"))
	)
	SettingsManager.settings_changed.connect(_refresh_touch_visibility)
	_build_sniper_scope()
	_build_radar_minimap()
	_build_killstreak_banner()
	_build_touch_controls()
	_refresh_touch_visibility()


var _touch_root: Control = null
var _radar: TacticalRadar = null
var _streak_label: Label = null
var _streak_tween: Tween = null
var _sniper_scope: SniperScopeOverlay = null
var _active_weapon_id: String = "m4a1"
var _lean_l_btn: TouchActionButton = null
var _lean_r_btn: TouchActionButton = null


func _build_sniper_scope() -> void:
	_sniper_scope = SniperScopeOverlay.new()
	_sniper_scope.name = "SniperScopeOverlay"
	add_child(_sniper_scope)
	move_child(_sniper_scope, 0)


func _build_killstreak_banner() -> void:
	_streak_label = Label.new()
	_streak_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_streak_label.offset_left = -260
	_streak_label.offset_top = 172
	_streak_label.offset_right = 260
	_streak_label.offset_bottom = 228
	_streak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_streak_label.add_theme_font_size_override("font_size", 26)
	_streak_label.visible = false
	_streak_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_streak_label)


func _on_killstreak_banner(title: String, subtitle: String, color: Color) -> void:
	if not _streak_label:
		return
	_streak_label.text = "%s\n%s" % [title, subtitle]
	_streak_label.add_theme_color_override("font_color", color)
	_streak_label.visible = true
	_streak_label.modulate.a = 1.0
	if _streak_tween and _streak_tween.is_valid():
		_streak_tween.kill()
	_streak_tween = create_tween()
	_streak_tween.tween_interval(1.35)
	_streak_tween.tween_property(_streak_label, "modulate:a", 0.0, 0.45)
	_streak_tween.tween_callback(func() -> void: _streak_label.visible = false)


func _on_revive_progress(is_vis: bool, text: String, progress: float) -> void:
	interact_box.visible = is_vis
	if is_vis:
		interact_label.text = text
		interact_bar.visible = true
		interact_bar.value = clampf(progress, 0.0, 1.0) * 100.0


func _build_radar_minimap() -> void:
	_radar = TacticalRadar.new()
	_radar.name = "TacticalRadar"
	_radar.position = Vector2(20, 18)
	add_child(_radar)
	# Shift Objective Panel nicely below the circular radar
	var obj_panel := get_node_or_null("ObjPanel") as Control
	if obj_panel:
		obj_panel.position = Vector2(20, 174)


var _top_bar: HBoxContainer = null
var _joy_node: Control = null
var _sprint_holder: Control = null
var _acts_cluster: Control = null
var _weapon_bar: HBoxContainer = null


func _refresh_touch_visibility() -> void:
	if not _touch_root:
		return
	match SettingsManager.touch_controls_mode:
		1:
			_touch_root.visible = true
		2:
			_touch_root.visible = false
		_:
			_touch_root.visible = DisplayServer.is_touchscreen_available()
	if _touch_root.visible:
		if nvg_badge:
			nvg_badge.text = nvg_badge.text.replace(" [N]", "")
		if frag_label:
			frag_label.text = frag_label.text.replace(" [G]", "")
	_apply_hud_scale()


func _apply_hud_scale() -> void:
	var s := clampf(SettingsManager.hud_button_scale, 0.75, 1.65)
	if _top_bar:
		_top_bar.pivot_offset = Vector2(_top_bar.size.x, 0.0)
		_top_bar.scale = Vector2.ONE * clampf(s, 0.85, 1.35)
	if _joy_node:
		_joy_node.pivot_offset = Vector2(0.0, _joy_node.size.y)
		_joy_node.scale = Vector2.ONE * clampf(s, 0.8, 1.45)
	if _sprint_holder:
		_sprint_holder.pivot_offset = Vector2(0.0, _sprint_holder.size.y)
		_sprint_holder.scale = Vector2.ONE * clampf(s, 0.8, 1.45)
	if _acts_cluster:
		_acts_cluster.pivot_offset = _acts_cluster.size
		_acts_cluster.scale = Vector2.ONE * clampf(s, 0.8, 1.45)
	if _weapon_bar:
		_weapon_bar.pivot_offset = Vector2(_weapon_bar.size.x * 0.5, _weapon_bar.size.y)
		_weapon_bar.scale = Vector2.ONE * clampf(s, 0.85, 1.35)


var _mobile_interact_btn: Button = null


func _build_touch_controls() -> void:
	# Always-visible top-right tactical utility bar (6 thumb-sized 54px circles including PAUSE)
	var top_bar := HBoxContainer.new()
	_top_bar = top_bar
	top_bar.name = "TacticalActionBar"
	top_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_bar.offset_left = -418
	top_bar.offset_top = 16
	top_bar.offset_right = -16
	top_bar.offset_bottom = 72
	top_bar.add_theme_constant_override("separation", 10)
	add_child(top_bar)

	_make_circle_btn(top_bar, "1P/3P CAM", "res://assets/ui/icons/cam.svg", Vector2.ZERO, 54, Color(0.08, 0.15, 0.22, 0.82), func(down: bool) -> void:
		if down and _player_ref and _player_ref.has_method("toggle_camera_mode"):
			_player_ref.toggle_camera_mode()
	, true)
	_make_circle_btn(top_bar, "KNIFE", "res://assets/ui/icons/knife.svg", Vector2.ZERO, 54, Color(0.18, 0.14, 0.08, 0.82), func(down: bool) -> void:
		if down:
			Input.action_press("melee")
		else:
			Input.action_release("melee")
	, true)
	_make_circle_btn(top_bar, "SQUAD MOVE", "res://assets/ui/icons/move_cmd.svg", Vector2.ZERO, 54, Color(0.09, 0.22, 0.16, 0.82), func(down: bool) -> void:
		if down and _player_ref and _player_ref.has_method("issue_squad_command"):
			_player_ref.issue_squad_command("move")
	, true)
	_make_circle_btn(top_bar, "MEDIC", "res://assets/ui/icons/medic.svg", Vector2.ZERO, 54, Color(0.36, 0.10, 0.10, 0.86), func(down: bool) -> void:
		if down and _player_ref and _player_ref.has_method("issue_squad_command"):
			_player_ref.issue_squad_command("medic")
	, true)
	_make_circle_btn(top_bar, "NVG", "res://assets/ui/icons/nvg.svg", Vector2.ZERO, 54, Color(0.08, 0.22, 0.12, 0.82), func(down: bool) -> void:
		if down and _player_ref and _player_ref.has_method("toggle_nvg"):
			_player_ref.toggle_nvg()
	, true)
	_make_circle_btn(top_bar, "PAUSE", "res://assets/ui/icons/pause.svg", Vector2.ZERO, 54, Color(0.22, 0.18, 0.08, 0.88), func(down: bool) -> void:
		if down:
			var sc := get_tree().current_scene
			var pm := sc.find_child("PauseMenu", true, false) if sc else null
			if pm and pm.has_method("toggle_pause"):
				pm.toggle_pause()
			else:
				GameManager.return_to_main_menu()
	, true)

	# Shift killfeed cleanly below the top-right utility bar
	killfeed_box.offset_top = 82

	_touch_root = Control.new()
	_touch_root.name = "TouchControls"
	_touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_touch_root)

	# Bottom-Left: Large thumb-sized Virtual Joystick (180x180) + SPRINT button above it
	var joy := VirtualJoystick.new()
	_joy_node = joy
	joy.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joy.offset_left = 34
	joy.offset_top = -270
	joy.offset_right = 214
	joy.offset_bottom = -90
	joy.axis_changed.connect(func(v: Vector2) -> void:
		if _player_ref and _player_ref.get("touch_move_vec") != null:
			_player_ref.set("touch_move_vec", v)
	)
	_touch_root.add_child(joy)

	var sprint_holder := Control.new()
	_sprint_holder = sprint_holder
	sprint_holder.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	sprint_holder.offset_left = 90
	sprint_holder.offset_top = -352
	sprint_holder.offset_right = 158
	sprint_holder.offset_bottom = -284
	_touch_root.add_child(sprint_holder)
	_make_circle_btn(sprint_holder, "SPRINT", "res://assets/ui/icons/sprint.svg", Vector2.ZERO, 68, Color(0.08, 0.14, 0.18, 0.72), func(down: bool) -> void:
		if down:
			Input.action_press("sprint")
		else:
			Input.action_release("sprint")
	, false, true)

	# Bottom-Right: Thumb-sized ergonomic CoD Mobile arc (FIRE 112px, AIM 76px, RELOAD 70px, JUMP 72px, CROUCH 70px, FRAG 68px)
	var acts := Control.new()
	_acts_cluster = acts
	acts.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	acts.offset_left = -380
	acts.offset_top = -360
	acts.offset_right = -16
	acts.offset_bottom = -82
	acts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_root.add_child(acts)

	var fire_btn := _make_circle_btn(acts, "FIRE", "res://assets/ui/icons/fire.svg", Vector2(142, 118), 112, Color(0.55, 0.24, 0.08, 0.84), func(down: bool) -> void:
		if _player_ref:
			var wc := _player_ref.find_child("WeaponController", true, false)
			if wc:
				wc.set("touch_fire_held", down)
	, false, false, true)
	fire_btn.drag_look.connect(func(rel: Vector2) -> void:
		if _player_ref and _player_ref.has_method("apply_look_delta") and rel.length() < 90.0:
			_player_ref.apply_look_delta(rel * 2.55)
	)
	_make_circle_btn(acts, "AIM", "res://assets/ui/icons/aim.svg", Vector2(198, 22), 76, Color(0.08, 0.16, 0.22, 0.76), func(toggled_on: bool) -> void:
		if _player_ref:
			var wc := _player_ref.find_child("WeaponController", true, false)
			if wc:
				wc.set("touch_ads_toggle", toggled_on)
	, false, true)
	_make_circle_btn(acts, "RELOAD", "res://assets/ui/icons/reload.svg", Vector2(88, 38), 70, Color(0.08, 0.15, 0.20, 0.74), func(down: bool) -> void:
		if down:
			Input.action_press("reload")
		else:
			Input.action_release("reload")
	)
	_make_circle_btn(acts, "JUMP", "res://assets/ui/icons/jump.svg", Vector2(276, 102), 72, Color(0.08, 0.15, 0.20, 0.74), func(down: bool) -> void:
		if down:
			Input.action_press("jump")
		else:
			Input.action_release("jump")
	)
	_make_circle_btn(acts, "CROUCH", "res://assets/ui/icons/crouch.svg", Vector2(46, 142), 70, Color(0.08, 0.15, 0.20, 0.74), func(toggled_on: bool) -> void:
		if _player_ref and _player_ref.get("touch_crouch_toggle") != null:
			_player_ref.set("touch_crouch_toggle", toggled_on)
	, false, true)
	_make_circle_btn(acts, "FRAG", "res://assets/ui/icons/frag.svg", Vector2(272, 190), 68, Color(0.14, 0.24, 0.16, 0.78), func(down: bool) -> void:
		if down:
			Input.action_press("grenade")
		else:
			Input.action_release("grenade")
	)
	# Tactical wall-corner LEAN L / LEAN R peek toggles above the action cluster
	_lean_l_btn = _make_circle_btn(acts, "◀", "", Vector2(8, 36), 56, Color(0.08, 0.16, 0.22, 0.76), func(toggled_on: bool) -> void:
		if toggled_on and _lean_r_btn:
			_lean_r_btn.set_toggled(false)
		if _player_ref and _player_ref.get("lean_target") != null:
			_player_ref.set("lean_target", -1.0 if toggled_on else 0.0)
	, false, true)
	_lean_r_btn = _make_circle_btn(acts, "▶", "", Vector2(288, 18), 56, Color(0.08, 0.16, 0.22, 0.76), func(toggled_on: bool) -> void:
		if toggled_on and _lean_l_btn:
			_lean_l_btn.set_toggled(false)
		if _player_ref and _player_ref.get("lean_target") != null:
			_player_ref.set("lean_target", 1.0 if toggled_on else 0.0)
	, false, true)

	# Large contextual HOLD TO INTERACT / HACK button (appears automatically when near an objective!)
	_mobile_interact_btn = Button.new()
	_mobile_interact_btn.name = "MobileInteractBtn"
	_mobile_interact_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_mobile_interact_btn.offset_left = -135
	_mobile_interact_btn.offset_top = -172
	_mobile_interact_btn.offset_right = 135
	_mobile_interact_btn.offset_bottom = -110
	_mobile_interact_btn.focus_mode = Control.FOCUS_NONE
	_mobile_interact_btn.text = "HOLD TO INTERACT"
	_mobile_interact_btn.add_theme_font_size_override("font_size", 17)
	if ResourceLoader.exists("res://assets/ui/icons/use.svg"):
		_mobile_interact_btn.icon = load("res://assets/ui/icons/use.svg") as Texture2D
		_mobile_interact_btn.expand_icon = true
	var ib_style := StyleBoxFlat.new()
	ib_style.bg_color = Color(0.12, 0.44, 0.22, 0.92)
	ib_style.border_color = Color(0.75, 1.0, 0.80, 0.95)
	ib_style.border_width_left = 2
	ib_style.border_width_top = 2
	ib_style.border_width_right = 2
	ib_style.border_width_bottom = 2
	ib_style.corner_radius_top_left = 28
	ib_style.corner_radius_top_right = 28
	ib_style.corner_radius_bottom_right = 28
	ib_style.corner_radius_bottom_left = 28
	_mobile_interact_btn.add_theme_stylebox_override("normal", ib_style)
	_mobile_interact_btn.add_theme_stylebox_override("hover", ib_style)
	_mobile_interact_btn.button_down.connect(func() -> void: Input.action_press("interact"))
	_mobile_interact_btn.button_up.connect(func() -> void: Input.action_release("interact"))
	_mobile_interact_btn.visible = false
	_touch_root.add_child(_mobile_interact_btn)

	# Bottom-Center Weapon Switcher pills (5 weapons including M24 SNIPER!)
	var wbar := HBoxContainer.new()
	_weapon_bar = wbar
	wbar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	wbar.offset_left = -225
	wbar.offset_top = -54
	wbar.offset_right = 225
	wbar.offset_bottom = -12
	wbar.alignment = BoxContainer.ALIGNMENT_CENTER
	wbar.add_theme_constant_override("separation", 8)
	_touch_root.add_child(wbar)
	for pair in [[0, "M4A1"], [1, "M9"], [2, "M870"], [3, "SNIPER"], [4, "KNIFE"]]:
		var wb := Button.new()
		wb.text = str(pair[1])
		wb.custom_minimum_size = Vector2(82, 40)
		wb.focus_mode = Control.FOCUS_NONE
		wb.add_theme_font_size_override("font_size", 13)
		var slot: int = int(pair[0])
		wb.pressed.connect(func() -> void:
			if _player_ref:
				var wc := _player_ref.find_child("WeaponController", true, false)
				if wc and wc.has_method("equip_slot"):
					wc.equip_slot(slot)
		)
		wbar.add_child(wb)


func _make_circle_btn(parent: Control, label: String, icon_path: String, pos: Vector2, diameter: int, bg: Color, cb: Callable, use_min_size: bool = false, is_toggle_btn: bool = false, allow_drag: bool = false) -> TouchActionButton:
	var b := TouchActionButton.new()
	if use_min_size:
		b.custom_minimum_size = Vector2(diameter, diameter)
	else:
		b.position = pos
		b.size = Vector2(diameter, diameter)
	b.tooltip_text = label
	b.label_text = label
	b.base_color = bg
	b.is_toggle = is_toggle_btn
	b.allow_drag_look = allow_drag
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		b.icon_texture = load(icon_path) as Texture2D
	b.state_changed.connect(cb)
	parent.add_child(b)
	return b


func _process(delta: float) -> void:
	if not _player_ref or not is_instance_valid(_player_ref):
		var ps := get_tree().get_nodes_in_group("player")
		if not ps.is_empty():
			_player_ref = ps[0] as Node3D
	if _radar:
		_radar.player_ref = _player_ref
		_radar.objective_pos = _world_target
		_radar.has_objective = _has_target

	# Sniper Scope overlay when ADS with M24 Sniper; keep crisp tightened crosshair visible during ADS for all other guns!
	var sniper_scoped := _is_ads and _active_weapon_id == "sniper"
	if _sniper_scope:
		_sniper_scope.visible = sniper_scoped
	_current_spread = lerpf(_current_spread, 4.0 if _is_ads else _target_spread, clampf(delta * 16.0, 0.0, 1.0))
	crosshair_root.visible = not sniper_scoped
	var ch_col := Color(1.0, 0.22, 0.16, 1.0) if _is_ads else Color(0.95, 0.98, 1.0, 0.92)
	ch_top.color = ch_col
	ch_bot.color = ch_col
	ch_left.color = ch_col
	ch_right.color = ch_col
	ch_top.position = Vector2(-1, -_current_spread - 9)
	ch_bot.position = Vector2(-1, _current_spread)
	ch_left.position = Vector2(-_current_spread - 9, -1)
	ch_right.position = Vector2(_current_spread, -1)

	# Hitmarker fade
	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		hitmarker.visible = _hitmarker_timer > 0.0
		hitmarker.modulate.a = clampf(_hitmarker_timer / 0.14, 0.0, 1.0)

	# Damage vignette (flash + low HP pulse)
	_damage_flash = maxf(0.0, _damage_flash - delta * 2.2)
	var low_hp := clampf((0.45 - _health_ratio) / 0.45, 0.0, 1.0)
	var pulse := (0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.008)) if low_hp > 0.0 else 0.0
	damage_vignette.color = Color(0.65, 0.02, 0.02, clampf(_damage_flash * 0.42 + low_hp * pulse * 0.35, 0.0, 0.65))

	# Directional damage indicator
	if _damage_arc_timer > 0.0 and _player_ref:
		_damage_arc_timer -= delta
		damage_arc.visible = true
		var fwd := -_player_ref.global_transform.basis.z
		var right := _player_ref.global_transform.basis.x
		var to_src := (_damage_source - _player_ref.global_position)
		to_src.y = 0.0
		if to_src.length_squared() > 0.01:
			to_src = to_src.normalized()
			var f_dot := fwd.dot(to_src)
			var r_dot := right.dot(to_src)
			if absf(r_dot) > absf(f_dot):
				damage_arc.text = "◀" if r_dot < 0.0 else "▶"
			else:
				damage_arc.text = "▲" if f_dot > 0.0 else "▼"
		damage_arc.modulate.a = clampf(_damage_arc_timer / 0.6, 0.0, 1.0)
	else:
		damage_arc.visible = false

	# Radio banner timeout
	if _radio_timer > 0.0:
		_radio_timer -= delta
		if _radio_timer <= 0.0:
			radio_box.visible = false

	# Reload progress bar
	if _is_reloading:
		_reload_elapsed += delta
		reload_bar.visible = true
		reload_bar.value = clampf(_reload_elapsed / maxf(0.1, _reload_dur), 0.0, 1.0) * 100.0
	else:
		reload_bar.visible = false

	# Compass heading & 3D projected objective waypoint
	_update_compass_and_waypoint()


func _update_compass_and_waypoint() -> void:
	if not _player_ref or not is_instance_valid(_player_ref):
		return
	var yaw_deg := wrapf(-_player_ref.rotation_degrees.y, 0.0, 360.0)
	var cardinal := "N"
	if yaw_deg >= 337.5 or yaw_deg < 22.5:
		cardinal = "N"
	elif yaw_deg < 67.5:
		cardinal = "NE"
	elif yaw_deg < 112.5:
		cardinal = "E"
	elif yaw_deg < 157.5:
		cardinal = "SE"
	elif yaw_deg < 202.5:
		cardinal = "S"
	elif yaw_deg < 247.5:
		cardinal = "SW"
	elif yaw_deg < 292.5:
		cardinal = "W"
	else:
		cardinal = "NW"
	var obj_tag := ""
	if _has_target:
		var dist := int(_player_ref.global_position.distance_to(_world_target))
		obj_tag = "   |   ◆ OBJ %dm" % dist
	compass_label.text = "%03d°  %s%s" % [int(yaw_deg), cardinal, obj_tag]

	var cam := get_viewport().get_camera_3d()
	if _has_target and cam:
		var target_top := _world_target + Vector3.UP * 2.1
		if not cam.is_position_behind(target_top):
			var screen_pos := cam.unproject_position(target_top)
			var vp_size := get_viewport().get_visible_rect().size
			screen_pos.x = clampf(screen_pos.x, 40.0, vp_size.x - 40.0)
			screen_pos.y = clampf(screen_pos.y, 80.0, vp_size.y - 80.0)
			waypoint_label.visible = true
			waypoint_label.position = screen_pos - waypoint_label.size * 0.5
			waypoint_label.text = "◆\n%dm" % int(_player_ref.global_position.distance_to(_world_target))
		else:
			waypoint_label.visible = false
	else:
		waypoint_label.visible = false


func _on_health_changed(current: float, max_hp: float) -> void:
	_health_ratio = clampf(current / maxf(1.0, max_hp), 0.0, 1.0)
	health_bar.value = _health_ratio * 100.0
	health_label.text = "%d" % ceili(maxf(0.0, current))


func _on_damaged_from(source_pos: Vector3, _amount: float) -> void:
	_damage_flash = 1.0
	_damage_source = source_pos
	_damage_arc_timer = 0.85


func _on_stance_changed(stance_name: String) -> void:
	stance_label.text = stance_name


func _on_ammo_updated(mag: int, reserve: int, wname: String) -> void:
	weapon_name_label.text = wname
	ammo_label.text = "%02d / %03d" % [mag, reserve]


func _on_reloading_changed(is_rel: bool, duration: float) -> void:
	_is_reloading = is_rel
	_reload_elapsed = 0.0
	_reload_dur = maxf(0.1, duration)


func _strip_desktop_keys(raw: String) -> String:
	var s := raw
	s = s.replace("[HOLD E] ", "").replace("[HOLD E]", "")
	s = s.replace("Hold [E] at ", "Approach & Hold at ")
	s = s.replace("Hold [E] ", "Hold to ")
	s = s.replace("[E] ", "").replace("[E]", "")
	return s.strip_edges()


func _on_grenades_changed(count: int) -> void:
	var touch_on := _touch_root != null and _touch_root.visible
	frag_label.text = ("FRAG: %d" % count) if touch_on else ("FRAG [G]: %d" % count)


func _on_spread_changed(spread_px: float, ads: bool) -> void:
	_target_spread = spread_px
	_is_ads = ads


func _on_hit_confirmed(is_headshot: bool, is_kill: bool, _damage: float) -> void:
	_hitmarker_timer = 0.16 if not is_kill else 0.24
	var col := Color(1.0, 1.0, 1.0)
	if is_kill:
		col = Color(1.0, 0.22, 0.18)
	elif is_headshot:
		col = Color(1.0, 0.82, 0.18)
	for rect in hm_lines:
		rect.color = col
	hitmarker.visible = true


func _on_enemy_killed(enemy_name: String, is_headshot: bool, _pos: Vector3) -> void:
	var row := Label.new()
	row.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.text = "%s  %s" % ["[HEADSHOT]" if is_headshot else "[ELIM]", enemy_name]
	row.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25) if is_headshot else Color(0.92, 0.94, 0.96))
	row.add_theme_font_size_override("font_size", 13)
	killfeed_box.add_child(row)
	if killfeed_box.get_child_count() > 5:
		killfeed_box.get_child(0).queue_free()
	var rid := row.get_instance_id()
	get_tree().create_timer(4.2).timeout.connect(func() -> void:
		if is_instance_id_valid(rid) and is_instance_valid(row):
			row.queue_free()
	, CONNECT_ONE_SHOT)


func _on_objective_updated(title: String, subtitle: String, progress_text: String, world_target: Vector3, has_target: bool) -> void:
	var touch_on := _touch_root != null and _touch_root.visible
	obj_title.text = title
	obj_sub.text = _strip_desktop_keys(subtitle) if touch_on else subtitle
	obj_progress.text = progress_text
	_world_target = world_target
	_has_target = has_target


func _on_radio_message(callsign: String, text: String, duration: float) -> void:
	radio_callsign.text = "[%s]" % callsign
	radio_text.text = text
	radio_box.visible = true
	_radio_timer = maxf(1.5, duration)
	AudioManager.play_ui("radio_squelch", -5.0, 0.04)


func _on_interact_changed(is_vis: bool, text: String, progress: float) -> void:
	var touch_on := _touch_root != null and _touch_root.visible
	var clean_txt := _strip_desktop_keys(text)
	interact_box.visible = is_vis
	interact_label.text = ("HOLD: " + clean_txt) if touch_on else text
	interact_bar.visible = progress > 0.0
	interact_bar.value = clampf(progress, 0.0, 1.0) * 100.0
	if _mobile_interact_btn:
		_mobile_interact_btn.visible = is_vis and touch_on
		if is_vis:
			_mobile_interact_btn.text = "HOLD • " + clean_txt


func _on_extraction_timer(active: bool, seconds_left: float) -> void:
	extraction_banner.visible = active
	if active:
		var secs := ceili(maxf(0.0, seconds_left))
		extraction_label.text = "EXTRACTION ARRIVING  —  00:%02d" % secs


func _on_nvg_toggled(enabled: bool) -> void:
	var touch_on := _touch_root != null and _touch_root.visible
	nvg_overlay.visible = enabled
	var prefix := "NVG: " if touch_on else "NVG [N]: "
	nvg_badge.text = prefix + ("ON" if enabled else "OFF")
	nvg_badge.add_theme_color_override("font_color", Color(0.35, 1.0, 0.45) if enabled else Color(0.65, 0.72, 0.78))


func _on_boss_health(is_vis: bool, bname: String, current: float, max_hp: float) -> void:
	boss_box.visible = is_vis
	if is_vis:
		boss_name_label.text = bname
		boss_bar.value = clampf(current / maxf(1.0, max_hp), 0.0, 1.0) * 100.0
