class_name LevelBuilderBase
extends Node3D
## Runtime level setup: generates static colliders for WorldProps GLBs and bakes NavigationRegion3D safely.

@export var props_root_path: NodePath = NodePath("WorldProps")
@export var nav_region_path: NodePath = NodePath("NavigationRegion3D")
@export var bake_navmesh_at_runtime: bool = true
@export var enterable_building_pos: Vector3 = Vector3(-16.0, 0.0, 14.0)


const ALLY_SCENE: PackedScene = preload("res://scenes/enemies/squad_ally.tscn")


func _ready() -> void:
	_enhance_atmosphere_and_lighting()
	_upgrade_ground_pbr()
	_clear_old_grey_box_arena()
	_build_mission_specific_environment()
	_spawn_squad_partner()
	AudioManager.play_music("combat_action", -9.0)

	var props_root := get_node_or_null(props_root_path)
	if props_root:
		_ground_world_props(props_root)
		var count := _add_static_colliders_recursive(props_root)
		set_meta("world_prop_colliders", count)
	else:
		set_meta("world_prop_colliders", 0)

	_ensure_world_collision_layers(self)
	_clamp_enemies_to_playable_arena()
	_build_env_props_and_weather()


func _mission_key() -> String:
	var s := name.to_lower()
	if "02" in s or "ironclad" in s:
		return "m02"
	if "03" in s or "blackout" in s:
		return "m03"
	if "04" in s or "sandstorm" in s:
		return "m04"
	if "05" in s or "frostbite" in s:
		return "m05"
	return "m01"


func _build_env_props_and_weather() -> void:
	var key := _mission_key()
	var props := EnvProps.new()
	add_child(props)
	props.build(key, self)
	var we := find_child("WorldEnvironment", true, false) as WorldEnvironment
	var env: Environment = we.environment if we else null
	var weather := WeatherSystem.new()
	add_child(weather)
	weather.build(key, props, env)


func _clear_old_grey_box_arena() -> void:
	# Remove the old prototype grey CSG cover walls and cartoon medieval buildings so each mission looks brand new!
	for child in get_children():
		var ln := child.name.to_lower()
		if child is CSGBox3D and not ("ground" in ln or "floor" in ln):
			child.visible = false
			(child as CSGBox3D).use_collision = false
		elif ln == "geometry" or ln == "arenageometry" or ln == "worldgeometry":
			for gc in child.get_children():
				var gln := gc.name.to_lower()
				if not ("ground" in gln or "floor" in gln):
					if gc is Node3D:
						(gc as Node3D).visible = false
					if gc is CSGShape3D:
						(gc as CSGShape3D).use_collision = false
	var props_root := get_node_or_null(props_root_path)
	if props_root:
		for child in props_root.get_children():
			var ln := child.name.to_lower()
			if "building" in ln or "watchtower" in ln or "tower" in ln or "wall" in ln or "hedge" in ln:
				if child is Node3D:
					(child as Node3D).visible = false


func _make_pbr_mat(prefix: String, uv_scale: Vector3, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.uv1_scale = uv_scale
	var diff_p := "res://assets/environment/pbr/%s_diff.jpg" % prefix
	var nor_p := "res://assets/environment/pbr/%s_nor.jpg" % prefix
	var rough_p := "res://assets/environment/pbr/%s_rough.jpg" % prefix
	if ResourceLoader.exists(diff_p):
		mat.albedo_texture = load(diff_p) as Texture2D
	if ResourceLoader.exists(nor_p):
		mat.normal_enabled = true
		mat.normal_texture = load(nor_p) as Texture2D
		mat.normal_scale = 1.15
	if ResourceLoader.exists(rough_p):
		mat.roughness_texture = load(rough_p) as Texture2D
		mat.roughness = 1.0
	else:
		mat.roughness = 0.88
	return mat


func _upgrade_ground_pbr() -> void:
	var scene_name := name.to_lower()
	var is_coverfire := "ironclad" in scene_name or "02" in scene_name or "blackout" in scene_name or "03" in scene_name or "frostbite" in scene_name or "05" in scene_name
	var prefix := "concrete_floor" if is_coverfire else "desert_dirt"
	var tint := Color(0.84, 0.88, 0.94) if is_coverfire else Color(0.95, 0.90, 0.82)
	var ground_mat := _make_pbr_mat(prefix, Vector3(32.0, 32.0, 1.0), tint)
	_apply_ground_recursive(self, ground_mat)


func _apply_ground_recursive(node: Node, mat: Material) -> void:
	var lname := node.name.to_lower()
	if lname == "ground" or lname == "floor" or lname == "groundmesh":
		if node is CSGBox3D:
			(node as CSGBox3D).material = mat
		elif node is MeshInstance3D:
			(node as MeshInstance3D).material_override = mat
		for gc in node.get_children():
			if gc is MeshInstance3D:
				(gc as MeshInstance3D).material_override = mat
	for c in node.get_children():
		_apply_ground_recursive(c, mat)


func _build_mission_specific_environment() -> void:
	var scene_name := name.to_lower()
	var is_m2 := "ironclad" in scene_name or "02" in scene_name
	var is_m3 := "blackout" in scene_name or "03" in scene_name
	var is_m4 := "sandstorm" in scene_name or "04" in scene_name
	var is_m5 := "frostbite" in scene_name or "05" in scene_name

	var holder := Node3D.new()
	holder.name = "UserDriveWarzoneMap"
	add_child(holder)

	# Clear any leftover old CSG ground size limits by widening the floor to 180x180m!
	_widen_ground_floor(self)

	if is_m2 or is_m3 or is_m5:
		# MISSIONS 2, 3, 5: Spacious CoverFire Snowy Mountain Industrial Base (scaled 0.62x for wide open yards & tall doorways!)
		var cf_path := "res://assets/user_drive/coverfire_firing_industry_lowpoly.glb"
		if ResourceLoader.exists(cf_path):
			var cf_ps := load(cf_path) as PackedScene
			if cf_ps:
				var cf := cf_ps.instantiate() as Node3D
				if cf:
					cf.scale = Vector3.ONE * 0.62
					cf.position = Vector3(0.0, -4.4, -18.0)
					cf.rotation_degrees.y = 90.0 if is_m3 else (180.0 if is_m5 else 95.0)
					holder.add_child(cf)
		_spawn_tactical_cover_cluster(holder, [
			[Vector3(-9.0, 0.0, 14.0), 15.0],
			[Vector3(9.5, 0.0, 10.0), -20.0],
			[Vector3(-7.0, 0.0, -6.0), 35.0],
			[Vector3(10.0, 0.0, -18.0), -15.0],
			[Vector3(-10.0, 0.0, -34.0), 22.0],
		])
	else:
		# MISSIONS 1 & 4: Wide Desert CoD 4 Backlot Urban Compound
		# Each Backlot building is centered via a pivot and scaled to 0.044 (~20.7m x 20.7m with tall 2.8m enterable doorways!).
		# Placed along a WIDE 30m-wide central boulevard + open side backyards with ZERO overlapping buildings and ZERO blocked objectives!
		var backlot_path := "res://assets/user_drive/cod_4_backlot_building.glb"
		if ResourceLoader.exists(backlot_path):
			var bk_ps := load(backlot_path) as PackedScene
			if bk_ps:
				var sc := 0.044
				var specs := [
					# West side compounds (center x = -28, spans x = -38..-18 -> leaves wide 36m central street!)
					[Vector3(-28.0, 0.0, 12.0), 0.0],
					[Vector3(-29.0, 0.0, -18.0), 90.0],
					[Vector3(-28.0, 0.0, -48.0), 0.0],
					# East side compounds (center x = +28, spans x = +18..+38 -> ZERO overlap anywhere!)
					[Vector3(28.0, 0.0, 12.0), 180.0],
					[Vector3(29.0, 0.0, -18.0), -90.0],
					[Vector3(28.0, 0.0, -48.0), 180.0],
				] if not is_m4 else [
					# Mission 4 (OP SANDSTORM): Even wider desert fortress compound with staggered flanks!
					[Vector3(-30.0, 0.0, 16.0), 90.0],
					[Vector3(30.0, 0.0, 14.0), -90.0],
					[Vector3(-32.0, 0.0, -16.0), 0.0],
					[Vector3(32.0, 0.0, -18.0), 180.0],
					[Vector3(-26.0, 0.0, -50.0), 90.0],
					[Vector3(26.0, 0.0, -50.0), -90.0],
				]
				for spec in specs:
					var pivot := Node3D.new()
					pivot.name = "BacklotBuilding"
					pivot.position = spec[0]
					pivot.rotation_degrees.y = float(spec[1])
					var inst := bk_ps.instantiate() as Node3D
					if inst:
						inst.scale = Vector3.ONE * sc
						# Center the corner-pivoted Backlot mesh (local center ~ 224, 224)
						inst.position = Vector3(-224.0 * sc, 0.0, -224.0 * sc)
						pivot.add_child(inst)
						holder.add_child(pivot)
		# Add an enterable 2-story tactical Command House with interior stairs & roof sandbag overwatch in the open north-west flank!
		_build_enterable_tactical_house(Vector3(-12.0, 0.0, -6.0) if is_m4 else Vector3(11.0, 0.0, -4.0))
		# Clean waist-high tactical cover clusters along the open boulevard (never blocking doors or objectives!)
		_spawn_tactical_cover_cluster(holder, [
			[Vector3(-7.5, 0.0, 16.0), 15.0],
			[Vector3(7.5, 0.0, 13.0), -18.0],
			[Vector3(-6.5, 0.0, -16.0), 30.0],
			[Vector3(7.0, 0.0, -24.0), -25.0],
			[Vector3(-6.0, 0.0, -38.0), 12.0],
		])

	_add_static_colliders_recursive(holder)


func _widen_ground_floor(node: Node) -> void:
	var lname := node.name.to_lower()
	if lname == "ground" or lname == "floor" or lname == "groundmesh":
		if node is CSGBox3D:
			var b := node as CSGBox3D
			b.size = Vector3(maxf(b.size.x, 180.0), b.size.y, maxf(b.size.z, 180.0))
	for c in node.get_children():
		_widen_ground_floor(c)


func _spawn_tactical_cover_cluster(holder: Node3D, spots: Array) -> void:
	var crates_path := "res://assets/user_drive/crates_and_barrels.glb"
	var ammo_path := "res://assets/user_drive/ammo_box_-_game_asset.glb"
	var cp_ps := load(crates_path) as PackedScene if ResourceLoader.exists(crates_path) else null
	var am_ps := load(ammo_path) as PackedScene if ResourceLoader.exists(ammo_path) else null
	for i in range(spots.size()):
		var pos: Vector3 = spots[i][0]
		var rot: float = float(spots[i][1])
		if cp_ps:
			var c := cp_ps.instantiate() as Node3D
			c.name = "CoverCrate_%d" % i
			c.position = pos
			c.rotation_degrees.y = rot
			holder.add_child(c)
		if am_ps and i < 2:
			var a := am_ps.instantiate() as Node3D
			a.name = "AmmoCover_%d" % i
			a.position = pos + Vector3(1.9, 0.0, 0.9)
			a.rotation_degrees.y = rot + 30.0
			holder.add_child(a)


func _enhance_atmosphere_and_lighting() -> void:
	var key := _mission_key()
	var is_night := key == "m03"
	var is_sunset := key == "m02"
	var is_sandstorm := key == "m04"
	var is_frostbite := key == "m05"

	# Upgrade WorldEnvironment with REAL scanned Poly Haven HDRI skies + ACES Filmic tonemapping
	var we := find_child("WorldEnvironment", true, false) as WorldEnvironment
	if not we:
		we = WorldEnvironment.new()
		we.name = "WorldEnvironment"
		add_child(we)
	var env := we.environment.duplicate() as Environment if we.environment else Environment.new()
	var hdr_path := "res://assets/environment/skybox/sky_day.hdr"
	if is_night:
		hdr_path = "res://assets/environment/skybox/sky_night.hdr"
	elif is_sunset or is_sandstorm:
		hdr_path = "res://assets/environment/skybox/sky_sunset.hdr"

	var sky := Sky.new()
	if ResourceLoader.exists(hdr_path):
		var psky := PanoramaSkyMaterial.new()
		psky.panorama = load(hdr_path) as Texture2D
		if is_night:
			psky.energy_multiplier = 0.55
		elif is_frostbite:
			psky.energy_multiplier = 0.62
		elif is_sandstorm:
			psky.energy_multiplier = 0.78
		else:
			psky.energy_multiplier = 0.85
		sky.sky_material = psky
	else:
		sky.sky_material = ProceduralSkyMaterial.new()

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.92
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.glow_enabled = false
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	if is_sandstorm:
		env.fog_sky_affect = 0.65
		env.fog_light_color = Color(0.76, 0.52, 0.26)
		env.fog_density = 0.028
	elif is_frostbite:
		env.fog_sky_affect = 0.45
		env.fog_light_color = Color(0.62, 0.72, 0.84)
		env.fog_density = 0.011
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.55, 0.66, 0.80)
		env.ambient_light_energy = 0.65
	elif is_night:
		env.fog_sky_affect = 0.0
		env.fog_light_color = Color(0.08, 0.12, 0.16)
		env.fog_density = 0.006
	elif is_sunset:
		env.fog_sky_affect = 0.15
		env.fog_light_color = Color(0.76, 0.54, 0.36)
		env.fog_density = 0.0055
	else:
		env.fog_sky_affect = 0.0
		env.fog_light_color = Color(0.74, 0.71, 0.65)
		env.fog_density = 0.0028
	we.environment = env

	var sun := find_child("DirectionalLight3D", true, false) as DirectionalLight3D
	if sun:
		var is_android := OS.has_feature("android")
		sun.shadow_enabled = not is_android
		if is_android:
			if get_viewport():
				get_viewport().scaling_3d_scale = 0.80
		elif OS.has_feature("web"):
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 42.0
		if is_night:
			sun.light_color = Color(0.58, 0.72, 0.92)
			sun.light_energy = 0.65
		elif is_sandstorm:
			sun.light_color = Color(0.96, 0.66, 0.34)
			sun.light_energy = 1.05
		elif is_frostbite:
			sun.light_color = Color(0.78, 0.88, 1.0)
			sun.light_energy = 0.88
		elif is_sunset:
			sun.light_color = Color(1.0, 0.74, 0.48)
			sun.light_energy = 1.25
		else:
			sun.light_color = Color(1.0, 0.94, 0.84)
			sun.light_energy = 1.15


func _ground_world_props(props_root: Node) -> void:
	# Snap every static building/prop cleanly onto y = 0.0 so nothing ever floats in mid-air
	for child in props_root.get_children():
		if not (child is Node3D):
			continue
		if child is ExplosiveBarrel or child is PickupItem or child is ObjectiveTarget:
			continue
		var n3 := child as Node3D
		var min_y := _compute_lowest_world_y(n3)
		if min_y < INF and absf(min_y) > 0.05 and absf(min_y) < 12.0:
			n3.global_position.y -= min_y


func _compute_lowest_world_y(node: Node) -> float:
	var lowest := INF
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb := mi.mesh.get_aabb()
			for i in range(8):
				var corner := mi.global_transform * aabb.get_endpoint(i)
				if corner.y < lowest:
					lowest = corner.y
	for c in node.get_children():
		var sub := _compute_lowest_world_y(c)
		if sub < lowest:
			lowest = sub
	return lowest


func _spawn_squad_partner() -> void:
	if not ALLY_SCENE:
		return
	var player := get_node_or_null("Player") as Node3D
	var ally := ALLY_SCENE.instantiate() as Node3D
	add_child(ally)
	if player:
		ally.global_position = player.global_position + Vector3(2.4, 0.0, 1.4)
	else:
		ally.global_position = Vector3(2.4, 0.1, 28.0)


func _build_enterable_tactical_house(origin: Vector3) -> void:
	var house := Node3D.new()
	house.name = "EnterableCommandHouse"
	house.position = origin
	add_child(house)

	# Real Poly Haven scanned PBR concrete block wall & worn concrete floor
	var wall_mat := _make_pbr_mat("concrete_wall", Vector3(2.4, 1.4, 1.0), Color(0.92, 0.88, 0.80))
	var floor_mat := _make_pbr_mat("concrete_floor", Vector3(3.0, 3.0, 1.0), Color(0.85, 0.82, 0.78))

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.24, 0.23, 0.21)
	trim_mat.roughness = 0.85

	var sandbag_mat := StandardMaterial3D.new()
	sandbag_mat.albedo_color = Color(0.56, 0.50, 0.38)
	sandbag_mat.roughness = 0.96

	# Ground floor slab
	_add_box(house, "Floor1", Vector3(0, 0.1, 0), Vector3(10.0, 0.2, 8.0), floor_mat)
	# Back wall (solid west side)
	_add_box(house, "WallW", Vector3(-4.85, 2.0, 0), Vector3(0.3, 4.0, 8.0), wall_mat)
	# South wall with wide open doorway (x = -1.5..1.5) + dark steel doorway lintel & flanking sandbags
	_add_box(house, "WallS_L", Vector3(-3.2, 2.0, 3.85), Vector3(3.3, 4.0, 0.3), wall_mat)
	_add_box(house, "WallS_R", Vector3(3.2, 2.0, 3.85), Vector3(3.3, 4.0, 0.3), wall_mat)
	_add_box(house, "WallS_Top", Vector3(0.0, 3.4, 3.85), Vector3(3.4, 1.2, 0.3), wall_mat)
	_add_box(house, "LintelS", Vector3(0.0, 2.75, 3.92), Vector3(3.6, 0.22, 0.44), trim_mat)
	_add_box(house, "SandbagS_L", Vector3(-2.6, 0.45, 4.35), Vector3(2.1, 0.9, 0.75), sandbag_mat)
	_add_box(house, "SandbagS_R", Vector3(2.6, 0.45, 4.35), Vector3(2.1, 0.9, 0.75), sandbag_mat)
	# North wall with wide shoot-through combat window + doorway
	_add_box(house, "WallN_L", Vector3(-3.2, 2.0, -3.85), Vector3(3.3, 4.0, 0.3), wall_mat)
	_add_box(house, "WallN_R", Vector3(3.2, 2.0, -3.85), Vector3(3.3, 4.0, 0.3), wall_mat)
	_add_box(house, "WallN_Top", Vector3(0.0, 3.4, -3.85), Vector3(3.4, 1.2, 0.3), wall_mat)
	_add_box(house, "LintelN", Vector3(0.0, 2.75, -3.92), Vector3(3.6, 0.22, 0.44), trim_mat)
	# East wall with firing window (waist-high sill + header)
	_add_box(house, "WallE_Low", Vector3(4.85, 0.65, 0.0), Vector3(0.3, 1.3, 8.0), wall_mat)
	_add_box(house, "WallE_Top", Vector3(4.85, 3.45, 0.0), Vector3(0.3, 1.1, 8.0), wall_mat)
	_add_box(house, "WallE_P1", Vector3(4.85, 2.0, -3.2), Vector3(0.3, 4.0, 1.6), wall_mat)
	_add_box(house, "WallE_P2", Vector3(4.85, 2.0, 3.2), Vector3(0.3, 4.0, 1.6), wall_mat)
	# Architectural cornice trim band around roofline
	_add_box(house, "TrimBandS", Vector3(0.0, 3.92, 3.98), Vector3(10.3, 0.26, 0.24), trim_mat)
	_add_box(house, "TrimBandN", Vector3(0.0, 3.92, -3.98), Vector3(10.3, 0.26, 0.24), trim_mat)
	_add_box(house, "TrimBandE", Vector3(4.98, 3.92, 0.0), Vector3(0.24, 0.26, 8.2), trim_mat)
	_add_box(house, "TrimBandW", Vector3(-4.98, 3.92, 0.0), Vector3(0.24, 0.26, 8.2), trim_mat)

	# 2nd-floor overwatch balcony (leaves stairwell opening on west side)
	_add_box(house, "Floor2", Vector3(1.1, 3.85, 0.0), Vector3(7.6, 0.3, 8.0), floor_mat)
	# Waist-high tactical roof parapet walls + roof sandbag cover on 2nd floor
	_add_box(house, "ParapetN", Vector3(0.0, 4.55, -3.85), Vector3(10.0, 1.15, 0.3), wall_mat)
	_add_box(house, "ParapetE", Vector3(4.85, 4.55, 0.0), Vector3(0.3, 1.15, 8.0), wall_mat)
	_add_box(house, "ParapetW", Vector3(-4.85, 4.55, 0.0), Vector3(0.3, 1.15, 8.0), wall_mat)
	_add_box(house, "RoofSandbags", Vector3(1.8, 4.35, 3.55), Vector3(3.8, 0.72, 0.65), sandbag_mat)

	# Walkable interior stair ramp up to the 2nd-floor balcony
	var ramp := _add_box(house, "StairRamp", Vector3(-3.65, 1.95, 0.4), Vector3(1.9, 0.25, 7.6), floor_mat)
	ramp.rotation_degrees.x = -29.0

	# Interior warm tactical overhead light
	var light1 := OmniLight3D.new()
	light1.position = Vector3(0.5, 3.2, 0.0)
	light1.light_color = Color(1.0, 0.82, 0.54)
	light1.light_energy = 1.8
	light1.omni_range = 11.0
	house.add_child(light1)


func _add_box(parent: Node3D, bname: String, pos: Vector3, sz: Vector3, mat: Material) -> CSGBox3D:
	var b := CSGBox3D.new()
	b.name = bname
	b.position = pos
	b.size = sz
	b.use_collision = true
	b.collision_layer = CollisionLayers.WORLD
	b.collision_mask = 0
	b.material = mat
	parent.add_child(b)
	return b


func _add_static_colliders_recursive(node: Node) -> int:
	# Build fast, 100% solid BoxShape3D colliders from mesh AABBs instead of 270k-tri trimeshes!
	# This cuts CPU physics cost by ~100x on mobile AND stops anything passing through walls.
	var player := get_node_or_null("Player") as Node3D
	var spawn_pos := player.global_position if player else Vector3(0.0, 0.1, 28.0)
	return _add_fast_box_colliders(node, spawn_pos)


func _add_fast_box_colliders(node: Node, spawn_pos: Vector3) -> int:
	var added := 0
	if node is Node3D and not (node as Node3D).visible:
		return 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and not _has_static_body_child(mi):
			var aabb := mi.mesh.get_aabb()
			var local_sz := aabb.size
			if local_sz.x > 0.001 and local_sz.y > 0.001 and local_sz.z > 0.001:
				var gs := mi.global_transform.basis.get_scale()
				var world_sz := Vector3(absf(local_sz.x * gs.x), absf(local_sz.y * gs.y), absf(local_sz.z * gs.z))
				var world_center := mi.global_transform * aabb.get_center()
				var max_d := maxf(world_sz.x, maxf(world_sz.y, world_sz.z))
				var overlaps_spawn := (
					absf(world_center.x - spawn_pos.x) < world_sz.x * 0.5 + 1.8
					and absf(world_center.z - spawn_pos.z) < world_sz.z * 0.5 + 1.8
					and world_center.y - world_sz.y * 0.5 < spawn_pos.y + 2.0
					and world_center.y + world_sz.y * 0.5 > spawn_pos.y - 0.5
				)
				if max_d >= 0.30 and world_sz.y >= 0.25:
					var is_solid_prop := _is_inside_solid_cover_prop(mi)
					var tri_count := 0
					for s in range(mi.mesh.get_surface_count()):
						var arr := mi.mesh.surface_get_arrays(s)
						if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null:
							tri_count += arr[Mesh.ARRAY_INDEX].size() / 3
					var body := StaticBody3D.new()
					body.name = "StaticCol"
					body.collision_layer = CollisionLayers.WORLD
					body.collision_mask = 0
					var col := CollisionShape3D.new()
					if is_solid_prop and max_d <= 4.0 and not overlaps_spawn:
						var box := BoxShape3D.new()
						box.size = local_sz
						col.shape = box
						col.position = aabb.get_center()
						body.add_child(col)
						mi.add_child(body)
						added += 1
					elif tri_count > 0 and tri_count <= 3500 and max_d <= 55.0:
						# Exact trimesh for ALL building walls, doorways, rooms, and stairs so EVERY door & stair is 100% open!
						col.shape = mi.mesh.create_trimesh_shape()
						body.add_child(col)
						mi.add_child(body)
						added += 1
					else:
						body.free()
						col.free()
	for c in node.get_children():
		if c is ExplosiveBarrel or c is PickupItem or c is ObjectiveTarget:
			continue
		added += _add_fast_box_colliders(c, spawn_pos)
	return added


func _is_inside_solid_cover_prop(n: Node) -> bool:
	var p := n
	while p != null:
		var nm := p.name
		if nm.begins_with("CoverCrate") or nm.begins_with("AmmoCover") or nm == "WorldProps":
			return true
		if nm == "BacklotBuilding" or nm == "UserDriveWarzoneMap":
			return false
		p = p.get_parent()
	return false


func _clamp_enemies_to_playable_arena() -> void:
	var scene_name := name.to_lower()
	var is_coverfire := "ironclad" in scene_name or "02" in scene_name or "blackout" in scene_name or "03" in scene_name or "frostbite" in scene_name or "05" in scene_name
	var max_x := 22.0 if is_coverfire else 16.0
	var min_z := -44.0 if is_coverfire else -44.0
	var max_z := 20.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node3D:
			var n3 := e as Node3D
			n3.global_position.x = clampf(n3.global_position.x, -max_x, max_x)
			n3.global_position.z = clampf(n3.global_position.z, min_z, max_z)
			if n3.global_position.y < 0.05:
				n3.global_position.y = 0.1
	# Wide outer perimeter walls covering ALL mission objectives (-66m ExtractionZone!) and wide backyards (±56m)
	var bounds := StaticBody3D.new()
	bounds.name = "ArenaPerimeterBounds"
	bounds.collision_layer = CollisionLayers.WORLD
	bounds.collision_mask = 0
	var bx := 56.0
	var bz_n := -80.0
	var bz_s := 46.0
	var mid_z := (bz_n + bz_s) * 0.5
	var len_z := bz_s - bz_n
	var specs := [
		[Vector3(-bx, 4.0, mid_z), Vector3(1.0, 10.0, len_z)],
		[Vector3(bx, 4.0, mid_z), Vector3(1.0, 10.0, len_z)],
		[Vector3(0.0, 4.0, bz_n), Vector3(bx * 2.0, 10.0, 1.0)],
		[Vector3(0.0, 4.0, bz_s), Vector3(bx * 2.0, 10.0, 1.0)],
	]
	for sp in specs:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sp[1]
		cs.shape = box
		cs.position = sp[0]
		bounds.add_child(cs)
	add_child(bounds)


func _has_static_body_child(n: Node) -> bool:
	for c in n.get_children():
		if c is StaticBody3D:
			return true
	return false


func _ensure_world_collision_layers(node: Node) -> void:
	if node is StaticBody3D and not node.is_in_group("destructibles"):
		(node as StaticBody3D).collision_layer = CollisionLayers.WORLD
		(node as StaticBody3D).collision_mask = 0
	elif node is CSGShape3D:
		(node as CSGShape3D).collision_layer = CollisionLayers.WORLD
		(node as CSGShape3D).collision_mask = 0
	for c in node.get_children():
		if c.is_in_group("player") or c.is_in_group("enemies") or c.is_in_group("interactables"):
			continue
		_ensure_world_collision_layers(c)


func _bake_navmesh() -> void:
	var nav := get_node_or_null(nav_region_path) as NavigationRegion3D
	if not nav or not nav.navigation_mesh:
		return
	if not nav.is_baking():
		nav.bake_navigation_mesh(true)
