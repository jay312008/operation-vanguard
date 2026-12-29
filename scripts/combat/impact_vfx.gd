class_name ImpactVFX
extends Node
## Static factory for CPU-particle bullet sparks, blood bursts, decals, and explosions.

static var _bullethole_tex: Texture2D = null
static var _blood_tex: Texture2D = null
static var _loaded_textures: bool = false


static func _ensure_textures() -> void:
	if _loaded_textures:
		return
	_loaded_textures = true
	if ResourceLoader.exists("res://assets/vfx/decal_bullethole_1.png"):
		_bullethole_tex = load("res://assets/vfx/decal_bullethole_1.png") as Texture2D
	if ResourceLoader.exists("res://assets/vfx/decal_bloodsplash_1.png"):
		_blood_tex = load("res://assets/vfx/decal_bloodsplash_1.png") as Texture2D


static func spawn_surface_impact(parent: Node, hit_pos: Vector3, hit_normal: Vector3) -> void:
	if not parent or not parent.is_inside_tree():
		return
	_ensure_textures()
	var n := hit_normal.normalized() if hit_normal.length_squared() > 0.001 else Vector3.UP

	# Bullet hole decal
	if _bullethole_tex:
		var decal := Decal.new()
		decal.texture_albedo = _bullethole_tex
		decal.size = Vector3(0.16, 0.25, 0.16)
		decal.cull_mask = 1
		parent.add_child(decal)
		decal.global_position = hit_pos + n * 0.02
		var basis := Basis()
		var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.96 else Vector3.FORWARD
		basis.y = n
		basis.x = up.cross(n).normalized()
		basis.z = basis.x.cross(basis.y).normalized()
		decal.global_transform.basis = basis
		_auto_free(parent, decal, 18.0)

	# Sparks / concrete dust burst (CPUParticles3D for headless/universal support)
	var p := _make_particles(parent, hit_pos + n * 0.03, n, Color(1.0, 0.78, 0.35), 8, 4.5, 0.04, 0.28)
	_auto_free(parent, p, 0.45)


static func spawn_blood_impact(parent: Node, hit_pos: Vector3, hit_normal: Vector3, is_headshot: bool = false) -> void:
	if not parent or not parent.is_inside_tree():
		return
	var n := hit_normal.normalized() if hit_normal.length_squared() > 0.001 else Vector3.UP
	var count := 14 if is_headshot else 9
	var col := Color(0.85, 0.10, 0.08) if not is_headshot else Color(1.0, 0.18, 0.10)
	var p := _make_particles(parent, hit_pos + n * 0.04, n, col, count, 3.8, 0.06, 0.36)
	_auto_free(parent, p, 0.55)


static func spawn_explosion(parent: Node, world_pos: Vector3, radius: float = 8.0) -> void:
	if not parent or not parent.is_inside_tree():
		return
	_ensure_textures()

	# 1. Expanding glowing shockwave fireball sphere
	var shock := MeshInstance3D.new()
	var smesh := SphereMesh.new()
	smesh.radius = 0.75
	smesh.height = 1.5
	shock.mesh = smesh
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(1.0, 0.62, 0.16, 0.88)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.55, 0.12)
	smat.emission_energy_multiplier = 4.5
	shock.material_override = smat
	shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shock)
	shock.global_position = world_pos + Vector3.UP * 0.45
	var stw := parent.create_tween()
	if stw:
		stw.set_parallel(true)
		stw.tween_property(shock, "scale", Vector3.ONE * (radius * 0.65), 0.32).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		stw.tween_property(smat, "albedo_color:a", 0.0, 0.34)
		stw.chain().tween_callback(shock.queue_free)
	else:
		_auto_free(parent, shock, 0.35)

	# 2. Intense core fire burst
	var fire := _make_particles(parent, world_pos + Vector3.UP * 0.4, Vector3.UP, Color(1.0, 0.52, 0.08), 42, 12.5, 0.52, 0.72)
	fire.spread = 120.0
	fire.gravity = Vector3(0.0, 2.8, 0.0)
	_auto_free(parent, fire, 1.3)

	# 3. High-velocity glowing shrapnel / debris sparks
	var debris := _make_particles(parent, world_pos + Vector3.UP * 0.3, Vector3.UP, Color(1.0, 0.88, 0.42), 34, 16.0, 0.14, 0.95)
	debris.spread = 95.0
	debris.gravity = Vector3(0.0, -14.5, 0.0)
	_auto_free(parent, debris, 1.4)

	# 4. Thick dark rising smoke column
	var smoke := _make_particles(parent, world_pos + Vector3.UP * 0.7, Vector3.UP, Color(0.14, 0.13, 0.13), 28, 6.2, 1.05, 1.85)
	smoke.spread = 75.0
	smoke.gravity = Vector3(0.0, 3.6, 0.0)
	_auto_free(parent, smoke, 2.3)

	# 5. Ground scorch decal
	if _bullethole_tex:
		var scorch := Decal.new()
		scorch.texture_albedo = _bullethole_tex
		scorch.modulate = Color(0.1, 0.08, 0.07, 0.85)
		scorch.size = Vector3(radius * 0.55, 1.2, radius * 0.55)
		scorch.cull_mask = 1
		parent.add_child(scorch)
		scorch.global_position = world_pos + Vector3.UP * 0.05
		_auto_free(parent, scorch, 24.0)

	# 6. Bright flash OmniLight3D
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.22)
	light.light_energy = 14.0
	light.omni_range = radius * 2.6
	parent.add_child(light)
	light.global_position = world_pos + Vector3.UP * 0.9
	var tween := parent.create_tween()
	if tween:
		tween.tween_property(light, "light_energy", 0.0, 0.48)
		tween.tween_callback(light.queue_free)
	else:
		_auto_free(parent, light, 0.5)


static func _make_particles(
	parent: Node,
	pos: Vector3,
	dir: Vector3,
	color: Color,
	amount: int,
	speed: float,
	size: float,
	lifetime: float
) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = amount
	p.lifetime = lifetime
	p.direction = dir
	p.spread = 55.0
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -9.8, 0.0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	p.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	p.material_override = mat
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	return p


static func _auto_free(parent: Node, node: Node, delay: float) -> void:
	if not parent.is_inside_tree():
		node.queue_free()
		return
	var id := node.get_instance_id()
	parent.get_tree().create_timer(delay).timeout.connect(func() -> void:
		if is_instance_id_valid(id) and is_instance_valid(node):
			node.queue_free()
	, CONNECT_ONE_SHOT)
