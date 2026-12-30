class_name UIKit
extends RefCounted
## Shared styling + per-mission presentation data for the AAA tactical UI.

const AMBER := Color(0.96, 0.72, 0.20)
const AMBER_HI := Color(1.0, 0.86, 0.45)
const GUNMETAL := Color(0.07, 0.08, 0.10)
const TEXT := Color(0.90, 0.92, 0.94)
const TEXT_DIM := Color(0.62, 0.66, 0.70)

const MENU_BG := "res://assets/ui/bg/bg_menu.jpg"

const META := {
	"m01_daybreak": {
		"bg": "res://assets/ui/bg/bg_m01.jpg", "tag": "DAYLIGHT", "short": "OP DAYBREAK",
		"desc": "Urban outpost. Neutralize the outer plaza patrol, destroy the comms relay,\nand reach the extraction flare.",
		"objectives": ["CLEAR CHECKPOINT PATROL", "DESTROY COMMS RELAY", "HOLD NORTH ALLEY", "REACH EXTRACTION FLARE"],
	},
	"m02_ironclad": {
		"bg": "res://assets/ui/bg/bg_m02.jpg", "tag": "DUSK", "short": "OP IRONCLAD",
		"desc": "Cargo depot at sunset. Break the dockside defence, secure the manifest crate,\nand fight out through the container yard.",
		"objectives": ["BREACH DOCK GATE", "SECURE MANIFEST CRATE", "CLEAR CONTAINER YARD", "REACH EXTRACTION"],
	},
	"m03_blackout": {
		"bg": "res://assets/ui/bg/bg_m03.jpg", "tag": "NIGHT OPS", "short": "OP BLACKOUT",
		"desc": "Moonlit citadel under searchlights. Kill the generators, stay out of the beams,\nand take the command post.",
		"objectives": ["AVOID SEARCHLIGHTS", "KILL THE GENERATORS", "TAKE COMMAND POST", "REACH EXTRACTION"],
	},
	"m04_sandstorm": {
		"bg": "res://assets/ui/bg/bg_m04.jpg", "tag": "AMBER DUSK", "short": "OP SANDSTORM",
		"desc": "Desert compound in a rolling storm. Visibility is near zero. Destroy the radio masts\nand eliminate the garrison.",
		"objectives": ["ENTER THE COMPOUND", "DESTROY RADIO MASTS", "ELIMINATE GARRISON", "REACH EXTRACTION"],
	},
	"m05_frostbite": {
		"bg": "res://assets/ui/bg/bg_m05.jpg", "tag": "ALPINE STORM", "short": "OP FROSTBITE",
		"desc": "Arctic refinery in a blizzard. Cut the pipeline valves, clear the tank farm,\nand call in the evac.",
		"objectives": ["CLEAR TANK FARM", "CUT PIPELINE VALVES", "SECURE REFINERY", "REACH EVAC"],
	},
}


static func meta(mission_id: String) -> Dictionary:
	return META.get(mission_id, META["m01_daybreak"])


static func bg_texture(mission_id: String) -> Texture2D:
	var p: String = str(meta(mission_id).get("bg", MENU_BG))
	return load(p) as Texture2D


static func flat(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, pad: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s


static func scrim_left(alpha: float = 0.85) -> TextureRect:
	## Horizontal dark -> transparent gradient (left side scrim).
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.02, 0.03, 0.04, alpha), Color(0.02, 0.03, 0.04, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0.5)
	gt.fill_to = Vector2(1, 0.5)
	gt.width = 256
	gt.height = 8
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func scrim_bottom(alpha: float = 0.9) -> TextureRect:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.02, 0.03, 0.04, 0.0), Color(0.02, 0.03, 0.04, alpha)])
	g.offsets = PackedFloat32Array([0.0, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.5, 0)
	gt.fill_to = Vector2(0.5, 1)
	gt.width = 8
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func cover_rect(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


static func label(text: String, size: int, color: Color = TEXT, bold_outline: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold_outline:
		l.add_theme_constant_override("outline_size", 3)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func chevron_logo(px: float) -> Control:
	var c := ChevronLogo.new()
	c.custom_minimum_size = Vector2(px, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Brushed gunmetal chevron shield, drawn procedurally (no emoji, no flat stretch).
class ChevronLogo extends Control:
	func _draw() -> void:
		var s := minf(size.x, size.y)
		var o := Vector2((size.x - s) * 0.5, (size.y - s) * 0.5)
		var shield := PackedVector2Array([
			o + Vector2(0.50, 0.02) * s, o + Vector2(0.96, 0.16) * s, o + Vector2(0.90, 0.66) * s,
			o + Vector2(0.50, 0.98) * s, o + Vector2(0.10, 0.66) * s, o + Vector2(0.04, 0.16) * s])
		draw_colored_polygon(shield, Color(0.16, 0.18, 0.21))
		draw_polyline(shield + PackedVector2Array([shield[0]]), Color(0.62, 0.66, 0.70), maxf(1.5, s * 0.03), true)
		for i in 3:
			var y := 0.24 + i * 0.17
			var col := Color(0.74, 0.77, 0.80).darkened(i * 0.12)
			if i == 2:
				col = AMBER
			var pts := PackedVector2Array([
				o + Vector2(0.20, y) * s, o + Vector2(0.50, y + 0.14) * s, o + Vector2(0.80, y) * s])
			draw_polyline(pts, col, maxf(2.0, s * 0.075), true)
