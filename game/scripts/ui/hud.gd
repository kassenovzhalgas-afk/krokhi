class_name Hud
extends CanvasLayer
## Интерфейс эпизода в духе больших приключенческих игр:
##   слева сверху — живой портрет Крохи, имя и шкала шагов ремонта;
##   справа сверху — задача с жёлтым «!» и расстоянием до цели в миллиметрах;
##   слева снизу — клавиши; справа снизу — круглая мини-карта платы;
##   по центру — подсказка действия, диалоги Деда Ома по рации, мультиметр с током.
## Плюс тетрадь с законом Ома, титр, тосты, затемнение и экран «Эпизод пройден». Всё строится кодом.

signal dialog_finished
signal end_restart

const STEPS := ["Провод", "Резистор", "Замена", "Питание"]

var root: Control
var game_ui: Control          # всё «игровое» (портрет, задача, клавиши, карта) — прячется в меню и катсценах
var portrait: HeroPortrait
var step_bar: StepBar
var step_label: Label
var quest_panel: PanelContainer
var quest_icon: QuestIcon
var quest_caption: Label
var quest_dist: Label
var task_label: Label
var hints: KeyHints
var minimap: MiniMap
var prompt_box: PanelContainer
var prompt_key: KeyCap
var prompt_text: Label
var dialog_panel: PanelContainer
var dialog_name: Label
var dialog_text: RichTextLabel
var dialog_next: Label
var speaker: SpeakerBadge
var fade_rect: ColorRect
var notebook: Control
var meter: PanelContainer
var meter_value: Label
var meter_caption: Label
var meter_formula: Label
var meter_scale: MeterScale
var title_box: Control
var toast: PanelContainer
var toast_label: Label
var end_screen: Control
var end_stats: Label

var notebook_unlocked := false:
	set(v):
		notebook_unlocked = v
		if hints:
			_refresh_hints()
var dialog_active := false

# ссылки на игру (bind из main.gd)
var hero: Node3D
var rig: Node3D
var level: Node3D
var episode: Node

var _queue: Array = []
var _speaker := ""
var _chars_per_sec := 48.0
var _line_done_t := 0.0
var _hold := 2.4
var _prompt_tween: Tween
var _task_tween: Tween
var _game_alpha := 0.0
var _dist_t := 0.0
var _step := -1


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# в HUD нет кнопок: ни один его элемент не должен перехватывать мышь
	get_tree().node_added.connect(func(n: Node):
		if n is Control and is_ancestor_of(n):
			(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)
	game_ui = Control.new()
	game_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	game_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_ui.modulate.a = 0.0
	root.add_child(game_ui)
	_build_player()
	_build_quest()
	_build_hints()
	_build_minimap()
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


## Ссылки на героя, камеру, уровень и эпизод — для карты, расстояния и шагов.
func bind(main: Node) -> void:
	hero = main.hero
	rig = main.rig
	level = main.level
	episode = main.episode
	minimap.hud = self


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = UiKit.font(520)
	t.default_font_size = 22
	t.set_color("font_color", "Label", UiKit.CREAM)
	t.set_color("default_color", "RichTextLabel", UiKit.CREAM)
	return t


func _anchor(c: Control, preset: int, off: Vector2, sz: Vector2) -> void:
	## Прикрепить к углу экрана с отступом (работает при любом соотношении сторон).
	c.set_anchors_preset(preset)
	c.custom_minimum_size = sz
	c.size = sz
	var ax := c.anchor_left
	var ay := c.anchor_top
	c.offset_left = off.x - sz.x * ax
	c.offset_top = off.y - sz.y * ay
	c.offset_right = c.offset_left + sz.x
	c.offset_bottom = c.offset_top + sz.y
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN if ax > 0.5 else Control.GROW_DIRECTION_END
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN if ay > 0.5 else Control.GROW_DIRECTION_END


# ================================================================== карточка героя

class StepBar extends Control:
	## Капсула из 4 сегментов: пройденные — зелёные с бликом, текущий — «дышит».
	var steps := 4
	var done := 0
	var _t := 0.0
	var _shown := 0.0

	func _process(delta: float) -> void:
		_t += delta
		_shown = move_toward(_shown, float(done), delta * 2.5)
		queue_redraw()

	func _draw() -> void:
		var h := size.y
		UiKit.round_rect(self, Rect2(Vector2.ZERO, size), h * 0.5, Color(0.0, 0.0, 0.03, 0.55))
		var inner := Rect2(Vector2(3, 3), size - Vector2(6, 6))
		var gap := 4.0
		var sw := (inner.size.x - gap * (steps - 1)) / steps
		var ir := inner.size.y * 0.5
		for i in steps:
			var r := Rect2(inner.position + Vector2(i * (sw + gap), 0), Vector2(sw, inner.size.y))
			var corners := Vector4(3, 3, 3, 3)
			if i == 0:
				corners = Vector4(ir, 3, 3, ir)
			elif i == steps - 1:
				corners = Vector4(3, ir, ir, 3)
			UiKit.round_rect(self, r, 3, Color(1, 1, 1, 0.07), corners)
			var fill := clampf(_shown - i, 0.0, 1.0)
			if fill > 0.0:
				var fr := Rect2(r.position, Vector2(r.size.x * fill, r.size.y))
				UiKit.round_rect(self, fr, 3, UiKit.GREEN, corners)
				UiKit.round_rect(self, Rect2(fr.position + Vector2(3, 2), Vector2(maxf(0.0, fr.size.x - 6), 3)), 1.5, Color(1, 1, 1, 0.45))
			elif i == done:
				var a := 0.18 + 0.16 * (0.5 + 0.5 * sin(_t * 4.0))
				UiKit.round_rect(self, r, 3, Color(UiKit.GREEN, a), corners)


func _build_player() -> void:
	var card := Control.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(card, Control.PRESET_TOP_LEFT, Vector2(34, 28), Vector2(460, 128))
	game_ui.add_child(card)
	var plate := Plate.new()
	plate.position = Vector2(52, 14)
	plate.size = Vector2(408, 102)
	card.add_child(plate)
	portrait = HeroPortrait.new()
	portrait.position = Vector2(0, 4)
	portrait.size = Vector2(116, 116)
	card.add_child(portrait)
	var badge := Badge.new()
	badge.position = Vector2(84, 88)
	badge.size = Vector2(34, 34)
	card.add_child(badge)
	var name_l := UiKit.label(Game.hero_name().to_upper(), 30, UiKit.CREAM, UiKit.font(820, 2))
	name_l.name = "HeroName"
	Game.hero_changed.connect(func(): name_l.text = Game.hero_name().to_upper())
	name_l.position = Vector2(136, 6)
	name_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	name_l.add_theme_constant_override("shadow_offset_y", 2)
	card.add_child(name_l)
	var role := UiKit.label("мастер по ремонту", 16, UiKit.DIM, UiKit.font(520))
	role.position = Vector2(138, 44)
	card.add_child(role)
	step_bar = StepBar.new()
	step_bar.position = Vector2(138, 72)
	step_bar.size = Vector2(300, 22)
	card.add_child(step_bar)
	step_label = UiKit.caption("Шаг 1 / 4 · Провод", 12, UiKit.DIM)
	step_label.position = Vector2(140, 100)
	card.add_child(step_label)


class Plate extends Control:
	## Подложка под имя и шкалу: тёмная капсула, растворяется вправо (как рамки игроков в больших играх).
	func _draw() -> void:
		var h := size.y
		for i in 10:
			var k := float(i) / 9.0
			var w := size.x * (1.0 - k * 0.04)
			UiKit.round_rect(self, Rect2(Vector2(0, 0), Vector2(w, h)), h * 0.5, Color(0.05, 0.04, 0.1, 0.085))
		draw_line(Vector2(h * 0.5 + 40, 1), Vector2(size.x - h * 0.6, 1), Color(1, 0.86, 0.72, 0.14), 1.0)


class Badge extends Control:
	## Кружок с гаечным ключом на портрете — «класс» героя.
	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 17.0, Color(0.06, 0.05, 0.12))
		draw_circle(c, 14.5, UiKit.AMBER)
		UiKit.draw_wrench(self, c, 15.0, Color(0.18, 0.1, 0.04))


## Эмоция на портрете (laugh / surprised / sad / angry).
func express(kind: String, sec := 1.6) -> void:
	portrait.express(kind, sec)


# ================================================================== задача

class QuestIcon extends Control:
	var done := 0.0
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var bob := sin(_t * 3.0) * 2.0 * (1.0 - done)
		UiKit.draw_quest_mark(self, size * 0.5 + Vector2(0, bob), 17.0, done)


func _build_quest() -> void:
	quest_panel = PanelContainer.new()
	quest_panel.add_theme_stylebox_override("panel", UiKit.panel(UiKit.INK, 20, 20.0))
	quest_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(quest_panel, Control.PRESET_TOP_RIGHT, Vector2(-34, 28), Vector2(460, 0))
	quest_panel.modulate.a = 0.0
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	quest_icon = QuestIcon.new()
	quest_icon.custom_minimum_size = Vector2(44, 48)
	quest_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	var top := HBoxContainer.new()
	quest_caption = UiKit.caption("Задача", 13)
	quest_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_dist = UiKit.label("", 14, UiKit.DIM, UiKit.font(620))
	top.add_child(quest_caption)
	top.add_child(quest_dist)
	task_label = UiKit.label("", 21, UiKit.CREAM, UiKit.font(560))
	task_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	task_label.custom_minimum_size = Vector2(360, 0)
	v.add_child(top)
	v.add_child(task_label)
	h.add_child(quest_icon)
	h.add_child(v)
	quest_panel.add_child(h)
	game_ui.add_child(quest_panel)


func set_task(text: String) -> void:
	if _task_tween:
		_task_tween.kill()
	_task_tween = create_tween()
	if quest_panel.modulate.a > 0.01 and task_label.text != "":
		quest_caption.text = "ГОТОВО"
		quest_caption.add_theme_color_override("font_color", UiKit.GREEN)
		Sfx.play("ui_select", -8.0, 0.0, 1.3)
		_task_tween.tween_property(quest_icon, "done", 1.0, 0.25)
		_task_tween.tween_property(quest_panel, "modulate:a", 0.0, 0.3).set_delay(0.6)
	_task_tween.tween_callback(func():
		quest_caption.text = "ЗАДАЧА"
		quest_caption.add_theme_color_override("font_color", UiKit.AMBER)
		quest_icon.done = 0.0
		task_label.text = text
		quest_panel.pivot_offset = Vector2(quest_panel.size.x, 0)
		quest_panel.scale = Vector2(0.94, 0.94))
	_task_tween.tween_property(quest_panel, "modulate:a", 1.0 if text != "" else 0.0, 0.3)
	_task_tween.parallel().tween_property(quest_panel, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ================================================================== клавиши

class KeyCap extends Control:
	var text := "E":
		set(v):
			text = v
			custom_minimum_size = Vector2(UiKit.key_width(v, fs), 34)
			queue_redraw()
	var fs := 16
	var press := 0.0

	func _init(t := "E", f := 16) -> void:
		fs = f
		text = t
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		UiKit.draw_key(self, Rect2(Vector2(0, (size.y - 34.0) * 0.5), Vector2(size.x, 34)), text, fs, press)


class KeyHints extends Control:
	## Колонка подсказок: клавиши-кейкапы и подписи.
	var rows: Array = []

	func _draw() -> void:
		var y := 0.0
		var f := UiKit.font(560)
		for row in rows:
			var x := 0.0
			for k in row[0]:
				if k == "~wheel":
					_draw_mouse(Vector2(x, y))
					x += 29.0
					continue
				var w := UiKit.key_width(k, 14)
				UiKit.draw_key(self, Rect2(Vector2(x, y), Vector2(w, 32)), k, 14)
				x += w + 5.0
			draw_string(f, Vector2(x + 8.0, y + 22.0), row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(UiKit.CREAM, 0.85))
			y += 42.0

	func _draw_mouse(p: Vector2) -> void:
		## Значок мыши с подсвеченным колёсиком — как в подсказках больших игр.
		var b := Rect2(p + Vector2(1, 0), Vector2(22, 32))
		UiKit.round_rect(self, Rect2(b.position + Vector2(0, 3), b.size - Vector2(0, 3)), 11, UiKit.KEY_SIDE)
		UiKit.round_rect(self, Rect2(b.position, b.size - Vector2(0, 3)), 11, UiKit.KEY_TOP)
		draw_line(b.position + Vector2(3, 14), b.position + Vector2(19, 14), Color(UiKit.KEY_SIDE, 0.7), 1.2)
		draw_line(b.position + Vector2(11, 2), b.position + Vector2(11, 14), Color(UiKit.KEY_SIDE, 0.7), 1.2)
		UiKit.round_rect(self, Rect2(b.position + Vector2(8.5, 4), Vector2(5, 9)), 3, UiKit.AMBER)


func _build_hints() -> void:
	hints = KeyHints.new()
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(hints, Control.PRESET_BOTTOM_LEFT, Vector2(36, -30), Vector2(360, 208))
	hints.modulate.a = 0.9
	_refresh_hints()
	game_ui.add_child(hints)


func _refresh_hints() -> void:
	var rows := [[["W", "A", "S", "D"], "идти"], [["~wheel"], "колёсико — приблизить"], [["ПРОБЕЛ"], "прыжок"], [["E"], "действие"]]
	rows.append([["TAB"], "тетрадь"] if notebook_unlocked else [["ESC"], "пауза"])
	hints.rows = rows
	hints.queue_redraw()


# ================================================================== мини-карта

func _build_minimap() -> void:
	minimap = MiniMap.new()
	_anchor(minimap, Control.PRESET_BOTTOM_RIGHT, Vector2(-44, -40), Vector2(244, 244))
	game_ui.add_child(minimap)
	var cap := UiKit.caption("Плата КР-21", 11, Color(UiKit.AMBER, 0.75))
	cap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cap.offset_left = -44 - 244 * 0.5 - 50
	cap.offset_right = -44 - 244 * 0.5 + 50
	cap.offset_top = -40 + 6
	cap.offset_bottom = -40 + 24
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_ui.add_child(cap)


# ================================================================== подсказка действия

func _build_prompt() -> void:
	prompt_box = PanelContainer.new()
	var st := UiKit.panel(UiKit.INK, 28, 12.0)
	st.content_margin_left = 10
	st.content_margin_right = 22
	prompt_box.add_theme_stylebox_override("panel", st)
	prompt_box.modulate.a = 0.0
	prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	prompt_key = KeyCap.new("E", 17)
	prompt_key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prompt_text = UiKit.label("", 21, UiKit.CREAM, UiKit.font(600))
	h.add_child(prompt_key)
	h.add_child(prompt_text)
	prompt_box.add_child(h)
	root.add_child(prompt_box)


func show_prompt(key: String, text: String) -> void:
	if prompt_text.text == text and prompt_key.text == key and prompt_box.modulate.a > 0.5:
		return
	prompt_key.text = key
	prompt_text.text = text
	prompt_box.reset_size()
	await get_tree().process_frame
	var vs := root.get_viewport_rect().size
	prompt_box.position = Vector2((vs.x - prompt_box.size.x) * 0.5, vs.y - 290)
	prompt_box.pivot_offset = prompt_box.size * 0.5
	if _prompt_tween:
		_prompt_tween.kill()
	_prompt_tween = create_tween()
	prompt_box.scale = Vector2(0.9, 0.9)
	_prompt_tween.tween_property(prompt_box, "modulate:a", 1.0, 0.16)
	_prompt_tween.parallel().tween_property(prompt_box, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hide_prompt() -> void:
	if prompt_box.modulate.a <= 0.01:
		return
	if _prompt_tween:
		_prompt_tween.kill()
	_prompt_tween = create_tween()
	_prompt_tween.tween_property(prompt_box, "modulate:a", 0.0, 0.14)
	_prompt_tween.tween_callback(func(): prompt_text.text = "")


# ================================================================== диалог

class SpeakerBadge extends Control:
	## Дед Ом на связи: значок «Ω» в янтарном кружке и волны рации, пока говорит.
	var talk := 0.0

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 6.0
		draw_circle(c, r + 6.0, Color(UiKit.AMBER, 0.12 + 0.12 * talk))
		draw_circle(c, r, Color(0.09, 0.07, 0.16))
		draw_arc(c, r, 0.0, TAU, 64, UiKit.AMBER, 3.0, true)
		var f := UiKit.font(820)
		var fs := int(r * 1.15)
		var w := f.get_string_size("Ω", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, c + Vector2(-w * 0.5, fs * 0.36), "Ω", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.AMBER)
		for i in 3:
			var a := 0.2 + 0.8 * clampf(talk - i * 0.3, 0.0, 1.0)
			draw_arc(c + Vector2(r * 0.72, -r * 0.72), 6.0 + i * 5.5, -PI * 0.5, 0.0, 12, Color(UiKit.AMBER, a * 0.9), 2.5, true)


func _build_dialog() -> void:
	dialog_panel = PanelContainer.new()
	var st := UiKit.panel(UiKit.INK_DEEP, 24, 24.0)
	st.border_color = Color(UiKit.AMBER, 0.22)
	dialog_panel.add_theme_stylebox_override("panel", st)
	dialog_panel.modulate.a = 0.0
	dialog_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog_panel.custom_minimum_size = Vector2(1040, 150)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	speaker = SpeakerBadge.new()
	speaker.custom_minimum_size = Vector2(100, 100)
	speaker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	var pill := PanelContainer.new()
	var ps := StyleBoxFlat.new()
	ps.bg_color = UiKit.AMBER
	ps.set_corner_radius_all(11)
	ps.content_margin_left = 12
	ps.content_margin_right = 12
	ps.content_margin_top = 2
	ps.content_margin_bottom = 3
	pill.add_theme_stylebox_override("panel", ps)
	dialog_name = UiKit.label("ДЕД ОМ", 14, Color(0.16, 0.09, 0.03), UiKit.font(820, 2))
	pill.add_child(dialog_name)
	var via := UiKit.label("по рации", 15, UiKit.MUTED, UiKit.font(520))
	name_row.add_child(pill)
	name_row.add_child(via)
	dialog_text = RichTextLabel.new()
	dialog_text.bbcode_enabled = true
	dialog_text.fit_content = true
	dialog_text.scroll_active = false
	dialog_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog_text.add_theme_font_override("normal_font", UiKit.font(520))
	dialog_text.add_theme_font_override("bold_font", UiKit.font(760))
	dialog_text.add_theme_font_size_override("normal_font_size", 25)
	dialog_text.add_theme_font_size_override("bold_font_size", 25)
	dialog_text.add_theme_constant_override("line_separation", 4)
	dialog_text.custom_minimum_size = Vector2(860, 70)
	dialog_next = UiKit.label("Enter  ▸", 15, UiKit.DIM, UiKit.font(620))
	dialog_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dialog_next.modulate.a = 0.0
	v.add_child(name_row)
	v.add_child(dialog_text)
	v.add_child(dialog_next)
	h.add_child(speaker)
	h.add_child(v)
	dialog_panel.add_child(h)
	root.add_child(dialog_panel)


## Поставить реплики в очередь. Возвращает сигнал окончания всего блока.
func say(lines: Array, who := "ДЕД ОМ · по рации") -> Signal:
	for l in lines:
		_queue.append([who, str(l).replace("{hero}", Game.hero_name())])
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
	dialog_name.text = _speaker.split("·")[0].strip_edges().to_upper()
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
		tw.parallel().tween_property(dialog_panel, "position:y", dialog_panel.position.y - 30, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _place_dialog() -> void:
	var vs := root.get_viewport_rect().size
	dialog_panel.position = Vector2((vs.x - dialog_panel.custom_minimum_size.x) * 0.5, vs.y - 236)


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
			speaker.talk = fmod(Time.get_ticks_msec() * 0.004, 1.6)
		else:
			speaker.talk = lerpf(speaker.talk, 0.0, delta * 4.0)
			if _line_done_t < 0.0:
				_line_done_t = 0.0
			_line_done_t += delta
			dialog_next.modulate.a = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
			if _line_done_t > _hold:
				_next_line()
	_update_game_ui(delta)


func _update_game_ui(delta: float) -> void:
	if episode == null:
		return
	var st: String = episode.stage
	var goal := 1.0
	if st in ["menu", "intro", "done"] or end_screen.visible:
		goal = 0.0
	elif episode.busy:
		goal = 0.45
	_game_alpha = move_toward(_game_alpha, goal, delta * 2.5)
	game_ui.modulate.a = _game_alpha
	# шаги ремонта
	var step := _step_of(st)
	if step != _step:
		_step = step
		step_bar.done = step
		step_label.text = ("Ремонт завершён" if step >= 4 else "Шаг %d / 4 · %s" % [step + 1, STEPS[step]]).to_upper()
	# расстояние до цели (1 единица мира = 1 мм)
	_dist_t -= delta
	if _dist_t <= 0.0:
		_dist_t = 0.12
		var t: Dictionary = episode._beacon_target() if episode.has_method("_beacon_target") else {}
		if t.is_empty() or hero == null:
			quest_dist.text = ""
		else:
			var p: Vector3 = t["pos"]
			var d := Vector2(p.x - hero.global_position.x, p.z - hero.global_position.z).length()
			quest_dist.text = "до цели  %d мм" % roundi(d) if d > 4.0 else "на месте"


func _step_of(st: String) -> int:
	match st:
		"find_r1", "replace", "throw":
			return 1
		"pick", "install":
			return 2
		"power":
			return 3
		"done":
			return 4
	return 0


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


# ================================================================== мультиметр

class MeterScale extends Control:
	## Шкала 0–60 мА: зелёная зона нормы 15–25 мА и стрелка-метка измеренного тока.
	var value := 0.0
	var shown := 0.0
	var col := UiKit.GREEN

	func _process(delta: float) -> void:
		shown = lerpf(shown, value, 1.0 - exp(-6.0 * delta))
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var y := 14.0
		var mx := 60.0
		UiKit.round_rect(self, Rect2(0, y - 4, w, 8), 4, Color(1, 1, 1, 0.08))
		UiKit.round_rect(self, Rect2(w * 15.0 / mx, y - 4, w * 10.0 / mx, 8), 4, Color(UiKit.GREEN, 0.55))
		var f := UiKit.mono()
		for v in [0, 20, 40, 60]:
			var x: float = w * v / mx
			draw_line(Vector2(x, y + 7), Vector2(x, y + 12), Color(1, 1, 1, 0.3), 1.0)
			var s := str(v)
			var sw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string(f, Vector2(clampf(x - sw * 0.5, 0.0, w - sw), y + 26), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.4))
		var px := w * clampf(shown / mx, 0.0, 1.0)
		draw_colored_polygon(PackedVector2Array([Vector2(px, y + 5), Vector2(px - 7, y - 9), Vector2(px + 7, y - 9)]), col)
		draw_line(Vector2(px, y - 9), Vector2(px, y + 5), Color(1, 1, 1, 0.9), 1.5)


func _build_meter() -> void:
	meter = PanelContainer.new()
	var st := UiKit.panel(UiKit.INK_DEEP, 22, 24.0)
	meter.add_theme_stylebox_override("panel", st)
	meter.modulate.a = 0.0
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	meter_caption = UiKit.caption("Ток через светодиод", 13, UiKit.DIM)
	meter_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meter_value = UiKit.label("", 58, UiKit.GREEN, UiKit.mono())
	meter_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meter_formula = UiKit.label("", 17, UiKit.DIM, UiKit.font(560))
	meter_formula.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meter_scale = MeterScale.new()
	meter_scale.custom_minimum_size = Vector2(360, 44)
	v.add_child(meter_caption)
	v.add_child(meter_value)
	v.add_child(meter_formula)
	v.add_child(meter_scale)
	meter.add_child(v)
	root.add_child(meter)


## verdict: -1 мало, 0 норма, 1 слишком много
func show_current(text: String, verdict: int, formula := "") -> void:
	var col := UiKit.GREEN if verdict == 0 else (UiKit.RED if verdict > 0 else Color(1.0, 0.8, 0.3))
	meter_value.text = text
	meter_value.add_theme_color_override("font_color", col)
	meter_formula.text = formula
	meter_formula.visible = formula != ""
	var num := text.replace(",", ".").replace(" ", "")
	var digits := ""
	for ch in num:
		if ch in "0123456789.":
			digits += ch
		elif digits != "":
			break
	meter_scale.value = minf(digits.to_float() if digits != "" else 0.0, 99.0)
	meter_scale.shown = 0.0
	meter_scale.col = col
	await get_tree().process_frame
	var vs := root.get_viewport_rect().size
	meter.reset_size()
	meter.position = Vector2((vs.x - meter.size.x) * 0.5, 34)
	var tw := create_tween()
	meter.scale = Vector2(0.9, 0.9)
	meter.pivot_offset = meter.size * 0.5
	tw.tween_property(meter, "modulate:a", 1.0, 0.2)
	tw.parallel().tween_property(meter, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(meter, "modulate:a", 0.0, 0.6).set_delay(5.0)


# ================================================================== тетрадь

class Notebook extends Control:
	## Листок в клетку из тетради: закон Ома для светодиода и цветные полоски резисторов.
	var hand: Font
	var bold: Font

	func _draw() -> void:
		var w := size.x
		var h := size.y
		UiKit.round_rect(self, Rect2(12, 16, w, h), 6, Color(0, 0, 0.02, 0.4))
		UiKit.round_rect(self, Rect2(0, 0, w, h), 6, Color(0.97, 0.955, 0.9))
		var cell := 26.0
		var y := cell
		while y < h:
			draw_line(Vector2(0, y), Vector2(w, y), Color(0.55, 0.68, 0.85, 0.33), 1.0)
			y += cell
		var x := cell
		while x < w:
			draw_line(Vector2(x, 0), Vector2(x, h), Color(0.55, 0.68, 0.85, 0.2), 1.0)
			x += cell
		draw_line(Vector2(w - 70, 0), Vector2(w - 70, h), Color(0.9, 0.3, 0.3, 0.55), 2.0)
		for i in 6:
			var p := Vector2(26, 60 + i * (h - 120) / 5.0)
			draw_circle(p, 10.0, Color(0.78, 0.76, 0.72))
			draw_circle(p + Vector2(0, -1), 8.0, Color(0.3, 0.28, 0.34))
		# полоска скотча сверху
		draw_set_transform(Vector2(w * 0.5, -6), -0.04, Vector2.ONE)
		draw_rect(Rect2(-70, -14, 140, 34), Color(1.0, 0.92, 0.6, 0.55))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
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
		var ul := PackedVector2Array()
		for i in 25:
			ul.append(Vector2(70 + i * 14.5, 394 + sin(i * 0.9) * 1.6 + i * 0.12))
		draw_polyline(ul, Color(red, 0.6), 2.2, true)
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
		UiKit.round_rect(self, Rect2(p + Vector2(4, 2), Vector2(172, 40)), 20, Color(0.86, 0.73, 0.52))
		var xs := [34, 58, 82, 136]
		for i in 4:
			draw_rect(Rect2(p + Vector2(xs[i], 2), Vector2(12, 40)), cols[bands[i]])


func _build_notebook() -> void:
	notebook = Notebook.new()
	(notebook as Notebook).hand = UiKit.font(560, 0, true)
	(notebook as Notebook).bold = UiKit.font(800)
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


# ================================================================== титр, тост

func _build_title() -> void:
	title_box = VBoxContainer.new()
	(title_box as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := UiKit.label("КРОХИ", 140, Color(1.0, 0.8, 0.4), UiKit.font(880, 10))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_shadow_color", Color(1.0, 0.45, 0.1, 0.55))
	t.add_theme_constant_override("shadow_offset_x", 0)
	t.add_theme_constant_override("shadow_offset_y", 0)
	t.add_theme_constant_override("shadow_outline_size", 30)
	var s := UiKit.caption("Эпизод 1  ·  Пульт", 22, UiKit.CREAM)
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
	toast = PanelContainer.new()
	var st := UiKit.panel(UiKit.INK, 22, 14.0)
	st.content_margin_left = 20
	st.content_margin_right = 22
	toast.add_theme_stylebox_override("panel", st)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.modulate.a = 0.0
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var dot := Dot.new()
	dot.custom_minimum_size = Vector2(12, 12)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toast_label = UiKit.label("", 21, UiKit.CREAM, UiKit.font(600))
	h.add_child(dot)
	h.add_child(toast_label)
	toast.add_child(h)
	root.add_child(toast)


class Dot extends Control:
	func _draw() -> void:
		draw_circle(size * 0.5, 6.0, UiKit.AMBER)
		draw_circle(size * 0.5, 9.5, Color(UiKit.AMBER, 0.2))


func show_toast(text: String, hold := 2.2) -> void:
	toast_label.text = text
	toast.reset_size()
	await get_tree().process_frame
	var vs := root.get_viewport_rect().size
	toast.position = Vector2((vs.x - toast.size.x) * 0.5, 226)
	var tw := create_tween()
	toast.position.y -= 12
	tw.tween_property(toast, "modulate:a", 1.0, 0.2)
	tw.parallel().tween_property(toast, "position:y", 226.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(toast, "modulate:a", 0.0, 0.5).set_delay(hold)


# ================================================================== затемнение

func fade_to(alpha: float, time := 0.6) -> Signal:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", alpha, time)
	return tw.finished


# ================================================================== финальный экран

func _build_end() -> void:
	end_screen = Control.new()
	end_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_screen.visible = false
	end_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.02, 0.07, 0.72)
	end_screen.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	var a := UiKit.caption("Эпизод 1 пройден", 20, UiKit.AMBER)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var big := UiKit.label("Пульт работает!", 76, UiKit.CREAM, UiKit.font(860))
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_color_override("font_shadow_color", Color(1.0, 0.45, 0.1, 0.45))
	big.add_theme_constant_override("shadow_outline_size", 24)
	var b := UiKit.label("Мультики включились. Малыш спит спокойно.", 26, UiKit.DIM, UiKit.font(520))
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.panel(UiKit.INK, 22, 26.0))
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	var f := UiKit.label("I = U / R   ·   (3 В − 1,2 В) / 100 Ом = 18 мА", 28, UiKit.AMBER, UiKit.font(760))
	f.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_stats = UiKit.label("", 22, UiKit.CREAM, UiKit.font(520))
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(f)
	cv.add_child(end_stats)
	card.add_child(cv)
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 12)
	r.add_child(KeyCap.new("ENTER", 15))
	r.add_child(UiKit.label("сыграть ещё раз", 20, UiKit.DIM, UiKit.font(560)))
	for n in [a, big, b, card, r]:
		v.add_child(n)
	cc.add_child(v)
	end_screen.add_child(cc)
	root.add_child(end_screen)


func show_end(stats: String) -> void:
	end_stats.text = stats
	end_screen.visible = true
	end_screen.modulate.a = 0.0
	portrait.express("laugh", 6.0)
	var tw := create_tween()
	tw.tween_property(end_screen, "modulate:a", 1.0, 1.2)
