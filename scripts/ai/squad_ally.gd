class_name SquadAlly
extends CharacterBody3D
## Friendly Mixamo-animated AI Squad Partner ("SGT. GHOST") who:
## - Follows player, obeys MOVE / FOLLOW / HOLD commands, and engages hostiles
## - Rushes to downed player under enemy fire, DRAGS player into cover, crouches,
##   injects a med-syringe, and revives them back into combat
## - Can also be downed and revived by the player holding [E] / USE!

enum Order {
	FOLLOW,
	ADVANCE,
	HOLD,
}

enum State {
	ACTIVE,
	RESCUING_RUN,
	RESCUING_DRAG,
	RESCUING_HEAL,
	DOWNED,
}

const GRAVITY := 14.5

@export var callsign: String = "SGT. GHOST"
@export var max_health: float = 180.0
@export var move_speed: float = 5.4
@export var engage_range: float = 28.0
@export var hold_duration: float = 2.0

@onready var soldier_model: Node3D = $SoldierModel
@onready var muzzle_light: OmniLight3D = $RightHandWeaponAttachment/AllyRifle/MuzzleLight
@onready var revive_area: Area3D = $ReviveArea

var health: float = 180.0
var order: Order = Order.FOLLOW
var state: State = State.ACTIVE
var advance_point: Vector3 = Vector3.ZERO

var _player: Node3D = null
var _anim_player: AnimationPlayer = null
var _fire_timer: float = 0.4
var _muzzle_timer: float = 0.0
var _rescue_timer: float = 0.0
var _drag_target: Vector3 = Vector3.ZERO
var _syringe_played: bool = false
var _stuck_timer: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	health = max_health
	collision_layer = CollisionLayers.PLAYER
	collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY
	add_to_group("allies")
	if muzzle_light:
		muzzle_light.light_energy = 0.0
	if revive_area:
		revive_area.collision_layer = 0
		revive_area.collision_mask = 0
		revive_area.set_meta("ally_owner", self)
	floor_max_angle = deg_to_rad(54.0)
	floor_snap_length = 0.35
	_tint_ally(soldier_model, Color(0.84, 0.90, 0.94))
	_setup_animations()
	_play_anim("idle")
	EventBus.player_downed.connect(_on_player_downed)


func _tint_ally(n: Node, tint: Color) -> void:
	if not n:
		return
	if n is MeshInstance3D and n.name != "Eyes":
		var mi := n as MeshInstance3D
		var mat := mi.get_active_material(0)
		if mat is StandardMaterial3D:
			var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			dup.albedo_color = dup.albedo_color * tint
			mi.set_surface_override_material(0, dup)
	for c in n.get_children():
		_tint_ally(c, tint)


func _setup_animations() -> void:
	if not soldier_model:
		return
	_anim_player = soldier_model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if not _anim_player:
		return
	var lib := EnemySoldier.get_or_build_animation_library()
	if lib and not lib.get_animation_list().is_empty():
		if _anim_player.has_animation_library("soldier_clips"):
			_anim_player.remove_animation_library("soldier_clips")
		_anim_player.add_animation_library("soldier_clips", lib)


func is_able_to_revive() -> bool:
	return state != State.DOWNED


func issue_order(new_order: Order, target_pos: Vector3 = Vector3.ZERO) -> void:
	if state == State.DOWNED:
		return
	order = new_order
	advance_point = target_pos
	match order:
		Order.ADVANCE:
			AudioManager.play_voice("cmd_move")
			EventBus.radio_message.emit(callsign, "Copy! Pushing forward — MOVE, MOVE, MOVE!", 2.5)
		Order.FOLLOW:
			AudioManager.play_voice("cmd_follow")
			EventBus.radio_message.emit(callsign, "Roger that, falling in on your six!", 2.2)
		Order.HOLD:
			AudioManager.play_voice("cmd_hold")
			EventBus.radio_message.emit(callsign, "Holding position and covering this lane!", 2.2)


func call_for_medic() -> void:
	if state == State.DOWNED:
		EventBus.radio_message.emit(callsign, "I'm hit too! Hold on!", 2.2)
		return
	if state in [State.RESCUING_RUN, State.RESCUING_DRAG, State.RESCUING_HEAL]:
		return
	_start_player_rescue()


func _on_player_downed() -> void:
	if state == State.DOWNED:
		return
	_start_player_rescue()


func _start_player_rescue() -> void:
	_ensure_player()
	if not _player:
		return
	state = State.RESCUING_RUN
	_rescue_timer = 0.0
	_syringe_played = false
	AudioManager.play_voice("cmd_reviving")
	EventBus.radio_message.emit(callsign, "Hang in there! Coming to drag you to cover!", 3.2)


func _physics_process(delta: float) -> void:
	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0 and muzzle_light:
			muzzle_light.light_energy = 0.0

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	_ensure_player()

	match state:
		State.DOWNED:
			velocity.x = 0.0
			velocity.z = 0.0
			move_and_slide()
			return
		State.RESCUING_RUN:
			_process_rescue_run(delta)
			move_and_slide()
			return
		State.RESCUING_DRAG:
			_process_rescue_drag(delta)
			move_and_slide()
			return
		State.RESCUING_HEAL:
			_process_rescue_heal(delta)
			move_and_slide()
			return

	# ACTIVE combat & squad follow/advance behavior
	_fire_timer = maxf(0.0, _fire_timer - delta)
	var enemy := _find_nearest_enemy()
	if enemy and _fire_timer <= 0.0:
		_fire_at_enemy(enemy)

	var desired_pos := global_position
	if order == Order.FOLLOW and _player:
		var back := _player.global_transform.basis.z * 2.2 + _player.global_transform.basis.x * 1.5
		desired_pos = _player.global_position + back
	elif order == Order.ADVANCE:
		desired_pos = advance_point

	var dist := Vector2(desired_pos.x - global_position.x, desired_pos.z - global_position.z).length()
	if dist > 2.0:
		_steer_toward(desired_pos, move_speed * (1.28 if dist > 8.0 else 1.0), delta)
		_play_anim("run")
		var moved := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
		if moved < 0.02:
			_stuck_timer += delta
		else:
			_stuck_timer = 0.0
		if _player and order == Order.FOLLOW and (dist > 26.0 or _stuck_timer > 4.0):
			_stuck_timer = 0.0
			_safe_regroup_near_player()
	else:
		_stuck_timer = 0.0
		velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)
		if enemy:
			_face_point(enemy.global_position, delta, 9.0)
		_play_anim("idle")
	_last_pos = global_position
	move_and_slide()
	if global_position.y < 0.02:
		global_position.y = 0.08
		velocity.y = 0.0


func _safe_regroup_near_player() -> void:
	if not _player or not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var p_pos := _player.global_position
	var candidates := [
		p_pos + _player.global_transform.basis.z * 2.4 + _player.global_transform.basis.x * 1.4,
		p_pos + _player.global_transform.basis.z * 2.4 - _player.global_transform.basis.x * 1.4,
		p_pos - _player.global_transform.basis.z * 2.4,
	]
	for cand in candidates:
		var q := PhysicsRayQueryParameters3D.create(p_pos + Vector3.UP * 0.9, cand + Vector3.UP * 0.9, CollisionLayers.WORLD)
		q.exclude = [get_rid()]
		if space.intersect_ray(q).is_empty():
			global_position = Vector3(cand.x, maxf(p_pos.y, 0.08), cand.z)
			return
	global_position = Vector3(p_pos.x, maxf(p_pos.y, 0.08), p_pos.z)


func _process_rescue_run(delta: float) -> void:
	if not _player or not bool(_player.get("is_downed")):
		state = State.ACTIVE
		return
	var dist := global_position.distance_to(_player.global_position)
	if dist <= 1.8:
		var away := -_player.global_transform.basis.z
		var enemy := _find_nearest_enemy()
		if enemy:
			away = (_player.global_position - enemy.global_position)
			away.y = 0.0
			if away.length_squared() > 0.01:
				away = away.normalized()
		_drag_target = _player.global_position + away * 3.5
		_rescue_timer = 0.0
		state = State.RESCUING_DRAG
		EventBus.radio_message.emit(callsign, "Got you! Dragging you into cover!", 2.4)
		return
	_rescue_timer += delta
	if _rescue_timer > 3.5 and dist > 4.0:
		# Warp closer if blocked by geometry so player is never left bleeding out
		global_position = _player.global_position + Vector3(1.5, 0.15, 1.5)
	_steer_toward(_player.global_position, move_speed * 1.35, delta)
	_play_anim("run")


func _process_rescue_drag(delta: float) -> void:
	if not _player or not bool(_player.get("is_downed")):
		state = State.ACTIVE
		return
	_rescue_timer += delta
	var to_cov := _drag_target - _player.global_position
	to_cov.y = 0.0
	if _rescue_timer >= 1.1 or to_cov.length() < 0.6:
		state = State.RESCUING_HEAL
		_rescue_timer = 0.0
		AudioManager.play_3d("syringe_heal", global_position, "SFX", 1.0, 0.0, 25.0)
		EventBus.radio_message.emit(callsign, "Injecting stim-syringe — stay low!", 2.5)
		return
	var step := to_cov.normalized() * 2.6 * delta
	if _player is CharacterBody3D:
		(_player as CharacterBody3D).velocity = to_cov.normalized() * 2.6
		(_player as CharacterBody3D).move_and_slide()
	global_position = _player.global_position + to_cov.normalized() * 1.15
	_face_point(_player.global_position, delta, 10.0)
	_play_anim("run")


func _process_rescue_heal(delta: float) -> void:
	if not _player or not bool(_player.get("is_downed")):
		state = State.ACTIVE
		EventBus.revive_progress_changed.emit(false, "", 0.0)
		return
	velocity.x = 0.0
	velocity.z = 0.0
	_rescue_timer += delta
	var dur := 3.0
	var prog := clampf(_rescue_timer / dur, 0.0, 1.0)
	EventBus.revive_progress_changed.emit(true, "%s INJECTING MED-SYRINGE..." % callsign, prog)
	_face_point(_player.global_position, delta, 8.0)
	_play_anim("idle")
	if _rescue_timer >= dur:
		state = State.ACTIVE
		EventBus.revive_progress_changed.emit(false, "", 0.0)
		if _player.has_method("complete_revive"):
			_player.complete_revive(70.0)
		AudioManager.play_voice("cmd_revived")
		EventBus.radio_message.emit(callsign, "You're patched up! Back in the fight!", 2.8)


func take_damage(amount: float, _source_pos: Vector3 = Vector3.ZERO, _is_headshot: bool = false) -> void:
	if state == State.DOWNED:
		return
	health = maxf(0.0, health - amount * 0.45)
	if health <= 0.0:
		state = State.DOWNED
		_play_anim("die_1")
		if revive_area:
			revive_area.collision_layer = CollisionLayers.INTERACTABLE
		AudioManager.play_voice("cmd_down")
		EventBus.radio_message.emit(callsign, "I'M DOWN! Move close and hold INTERACT to revive!", 4.5)


func get_interact_prompt() -> String:
	return "REVIVE %s (SYRINGE)" % callsign if state == State.DOWNED else ""


func is_hold_interact() -> bool:
	return state == State.DOWNED


func interact(_player_node: Node) -> void:
	if state != State.DOWNED:
		return
	health = max_health * 0.8
	state = State.ACTIVE
	_play_anim("idle")
	if revive_area:
		revive_area.collision_layer = 0
	AudioManager.play_3d("syringe_heal", global_position, "SFX", 1.0, 0.0, 25.0)
	AudioManager.play_voice("cmd_revived")
	EventBus.radio_message.emit(callsign, "Thanks! Back on my feet!", 2.5)


func _ensure_player() -> void:
	if _player and is_instance_valid(_player):
		return
	var ps := get_tree().get_nodes_in_group("player")
	if not ps.is_empty():
		_player = ps[0] as Node3D


func _find_nearest_enemy() -> Node3D:
	var best: Node3D = null
	var best_d := engage_range
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or not (e is Node3D):
			continue
		if e.has_method("is_alive") and not bool(e.is_alive()):
			continue
		var d := global_position.distance_to((e as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = e as Node3D
	return best


func _fire_at_enemy(enemy: Node3D) -> void:
	_fire_timer = randf_range(0.55, 1.05)
	var muzzle := muzzle_light.global_position if muzzle_light else (global_position + Vector3.UP * 1.35)
	var target := enemy.global_position + Vector3.UP * 1.15
	if muzzle_light and not OS.has_feature("android"):
		muzzle_light.light_energy = 3.2
		_muzzle_timer = 0.05
	AudioManager.play_rifle_segment(muzzle, false)
	var root_scene := get_tree().current_scene
	if root_scene:
		BulletTracer.spawn(root_scene, muzzle, target, Color(0.35, 0.92, 1.0), 0.02)
	if enemy.has_method("take_damage") and randf() < 0.65:
		enemy.take_damage(18.0, global_position, false)
	_play_anim("fire")


func _steer_toward(target: Vector3, speed: float, delta: float) -> void:
	var dir := target - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.04:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	dir = dir.normalized()
	# Whisker-ray obstacle avoidance so Sgt. Ghost steers cleanly around crates, barriers & corners
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3.UP * 0.9
	var q_fwd := PhysicsRayQueryParameters3D.create(origin, origin + dir * 1.6, CollisionLayers.WORLD)
	q_fwd.exclude = [get_rid()]
	if not space.intersect_ray(q_fwd).is_empty():
		var left_dir := dir.rotated(Vector3.UP, deg_to_rad(55.0))
		var right_dir := dir.rotated(Vector3.UP, deg_to_rad(-55.0))
		var q_l := PhysicsRayQueryParameters3D.create(origin, origin + left_dir * 2.0, CollisionLayers.WORLD)
		q_l.exclude = [get_rid()]
		dir = left_dir if space.intersect_ray(q_l).is_empty() else right_dir
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	_face_point(global_position + dir * 2.0, delta, 9.0)


func _face_point(target: Vector3, delta: float, turn_speed: float) -> void:
	var diff := target - global_position
	diff.y = 0.0
	if diff.length_squared() < 0.001:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-diff.x, -diff.z), clampf(delta * turn_speed, 0.0, 1.0))


func _play_anim(clip: String) -> void:
	if not _anim_player:
		return
	var full := "soldier_clips/" + clip
	if _anim_player.has_animation(full) and _anim_player.current_animation != full:
		_anim_player.play(full, 0.12)
