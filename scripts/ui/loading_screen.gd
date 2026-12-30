extends Control
## AAA Tactical mission loading screen matching reference layout with live deployment percentage.

@onready var preview_rect: TextureRect = %PreviewRect
@onready var codename_label: Label = %CodenameLabel
@onready var sub_label: Label = %SubLabel
@onready var briefing_label: Label = %BriefingLabel
@onready var tip_label: Label = %TipLabel
@onready var load_bar: ProgressBar = %LoadBar
@onready var spinner: Label = %SpinnerLabel

const THUMBS := {
	"m01_daybreak": "res://assets/ui/thumb_daybreak.png",
	"m02_ironclad": "res://assets/ui/thumb_ironclad.png",
	"m03_blackout": "res://assets/ui/thumb_blackout.png",
}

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
	if mission:
		codename_label.text = str(mission.get("codename")).to_upper()
		sub_label.text = "| %s // DEPLOYMENT READY" % str(mission.get("location")).to_upper()
		var brief := str(mission.get("briefing")).replace("(N)", "").replace("[E]", "").replace("  ", " ")
		briefing_label.text = brief
		_target_scene = str(mission.get("scene_path"))
		var mid := str(mission.get("mission_id"))
		var tp: String = THUMBS.get(mid, "res://assets/ui/menu_bg.png")
		if ResourceLoader.exists(tp):
			preview_rect.texture = load(tp) as Texture2D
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
	spinner.text = "DEPLOYING SQUAD... %d%%" % pct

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
