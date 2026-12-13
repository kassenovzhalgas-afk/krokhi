class_name IntroCutscene
extends Node
## Начальная катсцена после «Играть»:
##   А) Глюк-голограмма: крупно лицо → отъезд → показывает пальцем прямо на нас (камера всё ещё на нём);
##   выбор крохи (камера перелетает к трём героям, Глюк маячит за их спинами);
##   Б) кроха против Глюка → он поднимает руки → монтаж с глитчами: ломает всю технику → исчезает → титр.
## Пропуск: удерживать ПРОБЕЛ (или Esc) — пролистывает текущую часть.

signal finished(id: String)
signal cancelled

const VILLAIN_POS := Vector3(-8.0, 0.0, 8.0)   ## центр ковра, напротив героев
const VS := 2.4                               ## масштаб голограммы в детской
## Кадры монтажа: [id устройства, камера, куда смотрит, где искрит]
const SHOTS := [
	["remote", Vector3(-4, 72, 92), Vector3(-10, 80, 137.5), Vector3(-10, 80, 136)],
	["lamp", Vector3(122, 110, -96), Vector3(158, 112, -132), Vector3(158, 118, -132)],
	["garland", Vector3(22, 186, -92), Vector3(30, 210, -147), Vector3(42, 210, -146)],
	["nightlight", Vector3(-44, 64, -98), Vector3(-63, 53, -124), Vector3(-63, 54, -124)],
	["clock", Vector3(-134, 108, 110), Vector3(-160, 104, 122), Vector3(-158, 104, 122)],
	["console", Vector3(14, 18, 100), Vector3(22, 6, 128), Vector3(22, 6, 126)],
	["flashlight", Vector3(-72, 12, 6), Vector3(-90, 3, -10), Vector3(-90, 4, -10)],
	["speaker", Vector3(-132, 48, 116), Vector3(-158, 44, 128), Vector3(-156, 44, 128)],
	["rc", Vector3(110, 12, 106), Vector3(128, 4, 92), Vector3(128, 5, 92)],
]

const GLITCH_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;
uniform float split = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	float t = floor(TIME * 20.0);
	float row = floor(uv.y * 28.0);
	float on = step(1.0 - amount * 0.55, h(vec2(row, t)));
	uv.x += (h(vec2(row + 3.0, t)) - 0.5) * 0.16 * on * amount;
	float big = step(0.9, h(vec2(floor(uv.y * 6.0), t + 2.0))) * amount;
	uv.x += (h(vec2(t, 9.0)) - 0.5) * 0.06 * big;
	float s = split + amount * 0.02;
	vec3 c;
	c.r = texture(screen_tex, uv + vec2(s, 0.0)).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - vec2(s, s * 0.3)).b;
	c *= 1.0 - amount * 0.3 * step(0.5, fract(uv.y * 225.0));
	c += (h(uv * 500.0 + t) - 0.5) * 0.2 * amount;
	float b1 = step(0.985 - amount * 0.08, h(vec2(floor(uv.y * 90.0), t + 7.0)));
	c = mix(c, vec3(0.25, 1.0, 0.9), b1 * amount * 0.6);
	float b2 = step(0.99 - amount * 0.05, h(vec2(floor(uv.y * 70.0), t + 13.0)));
	c = mix(c, vec3(1.0, 0.25, 0.75), b2 * amount * 0.55);
	COLOR = vec4(c, 1.0);
}
"""

var main: Node3D
var rig: CameraRig
var hud: Hud
var room: Playroom
var world: OpenWorld
var villain: GlitchVillain
var select: HeroSelect
var hero_id := ""
var center := Vector3.ZERO     ## где стоят герои (точка спавна)
var to_v := Vector3.FORWARD    ## от героев к Глюку (по полу)
var side := Vector3.RIGHT      ## вправо, если смотреть на Глюка
var vpos := Vector3.ZERO
var phase := ""                 ## a / select / b / end
var todo: Array = []            ## что Глюк сломает (ещё не починенное)

var _skip := false
var _hold := 0.0
var _drone: AudioStreamPlayer
var _was_train := true

# экранный слой
var layer: CanvasLayer
var fx: ColorRect
var fx_mat: ShaderMaterial
var bar_top: ColorRect
var bar_bot: ColorRect
var black: ColorRect
var sub: RichTextLabel
var skip_box: Control
var skip_fill: ColorRect
var title_box: Control
var glitch := 0.0
var split := 0.0
var _sub_tw: Tween


func setup(m: Node3D) -> void:
	main = m
	rig = m.rig
	hud = m.hud
	room = m.playroom
	world = m.world
	process_mode = Node.PROCESS_MODE_ALWAYS


func play() -> void:
	phase = "a"
	world.stop_menu()
	_build_layer()
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Sfx.stop_music(1.2)
	_was_train = room.train_running
	room.train_running = false
	# вся техника ещё работает — Глюк сломает её у нас на глазах
	for t in TaskDefs.LIST:
		var id: String = t["id"]
		if not Progress.is_done(id):
			todo.append(id)
			room.set_fixed(id, true)
	var sp := room.spawn_point()
	center = Vector3(sp.origin.x, maxf(0.0, sp.origin.y - 0.2), sp.origin.z)
	vpos = VILLAIN_POS
	to_v = Vector3(vpos.x - center.x, 0.0, vpos.z - center.z).normalized()
	side = to_v.cross(Vector3.UP).normalized()
	villain = GlitchVillain.new()
	villain.name = "Glitch"
	room.add_child(villain)
	villain.global_position = vpos
	villain.scale = Vector3.ONE * VS
	villain.rotation.y = atan2(-to_v.x, -to_v.z)     # лицом к героям
	_drone = Sfx.loop_player("villain_drone", -40.0)
	_drone.play()
	create_tween().tween_property(_drone, "volume_db", -9.0, 1.5)
	await _phase_a()
	if not is_inside_tree():
		return
	_open_select()


# ================================================================== часть А: Глюк показывает на нас

func _phase_a() -> void:
	_skip = false
	_bars(true, 0.6)
	black.color.a = 1.0
	var face := villain.face_pos()
	var ecu := face - to_v * 4.4 * VS + side * 0.6 * VS + Vector3.UP * 0.3 * VS
	rig.cutscene(ecu, face, 0.0, ecu.distance_to(face))
	if rig.cut_cam:
		rig.cut_cam.fov = 42.0
	split = 0.0025
	await _wait(0.35)
	create_tween().tween_property(black, "color:a", 0.0, 0.5)
	Sfx.play("glitch", -4.0)
	_glitch(1.0)
	villain.appear(0.8)
	if await _wait(0.9): return
	villain.open_eyes(0.3)
	Sfx.play("glitch_short", -8.0, 0.05, 0.7)
	if await _wait(0.5): return
	_say("ГЛЮК", "С-с-систем-ма... в-взломана.", Color(0.4, 1.0, 0.92))
	# медленный наезд на лицо
	var push := face - to_v * 3.5 * VS + side * 0.35 * VS + Vector3.UP * 0.15 * VS
	rig.cutscene(push, face, 1.9, push.distance_to(face))
	if await _wait(2.0): return
	# отъезд: Глюк по пояс, вполоборота — и он показывает пальцем на нас (крох за камерой)
	var wide := vpos - to_v * 34.0 - side * 17.0 + Vector3.UP * 25.0
	var look := vpos + Vector3.UP * 26.5 - side * 3.0
	_glitch(0.7)
	Sfx.play("glitch_short", -7.0)
	rig.cutscene(wide, look, 1.5, wide.distance_to(look))
	if rig.cut_cam:
		create_tween().tween_property(rig.cut_cam, "fov", 50.0, 1.5)
	if await _wait(0.9): return
	villain.point_at(center + Vector3.UP * 6.0 - side * 4.0, 0.75)
	Sfx.play("zap", -12.0, 0.0, 0.6)
	_say("ГЛЮК", "А вот и вы... К-К-КРОХИ.", Color(0.4, 1.0, 0.92))
	if await _wait(1.0): return
	villain.laugh(0.8)
	# камера ещё пару секунд смотрит на него — палец прямо на нас
	# При наезде спускаемся к кисти, чтобы палец оставался над субтитрами.
	var closer := vpos - to_v * 27.0 - side * 13.0 + Vector3.UP * 23.8
	rig.cutscene(closer, look, 2.2, closer.distance_to(look))
	if await _wait(2.3): return


# ================================================================== выбор крохи

func _open_select() -> void:
	phase = "select"
	_skip = false
	black.color.a = 0.0
	_sub_hide()
	_bars(false, 0.5)
	split = 0.0
	_glitch(1.0)
	Sfx.play("glitch_short", -6.0)
	villain.arms_down(0.3)
	# склейка через сбой: «взгляд Глюка» на троих крох, потом камера спускается к ним
	var pov := center + to_v * 24.0 - side * 3.0 + Vector3.UP * 11.0
	rig.cutscene(pov, center + Vector3.UP * 1.2, 0.0, pov.distance_to(center))
	select = HeroSelect.new()
	select.name = "HeroSelect"
	select.title = "КТО ОСТАНОВИТ ГЛЮКА?"
	select.title_size = 58
	select.blend = 1.6
	main.add_child(select)
	select.setup(main)
	select.confirmed.connect(_on_confirmed)
	select.cancelled.connect(_on_cancelled)
	select.open()
	await get_tree().process_frame
	for a in select.actors:
		a.mood = "surprised"
		a.mood_t = 2.2


func _on_cancelled() -> void:
	_cleanup(true)
	cancelled.emit()


func _on_confirmed(id: String) -> void:
	hero_id = id
	phase = "b"
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	await _phase_b()
	if not is_inside_tree():
		return
	await _finale()


# ================================================================== часть Б: мы — враги

func _phase_b() -> void:
	_skip = false
	_bars(true, 0.5)
	var me: Dictionary = select.actors[select.index]
	var tint := UiKit.hero_tint(hero_id)
	var face := villain.face_pos()
	# все трое разворачиваются к Глюку и задирают головы
	select.look_override = face
	var face_yaw := atan2(to_v.x, to_v.z)
	for a in select.actors:
		var r := a.root as Node3D
		create_tween().tween_property(r, "rotation:y", face_yaw, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var base := (me.root as Node3D).global_position
	var over := base - to_v * 4.6 + side * 1.6 + Vector3.UP * 1.7
	var over_look := face - Vector3.UP * 3.0 * VS
	rig.cutscene(over, over_look, 0.9, over.distance_to(over_look))
	if rig.cut_cam:
		create_tween().tween_property(rig.cut_cam, "fov", 44.0, 0.9)
	if await _wait(0.7): return
	me.mood = "angry"
	me.mood_t = 4.0
	Sfx.play("jump", -10.0)
	me.hop = 0.0
	_say(Game.hero_name(hero_id).to_upper(), "Эй! Ты ещё кто такой?!", tint)
	if await _wait(2.0): return
	# ответ Глюка — снизу вверх, чтобы казался огромным
	var low := vpos - to_v * 30.0 + side * 9.0 + Vector3.UP * 3.0
	var low_look := face - Vector3.UP * 1.2 * VS
	rig.cutscene(low, low_look, 0.0, low.distance_to(face))
	if rig.cut_cam:
		rig.cut_cam.fov = 50.0
	_glitch(0.8)
	Sfx.play("glitch_short", -6.0)
	villain.laugh(1.6)
	Sfx.play("villain_laugh", -4.0)
	_say("ГЛЮК", "Я — ГЛЮК! И вся техника в этой комнате теперь — МОЯ!", Color(0.4, 1.0, 0.92))
	var low2 := low + (face - low).normalized() * 6.0
	rig.cutscene(low2, low_look, 2.6, low2.distance_to(face))
	if await _wait(2.7): return
	# руки вверх — волна сбоя по комнате (вид из-за спин крох)
	var far := center - to_v * 15.0 - side * 4.0 + Vector3.UP * 9.0
	rig.cutscene(far, vpos + Vector3.UP * 17.0, 0.0, far.distance_to(vpos))
	villain.raise_arms(0.5)
	_sub_hide()
	if await _wait(0.45): return
	_shockwave()
	Sfx.play("glitch", -2.0)
	Sfx.play("zap", -4.0, 0.0, 0.5)
	rig.shake(0.35, 0.5)
	_glitch(1.0)
	if await _wait(0.9): return
	# монтаж: одна вспышка — одна сломанная вещь
	var n := 0
	for s in SHOTS:
		var id: String = s[0]
		if not todo.has(id):
			continue
		rig.cutscene(s[1], s[2], 0.0, (s[1] as Vector3).distance_to(s[2]))
		_glitch(1.0)
		Sfx.play("glitch_short", -5.0, 0.08)
		if await _wait(0.14): return
		_break(id, s[3])
		if await _wait(0.72 if id == "remote" else 0.52): return
		n += 1
		if n == 4:
			# посреди погрома — крохи в шоке
			var rc := center + to_v * 6.5 + side * 0.8 + Vector3.UP * 2.0
			rig.cutscene(rc, center + Vector3.UP * 1.7, 0.0, rc.distance_to(center))
			for a in select.actors:
				a.mood = "surprised"
				a.mood_t = 1.4
			Sfx.play("glitch_short", -9.0, 0.0, 0.8)
			if await _wait(0.85): return
	# снова Глюк: хохочет и рассыпается
	var last := vpos - to_v * 44.0 + side * 8.0 + Vector3.UP * 20.0
	var last_look := vpos + Vector3.UP * 25.0
	rig.cutscene(last, last_look, 0.0, last.distance_to(last_look))
	villain.arms_down(0.4)
	villain.laugh(2.2)
	Sfx.play("villain_laugh", -3.0, 0.0, 0.92)
	_glitch(0.9)
	_say("ГЛЮК", "Попробуйте почините, крохи! Ха-ха-ха!", Color(0.4, 1.0, 0.92))
	var last2 := last + (last_look - last).normalized() * 7.0
	rig.cutscene(last2, last_look, 2.2, last2.distance_to(last_look))
	if await _wait(2.1): return
	villain.vanish(1.1)
	Sfx.play("glitch", -3.0)
	_glitch(1.0)
	if await _wait(1.0): return
	# кроха не боится: «ещё как починим!»
	select.look_override = vpos + Vector3.UP * 14.0
	var hero_cam := base + to_v * 5.2 - side * 0.9 + Vector3.UP * 1.3
	rig.cutscene(hero_cam, base + Vector3.UP * 1.75, 0.0, hero_cam.distance_to(base))
	if rig.cut_cam:
		rig.cut_cam.fov = 40.0
	rig.cutscene(hero_cam + to_v * 0.9 + Vector3.UP * 0.1, base + Vector3.UP * 1.8, 1.9, 4.6)
	me.mood = "angry"
	me.mood_t = 2.4
	me.hop = 0.0
	Sfx.play("jump", -9.0)
	_say(Game.hero_name(hero_id).to_upper(), "Ещё как починим! Вперёд, крохи!", tint)
	if await _wait(2.0): return


## Устройство «умирает»: гаснет, искрит, над ним вспыхивает ERROR.
func _break(id: String, at: Vector3) -> void:
	room.set_fixed(id, false)
	Fx.sparks(room, at, 46, 11.0)
	Fx.sparks(room, at, 18, 6.0, Color(0.4, 1.0, 0.9))
	Sfx.play("zap", -6.0, 0.1)
	rig.shake(0.25, 0.3)
	var l := Label3D.new()
	l.text = "ERROR"
	l.font = UiKit.mono()
	l.font_size = 96
	l.pixel_size = 0.03
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color(1.0, 0.25, 0.6)
	l.outline_size = 18
	l.outline_modulate = Color(0.1, 0.0, 0.1)
	l.no_depth_test = true
	room.add_child(l)
	l.global_position = at + Vector3.UP * 3.0
	l.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.6)
	tw.tween_callback(l.queue_free)


## Кольцо-волна сбоя расходится от Глюка по полу.
func _shockwave() -> void:
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.92
	tor.outer_radius = 1.0
	tor.rings = 64
	tor.ring_segments = 4
	ring.mesh = tor
	ring.material_override = villain.wave_material
	room.add_child(ring)
	ring.global_position = vpos + Vector3.UP * 0.52
	ring.scale = Vector3(3, 1.5, 3)
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector3(150, 6, 150), 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(ring.queue_free)


# ================================================================== финал

func _finale() -> void:
	phase = "end"
	_skip = false
	_sub_hide()
	# что бы ни пропустили — техника сломана, Глюк исчез
	for id in todo:
		room.set_fixed(id, false)
	_glitch(1.0)
	var tw := create_tween()
	tw.tween_property(black, "color:a", 1.0, 0.35)
	await tw.finished
	if is_inside_tree() and _drone:
		create_tween().tween_property(_drone, "volume_db", -50.0, 1.0)
	_bars(false, 0.01)
	_show_title()
	await _wait(2.6)
	_skip = false
	var tw2 := create_tween()
	tw2.tween_property(title_box, "modulate:a", 0.0, 0.4)
	await tw2.finished
	_cleanup(false)
	finished.emit(hero_id)


func _cleanup(restore: bool) -> void:
	phase = ""
	room.train_running = _was_train
	if restore:
		for id in todo:
			room.set_fixed(id, false)
	if villain:
		villain.queue_free()
		villain = null
	if select:
		select.close()
		select = null
	if _drone:
		_drone.stop()
		_drone.queue_free()
		_drone = null
	# экран остаётся чёрным — дальше main плавно открывает детскую
	hud.fade_rect.color.a = 0.0 if restore else 1.0
	hud.visible = true
	if rig.cut_cam:
		rig.cut_cam.fov = rig.camera.fov
	if layer:
		layer.queue_free()
	queue_free()


# ================================================================== время, пропуск

## Ждать t секунд; true — если игрок пропустил часть (дальше по сценарию не идём).
func _wait(t: float) -> bool:
	var left := t
	while left > 0.0:
		if _skip or not is_inside_tree():
			return true
		await get_tree().process_frame
		left -= get_process_delta_time()
	return _skip


func _process(delta: float) -> void:
	if layer == null:
		return
	glitch = move_toward(glitch, 0.0, delta * 2.4)
	var amt := glitch
	fx.visible = amt > 0.01 or split > 0.0
	fx_mat.set_shader_parameter("amount", amt)
	fx_mat.set_shader_parameter("split", split)
	# пропуск: держать пробел (или Esc) 0,7 с; во время выбора нельзя
	var can := phase == "a" or phase == "b"
	skip_box.visible = can
	if can and (Input.is_action_pressed("jump") or Input.is_key_pressed(KEY_ESCAPE)):
		_hold += delta
	else:
		_hold = maxf(0.0, _hold - delta * 2.0)
	skip_fill.size.x = 150.0 * clampf(_hold / 0.7, 0.0, 1.0)
	if can and _hold >= 0.7 and not _skip:
		_hold = 0.0
		_skip = true
		_skip_now()


func _skip_now() -> void:
	_sub_hide()
	_glitch(1.0)
	Sfx.play("glitch_short", -6.0)
	if phase == "a":
		await get_tree().process_frame
		if villain:
			villain.show_now()
	elif phase == "b":
		if villain:
			villain.vanish(0.4)


func _unhandled_input(event: InputEvent) -> void:
	# Esc не открывает паузу посреди катсцены (во время выбора Esc = «назад» у экрана выбора)
	if (phase == "a" or phase == "b" or phase == "end") and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()


# ================================================================== экранный слой

func _build_layer() -> void:
	layer = CanvasLayer.new()
	layer.layer = 30
	layer.name = "IntroLayer"
	main.add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	fx = ColorRect.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GLITCH_SHADER
	fx_mat.shader = sh
	fx.material = fx_mat
	fx.visible = false
	root.add_child(fx)
	bar_top = _bar(root, true)
	bar_bot = _bar(root, false)
	sub = RichTextLabel.new()
	sub.bbcode_enabled = true
	sub.fit_content = true
	sub.scroll_active = false
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.add_theme_font_override("normal_font", UiKit.font(600))
	sub.add_theme_font_override("bold_font", UiKit.toy(1.0))
	sub.add_theme_font_size_override("normal_font_size", 34)
	sub.add_theme_font_size_override("bold_font_size", 36)
	sub.add_theme_constant_override("outline_size", 12)
	sub.add_theme_color_override("font_outline_color", Color(0.03, 0.01, 0.08))
	sub.add_theme_color_override("default_color", Color(1.0, 0.97, 0.92))
	sub.anchor_left = 0.12
	sub.anchor_right = 0.88
	sub.anchor_top = 1.0
	sub.anchor_bottom = 1.0
	sub.offset_top = -205
	sub.offset_bottom = -110
	root.add_child(sub)
	# подсказка пропуска
	skip_box = Control.new()
	skip_box.anchor_left = 1.0
	skip_box.anchor_right = 1.0
	skip_box.anchor_top = 1.0
	skip_box.anchor_bottom = 1.0
	skip_box.offset_left = -330
	skip_box.offset_top = -62
	skip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(skip_box)
	var hint := Label.new()
	hint.text = "держи ПРОБЕЛ — пропустить"
	hint.add_theme_font_override("font", UiKit.font(600))
	hint.add_theme_font_size_override("font_size", 19)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	skip_box.add_child(hint)
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.15)
	track.position = Vector2(0, 30)
	track.size = Vector2(150, 4)
	skip_box.add_child(track)
	skip_fill = ColorRect.new()
	skip_fill.color = Color(0.4, 1.0, 0.92)
	skip_fill.position = Vector2(0, 30)
	skip_fill.size = Vector2(0, 4)
	skip_box.add_child(skip_fill)
	black = ColorRect.new()
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.color = Color(0, 0, 0, 0)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(black)
	title_box = Control.new()
	title_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_box.visible = false
	root.add_child(title_box)


func _bar(root: Control, top: bool) -> ColorRect:
	var b := ColorRect.new()
	b.color = Color(0.0, 0.0, 0.01)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.anchor_left = 0.0
	b.anchor_right = 1.0
	b.anchor_top = 0.0 if top else 1.0
	b.anchor_bottom = 0.0 if top else 1.0
	b.offset_top = 0.0
	b.offset_bottom = 0.0
	root.add_child(b)
	return b


func _bars(on: bool, time: float) -> void:
	var h := 96.0 if on else 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(bar_top, "offset_bottom", h, time).set_trans(Tween.TRANS_SINE)
	tw.tween_property(bar_bot, "offset_top", -h, time).set_trans(Tween.TRANS_SINE)


func _glitch(a: float) -> void:
	glitch = maxf(glitch, a)
	if villain:
		villain.burst(a)


func _say(who: String, text: String, col: Color) -> void:
	if _sub_tw:
		_sub_tw.kill()
	sub.text = "[center][b][color=#%s]%s[/color][/b]   %s[/center]" % [col.to_html(false), who, text]
	sub.visible_ratio = 0.0
	sub.modulate.a = 1.0
	_sub_tw = create_tween()
	_sub_tw.tween_property(sub, "visible_ratio", 1.0, 0.03 * text.length() + 0.15)


func _sub_hide() -> void:
	if _sub_tw:
		_sub_tw.kill()
	_sub_tw = create_tween()
	_sub_tw.tween_property(sub, "modulate:a", 0.0, 0.25)


func _show_title() -> void:
	title_box.visible = true
	title_box.modulate.a = 0.0
	var big := UiFx.WaveText.new("КРОХИ", 150, [UiKit.AMBER, Color(1.0, 0.55, 0.75), Color(0.45, 1.0, 0.9)], 1.8)
	big.anchor_left = 0.0
	big.anchor_right = 1.0
	big.anchor_top = 0.5
	big.anchor_bottom = 0.5
	big.offset_top = -150
	big.offset_bottom = 30
	big.appear = 0.0
	title_box.add_child(big)
	var line := Label.new()
	line.text = "Глюк сломал всю технику в детской. Почини её — по одной вещи за раз!"
	line.add_theme_font_override("font", UiKit.font(600))
	line.add_theme_font_size_override("font_size", 30)
	line.add_theme_color_override("font_color", Color(1.0, 0.95, 0.88))
	line.add_theme_constant_override("outline_size", 10)
	line.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.1))
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.anchor_left = 0.0
	line.anchor_right = 1.0
	line.anchor_top = 0.5
	line.anchor_bottom = 0.5
	line.offset_top = 60
	line.offset_bottom = 110
	title_box.add_child(line)
	var tw := create_tween()
	tw.tween_property(title_box, "modulate:a", 1.0, 0.35)
	tw.parallel().tween_property(big, "appear", 1.0, 1.0)
	Sfx.play("chime_up", -6.0)
