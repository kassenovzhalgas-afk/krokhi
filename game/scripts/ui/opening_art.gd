class_name OpeningArt
extends RefCounted
## Общая графика заставки, главного меню и выбора крохи.

const GOLD := Color("#ffca61")
const NIGHT := Color("#19132f")
const LOGO := [Color("#ffdb65"), Color("#ffbd50"), Color("#ffa452"), Color("#ff9163"), Color("#ff7971")]


static func glint(c: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 8:
		var ray := Vector2.UP.rotated(i * PI / 4) * (r if i % 2 == 0 else r * 0.31)
		points.append(at + ray * Vector2(0.78, 1))
	c.draw_colored_polygon(points, color)


static func moon(c: CanvasItem, at: Vector2, r: float) -> void:
	# Две дуги с общими концами. Просвет полумесяца остаётся прозрачным.
	var p := PackedVector2Array()
	for i in 33:
		p.append(at + Vector2.from_angle(deg_to_rad(25.0 + i * 235.0 / 32)) * r)
	var a := p[0]
	var b := p[-1]
	var center := (a + b) * 0.5 + Vector2(0.2, -0.16) * r
	var arc := (b - center).angle_to(a - center)
	for i in range(1, 24):
		p.append(center + (b - center).rotated(arc * i / 24))
	c.draw_colored_polygon(p, GOLD)
	c.draw_polyline(p, GOLD, 1.1, true)
	glint(c, at + Vector2(0.55, -0.54) * r, r * 0.44, UiKit.CREAM)


static func wire(c: CanvasItem, a: Vector2, b: Vector2, ink: Color) -> void:
	c.draw_line(a, b, ink, 2, true)
	c.draw_circle(b, 4, ink, false, 2, true)


class Wordmark extends Control:
	var logo: UiFx.WaveText
	var appear := 1.0:
		set(value):
			appear = value
			if logo:
				logo.appear = value
	var clock := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(690, 262)
		logo = UiFx.WaveText.new("КРОХИ", 176, LOGO, 1.75)
		logo.gap = 4.0
		logo.set_text("КРОХИ")
		logo.wave = 1.6
		logo.tilt = 0.006
		logo.speed = 1.4
		logo.size = Vector2(size.x, 210)
		logo.position.y = -10
		add_child(logo)

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			clock += delta
			queue_redraw()

	func _draw() -> void:
		if appear < 0.28:
			return
		var a := smoothstep(0.28, 0.85, appear)
		var font := UiKit.toy(0.95, 4)
		var text := "НОЧЬ В ДЕТСКОЙ"
		var full := UiKit.text_width(font, text, 24) + 46
		var x := (size.x - full) * 0.5
		var y := 231.0
		var ink := Color(GOLD, 0.65 * a)
		OpeningArt.wire(self, Vector2(x - 23, y), Vector2(40, y), ink)
		OpeningArt.wire(self, Vector2(size.x - x + 23, y), Vector2(size.x - 40, y), ink)
		if a > 0.1:
			OpeningArt.moon(self, Vector2(x + 14, y), 15 * a)
		UiKit.draw_text(self, font, Vector2(x + 46, y + 8), text, 24, Color(UiKit.CREAM, a))
		var pulse := sin(clock * 2.4)
		OpeningArt.glint(self, Vector2(9, 49), 12 + 3 * pulse, Color(GOLD, a))
		OpeningArt.glint(self, Vector2(size.x - 14, 20), 17 - 3 * pulse, Color(UiKit.CREAM, a))
		OpeningArt.glint(self, Vector2(size.x + 7, 37), 7 + 2 * pulse, Color(GOLD, a))


class Night extends Control:
	## Спокойный переход от ночной комнаты к первой поломке.
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		resized.connect(queue_redraw)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#100e25"))
		var mid := size * 0.5
		draw_texture_rect(UiKit.soft_dot(), Rect2(mid - Vector2(1060, 940), Vector2(2120, 1780)), false, Color("#3828639c"))
		var rng := RandomNumberGenerator.new()
		rng.seed = 521
		for i in 105:
			var p := size * Vector2(rng.randf(), rng.randf())
			if absf(p.x - mid.x) < 405 and absf(p.y - mid.y) < 245:
				continue
			if i % 6 == 0:
				OpeningArt.glint(self, p, rng.randf_range(4, 12), Color(GOLD, 0.68))
			else:
				draw_circle(p, rng.randf_range(1, 3), Color(UiKit.CREAM, rng.randf_range(0.2, 0.65)), true, -1, true)
		for side in [-1, 1]:
			var pts := PackedVector2Array()
			for p in [Vector2(470, -12), Vector2(548, -12), Vector2(658, -122), Vector2(732, -122), Vector2(842, -232)]:
				var at := mid + Vector2(p.x * side, p.y * side)
				pts.append(at)
				draw_circle(at, 6, Color(GOLD, 0.45), false, 2, true)
			draw_polyline(pts, Color(GOLD, 0.25), 2.0, true)
			OpeningArt.glint(self, pts[-1], 17, GOLD)


class MenuKey extends UiFx.StickerButton:
	## Полная ширина кнопки остаётся активной при любом способе ввода.
	var symbol: String
	var primary: bool

	func _init(label: String, icon: String, width: float, main := false, color := UiKit.AMBER) -> void:
		super(label, 40 if main else 33, color)
		symbol = icon
		primary = main
		custom_minimum_size = Vector2(width, 90 if main else 73)
		accessibility_name = label

	func _draw() -> void:
		var hot := clampf(_hover, 0.0, 1.0)
		var off := Vector2(0, roundf(4 * _press - 2 * hot))
		var rect := Rect2(off, size - Vector2(0, 6))
		var ink := UiKit.CREAM
		if primary:
			ink = UiKit.PLUM_DEEP
			var base := tint.lightened(0.12 * hot)
			UiKit.round_rect(self, Rect2(0, 4, size.x, size.y - 2).grow(4), 26, NIGHT)
			UiKit.round_rect(self, Rect2(0, 6, size.x, size.y - 6), 22, tint.darkened(0.34))
			UiKit.round_rect(self, rect, 22, base.lightened(0.52))
			UiKit.round_rect(self, Rect2(off + Vector2(0, 4), rect.size - Vector2(0, 4)), 22, base)
		elif hot > 0.002:
			UiKit.round_rect(self, rect, 18, Color(Color("#39284e"), hot))
			UiKit.round_rect(self, Rect2(off + Vector2(0, 12), Vector2(6, rect.size.y - 24)), 3, Color(GOLD, hot))
			ink = ink.lerp(GOLD, hot)
		var mid := rect.get_center().y + 1
		var px := 43.0
		draw_set_transform(Vector2(px, mid), 0, Vector2.ONE)
		_icon(ink if primary else GOLD)
		draw_set_transform(Vector2.ZERO)
		var f := UiKit.toy(1.05 if primary else 0.8)
		var tx := 84.0
		UiKit.draw_text(self, f, Vector2(tx, roundf(mid + fs * 0.34)), caption, fs, ink)
		if primary:
			var pin := Vector2(size.x - 48, mid + 1)
			OpeningArt.glint(self, pin, 11 + 3 * hot, Color(ink, 0.67))
			OpeningArt.glint(self, pin + Vector2(15, -10), 5, Color(ink, 0.46))
		elif hot > 0.01:
			var a := Vector2(size.x - 43 + 4 * hot, mid)
			draw_polyline(PackedVector2Array([a + Vector2(-5, -9), a + Vector2(4, 0), a + Vector2(-5, 9)]), Color(ink, hot), 4.0, true)

	func _icon(ink: Color) -> void:
		match symbol:
			"play":
				var tri := PackedVector2Array([Vector2(-9, -14), Vector2(14, 0), Vector2(-9, 14), Vector2(-9, -14)])
				draw_colored_polygon(tri, ink)
				draw_polyline(tri, ink, 3, true)
				for p in tri:
					draw_circle(p, 1.5, ink, true, -1, true)
			"book":
				for s in [-1, 1]:
					draw_polyline(PackedVector2Array([Vector2(0, -10), Vector2(s * 7, -13), Vector2(s * 16, -13), Vector2(s * 16, 10), Vector2(s * 7, 10), Vector2(0, 13)]), ink, 3, true)
				draw_line(Vector2(0, -10), Vector2(0, 13), ink, 3, true)
			"sliders":
				for i in 3:
					var y := (i - 1) * 11
					draw_line(Vector2(-16, y), Vector2(16, y), ink, 3, true)
					draw_circle(Vector2([6, -7, 2][i], y), 4.6, ink, true, -1, true)
			"exit":
				draw_polyline(PackedVector2Array([Vector2(2, -8), Vector2(2, -14), Vector2(-14, -14), Vector2(-14, 14), Vector2(2, 14), Vector2(2, 8)]), ink, 3, true)
				draw_line(Vector2(-5, 0), Vector2(16, 0), ink, 3, true)
				draw_polyline(PackedVector2Array([Vector2(9, -7), Vector2(16, 0), Vector2(9, 7)]), ink, 3, true)


class Legend extends UiFx.HintBar:
	var keyboard: Array
	var gamepad: Array
	var pad := false

	func _init(keys: Array, buttons: Array, use_pad := false) -> void:
		keyboard = keys
		gamepad = buttons
		pad = use_pad
		super(buttons if pad else keys, 20)

	func _input(event: InputEvent) -> void:
		var joy := event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4)
		if pad == joy or not (joy or event is InputEventKey or event is InputEventMouseButton):
			return
		pad = joy
		set_items(gamepad if pad else keyboard)


class SkipPrompt extends Control:
	var amount := 0.0
	var pad := false

	func update_prompt(progress: float, gamepad: bool) -> void:
		if amount != progress or pad != gamepad:
			amount = progress
			pad = gamepad
			queue_redraw()

	func _draw() -> void:
		var key := "A" if pad else "ПРОБЕЛ"
		var w := UiKit.key_width(key, 15)
		var start := size.x - 272 - w
		UiKit.draw_key(self, Rect2(start, 0, w, 34), key, 15, minf(amount * 4, 1), amount)
		UiKit.draw_text(self, UiKit.toy(0.6), Vector2(start + w + 16, 23), "Удерживай для пропуска", 20, UiKit.CREAM)
		UiKit.round_rect(self, Rect2(start, 48, size.x - start, 4), 2, Color(UiKit.DIM, 0.25))
		if amount > 0.0:
			UiKit.round_rect(self, Rect2(start, 48, (size.x - start) * amount, 4), 2, GOLD)


class Garland extends Control:
	## На верхнем крае сцены свободно висит тонкий шнур с лампочками.
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_TOP_WIDE)
		offset_bottom = 238
		resized.connect(queue_redraw)
		var wash := TextureRect.new()
		var texture := GradientTexture2D.new()
		texture.width = 4
		texture.height = 128
		texture.gradient = Gradient.new()
		texture.gradient.set_color(0, Color("#1e193fd1"))
		texture.gradient.set_color(1, Color("#1e193f00"))
		texture.fill_to = Vector2.DOWN
		wash.texture = texture
		wash.show_behind_parent = true
		wash.set_anchors_preset(Control.PRESET_FULL_RECT)
		wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(wash)

	func _draw() -> void:
		var path := PackedVector2Array()
		for i in 81:
			var t := i / 80.0
			path.append(Vector2(t * size.x, -18 + 72 * sin(t * PI)))
		draw_polyline(path, Color("#211a37"), 4, true)
		for i in range(6, 78, 4):
			var p := path[i]
			var col := GOLD
			if i == 42 or i == 54 or i == 66:
				col = UiKit.hero_tint(["Iskra", "Stella", "Volt"][(i - 42) / 12])
			var at := p + Vector2(0, 14)
			draw_texture_rect(UiKit.soft_dot(), Rect2(at - Vector2.ONE * 29, Vector2.ONE * 58), false, Color(col, 0.48))
			UiKit.round_rect(self, Rect2(p - Vector2(5, 2), Vector2(10, 10)), 3, NIGHT)
			draw_circle(at, 7, col, true, -1, true)
			draw_circle(at - Vector2(1, 1), 4, col.lightened(0.62), true, -1, true)
