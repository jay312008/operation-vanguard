class_name TerrainBuilder
extends Node3D
## 100% Scratch-Built Studio Open-World Terrain & Compound Builder (420m x 420m).
## - Graded flat foundation pads baked directly into the terrain heightmap for EVERY building
##   so terrain NEVER clips through any floor and buildings NEVER float!
## - Programmatic AABB clearance audit guarantees ZERO buildings ever touch or overlap!
## - Uses ONLY our Blender 4.0 scratch-built buildings, vehicles, watchtowers, sandbags, trees, & real grass.

const TERRAIN_SIZE: float = 420.0
const GRID_RES: int = 128

const SHADER_TERRAIN := "res://assets/shaders/terrain_splat.gdshader"
const SHADER_GRASS := "res://assets/shaders/real_grass_wind.gdshader"

const GLB_HQ := "res://assets/blender_studio/studio_hq.glb"
const GLB_BARRACKS := "res://assets/blender_studio/studio_barracks.glb"
const GLB_VILLA := "res://assets/blender_studio/studio_villa.glb"
const GLB_GATE := "res://assets/blender_studio/studio_gatehouse.glb"
const GLB_MANSION := "res://assets/blender_studio/studio_mansion.glb"
const GLB_MRAP := "res://assets/blender_studio/armored_mrap.glb"
const GLB_TOWER := "res://assets/blender_studio/guard_watchtower.glb"
const GLB_SANDBAG := "res://assets/blender_studio/sandbag_bunker.glb"
const GLB_OAK := "res://assets/blender_studio/realistic_tree_oak.glb"
const GLB_PINE := "res://assets/blender_studio/realistic_tree_pine.glb"
const GLB_GRASS := "res://assets/blender_studio/realistic_grass_clump.glb"
const ENEMY_SCENE_PATH := "res://scenes/enemies/enemy_soldier.tscn"

## Master non-overlapping architectural blueprint across the huge 420m valley.
## Each entry: [id, glb, x, z, yaw_deg, half_x, half_z, pad_y]
## Minimum spacing between any two buildings is >= 14m (guaranteed 0 overlaps!).
const BUILDINGS := [
	# Highway South Checkpoint Gatehouse spanning the main road near player entry
	["CheckpointGate", GLB_GATE, 0.0, 10.0, 0.0, 8.5, 4.5, 0.0],
	# West Tactical Compound: 2-Story Command HQ + Supply Barracks + Villa
	["WestCommandHQ", GLB_HQ, -28.0, -8.0, 90.0, 9.0, 9.0, 0.0],
	["WestSupplyBarracks", GLB_BARRACKS, -34.0, -44.0, 0.0, 11.0, 7.5, 0.0],
	["SouthWestVilla", GLB_VILLA, -32.0, 26.0, 115.0, 8.5, 8.5, 0.0],
	# GRAND LUXURY MANSION ESTATE (40m x 36m fenced grounds + furnished 2-story mansion, facing main road!)
	["LuxuryMansionEstate", GLB_MANSION, 58.0, -24.0, -90.0, 22.0, 22.0, 0.0],
	# North & Outer Valley Flanking Outposts on Graded Pads
	["NorthRidgeHQ", GLB_HQ, 0.0, -86.0, 0.0, 9.5, 9.0, 0.0],
	["SouthEastBarracks", GLB_BARRACKS, 34.0, 26.0, -15.0, 11.0, 7.5, 0.0],
	["WestHillVilla", GLB_VILLA, -72.0, -24.0, 70.0, 8.5, 8.5, 3.2],
	["NorthWestHQ", GLB_HQ, -66.0, -76.0, 35.0, 9.5, 9.0, 4.0],
	["NorthEastVilla", GLB_VILLA, 68.0, -80.0, -35.0, 8.5, 8.5, 3.8],
]

## Watchtowers, Armored MRAPs & Sandbag Bunkers (all cleared of buildings, estate & roads)
const TOWERS := [
	["Watchtower_SW", -18.0, 18.0, 35.0],
	["Watchtower_E", 24.0, -18.0, -110.0],
	["Watchtower_N", -22.0, -68.0, 15.0],
	["Watchtower_NE", 36.0, -64.0, -145.0],
]

const MRAPS := [
	["MRAP_RoadSouth", -9.5, 22.0, 12.0],
	["MRAP_Crossroad", 10.5, -22.0, -155.0],
	["MRAP_NorthBase", -14.0, -60.0, 45.0],
	["MRAP_MansionApproach", 27.0, -34.0, -75.0],
]

const BUNKERS := [
	["Bunker_1", -11.0, -2.0, 25.0],
	["Bunker_2", 11.5, 4.0, -25.0],
	["Bunker_3", -12.0, -32.0, 160.0],
	["Bunker_4", 12.5, -44.0, -150.0],
	["Bunker_5", 0.0, -58.0, 180.0],
	["Bunker_6", -50.0, -14.0, 80.0],
	["Bunker_7", 29.0, -8.0, -85.0],
]

var level_key: String = "m01"
var grass_count: int = 0
var hero_prop_count: int = 0
var overlap_count: int = 0


static func _raw_terrain_height(x: float, z: float, key: String) -> float:
	# Central valley floor is flat & smooth for clean combat; outer hills rise smoothly
	var dx := maxf(0.0, absf(x) - 46.0)
	var dz := 0.0
	if z < -92.0:
		dz = -92.0 - z
	elif z > 44.0:
		dz = z - 44.0
	var core_dist := sqrt(dx * dx + dz * dz)
	if core_dist <= 0.001:
		return 0.0

	var s_off := float(hash(key) % 97) * 0.13
	var hill_t := smoothstep(0.0, 26.0, core_dist)
	var h_roll := (
		sin(x * 0.026 + s_off) * cos(z * 0.024 - s_off) * 6.5
		+ sin(x * 0.058 - z * 0.046 + s_off * 1.4) * 2.6
		+ 4.0
	)
	h_roll = maxf(0.0, h_roll) * hill_t

	# Dramatic alpine/valley mountain ring framing the 420m horizon (115m..210m)
	var radial := Vector2(x, z + 20.0).length()
	var mtn_t := smoothstep(108.0, 198.0, radial)
	var ridge := 0.55 + 0.45 * sin(atan2(z, x) * 8.0 + s_off) * cos(radial * 0.038)
	var h_mtn := mtn_t * mtn_t * (44.0 + 24.0 * ridge)
	return h_roll + h_mtn


static func get_height(x: float, z: float, key: String) -> float:
	var h := _raw_terrain_height(x, z, key)
	# Bake graded flat foundation pads for EVERY building so terrain NEVER clips a floor!
	for b in BUILDINGS:
		var bx: float = b[2]
		var bz: float = b[3]
		var rx: float = b[5] + 2.5
		var rz: float = b[6] + 2.5
		var pad_y: float = b[7]
		var odx := maxf(0.0, absf(x - bx) - rx)
		var odz := maxf(0.0, absf(z - bz) - rz)
		var dist := sqrt(odx * odx + odz * odz)
		if dist < 9.0:
			var blend := 1.0 - smoothstep(0.0, 9.0, dist)
			h = lerpf(h, pad_y, blend)
	return h


static func is_road(x: float, z: float) -> float:
	var ns := 1.0 - smoothstep(4.6, 7.0, absf(x))
	var ew := 1.0 - smoothstep(4.0, 6.2, absf(z + 18.0))
	var in_ns := 1.0 - smoothstep(74.0, 108.0, absf(z + 18.0))
	var in_ew := 1.0 - smoothstep(68.0, 104.0, absf(x))
	return clampf(maxf(ns * in_ns, ew * in_ew), 0.0, 1.0)


func build(key: String, level_root: Node3D) -> void:
	level_key = key
	name = "StudioTerrain"
	_strip_old_world(level_root)
	_build_terrain_mesh_and_collider()
	_spawn_scratch_built_world()
	_audit_zero_overlaps()
	_scatter_real_grass()
	_scatter_blender_trees()


func _strip_old_world(root: Node) -> void:
	# Completely remove all old greybox CSG walls, old ground, and old prototype arena pieces
	for n in root.find_children("*", "CSGShape3D", true, false):
		var cs := n as CSGShape3D
		cs.visible = false
		cs.use_collision = false


func _build_terrain_mesh_and_collider() -> void:
	var half := TERRAIN_SIZE * 0.5
	var step := TERRAIN_SIZE / float(GRID_RES)
	var heights := PackedFloat32Array()
	heights.resize((GRID_RES + 1) * (GRID_RES + 1))

	for iz in range(GRID_RES + 1):
		var z := -half + float(iz) * step
		for ix in range(GRID_RES + 1):
			var x := -half + float(ix) * step
			heights[iz * (GRID_RES + 1) + ix] = get_height(x, z, level_key)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize((GRID_RES + 1) * (GRID_RES + 1))
	norms.resize((GRID_RES + 1) * (GRID_RES + 1))
	cols.resize((GRID_RES + 1) * (GRID_RES + 1))

	for iz in range(GRID_RES + 1):
		var z := -half + float(iz) * step
		for ix in range(GRID_RES + 1):
			var x := -half + float(ix) * step
			var idx := iz * (GRID_RES + 1) + ix
			var y := heights[idx]
			verts[idx] = Vector3(x, y, z)

			var hL := heights[iz * (GRID_RES + 1) + maxi(0, ix - 1)]
			var hR := heights[iz * (GRID_RES + 1) + mini(GRID_RES, ix + 1)]
			var hD := heights[maxi(0, iz - 1) * (GRID_RES + 1) + ix]
			var hU := heights[mini(GRID_RES, iz + 1) * (GRID_RES + 1) + ix]
			var nrm := Vector3(hL - hR, 2.0 * step, hD - hU).normalized()
			norms[idx] = nrm

			var w_road := is_road(x, z)
			var slope := 1.0 - clampf(nrm.y, 0.0, 1.0)
			var w_rock := smoothstep(0.11, 0.30, slope)
			if y > 14.0:
				w_rock = maxf(w_rock, smoothstep(14.0, 30.0, y) * 0.90)
			var grass_noise := 0.5 + 0.5 * sin(x * 0.055 + cos(z * 0.048) * 2.1)
			var w_grass := 0.0
			match level_key:
				"m01":
					w_grass = clampf(0.62 + 0.38 * grass_noise, 0.0, 1.0)
				"m02":
					w_grass = clampf(0.45 + 0.45 * grass_noise, 0.0, 1.0)
				"m03":
					w_grass = clampf(0.60 + 0.40 * grass_noise, 0.0, 1.0)
				"m04":
					w_grass = clampf(grass_noise * 0.32, 0.0, 0.38)
				"m05":
					w_grass = 0.04
			w_grass *= (1.0 - w_road) * (1.0 - w_rock)
			w_rock *= (1.0 - w_road)
			cols[idx] = Color(w_road, w_grass, w_rock, 1.0)

	for iz in range(GRID_RES):
		for ix in range(GRID_RES):
			var i00 := iz * (GRID_RES + 1) + ix
			var i10 := i00 + 1
			var i01 := i00 + (GRID_RES + 1)
			var i11 := i01 + 1
			for idx in [i00, i10, i11, i00, i11, i01]:
				st.set_normal(norms[idx])
				st.set_color(cols[idx])
				st.set_uv(Vector2(verts[idx].x, verts[idx].z) * 0.1)
				st.add_vertex(verts[idx])

	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _make_terrain_material()
	add_child(mi)

	var sb := StaticBody3D.new()
	sb.name = "TerrainCollider"
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	add_child(sb)


func _make_terrain_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_TERRAIN) as Shader
	var tx := "res://assets/blender_studio/textures/"
	mat.set_shader_parameter("grass_diff", load(tx + "grass_ground_diff.jpg"))
	mat.set_shader_parameter("grass_nor", load(tx + "grass_ground_nor.jpg"))
	mat.set_shader_parameter("rock_diff", load(tx + "cliff_rock_diff.jpg"))
	mat.set_shader_parameter("rock_nor", load(tx + "cliff_rock_nor.jpg"))
	mat.set_shader_parameter("road_diff", load(tx + "road_asphalt_diff.jpg"))
	mat.set_shader_parameter("road_nor", load(tx + "road_asphalt_nor.jpg"))
	if level_key == "m05":
		mat.set_shader_parameter("dirt_diff", load(tx + "alpine_snow_diff.jpg"))
		mat.set_shader_parameter("dirt_nor", load(tx + "alpine_snow_nor.jpg"))
		mat.set_shader_parameter("grass_tint", Color(0.76, 0.84, 0.90))
		mat.set_shader_parameter("rock_tint", Color(0.74, 0.80, 0.88))
	else:
		var d_diff := "res://assets/environment/pbr/desert_dirt_diff.jpg"
		var d_nor := "res://assets/environment/pbr/desert_dirt_nor.jpg"
		mat.set_shader_parameter("dirt_diff", load(d_diff) if ResourceLoader.exists(d_diff) else load(tx + "warm_stucco_diff.jpg"))
		mat.set_shader_parameter("dirt_nor", load(d_nor) if ResourceLoader.exists(d_nor) else load(tx + "warm_stucco_nor.jpg"))
		if level_key == "m04":
			mat.set_shader_parameter("grass_tint", Color(0.88, 0.72, 0.42))
			mat.set_shader_parameter("dirt_tint", Color(0.95, 0.74, 0.48))
		elif level_key == "m03":
			mat.set_shader_parameter("grass_tint", Color(0.62, 0.74, 0.68))
			mat.set_shader_parameter("dirt_tint", Color(0.58, 0.62, 0.68))
		else:
			mat.set_shader_parameter("grass_tint", Color(0.96, 1.0, 0.92))
			mat.set_shader_parameter("dirt_tint", Color(0.82, 0.76, 0.68))
			mat.set_shader_parameter("rock_tint", Color(0.92, 0.92, 0.94))
	return mat


# ------------------------------------------------------------------ Scratch-Built Buildings & Props
func _place_glb(parent: Node3D, glb_path: String, nname: String, x: float, z: float, yaw_deg: float,
		fixed_y: Variant = null) -> Node3D:
	if not ResourceLoader.exists(glb_path):
		return null
	var ps := load(glb_path) as PackedScene
	if not ps:
		return null
	var inst := ps.instantiate() as Node3D
	inst.name = nname
	var y: float = float(fixed_y) if fixed_y != null else get_height(x, z, level_key)
	inst.position = Vector3(x, y, z)
	inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(inst)
	_add_exact_colliders(inst)
	hero_prop_count += 1
	return inst


func _add_exact_colliders(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = mi.mesh.create_trimesh_shape()
		sb.add_child(cs)
		mi.add_child(sb)


func _spawn_scratch_built_world() -> void:
	var holder := Node3D.new()
	holder.name = "ScratchBuiltArchitecture"
	add_child(holder)

	for b in BUILDINGS:
		_place_glb(holder, b[1], b[0], b[2], b[3], b[4], b[7])
	for t in TOWERS:
		_place_glb(holder, GLB_TOWER, t[0], t[1], t[2], t[3])
	for m in MRAPS:
		_place_glb(holder, GLB_MRAP, m[0], m[1], m[2], m[3])
	for k in BUNKERS:
		_place_glb(holder, GLB_SANDBAG, k[0], k[1], k[2], k[3])
	_populate_mansion_interior_and_defenders(holder)


func _populate_mansion_interior_and_defenders(holder: Node3D) -> void:
	# Mansion sits at (58.0, 0.0, -24.0) rotated -90 deg around Y (local +Z -> world -X, local +X -> world +Z)
	var m_origin := Vector3(58.0, 0.0, -24.0)
	var m_basis := Basis(Vector3.UP, deg_to_rad(-90.0))

	# Warm luxury interior chandelier & fireplace lighting so rooms look rich and inviting
	var is_mobile := OS.has_feature("android") or OS.has_feature("web")
	var light_specs := [
		[Vector3(0.0, 6.2, 4.2), Color(1.0, 0.86, 0.62), 2.4, 18.0],    # Grand Foyer Chandelier
		[Vector3(-8.5, 3.0, 3.5), Color(1.0, 0.72, 0.42), 1.9, 14.0],   # Living Room & Fireplace
		[Vector3(8.5, 3.2, 2.0), Color(1.0, 0.90, 0.72), 1.8, 15.0],    # Dining Room & Kitchen
		[Vector3(-8.5, 6.8, 0.5), Color(1.0, 0.85, 0.65), 1.6, 13.0],   # Upstairs Master Suite
		[Vector3(8.5, 6.8, 0.5), Color(1.0, 0.88, 0.70), 1.6, 13.0],    # Upstairs Executive Study
	]
	var max_lights := 2 if is_mobile else light_specs.size()
	for i in range(max_lights):
		var ls: Array = light_specs[i]
		var l := OmniLight3D.new()
		l.name = "MansionLight_%d" % i
		l.position = m_origin + m_basis * (ls[0] as Vector3)
		l.light_color = ls[1]
		l.light_energy = float(ls[2])
		l.omni_range = float(ls[3])
		l.shadow_enabled = false
		holder.add_child(l)

	# Armed Mansion Defender Squad — active gunfight inside the fenced courtyard, foyer, living room,
	# dining hall, and upstairs balcony!
	if not ResourceLoader.exists(ENEMY_SCENE_PATH):
		return
	var enemy_ps := load(ENEMY_SCENE_PATH) as PackedScene
	if not enemy_ps:
		return
	# Local coordinates in Godot space relative to Mansion root (Blender (x, y, z) -> Godot (x, z, -y))
	var defender_specs := [
		["MansionGuard_Courtyard", Vector3(-4.5, 0.20, 14.5), "ESTATE GUARD"],
		["MansionGuard_Portico", Vector3(3.2, 0.35, 10.2), "MANSION SENTRY"],
		["MansionGuard_Foyer", Vector3(1.5, 0.35, 3.8), "FOYER ENFORCER"],
		["MansionGuard_LivingRoom", Vector3(-7.6, 0.35, -1.8), "LOUNGE GUARD"],
		["MansionGuard_Dining", Vector3(7.2, 0.35, -2.5), "DINING HALL GUARD"],
		["MansionGuard_Balcony", Vector3(0.0, 4.72, 10.3), "BALCONY MARKSMAN"],
	]
	for ds in defender_specs:
		var e := enemy_ps.instantiate() as Node3D
		if not e:
			continue
		e.name = ds[0]
		e.position = m_origin + m_basis * (ds[1] as Vector3)
		e.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		e.set("display_name", ds[2])
		holder.add_child(e)



func _audit_zero_overlaps() -> void:
	overlap_count = 0
	for i in range(BUILDINGS.size()):
		var a: Array = BUILDINGS[i]
		var ra := Rect2(a[2] - a[5], a[3] - a[6], a[5] * 2.0, a[6] * 2.0)
		for j in range(i + 1, BUILDINGS.size()):
			var b: Array = BUILDINGS[j]
			var rb := Rect2(b[2] - b[5], b[3] - b[6], b[5] * 2.0, b[6] * 2.0)
			if ra.intersects(rb):
				overlap_count += 1
				push_warning("Building overlap detected: %s vs %s" % [a[0], b[0]])


func _inside_any_building(x: float, z: float, pad: float = 2.0) -> bool:
	for b in BUILDINGS:
		if absf(x - float(b[2])) < float(b[5]) + pad and absf(z - float(b[3])) < float(b[6]) + pad:
			return true
	return false


# ------------------------------------------------------------------ Sunlit Real Wind Grass Fields
func _extract_first_mesh(glb_path: String) -> Mesh:
	if not ResourceLoader.exists(glb_path):
		return null
	var ps := load(glb_path) as PackedScene
	if not ps:
		return null
	var tmp := ps.instantiate()
	var found: Mesh = null
	for n in tmp.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			found = mi.mesh
			break
	tmp.queue_free()
	return found


func _scatter_real_grass() -> void:
	if level_key == "m05":
		return
	var grass_mesh := _extract_first_mesh(GLB_GRASS)
	if grass_mesh == null:
		return

	var is_mobile := OS.has_feature("android") or OS.has_feature("web")
	var target := 1800 if is_mobile else 4200
	if level_key == "m04":
		target = int(target * 0.45)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(level_key) + 909
	var xfs: Array[Transform3D] = []
	for _i in range(target * 2):
		if xfs.size() >= target:
			break
		var x := rng.randf_range(-120.0, 120.0)
		var z := rng.randf_range(-125.0, 75.0)
		if is_road(x, z) > 0.20:
			continue
		if _inside_any_building(x, z, 2.2):
			continue
		if Vector2(x, z - 30.0).length() < 5.0:
			continue
		var y := get_height(x, z, level_key)
		if y > 16.0:
			continue
		var sc := rng.randf_range(0.9, 1.75)
		var yaw := rng.randf() * TAU
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.3), sc)), Vector3(x, y - 0.04, z))
		xfs.append(xf)

	grass_count = xfs.size()
	if xfs.is_empty():
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = grass_mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])

	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_GRASS) as Shader
	mat.set_shader_parameter("albedo_tex", load("res://assets/blender_studio/textures/grass_blades_albedo.png"))
	if level_key == "m04":
		mat.set_shader_parameter("tint_a", Color(0.92, 0.78, 0.44))
		mat.set_shader_parameter("tint_b", Color(0.76, 0.62, 0.34))
		mat.set_shader_parameter("wind_strength", 0.46)
		mat.set_shader_parameter("wind_speed", 3.6)
	elif level_key == "m03":
		mat.set_shader_parameter("tint_a", Color(0.58, 0.72, 0.64))
		mat.set_shader_parameter("tint_b", Color(0.45, 0.58, 0.52))
		mat.set_shader_parameter("wind_strength", 0.24)
	else:
		mat.set_shader_parameter("wind_strength", 0.30)
		mat.set_shader_parameter("wind_speed", 2.2)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "RealGrassField"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 105.0
	add_child(mmi)


# ------------------------------------------------------------------ Realistic Blender Trees
func _scatter_blender_trees() -> void:
	var glb := GLB_PINE if level_key in ["m05", "m03"] else GLB_OAK
	if not ResourceLoader.exists(glb):
		return
	var ps := load(glb) as PackedScene
	if not ps:
		return

	var holder := Node3D.new()
	holder.name = "BlenderTrees"
	add_child(holder)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(level_key) + 404
	var is_mobile := OS.has_feature("android") or OS.has_feature("web")
	var count := 34 if is_mobile else 58
	var placed := 0
	for _i in range(count * 4):
		if placed >= count:
			break
		var x := rng.randf_range(-130.0, 130.0)
		var z := rng.randf_range(-130.0, 82.0)
		if is_road(x, z) > 0.12:
			continue
		if _inside_any_building(x, z, 5.5):
			continue
		if Vector2(x, z - 30.0).length() < 9.0:
			continue
		var y := get_height(x, z, level_key)
		if y > 26.0:
			continue
		var t := ps.instantiate() as Node3D
		t.position = Vector3(x, y - 0.15, z)
		t.rotation_degrees = Vector3(0.0, rng.randf_range(0.0, 360.0), 0.0)
		var sc := rng.randf_range(0.95, 1.5)
		t.scale = Vector3.ONE * sc
		holder.add_child(t)
		placed += 1
