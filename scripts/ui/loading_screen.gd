extends Control
## AAA Tactical mission loading screen matching reference layout with live deployment percentage.

var preview_rect: TextureRect
var codename_label: Label
var sub_label: Label
var briefing_label: Label
var tip_label: Label
var load_bar: ProgressBar
var spinner: Label


func _build_ui(mission: Resource) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mid := str(mission.get("mission_id")) if mission else "m01_daybreak"
	var m: Dictionary = UIKit.meta(mid)
	preview_rect = UIKit.cover_rect(UIKit.bg_texture(mid))
	add_child(preview_rect)
	var sl := UIKit.scrim_left(0.88)
	sl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sl.anchor_right = 0.55
	add_child(sl)
	var sb := UIKit.scrim_bottom(0.92)
	sb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sb.anchor_top = 0.72
	add_child(sb)

	var head := HBoxContainer.new()
	head.position = Vector2(40, 24)
	head.add_theme_constant_override("separation", 12)
	add_child(head)
	head.add_child(UIKit.chevron_logo(54))
	var ht := VBoxContainer.new()
	ht.add_theme_constant_override("separation", 0)
	head.add_child(ht)
	ht.add_child(UIKit.label("OPERATION VANGUARD", 18, Color.WHITE))
	ht.add_child(UIKit.label("// DEPLOYING", 16, UIKit.AMBER))

	var mid_col := VBoxContainer.new()
	mid_col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mid_col.anchor_left = 0.0
	mid_col.anchor_right = 0.55
	mid_col.anchor_top = 0.2
	mid_col.anchor_bottom = 0.8
	mid_col.offset_left = 44
	mid_col.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_col.add_theme_constant_override("separation", 8)
	add_child(mid_col)
	sub_label = UIKit.label("", 16, UIKit.AMBER)
	mid_col.add_child(sub_label)
	codename_label = UIKit.label("", 56, Color.WHITE, true)
	mid_col.add_child(codename_label)
	briefing_label = UIKit.label("", 16, UIKit.TEXT)
	briefing_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing_label.custom_minimum_size = Vector2(460, 0)
	mid_col.add_child(briefing_label)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	mid_col.add_child(sp)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.flat(Color(0.04, 0.05, 0.07, 0.72), Color(1, 1, 1, 0.08), 1, 14))
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mid_col.add_child(card)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 6)
	card.add_child(ov)
	for o in m.get("objectives", []):
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 12)
		var sq := ColorRect.new()
		sq.color = UIKit.AMBER
		sq.custom_minimum_size = Vector2(8, 8)
		sq.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(sq)
		var ol := UIKit.label(str(o), 15, UIKit.TEXT)
		ol.custom_minimum_size = Vector2(340, 0)
		r.add_child(ol)
		ov.add_child(r)

	# bottom bar
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 40
	bottom.offset_right = -40
	bottom.offset_top = -64
	bottom.offset_bottom = -14
	bottom.add_theme_constant_override("separation", 6)
	add_child(bottom)
	var line := HBoxContainer.new()
	bottom.add_child(line)
	tip_label = UIKit.label("", 14, UIKit.TEXT_DIM)
	tip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_label.clip_text = true
	line.add_child(tip_label)
	spinner = UIKit.label("LOADING... 0%", 16, UIKit.AMBER_HI)
	line.add_child(spinner)
	load_bar = ProgressBar.new()
	load_bar.show_percentage = false
	load_bar.custom_minimum_size = Vector2(0, 5)
	load_bar.max_value = 100.0
	var bgs := StyleBoxFlat.new()
	bgs.bg_color = Color(1, 1, 1, 0.12)
	var fgs := StyleBoxFlat.new()
	fgs.bg_color = UIKit.AMBER
	load_bar.add_theme_stylebox_override("background", bgs)
	load_bar.add_theme_stylebox_override("fill", fgs)
	bottom.add_child(load_bar)


const TIPS := [
	"TIP: Tap the Camera icon anytime to switch between 1st-Person and 3rd-Person view.",
	"TIP: Sprint and tap Crouch to perform a fast tactical slide behind cover.",
	"TIP: Aim for the head for 2.5x critical headshot damage and instant eliminations.",
	"TIP: Auto-Fire engages automatically on enemy lock, or hold FIRE for manual bursts.",
	"TIP: Call MEDIC when downed — Sgt. Ghost will lay down cover fire and revive you.",
	"TIP: Toggle Night Vision Goggles during Night Ops for clear dark-zone visibility.",
]

var _target_scene: String = ""
var _min_display: float = 1.15
var _elapsed: float = 0.0
var _progress: Array = []
var _switched: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	var mission := GameManager.get_current_mission()
	_build_ui(mission)
	if mission:
		var meta: Dictionary = UIKit.meta(str(mission.get("mission_id")))
		var idx := GameManager.current_mission_index + 1
		sub_label.text = "MISSION %02d // %s" % [idx, str(meta["tag"])]
		codename_label.text = str(mission.get("codename")).to_upper()
		briefing_label.text = str(meta["desc"]).replace("\n", " ")
		_target_scene = str(mission.get("scene_path"))
	tip_label.text = TIPS[randi() % TIPS.size()]
	AudioManager.play_ui("radio_squelch", -5.0, 0.03)
	if not _target_scene.is_empty():
		var err := ResourceLoader.load_threaded_request(_target_scene)
		if err != OK:
			_switched = true
			get_tree().call_deferred("change_scene_to_file", _target_scene)


func _process(delta: float) -> void:
	if _switched or _target_scene.is_empty():
		return
	_elapsed += delta
	var status := ResourceLoader.load_threaded_get_status(_target_scene, _progress)
	var raw_p := float(_progress[0]) if not _progress.is_empty() else 0.0
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		raw_p = 1.0
	var smooth_p := minf(raw_p, clampf(_elapsed / _min_display, 0.0, 1.0))
	var pct := int(round(smooth_p * 100.0))
	load_bar.value = smooth_p * 100.0
	spinner.text = "LOADING... %d%%" % pct

	if status == ResourceLoader.THREAD_LOAD_LOADED and _elapsed >= _min_display:
		_switched = true
		var packed := ResourceLoader.load_threaded_get(_target_scene) as PackedScene
		if packed:
			var err := get_tree().change_scene_to_packed(packed)
			if err != OK:
				get_tree().change_scene_to_file(_target_scene)
		else:
			get_tree().change_scene_to_file(_target_scene)
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_switched = true
		get_tree().change_scene_to_file(_target_scene)
	elif _elapsed >= _min_display + 4.0:
		_switched = true
		get_tree().change_scene_to_file(_target_scene)
