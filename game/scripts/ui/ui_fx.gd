class_name UiFx
extends RefCounted
## «Живые» детали интерфейса: прыгающие пухлые буквы, кнопки-наклейки на пружинках,
## искорки и конфетти, шторка-диафрагма как в старых мультиках, размытие фона под паузой.


## Шторка-диафрагма: чёрный круг сжимается к герою (COLOR.a — насколько закрыто).
const IRIS_SHADER := "shader_type canvas_item;
uniform vec2 center = vec2(0.5, 0.5);
void fragment() {
	float amount = COLOR.a;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 c = center * vec2(aspect, 1.0);
	vec2 p = SCREEN_UV * vec2(aspect, 1.0);
	float far = max(max(length(c), length(c - vec2(aspect, 0.0))), max(length(c - vec2(0.0, 1.0)), length(c - vec2(aspect, 1.0))));
	float radius = (1.0 - amount) * far * 1.02;
	float edge = 0.004;
	float iris = smoothstep(radius - edge, radius + edge, length(p - c));
	float a = max(iris, amount * amount * 0.35);
	if (amount >= 0.995) { a = 1.0; }
	if (amount <= 0.002) { a = 0.0; }
	COLOR = vec4(0.025, 0.012, 0.05, a);
}"

## Размытый и подкрашенный фон под меню паузы.
const BLUR_SHADER := "shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float lod = 3.0;
uniform vec4 tint : source_color = vec4(0.07, 0.035, 0.13, 0.5);
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 6.0;
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb * 0.36;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, px.y), lod).rgb * 0.16;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, px.y), lod).rgb * 0.16;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, -px.y), lod).rgb * 0.16;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, -px.y), lod).rgb * 0.16;
	vec2 v = SCREEN_UV - 0.5;
	float vig = 1.0 - dot(v, v) * 0.9;
	c = mix(c, tint.rgb, tint.a) * vig;
	COLOR = vec4(c, COLOR.a);
}"


static func shader_material(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


## Пружинное «выпрыгивание» (с перелётом): 0 → 1.
static func back_out(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	var c1 := 1.9
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)


# ================================================================== прыгающий текст

class WaveText extends Control:
	## Пухлые «выдавленные» буквы с обводкой: качаются волной, по очереди выпрыгивают (appear 0..1).
	var text := ""
	var font: Font
	var fs := 120
	var colors: Array = [UiKit.AMBER]
	var depth := 9.0
	var outline := 16
	var wave := 6.0
	var speed := 2.2
	var tilt := 0.035
	var gap := 0.0
	var appear := 1.0
	var centered := true
	var _t := 0.0
	var _adv: Array = []
	var _w := 0.0

	func _init(t := "", size_ := 120, cols: Array = [UiKit.AMBER], emb := 1.6) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		font = UiKit.toy(emb)
		fs = size_
		colors = cols
		outline = maxi(8, int(size_ * 0.13))
		depth = maxf(3.0, size_ * 0.07)
		wave = size_ * 0.045
		_t = randf() * 5.0
		set_text(t)

	func set_text(t: String) -> void:
		text = t
		_adv.clear()
		_w = 0.0
		for i in text.length():
			var w := UiKit.text_width(font, text[i], fs) + gap
			_adv.append(w)
			_w += w
		custom_minimum_size = Vector2(_w + outline * 2.0 + 16.0, fs * 1.18 + depth + wave * 2.0)
		queue_redraw()

	func text_width() -> float:
		return _w

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var n := text.length()
		var x := (size.x - _w) * 0.5 if centered else float(outline)
		var mid_y := size.y * 0.5 - depth * 0.5
		for i in n:
			var ch := text[i]
			var w: float = _adv[i]
			var k := clampf(appear * (n + 3.0) - i * 1.0, 0.0, 1.0)
			if ch == " " or k <= 0.0:
				x += w
				continue
			var s := UiFx.back_out(k)
			var bob := sin(_t * speed + i * 0.7) * wave
			var rot := sin(_t * speed * 0.8 + i * 1.3) * tilt
			draw_set_transform(Vector2(x + w * 0.5, mid_y + bob), rot, Vector2(s, s))
			var o := Vector2(-(w - gap) * 0.5, fs * 0.36)
			var col: Color = colors[i % colors.size()]
			draw_char_outline(font, o + Vector2(0, depth + fs * 0.06), ch, fs, outline + 6, Color(0.03, 0.01, 0.07, 0.4 * col.a))
			draw_char_outline(font, o + Vector2(0, depth), ch, fs, outline, Color(UiKit.PLUM, col.a))
			var d := depth
			while d > 0.0:
				draw_char(font, o + Vector2(0, d), ch, fs, Color(col.darkened(0.45), col.a))
				d -= 2.0
			draw_char_outline(font, o, ch, fs, outline, Color(UiKit.PLUM, col.a))
			draw_char(font, o + Vector2(0, -fs * 0.025), ch, fs, Color(col.lightened(0.4), col.a))
			draw_char(font, o + Vector2(0, fs * 0.012), ch, fs, col)
			x += w
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ================================================================== кнопка-наклейка

class StickerButton extends Button:
	## Пункт меню: в покое — светлая надпись с обводкой; в фокусе — пухлая пилюля цвета героя
	## вырастает слева направо, кнопка подпрыгивает и покачивается. solid — пилюля всегда (главная кнопка).
	var caption := ""
	var fs := 34
	var tint := UiKit.AMBER
	var solid := false
	var arrow := false
	var _hover := 0.0
	var _hv := 0.0
	var _press := 0.0
	var _wig := 0.0
	var _t := 0.0

	func _init(text_ := "", size_ := 34, tint_ := UiKit.AMBER) -> void:
		caption = text_
		fs = size_
		tint = tint_
		text = ""
		flat = true
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, empty)
		_t = randf() * 10.0
		_fit()
		focus_entered.connect(func():
			_wig = 1.0
			Sfx.play("ui_select", -20.0, 0.05, 1.5))
		mouse_entered.connect(func():
			if not has_focus():
				grab_focus())
		button_down.connect(func(): _press = 1.0)

	func set_caption(t: String) -> void:
		caption = t
		_fit()
		queue_redraw()

	func _fit() -> void:
		var f := UiKit.toy(1.25)
		var extra := fs * 1.25 if arrow else 0.0
		custom_minimum_size = Vector2(UiKit.text_width(f, caption, fs) + fs * 1.9 + extra, fs * 1.95)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var goal := 1.0 if has_focus() else 0.0
		_hv += (goal - _hover) * 260.0 * delta
		_hv *= exp(-16.0 * delta)
		_hover += _hv * delta
		_press = move_toward(_press, 0.0, delta * 4.0)
		_wig = move_toward(_wig, 0.0, delta * 2.4)
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var f := UiKit.toy(1.25)
		var h := size.y
		var tw := UiKit.text_width(f, caption, fs)
		var pad := fs * 0.95
		var extra := fs * 1.25 if arrow else 0.0
		var pill_w := minf(size.x, tw + pad * 2.0 + extra)
		var hov := clampf(_hover, -0.2, 1.3)
		var fill := 1.0 if solid else clampf(hov, 0.0, 1.0)
		var breathe := sin(_t * 3.0) * (0.012 if solid else 0.006) * (1.0 + hov)
		var sc := 1.0 + 0.07 * hov - 0.07 * _press + breathe
		var rot := sin(_t * 24.0) * 0.04 * _wig * _wig
		var pivot := Vector2(pill_w * 0.5, h * 0.5) if solid else Vector2(h * 0.5, h * 0.5)
		draw_set_transform(pivot, rot, Vector2(sc, sc))
		var o := -pivot
		if fill > 0.01:
			var pw := pill_w if solid else lerpf(h * 0.8, pill_w, fill)
			var r := Rect2(o + Vector2(0, h * 0.1), Vector2(pw, h * 0.8))
			UiKit.draw_pill(self, r, Color(tint.lightened(0.12 * clampf(hov, 0, 1)) if solid else tint, fill), UiKit.PLUM, 4.0, 7.0)
		var dark := clampf(fill * 1.4, 0.0, 1.0)
		var col := UiKit.CREAM.lerp(UiKit.PLUM, dark)
		var ol := int(lerpf(fs * 0.24, 0.0, dark))
		var tx := o.x + pad + (0.0 if solid else fs * 0.1 * clampf(hov, 0, 1))
		var base := o.y + h * 0.5 + fs * 0.36
		UiKit.draw_text(self, f, Vector2(tx, base), caption, fs, col, ol, UiKit.PLUM, 3.0 * (1.0 - dark))
		if arrow:
			var ax := tx + tw + fs * 0.55 + sin(_t * 6.0) * 3.0 * (0.4 + clampf(hov, 0, 1))
			var ay := o.y + h * 0.5
			var s := fs * 0.3
			draw_colored_polygon(PackedVector2Array([Vector2(ax - s * 0.6, ay - s), Vector2(ax + s, ay), Vector2(ax - s * 0.6, ay + s)]), col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ================================================================== ленточка

class Ribbon extends Control:
	## Наклонная плашка-ленточка («ЭПИЗОД 1 · ПУЛЬТ»), чуть покачивается.
	var text := ""
	var fs := 22
	var bg := UiKit.PLUM
	var fg := UiKit.AMBER
	var angle := -0.035
	var _t := 0.0

	func _init(t := "", size_ := 22, bg_ := UiKit.PLUM, fg_ := UiKit.AMBER) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		text = t
		fs = size_
		bg = bg_
		fg = fg_
		var f := UiKit.toy(1.0, 3)
		custom_minimum_size = Vector2(UiKit.text_width(f, text, fs) + fs * 2.2, fs * 2.2)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var f := UiKit.toy(1.0, 3)
		var tw := UiKit.text_width(f, text, fs)
		var h := fs * 1.75
		var w := tw + fs * 1.8
		draw_set_transform(Vector2(w * 0.5, size.y * 0.5), angle + sin(_t * 1.3) * 0.008, Vector2.ONE)
		var r := Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h))
		UiKit.draw_pill(self, r, bg, Color(1, 0.94, 0.86, 0.35), 3.0, 6.0)
		draw_string(f, Vector2(-tw * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ================================================================== частицы

## Медленные искорки по экрану (меню, экран выбора, финал).
static func sparkles(parent: Node, rect: Rect2, amount := 36, cols: Array = []) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.texture = UiKit.soft_dot(32)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = rect.size * 0.5
	p.position = rect.get_center()
	p.direction = Vector2(0.15, -1)
	p.spread = 30.0
	p.gravity = Vector2(0, -6)
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 26.0
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.set_color(1, Color(1, 1, 1, 0))
	ramp.add_point(0.25, Color(1, 1, 1, 0.9))
	ramp.add_point(0.7, Color(1, 1, 1, 0.6))
	p.color_ramp = ramp
	var init := Gradient.new()
	if cols.is_empty():
		cols = [Color(1.0, 0.78, 0.4), Color(1.0, 0.6, 0.5), Color(0.75, 0.65, 1.0)]
	init.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	init.set_color(0, cols[0])
	init.set_color(1, cols[cols.size() - 1])
	for i in range(1, cols.size()):
		init.add_point(float(i) / cols.size(), cols[i])
	p.color_initial_ramp = init
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	parent.add_child(p)
	return p


## Взрыв конфетти (финал, выбор героя).
static func confetti(parent: Node, at: Vector2, amount := 150, cols: Array = [], up := true) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 4.2
	p.one_shot = true
	p.explosiveness = 0.94
	p.texture = UiKit.confetti_tex()
	p.position = at
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(60, 10)
	p.direction = Vector2(0, -1) if up else Vector2(0, 1)
	p.spread = 70.0 if up else 180.0
	p.initial_velocity_min = 520.0 if up else 80.0
	p.initial_velocity_max = 1150.0 if up else 320.0
	p.gravity = Vector2(0, 980)
	p.damping_min = 60.0
	p.damping_max = 140.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -620.0
	p.angular_velocity_max = 620.0
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.25
	var init := Gradient.new()
	if cols.is_empty():
		cols = [UiKit.AMBER, UiKit.HERO_TINT["Iskra"], UiKit.HERO_TINT["Stella"], UiKit.HERO_TINT["Volt"], UiKit.GREEN, UiKit.CREAM]
	init.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	init.set_color(0, cols[0])
	init.set_color(1, cols[cols.size() - 1])
	for i in range(1, cols.size()):
		init.add_point(float(i) / cols.size(), cols[i])
	p.color_initial_ramp = init
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.add_point(0.8, Color.WHITE)
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## Маленький салют искорок (задача выполнена, клик по кнопке).
static func burst(parent: Node, at: Vector2, col: Color, amount := 22) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 0.8
	p.one_shot = true
	p.explosiveness = 1.0
	p.texture = UiKit.soft_dot(32)
	p.position = at
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 320.0
	p.gravity = Vector2(0, 300)
	p.damping_min = 200.0
	p.damping_max = 320.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.6
	var ramp := Gradient.new()
	ramp.set_color(0, col.lightened(0.4))
	ramp.set_color(1, Color(col, 0.0))
	p.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


# ================================================================== строка подсказок клавиш

class HintBar extends Control:
	## Подсказки внизу экрана: клавиши-кейкапы и подписи в одну строку («← → выбрать · ENTER играть»).
	## "~mouse" — значок мыши с подсвеченной левой кнопкой.
	var items: Array = []
	var fs := 18
	var align_right := false

	func _init(list: Array = [], size_ := 18) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		fs = size_
		set_items(list)

	func set_items(list: Array) -> void:
		items = list
		custom_minimum_size = Vector2(_width(), 44)
		queue_redraw()

	func _width() -> float:
		var f := UiKit.toy(0.8)
		var x := 0.0
		for it in items:
			for k in it[0]:
				x += (26.0 if k == "~mouse" else UiKit.key_width(k, 15)) + 6.0
			x += 8.0 + UiKit.text_width(f, it[1], fs) + 30.0
		return maxf(0.0, x - 30.0)

	func _draw() -> void:
		var f := UiKit.toy(0.8)
		var x := size.x - _width() if align_right else 0.0
		for it in items:
			for k in it[0]:
				if k == "~mouse":
					_mouse(Vector2(x, 4))
					x += 32.0
					continue
				var w := UiKit.key_width(k, 15)
				UiKit.draw_key(self, Rect2(Vector2(x, 4), Vector2(w, 34)), k, 15)
				x += w + 6.0
			UiKit.draw_text(self, f, Vector2(x + 6.0, 28), it[1], fs, Color(UiKit.CREAM, 0.92), 6, UiKit.PLUM)
			x += 8.0 + UiKit.text_width(f, it[1], fs) + 30.0

	func _mouse(p: Vector2) -> void:
		var b := Rect2(p + Vector2(1, 0), Vector2(24, 34))
		UiKit.round_rect(self, Rect2(b.position + Vector2(-2, 1), b.size + Vector2(4, 3)), 13, Color(UiKit.PLUM, 0.85))
		UiKit.round_rect(self, Rect2(b.position + Vector2(0, 3), b.size - Vector2(0, 3)), 12, UiKit.KEY_SIDE)
		UiKit.round_rect(self, Rect2(b.position, b.size - Vector2(0, 4)), 12, UiKit.KEY_TOP)
		UiKit.round_rect(self, Rect2(b.position + Vector2(2, 2), Vector2(10, 12)), 5, UiKit.hero_tint())
		draw_line(b.position + Vector2(12, 2), b.position + Vector2(12, 14), Color(UiKit.KEY_SIDE, 0.8), 1.4)
		draw_line(b.position + Vector2(2, 14), b.position + Vector2(22, 14), Color(UiKit.KEY_SIDE, 0.8), 1.4)
