class_name SniperScopeOverlay
extends Control
## Full-screen circular Sniper Scope lens mask with mil-dot crosshairs & rangefinder ticks.

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	visibility_changed.connect(func() -> void:
		if visible:
			size = get_viewport_rect().size
			queue_redraw()
	)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var w := vp.x
	var h := vp.y
	if w <= 1.0 or h <= 1.0:
		return
	var c := Vector2(w * 0.5, h * 0.5)
	var r := minf(w, h) * 0.42
	var mask_col := Color(0.01, 0.015, 0.02, 0.98)

	# Build a solid outer matte mask with a clean circular lens cutout using radial quads
	var segs := 64
	var outer_r := maxf(w, h) * 1.15
	for i in range(segs):
		var a0 := (float(i) / float(segs)) * TAU
		var a1 := (float(i + 1) / float(segs)) * TAU
		var p0 := c + Vector2(cos(a0), sin(a0)) * r
		var p1 := c + Vector2(cos(a1), sin(a1)) * r
		var p2 := c + Vector2(cos(a1), sin(a1)) * outer_r
		var p3 := c + Vector2(cos(a0), sin(a0)) * outer_r
		draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), mask_col)

	# Subtle green-tinted tactical glass ring around scope opening
	draw_arc(c, r, 0.0, TAU, 72, Color(0.08, 0.12, 0.14, 1.0), 8.0, true)
	draw_arc(c, r - 4.0, 0.0, TAU, 72, Color(0.45, 0.85, 0.65, 0.35), 1.8, true)

	# Precision mil-dot crosshairs inside the lens hole
	var hair_col := Color(0.05, 0.06, 0.07, 0.92)
	var thick_col := Color(0.04, 0.04, 0.05, 0.98)
	draw_line(Vector2(c.x - r, c.y), Vector2(c.x + r, c.y), hair_col, 1.4, true)
	draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y + r), hair_col, 1.4, true)
	# Heavy outer duplex stadia bars
	draw_line(Vector2(c.x - r, c.y), Vector2(c.x - r * 0.45, c.y), thick_col, 4.0, true)
	draw_line(Vector2(c.x + r * 0.45, c.y), Vector2(c.x + r, c.y), thick_col, 4.0, true)
	draw_line(Vector2(c.x, c.y + r * 0.45), Vector2(c.x, c.y + r), thick_col, 4.0, true)

	# Mil-dot range ticks along horizontal & vertical axes
	for k in range(1, 5):
		var d := r * 0.11 * float(k)
		draw_line(Vector2(c.x - d, c.y - 5.0), Vector2(c.x - d, c.y + 5.0), hair_col, 1.5, true)
		draw_line(Vector2(c.x + d, c.y - 5.0), Vector2(c.x + d, c.y + 5.0), hair_col, 1.5, true)
		draw_line(Vector2(c.x - 5.0, c.y + d), Vector2(c.x + 5.0, c.y + d), hair_col, 1.5, true)
		draw_line(Vector2(c.x - 5.0, c.y - d), Vector2(c.x + 5.0, c.y - d), hair_col, 1.5, true)

	# Glowing red/amber center aiming dot
	draw_circle(c, 3.0, Color(1.0, 0.22, 0.16, 0.95))
	draw_arc(c, 5.5, 0.0, TAU, 24, Color(1.0, 0.72, 0.22, 0.55), 1.2, true)
