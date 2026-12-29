class_name TacticalRadar
extends Control
## Live circular Call of Duty–style tactical radar minimap (enemies, objective, sweep line).

var player_ref: Node3D = null
var objective_pos: Vector3 = Vector3.ZERO
var has_objective: bool = false
var radar_range: float = 42.0
var _sweep_angle: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(146, 146)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_sweep_angle = wrapf(_sweep_angle + delta * 1.4, 0.0, TAU)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.48

	# Frosted dark tactical teal disc
	draw_circle(c, r, Color(0.05, 0.11, 0.13, 0.72))
	draw_arc(c, r, 0.0, TAU, 48, Color(0.58, 0.85, 0.90, 0.82), 2.0, true)
	draw_arc(c, r * 0.66, 0.0, TAU, 36, Color(0.55, 0.82, 0.86, 0.25), 1.0, true)
	draw_arc(c, r * 0.33, 0.0, TAU, 24, Color(0.55, 0.82, 0.86, 0.22), 1.0, true)

	# Crosshair grid lines
	draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), Color(0.6, 0.85, 0.9, 0.18), 1.0)
	draw_line(c + Vector2(0, -r), c + Vector2(0, r), Color(0.6, 0.85, 0.9, 0.18), 1.0)

	# Subtle rotating radar sweep cone
	var sweep_end := c + Vector2(cos(_sweep_angle), sin(_sweep_angle)) * r
	draw_line(c, sweep_end, Color(0.35, 0.96, 0.68, 0.45), 1.8)

	if player_ref and is_instance_valid(player_ref) and is_inside_tree():
		var p_pos := player_ref.global_position
		var p_yaw := player_ref.rotation.y

		# Objective gold diamond
		if has_objective:
			var rel := _world_to_radar(objective_pos - p_pos, p_yaw, r - 6.0)
			var pts := PackedVector2Array([
				c + rel + Vector2(0, -5),
				c + rel + Vector2(5, 0),
				c + rel + Vector2(0, 5),
				c + rel + Vector2(-5, 0),
			])
			draw_colored_polygon(pts, Color(1.0, 0.80, 0.22, 0.96))

		# Live enemy red dots
		for e in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(e) or not (e is Node3D):
				continue
			if e.has_method("is_alive") and not bool(e.is_alive()):
				continue
			var offset := (e as Node3D).global_position - p_pos
			if Vector2(offset.x, offset.z).length() > radar_range * 1.15:
				continue
			var rp := _world_to_radar(offset, p_yaw, r - 7.0)
			draw_circle(c + rp, 3.6, Color(1.0, 0.24, 0.20, 0.95))

	# Player center chevron (always pointing up = forward)
	var arrow := PackedVector2Array([
		c + Vector2(0, -7),
		c + Vector2(5.5, 5.5),
		c + Vector2(0, 2.5),
		c + Vector2(-5.5, 5.5),
	])
	draw_colored_polygon(arrow, Color(0.35, 1.0, 0.58, 1.0))


func _world_to_radar(world_delta: Vector3, player_yaw: float, max_r: float) -> Vector2:
	# Rotate world XZ by player's yaw so player forward (-Z) is radar UP (-Y)
	var cos_y := cos(player_yaw)
	var sin_y := sin(player_yaw)
	var rx := world_delta.x * cos_y - world_delta.z * sin_y
	var rz := world_delta.x * sin_y + world_delta.z * cos_y
	var v := Vector2(rx, rz) / radar_range * max_r
	if v.length() > max_r:
		v = v.normalized() * max_r
	return v
