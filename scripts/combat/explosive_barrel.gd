class_name ExplosiveBarrel
extends StaticBody3D
## Shootable hazard barrel that detonates with chain-reaction blast damage.

@export var max_health: float = 45.0
@export var blast_radius: float = 7.5
@export var max_damage: float = 150.0

var health: float = 45.0
var _exploded: bool = false


func _ready() -> void:
	health = max_health
	collision_layer = CollisionLayers.WORLD
	collision_mask = 0
	add_to_group("destructibles")
	_tint_red()


func _tint_red() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 0.14, 0.11)
	mat.roughness = 0.55
	mat.metallic = 0.35
	_apply_mat(self, mat)


func _apply_mat(n: Node, mat: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = mat
	for c in n.get_children():
		_apply_mat(c, mat)


func take_damage(amount: float, _source_pos: Vector3 = Vector3.ZERO, _is_headshot: bool = false) -> void:
	if _exploded:
		return
	health -= amount
	if health <= 0.0:
		explode()


func explode() -> void:
	if _exploded:
		return
	_exploded = true
	var origin := global_position + Vector3.UP * 0.5
	var world_root := get_tree().current_scene if get_tree() and get_tree().current_scene else get_parent()
	AudioManager.play_3d("explosion", origin, "SFX", 3.0, 0.08, 85.0)
	if world_root:
		ImpactVFX.spawn_explosion(world_root, origin, blast_radius)
	# Slight delay on chain reaction prevents instant deep recursion
	visible = false
	collision_layer = 0
	get_tree().create_timer(0.06).timeout.connect(func() -> void:
		if is_inside_tree():
			FragGrenade.apply_radial_blast(get_world_3d(), get_tree(), origin, blast_radius, max_damage, self)
		queue_free()
	, CONNECT_ONE_SHOT)
