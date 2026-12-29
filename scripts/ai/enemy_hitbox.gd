class_name EnemyHitbox
extends Area3D
## Skeletal hitbox zone (HEAD or BODY) forwarding bullet impacts with multiplier.

@export var zone_name: String = "BODY"
@export var damage_multiplier: float = 1.0
@export var is_headshot: bool = false
@export var owner_enemy_path: NodePath

var _enemy: Node = null


func _ready() -> void:
	collision_layer = CollisionLayers.HITBOX
	collision_mask = 0
	monitoring = false
	monitorable = true
	if not owner_enemy_path.is_empty():
		_enemy = get_node_or_null(owner_enemy_path)
	if not _enemy:
		var p := get_parent()
		while p:
			if p.is_in_group("enemies") or p.has_method("take_damage"):
				_enemy = p
				break
			p = p.get_parent()


func set_owner_enemy(enemy: Node) -> void:
	_enemy = enemy


func apply_hit(raw_damage: float, hit_pos: Vector3, _hit_normal: Vector3) -> Dictionary:
	if not _enemy or not is_instance_valid(_enemy):
		return {"applied": false, "damage": 0.0, "is_headshot": false, "is_kill": false}
	var final_damage := raw_damage * damage_multiplier
	var was_alive := true
	if _enemy.has_method("is_alive"):
		was_alive = bool(_enemy.is_alive())
	if _enemy.has_method("take_damage"):
		_enemy.take_damage(final_damage, hit_pos, is_headshot)
	var is_now_alive := true
	if _enemy.has_method("is_alive"):
		is_now_alive = bool(_enemy.is_alive())
	return {
		"applied": was_alive,
		"damage": final_damage,
		"is_headshot": is_headshot,
		"is_kill": was_alive and not is_now_alive,
	}
