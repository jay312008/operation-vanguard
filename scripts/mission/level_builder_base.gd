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
	_build_enterable_tactical_house(Vector3(-12.0, 0.0, 12.0))
	_build_enterable_tactical_house(Vector3(14.0, 0.0, -6.0))
	_spawn_squad_partner()
	AudioManager.play_music("combat_action", -9.0)

	var props_root := get_node_or_null(props_root_path)
	if props_root:
		_ground_world_props(props_root)
		var count := _add_static_colliders_recursive(props_root)
		set_meta("world_prop_colliders", count)
	else:
		set_meta("world_prop_colliders", 0)

	# Ensure CSGCombiner3D / static geometry are on World layer
	_ensure_world_collision_layers(self)

	if bake_navmesh_at_runtime and DisplayServer.get_name() != "headless":
		_bake_navmesh.call_deferred()


func _enhance_atmosphere_and_lighting() -> void:
	var scene_name := name.to_lower()
	var is_night := "blackout" in scene_name or "03" in scene_name
	var is_sunset := "ironclad" in scene_name or "02" in scene_name

	# Upgrade WorldEnvironment with real ProceduralSkyMaterial, ACES Filmic tonemapping & atmospheric depth fog
	var we := find_child("WorldEnvironment", true, false) as WorldEnvironment
	if not we:
		we = WorldEnvironment.new()
		we.name = "WorldEnvironment"
		add_child(we)
	var env := we.environment.duplicate() as Environment if we.environment else Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	if is_night:
		sky_mat.sky_top_color = Color(0.03, 0.05, 0.09)
		sky_mat.sky_horizon_color = Color(0.08, 0.13, 0.18)
		sky_mat.ground_bottom_color = Color(0.03, 0.04, 0.05)
		sky_mat.ground_horizon_color = Color(0.07, 0.10, 0.13)
		env.ambient_light_color = Color(0.28, 0.38, 0.48)
		env.ambient_light_energy = 0.45
		env.fog_light_color = Color(0.07, 0.11, 0.15)
		env.fog_density = 0.008
	elif is_sunset:
		sky_mat.sky_top_color = Color(0.20, 0.28, 0.42)
		sky_mat.sky_horizon_color = Color(0.88, 0.56, 0.32)
		sky_mat.ground_bottom_color = Color(0.18, 0.14, 0.11)
		sky_mat.ground_horizon_color = Color(0.62, 0.44, 0.30)
		sky_mat.sun_angle_max = 18.0
		env.ambient_light_color = Color(0.85, 0.68, 0.52)
		env.ambient_light_energy = 0.48
		env.fog_light_color = Color(0.76, 0.54, 0.36)
		env.fog_density = 0.0055
	else:
		# Crisp desert tactical daylight (matches reference Image 2 — no blown-out white glare!)
		sky_mat.sky_top_color = Color(0.24, 0.46, 0.72)
		sky_mat.sky_horizon_color = Color(0.78, 0.76, 0.68)
		sky_mat.ground_bottom_color = Color(0.26, 0.23, 0.19)
		sky_mat.ground_horizon_color = Color(0.66, 0.62, 0.54)
		sky_mat.sun_angle_max = 14.0
		env.ambient_light_color = Color(0.74, 0.72, 0.66)
		env.ambient_light_energy = 0.42
		env.fog_light_color = Color(0.72, 0.69, 0.62)
		env.fog_density = 0.0045

	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.90
	env.fog_enabled = true
	we.environment = env

	# Balance sun intensity so weathered concrete never blows out to pure white
	var sun := find_child("DirectionalLight3D", true, false) as DirectionalLight3D
	if sun:
		sun.shadow_enabled = true
		if is_night:
			sun.light_color = Color(0.58, 0.72, 0.92)
			sun.light_energy = 0.65
		elif is_sunset:
			sun.light_color = Color(1.0, 0.74, 0.48)
			sun.light_energy = 1.25
		else:
			sun.light_color = Color(1.0, 0.94, 0.84)
			sun.light_energy = 1.20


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

	var wall_mat := StandardMaterial3D.new()
	if ResourceLoader.exists("res://assets/environment/textures/concrete_light.png"):
		wall_mat.albedo_texture = load("res://assets/environment/textures/concrete_light.png") as Texture2D
		wall_mat.uv1_scale = Vector3(2.0, 1.5, 1.0)
	wall_mat.albedo_color = Color(0.84, 0.78, 0.68)
	wall_mat.roughness = 0.92

	var floor_mat := StandardMaterial3D.new()
	if ResourceLoader.exists("res://assets/environment/textures/concrete_dark.png"):
		floor_mat.albedo_texture = load("res://assets/environment/textures/concrete_dark.png") as Texture2D
		floor_mat.uv1_scale = Vector3(3.0, 3.0, 1.0)
	floor_mat.albedo_color = Color(0.75, 0.72, 0.68)
	floor_mat.roughness = 0.94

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
	var added := 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and not _has_static_body_child(mi):
			var shapes := mi.mesh.get_surface_count()
			if shapes > 0:
				var body := StaticBody3D.new()
				body.name = "StaticCol"
				body.collision_layer = CollisionLayers.WORLD
				body.collision_mask = 0
				var col := CollisionShape3D.new()
				col.shape = mi.mesh.create_trimesh_shape()
				body.add_child(col)
				mi.add_child(body)
				added += 1
	for c in node.get_children():
		# Skip dynamic combat entities that manage their own collisions
		if c is ExplosiveBarrel or c is PickupItem or c is ObjectiveTarget:
			continue
		added += _add_static_colliders_recursive(c)
	return added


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
