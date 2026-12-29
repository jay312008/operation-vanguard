class_name LevelBuilderBase
extends Node3D
## Runtime level setup: generates static colliders for WorldProps GLBs and bakes NavigationRegion3D safely.

@export var props_root_path: NodePath = NodePath("WorldProps")
@export var nav_region_path: NodePath = NodePath("NavigationRegion3D")
@export var bake_navmesh_at_runtime: bool = true
@export var enterable_building_pos: Vector3 = Vector3(-16.0, 0.0, 14.0)


const ALLY_SCENE: PackedScene = preload("res://scenes/enemies/squad_ally.tscn")


func _ready() -> void:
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
	else:
		wall_mat.albedo_color = Color(0.52, 0.50, 0.46)
	wall_mat.roughness = 0.86

	var floor_mat := StandardMaterial3D.new()
	if ResourceLoader.exists("res://assets/environment/textures/concrete_dark.png"):
		floor_mat.albedo_texture = load("res://assets/environment/textures/concrete_dark.png") as Texture2D
		floor_mat.uv1_scale = Vector3(3.0, 3.0, 1.0)
	else:
		floor_mat.albedo_color = Color(0.28, 0.29, 0.31)
	floor_mat.roughness = 0.90

	# Ground floor slab
	_add_box(house, "Floor1", Vector3(0, 0.1, 0), Vector3(10.0, 0.2, 8.0), floor_mat)
	# Back wall (solid west side)
	_add_box(house, "WallW", Vector3(-4.85, 2.0, 0), Vector3(0.3, 4.0, 8.0), wall_mat)
	# South wall with wide open doorway (x = -1.5..1.5)
	_add_box(house, "WallS_L", Vector3(-3.2, 2.0, 3.85), Vector3(3.3, 4.0, 0.3), wall_mat)
	_add_box(house, "WallS_R", Vector3(3.2, 2.0, 3.85), Vector3(3.3, 4.0, 0.3), wall_mat)
	_add_box(house, "WallS_Top", Vector3(0.0, 3.4, 3.85), Vector3(3.4, 1.2, 0.3), wall_mat)
	# North wall with wide shoot-through combat window + doorway
	_add_box(house, "WallN_L", Vector3(-3.2, 2.0, -3.85), Vector3(3.3, 4.0, 0.3), wall_mat)
	_add_box(house, "WallN_R", Vector3(3.2, 2.0, -3.85), Vector3(3.3, 4.0, 0.3), wall_mat)
	_add_box(house, "WallN_Top", Vector3(0.0, 3.4, -3.85), Vector3(3.4, 1.2, 0.3), wall_mat)
	# East wall with firing window (waist-high sill + header)
	_add_box(house, "WallE_Low", Vector3(4.85, 0.65, 0.0), Vector3(0.3, 1.3, 8.0), wall_mat)
	_add_box(house, "WallE_Top", Vector3(4.85, 3.45, 0.0), Vector3(0.3, 1.1, 8.0), wall_mat)
	_add_box(house, "WallE_P1", Vector3(4.85, 2.0, -3.2), Vector3(0.3, 4.0, 1.6), wall_mat)
	_add_box(house, "WallE_P2", Vector3(4.85, 2.0, 3.2), Vector3(0.3, 4.0, 1.6), wall_mat)

	# 2nd-floor overwatch balcony (leaves stairwell opening on west side)
	_add_box(house, "Floor2", Vector3(1.1, 3.85, 0.0), Vector3(7.6, 0.3, 8.0), floor_mat)
	# Waist-high tactical roof parapet walls on 2nd floor for sniper cover
	_add_box(house, "ParapetN", Vector3(0.0, 4.55, -3.85), Vector3(10.0, 1.15, 0.3), wall_mat)
	_add_box(house, "ParapetE", Vector3(4.85, 4.55, 0.0), Vector3(0.3, 1.15, 8.0), wall_mat)
	_add_box(house, "ParapetW", Vector3(-4.85, 4.55, 0.0), Vector3(0.3, 1.15, 8.0), wall_mat)

	# Walkable interior stair ramp up to the 2nd-floor balcony
	var ramp := _add_box(house, "StairRamp", Vector3(-3.65, 1.95, 0.4), Vector3(1.9, 0.25, 7.6), floor_mat)
	ramp.rotation_degrees.x = -29.0

	# Interior warm tactical overhead light + 2nd floor spotlight
	var light1 := OmniLight3D.new()
	light1.position = Vector3(0.5, 3.2, 0.0)
	light1.light_color = Color(1.0, 0.84, 0.58)
	light1.light_energy = 2.6
	light1.omni_range = 12.0
	house.add_child(light1)

	var light2 := OmniLight3D.new()
	light2.position = Vector3(1.0, 5.8, -1.0)
	light2.light_color = Color(0.95, 0.88, 0.72)
	light2.light_energy = 1.8
	light2.omni_range = 14.0
	house.add_child(light2)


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
