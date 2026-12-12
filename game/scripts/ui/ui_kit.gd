class_name UiKit
extends RefCounted
## Общий стиль интерфейса «Крох» (как в мультяшных приключениях вроде It Takes Two):
## округлый «игрушечный» шрифт Nunito с толстой обводкой, наклейки-стикеры (пухлые панели
## с тёмным контуром и сдвинутой тенью), цвет героя как акцент, всё пружинит и дышит.
## Иконки рисуются кодом (без эмодзи и картинок).

const INK := Color(0.075, 0.05, 0.14, 0.9)
const INK_DEEP := Color(0.05, 0.034, 0.1, 0.94)
const EDGE := Color(1.0, 0.9, 0.78, 0.16)
const AMBER := Color(1.0, 0.71, 0.24)
const AMBER_SOFT := Color(1.0, 0.71, 0.24, 0.5)
const CREAM := Color(1.0, 0.965, 0.9)
const DIM := Color(0.8, 0.76, 0.88)
const MUTED := Color(0.6, 0.55, 0.7)
const GREEN := Color(0.46, 0.94, 0.48)
const RED := Color(1.0, 0.36, 0.3)
const KEY_TOP := Color(1.0, 0.97, 0.92)
const KEY_SIDE := Color(0.5, 0.42, 0.62)
const KEY_TEXT := Color(0.16, 0.09, 0.25)
## Тёмно-сливовый контур всех надписей и наклеек.
const PLUM := Color(0.14, 0.07, 0.23)
const PLUM_DEEP := Color(0.08, 0.04, 0.14)
const PLUM_SOFT := Color(0.12, 0.07, 0.21, 0.9)

## Цвет каждого героя: огонёк Искры, розовая Стелла, голубой Вольт.
const HERO_TINT := {
	"Iskra": Color(1.0, 0.55, 0.28),
	"Stella": Color(1.0, 0.5, 0.71),
	"Volt": Color(0.33, 0.78, 1.0),
	"Original": Color(1.0, 0.55, 0.28),
}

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


## Округлый «игрушечный» Nunito: emb — насколько жирнее (0 — обычный, 1.5 — очень пухлый).
static func toy(emb := 0.0, spacing := 0) -> FontVariation:
	var key := "toy_%.2f_%d" % [emb, spacing]
	if _fonts.has(key):
		return _fonts[key]
	var f := FontVariation.new()
	f.base_font = load("res://assets/fonts/Nunito-Regular.ttf")
	f.variation_embolden = emb
	f.spacing_glyph = spacing
	_fonts[key] = f
	return f


static func mono() -> Font:
	if not _fonts.has("mono"):
		_fonts["mono"] = load("res://assets/fonts/DejaVuSansMono.woff2")
	return _fonts["mono"]


static func hero_tint(id := "") -> Color:
	return HERO_TINT.get(id if id != "" else Game.hero_id, AMBER)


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


## Наклейка: пухлая панель с толстым светлым контуром и тенью, сдвинутой вниз (как стикер).
static func sticker(bg := PLUM_SOFT, radius := 26, pad := 22.0, border := Color(1, 0.94, 0.86, 0.22), border_w := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.corner_detail = 12
	s.set_border_width_all(border_w)
	s.border_color = border
	s.shadow_color = Color(0.03, 0.01, 0.06, 0.55)
	s.shadow_size = 2
	s.shadow_offset = Vector2(0, 8)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.72
	s.content_margin_bottom = pad * 0.72
	s.anti_aliasing = true
	return s


static func label(text: String, size: int, color := CREAM, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", f if f else toy(0.35))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Заголовок-мультяшка: пухлые буквы, толстая сливовая обводка, тень вниз.
static func title(text: String, size: int, color := CREAM, emb := 1.3, outline := -1) -> Label:
	var l := label(text, size, color, toy(emb))
	l.add_theme_color_override("font_outline_color", PLUM)
	l.add_theme_constant_override("outline_size", outline if outline >= 0 else maxi(6, int(size * 0.2)))
	l.add_theme_color_override("font_shadow_color", Color(0.04, 0.01, 0.08, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(3, int(size * 0.09)))
	l.add_theme_constant_override("shadow_outline_size", maxi(6, int(size * 0.2)))
	return l


## Подпись-заголовок: капс, разрядка, янтарь.
static func caption(text: String, size := 13, color := AMBER) -> Label:
	var l := label(text.to_upper(), size, color, toy(0.9, 2))
	return l


## Надпись с обводкой, нарисованная прямо на CanvasItem (для живых виджетов).
static func draw_text(ci: CanvasItem, f: Font, p: Vector2, text: String, fs: int, col: Color,
		outline := 0, outline_col := PLUM, shadow := 0.0) -> void:
	if shadow > 0.0:
		ci.draw_string_outline(f, p + Vector2(0, shadow), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline + 2,
			Color(0.03, 0.01, 0.07, 0.5 * col.a))
	if outline > 0:
		ci.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, Color(outline_col, outline_col.a * col.a))
	ci.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


static func text_width(f: Font, text: String, fs: int) -> float:
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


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


## Пилюля-наклейка: контур, заливка и тень вниз.
static func draw_pill(ci: CanvasItem, r: Rect2, fill: Color, outline := PLUM, ow := 4.0, shadow := 6.0) -> void:
	var rad := r.size.y * 0.5
	if shadow > 0.0:
		round_rect(ci, Rect2(r.position + Vector2(0, shadow) - Vector2(ow, ow), r.size + Vector2(ow, ow) * 2.0), rad + ow,
			Color(0.03, 0.01, 0.07, 0.45 * fill.a))
	if ow > 0.0:
		round_rect(ci, Rect2(r.position - Vector2(ow, ow), r.size + Vector2(ow, ow) * 2.0), rad + ow, Color(outline, outline.a * fill.a))
	round_rect(ci, r, rad, fill)
	# блик сверху — наклейка выглядит выпуклой
	round_rect(ci, Rect2(r.position + Vector2(rad * 0.6, 3), Vector2(maxf(0.0, r.size.x - rad * 1.2), r.size.y * 0.28)),
		r.size.y * 0.14, Color(1, 1, 1, 0.22 * fill.a))


static func key_width(text: String, fs := 16) -> float:
	return maxf(34.0, toy(1.0).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 22.0)


## Клавиша-кейкап: светлая крышка над тёмным торцом, как настоящая клавиша клавиатуры.
## press 0..1 — клавиша нажата (крышка опускается), glow — подсветка цветом героя.
static func draw_key(ci: CanvasItem, r: Rect2, text: String, fs := 16, press := 0.0, glow := 0.0) -> void:
	var depth := lerpf(5.0, 1.5, press)
	if glow > 0.01:
		round_rect(ci, Rect2(r.position - Vector2(4, 4), r.size + Vector2(8, 8)), 12, Color(hero_tint(), 0.45 * glow))
	round_rect(ci, Rect2(r.position + Vector2(-2, 1), r.size + Vector2(4, 3)), 10, Color(PLUM, 0.85))
	round_rect(ci, Rect2(r.position + Vector2(0, 3), r.size - Vector2(0, 3)), 8, KEY_SIDE)
	var top := Rect2(r.position + Vector2(0, 5.0 - depth), r.size - Vector2(0, 5.0))
	round_rect(ci, top, 8, KEY_TOP.lerp(hero_tint().lightened(0.55), glow * 0.6))
	round_rect(ci, Rect2(top.position + Vector2(4, 3), Vector2(top.size.x - 8, top.size.y * 0.36)), 5, Color(1, 1, 1, 0.6))
	var f := toy(1.0)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, top.position + Vector2((top.size.x - w) * 0.5, top.size.y * 0.5 + fs * 0.36), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, KEY_TEXT)


## Круглая кнопка-наклейка с буквой клавиши (подсказки действий «как в больших играх»).
static func draw_round_key(ci: CanvasItem, c: Vector2, r: float, text: String, ring := 0.0, tint := AMBER) -> void:
	if ring > 0.0:
		ci.draw_arc(c, r + 7.0 + ring * 4.0, 0.0, TAU, 48, Color(tint, 0.55 * (1.0 - ring * 0.6)), 3.0, true)
	ci.draw_circle(c + Vector2(0, 4), r + 3.5, Color(0.03, 0.01, 0.07, 0.45))
	ci.draw_circle(c, r + 3.5, PLUM)
	ci.draw_circle(c, r, KEY_TOP)
	ci.draw_circle(c + Vector2(0, r * 0.18), r * 0.82, Color(0.93, 0.88, 0.95))
	ci.draw_circle(c + Vector2(-r * 0.32, -r * 0.38), r * 0.26, Color(1, 1, 1, 0.75))
	var fs := int(r * (1.05 if text.length() <= 1 else 0.62))
	var f := toy(1.3)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, c + Vector2(-w * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, KEY_TEXT)


## Значок «!» задачи: жёлтый кружок с тёмным восклицательным знаком.
static func draw_quest_mark(ci: CanvasItem, c: Vector2, r: float, done := 0.0) -> void:
	var col := AMBER.lerp(GREEN, done)
	ci.draw_circle(c + Vector2(0, 3), r + 3.0, Color(0.03, 0.01, 0.07, 0.45))
	ci.draw_circle(c, r + 3.0, PLUM)
	ci.draw_circle(c, r, col)
	ci.draw_circle(c + Vector2(-r * 0.28, -r * 0.32), r * 0.42, Color(1, 1, 1, 0.3))
	var ink := PLUM
	if done < 0.5:
		ci.draw_line(c + Vector2(0, -r * 0.52), c + Vector2(0, r * 0.14), ink, r * 0.28, true)
		ci.draw_circle(c + Vector2(0, r * 0.5), r * 0.16, ink)
	else:
		ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.45, 0), c + Vector2(-r * 0.12, r * 0.34),
			c + Vector2(r * 0.48, -r * 0.36)]), ink, r * 0.24, true)


## Гаечный ключ (значок мастера).
static func draw_wrench(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var a := c + Vector2(-s * 0.42, s * 0.42)
	var b := c + Vector2(s * 0.22, -s * 0.22)
	ci.draw_line(a, b, col, s * 0.24, true)
	ci.draw_circle(a, s * 0.14, col)
	ci.draw_arc(b + Vector2(s * 0.1, -s * 0.1), s * 0.27, deg_to_rad(-200), deg_to_rad(70), 14, col, s * 0.2, true)


## Молния (значок тока): ломаный многоугольник.
static func draw_bolt(ci: CanvasItem, c: Vector2, s: float, col: Color, outline := PLUM) -> void:
	var pts := PackedVector2Array([Vector2(0.12, -0.5), Vector2(-0.3, 0.06), Vector2(-0.02, 0.06), Vector2(-0.14, 0.5),
		Vector2(0.3, -0.08), Vector2(0.02, -0.08), Vector2(0.12, -0.5)])
	var p := PackedVector2Array()
	for v in pts:
		p.append(c + v * s)
	ci.draw_polyline(p, outline, s * 0.16, true)
	ci.draw_colored_polygon(p.slice(0, 6), col)


## Мягкая круглая точка (частицы-искорки).
static func soft_dot(px := 32) -> ImageTexture:
	var key := "dot_%d" % px
	if _fonts.has(key):
		return _fonts[key]
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var h := px * 0.5
	for y in px:
		for x in px:
			var d := Vector2(x + 0.5 - h, y + 0.5 - h).length() / h
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	var tex := ImageTexture.create_from_image(img)
	_fonts[key] = tex
	return tex


## Прямоугольник-конфетти.
static func confetti_tex() -> ImageTexture:
	if _fonts.has("confetti"):
		return _fonts["confetti"]
	var img := Image.create(10, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	_fonts["confetti"] = tex
	return tex
