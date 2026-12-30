class_name WeatherSystem
extends Node3D
## Live per-mission weather: camera-following GPU particle volumes, searchlight beams,
## floodlights and NVG fill. Everything is real-time (particles / lights / fog), nothing baked.

var key: String = "m01"
var _follow: Array[Node3D] = []
var _beams: Array[Node3D] = []
var _t: float = 0.0
var _soft_tex: Texture2D
var _android: bool = false
var _env: Environment
var _nvg_prev_ambient: Color
var _nvg_prev_src: int = 0
var _nvg_prev_energy: float = 1.0
var emitter_count: int = 0


func build(level_key: String, props: EnvProps, env: Environment) -> void:
	key = level_key
	name = "WeatherSystem"
	_env = env
	_android = OS.has_feature("android") or OS.has_feature("web")
	_soft_tex = _make_soft_tex()
	match key:
		"m01": _daybreak()
		"m02": _ironclad()
		"m03": _blackout(props)
		"m04": _sandstorm()
		"m05": _frostbite(props)
	if key == "m03":
		var eb := get_node_or_null("/root/EventBus")
		if eb and eb.has_signal("nvg_toggled"):
			eb.nvg_toggled.connect(_on_nvg)


func _n(v: int) -> int:
	return maxi(8, int(v * (0.6 if _android else 1.0)))


func _process(delta: float) -> void:
	_t += delta
	var cam := get_viewport().get_camera_3d()
	if cam:
		for f in _follow:
			f.global_position = cam.global_position + Vector3(0, f.get_meta("yoff", 0.0), 0)
			if f.has_meta("snap_y"):
				f.global_position.y = float(f.get_meta("snap_y"))
	for i in _beams.size():
		var b := _beams[i]
		var ph: float = float(b.get_meta("phase"))
		b.rotation.y = float(b.get_meta("base_yaw")) + sin(_t * 0.35 + ph) * 1.1
		b.rotation.x = 0.30 + sin(_t * 0.5 + ph * 2.0) * 0.06


# ------------------------------------------------------------------ helpers
func _make_soft_tex() -> Texture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 1.0])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t


func _emitter(parent: Node3D, o: Dictionary) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = int(o.get("amount", 50))
	p.lifetime = float(o.get("life", 5.0))
	p.preprocess = p.lifetime
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-80, -40, -80), Vector3(160, 80, 160))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = o.get("box", Vector3(20, 4, 20))
	pm.direction = (o.get("dir", Vector3(0, 1, 0)) as Vector3).normalized()
	pm.spread = float(o.get("spread", 15.0))
	pm.initial_velocity_min = float(o.get("vmin", 0.2))
	pm.initial_velocity_max = float(o.get("vmax", 0.8))
	pm.gravity = o.get("gravity", Vector3.ZERO)
	pm.scale_min = float(o.get("smin", 1.0))
	pm.scale_max = float(o.get("smax", 1.0))
	if o.has("grow"):
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.4))
		curve.add_point(Vector2(1, float(o["grow"])))
		var ct := CurveTexture.new()
		ct.curve = curve
		pm.scale_curve = ct
	pm.color = o.get("color", Color(1, 1, 1, 0.5))
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.75, 1.0])
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	if o.get("align", false):
		pm.particle_flag_align_y = true
	if o.has("turb"):
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = float(o["turb"])
		pm.turbulence_noise_scale = 3.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = o.get("quad", Vector2(1, 1))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.particles_anim_h_frames = 1
	m.particles_anim_v_frames = 1
	m.albedo_texture = _soft_tex if o.get("soft", true) else null
	if o.get("add", false):
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_receive_shadows = true
	q.material = m
	p.draw_pass_1 = q
	parent.add_child(p)
	emitter_count += 1
	return p


func _follower(yoff: float = 0.0, snap_y: Variant = null) -> Node3D:
	var f := Node3D.new()
	f.set_meta("yoff", yoff)
	if snap_y != null:
		f.set_meta("snap_y", float(snap_y))
	add_child(f)
	_follow.append(f)
	return f


# ------------------------------------------------------------------ missions
func _daybreak() -> void:
	var f := _follower(3.0)
	_emitter(f, {"amount": _n(150), "life": 7.0, "box": Vector3(14, 4, 14), "dir": Vector3(0.3, 0.2, 0.1),
		"spread": 180.0, "vmin": 0.1, "vmax": 0.45, "smin": 0.05, "smax": 0.12, "color": Color(1.0, 0.92, 0.7, 0.75),
		"add": true, "turb": 0.6, "quad": Vector2(1, 1)})
	for pos in [Vector3(-50, 0, -70), Vector3(46, 0, -76), Vector3(8, 0, -80)]:
		var plume := Node3D.new()
		plume.position = pos
		add_child(plume)
		_emitter(plume, {"amount": _n(34), "life": 9.0, "box": Vector3(2.0, 0.5, 2.0), "dir": Vector3(0.25, 1, 0),
			"spread": 10.0, "vmin": 2.5, "vmax": 4.0, "smin": 6.0, "smax": 10.0, "grow": 2.6,
			"color": Color(0.12, 0.11, 0.10, 0.55), "quad": Vector2(1, 1), "turb": 1.2})
		_emitter(plume, {"amount": _n(10), "life": 3.0, "box": Vector3(1.2, 0.2, 1.2), "dir": Vector3(0, 1, 0),
			"spread": 12.0, "vmin": 1.0, "vmax": 2.0, "smin": 3.0, "smax": 5.0, "color": Color(1.0, 0.45, 0.1, 0.5), "add": true})


func _ironclad() -> void:
	var f := _follower(2.0)
	_emitter(f, {"amount": _n(34), "life": 9.0, "box": Vector3(30, 2.5, 30), "dir": Vector3(1, 0, 0.2),
		"spread": 25.0, "vmin": 0.6, "vmax": 1.4, "smin": 7.0, "smax": 12.0, "color": Color(1.0, 0.68, 0.40, 0.16),
		"turb": 0.5})
	var d := _follower(3.0)
	_emitter(d, {"amount": _n(80), "life": 7.0, "box": Vector3(16, 4, 16), "dir": Vector3(0.5, 0.1, 0.2),
		"spread": 180.0, "vmin": 0.1, "vmax": 0.4, "smin": 0.05, "smax": 0.11, "color": Color(1.0, 0.8, 0.5, 0.7), "add": true, "turb": 0.5})


func _blackout(props: EnvProps) -> void:
	var f := _follower(0.0, 0.5)
	_emitter(f, {"amount": _n(40), "life": 10.0, "box": Vector3(30, 0.3, 30), "dir": Vector3(1, 0, 0.3),
		"spread": 40.0, "vmin": 0.3, "vmax": 0.9, "smin": 6.0, "smax": 10.0, "color": Color(0.55, 0.65, 0.72, 0.13),
		"turb": 0.4})
	var cone_mat := StandardMaterial3D.new()
	cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cone_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cone_mat.albedo_color = Color(0.82, 0.92, 1.0, 0.085)
	cone_mat.no_depth_test = false
	var i := 0
	for tp in props.tower_positions:
		var pivot := Node3D.new()
		pivot.position = tp + Vector3(0, 6.9, 0)
		pivot.set_meta("phase", float(i) * 1.7)
		pivot.set_meta("base_yaw", float(i) * 1.57)
		add_child(pivot)
		var cm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 6.5
		cyl.bottom_radius = 0.35
		cyl.height = 70.0
		cyl.radial_segments = 14
		cyl.rings = 1
		cm.mesh = cyl
		cm.material_override = cone_mat
		cm.rotation_degrees = Vector3(90, 0, 0)
		cm.position = Vector3(0, 0, 35.0)
		cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(cm)
		if not _android and i < 3:
			var sp := SpotLight3D.new()
			sp.spot_range = 55.0
			sp.spot_angle = 11.0
			sp.light_energy = 3.2
			sp.light_color = Color(0.85, 0.93, 1.0)
			sp.shadow_enabled = false
			pivot.add_child(sp)
		_beams.append(pivot)
		i += 1


func _on_nvg(on: bool) -> void:
	if _env == null:
		return
	if on:
		_nvg_prev_src = _env.ambient_light_source
		_nvg_prev_ambient = _env.ambient_light_color
		_nvg_prev_energy = _env.ambient_light_energy
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_env.ambient_light_color = Color(0.12, 0.85, 0.40)
		_env.ambient_light_energy = 0.55
	else:
		_env.ambient_light_source = _nvg_prev_src as Environment.AmbientSource
		_env.ambient_light_color = _nvg_prev_ambient
		_env.ambient_light_energy = _nvg_prev_energy


func _sandstorm() -> void:
	var c := _follower(3.0)
	_emitter(c, {"amount": _n(48), "life": 5.0, "box": Vector3(26, 3.5, 26), "dir": Vector3(1, 0.05, 0.3),
		"spread": 18.0, "vmin": 7.0, "vmax": 12.0, "smin": 9.0, "smax": 16.0, "color": Color(0.82, 0.58, 0.30, 0.24),
		"turb": 1.5})
	var s := _follower(2.5)
	_emitter(s, {"amount": _n(240), "life": 1.1, "box": Vector3(16, 3.0, 16), "dir": Vector3(1, 0.0, 0.3),
		"spread": 6.0, "vmin": 26.0, "vmax": 36.0, "smin": 0.8, "smax": 1.5, "color": Color(0.95, 0.78, 0.5, 0.55),
		"align": true, "soft": false, "quad": Vector2(0.035, 1.3)})
	var g := _follower(0.0, 0.4)
	_emitter(g, {"amount": _n(40), "life": 4.0, "box": Vector3(24, 0.2, 24), "dir": Vector3(1, 0.1, 0.3),
		"spread": 15.0, "vmin": 6.0, "vmax": 10.0, "smin": 5.0, "smax": 8.0, "color": Color(0.85, 0.62, 0.35, 0.30), "turb": 1.0})


func _frostbite(props: EnvProps) -> void:
	var fg := _follower(13.0)
	_emitter(fg, {"amount": _n(700), "life": 3.8, "box": Vector3(20, 1.0, 20), "dir": Vector3(0.35, -1, 0.1),
		"spread": 6.0, "vmin": 5.0, "vmax": 7.0, "smin": 0.05, "smax": 0.1, "color": Color(1, 1, 1, 0.95),
		"quad": Vector2(1, 1), "turb": 0.8})
	var bg := _follower(16.0)
	_emitter(bg, {"amount": _n(380), "life": 6.0, "box": Vector3(40, 1.0, 40), "dir": Vector3(0.35, -1, 0.1),
		"spread": 8.0, "vmin": 2.4, "vmax": 3.6, "smin": 0.14, "smax": 0.26, "color": Color(0.9, 0.95, 1.0, 0.45),
		"turb": 0.6})
	var w := _follower(0.0, 0.7)
	_emitter(w, {"amount": _n(32), "life": 6.0, "box": Vector3(28, 0.3, 28), "dir": Vector3(1, 0.05, 0.25),
		"spread": 12.0, "vmin": 5.0, "vmax": 8.0, "smin": 6.0, "smax": 9.0, "color": Color(0.92, 0.96, 1.0, 0.18), "turb": 0.8})
	var n := 0
	for lp in props.lamp_positions:
		if n >= 3:
			break
		var l := OmniLight3D.new()
		l.position = lp + Vector3(0, 6.3, 0)
		l.light_color = Color(1.0, 0.80, 0.52)
		l.light_energy = 2.4
		l.omni_range = 20.0
		l.shadow_enabled = false
		add_child(l)
		n += 1
