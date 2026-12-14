class_name Menu
extends CanvasLayer
## Главное меню, пауза, настройки и управление. В главном меню камера
## облетает детскую, остальным страницам фон размывает общий экранный слой.

signal play_pressed

const QUALITY_NAMES := ["Низкое", "Среднее", "Высокое", "Ультра"]
var root: Control
var dim_bg: ColorRect
var blur_bg: ColorRect
var pages := {}
var page := ""
var paused := false
var _back_page := "main"
var _quality_btns: Array[Button] = []
var _pause_task: Label
var _pause_task_box: PanelContainer
var _pause_portrait: HeroPortrait
var _pause_name: Label
var _pause_quip: Label
var _pause_bubble: PanelContainer
var _pause_tail: Control
var _logo: OpeningArt.Wordmark
var _page_tween: Tween
var _return_focus: Button


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# корень меню виден всегда — он не должен ловить мышь (иначе камера не крутится)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	blur_bg = ColorRect.new()
	blur_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur_bg.material = UiFx.shader_material(UiFx.BLUR_SHADER)
	blur_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(blur_bg)
	dim_bg = ColorRect.new()
	dim_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim_bg.color = Color(0.03, 0.02, 0.07, 0.35)
	dim_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim_bg)
	_build_main()
	_build_pause()
	_build_settings()
	_build_controls()
	hide_all()


# ------------------------------------------------------------------ стиль

func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = UiKit.toy(0.35)
	t.default_font_size = 24
	t.set_color("font_color", "Label", UiKit.CREAM)
	# ползунки: толстая сливовая дорожка, заливка янтарём, круглая ручка-наклейка
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.03, 0.1, 0.9)
	track.set_corner_radius_all(9)
	track.set_border_width_all(2)
	track.border_color = Color(1, 0.94, 0.86, 0.18)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiKit.AMBER
	fill.set_corner_radius_all(9)
	fill.content_margin_top = 6
	fill.content_margin_bottom = 6
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _knob(false))
	t.set_icon("grabber_highlight", "HSlider", _knob(true))
	return t


func _knob(hot: bool) -> ImageTexture:
	var n := 36
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := n * 0.5
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - c, y + 0.5 - c).length()
			var col := Color(0, 0, 0, 0)
			if d < 16.5:
				col = UiKit.PLUM
				col.a = clampf(16.5 - d, 0.0, 1.0)
			if d < 12.5:
				var inner := UiKit.CREAM if hot else Color(1.0, 0.9, 0.7)
				if y < c - 3 and d < 9.0:
					inner = inner.lerp(Color.WHITE, 0.5)
				col = UiKit.PLUM.lerp(inner, clampf(12.5 - d, 0.0, 1.0))
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _card(min_w := 0.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.09, 0.055, 0.16, 0.95), 34, 40.0))
	p.custom_minimum_size = Vector2(min_w, 0)
	return p


func _button(text: String, cb: Callable, size := 36) -> UiFx.StickerButton:
	var b := UiFx.StickerButton.new(text, size)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func():
		Sfx.play("ui_select", -6.0)
		cb.call())
	return b


func _center(c: Control) -> CenterContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(c)
	return cc


func _spacer(h: float, expand := false) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return s


func _outlined(text: String, size: int, color := UiKit.CREAM, emb := 0.5) -> Label:
	var l := UiKit.label(text, size, color, UiKit.toy(emb))
	l.add_theme_color_override("font_outline_color", UiKit.PLUM)
	l.add_theme_constant_override("outline_size", maxi(5, int(size * 0.26)))
	return l


func _left_shade(w := 1150.0) -> TextureRect:
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.055, 0.033, 0.14, 0.92))
	g.set_color(1, Color(0.05, 0.02, 0.1, 0.0))
	g.add_point(0.5, Color(0.068, 0.046, 0.15, 0.66))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 8
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = w
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return shade


func _add_page(name_: String, c: Control) -> void:
	c.visible = false
	root.add_child(c)
	pages[name_] = c


# ------------------------------------------------------------------ главное меню

func _build_main() -> void:
	var home := Control.new()
	home.set_anchors_preset(Control.PRESET_FULL_RECT)
	home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.add_child(_left_shade(1240))
	var column := Control.new()
	column.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	column.offset_left = 104
	column.offset_right = 794
	column.offset_top = -445
	column.offset_bottom = 400
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.add_child(column)
	_logo = OpeningArt.Wordmark.new()
	column.add_child(_logo)
	var actions := [
		["Играть", "play", _on_play],
		["Как играть", "book", show_page.bind("controls", "main")],
		["Настройки", "sliders", show_page.bind("settings", "main")],
		["Выход", "exit", _quit_game],
	]
	# Вкладку браузера закрывает сам игрок, «Выход» там только заморозил бы кадр.
	if Game.is_web():
		actions.pop_back()
	var keys: Array[Button] = []
	for i in actions.size():
		var action: Array = actions[i]
		var b := OpeningArt.MenuKey.new(action[0], action[1], 378, i == 0)
		b.name = "Play" if i == 0 else action[1]
		b.position = Vector2(27, 388 if i == 0 else 510 + 82 * (i - 1))
		var run: Callable = action[2]
		b.pressed.connect(func():
			Sfx.play("ui_select", -6.0)
			run.call())
		column.add_child(b)
		keys.append(b)
	for i in keys.size():
		keys[i].focus_neighbor_top = keys[i].get_path_to(keys[posmod(i - 1, keys.size())])
		keys[i].focus_neighbor_bottom = keys[i].get_path_to(keys[(i + 1) % keys.size()])
	var foot := UiKit.label("NIS GameJam 2026     ·     v%s" % ProjectSettings.get_setting("application/config/version"), 19, UiKit.DIM, UiKit.toy(0.5))
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 132
	foot.offset_top = -78
	foot.offset_bottom = -40
	home.add_child(foot)
	var hb := OpeningArt.Legend.new([[["↑", "↓"], "Выбрать"], [["ENTER"], "Открыть"]], [[["↑", "↓"], "Выбрать"], [["A"], "Открыть"]])
	hb.align_right = true
	hb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hb.offset_left = -600
	hb.offset_right = -80
	hb.offset_top = -82
	hb.offset_bottom = -38
	home.add_child(hb)
	_add_page("main", home)


func _on_play() -> void:
	hide_all()
	play_pressed.emit()


# ------------------------------------------------------------------ пауза

func _build_pause() -> void:
	var page_root := Control.new()
	page_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	page_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = 110
	v.offset_right = 110 + 760
	v.offset_top = 70
	v.offset_bottom = -60
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := UiFx.WaveText.new("ПАУЗА", 128, [Color(1.0, 0.93, 0.8)], 1.8)
	t.centered = false
	v.add_child(t)
	_pause_task_box = PanelContainer.new()
	_pause_task_box.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.09, 0.055, 0.16, 0.92), 22, 18.0))
	_pause_task_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 12)
	var cap := UiKit.caption("Сейчас", 15, UiKit.AMBER)
	_pause_task = UiKit.label("", 23, UiKit.CREAM, UiKit.toy(0.55))
	_pause_task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_task.custom_minimum_size = Vector2(520, 0)
	th.add_child(cap)
	th.add_child(_pause_task)
	_pause_task_box.add_child(th)
	v.add_child(_pause_task_box)
	v.add_child(_spacer(26, true))
	var resume := _button("Продолжить", func(): set_paused(false), 40)
	resume.name = "Resume"
	v.add_child(resume)
	v.add_child(_button("Как играть", func(): show_page("controls", "pause"), 34))
	v.add_child(_button("Настройки", func(): show_page("settings", "pause"), 34))
	v.add_child(_button("Вернуться в лагерь", func(): _restart(true), 34))
	v.add_child(_button("Главное меню", func(): _restart(false), 34))
	if not Game.is_web():
		v.add_child(_button("Выйти из игры", _quit_game, 34))
	v.add_child(_spacer(20, true))
	page_root.add_child(v)
	# справа — живой герой и его реплика
	var right := Control.new()
	right.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	right.offset_left = -760
	right.offset_right = -120
	right.offset_top = -470
	right.offset_bottom = 470
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_root.add_child(right)
	var glow := PauseGlow.new()
	glow.position = Vector2(40, 120)
	glow.size = Vector2(560, 740)
	right.add_child(glow)
	_pause_portrait = HeroPortrait.new()
	_pause_portrait.full_body = true
	_pause_portrait.position = Vector2(50, 150)
	_pause_portrait.size = Vector2(540, 660)
	right.add_child(_pause_portrait)
	_pause_name = UiKit.title("", 54, UiKit.CREAM, 1.5)
	_pause_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_name.position = Vector2(20, 812)
	_pause_name.size = Vector2(600, 80)
	right.add_child(_pause_name)
	var bubble := PanelContainer.new()
	var bs := UiKit.sticker(UiKit.CREAM, 26, 22.0, UiKit.PLUM, 4)
	bubble.add_theme_stylebox_override("panel", bs)
	_pause_bubble = bubble
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_quip = UiKit.label("", 24, UiKit.PLUM, UiKit.toy(0.8))
	_pause_quip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_quip.custom_minimum_size = Vector2(400, 0)
	bubble.add_child(_pause_quip)
	right.add_child(bubble)
	var tail := BubbleTail.new()
	tail.size = Vector2(60, 40)
	right.add_child(tail)
	_pause_tail = tail
	_add_page("pause", page_root)


class PauseGlow extends Control:
	## Мягкое пятно света цвета героя за его фигурой и пятачок под ногами.
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var tint := UiKit.hero_tint()
		var c := Vector2(size.x * 0.5, size.y * 0.5)
		for i in 18:
			draw_circle(c, 300.0 - i * 15.0, Color(tint, 0.016))
		draw_set_transform(Vector2(size.x * 0.5, size.y - 66), 0.0, Vector2(1, 0.22))
		draw_circle(Vector2.ZERO, 200.0, Color(0.03, 0.015, 0.06, 0.32))
		draw_arc(Vector2.ZERO, 200.0, 0.0, TAU, 96, Color(tint, 0.45 + 0.2 * sin(_t * 3.0)), 6.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class BubbleTail extends Control:
	## Хвостик облачка реплики.
	func _draw() -> void:
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(46, 0), Vector2(30, 34)])
		draw_colored_polygon(pts, UiKit.CREAM)
		draw_polyline(PackedVector2Array([Vector2(0, 2), Vector2(30, 34), Vector2(46, 2)]), UiKit.PLUM, 4.0, true)


func _quit_game() -> void:
	hide_all()
	Game.request_quit()


func _restart(skip_menu: bool) -> void:
	Game.skip_menu_once = skip_menu
	get_tree().paused = false
	Sfx.stop_all()
	get_tree().reload_current_scene()


func set_paused(on: bool) -> void:
	paused = on
	get_tree().paused = on
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_fill_pause()
		show_page("pause")
		Sfx.duck("pause", -9.0, 0.3)
	else:
		hide_all()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Sfx.duck("pause", 0.0, 0.6)


func _fill_pause() -> void:
	var main := get_tree().current_scene
	var task := ""
	if main and main.get("hud"):
		task = main.hud.current_task()
	_pause_task.text = task if task != "" else "Почини технику в детской"
	_pause_name.text = Game.hero_name().to_upper()
	_pause_name.add_theme_color_override("font_color", UiKit.hero_tint().lightened(0.12))
	_pause_quip.text = str(Game.hero_info().get("quip", ""))
	_layout_bubble.call_deferred()
	_pause_portrait.express("laugh", 1.4)


## Облачко реплики растёт вверх от макушки героя, хвостик — по центру нижнего края.
func _layout_bubble() -> void:
	_pause_bubble.reset_size()
	var sz := _pause_bubble.get_combined_minimum_size()
	_pause_bubble.size = sz
	var bottom := 168.0
	var cx := 330.0
	_pause_bubble.position = Vector2(cx - sz.x * 0.5, bottom - sz.y)
	_pause_tail.position = Vector2(cx - 23.0, bottom - 4.0)


# ------------------------------------------------------------------ настройки

func _build_settings() -> void:
	var p := _card(880)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	var t := UiKit.title("Настройки", 48, UiKit.CREAM, 1.2, 4)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	# качество: четыре пилюли
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 12)
	var ql := UiKit.label("Графика", 26, UiKit.CREAM, UiKit.toy(0.7))
	ql.custom_minimum_size = Vector2(230, 0)
	qrow.add_child(ql)
	for i in QUALITY_NAMES.size():
		var b := Button.new()
		b.text = QUALITY_NAMES[i]
		b.focus_mode = Control.FOCUS_ALL
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.custom_minimum_size = Vector2(138, 52)
		b.add_theme_font_override("font", UiKit.toy(1.0))
		b.add_theme_font_size_override("font_size", 21)
		b.pressed.connect(func():
			Sfx.play("ui_select", -8.0)
			Game.set_quality(i)
			Game.save_settings()
			_refresh_quality())
		b.mouse_entered.connect(func(): b.grab_focus())
		qrow.add_child(b)
		_quality_btns.append(b)
	v.add_child(qrow)
	v.add_child(_slider_row("Музыка", "music"))
	v.add_child(_slider_row("Звуки", "sfx"))
	v.add_child(_slider_row("Фон комнаты", "ambience"))
	v.add_child(_slider_row("Мышь", "mouse", 0.3, 2.5))
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 12)
	var fl := UiKit.label("Полный экран", 26, UiKit.CREAM, UiKit.toy(0.7))
	fl.custom_minimum_size = Vector2(230, 0)
	frow.add_child(fl)
	var sw := Switch.new()
	sw.button_pressed = Game.settings["fullscreen"]
	sw.toggled.connect(func(on: bool):
		Sfx.play("ui_select", -8.0)
		Game.settings["fullscreen"] = on
		Game.apply_settings()
		Game.save_settings())
	frow.add_child(sw)
	# В браузере полный экран — кнопка в углу страницы itch.io.
	if not Game.is_web():
		v.add_child(frow)
	else:
		frow.free()
	var hint := UiKit.label("Если игра подтормаживает — поставь графику «Низкое».", 20, UiKit.DIM, UiKit.toy(0.4))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	var back := _button("Назад", func(): show_page(_back_page), 34)
	back.name = "Back"
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(back)
	p.add_child(v)
	_add_page("settings", _center(p))
	_refresh_quality()


class Switch extends Button:
	## Переключатель-пилюля: кружок едет вправо, дорожка заливается янтарём.
	var _k := 0.0

	func _init() -> void:
		toggle_mode = true
		flat = true
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(96, 52)
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, empty)
		mouse_entered.connect(func(): grab_focus())

	func _process(delta: float) -> void:
		_k = move_toward(_k, 1.0 if button_pressed else 0.0, delta * 6.0)
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2(4, 8), Vector2(size.x - 8, 36))
		var on := smoothstep(0.0, 1.0, _k)
		UiKit.draw_pill(self, r, Color(0.05, 0.03, 0.1).lerp(UiKit.AMBER, on), UiKit.PLUM, 3.0, 4.0)
		if has_focus():
			draw_arc(r.get_center(), r.size.x * 0.5 + 6.0, 0.0, TAU, 48, Color(UiKit.AMBER, 0.0), 1.0)
			UiKit.round_rect(self, Rect2(r.position - Vector2(7, 7), r.size + Vector2(14, 14)), 26, Color(UiKit.AMBER, 0.16))
		var x := lerpf(r.position.x + 18.0, r.end.x - 18.0, on)
		draw_circle(Vector2(x, r.get_center().y + 2), 17.0, Color(0.03, 0.01, 0.07, 0.4))
		draw_circle(Vector2(x, r.get_center().y), 17.0, UiKit.PLUM)
		draw_circle(Vector2(x, r.get_center().y), 13.5, UiKit.CREAM)


func _slider_row(text: String, key: String, lo := 0.0, hi := 1.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := UiKit.label(text, 26, UiKit.CREAM, UiKit.toy(0.7))
	l.custom_minimum_size = Vector2(230, 0)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.value = float(Game.settings[key])
	s.custom_minimum_size = Vector2(588, 44)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	s.value_changed.connect(func(val: float):
		Game.settings[key] = val
		Game.apply_settings()
		if key == "mouse":
			var main := get_tree().current_scene
			if main and main.get("rig"):
				main.rig.mouse_sensitivity = 0.0024 * val)
	s.drag_ended.connect(func(_c: bool): Game.save_settings())
	s.focus_exited.connect(Game.save_settings)
	row.add_child(l)
	row.add_child(s)
	return row


func _refresh_quality() -> void:
	for i in _quality_btns.size():
		var b := _quality_btns[i]
		var on := i == Game.quality
		var n := StyleBoxFlat.new()
		n.bg_color = UiKit.AMBER if on else Color(0.05, 0.03, 0.1, 0.85)
		n.set_corner_radius_all(26)
		n.set_border_width_all(3)
		n.border_color = UiKit.PLUM if on else Color(1, 0.94, 0.86, 0.2)
		n.anti_aliasing = true
		var h := n.duplicate() as StyleBoxFlat
		h.border_color = UiKit.AMBER
		h.bg_color = n.bg_color.lightened(0.1) if on else Color(0.16, 0.1, 0.26, 0.95)
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", h)
		b.add_theme_stylebox_override("focus", h)
		b.add_theme_stylebox_override("pressed", h)
		b.add_theme_stylebox_override("hover_pressed", h)
		var fc := UiKit.PLUM if on else UiKit.CREAM
		for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, fc)


# ------------------------------------------------------------------ управление

class KeyRow extends Control:
	## Строка «клавиши → что делают»: настоящие кейкапы и подпись.
	var keys: Array = []
	var text := ""

	func _init(k: Array = [], t := "") -> void:
		keys = k
		text = t
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(514, 52)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var x := 0.0
		draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), Color(UiKit.DIM, 0.13), 1.0)
		for k in keys:
			var w := UiKit.key_width(k, 16)
			UiKit.draw_key(self, Rect2(Vector2(x, 5), Vector2(w, 36)), k, 16)
			x += w + 6.0
		UiKit.draw_text(self, UiKit.toy(0.6), Vector2(maxf(x + 10.0, 170.0), 31), text, 21, UiKit.CREAM)


func _build_controls() -> void:
	var p := _card(1180)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var t := UiKit.title("Как играть", 48, UiKit.CREAM, 1.2, 4)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var story := UiKit.label("Начни с пульта у лагеря. Сними крышку, заберись внутрь и восстанови цепь.\nДед Ом поможет с расчётами. Карта покажет, что чинить дальше.", 22, UiKit.DIM, UiKit.toy(0.45))
	story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(story)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 6)
	var rows := [
		[["W", "A", "S", "D"], "ходить"], [["МЫШЬ"], "крутить камеру"],
		[["КОЛЁСИКО"], "приблизить или отдалить"], [["ПРОБЕЛ"], "прыжок · ещё раз в воздухе"],
		[["E"], "взять, припаять, открыть"], [["Q"], "бросить то, что несёшь"],
		[["M"], "карта поломок · телепорт"], [["TAB"], "тетрадь с законом Ома"],
		[["H"], "подсказка Деда Ома"], [["ЛКМ"], "выбрать метку на карте"],
		[["ENTER"], "следующая реплика"], [["ESC"], "пауза"],
	]
	for r in rows:
		grid.add_child(KeyRow.new(r[0], r[1]))
	v.add_child(grid)
	var pad := UiKit.label("Стики — движение и обзор     ·     A — прыжок     ·     X — действие     ·     B — бросить\nRB — карта     ·     Крестовина на карте — выбор     ·     Вверх и вниз в игре — масштаб", 19, UiKit.DIM, UiKit.toy(0.4))
	pad.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(pad)
	var back := _button("Назад", func(): show_page(_back_page), 34)
	back.name = "Back"
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(back)
	p.add_child(v)
	_add_page("controls", _center(p))


# ------------------------------------------------------------------ навигация

func hide_all() -> void:
	for k in pages:
		pages[k].visible = false
	dim_bg.visible = false
	blur_bg.visible = false
	page = ""


func show_page(name_: String, back := "") -> void:
	var restore := page in ["settings", "controls"] and name_ == _back_page
	if name_ in ["settings", "controls"]:
		_return_focus = get_viewport().gui_get_focus_owner() as Button
	if _page_tween:
		_page_tween.kill()
	if back != "":
		_back_page = back
	for k in pages:
		pages[k].visible = k == name_
	page = name_
	# главное меню — живая сцена без размытия; остальное — поверх размытого кадра
	blur_bg.visible = name_ != "main"
	dim_bg.visible = name_ != "main" and _back_page == "main" and name_ != "pause"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var c: Control = pages[name_]
	c.modulate.a = 0.0
	_page_tween = create_tween()
	var tw := _page_tween
	tw.tween_property(c, "modulate:a", 1.0, 0.22)
	if name_ == "settings":
		_refresh_quality()
	if name_ == "main" and restore:
		_logo.appear = 1.0
	elif name_ == "main":
		_logo.appear = 0.0
		tw.parallel().tween_property(_logo, "appear", 1.0, 0.9)
	await get_tree().process_frame
	if page != name_ or tw != _page_tween:
		return
	if restore and is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
		return
	var first := _first_button(pages[name_])
	if first:
		first.grab_focus()


func _first_button(n: Node) -> Button:
	for c in n.get_children():
		if c is CanvasItem and not c.visible:
			continue
		if c is Button and not c.disabled and c.focus_mode != Control.FOCUS_NONE:
			return c
		var r := _first_button(c)
		if r:
			return r
	return null


func is_open() -> bool:
	return page != ""


func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		return
	if page in ["settings", "controls"]:
		show_page(_back_page)
		get_viewport().set_input_as_handled()
	elif page == "pause":
		set_paused(false)
		get_viewport().set_input_as_handled()
