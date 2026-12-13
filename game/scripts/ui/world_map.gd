class_name WorldMap
extends CanvasLayer
## Карта детской на M (как карта мира в Shadow Fight): настоящий вид комнаты сверху,
## на нём метки поломок. Клик по метке — справа выезжает карточка: фото прибора, сложность,
## звёзды, закон физики. Починенные места (и лагерь) — кнопка «Телепорт».

signal closed
signal teleport_requested(id: String)
signal track_requested(id: String)

const ROOM_W := 372.0
const ROOM_H := 310.0
const TEX_W := 1488
const TEX_H := 1240

var world: Node                 ## OpenWorld
var is_open := false
var selected := ""

var root: Control
var bg: ColorRect
var header: VBoxContainer
var legend: HBoxContainer
var counters: HBoxContainer
var hint: Label
var _transition: Tween
var _card_tween: Tween
var _closing := false
var _card_height := 978.0
var view: MapView
var vp: SubViewport
var cam: Camera3D
var pvp: SubViewport
var pcam: Camera3D
var card: PanelContainer
var c_tier: Label
var c_title: Label
var c_topic: Label
var c_photo: TextureRect
var c_desc: Label
var c_stars: StarsRow
var c_crit: Label
var c_status: Label
var b_tp: Button
var b_track: Button
var _env: Environment
var _card_x := 0.0


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	bg = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.material = UiFx.shader_material("shader_type canvas_item;

float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	vec3 a = vec3(0.10, 0.055, 0.19);
	vec3 b = vec3(0.035, 0.02, 0.075);
	float r = length((uv - vec2(0.36, 0.48)) * vec2(1.6, 1.0));
	vec3 c = mix(a, b, smoothstep(0.1, 1.1, r));
	vec2 g = uv * vec2(90.0, 50.0);
	vec2 cell = floor(g);
	float s = step(0.985, h(cell)) * (0.5 + 0.5 * sin(TIME * (1.0 + h(cell + 3.0) * 3.0) + h(cell) * 30.0));
	float d = length(fract(g) - 0.5);
	c += vec3(0.9, 0.85, 1.0) * s * (1.0 - smoothstep(0.0, 0.2, d)) * 0.45;
	COLOR = vec4(c, 1.0);
}")
	root.add_child(bg)
	_build_render()
	_build_header()
	_build_view()
	_build_card()
	hint = UiKit.label("ЛКМ или стрелки — выбор    ·    Enter — действие    ·    E — цель    ·    M / Esc — закрыть", 18, UiKit.DIM, UiKit.toy(0.55))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hint)
	root.resized.connect(_layout)


# ------------------------------------------------------------------ рендер комнаты сверху

func _build_render() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.05, 0.03, 0.1)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.86, 0.8, 1.0)
	_env.ambient_light_energy = 1.05
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.15
	_env.glow_enabled = true
	_env.glow_intensity = 0.35
	_env.glow_hdr_threshold = 1.2
	_env.ssao_enabled = not OS.has_feature("web")
	_env.ssao_radius = 4.0
	_env.ssao_intensity = 2.5
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.15
	_env.adjustment_contrast = 1.06
	vp = SubViewport.new()
	vp.size = Vector2i(TEX_W, TEX_H)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.msaa_3d = Viewport.MSAA_DISABLED if OS.has_feature("web") else Viewport.MSAA_4X
	vp.positional_shadow_atlas_size = 2048
	root.add_child(vp)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = ROOM_H
	cam.near = 1.0
	cam.far = 1200.0
	cam.cull_mask = 0xFFFFF & ~Playroom.CEILING_LAYER & ~OpenWorld.HERO_LAYER
	cam.environment = _env
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 700, 0.001), Vector3.ZERO, Vector3.FORWARD)
	cam.current = true
	pvp = SubViewport.new()
	pvp.size = Vector2i(864, 448)
	pvp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pvp.msaa_3d = Viewport.MSAA_DISABLED if OS.has_feature("web") else Viewport.MSAA_4X
	root.add_child(pvp)
	pcam = Camera3D.new()
	pcam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	pcam.fov = 42.0
	pcam.near = 0.5
	pcam.far = 900.0
	pcam.cull_mask = 0xFFFFF & ~OpenWorld.HERO_LAYER
	var penv := _env.duplicate() as Environment
	penv.ambient_light_energy = 0.75
	penv.tonemap_exposure = 1.25
	pcam.environment = penv
	pvp.add_child(pcam)
	pcam.current = true


## Снимок комнаты сверху (героя на нём нет — он на своём слое). Нужен и мини-карте.
func render_snapshot() -> void:
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE


static func world_to_uv(p: Vector3) -> Vector2:
	return Vector2(0.5 + p.x / ROOM_W, 0.5 + p.z / ROOM_H)


# ------------------------------------------------------------------ шапка

func _build_header() -> void:
	header = VBoxContainer.new()
	header.add_theme_constant_override("separation", -3)
	root.add_child(header)
	header.add_child(UiKit.caption("Детская   /   Ночная смена", 16))
	header.add_child(UiKit.title("Карта поломок", 54, UiKit.CREAM, 1.25, 3))
	counters = HBoxContainer.new()
	counters.add_theme_constant_override("separation", 24)
	root.add_child(counters)
	legend = HBoxContainer.new()
	legend.add_theme_constant_override("separation", 26)
	root.add_child(legend)


func _refresh_header() -> void:
	for row in [counters, legend]:
		for c in row.get_children():
			row.remove_child(c)
			c.queue_free()
	counters.add_child(UiKit.label("Починено  %d / %d" % [Progress.done_count(), TaskDefs.LIST.size()], 23, UiKit.CREAM, UiKit.toy(0.9)))
	var score := Control.new()
	score.custom_minimum_size = Vector2(115, 38)
	score.draw.connect(func():
		TaskIcons.draw_star(score, Vector2(15, 18), 14, true)
		UiKit.draw_text(score, UiKit.toy(1.05), Vector2(38, 26), "%d / %d" % [Progress.total_stars(), TaskDefs.LIST.size() * 3], 23, UiKit.AMBER))
	counters.add_child(score)
	for tier in 3:
		var open_tier := Progress.tier_unlocked(tier)
		var col: Color = TaskDefs.TIER_COLORS[tier]
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(20, 32)
		dot.draw.connect(func():
			if open_tier:
				dot.draw_circle(Vector2(12, 16), 7.5, col, true, -1, true)
			else:
				TaskIcons.draw_lock(dot, Vector2(12, 16), 23, col))
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 10)
		item.add_child(dot)
		item.add_child(UiKit.label(["Лёгкие", "Средние", "Трудные"][tier], 20, UiKit.CREAM if open_tier else UiKit.DIM, UiKit.toy(0.65)))
		legend.add_child(item)

# ------------------------------------------------------------------ сама карта

func _build_view() -> void:
	view = MapView.new()
	view.map = self
	view.texture = vp.get_texture()
	root.add_child(view)


func _layout() -> void:
	if not is_open or not is_instance_valid(card):
		return
	# Размеры в единицах canvas_items. На широких экранах контент остаётся единым разворотом.
	var vs := root.size
	var gap := 76.0
	var card_w := 564.0
	var h := minf(1000.0, minf(vs.y - 288.0, (vs.x - card_w - gap - 132.0) * ROOM_H / ROOM_W))
	var w := h * ROOM_W / ROOM_H
	var origin := ((vs - Vector2(w + gap + card_w, h + 220)) * 0.5).round()
	header.position = origin
	counters.position = origin + Vector2(w - counters.get_combined_minimum_size().x, 43)
	view.position = origin + Vector2(0, 131)
	view.size = Vector2(w, h).round()
	legend.position = origin + Vector2(roundf((w - legend.get_combined_minimum_size().x) / 2.0), h + 155)
	hint.position = origin + Vector2(0, h + 196)
	hint.size = Vector2(w, 26)
	_card_height = minf(h + 186, 992)
	if _card_tween and _card_tween.is_running():
		_card_tween.kill()
		card.modulate.a = 1.0
	_card_x = origin.x + view.size.x + gap
	card.size = Vector2(card_w, _card_height)
	card.position = Vector2(_card_x, roundf((vs.y - _card_height) * 0.5))
	view.pivot_offset = view.size * 0.5
	view.place_pins()

# ------------------------------------------------------------------ карточка справа

func _build_card() -> void:
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.115, 0.075, 0.19, 1), 32, 32.0, Color(1, 0.94, 0.86, 0.23), 2))
	root.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	c_tier = UiKit.caption("Лёгкое", 16, TaskDefs.TIER_COLORS[0])
	vb.add_child(c_tier)
	c_title = UiKit.label("Пульт", 39, UiKit.CREAM, UiKit.toy(1.25))
	c_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(c_title)
	c_topic = UiKit.label("Закон Ома", 21, UiKit.AMBER, UiKit.toy(1.0))
	var photo_frame := PanelContainer.new()
	photo_frame.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.04, 0.02, 0.08, 1.0), 18, 5.0, Color(1, 0.94, 0.86, 0.25), 2))
	vb.add_child(photo_frame)
	c_photo = TextureRect.new()
	c_photo.texture = pvp.get_texture()
	c_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	c_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	c_photo.custom_minimum_size = Vector2(0, 252)
	c_photo.material = UiFx.shader_material("shader_type canvas_item;
	void fragment(){
		vec2 q = abs(UV - 0.5) * vec2(490.0, 252.0) - vec2(232.0, 113.0);
		float edge = length(max(q,vec2(0.0)));
		COLOR.a *= 1.0 - smoothstep(12.0, 13.0, edge);
	}")
	photo_frame.add_child(c_photo)
	vb.add_child(c_topic)
	c_desc = UiKit.label("", 21, UiKit.CREAM, UiKit.toy(0.3))
	c_desc.add_theme_constant_override("line_spacing", 3)
	c_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(c_desc)
	c_crit = UiKit.caption("Как получить звёзды", 15, UiKit.DIM)
	vb.add_child(c_crit)
	c_stars = StarsRow.new()
	c_stars.custom_minimum_size = Vector2(0, 102)
	vb.add_child(c_stars)
	c_status = UiKit.label("", 19, UiKit.CREAM, UiKit.toy(0.75))

	c_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(c_status)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sp)
	b_tp = _button("ТЕЛЕПОРТ", UiKit.AMBER, true)
	b_tp.pressed.connect(_teleport)
	vb.add_child(b_tp)
	b_track = _button("Отметить цель", Color(0.60, 0.84, 1.0), false)
	b_track.pressed.connect(_track)
	vb.add_child(b_track)
	# У первой карточки Godot вычисляет переносы ещё до раскладки контейнера.
	# Задаём реальную ширину текста сразу и пересчитываем высоту после сортировки.
	for l: Label in [c_title, c_desc, c_status]:
		l.custom_minimum_size.x = 500
		l.size.x = 500
	card.minimum_size_changed.connect(_fit_card)


func _fit_card() -> void:
	if is_open:
		card.size.y = _card_height


func _teleport() -> void:
	if not is_open or _closing or not b_tp.visible or b_tp.disabled:
		return
	Sfx.play("ui_select", -6.0)
	var id := selected
	await close()
	teleport_requested.emit(id)


func _track() -> void:
	if not is_open or _closing or not b_track.visible:
		return
	Sfx.play("ui_select", -8.0)
	if not Progress.is_unlocked(selected):
		select(_next_task())
		return
	Progress.tracked = "" if Progress.tracked == selected else selected
	track_requested.emit(Progress.tracked)
	_fill_card()


func _next_task() -> String:
	for t in TaskDefs.LIST:
		if Progress.is_unlocked(t["id"]) and not Progress.is_done(t["id"]):
			return t["id"]
	return "camp"



func _button(text: String, col: Color, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 62 if primary else 52)
	b.add_theme_font_override("font", UiKit.toy(1.1))
	b.add_theme_font_size_override("font_size", 24 if primary else 22)
	var fg := UiKit.PLUM if primary else UiKit.CREAM
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", Color(0.62, 0.58, 0.7))
	var n := UiKit.sticker(col if primary else Color(0.14, 0.09, 0.25), 22, 16.0, UiKit.PLUM if primary else Color(col, 0.6), 3)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = (col if primary else Color(0.2, 0.13, 0.34)).lightened(0.12)
	var p := n.duplicate() as StyleBoxFlat
	p.shadow_offset = Vector2(0, 2)
	var d := n.duplicate() as StyleBoxFlat
	d.bg_color = Color(0.2, 0.16, 0.28)
	d.border_color = Color(0.3, 0.25, 0.4)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("disabled", d)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.mouse_entered.connect(func(): if not b.disabled: Sfx.play("ui_select", -22.0, 0.05, 1.5))
	return b


func select(id: String) -> void:
	if _closing or (id != "camp" and TaskDefs.get_task(id).is_empty()):
		return
	selected = id
	if _card_tween:
		_card_tween.kill()
	_fill_card()
	_shoot_photo(id)
	card.position.x = _card_x + 16.0
	card.modulate.a = 0.0
	_card_tween = create_tween().set_parallel(true)
	_card_tween.tween_property(card, "position:x", _card_x, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_card_tween.tween_property(card, "modulate:a", 1.0, 0.15)


func _fill_card() -> void:
	var id := selected
	if id == "camp":
		c_tier.text = "БАЗА"
		c_tier.add_theme_color_override("font_color", UiKit.AMBER)
		c_title.text = "Лагерь крох"
		c_topic.text = "Костёр, палатка и Дед Ом на связи"
		c_desc.text = "Отсюда начинается ночная смена. Сюда можно вернуться в любой момент."
		c_stars.visible = false
		c_crit.hide()
		c_status.hide()
		b_tp.show()
		b_tp.disabled = false
		b_tp.text = "Вернуться в лагерь"
		b_track.visible = false
		return
	var t := TaskDefs.get_task(id)
	var tier: int = t["tier"]
	var stars := Progress.get_stars(id)
	var unlocked := Progress.is_unlocked(id)
	var done := Progress.is_done(id)
	c_tier.text = "%s ПОЛОМКА" % ["ЛЁГКАЯ", "СРЕДНЯЯ", "ТРУДНАЯ"][tier]
	c_tier.add_theme_color_override("font_color", TaskDefs.TIER_COLORS[tier])
	c_title.text = t["title"]
	c_topic.text = str(t["topic"])
	c_desc.text = t["desc"]
	c_stars.show()
	c_crit.show()
	c_status.show()
	c_stars.stars = stars
	c_stars.goals = Progress.best_goals.get(id, [])
	c_stars.par = Progress.fmt_time(float(t["par"]))
	c_stars.queue_redraw()
	c_crit.text = "ЛУЧШИЙ РЕЗУЛЬТАТ" if done else "КАК ПОЛУЧИТЬ ЗВЁЗДЫ"
	if done:
		c_status.text = ("Починено   ·   Рекорд %s" % Progress.fmt_time(float(Progress.best_time[id]))) if Progress.best_time.has(id) else "Починено"
		c_status.add_theme_color_override("font_color", Color(0.55, 0.95, 0.65))
	elif unlocked:
		c_status.text = "Цель отмечена на карте" if Progress.tracked == id else "Телепорт откроется после ремонта"
		c_status.add_theme_color_override("font_color", UiKit.AMBER if Progress.tracked == id else UiKit.DIM)
	else:
		c_status.text = "Сначала устрани все %s поломки" % ("лёгкие" if tier == 1 else "средние")
		c_status.add_theme_color_override("font_color", Color(1.0, 0.68, 0.56))
	b_tp.disabled = not done
	b_tp.visible = done
	b_tp.text = "Телепортироваться"
	b_track.show()
	b_track.text = ("Снять отметку" if Progress.tracked == id else "Отметить цель") if unlocked else "К доступной поломке"

## Кадр для карточки: [расстояние, высота взгляда над прибором (доля «top»), угол сверху°, поворот°].
const PHOTO := {
	"remote": [25.0, 0.22, 46.0, 47.0], "flashlight": [22.0, 0.28, 21.0, -68.0],
	"nightlight": [21.0, 0.34, 23.0, 11.0], "lamp": [68.0, 0.43, 28.0, 35.0],
	"speaker": [22.0, 0.30, 14.0, -26.0], "rc": [27.0, 0.28, 29.0, 20.0],
	"console": [38.0, 0.14, 36.0, 19.0], "garland": [48.0, 0.34, 4.0, -24.0],
	"clock": [19.0, 0.30, 15.0, -24.0], "camp": [32.0, 0.08, 38.0, -22.0],
}

func _shoot_photo(id: String) -> void:
	var pos: Vector3
	var top: Vector3
	if id == "camp":
		pos = world.room.mark_pos("camp")
		top = pos + Vector3(0, 10, 0)
	else:
		var m: Dictionary = world.room.mark("dev_" + id)
		pos = world.room.v(m["pos"])
		top = world.room.v(m["top"])
	var p: Array = PHOTO.get(id, [40.0, 0.4, 22.0, 15.0])
	# снимаем со стороны середины комнаты — там всегда свободно
	var dir := Vector3(-pos.x, 0, -pos.z)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, 1)
	dir = dir.rotated(Vector3.UP, deg_to_rad(float(p[3])))
	var look := pos.lerp(top, float(p[1]))
	if id == "lamp":
		look = pos.lerp(world.room.v(world.room.mark("dev_lamp")["head"]), 0.54)
	elif id == "garland":
		# На подоконнике расположен только блок управления. Лампочки висят вверху окна.
		look = world.room.to_global(Vector3(30, 210, -147.8))
		dir = Vector3.BACK
	elif id != "camp":
		look.x = pos.x
		look.z = pos.z
	var el := deg_to_rad(float(p[2]))
	var cp := look + dir * float(p[0]) * cos(el) + Vector3(0, float(p[0]) * sin(el), 0)
	pcam.look_at_from_position(cp, look, Vector3.UP)
	pcam.reset_physics_interpolation()
	await get_tree().process_frame
	if not is_open or selected != id:
		return
	pvp.render_target_update_mode = SubViewport.UPDATE_ONCE


# ------------------------------------------------------------------ открыть / закрыть

func open(focus := "") -> void:
	if is_open:
		return
	is_open = true
	if OS.has_feature("web"):
		print("KROKHI_CURSOR")
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("notebook", -8.0)
	_refresh_header()
	_layout()
	render_snapshot()
	root.modulate.a = 0.0
	view.scale = Vector2(0.98, 0.98)
	_transition = create_tween().set_parallel(true)
	_transition.tween_property(root, "modulate:a", 1.0, 0.18)
	_transition.tween_property(view, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var first := focus if focus != "" else Progress.tracked
	select(first if first == "camp" or not TaskDefs.get_task(first).is_empty() else _next_task())


func close() -> void:
	if not is_open or _closing:
		return
	_closing = true
	_transition.kill()
	Sfx.play("ui_back", -10.0)
	var tw := create_tween()
	tw.tween_property(root, "modulate:a", 0.0, 0.14)
	await tw.finished
	visible = false
	is_open = false
	_closing = false
	get_tree().paused = false
	Game.resume_camera()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not is_open or _closing or event is InputEventMouse or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("map") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
		var ids := TaskDefs.ids()
		ids.append("camp")
		var step := -1 if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up") else 1
		select(ids[posmod(ids.find(selected) + step, ids.size())])
	elif event.is_action_pressed("ui_accept"):
		if b_tp.visible:
			_teleport()
		else:
			_track()
	elif event.is_action_pressed("interact"):
		_track()
	else:
		return
	get_viewport().set_input_as_handled()

# ================================================================== вид карты

class MapView extends Control:
	var map: WorldMap
	var texture: Texture2D
	var hover := ""
	var _t := 0.0
	var _hover_k := {}
	var pins: Array = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		gui_input.connect(_on_input)

	func _process(delta: float) -> void:
		if not map.is_open:
			return
		_t += delta
		for k in _hover_k.keys():
			_hover_k[k] = move_toward(float(_hover_k[k]), 1.0 if k == hover or k == map.selected else 0.0, delta * 6.0)
		queue_redraw()

	# Развести метки по экрану, сохранив точную позицию прибора для выноски.
	# Будильник и колонка стоят на одной полке на разных высотах.
	func place_pins() -> void:
		var w: Node = map.world
		pins.clear()
		hover = ""
		if w == null:
			return
		pins.append({"id": "camp", "pos": w.room.mark_pos("camp"), "tier": -1, "state": "camp", "stars": 0})
		pins.append_array(w.marker_points())
		for pin in pins:
			pin.origin = WorldMap.world_to_uv(pin.pos) * size
			pin.p = pin.origin.clamp(Vector2(50, 50), size - Vector2(50, 50))
			_hover_k[pin.id] = 0.0
		for pass_i in 12:
			for i in pins.size():
				for j in range(i):
					var diff: Vector2 = pins[i].p - pins[j].p
					var dist := diff.length()
					if dist >= 96.0:
						continue
					var move := (diff.normalized() if dist > 0.01 else Vector2.UP) * ((96.0 - dist) * 0.5)
					pins[i].p = (pins[i].p + move).clamp(Vector2(50, 50), size - Vector2(50, 50))
					pins[j].p = (pins[j].p - move).clamp(Vector2(50, 50), size - Vector2(50, 50))

	func _on_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			var h := _pick(e.position)
			if h != hover:
				hover = h
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW
				if h != "":
					Sfx.play("ui_select", -24.0, 0.05, 1.7)
		elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			var h := _pick(e.position)
			if h != "":
				Sfx.play("ui_select", -10.0)
				map.select(h)

	func _pick(p: Vector2) -> String:
		var best := ""
		var bd := 46.0
		for pin in pins:
			var c: Vector2 = pin["p"]
			var d := c.distance_to(p)
			if d < bd:
				bd = d
				best = pin["id"]
		return best

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		UiKit.round_rect(self, Rect2(Vector2(0, 7), size).grow(13), 22, Color(0.03, 0.01, 0.07, 0.65))
		UiKit.round_rect(self, r.grow(12), 21, Color("53416d"))
		UiKit.round_rect(self, r.grow(10), 20, UiKit.PLUM_DEEP)
		if texture:
			draw_texture_rect(texture, r, false, Color(0.91, 0.90, 0.98))
		# Углы чертежа, без подписей поверх светящихся стен.
		for a: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			var d := Vector2.ONE - a * 2
			var at := a * size + d * 6
			draw_polyline(PackedVector2Array([at + Vector2(0, d.y * 20), at, at + Vector2(d.x * 20, 0)]), UiKit.CREAM, 3.0, true)
		for pin in pins:
			if pin.p.distance_to(pin.origin) > 32:
				draw_line(pin.origin, pin.p, UiKit.PLUM, 5.0, true)
				draw_line(pin.origin, pin.p, UiKit.CREAM, 2.0, true)
				draw_circle(pin.origin, 4, UiKit.CREAM, true, -1, true)
		for pin in pins:
			_draw_pin(pin)

		# кроха
		var w: Node = map.world
		if w:
			var hp: Vector2 = WorldMap.world_to_uv(w.hero.global_position) * size
			var label_pos := Vector2.INF
			for delta: Vector2 in [Vector2(0, 32), Vector2(0, -32), Vector2(64, 0), Vector2(-64, 0), Vector2(0, 70), Vector2(0, -70), Vector2(0, -100), Vector2(0, 100)]:
				var test := hp + delta
				if not Rect2(50, 18, size.x - 100, size.y - 36).has_point(test):
					continue
				if pins.all(func(pin): return pin.p.distance_to(test) > 65.0):
					label_pos = test
					break
			var yaw: float = w.hero.facing_yaw
			var fwd := Vector2(sin(yaw), cos(yaw))
			var col := UiKit.hero_tint()
			draw_circle(hp, 22.0 + 4.0 * sin(_t * 4.0), Color(col, 0.18))
			var tip := hp + fwd * 16.0
			var nrm := Vector2(-fwd.y, fwd.x)
			var tri := PackedVector2Array([tip, hp - fwd * 9.0 + nrm * 11.0, hp - fwd * 4.0, hp - fwd * 9.0 - nrm * 11.0])
			draw_colored_polygon(PackedVector2Array([tip + fwd * 3.0, hp - fwd * 12.0 + nrm * 14.0, hp - fwd * 12.0 - nrm * 14.0]), UiKit.PLUM)
			draw_colored_polygon(tri, col)
			if label_pos == Vector2.INF or label_pos.distance_to(hp) > 74:
				return
			var nm := Game.hero_name().to_upper()
			var fs := 14
			var tw := UiKit.toy(1.3).get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			UiKit.round_rect(self, Rect2(label_pos + Vector2(-tw * 0.5 - 8, -11), Vector2(tw + 16, 22)), 11, Color(UiKit.PLUM, 0.9))
			draw_string(UiKit.toy(1.3), label_pos + Vector2(-tw * 0.5, 5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(0.3))

	func _draw_pin(pin: Dictionary) -> void:
		var c: Vector2 = pin["p"]
		var id: String = pin["id"]
		var hk: float = _hover_k.get(id, 0.0)
		var sel := id == map.selected
		var state: String = pin["state"]
		var r := 26.0 * (1.0 + 0.1 * hk)
		var tier: int = pin["tier"]
		var col: Color
		if state == "camp":
			col = UiKit.AMBER
		elif state == "locked":
			col = Color(0.42, 0.37, 0.52)
		elif state == "done":
			col = Color(0.4, 0.9, 0.62)
		else:
			col = TaskDefs.TIER_COLORS[tier]
		if state == "open" and (sel or Progress.tracked == id):
			var k := fmod(_t * 0.7 + float(hash(id) % 10) * 0.1, 1.0)
			draw_arc(c, r + 6.0 + k * 11.0, 0, TAU, 40, Color(col, 0.6 * (1.0 - k)), 3.0, true)
		if sel:
			draw_arc(c, r + 10.0, 0, TAU, 40, UiKit.CREAM, 4.0, true)
		draw_circle(c + Vector2(0, 5), r + 5.0, Color(0.03, 0.01, 0.07, 0.5))
		draw_circle(c, r + 5.0, UiKit.PLUM)
		draw_circle(c, r, col)
		draw_circle(c + Vector2(0, r * 0.15), r * 0.84, col.darkened(0.12))
		draw_arc(c, r - 3, 3.6, 5.3, 20, Color(1, 1, 1, 0.35), 2.0, true)
		if state == "locked":
			TaskIcons.draw_lock(self, c, r * 1.1, Color(UiKit.CREAM, 0.85))
		else:
			TaskIcons.draw(self, id, c, r * 1.3, UiKit.PLUM)
		if tier >= 0:
			for i in tier + 1:
				var px := c + Vector2((i - tier * 0.5) * 12.0, -r - 11.0)
				draw_circle(px, 5.2, UiKit.PLUM)
				draw_circle(px, 3.6, TaskDefs.TIER_COLORS[tier])
		if state == "done":
			for i in 3:
				TaskIcons.draw_star(self, c + Vector2((i - 1) * 17.0, r + 6.0), 7.0, i < int(pin["stars"]))
		if Progress.tracked == id:
			var mark := c + Vector2(r, -r * 0.78)
			draw_circle(mark, 12, UiKit.PLUM)
			draw_circle(mark, 9, UiKit.AMBER)
			draw_circle(mark, 4, UiKit.PLUM)


# ================================================================== три звезды в карточке

class StarsRow extends Control:
	var stars := 0
	var goals: Array = []
	var par := ""

	func _draw() -> void:
		var w := size.x / 3.0
		UiKit.round_rect(self, Rect2(Vector2.ZERO, size), 18, Color("211631"))
		for i in 3:
			var center := (i + 0.5) * w
			if i > 0:
				draw_line(Vector2(i * w, 17), Vector2(i * w, size.y - 17), UiKit.EDGE, 1.5)
			var won: bool = goals[i] if goals.size() == 3 else i < stars
			TaskIcons.draw_star(self, Vector2(center, 34), 21.0, won, 0.55 if won else 0.0)
			var caption: String = ["Починить", "Без ошибок", "До " + par][i]
			if stars == 2 and goals.is_empty():
				# В старом сохранении неизвестно, какой бонус был получен.
				caption = ["Починено", "2 из 3", "Цель  " + par][i]
			draw_string(UiKit.toy(0.7), Vector2(i * w, 82), caption, HORIZONTAL_ALIGNMENT_CENTER, w, 18, UiKit.CREAM)
