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
const CAM_PAN := 0.12          ## камера чуть доворачивает к выбранному (единиц мира на шаг)
const CAM_SHIFT := 2.12
const FOCAL := 1490.0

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
var blend := 1.5                ## за сколько камера перелетает к героям
var look_override := Vector3.INF   ## если задано — все трое смотрят туда (катсцена)
var _t := 0.0
var _step_ms := 0
var _look := Vector3.ZERO
var _pan := 0.0
var _follow := false           ## камера ведёт за выбором (после пролёта, до подтверждения)

var ui: Control
var column: Control
var card: Sketch
var go: OpeningArt.MenuKey
var plates: NamePlates
var hints: OpeningArt.Legend
var _card_tw: Tween
var _leaving := false


func _stage_fov() -> float:
	# При растяжении окна по высоте персонажи сохраняют масштаб относительно тетради.
	return rad_to_deg(2.0 * atan(get_viewport().get_visible_rect().size.y / (2.0 * FOCAL)))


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
		create_tween().tween_property(rig.cut_cam, "fov", _stage_fov(), blend).set_trans(Tween.TRANS_SINE)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_interval(blend * 0.36)
	tw.tween_property(ui, "modulate:a", 1.0, 0.38)
	tw.parallel().tween_property(column, "offset_left", -860.0, 0.45).from(-892.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(minf(1.0, blend)).timeout
	if _leaving:
		return
	busy = false
	go.grab_focus()
	await get_tree().create_timer(maxf(0.0, blend - 1.0)).timeout
	if busy:
		return
	_follow = true
	plates.modulate.a = 0.0
	create_tween().tween_property(plates, "modulate:a", 1.0, 0.16)
	if actors[index].hop < 0.0:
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
		pm.albedo_color = Color("#52496b")
		pm.metallic = 0.35
		pm.roughness = 0.66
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
		spot.light_specular = 0.25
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
		rig.cut_cam.fov = _stage_fov()
		_pan = lerpf(_pan, (index - 1) * CAM_PAN, 1.0 - exp(-3.0 * delta))
		rig.cut_cam.global_transform = Transform3D.IDENTITY.looking_at(_look - cam_pos, Vector3.UP).translated(cam_pos + right * _pan)
	for i in actors.size():
		_update_actor(actors[i], i, delta)


func _update_actor(a: Dictionary, i: int, delta: float) -> void:
	var sel := i == index
	var hov := i == hover and not sel
	# пятачок выбранного выезжает вперёд и поднимается (пружина с перелётом)
	var goal := 0.42 if sel else (0.08 if hov else 0.0)
	var dt := minf(delta, 0.05)
	a.lift_v += (goal - float(a.lift)) * 170.0 * dt
	a.lift_v *= exp(-13.0 * dt)
	a.lift += float(a.lift_v) * dt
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
	(a.ring as StandardMaterial3D).emission_energy_multiplier = (0.16 + 1.65 * float(a.glow)) * pulse
	(a.spot as SpotLight3D).light_energy = lerpf(0.0, 4.0, float(a.glow))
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
	_leaving = true
	_follow = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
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
	go.disabled = true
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
	_leaving = true
	_follow = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	Sfx.play("ui_back", -6.0)
	var tw := create_tween()
	tw.tween_property(ui, "modulate:a", 0.0, 0.25)
	await tw.finished
	cancelled.emit()


# ================================================================== ввод

func _input(event: InputEvent) -> void:
	if busy:
		# Не передавать удерживаемый пропуск кнопке подтверждения.
		if not _leaving and (event.is_action("ui_accept") or event.is_action("jump")):
			get_viewport().set_input_as_handled()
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
		if not _step_ms or now - _step_ms > 140 or event is InputEventKey:
			_step_ms = now
			step(-1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("move_right"):
		if not _step_ms or now - _step_ms > 140 or event is InputEventKey:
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
	if cam == null or not _follow:
		return -1
	for i in actors.size():
		var root := actors[i].root as Node3D
		if plates.rect_for(i).has_point(pos):
			return i
		var feet := root.global_position
		if cam.is_position_behind(feet):
			continue
		var f := cam.unproject_position(feet)
		var head := cam.unproject_position(feet + Vector3.UP * (2.9 + (actors[i].holder as Node3D).position.y))
		var h := f.y - head.y
		if Rect2(Vector2(f.x - 133, head.y), Vector2(266, h + 34)).has_point(pos):
			return i
	return -1


# ================================================================== интерфейс

class NamePlates extends Control:
	var sel: HeroSelect

	func _process(_delta: float) -> void:
		if sel._leaving:
			visible = false
			set_process(false)
		elif sel._follow:
			queue_redraw()

	func rect_for(i: int) -> Rect2:
		var cam := get_viewport().get_camera_3d()
		if not cam or not sel._follow:
			return Rect2()
		# Направляющая проходит через основания всех трёх подставок.
		var base: Vector3 = sel.actors[i].base
		var anchor := cam.unproject_position(base)
		return Rect2(roundf(anchor.x) - 115, roundf(anchor.y) + 82, 230, 62)

	func _draw() -> void:
		if not sel._follow:
			return
		for i in sel.actors.size():
			var a: Dictionary = sel.actors[i]
			var r := rect_for(i)
			var tint := UiKit.hero_tint(a.id)
			var k := clampf(float(a.glow), 0, 1)
			var text := Game.hero_name(a.id)
			var f := UiKit.toy(1.0)
			var fg := UiKit.CREAM.lerp(UiKit.PLUM_DEEP, k)
			var p := r.position
			UiKit.round_rect(self, Rect2(p + Vector2(0, 4), r.size), 19, Color("#110b24aa"))
			UiKit.round_rect(self, r, 19, Color("#1b142f").lerp(tint.lightened(0.10), k))
			var tx := r.get_center().x - (UiKit.text_width(f, text, 30) + 50) * 0.5
			var kc := Vector2(tx + 17, r.get_center().y)
			draw_circle(kc, 17, tint.lerp(UiKit.PLUM_DEEP, k), true, -1, true)
			var key := str(i + 1)
			if sel.hints.pad:
				OpeningArt.glint(self, kc, 11, UiKit.PLUM_DEEP.lerp(tint, k))
			else:
				var num := UiKit.toy(1.0)
				UiKit.draw_text(self, num, kc + Vector2(-UiKit.text_width(num, key, 21) * 0.5, 7), key, 21, UiKit.PLUM_DEEP.lerp(tint, k))
			UiKit.draw_text(self, f, Vector2(tx + 50, kc.y + 10), text, 30, fg)
			if i == sel.index:
				var v := Vector2(r.get_center().x, p.y - 13)
				draw_colored_polygon(PackedVector2Array([v, v + Vector2(-14, 15), v + Vector2(14, 15)]), tint.lightened(0.10))


class Sketch extends Control:
	## Листок из тетради, закладка цвета героя и его личный знак.
	const INK := Color("#302651")
	var id: String
	var tint: Color
	var written := 1.0:
		set(value):
			written = value
			queue_redraw()

	func _draw() -> void:
		var paper := Color("#fff6dd")
		UiKit.round_rect(self, Rect2(4, 11, size.x, size.y), 13, Color("#0e082993"))
		UiKit.round_rect(self, Rect2(0, 4, size.x, size.y), 13, Color("#bfab99"))
		UiKit.round_rect(self, Rect2(Vector2.ZERO, size), 13, paper)
		for i in range(1, 23):
			draw_line(Vector2(i * 25, 1), Vector2(i * 25, size.y - 1), Color("#5283ce2b"), 1.2)
		for i in range(1, 14):
			draw_line(Vector2(1, i * 25), Vector2(size.x - 1, i * 25), Color("#5283ce2b"), 1.2)
		draw_line(Vector2(51, 0), Vector2(51, size.y), Color("#df635d91"), 2)
		for i in 4:
			var h := Vector2(25, 45 + i * 86)
			draw_circle(h + Vector2.DOWN * 2, 9, Color.WHITE, true, -1, true)
			draw_circle(h, 9, INK, true, -1, true)
		var info := Game.hero_info(id)
		var name_font := UiKit.toy(1.35)
		var who := Game.hero_name(id)
		var pen := UiKit.text_width(name_font, who, 72)
		UiKit.round_rect(self, Rect2(76, 106, (pen + 12) * written, 12), 6, tint)
		UiKit.draw_text(self, name_font, Vector2(78, 101), who, 72, INK)
		UiKit.draw_text(self, UiKit.toy(0.9, 2), Vector2(80, 151), str(info.tag).to_upper(), 21, INK)
		var lines := str(info.desc).split("\n")
		for i in lines.size():
			UiKit.draw_text(self, UiKit.toy(0.48), Vector2(80, 220 + 42 * i), lines[i], 28, INK)
		var corner := Vector2(size.x, size.y)
		draw_colored_polygon(PackedVector2Array([corner, corner - Vector2(43, 0), corner - Vector2(0, 43)]), Color("#d4c8ad"))
		draw_colored_polygon(PackedVector2Array([corner - Vector2(43, 43), corner - Vector2(43, 0), corner - Vector2(0, 43)]), Color("#ffe9b5"))
		# Косой кусочек бумажного скотча с неровными краями.
		draw_set_transform(Vector2(276, 0), -0.059)
		draw_colored_polygon(PackedVector2Array([Vector2(-80, -17), Vector2(80, -17), Vector2(75, -9), Vector2(80, 0), Vector2(76, 8), Vector2(80, 17), Vector2(-80, 17), Vector2(-75, 7), Vector2(-81, 0), Vector2(-76, -8)]), Color("#ffda83c5"))
		draw_set_transform(Vector2(484, 93), 0.1)
		_badge()
		draw_set_transform(Vector2.ZERO)

	func _badge() -> void:
		draw_circle(Vector2(1, 4), 60, Color("#281a4440"), true, -1, true)
		draw_circle(Vector2.ZERO, 60, Color.WHITE, true, -1, true)
		draw_circle(Vector2.ZERO, 54, INK, true, -1, true)
		draw_circle(Vector2.ZERO, 49, tint, true, -1, true)
		match id:
			"Iskra":
				var fire := PackedVector2Array([Vector2(-5,-37), Vector2(11,-23), Vector2(17,-7), Vector2(24,-17), Vector2(31,4), Vector2(26,21), Vector2(14,31), Vector2(-8,33), Vector2(-23,26), Vector2(-30,11), Vector2(-27,-10), Vector2(-17,-2), Vector2(-15,-18), Vector2(-5,-37)])
				draw_colored_polygon(fire, Color("#ed5438"))
				draw_polyline(fire, INK, 4, true)
				draw_colored_polygon(PackedVector2Array([Vector2(-3,-10), Vector2(8,7), Vector2(13,3), Vector2(13,18), Vector2(4,27), Vector2(-8,26), Vector2(-16,17), Vector2(-14,6)]), Color("#ffdf75"))
			"Stella":
				var star := TaskIcons.star_points(Vector2.ZERO, 38, 21, -0.26)
				draw_colored_polygon(star, Color("#ffdf75"))
				star.append(star[0])
				draw_polyline(star, INK, 4, true)
				OpeningArt.glint(self, Vector2(-8, -6), 9, Color.WHITE)
			"Volt":
				UiKit.round_rect(self, Rect2(-43, -9, 86, 18), 6, INK)
				for i in [-1, 1]:
					var c := Vector2(i * 19, 0)
					UiKit.round_rect(self, Rect2(c - Vector2(18, 20), Vector2(36, 40)), 12, INK)
					UiKit.round_rect(self, Rect2(c - Vector2(13, 15), Vector2(26, 30)), 8, Color("#b4f8ff"))
					draw_line(c + Vector2(-6, 5), c + Vector2(4, -8), Color.WHITE, 5, true)
		OpeningArt.glint(self, Vector2(51, -45), 14, INK)
		OpeningArt.glint(self, Vector2(-59, 26), 9, INK)


func _build_ui() -> void:
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	ui.add_child(OpeningArt.Garland.new())
	var shade := main.menu._left_shade(1020) as TextureRect
	shade.anchor_right = 0.5
	shade.offset_right = 56
	ui.add_child(shade)
	plates = NamePlates.new()
	plates.sel = self
	plates.set_anchors_preset(Control.PRESET_FULL_RECT)
	plates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(plates)
	column = Control.new()
	column.set_anchors_preset(Control.PRESET_CENTER)
	column.offset_left = -860
	column.offset_right = -285
	column.offset_top = -368
	column.offset_bottom = 328
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(column)
	var heading := UiKit.label("Выбери кроху", 65, UiKit.CREAM, UiKit.toy(1.28))
	heading.add_theme_color_override("font_outline_color", UiKit.PLUM_DEEP)
	heading.add_theme_constant_override("outline_size", 8)
	heading.position = Vector2(0, 0)
	column.add_child(heading)
	card = Sketch.new()
	card.size = Vector2(575, 350)
	card.position = Vector2(0, 149)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(card)
	go = OpeningArt.MenuKey.new("", "play", 575, true)
	go.position = Vector2(0, 555)
	go.pressed.connect(_confirm)
	column.add_child(go)
	hints = OpeningArt.Legend.new([[["←", "→"], "Выбрать"], [["ENTER"], "Играть"], [["ESC"], "Назад"]],
		[[["←", "→"], "Выбрать"], [["A"], "Играть"], [["B"], "Назад"]], main.hud._pad)
	hints.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hints.offset_left = -860
	hints.offset_top = -86
	hints.offset_bottom = -42
	hints.offset_right = -10
	ui.add_child(hints)


func _apply_card(animate: bool) -> void:
	# Смена подписи синхронна с выбором, в том числе при быстрой прокрутке.
	var id: String = IDS[index]
	card.id = id
	card.tint = UiKit.hero_tint(id)
	card.queue_redraw()
	go.caption = "Играть за " + str(Game.hero_info(id).acc)
	go.accessibility_name = go.caption
	go.tint = card.tint
	go.queue_redraw()
	if animate:
		if _card_tw:
			_card_tw.kill()
		_card_tw = create_tween().set_parallel()
		_card_tw.tween_property(card, "written", 1.0, 0.26).from(0.05)
		_card_tw.tween_property(card, "position:y", 149.0, 0.22).from(158.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
