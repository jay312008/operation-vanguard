class_name FragGrenade
extends RigidBody3D
## Physics frag grenade with bounce audio, LOS radial blast damage, and squad alert.

@export var fuse_time: float = 2.6
@export var blast_radius: float = 8.5
@export var max_damage: float = 165.0

var _exploded: bool = false
var _last_bounce_time: float = -1.0
var _thrower: Node = null


func _ready() -> void:
	collision_layer = CollisionLayers.PROJECTILE
	collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY
	contact_monitor = true
	max_contacts_reported = 4
	gravity_scale = 1.45
	linear_damp = 0.15
	angular_damp = 0.35
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.44
	pm.friction = 0.62
	physics_material_override = pm
	body_entered.connect(_on_body_entered)
	AudioManager.play_3d("grenade_pin", global_position, "Weapons", -2.0, 0.05, 20.0)
	get_tree().create_timer(fuse_time).timeout.connect(explode, CONNECT_ONE_SHOT)


func _on_body_entered(_body: Node) -> void:
	if _exploded:
		return
	var now := Time.get_ticks_msec() * 0.001
	if now - _last_bounce_time > 0.14:
		_last_bounce_time = now
		AudioManager.play_3d("grenade_bounce", global_position, "SFX", -4.0, 0.14, 24.0)


func explode() -> void:
	if _exploded:
		return
	_exploded = true
	var origin := global_position
	var world_root := get_tree().current_scene if get_tree() and get_tree().current_scene else get_parent()
	AudioManager.play_3d("explosion", origin, "SFX", 3.5, 0.06, 95.0)
	if world_root:
		ImpactVFX.spawn_explosion(world_root, origin, blast_radius)

	# Radial damage with line-of-sight check
	apply_radial_blast(get_world_3d(), get_tree(), origin, blast_radius, max_damage, self)
	queue_free()


static func apply_radial_blast(
	world: World3D,
	tree: SceneTree,
	origin: Vector3,
	radius: float,
	peak_damage: float,
	source_node: Node = null
) -> void:
	if not tree or not world:
		return
	var space := world.direct_space_state
	var candidates: Array[Node] = []
	for g in ["enemies", "player", "destructibles"]:
		candidates.append_array(tree.get_nodes_in_group(g))

	for target in candidates:
		if not is_instance_valid(target) or target == source_node or not (target is Node3D):
			continue
		var target_pos := (target as Node3D).global_position + Vector3.UP * 0.9
		var dist := origin.distance_to(target_pos)
		if dist > radius:
			continue
		# Check world cover occlusion
		var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 0.25, target_pos, CollisionLayers.EXPLOSION_LOS_MASK)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		if source_node is CollisionObject3D:
			query.exclude = [(source_node as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var collider = hit.get("collider")
			if collider != target and not (collider is Node and target.is_ancestor_of(collider as Node)):
				continue

		var falloff := clampf(1.0 - (dist / radius), 0.15, 1.0)
		var dmg := peak_damage * falloff
		if target.is_in_group("player"):
			dmg *= 0.55  # Keep grenades lethal to enemies and fair to player
		if target.has_method("take_damage"):
			target.take_damage(dmg, origin, false)
		if target.is_in_group("player"):
			var cam := target.get_node_or_null("Head/CameraRig")
			if cam and cam.has_method("add_trauma"):
				cam.add_trauma(0.85 * falloff)

	# Alert nearby squads
	for e in tree.get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e is Node3D and e.has_method("alert_at"):
			if (e as Node3D).global_position.distance_to(origin) <= 32.0:
				e.alert_at(origin)
