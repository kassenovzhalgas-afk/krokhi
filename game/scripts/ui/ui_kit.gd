class_name UiKit
extends RefCounted
## Общий стиль интерфейса «Крох»: тёмные «чернильные» панели в тон цеха, янтарные акценты
## как неон, клавиши-кейкапы с торцом, иконки рисуются кодом (без эмодзи и картинок).

const INK := Color(0.065, 0.052, 0.125, 0.86)
const INK_DEEP := Color(0.04, 0.032, 0.08, 0.92)
const EDGE := Color(1.0, 0.86, 0.72, 0.12)
const AMBER := Color(1.0, 0.71, 0.24)
const AMBER_SOFT := Color(1.0, 0.71, 0.24, 0.5)
const CREAM := Color(0.99, 0.96, 0.91)
const DIM := Color(0.76, 0.72, 0.84)
const MUTED := Color(0.56, 0.52, 0.66)
const GREEN := Color(0.46, 0.94, 0.48)
const RED := Color(1.0, 0.36, 0.3)
const KEY_TOP := Color(0.97, 0.95, 0.92)
const KEY_SIDE := Color(0.52, 0.47, 0.6)
const KEY_TEXT := Color(0.13, 0.1, 0.2)

static var _fonts := {}
static var _boxes := {}


## Inter нужной толщины; spacing — разрядка букв (для заголовков капсом).
static func font(weight := 500, spacing := 0, italic := false) -> FontVariation:
	var key := "%d_%d_%s" % [weight, spacing, italic]
	if _fonts.has(key):
		return _fonts[key]
	var f := FontVariation.new()
	f.base_font = load("res://assets/fonts/Inter.woff2")
	f.variation_opentype = {"wght": weight}
	f.spacing_glyph = spacing
	if italic:
		f.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.18, 1), Vector2.ZERO)
	_fonts[key] = f
	return f


static func mono() -> Font:
	if not _fonts.has("mono"):
		_fonts["mono"] = load("res://assets/fonts/DejaVuSansMono.woff2")
	return _fonts["mono"]


static func panel(bg := INK, radius := 18, pad := 18.0, border := EDGE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	s.set_border_width_all(1)
	s.border_color = border
	s.shadow_color = Color(0.0, 0.0, 0.02, 0.35)
	s.shadow_size = 16
	s.shadow_offset = Vector2(0, 5)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.75
	s.content_margin_bottom = pad * 0.75
	s.anti_aliasing = true
	return s


static func label(text: String, size: int, color := CREAM, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", f if f else font(520))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Подпись-заголовок: капс, разрядка, янтарь.
static func caption(text: String, size := 13, color := AMBER) -> Label:
	return label(text.to_upper(), size, color, font(780, 2))


static func _box(radius: float, c: Color, corners := Vector4(-1, -1, -1, -1)) -> StyleBoxFlat:
	var key := "%s_%s_%s" % [radius, c.to_html(), corners]
	if _boxes.has(key):
		return _boxes[key]
	var s := StyleBoxFlat.new()
	s.bg_color = c
	if corners.x < 0.0:
		s.set_corner_radius_all(int(radius))
	else:
		s.corner_radius_top_left = int(corners.x)
		s.corner_radius_top_right = int(corners.y)
		s.corner_radius_bottom_right = int(corners.z)
		s.corner_radius_bottom_left = int(corners.w)
	s.corner_detail = 8
	s.anti_aliasing = true
	_boxes[key] = s
	return s


static func round_rect(ci: CanvasItem, r: Rect2, radius: float, c: Color, corners := Vector4(-1, -1, -1, -1)) -> void:
	ci.draw_style_box(_box(radius, c, corners), r)


static func key_width(text: String, fs := 16) -> float:
	return maxf(34.0, font(760).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 22.0)


## Клавиша-кейкап: светлая крышка над тёмным торцом, как настоящая клавиша клавиатуры.
static func draw_key(ci: CanvasItem, r: Rect2, text: String, fs := 16, press := 0.0) -> void:
	var depth := lerpf(4.0, 1.0, press)
	round_rect(ci, Rect2(r.position + Vector2(0, 3), r.size - Vector2(0, 3)), 8, KEY_SIDE)
	var top := Rect2(r.position + Vector2(0, 4.0 - depth), r.size - Vector2(0, 4.0))
	round_rect(ci, top, 8, KEY_TOP)
	round_rect(ci, Rect2(top.position + Vector2(4, 3), Vector2(top.size.x - 8, top.size.y * 0.36)), 5, Color(1, 1, 1, 0.55))
	var f := font(780)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, top.position + Vector2((top.size.x - w) * 0.5, top.size.y * 0.5 + fs * 0.37), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, KEY_TEXT)


## Значок «!» задачи: жёлтый кружок с тёмным восклицательным знаком.
static func draw_quest_mark(ci: CanvasItem, c: Vector2, r: float, done := 0.0) -> void:
	var col := AMBER.lerp(GREEN, done)
	ci.draw_circle(c, r + 4.0, Color(col, 0.18))
	ci.draw_circle(c, r, col)
	ci.draw_circle(c + Vector2(-r * 0.28, -r * 0.32), r * 0.42, Color(1, 1, 1, 0.28))
	var ink := Color(0.16, 0.09, 0.03)
	if done < 0.5:
		ci.draw_line(c + Vector2(0, -r * 0.52), c + Vector2(0, r * 0.14), ink, r * 0.26, true)
		ci.draw_circle(c + Vector2(0, r * 0.48), r * 0.15, ink)
	else:
		ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.45, 0), c + Vector2(-r * 0.12, r * 0.34),
			c + Vector2(r * 0.48, -r * 0.36)]), ink, r * 0.22, true)


## Гаечный ключ (значок мастера).
static func draw_wrench(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var a := c + Vector2(-s * 0.42, s * 0.42)
	var b := c + Vector2(s * 0.22, -s * 0.22)
	ci.draw_line(a, b, col, s * 0.24, true)
	ci.draw_circle(a, s * 0.14, col)
	ci.draw_arc(b + Vector2(s * 0.1, -s * 0.1), s * 0.27, deg_to_rad(-200), deg_to_rad(70), 14, col, s * 0.2, true)
