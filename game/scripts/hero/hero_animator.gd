class_name HeroAnimator
extends Node
## Процедурная анимация Искры (без скелета — модель из жёстких частей на шарнирах):
## дыхание, моргание, взгляд, бег, прыжок, приземление, переноска над головой, пайка.
## Амплитуды намеренно маленькие: движение мягкое и «дорогое», без дёрганья.
## Работает в _physics_process — интерполяция физики сглаживает всё при любом FPS.

@onready var hero: Hero = get_parent()

var model: Node3D
var body: Node3D
var head: Node3D
var eye_l: Node3D
var eye_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var skin_l: Node3D
var skin_r: Node3D
var hand_l: Node3D
var hand_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var iron_hand: Node3D
var iron_holster: Node3D
var iron_tip: Node3D
var lamp: Node3D
var carry_anchor: Node3D
var headlamp: SpotLight3D

## Внешние флаги (их ставит геймплей).
var soldering := false
## Точка, на которую смотрит Искра (Vector3 в мире) или null.
var look_point: Variant = null
## Сколько «тянутся» руки при переноске (мультяшно, в единицах модели).
var carry_reach := 0.62

var _rest := {}
var _t := 0.0
var _phase := 0.0
var _run := 0.0
var _air := 0.0
var _carry := 0.0
var _solder := 0.0
var _squash := 0.0
var _squash_v := 0.0
var _blink_in := 2.0
var _blink_t := -1.0
var _look := Vector2.ZERO
var _look_goal := Vector2.ZERO
var _look_in := 2.5
var _prev_yaw := 0.0
var _turn := 0.0
var _iron_heat := 0.0

const SKIN_LEN := 0.27   # длина «кожи» руки от рукава до перчатки


func _ready() -> void:
	model = hero.get_node("Visual/Model")
	MaterialLibrary.apply(model)
	body = _n("Body")
	head = _n("Head")
	eye_l = _n("EyeL")
	eye_r = _n("EyeR")
	arm_l = _n("ArmL")
	arm_r = _n("ArmR")
	skin_l = _n("SkinL")
	skin_r = _n("SkinR")
	hand_l = _n("HandL")
	hand_r = _n("HandR")
	leg_l = _n("LegL")
	leg_r = _n("LegR")
	iron_hand = _n("IronHand")
	iron_holster = _n("IronHolster")
	iron_tip = _n("IronTip")
	lamp = _n("Lamp")
	carry_anchor = _n("CarryAnchor")
	for n in [body, head, eye_l, eye_r, arm_l, arm_r, skin_l, skin_r, hand_l, hand_r, leg_l, leg_r]:
		if n:
			_rest[n] = n.transform
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	hero.jumped.connect(_on_jumped)
	hero.landed.connect(_on_landed)
	_make_headlamp()
	if iron_hand:
		iron_hand.visible = false
	_prev_yaw = hero.facing_yaw


func _n(n: String) -> Node3D:
	return model.find_child(n, true, false) as Node3D


func _make_headlamp() -> void:
	if lamp == null:
		return
	headlamp = SpotLight3D.new()
	headlamp.name = "Headlamp"
	headlamp.light_color = Color(1.0, 0.9, 0.74)
	headlamp.light_energy = 4.0
	headlamp.light_specular = 0.3
	headlamp.light_indirect_energy = 0.6
	headlamp.light_volumetric_fog_energy = 2.0
	headlamp.light_size = 0.04
	headlamp.spot_range = 26.0
	headlamp.spot_attenuation = 1.1
	headlamp.spot_angle = 27.0
	headlamp.spot_angle_attenuation = 1.6
	headlamp.shadow_enabled = true
	headlamp.shadow_bias = 0.02
	headlamp.shadow_normal_bias = 0.6
	headlamp.shadow_blur = 1.5
	lamp.add_child(headlamp)
	# луч смотрит вперёд и чуть вниз (модель смотрит вдоль +Z)
	headlamp.basis = Basis.looking_at(Vector3(0.0, -0.3, 1.0).normalized(), Vector3.UP)


## Точка «над головой» в мире — туда кладём переносимый предмет.
func carry_point() -> Vector3:
	if carry_anchor:
		return carry_anchor.global_position
	return hero.global_position + Vector3.UP * hero.carry_anchor_height


func iron_tip_point() -> Vector3:
	return iron_tip.global_position if iron_tip else hero.global_position


func _on_jumped() -> void:
	_squash_v += 5.5


func _on_landed(impact: float) -> void:
	_squash_v -= clampf(impact * 0.22, 0.6, 6.0)


func _physics_process(delta: float) -> void:
	_t += delta
	var spd := hero.horizontal_speed()
	var on_floor := hero.is_on_floor()
	var k_fast := 1.0 - exp(-12.0 * delta)
	var k_mid := 1.0 - exp(-7.0 * delta)
	var run_goal := clampf(spd / hero.run_speed, 0.0, 1.0) if on_floor else _run * 0.85
	_run = lerpf(_run, run_goal, k_fast)
	_air = lerpf(_air, 0.0 if on_floor else 1.0, k_fast)
	_carry = lerpf(_carry, 1.0 if hero.carried else 0.0, k_mid)
	_solder = lerpf(_solder, 1.0 if soldering else 0.0, k_mid)
	if on_floor:
		_phase = fmod(_phase + spd * delta / hero.step_distance * PI, TAU)
	# пружина сплющивания/вытягивания
	_squash_v += (-240.0 * _squash - 15.0 * _squash_v) * delta
	_squash = clampf(_squash + _squash_v * delta, -0.3, 0.3)
	# вираж: при повороте корпус чуть наклоняется
	var dyaw := wrapf(hero.facing_yaw - _prev_yaw, -PI, PI) / maxf(delta, 0.0001)
	_prev_yaw = hero.facing_yaw
	_turn = lerpf(_turn, clampf(-dyaw * 0.02, -0.18, 0.18) * _run, k_mid)
	_update_blink(delta)
	_update_look(delta)
	_update_iron(delta)
	_pose()


func _update_blink(delta: float) -> void:
	_blink_in -= delta
	if _blink_in <= 0.0 and _blink_t < 0.0:
		_blink_t = 0.0
		_blink_in = randf_range(2.2, 5.0)
		if randf() < 0.18:
			_blink_in = 0.25   # иногда двойное моргание
	var k := 1.0
	if _blink_t >= 0.0:
		_blink_t += delta
		var u := _blink_t / 0.16
		k = 1.0 - sin(clampf(u, 0.0, 1.0) * PI) * 0.92
		if u >= 1.0:
			_blink_t = -1.0
	for e in [eye_l, eye_r]:
		if e:
			var r: Transform3D = _rest[e]
			e.transform = Transform3D(r.basis * Basis.from_euler(Vector3(_look.y * 0.5, _look.x * 0.6, 0.0))
				* Basis.from_scale(Vector3(1.0, k, 1.0)), r.origin)


func _update_look(delta: float) -> void:
	if look_point is Vector3 and head:
		var vis := hero.get_node("Visual") as Node3D
		var local: Vector3 = vis.to_local(look_point)
		var from := Vector3(0, 2.0, 0)
		var d: Vector3 = local - from
		_look_goal = Vector2(clampf(atan2(d.x, d.z), -0.6, 0.6),
			clampf(-atan2(d.y, Vector2(d.x, d.z).length()), -0.4, 0.4))
	else:
		_look_in -= delta
		if _look_in <= 0.0:
			_look_in = randf_range(1.5, 4.0)
			if _run > 0.3 or randf() < 0.35:
				_look_goal = Vector2.ZERO
			else:
				_look_goal = Vector2(randf_range(-0.45, 0.45), randf_range(-0.12, 0.12))
	_look = _look.lerp(_look_goal, 1.0 - exp(-5.0 * delta))


func _update_iron(delta: float) -> void:
	var show := _solder > 0.5
	if iron_hand:
		iron_hand.visible = show
	if iron_holster:
		iron_holster.visible = not show
	_iron_heat = move_toward(_iron_heat, 1.0 if soldering else 0.0, delta * (1.5 if soldering else 0.4))
	var m := MaterialLibrary.get_material("iron_tip") as StandardMaterial3D
	if m:
		m.emission_energy_multiplier = _iron_heat * 3.5


func _pose_node(n: Node3D, rot: Vector3, off := Vector3.ZERO, scl := Vector3.ONE) -> void:
	if n == null:
		return
	var r: Transform3D = _rest[n]
	n.transform = Transform3D(r.basis * Basis.from_euler(rot) * Basis.from_scale(scl), r.origin + off)


func _pose() -> void:
	var s := sin(_phase)
	var c := cos(_phase)
	var run := _run
	var idle := 1.0 - run
	var breathe := sin(_t * 2.2)

	# ---- ноги: шаг + подогнуты в прыжке
	var leg_amp := 0.48 * run * (1.0 - 0.25 * _carry)
	var ll := lerpf(-s * leg_amp, -0.5, _air)
	var lr := lerpf(s * leg_amp, 0.28, _air)
	_pose_node(leg_l, Vector3(ll, 0.0, 0.03 * _air))
	_pose_node(leg_r, Vector3(lr, 0.0, -0.03 * _air))

	# ---- корпус: подпрыгивание на шаге, наклон вперёд, лёгкий поворот плеч
	var bob := ((1.0 - absf(s)) - 0.5) * 0.085 * run + breathe * 0.006 * idle
	var lean := 0.12 * run * (1.0 - 0.6 * _carry) + 0.1 * _solder
	var twist := s * 0.09 * run * (1.0 - 0.7 * _carry)
	var roll := c * 0.03 * run + _turn
	var sq := _squash
	var scl := Vector3(1.0 - sq * 0.5, 1.0 + sq + breathe * 0.012 * idle, 1.0 - sq * 0.5)
	_pose_node(body, Vector3(lean, twist, roll), Vector3(0.0, bob - 0.04 * _solder, 0.0), scl)

	# ---- голова: гасит раскачку корпуса, смотрит по сторонам
	var hx := -lean * 0.55 + _look.y + sin(_t * 1.3) * 0.012 * idle + 0.18 * _solder
	var hy := -twist * 0.8 + _look.x * (1.0 - _carry * 0.6)
	_pose_node(head, Vector3(hx, hy, -roll * 0.4))

	# ---- руки: мах против ног; в прыжке в стороны; при переноске — вверх и тянутся к грузу
	var arm_amp := 0.5 * run
	var al_x := s * arm_amp
	var ar_x := -s * arm_amp
	var al_z := 0.1 + breathe * 0.025 * idle + 0.75 * _air
	var ar_z := -al_z
	al_x = lerpf(al_x, -0.18 + s * 0.04 * run, _carry)
	ar_x = lerpf(ar_x, -0.18 - s * 0.04 * run, _carry)
	al_z = lerpf(al_z, 2.75, _carry)
	ar_z = lerpf(ar_z, -2.75, _carry)
	# пайка: правая рука вперёд к точке пайки, чуть дрожит
	ar_x = lerpf(ar_x, -1.05 + sin(_t * 13.0) * 0.02, _solder)
	ar_z = lerpf(ar_z, -0.12, _solder)
	_pose_node(arm_l, Vector3(al_x, 0.0, al_z))
	_pose_node(arm_r, Vector3(ar_x, 0.0, ar_z))
	# мультяшная «резиновая» рука: кожа тянется, кисть едет вдоль руки
	var reach := carry_reach * _carry
	var sy := (SKIN_LEN + reach) / SKIN_LEN
	_pose_node(skin_l, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, sy, 1.0))
	_pose_node(skin_r, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, sy, 1.0))
	_pose_node(hand_l, Vector3(0.0, 0.0, -0.4 * _carry), Vector3(0.0, -reach, 0.0))
	_pose_node(hand_r, Vector3(0.0, 0.0, 0.4 * _carry), Vector3(0.0, -reach, 0.0))
