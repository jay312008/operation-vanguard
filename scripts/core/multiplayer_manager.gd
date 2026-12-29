extends Node
## Cross-platform Co-op Multiplayer manager:
## - On Web (HTML5): uses PeerJS WebRTC DataChannels over the internet via Room Codes (e.g. VANGUARD-4829)
## - On Desktop: supports LAN / Direct IP via ENetMultiplayerPeer

signal status_changed(status_text: String, room_code: String, peer_count: int)
signal remote_shot_received(origin: Vector3, hit_pos: Vector3)

const SOLDIER_SCENE := preload("res://assets/characters/soldier/NPC_soldier.fbx")
const RIFLE_SCENE := preload("res://assets/weapons/rifle/Rifle_01.fbx")
const DEFAULT_PORT := 7777

var is_web: bool = false
var is_connected_mp: bool = false
var is_host: bool = false
var room_code: String = ""
var status_text: String = "OFFLINE"
var peer_count: int = 0

var _sync_timer: float = 0.0
var _status_timer: float = 0.0
var _remote_avatars: Dictionary = {}  # peer_id -> Node3D
var _enet_peer: ENetMultiplayerPeer = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	is_web = OS.has_feature("web")


func generate_room_code() -> String:
	return "VANGUARD-%04d" % (1000 + (randi() % 9000))


func host_room(custom_code: String = "") -> String:
	room_code = custom_code.strip_edges().to_upper() if not custom_code.strip_edges().is_empty() else generate_room_code()
	is_host = true
	if is_web:
		JavaScriptBridge.eval("window.VanguardNet && window.VanguardNet.host('%s')" % room_code)
		is_connected_mp = true
		status_text = "HOSTING: %s" % room_code
	else:
		_enet_peer = ENetMultiplayerPeer.new()
		var err := _enet_peer.create_server(DEFAULT_PORT, 4)
		if err == OK:
			multiplayer.multiplayer_peer = _enet_peer
			is_connected_mp = true
			status_text = "LAN HOST (PORT %d)" % DEFAULT_PORT
		else:
			status_text = "HOST FAILED (%d)" % err
	status_changed.emit(status_text, room_code, peer_count)
	return room_code


func join_room(code_or_ip: String) -> void:
	var target := code_or_ip.strip_edges().to_upper()
	if target.is_empty():
		return
	room_code = target
	is_host = false
	if is_web:
		JavaScriptBridge.eval("window.VanguardNet && window.VanguardNet.join('%s')" % target)
		is_connected_mp = true
		status_text = "CONNECTING TO %s..." % target
	else:
		_enet_peer = ENetMultiplayerPeer.new()
		var ip := code_or_ip.strip_edges()
		if not ip.contains(".") and ip != "localhost":
			ip = "127.0.0.1"
		var err := _enet_peer.create_client(ip, DEFAULT_PORT)
		if err == OK:
			multiplayer.multiplayer_peer = _enet_peer
			is_connected_mp = true
			status_text = "CONNECTING LAN %s..." % ip
		else:
			status_text = "JOIN FAILED (%d)" % err
	status_changed.emit(status_text, room_code, peer_count)


func disconnect_mp() -> void:
	is_connected_mp = false
	is_host = false
	peer_count = 0
	status_text = "OFFLINE"
	if is_web:
		JavaScriptBridge.eval("window.VanguardNet && window.VanguardNet.disconnect()")
	elif _enet_peer:
		_enet_peer.close()
		_enet_peer = null
		multiplayer.multiplayer_peer = null
	for pid in _remote_avatars.keys():
		var av := _remote_avatars[pid] as Node
		if is_instance_valid(av):
			av.queue_free()
	_remote_avatars.clear()
	status_changed.emit(status_text, "", 0)


func broadcast_mission_start(mission_index: int) -> void:
	if not is_connected_mp or not is_web:
		return
	_send_json({"t": "start", "m": mission_index})


func broadcast_shot(origin: Vector3, hit_pos: Vector3) -> void:
	if not is_connected_mp or not is_web:
		return
	_send_json({
		"t": "shot",
		"o": [snappedf(origin.x, 0.05), snappedf(origin.y, 0.05), snappedf(origin.z, 0.05)],
		"h": [snappedf(hit_pos.x, 0.05), snappedf(hit_pos.y, 0.05), snappedf(hit_pos.z, 0.05)],
	})


func _process(delta: float) -> void:
	if not is_connected_mp or not is_web:
		return

	_status_timer += delta
	if _status_timer >= 0.45:
		_status_timer = 0.0
		var st_raw = JavaScriptBridge.eval("window.VanguardNet ? window.VanguardNet.status() : ''")
		if st_raw is String and not st_raw.is_empty():
			var parsed = JSON.parse_string(st_raw)
			if parsed is Dictionary:
				var ns := str(parsed.get("status", status_text))
				var np := int(parsed.get("peers", 0))
				if ns != status_text or np != peer_count:
					status_text = ns
					peer_count = np
					status_changed.emit(status_text, room_code, peer_count)

	# Poll incoming P2P packets
	var raw_inbox = JavaScriptBridge.eval("window.VanguardNet ? window.VanguardNet.poll() : ''")
	if raw_inbox is String and not raw_inbox.is_empty():
		var arr = JSON.parse_string(raw_inbox)
		if arr is Array:
			for msg_str in arr:
				var msg = JSON.parse_string(str(msg_str))
				if msg is Dictionary:
					_handle_packet(msg)

	# Send local player state at 20 Hz during active mission
	if GameManager.is_mission_active:
		_sync_timer += delta
		if _sync_timer >= 0.05:
			_sync_timer = 0.0
			_send_local_player_state()


func _send_local_player_state() -> void:
	var ps := get_tree().get_nodes_in_group("player")
	if ps.is_empty():
		return
	var p := ps[0] as CharacterBody3D
	if not p:
		return
	var spd := Vector2(p.velocity.x, p.velocity.z).length()
	_send_json({
		"t": "state",
		"id": room_code if is_host else "ally",
		"p": [snappedf(p.global_position.x, 0.03), snappedf(p.global_position.y, 0.03), snappedf(p.global_position.z, 0.03)],
		"y": snappedf(p.rotation.y, 0.02),
		"s": snappedf(spd, 0.1),
	})


func _send_json(payload: Dictionary) -> void:
	if not is_web:
		return
	var txt := JSON.stringify(payload).replace("\\", "\\\\").replace("'", "\\'")
	JavaScriptBridge.eval("window.VanguardNet && window.VanguardNet.send('%s')" % txt)


func _handle_packet(msg: Dictionary) -> void:
	var t := str(msg.get("t", ""))
	match t:
		"start":
			var m_idx := int(msg.get("m", 0))
			GameManager.start_mission(m_idx)
		"state":
			var pid := str(msg.get("id", "ally"))
			var pos_arr: Array = msg.get("p", [0, 0, 0])
			if pos_arr.size() == 3:
				_update_remote_avatar(pid, Vector3(pos_arr[0], pos_arr[1], pos_arr[2]), float(msg.get("y", 0.0)), float(msg.get("s", 0.0)))
		"shot":
			var o: Array = msg.get("o", [0, 0, 0])
			var h: Array = msg.get("h", [0, 0, 0])
			if o.size() == 3 and h.size() == 3:
				var op := Vector3(o[0], o[1], o[2])
				var hp := Vector3(h[0], h[1], h[2])
				var root_scene := get_tree().current_scene
				if root_scene:
					BulletTracer.spawn(root_scene, op, hp, Color(0.35, 0.92, 1.0), 0.022)
					AudioManager.play_rifle_segment(op, false)
				remote_shot_received.emit(op, hp)
		"peer_close":
			var pid := str(msg.get("id", ""))
			if _remote_avatars.has(pid):
				var av := _remote_avatars[pid] as Node
				if is_instance_valid(av):
					av.queue_free()
				_remote_avatars.erase(pid)


func _update_remote_avatar(pid: String, pos: Vector3, yaw: float, speed: float) -> void:
	var root_scene := get_tree().current_scene
	if not root_scene or not GameManager.is_mission_active:
		return
	var av := _remote_avatars.get(pid) as Node3D
	if not av or not is_instance_valid(av):
		av = _create_ally_avatar()
		root_scene.add_child(av)
		_remote_avatars[pid] = av
	av.global_position = av.global_position.lerp(pos, 0.35) if av.global_position.distance_to(pos) < 8.0 else pos
	av.rotation.y = lerp_angle(av.rotation.y, yaw, 0.35)
	var ap := av.get_meta("ap", null) as AnimationPlayer
	if ap:
		var clip := "soldier_clips/run" if speed > 0.6 else "soldier_clips/idle"
		if ap.has_animation(clip) and ap.current_animation != clip:
			ap.play(clip, 0.12)


func _create_ally_avatar() -> Node3D:
	var holder := Node3D.new()
	holder.name = "SquadAlly"
	if SOLDIER_SCENE:
		var model := SOLDIER_SCENE.instantiate() as Node3D
		model.rotation_degrees.y = 180.0
		holder.add_child(model)
		# Friendly blue-steel tint so you immediately recognize your teammate
		_tint_friendly(model)
		var ap := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if ap:
			if EnemySoldier._cached_lib and not EnemySoldier._cached_lib.get_animation_list().is_empty():
				ap.add_animation_library("soldier_clips", EnemySoldier._cached_lib)
			holder.set_meta("ap", ap)
		var skel := model.get_node_or_null("Skeleton3D") as Skeleton3D
		if skel and RIFLE_SCENE:
			var ba := BoneAttachment3D.new()
			ba.bone_name = "mixamorig_RightHand"
			ba.use_external_skeleton = true
			ba.external_skeleton = ba.get_path_to(skel)
			var rifle := RIFLE_SCENE.instantiate() as Node3D
			rifle.transform = Transform3D(Basis(Vector3(0, 0.8, 0), Vector3(0.8, 0, 0), Vector3(0, 0, -0.8)), Vector3(-0.03, 0.02, 0))
			ba.add_child(rifle)
			holder.add_child(ba)
	# Friendly overhead marker
	var lbl := Label3D.new()
	lbl.text = "SQUAD ALLY"
	lbl.position = Vector3(0, 2.08, 0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(0.32, 0.92, 1.0)
	lbl.font_size = 36
	holder.add_child(lbl)
	return holder


func _tint_friendly(n: Node) -> void:
	if n is MeshInstance3D and n.name != "Eyes":
		var mi := n as MeshInstance3D
		var mat := mi.get_active_material(0)
		if mat is StandardMaterial3D:
			var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			dup.albedo_color = dup.albedo_color * Color(0.65, 0.88, 1.05)
			mi.set_surface_override_material(0, dup)
	for c in n.get_children():
		_tint_friendly(c)
