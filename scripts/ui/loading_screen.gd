extends Control
## Tactical mission loading screen with mission preview art, spinning reticle, and threaded loading.

@onready var preview_rect: TextureRect = %PreviewRect
@onready var codename_label: Label = %CodenameLabel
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
	"TIP: Press [F] anytime to switch between 3rd-Person Over-the-Shoulder and 1st-Person view.",
	"TIP: Sprint [SHIFT] + Crouch [C] performs a fast tactical slide behind cover.",
	"TIP: Press [SPACE] near waist-high cover or crates to vault and climb onto higher ground.",
	"TIP: Aim for the head for 2.5x critical headshot damage and instant eliminations.",
	"TIP: Shoot red propane barrels or press [G] to toss Frag Grenades into enemy squads.",
	"TIP: Press [N] during Night Ops to activate Night Vision Goggles.",
]

var _target_scene: String = ""
var _min_display: float = 1.05
var _elapsed: float = 0.0
var _progress: Array = []
var _switched: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	var mission := GameManager.get_current_mission()
	if mission:
		codename_label.text = "%s  //  %s" % [str(mission.get("codename")), str(mission.get("location"))]
		briefing_label.text = str(mission.get("briefing"))
		_target_scene = str(mission.get("scene_path"))
		var mid := str(mission.get("mission_id"))
		var tp: String = THUMBS.get(mid, "res://assets/ui/menu_bg.png")
		if ResourceLoader.exists(tp):
			preview_rect.texture = load(tp) as Texture2D
	tip_label.text = TIPS[randi() % TIPS.size()]
	AudioManager.play_ui("radio_squelch", -5.0, 0.03)
	if not _target_scene.is_empty():
		ResourceLoader.load_threaded_request(_target_scene)


func _process(delta: float) -> void:
	if _switched or _target_scene.is_empty():
		return
	_elapsed += delta
	spinner.rotation += delta * 4.5
	var status := ResourceLoader.load_threaded_get_status(_target_scene, _progress)
	var raw_p := float(_progress[0]) if not _progress.is_empty() else 0.0
	var smooth_p := minf(raw_p, clampf(_elapsed / _min_display, 0.0, 1.0))
	load_bar.value = smooth_p * 100.0

	if status == ResourceLoader.THREAD_LOAD_LOADED and _elapsed >= _min_display:
		_switched = true
		var packed := ResourceLoader.load_threaded_get(_target_scene) as PackedScene
		if packed:
			get_tree().change_scene_to_packed(packed)
		else:
			get_tree().change_scene_to_file(_target_scene)
	elif status == ResourceLoader.THREAD_LOAD_FAILED:
		_switched = true
		get_tree().change_scene_to_file(_target_scene)
