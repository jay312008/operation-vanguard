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
	# Fireball burst
	var fire := _make_particles(parent, world_pos + Vector3.UP * 0.4, Vector3.UP, Color(1.0, 0.48, 0.08), 32, 10.5, 0.45, 0.65)
	fire.spread = 110.0
	fire.gravity = Vector3(0.0, 2.5, 0.0)
	_auto_free(parent, fire, 1.2)

	# Dark smoke plume
	var smoke := _make_particles(parent, world_pos + Vector3.UP * 0.6, Vector3.UP, Color(0.16, 0.15, 0.14), 22, 5.5, 0.85, 1.35)
	smoke.spread = 80.0
	smoke.gravity = Vector3(0.0, 3.2, 0.0)
	_auto_free(parent, smoke, 1.9)

	# Brief bright flash light
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.22)
	light.light_energy = 10.0
	light.omni_range = radius * 2.2
	parent.add_child(light)
	light.global_position = world_pos + Vector3.UP * 0.8
	var tween := parent.create_tween()
	if tween:
		tween.tween_property(light, "light_energy", 0.0, 0.42)
		tween.tween_callback(light.queue_free)
	else:
		_auto_free(parent, light, 0.45)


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
