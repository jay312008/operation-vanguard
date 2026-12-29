class_name ImpactVFX
extends Node
## Static factory for CPU-particle bullet sparks, blood bursts, decals, and explosions.

static var _bullethole_tex: Texture2D = null
static var _blood_tex: Texture2D = null
static var _fire_tex: Texture2D = null
static var _smoke_tex: Texture2D = null
static var _loaded_textures: bool = false


static func _ensure_textures() -> void:
	if _loaded_textures:
		return
	_loaded_textures = true
	if ResourceLoader.exists("res://assets/vfx/decal_bullethole_1.png"):
		_bullethole_tex = load("res://assets/vfx/decal_bullethole_1.png") as Texture2D
	if ResourceLoader.exists("res://assets/vfx/decal_bloodsplash_1.png"):
		_blood_tex = load("res://assets/vfx/decal_bloodsplash_1.png") as Texture2D
	if ResourceLoader.exists("res://assets/vfx/vfx_fire.png"):
		_fire_tex = load("res://assets/vfx/vfx_fire.png") as Texture2D
	if ResourceLoader.exists("res://assets/vfx/vfx_smoke.png"):
		_smoke_tex = load("res://assets/vfx/vfx_smoke.png") as Texture2D


static func spawn_surface_impact(parent: Node, hit_pos: Vector3, hit_normal: Vector3) -> void:
	if not parent or not parent.is_inside_tree():
		return
	_ensure_textures()
	var n := hit_normal.normalized() if hit_normal.length_squared() > 0.001 else Vector3.UP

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

	var p := _make_billboard_particles(parent, hit_pos + n * 0.03, n, Color(1.0, 0.82, 0.38), _fire_tex, 10, 4.8, 0.14, 0.28, true)
	_auto_free(parent, p, 0.45)


static func spawn_blood_impact(parent: Node, hit_pos: Vector3, hit_normal: Vector3, is_headshot: bool = false) -> void:
	if not parent or not parent.is_inside_tree():
		return
	_ensure_textures()
	var n := hit_normal.normalized() if hit_normal.length_squared() > 0.001 else Vector3.UP
	var count := 14 if is_headshot else 9
	var col := Color(0.75, 0.08, 0.06, 0.9) if not is_headshot else Color(0.95, 0.12, 0.08, 0.95)
	var p := _make_billboard_particles(parent, hit_pos + n * 0.04, n, col, _smoke_tex, count, 3.6, 0.22, 0.36, false)
	_auto_free(parent, p, 0.55)


static func spawn_explosion(parent: Node, world_pos: Vector3, radius: float = 8.0) -> void:
	if not parent or not parent.is_inside_tree():
		return
	_ensure_textures()

	# 1. Billowing volumetric fireball cloud (billboarded soft fire sprites — ZERO cubes!)
	var fire := _make_billboard_particles(parent, world_pos + Vector3.UP * 0.5, Vector3.UP, Color(1.0, 0.86, 0.55), _fire_tex, 36, 9.5, 2.4, 0.68, true)
	fire.spread = 115.0
	fire.gravity = Vector3(0.0, 4.2, 0.0)
	fire.scale_amount_min = 0.65
	fire.scale_amount_max = 1.65
	_auto_free(parent, fire, 1.2)

	# 2. High-velocity glowing ember sparks
	var sparks := _make_billboard_particles(parent, world_pos + Vector3.UP * 0.35, Vector3.UP, Color(1.0, 0.92, 0.50), _fire_tex, 40, 17.5, 0.22, 0.90, true)
	sparks.spread = 95.0
	sparks.gravity = Vector3(0.0, -14.5, 0.0)
	_auto_free(parent, sparks, 1.35)

	# 3. Thick dark billowing smoke plume
	var smoke := _make_billboard_particles(parent, world_pos + Vector3.UP * 0.8, Vector3.UP, Color(0.22, 0.20, 0.19, 0.88), _smoke_tex, 26, 5.2, 3.4, 2.1, false)
	smoke.spread = 75.0
	smoke.gravity = Vector3(0.0, 3.2, 0.0)
	smoke.scale_amount_min = 0.8
	smoke.scale_amount_max = 1.85
	_auto_free(parent, smoke, 2.6)

	# 4. Ground scorch crater decal
	if _bullethole_tex:
		var scorch := Decal.new()
		scorch.texture_albedo = _bullethole_tex
		scorch.modulate = Color(0.08, 0.07, 0.06, 0.88)
		scorch.size = Vector3(radius * 0.58, 1.2, radius * 0.58)
		scorch.cull_mask = 1
		parent.add_child(scorch)
		scorch.global_position = world_pos + Vector3.UP * 0.05
		_auto_free(parent, scorch, 24.0)

	# 5. Intense warm explosion flash light
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.22)
	light.light_energy = 16.0
	light.omni_range = radius * 2.8
	parent.add_child(light)
	light.global_position = world_pos + Vector3.UP * 1.1
	var tween := parent.create_tween()
	if tween:
		tween.tween_property(light, "light_energy", 0.0, 0.52)
		tween.tween_callback(light.queue_free)
	else:
		_auto_free(parent, light, 0.55)


static func _make_billboard_particles(
	parent: Node,
	pos: Vector3,
	dir: Vector3,
	color: Color,
	tex: Texture2D,
	amount: int,
	speed: float,
	size: float,
	lifetime: float,
	additive: bool
) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = amount
	p.lifetime = lifetime
	p.direction = dir
	p.spread = 55.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -9.8, 0.0)
	p.damping_min = 1.2
	p.damping_max = 2.6
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	p.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	if tex:
		mat.albedo_texture = tex
	p.material_override = mat
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = grad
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
