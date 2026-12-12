class_name Episode1
extends Node
## Эпизод 1 «Пульт»: припаять оторванный провод питания, выпаять сгоревший резистор,
## подобрать новый по закону Ома и включить телевизор ИК-сигналом.
## Ток через светодиод: I = (U батареек − U светодиода) / R.

const V_BAT := 3.0
const V_LED := 1.2
const I_GOOD := 0.020
const I_MIN := 0.010
const I_MAX := 0.050

const RES := {
	"R10": {"ohms": 10.0, "label": "10 Ом", "bands": "коричневый · чёрный · чёрный"},
	"R100": {"ohms": 100.0, "label": "100 Ом", "bands": "коричневый · чёрный · коричневый"},
	"R1K": {"ohms": 1000.0, "label": "1000 Ом", "bands": "коричневый · чёрный · красный"},
}
const SLOT_ORDER := ["R10", "R100", "R1K"]

const LINES := {
	"intro": [
		"{hero}, приём! Слышишь меня? Малыш уснул на диване, а мультики так и не включились.",
		"Папа разобрал пульт, ничего не нашёл и ушёл спать. Значит, дело для нас, крох.",
		"Ты сейчас внутри пульта, на плате. Сначала питание: [b]красный провод[/b] от батареек оторвался. Он лежит впереди, чуть левее.",
	],
	"wire_take": ["Отлично! Теперь неси его к площадке [b]+3V[/b] — она прямо у батареек."],
	"wire_done": [
		"Есть контакт! Две батарейки по 1,5 вольта, вместе — [b]3 вольта[/b].",
		"Видишь, ток побежал по дорожке? Иди за ним вперёд, к светодиоду: резистор [b]R1[/b] весь почернел.",
	],
	"burnt_out": [
		"Вот он, виновник. Резистор ограничивает ток через светодиод. Без него ток слишком большой.",
		"Выброси его — клавиша [b]Q[/b].",
	],
	"after_throw": [
		"Запасные лежат в ящичке у батареек: [b]10, 100 и 1000 Ом[/b] — смотри на цветные полоски.",
		"Светодиоду нужно около [b]20 миллиампер[/b], и на нём самом теряется 1,2 вольта. Остальное должен взять резистор.",
		"Закон Ома: [b]I = U / R[/b]. Посчитай в тетради — или проверь на деле, ты же кроха-испытатель!",
	],
	"installed": ["Впаяно! Теперь прыгни на красную кнопку [b]POWER[/b] — она у края платы, перед светодиодом."],
	"no_wire": ["Тока нет: красный провод не припаян к площадке +3V."],
	"no_resistor": ["Цепь разорвана: в R1 нет резистора."],
	"burnt_still": ["Тишина. Сгоревший резистор внутри разорван — ток через него не идёт. Выпаяй его."],
	"burn": [
		"Ба-бах! Ток {I} мА — это в {k} раз больше нормы. Светодиод сгорел.",
		"Сопротивление слишком маленькое. Ставлю тебе новый светодиод — а ты выпаяй резистор и попробуй другой.",
	],
	"dim": [
		"Еле светится: всего {I} мА. Сигнал не долетает до телевизора.",
		"Сопротивление слишком большое. Попробуй резистор поменьше.",
	],
	"ok": ["Есть! {I} мА — то, что нужно. Смотри на телевизор!"],
	"finale": ["Мультики пошли. Малыш проснётся — а всё работает. Отличная работа, {hero}!"],
	"hint": ["Подсказка: R = (3 − 1,2) / 0,02 = 90 Ом. Ближе всего — [b]100 Ом[/b]."],
}

var main: Node
var hero: Hero
var anim: HeroAnimator
var rig: CameraRig
var level: Node3D
var hud: Hud

var parts_src: Node3D
var wire: WireRope
var power_key: Node3D
var led_light: OmniLight3D

var p_wire_free: Vector3
var p_wire_start: Vector3
var p_bat_plus: Vector3
var p_r1: Vector3
var p_r1_holes: Array[Vector3] = []
var p_power: Vector3
var p_led_die: Vector3
var p_led_tip: Vector3
var p_window: Vector3
var p_tv: Vector3
var slot_pos := {}
var slot_stand := {}

var stage := "intro"
var wire_state := "free"      # free / carried / soldered
var r1 := "burnt"             # burnt / empty / R10 / R100 / R1K
var r1_node: Node3D
var r1_joints: Array[Node3D] = []
var carried := ""
var carried_node: Node3D
var tray := {}
var busy := false
var attempts := 0
var burned := 0
var t_start := 0.0
var tv_on := false
var _first_install := true
var _leash_cd := 0.0
var _hint_cd := 0.0
var _flow_t := 0.0
var _tv_t := 0.0
var _beacon: Node3D
var _beacon_key := ""


func setup(m: Node) -> void:
	main = m
	hero = m.hero
	anim = hero.get_node("Animator")
	rig = m.rig
	level = m.level
	hud = m.hud
	var L: Dictionary = level.layout
	p_wire_free = _v(L["wire_red_free_end"])
	p_wire_start = _v(L["wire_red_start"])
	p_bat_plus = _v(L["pads"]["bat_plus"])
	p_r1 = _v(L["R1"]["center"])
	for h in L["R1"]["holes"]:
		p_r1_holes.append(_v(h))
	p_power = _v(L["power_pad"])
	p_led_die = _v(L["LED"]["die"])
	p_led_tip = _v(L["LED"]["tip"])
	p_window = _v(L["ir_window"])
	var room: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/room.json"))
	p_tv = _v(room["tv"])
	var slots: Array = L["tray"]["slots"]
	for i in 3:
		var s := _v(slots[i])
		slot_pos[SLOT_ORDER[i]] = s
		slot_stand[SLOT_ORDER[i]] = Vector3(s.x - 8.2, 0.0, s.z)

	parts_src = (load("res://assets/models/parts.glb") as PackedScene).instantiate()
	MaterialLibrary.apply(parts_src)
	parts_src.visible = false
	add_child(parts_src)

	wire = WireRope.new()
	wire.name = "RedWire"
	level.add_child(wire)
	wire.setup(p_wire_start, Vector3(0, -0.4, -1), p_wire_free, float(L["wire_red_length"]), float(L["wire_radius"]))

	r1_node = _part("RBurnt")
	r1_node.position = p_r1
	_add_r1_joints()
	for id in SLOT_ORDER:
		var n := _part(id)
		n.position = slot_pos[id] + Vector3(0, 1.0, 0)
		tray[id] = n
	_build_power_key()
	led_light = OmniLight3D.new()
	led_light.name = "LedLight"
	led_light.light_color = Color(1.0, 0.3, 0.55)
	led_light.light_energy = 0.0
	led_light.omni_range = 22.0
	led_light.omni_attenuation = 1.4
	led_light.shadow_enabled = true
	level.add_child(led_light)
	led_light.global_position = p_led_tip + Vector3(0, 0.6, -0.8)
	hero.landed.connect(_on_landed)
	hud.end_restart.connect(func():
		Game.skip_menu_once = true
		Sfx.stop_all()
		get_tree().reload_current_scene())
	t_start = Time.get_ticks_msec() / 1000.0
	if Dev.is_shooting():
		hud.fade_rect.color.a = 0.0
		stage = "wire"
		hud.set_task("Возьми оторванный красный провод — он впереди слева")
	else:
		stage = "menu"
		hero.input_enabled = false
		hud.fade_rect.color.a = 0.0


## Главное меню: камера медленно плывёт над платой, играет колыбельная.
## fly — плавно прилететь к виду меню (возврат с экрана выбора героя), а не прыгнуть.
func menu_idle(fly := false) -> void:
	Sfx.play_music("music_lullaby", -11.0, 3.0)
	if not fly:
		Sfx.play_ambience(-8.0, 3.0)
	var a := [Vector3(1.5, 3.6, 47.5), Vector3(-1.5, 2.2, 62.0)]
	var b := [Vector3(-0.5, 3.2, 50.0), Vector3(-2.0, 2.1, 62.0)]
	if fly:
		await rig.cutscene(a[0], a[1], 1.6)
	else:
		rig.cutscene(a[0], a[1], 0.0)
	while stage == "menu":
		await rig.cutscene(b[0], b[1], 16.0)
		if stage != "menu":
			break
		await rig.cutscene(a[0], a[1], 16.0)


func start() -> void:
	stage = "intro"
	_intro()


func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _part(name_: String) -> Node3D:
	var src := parts_src.get_node(name_) as Node3D
	var n := src.duplicate() as Node3D
	n.transform = Transform3D.IDENTITY
	level.add_child(n)
	return n


func _add_r1_joints() -> void:
	for h in p_r1_holes:
		var j := _part("SolderJoint")
		j.position = Vector3(h.x, 0.0, h.z)
		r1_joints.append(j)


func _clear_r1_joints() -> void:
	for j in r1_joints:
		j.queue_free()
	r1_joints.clear()


func _build_power_key() -> void:
	power_key = _part("PowerKey")
	power_key.position = Vector3(p_power.x, 0.0, p_power.z)
	var body := StaticBody3D.new()
	body.name = "PowerKeyBody"
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 3.0
	cyl.height = 1.45
	cs.shape = cyl
	cs.position = Vector3(0, 0.725, 0)
	body.add_child(cs)
	level.add_child(body)
	body.position = power_key.position


# ------------------------------------------------------------------ вступление

func _intro() -> void:
	busy = true
	hero.input_enabled = false
	hud.fade_rect.color.a = 1.0
	var behind := hero.global_position + Vector3(2.0, 4.5, 8.5)
	await get_tree().process_frame
	# крышка пульта закрыта: начинаем сразу внутри цеха, общий план из-под потолка
	rig.cutscene(Vector3(8, 18, 118), Vector3(0, 1, 20), 0.0)
	Sfx.play_music("music_lullaby", -11.0, 4.0)
	if not Sfx.ambience.playing:
		Sfx.play_ambience(-8.0, 3.0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.fade_to(0.0, 2.0)
	hud.show_title(2.4)
	await get_tree().create_timer(1.2).timeout
	await rig.cutscene(Vector3(-20, 16, 82), hero.global_position + Vector3(0, 1.5, 0), 3.2)
	await rig.cutscene(behind, hero.global_position + Vector3(0, 1.6, 0), 1.6)
	await rig.cutscene_release(0.8)
	hero.input_enabled = true
	busy = false
	stage = "wire"
	hud.set_task("Возьми оторванный красный провод — он впереди слева")
	await hud.say(LINES["intro"])


# ------------------------------------------------------------------ главный цикл

func _physics_process(delta: float) -> void:
	_leash_cd -= delta
	_hint_cd -= delta
	_update_carried()
	if wire_state == "carried":
		_wire_leash()
	_update_flow(delta)
	_update_tv(delta)
	_update_beacon()
	if busy or stage in ["menu", "intro", "done"]:
		hud.hide_prompt()
		return
	var act := _find_action()
	if act.is_empty():
		hud.hide_prompt()
	else:
		hud.show_prompt(act["key"], act["text"], act.get("pos"))
	if Input.is_action_just_pressed("interact") and not act.is_empty() and act["key"] == "E":
		(act["fn"] as Callable).call()
	elif Input.is_action_just_pressed("drop") and carried != "":
		_drop()
	if Input.is_action_just_pressed("hint") and _hint_cd <= 0.0:
		_hint_cd = 4.0
		_hint()


func _near(p: Vector3, r: float) -> bool:
	var h := hero.global_position
	return Vector2(h.x - p.x, h.z - p.z).length() < r and absf(h.y - p.y) < 3.5


func _find_action() -> Dictionary:
	if carried == "RBurnt":
		return {"key": "Q", "text": "Выбросить сгоревший резистор"}
	if wire_state == "free" and carried == "" and (_near(wire.end_point(), 4.2) or _near(wire.p[wire.segments - 3], 3.6)):
		return {"key": "E", "text": "Взять провод", "fn": _take_wire, "pos": wire.end_point()}
	if wire_state == "carried":
		if _near(p_bat_plus, 3.4):
			return {"key": "E", "text": "Припаять провод к площадке +3V", "fn": _solder_wire, "pos": p_bat_plus}
		return {}
	if wire_state == "soldered" and _near(p_r1, 4.2):
		if r1 == "burnt" and carried == "":
			return {"key": "E", "text": "Выпаять сгоревший резистор", "fn": _desolder, "pos": p_r1}
		if r1 == "empty" and RES.has(carried):
			return {"key": "E", "text": "Впаять %s в R1" % RES[carried]["label"], "fn": _install, "pos": p_r1}
		if RES.has(r1) and carried == "":
			return {"key": "E", "text": "Выпаять резистор %s" % RES[r1]["label"], "fn": _desolder, "pos": p_r1}
	if r1 != "burnt" and (carried == "" or RES.has(carried)):
		for id in SLOT_ORDER:
			if tray[id] != null and _near(slot_stand[id], 3.0):
				var info: Dictionary = RES[id]
				if carried == "":
					return {"key": "E", "text": "Взять %s  (%s)" % [info["label"], info["bands"]], "fn": _take_from_tray.bind(id), "pos": slot_pos[id]}
				return {"key": "E", "text": "Поменять на %s  (%s)" % [info["label"], info["bands"]], "fn": _take_from_tray.bind(id), "pos": slot_pos[id]}
	return {}


# ------------------------------------------------------------------ переноска

func _carry_xf() -> Transform3D:
	var vis := hero.get_node("Visual") as Node3D
	var b := vis.global_basis.orthonormalized()
	# резистор держим перед собой двумя руками, выводами вверх
	return Transform3D(b * Basis(Vector3.RIGHT, PI), anim.carry_point() + Vector3.UP * 1.6)


func _update_carried() -> void:
	if carried == "wire":
		var vis := hero.get_node("Visual") as Node3D
		wire.end_target = anim.hands_point()
	elif carried != "" and carried_node:
		carried_node.global_transform = carried_node.global_transform.interpolate_with(_carry_xf(), 0.6)


func _wire_leash() -> void:
	var a := Vector2(p_wire_start.x, p_wire_start.z)
	var h := Vector2(hero.global_position.x, hero.global_position.z)
	var d := h - a
	var max_d := wire.length - 3.5
	if d.length() > max_d:
		var dir := d.normalized()
		var np := a + dir * max_d
		hero.global_position = Vector3(np.x, hero.global_position.y, np.y)
		var v3 := Vector3(dir.x, 0, dir.y)
		var out := hero.velocity.dot(v3)
		if out > 0.0:
			hero.velocity -= v3 * out
		if _leash_cd <= 0.0:
			_leash_cd = 4.0
			hud.show_toast("Провод натянулся — дальше не дотянуть. Площадка +3V у батареек.")


func _take_wire() -> void:
	Sfx.play("pickup", -6.0, 0.05)
	carried = "wire"
	wire_state = "carried"
	hero.carried = wire
	hud.set_task("Отнеси провод к площадке +3V у батареек")
	if stage == "wire":
		stage = "wire_carry"
		hud.say(LINES["wire_take"])


func _drop() -> void:
	if carried == "wire":
		Sfx.play("throw", -14.0, 0.1)
		carried = ""
		wire_state = "free"
		wire.end_target = null
		hero.carried = null
		return
	if carried_node == null:
		return
	var node := carried_node
	var id := carried
	carried = ""
	carried_node = null
	hero.carried = null
	var f := hero.forward()
	var right := Vector3(f.z, 0, -f.x)
	var target := hero.global_position + f * 15.0 + right * randf_range(-3.0, 3.0)
	target.x = clampf(target.x, -18.5, 18.5)
	target.z = clampf(target.z, -72.0, 72.0)
	target.y = 1.4 if id == "RBurnt" else 0.0
	Sfx.play("throw", -6.0, 0.08)
	await _throw_arc(node, target, id == "RBurnt")
	if id == "RBurnt":
		_after_throw()
	else:
		# запасной резистор «возвращается» в ящик
		var tw := create_tween()
		tw.tween_property(node, "scale", Vector3.ONE * 0.01, 0.35).set_delay(0.6)
		await tw.finished
		node.scale = Vector3.ONE
		node.global_transform = Transform3D(Basis.IDENTITY, slot_pos[id] + Vector3(0, 1.0, 0))
		tray[id] = node
		hud.show_toast("%s вернулся в ящик" % RES[id]["label"])


func _throw_arc(node: Node3D, target: Vector3, lie_down: bool) -> void:
	var from := node.global_position
	var b0 := node.global_basis
	var b1 := Basis(Vector3.UP, randf() * TAU) * (Basis(Vector3.RIGHT, PI * 0.5) if lie_down else Basis.IDENTITY)
	var time := 0.75
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var p := from.lerp(target, t)
		p.y += sin(t * PI) * 9.0 * (1.0 - t * 0.3)
		node.global_transform = Transform3D(b0.slerp(b1, t).orthonormalized() * Basis(Vector3.RIGHT, t * TAU * 1.5 * (1.0 - t)), p), 0.0, 1.0, time)
	await tw.finished
	node.global_transform = Transform3D(b1, target)
	Fx.sparks(level, target, 10, 4.0, Color(0.9, 0.9, 1.0))
	Sfx.play("clink", -6.0, 0.06)
	var bounce := create_tween()
	bounce.tween_property(node, "position:y", target.y + 1.2, 0.12).set_ease(Tween.EASE_OUT)
	bounce.tween_property(node, "position:y", target.y, 0.16).set_ease(Tween.EASE_IN)
	await bounce.finished


# ------------------------------------------------------------------ пайка

func _face(p: Vector3) -> void:
	var d := p - hero.global_position
	var yaw := atan2(d.x, d.z)
	hero.facing_yaw = yaw
	(hero.get_node("Visual") as Node3D).rotation.y = yaw


func _solder_at(p: Vector3, time: float) -> void:
	busy = true
	hero.input_enabled = false
	hero.velocity = Vector3.ZERO
	hud.hide_prompt()
	_face(p)
	anim.soldering = true
	await get_tree().create_timer(0.45).timeout
	var smoke := Fx.smoke(level, p + Vector3(0, 0.5, 0))
	Sfx.play("solder", -4.0, 0.05)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.55, 0.2)
	glow.light_energy = 0.0
	glow.omni_range = 6.0
	level.add_child(glow)
	glow.global_position = p + Vector3(0, 0.8, 0)
	var steps := int(time / 0.25)
	for i in steps:
		glow.light_energy = randf_range(0.6, 1.6)
		if i % 2 == 0:
			Fx.sparks(level, p + Vector3(0, 0.4, 0), 8, 5.0)
		await get_tree().create_timer(0.25).timeout
	smoke.emitting = false
	glow.queue_free()
	get_tree().create_timer(3.0).timeout.connect(smoke.queue_free)
	anim.soldering = false
	await get_tree().create_timer(0.25).timeout
	hero.input_enabled = true
	busy = false


func _solder_wire() -> void:
	await _solder_at(p_bat_plus, 1.5)
	carried = ""
	hero.carried = null
	wire_state = "soldered"
	var to_pad := (p_bat_plus - p_wire_start)
	wire.end_target = p_bat_plus + Vector3(0, wire.radius * 0.9, 0) - Vector3(to_pad.x, 0, to_pad.z).normalized() * 0.6
	var j := _part("WireJoint")
	j.position = Vector3(p_bat_plus.x, 0.0, p_bat_plus.z)
	stage = "find_r1"
	_flow_t = 9.0
	hud.set_task("Иди по светящейся дорожке к резистору R1 у светодиода")
	hud.say(LINES["wire_done"])


func _desolder() -> void:
	var was := r1
	await _solder_at(p_r1, 1.6)
	_clear_r1_joints()
	var node := r1_node
	r1_node = null
	r1 = "empty"
	Fx.sparks(level, p_r1 + Vector3(0, 1.5, 0), 14, 6.0)
	Sfx.play("desolder", -4.0, 0.05)
	var tw := create_tween()
	var from := node.global_transform
	tw.tween_method(func(t: float):
		var to := _carry_xf()
		var xf := from.interpolate_with(to, t)
		xf.origin.y += sin(t * PI) * 4.0
		node.global_transform = xf, 0.0, 1.0, 0.5)
	await tw.finished
	carried = was if RES.has(was) else "RBurnt"
	carried_node = node
	hero.carried = node
	if was == "burnt":
		stage = "throw"
		hud.set_task("Выброси сгоревший резистор — клавиша Q")
		hud.say(LINES["burnt_out"])
	else:
		stage = "pick"
		hud.set_task("Поменяй резистор в ящичке у батареек — или выбрось (Q)")


func _after_throw() -> void:
	stage = "pick"
	hud.notebook_unlocked = true
	hud.set_task("Возьми запасной резистор в ящичке у батареек")
	hud.show_notebook(true)
	await hud.say(LINES["after_throw"])
	hud.show_notebook(false)
	hud.show_toast("Тетрадь с законом Ома — клавиша Tab")


func _take_from_tray(id: String) -> void:
	Sfx.play("pickup", -6.0, 0.05)
	var node: Node3D = tray[id]
	tray[id] = null
	if carried_node and RES.has(carried):
		# положить свой обратно
		var back := carried_node
		var back_id := carried
		var tw0 := create_tween()
		var f0 := back.global_transform
		var to0 := Transform3D(Basis.IDENTITY, slot_pos[back_id] + Vector3(0, 1.0, 0))
		tw0.tween_method(func(t: float):
			var xf := f0.interpolate_with(to0, t)
			xf.origin.y += sin(t * PI) * 3.0
			back.global_transform = xf, 0.0, 1.0, 0.45)
		tray[back_id] = back
	carried = id
	carried_node = node
	hero.carried = node
	var from := node.global_transform
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var xf := from.interpolate_with(_carry_xf(), t)
		xf.origin.y += sin(t * PI) * 3.0
		node.global_transform = xf, 0.0, 1.0, 0.45)
	if r1 == "empty":
		hud.set_task("Впаяй %s в место R1 у светодиода" % RES[id]["label"])
	if stage == "pick":
		stage = "install"


func _install() -> void:
	var node := carried_node
	var id := carried
	carried = ""
	carried_node = null
	hero.carried = null
	var from := node.global_transform
	var to := Transform3D(Basis.IDENTITY, p_r1)
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var xf := from.interpolate_with(to, t)
		xf.origin.y += sin(t * PI) * 3.0
		node.global_transform = xf, 0.0, 1.0, 0.5)
	await tw.finished
	r1_node = node
	r1 = id
	await _solder_at(p_r1, 1.6)
	_add_r1_joints()
	stage = "power"
	hud.set_task("Прыгни на красную кнопку POWER")
	if _first_install:
		_first_install = false
		hud.say(LINES["installed"])


# ------------------------------------------------------------------ кнопка POWER

func _on_landed(_impact: float) -> void:
	if busy or stage in ["menu", "intro", "done"]:
		return
	var h := hero.global_position
	if Vector2(h.x - p_power.x, h.z - p_power.z).length() < 3.1 and h.y > 1.0:
		_press_power()


func _press_power() -> void:
	busy = true
	level.screens_react(9, 1.6)   # молния
	Sfx.play("power_click", -2.0, 0.04)
	var tw := create_tween()
	tw.tween_property(power_key, "scale", Vector3(1.05, 0.72, 1.05), 0.08)
	tw.tween_property(power_key, "scale", Vector3.ONE, 0.25).set_delay(0.25)
	if wire_state != "soldered":
		await _fail_line("no_wire")
	elif r1 == "empty":
		await _fail_line("no_resistor")
	elif r1 == "burnt":
		await _fail_line("burnt_still")
	else:
		attempts += 1
		var R: float = RES[r1]["ohms"]
		var I := (V_BAT - V_LED) / R
		var formula := "I = (3 − 1,2) В / %s = %s мА" % [RES[r1]["label"], _ma(I)]
		if I > I_MAX:
			await _burn(I, formula)
		elif I < I_MIN:
			await _dim(I, formula)
		else:
			await _success(I, formula)
			return
	busy = false


func _fail_line(key: String) -> void:
	Sfx.play("fail", -8.0)
	hud.show_current("0 мА", 1)
	await hud.say(LINES[key])


func _ma(I: float) -> String:
	var ma := I * 1000.0
	if ma < 10.0:
		return ("%.1f" % ma).replace(".", ",")
	return str(int(round(ma)))


func _fmt(lines: Array, I: float) -> Array:
	var out := []
	for l in lines:
		out.append(str(l).replace("{I}", _ma(I)).replace("{k}", str(int(round(I / I_GOOD)))))
	return out


func _set_power(v: float, color := Color(1.0, 0.72, 0.25)) -> void:
	for key in ["trace_vbat", "trace_led"]:
		var m := MaterialLibrary.get_material(key) as ShaderMaterial
		m.set_shader_parameter("powered", v)
		m.set_shader_parameter("current_color", color)


func _update_flow(delta: float) -> void:
	if _flow_t > 0.0:
		_flow_t -= delta
		var m := MaterialLibrary.get_material("trace_vbat") as ShaderMaterial
		m.set_shader_parameter("powered", clampf(_flow_t / 2.0, 0.0, 1.0) * 0.9)
		m.set_shader_parameter("current_color", Color(1.0, 0.72, 0.25))


func _led(energy: float) -> void:
	var d := MaterialLibrary.get_material("led_die") as StandardMaterial3D
	d.emission_energy_multiplier = energy
	led_light.light_energy = energy * 0.16


func _led_cam() -> void:
	hero.input_enabled = false
	hero.velocity = Vector3.ZERO
	await rig.cutscene(p_led_die + Vector3(7.5, 5.0, 9.0), p_led_die + Vector3(0, -0.4, -1.0), 1.0, 11.0)


func _burn(I: float, formula: String) -> void:
	await _led_cam()
	_set_power(1.6, Color(1.0, 0.35, 0.15))
	hud.show_current("%s мА" % _ma(I), 1, formula)
	Sfx.play("dim", -10.0, 0.0, 2.2)
	var tw := create_tween()
	tw.tween_method(_led, 0.0, 70.0, 0.8).set_ease(Tween.EASE_IN)
	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.3, 0.5)
	fl.omni_range = 30.0
	level.add_child(fl)
	fl.global_position = p_led_die
	var tw2 := create_tween()
	tw2.tween_property(fl, "light_energy", 6.0, 0.8).set_ease(Tween.EASE_IN)
	await tw.finished
	fl.queue_free()
	_led(0.0)
	Fx.flash(level, p_led_die, Color(1.0, 0.9, 0.8), 14.0, 40.0, 0.6)
	level.flicker(1.3)
	level.screens_react(7, 5.0)   # «умер»
	hud.express("surprised", 2.5)
	anim.express("surprised", 1.2)
	Sfx.play("burn", 0.0)
	Fx.sparks(level, p_led_die, 60, 14.0)
	var smoke := Fx.smoke(level, p_led_die + Vector3(0, 1.0, 0), 34, 1.5)
	rig.shake(0.35, 0.5)
	var epoxy := MaterialLibrary.get_material("led_epoxy") as StandardMaterial3D
	var old_col := epoxy.albedo_color
	epoxy.albedo_color = Color(0.08, 0.06, 0.05, 0.85)
	_set_power(0.0)
	burned += 1
	get_tree().create_timer(2.5).timeout.connect(func(): smoke.emitting = false)
	await hud.say(_fmt(LINES["burn"], I))
	await hud.fade_to(1.0, 0.5)
	epoxy.albedo_color = old_col
	smoke.queue_free()
	rig.cutscene_release(0.0)
	await get_tree().create_timer(0.3).timeout
	await hud.fade_to(0.0, 0.6)
	hud.show_toast("Дед Ом поставил новый светодиод")
	hero.input_enabled = true
	stage = "replace"
	hud.set_task("Выпаяй резистор из R1 и поставь другой")


func _dim(I: float, formula: String) -> void:
	await _led_cam()
	level.screens_react(6, 5.0)   # грустная
	hud.express("sad", 3.0)
	anim.express("sad", 2.0)
	_set_power(0.25)
	hud.show_current("%s мА" % _ma(I), -1, formula)
	_led(0.35)
	Sfx.play("dim", -6.0)
	for i in 4:
		Fx.signal_ring(level, p_led_tip, Vector3(0, 0, -1), 6.0, 0.9, 0.25)
		Sfx.play("ir_pulse", -20.0, 0.03, 0.8)
		await get_tree().create_timer(0.45).timeout
	await hud.say(_fmt(LINES["dim"], I))
	_led(0.0)
	_set_power(0.0)
	await rig.cutscene_release(0.8)
	hero.input_enabled = true
	stage = "replace"
	hud.set_task("Выпаяй резистор из R1 и поставь поменьше")


func _success(I: float, formula: String) -> void:
	stage = "done"
	hud.set_task("")
	await _led_cam()
	level.screens_react(5, 9.0)   # влюблённая
	hud.express("laugh", 4.0)
	anim.express("laugh", 3.0)
	_set_power(1.0)
	hud.show_current("%s мА" % _ma(I), 0, formula)
	var pulsing := true
	var pulse := func():
		var k := 0
		while pulsing:
			_led(6.0 + 4.0 * sin(k * 1.7))
			Fx.signal_ring(level, p_led_tip, Vector3(0, 0, -1), 30.0, 1.1, 1.0)
			Sfx.play("ir_pulse", -16.0, 0.03)
			k += 1
			await get_tree().create_timer(0.22).timeout
		_led(0.0)
	pulse.call()
	await get_tree().create_timer(1.6).timeout
	# вид из-за пульта на телевизор: сигнал летит через комнату.
	# Телевизор в ~3 м (3000 мм) — дымка цеха его бы съела, поэтому на этот кадр туман убираем.
	var env: Environment = main.world_env.environment
	var fog0 := env.fog_density
	var vfog0 := env.volumetric_fog_density
	var ftw := create_tween()
	ftw.tween_property(env, "fog_density", 0.00006, 1.2)
	ftw.parallel().tween_property(env, "volumetric_fog_density", 0.0, 1.2)
	var cam_tv := Vector3(40, 46, -110)
	rig.cutscene(cam_tv, p_tv, 1.4, cam_tv.distance_to(p_tv))
	for i in 5:
		Fx.signal_ring(level, p_window, (p_tv - p_window).normalized(), p_window.distance_to(p_tv) * 0.95, 1.6, 1.0)
		Sfx.play("ir_pulse", -10.0, 0.02)
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(0.9).timeout
	_turn_tv_on()
	await get_tree().create_timer(1.2).timeout
	Sfx.play("success", -6.0)
	await hud.say(_fmt(LINES["ok"], I))
	await hud.say(LINES["finale"])
	pulsing = false
	_set_power(0.0)
	var btw := create_tween()
	btw.tween_property(env, "fog_density", fog0, 1.4)
	btw.parallel().tween_property(env, "volumetric_fog_density", vfog0, 1.4)
	await rig.cutscene(hero.global_position + Vector3(4.0, 3.2, 7.5), hero.global_position + Vector3(0, 1.6, 0), 1.6)
	hero.velocity.y = hero.jump_velocity
	hero.jumped.emit()
	await get_tree().create_timer(1.0).timeout
	var secs := int(Time.get_ticks_msec() / 1000.0 - t_start)
	var stats := {"time": "%d:%02d" % [secs / 60, secs % 60], "tries": attempts, "burned": burned}
	hud.set_task("")
	hud.show_end(stats)


func _turn_tv_on() -> void:
	tv_on = true
	Sfx.play("tv_on", -4.0)
	Sfx.set_music_volume(-26.0, 1.0)
	get_tree().create_timer(0.6).timeout.connect(func(): Sfx.play_tv("cartoon", -8.0))
	var tv := MaterialLibrary.get_material("tv_screen") as ShaderMaterial
	var tw := create_tween()
	tw.tween_method(func(v: float):
		tv.set_shader_parameter("on", v)
		tv.set_shader_parameter("standby", 1.0 - v), 0.0, 1.0, 0.5)
	var tvl: DirectionalLight3D = level.tv_light
	var tw2 := create_tween()
	tw2.tween_property(tvl, "light_energy", 0.85, 0.8)


func _update_tv(delta: float) -> void:
	if not tv_on:
		return
	_tv_t += delta
	var tvl: DirectionalLight3D = level.tv_light
	# мультик мигает цветами — свет телевизора на плате тоже
	var c := Color.from_hsv(fmod(0.55 + 0.08 * sin(_tv_t * 0.9) + 0.05 * sin(_tv_t * 2.3), 1.0), 0.45, 1.0)
	tvl.light_color = tvl.light_color.lerp(c, delta * 3.0)


# ------------------------------------------------------------------ маркер цели

## Куда сейчас идти: голограмма-куб над целью задания (пропадает в катсценах).
func _beacon_target() -> Dictionary:
	if busy or stage in ["menu", "intro", "done", "throw"]:
		return {}
	var r1_box := {"pos": Vector3(p_r1.x, 0, p_r1.z), "size": Vector3(13.5, 5.0, 6.0)}
	match stage:
		"wire":
			var e := wire.end_point()
			return {"key": "wire", "pos": Vector3(e.x, 0, e.z), "size": Vector3(4.5, 3.5, 4.5)}
		"wire_carry":
			return {"key": "pad", "pos": Vector3(p_bat_plus.x, 0, p_bat_plus.z), "size": Vector3(4.5, 3.5, 4.5)}
		"find_r1", "replace":
			r1_box["key"] = "r1"
			return r1_box
		"install":
			r1_box["key"] = "r1_install"
			return r1_box
		"pick":
			var tc := _v(level.layout["tray"]["center"])
			return {"key": "tray", "pos": tc, "size": Vector3(9.0, 5.0, 17.0)}
		"power":
			return {"key": "power", "pos": Vector3(p_power.x, 0, p_power.z), "size": Vector3(7.0, 4.5, 7.0)}
	return {}


func _update_beacon() -> void:
	if Dev.is_shooting() and not Dev.beacons:
		return
	var t := _beacon_target()
	var key: String = t.get("key", "")
	if key != _beacon_key:
		Fx.beacon_remove(_beacon)
		_beacon = null
		_beacon_key = key
		if key != "":
			_beacon = Fx.beacon(level, t["pos"], t["size"])
	elif _beacon and key == "wire":
		_beacon.global_position = _beacon.global_position.lerp(t["pos"], 0.2)


func _hint() -> void:
	match stage:
		"wire", "wire_carry":
			hud.show_toast("Красный провод лежит впереди слева. E — взять, отнести к площадке +3V у батареек, E — припаять")
		"find_r1", "throw":
			hud.show_toast("R1 — впереди, возле светодиода у края платы")
		_:
			hud.say(LINES["hint"])


# ------------------------------------------------------------------ отладка (съёмка кадров)

func dev_skip(to: String) -> void:
	if wire_state != "soldered":
		wire_state = "soldered"
		wire.end_target = p_bat_plus + Vector3(0, wire.radius * 0.9, 0)
		var j := _part("WireJoint")
		j.position = Vector3(p_bat_plus.x, 0.0, p_bat_plus.z)
	if to in ["carry", "pick", "installed", "success", "burn", "dim"] and r1 == "burnt":
		_clear_r1_joints()
		r1_node.queue_free()
		r1_node = null
		r1 = "empty"
	if to == "pick":
		stage = "pick"
	if to == "carry":
		_take_from_tray("R100")
		stage = "install"
	elif to in ["installed", "success", "burn", "dim"]:
		if RES.has(r1) and r1_node:
			r1_node.queue_free()
			r1_node = null
			_clear_r1_joints()
			r1 = "empty"
		var id: String = {"burn": "R10", "dim": "R1K"}.get(to, "R100")
		var node: Node3D = tray[id] if tray[id] != null else carried_node
		tray[id] = null
		if node == carried_node:
			carried = ""
			carried_node = null
			hero.carried = null
		node.global_transform = Transform3D(Basis.IDENTITY, p_r1)
		r1_node = node
		r1 = id
		_add_r1_joints()
		stage = "power"
	if to in ["success", "burn", "dim"]:
		_press_power()
