class_name PlayerController
extends CharacterBody3D
## Tactical CoD-style FPS player controller: walk, sprint, crouch, crouch-slide,
## regenerating health, interaction raycast, footsteps, and NVG toggle.

const WALK_SPEED := 5.2
const SPRINT_SPEED := 8.2
const CROUCH_SPEED := 2.8
const SLIDE_SPEED := 10.6
const SLIDE_DURATION := 0.55
const JUMP_VELOCITY := 5.2
const GRAVITY := 14.5

const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.1
const STAND_EYE_Y := 1.58
const CROUCH_EYE_Y := 0.94

@export var max_health: float = 100.0
@export var regen_delay: float = 4.5
@export var regen_rate: float = 22.0

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var head: Node3D = $Head
@onready var camera_rig: CameraRig = $Head/CameraRig
@onready var weapon_controller: WeaponController = $Head/CameraRig/WeaponController
@onready var nvg_light: OmniLight3D = $Head/CameraRig/NvgLight
@onready var interact_ray: RayCast3D = $Head/CameraRig/InteractRay

var health: float = 100.0
var is_dead: bool = false
var is_sprinting: bool = false
var is_crouching: bool = false
var is_sliding: bool = false
var nvg_enabled: bool = false

var _slide_timer: float = 0.0
var _slide_dir: Vector3 = Vector3.ZERO
var _regen_cooldown: float = 0.0
var _step_timer: float = 0.0
var _was_on_floor: bool = true
var _prev_vel_y: float = 0.0
var _current_interactable: Node = null
var _interact_hold_elapsed: float = 0.0


func _ready() -> void:
	health = max_health
	collision_layer = CollisionLayers.PLAYER
	collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY
	add_to_group("player")
	if nvg_light:
		nvg_light.light_energy = 0.0
	if interact_ray:
		interact_ray.collision_mask = CollisionLayers.INTERACT_MASK
		interact_ray.collide_with_areas = true
		interact_ray.collide_with_bodies = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	EventBus.player_health_changed.emit(health, max_health)
	EventBus.player_stance_changed.emit("STAND")
	EventBus.nvg_toggled.emit(false)


func _unhandled_input(event: InputEvent) -> void:
	if is_dead or get_tree().paused:
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens := SettingsManager.mouse_sensitivity
		if weapon_controller and weapon_controller.is_ads:
			sens *= SettingsManager.ads_sensitivity_mult
		rotate_y(-mm.relative.x * sens)
		var pitch_sign := 1.0 if SettingsManager.invert_y else -1.0
		head.rotation.x = clampf(head.rotation.x + mm.relative.y * sens * pitch_sign, deg_to_rad(-85.0), deg_to_rad(85.0))
		if weapon_controller:
			weapon_controller.add_mouse_sway(mm.relative)
	elif event.is_action_pressed("nvg"):
		toggle_nvg()


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	_handle_health_regen(delta)
	_handle_movement(delta)
	_handle_interaction(delta)


func _handle_movement(delta: float) -> void:
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_dir := (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	var wants_crouch := Input.is_action_pressed("crouch")
	var wants_sprint := Input.is_action_pressed("sprint") and input_vec.y < -0.15 and not wants_crouch and not (weapon_controller and weapon_controller.is_ads)

	# Initiate crouch-slide when sprinting -> crouch on ground
	if wants_crouch and is_sprinting and is_on_floor() and not is_sliding:
		is_sliding = true
		_slide_timer = SLIDE_DURATION
		_slide_dir = move_dir if move_dir.length_squared() > 0.01 else -transform.basis.z
		AudioManager.play_3d("footstep_ground", global_position, "SFX", -2.0, 0.12, 20.0)

	if is_sliding:
		_slide_timer -= delta
		if _slide_timer <= 0.0 or not is_on_floor():
			is_sliding = false

	# Respect ceiling clearance before uncrouching
	if wants_crouch or is_sliding:
		is_crouching = true
	elif is_crouching and _can_stand():
		is_crouching = false

	is_sprinting = wants_sprint and not is_crouching and not is_sliding

	# Smooth capsule & eye height
	var cap := collision_shape.shape as CapsuleShape3D
	var target_h := CROUCH_HEIGHT if is_crouching else STAND_HEIGHT
	if cap:
		cap.height = lerpf(cap.height, target_h, clampf(delta * 12.0, 0.0, 1.0))
		collision_shape.position.y = cap.height * 0.5
	var target_eye := CROUCH_EYE_Y if is_crouching else STAND_EYE_Y
	head.position.y = lerpf(head.position.y, target_eye, clampf(delta * 12.0, 0.0, 1.0))

	# Horizontal velocity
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

	# Gravity & jump
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump") and _can_stand():
		velocity.y = JUMP_VELOCITY
		is_sliding = false
		is_crouching = false
		AudioManager.play_ui("footstep_jump", -4.0, 0.06, "SFX")

	_prev_vel_y = velocity.y
	move_and_slide()

	# Landing feedback
	if is_on_floor() and not _was_on_floor and _prev_vel_y < -3.5:
		if camera_rig:
			camera_rig.trigger_land_dip(absf(_prev_vel_y))
		AudioManager.play_ui("footstep_ground", -3.0, 0.08, "SFX")
	_was_on_floor = is_on_floor()

	# Footsteps cadence
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and flat_speed > 1.2 and not is_sliding:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.28 if is_sprinting else (0.50 if is_crouching else 0.40)
			AudioManager.play_ui("footstep_ground", -7.5 if is_crouching else -4.5, 0.12, "SFX")

	# Update stance label & camera rig
	EventBus.player_stance_changed.emit("SLIDE" if is_sliding else ("CROUCH" if is_crouching else ("SPRINT" if is_sprinting else "STAND")))
	if camera_rig:
		camera_rig.update_rig(delta, flat_speed / SPRINT_SPEED, is_on_floor(), input_vec.x, weapon_controller != null and weapon_controller.is_ads)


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
		is_dead = true
		EventBus.player_died.emit()


func resupply(ammo_mult: float = 1.0, heal_amount: float = 35.0, grenade_amount: int = 1) -> void:
	health = minf(max_health, health + heal_amount)
	EventBus.player_health_changed.emit(health, max_health)
	if weapon_controller:
		weapon_controller.resupply(ammo_mult, grenade_amount)


func toggle_nvg() -> void:
	nvg_enabled = not nvg_enabled
	AudioManager.play_ui("nvg_toggle", -3.0, 0.02, "UI")
	if nvg_light:
		nvg_light.light_energy = 1.8 if nvg_enabled else 0.0
	EventBus.nvg_toggled.emit(nvg_enabled)
