class_name Hud
extends CanvasLayer
## Интерфейс эпизода: диалоги по рации, задача, подсказка клавиши, тетрадь с законом Ома,
## показания тока, затемнения и экран «Эпизод пройден». Всё строится кодом.

signal dialog_finished
signal end_restart

const C_PANEL := Color(0.035, 0.045, 0.085, 0.78)
const C_EDGE := Color(1.0, 1.0, 1.0, 0.09)
const C_AMBER := Color(1.0, 0.72, 0.25)
const C_TEXT := Color(0.94, 0.95, 0.98)
const C_DIM := Color(0.66, 0.70, 0.80)
const C_INK := Color(0.12, 0.2, 0.55)

var font: FontVariation
var font_bold: FontVariation
var font_hand: FontVariation
var font_mono: FontFile

var root: Control
var task_panel: PanelContainer
var task_caption: Label
var task_label: Label
var prompt_box: PanelContainer
var prompt_key: Label
var prompt_text: Label
var dialog_panel: PanelContainer
var dialog_name: Label
var dialog_text: RichTextLabel
var dialog_next: Label
var portrait: Control
var fade_rect: ColorRect
var notebook: Control
var meter: PanelContainer
var meter_value: Label
var meter_caption: Label
var title_box: VBoxContainer
var toast: Label
var end_screen: Control
var end_stats: Label

var notebook_unlocked := false
var dialog_active := false

var _queue: Array = []
var _speaker := ""
var _chars_per_sec := 48.0
var _line_done_t := 0.0
var _hold := 2.4
var _prompt_tween: Tween
var _task_tween: Tween


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_make_fonts()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)
	_build_task()
	_build_prompt()
	_build_dialog()
	_build_meter()
	_build_notebook()
	_build_title()
	_build_toast()
	_build_end()
	fade_rect = ColorRect.new()
	fade_rect.color = Color.BLACK
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)


# ------------------------------------------------------------------ шрифты, тема

func _make_fonts() -> void:
	var base: FontFile = load("res://assets/fonts/Inter.woff2")
	font = FontVariation.new()
	font.base_font = base
	font.variation_opentype = {"wght": 480}
	font_bold = FontVariation.new()
	font_bold.base_font = base
	font_bold.variation_opentype = {"wght": 760}
	font_hand = FontVariation.new()
	font_hand.base_font = base
	font_hand.variation_opentype = {"wght": 560}
	font_hand.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.18, 1), Vector2.ZERO)
	font_mono = load("res://assets/fonts/DejaVuSansMono.woff2")


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 22
	t.set_color("font_color", "Label", C_TEXT)
	t.set_color("default_color", "RichTextLabel", C_TEXT)
	return t


func _panel_style(bg := C_PANEL, radius := 16, pad := 18) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(1)
	s.border_color = C_EDGE
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 18
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.7
	s.content_margin_bottom = pad * 0.7
	return s


func _label(text: String, size: int, color := C_TEXT, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if f:
		l.add_theme_font_override("font", f)
	return l


# ------------------------------------------------------------------ задача

func _build_task() -> void:
	task_panel = PanelContainer.new()
	task_panel.add_theme_stylebox_override("panel", _panel_style(C_PANEL, 14, 18))
	task_panel.position = Vector2(36, 32)
	task_panel.custom_minimum_size = Vector2(380, 0)
	task_panel.modulate.a = 0.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	task_caption = _label("ЗАДАЧА", 14, C_AMBER, font_bold)
	task_label = _label("", 21, C_TEXT)
	task_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	task_label.custom_minimum_size = Vector2(380, 0)
	v.add_child(task_caption)
	v.add_child(task_label)
	task_panel.add_child(v)
	root.add_child(task_panel)


func set_task(text: String) -> void:
	if _task_tween:
		_task_tween.kill()
	_task_tween = create_tween()
	if task_panel.modulate.a > 0.01 and task_label.text != "":
		task_caption.text = "ГОТОВО ✓"
		Sfx.play("ui_select", -8.0, 0.0, 1.3)
		task_caption.add_theme_color_override("font_color", Color(0.45, 1.0, 0.55))
		_task_tween.tween_property(task_panel, "modulate:a", 0.0, 0.35).set_delay(0.5)
	_task_tween.tween_callback(func():
		task_caption.text = "ЗАДАЧА"
		task_caption.add_theme_color_override("font_color", C_AMBER)
		task_label.text = text
		task_panel.position.x = 16)
	_task_tween.tween_property(task_panel, "modulate:a", 1.0 if text != "" else 0.0, 0.4)
	_task_tween.parallel().tween_property(task_panel, "position:x", 36.0, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------ подсказка клавиши

func _build_prompt() -> void:
	prompt_box = PanelContainer.new()
	prompt_box.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.045, 0.085, 0.7), 24, 14))
	prompt_box.modulate.a = 0.0
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var key := PanelContainer.new()
	var ks := StyleBoxFlat.new()
	ks.bg_color = Color(0.96, 0.96, 0.98)
	ks.set_corner_radius_all(8)
	ks.content_margin_left = 11
	ks.content_margin_right = 11
	ks.content_margin_top = 2
	ks.content_margin_bottom = 3
	ks.shadow_color = Color(0, 0, 0, 0.4)
	ks.shadow_size = 3
	ks.shadow_offset = Vector2(0, 2)
	key.add_theme_stylebox_override("panel", ks)
	prompt_key = _label("E", 20, Color(0.08, 0.09, 0.14), font_bold)
	key.add_child(prompt_key)
	prompt_text = _label("", 21)
	h.add_child(key)
	h.add_child(prompt_text)
	prompt_box.add_child(h)
	root.add_child(prompt_box)


func show_prompt(key: String, text: String) -> void:
	if prompt_text.text == text and prompt_key.text == key and prompt_box.modulate.a > 0.5:
		return
	prompt_key.text = key
	prompt_text.text = text
	await get_tree().process_frame
	var vs := root.get_viewport_rect().size
	prompt_box.position = Vector2((vs.x - prompt_box.size.x) * 0.5, vs.y - 300)
	if _prompt_tween:
		_prompt_tween.kill()
	_prompt_tween = create_tween()
	_prompt_tween.tween_property(prompt_box, "modulate:a", 1.0, 0.18)


func hide_prompt() -> void:
	if prompt_box.modulate.a <= 0.01:
		return
	if _prompt_tween:
		_prompt_tween.kill()
	_prompt_tween = create_tween()
	_prompt_tween.tween_property(prompt_box, "modulate:a", 0.0, 0.15)
	_prompt_tween.tween_callback(func(): prompt_text.text = "")


# ------------------------------------------------------------------ диалог

class Portrait extends Control:
	## Дед Ом на связи: значок «Ω» в кружке и волны рации.
	var talk := 0.0
	var f: Font

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 4.0
		draw_circle(c, r + 3.0, Color(1.0, 0.72, 0.25, 0.25))
		draw_circle(c, r, Color(0.98, 0.62, 0.16))
		draw_circle(c + Vector2(-r * 0.25, -r * 0.3), r * 0.55, Color(1.0, 0.78, 0.38, 0.6))
		var fs := int(r * 1.25)
		var w := f.get_string_size("Ω", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, c + Vector2(-w * 0.5, fs * 0.36), "Ω", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.16, 0.08, 0.02))
		for i in 3:
			var a := 0.25 + 0.75 * clampf(talk - i * 0.3, 0.0, 1.0)
			draw_arc(c + Vector2(r * 0.62, -r * 0.62), 6.0 + i * 5.0, -PI * 0.5, 0.0, 12, Color(1, 0.9, 0.7, a * 0.8), 2.5)

	func _process(_d: float) -> void:
		queue_redraw()


func _build_dialog() -> void:
	dialog_panel = PanelContainer.new()
	dialog_panel.add_theme_stylebox_override("panel", _panel_style(C_PANEL, 20, 22))
	dialog_panel.modulate.a = 0.0
	dialog_panel.custom_minimum_size = Vector2(1060, 150)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	portrait = Portrait.new()
	(portrait as Portrait).f = font_bold
	portrait.custom_minimum_size = Vector2(104, 104)
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	dialog_name = _label("ДЕД ОМ · по рации", 16, C_AMBER, font_bold)
	dialog_text = RichTextLabel.new()
	dialog_text.bbcode_enabled = true
	dialog_text.fit_content = true
	dialog_text.scroll_active = false
	dialog_text.add_theme_font_size_override("normal_font_size", 25)
	dialog_text.add_theme_font_size_override("bold_font_size", 25)
	dialog_text.add_theme_font_override("bold_font", font_bold)
	dialog_text.custom_minimum_size = Vector2(880, 70)
	dialog_next = _label("Enter ▸", 15, C_DIM)
	dialog_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dialog_next.modulate.a = 0.0
	v.add_child(dialog_name)
	v.add_child(dialog_text)
	v.add_child(dialog_next)
	h.add_child(portrait)
	h.add_child(v)
	dialog_panel.add_child(h)
	root.add_child(dialog_panel)


## Поставить реплики в очередь. Возвращает сигнал окончания всего блока.
func say(lines: Array, speaker := "ДЕД ОМ · по рации") -> Signal:
	for l in lines:
		_queue.append([speaker, str(l)])
	if not dialog_active:
		_next_line()
	return dialog_finished


func skip_all() -> void:
	_queue.clear()
	_close_dialog()


func _next_line() -> void:
	if _queue.is_empty():
		_close_dialog()
		return
	var item: Array = _queue.pop_front()
	_speaker = item[0]
	dialog_name.text = _speaker
	dialog_text.text = item[1]
	dialog_text.visible_characters = 0
	dialog_next.modulate.a = 0.0
	_line_done_t = -1.0
	_hold = clampf(1.6 + dialog_text.get_total_character_count() * 0.035, 2.2, 6.5)
	Sfx.play("radio", -14.0 if dialog_active else -6.0, 0.03)
	if not dialog_active:
		dialog_active = true
		_place_dialog()
		var tw := create_tween()
		dialog_panel.position.y += 30
		tw.tween_property(dialog_panel, "modulate:a", 1.0, 0.25)
		tw.parallel().tween_property(dialog_panel, "position:y", dialog_panel.position.y - 30, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _place_dialog() -> void:
	var vs := root.get_viewport_rect().size
	dialog_panel.position = Vector2((vs.x - dialog_panel.custom_minimum_size.x) * 0.5, vs.y - 230)


func _close_dialog() -> void:
	if not dialog_active:
		return
	dialog_active = false
	var tw := create_tween()
	tw.tween_property(dialog_panel, "modulate:a", 0.0, 0.25)
	dialog_finished.emit()


func _process(delta: float) -> void:
	if dialog_active:
		var total := dialog_text.get_total_character_count()
		if dialog_text.visible_characters < total:
			dialog_text.visible_characters = mini(total, dialog_text.visible_characters + maxi(1, int(_chars_per_sec * delta + 0.5)))
			(portrait as Portrait).talk = fmod(Time.get_ticks_msec() * 0.004, 1.6)
		else:
			(portrait as Portrait).talk = lerpf((portrait as Portrait).talk, 0.0, delta * 4.0)
			if _line_done_t < 0.0:
				_line_done_t = 0.0
			_line_done_t += delta
			dialog_next.modulate.a = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
			if _line_done_t > _hold:
				_next_line()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("advance") and dialog_active:
		if dialog_text.visible_characters < dialog_text.get_total_character_count():
			dialog_text.visible_characters = -1
		else:
			_next_line()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("notebook") and notebook_unlocked and not end_screen.visible:
		show_notebook(notebook.modulate.a < 0.5)
		get_viewport().set_input_as_handled()
	elif end_screen.visible and event.is_action_pressed("advance"):
		end_restart.emit()


# ------------------------------------------------------------------ показания тока

func _build_meter() -> void:
	meter = PanelContainer.new()
	meter.add_theme_stylebox_override("panel", _panel_style(Color(0.02, 0.03, 0.05, 0.85), 18, 22))
	meter.modulate.a = 0.0
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	meter_caption = _label("ТОК ЧЕРЕЗ СВЕТОДИОД", 14, C_DIM, font_bold)
	meter_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meter_value = _label("", 54, C_TEXT, font_mono)
	meter_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(meter_caption)
	v.add_child(meter_value)
	meter.add_child(v)
	root.add_child(meter)


## verdict: -1 мало, 0 норма, 1 слишком много
func show_current(text: String, verdict: int, formula := "") -> void:
	var col := Color(0.45, 1.0, 0.55) if verdict == 0 else (Color(1.0, 0.35, 0.25) if verdict > 0 else Color(1.0, 0.8, 0.3))
	meter_value.text = text
	meter_value.add_theme_color_override("font_color", col)
	meter_caption.text = "ТОК ЧЕРЕЗ СВЕТОДИОД" + ("\n" + formula if formula != "" else "")
	await get_tree().process_frame
	var vs := root.get_viewport_rect().size
	meter.position = Vector2((vs.x - meter.size.x) * 0.5, 40)
	var tw := create_tween()
	meter.scale = Vector2(0.9, 0.9)
	meter.pivot_offset = meter.size * 0.5
	tw.tween_property(meter, "modulate:a", 1.0, 0.2)
	tw.parallel().tween_property(meter, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(meter, "modulate:a", 0.0, 0.6).set_delay(5.0)


# ------------------------------------------------------------------ тетрадь

class Notebook extends Control:
	## Листок в клетку из тетради: закон Ома для светодиода и цветные полоски резисторов.
	var hand: Font
	var bold: Font
	var mono: Font

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(10, 14, w, h), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(0, 0, w, h), Color(0.97, 0.96, 0.91))
		var cell := 26.0
		var y := cell
		while y < h:
			draw_line(Vector2(0, y), Vector2(w, y), Color(0.55, 0.68, 0.85, 0.35), 1.0)
			y += cell
		var x := cell
		while x < w:
			draw_line(Vector2(x, 0), Vector2(x, h), Color(0.55, 0.68, 0.85, 0.22), 1.0)
			x += cell
		draw_line(Vector2(w - 70, 0), Vector2(w - 70, h), Color(0.9, 0.3, 0.3, 0.55), 2.0)
		for i in 6:
			draw_circle(Vector2(26, 60 + i * (h - 120) / 5.0), 9.0, Color(0.85, 0.84, 0.8))
		var ink := Color(0.12, 0.2, 0.55)
		var red := Color(0.75, 0.12, 0.1)
		_t("Закон Ома", Vector2(70, 72), 40, red, hand)
		_t("I = U / R", Vector2(70, 142), 52, ink, bold)
		_t("ток = напряжение : сопротивление", Vector2(330, 136), 21, ink, hand)
		_t("Батарейки:  2 × 1,5 В = 3 В", Vector2(70, 206), 25, ink, hand)
		_t("Светодиод сам забирает 1,2 В", Vector2(70, 246), 25, ink, hand)
		_t("→ на резистор остаётся 3 − 1,2 = 1,8 В", Vector2(70, 286), 25, ink, hand)
		_t("Светодиоду нужно ≈ 20 мА = 0,02 А", Vector2(70, 326), 25, ink, hand)
		_t("R = 1,8 В : 0,02 А = ?", Vector2(70, 380), 34, red, hand)
		_t("Запасные резисторы (полоски = номинал):", Vector2(70, 440), 21, ink, hand)
		var rows := [["10 Ом", ["brown", "black", "black", "gold"]], ["100 Ом", ["brown", "black", "brown", "gold"]],
			["1000 Ом", ["brown", "black", "red", "gold"]]]
		for i in rows.size():
			_resistor(Vector2(90 + i * 230, 480), rows[i][1])
			_t(rows[i][0], Vector2(100 + i * 230, 548), 24, ink, hand)
		_t("Tab — закрыть", Vector2(w - 230, h - 22), 18, Color(0.4, 0.4, 0.45), hand)

	func _t(s: String, p: Vector2, fs: int, c: Color, f: Font) -> void:
		draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)

	func _resistor(p: Vector2, bands: Array) -> void:
		var cols := {"brown": Color(0.42, 0.22, 0.09), "black": Color(0.06, 0.06, 0.07), "red": Color(0.8, 0.1, 0.08),
			"gold": Color(0.85, 0.66, 0.25)}
		draw_line(p + Vector2(-20, 22), p + Vector2(200, 22), Color(0.55, 0.55, 0.58), 4.0)
		draw_rect(Rect2(p + Vector2(20, 2), Vector2(140, 40)), Color(0.86, 0.73, 0.52))
		draw_circle(p + Vector2(22, 22), 20, Color(0.86, 0.73, 0.52))
		draw_circle(p + Vector2(158, 22), 20, Color(0.86, 0.73, 0.52))
		var xs := [34, 58, 82, 136]
		for i in 4:
			draw_rect(Rect2(p + Vector2(xs[i], 2), Vector2(12, 40)), cols[bands[i]])


func _build_notebook() -> void:
	notebook = Notebook.new()
	(notebook as Notebook).hand = font_hand
	(notebook as Notebook).bold = font_bold
	(notebook as Notebook).mono = font_mono
	notebook.size = Vector2(820, 620)
	notebook.modulate.a = 0.0
	notebook.visible = false
	notebook.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(notebook)


func show_notebook(on: bool) -> void:
	Sfx.play("notebook", -4.0, 0.05)
	var vs := root.get_viewport_rect().size
	notebook.visible = true
	notebook.pivot_offset = notebook.size * 0.5
	var tw := create_tween()
	if on:
		notebook.position = Vector2((vs.x - notebook.size.x) * 0.5, (vs.y - notebook.size.y) * 0.5 - 40 + 60)
		notebook.rotation = deg_to_rad(-4.0)
		tw.tween_property(notebook, "modulate:a", 1.0, 0.25)
		tw.parallel().tween_property(notebook, "position:y", notebook.position.y - 60, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(notebook, "rotation", deg_to_rad(-1.5), 0.35)
	else:
		tw.tween_property(notebook, "modulate:a", 0.0, 0.2)
		tw.tween_callback(func(): notebook.visible = false)


# ------------------------------------------------------------------ титр, тост

func _build_title() -> void:
	title_box = VBoxContainer.new()
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := _label("КРОХИ", 132, Color(1.0, 0.78, 0.35), font_bold)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_constant_override("outline_size", 0)
	t.add_theme_color_override("font_shadow_color", Color(1.0, 0.45, 0.1, 0.55))
	t.add_theme_constant_override("shadow_offset_x", 0)
	t.add_theme_constant_override("shadow_offset_y", 0)
	t.add_theme_constant_override("shadow_outline_size", 28)
	var s := _label("Эпизод 1 · Пульт", 34, C_TEXT)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_box.add_child(t)
	title_box.add_child(s)
	title_box.modulate.a = 0.0
	root.add_child(title_box)


func show_title(hold := 2.6) -> void:
	var tw := create_tween()
	tw.tween_property(title_box, "modulate:a", 1.0, 1.0)
	tw.tween_property(title_box, "modulate:a", 0.0, 1.2).set_delay(hold)


func _build_toast() -> void:
	toast = _label("", 22, C_TEXT)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.position.y = 150
	toast.modulate.a = 0.0
	toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	toast.add_theme_constant_override("shadow_outline_size", 8)
	root.add_child(toast)


func show_toast(text: String, hold := 2.2) -> void:
	toast.text = text
	await get_tree().process_frame
	var vs := root.get_viewport_rect().size
	toast.position = Vector2((vs.x - toast.size.x) * 0.5, 150)
	var tw := create_tween()
	tw.tween_property(toast, "modulate:a", 1.0, 0.2)
	tw.tween_property(toast, "modulate:a", 0.0, 0.5).set_delay(hold)


# ------------------------------------------------------------------ затемнение

func fade_to(alpha: float, time := 0.6) -> Signal:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", alpha, time)
	return tw.finished


# ------------------------------------------------------------------ финальный экран

func _build_end() -> void:
	end_screen = Control.new()
	end_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_screen.visible = false
	end_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.01, 0.015, 0.04, 0.78)
	end_screen.add_child(bg)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	var a := _label("ЭПИЗОД 1 ПРОЙДЕН", 72, Color(1.0, 0.78, 0.35), font_bold)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	a.add_theme_color_override("font_shadow_color", Color(1.0, 0.45, 0.1, 0.5))
	a.add_theme_constant_override("shadow_outline_size", 22)
	var b := _label("Мультики включились. Малыш спит спокойно.", 28, C_TEXT)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_stats = _label("", 24, C_DIM)
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var f := _label("I = U / R   ·   (3 В − 1,2 В) / 100 Ом = 18 мА", 30, C_AMBER, font_bold)
	f.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var r := _label("Enter — сыграть ещё раз", 20, C_DIM)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for n in [a, b, f, end_stats, r]:
		v.add_child(n)
	end_screen.add_child(v)
	root.add_child(end_screen)


func show_end(stats: String) -> void:
	end_stats.text = stats
	end_screen.visible = true
	end_screen.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(end_screen, "modulate:a", 1.0, 1.2)
