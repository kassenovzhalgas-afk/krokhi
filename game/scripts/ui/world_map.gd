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
var chips: HBoxContainer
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
uniform float t = 0.0;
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
	c += vec3(0.9, 0.85, 1.0) * s * smoothstep(0.18, 0.0, d) * 0.7;
	COLOR = vec4(c, 0.97);
}")
	root.add_child(bg)
	_build_render()
	_build_header()
	_build_view()
	_build_card()
	var hint := UiKit.label("ЛКМ — выбрать место   ·   M или Esc — закрыть", 17, Color(UiKit.DIM, 0.85), UiKit.toy(0.9))
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_top = -46
	hint.offset_bottom = -18
	hint.offset_left = -400
	hint.offset_right = 400
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hint)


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
	_env.ssao_enabled = true
	_env.ssao_radius = 4.0
	_env.ssao_intensity = 2.5
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.15
	_env.adjustment_contrast = 1.06
	vp = SubViewport.new()
	vp.size = Vector2i(TEX_W, TEX_H)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.msaa_3d = Viewport.MSAA_4X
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
	pvp.size = Vector2i(560, 330)
	pvp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pvp.msaa_3d = Viewport.MSAA_4X
	root.add_child(pvp)
	pcam = Camera3D.new()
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
	header.position = Vector2(64, 34)
	header.add_theme_constant_override("separation", 2)
	root.add_child(header)
	var cap := UiKit.caption("Ночная смена · Детская", 15, UiKit.AMBER)
	header.add_child(cap)
	var t := UiKit.title("КАРТА ПОЛОМОК", 58, UiKit.CREAM, 1.5)
	header.add_child(t)
	chips = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 12)
	header.add_child(chips)


func _chip(text: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.1, 0.06, 0.18, 0.92), 18, 14.0, Color(col, 0.55), 2))
	var l := UiKit.label(text, 19, col, UiKit.toy(1.2))
	p.add_child(l)
	return p


func _refresh_header() -> void:
	for c in chips.get_children():
		c.queue_free()
	chips.add_child(_chip("★  %d / %d" % [Progress.total_stars(), TaskDefs.LIST.size() * 3], Color(1.0, 0.8, 0.3)))
	chips.add_child(_chip("Починено  %d / %d" % [Progress.done_count(), TaskDefs.LIST.size()], Color(0.5, 0.95, 0.6)))
	for tier in 3:
		var open := Progress.tier_unlocked(tier)
		var col: Color = TaskDefs.TIER_COLORS[tier] if open else Color(0.5, 0.45, 0.58)
		chips.add_child(_chip(("● " if open else "× ") + TaskDefs.TIER_NAMES[tier] + ("" if open else " · закрыто"), col))


# ------------------------------------------------------------------ сама карта

func _build_view() -> void:
	view = MapView.new()
	view.map = self
	view.texture = vp.get_texture()
	root.add_child(view)


func _layout() -> void:
	var vs := root.get_viewport_rect().size
	var top := 190.0
	var bottom := vs.y - 70.0
	var card_w := clampf(vs.x * 0.3, 420.0, 560.0)
	var avail_w := vs.x - card_w - 64.0 - 56.0 - 48.0
	var h := bottom - top
	var w := h * ROOM_W / ROOM_H
	if w > avail_w:
		w = avail_w
		h = w * ROOM_H / ROOM_W
	view.position = Vector2(64.0 + (avail_w - w) * 0.5, top + (bottom - top - h) * 0.5)
	view.size = Vector2(w, h)
	card.size = Vector2(card_w, minf(vs.y - 120.0, 900.0))
	_card_x = vs.x - card_w - 48.0
	card.position = Vector2(_card_x, (vs.y - card.size.y) * 0.5 + 10.0)


# ------------------------------------------------------------------ карточка справа

func _build_card() -> void:
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.085, 0.05, 0.16, 0.97), 30, 26.0, Color(1, 0.94, 0.86, 0.22), 3))
	root.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)
	c_tier = UiKit.caption("Лёгкое", 16, TaskDefs.TIER_COLORS[0])
	vb.add_child(c_tier)
	c_title = UiKit.title("Пульт", 38, UiKit.CREAM, 1.4)
	c_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(c_title)
	c_topic = UiKit.label("Закон Ома", 19, UiKit.AMBER, UiKit.toy(1.0))
	vb.add_child(c_topic)
	var photo_frame := PanelContainer.new()
	photo_frame.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.04, 0.02, 0.08, 1.0), 20, 6.0, Color(1, 0.94, 0.86, 0.3), 3))
	vb.add_child(photo_frame)
	c_photo = TextureRect.new()
	c_photo.texture = pvp.get_texture()
	c_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	c_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	c_photo.custom_minimum_size = Vector2(0, 230)
	photo_frame.add_child(c_photo)
	c_desc = UiKit.label("", 18, UiKit.DIM, UiKit.toy(0.5))
	c_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(c_desc)
	c_stars = StarsRow.new()
	c_stars.custom_minimum_size = Vector2(0, 64)
	vb.add_child(c_stars)
	c_crit = UiKit.label("", 16, UiKit.DIM, UiKit.toy(0.6))
	c_crit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(c_crit)
	c_status = UiKit.label("", 17, UiKit.CREAM, UiKit.toy(1.0))
	c_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(c_status)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sp)
	b_tp = _button("ТЕЛЕПОРТ", UiKit.AMBER, true)
	b_tp.pressed.connect(func():
		if selected != "" and b_tp.disabled == false:
			Sfx.play("ui_select", -6.0)
			var id := selected
			close()
			teleport_requested.emit(id))
	vb.add_child(b_tp)
	b_track = _button("ВЕСТИ МЕНЯ", Color(0.55, 0.8, 1.0), false)
	b_track.pressed.connect(func():
		if selected == "":
			return
		Sfx.play("ui_select", -8.0)
		Progress.tracked = "" if Progress.tracked == selected else selected
		track_requested.emit(Progress.tracked)
		_fill_card())
	vb.add_child(b_track)


func _button(text: String, col: Color, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 62 if primary else 52)
	b.add_theme_font_override("font", UiKit.toy(1.4, 2))
	b.add_theme_font_size_override("font_size", 24 if primary else 19)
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
	selected = id
	_fill_card()
	_shoot_photo(id)
	card.position.x = _card_x + 40.0
	card.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(card, "position:x", _card_x, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", 1.0, 0.2)


func _fill_card() -> void:
	var id := selected
	if id == "camp":
		c_tier.text = "БАЗА"
		c_tier.add_theme_color_override("font_color", UiKit.AMBER)
		c_title.text = "Лагерь крох"
		c_topic.text = "Костёр, палатка и Дед Ом на связи"
		c_desc.text = "Отсюда начинается ночная смена. Сюда можно вернуться в любой момент."
		c_stars.visible = false
		c_crit.text = ""
		c_status.text = ""
		b_tp.disabled = false
		b_tp.text = "ТЕЛЕПОРТ В ЛАГЕРЬ"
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
	c_stars.visible = true
	c_stars.stars = stars
	c_stars.queue_redraw()
	var par := Progress.fmt_time(float(t["par"]))
	c_crit.text = "★ починить   ★ без ошибок   ★ быстрее %s" % par
	if done:
		c_status.text = ("Лучшее время: %s" % Progress.fmt_time(float(Progress.best_time[id]))) if Progress.best_time.has(id) else "Починено!"
		c_status.add_theme_color_override("font_color", Color(0.55, 0.95, 0.65))
	elif unlocked:
		c_status.text = "Сломано: %s" % t["broken"]
		c_status.add_theme_color_override("font_color", UiKit.AMBER)
	else:
		var need: String = TaskDefs.TIER_NAMES[tier - 1].to_lower() if tier > 0 else ""
		c_status.text = "Закрыто: сначала почини все %s поломки" % ("лёгкие" if need == "лёгкое" else "средние")
		c_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	b_tp.disabled = not done
	b_tp.text = "ТЕЛЕПОРТ" if done else "ТЕЛЕПОРТ — ПОСЛЕ ПОЧИНКИ"
	b_track.visible = unlocked
	b_track.text = "ВЕДУ ТЕБЯ ТУДА ✓" if Progress.tracked == id else "ВЕСТИ МЕНЯ"


## Кадр для карточки: [расстояние, высота взгляда над прибором (доля «top»), угол сверху°, поворот°].
const PHOTO := {
	"remote": [30.0, 0.2, 32.0, 25.0], "flashlight": [30.0, 0.35, 14.0, 20.0], "nightlight": [30.0, 0.4, 24.0, 20.0],
	"lamp": [92.0, 0.45, 12.0, -20.0], "speaker": [42.0, 0.45, 14.0, 15.0], "rc": [44.0, 0.25, 28.0, 25.0],
	"console": [50.0, 0.2, 26.0, 15.0], "garland": [40.0, 0.4, 20.0, 15.0], "clock": [38.0, 0.45, 14.0, 15.0],
	"camp": [46.0, 0.3, 24.0, 20.0],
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
	var el := deg_to_rad(float(p[2]))
	var cp := look + dir * float(p[0]) * cos(el) + Vector3(0, float(p[0]) * sin(el), 0)
	pcam.look_at_from_position(cp, look, Vector3.UP)
	await get_tree().process_frame
	pvp.render_target_update_mode = SubViewport.UPDATE_ONCE


# ------------------------------------------------------------------ открыть / закрыть

func open(focus := "") -> void:
	if is_open:
		return
	is_open = true
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("notebook", -8.0)
	_layout()
	_refresh_header()
	render_snapshot()
	root.modulate.a = 0.0
	view.scale = Vector2(0.94, 0.94)
	view.pivot_offset = view.size * 0.5
	var tw := create_tween().set_parallel(true)
	tw.tween_property(root, "modulate:a", 1.0, 0.22)
	tw.tween_property(view, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var first := focus
	if first == "":
		first = Progress.tracked
	if first == "":
		for t in TaskDefs.LIST:
			if Progress.is_unlocked(t["id"]) and not Progress.is_done(t["id"]):
				first = t["id"]
				break
	if first == "":
		first = "camp"
	select(first)


func close() -> void:
	if not is_open:
		return
	is_open = false
	Sfx.play("ui_back", -10.0)
	var tw := create_tween()
	tw.tween_property(root, "modulate:a", 0.0, 0.16)
	await tw.finished
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_M or event.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()
		elif event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			if not b_tp.disabled:
				b_tp.pressed.emit()


func _process(_delta: float) -> void:
	if is_open:
		bg.material.set_shader_parameter("t", Time.get_ticks_msec() / 1000.0)


# ================================================================== вид карты

class MapView extends Control:
	var map: WorldMap
	var texture: Texture2D
	var hover := ""
	var _t := 0.0
	var _hover_k := {}

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		gui_input.connect(_on_input)

	func _process(delta: float) -> void:
		_t += delta
		for k in _hover_k.keys():
			_hover_k[k] = move_toward(float(_hover_k[k]), 1.0 if k == hover or k == map.selected else 0.0, delta * 6.0)
		queue_redraw()

	func _pins() -> Array:
		var out := []
		var w: Node = map.world
		if w == null:
			return out
		out.append({"id": "camp", "p": WorldMap.world_to_uv(w.room.mark_pos("camp")), "tier": -1, "state": "camp", "stars": 0})
		for it: Dictionary in w.marker_points():
			out.append({"id": it["id"], "p": WorldMap.world_to_uv(it["pos"]), "tier": it["tier"], "state": it["state"], "stars": it["stars"]})
		return out

	func _on_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			var h := _pick(e.position)
			if h != hover:
				hover = h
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
		for pin in _pins():
			var c: Vector2 = pin["p"] * size
			var d := c.distance_to(p)
			if d < bd:
				bd = d
				best = pin["id"]
		return best

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		# рамка-наклейка
		UiKit.round_rect(self, Rect2(r.position + Vector2(-14, -10), r.size + Vector2(28, 34)), 34, Color(0.03, 0.01, 0.07, 0.5))
		UiKit.round_rect(self, Rect2(r.position - Vector2(14, 14), r.size + Vector2(28, 28)), 34, UiKit.PLUM)
		UiKit.round_rect(self, Rect2(r.position - Vector2(9, 9), r.size + Vector2(18, 18)), 30, Color(1.0, 0.93, 0.8))
		if texture:
			draw_texture_rect(texture, r, false)
		# сетка-разметка поверх (как на плане)
		var gc := Color(1, 1, 1, 0.05)
		for i in range(1, 12):
			var x := r.size.x * i / 12.0
			draw_line(Vector2(x, 0), Vector2(x, r.size.y), gc, 1.0)
		for i in range(1, 10):
			var y := r.size.y * i / 10.0
			draw_line(Vector2(0, y), Vector2(r.size.x, y), gc, 1.0)
		# подписи сторон
		var f := UiKit.toy(1.0, 2)
		draw_string(f, Vector2(r.size.x * 0.5 - 40, 26), "ОКНО", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(UiKit.CREAM, 0.6))
		draw_string(f, Vector2(r.size.x * 0.5 - 70, r.size.y - 12), "ТЕЛЕВИЗОР · ДВЕРЬ", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(UiKit.CREAM, 0.6))
		# метки
		var pins := _pins()
		for pin in pins:
			if not _hover_k.has(pin["id"]):
				_hover_k[pin["id"]] = 0.0
		for pin in pins:
			_draw_pin(pin)
		# кроха
		var w: Node = map.world
		if w:
			var hp: Vector2 = WorldMap.world_to_uv(w.hero.global_position) * size
			var yaw: float = w.hero.facing_yaw
			var fwd := Vector2(sin(yaw), cos(yaw))
			var col := UiKit.hero_tint()
			draw_circle(hp, 22.0 + 4.0 * sin(_t * 4.0), Color(col, 0.18))
			var tip := hp + fwd * 16.0
			var nrm := Vector2(-fwd.y, fwd.x)
			var tri := PackedVector2Array([tip, hp - fwd * 9.0 + nrm * 11.0, hp - fwd * 4.0, hp - fwd * 9.0 - nrm * 11.0])
			draw_colored_polygon(PackedVector2Array([tip + fwd * 3.0, hp - fwd * 12.0 + nrm * 14.0, hp - fwd * 12.0 - nrm * 14.0]), UiKit.PLUM)
			draw_colored_polygon(tri, col)
			var nm := Game.hero_name().to_upper()
			var fs := 14
			var tw := UiKit.toy(1.3).get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			UiKit.round_rect(self, Rect2(hp + Vector2(-tw * 0.5 - 8, 20), Vector2(tw + 16, 22)), 11, Color(UiKit.PLUM, 0.9))
			draw_string(UiKit.toy(1.3), hp + Vector2(-tw * 0.5, 36), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(0.3))

	func _draw_pin(pin: Dictionary) -> void:
		var c: Vector2 = pin["p"] * size
		var id: String = pin["id"]
		var hk: float = _hover_k.get(id, 0.0)
		var sel := id == map.selected
		var state: String = pin["state"]
		var r := 25.0 * (1.0 + 0.18 * hk)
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
		if state == "open":
			var k := fmod(_t * 0.7 + float(hash(id) % 10) * 0.1, 1.0)
			draw_arc(c, r + 6.0 + k * 26.0, 0, TAU, 40, Color(col, 0.6 * (1.0 - k)), 3.0, true)
		if sel:
			draw_arc(c, r + 11.0, _t * 1.6, _t * 1.6 + TAU * 0.8, 40, UiKit.CREAM, 4.0, true)
		draw_circle(c + Vector2(0, 5), r + 5.0, Color(0.03, 0.01, 0.07, 0.5))
		draw_circle(c, r + 5.0, UiKit.PLUM)
		draw_circle(c, r, col)
		draw_circle(c + Vector2(0, r * 0.15), r * 0.84, col.darkened(0.12))
		draw_circle(c + Vector2(-r * 0.34, -r * 0.38), r * 0.24, Color(1, 1, 1, 0.3))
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
			draw_string(UiKit.toy(1.4), c + Vector2(r + 6, -r + 4), "➜", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiKit.CREAM)


# ================================================================== три звезды в карточке

class StarsRow extends Control:
	var stars := 0

	func _draw() -> void:
		var r := minf(size.y * 0.42, 28.0)
		for i in 3:
			var c := Vector2(r * 1.4 + i * r * 2.7, size.y * 0.5)
			TaskIcons.draw_star(self, c, r, i < stars, 1.0 if i < stars else 0.0)
