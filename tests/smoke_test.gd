extends SceneTree
## Comprehensive automated headless smoke test for Operation Vanguard.

var _failures: Array[String] = []
var _checks_run: int = 0


func _initialize() -> void:
	print("=== OPERATION VANGUARD SMOKE TEST ===")
	# Wait 1 frame so autoloads are mounted
	await process_frame

	_check_autoloads()
	_check_rig_and_clips()
	await _check_scene_loads()
	await _check_player_weapons_and_combat()
	await _check_barrel_and_grenade()
	await _check_campaign_levels()

	print("=== RESULTS: %d checks, %d failures ===" % [_checks_run, _failures.size()])
	if not _failures.is_empty():
		for f in _failures:
			print("[FAIL] ", f)
		quit(1)
		return
	print("ALL SMOKE TESTS PASSED.")
	quit(0)


func _assert(cond: bool, label: String) -> void:
	_checks_run += 1
	if cond:
		print("[PASS] ", label)
	else:
		print("[FAIL] ", label)
		_failures.append(label)


func _check_autoloads() -> void:
	for name in ["CollisionLayers", "EventBus", "SettingsManager", "AudioManager", "GameManager", "MultiplayerManager"]:
		var node := root.get_node_or_null(name)
		_assert(node != null, "Autoload loaded: " + name)

	var gm := root.get_node_or_null("GameManager")
	if gm:
		_assert(gm.missions.size() == 5, "GameManager loaded 5 campaign missions")


func _check_rig_and_clips() -> void:
	var ps := load("res://assets/characters/soldier/NPC_soldier.fbx") as PackedScene
	_assert(ps != null, "NPC_soldier.fbx loaded")
	if not ps:
		return
	var inst := ps.instantiate()
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	_assert(skel != null, "NPC_soldier contains Skeleton3D")
	if skel:
		_assert(skel.find_bone("mixamorig_RightHand") >= 0, "Skeleton has mixamorig_RightHand")
		_assert(skel.find_bone("mixamorig_Head") >= 0, "Skeleton has mixamorig_Head")
		_assert(skel.find_bone("mixamorig_Hips") >= 0, "Skeleton has mixamorig_Hips")
	inst.free()

	for clip_name in ["rifle_aiming_idle", "rifle_run", "firing_rifle", "hit_reaction", "dying", "dying_2"]:
		var cps := load("res://assets/characters/soldier/animations/%s.fbx" % clip_name) as PackedScene
		var ok := false
		if cps:
			var ci := cps.instantiate()
			var ap := ci.get_node_or_null("AnimationPlayer") as AnimationPlayer
			if ap and not ap.get_animation_list().is_empty():
				var a := ap.get_animation(ap.get_animation_list()[0])
				ok = a != null and a.length > 0.05
			ci.free()
		_assert(ok, "Mixamo clip loads with length > 0: " + clip_name)


func _check_scene_loads() -> void:
	for path in [
		"res://scenes/ui/splash_screen.tscn",
		"res://scenes/ui/loading_screen.tscn",
		"res://scenes/ui/main_menu.tscn",
		"res://scenes/ui/hud.tscn",
		"res://scenes/ui/pause_menu.tscn",
		"res://scenes/ui/mission_end_screen.tscn",
		"res://scenes/player/player.tscn",
		"res://scenes/enemies/enemy_soldier.tscn",
		"res://scenes/combat/frag_grenade.tscn",
		"res://scenes/combat/explosive_barrel.tscn",
		"res://scenes/combat/ammo_pickup.tscn",
	]:
		var ps := load(path) as PackedScene
		var ok := false
		if ps:
			var inst := ps.instantiate()
			ok = inst != null
			if inst:
				inst.free()
		_assert(ok, "Scene loads & instantiates: " + path.get_file())


func _check_player_weapons_and_combat() -> void:
	var host := Node3D.new()
	root.add_child(host)

	var p_scene := load("res://scenes/player/player.tscn") as PackedScene
	var player := p_scene.instantiate() as Node3D
	host.add_child(player)

	var e_scene := load("res://scenes/enemies/enemy_soldier.tscn") as PackedScene
	var enemy := e_scene.instantiate() as Node3D
	enemy.set("archetype", 0)
	host.add_child(enemy)
	enemy.global_position = Vector3(0.0, 0.0, -8.0)

	await process_frame

	# Check Mixamo library loaded onto enemy
	var ap := enemy.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_assert(ap != null and ap.has_animation_library("soldier_clips"), "EnemySoldier loaded 'soldier_clips' AnimationLibrary")
	if ap and ap.has_animation_library("soldier_clips"):
		var lib := ap.get_animation_library("soldier_clips")
		_assert(lib.get_animation_list().size() == 6, "EnemySoldier has all 6 Mixamo clips in library")

	# Check headshot multiplier > bodyshot
	var head_hb := enemy.find_child("HeadHitbox", true, false) as Area3D
	var body_hb := enemy.find_child("BodyHitbox", true, false) as Area3D
	_assert(head_hb != null and body_hb != null, "EnemySoldier has HeadHitbox & BodyHitbox")
	if head_hb and body_hb:
		var b_res: Dictionary = body_hb.call("apply_hit", 20.0, enemy.global_position, Vector3.UP)
		var h_res: Dictionary = head_hb.call("apply_hit", 20.0, enemy.global_position + Vector3.UP * 1.5, Vector3.UP)
		_assert(float(h_res.get("damage", 0.0)) > float(b_res.get("damage", 0.0)) * 2.0, "Headshot damage multiplier (>2x) exceeds bodyshot")
		head_hb.call("apply_hit", 100.0, enemy.global_position + Vector3.UP * 1.5, Vector3.UP)
		_assert(not bool(enemy.call("is_alive")), "EnemySoldier dies cleanly on lethal damage")

	# Check all 3 weapons equip, fire, decrement ammo, and reload
	var wc := player.find_child("WeaponController", true, false)
	_assert(wc != null, "Player has WeaponController")
	if wc:
		_assert(wc.weapons.size() == 5, "WeaponController loaded 5 weapons (M4A1, M9, M870, M24 Sniper, Combat Knife)")
		for i in range(3):
			wc.call("equip_slot", i, true)
			var wid: String = wc.current_weapon.weapon_id
			var model: Node = wc._active_model
			_assert(model != null, "Weapon slot %d (%s) has instantiated 3D model" % [i, wid])
			var before_mag := int(wc.call("get_ammo_state", wid)["mag"])
			var fired := bool(wc.call("try_fire"))
			var after_mag := int(wc.call("get_ammo_state", wid)["mag"])
			_assert(fired and after_mag == before_mag - 1, "Weapon %s fires & decrements ammo (%d->%d)" % [wid, before_mag, after_mag])
			wc._fire_timer = 0.0
			wc.call("start_reload")
			_assert(bool(wc.is_reloading), "Weapon %s starts reload" % wid)
			wc.call("_finish_reload")
			var rel_mag := int(wc.call("get_ammo_state", wid)["mag"])
			_assert(rel_mag == before_mag, "Weapon %s reload restores full magazine (%d)" % [wid, rel_mag])

	# Verify NVG toggle
	player.call("toggle_nvg")
	_assert(bool(player.nvg_enabled), "Player NVG toggles ON")
	player.call("toggle_nvg")
	_assert(not bool(player.nvg_enabled), "Player NVG toggles OFF")

	host.queue_free()
	await process_frame


func _check_barrel_and_grenade() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var bs := load("res://scenes/combat/explosive_barrel.tscn") as PackedScene
	var barrel := bs.instantiate() as Node3D
	host.add_child(barrel)
	await process_frame
	barrel.call("take_damage", 100.0)
	_assert(bool(barrel._exploded), "ExplosiveBarrel triggers explosion on lethal damage")

	var gs := load("res://scenes/combat/frag_grenade.tscn") as PackedScene
	var gren := gs.instantiate() as RigidBody3D
	host.add_child(gren)
	await process_frame
	gren.call("explode")
	_assert(bool(gren._exploded), "FragGrenade detonates cleanly")
	host.queue_free()
	await process_frame


func _check_campaign_levels() -> void:
	var level_specs := [
		{"path": "res://scenes/levels/mission_01_daybreak.tscn", "min_enemies": 5, "min_objs": 2},
		{"path": "res://scenes/levels/mission_02_ironclad.tscn", "min_enemies": 8, "min_objs": 3},
		{"path": "res://scenes/levels/mission_03_blackout.tscn", "min_enemies": 10, "min_objs": 3},
	]
	for spec in level_specs:
		var ps := load(spec["path"]) as PackedScene
		_assert(ps != null, "Campaign level loads: " + spec["path"].get_file())
		if not ps:
			continue
		var lvl := ps.instantiate()
		root.add_child(lvl)
		await process_frame
		await process_frame
		var cols := int(lvl.get_meta("world_prop_colliders", 0))
		var enemies := get_nodes_in_group("enemies").size()
		var objs := get_nodes_in_group("objectives").size()
		_assert(cols >= 8, "%s generated %d WorldProps static cover colliders" % [spec["path"].get_file(), cols])
		_assert(enemies >= int(spec["min_enemies"]), "%s has %d enemies (>= %d)" % [spec["path"].get_file(), enemies, int(spec["min_enemies"])])
		_assert(objs >= int(spec["min_objs"]), "%s has %d objectives (>= %d)" % [spec["path"].get_file(), objs, int(spec["min_objs"])])
		lvl.queue_free()
		await process_frame
