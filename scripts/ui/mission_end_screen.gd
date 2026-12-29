extends CanvasLayer
## Animated Mission Debrief / KIA screen with count-up stats, tactical rank (S/A/B/C), and music.

@onready var root_panel: Control = %EndRoot
@onready var status_label: Label = %StatusLabel
@onready var mission_label: Label = %MissionLabel
@onready var stats_label: Label = %StatsLabel
@onready var next_btn: Button = %NextMissionBtn
@onready var retry_btn: Button = %RetryBtn
@onready var menu_btn: Button = %MainMenuBtn


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root_panel.visible = false
	EventBus.mission_completed.connect(_on_victory)
	EventBus.mission_failed.connect(_on_failed)
	next_btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		GameManager.next_mission()
	)
	retry_btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		GameManager.restart_current_mission()
	)
	menu_btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		GameManager.return_to_main_menu()
	)


func _on_victory(stats: Dictionary) -> void:
	root_panel.visible = true
	AudioManager.play_music("menu_theme", -5.0)
	AudioManager.play_ui("objective_complete", 0.0, 0.0)
	status_label.text = "MISSION ACCOMPLISHED"
	status_label.add_theme_color_override("font_color", Color(0.32, 0.95, 0.52))
	mission_label.text = str(stats.get("mission_codename", "OPERATION COMPLETE"))
	_animate_debrief(stats, true)
	var has_next := GameManager.current_mission_index + 1 < GameManager.missions.size()
	next_btn.visible = true
	next_btn.text = "NEXT OPERATION ▶" if has_next else "CAMPAIGN COMPLETE"


func _on_failed(reason: String) -> void:
	root_panel.visible = true
	AudioManager.play_music("menu_theme", -7.0)
	status_label.text = reason
	status_label.add_theme_color_override("font_color", Color(0.95, 0.25, 0.22))
	var m := GameManager.get_current_mission()
	mission_label.text = str(m.get("codename")) if m else "MISSION FAILED"
	_animate_debrief(GameManager.stats, false)
	next_btn.visible = false


func _animate_debrief(stats: Dictionary, is_win: bool) -> void:
	root_panel.modulate.a = 0.0
	var kills := int(stats.get("kills", 0))
	var hs := int(stats.get("headshots", 0))
	var fired := maxi(1, int(stats.get("shots_fired", 0)))
	var hit := int(stats.get("shots_hit", 0))
	var acc := clampf(float(hit) / float(fired) * 100.0, 0.0, 100.0)
	var secs := int(float(stats.get("elapsed_time", 0.0)))
	var rank := "C"
	if is_win:
		if acc >= 45.0 and hs >= 3:
			rank = "S  (ELITE)"
		elif kills >= 5:
			rank = "A  (VETERAN)"
		else:
			rank = "B  (SOLDIER)"
	else:
		rank = "KIA"

	var tw := create_tween()
	tw.tween_property(root_panel, "modulate:a", 1.0, 0.35)
	tw.tween_method(func(t: float) -> void:
		var ck := int(round(kills * t))
		var ch := int(round(hs * t))
		var ca := acc * t
		var cs := int(round(secs * t))
		var rk := rank if t >= 0.98 else "..."
		stats_label.text = (
			"ELIMINATIONS:   %d\n"
			+ "HEADSHOTS:      %d\n"
			+ "ACCURACY:       %.1f%%\n"
			+ "TIME ELAPSED:   %02d:%02d\n"
			+ "DIFFICULTY:     %s\n"
			+ "TACTICAL RANK:  %s"
		) % [ck, ch, ca, cs / 60, cs % 60, SettingsManager.get_difficulty_label(), rk]
	, 0.0, 1.0, 1.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
