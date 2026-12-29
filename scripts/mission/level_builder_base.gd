class_name LevelBuilderBase
extends Node3D
## Runtime level setup: generates static colliders for WorldProps GLBs and bakes NavigationRegion3D safely.

@export var props_root_path: NodePath = NodePath("WorldProps")
@export var nav_region_path: NodePath = NodePath("NavigationRegion3D")
@export var bake_navmesh_at_runtime: bool = true


func _ready() -> void:
	var props_root := get_node_or_null(props_root_path)
	if props_root:
		var count := _add_static_colliders_recursive(props_root)
		set_meta("world_prop_colliders", count)
	else:
		set_meta("world_prop_colliders", 0)

	# Ensure CSGCombiner3D / static geometry are on World layer
	_ensure_world_collision_layers(self)

	if bake_navmesh_at_runtime and DisplayServer.get_name() != "headless":
		_bake_navmesh.call_deferred()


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
