extends Node
## Campaign progression, mission loading, pause handling, and per-mission combat stats.

const PROGRESS_PATH := "user://progress.cfg"
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const MISSION_PATHS: Array[String] = [
	"res://data/missions/mission_01_daybreak.tres",
	"res://data/missions/mission_02_ironclad.tres",
	"res://data/missions/mission_03_blackout.tres",
	"res://data/missions/mission_04_sandstorm.tres",
	"res://data/missions/mission_05_frostbite.tres",
]

var missions: Array[Resource] = []
var unlocked_mission_index: int = 0
var current_mission_index: int = 0
var is_paused: bool = false
var is_mission_active: bool = false
var stats: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_mission_defs()
	load_progress()
	reset_stats()
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.hit_confirmed.connect(_on_hit_confirmed)
	EventBus.player_damaged_from.connect(_on_player_damaged)
	EventBus.mission_completed.connect(_on_mission_completed)
	EventBus.mission_failed.connect(_on_mission_failed)


func _process(delta: float) -> void:
	if is_mission_active and not is_paused:
		stats["elapsed_time"] = float(stats.get("elapsed_time", 0.0)) + delta


func _load_mission_defs() -> void:
	missions.clear()
	for path in MISSION_PATHS:
		if ResourceLoader.exists(path):
			var res := load(path)
			if res:
				missions.append(res)


func reset_stats() -> void:
	stats = {
		"mission_codename": _current_codename(),
		"kills": 0,
		"headshots": 0,
		"shots_fired": 0,
		"shots_hit": 0,
		"elapsed_time": 0.0,
		"damage_taken": 0.0,
	}


func _current_codename() -> String:
	if current_mission_index >= 0 and current_mission_index < missions.size():
		return str(missions[current_mission_index].get("codename"))
	return "UNKNOWN"


func get_current_mission() -> Resource:
	if current_mission_index >= 0 and current_mission_index < missions.size():
		return missions[current_mission_index]
	return null


func start_mission(index: int) -> void:
	if missions.is_empty():
		_load_mission_defs()
	current_mission_index = clampi(index, 0, maxi(0, missions.size() - 1))
	set_paused(false)
	reset_stats()
	is_mission_active = true
	if MultiplayerManager and MultiplayerManager.is_connected_mp and MultiplayerManager.is_host:
		MultiplayerManager.broadcast_mission_start(current_mission_index)
	if ResourceLoader.exists("res://scenes/ui/loading_screen.tscn"):
		get_tree().change_scene_to_file("res://scenes/ui/loading_screen.tscn")
	else:
		var mission := get_current_mission()
		if mission:
			var path := str(mission.get("scene_path"))
			if ResourceLoader.exists(path):
				get_tree().change_scene_to_file(path)


func restart_current_mission() -> void:
	start_mission(current_mission_index)


func next_mission() -> void:
	if current_mission_index + 1 < missions.size():
		start_mission(current_mission_index + 1)
	else:
		return_to_main_menu()


func return_to_main_menu() -> void:
	set_paused(false)
	is_mission_active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if ResourceLoader.exists(MAIN_MENU_SCENE):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func set_paused(paused: bool) -> void:
	is_paused = paused
	get_tree().paused = paused
	if is_mission_active:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func record_shot_fired() -> void:
	stats["shots_fired"] = int(stats.get("shots_fired", 0)) + 1


func get_difficulty_damage_mult() -> float:
	match SettingsManager.difficulty:
		0:
			return 0.65
		2:
			return 1.45
		_:
			return 1.0


func get_difficulty_enemy_hp_mult() -> float:
	match SettingsManager.difficulty:
		0:
			return 0.80
		2:
			return 1.25
		_:
			return 1.0


func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("campaign", "unlocked_mission_index", unlocked_mission_index)
	cfg.save(PROGRESS_PATH)


func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PROGRESS_PATH) != OK:
		unlocked_mission_index = 0
		return
	unlocked_mission_index = clampi(int(cfg.get_value("campaign", "unlocked_mission_index", 0)), 0, maxi(0, missions.size() - 1))


func _on_enemy_killed(_name: String, is_headshot: bool, _pos: Vector3) -> void:
	stats["kills"] = int(stats.get("kills", 0)) + 1
	if is_headshot:
		stats["headshots"] = int(stats.get("headshots", 0)) + 1


func _on_hit_confirmed(_is_headshot: bool, _is_kill: bool, _damage: float) -> void:
	stats["shots_hit"] = int(stats.get("shots_hit", 0)) + 1


func _on_player_damaged(_source_pos: Vector3, amount: float) -> void:
	stats["damage_taken"] = float(stats.get("damage_taken", 0.0)) + amount


func _on_mission_completed(_stats_dict: Dictionary) -> void:
	is_mission_active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if current_mission_index + 1 > unlocked_mission_index and current_mission_index + 1 < missions.size():
		unlocked_mission_index = current_mission_index + 1
		save_progress()


func _on_mission_failed(_reason: String) -> void:
	is_mission_active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
