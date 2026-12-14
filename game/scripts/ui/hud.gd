class_name Hud
extends CanvasLayer
## Интерфейс детской и девяти ремонтов. Уголки занимают постоянные подсказки,
## центр экрана остаётся для действий, блокнота и измерений.

const FieldNotes = preload("res://scripts/ui/field_notes.gd")
const SURFACE := Color("201735f7")
const RIM := Color("ab99c556")

signal dialog_finished
signal end_restart
## Финальный экран закрыт: false — играть дальше, true — в главное меню.
signal end_closed(to_menu: bool)

const STEPS := ["Провод", "Резистор", "Замена", "Питание"]

var root: Control
var game_ui: Control          # всё «игровое» (портрет, задача, клавиши, карта) — прячется в меню и катсценах
var portrait: HeroPortrait
var step_ring: StepRing
var name_label: Label
var step_label: Label
var quest_panel: PanelContainer
var quest_icon: QuestIcon
var quest_caption: Label
var quest_dist: Label
var task_label: Label
var hints: KeyHints
var minimap: MiniMap
var minimap_cap: Label
var room_map: RoomMiniMap
var prompt: PromptBubble
var dialog_shade: TextureRect
var dialog_box: HBoxContainer
var dialog_name: Label
var dialog_via: Label
var dialog_text: RichTextLabel
var dialog_next: Label
var speaker: SpeakerBadge
var fade_rect: ColorRect
var flash_rect: ColorRect
var notebook: Control
var notes_page: FieldNotes
var _notes_open := false
var _notes_tw: Tween
var _meter_tw: Tween
var _dialog_tw: Tween
var _chars := 0.0
var _pad := false
var meter: PanelContainer
var meter_value: Label
var meter_caption: Label
var meter_formula: Label
var gauge: Gauge
var chapter: VBoxContainer
var chapter_cap: Label
var chapter_word: UiFx.WaveText
var chapter_line: Swoosh
var chapter_sub: Label
var toast: PanelContainer
var toast_label: Label
var toast_key: ToastKey
var end_screen: Control
var end_title: UiFx.WaveText
var end_portrait: HeroPortrait
var end_chips: HBoxContainer
var end_stats: Label

var notebook_unlocked := false:
	set(v):
		notebook_unlocked = v
		if hints:
			_refresh_hints()
var dialog_active := false
var riding := false              ## кроха на ховерборде — другие подсказки клавиш

# ссылки на игру (bind из main.gd)
var hero: Node3D
var rig: Node3D
var level: Node3D
var episode: Node
var world: Node                 ## открытый мир (детская)
var mode := "episode"           ## «episode» — внутри пульта, «room» — детская, «device» — внутри другого устройства
var device: Node                ## DeviceRepair, пока кроха внутри устройства

var _queue: Array = []
var _speaker := ""
var _chars_per_sec := 48.0
var _line_done_t := 0.0
var _hold := 2.4
var _task_tween: Tween
var _chapter_tw: Tween
var _game_alpha := 0.0
var _dist_t := 0.0
var _step := -1
var _task := ""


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
	_build_meter()
	_build_toast()
	_build_title()
	_build_notebook()
	_build_dialog()
	_build_end()
	flash_rect = ColorRect.new()
	flash_rect.color = Color(1, 1, 1, 0)
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := CanvasItemMaterial.new()
	fm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flash_rect.material = fm
	root.add_child(flash_rect)
	fade_rect = ColorRect.new()
	fade_rect.color = Color.BLACK
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.material = UiFx.shader_material(UiFx.IRIS_SHADER)
	root.add_child(fade_rect)


## Ссылки на героя, камеру, уровень и эпизод — для карты, расстояния и шагов.
func bind(main: Node) -> void:
	hero = main.hero
	rig = main.rig
	level = main.level
	episode = main.episode
	minimap.hud = self
	room_map.hud = self
	prompt.hud = self


## Вспышка на весь экран (телепорт, нырок в устройство, глитч).
func flash(col: Color, time := 0.4) -> void:
	flash_rect.color = col
	var tw := create_tween()
	tw.tween_property(flash_rect, "color:a", 0.0, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## «room» — детская: мини-карта комнаты, кольцо «починено N из 9», клавиша M.
## «episode» — внутри устройства: карта платы и шаги ремонта.
func set_mode(m: String) -> void:
	if mode != m:
		reset_task()
		hide_prompt()
		if _notes_open:
			show_notebook(false)
		notebook_unlocked = false
		if _meter_tw:
			_meter_tw.kill()
		meter.hide()
		if _toast_tw:
			_toast_tw.kill()
		toast.hide()
	mode = m
	var room := m == "room"
	minimap.visible = m == "episode"
	minimap_cap.visible = m == "episode"
	room_map.visible = room
	if room:
		step_ring.steps = TaskDefs.LIST.size()
	elif m == "device" and device:
		step_ring.steps = maxi(1, (device.steps as Array).size())
	else:
		step_ring.steps = STEPS.size()
	step_ring.done = 0
	step_ring._shown = 0.0
	_step = -1
	_refresh_hints()


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = UiKit.toy(0.35)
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


## Одна высота тени и целые отступы для всех панелей.
static func surface(radius := 20, pad := 20.0) -> StyleBoxFlat:
	var st := UiKit.sticker(SURFACE, radius, pad, RIM, 2)
	st.content_margin_top = roundf(pad * 0.75)
	st.content_margin_bottom = st.content_margin_top
	st.shadow_offset = Vector2(0, 5)
	st.shadow_color = Color("13082270")
	return st


func _outlined(l: Label, px := 6) -> Label:
	l.add_theme_color_override("font_outline_color", UiKit.PLUM)
	l.add_theme_constant_override("outline_size", px)
	return l


# ================================================================== карточка героя

class StepRing extends Control:
	## Кольцо из 4 сегментов вокруг портрета (как кольцо здоровья в больших играх):
	## пройденные шаги — зелёные, текущий — «дышит» цветом героя, на новом шаге — вспышка.
	var steps := 4
	var done := 0
	var _shown := 0.0
	var _t := 0.0
	var _pop := 0.0

	func set_done(d: int) -> void:
		if d > done:
			_pop = 1.0
		done = d

	func _process(delta: float) -> void:
		_t += delta
		_shown = move_toward(_shown, float(done), delta * 2.2)
		_pop = move_toward(_pop, 0.0, delta * 1.6)
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.5 - 10.0
		var seg := TAU / steps
		var gap := 0.17
		var tint := UiKit.hero_tint()
		draw_circle(c + Vector2(0, 6), r + 10.0, Color(0.03, 0.01, 0.07, 0.38))
		for i in steps:
			var a0 := -PI * 0.5 + i * seg + gap * 0.5
			var a1 := a0 + seg - gap
			draw_arc(c, r, a0, a1, 24, UiKit.PLUM, 18.0, true)
			draw_arc(c, r, a0, a1, 24, Color(1, 1, 1, 0.13), 11.0, true)
			var f := clampf(_shown - i, 0.0, 1.0)
			if f > 0.0:
				var ae := lerpf(a0, a1, f)
				draw_arc(c, r, a0, ae, 24, UiKit.GREEN, 11.0, true)
				draw_arc(c, r + 2.5, a0 + 0.04, ae - 0.02, 24, Color(1, 1, 1, 0.45), 2.5, true)
			elif i == done:
				var a := 0.35 + 0.35 * (0.5 + 0.5 * sin(_t * 4.0))
				draw_arc(c, r, a0, a1, 24, Color(tint, a), 11.0, true)
		if _pop > 0.0:
			draw_arc(c, r + 8.0 + (1.0 - _pop) * 22.0, 0.0, TAU, 72, Color(UiKit.GREEN, _pop * 0.7), 5.0 * _pop + 1.0, true)


func _build_player() -> void:
	var card := Control.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(card, Control.PRESET_TOP_LEFT, Vector2(26, 20), Vector2(560, 172))
	game_ui.add_child(card)
	step_ring = StepRing.new()
	step_ring.position = Vector2(0, 0)
	step_ring.size = Vector2(168, 168)
	card.add_child(step_ring)
	portrait = HeroPortrait.new()
	portrait.position = Vector2(26, 26)
	portrait.size = Vector2(116, 116)
	card.add_child(portrait)
	name_label = UiKit.title(Game.hero_name().to_upper(), 42, UiKit.hero_tint().lightened(0.18), 1.3, 7)
	name_label.name = "HeroName"
	name_label.position = Vector2(180, 24)
	card.add_child(name_label)
	Game.hero_changed.connect(func():
		name_label.text = Game.hero_name().to_upper()
		name_label.add_theme_color_override("font_color", UiKit.hero_tint().lightened(0.18)))
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", surface(15, 14.0))
	pill.position = Vector2(180, 90)
	step_label = UiKit.caption("Шаг 1 / 4 · Провод", 15, UiKit.CREAM)
	pill.add_child(step_label)
	card.add_child(pill)


## Эмоция на портрете (laugh / surprised / sad / angry).
func express(kind: String, sec := 1.6) -> void:
	portrait.express(kind, sec)


# ================================================================== задача

class QuestIcon extends Control:
	## Светящийся контакт с миниатюрным ключом, в цвет текущей цели.
	var pulse := 0.0:
		set(value):
			pulse = value
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var ink := UiKit.AMBER.lerp(UiKit.GREEN, pulse)
		draw_circle(c, 15 + pulse * 3, Color(ink, 0.18), true, -1, true)
		draw_circle(c, 12.5, ink, true, -1, true)
		UiKit.draw_wrench(self, c, 15.0, UiKit.PLUM_DEEP)


class ContactLine extends Control:
	func _draw() -> void:
		var ink := Color("c4add45c")
		var y := roundf(size.y * 0.5)
		draw_line(Vector2(0, y), Vector2(size.x - 5, y), ink, 2.0)
		draw_arc(Vector2(size.x - 3, y), 3, 0, TAU, 16, ink, 2.0, true)


func _build_quest() -> void:
	quest_panel = PanelContainer.new()
	quest_panel.add_theme_stylebox_override("panel", surface())
	_anchor(quest_panel, Control.PRESET_TOP_RIGHT, Vector2(-32, 28), Vector2(488, 0))
	quest_panel.modulate.a = 0.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	quest_icon = QuestIcon.new()
	quest_icon.custom_minimum_size = Vector2(30, 30)
	quest_caption = UiKit.caption("Задача", 16)
	var trace := ContactLine.new()
	trace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_dist = UiKit.label("", 18, UiKit.DIM, UiKit.toy(0.8))
	for child in [quest_icon, quest_caption, trace, quest_dist]:
		top.add_child(child)
	task_label = UiKit.label("", 25, UiKit.CREAM, UiKit.toy(0.7))
	task_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	task_label.add_theme_constant_override("line_spacing", -3)
	task_label.custom_minimum_size = Vector2(448, 0)
	v.add_child(top)
	v.add_child(task_label)
	quest_panel.add_child(v)
	game_ui.add_child(quest_panel)


## Учитываем настоящие ширины букв. Короткие предлоги остаются при своём слове.
static func _balanced(text: String, face: Font, fs: int, limit: float) -> String:
	var lines := PackedStringArray()
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		for prep in ["в", "и", "к", "у", "с", "на", "из", "за", "от", "по", "для", "или", "—"]:
			line = line.replace(" " + prep + " ", " " + prep + " ")
		if UiKit.text_width(face, line, fs) > limit:
			var best := -1
			var diff := INF
			for i in line.length():
				if line[i] != " ":
					continue
				var a := UiKit.text_width(face, line.left(i), fs)
				var b := UiKit.text_width(face, line.substr(i + 1), fs)
				if maxf(a, b) <= limit and absf(a - b) < diff:
					best = i
					diff = absf(a - b)
			if best > 0:
				line = line.left(best) + "\n" + line.substr(best + 1)
		lines.append(line)
	return "\n".join(lines)


func current_task() -> String:
	return _task


func reset_task() -> void:
	if _task_tween:
		_task_tween.kill()
	_task = ""
	task_label.text = ""
	quest_dist.text = ""
	quest_panel.modulate.a = 0.0
	quest_panel.scale = Vector2.ONE


func set_task(text: String) -> void:
	if _task == text:
		return
	_task = text
	if _task_tween:
		_task_tween.kill()
	_task_tween = create_tween()
	if text.is_empty():
		quest_caption.text = "ГОТОВО"
		quest_caption.add_theme_color_override("font_color", UiKit.GREEN)
		quest_dist.text = ""
		quest_icon.pulse = 1.0
		UiFx.burst(root, quest_icon.global_position + quest_icon.size * 0.5, UiKit.GREEN, 18)
		_task_tween.tween_property(quest_panel, "modulate:a", 0.0, 0.2).set_delay(0.45)
		return
	# Смена цели на карте и повторная попытка — не сигнал о выполнении задания.
	quest_caption.text = "ЗАДАЧА"
	quest_caption.add_theme_color_override("font_color", UiKit.AMBER)
	quest_icon.pulse = 0.0
	_dist_t = 0.0
	task_label.text = _balanced(text, task_label.get_theme_font("font"), 25, 446)
	quest_panel.reset_size()
	quest_panel.pivot_offset = Vector2(quest_panel.size.x, 0)
	quest_panel.scale = Vector2(0.965, 0.965)
	quest_panel.modulate.a = minf(0.65, quest_panel.modulate.a)
	_task_tween.tween_property(quest_panel, "modulate:a", 1.0, 0.17)
	_task_tween.parallel().tween_property(quest_panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ================================================================== клавиши

class KeyHints extends Control:
	const ACT := {"W": "move_forward", "A": "move_left", "S": "move_back", "D": "move_right",
		"ПРОБЕЛ": "jump", "E": "interact", "Q": "drop", "TAB": "notebook", "ESC": "pause", "H": "hint", "M": "map",
		"F": "board", "SHIFT": "boost"}
	const PAD := {"W": "L", "ПРОБЕЛ": "A", "E": "X", "Q": "B", "TAB": "BACK", "ESC": "START",
		"H": "Y", "M": "RB", "~wheel": "↑ ↓", "F": "LB", "SHIFT": "RT"}
	var rows: Array = []
	var pad := false
	var _press := {}

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var dirty := false
		for k in ACT:
			var on := Input.is_action_pressed(ACT[k])
			var old: float = _press.get(k, 0.0)
			_press[k] = move_toward(old, 1.0 if on else 0.0, delta * (14.0 if on else 6.0))
			if old != _press[k]:
				dirty = true
		if dirty:
			queue_redraw()

	func _draw() -> void:
		# без плашки: клавиши слева, белые подписи с обводкой справа от них
		var y := 0.0
		var f := UiKit.toy(0.7)
		for row in rows:
			var edge := 66.0 if pad else 150.0
			var x := edge
			var keys: Array = row[0]
			for i in range(keys.size() - 1, -1, -1):
				var key: String = keys[i]
				if key == "~wheel" and not pad:
					_draw_mouse(Vector2(x - 24, y))
					continue
				var glyph: String = PAD.get(key, key) if pad else key
				var w := UiKit.key_width(glyph, 14)
				var p: float = _press.get(key, 0.0)
				if pad and key == "W":
					p = Input.get_vector("move_left", "move_right", "move_forward", "move_back").length()
				x -= w
				UiKit.draw_key(self, Rect2(x, y, w, 33), glyph, 14, p, p)
				x -= 5
			UiKit.draw_text(self, f, Vector2(edge + 14, y + (14 if row.size() > 2 else 23)), row[1], 19, UiKit.CREAM, 5)
			if row.size() > 2:
				UiKit.draw_text(self, f, Vector2(edge + 14, y + 34), row[2], 16, UiKit.CREAM, 5)
				y += 8
			y += 42

	func _draw_mouse(p: Vector2) -> void:
		UiKit.round_rect(self, Rect2(p - Vector2(2, 2), Vector2(28, 38)), 14, UiKit.PLUM)
		UiKit.round_rect(self, Rect2(p, Vector2(24, 34)), 12, UiKit.KEY_SIDE)
		UiKit.round_rect(self, Rect2(p, Vector2(24, 30)), 12, UiKit.KEY_TOP)
		draw_line(p + Vector2(1, 14), p + Vector2(23, 14), UiKit.KEY_SIDE, 1.4)
		draw_line(p + Vector2(12, 2), p + Vector2(12, 14), UiKit.KEY_SIDE, 1.4)
		UiKit.round_rect(self, Rect2(p + Vector2(9, 4), Vector2(6, 10)), 3, UiKit.hero_tint())


func set_riding(on: bool) -> void:
	riding = on
	_refresh_hints()


func _build_hints() -> void:
	hints = KeyHints.new()
	_anchor(hints, Control.PRESET_BOTTOM_LEFT, Vector2(30, -26), Vector2(340, 260))
	_refresh_hints()
	game_ui.add_child(hints)


func _refresh_hints() -> void:
	var move: Array = ["W"] if _pad else ["W", "A", "S", "D"]
	var rows: Array
	if mode == "room" and riding:
		# на ховерборде: лететь, прыжок, турбо, сойти
		rows = [[move, "Левый стик" if _pad else "Лететь"], [["ПРОБЕЛ"], "Прыжок"], [["SHIFT"], "Турбо"],
			[["F"], "Сойти с доски"], [["E"], "Действие"], [["M"], "Карта"]]
	else:
		rows = [[move, "Левый стик" if _pad else "Движение"],
			[["ПРОБЕЛ"], "Прыжок", "Ещё раз в воздухе"], [["E"], "Действие"]]
		if mode == "room":
			rows.append([["F"], "Ховерборд"])
		rows.append([["~wheel"], "Ближе / дальше"])
		rows.append([["M"], "Карта"] if mode == "room" else [["H"], "Подсказка"])
		rows.append([["TAB"], "Тетрадь"] if mode == "episode" and notebook_unlocked else [["ESC"], "Пауза"])
	# высота по числу строк (строка с пояснением выше), низ прижат к углу
	var h := 0.0
	for r in rows:
		h += 50.0 if r.size() > 2 else 42.0
	hints.custom_minimum_size.y = h
	hints.offset_top = hints.offset_bottom - h
	hints.rows = rows
	hints.pad = _pad
	hints.queue_redraw()


# ================================================================== мини-карта

func _build_minimap() -> void:
	minimap = MiniMap.new()
	_anchor(minimap, Control.PRESET_BOTTOM_RIGHT, Vector2(-44, -44), Vector2(244, 244))
	game_ui.add_child(minimap)
	room_map = RoomMiniMap.new()
	_anchor(room_map, Control.PRESET_BOTTOM_RIGHT, Vector2(-44, -44), Vector2(260, 260))
	room_map.visible = false
	game_ui.add_child(room_map)
	var cap := _outlined(UiKit.caption("Плата КР-21", 13, Color(UiKit.AMBER, 0.9)), 5)
	minimap_cap = cap
	cap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cap.offset_left = -44 - 244 * 0.5 - 70
	cap.offset_right = -44 - 244 * 0.5 + 70
	cap.offset_top = -44 + 8
	cap.offset_bottom = -44 + 30
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_ui.add_child(cap)


# ================================================================== подсказка действия (в мире)

class PromptBubble extends Control:
	## Якорь подсказки — центр, выноска следует за предметом даже у края экрана.
	var key := "E"
	var text := ""
	var world: Variant = null
	var goal := 0.0
	var k := 0.0
	var pos := Vector2.ZERO
	var has_pos := false
	var anchored := false
	var hud: Node
	var _t := 0.0
	var _glyph := ""
	var _line := ""
	var _detail := ""
	var _key_w := 0.0
	var _box := Vector2.ZERO
	var _tail := 0.0

	func layout(pad: bool) -> void:
		_glyph = KeyHints.PAD.get(key, key) if pad else key
		_line = text
		_detail = ""
		var bands := text.find("  (")
		var second := text.find("   ·   ")
		if bands > 0 and " · " in text:
			_line = text.left(bands)
			_detail = text.substr(bands + 3).trim_suffix(")")
		elif second > 0:
			_line = text.left(second)
			_detail = text.substr(second + 7)
			if pad:
				_detail = _detail.replace("ПРОБЕЛ", "A")
		_key_w = maxf(40, UiKit.key_width(_glyph, 21))
		var tw := maxf(UiKit.text_width(UiKit.toy(0.9), _line, 24), UiKit.text_width(UiKit.toy(0.6), _detail, 18))
		_box = Vector2(_key_w + tw + 46.0, 60 if _detail.is_empty() else 80).ceil()

	func _process(delta: float) -> void:
		if goal <= 0.0 and k == 0.0:
			return
		_t += delta
		k = move_toward(k, goal, delta * (6.0 if goal > k else 9.0))
		if k == 0.0:
			has_pos = false
			queue_redraw()
			return
		var vs := get_viewport_rect().size
		var target := Vector2(vs.x * 0.5, vs.y - 344.0)
		var cam := get_viewport().get_camera_3d()
		var w3: Variant = null
		if world is Vector3:
			w3 = (world as Vector3) + Vector3.UP * 1.5
		elif hud and hud.hero:
			w3 = (hud.hero as Node3D).get_global_transform_interpolated().origin + Vector3.UP * 3.5
		anchored = false
		if w3 is Vector3 and cam and not cam.is_position_behind(w3):
			target = cam.unproject_position(w3)
			target.y -= _box.y * 0.5 + 22.0
			anchored = true
		var margin := _box.x * 0.5 + 24.0
		var cx := clampf(target.x, margin, vs.x - margin)
		_tail = clampf(target.x - cx, -_box.x * 0.5 + 36.0, _box.x * 0.5 - 36.0)
		target.x = cx
		var top := 108.0
		var bottom := vs.y - 120.0
		if hud:
			if cx + margin > hud.quest_panel.position.x:
				top = maxf(top, hud.quest_panel.get_rect().end.y + 62.0)
			if cx - margin < 530.0:
				top = maxf(top, 244.0)
			if cx - margin < 400 or cx + margin > vs.x - 335:
				bottom = vs.y - 376.0
			if hud.dialog_active:
				bottom = minf(bottom, hud.dialog_box.position.y - 74.0)
			for overlay: Control in [hud.toast, hud.meter]:
				if overlay.visible and overlay.modulate.a > 0.05 and absf(cx - vs.x * 0.5) < margin + overlay.size.x * 0.5:
					top = maxf(top, overlay.position.y + overlay.size.y + 58.0)
			visible = not hud.notebook.visible and not hud.end_screen.visible
		target.y = clampf(target.y, top, maxf(top, bottom))
		pos = pos.lerp(target, 1.0 - exp(-20.0 * delta)) if has_pos else target
		has_pos = true
		queue_redraw()

	func _draw() -> void:
		if k <= 0.01 or text == "":
			return
		var s := lerpf(0.84, 1.0, 1.0 - pow(1.0 - k, 3.0))
		var offset := Vector2(0.0, 1.8 * sin(_t * 2.6) + 10.0 * (1.0 - k))
		draw_set_transform((pos + offset).round(), 0.0, Vector2(s, s))
		modulate.a = k
		var pill := Rect2(-(_box * 0.5).round(), _box)
		var accent := UiKit.AMBER if key == "!" else UiKit.hero_tint()
		if anchored:
			var tip := Vector2(roundf(_tail), pill.end.y)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-11, 4), tip + Vector2(11, 4), tip + Vector2(0, 16)]), UiKit.PLUM)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-10, 3), tip + Vector2(10, 3), tip + Vector2(0, 13)]), accent)
		UiKit.round_rect(self, Rect2(pill.position + Vector2(0, 5), pill.size), 21, Color("13092285"))
		UiKit.round_rect(self, pill, 21, accent.lerp(Color("5c4578"), 0.55))
		UiKit.round_rect(self, pill.grow(-2), 19, Hud.SURFACE)
		var x := pill.position.x + 12
		UiKit.draw_key(self, Rect2(x, -20, _key_w, 40), _glyph, 21)
		x += _key_w + 13
		UiKit.draw_text(self, UiKit.toy(0.9), Vector2(x, 8 if _detail.is_empty() else -4), _line, 24, UiKit.CREAM)
		if not _detail.is_empty():
			UiKit.draw_text(self, UiKit.toy(0.6), Vector2(x, 21), _detail, 18, UiKit.DIM)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _build_prompt() -> void:
	prompt = PromptBubble.new()
	prompt.set_anchors_preset(Control.PRESET_FULL_RECT)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(prompt)


## pos — точка в мире, над которой висит подсказка (без неё — над головой героя).
func show_prompt(key: String, text: String, pos: Variant = null) -> void:
	prompt.world = pos
	if prompt.text == text and prompt.key == key and prompt.goal > 0.5:
		return
	if prompt.goal < 0.5:
		prompt.k = 0.0
		prompt.has_pos = false
		if not device or device.id != "garland":
			Sfx.hover()
	else:
		prompt.k = minf(prompt.k, 0.85)
	prompt.key = key
	prompt.text = text
	prompt.layout(_pad)
	prompt.goal = 1.0


func hide_prompt() -> void:
	prompt.goal = 0.0


# ================================================================== диалог (субтитры)

class SpeakerBadge extends Control:
	## Дед Ом на связи: «Ω» в янтарном кружке-наклейке, волны рации и подпрыгивание, пока говорит.
	var talk := 0.0
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.5 - 10.0
		var c := size * 0.5 + Vector2(0, -absf(sin(_t * 7.0)) * 2.0 * clampf(talk, 0.0, 1.0))
		draw_circle(c, r + 10.0 + 4.0 * talk, Color(UiKit.AMBER, 0.12 + 0.12 * talk))
		draw_circle(c + Vector2(0, 5), r + 4.0, Color(0.03, 0.01, 0.07, 0.45))
		draw_circle(c, r + 4.0, UiKit.PLUM)
		draw_circle(c, r, UiKit.AMBER)
		draw_circle(c + Vector2(0, r * 0.15), r * 0.85, Color(1.0, 0.64, 0.18))
		draw_circle(c + Vector2(-r * 0.35, -r * 0.4), r * 0.28, Color(1, 1, 1, 0.35))
		var f := UiKit.toy(1.6)
		var fs := int(r * 1.25)
		var w := f.get_string_size("Ω", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, c + Vector2(-w * 0.5, fs * 0.36), "Ω", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.PLUM)
		for i in 3:
			var a := 0.2 + 0.8 * clampf(talk - i * 0.3, 0.0, 1.0)
			draw_arc(c + Vector2(r * 0.72, -r * 0.72), 9.0 + i * 7.0, -PI * 0.5, 0.0, 12, Color(UiKit.AMBER, a), 3.5, true)


func _build_dialog() -> void:
	dialog_shade = TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.04, 0.02, 0.08, 0.0))
	g.set_color(1, Color(0.04, 0.02, 0.08, 0.82))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 8
	gt.height = 128
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	dialog_shade.texture = gt
	dialog_shade.stretch_mode = TextureRect.STRETCH_SCALE
	dialog_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dialog_shade.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dialog_shade.offset_top = -380
	dialog_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog_shade.modulate.a = 0.0
	root.add_child(dialog_shade)
	dialog_box = HBoxContainer.new()
	dialog_box.anchor_left = 0.5
	dialog_box.anchor_right = 0.5
	dialog_box.anchor_top = 1.0
	dialog_box.anchor_bottom = 1.0
	dialog_box.offset_left = -588
	dialog_box.offset_right = 588
	dialog_box.offset_bottom = -44
	dialog_box.offset_top = -44 - 132
	dialog_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dialog_box.add_theme_constant_override("separation", 24)
	dialog_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog_box.modulate.a = 0.0
	speaker = SpeakerBadge.new()
	speaker.custom_minimum_size = Vector2(96, 96)
	speaker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_END
	v.add_theme_constant_override("separation", 6)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 12)
	var pill := PanelContainer.new()
	var ps := StyleBoxFlat.new()
	ps.bg_color = UiKit.AMBER
	ps.set_corner_radius_all(15)
	ps.set_border_width_all(3)
	ps.border_color = UiKit.PLUM
	ps.content_margin_left = 14
	ps.content_margin_right = 14
	ps.content_margin_top = 3
	ps.content_margin_bottom = 4
	ps.anti_aliasing = true
	pill.add_theme_stylebox_override("panel", ps)
	dialog_name = UiKit.label("ДЕД ОМ", 18, UiKit.PLUM, UiKit.toy(1.3, 2))
	pill.add_child(dialog_name)
	dialog_via = _outlined(UiKit.label("по рации", 19, UiKit.DIM, UiKit.toy(0.6)), 6)
	name_row.add_child(pill)
	name_row.add_child(dialog_via)
	dialog_text = RichTextLabel.new()
	dialog_text.bbcode_enabled = true
	dialog_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	dialog_text.fit_content = true
	dialog_text.scroll_active = false
	dialog_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog_text.add_theme_font_override("normal_font", UiKit.toy(0.75))
	dialog_text.add_theme_font_override("bold_font", UiKit.toy(1.5))
	dialog_text.add_theme_font_size_override("normal_font_size", 29)
	dialog_text.add_theme_font_size_override("bold_font_size", 29)
	dialog_text.add_theme_color_override("default_color", UiKit.CREAM)
	dialog_text.add_theme_color_override("font_outline_color", UiKit.PLUM)
	dialog_text.add_theme_constant_override("outline_size", 6)
	dialog_text.add_theme_color_override("font_shadow_color", Color(0.03, 0.01, 0.07, 0.5))
	dialog_text.add_theme_constant_override("shadow_offset_y", 3)
	dialog_text.add_theme_constant_override("shadow_offset_x", 0)
	dialog_text.add_theme_constant_override("line_separation", 2)
	dialog_text.custom_minimum_size = Vector2(0, 42)
	dialog_next = _outlined(UiKit.label("Enter  ·  Дальше", 18, UiKit.AMBER, UiKit.toy(0.85)), 5)
	dialog_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dialog_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dialog_next.modulate.a = 0.0
	v.add_child(name_row)
	v.add_child(dialog_text)
	name_row.add_child(dialog_next)
	dialog_box.add_child(speaker)
	dialog_box.add_child(v)
	root.add_child(dialog_box)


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
	var parts := _speaker.split("·")
	dialog_name.text = parts[0].strip_edges().to_upper()
	dialog_via.text = parts[1].strip_edges() if parts.size() > 1 else ""
	dialog_text.text = item[1]
	_chars = 0.0
	dialog_text.visible_characters = 0
	dialog_next.modulate.a = 0.0
	_line_done_t = -1.0
	_hold = clampf(1.6 + dialog_text.get_total_character_count() * 0.035, 2.2, 6.5)
	Sfx.play("radio", -14.0 if dialog_active else -6.0, 0.03)
	if not dialog_active:
		dialog_active = true
		Sfx.duck("radio", -3.5, 0.18)
		if _dialog_tw:
			_dialog_tw.kill()
		var tw := create_tween()
		_dialog_tw = tw
		dialog_box.pivot_offset = Vector2(dialog_box.size.x * 0.5, dialog_box.size.y)
		dialog_box.scale = Vector2(0.94, 0.94)
		tw.tween_property(dialog_box, "modulate:a", 1.0, 0.25)
		tw.parallel().tween_property(dialog_box, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(dialog_shade, "modulate:a", 1.0, 0.35)
	else:
		speaker.talk = 1.0


func _close_dialog() -> void:
	if not dialog_active:
		return
	dialog_active = false
	Sfx.duck("radio", 0.0, 0.45)
	if _dialog_tw:
		_dialog_tw.kill()
	var tw := create_tween()
	_dialog_tw = tw
	tw.tween_property(dialog_box, "modulate:a", 0.0, 0.25)
	tw.parallel().tween_property(dialog_shade, "modulate:a", 0.0, 0.4)
	dialog_finished.emit()


func _process(delta: float) -> void:
	if dialog_active:
		var total := dialog_text.get_total_character_count()
		if dialog_text.visible_characters >= 0 and dialog_text.visible_characters < total:
			_chars += _chars_per_sec * delta
			dialog_text.visible_characters = mini(total, int(_chars))
			speaker.talk = fmod(Time.get_ticks_msec() * 0.004, 1.6)
		else:
			speaker.talk *= exp(-5.0 * delta)
			if _line_done_t < 0.0:
				_line_done_t = 0.0
			_line_done_t += delta
			dialog_next.modulate.a = 0.86 + 0.14 * sin(Time.get_ticks_msec() * 0.004)
			if _line_done_t > _hold:
				_next_line()
	_update_game_ui(delta)
	# Во время реплики или заставки управление заблокировано.
	hints.visible = not dialog_active and not notebook.visible and _game_alpha > 0.92
	_update_iris()


func _update_game_ui(delta: float) -> void:
	if mode == "room":
		_update_room_ui(delta)
		return
	if mode == "device":
		_update_device_ui(delta)
		return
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
		step_ring.set_done(step)
		step_label.text = ("Ремонт завершён!" if step >= 4 else "Шаг %d / 4 · %s" % [step + 1, STEPS[step]]).to_upper()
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
			quest_dist.text = "%d мм" % roundi(d) if d > 4.0 else "Рядом"


func _update_device_ui(delta: float) -> void:
	var goal := 0.0
	if device and device.active and not device.intro and not end_screen.visible:
		goal = 0.45 if device.busy else 1.0
	_game_alpha = move_toward(_game_alpha, goal, delta * 2.5)
	game_ui.modulate.a = _game_alpha
	if device == null:
		return
	var steps: Array = device.steps
	var step: int = device.step
	if step != _step:
		_step = step
		step_ring.set_done(step)
		step_label.text = ("Починено!" if step >= steps.size() else "Шаг %d / %d · %s" % [step + 1, steps.size(), steps[step]["name"]]).to_upper()
	_dist_t -= delta
	if _dist_t <= 0.0:
		_dist_t = 0.12
		var tp: Variant = device.target_pos()
		if tp == null or hero == null:
			quest_dist.text = ""
		else:
			var d := Vector2(tp.x - hero.global_position.x, tp.z - hero.global_position.z).length()
			quest_dist.text = "%d мм" % roundi(d) if d > 7.0 else "Рядом"


func _update_room_ui(delta: float) -> void:
	var goal := 0.0
	if world and world.active and not end_screen.visible:
		goal = 0.45 if world.busy else 1.0
	_game_alpha = move_toward(_game_alpha, goal, delta * 2.5)
	game_ui.modulate.a = _game_alpha
	var dn := Progress.done_count()
	if dn != _step:
		_step = dn
		step_ring.set_done(dn)
		step_label.text = "ПОЧИНЕНО  %d / %d" % [dn, TaskDefs.LIST.size()]
	_dist_t -= delta
	if _dist_t <= 0.0:
		_dist_t = 0.15
		var tp: Variant = world.tracked_pos() if world else null
		if tp == null or hero == null:
			quest_dist.text = ""
		else:
			var d := Vector2(tp.x - hero.global_position.x, tp.z - hero.global_position.z).length()
			quest_dist.text = WorldMarkers._dist(d) if d > 8.0 else "Рядом"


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


## Шторка сжимается к герою (если его видно), иначе к центру экрана.
func _update_iris() -> void:
	if fade_rect.color.a <= 0.001:
		return
	var c := Vector2(0.5, 0.46)
	var cam := get_viewport().get_camera_3d()
	if hero and cam and (hero.get_node("Visual") as Node3D).visible:
		var p := hero.global_position + Vector3.UP * 1.6
		if not cam.is_position_behind(p):
			var s := cam.unproject_position(p) / root.get_viewport_rect().size
			c = Vector2(clampf(s.x, 0.15, 0.85), clampf(s.y, 0.15, 0.85))
	(fade_rect.material as ShaderMaterial).set_shader_parameter("center", c)


func _input(event: InputEvent) -> void:
	var pad_input := event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4)
	if not pad_input and not (event is InputEventKey or event is InputEventMouseButton):
		return
	if pad_input != _pad:
		_pad = pad_input
		_refresh_hints()
		prompt.layout(_pad)
		dialog_next.text = ("A" if _pad else "Enter") + "  ·  Дальше"
		notes_page.pad = _pad
		notes_page.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("advance") and dialog_active:
		if dialog_text.visible_characters >= 0 and dialog_text.visible_characters < dialog_text.get_total_character_count():
			dialog_text.visible_characters = -1
		else:
			_next_line()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("notebook") and mode == "episode" and notebook_unlocked and not end_screen.visible:
		show_notebook(not _notes_open)
		get_viewport().set_input_as_handled()
	elif end_screen.visible and end_screen.modulate.a > 0.95:
		if event.is_action_pressed("advance") or event.is_action_pressed("interact"):
			end_closed.emit(false)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("pause"):
			end_closed.emit(true)
			get_viewport().set_input_as_handled()


# ================================================================== мультиметр

class Gauge extends Control:
	## Стрелочный прибор 0–60 мА: зоны «мало / норма / сгорит», стрелка на пружине с перелётом,
	## при перегрузке упирается в край и дрожит.
	const MAX := 60.0
	var generic := false        ## без чисел на шкале: «мало / норма / много»
	var value := 0.0
	var shown := 0.0
	var vel := 0.0
	var col := UiKit.GREEN
	var _t := 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		var target := clampf(value, 0.0, MAX)
		vel += (target - shown) * 70.0 * delta
		vel *= exp(-5.5 * delta)
		shown += vel * delta
		queue_redraw()

	func _ang(v: float) -> float:
		return PI + PI * clampf(v / MAX, 0.0, 1.0)

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y - 18.0)
		var r := minf(size.x * 0.44, size.y - 40.0)
		draw_arc(c, r, PI, TAU, 64, UiKit.PLUM, 30.0, true)
		draw_arc(c, r, PI, TAU, 64, Color(1, 1, 1, 0.1), 22.0, true)
		for z in [[0.0, 10.0, Color(1.0, 0.8, 0.3)], [15.0, 25.0, UiKit.GREEN], [50.0, 60.0, UiKit.RED]]:
			draw_arc(c, r, _ang(z[0]), _ang(z[1]), 16, Color(z[2], 0.85), 22.0, true)
		var f := UiKit.toy(1.0)
		for v in [0, 10, 20, 30, 40, 50, 60]:
			var ta := _ang(v)
			var td := Vector2(cos(ta), sin(ta))
			draw_line(c + td * (r - 19.0), c + td * (r - 30.0), Color(UiKit.CREAM, 0.6), 2.5, true)
			if generic:
				continue
			var s := str(v)
			var sw := UiKit.text_width(f, s, 15)
			draw_string(f, c + td * (r - 46.0) + Vector2(-sw * 0.5, 6.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(UiKit.CREAM, 0.7))
		# Сектор проверки в устройствах показывает вердикт, не величину.
		var labels := [[5.0, "мало"], [20.0, "норма"], [55.0, "сгорит"]]
		if generic:
			labels = [[5.0, "сбой"], [20.0, "норма"], [55.0, "риск"]]
		for lab in labels:
			var la := _ang(lab[0])
			var ld := Vector2(cos(la), sin(la))
			var lw := UiKit.text_width(f, lab[1], 14)
			UiKit.draw_text(self, f, c + ld * (r + 30.0) + Vector2(-lw * 0.5, 5.0), lab[1], 14, Color(UiKit.CREAM, 0.85), 5, UiKit.PLUM)
		var jitter := sin(_t * 47.0) * 0.025 if value > MAX else 0.0
		var ang := _ang(shown) + jitter
		var dir := Vector2(cos(ang), sin(ang))
		draw_line(c, c + dir * (r - 8.0), UiKit.PLUM, 10.0, true)
		draw_line(c, c + dir * (r - 10.0), col.lightened(0.2), 5.0, true)
		draw_circle(c, 15.0, UiKit.PLUM)
		draw_circle(c, 10.0, col)
		draw_circle(c + Vector2(-3, -3), 3.5, Color(1, 1, 1, 0.6))


func _build_meter() -> void:
	meter = PanelContainer.new()
	meter.add_theme_stylebox_override("panel", surface(26, 24.0))
	meter.modulate.a = 0.0
	meter.hide()
	meter.set_anchors_preset(Control.PRESET_CENTER_TOP)
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	meter_caption = UiKit.caption("Ток через светодиод", 16, UiKit.DIM)
	meter_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gauge = Gauge.new()
	gauge.custom_minimum_size = Vector2(520, 236)
	meter_value = _outlined(UiKit.label("", 56, UiKit.GREEN, UiKit.toy(1.6)), 10)
	meter_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meter_formula = UiKit.label("", 20, UiKit.DIM, UiKit.toy(0.55))
	meter_formula.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(meter_caption)
	v.add_child(gauge)
	v.add_child(meter_value)
	v.add_child(meter_formula)
	meter.add_child(v)
	root.add_child(meter)


## verdict: -1 мало, 0 норма, 1 слишком много
## verdict: −2 — ничего / не туда, −1 — мало, 0 — норма, 1 — много (сгорит).
## caption — свой заголовок прибора (внутри других устройств): шкала без чисел, стрелка по вердикту.
func show_current(text: String, verdict: int, formula := "", caption := "") -> void:
	var col := UiKit.GREEN if verdict == 0 else (UiKit.RED if verdict > 0 or verdict == -2 else Color(1.0, 0.8, 0.3))
	meter_value.text = text
	meter_value.add_theme_color_override("font_color", col)
	meter_formula.text = formula
	meter_formula.visible = formula != ""
	meter_caption.text = (caption if caption != "" else "Ток через светодиод").to_upper()
	gauge.generic = caption != ""
	if gauge.generic:
		gauge.value = {-2: 0.0, -1: 7.0, 0: 20.0, 1: 66.0}.get(verdict, 0.0)
	else:
		var num := text.replace(",", ".").replace(" ", "")
		var digits := ""
		for ch in num:
			if ch in "0123456789.":
				digits += ch
			elif digits != "":
				break
		gauge.value = minf(digits.to_float() if digits != "" else 0.0, 999.0)
	gauge.shown = 0.0
	gauge.vel = 0.0
	gauge.col = col
	if _notes_open:
		show_notebook(false)
	if _meter_tw:
		_meter_tw.kill()
	meter.show()
	meter.reset_size()
	meter.offset_left = -roundf(meter.size.x * 0.5)
	meter.offset_right = meter.offset_left + meter.get_combined_minimum_size().x
	meter.offset_top = 30
	meter.offset_bottom = 30 + meter.get_combined_minimum_size().y
	if toast.visible:
		toast.position.y = meter.position.y + meter.size.y + 16.0
	meter.pivot_offset = Vector2(meter.size.x * 0.5, 0)
	meter.scale = Vector2(0.94, 0.94)
	var tw := create_tween()
	_meter_tw = tw
	tw.tween_property(meter, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(meter, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(meter, "modulate:a", 0.0, 0.36).set_delay(5.0)
	tw.tween_callback(meter.hide)


# ================================================================== тетрадь

func _build_notebook() -> void:
	notebook = Control.new()
	notebook.set_anchors_preset(Control.PRESET_FULL_RECT)
	notebook.modulate.a = 0.0
	notebook.hide()
	root.add_child(notebook)
	var shade := ColorRect.new()
	shade.color = Color("130f2c99")
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	notebook.add_child(shade)
	notes_page = FieldNotes.new()
	_anchor(notes_page, Control.PRESET_CENTER, Vector2(0, -90), FieldNotes.PAPER)
	notebook.add_child(notes_page)


func show_notebook(on: bool) -> void:
	if on == _notes_open:
		return
	_notes_open = on
	Sfx.play("notebook", -4.0, 0.05)
	if _notes_tw:
		_notes_tw.kill()
	var tw := create_tween()
	_notes_tw = tw
	if on:
		game_ui.hide()
		if _toast_tw:
			_toast_tw.kill()
		toast.hide()
		if _meter_tw:
			_meter_tw.kill()
		meter.hide()
		notebook.show()
		notes_page.scale = Vector2(0.94, 0.94)
		notes_page.rotation = -0.024
		tw.tween_property(notebook, "modulate:a", 1.0, 0.18)
		tw.parallel().tween_property(notes_page, "rotation", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(notes_page, "scale", Vector2.ONE, 0.29).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(notebook, "modulate:a", 0.0, 0.15)
		tw.parallel().tween_property(notes_page, "scale", Vector2(0.97, 0.97), 0.15)
		tw.tween_callback(notebook.hide)
		tw.tween_callback(game_ui.show)
		tw.tween_callback(func(): notes_page.rotation = 0.0)


# ================================================================== титр главы, уведомления



class Swoosh extends Control:
	## Рисованное подчёркивание под названием главы: проводится слева направо, на кончике — искра.
	var k := 0.0
	var col := UiKit.AMBER

	func _draw() -> void:
		if k <= 0.0:
			return
		var pts := PackedVector2Array()
		var n := 40
		var w := size.x
		for i in int(n * clampf(k, 0.0, 1.0)) + 1:
			var t := float(i) / n
			pts.append(Vector2(t * w, size.y * 0.5 + sin(t * PI * 1.4 + 0.3) * 7.0 - t * 6.0))
		if pts.size() < 2:
			return
		draw_polyline(pts, UiKit.PLUM, 17.0, true)
		draw_polyline(pts, col, 10.0, true)
		var tip := pts[pts.size() - 1]
		if k < 1.0:
			draw_circle(tip, 11.0, Color(1, 0.95, 0.7, 0.5))
			draw_circle(tip, 6.0, Color.WHITE)


func _build_title() -> void:
	chapter = VBoxContainer.new()
	chapter.alignment = BoxContainer.ALIGNMENT_CENTER
	chapter.set_anchors_preset(Control.PRESET_FULL_RECT)
	chapter.offset_bottom = -120
	chapter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chapter.add_theme_constant_override("separation", 0)
	chapter_cap = _outlined(UiKit.caption("Кроха · Эпизод 1", 26, UiKit.AMBER), 8)
	chapter_cap.text = "КРОХИ  ·  ЭПИЗОД 1"
	chapter_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chapter_word = UiFx.WaveText.new("ПУЛЬТ", 168, [Color(1.0, 0.93, 0.8)], 1.9)
	chapter_word.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	chapter_word.wave = 2.0
	chapter_word.tilt = 0.007
	chapter_line = Swoosh.new()
	chapter_line.custom_minimum_size = Vector2(560, 40)
	chapter_line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	chapter_sub = _outlined(UiKit.label("Почини пульт изнутри — паяльником и законом Ома", 28, UiKit.CREAM, UiKit.toy(0.6)), 8)
	chapter_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for n in [chapter_cap, chapter_word, chapter_line, chapter_sub]:
		chapter.add_child(n)
	chapter.modulate.a = 0.0
	chapter.hide()
	root.add_child(chapter)


func show_title(hold := 2.6, cap := "", word := "", sub := "") -> void:
	if _chapter_tw:
		_chapter_tw.kill()
	if cap != "":
		chapter_cap.text = cap
	if word != "":
		chapter_word.set_text(word)
	if sub != "":
		chapter_sub.text = sub
	chapter.show()
	chapter.modulate.a = 1.0
	chapter_word.appear = 0.0
	chapter_line.k = 0.0
	chapter_cap.modulate.a = 0.0
	chapter_sub.modulate.a = 0.0
	chapter_line.col = UiKit.hero_tint()
	var tw := create_tween()
	_chapter_tw = tw
	tw.tween_property(chapter_cap, "modulate:a", 1.0, 0.4)
	tw.parallel().tween_property(chapter_word, "appear", 1.0, 0.9).set_delay(0.15)
	tw.parallel().tween_method(func(v: float):
		chapter_line.k = v
		chapter_line.queue_redraw(), 0.0, 1.0, 0.55).set_delay(0.7)
	tw.parallel().tween_property(chapter_sub, "modulate:a", 1.0, 0.5).set_delay(1.0)
	tw.tween_property(chapter, "modulate:a", 0.0, 1.0).set_delay(hold)
	tw.tween_callback(chapter.hide)


class ToastIcon extends Control:
	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 17.0, UiKit.AMBER, true, -1, true)
		UiKit.draw_bolt(self, c, 23.0, UiKit.PLUM_DEEP, UiKit.AMBER)


class ToastKey extends Control:
	var text := ""

	func _draw() -> void:
		UiKit.draw_key(self, Rect2(Vector2.ZERO, size), text, 16)


func _build_toast() -> void:
	toast = PanelContainer.new()
	var st := surface(22, 16.0)
	st.content_margin_right = 20
	toast.add_theme_stylebox_override("panel", st)
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.modulate.a = 0.0
	toast.hide()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var icon := ToastIcon.new()
	icon.custom_minimum_size = Vector2(36, 36)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toast_label = UiKit.label("", 23, UiKit.CREAM, UiKit.toy(0.7))
	toast_label.add_theme_constant_override("line_spacing", -2)
	toast_key = ToastKey.new()
	toast_key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(icon)
	h.add_child(toast_label)
	h.add_child(toast_key)
	toast.add_child(h)
	root.add_child(toast)


var _toast_tw: Tween


func show_toast(text: String, hold := 2.2, key := "") -> void:
	if _notes_open:
		return
	if _toast_tw:
		_toast_tw.kill()
	toast_key.visible = not key.is_empty()
	toast_key.text = KeyHints.PAD.get(key, key) if _pad else key
	toast_key.custom_minimum_size = Vector2(UiKit.key_width(toast_key.text), 34)
	toast_key.queue_redraw()
	var face := toast_label.get_theme_font("font")
	toast_label.text = _balanced(text, face, 23, 712.0)
	toast.show()
	toast.reset_size()
	var target := 106.0
	if meter.visible:
		target = maxf(target, meter.position.y + meter.size.y + 16.0)
	toast.offset_left = -roundf(toast.size.x * 0.5)
	toast.offset_right = toast.offset_left + toast.get_combined_minimum_size().x
	toast.offset_top = target
	toast.offset_bottom = target + toast.get_combined_minimum_size().y
	toast.pivot_offset = toast.size * 0.5
	toast.scale = Vector2(0.96, 0.96)
	var tw := create_tween()
	_toast_tw = tw
	tw.tween_property(toast, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(toast, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(toast, "modulate:a", 0.0, 0.28).set_delay(hold)
	tw.tween_callback(toast.hide)


# ================================================================== затемнение

## Шторка-диафрагма: alpha 1 — экран закрыт (круг сжимается к герою), 0 — открыт.
func fade_to(alpha: float, time := 0.6) -> Signal:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", alpha, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tw.finished


# ================================================================== финальный экран

func _build_end() -> void:
	end_screen = Control.new()
	end_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_screen.visible = false
	end_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.material = UiFx.shader_material(UiFx.BLUR_SHADER)
	(bg.material as ShaderMaterial).set_shader_parameter("tint", Color(0.07, 0.035, 0.13, 0.55))
	end_screen.add_child(bg)
	UiFx.sparkles(end_screen, Rect2(0, 0, 1920, 1080), 40)
	# слева — герой во весь рост
	var left := Control.new()
	left.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	left.offset_left = 90
	left.offset_right = 90 + 640
	left.offset_top = -470
	left.offset_bottom = 470
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_screen.add_child(left)
	var glow := Menu.PauseGlow.new()
	glow.position = Vector2(40, 100)
	glow.size = Vector2(560, 740)
	left.add_child(glow)
	end_portrait = HeroPortrait.new()
	end_portrait.full_body = true
	end_portrait.position = Vector2(50, 130)
	end_portrait.size = Vector2(540, 660)
	left.add_child(end_portrait)
	# справа — итоги
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	v.offset_left = -1160
	v.offset_right = -110
	v.offset_top = -420
	v.offset_bottom = 420
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var a := _outlined(UiKit.caption("Все девять приборов починены", 26, UiKit.AMBER), 8)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_title = UiFx.WaveText.new("ДЕТСКАЯ СПАСЕНА!", 104, OpeningArt.LOGO, 1.8)
	end_title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var b := _outlined(UiKit.label("Глюк проиграл. Мультики идут, малыш спит спокойно.", 29, UiKit.CREAM, UiKit.toy(0.6)), 8)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_chips = HBoxContainer.new()
	end_chips.alignment = BoxContainer.ALIGNMENT_CENTER
	end_chips.add_theme_constant_override("separation", 18)
	end_stats = _outlined(UiKit.label("", 24, UiKit.CREAM, UiKit.toy(0.6)), 6)
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.09, 0.055, 0.16, 0.92), 26, 24.0))
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var f := UiKit.label("9 приборов — 9 законов физики", 30, UiKit.AMBER, UiKit.toy(1.2))
	f.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(f)
	var hb := UiFx.HintBar.new([[["ENTER"], "играть дальше"], [["ESC"], "главное меню"]], 20)
	hb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for n in [a, end_title, b, end_chips, end_stats, card, hb]:
		v.add_child(n)
	end_screen.add_child(v)
	root.add_child(end_screen)


func _stat_chip(value: String, caption: String, tint: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.09, 0.055, 0.16, 0.94), 28, 26.0, Color(tint, 0.7), 3))
	p.custom_minimum_size = Vector2(250, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var big := UiKit.title(value, 62, tint.lightened(0.1), 1.6)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cap := UiKit.caption(caption, 15, UiKit.DIM)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(big)
	v.add_child(cap)
	p.add_child(v)
	return p


## Число для плашки итогов: 2.0 → «2» (числа из JSON приходят дробными).
static func _num(v: Variant) -> String:
	if v is float and is_equal_approx(v, roundf(v)):
		return str(int(v))
	return str(v)


## Убрать финальный экран (игрок играет дальше).
func hide_end() -> void:
	var tw := create_tween()
	tw.tween_property(end_screen, "modulate:a", 0.0, 0.4)
	await tw.finished
	end_screen.visible = false


func show_end(stats: Variant) -> void:
	for c in end_chips.get_children():
		c.queue_free()
	end_stats.text = ""
	if stats is Dictionary:
		var tint := UiKit.hero_tint()
		end_chips.add_child(_stat_chip("%s / %s" % [_num(stats.get("stars", 0)), _num(stats.get("max_stars", 27))], "звёзд", UiKit.AMBER))
		end_chips.add_child(_stat_chip(str(stats.get("time", "")), "лучшее время, сумма", tint))
		end_chips.add_child(_stat_chip("%s из %s" % [_num(stats.get("clean", 0)), _num(stats.get("total", 9))], "без ошибок", UiKit.GREEN))
	else:
		end_stats.text = str(stats)
	end_screen.visible = true
	end_screen.modulate.a = 0.0
	end_title.appear = 0.0
	portrait.express("laugh", 6.0)
	end_portrait.express("laugh", 8.0)
	var tw := create_tween()
	tw.tween_property(end_screen, "modulate:a", 1.0, 0.9)
	tw.parallel().tween_property(end_title, "appear", 1.0, 1.3).set_delay(0.4)
	await get_tree().process_frame
	var i := 0
	for chip: Control in end_chips.get_children():
		chip.pivot_offset = chip.size * 0.5
		chip.scale = Vector2.ZERO
		var ct := create_tween()
		ct.tween_property(chip, "scale", Vector2.ONE, 0.5).set_delay(1.1 + i * 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		i += 1
	var vs := root.get_viewport_rect().size
	UiFx.confetti(end_screen, Vector2(vs.x * 0.3, vs.y + 20), 130)
	UiFx.confetti(end_screen, Vector2(vs.x * 0.72, vs.y + 20), 130)
	await get_tree().create_timer(1.4).timeout
	UiFx.confetti(end_screen, Vector2(vs.x * 0.5, -30), 120, [], false)
