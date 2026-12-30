class_name EnvProps
extends Node3D
## Procedural, instanced 3D environment props (MultiMesh) with a vertex-wind sway shader.
## Props are scattered only on open ground (never inside buildings, objectives, spawn or the central lane).

const WIND_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float sway = 0.30;
uniform float speed = 1.5;
uniform vec3 wind_dir = vec3(1.0, 0.0, 0.35);
uniform vec3 tint : source_color = vec3(1.0);
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = clamp(VERTEX.y, 0.0, 8.0);
	float ph = TIME * speed + wp.x * 0.37 + wp.z * 0.23;
	float gust = sin(ph) + 0.5 * sin(ph * 2.3 + 1.7);
	VERTEX += normalize(wind_dir) * gust * sway * h * h * 0.08;
	VERTEX.y -= abs(gust) * sway * h * 0.02;
}
void fragment() {
	ALBEDO = COLOR.rgb * tint;
	ROUGHNESS = 0.92;
}
"""

var key: String = "m01"
var rng := RandomNumberGenerator.new()
var _blockers: Array[Rect2] = []
var _circles: Array[Vector3] = []   # x, z, radius
var _foliage_mat: ShaderMaterial
var _hard_mat: StandardMaterial3D
var _android: bool = false
var tower_positions: Array[Vector3] = []   # searchlight towers (used by WeatherSystem)
var lamp_positions: Array[Vector3] = []    # floodlight poles (frostbite)
var prop_counts: Dictionary = {}


func build(level_key: String, level_root: Node3D) -> void:
	key = level_key
	rng.seed = hash(level_key) + 77
	_android = OS.has_feature("android") or OS.has_feature("web")
	name = "EnvProps"
	_foliage_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = WIND_SHADER
	_foliage_mat.shader = sh
	_hard_mat = StandardMaterial3D.new()
	_hard_mat.vertex_color_use_as_albedo = true
	_hard_mat.roughness = 0.9
	_collect_blockers(level_root)
	var plan: Dictionary = _plan()
	for kind in plan.keys():
		_spawn_kind(str(kind), int(plan[kind]))
	if key == "m05":
		_snow_caps(level_root)


func _plan() -> Dictionary:
	var s := 0.6 if _android else 1.0
	var d: Dictionary
	match key:
		"m01":
			d = {"palm": 12, "bush": 60, "tuft": 160, "deadtree": 7, "barrier": 16, "sandbag": 9, "rubble": 14,
				"ac": 8, "barrel": 12, "pole": 8, "crack": 26}
		"m02":
			d = {"container": 22, "barrel": 18, "barrier": 12, "sandbag": 8, "rubble": 10, "crack": 30,
				"bush": 8, "tuft": 50, "puddle": 16, "pole": 6}
		"m03":
			d = {"radar": 3, "tower": 4, "barrel": 8, "barrier": 10, "sandbag": 8, "deadtree": 12, "bush": 26,
				"rubble": 14, "tuft": 90}
		"m04":
			d = {"bush": 90, "tuft": 230, "deadtree": 10, "palm": 8, "barrier": 16, "sandbag": 14, "rubble": 16,
				"barrel": 10, "ac": 6, "pole": 8, "crack": 18}
		_:
			d = {"pine": 44, "rubble": 20, "barrier": 12, "sandbag": 8, "barrel": 10, "container": 8,
				"deadtree": 6, "lamp": 4, "bush": 10}
	var out := {}
	for k in d.keys():
		out[k] = maxi(1, int(round(float(d[k]) * (s if k in ["bush", "tuft", "pine", "palm", "crack"] else 1.0))))
	return out


# ------------------------------------------------------------------ placement
func _collect_blockers(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.is_ancestor_of(self) or self.is_ancestor_of(mi):
			continue
		var nm := String(mi.name).to_lower()
		if "ground" in nm or "floor" in nm or "road" in nm:
			continue
		var a := mi.global_transform * mi.get_aabb()
		if a.size.y < 0.5 or a.size.x > 90.0 or a.size.z > 90.0:
			continue
		_blockers.append(Rect2(a.position.x - 1.2, a.position.z - 1.2, a.size.x + 2.4, a.size.z + 2.4))
	for n in root.find_children("*", "CSGShape3D", true, false):
		var cs := n as CSGShape3D
		var nm2 := String(cs.name).to_lower()
		if "ground" in nm2 or "floor" in nm2 or cs.get_parent() is CSGShape3D:
			continue
		var a2 := cs.global_transform * cs.get_aabb()
		if a2.size.x > 90.0 or a2.size.z > 90.0 or a2.size.y < 0.5:
			continue
		_blockers.append(Rect2(a2.position.x - 1.2, a2.position.z - 1.2, a2.size.x + 2.4, a2.size.z + 2.4))
	for n in root.find_children("*", "Node3D", true, false):
		var nm3 := String(n.name).to_lower()
		if n is ObjectiveTarget or "extraction" in nm3 or "objective" in nm3 or "spawn" in nm3 or "pickup" in nm3 or nm3.begins_with("ally"):
			var p := (n as Node3D).global_position
			_circles.append(Vector3(p.x, p.z, 5.5))
	_circles.append(Vector3(0.0, 30.0, 9.0))
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if pl:
		_circles.append(Vector3(pl.global_position.x, pl.global_position.z, 8.0))


func _blocked(p: Vector3, r: float, collidable: bool) -> bool:
	if collidable and absf(p.x) < 3.0 and p.z > -72.0 and p.z < 36.0:
		return true
	if absf(p.x) > 54.0 or p.z < -76.0 or p.z > 42.0:
		return true
	for b in _blockers:
		if b.grow(r).has_point(Vector2(p.x, p.z)):
			return true
	for c in _circles:
		if Vector2(p.x - c.x, p.z - c.y).length() < c.z + r:
			return true
	return false


func _find_spot(r: float, collidable: bool, tries: int = 30) -> Variant:
	for i in tries:
		var p := Vector3(rng.randf_range(-52.0, 52.0), 0.0, rng.randf_range(-74.0, 40.0))
		if not _blocked(p, r, collidable):
			return p
	return null


# ------------------------------------------------------------------ spawn
func _spawn_kind(kind: String, count: int) -> void:
	var mesh: ArrayMesh = _mesh_for(kind)
	if mesh == null:
		return
	var foliage := kind in ["palm", "bush", "tuft", "deadtree", "pine"]
	var collidable := kind in ["barrier", "container", "sandbag"]
	var r: float = float({"palm": 1.5, "bush": 1.0, "tuft": 0.5, "deadtree": 1.2, "pine": 1.6, "barrier": 1.8, "sandbag": 1.4,
		"rubble": 1.4, "ac": 1.0, "barrel": 0.7, "pole": 0.5, "crack": 0.2, "container": 4.2, "puddle": 1.8,
		"radar": 3.0, "tower": 2.2, "lamp": 0.8}.get(kind, 1.0))
	var xfs: Array[Transform3D] = []
	var bodies: Array = []
	for i in count:
		var spot: Variant = _find_spot(r, collidable)
		if spot == null:
			continue
		var p: Vector3 = spot
		var yaw := rng.randf() * TAU
		var sc := rng.randf_range(0.85, 1.25)
		if kind in ["barrier", "container", "sandbag"]:
			yaw = round(yaw / (PI * 0.5)) * (PI * 0.5) + rng.randf_range(-0.12, 0.12)
			sc = 1.0
		if kind == "tuft":
			sc = rng.randf_range(0.8, 1.6)
		if kind == "puddle" or kind == "crack":
			sc = rng.randf_range(0.7, 1.6)
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), p)
		xfs.append(xf)
		if kind in ["tower", "radar"]:
			tower_positions.append(p)
		if kind == "lamp":
			lamp_positions.append(p)
		if collidable:
			bodies.append([xf, kind])
		# companion clusters
		if kind == "barrel" and rng.randf() < 0.6:
			var q := p + Vector3(rng.randf_range(-0.8, 0.8), 0.0, rng.randf_range(0.7, 1.2))
			if not _blocked(q, 0.4, false):
				xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), q))
	prop_counts[kind] = xfs.size()
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Props_" + kind
	mmi.multimesh = mm
	mmi.material_override = _foliage_mat if foliage else _hard_mat
	mmi.visibility_range_end = 70.0 if kind in ["tuft", "crack", "rubble", "barrel", "ac", "sandbag"] else 150.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind == "puddle":
		mmi.material_override = _puddle_mat()
	add_child(mmi)
	for b in bodies:
		_add_body(b[0], b[1])


func _add_body(xf: Transform3D, kind: String) -> void:
	var sb := StaticBody3D.new()
	sb.name = "PropBody_" + kind
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	var half := Vector3(1.5, 0.4, 0.3)
	if kind == "container":
		half = Vector3(3.0, 1.25, 1.22)
	elif kind == "sandbag":
		half = Vector3(0.9, 0.45, 0.4)
	bs.size = half * 2.0
	cs.shape = bs
	cs.position = Vector3(0, half.y, 0)
	sb.add_child(cs)
	sb.transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	add_child(sb)


func _puddle_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.06, 0.07, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.04
	m.metallic = 0.0
	m.metallic_specular = 1.0
	m.vertex_color_use_as_albedo = false
	return m


# ------------------------------------------------------------------ snow caps
func _snow_caps(root: Node3D) -> void:
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.93, 0.96, 1.0)
	snow.roughness = 0.75
	var n_caps := 0
	var xfs: Array[Transform3D] = []
	var sizes: Array[Vector3] = []
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or self.is_ancestor_of(mi):
			continue
		var a := mi.global_transform * mi.get_aabb()
		if a.size.x < 4.0 or a.size.z < 4.0 or a.size.y < 2.5 or a.size.x > 40.0 or a.size.z > 40.0:
			continue
		if a.position.y < -0.5 or a.end.y > 40.0:
			continue
		var cap := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(a.size.x * 0.92, 0.22, a.size.z * 0.92)
		cap.mesh = bm
		cap.material_override = snow
		cap.position = Vector3(a.get_center().x, a.end.y + 0.08, a.get_center().z)
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cap)
		n_caps += 1
		if n_caps >= 40:
			break
	prop_counts["snow_cap"] = n_caps


# ------------------------------------------------------------------ meshes
func _mesh_for(kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"bush":
			var g := Color(0.34, 0.36, 0.16)
			var tone := [g, g.lightened(0.12), g.darkened(0.15)]
			if key == "m05":
				tone = [Color(0.32, 0.38, 0.34), Color(0.8, 0.85, 0.9), Color(0.25, 0.3, 0.28)]
			elif key == "m04" or key == "m01":
				tone = [Color(0.45, 0.4, 0.2), Color(0.55, 0.48, 0.26), Color(0.36, 0.32, 0.17)]
			_blob(st, Vector3(0, 0.35, 0), 0.7, 0.55, tone[0])
			_blob(st, Vector3(0.55, 0.28, 0.2), 0.5, 0.45, tone[1])
			_blob(st, Vector3(-0.45, 0.3, -0.25), 0.55, 0.5, tone[2])
		"tuft":
			var col := Color(0.62, 0.55, 0.30) if key != "m03" else Color(0.28, 0.34, 0.2)
			for i in 9:
				var a := TAU * i / 9.0 + rng.randf() * 0.4
				var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.12, 0.3)
				var h := rng.randf_range(0.5, 0.95)
				var base := Vector3(cos(a + 1.0), 0, sin(a + 1.0)) * 0.08
				_tri(st, base + Vector3(-0.025, 0, 0), base + Vector3(0.025, 0, 0), base + lean + Vector3(0, h, 0),
					col.darkened(0.25), col.darkened(0.25), col.lightened(0.15))
		"deadtree":
			var wood := Color(0.30, 0.25, 0.20) if key != "m05" else Color(0.35, 0.32, 0.30)
			_cyl(st, Vector3.ZERO, 0.20, 0.07, 3.6, 6, wood)
			for i in 4:
				var a2 := i * 1.7 + 0.4
				var dir := Vector3(cos(a2) * 0.9, 1.0, sin(a2) * 0.9).normalized()
				_cyl_dir(st, Vector3(0, 1.8 + i * 0.4, 0), dir, 0.07, 0.02, 1.3 - i * 0.12, 5, wood)
		"palm":
			var trunk := Color(0.42, 0.34, 0.24)
			var top := Vector3.ZERO
			for i in 5:
				var nxt := top + Vector3(0.12, 1.1, 0.04)
				_cyl_dir(st, top, (nxt - top).normalized(), 0.20 - i * 0.02, 0.18 - i * 0.02, (nxt - top).length(), 6, trunk.darkened(0.05 * (i % 2)))
				top = nxt
			var leaf := Color(0.32, 0.42, 0.16) if key == "m01" else Color(0.45, 0.45, 0.20)
			for f in 9:
				var a3 := TAU * f / 9.0
				var d := Vector3(cos(a3), 0.0, sin(a3))
				var p0 := top
				var p1 := top + d * 1.1 + Vector3(0, 0.45, 0)
				var p2 := top + d * 2.1 + Vector3(0, 0.1, 0)
				var p3 := top + d * 2.8 + Vector3(0, -0.7, 0)
				var side := d.cross(Vector3.UP) * 0.28
				_quad(st, p0 - side * 0.3, p0 + side * 0.3, p1 + side, p1 - side, leaf.darkened(0.1), leaf)
				_quad(st, p1 - side, p1 + side, p2 + side * 0.7, p2 - side * 0.7, leaf, leaf.lightened(0.05))
				_tri(st, p2 - side * 0.7, p2 + side * 0.7, p3, leaf.lightened(0.05), leaf.lightened(0.05), leaf.darkened(0.1))
		"pine":
			var bark := Color(0.25, 0.2, 0.16)
			_cyl(st, Vector3.ZERO, 0.22, 0.12, 2.2, 6, bark)
			var gcol := Color(0.12, 0.26, 0.20)
			for i in 5:
				var y := 1.4 + i * 1.15
				var r0 := 2.0 - i * 0.34
				_cone(st, Vector3(0, y, 0), r0, 1.9, 8, gcol.lightened(0.04 * i))
				_cone(st, Vector3(0, y + 0.55, 0), r0 * 0.78, 1.15, 8, Color(0.88, 0.92, 0.97))
		"barrier":
			var c := Color(0.62, 0.60, 0.56)
			_box(st, Vector3(0, 0.2, 0), Vector3(3.0, 0.4, 0.62), c.darkened(0.05))
			_box(st, Vector3(0, 0.62, 0), Vector3(3.0, 0.44, 0.38), c)
			_box(st, Vector3(0, 0.95, 0), Vector3(3.0, 0.22, 0.2), c.lightened(0.06))
		"sandbag":
			var sc := Color(0.55, 0.47, 0.32) if key != "m05" else Color(0.5, 0.5, 0.46)
			for row in 3:
				for i in (4 - row):
					var x := -0.75 + row * 0.2 + i * 0.5
					_box(st, Vector3(x, 0.14 + row * 0.26, 0), Vector3(0.5, 0.26, 0.55), sc.darkened(rng.randf() * 0.18))
		"rubble":
			var rc := Color(0.5, 0.47, 0.42)
			for i in 9:
				var p := Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.7, 0.7))
				var s := Vector3(rng.randf_range(0.25, 0.7), rng.randf_range(0.18, 0.45), rng.randf_range(0.25, 0.7))
				_box(st, p + Vector3(0, s.y * 0.5 - 0.02, 0), s, rc.darkened(rng.randf() * 0.3))
		"ac":
			_box(st, Vector3(0, 0.45, 0), Vector3(0.9, 0.9, 0.5), Color(0.78, 0.78, 0.76))
			_cyl(st, Vector3(0, 0.45, 0.25), 0.33, 0.33, 0.04, 10, Color(0.15, 0.15, 0.16))
			_box(st, Vector3(0, 0.03, 0), Vector3(1.0, 0.06, 0.6), Color(0.4, 0.4, 0.4))
		"barrel":
			var bc: Color = [Color(0.55, 0.22, 0.12), Color(0.18, 0.28, 0.4), Color(0.45, 0.4, 0.15)][rng.randi() % 3]
			_cyl(st, Vector3.ZERO, 0.3, 0.3, 0.9, 10, bc)
			_cyl(st, Vector3(0, 0.3, 0), 0.31, 0.31, 0.05, 10, bc.darkened(0.3))
			_cyl(st, Vector3(0, 0.6, 0), 0.31, 0.31, 0.05, 10, bc.darkened(0.3))
		"pole":
			var pc := Color(0.28, 0.22, 0.17)
			_cyl(st, Vector3.ZERO, 0.14, 0.1, 8.0, 6, pc)
			_box(st, Vector3(0, 7.5, 0), Vector3(2.2, 0.12, 0.12), pc)
			for sx in [-1.0, 0.0, 1.0]:
				_cyl(st, Vector3(sx * 0.9, 7.6, 0), 0.04, 0.04, 0.2, 4, Color(0.7, 0.7, 0.72))
			# drooping overhead wires toward +X neighbour spacing (visual catenary stubs)
			for sx2 in [-0.9, 0.0, 0.9]:
				for seg in 5:
					var t0 := seg / 5.0
					var t1 := (seg + 1) / 5.0
					var y0 := 7.7 - sin(t0 * PI) * 0.7
					var y1 := 7.7 - sin(t1 * PI) * 0.7
					_quad(st, Vector3(sx2 - 0.01, y0, t0 * 12.0), Vector3(sx2 + 0.01, y0, t0 * 12.0),
						Vector3(sx2 + 0.01, y1, t1 * 12.0), Vector3(sx2 - 0.01, y1, t1 * 12.0), Color(0.05, 0.05, 0.05), Color(0.05, 0.05, 0.05))
		"crack":
			var cc := Color(0.07, 0.07, 0.07)
			var p0 := Vector3(-1.2, 0.025, 0)
			for i in 6:
				var p1 := p0 + Vector3(0.4, 0, rng.randf_range(-0.25, 0.25))
				_quad(st, p0 + Vector3(0, 0, -0.015), p0 + Vector3(0, 0, 0.015), p1 + Vector3(0, 0, 0.015), p1 + Vector3(0, 0, -0.015), cc, cc)
				p0 = p1
		"container":
			var cols := [Color(0.55, 0.16, 0.12), Color(0.14, 0.28, 0.42), Color(0.2, 0.38, 0.24), Color(0.65, 0.5, 0.15), Color(0.38, 0.38, 0.4)]
			var cc2: Color = cols[rng.randi() % cols.size()]
			_box(st, Vector3(0, 1.25, 0), Vector3(6.0, 2.5, 2.4), cc2)
			for i in 14:
				_box(st, Vector3(-2.8 + i * 0.43, 1.25, 1.22), Vector3(0.12, 2.4, 0.05), cc2.darkened(0.25))
				_box(st, Vector3(-2.8 + i * 0.43, 1.25, -1.22), Vector3(0.12, 2.4, 0.05), cc2.darkened(0.25))
			_box(st, Vector3(3.02, 1.25, 0), Vector3(0.05, 2.4, 2.3), cc2.darkened(0.15))
		"puddle":
			_blob_flat(st, 1.6)
		"radar":
			_cyl(st, Vector3.ZERO, 0.35, 0.25, 4.5, 8, Color(0.4, 0.42, 0.45))
			_cone(st, Vector3(0, 4.6, 0.3), 1.9, -0.7, 14, Color(0.7, 0.72, 0.74))
			_cyl_dir(st, Vector3(0, 4.6, 0.3), Vector3(0, 0.2, 1).normalized(), 0.05, 0.05, 1.3, 5, Color(0.3, 0.3, 0.3))
		"tower":
			var tc := Color(0.33, 0.35, 0.37)
			for sx3 in [-1, 1]:
				for sz3 in [-1, 1]:
					_cyl_dir(st, Vector3(sx3 * 1.2, 0, sz3 * 1.2), Vector3(-sx3 * 0.08, 1, -sz3 * 0.08).normalized(), 0.09, 0.07, 6.6, 5, tc)
			for lv in 3:
				_box(st, Vector3(0, 1.4 + lv * 1.8, 0), Vector3(2.0 - lv * 0.2, 0.05, 2.0 - lv * 0.2), tc.darkened(0.2))
			_box(st, Vector3(0, 6.6, 0), Vector3(2.0, 0.2, 2.0), tc.darkened(0.1))
			_cyl_dir(st, Vector3(0, 6.9, 0), Vector3(0, 0, 1), 0.5, 0.5, 0.9, 10, Color(0.15, 0.16, 0.17))
			_cyl_dir(st, Vector3(0, 6.9, 0.9), Vector3(0, 0, 1), 0.45, 0.45, 0.05, 10, Color(1.0, 0.98, 0.85))
		"lamp":
			var lc := Color(0.3, 0.32, 0.34)
			_cyl(st, Vector3.ZERO, 0.12, 0.08, 6.5, 6, lc)
			_box(st, Vector3(0, 6.55, 0), Vector3(1.2, 0.12, 0.5), lc)
			_box(st, Vector3(0, 6.45, 0), Vector3(1.0, 0.1, 0.4), Color(1.0, 0.82, 0.5))
		_:
			return null
	return st.commit()


func _vtx(st: SurfaceTool, p: Vector3, c: Color) -> void:
	st.set_color(c)
	st.add_vertex(p)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	_vtx(st, a, ca)
	_vtx(st, b, cb)
	_vtx(st, c, cc)
	# back face for single-sided hard materials
	_vtx(st, c, cc)
	_vtx(st, b, cb)
	_vtx(st, a, ca)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, c0: Color, c1: Color) -> void:
	_tri(st, a, b, c, c0, c0, c1)
	_tri(st, a, c, d, c0, c1, c1)


func _box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var v := []
	for i in 8:
		v.append(center + Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
	var faces := [[1, 3, 7, 5], [0, 4, 6, 2], [2, 6, 7, 3], [0, 1, 5, 4], [4, 5, 7, 6], [0, 2, 3, 1]]
	var shade := [0.0, 0.1, -0.05, 0.25, 0.05, 0.1]
	for fi in 6:
		var f: Array = faces[fi]
		var cc := col.lightened(maxf(0.0, shade[fi] * 0.5)).darkened(maxf(0.0, -shade[fi]) + (0.12 if fi in [1, 3] else 0.0))
		_vtx(st, v[f[0]], cc)
		_vtx(st, v[f[1]], cc)
		_vtx(st, v[f[2]], cc)
		_vtx(st, v[f[0]], cc)
		_vtx(st, v[f[2]], cc)
		_vtx(st, v[f[3]], cc)
		# reversed winding (box faces visible regardless of orientation of my index tables)
		_vtx(st, v[f[2]], cc)
		_vtx(st, v[f[1]], cc)
		_vtx(st, v[f[0]], cc)
		_vtx(st, v[f[3]], cc)
		_vtx(st, v[f[2]], cc)
		_vtx(st, v[f[0]], cc)


func _cyl(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, seg: int, col: Color) -> void:
	_cyl_dir(st, base, Vector3.UP, r0, r1, h, seg, col)


func _cyl_dir(st: SurfaceTool, base: Vector3, dir: Vector3, r0: float, r1: float, h: float, seg: int, col: Color) -> void:
	var up := dir.normalized()
	var t := up.cross(Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD).normalized()
	var b := up.cross(t).normalized()
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := t * cos(a0) + b * sin(a0)
		var d1 := t * cos(a1) + b * sin(a1)
		var p00 := base + d0 * r0
		var p10 := base + d1 * r0
		var p01 := base + up * h + d0 * r1
		var p11 := base + up * h + d1 * r1
		var sc := col.darkened(0.12 * (0.5 + 0.5 * sin(a0 * 1.0)))
		_quad(st, p00, p10, p11, p01, sc, col.lightened(0.04))
		_tri(st, base + up * h, p01, p11, col, col, col)


func _cone(st: SurfaceTool, base: Vector3, r: float, h: float, seg: int, col: Color) -> void:
	var apex := base + Vector3(0, h, 0)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := base + Vector3(cos(a0), 0, sin(a0)) * r
		var p1 := base + Vector3(cos(a1), 0, sin(a1)) * r
		_tri(st, p0, p1, apex, col.darkened(0.2), col.darkened(0.2), col.lightened(0.05))


func _blob(st: SurfaceTool, center: Vector3, r: float, ry: float, col: Color) -> void:
	var rings := 4
	var seg := 8
	for ri in rings:
		var t0 := PI * ri / rings
		var t1 := PI * (ri + 1) / rings
		for si in seg:
			var a0 := TAU * si / seg
			var a1 := TAU * (si + 1) / seg
			var p := func(t: float, a: float) -> Vector3:
				return center + Vector3(sin(t) * cos(a) * r, cos(t) * ry, sin(t) * sin(a) * r)
			var c0 := col.darkened(0.15 * (1.0 - cos(t0)) * 0.5).lightened(0.1 * (1.0 + cos(t0)) * 0.5)
			_quad(st, p.call(t0, a0), p.call(t0, a1), p.call(t1, a1), p.call(t1, a0), c0, c0)


func _blob_flat(st: SurfaceTool, r: float) -> void:
	var seg := 14
	var c := Color(0.1, 0.11, 0.12, 1)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var r0 := r * (0.75 + 0.25 * sin(a0 * 3.0 + 1.0))
		var r1 := r * (0.75 + 0.25 * sin(a1 * 3.0 + 1.0))
		_tri(st, Vector3(0, 0.03, 0), Vector3(cos(a0) * r0, 0.03, sin(a0) * r0), Vector3(cos(a1) * r1 * 0.6, 0.03, sin(a1) * r1 * 0.6), c, c, c)
		_quad(st, Vector3(cos(a0) * r0 * 0.6, 0.03, sin(a0) * r0 * 0.6), Vector3(cos(a0) * r0, 0.03, sin(a0) * r0),
			Vector3(cos(a1) * r1, 0.03, sin(a1) * r1), Vector3(cos(a1) * r1 * 0.6, 0.03, sin(a1) * r1 * 0.6), c, c)
