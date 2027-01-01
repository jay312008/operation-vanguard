class_name EnemySoldier
extends CharacterBody3D
## Rigged & Mixamo-animated tactical enemy soldier with 3 archetypes, squad alert propagation,
## skeletal weapon & headshot attachments, NavigationAgent3D steering, and burst-fire AI.

signal died(enemy: EnemySoldier)

enum Archetype {
	RIFLEMAN,
	RUSHER,
	COMMANDER,
}

enum State {
	PATROL,
	INVESTIGATE,
	ENGAGE,
	STRAFE,
	FIRE_BURST,
	HIT_STAGGER,
	DEAD,
}

const ANIM_LIB := "soldier_clips"
const ROOT_MOTION_TRACK := "Skeleton3D:mixamorig_Hips"
const GRAVITY := 14.5

const CLIP_PATHS := {
	"idle": "res://assets/characters/soldier/animations/rifle_aiming_idle.fbx",
	"run": "res://assets/characters/soldier/animations/rifle_run.fbx",
	"fire": "res://assets/characters/soldier/animations/firing_rifle.fbx",
	"hit": "res://assets/characters/soldier/animations/hit_reaction.fbx",
	"die_1": "res://assets/characters/soldier/animations/dying.fbx",
	"die_2": "res://assets/characters/soldier/animations/dying_2.fbx",
}

static var _cached_lib: AnimationLibrary = null

@export var archetype: Archetype = Archetype.RIFLEMAN
@export var display_name: String = "HOSTILE RIFLEMAN"
@export var patrol_points: Array[Vector3] = []
@export var sight_range: float = 34.0
@export var attack_range: float = 26.0
@export var preferred_range: float = 13.0
@export var pickup_scene: PackedScene = preload("res://scenes/combat/ammo_pickup.tscn")

@onready var soldier_model: Node3D = $SoldierModel
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var right_hand_attach: BoneAttachment3D = $RightHandWeaponAttachment
@onready var head_attach: BoneAttachment3D = $HeadHitboxAttachment
@onready var body_hitbox: EnemyHitbox = $BodyHitbox
@onready var muzzle_light: OmniLight3D = $RightHandWeaponAttachment/EnemyRifle/MuzzleLight

var max_health: float = 90.0
var health: float = 90.0
var move_speed: float = 3.8
var burst_size: int = 3
var damage_per_shot: float = 8.0
var attack_cooldown: float = 1.65

var _anim_player: AnimationPlayer = null
var _state: State = State.PATROL
var _player: Node3D = null
var _detected_player: bool = false
var _last_known_pos: Vector3 = Vector3.ZERO
var _time_since_seen: float = 0.0
var _attack_timer: float = 0.8
var _strafe_timer: float = 0.0
var _strafe_dir: int = 1
var _patrol_idx: int = 0
var _state_lock_timer: float = 0.0
var _muzzle_timer: float = 0.0
var _burst_left: int = 0
var _burst_interval_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _base_mats: Array = []


func _ready() -> void:
	collision_layer = CollisionLayers.ENEMY
	collision_mask = CollisionLayers.WORLD | CollisionLayers.PLAYER | CollisionLayers.ENEMY
	floor_max_angle = deg_to_rad(54.0)
	floor_snap_length = 0.35
	add_to_group("enemies")
	_configure_archetype()
	_setup_animations()
	if body_hitbox:
		body_hitbox.set_owner_enemy(self)
	var head_hb := head_attach.get_node_or_null("HeadHitbox") as EnemyHitbox if head_attach else null
	if head_hb:
		head_hb.set_owner_enemy(self)
	if muzzle_light:
		muzzle_light.light_energy = 0.0
		if OS.has_feature("android"):
			muzzle_light.visible = false
	_play_anim("idle")
	if archetype == Archetype.COMMANDER:
		EventBus.boss_health_changed.emit(true, display_name, health, max_health)


func _configure_archetype() -> void:
	var hp_mult := GameManager.get_difficulty_enemy_hp_mult()
	match archetype:
		Archetype.RUSHER:
			max_health = 75.0 * hp_mult
			move_speed = 5.1
			burst_size = 4
			damage_per_shot = 7.0
			attack_cooldown = 1.35
			preferred_range = 6.5
			if display_name == "HOSTILE RIFLEMAN":
				display_name = "ASSAULT RUSHER"
			_tint_soldier(Color(1.0, 0.72, 0.62))
		Archetype.COMMANDER:
			max_health = 320.0 * hp_mult
			move_speed = 3.2
			burst_size = 5
			damage_per_shot = 10.0
			attack_cooldown = 1.25
			preferred_range = 14.0
			scale = Vector3.ONE * 1.12
			if display_name == "HOSTILE RIFLEMAN":
				display_name = "IRONCLAD COMMANDER"
			_tint_soldier(Color(0.55, 0.52, 0.60))
		_:
			max_health = 90.0 * hp_mult
			move_speed = 3.8
			burst_size = 3
			damage_per_shot = 8.0
			attack_cooldown = 1.65
			preferred_range = 13.0
	health = max_health


func _tint_soldier(tint: Color) -> void:
	if not soldier_model:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(soldier_model, meshes)
	for mi in meshes:
		if mi.name == "Eyes":
			continue
		var mat := mi.get_active_material(0)
		if mat is StandardMaterial3D:
			var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			dup.albedo_color = dup.albedo_color * tint
			mi.set_surface_override_material(0, dup)


func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)


static func get_or_build_animation_library() -> AnimationLibrary:
	if _cached_lib and not _cached_lib.get_animation_list().is_empty():
		return _cached_lib
	var lib := AnimationLibrary.new()
	for clip_name in CLIP_PATHS:
		var path: String = CLIP_PATHS[clip_name]
		if not ResourceLoader.exists(path):
			continue
		var ps := load(path) as PackedScene
		if not ps:
			continue
		var inst := ps.instantiate()
		var ap := inst.get_node_or_null("AnimationPlayer") as AnimationPlayer
		var anim: Animation = null
		if ap and not ap.get_animation_list().is_empty():
			var raw := ap.get_animation(ap.get_animation_list()[0])
			if raw:
				anim = raw.duplicate()
		inst.free()
		if not anim:
			continue
		if clip_name in ["idle", "run"]:
			anim.loop_mode = Animation.LOOP_LINEAR
		if clip_name == "run":
			for ti in range(anim.get_track_count()):
				if str(anim.track_get_path(ti)) != ROOT_MOTION_TRACK:
					continue
				var kc := anim.track_get_key_count(ti)
				if kc >= 2:
					var fv = anim.track_get_key_value(ti, 0)
					if fv is Vector3:
						for ki in range(kc):
							var v = anim.track_get_key_value(ti, ki)
							if v is Vector3:
								v.x = fv.x
								v.z = fv.z
								anim.track_set_key_value(ti, ki, v)
				break
		lib.add_animation(clip_name, anim)
	_cached_lib = lib
	return _cached_lib


func _setup_animations() -> void:
	if not soldier_model:
		return
	_anim_player = soldier_model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if not _anim_player:
		push_warning("[EnemySoldier] Missing AnimationPlayer on SoldierModel")
		return
	var lib := get_or_build_animation_library()
	if lib and not lib.get_animation_list().is_empty():
		if _anim_player.has_animation_library(ANIM_LIB):
			_anim_player.remove_animation_library(ANIM_LIB)
		_anim_player.add_animation_library(ANIM_LIB, lib)


static func get_loaded_clip_names() -> PackedStringArray:
	if _cached_lib:
		return _cached_lib.get_animation_list()
	return PackedStringArray()


func is_alive() -> bool:
	return _state != State.DEAD


func alert_at(pos: Vector3) -> void:
	if _state == State.DEAD:
		return
	_detected_player = true
	_last_known_pos = pos
	_time_since_seen = 0.0


static var _last_bark_msec: int = 0


func _play_enemy_bark(key: String, min_gap_ms: int = 3800) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_bark_msec < min_gap_ms:
		return
	_last_bark_msec = now
	AudioManager.play_3d(key, global_position, "SFX", 1.5, 0.06, 48.0)


func _physics_process(delta: float) -> void:
	if _state == State.DEAD:
		return

	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0 and muzzle_light:
			muzzle_light.light_energy = 0.0

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	_attack_timer = maxf(0.0, _attack_timer - delta)
	_strafe_timer = maxf(0.0, _strafe_timer - delta)

	if _state_lock_timer > 0.0:
		_state_lock_timer -= delta
		if _state == State.FIRE_BURST and _burst_left > 0:
			_burst_interval_timer -= delta
			if _burst_interval_timer <= 0.0:
				_fire_single_round()
		velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)
		if _player and is_instance_valid(_player) and _state == State.FIRE_BURST:
			_face_point(_player.global_position, delta, 12.0)
		move_and_slide()
		if _state_lock_timer <= 0.0:
			_state = State.ENGAGE
		return

	_ensure_player()
	if not _player:
		_do_patrol(delta)
		move_and_slide()
		return

	var dist := global_position.distance_to(_player.global_position)
	var can_see := _can_see_player(dist)
	if can_see:
		if not _detected_player:
			_propagate_squad_alert(_player.global_position)
			_play_enemy_bark("enemy_contact")
		_detected_player = true
		_last_known_pos = _player.global_position
		_time_since_seen = 0.0
	elif _detected_player:
		_time_since_seen += delta
		if _time_since_seen > 12.0:
			_detected_player = false

	if not _detected_player:
		# Active patrol / combat advance even before direct LOS if player is in sector
		if dist < 24.0:
			_detected_player = true
			_last_known_pos = _player.global_position
		else:
			_do_patrol(delta)
	elif not can_see:
		_move_toward(_last_known_pos, move_speed, delta)
		_play_anim("run")
		_state = State.INVESTIGATE
	elif dist > attack_range:
		_move_toward(_player.global_position, move_speed, delta)
		_play_anim("run")
		_state = State.ENGAGE
	elif dist > preferred_range + 2.0:
		# Actively close distance while firing bursts
		_move_toward(_player.global_position, move_speed * 0.92, delta)
		_play_anim("run")
		if _attack_timer <= 0.0:
			_start_burst()
	else:
		_face_point(_player.global_position, delta, 9.0)
		if _attack_timer <= 0.0:
			_start_burst()
		else:
			if _strafe_timer <= 0.0:
				_strafe_dir = -1 if randf() < 0.5 else 1
				_strafe_timer = randf_range(0.9, 1.7)
			var to_p := (_player.global_position - global_position)
			to_p.y = 0.0
			if to_p.length_squared() > 0.01:
				to_p = to_p.normalized()
				var side := Vector3(-to_p.z, 0.0, to_p.x) * float(_strafe_dir)
				velocity.x = side.x * (move_speed * 0.65)
				velocity.z = side.z * (move_speed * 0.65)
			_play_anim("run")
			_state = State.STRAFE

	move_and_slide()


func _ensure_player() -> void:
	if _player and is_instance_valid(_player):
		return
	var ps := get_tree().get_nodes_in_group("player")
	if not ps.is_empty():
		_player = ps[0] as Node3D


func _can_see_player(dist: float) -> bool:
	if not _player or dist > sight_range:
		return false
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 1.45
	var to := _player.global_position + Vector3.UP * 1.2
	var q := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers.ENEMY_LOS_MASK)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var col = hit["collider"]
	return col == _player or (col is Node and _player.is_ancestor_of(col as Node))


func _propagate_squad_alert(pos: Vector3) -> void:
	for other in get_tree().get_nodes_in_group("enemies"):
		if other != self and is_instance_valid(other) and other is Node3D and other.has_method("alert_at"):
			if (other as Node3D).global_position.distance_to(global_position) <= 24.0:
				other.alert_at(pos)


func _do_patrol(delta: float) -> void:
	if patrol_points.is_empty():
		# Auto-generate short tactical guard patrol around spawn point so soldiers never look frozen
		patrol_points = [
			global_position + Vector3(3.5, 0.0, 2.0),
			global_position + Vector3(-3.5, 0.0, -2.0),
		]
	var pt := patrol_points[_patrol_idx]
	if Vector2(pt.x - global_position.x, pt.z - global_position.z).length() < 1.3:
		_patrol_idx = (_patrol_idx + 1) % patrol_points.size()
	_move_toward(patrol_points[_patrol_idx], move_speed * 0.55, delta)
	_play_anim("run")


func _move_toward(target: Vector3, speed: float, delta: float) -> void:
	var dir := target - global_position
	if nav_agent:
		nav_agent.target_position = target
		if not nav_agent.is_navigation_finished():
			var next := nav_agent.get_next_path_position()
			var nav_dir := next - global_position
			nav_dir.y = 0.0
			if nav_dir.length_squared() > 0.09:
				dir = nav_dir
	dir.y = 0.0
	if dir.length_squared() < 0.04:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	dir = dir.normalized()

	# Whisker-ray obstacle avoidance so soldiers steer cleanly around cover/walls
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3.UP * 0.9
	var q_fwd := PhysicsRayQueryParameters3D.create(origin, origin + dir * 1.6, CollisionLayers.WORLD)
	q_fwd.exclude = [get_rid()]
	if not space.intersect_ray(q_fwd).is_empty():
		var left_dir := dir.rotated(Vector3.UP, deg_to_rad(52.0))
		var right_dir := dir.rotated(Vector3.UP, deg_to_rad(-52.0))
		var q_l := PhysicsRayQueryParameters3D.create(origin, origin + left_dir * 2.0, CollisionLayers.WORLD)
		q_l.exclude = [get_rid()]
		dir = left_dir if space.intersect_ray(q_l).is_empty() else right_dir

	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	_face_point(global_position + dir * 2.0, delta, 8.0)


func _face_point(target: Vector3, delta: float, turn_speed: float) -> void:
	var diff := target - global_position
	diff.y = 0.0
	if diff.length_squared() < 0.001:
		return
	var target_yaw := atan2(-diff.x, -diff.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * turn_speed, 0.0, 1.0))


func _start_burst() -> void:
	_state = State.FIRE_BURST
	_burst_left = burst_size
	_burst_interval_timer = 0.14
	_attack_timer = attack_cooldown + randf_range(-0.25, 0.35)
	_state_lock_timer = burst_size * 0.14 + 0.18
	_play_anim("fire")


func _fire_single_round() -> void:
	_burst_left -= 1
	_burst_interval_timer = 0.13
	if not _player or not is_instance_valid(_player):
		return
	var muzzle_pos := muzzle_light.global_position if muzzle_light else (global_position + Vector3.UP * 1.38 - global_transform.basis.z * 0.65)
	var aim_pos := _player.global_position + Vector3(randf_range(-0.65, 0.65), randf_range(0.75, 1.45), randf_range(-0.65, 0.65))
	var dir := (aim_pos - muzzle_pos).normalized()
	var end_pos := muzzle_pos + dir * 48.0

	if muzzle_light:
		muzzle_light.light_energy = 3.5
		_muzzle_timer = 0.05
	AudioManager.play_rifle_segment(muzzle_pos, false)

	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(muzzle_pos, end_pos, CollisionLayers.ENEMY_HIT_PLAYER_MASK)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var world_root := get_tree().current_scene if get_tree().current_scene else get_parent()

	if hit.is_empty():
		if world_root:
			BulletTracer.spawn(world_root, muzzle_pos, end_pos, Color(1.0, 0.55, 0.25), 0.022)
		return

	var hit_pos: Vector3 = hit["position"]
	var col = hit["collider"]
	if world_root:
		BulletTracer.spawn(world_root, muzzle_pos, hit_pos, Color(1.0, 0.55, 0.25), 0.022)
	if col and col.is_in_group("player") and col.has_method("take_damage"):
		col.take_damage(damage_per_shot, muzzle_pos, false)


func take_damage(amount: float, source_pos: Vector3 = Vector3.ZERO, is_headshot: bool = false) -> void:
	if _state == State.DEAD:
		return
	health = maxf(0.0, health - amount)
	if source_pos != Vector3.ZERO:
		alert_at(source_pos)
		_propagate_squad_alert(source_pos)

	if archetype == Archetype.COMMANDER:
		EventBus.boss_health_changed.emit(health > 0.0, display_name, health, max_health)

	if health <= 0.0:
		_die(is_headshot)
		return

	if _state != State.FIRE_BURST:
		_state = State.HIT_STAGGER
		_state_lock_timer = 0.32
		_play_anim("hit")


func _die(is_headshot: bool) -> void:
	_state = State.DEAD
	_state_lock_timer = 0.0
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	if body_hitbox:
		body_hitbox.collision_layer = 0
		body_hitbox.set_deferred("monitorable", false)
	var head_hb := head_attach.get_node_or_null("HeadHitbox") as EnemyHitbox if head_attach else null
	if head_hb:
		head_hb.collision_layer = 0
		head_hb.set_deferred("monitorable", false)

	var die_clip := "die_1" if randf() < 0.5 else "die_2"
	_play_anim(die_clip)
	EventBus.enemy_killed.emit(display_name, is_headshot, global_position)
	if archetype == Archetype.COMMANDER:
		EventBus.boss_health_changed.emit(false, "", 0.0, 1.0)
	died.emit(self)

	# 30% chance to drop resupply pickup
	if pickup_scene and randf() < 0.30 and is_inside_tree():
		var p := pickup_scene.instantiate() as Node3D
		get_parent().add_child(p)
		p.global_position = global_position + Vector3.UP * 0.1

	get_tree().create_timer(5.5).timeout.connect(queue_free, CONNECT_ONE_SHOT)


func _play_anim(clip_key: String) -> void:
	if not _anim_player:
		return
	var full := ANIM_LIB + "/" + clip_key
	if _anim_player.has_animation(full):
		if _anim_player.current_animation != full:
			_anim_player.play(full, 0.12)
