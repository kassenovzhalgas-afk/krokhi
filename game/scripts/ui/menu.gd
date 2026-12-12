class_name Menu
extends CanvasLayer
## Главное меню, пауза, настройки и «Как играть». Строится кодом в стиле HUD.

signal play_pressed

const C_AMBER := Color(1.0, 0.72, 0.25)
const C_TEXT := Color(0.94, 0.95, 0.98)
const C_DIM := Color(0.66, 0.70, 0.80)
const QUALITY_NAMES := ["Низкое", "Среднее", "Высокое", "Ультра"]

var font: FontVariation
var font_bold: FontVariation
var root: Control
var dim_bg: ColorRect
var pages := {}
var page := ""
var paused := false
var _back_page := "main"
var _quality_label: Label


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = UiKit.font(520)
	font_bold = UiKit.font(800, 2)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# корень меню виден всегда — он не должен ловить мышь (иначе камера не крутится)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	dim_bg = ColorRect.new()
	dim_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim_bg.color = Color(0.03, 0.02, 0.07, 0.6)
	root.add_child(dim_bg)
	_build_main()
	_build_pause()
	_build_settings()
	_build_controls()
	hide_all()


# ------------------------------------------------------------------ стиль

func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 24
	t.set_color("font_color", "Label", C_TEXT)
	# пункты меню как в больших играх: без рамок; выбранный — янтарная полоса слева и мягкая подсветка
	var normal := _box(Color(1, 1, 1, 0.0), Color(0, 0, 0, 0), 0)
	var hover := _box(Color(1.0, 0.71, 0.24, 0.13), C_AMBER, 4)
	var pressed := _box(Color(1.0, 0.71, 0.24, 0.28), Color(1.0, 0.84, 0.5), 4)
	for st in ["normal", "disabled"]:
		t.set_stylebox(st, "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("focus", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_color("font_color", "Button", Color(C_TEXT, 0.82))
	t.set_color("font_hover_color", "Button", Color(1.0, 0.87, 0.62))
	t.set_color("font_focus_color", "Button", Color(1.0, 0.87, 0.62))
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_font("font", "Button", UiKit.font(640))
	t.set_font_size("font_size", "Button", 28)
	# ползунки
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_AMBER
	fill.set_corner_radius_all(4)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var knob := _knob()
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)
	return t


func _knob() -> ImageTexture:
	var img := Image.create(26, 26, false, Image.FORMAT_RGBA8)
	for y in 26:
		for x in 26:
			var d := Vector2(x - 12.5, y - 12.5).length()
			var a := clampf(12.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _box(bg: Color, border: Color, left := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.corner_radius_top_right = 14
	s.corner_radius_bottom_right = 14
	s.corner_radius_top_left = 3
	s.corner_radius_bottom_left = 3
	s.border_width_left = left
	s.border_color = border
	s.anti_aliasing = true
	s.content_margin_left = 26
	s.content_margin_right = 28
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var s := UiKit.panel(UiKit.INK_DEEP, 26, 44.0)
	s.shadow_size = 30
	s.shadow_color = Color(0, 0, 0.02, 0.5)
	p.add_theme_stylebox_override("panel", s)
	return p


func _label(text: String, size: int, color := C_TEXT, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if f:
		l.add_theme_font_override("font", f)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(380, 58)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func():
		Sfx.play("ui_select", -6.0)
		cb.call())
	b.mouse_entered.connect(func():
		b.grab_focus())
	b.focus_entered.connect(func():
		Sfx.play("ui_select", -20.0, 0.0, 1.5))
	return b


func _center(c: Control) -> CenterContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.add_child(c)
	return cc


func _add_page(name_: String, c: Control) -> void:
	c.visible = false
	root.add_child(c)
	pages[name_] = c


# ------------------------------------------------------------------ главное меню

func _build_main() -> void:
	var page_root := Control.new()
	page_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	page_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = 120
	v.offset_right = 720
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	var t := _label("КРОХИ", 140, Color(1.0, 0.8, 0.4), UiKit.font(880, 10))
	t.add_theme_color_override("font_shadow_color", Color(1.0, 0.45, 0.1, 0.5))
	t.add_theme_constant_override("shadow_offset_x", 0)
	t.add_theme_constant_override("shadow_offset_y", 0)
	t.add_theme_constant_override("shadow_outline_size", 30)
	var s := UiKit.caption("Эпизод 1  ·  Пульт", 22, C_TEXT)
	var tag := _label("Маленькие мастера чинят большие вещи — изнутри.", 22, C_DIM)
	v.add_child(t)
	v.add_child(s)
	v.add_child(tag)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 40)
	v.add_child(gap)
	var play := _button("Играть", func(): _on_play())
	play.name = "Play"
	v.add_child(play)
	v.add_child(_button("Как играть", func(): show_page("controls", "main")))
	v.add_child(_button("Настройки", func(): show_page("settings", "main")))
	v.add_child(_button("Выход", func(): get_tree().quit()))
	for b in v.get_children():
		if b is Button:
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page_root.add_child(v)
	var picker := HeroPicker.new()
	picker.name = "HeroPicker"
	page_root.add_child(picker)
	picker.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	picker.offset_left = -810
	picker.offset_right = -210
	picker.offset_top = -406
	picker.offset_bottom = 406
	var foot := _label("NIS GameJam 2026 · Godot 4.8 · вся графика и звук сделаны в рамках джема", 18, Color(0.6, 0.64, 0.74, 0.8))
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.position = Vector2(120, -70)
	foot.anchor_top = 1.0
	foot.anchor_bottom = 1.0
	foot.offset_top = -70
	foot.offset_left = 120
	page_root.add_child(foot)
	_add_page("main", page_root)


func _on_play() -> void:
	var picker: Node = pages["main"].get_node_or_null("HeroPicker")
	if picker:
		picker.queue_free()
	hide_all()
	play_pressed.emit()


# ------------------------------------------------------------------ пауза

func _build_pause() -> void:
	var p := _panel()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var t := _label("ПАУЗА", 44, C_AMBER, font_bold)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var resume := _button("Продолжить", func(): set_paused(false))
	resume.name = "Resume"
	v.add_child(resume)
	v.add_child(_button("Как играть", func(): show_page("controls", "pause")))
	v.add_child(_button("Настройки", func(): show_page("settings", "pause")))
	v.add_child(_button("Начать эпизод заново", func(): _restart(true)))
	v.add_child(_button("Главное меню", func(): _restart(false)))
	v.add_child(_button("Выйти из игры", func(): get_tree().quit()))
	p.add_child(v)
	_add_page("pause", _center(p))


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
		show_page("pause")
		Sfx.set_music_volume(-20.0, 0.3)
	else:
		hide_all()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Sfx.set_music_volume(-11.0, 0.6)


# ------------------------------------------------------------------ настройки

func _build_settings() -> void:
	var p := _panel()
	p.custom_minimum_size = Vector2(760, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	var t := _label("НАСТРОЙКИ", 40, C_AMBER, font_bold)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	# качество
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 12)
	var ql := _label("Графика", 24)
	ql.custom_minimum_size = Vector2(250, 0)
	qrow.add_child(ql)
	var left := _button("◀", func(): _step_quality(-1))
	left.custom_minimum_size = Vector2(64, 54)
	var right := _button("▶", func(): _step_quality(1))
	right.custom_minimum_size = Vector2(64, 54)
	_quality_label = _label("", 24, C_TEXT, font_bold)
	_quality_label.custom_minimum_size = Vector2(200, 0)
	_quality_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	qrow.add_child(left)
	qrow.add_child(_quality_label)
	qrow.add_child(right)
	v.add_child(qrow)
	v.add_child(_slider_row("Музыка", "music"))
	v.add_child(_slider_row("Звуки", "sfx"))
	v.add_child(_slider_row("Фон комнаты", "ambience"))
	v.add_child(_slider_row("Мышь", "mouse", 0.3, 2.5))
	var fs := CheckButton.new()
	fs.text = "Полный экран"
	fs.add_theme_font_size_override("font_size", 24)
	fs.button_pressed = Game.settings["fullscreen"]
	fs.toggled.connect(func(on: bool):
		Game.settings["fullscreen"] = on
		Game.apply_settings()
		Game.save_settings())
	v.add_child(fs)
	var hint := _label("Если игра подтормаживает — поставь графику «Низкое».", 18, C_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	var back := _button("Назад", func(): show_page(_back_page))
	back.name = "Back"
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(back)
	p.add_child(v)
	_add_page("settings", _center(p))
	_refresh_quality()


func _slider_row(text: String, key: String, lo := 0.0, hi := 1.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := _label(text, 24)
	l.custom_minimum_size = Vector2(250, 0)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.value = float(Game.settings[key])
	s.custom_minimum_size = Vector2(380, 40)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(val: float):
		Game.settings[key] = val
		Game.apply_settings()
		if key == "mouse":
			var main := get_tree().current_scene
			if main and main.get("rig"):
				main.rig.mouse_sensitivity = 0.0024 * val)
	s.drag_ended.connect(func(_c: bool): Game.save_settings())
	row.add_child(l)
	row.add_child(s)
	return row


func _step_quality(d: int) -> void:
	Game.set_quality(posmod(Game.quality + d, 4))
	Game.save_settings()
	_refresh_quality()


func _refresh_quality() -> void:
	_quality_label.text = QUALITY_NAMES[Game.quality]


# ------------------------------------------------------------------ управление

func _build_controls() -> void:
	var p := _panel()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	var t := _label("КАК ИГРАТЬ", 40, C_AMBER, font_bold)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var story := _label("Ты — кроха-мастер размером с рисинку. Пульт от телевизора сломался,\nи чинить его нужно изнутри: паяльником, проводами и законом Ома.", 20, C_DIM)
	story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(story)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 8)
	var rows := [
		["W A S D", "ходить"], ["Мышь", "крутить камеру"], ["Колёсико", "приблизить / отдалить камеру"], ["Пробел", "прыжок"],
		["E", "взять · припаять · выпаять"], ["Q", "бросить то, что несёшь"], ["Tab", "тетрадь с законом Ома"],
		["H", "подсказка"], ["Enter / клик", "следующая реплика"], ["Esc", "пауза"],
	]
	for r in rows:
		var k := _label(r[0], 24, C_AMBER, font_bold)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		k.custom_minimum_size = Vector2(230, 0)
		grid.add_child(k)
		grid.add_child(_label(r[1], 24))
	v.add_child(grid)
	var pad := _label("Геймпад тоже работает: стик — ходить, A — прыжок, X — действие, B — бросить, крестовина вверх/вниз — камера.", 18, C_DIM)
	pad.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(pad)
	var back := _button("Назад", func(): show_page(_back_page))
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
	page = ""


func show_page(name_: String, back := "") -> void:
	if back != "":
		_back_page = back
	for k in pages:
		pages[k].visible = k == name_
	page = name_
	dim_bg.visible = name_ != "main"
	if name_ == "main":
		dim_bg.visible = true
		dim_bg.color = Color(0.01, 0.015, 0.04, 0.35)
	else:
		dim_bg.color = Color(0.01, 0.015, 0.04, 0.62)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().process_frame
	var first := _first_button(pages[name_])
	if first:
		first.grab_focus()


func _first_button(n: Node) -> Button:
	for c in n.get_children():
		if c is Button and c.text != "◀":
			return c
		var r := _first_button(c)
		if r:
			return r
	return null


func is_open() -> bool:
	return page != ""


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	if page in ["settings", "controls"]:
		show_page(_back_page)
		get_viewport().set_input_as_handled()
	elif page == "pause":
		set_paused(false)
		get_viewport().set_input_as_handled()
