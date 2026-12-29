extends Control
## Animated studio boot splash screen with tactical sound cues and smooth transition to Main Menu.

@onready var logo: TextureRect = %LogoRect
@onready var status_label: Label = %StatusLabel
@onready var progress_bar: ProgressBar = %BootBar
@onready var fade_rect: ColorRect = %FadeRect

const STEPS := [
	"INITIALIZING VANGUARD COMBAT SYSTEMS...",
	"SYNCING MIXAMO SQUAD RIGS & BALLISTICS...",
	"ESTABLISHING TACTICAL SAT-LINK...",
	"READY FOR DEPLOYMENT",
]

var _elapsed: float = 0.0
var _duration: float = 2.6
var _transitioning: bool = false
var _last_step: int = -1


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	fade_rect.color = Color(0.03, 0.04, 0.06, 1.0)
	logo.modulate.a = 0.0
	logo.scale = Vector2(0.84, 0.84)
	AudioManager.play_music("menu_theme", -6.0)
	AudioManager.play_ui("nvg_toggle", -5.0, 0.0)
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.set_parallel(true)
	tw.tween_property(fade_rect, "color:a", 0.0, 0.55)
	tw.tween_property(logo, "modulate:a", 1.0, 0.75)
	tw.tween_property(logo, "scale", Vector2.ONE, 0.95)


func _unhandled_input(event: InputEvent) -> void:
	if _transitioning:
		return
	if event is InputEventScreenTouch and event.pressed:
		_finish_splash()
	elif event is InputEventMouseButton and event.pressed:
		_finish_splash()
	elif event is InputEventKey and event.pressed:
		_finish_splash()


func _process(delta: float) -> void:
	if _transitioning:
		return
	_elapsed += delta
	var frac := clampf(_elapsed / _duration, 0.0, 1.0)
	progress_bar.value = frac * 100.0

	var step := mini(STEPS.size() - 1, int(frac * STEPS.size()))
	if step != _last_step:
		_last_step = step
		status_label.text = STEPS[step]
		if step == 2:
			AudioManager.play_ui("radio_squelch", -7.0, 0.03)

	if frac >= 1.0:
		_finish_splash()


func _finish_splash() -> void:
	if _transitioning:
		return
	_transitioning = true
	AudioManager.play_ui("ui_click", -3.0, 0.0)
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.35)
	tw.tween_callback(func() -> void:
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
	)
