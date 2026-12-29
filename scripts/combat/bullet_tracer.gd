class_name BulletTracer
extends MeshInstance3D
## Short-lived emissive tracer streak traveling from muzzle to hit point.

var _life: float = 0.075
var _max_life: float = 0.075
var _mat: StandardMaterial3D


static func spawn(parent: Node, start_pos: Vector3, end_pos: Vector3, color: Color = Color(1.0, 0.85, 0.42), thickness: float = 0.018) -> void:
	if not parent or not parent.is_inside_tree():
		return
	var delta := end_pos - start_pos
	var dist := delta.length()
	if dist < 0.25:
		return
	var tracer := BulletTracer.new()
	var box := BoxMesh.new()
	var seg_len := minf(dist, 5.5)
	box.size = Vector3(thickness, thickness, dist)
	tracer.mesh = box

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.2
	tracer.material_override = mat
	tracer._mat = mat
	tracer._life = clampf(0.045 + dist * 0.0005, 0.045, 0.09)
	tracer._max_life = tracer._life
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	parent.add_child(tracer)
	var mid := start_pos + delta * 0.5
	var up := Vector3.UP if absf(delta.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	tracer.global_position = mid
	tracer.look_at(end_pos, up)
	if seg_len < dist:
		box.size.z = dist * 0.65
		tracer.global_position = start_pos.lerp(end_pos, 0.58)


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	if _mat:
		_mat.albedo_color.a = clampf(_life / _max_life, 0.0, 1.0)
