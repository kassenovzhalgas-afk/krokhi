class_name HeroSelect
extends CanvasLayer
## Экран выбора крохи — открывается после «Играть». Трое стоят прямо на плате на круглых
## лужёных пятачках. Выбранного освещает прожектор его цвета: пятачок поднимается, герой
## подпрыгивает и радуется, остальные оборачиваются на него (а «невыбранный» чуть грустит).
## Слева — карточка героя и большая кнопка «Играть за …», внизу — подсказки клавиш.
## Управление: ← → / A D / 1 2 3 / клик по герою; Enter, пробел или кнопка — играть; Esc — назад.

signal confirmed(id: String)
signal cancelled

const IDS := ["Iskra", "Stella", "Volt"]
const SPACING := 2.4
const HOP_TIME := 0.64
const CAM_DIST := 10.2
const CAM_PAN := 0.35          ## камера чуть доворачивает к выбранному (единиц мира на шаг)
const CAM_SHIFT := 2.2
const CAM_FOV := 38.0

var main: Node3D
var rig: CameraRig
var hero: Hero
var index := 0
var actors: Array[Dictionary] = []
var stage: Node3D
var center := Vector3.ZERO
var fwd := Vector3.FORWARD      # от героев к камере
var right := Vector3.RIGHT      # «вправо» на экране
var cam_pos := Vector3.ZERO
var busy := true
var hover := -1
var title := "ВЫБЕРИ КРОХУ"
var title_size := 76
var blend := 1.5                ## за сколько камера перелетает к героям
var look_override := Vector3.INF   ## если задано — все трое смотрят туда (катсцена)
var _t := 0.0
var _step_ms := 0
var _look := Vector3.ZERO
var _pan := 0.0
var _follow := false           ## камера ведёт за выбором (после пролёта, до подтверждения)

var ui: Control
var header: UiFx.WaveText
var card: PanelContainer
var card_name: Label
var tag_box: PanelContainer
var tag_label: Label
var desc: Label
var chips: HBoxContainer
var go: UiFx.StickerButton
var plates: NamePlates
var hints: UiFx.HintBar
var _card_tw: Tween


func setup(m: Node3D) -> void:
	main = m
	rig = m.rig
	hero = m.hero
	layer = 15


# ================================================================== открыть / закрыть

func open() -> void:
	index = maxi(IDS.find(Game.hero_id), 0)
	var sp := Transform3D(Basis(Vector3.UP, PI), Vector3(-4, 0, 60))
	if main.get("area") == "room" and main.get("playroom"):
		sp = main.playroom.spawn_point()
	elif main.level.has_method("spawn_point"):
		sp = main.level.spawn_point()
	center = Vector3(sp.origin.x, maxf(0.0, sp.origin.y - 0.2), sp.origin.z)
	var yaw := sp.basis.get_euler().y
	fwd = Vector3(sin(yaw), 0.0, cos(yaw))
	right = (-fwd).cross(Vector3.UP).normalized()
	cam_pos = center + fwd * CAM_DIST + Vector3.UP * 2.45 - right * CAM_SHIFT
	(hero.get_node("Visual") as Node3D).visible = false
	_build_stage()
	_build_ui()
	_apply_card(false)
	_look = center + Vector3.UP * 1.38 - right * CAM_SHIFT
	_pan = (index - 1) * CAM_PAN
	rig.cutscene(cam_pos + right * _pan, _look + right * _pan, blend, cam_pos.distance_to(_look))
	if rig.cut_cam:
		create_tween().tween_property(rig.cut_cam, "fov", CAM_FOV, blend).set_trans(Tween.TRANS_SINE)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# интерфейс появляется по частям
	ui.modulate.a = 0.0
	header.appear = 0.0
	var tw := create_tween()
	tw.tween_interval(0.45)
	tw.tween_property(ui, "modulate:a", 1.0, 0.4)
	tw.parallel().tween_property(header, "appear", 1.0, 0.9)
	card.pivot_offset = Vector2(0, 160)
	card.scale = Vector2(0.86, 0.86)
	tw.parallel().tween_property(card, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(1.0).timeout
	busy = false
	await get_tree().create_timer(0.55).timeout
	if not busy:
		_follow = true
	go.grab_focus()
	_cheer(index)


func close() -> void:
	(hero.get_node("Visual") as Node3D).visible = true
	if rig.cut_cam:
		rig.cut_cam.fov = rig.camera.fov
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if stage:
		stage.queue_free()
	queue_free()


# ================================================================== сцена с героями

func _build_stage() -> void:
	stage = Node3D.new()
	stage.name = "HeroSelectStage"
	main.add_child(stage)
	for i in IDS.size():
		var id: String = IDS[i]
		var tint := UiKit.hero_tint(id)
		var base := center + right * (i - 1) * SPACING
		var root := Node3D.new()
		root.name = "Show_" + id
		stage.add_child(root)
		root.global_position = base
		var to_cam := cam_pos - base
		root.rotation.y = atan2(to_cam.x, to_cam.z)
		# лужёный пятачок, как контактная площадка платы
		var pad := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.0
		cyl.bottom_radius = 1.1
		cyl.height = 0.18
		cyl.radial_segments = 56
		pad.mesh = cyl
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.8, 0.78, 0.74)
		pm.metallic = 0.85
		pm.roughness = 0.3
		pad.material_override = pm
		pad.position.y = 0.09
		root.add_child(pad)
		# светящееся кольцо цвета героя
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 1.01
		tor.outer_radius = 1.13
		tor.rings = 48
		tor.ring_segments = 8
		ring.mesh = tor
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = tint
		rm.emission_enabled = true
		rm.emission = tint
		rm.emission_energy_multiplier = 0.4
		ring.material_override = rm
		ring.position.y = 0.17
		ring.scale = Vector3(1, 0.6, 1)
		root.add_child(ring)
		# сам герой
		var holder := Node3D.new()
		holder.position.y = 0.18
		root.add_child(holder)
		var kr: KrokhiRig = KrokhiRig.new()
		if kr.attach(holder, true, id):
			for mi in kr.model.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).layers = 1 | 2
			kr.player.advance(randf() * 1.6)
		else:
			kr = null
		# прожектор сверху
		var spot := SpotLight3D.new()
		spot.light_color = tint.lerp(Color.WHITE, 0.5)
		spot.spot_range = 18.0
		spot.spot_angle = 17.0
		spot.spot_attenuation = 0.4
		spot.spot_angle_attenuation = 0.8
		spot.light_energy = 0.0
		spot.light_specular = 0.6
		spot.light_volumetric_fog_energy = 0.3
		spot.shadow_enabled = Game.quality >= Game.Quality.HIGH
		stage.add_child(spot)
		spot.global_position = base + Vector3.UP * 9.5 + fwd * 1.6
		spot.look_at(base + Vector3.UP * 1.0, Vector3.UP)
		actors.append({
			"id": id, "root": root, "holder": holder, "rig": kr, "ring": rm, "spot": spot, "base": base,
			"out": 0.0, "lift": 0.0, "lift_v": 0.0, "glow": 0.0, "hop": -1.0,
			"mood": "", "mood_t": 0.0, "blink_in": randf_range(0.6, 3.0), "blink_t": -1.0,
			"look": Vector2.ZERO, "wander": Vector2.ZERO, "wander_in": randf_range(0.5, 2.0),
		})


func _process(delta: float) -> void:
	_t += delta
	if _follow and rig.cut_cam:
		_pan = lerpf(_pan, (index - 1) * CAM_PAN, 1.0 - exp(-3.0 * delta))
		rig.cut_cam.global_transform = Transform3D.IDENTITY.looking_at(_look - cam_pos, Vector3.UP).translated(cam_pos + right * _pan)
	for i in actors.size():
		_update_actor(actors[i], i, delta)


func _update_actor(a: Dictionary, i: int, delta: float) -> void:
	var sel := i == index
	var hov := i == hover and not sel
	# пятачок выбранного выезжает вперёд и поднимается (пружина с перелётом)
	var goal := 0.42 if sel else (0.08 if hov else 0.0)
	a.lift_v += (goal - float(a.lift)) * 170.0 * delta
	a.lift_v *= exp(-10.0 * delta)
	a.lift += float(a.lift_v) * delta
	a.out = lerpf(a.out, 0.5 if sel else 0.0, 1.0 - exp(-7.0 * delta))
	a.glow = lerpf(a.glow, 1.0 if sel else (0.35 if hov else 0.0), 1.0 - exp(-6.0 * delta))
	var root := a.root as Node3D
	root.global_position = (a.base as Vector3) + fwd * float(a.out) + Vector3.UP * float(a.lift)
	# прыжок на месте: присед → полёт → приземление
	var jump := -1.0
	var h := 0.0
	if a.hop >= 0.0:
		a.hop += delta / HOP_TIME
		var p: float = a.hop
		if p >= 1.0:
			a.hop = -1.0
			Sfx.play("land", -20.0, 0.08)
		elif p < 0.15:
			jump = lerpf(0.0, 0.17, p / 0.15)
		elif p < 0.85:
			var q := (p - 0.15) / 0.7
			jump = lerpf(0.17, 0.9, q)
			h = sin(q * PI) * 0.85
		else:
			jump = lerpf(0.9, 0.97, (p - 0.85) / 0.15)
	(a.holder as Node3D).position.y = 0.18 + h
	# свет: кольцо дышит, прожектор разгорается у выбранного
	var pulse := 0.85 + 0.15 * sin(_t * 3.2 + i * 1.7)
	(a.ring as StandardMaterial3D).emission_energy_multiplier = (0.35 + 3.4 * float(a.glow)) * pulse
	(a.spot as SpotLight3D).light_energy = lerpf(0.0, 6.5, float(a.glow))
	if a.rig == null:
		return
	# моргание
	a.blink_in -= delta
	if a.blink_in <= 0.0 and a.blink_t < 0.0:
		a.blink_t = 0.0
		a.blink_in = randf_range(1.8, 4.2)
	var blink := 1.0
	if a.blink_t >= 0.0:
		a.blink_t += delta
		blink = 1.0 - sin(clampf(float(a.blink_t) / 0.14, 0.0, 1.0) * PI) * 0.95
		if a.blink_t >= 0.14:
			a.blink_t = -1.0
	# взгляд: выбранный смотрит в камеру (и чуть по сторонам), остальные — на выбранного
	a.wander_in -= delta
	if a.wander_in <= 0.0:
		a.wander_in = randf_range(1.0, 2.6)
		a.wander = Vector2(randf_range(-0.22, 0.22), randf_range(-0.06, 0.05)) if randf() < 0.55 else Vector2.ZERO
	var look := Vector2.ZERO
	if look_override != Vector3.INF:
		look = _look_at(a, look_override)
	elif sel or busy and a.mood_t <= 0.0:
		look = _look_at(a, cam_pos + Vector3.UP * 0.2) * 0.8 + (a.wander as Vector2)
	else:
		var other := actors[index].root as Node3D
		look = _look_at(a, other.global_position + Vector3.UP * 2.0)
	a.look = (a.look as Vector2).lerp(look, 1.0 - exp(-5.0 * delta))
	a.mood_t -= delta
	var expr: String = a.mood if a.mood_t > 0.0 else "smile"
	(a.rig as KrokhiRig).showcase_step(delta, a.look, expr, blink, jump)


func _look_at(a: Dictionary, target: Vector3) -> Vector2:
	var root := a.root as Node3D
	var d := root.global_basis.inverse() * (target - (root.global_position + Vector3.UP * 2.0))
	return Vector2(clampf(atan2(d.x, d.z), -0.7, 0.7), clampf(-atan2(d.y, Vector2(d.x, d.z).length()), -0.35, 0.3))


func _cheer(i: int) -> void:
	var a: Dictionary = actors[i]
	a.hop = 0.0
	a.mood = "laugh"
	a.mood_t = 1.7
	Sfx.play("jump", -14.0, 0.08)


# ================================================================== выбор

func step(d: int) -> void:
	select(posmod(index + d, IDS.size()))


func select(i: int) -> void:
	if busy or i == index or i < 0 or i >= IDS.size():
		return
	var old: Dictionary = actors[index]
	old.mood = "sad"
	old.mood_t = 1.1
	old.hop = -1.0
	index = i
	Sfx.play("ui_select", -6.0, 0.04, 1.0 + 0.08 * i)
	_cheer(i)
	_apply_card(true)
	var s := _screen_head(i)
	if s.x > 0.0:
		UiFx.burst(ui, s, UiKit.hero_tint(IDS[i]), 26)


func _confirm() -> void:
	if busy:
		return
	busy = true
	_follow = false
	var a: Dictionary = actors[index]
	a.hop = 0.0
	a.mood = "laugh"
	a.mood_t = 4.0
	for j in actors.size():
		if j != index:
			actors[j].mood = "surprised"
			actors[j].mood_t = 0.9
	Sfx.play("success", -12.0)
	Sfx.play("jump", -10.0, 0.05)
	go._press = 1.0
	var tint := UiKit.hero_tint(IDS[index])
	var s := _screen_head(index)
	UiFx.confetti(ui, s if s.x > 0.0 else Vector2(1300, 500), 110, [tint, tint.lightened(0.35), UiKit.AMBER, UiKit.CREAM])
	var tw := create_tween()
	tw.tween_property(ui, "modulate:a", 0.0, 0.45).set_delay(0.5)
	var face := (a.root as Node3D).global_position + Vector3.UP * 1.9
	var to := face + fwd * 3.6 + Vector3.UP * 0.35 - right * 0.5
	rig.cutscene(to, face, 1.3, to.distance_to(face))
	await get_tree().create_timer(1.25).timeout
	confirmed.emit(IDS[index])


func _cancel() -> void:
	if busy:
		return
	busy = true
	_follow = false
	Sfx.play("ui_back", -6.0)
	var tw := create_tween()
	tw.tween_property(ui, "modulate:a", 0.0, 0.25)
	await tw.finished
	cancelled.emit()


# ================================================================== ввод

func _input(event: InputEvent) -> void:
	if busy:
		return
	if event is InputEventMouseMotion:
		var h := _pick((event as InputEventMouseMotion).position)
		if h != hover:
			hover = h
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if h >= 0 else Input.CURSOR_ARROW)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var h := _pick(mb.position)
			if h >= 0:
				if h == index:
					_confirm()
				else:
					select(h)
				get_viewport().set_input_as_handled()
		return
	var now := Time.get_ticks_msec()
	if event.is_action_pressed("ui_left") or event.is_action_pressed("move_left"):
		if now - _step_ms > 220:
			_step_ms = now
			step(-1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("move_right"):
		if now - _step_ms > 220:
			_step_ms = now
			step(1)
	elif event.is_action_pressed("ui_accept"):
		_confirm()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_cancel()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.physical_keycode in [KEY_1, KEY_2, KEY_3]:
			select(int(k.physical_keycode - KEY_1))
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _cam() -> Camera3D:
	return get_viewport().get_camera_3d()


func _screen_head(i: int) -> Vector2:
	var cam := _cam()
	var p := (actors[i].root as Node3D).global_position + Vector3.UP * 2.3
	if cam == null or cam.is_position_behind(p):
		return Vector2(-1, -1)
	return cam.unproject_position(p)


func _pick(pos: Vector2) -> int:
	var cam := _cam()
	if cam == null:
		return -1
	for i in actors.size():
		var root := actors[i].root as Node3D
		var feet := root.global_position
		if cam.is_position_behind(feet):
			continue
		var f := cam.unproject_position(feet)
		var head := cam.unproject_position(feet + Vector3.UP * 3.0)
		var h := f.y - head.y
		if Rect2(Vector2(f.x - h * 0.3, head.y), Vector2(h * 0.6, h * 1.08)).has_point(pos):
			return i
	return -1


# ================================================================== интерфейс

class NamePlates extends Control:
	## Имена под ногами героев: выбранный — крупно и в цвет, остальные — бледнее.
	var sel: HeroSelect

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var cam := get_viewport().get_camera_3d()
		if cam == null or sel == null:
			return
		var f := UiKit.toy(1.45)
		for i in sel.actors.size():
			var a: Dictionary = sel.actors[i]
			var root := a.root as Node3D
			var p := root.global_position + sel.fwd * 1.25
			if cam.is_position_behind(p):
				continue
			var s := cam.unproject_position(p)
			var on: float = a.glow
			var fs := int(lerpf(30.0, 46.0, on))
			var nm := Game.hero_name(a.id).to_upper()
			var w := UiKit.text_width(f, nm, fs)
			var tint := UiKit.hero_tint(a.id)
			var col := Color(UiKit.CREAM, 0.72).lerp(tint.lightened(0.15), on)
			var bob := sin(sel._t * 2.6 + i) * 2.0 * on
			# у невыбранных слева от имени — клавиша-цифра: [2] СТЕЛЛА
			var kw := UiKit.key_width(str(i + 1), 15)
			var ka := clampf(1.0 - on * 2.0, 0.0, 1.0)
			var lead := (kw + 12.0) * ka
			var x0 := clampf(s.x - (w + lead) * 0.5, 16.0, size.x - (w + lead) - 16.0)
			var base_y := s.y + 34.0 + bob
			if ka > 0.05:
				UiKit.draw_key(self, Rect2(Vector2(x0, base_y - fs * 0.36 - 15.0), Vector2(kw, 28)), str(i + 1), 15, 0.0, 0.0)
			UiKit.draw_text(self, f, Vector2(x0 + lead, base_y), nm, fs, col, int(fs * 0.26), UiKit.PLUM, 5.0)


func _build_ui() -> void:
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	# мягкое затемнение слева, чтобы карточка читалась поверх сцены
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.05, 0.02, 0.1, 0.78))
	g.set_color(1, Color(0.05, 0.02, 0.1, 0.0))
	g.add_point(0.55, Color(0.05, 0.02, 0.1, 0.45))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 8
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 1100
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(shade)
	UiFx.sparkles(ui, Rect2(0, 0, 1920, 1080), 30)
	plates = NamePlates.new()
	plates.sel = self
	plates.set_anchors_preset(Control.PRESET_FULL_RECT)
	plates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(plates)
	# левая колонка
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 84
	col.offset_right = 84 + 700
	col.offset_top = 40
	col.offset_bottom = -110
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(col)
	header = UiFx.WaveText.new(title, title_size, [Color(1.0, 0.93, 0.8)], 1.6)
	header.centered = false
	col.add_child(header)
	var sub := UiKit.label("Кто будет чинить детскую после Глюка?", 27, UiKit.DIM, UiKit.toy(0.55))
	sub.add_theme_color_override("font_outline_color", UiKit.PLUM)
	sub.add_theme_constant_override("outline_size", 7)
	col.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.1, 0.06, 0.18, 0.9), 30, 30.0))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.custom_minimum_size = Vector2(640, 0)
	col.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 12)
	card.add_child(cv)
	card_name = UiKit.title("ИСКРА", 74, UiKit.CREAM, 1.5)
	cv.add_child(card_name)
	tag_box = PanelContainer.new()
	tag_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tag_label = UiKit.label("", 19, UiKit.PLUM, UiKit.toy(1.1, 2))
	tag_box.add_child(tag_label)
	cv.add_child(tag_box)
	desc = UiKit.label("", 25, UiKit.CREAM, UiKit.toy(0.4))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(580, 0)
	cv.add_child(desc)
	chips = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 10)
	cv.add_child(chips)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 22)
	gap2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap2)
	go = UiFx.StickerButton.new("ИГРАТЬ ЗА ИСКРУ", 38, UiKit.hero_tint(IDS[index]))
	go.solid = true
	go.arrow = true
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	go.pressed.connect(_confirm)
	col.add_child(go)
	var gap3 := Control.new()
	gap3.custom_minimum_size = Vector2(0, 30)
	gap3.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap3)
	hints = UiFx.HintBar.new([[["←", "→"], "выбрать"], [["~mouse"], "клик по герою"], [["ENTER"], "играть"], [["ESC"], "назад"]], 19)
	hints.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hints.offset_left = 88
	hints.offset_top = -78
	hints.offset_bottom = -34
	hints.offset_right = 88 + hints.custom_minimum_size.x
	ui.add_child(hints)


## Обновить карточку под выбранного героя; animate — «перевернуть» карточку.
func _apply_card(animate: bool) -> void:
	var id: String = IDS[index]
	if not animate:
		_fill_card(id)
		return
	if _card_tw:
		_card_tw.kill()
	card.pivot_offset = Vector2(card.size.x * 0.5, card.size.y * 0.5)
	_card_tw = create_tween()
	_card_tw.tween_property(card, "scale", Vector2(0.02, 1.0), 0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_card_tw.tween_callback(_fill_card.bind(id))
	_card_tw.tween_property(card, "scale", Vector2.ONE, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	go.pivot_offset = go.size * 0.5
	go._wig = 1.0


func _fill_card(id: String) -> void:
	var info := Game.hero_info(id)
	var tint := UiKit.hero_tint(id)
	card_name.text = Game.hero_name(id).to_upper()
	card_name.add_theme_color_override("font_color", tint.lightened(0.12))
	var ts := StyleBoxFlat.new()
	ts.bg_color = tint
	ts.set_corner_radius_all(16)
	ts.content_margin_left = 16
	ts.content_margin_right = 16
	ts.content_margin_top = 5
	ts.content_margin_bottom = 6
	ts.anti_aliasing = true
	tag_box.add_theme_stylebox_override("panel", ts)
	tag_label.text = str(info["tag"]).to_upper()
	desc.text = info["desc"]
	for c in chips.get_children():
		c.queue_free()
	for tr: String in info["traits"]:
		var p := PanelContainer.new()
		var s := StyleBoxFlat.new()
		s.bg_color = Color(tint, 0.14)
		s.set_border_width_all(2)
		s.border_color = Color(tint, 0.85)
		s.set_corner_radius_all(15)
		s.content_margin_left = 14
		s.content_margin_right = 14
		s.content_margin_top = 4
		s.content_margin_bottom = 6
		s.anti_aliasing = true
		p.add_theme_stylebox_override("panel", s)
		p.add_child(UiKit.label(tr, 20, UiKit.CREAM, UiKit.toy(0.7)))
		chips.add_child(p)
	go.tint = tint
	go.set_caption("ИГРАТЬ ЗА " + str(info["acc"]).to_upper())
