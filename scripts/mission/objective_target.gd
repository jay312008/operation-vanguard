class_name ObjectiveTarget
extends Area3D
## Interactive or destructible campaign objective (C4 plant, Intel hack, Comms relay, Extraction zone).

signal completed(objective_id: String)

enum ObjectiveType {
	INTERACT_HOLD,
	DESTROY,
	EXTRACTION_ZONE,
}

@export var objective_id: String = "obj_01"
@export var objective_type: ObjectiveType = ObjectiveType.INTERACT_HOLD
@export var display_prompt: String = "[HOLD E] PLANT C4"
@export var hold_duration: float = 1.6
@export var max_health: float = 120.0
@export var explode_on_complete: bool = false
@export var countdown_before_explode: float = 2.6

var is_active: bool = false
var is_completed: bool = false
var health: float = 120.0
var _counting_down: bool = false
var _beacon_light: OmniLight3D = null
var _pulse_t: float = 0.0
var _beep_accum: float = 0.0


func _ready() -> void:
	health = max_health
	add_to_group("objectives")
	add_to_group("interactables")
	if objective_type == ObjectiveType.DESTROY:
		add_to_group("destructibles")
		collision_layer = CollisionLayers.INTERACTABLE | CollisionLayers.WORLD
	else:
		collision_layer = CollisionLayers.INTERACTABLE
	collision_mask = CollisionLayers.PLAYER
	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)

	_beacon_light = OmniLight3D.new()
	_beacon_light.light_color = Color(0.15, 1.0, 0.45) if objective_type == ObjectiveType.EXTRACTION_ZONE else Color(1.0, 0.65, 0.15)
	_beacon_light.light_energy = 0.0
	_beacon_light.omni_range = 7.5
	_beacon_light.position = Vector3(0.0, 1.6, 0.0)
	add_child(_beacon_light)


func set_active(active: bool) -> void:
	is_active = active
	if _beacon_light:
		_beacon_light.light_energy = 3.2 if (active and not is_completed) else 0.0


func _process(delta: float) -> void:
	if is_completed:
		return
	if is_active and _beacon_light:
		_pulse_t += delta * (10.0 if _counting_down else 3.2)
		_beacon_light.light_energy = 2.0 + absf(sin(_pulse_t)) * 3.0
		if _counting_down:
			_beacon_light.light_color = Color(1.0, 0.15, 0.1)
			_beep_accum += delta
			if _beep_accum >= 0.42:
				_beep_accum = 0.0
				AudioManager.play_3d("c4_beep", global_position, "SFX", 1.5, 0.02, 40.0)


func is_hold_interact() -> bool:
	return objective_type == ObjectiveType.INTERACT_HOLD


func get_interact_prompt() -> String:
	if not is_active or is_completed or _counting_down:
		return ""
	if objective_type == ObjectiveType.DESTROY:
		return "[HOLD E] SABOTAGE OR SHOOT TARGET"
	return display_prompt


func interact(_player: Node) -> void:
	if not is_active or is_completed or _counting_down:
		return
	if objective_type == ObjectiveType.EXTRACTION_ZONE:
		complete_now()
	elif explode_on_complete:
		_start_c4_countdown()
	else:
		complete_now()


func take_damage(amount: float, _source_pos: Vector3 = Vector3.ZERO, _is_headshot: bool = false) -> void:
	if not is_active or is_completed or objective_type != ObjectiveType.DESTROY:
		return
	health -= amount
	EventBus.hit_confirmed.emit(false, health <= 0.0, amount)
	if health <= 0.0:
		complete_now()


func _on_body_entered(body: Node) -> void:
	if not is_active or is_completed or objective_type != ObjectiveType.EXTRACTION_ZONE:
		return
	if body.is_in_group("player"):
		complete_now()


func _start_c4_countdown() -> void:
	_counting_down = true
	AudioManager.play_3d("c4_beep", global_position, "SFX", 2.0, 0.0, 45.0)
	EventBus.radio_message.emit("OVERLORD", "CHARGE SET! CLEAR THE BLAST RADIUS!", 2.5)
	get_tree().create_timer(countdown_before_explode).timeout.connect(complete_now, CONNECT_ONE_SHOT)


func complete_now() -> void:
	if is_completed:
		return
	is_completed = true
	_counting_down = false
	is_active = false
	if _beacon_light:
		_beacon_light.light_energy = 0.0
	if explode_on_complete or objective_type == ObjectiveType.DESTROY:
		var world_root := get_tree().current_scene if get_tree() and get_tree().current_scene else get_parent()
		AudioManager.play_3d("explosion", global_position, "SFX", 3.5, 0.05, 95.0)
		if world_root:
			ImpactVFX.spawn_explosion(world_root, global_position + Vector3.UP * 0.5, 9.0)
		FragGrenade.apply_radial_blast(get_world_3d(), get_tree(), global_position + Vector3.UP * 0.5, 6.5, 85.0, self)
	AudioManager.play_ui("objective_complete", -1.5, 0.0)
	completed.emit(objective_id)
