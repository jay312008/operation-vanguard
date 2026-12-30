class_name WeaponController
extends Node3D
## Multi-weapon FPS controller (M4A1, M9, M870) with FBX viewmodels/animations,
## ADS, procedural sway/bob/recoil, hitscan ballistics, tracers, frag grenades, and melee.

@export var camera_rig_path: NodePath = NodePath("..")
@export var weapon_paths: Array[String] = [
	"res://data/weapons/m4a1_rifle.tres",
	"res://data/weapons/m9_pistol.tres",
	"res://data/weapons/m870_shotgun.tres",
	"res://data/weapons/m24_sniper.tres",
	"res://data/weapons/combat_knife.tres",
]
@export var frag_scene: PackedScene = preload("res://scenes/combat/frag_grenade.tscn")

@onready var camera_rig: CameraRig = get_node_or_null(camera_rig_path) as CameraRig
@onready var model_pivot: Node3D = $ModelPivot
@onready var muzzle_light: OmniLight3D = $ModelPivot/MuzzleLight
@onready var muzzle_sprite: Sprite3D = $ModelPivot/MuzzleSprite

var weapons: Array[WeaponData] = []
var current_index: int = 0
var current_weapon: WeaponData = null
var ammo_state: Dictionary = {}  # weapon_id -> {mag: int, reserve: int}

var grenade_count: int = 3
var is_ads: bool = false
var is_reloading: bool = false
var touch_fire_held: bool = false
var touch_ads_toggle: bool = false
var auto_fire_enabled: bool = true
var _autofire_check_timer: float = 0.0
var _autofire_locked: bool = false
var _fire_timer: float = 0.0
var _reload_timer: float = 0.0
var _melee_timer: float = 0.0
var _muzzle_flash_timer: float = 0.0
var _bloom_deg: float = 0.0
var _sway_offset: Vector2 = Vector2.ZERO
var _bob_phase: float = 0.0
var _kick_z: float = 0.0
var _kick_rot_x: float = 0.0
var _melee_punch_z: float = 0.0
var _equip_dip: float = 0.0

var _active_model: Node3D = null
var _active_ap: AnimationPlayer = null
var _fp_arms: Node3D = null
var _fp_arms_ap: AnimationPlayer = null
var _weapon_models: Dictionary = {}
var _weapon_aps: Dictionary = {}
var _player_ref: CharacterBody3D = null
var _muzzle_local_pos: Vector3 = Vector3(0.0, 0.14, -0.62)


func _ready() -> void:
	_player_ref = get_owner() as CharacterBody3D
	if not _player_ref:
		var p := get_parent()
		while p and not (p is CharacterBody3D):
			p = p.get_parent()
		_player_ref = p as CharacterBody3D

	if muzzle_light:
		muzzle_light.light_energy = 0.0
	if muzzle_sprite:
		muzzle_sprite.visible = false
		if ResourceLoader.exists("res://assets/vfx/muzzle_flash.png"):
			muzzle_sprite.texture = load("res://assets/vfx/muzzle_flash.png") as Texture2D

	_setup_fp_arms()

	for path in weapon_paths:
		if ResourceLoader.exists(path):
			var wd := load(path) as WeaponData
			if wd:
				weapons.append(wd)
				ammo_state[wd.weapon_id] = {
					"mag": wd.magazine_size,
					"reserve": wd.reserve_ammo,
				}
				_preload_weapon_model(wd)

	if not weapons.is_empty():
		equip_slot(0, true)
	EventBus.grenade_count_changed.emit(grenade_count)


func _setup_fp_arms() -> void:
	# Gloved hands are built directly into viewmodel_ak.glb & viewmodel_deagle.glb (zero hand/gun misalignment!)
	_fp_arms = null
	_fp_arms_ap = null


func _build_knife_viewmodel() -> Node3D:
	const KNIFE_FBX := "res://assets/weapons/knife/Knife.fbx"
	if ResourceLoader.exists(KNIFE_FBX):
		var ps := load(KNIFE_FBX) as PackedScene
		if ps:
			var inst := ps.instantiate() as Node3D
			if inst:
				inst.name = "CombatKnifeVisual"
				inst.position = Vector3(0.05, -0.04, -0.18)
				inst.rotation_degrees = Vector3(12.0, -58.0, 24.0)
				inst.scale = Vector3.ONE * 32.0
				_ensure_albedo(inst, "res://assets/weapons/knife/Knife_Diffuse.png")
				return inst
	var root := Node3D.new()
	root.name = "CombatKnifeVisual"
	return root


func _preload_weapon_model(wd: WeaponData) -> void:
	if wd.weapon_id == "knife":
		var k := _build_knife_viewmodel()
		k.visible = false
		model_pivot.add_child(k)
		_weapon_models[wd.weapon_id] = k
		return
	# Use complete rigged gloved-hands viewmodels for Rifle (AK-47) & Pistol (Desert Eagle)
	var model_res := wd.model_path
	var is_gloved_vm := false
	if (wd.weapon_id == "m4a1" or wd.weapon_id == "sniper") and ResourceLoader.exists("res://assets/warzone/viewmodels/viewmodel_ak.glb"):
		model_res = "res://assets/warzone/viewmodels/viewmodel_ak.glb"
		is_gloved_vm = true
	elif wd.weapon_id == "m9" and ResourceLoader.exists("res://assets/warzone/viewmodels/viewmodel_deagle.glb"):
		model_res = "res://assets/warzone/viewmodels/viewmodel_deagle.glb"
		is_gloved_vm = true
	if model_res.is_empty() or not ResourceLoader.exists(model_res):
		return
	var ps := load(model_res) as PackedScene
	if not ps:
		return
	var inst := ps.instantiate() as Node3D
	if not inst:
		return
	inst.visible = false

	if is_gloved_vm:
		if wd.weapon_id == "m4a1":
			inst.position = Vector3(0.09, -0.13, 0.24)
			inst.rotation_degrees = Vector3(0.0, 2.0, 0.0)
			inst.scale = Vector3.ONE * 1.26
		elif wd.weapon_id == "sniper":
			inst.position = Vector3(0.09, -0.13, 0.22)
			inst.rotation_degrees = Vector3(0.0, 2.0, 0.0)
			inst.scale = Vector3(1.22, 1.22, 1.48)
		elif wd.weapon_id == "m9":
			inst.position = Vector3(0.02, 0.10, 0.10)
			inst.rotation_degrees = Vector3.ZERO
			inst.scale = Vector3.ONE * 1.10
	else:
		if wd.weapon_id == "m4a1":
			inst.rotation_degrees = Vector3(0.0, 90.0, 0.0)
			inst.scale = Vector3.ONE
		elif wd.weapon_id == "m9":
			inst.rotation_degrees = Vector3(0.0, 90.0, 0.0)
			inst.scale = Vector3.ONE
		elif wd.weapon_id == "m870":
			inst.rotation_degrees = Vector3(0.0, 90.0, 0.0)
			inst.scale = Vector3.ONE * 0.17
		if not wd.albedo_path.is_empty():
			_ensure_albedo(inst, wd.albedo_path)

	_disable_shadows_recursive(inst)
	model_pivot.add_child(inst)
	_weapon_models[wd.weapon_id] = inst

	var ap := _find_anim_player(inst)
	if not is_gloved_vm and not ap and (not wd.fire_anim_fbx.is_empty() or not wd.reload_anim_fbx.is_empty()):
		ap = AnimationPlayer.new()
		ap.name = "WeaponAnimPlayer"
		inst.add_child(ap)
	if ap and not is_gloved_vm:
		_load_weapon_clips(ap, wd)
		_weapon_aps[wd.weapon_id] = ap


func _load_weapon_clips(ap: AnimationPlayer, wd: WeaponData) -> void:
	var lib := AnimationLibrary.new()
	var map := {
		"base": wd.base_pose_fbx,
		"fire": wd.fire_anim_fbx,
		"reload": wd.reload_anim_fbx,
	}
	for key in map:
		var path: String = map[key]
		if path.is_empty() or not ResourceLoader.exists(path):
			continue
		var clip := _extract_first_anim(path)
		if clip:
			lib.add_animation(key, clip)
	if not lib.get_animation_list().is_empty():
		if ap.has_animation_library("wpn"):
			ap.remove_animation_library("wpn")
		ap.add_animation_library("wpn", lib)


func _extract_first_anim(fbx_path: String) -> Animation:
	var ps := load(fbx_path) as PackedScene
	if not ps:
		return null
	var inst := ps.instantiate()
	var ap := _find_anim_player(inst)
	var out: Animation = null
	if ap and not ap.get_animation_list().is_empty():
		var anim := ap.get_animation(ap.get_animation_list()[0])
		if anim:
			out = anim.duplicate()
	inst.free()
	return out


func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var found := _find_anim_player(c)
		if found:
			return found
	return null


func _ensure_albedo(node: Node, tex_path: String) -> void:
	if not ResourceLoader.exists(tex_path):
		return
	var tex := load(tex_path) as Texture2D
	if not tex:
		return
	_apply_albedo_recursive(node, tex)


func _apply_albedo_recursive(node: Node, tex: Texture2D) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			var needs_override := false
			for s in range(mi.mesh.get_surface_count()):
				var m := mi.get_active_material(s)
				if not m or (m is StandardMaterial3D and (m as StandardMaterial3D).albedo_texture == null):
					needs_override = true
					break
			if needs_override:
				var sm := StandardMaterial3D.new()
				sm.albedo_texture = tex
				sm.roughness = 0.58
				sm.metallic = 0.25
				mi.material_override = sm
	for c in node.get_children():
		_apply_albedo_recursive(c, tex)


func add_mouse_sway(delta_xy: Vector2) -> void:
	_sway_offset.x = clampf(_sway_offset.x - delta_xy.x * 0.00045, -0.04, 0.04)
	_sway_offset.y = clampf(_sway_offset.y + delta_xy.y * 0.00045, -0.03, 0.03)


func equip_slot(idx: int, silent: bool = false) -> void:
	if weapons.is_empty():
		return
	var target := wrapi(idx, 0, weapons.size())
	if target == current_index and current_weapon != null and not silent:
		return
	is_reloading = false
	_reload_timer = 0.0
	EventBus.reloading_state_changed.emit(false, 0.0)

	if _active_model:
		_active_model.visible = false
	current_index = target
	current_weapon = weapons[current_index]
	_active_model = _weapon_models.get(current_weapon.weapon_id) as Node3D
	_active_ap = _weapon_aps.get(current_weapon.weapon_id) as AnimationPlayer
	if _active_model:
		_active_model.visible = true
	if current_weapon.weapon_id == "m4a1":
		_muzzle_local_pos = Vector3(0.0, 0.14, -0.62)
	elif current_weapon.weapon_id == "m9":
		_muzzle_local_pos = Vector3(0.0, 0.10, -0.24)
	else:
		_muzzle_local_pos = Vector3(0.0, 0.06, -0.66)

	if muzzle_sprite:
		muzzle_sprite.position = _muzzle_local_pos
	if muzzle_light:
		muzzle_light.position = _muzzle_local_pos + Vector3(0.0, 0.0, -0.08)

	_equip_dip = 0.18
	if not silent:
		AudioManager.play_ui("change_weapon", -3.0, 0.05)
	_play_wpn_anim("base")
	_emit_ammo()
	EventBus.weapon_equipped.emit(current_weapon, current_index)


func _process(delta: float) -> void:
	if not current_weapon or get_tree().paused:
		return

	_fire_timer = maxf(0.0, _fire_timer - delta)
	_melee_timer = maxf(0.0, _melee_timer - delta)
	_bloom_deg = maxf(0.0, _bloom_deg - delta * 4.5)

	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta
		if _muzzle_flash_timer <= 0.0:
			if muzzle_sprite:
				muzzle_sprite.visible = false
			if muzzle_light:
				muzzle_light.light_energy = 0.0

	if is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	if GameManager.is_mission_active:
		_handle_weapon_input()

	_update_viewmodel_pose(delta)


func _handle_weapon_input() -> void:
	if Input.is_action_just_pressed("weapon_1"):
		equip_slot(0)
	elif Input.is_action_just_pressed("weapon_2"):
		equip_slot(1)
	elif Input.is_action_just_pressed("weapon_3"):
		equip_slot(2)
	elif Input.is_action_just_pressed("weapon_next"):
		equip_slot(current_index + 1)
	elif Input.is_action_just_pressed("weapon_prev"):
		equip_slot(current_index - 1)

	is_ads = (Input.is_action_pressed("aim") or touch_ads_toggle) and not is_reloading
	if _active_model and current_weapon:
		var is_sniper_scoped := is_ads and current_weapon.weapon_id == "sniper"
		var third_p := _player_ref != null and bool(_player_ref.get("is_third_person"))
		_active_model.visible = (not third_p) and (not is_sniper_scoped)
	if camera_rig:
		var is_sprinting := _player_ref != null and bool(_player_ref.get("is_sprinting"))
		var target_fov := current_weapon.ads_fov if is_ads else (SettingsManager.fov + (6.0 if is_sprinting else 0.0))
		camera_rig.set_target_fov(target_fov)

	if Input.is_action_just_pressed("reload") and not is_reloading:
		start_reload()
	if Input.is_action_just_pressed("grenade"):
		throw_grenade()
	if Input.is_action_just_pressed("melee"):
		perform_melee()

	_autofire_check_timer -= get_process_delta_time()
	if _autofire_check_timer <= 0.0:
		_autofire_check_timer = 0.06
		_autofire_locked = auto_fire_enabled and current_weapon.weapon_id != "knife" and _is_crosshair_on_enemy()

	if not is_reloading and _fire_timer <= 0.0:
		var touch_on := _is_touch_active()
		var wants_fire := false
		if touch_on:
			# Never fire from emulated mouse clicks during screen drags!
			if touch_fire_held:
				wants_fire = true
			elif _autofire_locked:
				wants_fire = true
		else:
			wants_fire = Input.is_action_pressed("fire") if current_weapon.is_automatic else Input.is_action_just_pressed("fire")
		if wants_fire:
			try_fire()


func _disable_shadows_recursive(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_disable_shadows_recursive(c)


func _is_touch_active() -> bool:
	if SettingsManager.touch_controls_mode == 1:
		return true
	if SettingsManager.touch_controls_mode == 2:
		return false
	return DisplayServer.is_touchscreen_available()


func _is_crosshair_on_enemy() -> bool:
	if not is_inside_tree() or not current_weapon:
		return false
	var active_cam := get_viewport().get_camera_3d()
	if not active_cam:
		return false
	var origin := active_cam.global_position
	var fwd := -active_cam.global_transform.basis.z
	var end_pos := origin + fwd * minf(current_weapon.shot_range, 75.0)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, end_pos, CollisionLayers.HITSCAN_MASK)
	q.collide_with_areas = true
	q.collide_with_bodies = true
	if _player_ref:
		q.exclude = [_player_ref.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	var col = hit.get("collider")
	return col is EnemyHitbox or (col is Node and (col as Node).is_in_group("enemies"))


func _update_viewmodel_pose(delta: float) -> void:
	var target_pos := current_weapon.ads_position if is_ads else current_weapon.hip_position
	var is_moving := false
	var speed_ratio := 0.0
	var is_sprinting := false
	var is_sliding := false
	var is_airborne := false
	if _player_ref:
		var flat_v := Vector2(_player_ref.velocity.x, _player_ref.velocity.z).length()
		speed_ratio = clampf(flat_v / 8.2, 0.0, 1.0)
		is_moving = flat_v > 0.30 and _player_ref.is_on_floor()
		is_sprinting = bool(_player_ref.get("is_sprinting"))
		is_sliding = bool(_player_ref.get("is_sliding"))
		is_airborne = not _player_ref.is_on_floor()

	# Organic idle breathing + expressive figure-8 walk & tactical sprint swing
	var t_now := Time.get_ticks_msec() * 0.001
	var breath := Vector3(sin(t_now * 1.4) * 0.0025, sin(t_now * 2.2) * 0.0035, 0.0) if not is_ads else Vector3.ZERO
	if is_moving:
		_bob_phase += delta * lerpf(7.0, 14.5, speed_ratio)
	var bob_amp := (0.003 if is_ads else (0.032 if is_sprinting else 0.020)) * speed_ratio
	var bob_vec := Vector3(cos(_bob_phase * 0.5) * bob_amp, -absf(sin(_bob_phase * 0.5)) * bob_amp * 0.95, 0.0) if is_moving else Vector3.ZERO
	var sprint_roll := sin(_bob_phase * 0.5) * (6.5 if is_sprinting else 2.2) * speed_ratio if (is_moving and not is_ads) else 0.0

	_sway_offset = _sway_offset.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))
	_kick_z = lerpf(_kick_z, 0.0, clampf(delta * 18.0, 0.0, 1.0))
	_kick_rot_x = lerpf(_kick_rot_x, 0.0, clampf(delta * 16.0, 0.0, 1.0))
	_melee_punch_z = lerpf(_melee_punch_z, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	_equip_dip = lerpf(_equip_dip, 0.0, clampf(delta * 8.5, 0.0, 1.0))

	# 3-stage tactical reload animation: 1) cant & drop mag, 2) mag-slap thump, 3) bolt-rack tug
	var reload_off := Vector3.ZERO
	var reload_rot := Vector3.ZERO
	if is_reloading and current_weapon.reload_time > 0.05:
		var rprog := clampf(1.0 - (_reload_timer / current_weapon.reload_time), 0.0, 1.0)
		var env := sin(rprog * PI)
		var slap := exp(-pow((rprog - 0.56) / 0.07, 2.0)) * 0.055
		var bolt := exp(-pow((rprog - 0.80) / 0.06, 2.0)) * 0.065
		reload_off = Vector3(-0.06 * env, -0.20 * env + slap, bolt)
		reload_rot = Vector3(-24.0 * env + bolt * 140.0, -18.0 * env, 32.0 * env)

	var melee_arc := Vector3.ZERO
	var melee_rot := Vector3.ZERO
	if _melee_punch_z < -0.005:
		var mf := clampf(absf(_melee_punch_z) / 0.28, 0.0, 1.0)
		melee_arc = Vector3(-0.18 * mf, -0.06 * mf, _melee_punch_z * 1.15)
		melee_rot = Vector3(-32.0 * mf, 42.0 * mf, -48.0 * mf)

	var stance_pos := Vector3.ZERO
	var stance_rot := Vector3.ZERO
	if is_sliding and not is_ads:
		stance_pos = Vector3(-0.04, -0.06, 0.02)
		stance_rot = Vector3(-6.0, 10.0, 22.0)
	elif is_sprinting and not is_ads and not is_reloading:
		stance_pos = Vector3(-0.07, -0.045, 0.03)
		stance_rot = Vector3(-14.0, 28.0, 14.0)
	elif is_airborne and not is_ads:
		stance_pos = Vector3(0.0, -0.035, 0.0)
		stance_rot = Vector3(-5.0, 0.0, 0.0)

	var desired_pos := target_pos + breath + bob_vec + stance_pos + melee_arc + reload_off + Vector3(_sway_offset.x, _sway_offset.y - _equip_dip, _kick_z)
	model_pivot.position = model_pivot.position.lerp(desired_pos, clampf(delta * 16.0, 0.0, 1.0))

	var target_rot := Vector3(_kick_rot_x, 0.0, sprint_roll) + stance_rot + reload_rot + melee_rot
	model_pivot.rotation_degrees = model_pivot.rotation_degrees.lerp(target_rot, clampf(delta * 13.0, 0.0, 1.0))

	var spread_deg := (current_weapon.ads_spread_deg if is_ads else current_weapon.hip_spread_deg) + _bloom_deg + speed_ratio * (0.4 if is_ads else 2.2)
	EventBus.crosshair_spread_changed.emit(clampf(8.0 + spread_deg * 5.2, 8.0, 56.0), is_ads)


func set_viewmodel_visible(vis: bool) -> void:
	if model_pivot:
		model_pivot.visible = vis


func try_fire() -> bool:
	if not current_weapon or is_reloading or _fire_timer > 0.0:
		return false
	if current_weapon.weapon_id == "knife":
		perform_melee()
		return true
	var st: Dictionary = ammo_state[current_weapon.weapon_id]
	if int(st["mag"]) <= 0:
		AudioManager.play_ui("no_bullets", -2.5, 0.05, "Weapons")
		start_reload()
		return false

	st["mag"] = int(st["mag"]) - 1
	_fire_timer = current_weapon.fire_rate
	_kick_z = 0.065 if current_weapon.weapon_id != "m870" else 0.12
	_kick_rot_x = 4.5 if current_weapon.weapon_id != "m870" else 11.0
	_bloom_deg = minf(4.5, _bloom_deg + (0.45 if is_ads else 0.85))
	GameManager.record_shot_fired()
	_emit_ammo()
	if _player_ref and _player_ref.has_method("notify_weapon_fired"):
		_player_ref.notify_weapon_fired()

	# Audio
	if current_weapon.fire_sfx_key == "rifle_segments":
		AudioManager.play_rifle_segment(global_position, true)
	else:
		AudioManager.play_ui(current_weapon.fire_sfx_key, -1.5, 0.05, "Weapons")

	# Muzzle flash
	_muzzle_flash_timer = 0.055
	if muzzle_sprite:
		muzzle_sprite.visible = true
		muzzle_sprite.rotation.z = randf_range(0.0, TAU)
		muzzle_sprite.scale = Vector3.ONE * randf_range(0.28, 0.42)
	if muzzle_light:
		muzzle_light.light_energy = 4.2

	# Camera recoil & shake
	if camera_rig:
		var mult := 0.55 if is_ads else 1.0
		camera_rig.add_recoil(current_weapon.recoil_pitch * mult, current_weapon.recoil_yaw * mult)
		camera_rig.add_trauma(0.14 if current_weapon.weapon_id != "m870" else 0.34)

	_play_wpn_anim("fire")
	_fire_hitscan_pellets()

	# Alert enemies within gunshot hearing radius
	if is_inside_tree():
		for e in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(e) and e is Node3D and e.has_method("alert_at"):
				if (e as Node3D).global_position.distance_to(global_position) <= 28.0:
					e.alert_at(global_position)
	return true


func _fire_hitscan_pellets() -> void:
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var active_cam := get_viewport().get_camera_3d()
	var origin := active_cam.global_position if active_cam else global_position
	var fwd := -active_cam.global_transform.basis.z if active_cam else -global_transform.basis.z
	var right := active_cam.global_transform.basis.x if active_cam else global_transform.basis.x
	var up := active_cam.global_transform.basis.y if active_cam else global_transform.basis.y
	var world_root := get_tree().current_scene if get_tree().current_scene else get_parent()
	var muzzle_world := muzzle_light.global_position if (muzzle_light and model_pivot.visible) else (global_position + fwd * 0.7)

	var spread_deg := (current_weapon.ads_spread_deg if is_ads else current_weapon.hip_spread_deg) + _bloom_deg * 0.55
	var exclude: Array[RID] = []
	if _player_ref:
		exclude.append(_player_ref.get_rid())

	var last_hit_pos := origin + fwd * current_weapon.shot_range
	for _p in range(current_weapon.pellets):
		var sx := deg_to_rad(randf_range(-spread_deg, spread_deg))
		var sy := deg_to_rad(randf_range(-spread_deg, spread_deg))
		var dir := (fwd + right * tan(sx) + up * tan(sy)).normalized()
		var end_pos := origin + dir * current_weapon.shot_range

		var query := PhysicsRayQueryParameters3D.create(origin, end_pos, CollisionLayers.HITSCAN_MASK)
		query.collide_with_areas = true
		query.collide_with_bodies = true
		query.exclude = exclude
		var hit := space.intersect_ray(query)

		if hit.is_empty():
			if world_root:
				BulletTracer.spawn(world_root, muzzle_world, end_pos)
			continue

		var hit_pos: Vector3 = hit["position"]
		last_hit_pos = hit_pos
		var hit_normal: Vector3 = hit["normal"]
		var collider = hit["collider"]

		if world_root:
			BulletTracer.spawn(world_root, muzzle_world, hit_pos)

		if collider is EnemyHitbox:
			var res: Dictionary = (collider as EnemyHitbox).apply_hit(current_weapon.damage, hit_pos, hit_normal)
			if bool(res.get("applied", false)):
				var is_hs := bool(res.get("is_headshot", false))
				var is_kill := bool(res.get("is_kill", false))
				EventBus.hit_confirmed.emit(is_hs, is_kill, float(res.get("damage", 0.0)))
				AudioManager.play_ui("headshot_dink" if is_hs else "hitmarker", -1.0 if is_hs else -3.0, 0.04)
				if is_kill:
					_record_player_kill(is_hs, false)
				if world_root:
					ImpactVFX.spawn_blood_impact(world_root, hit_pos, hit_normal, is_hs)
		elif collider and collider.has_method("take_damage"):
			collider.take_damage(current_weapon.damage, origin, false)
			EventBus.hit_confirmed.emit(false, false, current_weapon.damage)
			AudioManager.play_ui("hitmarker", -4.0, 0.05)
			if world_root:
				ImpactVFX.spawn_surface_impact(world_root, hit_pos, hit_normal)
		elif world_root:
			ImpactVFX.spawn_surface_impact(world_root, hit_pos, hit_normal)
	if MultiplayerManager and MultiplayerManager.is_connected_mp:
		MultiplayerManager.broadcast_shot(muzzle_world, last_hit_pos)


func start_reload() -> void:
	if not current_weapon or is_reloading:
		return
	var st: Dictionary = ammo_state[current_weapon.weapon_id]
	if int(st["mag"]) >= current_weapon.magazine_size or int(st["reserve"]) <= 0:
		return
	is_reloading = true
	is_ads = false
	_reload_timer = current_weapon.reload_time
	AudioManager.play_ui("reload", -2.0, 0.04, "Weapons")
	_play_wpn_anim("reload")
	EventBus.reloading_state_changed.emit(true, current_weapon.reload_time)


func _finish_reload() -> void:
	is_reloading = false
	if current_weapon:
		var st: Dictionary = ammo_state[current_weapon.weapon_id]
		var need := current_weapon.magazine_size - int(st["mag"])
		var take := mini(need, int(st["reserve"]))
		st["mag"] = int(st["mag"]) + take
		st["reserve"] = int(st["reserve"]) - take
	_emit_ammo()
	EventBus.reloading_state_changed.emit(false, 0.0)


var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _multi_kill_count: int = 0
var _multi_kill_timer: float = 0.0


func _record_player_kill(is_headshot: bool, is_knife: bool) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if now - _multi_kill_timer <= 4.5:
		_multi_kill_count += 1
	else:
		_multi_kill_count = 1
	_multi_kill_timer = now

	if is_knife:
		AudioManager.play_voice("kill_knife")
		EventBus.killstreak_banner.emit("KNIFE ELIMINATION!", "COMBO x%d" % maxi(1, _combo_step), Color(1.0, 0.42, 0.22))
	elif _multi_kill_count >= 3:
		AudioManager.play_voice("kill_triple")
		EventBus.killstreak_banner.emit("TRIPLE KILL!", "UNSTOPPABLE STREAK x%d" % _multi_kill_count, Color(1.0, 0.28, 0.18))
	elif _multi_kill_count == 2:
		AudioManager.play_voice("kill_double")
		EventBus.killstreak_banner.emit("DOUBLE KILL!", "RAPID ELIMINATION", Color(1.0, 0.78, 0.22))
	elif is_headshot:
		EventBus.killstreak_banner.emit("HEADSHOT!", "CRITICAL 2.5x KILL", Color(1.0, 0.85, 0.24))


func throw_grenade() -> void:
	if grenade_count <= 0 or not frag_scene or not is_inside_tree():
		return
	grenade_count -= 1
	EventBus.grenade_count_changed.emit(grenade_count)
	AudioManager.play_voice("cmd_grenade")
	EventBus.radio_message.emit("VANGUARD", "FRAG OUT! TAKE COVER!", 2.0)
	var g := frag_scene.instantiate() as RigidBody3D
	var world_root := get_tree().current_scene if get_tree().current_scene else get_parent()
	world_root.add_child(g)
	if _player_ref:
		g.add_collision_exception_with(_player_ref)
	var active_cam := get_viewport().get_camera_3d()
	var origin := active_cam.global_position if active_cam else (global_position + Vector3.UP * 0.2)
	var fwd := -active_cam.global_transform.basis.z if active_cam else -global_transform.basis.z
	var right := active_cam.global_transform.basis.x if active_cam else global_transform.basis.x
	g.global_position = origin + fwd * 1.05 + right * 0.12
	g.linear_velocity = fwd * 18.5 + Vector3.UP * 5.8
	g.angular_velocity = right * 9.0 + Vector3.UP * 3.5


func perform_melee() -> void:
	if _melee_timer > 0.0 or not is_inside_tree():
		return
	var now := Time.get_ticks_msec() * 0.001
	if now - _combo_reset_timer <= 1.45:
		_combo_step = (_combo_step % 3) + 1
	else:
		_combo_step = 1
	_combo_reset_timer = now

	var dmg := 68.0 if _combo_step == 1 else (88.0 if _combo_step == 2 else 130.0)
	_melee_timer = 0.38 if _combo_step < 3 else 0.56
	_melee_punch_z = -0.24 if _combo_step < 3 else -0.34
	AudioManager.play_ui("melee_slash", -1.5, 0.10, "SFX")
	if _player_ref and _player_ref.has_method("notify_weapon_fired"):
		_player_ref.notify_weapon_fired()

	var space := get_world_3d().direct_space_state
	var active_cam := get_viewport().get_camera_3d()
	var origin := active_cam.global_position if active_cam else global_position
	var fwd := -active_cam.global_transform.basis.z if active_cam else -global_transform.basis.z
	var end_pos := origin + fwd * 3.4
	var query := PhysicsRayQueryParameters3D.create(origin, end_pos, CollisionLayers.HITSCAN_MASK)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	if _player_ref:
		query.exclude = [_player_ref.get_rid()]
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var col = hit["collider"]
		if col is EnemyHitbox:
			var res: Dictionary = (col as EnemyHitbox).apply_hit(dmg, hit["position"], hit["normal"])
			if bool(res.get("applied", false)):
				var is_kill := bool(res.get("is_kill", false))
				EventBus.hit_confirmed.emit(false, is_kill, dmg)
				AudioManager.play_ui("headshot_dink" if _combo_step == 3 else "hitmarker", 0.0, 0.05)
				if is_kill:
					_record_player_kill(false, true)
				elif _combo_step >= 2:
					EventBus.killstreak_banner.emit("KNIFE COMBO x%d!" % _combo_step, "%d DMG" % int(dmg), Color(1.0, 0.72, 0.24))
		elif col and col.has_method("take_damage"):
			col.take_damage(dmg, origin, false)


func resupply(ammo_mult: float = 1.0, add_grenades: int = 1) -> void:
	for wd in weapons:
		var st: Dictionary = ammo_state[wd.weapon_id]
		st["reserve"] = mini(int(wd.reserve_ammo * 1.5), int(st["reserve"]) + int(wd.reserve_ammo * ammo_mult))
	grenade_count = mini(5, grenade_count + add_grenades)
	EventBus.grenade_count_changed.emit(grenade_count)
	_emit_ammo()


func get_ammo_state(weapon_id: String) -> Dictionary:
	return ammo_state.get(weapon_id, {"mag": 0, "reserve": 0}).duplicate()


func _emit_ammo() -> void:
	if not current_weapon:
		return
	var st: Dictionary = ammo_state[current_weapon.weapon_id]
	EventBus.ammo_updated.emit(int(st["mag"]), int(st["reserve"]), current_weapon.display_name)


func _play_wpn_anim(anim_key: String) -> void:
	if _active_ap:
		var full := "wpn/" + anim_key
		if _active_ap.has_animation(full):
			_active_ap.stop()
			_active_ap.play(full)
	if _fp_arms_ap and current_weapon:
		var prefix := "pistol_" if current_weapon.weapon_id in ["m9", "knife"] else "rifle_"
		var arms_anim := "arms/" + prefix + anim_key
		if _fp_arms_ap.has_animation(arms_anim):
			_fp_arms_ap.stop()
			_fp_arms_ap.play(arms_anim)
			if anim_key == "base":
				_fp_arms_ap.seek(0.0, true)
				_fp_arms_ap.pause()
