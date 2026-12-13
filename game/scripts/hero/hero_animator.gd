class_name HeroAnimator
extends Node
## Анимация Крохи через KrokhiRig. Штатные шарниры используются при --hero=Original.
## Обычные, «честные» движения: шаг с коленями и локтями, корпус пружинит, ноги не проваливаются
## (простая IK по закону косинусов), руки всегда снаружи корпуса и не пересекаются,
## груз несут перед собой двумя руками. Плюс дыхание, моргание, взгляд, мимика, хвост.
## Работает в _physics_process — интерполяция физики сглаживает всё при любом FPS.

@onready var hero: Hero = get_parent()

var _rig := KrokhiRig.new()
var model: Node3D
var body: Node3D
var head: Node3D
var eye_l: Node3D
var eye_r: Node3D
var brow_l: Node3D
var brow_r: Node3D
var mouth: Dictionary = {}
var arm_l: Node3D
var arm_r: Node3D
var fore_l: Node3D
var fore_r: Node3D
var hand_l: Node3D
var hand_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var shin_l: Node3D
var shin_r: Node3D
var tail: Node3D
var iron_hand: Node3D
var iron_holster: Node3D
var iron_tip: Node3D
var carry_anchor: Node3D

## Внешние флаги (их ставит геймплей).
var soldering := false
var _ride_k := 0.0
var _ride_kind := ""
## Точка, на которую смотрит Кроха (Vector3 в мире) или null.
var look_point: Variant = null

const THIGH := 0.28    # бедро: таз (0,72) -> колено (0,44)
const SHIN := 0.44     # голень с сапогом: колено -> подошва
const HEAD_C := Vector3(0, 1.7, 0)

var _rest := {}
var _t := 0.0
var _phase := 0.0
var _jump_arc := 0.0
var _boost_left := 0.0
var _landing := 0.0
const BOOST_TIME := 0.34
var _run := 0.0
var _air := 0.0
var _fall := 0.0
var _carry := 0.0
var _solder := 0.0
var _squash := 0.0
var _squash_v := 0.0
var _blink_in := 2.0
var _blink_t := -1.0
var _blink := 1.0
var _look := Vector2.ZERO
var _look_goal := Vector2.ZERO
var _look_in := 2.5
var _prev_yaw := 0.0
var _turn := 0.0
var _iron_heat := 0.0
var _expr := "smile"
var _expr_t := 0.0
var _brow := Vector3.ZERO      # (подъём, наклон «злости», —)
var _fill: DirectionalLight3D
var _squint := 0.0


func _ready() -> void:
	model = hero.get_node("Visual/Model")
	MaterialLibrary.apply(model)
	iron_hand = _n("IronHand")
	iron_holster = _n("IronHolster")
	iron_tip = _n("IronTip")
	if not _load_hero():
		_bind_original()
		_set_model_layers()
	_setup_lights()
	Game.hero_changed.connect(_load_hero)


## Сохраняем физическое тело, камеру и точки взаимодействия при смене героя.
func _load_hero() -> bool:
	var next := KrokhiRig.new()
	if not next.attach(model.get_parent()):
		return false
	next.equip(iron_hand, iron_holster, iron_tip)
	model.hide()
	model.name = "RetiredModel"
	model.queue_free()
	_rig = next
	model = next.model
	model.name = "Model"
	_set_model_layers()
	model.reset_physics_interpolation()
	return true


func _bind_original() -> void:
	body = _n("Body")
	head = _n("Head")
	eye_l = _n("EyeL")
	eye_r = _n("EyeR")
	brow_l = _n("BrowL")
	brow_r = _n("BrowR")
	for k in ["MouthSmile", "MouthLaugh", "MouthO"]:
		var m := _n(k)
		if m:
			mouth[k] = m
	arm_l = _n("ArmL")
	arm_r = _n("ArmR")
	fore_l = _n("ForearmL")
	fore_r = _n("ForearmR")
	hand_l = _n("HandL")
	hand_r = _n("HandR")
	leg_l = _n("LegL")
	leg_r = _n("LegR")
	shin_l = _n("ShinL")
	shin_r = _n("ShinR")
	tail = _n("Tail")
	carry_anchor = _n("CarryAnchor")
	for n in [body, head, eye_l, eye_r, brow_l, brow_r, arm_l, arm_r, fore_l, fore_r, hand_l, hand_r,
			leg_l, leg_r, shin_l, shin_r, tail]:
		if n:
			_rest[n] = n.transform


func _set_model_layers() -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		(mi as MeshInstance3D).layers = 1 | 2


func _setup_lights() -> void:
	# «свет персонажа», как в Hades/Ratchet: мягкий тёплый свет со стороны камеры,
	# только на героя (слой 2) — герой читается с любой стороны, даже против света
	_fill = DirectionalLight3D.new()
	_fill.name = "HeroFill"
	_fill.light_color = Color(1.0, 0.86, 0.74)
	_fill.light_energy = 0.55
	_fill.light_specular = 0.15
	_fill.light_volumetric_fog_energy = 0.0
	_fill.light_cull_mask = 2
	_fill.shadow_enabled = false
	_fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	hero.add_child.call_deferred(_fill)
	hero.jumped.connect(_on_jumped)
	hero.landed.connect(_on_landed)
	if iron_hand:
		iron_hand.visible = false
	_prev_yaw = hero.facing_yaw
	_show_mouth("MouthSmile")


func _n(n: String) -> Node3D:
	return model.find_child(n, true, false) as Node3D


## Центр переносимого груза (резистор держим перед собой двумя руками).
func carry_point() -> Vector3:
	if _rig.model:
		return _rig.carry_point()
	if carry_anchor:
		return carry_anchor.global_position
	return hero.global_position + Vector3.UP * hero.carry_anchor_height


## Точка между ладонями (туда кладём конец провода).
func hands_point() -> Vector3:
	if _rig.model:
		return _rig.hands_point()
	if hand_l and hand_r:
		var vis := hero.get_node("Visual") as Node3D
		return (hand_l.global_position + hand_r.global_position) * 0.5 + vis.global_basis.z * 0.12 + Vector3.DOWN * 0.08
	return carry_point()


func iron_tip_point() -> Vector3:
	return iron_tip.global_position if iron_tip else hero.global_position


## Мимика: smile / laugh / surprised / angry / sad на sec секунд, потом обратно.
func express(kind: String, sec := 1.5) -> void:
	_expr = kind
	_expr_t = sec


func _on_jumped() -> void:
	_squash_v += 5.0
	_landing = 0.0
	if hero.air_jumping:
		_boost_left = BOOST_TIME
		var sparks := Fx.sparks(hero, hero.global_position + Vector3.UP * 0.14,
				10, 4.2, Color(1.0, 0.73, 0.26))
		sparks.lifetime = 0.36
		(sparks.process_material as ParticleProcessMaterial).direction = Vector3.DOWN
	else:
		_jump_arc = 0.21
	if _expr_t <= 0.0:
		express("surprised", 0.3)


func _on_landed(impact: float) -> void:
	_boost_left = 0.0
	_landing = 1.0 if impact > 4.0 else 0.0
	_squash_v -= clampf(impact * 0.2, 0.6, 5.5)
	if impact > 26.0:
		express("surprised", 0.35)


func _physics_process(delta: float) -> void:
	_t += delta
	var seated := hero.riding or hero.driving
	var on_floor := hero.is_on_floor() or seated
	var k_fast := 1.0 - exp(-12.0 * delta)
	var k_mid := 1.0 - exp(-7.0 * delta)
	var spd := hero.get_real_velocity().slide(hero.get_floor_normal()).length() if on_floor and not seated else 0.0
	var run_goal := clampf(spd / hero.run_speed, 0.0, 1.0) if on_floor else _run * 0.85
	_run = lerpf(_run, run_goal, k_fast)
	_phase = hero.step_phase
	# В клипе Jump отрыв на 21%, вершина на 50%, касание на 82%.
	# Повторный толчок плавно возвращает позу к взлёту даже на спуске.
	var flying := hero.ride_pose == "fly"
	if seated:
		_boost_left = 0.0
		_landing = 0.0
		_jump_arc = 0.5
	elif on_floor:
		_jump_arc = 1.0 - _landing * 0.18
		_landing = move_toward(_landing, 0.0, delta / 0.16)
	else:
		var launch := hero.carry_jump_velocity if hero.carried else hero.jump_velocity
		if hero.air_jumping:
			launch *= hero.air_jump_ratio
		var v := hero.velocity.y
		var arc := 0.5 - 0.29 * clampf(v / launch, 0.0, 1.0) + 0.32 * clampf(-v / 14.0, 0.0, 1.0)
		_jump_arc = move_toward(_jump_arc, arc, delta * 4.2) if _air > 0.01 else arc
	var air_goal := 1.0 if flying or not on_floor else 0.0
	_air = lerpf(_air, air_goal, 1.0 - exp(-(9.0 if _landing > 0.0 else 17.0) * delta))
	_boost_left = maxf(0.0, _boost_left - delta) if hero.air_jumping else 0.0
	var boost := sin(PI * _boost_left / BOOST_TIME)
	if hero.ride_pose != "":
		_ride_kind = hero.ride_pose
	_ride_k = move_toward(_ride_k, 1.0 if hero.ride_pose != "" else 0.0, delta * 5.0)
	_fall = lerpf(_fall, 1.0 if (not on_floor and hero.velocity.y < -2.0) else 0.0, k_mid)
	_carry = lerpf(_carry, 1.0 if hero.carried else 0.0, k_mid)
	_solder = lerpf(_solder, 1.0 if soldering else 0.0, k_mid)
	# пружина сплющивания/вытягивания (прыжок, приземление)
	_squash_v += (-240.0 * _squash - 16.0 * _squash_v) * delta
	_squash = clampf(_squash + _squash_v * delta, -0.28, 0.28)
	# вираж: при повороте корпус чуть наклоняется
	var dyaw := wrapf(hero.facing_yaw - _prev_yaw, -PI, PI) / maxf(delta, 0.0001)
	_prev_yaw = hero.facing_yaw
	_turn = lerpf(_turn, clampf(-dyaw * 0.02, -0.16, 0.16) * _run, k_mid)
	_update_blink(delta)
	_update_look(delta)
	if _rig.model:
		_rig.motion(delta, hero, _jump_arc, _run, _air, _carry, _solder, _squash, _turn, _look, boost)
		_rig.board_lean = lerpf(_rig.board_lean, hero.board_lean, k_mid)
		_rig.ride(_ride_kind, _ride_k * _ride_k * (3.0 - 2.0 * _ride_k), _t)
	_update_face(delta)
	_update_iron(delta)
	if not _rig.model:
		_pose()


func _process(_delta: float) -> void:
	# свет персонажа светит из-за плеча камеры (выше и правее неё) — любой камеры, и катсценной тоже
	var cam := get_viewport().get_camera_3d()
	if cam and _fill and _fill.is_inside_tree():
		_fill.global_basis = cam.global_basis * Basis(Vector3.UP, 0.45) * Basis(Vector3.RIGHT, -0.5)


func _update_blink(delta: float) -> void:
	_blink_in -= delta
	if _blink_in <= 0.0 and _blink_t < 0.0:
		_blink_t = 0.0
		_blink_in = randf_range(2.2, 5.0)
		if randf() < 0.18:
			_blink_in = 0.25   # иногда двойное моргание
	_blink = 1.0
	if _blink_t >= 0.0:
		_blink_t += delta
		var u := _blink_t / 0.15
		_blink = 1.0 - sin(clampf(u, 0.0, 1.0) * PI) * 0.92
		if u >= 1.0:
			_blink_t = -1.0


func _update_look(delta: float) -> void:
	if look_point is Vector3 and (head or _rig.model):
		var vis := hero.get_node("Visual") as Node3D
		var d: Vector3 = vis.to_local(look_point) - HEAD_C
		_look_goal = Vector2(clampf(atan2(d.x, d.z), -0.6, 0.6),
			clampf(-atan2(d.y, Vector2(d.x, d.z).length()), -0.4, 0.4))
	else:
		_look_in -= delta
		if _look_in <= 0.0:
			_look_in = randf_range(1.5, 4.0)
			if _run > 0.3 or _carry > 0.5 or randf() < 0.35:
				_look_goal = Vector2.ZERO
			else:
				_look_goal = Vector2(randf_range(-0.45, 0.45), randf_range(-0.12, 0.1))
	_look = _look.lerp(_look_goal, 1.0 - exp(-5.0 * delta))


func _show_mouth(key: String) -> void:
	for k in mouth:
		(mouth[k] as Node3D).visible = k == key


func _update_face(delta: float) -> void:
	_expr_t -= delta
	var e := _expr
	if _expr_t <= 0.0:
		e = "effort" if _carry > 0.5 else ("focus" if _solder > 0.5 else "smile")
	# брови: (подъём, «злость» — внутренние концы вниз)
	if _rig.model:
		_rig.express(delta, e, _blink)
		return
	var brow_goal := Vector3.ZERO
	var squint := 0.0
	var m := "MouthSmile"
	match e:
		"laugh":
			brow_goal = Vector3(0.025, -0.1, 0)
			squint = 0.5
			m = "MouthLaugh"
		"surprised":
			brow_goal = Vector3(0.05, 0.12, 0)
			squint = -0.12
			m = "MouthO"
		"angry":
			brow_goal = Vector3(-0.02, 0.38, 0)
			m = "MouthLaugh"
		"sad":
			brow_goal = Vector3(0.02, -0.3, 0)
			m = "MouthO"
		"effort":
			brow_goal = Vector3(-0.012, 0.2, 0)
		"focus":
			brow_goal = Vector3(-0.015, 0.12, 0)
			squint = 0.15
	_brow = _brow.lerp(brow_goal, 1.0 - exp(-14.0 * delta))
	_squint = lerpf(_squint, squint, 1.0 - exp(-14.0 * delta))
	_show_mouth(m)
	var ey := clampf(_blink * (1.0 - _squint), 0.06, 1.2)
	for eye in [eye_l, eye_r]:
		_pose_node(eye, Vector3.ZERO, Vector3(0, _squint * 0.02, 0), Vector3(1.0, ey, 1.0))
	_pose_node(brow_l, Vector3(0, 0, _brow.y), Vector3(0, _brow.x, 0))
	_pose_node(brow_r, Vector3(0, 0, -_brow.y), Vector3(0, _brow.x, 0))


func _update_iron(delta: float) -> void:
	var show := _solder > 0.5
	if iron_hand:
		iron_hand.visible = show
	if iron_holster:
		iron_holster.visible = not show
	_iron_heat = move_toward(_iron_heat, 1.0 if soldering else 0.0, delta * (1.5 if soldering else 0.4))
	var mt := MaterialLibrary.get_material("iron_tip") as StandardMaterial3D
	if mt:
		mt.emission_energy_multiplier = _iron_heat * 3.5


func _pose_node(n: Node3D, rot: Vector3, off := Vector3.ZERO, scl := Vector3.ONE) -> void:
	if n == null:
		return
	var r: Transform3D = _rest[n]
	n.transform = Transform3D(r.basis * Basis.from_euler(rot) * Basis.from_scale(scl), r.origin + off)


## Нога, укороченная на drop (корпус присел): (наклон бедра вперёд, сгиб колена).
func _leg_ik(drop: float) -> Vector2:
	var L := clampf(THIGH + SHIN - drop, absf(SHIN - THIGH) + 0.02, THIGH + SHIN)
	var cb := clampf((L * L - THIGH * THIGH - SHIN * SHIN) / (2.0 * THIGH * SHIN), -1.0, 1.0)
	var beta := acos(cb)
	var alpha := asin(clampf(SHIN * sin(beta) / L, -1.0, 1.0))
	return Vector2(alpha, beta)


func _pose() -> void:
	var s := sin(_phase)
	var c := cos(_phase)
	var run := _run * (1.0 - _air)
	var idle := (1.0 - _run) * (1.0 - _air)
	var breathe := sin(_t * 2.2)
	var carry := _carry
	var sold := _solder
	var air := _air
	var fall := _fall * air

	# ---------------- корпус: подпрыгивает на шаге, наклон, присед (приземление, пайка)
	var bob := (absf(c) - 0.5) * 0.06 * run + breathe * 0.005 * idle
	var squash_drop := clampf(-_squash, 0.0, 0.28) * 0.55
	var crouch := 0.1 * sold + squash_drop + 0.03 * carry
	var drop := maxf(0.0, crouch - bob)
	var lean := 0.12 * run * (1.0 - carry) - 0.07 * carry + 0.2 * sold + 0.08 * air
	var twist := s * 0.08 * run * (1.0 - 0.6 * carry)
	var roll := c * 0.025 * run + c * 0.05 * run * carry + _turn + sin(_t * 0.8) * 0.012 * idle
	var stretch := clampf(_squash, 0.0, 0.28)
	var scl := Vector3(1.0 - stretch * 0.25 + squash_drop * 0.2, 1.0 + stretch * 0.4 + breathe * 0.01 * idle, 1.0 - stretch * 0.25)
	_pose_node(body, Vector3(lean, twist, roll), Vector3(0.0, maxf(bob, 0.0) - drop, 0.0), scl)

	# ---------------- ноги: шаг + колени; присед — по IK, ступни на полу
	var ik := _leg_ik(drop)
	var leg_amp := 0.55 * run * (1.0 - 0.25 * carry)
	var knee_amp := 0.95 * run
	var thl := -s * leg_amp - ik.x
	var thr := s * leg_amp - ik.x
	var knl := knee_amp * maxf(0.0, c) + 0.06 * run + ik.y
	var knr := knee_amp * maxf(0.0, -c) + 0.06 * run + ik.y
	# в воздухе: поднимаемся — одна нога поджата вперёд; падаем — обе вниз, чуть врозь
	thl = lerpf(thl, lerpf(-0.75, -0.3, fall), air)
	thr = lerpf(thr, lerpf(-0.08, 0.12, fall), air)
	knl = lerpf(knl, lerpf(1.1, 0.45, fall), air)
	knr = lerpf(knr, lerpf(0.5, 0.3, fall), air)
	var spread := 0.06 * air + 0.03 * carry
	_pose_node(leg_l, Vector3(thl, 0.0, spread), Vector3(0, -drop, 0))
	_pose_node(leg_r, Vector3(thr, 0.0, -spread), Vector3(0, -drop, 0))
	_pose_node(shin_l, Vector3(knl, 0.0, 0.0))
	_pose_node(shin_r, Vector3(knr, 0.0, 0.0))

	# ---------------- руки: мах против ног, локти согнуты; кисти всегда снаружи бёдер
	var arm_amp := 0.6 * run
	var out := 0.14 + 0.06 * run + breathe * 0.015 * idle
	var al := Vector3(s * arm_amp, 0.0, out)
	var ar := Vector3(-s * arm_amp, 0.0, -out)
	var fl := -(0.16 + 0.32 * run + 0.35 * run * maxf(0.0, -s))
	var fr := -(0.16 + 0.32 * run + 0.35 * run * maxf(0.0, s))
	# прыжок: руки в стороны и вверх (при падении — выше, «балансируют»)
	var up := lerpf(0.95, 1.3, fall)
	al = al.lerp(Vector3(-0.25, 0.0, up), air)
	ar = ar.lerp(Vector3(-0.25, 0.0, -up), air)
	fl = lerpf(fl, -0.35, air)
	fr = lerpf(fr, -0.35, air)
	# переноска: обе руки вперёд, ладони под грузом
	var hold := sin(_phase * 2.0) * 0.03 * run
	al = al.lerp(Vector3(-1.05 + hold, 0.0, 0.22), carry)
	ar = ar.lerp(Vector3(-1.05 + hold, 0.0, -0.22), carry)
	fl = lerpf(fl, -0.55, carry)
	fr = lerpf(fr, -0.55, carry)
	# пайка: правая — вперёд-вниз с паяльником (чуть дрожит), левая упирается вперёд
	ar = ar.lerp(Vector3(-0.85 + sin(_t * 13.0) * 0.015, 0.0, -0.12), sold)
	fr = lerpf(fr, -0.55, sold)
	al = al.lerp(Vector3(-0.4, 0.0, 0.3), sold)
	fl = lerpf(fl, -0.6, sold)
	_pose_node(arm_l, al)
	_pose_node(arm_r, ar)
	_pose_node(fore_l, Vector3(fl, 0.0, 0.0))
	_pose_node(fore_r, Vector3(fr, 0.0, 0.0))
	var wrist := -0.15 * run - 0.45 * carry + 0.15 * sold
	_pose_node(hand_l, Vector3(wrist, 0.0, 0.05 * idle))
	_pose_node(hand_r, Vector3(wrist, 0.0, -0.05 * idle))

	# ---------------- голова: гасит раскачку корпуса, смотрит по сторонам и на цель
	var hx := -lean * 0.55 + _look.y + sin(_t * 1.3) * 0.012 * idle + 0.12 * sold - 0.05 * carry
	var hy := -twist * 0.8 + _look.x * (1.0 - carry * 0.6)
	_pose_node(head, Vector3(hx, hy, -roll * 0.5))

	# ---------------- хвост: виляет, на бегу и в прыжке развевается
	var ty := sin(_t * 2.1) * 0.3 * idle + s * 0.35 * run + sin(_t * 5.0) * 0.08 * air
	var tx := -0.15 * run - 0.45 * air + 0.25 * fall
	_pose_node(tail, Vector3(tx, ty, sin(_t * 1.3) * 0.1))
