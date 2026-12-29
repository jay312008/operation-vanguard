class_name VirtualJoystick
extends Control
## Frosted-glass circular analog virtual joystick matching the CoD mobile reference HUD.

signal axis_changed(vec: Vector2)

var _active_index: int = -1
var _knob_offset: Vector2 = Vector2.ZERO
var _max_radius: float = 52.0


func _ready() -> void:
	custom_minimum_size = Vector2(152, 152)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _active_index == -1:
			_active_index = st.index
			_update_knob(st.position)
			accept_event()
		elif not st.pressed and st.index == _active_index:
			_reset_knob()
			accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _active_index:
			_update_knob(sd.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_active_index = 99
				_update_knob(mb.position)
				accept_event()
			elif _active_index == 99:
				_reset_knob()
				accept_event()
	elif event is InputEventMouseMotion and _active_index == 99:
		_update_knob((event as InputEventMouseMotion).position)
		accept_event()


func _update_knob(local_pos: Vector2) -> void:
	var center := size * 0.5
	var delta := local_pos - center
	if delta.length() > _max_radius:
		delta = delta.normalized() * _max_radius
	_knob_offset = delta
	axis_changed.emit(_knob_offset / _max_radius)
	queue_redraw()


func _reset_knob() -> void:
	_active_index = -1
	_knob_offset = Vector2.ZERO
	axis_changed.emit(Vector2.ZERO)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.46
	# Outer frosted glass circle + glowing cyan-white ring
	draw_circle(c, r, Color(0.08, 0.14, 0.18, 0.42))
	draw_arc(c, r, 0.0, TAU, 48, Color(0.78, 0.92, 0.98, 0.72), 2.2, true)
	draw_arc(c, r * 0.62, 0.0, TAU, 36, Color(0.75, 0.90, 0.96, 0.22), 1.0, true)

	# Directional notches
	var tick_col := Color(0.85, 0.95, 1.0, 0.65)
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_circle(c + dir * (r - 10.0), 2.5, tick_col)

	# Glowing analog thumb knob
	var kc := c + _knob_offset
	draw_circle(kc, 24.0, Color(0.68, 0.88, 0.96, 0.38 if _active_index == -1 else 0.62))
	draw_arc(kc, 24.0, 0.0, TAU, 32, Color(0.92, 0.98, 1.0, 0.88), 2.2, true)
