class_name CameraRig
extends Node3D
## Tactical FPS camera rig managing trauma shake, recoil spring decay, FOV lerp, and strafe roll.

@export var camera: Camera3D

var _base_fov: float = 75.0
var _target_fov: float = 75.0
var _trauma: float = 0.0
var _shake_time: float = 0.0

var _recoil_offset: Vector2 = Vector2.ZERO
var _recoil_target: Vector2 = Vector2.ZERO
var _strafe_roll_deg: float = 0.0
var _land_dip: float = 0.0
var _bob_phase: float = 0.0
var _bob_offset: Vector3 = Vector3.ZERO


func _ready() -> void:
	if not camera:
		camera = get_node_or_null("Camera3D") as Camera3D
	_base_fov = SettingsManager.fov
	_target_fov = _base_fov
	if camera:
		camera.fov = _base_fov
	SettingsManager.settings_changed.connect(_on_settings_changed)


func _on_settings_changed() -> void:
	_base_fov = SettingsManager.fov


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func add_recoil(pitch_deg: float, yaw_deg: float) -> void:
	_recoil_target.x += pitch_deg
	_recoil_target.y += randf_range(-yaw_deg, yaw_deg)


func set_target_fov(fov_override: float) -> void:
	_target_fov = fov_override if fov_override > 10.0 else _base_fov


func trigger_land_dip(impact_speed: float) -> void:
	var strength := clampf(impact_speed / 12.0, 0.0, 1.0)
	_land_dip = maxf(_land_dip, strength * 0.12)
	add_trauma(strength * 0.22)


func update_rig(delta: float, move_speed_ratio: float, is_grounded: bool, strafe_input: float, is_ads: bool) -> void:
	if not camera:
		return

	# Smooth FOV transitions (ADS vs Sprint vs Hip)
	camera.fov = lerpf(camera.fov, _target_fov, clampf(delta * 12.0, 0.0, 1.0))

	# Recoil kick & exponential spring recovery
	_recoil_offset = _recoil_offset.lerp(_recoil_target, clampf(delta * 26.0, 0.0, 1.0))
	_recoil_target = _recoil_target.lerp(Vector2.ZERO, clampf(delta * 11.0, 0.0, 1.0))

	# Strafe roll banking
	var target_roll := -strafe_input * (0.4 if is_ads else 1.6)
	_strafe_roll_deg = lerpf(_strafe_roll_deg, target_roll, clampf(delta * 10.0, 0.0, 1.0))

	# Landing dip recovery
	_land_dip = lerpf(_land_dip, 0.0, clampf(delta * 9.0, 0.0, 1.0))

	# Head bob
	if is_grounded and move_speed_ratio > 0.12:
		_bob_phase += delta * lerpf(7.5, 13.5, clampf(move_speed_ratio, 0.0, 1.0))
		var amp := (0.008 if is_ads else 0.032) * clampf(move_speed_ratio, 0.0, 1.0)
		_bob_offset.x = cos(_bob_phase * 0.5) * amp * 0.65
		_bob_offset.y = sin(_bob_phase) * amp
	else:
		_bob_offset = _bob_offset.lerp(Vector3.ZERO, clampf(delta * 10.0, 0.0, 1.0))

	# Trauma shake
	_trauma = maxf(0.0, _trauma - delta * 2.1)
	var shake := _trauma * _trauma
	_shake_time += delta * 34.0
	var sx := sin(_shake_time * 1.13) * shake * 1.8
	var sy := cos(_shake_time * 1.47) * shake * 1.8
	var sz := sin(_shake_time * 0.91) * shake * 2.4

	camera.position = _bob_offset + Vector3(0.0, -_land_dip, 0.0)
	camera.rotation_degrees = Vector3(
		_recoil_offset.x + sx,
		_recoil_offset.y + sy,
		_strafe_roll_deg + sz
	)


func get_recoil_pitch_delta() -> float:
	return _recoil_offset.x
