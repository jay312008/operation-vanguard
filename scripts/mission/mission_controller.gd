class_name MissionController
extends Node
## Orchestrates multi-stage CoD-style campaign missions, waves, radio comms, and extraction timers.

enum StageType {
	ELIMINATE_GROUP,
	COMPLETE_TARGET,
	SURVIVE_TIMER,
	REACH_EXTRACTION,
}

## Configure stages as Array of Dictionaries from scene properties:
## { "type": "ELIMINATE_GROUP"|"COMPLETE_TARGET"|"SURVIVE_TIMER"|"REACH_EXTRACTION",
##   "title": String, "subtitle": String, "callsign": String, "radio": String,
##   "enemy_group": String, "target_path": NodePath, "duration": float,
##   "spawn_wave": Array[Dictionary] }
@export var stages: Array[Dictionary] = []
@export var enemy_scene: PackedScene = preload("res://scenes/enemies/enemy_soldier.tscn")
@export var mission_title: String = "OP DAYBREAK"
@export var opening_radio_callsign: String = "OVERLORD"
@export var opening_radio_text: String = "Weapons free. Neutralize all hostiles."

var _stage_idx: int = -1
var _remaining_in_group: int = 0
var _stage_timer: float = 0.0
var _wave_spawn_timer: float = 0.0
var _wave_spawned_count: int = 0
var _active_target: ObjectiveTarget = null
var _mission_finished: bool = false
var _player_ref: Node3D = null


func _ready() -> void:
	EventBus.player_died.connect(_on_player_died)
	call_deferred("_begin_mission")


func _begin_mission() -> void:
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		_player_ref = players[0] as Node3D
	EventBus.radio_message.emit(opening_radio_callsign, opening_radio_text, 4.0)
	_advance_stage()


func _process(delta: float) -> void:
	if _mission_finished or _stage_idx < 0 or _stage_idx >= stages.size():
		return
	var stage: Dictionary = stages[_stage_idx]
	var stype := str(stage.get("type", ""))

	if stype == "SURVIVE_TIMER":
		_stage_timer -= delta
		EventBus.extraction_timer_updated.emit(true, maxf(0.0, _stage_timer))
		var target_pos := _get_stage_world_target(stage)
		var prog := "HOLD %02ds" % ceili(maxf(0.0, _stage_timer))
		EventBus.objective_updated.emit(
			str(stage.get("title", "HOLD POSITION")),
			str(stage.get("subtitle", "Defend until extraction arrives")),
			prog,
			target_pos,
			target_pos != Vector3.ZERO
		)

		# Spawn escalating reinforcement waves during holdout
		var periodic: Array = stage.get("periodic_waves", [])
		if _wave_spawned_count < periodic.size():
			_wave_spawn_timer += delta
			var wave_cfg: Dictionary = periodic[_wave_spawned_count]
			if _wave_spawn_timer >= float(wave_cfg.get("delay", 14.0)):
				_wave_spawn_timer = 0.0
				_wave_spawned_count += 1
				_spawn_wave(wave_cfg.get("enemies", []))
				var callout := str(wave_cfg.get("radio", "Inbound enemy reinforcements!"))
				EventBus.radio_message.emit("OVERLORD", callout, 3.2)

		if _stage_timer <= 0.0:
			EventBus.extraction_timer_updated.emit(false, 0.0)
			_advance_stage()


func _advance_stage() -> void:
	if _active_target and is_instance_valid(_active_target):
		if _active_target.completed.is_connected(_on_target_completed):
			_active_target.completed.disconnect(_on_target_completed)
		_active_target = null

	_stage_idx += 1
	if _stage_idx >= stages.size():
		_finish_victory()
		return

	var stage: Dictionary = stages[_stage_idx]
	var stype := str(stage.get("type", "ELIMINATE_GROUP"))
	var title := str(stage.get("title", "OBJECTIVE"))
	var subtitle := str(stage.get("subtitle", ""))
	var radio := str(stage.get("radio", ""))
	if not radio.is_empty():
		EventBus.radio_message.emit(str(stage.get("callsign", "OVERLORD")), radio, 4.0)

	if stage.has("spawn_wave"):
		_spawn_wave(stage.get("spawn_wave", []))

	var target_pos := _get_stage_world_target(stage)

	match stype:
		"ELIMINATE_GROUP":
			var grp := str(stage.get("enemy_group", "wave_1"))
			var enemies := _get_alive_enemies_in_group(grp)
			_remaining_in_group = enemies.size()
			for e in enemies:
				if e.has_signal("died") and not e.died.is_connected(_on_tracked_enemy_died):
					e.died.connect(_on_tracked_enemy_died.bind(grp), CONNECT_ONE_SHOT)
			if _remaining_in_group <= 0:
				call_deferred("_advance_stage")
				return
			EventBus.objective_updated.emit(title, subtitle, "%d LEFT" % _remaining_in_group, target_pos, target_pos != Vector3.ZERO)

		"COMPLETE_TARGET", "REACH_EXTRACTION":
			var t_path := str(stage.get("target_path", ""))
			_active_target = get_node_or_null(t_path) as ObjectiveTarget
			if _active_target:
				_active_target.set_active(true)
				if not _active_target.completed.is_connected(_on_target_completed):
					_active_target.completed.connect(_on_target_completed, CONNECT_ONE_SHOT)
				target_pos = _active_target.global_position
			EventBus.objective_updated.emit(title, subtitle, "ACTIVE", target_pos, target_pos != Vector3.ZERO)

		"SURVIVE_TIMER":
			_stage_timer = float(stage.get("duration", 45.0))
			_wave_spawn_timer = 0.0
			_wave_spawned_count = 0
			EventBus.extraction_timer_updated.emit(true, _stage_timer)
			EventBus.objective_updated.emit(title, subtitle, "HOLD %02ds" % ceili(_stage_timer), target_pos, target_pos != Vector3.ZERO)


func _on_tracked_enemy_died(_enemy: Node = null, grp: String = "") -> void:
	if _mission_finished or _stage_idx >= stages.size():
		return
	var stage: Dictionary = stages[_stage_idx]
	if str(stage.get("type", "")) != "ELIMINATE_GROUP":
		return
	if str(stage.get("enemy_group", "")) != grp:
		return
	_remaining_in_group = maxi(0, _remaining_in_group - 1)
	var alive := _get_alive_enemies_in_group(grp)
	_remaining_in_group = alive.size()
	var tpos := _get_stage_world_target(stage)
	EventBus.objective_updated.emit(
		str(stage.get("title", "ELIMINATE HOSTILES")),
		str(stage.get("subtitle", "")),
		"%d LEFT" % _remaining_in_group,
		tpos,
		tpos != Vector3.ZERO
	)
	if _remaining_in_group <= 0:
		AudioManager.play_ui("objective_complete", -2.0, 0.0)
		_advance_stage()


func _on_target_completed(_obj_id: String) -> void:
	if _mission_finished:
		return
	_advance_stage()


func _spawn_wave(defs: Array) -> void:
	if not enemy_scene:
		return
	var root := get_parent()
	for d in defs:
		if not (d is Dictionary):
			continue
		var marker_path := str(d.get("marker", ""))
		var marker := get_node_or_null(marker_path) as Node3D
		if not marker:
			continue
		var e := enemy_scene.instantiate() as Node3D
		e.set("archetype", int(d.get("archetype", 0)))
		e.set("display_name", str(d.get("name", "HOSTILE")))
		var grp := str(d.get("group", ""))
		if not grp.is_empty():
			e.add_to_group(grp)
		root.add_child(e)
		e.global_position = marker.global_position
		if _player_ref and is_instance_valid(_player_ref) and e.has_method("alert_at"):
			e.alert_at(_player_ref.global_position)


func _get_alive_enemies_in_group(grp: String) -> Array[Node]:
	var alive: Array[Node] = []
	for n in get_tree().get_nodes_in_group(grp):
		if is_instance_valid(n) and n.is_in_group("enemies"):
			if not n.has_method("is_alive") or bool(n.is_alive()):
				alive.append(n)
	return alive


func _get_stage_world_target(stage: Dictionary) -> Vector3:
	if stage.has("target_path"):
		var t := get_node_or_null(str(stage.get("target_path", ""))) as Node3D
		if t:
			return t.global_position
	if str(stage.get("type", "")) == "ELIMINATE_GROUP":
		var alive := _get_alive_enemies_in_group(str(stage.get("enemy_group", "")))
		if not alive.is_empty() and alive[0] is Node3D:
			return (alive[0] as Node3D).global_position
	return Vector3.ZERO


func _finish_victory() -> void:
	if _mission_finished:
		return
	_mission_finished = true
	EventBus.extraction_timer_updated.emit(false, 0.0)
	EventBus.boss_health_changed.emit(false, "", 0.0, 1.0)
	EventBus.radio_message.emit("OVERLORD", "Outstanding work, Vanguard. Mission complete!", 5.0)
	EventBus.mission_completed.emit(GameManager.stats.duplicate())


func _on_player_died() -> void:
	if _mission_finished:
		return
	_mission_finished = true
	EventBus.extraction_timer_updated.emit(false, 0.0)
	EventBus.boss_health_changed.emit(false, "", 0.0, 1.0)
	EventBus.mission_failed.emit("KILLED IN ACTION")
