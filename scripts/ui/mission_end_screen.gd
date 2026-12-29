extends CanvasLayer
## Mission Debrief / KIA screen displaying kills, headshots, accuracy, and elapsed time.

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
	status_label.text = "MISSION ACCOMPLISHED"
	status_label.add_theme_color_override("font_color", Color(0.32, 0.95, 0.52))
	mission_label.text = str(stats.get("mission_codename", "OPERATION COMPLETE"))
	_render_stats(stats)
	var has_next := GameManager.current_mission_index + 1 < GameManager.missions.size()
	next_btn.visible = true
	next_btn.text = "NEXT OPERATION" if has_next else "CAMPAIGN COMPLETE"


func _on_failed(reason: String) -> void:
	root_panel.visible = true
	status_label.text = reason
	status_label.add_theme_color_override("font_color", Color(0.95, 0.25, 0.22))
	var m := GameManager.get_current_mission()
	mission_label.text = str(m.get("codename")) if m else "MISSION FAILED"
	_render_stats(GameManager.stats)
	next_btn.visible = false


func _render_stats(stats: Dictionary) -> void:
	var kills := int(stats.get("kills", 0))
	var hs := int(stats.get("headshots", 0))
	var fired := maxi(1, int(stats.get("shots_fired", 0)))
	var hit := int(stats.get("shots_hit", 0))
	var acc := clampf(float(hit) / float(fired) * 100.0, 0.0, 100.0)
	var secs := int(float(stats.get("elapsed_time", 0.0)))
	stats_label.text = (
		"ELIMINATIONS:  %d\n"
		+ "HEADSHOTS:     %d\n"
		+ "ACCURACY:      %.1f%%\n"
		+ "TIME ELAPSED:  %02d:%02d\n"
		+ "DIFFICULTY:    %s"
	) % [kills, hs, acc, secs / 60, secs % 60, SettingsManager.get_difficulty_label()]
