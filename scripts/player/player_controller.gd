class_name PlayerController
extends CharacterBody3D
## Tactical CoD-style PlayerController with:
## - 3rd-Person Over-the-Shoulder (animated Mixamo soldier!) & 1st-Person toggle [F]
## - Walk, Sprint, Crouch, Crouch-Slide, Jump, and Ledge Vault / Climb
## - Regenerating health, interaction ray, footsteps, NVG, and virtual touch input support

const WALK_SPEED := 5.4
const SPRINT_SPEED := 8.5
const CROUCH_SPEED := 3.0
const SLIDE_SPEED := 10.8
const SLIDE_DURATION := 0.55
const JUMP_VELOCITY := 5.5
const GRAVITY := 14.5

const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.1
const STAND_EYE_Y := 1.58
const CROUCH_EYE_Y := 0.94

@export var max_health: float = 100.0
@export var regen_delay: float = 4.5
@export var regen_rate: float = 22.0

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var third_person_body: Node3D = $ThirdPersonBody
@onready var soldier_model: Node3D = $ThirdPersonBody/SoldierModel
@onready var spring_arm: SpringArm3D = $Head/SpringArm3D
@onready var third_person_cam: Camera3D = $Head/SpringArm3D/ThirdPersonCamera
@onready var head: Node3D = $Head
@onready var camera_rig: CameraRig = $Head/CameraRig
@onready var first_person_cam: Camera3D = $Head/CameraRig/Camera3D
@onready var weapon_controller: WeaponController = $Head/CameraRig/WeaponController
@onready var nvg_light: OmniLight3D = $Head/CameraRig/NvgLight
@onready var interact_ray: RayCast3D = $Head/CameraRig/InteractRay

var health: float = 100.0
var is_dead: bool = false
var is_downed: bool = false
var is_sprinting: bool = false
var is_crouching: bool = false
var is_sliding: bool = false
var is_vaulting: bool = false
var nvg_enabled: bool = false
var is_third_person: bool = true

# Virtual touch controls vector (driven by mobile HUD)
var touch_move_vec: Vector2 = Vector2.ZERO
var touch_crouch_toggle: bool = false
var lean_target: float = 0.0
var _lean_cur: float = 0.0

var _bleedout_timer: float = 0.0
var _slide_timer: float = 0.0
var _slide_dir: Vector3 = Vector3.ZERO
var _vault_timer: float = 0.0
var _vault_start: Vector3 = Vector3.ZERO
var _vault_target: Vector3 = Vector3.ZERO
var _regen_cooldown: float = 0.0
var _step_timer: float = 0.0
var _was_on_floor: bool = true
var _prev_vel_y: float = 0.0
var _current_interactable: Node = null
var _interact_hold_elapsed: float = 0.0
var _body_ap: AnimationPlayer = null
var _body_fire_timer: float = 0.0
var _look_touch_idx: int = -1


func _ready() -> void:
	health = max_health
	collision_layer = CollisionLayers.PLAYER
	collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 0.28
	add_to_group("player")
	if nvg_light:
		nvg_light.light_energy = 0.0
	if interact_ray:
		interact_ray.collision_mask = CollisionLayers.INTERACT_MASK
		interact_ray.collide_with_areas = true
		interact_ray.collide_with_bodies = false
	_setup_third_person_body()
	set_camera_mode(SettingsManager.third_person_default)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	EventBus.player_health_changed.emit(health, max_health)
	EventBus.player_stance_changed.emit("STAND")
	EventBus.nvg_toggled.emit(false)


func _setup_third_person_body() -> void:
	if not soldier_model:
		return
	# Distinct friendly tactical olive-slate armor tint for the player character
	_tint_player_body(soldier_model, Color(0.74, 0.90, 0.82))
	_body_ap = soldier_model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if _body_ap:
		var lib := EnemySoldier.get_or_build_animation_library()
		if lib and not lib.get_animation_list().is_empty():
			if _body_ap.has_animation_library("soldier_clips"):
				_body_ap.remove_animation_library("soldier_clips")
			_body_ap.add_animation_library("soldier_clips", lib)
			_body_ap.play("soldier_clips/idle")


func _tint_player_body(n: Node, tint: Color) -> void:
	if n is MeshInstance3D and n.name != "Eyes":
		var mi := n as MeshInstance3D
		var mat := mi.get_active_material(0)
		if mat is StandardMaterial3D:
			var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			dup.albedo_color = dup.albedo_color * tint
			mi.set_surface_override_material(0, dup)
	for c in n.get_children():
		_tint_player_body(c, tint)


func set_camera_mode(third_person: bool) -> void:
	is_third_person = third_person
	if third_person_body:
		third_person_body.visible = third_person
	if weapon_controller:
		weapon_controller.set_viewmodel_visible(not third_person)
	if third_person_cam and first_person_cam:
		third_person_cam.current = third_person
		first_person_cam.current = not third_person
		if camera_rig:
			camera_rig.camera = third_person_cam if third_person else first_person_cam


func toggle_camera_mode() -> void:
	set_camera_mode(not is_third_person)
	AudioManager.play_ui("ui_click", -5.0, 0.04)


func issue_squad_command(cmd: String) -> void:
	var allies := get_tree().get_nodes_in_group("allies")
	match cmd:
		"move":
			var target := global_position - transform.basis.z * 14.0
			for a in allies:
				if a.has_method("issue_order"):
					a.issue_order(SquadAlly.Order.ADVANCE, target)
		"follow":
			for a in allies:
				if a.has_method("issue_order"):
					a.issue_order(SquadAlly.Order.FOLLOW, global_position)
		"medic":
			AudioManager.play_voice("cmd_down" if is_downed else "cmd_incoming")
			for a in allies:
				if a.has_method("call_for_medic"):
					a.call_for_medic()
		"incoming":
			AudioManager.play_voice("cmd_incoming")
			EventBus.radio_message.emit("VANGUARD", "ENEMY INCOMING! TAKE COVER!", 2.5)


func notify_weapon_fired() -> void:
	_body_fire_timer = 0.24
	if _body_ap and _body_ap.has_animation("soldier_clips/fire"):
		_body_ap.play("soldier_clips/fire", 0.06)


func apply_look_delta(delta_xy: Vector2) -> void:
	var sens := SettingsManager.mouse_sensitivity
	if weapon_controller and weapon_controller.is_ads:
		sens *= SettingsManager.ads_sensitivity_mult
	rotate_y(-delta_xy.x * sens)
	var pitch_sign := 1.0 if SettingsManager.invert_y else -1.0
	head.rotation.x = clampf(head.rotation.x + delta_xy.y * sens * pitch_sign, deg_to_rad(-78.0), deg_to_rad(78.0))
	if weapon_controller:
		weapon_controller.add_mouse_sway(delta_xy)


func _unhandled_input(event: InputEvent) -> void:
	if is_dead or get_tree().paused:
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if not DisplayServer.is_touchscreen_available():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not DisplayServer.is_touchscreen_available():
		apply_look_delta((event as InputEventMouseMotion).relative)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var vw := get_viewport().get_visible_rect().size.x
		if st.pressed:
			if _look_touch_idx == -1 and st.position.x > vw * 0.25:
				_look_touch_idx = st.index
		elif st.index == _look_touch_idx:
			_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _look_touch_idx:
			var rel := sd.relative
			if rel.length() < 90.0:
				apply_look_delta(rel * 2.65)
	elif event.is_action_pressed("nvg"):
		toggle_nvg()
	elif event.is_action_pressed("toggle_camera"):
		toggle_camera_mode()
	elif event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).physical_keycode
		if kc == KEY_X:
			issue_squad_command("move")
		elif kc == KEY_Z:
			issue_squad_command("follow")
		elif kc == KEY_Q:
			issue_squad_command("medic")
		elif kc == KEY_4 and weapon_controller:
			weapon_controller.equip_slot(3)


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if is_downed:
		_process_downed(delta)
		return

	_handle_health_regen(delta)
	if is_vaulting:
		_process_vault(delta)
	else:
		_handle_movement(delta)
	_handle_interaction(delta)
	_update_third_person_visuals(delta)


func _process_downed(delta: float) -> void:
	_bleedout_timer -= delta
	head.position.y = lerpf(head.position.y, 0.56, clampf(delta * 8.0, 0.0, 1.0))
	if third_person_body:
		third_person_body.scale = Vector3.ONE
		third_person_body.position.y = 0.0
	if soldier_model:
		soldier_model.rotation_degrees.x = 0.0
	if _body_ap and _body_ap.has_animation("soldier_clips/die_1") and _body_ap.current_animation != "soldier_clips/die_1":
		_body_ap.play("soldier_clips/die_1", 0.15)
	# Very slow crawl while downed
	var kb_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var input_vec := kb_vec if kb_vec.length_squared() > 0.01 else touch_move_vec
	var move_dir := (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
	velocity.x = move_dir.x * 1.15
	velocity.z = move_dir.z * 1.15
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()
	EventBus.player_stance_changed.emit("DOWNED • BLEEDOUT %ds" % ceili(maxf(0.0, _bleedout_timer)))
	if _bleedout_timer <= 0.0:
		is_downed = false
		is_dead = true
		EventBus.player_died.emit()


func complete_revive(restored_hp: float = 70.0) -> void:
	is_downed = false
	health = clampf(restored_hp, 25.0, max_health)
	_regen_cooldown = 2.0
	if third_person_body:
		third_person_body.scale = Vector3.ONE
		third_person_body.position.y = 0.0
	if soldier_model:
		soldier_model.rotation_degrees.x = 0.0
	if _body_ap and _body_ap.has_animation("soldier_clips/idle"):
		_body_ap.play("soldier_clips/idle", 0.15)
	EventBus.player_health_changed.emit(health, max_health)
	EventBus.player_revived.emit()


var _vault_arc_height: float = 0.24
var _vault_duration: float = 0.28


func _try_start_vault() -> bool:
	if is_vaulting or not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var fwd := -transform.basis.z
	# Check waist or chest obstacle in front (covers low stone walls AND wrought-iron fences)
	var hit: Dictionary = {}
	for h_probe: float in [0.55, 1.15, 1.55]:
		var low_from: Vector3 = global_position + Vector3.UP * h_probe
		var low_to: Vector3 = low_from + fwd * 1.35
		var q1 := PhysicsRayQueryParameters3D.create(low_from, low_to, CollisionLayers.WORLD)
		q1.exclude = [get_rid()]
		hit = space.intersect_ray(q1)
		if not hit.is_empty():
			break
	if hit.is_empty():
		return false
	# Check clear headroom above fence/ledge (up to 2.15m obstacle height)
	var high_from := global_position + Vector3.UP * 2.28
	var high_to := high_from + fwd * 1.85
	var q2 := PhysicsRayQueryParameters3D.create(high_from, high_to, CollisionLayers.WORLD)
	q2.exclude = [get_rid()]
	if not space.intersect_ray(q2).is_empty():
		return false
	# 1) Try standard ledge top directly ahead
	var down_from := global_position + fwd * 1.05 + Vector3.UP * 2.25
	var down_to := global_position + fwd * 1.05 + Vector3.UP * 0.25
	var q3 := PhysicsRayQueryParameters3D.create(down_from, down_to, CollisionLayers.WORLD)
	q3.exclude = [get_rid()]
	var ledge := space.intersect_ray(q3)
	if not ledge.is_empty():
		var ledge_y: float = (ledge["position"] as Vector3).y
		var dy := ledge_y - global_position.y
		if dy >= 0.35 and dy <= 2.15:
			is_vaulting = true
			is_sliding = false
			is_crouching = false
			_vault_timer = 0.0
			_vault_duration = 0.32
			_vault_arc_height = 0.26
			_vault_start = global_position
			_vault_target = Vector3((ledge["position"] as Vector3).x, ledge_y + 0.08, (ledge["position"] as Vector3).z)
			velocity = Vector3.ZERO
			AudioManager.play_ui("footstep_jump", -3.0, 0.05, "SFX")
			return true
	# 2) Thin fence scaling: arc cleanly UP and OVER the fence rail to walkable ground on the far side!
	var far_from := global_position + fwd * 1.75 + Vector3.UP * 2.25
	var far_to := global_position + fwd * 1.75 - Vector3.UP * 1.5
	var q4 := PhysicsRayQueryParameters3D.create(far_from, far_to, CollisionLayers.WORLD)
	q4.exclude = [get_rid()]
	var far_hit := space.intersect_ray(q4)
	if far_hit.is_empty():
		return false
	var far_pos: Vector3 = far_hit["position"]
	is_vaulting = true
	is_sliding = false
	is_crouching = false
	_vault_timer = 0.0
	_vault_duration = 0.44
	_vault_arc_height = 1.95
	_vault_start = global_position
	_vault_target = Vector3(far_pos.x, far_pos.y + 0.08, far_pos.z)
	velocity = Vector3.ZERO
	AudioManager.play_ui("footstep_jump", -2.0, 0.05, "SFX")
	return true


func _process_vault(delta: float) -> void:
	_vault_timer += delta
	var t := clampf(_vault_timer / _vault_duration, 0.0, 1.0)
	var arc := sin(t * PI) * _vault_arc_height
	global_position = _vault_start.lerp(_vault_target, t) + Vector3.UP * arc
	EventBus.player_stance_changed.emit("SCALE FENCE" if _vault_arc_height > 0.8 else "VAULT")
	if t >= 1.0:
		is_vaulting = false
		global_position = _vault_target



func _handle_movement(delta: float) -> void:
	var kb_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var input_vec := kb_vec if kb_vec.length_squared() > 0.01 else touch_move_vec
	var move_dir := (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	var wants_crouch := Input.is_action_pressed("crouch") or touch_crouch_toggle
	var wants_sprint := (Input.is_action_pressed("sprint") or touch_move_vec.y < -0.78) and input_vec.y < -0.15 and not wants_crouch and not (weapon_controller and weapon_controller.is_ads)

	if wants_crouch and is_sprinting and is_on_floor() and not is_sliding:
		is_sliding = true
		_slide_timer = SLIDE_DURATION
		_slide_dir = move_dir if move_dir.length_squared() > 0.01 else -transform.basis.z
		AudioManager.play_3d("footstep_ground", global_position, "SFX", -2.0, 0.12, 20.0)

	if is_sliding:
		_slide_timer -= delta
		if _slide_timer <= 0.0 or not is_on_floor():
			is_sliding = false

	if wants_crouch or is_sliding:
		is_crouching = true
	elif is_crouching and _can_stand():
		is_crouching = false

	is_sprinting = wants_sprint and not is_crouching and not is_sliding

	var cap := collision_shape.shape as CapsuleShape3D
	var target_h := CROUCH_HEIGHT if is_crouching else STAND_HEIGHT
	if cap:
		cap.height = lerpf(cap.height, target_h, clampf(delta * 12.0, 0.0, 1.0))
		collision_shape.position.y = cap.height * 0.5
	var is_ads_now := weapon_controller != null and weapon_controller.is_ads
	var target_eye := (CROUCH_EYE_Y + 0.42) if (is_crouching and is_ads_now) else (CROUCH_EYE_Y if is_crouching else STAND_EYE_Y)
	head.position.y = lerpf(head.position.y, target_eye, clampf(delta * 12.0, 0.0, 1.0))

	# Tactical wall-corner lean (◀ / ▶) with side raycast so camera never clips into a wall
	var allowed_lean := lean_target
	if absf(lean_target) > 0.1 and is_inside_tree():
		var space := get_world_3d().direct_space_state
		var side_dir := transform.basis.x * signf(lean_target)
		var from_p := global_position + Vector3.UP * head.position.y
		var q_lean := PhysicsRayQueryParameters3D.create(from_p, from_p + side_dir * 0.65, CollisionLayers.WORLD)
		q_lean.exclude = [get_rid()]
		if not space.intersect_ray(q_lean).is_empty():
			allowed_lean = lean_target * 0.25
	_lean_cur = lerpf(_lean_cur, allowed_lean, clampf(delta * 11.0, 0.0, 1.0))
	head.position.x = _lean_cur * 0.48
	head.rotation.z = deg_to_rad(-_lean_cur * 9.5)

	if is_sliding:
		var slide_speed := lerpf(CROUCH_SPEED, SLIDE_SPEED, clampf(_slide_timer / SLIDE_DURATION, 0.0, 1.0))
		velocity.x = _slide_dir.x * slide_speed
		velocity.z = _slide_dir.z * slide_speed
	else:
		var speed := WALK_SPEED
		if is_sprinting:
			speed = SPRINT_SPEED
		elif is_crouching:
			speed = CROUCH_SPEED
		elif weapon_controller and weapon_controller.is_ads:
			speed = WALK_SPEED * 0.65
		var accel := 12.0 if is_on_floor() else 4.0
		velocity.x = lerpf(velocity.x, move_dir.x * speed, clampf(delta * accel, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, move_dir.z * speed, clampf(delta * accel, 0.0, 1.0))

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump") and _can_stand():
		if not _try_start_vault():
			velocity.y = JUMP_VELOCITY
			is_sliding = false
			is_crouching = false
			touch_crouch_toggle = false
			AudioManager.play_ui("footstep_jump", -4.0, 0.06, "SFX")

	if is_on_floor() and move_dir.length_squared() > 0.04 and not is_sliding:
		_try_step_up_stair(move_dir)

	_prev_vel_y = velocity.y
	move_and_slide()

	if is_on_floor() and not _was_on_floor and _prev_vel_y < -3.5:
		if camera_rig:
			camera_rig.trigger_land_dip(absf(_prev_vel_y))
		AudioManager.play_ui("footstep_ground", -3.0, 0.08, "SFX")
	_was_on_floor = is_on_floor()

	var flat_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and flat_speed > 1.2 and not is_sliding:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.28 if is_sprinting else (0.50 if is_crouching else 0.40)
			AudioManager.play_ui("footstep_ground", -7.5 if is_crouching else -4.5, 0.12, "SFX")

	var cam_tag := "3P" if is_third_person else "1P"
	EventBus.player_stance_changed.emit("%s • %s" % [cam_tag, "SLIDE" if is_sliding else ("CROUCH" if is_crouching else ("SPRINT" if is_sprinting else "STAND"))])
	if camera_rig:
		camera_rig.update_rig(delta, flat_speed / SPRINT_SPEED, is_on_floor(), input_vec.x, weapon_controller != null and weapon_controller.is_ads)


func _update_third_person_visuals(delta: float) -> void:
	if not is_third_person:
		return
	# Tighten over-the-shoulder camera when aiming down sights (ADS)
	if spring_arm:
		var is_ads := weapon_controller != null and weapon_controller.is_ads
		var target_len := 1.45 if is_ads else 2.65
		spring_arm.spring_length = lerpf(spring_arm.spring_length, target_len, clampf(delta * 10.0, 0.0, 1.0))
	if third_person_body:
		third_person_body.scale = Vector3.ONE
		var target_y := -0.20 if is_crouching else 0.0
		third_person_body.position.y = lerpf(third_person_body.position.y, target_y, clampf(delta * 10.0, 0.0, 1.0))
	if soldier_model:
		var target_lean := 14.0 if is_crouching else 0.0
		soldier_model.rotation_degrees.x = lerpf(soldier_model.rotation_degrees.x, target_lean, clampf(delta * 10.0, 0.0, 1.0))
	if _body_fire_timer > 0.0:
		_body_fire_timer -= delta
	elif _body_ap:
		var flat_spd := Vector2(velocity.x, velocity.z).length()
		var clip := "soldier_clips/run" if flat_spd > 0.15 else "soldier_clips/idle"
		if _body_ap.has_animation(clip):
			if not _body_ap.is_playing() or _body_ap.current_animation != clip:
				_body_ap.play(clip, 0.12)
			_body_ap.speed_scale = clampf(flat_spd / 4.0, 0.72, 1.55) if flat_spd > 0.15 else 1.0


func _try_step_up_stair(move_dir: Vector3) -> void:
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var dir := Vector3(move_dir.x, 0.0, move_dir.z).normalized()
	# Raycast at shin height (0.14m): if blocked by a stair riser, check if 0.50m above is clear
	var low_from := global_position + Vector3.UP * 0.14
	var q_low := PhysicsRayQueryParameters3D.create(low_from, low_from + dir * 0.62, CollisionLayers.WORLD)
	q_low.exclude = [get_rid()]
	if space.intersect_ray(q_low).is_empty():
		return
	var high_from := global_position + Vector3.UP * 0.52
	var q_high := PhysicsRayQueryParameters3D.create(high_from, high_from + dir * 0.72, CollisionLayers.WORLD)
	q_high.exclude = [get_rid()]
	if not space.intersect_ray(q_high).is_empty():
		return
	# Find the exact top surface of the stair tread
	var down_from := global_position + dir * 0.56 + Vector3.UP * 0.54
	var down_to := global_position + dir * 0.56 + Vector3.UP * 0.04
	var q_down := PhysicsRayQueryParameters3D.create(down_from, down_to, CollisionLayers.WORLD)
	q_down.exclude = [get_rid()]
	var hit := space.intersect_ray(q_down)
	if hit.is_empty():
		return
	var step_h: float = (hit["position"] as Vector3).y - global_position.y
	if step_h > 0.04 and step_h <= 0.44:
		global_position.y += step_h + 0.02


func _can_stand() -> bool:
	if not is_inside_tree():
		return true
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.UP * (STAND_HEIGHT + 0.08), CollisionLayers.WORLD)
	q.exclude = [get_rid()]
	return space.intersect_ray(q).is_empty()


func _handle_health_regen(delta: float) -> void:
	if _regen_cooldown > 0.0:
		_regen_cooldown -= delta
		return
	if health < max_health:
		health = minf(max_health, health + regen_rate * delta)
		EventBus.player_health_changed.emit(health, max_health)


func _handle_interaction(delta: float) -> void:
	if not interact_ray:
		return
	interact_ray.force_raycast_update()
	var target: Node = null
	if interact_ray.is_colliding():
		var col := interact_ray.get_collider()
		if col and col.has_method("get_interact_prompt"):
			var p := str(col.get_interact_prompt())
			if not p.is_empty():
				target = col

	if target != _current_interactable:
		_current_interactable = target
		_interact_hold_elapsed = 0.0

	if not _current_interactable:
		EventBus.interact_prompt_changed.emit(false, "", 0.0)
		return

	var prompt := str(_current_interactable.get_interact_prompt())
	var hold_needed := bool(_current_interactable.has_method("is_hold_interact") and _current_interactable.is_hold_interact())
	if hold_needed:
		var dur := float(_current_interactable.get("hold_duration")) if _current_interactable.get("hold_duration") != null else 1.5
		if Input.is_action_pressed("interact"):
			_interact_hold_elapsed += delta
			var prog := clampf(_interact_hold_elapsed / maxf(0.1, dur), 0.0, 1.0)
			EventBus.interact_prompt_changed.emit(true, prompt, prog)
			if _interact_hold_elapsed >= dur:
				_interact_hold_elapsed = 0.0
				_current_interactable.interact(self)
		else:
			_interact_hold_elapsed = 0.0
			EventBus.interact_prompt_changed.emit(true, prompt, 0.0)
	else:
		EventBus.interact_prompt_changed.emit(true, prompt, 0.0)
		if Input.is_action_just_pressed("interact"):
			_current_interactable.interact(self)


func take_damage(amount: float, source_pos: Vector3 = Vector3.ZERO, _is_headshot: bool = false) -> void:
	if is_dead:
		return
	var scaled := amount * GameManager.get_difficulty_damage_mult()
	health = maxf(0.0, health - scaled)
	_regen_cooldown = regen_delay
	AudioManager.play_ui("player_hurt", -2.0, 0.08, "SFX")
	if camera_rig:
		camera_rig.add_trauma(clampf(scaled / 42.0, 0.12, 0.55))
	EventBus.player_health_changed.emit(health, max_health)
	EventBus.player_damaged_from.emit(source_pos, scaled)
	if health <= 0.0:
		if not is_downed and _has_alive_ally():
			is_downed = true
			_bleedout_timer = 26.0
			if weapon_controller:
				weapon_controller.equip_slot(1, true)  # Pull M9 sidearm for Last Stand!
			AudioManager.play_voice("cmd_down")
			EventBus.radio_message.emit("VANGUARD", "I'M DOWN! NEED A MEDIC!", 3.2)
			EventBus.player_downed.emit()
		elif not is_downed:
			is_dead = true
			EventBus.player_died.emit()


func _has_alive_ally() -> bool:
	if not is_inside_tree():
		return false
	for a in get_tree().get_nodes_in_group("allies"):
		if is_instance_valid(a) and a.has_method("is_able_to_revive") and bool(a.is_able_to_revive()):
			return true
	return false


func resupply(ammo_mult: float = 1.0, heal_amount: float = 35.0, grenade_amount: int = 1) -> void:
	health = minf(max_health, health + heal_amount)
	EventBus.player_health_changed.emit(health, max_health)
	if weapon_controller:
		weapon_controller.resupply(ammo_mult, grenade_amount)


func toggle_nvg() -> void:
	nvg_enabled = not nvg_enabled
	AudioManager.play_ui("nvg_toggle", -3.0, 0.02, "UI")
	if nvg_light:
		nvg_light.light_energy = 2.1 if nvg_enabled else 0.0
	EventBus.nvg_toggled.emit(nvg_enabled)
