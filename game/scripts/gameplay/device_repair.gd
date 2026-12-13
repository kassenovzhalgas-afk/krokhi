class_name DeviceRepair
extends Node
## Починка устройства изнутри (все, кроме пульта). Кроха ходит по отсеку DeviceLevel,
## снимает сломанное, «магнитной перчаткой» ставит детали с подставок и жмёт кнопку проверки.
## Каждая неудачная проверка (сгорело / не работает / опасно) — ошибка: минус звезда «без ошибок».

signal finished(fixed: bool, mistakes: int)

const WORD := {"flashlight": "ФОНАРИК", "nightlight": "НОЧНИК", "lamp": "ЛАМПА", "speaker": "КОЛОНКА",
	"rc": "МАШИНКА", "console": "ПРИСТАВКА", "garland": "ГИРЛЯНДА", "clock": "БУДИЛЬНИК"}
const TIER_CAP := ["ЛЁГКАЯ ПОЛОМКА", "СРЕДНЯЯ ПОЛОМКА", "ТРУДНАЯ ПОЛОМКА"]
# Ксилофон в комнате в до мажоре, музыка внутри приборов на тон выше.
const DEVICE_TRANSPOSE := 1.122462
const GARLAND_NOTES := [0, 1, 2, 4, 5, 7]
const MELODY := [0, 2, 4, 2, 0, 4, 7, -1, 5, 4, 2, 4, 0, -1, 7, 5, 4, 2, 4, 5, 7, -1, 4, -1]
## Заголовок стрелочного прибора на проверке.
const METER := {"flashlight": "Яркость фонарика", "nightlight": "Напряжение батареек",
	"lamp": "Ток через предохранитель", "speaker": "Нагрузка усилителя", "rc": "Напряжение на моторе",
	"console": "Напряжение процессора", "garland": "Напряжение на светодиодах", "clock": "Период таймера"}

var main: Node
var hero: Hero
var anim: HeroAnimator
var rig: CameraRig
var hud: Hud
var level: DeviceLevel
var id := ""
var task: Dictionary = {}

var active := false
var intro := true
var busy := false
var mistakes := 0
var tests := 0
var step := 0
var steps: Array = []

var opts := {}               ## ключ -> {node, pos, home, label, taken}
var installed := ""          ## ключ детали в гнезде; "" — пусто; "burnt" — сломанная
var installed_node: Node3D
var socket_pos := Vector3.ZERO
var socket_yaw := 0.0
var soldered := false        ## деталь в гнезде припаяна — снимать паяльником
var bin_pos := Vector3(-24, 0, 14)
var test_pos := Vector3.ZERO
var test_node: Node3D
var acts: Array = []
var lines := {}
var sig_cam := Vector3(0, 40, 40)
var sig_look := Vector3(0, 10, -30)
var st := {}                 ## состояние конкретного устройства
var fx := {}                 ## его свет и подвижные части

var _t := 0.0
var _hint_cd := 0.0
var _task_shown := ""
var _motor: AudioStreamPlayer
var _motor_tw: Tween
var _music_on := false
var _music_vol := -12.0
var _music_i := 0
var _music_t := 0.0


func setup(m: Node, lvl: DeviceLevel, device_id: String) -> void:
	main = m
	hero = m.hero
	anim = hero.get_node("Animator")
	rig = m.rig
	hud = m.hud
	level = lvl
	id = device_id
	task = TaskDefs.get_task(id)
	_motor = AudioStreamPlayer.new()
	_motor.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_motor.stream = Sfx.streams.get("toy_motor")
	_motor.finished.connect(func():
		if _motor.has_meta("on"):
			_motor.play())
	add_child(_motor)
	_motor.add_to_group("KrokhiWorldAudio")
	lines = {"win": ["Есть! {dev} снова работает. Выбирайся наружу, {hero}!"],
		"remove_first": ["Сначала убери сломанную деталь — она ещё в гнезде."]}
	match id:
		"flashlight": _build_flashlight()
		"nightlight": _build_nightlight()
		"lamp": _build_lamp()
		"speaker": _build_speaker()
		"rc": _build_rc()
		"console": _build_console()
		"garland": _build_garland()
		"clock": _build_clock()
	_update_step()


# ================================================================== цикл

func start() -> void:
	active = true
	intro = true
	busy = true
	hero.input_enabled = false
	hero.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await get_tree().process_frame
	rig.cutscene(Vector3(0, 50, 58), Vector3(0, 6, -14), 0.0)
	hud.fade_to(0.0, 1.4)
	hud.show_title(2.6, "КРОХИ  ·  " + TIER_CAP[int(task.get("tier", 0))], WORD.get(id, id.to_upper()), str(task.get("topic", "")))
	await get_tree().create_timer(1.1, false).timeout
	await rig.cutscene(sig_cam, sig_look, 2.6)
	await get_tree().create_timer(0.6, false).timeout
	var behind := hero.global_position + Vector3(1.5, 6.5, 11.0)
	await rig.cutscene(behind, hero.global_position + Vector3(0, 1.6, 0), 1.4)
	await rig.cutscene_release(0.7)
	hero.input_enabled = true
	busy = false
	intro = false
	_update_step()
	await hud.say(lines["intro"])


## Без вступления (для проверки кадрами).
func start_quick() -> void:
	active = true
	intro = false
	busy = false
	hero.input_enabled = true
	rig.cutscene_release(0.0)
	hud.fade_to(0.0, 0.0)
	_update_step()


func _physics_process(delta: float) -> void:
	_t += delta
	_hint_cd -= delta
	_update_live(delta)
	if not active:
		return
	if busy or intro or rig.is_cutscene():
		hud.hide_prompt()
		return
	var act := _find_action()
	if act.is_empty():
		hud.hide_prompt()
	else:
		hud.show_prompt("E", act["text"], null)
	if Input.is_action_just_pressed("interact") and not act.is_empty():
		(act["fn"] as Callable).call()
	if Input.is_action_just_pressed("hint") and _hint_cd <= 0.0:
		_hint_cd = 5.0
		hud.say(lines.get("hint", ["Подсказка: смотри на подписи у деталей."]))


func _near(p: Vector3, r: float) -> bool:
	var h := hero.global_position
	return Vector2(h.x - p.x, h.z - p.z).length() < r and absf(h.y - p.y) < 9.0


## Действие под рукой: ближайшее (относительно радиуса) из доступных.
func _find_action() -> Dictionary:
	var best := {}
	var best_k := 9e9
	var h := hero.global_position
	for a in acts:
		var c: Callable = a["cond"]
		if c.is_valid() and not c.call():
			continue
		var p: Vector3 = a["pos"]
		var d := Vector2(h.x - p.x, h.z - p.z).length()
		var r: float = a["r"]
		if d > r or absf(h.y - p.y) > 9.0:
			continue
		if d / r < best_k:
			best_k = d / r
			var tx: Variant = a["text"]
			best = {"text": (tx as Callable).call() if tx is Callable else str(tx), "fn": a["fn"]}
	return best


func _act(pos: Vector3, r: float, text: Variant, fn: Callable, cond := Callable()) -> void:
	acts.append({"pos": pos, "r": r, "text": text, "fn": fn, "cond": cond})


## Куда идти (HUD показывает расстояние в мм).
func target_pos() -> Variant:
	if not active or intro:
		return null
	if installed == "burnt":
		return socket_pos
	if step >= steps.size() - 1:
		return test_pos
	return null


func _update_step() -> void:
	var s := _step_now()
	step = clampi(s, 0, steps.size())
	if active and not intro and step < steps.size():
		var tx := str(steps[step]["task"])
		if tx != _task_shown:
			_task_shown = tx
			hud.set_task(tx)


func _step_now() -> int:
	match id:
		"nightlight":
			return 2 if _wrong_batteries() == 0 else (1 if st.get("flips", 0) > 0 else 0)
		"rc":
			return int(st["wires_ok"]) + int(installed == "pack_4") if installed != "" or st["wires_ok"] else 0
		"garland":
			if installed == "burnt":
				return 0
			return 2 if installed != "" else 1
	if installed == "burnt":
		return 0
	if installed == "" or installed == st.get("start_key", "-"):
		return steps.size() - 2
	return steps.size() - 1


# ================================================================== общие механики

## Деталь-вариант на подставке: подойти и нажать E — деталь сама летит в гнездо.
func _option(key: String, part_name: String, pos: Vector3, text: String, yaw := 0.0, ped := true, scale_ := 1.0, label_y := 9.0) -> void:
	if ped:
		level.part("pedestal", pos)
	var top := pos + Vector3(0, 0.48 if ped else 0.0, 0)
	var n := level.part(part_name, top, yaw, scale_)
	var lbl := level.label(text, pos + Vector3(0, label_y, 0), 56)
	opts[key] = {"node": n, "pos": pos, "home": n.global_transform, "scale": scale_,
		"label": lbl, "taken": false, "text": text}
	_act(pos, 6.0, func():
		var verb := "Поменять на" if installed != "" and installed != "burnt" else "Поставить"
		return "%s: %s" % [verb, text],
		_choose.bind(key), func(): return not opts[key]["taken"])


func _button(part_name: String, pos: Vector3, text: String, yaw := 0.0) -> void:
	test_pos = pos
	test_node = level.part(part_name, pos, yaw)
	level.label(text, pos + Vector3(0, 7.5, 0), 60, Color(1.0, 0.82, 0.3))
	level.block(pos + Vector3(0, 1.2, 0), Vector3(6.5, 2.4, 6.5), yaw)
	_act(pos, 6.5, "Нажать «%s»" % text, _press_test)


func _socket_xf(key: String) -> Transform3D:
	var off: Vector3 = st.get("sock_off", {}).get(key, Vector3.ZERO)
	var sc: float = opts[key].get("scale", 1.0) if opts.has(key) else 1.0
	return Transform3D(Basis(Vector3.UP, deg_to_rad(socket_yaw)).scaled(Vector3.ONE * sc), socket_pos + off)


func _choose(key: String) -> void:
	if busy:
		return
	if installed == "burnt":
		hud.say(lines["remove_first"])
		return
	busy = true
	var o: Dictionary = opts[key]
	hero.velocity = Vector3.ZERO
	_face(o["pos"])
	Sfx.play("pickup", -5.0, 0.05)
	var old_key := installed
	var old_node := installed_node
	installed = key
	installed_node = o["node"]
	o["taken"] = true
	(o["label"] as Label3D).modulate.a = 0.3
	if old_key != "" and opts.has(old_key):
		var back: Dictionary = opts[old_key]
		back["taken"] = false
		(back["label"] as Label3D).modulate.a = 1.0
		_fly(old_node, back["home"], 0.6, false)
	await _fly(installed_node, _socket_xf(key), 0.8, true)
	Sfx.play("clink", -3.0, 0.06)
	Fx.sparks(level, socket_pos + Vector3(0, 2.5, 0), 14, 5.0, Color(0.6, 0.85, 1.0))
	_on_installed(key)
	_update_step()
	busy = false


func _remove() -> void:
	if busy or installed == "":
		return
	busy = true
	var key := installed
	var node := installed_node
	if soldered:
		await _solder_at(socket_pos, 1.2)
	else:
		hero.velocity = Vector3.ZERO
		_face(socket_pos)
		Sfx.play("fix_release", -6.0, 0.04)
		await get_tree().create_timer(0.2, false).timeout
	installed = ""
	installed_node = null
	if opts.has(key):
		opts[key]["taken"] = false
		(opts[key]["label"] as Label3D).modulate.a = 1.0
		await _fly(node, opts[key]["home"], 0.7, true)
	else:
		await _to_bin(node)
	_on_removed(key)
	_update_step()
	busy = false


## Полёт детали по дуге (лучик «магнитной перчатки» от рук крохи).
func _fly(node: Node3D, to: Transform3D, time := 0.7, beam := false) -> void:
	if node == null:
		return
	var from := node.global_transform
	var h := 5.0 + from.origin.distance_to(to.origin) * 0.22
	var b: MeshInstance3D = _beam_new(time) if beam else null
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var e := t * t * (3.0 - 2.0 * t)
		var xf := from.interpolate_with(to, e)
		xf.origin.y += sin(t * PI) * h
		xf.basis = xf.basis * Basis(Vector3.RIGHT, sin(t * PI) * 0.35)
		node.global_transform = xf
		if b:
			_beam_set(b, node.global_position), 0.0, 1.0, time)
	await tw.finished
	node.global_transform = to
	if b:
		var tw2 := create_tween()
		tw2.tween_property(b, "transparency", 1.0, 0.2)
		tw2.tween_callback(b.queue_free)


func _beam_new(duration: float) -> MeshInstance3D:
	var b := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.09
	c.bottom_radius = 0.16
	c.height = 1.0
	c.radial_segments = 8
	c.rings = 1
	b.mesh = c
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(0.45, 0.85, 1.0, 0.85) * 2.0
	b.material_override = m
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level.add_child(b)
	# Огибающая магнитного поля повторяет дугу полёта, пик точно в её вершине.
	if duration >= 0.6:
		Sfx.play("fix_arc", -11.0, 0.0, 0.8 / duration)
	else:
		Sfx.play("fix_release", -16.0, 0.0, 1.28)
	return b


func _beam_set(b: MeshInstance3D, to: Vector3) -> void:
	var a := anim.hands_point()
	var d := to - a
	if d.length() < 0.05:
		return
	var y := d.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.98 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	b.global_transform = Transform3D(Basis(x, y * d.length(), z), a + d * 0.5)


func _to_bin(node: Node3D) -> void:
	var over := Transform3D(Basis(Vector3.RIGHT, 0.6), bin_pos + Vector3(0, 10.0, 0))
	await _fly(node, over, 0.8, true)
	var tw := create_tween()
	tw.tween_property(node, "position:y", bin_pos.y + 2.0, 0.25).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(node, "scale", node.scale * 0.6, 0.25)
	await tw.finished
	Sfx.play("fix_bin", -5.0, 0.03)
	Fx.sparks(level, bin_pos + Vector3(0, 7.5, 0), 10, 4.0, Color(1.0, 0.7, 0.4))
	node.queue_free()


func _face(p: Vector3) -> void:
	var d := p - hero.global_position
	if Vector2(d.x, d.z).length() < 0.01:
		return
	hero.facing_yaw = atan2(d.x, d.z)
	hero.visual.rotation.y = hero.facing_yaw


func _solder_at(p: Vector3, time: float) -> void:
	hero.input_enabled = false
	hero.velocity = Vector3.ZERO
	hud.hide_prompt()
	_face(p)
	anim.soldering = true
	await get_tree().create_timer(0.4, false).timeout
	var smoke := Fx.smoke(level, p + Vector3(0, 0.6, 0))
	# Длина вспышек кратна четверти секунды. Последний треск гаснет вместе с дымом.
	var heat_time := 0.25 * int(time / 0.25)
	Sfx.play("solder", -6.0, 0.0, 1.5 / heat_time)
	var glow := level.omni(p + Vector3(0, 1.0, 0), Color(1.0, 0.55, 0.2), 0.0, 8.0)
	for i in int(time / 0.25):
		glow.light_energy = randf_range(0.6, 1.6)
		if i % 2 == 0:
			Fx.sparks(level, p + Vector3(0, 0.6, 0), 8, 5.0)
		await get_tree().create_timer(0.25, false).timeout
	smoke.emitting = false
	glow.queue_free()
	get_tree().create_timer(3.0, false).timeout.connect(smoke.queue_free)
	anim.soldering = false
	await get_tree().create_timer(0.2, false).timeout
	hero.input_enabled = true


func _press_test() -> void:
	if busy:
		return
	busy = true
	hero.input_enabled = false
	hero.velocity = Vector3.ZERO
	hud.hide_prompt()
	_face(test_pos)
	tests += 1
	Sfx.play("power_click", -2.0, 0.04)
	if test_node:
		var s0 := test_node.scale
		var tw := create_tween()
		tw.tween_property(test_node, "scale", Vector3(s0.x * 1.06, s0.y * 0.72, s0.z * 1.06), 0.08)
		tw.tween_property(test_node, "scale", s0, 0.25).set_delay(0.2)
	await get_tree().create_timer(0.3, false).timeout
	var ok := false
	match id:
		"flashlight": ok = await _test_flashlight()
		"nightlight": ok = await _test_nightlight()
		"lamp": ok = await _test_lamp()
		"speaker": ok = await _test_speaker()
		"rc": ok = await _test_rc()
		"console": ok = await _test_console()
		"garland": ok = await _test_garland()
		"clock": ok = await _test_clock()
	if ok:
		await _win()
		return
	mistakes += 1
	Sfx.play("fail", -9.0)
	await rig.cutscene_release(0.8)
	hero.input_enabled = true
	busy = false
	_update_step()


func _win() -> void:
	step = steps.size()
	hud.set_task("Починено! Выбираемся наружу…")
	_music_on = false
	if _motor.playing:
		_motor_on(false)
	Sfx.play("success", -3.0)
	for k in 3:
		Fx.sparks(level, sig_look + Vector3(randf_range(-12, 12), 8 + k * 4, randf_range(-6, 6)), 40, 12.0,
			[Color(1.0, 0.85, 0.4), Color(0.5, 1.0, 0.7), Color(0.6, 0.8, 1.0)][k])
	var win: Array = []
	for l in lines["win"]:
		win.append(str(l).replace("{dev}", WORD.get(id, "").capitalize()))
	await hud.say(win)
	hud.skip_all()
	active = false
	finished.emit(true, mistakes)


func _meter(text: String, verdict: int, formula := "") -> void:
	hud.show_current(text, verdict, formula, METER.get(id, ""))


## Камера на «сердце» устройства для реакции на проверку.
func _show(cam: Vector3, look: Vector3, time := 0.9) -> void:
	await rig.cutscene(cam, look, time, cam.distance_to(look))


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _on_installed(key: String) -> void:
	match id:
		"garland":
			soldered = true
			st["probed"][st["dead"]] = 0
			st["leds"][st["dead"]] = installed_node
			(st["marks"][st["dead"]] as Label3D).text = ""
		"console", "clock":
			soldered = true
	if lines.has("installed_" + key):
		hud.say(lines["installed_" + key])
	elif lines.has("installed") and tests == 0 and not st.get("said_installed", false):
		st["said_installed"] = true
		hud.say(lines["installed"])


func _on_removed(key: String) -> void:
	if key == "burnt" and lines.has("removed"):
		hud.say(lines["removed"])


# ================================================================== живые эффекты

func _update_live(delta: float) -> void:
	if fx.has("fan") and st.get("fan", 0.0) != 0.0:
		(fx["fan"] as Node3D).rotate_y(st["fan"] * delta)
	if fx.has("wheel") and st.get("spin", 0.0) != 0.0:
		(fx["wheel"] as Node3D).rotate_object_local(Vector3.RIGHT, st["spin"] * delta)
		(fx["gear"] as Node3D).rotate_object_local(Vector3.RIGHT, st["spin"] * delta)
	if fx.has("cones"):
		var amp: float = st.get("pump", 0.0)
		for c in fx["cones"]:
			var cn := c as Node3D
			var base: Vector3 = cn.get_meta("base")
			var dir: Vector3 = cn.get_meta("dir")
			cn.position = base + dir * (absf(sin(_t * 9.4)) * amp)
	if fx.has("dome") and st.get("dome_spin", false):
		(fx["dome"] as Node3D).rotate_y(0.25 * delta)
	if _music_on:
		_music_t -= delta
		if _music_t <= 0.0:
			_music_t = 0.2
			var n: int = MELODY[_music_i % MELODY.size()]
			_music_i += 1
			if n >= 0:
				Sfx.play("xylo_%d" % clampi(n, 0, 7), _music_vol, 0.0, DEVICE_TRANSPOSE)
			if _music_i % 2 == 0:
				Sfx.play("fix_beat", _music_vol - 2.0)
			if fx.has("party"):
				for i in (fx["party"] as Array).size():
					var l := fx["party"][i] as OmniLight3D
					l.light_energy = (2.2 if (_music_i + i) % 3 == 0 else 0.4) * st.get("party_k", 1.0)
	if fx.has("lcd") and st.get("clock_rate", 0.0) > 0.0:
		st["clock_acc"] = st.get("clock_acc", 0.0) + delta * st["clock_rate"]
		while st["clock_acc"] >= 1.0:
			st["clock_acc"] -= 1.0
			st["secs"] = st.get("secs", 0) + 1
			_clock_show()
			if active and installed != "":
				# При неисправности частота 10 Гц. Тихие доли между акцентами не забивают речь.
				var fast: bool = st["clock_rate"] >= 5.0
				var accent: bool = not fast or st["secs"] % 10 == 0
				var pitch := 1.0 if st["secs"] % 2 == 0 else 0.88
				Sfx.play("fix_tick", -9.0 if accent else -19.0, 0.0, pitch)


func _motor_on(on: bool, pitch := 1.0, vol := -6.0) -> void:
	if _motor.stream == null:
		return
	if _motor_tw:
		_motor_tw.kill()
	_motor_tw = create_tween()
	if on:
		_motor.set_meta("on", true)
		if not _motor.playing:
			_motor.pitch_scale = pitch * 0.5
			_motor.volume_db = -48.0
			_motor.play()
		_motor_tw.tween_property(_motor, "volume_db", vol, 0.12)
		_motor_tw.parallel().tween_property(_motor, "pitch_scale", pitch, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_motor.remove_meta("on")
		_motor_tw.tween_property(_motor, "volume_db", -48.0, 0.22)
		_motor_tw.parallel().tween_property(_motor, "pitch_scale", 0.5, 0.22)
		_motor_tw.tween_callback(_motor.stop)


func _glow_mat(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m


## Мягкий конус света (виден и без объёмного тумана).
func _light_cone(pos: Vector3, dir: Vector3, length: float, r0: float, r1: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = length
	c.radial_segments = 32
	c.cap_top = false
	c.cap_bottom = false
	mi.mesh = c
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 col : source_color = vec4(1.0, 0.85, 0.6, 1.0);
uniform float power = 0.0;
varying float vy;
void vertex() { vy = VERTEX.y; }
void fragment() {
	float along = clamp(0.5 - vy / %f, 0.0, 1.0);
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.5);
	ALBEDO = col.rgb;
	ALPHA = power * (1.0 - along) * (1.0 - along) * (0.25 + 0.75 * (1.0 - fres)) * 0.5;
}""" % length
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", col)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level.add_child(mi)
	var y := -dir.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.98 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	mi.global_transform = Transform3D(Basis(x, y, z), pos + dir.normalized() * length * 0.5)
	return mi


func _cone_power(mi: MeshInstance3D, v: float) -> void:
	(mi.material_override as ShaderMaterial).set_shader_parameter("power", v)


# ================================================================== ФОНАРИК: проводники

func _build_flashlight() -> void:
	steps = [{"name": "Проводник", "task": "Поставь в щель выключателя то, что проводит ток"},
		{"name": "Проверка", "task": "Нажми кнопку фонарика"}]
	lines["intro"] = [
		"Ты внутри фонарика! Батарейки — слева, лампочка — в зеркальном отражателе впереди.",
		"Глюк вырвал пластинку из выключателя: между контактами [b]щель[/b], и ток не может пробежать по кругу.",
		"На подставках — медь, графит, пластик и стекло. Что из этого [b]проводит ток[/b]? Поставь и проверь кнопкой.",
	]
	lines["hint"] = ["Ток хорошо бежит по [b]металлам[/b]: в них много свободных электронов. Пластик и стекло — изоляторы."]
	lines["win"] = ["Медь — отличный проводник! Цепь замкнулась, и {dev} светит как прожектор. Выбирайся, {hero}!"]
	sig_cam = Vector3(16, 18, -6)
	sig_look = Vector3(0, 21, -38)
	level.part("reflector", Vector3(0, 0, -44))
	level.block(Vector3(0, 23, -42), Vector3(48, 46, 14))
	for z: float in [-22.0, 34.0]:
		level.part("dcell", Vector3(-48, 0, z), 90)
	level.block(Vector3(-48, 15, 6), Vector3(30, 30, 112))
	level.label("БАТАРЕЙКИ  1,5 В + 1,5 В", Vector3(-48, 34, 6), 60)
	level.part("switch_contacts", Vector3(0, 0, -4))
	socket_pos = Vector3(0, 1.72, -4)
	level.label("ЩЕЛЬ", Vector3(0, 8, -4), 64, Color(1.0, 0.55, 0.45))
	level.wire(PackedVector3Array([Vector3(-48, 15, -51), Vector3(-40, 1.2, -54), Vector3(-20, 0.8, -40), Vector3(-10, 0.8, -8), Vector3(-7.4, 2.4, -4)]), 0.8)
	level.wire(PackedVector3Array([Vector3(7.4, 2.4, -4), Vector3(14, 0.8, -12), Vector3(14, 0.8, -34), Vector3(6, 4, -47), Vector3(2.5, 20, -47)]), 0.8)
	level.wire(PackedVector3Array([Vector3(-2.5, 20, -47), Vector3(-8, 1.2, -52), Vector3(-28, 0.8, -58), Vector3(-30, 0.8, 0), Vector3(-30, 0.8, 58), Vector3(-36, 6, 62)]), 0.8, Color(0.05, 0.05, 0.06))
	_button("button", Vector3(16, 0, 10), "КНОПКА")
	var keys := ["copper", "graphite", "plastic", "glass"]
	var names := ["МЕДЬ", "ГРАФИТ", "ПЛАСТИК", "СТЕКЛО"]
	for i in 4:
		_option(keys[i], keys[i], Vector3(-19.5 + i * 13.0, 0, 26), names[i], 0.0, true, 1.0, 6.5)
	# свет лампочки: тёплая точка + луч вперёд
	fx["bulb"] = level.omni(Vector3(0, 22.6, -31), Color(1.0, 0.82, 0.55), 0.0, 60.0, true)
	fx["beam"] = level.spot(Vector3(0, 22.6, -32), Vector3(0, -0.05, 1), Color(1.0, 0.88, 0.7), 0.0, 160.0, 26.0)
	fx["cone"] = _light_cone(Vector3(0, 22.6, -31), Vector3(0, -0.04, 1), 90.0, 20.0, 48.0, Color(1.0, 0.85, 0.6))
	fx["refl"] = level.get_node("reflector")


func _flash_set(k: float) -> void:
	(fx["bulb"] as OmniLight3D).light_energy = k * 4.0
	(fx["beam"] as SpotLight3D).light_energy = k * 14.0
	_cone_power(fx["cone"], k)
	level.set_core(fx["refl"], Color(1.0, 0.78, 0.45), k * 2.5)


func _test_flashlight() -> bool:
	await _show(Vector3(36, 16, 8), Vector3(-2, 13, -24), 0.8)
	match installed:
		"copper":
			var tw := create_tween()
			tw.tween_method(_flash_set, 0.0, 1.0, 0.5)
			Sfx.play("fix_beam", -8.0)
			_meter("свет 100 %", 0, "медь — проводник")
			await _wait(1.2)
			return true
		"graphite":
			var tw := create_tween()
			tw.tween_method(_flash_set, 0.0, 0.12, 0.6)
			Sfx.play("dim", -6.0)
			_meter("свет 12 %", -1, "графит — плохой проводник")
			await hud.say(["Светит еле-еле. [b]Графит[/b] проводит ток, но у него большое сопротивление.",
				"Нужен материал получше — металл."])
			_flash_set(0.0)
		"plastic", "glass":
			Sfx.play("dim", -8.0)
			_meter("0 %", -2, "изолятор: ток не идёт")
			var what := "Пластик" if installed == "plastic" else "Стекло"
			await hud.say(["Ничего. %s — [b]изолятор[/b]: свободных зарядов нет, и ток через него не идёт." % what,
				"Из таких материалов делают ручки инструментов и изоляторы на столбах — чтобы ток НЕ проходил."])
		_:
			_meter("0 %", -2, "цепь разорвана")
			await hud.say(["Щёлк — и тишина. Между контактами пусто: цепь разорвана. Поставь что-нибудь в щель."])
	return false


# ================================================================== НОЧНИК: батарейки последовательно

func _build_nightlight() -> void:
	steps = [{"name": "Найти", "task": "Найди батарейку, которую Глюк перевернул"},
		{"name": "Перевернуть", "task": "Поставь все батарейки плюсом к «+» держателя"},
		{"name": "Проверка", "task": "Включи ночник кнопкой у входа"}]
	lines["intro"] = [
		"Это ночник-проектор! Три батарейки по [b]1,5 вольта[/b] стоят друг за другом — [b]последовательно[/b].",
		"Тогда напряжения складываются: 1,5 + 1,5 + 1,5 = 4,5 В — как раз для светодиода под куполом.",
		"Но Глюк перевернул одну батарейку. Подойди к торцу держателя и переверни её: «+» батарейки — к «+» на держателе.",
	]
	lines["hint"] = ["Над каждой батарейкой — её вклад: [b]+1,5 В[/b] или [b]−1,5 В[/b]. Перевёрнутая не прибавляет, а отнимает."]
	lines["win"] = ["4,5 вольта — и звёзды снова на потолке! Последовательно напряжения складываются. Выбирайся, {hero}!"]
	sig_cam = Vector3(22, 34, 22)
	sig_look = Vector3(0, 12, -30)
	fx["led"] = level.part("led_big", Vector3(0, 0, -36))
	fx["dome"] = level.part("dome", Vector3(0, 0, -36))
	level.cylinder_block(Vector3(0, 16, -36), 26.0, 32.0)
	level.part("holder3", Vector3(0, 0, 8))
	level.block(Vector3(0, 8, 8), Vector3(60, 16, 54))
	st["bats"] = []
	st["flips"] = 0
	var wrong := randi() % 3
	for k in 3:
		var z := 8.0 - 16.33 + k * 16.33
		var plus_x := 1 if k % 2 == 0 else -1
		var good_yaw := 0.0 if plus_x > 0 else 180.0
		var yaw := good_yaw + (180.0 if k == wrong else 0.0)
		var b := level.part("aa", Vector3(0, 2.0, z), yaw)
		var lbl := level.label("", Vector3(0, 21, z), 54)
		st["bats"].append({"node": b, "good": good_yaw, "yaw": yaw, "label": lbl, "z": z})
		_act(Vector3(34, 0, z), 6.0, "Перевернуть батарейку %d" % (k + 1), _flip.bind(k))
	st["sum_label"] = level.label("", Vector3(0, 40, -36), 70)
	_bat_labels()
	level.wire(PackedVector3Array([Vector3(-29, 4, -8), Vector3(-24, 0.8, -18), Vector3(-6, 0.8, -28), Vector3(-1.6, 1.2, -36)]), 0.7, Color(0.05, 0.05, 0.06))
	level.wire(PackedVector3Array([Vector3(29, 4, 24), Vector3(32, 0.8, 10), Vector3(26, 0.8, -20), Vector3(6, 0.8, -32), Vector3(1.6, 1.2, -36)]), 0.7)
	_button("button", Vector3(24, 0, 42), "ВКЛ")
	fx["led_light"] = level.omni(Vector3(0, 14, -36), Color(0.7, 0.75, 1.0), 0.0, 40.0)
	# звёздное небо проектора: мерцающие звёздочки на потолке и стенах (видны после починки)
	fx["star_field"] = level.star_field(170)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.6, 0.65, 1.0)
	glow.light_energy = 0.0
	glow.omni_range = 120.0
	glow.omni_attenuation = 0.8
	level.add_child(glow)
	glow.position = Vector3(0, 34, -36)
	fx["stars"] = glow
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.85, 0.8, 1.0, 0.55)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.roughness = 0.15
	dm.emission_enabled = true
	dm.emission = Color(0.55, 0.5, 1.0)
	dm.emission_energy_multiplier = 0.0
	level.tint_part(fx["dome"], "dk_dome", dm)
	fx["dome_mat"] = dm


func _wrong_batteries() -> int:
	var n := 0
	for b in st.get("bats", []):
		if not is_equal_approx(fposmod(b["yaw"] - b["good"], 360.0), 0.0):
			n += 1
	return n


func _volts() -> float:
	return 1.5 * (3 - 2 * _wrong_batteries())


func _bat_labels() -> void:
	for b in st["bats"]:
		var ok := is_equal_approx(fposmod(b["yaw"] - b["good"], 360.0), 0.0)
		var l := b["label"] as Label3D
		l.text = "+1,5 В" if ok else "−1,5 В"
		l.modulate = Color(0.55, 1.0, 0.6) if ok else Color(1.0, 0.45, 0.4)
	var v := _volts()
	(st["sum_label"] as Label3D).text = "Σ = %s В" % _num(v)


func _num(v: float) -> String:
	var s := ("%.1f" % v).replace(".", ",").replace(",0", "")
	return s.replace("-", "−")


func _flip(k: int) -> void:
	if busy:
		return
	busy = true
	hero.velocity = Vector3.ZERO
	var b: Dictionary = st["bats"][k]
	_face(Vector3(28, 0, b["z"]))
	var node := b["node"] as Node3D
	Sfx.play("pickup", -6.0, 0.05)
	var beam := _beam_new(0.9)
	var y0: float = b["yaw"]
	b["yaw"] = fposmod(y0 + 180.0, 360.0)
	var p0 := node.position
	var tw := create_tween()
	tw.tween_method(func(t: float):
		node.position = p0 + Vector3(0, sin(t * PI) * 12.0, 0)
		node.rotation.y = deg_to_rad(y0 + 180.0 * t * t * (3.0 - 2.0 * t))
		_beam_set(beam, node.global_position + Vector3(0, 7, 0)), 0.0, 1.0, 0.9)
	await tw.finished
	node.position = p0
	beam.queue_free()
	Sfx.play("fix_battery", -4.0, 0.025)
	Fx.sparks(level, node.global_position + Vector3(0, 8, 0), 12, 5.0, Color(0.6, 0.85, 1.0))
	st["flips"] += 1
	_bat_labels()
	_update_step()
	busy = false


func _test_nightlight() -> bool:
	await _show(Vector3(18, 26, 6), Vector3(0, 14, -32), 0.8)
	var v := _volts()
	if v > 4.0:
		Sfx.play("fix_dome", -6.0)
		var tw := create_tween()
		tw.tween_method(func(k: float):
			level.set_core(fx["led"], Color(0.7, 0.75, 1.0), k * 2.0)
			(fx["led_light"] as OmniLight3D).light_energy = k * 2.5
			(fx["stars"] as OmniLight3D).light_energy = k * 1.6
			((fx["star_field"] as MultiMeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("power", k)
			level.key_light.light_energy = lerpf(2.3, 0.35, k)
			level.fill_light.light_energy = lerpf(0.42, 0.15, k)
			(fx["dome_mat"] as StandardMaterial3D).emission_energy_multiplier = k * 0.8, 0.0, 1.0, 1.0)
		st["dome_spin"] = true
		_meter("4,5 В", 0, "1,5 + 1,5 + 1,5 = 4,5 В")
		await _show(Vector3(-34, 22, 40), Vector3(6, 48, -40), 2.2)
		return true
	Sfx.play("dim", -6.0)
	var parts := []
	for b in st["bats"]:
		parts.append("1,5" if is_equal_approx(fposmod(b["yaw"] - b["good"], 360.0), 0.0) else "(−1,5)")
	var formula := "%s = %s В" % [" + ".join(parts), _num(v)]
	_meter("%s В" % _num(v), -1 if v > 0.0 else -2, formula)
	if v > 0.0:
		await hud.say(["Не горит: всего [b]%s В[/b]. Перевёрнутая батарейка не прибавляет, а [b]отнимает[/b] полтора вольта." % _num(v),
			"Найди батарейку с «−1,5 В» и переверни её."])
	else:
		await hud.say(["[b]%s В[/b] — напряжение «задом наперёд». Светодиод пропускает ток только в одну сторону." % _num(v),
			"Перевёрнутых батареек больше, чем правильных. Проверь каждую: «+» к «+»."])
	return false


# ================================================================== ЛАМПА: предохранитель, I = P / U

func _build_lamp() -> void:
	steps = [{"name": "Вынуть", "task": "Вынь сгоревший предохранитель из держателя"},
		{"name": "Подобрать", "task": "Поставь предохранитель на нужный ток"},
		{"name": "Проверка", "task": "Включи лампу выключателем"}]
	lines["intro"] = [
		"Это основание настольной лампы. Трансформатор даёт [b]12 вольт[/b], светодиод потребляет [b]24 ватта[/b].",
		"Глюк устроил замыкание, и [b]предохранитель[/b] сгорел — он для того и нужен: сгореть первым и спасти провода.",
		"Вынь сгоревший и подбери новый. Ток лампы: [b]I = P / U[/b]. Предохранитель должен быть чуть больше этого тока.",
	]
	lines["hint"] = ["I = P / U = 24 Вт / 12 В = [b]2 А[/b]. Нужен предохранитель чуть больше 2 А, но не намного."]
	lines["removed"] = ["Готово. Теперь подбери новый: 1, 3 или 15 ампер?"]
	lines["win"] = ["3 ампера — в самый раз: 2 А лампы он держит, а при замыкании сгорит и спасёт провода. Выбирайся, {hero}!"]
	sig_cam = Vector3(20, 26, 16)
	sig_look = Vector3(12, 12, -28)
	level.part("transformer", Vector3(-34, 0, -34))
	level.block(Vector3(-34, 13.5, -34), Vector3(36, 27, 30))
	level.label("ТРАНСФОРМАТОР  12 В", Vector3(-34, 34, -34), 56)
	fx["led"] = level.part("led_big", Vector3(30, 0, -38), 0.0, 2.2)
	level.cylinder_block(Vector3(30, 17, -38), 13.5, 34.0)
	level.label("СВЕТОДИОД  24 Вт", Vector3(30, 42, -38), 56)
	level.part("fuse_holder", Vector3(0, 0, -8))
	level.block(Vector3(0, 3.75, -8), Vector3(16, 7.5, 8))
	socket_pos = Vector3(0, 2.0, -8)
	installed = "burnt"
	installed_node = level.part("fuse_burnt", socket_pos)
	level.label("ПРЕДОХРАНИТЕЛЬ", Vector3(0, 24, -8), 56, Color(1.0, 0.6, 0.45))
	_act(socket_pos, 8.0, "Вынуть сгоревший предохранитель", _remove, func(): return installed == "burnt")
	level.part("bin", bin_pos)
	level.cylinder_block(bin_pos + Vector3(0, 3.5, 0), 5.3, 7.0)
	level.wire(PackedVector3Array([Vector3(-34, 2, -18), Vector3(-26, 0.8, -10), Vector3(-22, 0.8, -5)]), 0.8)
	level.wire(PackedVector3Array([Vector3(22, 0.8, -5), Vector3(28, 0.8, 0), Vector3(32, 3, 5)]), 0.8)
	level.wire(PackedVector3Array([Vector3(36, 3, 5), Vector3(40, 0.8, -4), Vector3(36, 0.8, -22), Vector3(31, 3, -30)]), 0.8)
	level.label("ЛАМПА: 12 В · 24 Вт", Vector3(0, 46, -62), 90, Color(1.0, 0.85, 0.5), 0.09, false)
	_button("rocker", Vector3(34, 0, 8), "ВЫКЛЮЧАТЕЛЬ")
	var keys := ["fuse_1", "fuse_3", "fuse_15"]
	var names := ["1 А", "3 А", "15 А"]
	for i in 3:
		_option(keys[i], keys[i], Vector3(-24.0 + i * 24.0, 0, 30), names[i], 0.0, true, 1.0, 22.0)
	fx["lamp_light"] = level.omni(Vector3(30, 30, -30), Color(1.0, 0.86, 0.62), 0.0, 120.0, true)


func _lamp_on(k: float) -> void:
	level.set_core(fx["led"], Color(1.0, 0.85, 0.6), k * 2.4)
	(fx["lamp_light"] as OmniLight3D).light_energy = k * 7.0


func _test_lamp() -> bool:
	await _show(Vector3(18, 20, 14), Vector3(10, 10, -22), 0.8)
	match installed:
		"burnt":
			_meter("0 А", -2, "предохранитель сгорел")
			await hud.say(["Тишина: внутри сгоревшего предохранителя проволочка порвана. Вынь его."])
		"":
			_meter("0 А", -2, "цепь разорвана")
			await hud.say(["В держателе пусто — цепь разорвана. Поставь предохранитель."])
		"fuse_1":
			await _show(Vector3(20, 20, 18), Vector3(0, 8, -8), 0.6)
			Sfx.play("burn", -3.0)
			Fx.flash(level, socket_pos + Vector3(0, 12, 0), Color(1.0, 0.7, 0.4), 6.0, 30.0, 0.4)
			Fx.sparks(level, socket_pos + Vector3(0, 12, 0), 40, 9.0)
			var sm := Fx.smoke(level, socket_pos + Vector3(0, 14, 0))
			get_tree().create_timer(2.5, false).timeout.connect(func(): sm.emitting = false)
			_meter("2 А", 1, "I = 24 Вт / 12 В = 2 А > 1 А")
			# предохранитель на 1 А сгорел: на его место — сгоревший, на полке — новый такой же
			var o: Dictionary = opts["fuse_1"]
			installed_node.queue_free()
			installed_node = level.part("fuse_burnt", socket_pos)
			installed = "burnt"
			var fresh := level.part("fuse_1", (o["home"] as Transform3D).origin)
			fresh.scale = Vector3.ONE * 0.01
			create_tween().tween_property(fresh, "scale", Vector3.ONE, 0.4).set_delay(1.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			o["node"] = fresh
			o["taken"] = false
			(o["label"] as Label3D).modulate.a = 1.0
			await hud.say(["Пф-ф! Ток лампы [b]2 А[/b], а предохранитель рассчитан на [b]1 А[/b] — он сгорел сразу.",
				"Вынь его. Я положил на полку новый — но подумай, какой нужен на самом деле."])
		"fuse_15":
			create_tween().tween_method(_lamp_on, 0.0, 1.0, 0.4)
			Sfx.play("fix_lamp", -9.0)
			await _wait(1.0)
			hud.flash(Color(1.0, 0.2, 0.15, 0.5), 0.5)
			Sfx.play("fix_alarm", -6.0)
			create_tween().tween_method(_lamp_on, 1.0, 0.0, 0.3)
			_meter("2 А", 1, "Номинал 15 А в 7,5 раза выше тока лампы")
			await hud.say(["СТОП! Светит, но это [b]опасно[/b]. Номинал 15 А в 7,5 раза выше тока лампы.",
				"Если снова будет замыкание, провод раскалится и сгорит [b]раньше[/b] предохранителя. Поставь поменьше."])
		"fuse_3":
			create_tween().tween_method(_lamp_on, 0.0, 1.0, 0.8)
			Sfx.play("fix_lamp", -7.0)
			_meter("2 А", 0, "I = P / U = 24 / 12 = 2 А < 3 А")
			await _show(Vector3(-10, 30, 26), Vector3(20, 16, -34), 1.8)
			return true
	return false


# ================================================================== КОЛОНКА: последовательно и параллельно

func _build_speaker() -> void:
	steps = [{"name": "Перемычка", "task": "Вставь в клеммник перемычку, чтобы вышло 4 Ом"},
		{"name": "Проверка", "task": "Нажми PLAY"}]
	lines["intro"] = [
		"Внутри колонки! Слева и справа — два динамика по [b]8 Ом[/b]. Усилителю впереди нужно [b]4 Ом[/b].",
		"Глюк выдрал перемычку из клеммника, и динамики отключены. На подставках три перемычки.",
		"[b]Последовательно[/b] — сопротивления складываются. [b]Параллельно[/b] — общее меньше каждого. Что даст 4?",
	]
	lines["hint"] = ["Последовательно: 8 + 8 = 16 Ом. Параллельно: 8 · 8 / (8 + 8) = [b]4 Ом[/b]."]
	lines["win"] = ["Ровно 4 Ома — и колонка запела! Параллельно сопротивление вдвое меньше. Выбирайся, {hero}!"]
	sig_cam = Vector3(0, 34, 40)
	sig_look = Vector3(0, 22, -20)
	var cones: Array = []
	for s: float in [-1.0, 1.0]:
		var pos := Vector3(s * 50.0, 0, -18)
		var yaw := -90.0 * s
		level.part("speaker_frame", pos, yaw)
		var b := Basis(Vector3.UP, deg_to_rad(yaw))
		var cone := level.part("speaker_cone", pos + Vector3(0, 26, 0), yaw)
		cone.set_meta("base", cone.position)
		cone.set_meta("dir", b * Vector3(0, 0, 1))
		cones.append(cone)
		level.block(Vector3(s * 55.0, 26, -18), Vector3(14, 52, 52))
		level.label("8 Ом", Vector3(s * 44.0, 56, -18), 64)
	fx["cones"] = cones
	level.part("amp", Vector3(0, 0, -42))
	level.block(Vector3(0, 7, -42), Vector3(32, 14, 24))
	level.label("УСИЛИТЕЛЬ: нужно 4 Ом", Vector3(0, 22, -42), 58, Color(1.0, 0.85, 0.5))
	level.part("terminal", Vector3(0, 0, -6))
	level.block(Vector3(0, 3.5, -6), Vector3(18, 7, 8))
	socket_pos = Vector3(0, 6.0, -4.2)
	level.label("КЛЕММНИК", Vector3(0, 16, -6), 56, Color(1.0, 0.6, 0.45))
	for i in 4:
		var x := -6.75 + i * 4.5
		var s := -1.0 if i < 2 else 1.0
		var col := Color(0.6, 0.04, 0.03) if i % 2 == 0 else Color(0.05, 0.05, 0.06)
		level.wire(PackedVector3Array([Vector3(x, 3.0, -1.8), Vector3(x + s * 4, 0.8, 4), Vector3(s * 30, 0.8, 2 - i % 2 * 4.0), Vector3(s * 44, 0.8, -12 - i % 2 * 6.0), Vector3(s * 48, 22 - i % 2 * 6.0, -14 - i % 2 * 6.0)]), 0.7, col)
	level.wire(PackedVector3Array([Vector3(-3, 2, -30), Vector3(-3, 0.8, -18), Vector3(-3, 3, -10)]), 0.7)
	level.wire(PackedVector3Array([Vector3(3, 2, -30), Vector3(3, 0.8, -18), Vector3(3, 3, -10)]), 0.7, Color(0.05, 0.05, 0.06))
	_button("button", Vector3(18, 0, 14), "PLAY")
	var keys := ["jumper_series", "jumper_parallel", "jumper_short"]
	var names := ["ПОСЛЕДОВАТЕЛЬНО", "ПАРАЛЛЕЛЬНО", "НАПРЯМУЮ"]
	for i in 3:
		_option(keys[i], keys[i], Vector3(-25.0 + i * 25.0, 0, 30), names[i], 0.0, true, 1.0, 8.0)
	var party: Array = []
	for i in 4:
		var c: Color = [Color(1.0, 0.3, 0.5), Color(0.3, 0.6, 1.0), Color(1.0, 0.8, 0.2), Color(0.5, 1.0, 0.5)][i]
		party.append(level.omni(Vector3(-36 + i * 24, 46, -30 + (i % 2) * 30), c, 0.0, 70.0))
	fx["party"] = party
	fx["amp_led"] = level.omni(Vector3(10, 6, -36), Color(1.0, 0.15, 0.1), 0.0, 14.0)


func _test_speaker() -> bool:
	_music_i = 0
	_music_t = 0.0
	await _show(Vector3(0, 30, 30), Vector3(0, 20, -20), 0.9)
	match installed:
		"jumper_parallel":
			_music_on = true
			_music_vol = -7.0
			st["pump"] = 1.6
			st["party_k"] = 1.0
			_meter("4 Ом", 0, "1/R = 1/8 + 1/8 → R = 4 Ом")
			await _wait(1.0)
			await _show(Vector3(-30, 22, 20), Vector3(-44, 26, -18), 1.4)
			await _wait(0.8)
			return true
		"jumper_series":
			_music_on = true
			_music_vol = -30.0
			st["pump"] = 0.12
			st["party_k"] = 0.15
			_meter("16 Ом", -1, "8 + 8 = 16 Ом")
			await hud.say(["Еле слышно. Последовательно сопротивления [b]складываются[/b]: 8 + 8 = 16 Ом.",
				"Это вчетверо больше, чем нужно усилителю, — и мощности в колонках вчетверо меньше."])
			_music_on = false
			st["pump"] = 0.0
		"jumper_short":
			Sfx.play("fix_short", -5.0)
			Fx.sparks(level, Vector3(0, 8, -6), 40, 10.0)
			var sm := Fx.smoke(level, Vector3(0, 10, -40))
			get_tree().create_timer(3.0, false).timeout.connect(func(): sm.emitting = false)
			(fx["amp_led"] as OmniLight3D).light_energy = 3.0
			_meter("0 Ом", 1, "короткое замыкание")
			await hud.say(["Пш-ш! Перемычка соединила провода [b]напрямую[/b] — короткое замыкание, 0 Ом.",
				"Усилитель ушёл в защиту, чтобы не сгореть. Нужна другая перемычка."])
			(fx["amp_led"] as OmniLight3D).light_energy = 0.0
		_:
			_meter("—", -2, "динамики не подключены")
			await hud.say(["Тишина: динамики не подключены. Вставь перемычку в клеммник."])
	return false


# ================================================================== МАШИНКА: полярность и 6 вольт

func _build_rc() -> void:
	steps = [{"name": "Провода", "task": "Перепаяй провода мотора: красный — к «+»"},
		{"name": "Батарейки", "task": "Поставь блок батареек на 6 вольт"},
		{"name": "Газ", "task": "Жми «ГАЗ!» — проверим колесо"}]
	lines["intro"] = [
		"Мы в машинке! Колесо стоит на подставке — удобно проверять. Моторчику нужно [b]6 вольт[/b].",
		"Глюк сделал две гадости: [b]перепутал провода[/b] мотора и вытащил батарейки.",
		"Красный провод — это плюс. Перепаяй провода у мотора и поставь блок с правильным числом батареек по 1,5 В.",
	]
	lines["hint"] = ["6 В / 1,5 В = [b]4 батарейки[/b]. А провода: красный — к «+» мотора, чёрный — к «−»."]
	lines["win"] = ["Колесо крутится вперёд, ровно и мощно! Полярность и 6 вольт — то, что надо. Выбирайся, {hero}!"]
	st["wires_ok"] = false
	sig_cam = Vector3(40, 30, 12)
	sig_look = Vector3(2, 24, -30)
	# стенд: мотор крутит шестерню, шестерня — колесо на оси
	level.part("motor", Vector3(-6, 0, -30))
	level.block(Vector3(-20.5, 10.5, -30), Vector3(30, 21, 22))
	fx["gear"] = level.part("gear", Vector3(0.5, 29.6, -30))
	fx["wheel"] = level.part("tyre", Vector3(14, 29.6, -30))
	var steel := MaterialLibrary.get_material("steel")
	var axle := MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = 1.2
	am.bottom_radius = 1.2
	am.height = 34.0
	axle.mesh = am
	axle.material_override = steel
	level.add_child(axle)
	axle.transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(12.5, 29.6, -30))
	# пластина крепления мотора (вал проходит сквозь неё) и стойка за колесом
	for p: Array in [[Vector3(-3.5, 16.5, -30), Vector3(2.0, 33.0, 14.0)], [Vector3(28.5, 16.5, -30), Vector3(3.0, 33.0, 10.0)]]:
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[1]
		post.mesh = bm
		post.material_override = steel
		level.add_child(post)
		post.position = p[0]
	level.block(Vector3(12.75, 27.5, -30), Vector3(35, 55, 50))
	level.label("СТЕНД ДЛЯ ПРОВЕРКИ", Vector3(13, 60, -30), 56)
	level.label("+", Vector3(-38.5, 5.9, -24.5), 80, Color(1.0, 0.45, 0.4))
	level.label("−", Vector3(-38.5, 14.9, -24.5), 80, Color(0.7, 0.8, 1.0))
	level.part("amp", Vector3(-48, 0, 12), 90.0, 0.9)
	level.block(Vector3(-48, 6.3, 12), Vector3(22, 12.6, 29))
	level.label("ПРИЁМНИК", Vector3(-48, 20, 12), 56)
	_rc_wires()
	_act(Vector3(-42, 0, -12), 8.0, "Перепаять провода мотора местами", _swap_wires)
	# отсек для батареек
	var bay := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(34, 0.6, 22)
	bay.mesh = bb
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.05, 0.05, 0.06)
	bmat.roughness = 0.7
	bay.material_override = bmat
	level.add_child(bay)
	bay.position = Vector3(-18, 0.3, 28)
	socket_pos = Vector3(-18, 0.6, 28)
	socket_yaw = 0.0
	level.label("ОТСЕК БАТАРЕЕК", Vector3(-18, 14, 28), 56, Color(1.0, 0.6, 0.45))
	level.wire(PackedVector3Array([Vector3(-35, 1.5, 26), Vector3(-36, 0.8, 24), Vector3(-37.5, 2.5, 21)]), 0.8)
	_button("button", Vector3(14, 0, 12), "ГАЗ!")
	var keys := ["pack_2", "pack_4", "pack_6"]
	var names := ["2 × 1,5 В", "4 × 1,5 В", "6 × 1,5 В"]
	var zs := [-12.0, 10.0, 36.0]
	for i in 3:
		_option(keys[i], keys[i], Vector3(40, 0, zs[i]), names[i], 0.0, false, 0.5, 11.0)


func _rc_wires() -> void:
	for k in ["w_red", "w_black"]:
		if fx.has(k):
			(fx[k] as Node).queue_free()
	var plus := Vector3(-36.6, 5.9, -30)
	var minus := Vector3(-36.6, 14.9, -30)
	var red_to := plus if st["wires_ok"] else minus
	var black_to := minus if st["wires_ok"] else plus
	fx["w_red"] = level.wire(PackedVector3Array([Vector3(-44, 3, -2), Vector3(-43, 1.2, -12), Vector3(-41, red_to.y, -26), red_to + Vector3(-1, 0, 0)]), 0.75)
	fx["w_black"] = level.wire(PackedVector3Array([Vector3(-52, 3, -2), Vector3(-50, 1.2, -16), Vector3(-43, black_to.y + 1.5, -32), black_to + Vector3(-1, 0, 0)]), 0.75, Color(0.05, 0.05, 0.06))


func _swap_wires() -> void:
	if busy:
		return
	busy = true
	await _solder_at(Vector3(-37.5, 8, -30), 1.4)
	st["wires_ok"] = not st["wires_ok"]
	_rc_wires()
	Sfx.play("clink", -6.0)
	hud.say(["Перепаяно: теперь красный — к «+», чёрный — к «−»."] if st["wires_ok"] else
		["Опять наоборот: красный провод на «−». Перепаяй обратно."])
	_update_step()
	busy = false


func _test_rc() -> bool:
	await _show(Vector3(42, 44, 42), Vector3(0, 20, -30), 0.9)
	if installed == "":
		_meter("0 В", -2, "нет батареек")
		await hud.say(["Тишина — моторчику нечем крутиться. Поставь блок батареек в отсек."])
		return false
	var n := int(installed.substr(5))
	var volts := n * 1.5
	var dir := 1.0 if st["wires_ok"] else -1.0
	var speed := volts / 6.0
	st["spin"] = -dir * speed * 9.0
	_motor_on(true, 0.6 + speed * 0.5, -8.0 + speed * 3.0)
	await _wait(1.6)
	if not st["wires_ok"]:
		_meter("назад!", -2, "плюс и минус перепутаны")
		await hud.say(["Колесо крутится [b]назад[/b]! Если поменять плюс и минус, моторчик крутится в другую сторону.",
			"Перепаяй провода у мотора: красный — к «+»."])
	elif n == 2:
		_meter("3 В", -1, "2 × 1,5 = 3 В — мало")
		await hud.say(["Крутится вяло: 2 × 1,5 = [b]3 вольта[/b] вместо шести. Машинка еле ползёт."])
	elif n == 6:
		st["spin"] = -dir * 22.0
		_motor_on(true, 1.7, -2.0)
		await _wait(0.8)
		var sm := Fx.smoke(level, Vector3(-20, 22, -30))
		Sfx.play("burn", -6.0)
		_meter("9 В", 1, "6 × 1,5 = 9 В — перегрев!")
		await hud.say(["Ого, как разогнался! Но 6 × 1,5 = [b]9 вольт[/b] — в полтора раза больше нормы. Моторчик задымился!"])
		sm.emitting = false
		get_tree().create_timer(3.0, false).timeout.connect(sm.queue_free)
	else:
		_meter("6 В", 0, "4 × 1,5 = 6 В · вперёд!")
		await _wait(0.6)
		return true
	st["spin"] = 0.0
	_motor_on(false)
	return false


# ================================================================== ПРИСТАВКА: делитель напряжения

func _build_console() -> void:
	steps = [{"name": "Выпаять", "task": "Выпаяй сгоревший резистор R1"},
		{"name": "Подобрать", "task": "Подбери R1, чтобы процессору досталось 5 В"},
		{"name": "Проверка", "task": "Нажми POWER"}]
	lines["intro"] = [
		"Внутри игровой приставки. Блок питания даёт [b]12 В[/b], а процессору нужно ровно [b]5 В[/b].",
		"Лишнее «отрезает» [b]делитель[/b] из двух резисторов: R1 сверху и R2 = 5 кОм снизу. Глюк сжёг R1.",
		"Формула на стене: [b]U = 12 · R2 / (R1 + R2)[/b]. Выпаяй сгоревший и подбери новый: 1, 7 или 12 кОм.",
	]
	lines["hint"] = ["Нужно 12 · 5 / (R1 + 5) = 5 → R1 + 5 = 12 → [b]R1 = 7 кОм[/b]."]
	lines["removed"] = ["Сгоревший — в лом. Теперь посчитай R1 по формуле на стене."]
	lines["win"] = ["12 · 5 / (7 + 5) = 5 вольт ровно! Приставка загрузилась. Выбирайся, {hero}!"]
	sig_cam = Vector3(22, 28, 6)
	sig_look = Vector3(0, 12, -30)
	level.part("cpu", Vector3(0, 0, -36))
	fx["fan"] = level.part("fan_blades", Vector3(0, 19.0, -36))
	level.block(Vector3(0, 11, -36), Vector3(28, 22, 28))
	level.label("ПРОЦЕССОР: нужно 5 В", Vector3(0, 32, -36), 58, Color(1.0, 0.85, 0.5))
	level.part("psu", Vector3(-42, 0, -34), 90.0)
	level.block(Vector3(-42, 7, -34), Vector3(18, 14, 24))
	level.label("12 В", Vector3(-42, 22, -34), 64)
	for i in 3:
		level.part("chip555", Vector3(36, 0, -46 + i * 12), 0.0, 1.5)
	level.label("ПАМЯТЬ", Vector3(36, 12, -34), 52)
	level.part("regulator", Vector3(-26, 0, -6))
	socket_pos = Vector3(-8, 0, 0)
	installed = "burnt"
	soldered = true
	installed_node = level.part("res_burnt", socket_pos)
	level.part("res_5k", Vector3(8, 0, 0))
	level.label("R1 = ?", Vector3(-8, 9, 0), 60, Color(1.0, 0.55, 0.45))
	level.label("R2 = 5 кОм", Vector3(8, 9, 0), 56)
	_act(socket_pos, 7.0, "Выпаять сгоревший R1", _remove, func(): return installed == "burnt")
	level.wire(PackedVector3Array([Vector3(-42, 3, -22), Vector3(-26, 0.8, -10), Vector3(-14, 0.8, -1), Vector3(-13.2, 0.6, 0)]), 0.6)
	level.wire(PackedVector3Array([Vector3(-2.8, 0.6, 0), Vector3(0, 0.8, -1), Vector3(2.8, 0.6, 0)]), 0.6, Color(0.95, 0.7, 0.1))
	level.wire(PackedVector3Array([Vector3(0, 0.8, -1), Vector3(0, 0.8, -14), Vector3(0, 2, -22)]), 0.6, Color(0.95, 0.7, 0.1))
	level.wire(PackedVector3Array([Vector3(13.2, 0.6, 0), Vector3(20, 0.8, 4), Vector3(28, 0.8, 4)]), 0.6, Color(0.05, 0.05, 0.06))
	level.label("0 В", Vector3(30, 4, 4), 64)
	level.label("U = 12 · R2 / (R1 + R2)", Vector3(0, 46, -62), 90, Color(0.6, 0.85, 1.0), 0.09, false)
	level.part("bin", bin_pos)
	level.cylinder_block(bin_pos + Vector3(0, 3.5, 0), 5.3, 7.0)
	_button("button", Vector3(18, 0, 12), "POWER")
	var keys := ["res_1k", "res_7k", "res_12k"]
	var names := ["1 кОм", "7 кОм", "12 кОм"]
	for i in 3:
		_option(keys[i], keys[i], Vector3(-16.0 + i * 16.0, 0, 30), names[i], 0.0, true, 1.0, 7.0)
	fx["cpu_led"] = level.omni(Vector3(0, 26, -26), Color(0.3, 1.0, 0.5), 0.0, 30.0)
	fx["holo"] = level.label("", Vector3(0, 40, -36), 90, Color(0.5, 0.95, 1.0))


func _test_console() -> bool:
	await _show(Vector3(20, 22, 0), Vector3(0, 12, -32), 0.9)
	if installed == "burnt" or installed == "":
		_meter("0 В", -2, "в R1 нет целого резистора")
		await hud.say(["Ничего: цепь разорвана — в R1 нет целого резистора."])
		return false
	var r1: float = {"res_1k": 1.0, "res_7k": 7.0, "res_12k": 12.0}[installed]
	var u := 12.0 * 5.0 / (r1 + 5.0)
	var formula := "U = 12 · 5 / (%s + 5) = %s В" % [_num(r1), _num(snappedf(u, 0.1))]
	if r1 < 5.0:
		Sfx.play("burn", -3.0)
		st["fan"] = 30.0
		Fx.flash(level, Vector3(0, 12, -36), Color(1.0, 0.6, 0.3), 5.0, 40.0, 0.4)
		Fx.sparks(level, Vector3(0, 8, -24), 40, 9.0)
		var sm := Fx.smoke(level, Vector3(0, 24, -36))
		_meter("10 В", 1, formula)
		await _wait(0.5)
		st["fan"] = 0.0
		await hud.say(["Ба-бах! Процессору досталось [b]10 вольт[/b] вместо пяти — он перегрелся.",
			"Ставлю новый процессор. А ты возьми R1 побольше: он должен «забирать» больше напряжения."])
		sm.emitting = false
		get_tree().create_timer(3.0, false).timeout.connect(sm.queue_free)
		return false
	if r1 > 8.0:
		Sfx.play("dim", -6.0)
		st["fan"] = 2.0
		(fx["cpu_led"] as OmniLight3D).light_color = Color(1.0, 0.6, 0.2)
		(fx["cpu_led"] as OmniLight3D).light_energy = 0.6
		_meter("3,5 В", -1, formula)
		await hud.say(["Вентилятор дёрнулся — и всё. Всего [b]3,5 вольта[/b]: процессору мало, он не запускается.",
			"R1 слишком большой — «съедает» лишнее. Нужен поменьше."])
		st["fan"] = 0.0
		(fx["cpu_led"] as OmniLight3D).light_energy = 0.0
		return false
	st["fan"] = 18.0
	(fx["cpu_led"] as OmniLight3D).light_color = Color(0.3, 1.0, 0.5)
	(fx["cpu_led"] as OmniLight3D).light_energy = 2.0
	Sfx.play("fix_fan", -10.0)
	_meter("5 В", 0, formula)
	var holo := fx["holo"] as Label3D
	var screens := ["КРОХИ OS", "КРОХИ OS  ▶", "ЗАГРУЗКА…", "ИГРАЕМ!"]
	var pitches := [0.5, 0.75, 0.84, 1.0]
	for i in screens.size():
		holo.text = screens[i]
		Sfx.play("fix_boot", -8.0, 0.0, pitches[i])
		await _wait(0.45)
	return true


# ================================================================== ГИРЛЯНДА: последовательная цепь

func _build_garland() -> void:
	steps = [{"name": "Прозвонить", "task": "Прозвони светодиоды тестером — найди сгоревший"},
		{"name": "Заменить", "task": "Поставь новый светодиод вместо сгоревшего"},
		{"name": "Проверка", "task": "Включи гирлянду"}]
	lines["intro"] = [
		"Это гирлянда: шесть светодиодов соединены [b]последовательно[/b] — друг за другом, одной цепочкой.",
		"В такой цепи у тока одна дорога. Сгорел один светодиод — разрыв, и гаснут [b]все[/b]. Глюк сжёг один из них.",
		"Подходи к каждому и [b]прозванивай[/b] (E). Нашёл сгоревший — выпаяй его (ещё раз E) и поставь новый с подставки.",
	]
	lines["hint"] = ["Блок даёт 12 В на 6 светодиодов: по [b]2 В[/b] на каждый. Нужен красный на 2 В."]
	lines["win"] = ["Цепочка замкнулась — гирлянда сияет! В последовательной цепи важна каждая деталь. Выбирайся, {hero}!"]
	sig_cam = Vector3(0, 26, 22)
	sig_look = Vector3(0, 6, -14)
	level.part("psu", Vector3(-50, 0, -14), 90.0)
	level.block(Vector3(-50, 7, -14), Vector3(18, 14, 24))
	level.label("12 В", Vector3(-50, 22, -14), 64)
	var dead := randi() % 6
	st["dead"] = dead
	st["probed"] = [0, 0, 0, 0, 0, 0]       # 0 — не проверен, 1 — исправен, 2 — обрыв
	st["leds"] = []
	st["marks"] = []
	for i in 6:
		var p := Vector3(-30.0 + i * 12.0, 0, -14)
		var n := level.part("led5_dead" if i == dead else "led5_red", p)
		st["leds"].append(n)
		st["marks"].append(level.label("", p + Vector3(0, 16, 0), 70))
		_act(p, 5.5, _led_text.bind(i), _led_act.bind(i), func(): return not (installed == "" and i == st["dead"]) and st["leds"][i] != null)
	var prev := Vector3(-41, 3, -14)
	for i in 6:
		var p := Vector3(-30.0 + i * 12.0, 0, -14)
		level.wire(PackedVector3Array([prev, (prev + p) * 0.5 + Vector3(0, 2.5, 0), p + Vector3(-1.3, 0.4, 0)]), 0.45)
		prev = p + Vector3(1.3, 0.4, 0)
	level.wire(PackedVector3Array([prev, Vector3(44, 1, -22), Vector3(30, 0.8, -40), Vector3(-40, 0.8, -40), Vector3(-50, 3, -24)]), 0.45, Color(0.05, 0.05, 0.06))
	installed = "burnt"
	socket_pos = Vector3(-30.0 + dead * 12.0, 0, -14)
	installed_node = st["leds"][dead]
	soldered = true
	level.part("bin", bin_pos)
	level.cylinder_block(bin_pos + Vector3(0, 3.5, 0), 5.3, 7.0)
	_button("button", Vector3(20, 0, 14), "ВКЛ")
	var keys := ["led5_red", "led5_blue", "wire_bridge"]
	var names := ["КРАСНЫЙ  2 В", "СИНИЙ  3,3 В", "ПЕРЕМЫЧКА"]
	for i in 3:
		_option(keys[i], keys[i], Vector3(-22.0 + i * 22.0, 0, 30), names[i], 0.0, true, 1.0, 14.0)
	fx["glow"] = []
	for i in 6:
		fx["glow"].append(level.omni(Vector3(-30.0 + i * 12.0, 10, -14), Color(1.0, 0.25, 0.2), 0.0, 22.0))


## Светящийся красный корпус светодиода (общий на все).
func _led_glow() -> StandardMaterial3D:
	if not fx.has("led_glow"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.35, 0.3, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.15
		m.emission_enabled = true
		m.emission = Color(1.0, 0.22, 0.16)
		m.emission_energy_multiplier = 3.5
		m.rim_enabled = true
		m.rim = 0.6
		fx["led_glow"] = m
	return fx["led_glow"]


func _led_text(i: int) -> String:
	if installed != "burnt" and i == st["dead"]:
		return "Перемычка на месте" if installed == "wire_bridge" else "Новый светодиод на месте"
	match int(st["probed"][i]):
		0:
			return "Прозвонить светодиод %d" % (i + 1)
	return "Выпаять светодиод %d" % (i + 1)


func _led_act(i: int) -> void:
	if busy:
		return
	if installed != "burnt" and i == st["dead"]:
		return
	if int(st["probed"][i]) == 0:
		busy = true
		hero.velocity = Vector3.ZERO
		var p := Vector3(-30.0 + i * 12.0, 0, -14)
		_face(p)
		var beam := _beam_new(0.35)
		_beam_set(beam, p + Vector3(0, 6, 0))
		await _wait(0.35)
		beam.queue_free()
		var bad: bool = i == st["dead"]
		st["probed"][i] = 2 if bad else 1
		var mk := st["marks"][i] as Label3D
		mk.text = "✗ обрыв" if bad else "✓"
		mk.modulate = Color(1.0, 0.4, 0.35) if bad else Color(0.5, 1.0, 0.6)
		# При обрыве нет сигнала прозвонки. Это верное наблюдение, а не ошибка игрока.
		if not bad:
			Sfx.play("fix_probe", -8.0)
		else:
			hud.say(["Вот он! Тестер молчит: внутри [b]обрыв[/b]. Выпаяй его — нажми E ещё раз."])
		busy = false
		return
	if i != st["dead"]:
		mistakes += 1
		Sfx.play("fail", -8.0)
		hud.say(["Стоп! Этот светодиод [b]исправен[/b] — тестер пищал. Выпаивать нужно сгоревший."])
		return
	_remove()


func _test_garland() -> bool:
	await _show(Vector3(6, 30, 30), Vector3(0, 6, -14), 0.9)
	match installed:
		"burnt":
			_meter("0 В", -2, "обрыв в цепочке")
			await hud.say(["Темно. В последовательной цепи у тока одна дорога: один обрыв — и гаснут все.",
				"Прозвони светодиоды и найди сгоревший."])
		"":
			_meter("0 В", -2, "пустое место — разрыв")
			await hud.say(["Пустое место — цепь разорвана. Поставь новый светодиод."])
		"led5_blue":
			Sfx.play("dim", -6.0)
			for l in fx["glow"]:
				(l as OmniLight3D).light_energy = 0.08
			_meter("нужно 13,3 В", -1, "5 × 2 + 3,3 = 13,3 В > 12 В")
			await hud.say(["Почти не горит. Синему светодиоду нужно [b]3,3 В[/b]: 5 × 2 + 3,3 = 13,3 В, а у нас только 12.",
				"В последовательной цепи напряжения складываются — нужен такой же, как остальные."])
			for l in fx["glow"]:
				(l as OmniLight3D).light_energy = 0.0
		"wire_bridge":
			for l in fx["glow"]:
				(l as OmniLight3D).light_energy = 5.0
			Sfx.play("fix_short", -5.0)
			await _wait(0.5)
			Sfx.play("burn", -4.0)
			Fx.flash(level, Vector3(0, 10, -14), Color(1.0, 0.4, 0.3), 6.0, 50.0, 0.4)
			for i in 6:
				if i != st["dead"]:
					Fx.sparks(level, Vector3(-30.0 + i * 12.0, 10, -14), 16, 7.0)
			for l in fx["glow"]:
				(l as OmniLight3D).light_energy = 0.0
			_meter("2,4 В", 1, "12 В / 5 = 2,4 В на каждый")
			await hud.say(["Ярко… и бах! Без одного светодиода 12 В делятся на пятерых: по [b]2,4 В[/b] — больше нормы.",
				"Я заменил сгоревшие, а ты поставь вместо перемычки настоящий светодиод на 2 В."])
		"led5_red":
			_meter("6 × 2 = 12 В", 0, "цепь замкнута")
			for i in 6:
				var l := fx["glow"][i] as OmniLight3D
				create_tween().tween_property(l, "light_energy", 2.2, 0.25).set_delay(i * 0.15)
				var n: Node3D = st["leds"][i] if i != st["dead"] else installed_node
				var k := i
				get_tree().create_timer(k * 0.15, false).timeout.connect(func():
					level.set_core(n, Color(1.0, 0.3, 0.25), 2.0)
					level.tint_part(n, "dk_led_red", _led_glow())
					Sfx.play("xylo_%d" % GARLAND_NOTES[k], -10.0, 0.0, DEVICE_TRANSPOSE))
			await _wait(1.6)
			return true
	return false


# ================================================================== БУДИЛЬНИК: T = R · C

func _build_clock() -> void:
	steps = [{"name": "Конденсатор", "task": "Подбери конденсатор, чтобы T = 1 секунда"},
		{"name": "Проверка", "task": "Нажми СТАРТ"}]
	lines["intro"] = [
		"Это будильник! Секунды отсчитывает таймер 555: он пищит каждый раз, когда заряжается [b]конденсатор[/b].",
		"Время зарядки: [b]T = R · C[/b]. Резистор R = 100 кОм. Глюк поставил не тот конденсатор, и часы сошли с ума.",
		"Подбери C, чтобы T было ровно [b]1 секунда[/b]. 1 мкФ — это 0,000 001 фарада.",
	]
	lines["hint"] = ["C = T / R = 1 / 100 000 = 0,000 01 Ф = [b]10 мкФ[/b]."]
	lines["win"] = ["Тик… тик… ровно раз в секунду! T = 100 000 · 0,000 01 = 1 с. Выбирайся, {hero}!"]
	sig_cam = Vector3(0, 24, 10)
	sig_look = Vector3(0, 18, -48)
	fx["lcd"] = level.part("lcd", Vector3(0, 0, -50))
	level.block(Vector3(0, 18, -50), Vector3(76, 36, 16))
	var digits := level.label("12:00", Vector3(0, 20, -47.0), 360, Color(0.08, 0.12, 0.1), 0.05, false)
	digits.outline_size = 0
	digits.font = UiKit.font(800)
	fx["digits"] = digits
	st["secs"] = 0
	level.part("chip555", Vector3(-12, 0, -8), 0.0, 1.4)
	level.label("ТАЙМЕР 555", Vector3(-12, 9, -8), 52)
	level.part("res_1k", Vector3(-12, 0, 6))
	level.label("R = 100 кОм", Vector3(-12, 7, 6), 52)
	level.part("crystal", Vector3(-34, 0, -30))
	fx["buzzer"] = level.part("buzzer", Vector3(30, 0, -28), 0.0, 1.6)
	level.label("ПИЩАЛКА", Vector3(30, 14, -28), 52)
	socket_pos = Vector3(8, 0, -6)
	st["start_key"] = "cap_1"
	level.label("C = ?", Vector3(8, 13, -6), 60, Color(1.0, 0.55, 0.45))
	level.wire(PackedVector3Array([Vector3(-12, 0.8, -1), Vector3(-12, 0.8, 2)]), 0.4)
	level.wire(PackedVector3Array([Vector3(-6, 1, -8), Vector3(2, 0.8, -8), Vector3(7, 1, -6)]), 0.45)
	level.wire(PackedVector3Array([Vector3(-18, 1, -8), Vector3(-20, 0.8, -30), Vector3(-10, 1, -44)]), 0.45, Color(0.05, 0.05, 0.06))
	level.wire(PackedVector3Array([Vector3(-6, 1, -10), Vector3(20, 0.8, -26), Vector3(25, 1, -28)]), 0.45)
	level.label("T = R · C", Vector3(0, 46, -62), 100, Color(0.6, 0.85, 1.0), 0.09, false)
	_button("button", Vector3(20, 0, 12), "СТАРТ")
	var keys := ["cap_1", "cap_10", "cap_100"]
	var names := ["1 мкФ", "10 мкФ", "100 мкФ"]
	for i in 3:
		_option(keys[i], keys[i], Vector3(-18.0 + i * 18.0, 0, 30), names[i], 0.0, true, 1.0, 16.0)
	# Глюк уже вставил 1 мкФ: часы несутся
	var o: Dictionary = opts["cap_1"]
	installed = "cap_1"
	installed_node = o["node"]
	installed_node.transform = _socket_xf("cap_1")
	o["taken"] = true
	(o["label"] as Label3D).modulate.a = 0.3
	soldered = true
	st["clock_rate"] = 10.0


func _clock_show() -> void:
	var s: int = st.get("secs", 0)
	var m := (s / 60) % 60
	var h := 12 + (s / 3600) % 12
	var colon := ":" if s % 2 == 0 else " "
	(fx["digits"] as Label3D).text = "%02d%s%02d" % [h, colon, m] if st.get("clock_rate", 0.0) < 5.0 else "%02d:%02d" % [m, s % 60]
	if fx.has("buzzer"):
		var b := fx["buzzer"] as Node3D
		b.scale = Vector3.ONE * 1.75
		create_tween().tween_property(b, "scale", Vector3.ONE * 1.6, 0.1)


func _test_clock() -> bool:
	await _show(Vector3(10, 22, 6), Vector3(0, 18, -46), 0.9)
	match installed:
		"cap_1":
			st["clock_rate"] = 10.0
			_meter("0,1 с", -1, "T = 100 000 · 0,000 001 = 0,1 с")
			await hud.say(["Секунды несутся: T = 100 000 · 0,000 001 = [b]0,1 с[/b]. Десять «секунд» за одну настоящую!",
				"Конденсатор маленький — заряжается слишком быстро. Нужен побольше."])
		"cap_100":
			st["clock_rate"] = 0.1
			_meter("10 с", 1, "T = 100 000 · 0,000 1 = 10 с")
			await hud.say(["Тик… (долгая тишина)… тик. T = 100 000 · 0,000 1 = [b]10 секунд[/b] на одну «секунду».",
				"Конденсатор большой — заряжается слишком долго. Нужен поменьше."])
		"cap_10":
			st["clock_rate"] = 1.0
			st["secs"] = 0
			_meter("1 с", 0, "T = 100 000 · 0,000 01 = 1 с")
			await _wait(3.2)
			return true
		_:
			st["clock_rate"] = 0.0
			_meter("—", -2, "нет конденсатора")
			await hud.say(["Без конденсатора генератор молчит. Поставь конденсатор в гнездо «C»."])
	return false


# ================================================================== проверка кадрами

func dev_choose(key: String) -> void:
	busy = false
	await _choose(key)


func dev_remove() -> void:
	busy = false
	await _remove()


func dev_test() -> void:
	busy = false
	await _press_test()


func dev_flip(k: int) -> void:
	busy = false
	await _flip(k)


func dev_led(i: int) -> void:
	busy = false
	await _led_act(i)


func dev_swap() -> void:
	busy = false
	await _swap_wires()



## Поставить всё правильно (для проверки финала).
func dev_solve() -> void:
	busy = false
	match id:
		"flashlight": await _choose("copper")
		"nightlight":
			for k in 3:
				var b: Dictionary = st["bats"][k]
				if not is_equal_approx(fposmod(b["yaw"] - b["good"], 360.0), 0.0):
					await _flip(k)
		"lamp":
			await _remove()
			await _choose("fuse_3")
		"speaker": await _choose("jumper_parallel")
		"rc":
			if not st["wires_ok"]:
				await _swap_wires()
			await _choose("pack_4")
		"console":
			await _remove()
			await _choose("res_7k")
		"garland":
			st["probed"][st["dead"]] = 2
			await _remove()
			await _choose("led5_red")
		"clock": await _choose("cap_10")
