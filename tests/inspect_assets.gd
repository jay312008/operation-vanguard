extends SceneTree
## Headless asset rig, animation, forward-axis, and AABB inspector.

func _initialize() -> void:
	print("=== INSPECTING CHARACTER & WEAPON ASSETS ===")
	_inspect_scene("res://assets/characters/soldier/NPC_soldier.fbx", true)
	for clip in [
		"res://assets/characters/soldier/animations/rifle_aiming_idle.fbx",
		"res://assets/characters/soldier/animations/rifle_run.fbx",
		"res://assets/characters/soldier/animations/firing_rifle.fbx",
		"res://assets/characters/soldier/animations/hit_reaction.fbx",
		"res://assets/characters/soldier/animations/dying.fbx",
		"res://assets/characters/soldier/animations/dying_2.fbx",
	]:
		_inspect_anims_only(clip)

	_inspect_scene("res://assets/weapons/arms/FP_Arms.fbx", true)
	for clip in [
		"res://assets/weapons/arms/animations/rifle_01/FP_Arms_Rifle_01_BasePose.fbx",
		"res://assets/weapons/arms/animations/rifle_01/FP_Arms_Rifle_01_Fire.fbx",
		"res://assets/weapons/arms/animations/rifle_01/FP_Arms_Rifle_01_Reload.fbx",
		"res://assets/weapons/arms/animations/pistol_01/FP_Arms_Pistol_01_Fire.fbx",
	]:
		_inspect_anims_only(clip)

	_inspect_scene("res://assets/weapons/rifle/Rifle_01.fbx", false)
	_inspect_anims_only("res://assets/weapons/rifle/animations/Rifle_01_Fire.fbx")
	_inspect_anims_only("res://assets/weapons/rifle/animations/Rifle_01_Reload.fbx")
	_inspect_scene("res://assets/weapons/pistol/Pistol_01.fbx", false)
	_inspect_anims_only("res://assets/weapons/pistol/animations/Pistol_01_Fire.fbx")
	_inspect_scene("res://assets/weapons/shotgun/Shotgun_1.glb", false)

	print("=== INSPECTING KEY ENVIRONMENT GLBS ===")
	for env_path in [
		"res://assets/environment/models/Building1_Large.glb",
		"res://assets/environment/models/Building2_Small.glb",
		"res://assets/environment/models/Building3_Big.glb",
		"res://assets/environment/models/Building4.glb",
		"res://assets/environment/models/2Story_Balcony_Mat.glb",
		"res://assets/environment/models/3Story_Balcony_Mat.glb",
		"res://assets/environment/models/4Story_Mat.glb",
		"res://assets/environment/models/Tank.glb",
		"res://assets/environment/models/Tank2.glb",
		"res://assets/environment/models/WatchTower_SecondAge_Level2.glb",
		"res://assets/environment/models/Crate.glb",
		"res://assets/environment/models/Crate_Stack1.glb",
		"res://assets/environment/models/Barrel.glb",
		"res://assets/environment/models/PropaneTank.glb",
		"res://assets/environment/models/Radio.glb",
		"res://assets/environment/models/Bonfire.glb",
	]:
		_inspect_scene(env_path, false)

	quit(0)


func _inspect_scene(path: String, print_bones: bool) -> void:
	var ps := load(path) as PackedScene
	if not ps:
		print("[FAIL LOAD] ", path)
		return
	var root := ps.instantiate() as Node3D
	if not root:
		print("[NOT NODE3D] ", path)
		return
	print("\n--- ", path, " ---")
	_dump_tree(root, 0)
	var aabb_info := _compute_aabb(root, Transform3D.IDENTITY)
	if aabb_info["valid"]:
		var box: AABB = aabb_info["box"]
		print("  AABB pos=", box.position, " size=", box.size, " end=", box.end)
	else:
		print("  AABB: none")
	if print_bones:
		var skels: Array[Node] = []
		_find_type(root, "Skeleton3D", skels)
		for s in skels:
			var skel := s as Skeleton3D
			var names: Array[String] = []
			for i in range(skel.get_bone_count()):
				names.append(skel.get_bone_name(i))
			print("  Skeleton3D (", skel.get_path_to(root), ") bones=", skel.get_bone_count(), ": ", names)
	var aps: Array[Node] = []
	_find_type(root, "AnimationPlayer", aps)
	for a in aps:
		var ap := a as AnimationPlayer
		print("  AnimationPlayer anims=", ap.get_animation_list())
	root.free()


func _inspect_anims_only(path: String) -> void:
	var ps := load(path) as PackedScene
	if not ps:
		print("[FAIL ANIM LOAD] ", path)
		return
	var root := ps.instantiate()
	var aps: Array[Node] = []
	_find_type(root, "AnimationPlayer", aps)
	if aps.is_empty():
		print("[NO AP] ", path)
	else:
		var ap := aps[0] as AnimationPlayer
		var parts: Array[String] = []
		for n in ap.get_animation_list():
			var anim := ap.get_animation(n)
			parts.append("%s (%.2fs, %d tracks)" % [n, anim.length, anim.get_track_count()])
		print("[ANIM] ", path.get_file(), " -> ", ", ".join(parts))
	root.free()


func _dump_tree(n: Node, depth: int) -> void:
	if depth > 3:
		return
	var pad := "  ".repeat(depth + 1)
	var extra := ""
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		extra = " mesh=%s mats=%d" % [mi.mesh != null, mi.get_surface_override_material_count()]
	print(pad, n.name, " (", n.get_class(), ")", extra)
	for c in n.get_children():
		_dump_tree(c, depth + 1)


func _find_type(n: Node, cls: String, out: Array[Node]) -> void:
	if n.is_class(cls):
		out.append(n)
	for c in n.get_children():
		_find_type(c, cls, out)


func _compute_aabb(n: Node, parent_xf: Transform3D) -> Dictionary:
	var xf := parent_xf
	if n is Node3D:
		xf = parent_xf * (n as Node3D).transform
	var valid := false
	var box := AABB()
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var mb := xf * (n as MeshInstance3D).mesh.get_aabb()
		box = mb
		valid = true
	for c in n.get_children():
		var sub := _compute_aabb(c, xf)
		if sub["valid"]:
			if not valid:
				box = sub["box"]
				valid = true
			else:
				box = box.merge(sub["box"])
	return {"valid": valid, "box": box}
