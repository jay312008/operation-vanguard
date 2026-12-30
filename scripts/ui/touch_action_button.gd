class_name TouchActionButton
extends Control
## True multi-touch circular gameplay button (zero mouse-emulation focus stealing).
## Tracks its own touch_index so players can move, aim, look, and fire simultaneously.

signal state_changed(is_active: bool)
signal drag_look(relative: Vector2)

var icon_texture: Texture2D = null
var label_text: String = ""
var base_color: Color = Color(0.08, 0.15, 0.20, 0.76)
var active_color: Color = Color(0.92, 0.66, 0.18, 0.84)
var border_color: Color = Color(0.75, 0.92, 0.98, 0.86)
var is_toggle: bool = false
var allow_drag_look: bool = false

var _touch_idx: int = -1
var _pressed: bool = false
var _toggled_on: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func set_toggled(val: bool) -> void:
	if _toggled_on != val:
		_toggled_on = val
		queue_redraw()


func is_toggled() -> bool:
	return _toggled_on


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _touch_idx == -1:
			_touch_idx = st.index
			_pressed = true
			if is_toggle:
				_toggled_on = not _toggled_on
				state_changed.emit(_toggled_on)
			else:
				state_changed.emit(true)
			queue_redraw()
			accept_event()
		elif not st.pressed and st.index == _touch_idx:
			_touch_idx = -1
			_pressed = false
			if not is_toggle:
				state_changed.emit(false)
			queue_redraw()
			accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _touch_idx:
			if allow_drag_look:
				drag_look.emit(sd.relative)
			accept_event()
	elif event is InputEventMouseButton and not DisplayServer.is_touchscreen_available():
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressed = true
				if is_toggle:
					_toggled_on = not _toggled_on
					state_changed.emit(_toggled_on)
				else:
					state_changed.emit(true)
				queue_redraw()
				accept_event()
			elif _pressed:
				_pressed = false
				if not is_toggle:
					state_changed.emit(false)
				queue_redraw()
				accept_event()
	elif event is InputEventMouseMotion and _pressed and allow_drag_look and not DisplayServer.is_touchscreen_available():
		drag_look.emit((event as InputEventMouseMotion).relative)
		accept_event()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.48
	var lit := _pressed or (is_toggle and _toggled_on)
	var fill := active_color if lit else base_color
	var ring := Color(1.0, 0.92, 0.62, 1.0) if lit else border_color

	draw_circle(c, r, fill)
	draw_arc(c, r, 0.0, TAU, 40, ring, 2.6 if lit else 2.0, true)

	if icon_texture:
		var pad := r * 0.42
		var icon_sz := Vector2(r * 2.0 - pad * 2.0, r * 2.0 - pad * 2.0)
		var rect := Rect2(c - icon_sz * 0.5, icon_sz)
		draw_texture_rect(icon_texture, rect, false, Color(1, 1, 1, 0.96))
	elif not label_text.is_empty():
		var font := ThemeDB.fallback_font
		if font:
			var fs := 12
			var tw := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
			draw_string(font, Vector2(c.x - tw * 0.5, c.y + 4.0), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
