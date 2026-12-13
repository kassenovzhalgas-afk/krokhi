class_name GlitchVillain
extends Node3D
## Глюк — злодей-голограмма (заглушка до настоящей модели): угловатое тело-«ошибка» из бирюзового света,
## злые пиксельные глаза, рваная улыбка, вместо ног осыпается пикселями. Вокруг летают обломки и «ERROR/404/NULL».
## Анимации: appear / point_at / raise_arms / laugh / burst / vanish. Лицо смотрит вдоль локальной +Z.

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, world_vertex_coords;
uniform vec4 base_col : source_color = vec4(0.12, 0.95, 0.85, 1.0);
uniform vec4 rim_a : source_color = vec4(1.0, 0.22, 0.72, 1.0);
uniform vec4 rim_b : source_color = vec4(0.35, 0.62, 1.0, 1.0);
uniform float power = 1.0;
uniform float glitch = 0.0;
uniform float dissolve = 0.0;
uniform float core = 0.0;
varying vec3 wp;
float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float h3(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
void vertex() {
	// горизонтальные срывы: полосы тела дёргаются вбок, как испорченный сигнал
	float band = floor(VERTEX.y * 1.25);
	float tick = floor(TIME * 14.0);
	float on = step(0.982 - glitch * 0.5, h1(band + tick * 7.13));
	float shift = (h1(band * 3.7 + tick) - 0.5) * (0.6 + glitch * 2.6) * on;
	VERTEX += INV_VIEW_MATRIX[0].xyz * shift;
	wp = VERTEX;
}
void fragment() {
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	float scan = 0.7 + 0.3 * sin(wp.y * 22.0 - TIME * 10.0);
	float bands = smoothstep(0.0, 0.1, fract(wp.y * 0.85 - TIME * 0.55)) * 0.4 + 0.6;
	vec3 rim = mix(rim_a.rgb, rim_b.rgb, clamp(NORMAL.x * 0.5 + 0.5, 0.0, 1.0));
	vec3 c = base_col.rgb * (0.14 + 0.24 * scan * bands) + rim * fres * 1.7;
	c = mix(c, vec3(1.0, 0.96, 1.0) * 2.4, core);
	if (h3(floor(wp * 2.1)) < dissolve) discard;
	float flick = 0.86 + 0.14 * h1(floor(TIME * 30.0));
	ALBEDO = c * power * flick * (1.0 + glitch * 0.8);
}
"""

const WORDS := ["ERROR", "404", "NULL", "0xDEAD", "SYS_FAIL", "!!!", "ERR", "▓▒░"]

var body: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
var finger: Node3D
var eyes: Array[Node3D] = []
var mouth: Array[Node3D] = []
var _mouth_rest: Array[Vector3] = []
var light: OmniLight3D
var floor_ring: MeshInstance3D
var tail: GPUParticles3D

var power := 0.0
var glitch := 0.0
var dissolve := 0.0
var eyes_open := 0.0
var mouth_open := 0.0
var _laugh := 0.0
var _t := 0.0
var _burst_in := 1.2
var _mats: Array[ShaderMaterial] = []
var _bits: Array = []
var _words: Array = []
var _rest_l := Quaternion.IDENTITY
var _rest_r := Quaternion.IDENTITY
var _bob := 0.0


func _ready() -> void:
	var sh := Shader.new()
	sh.code = SHADER
	var m_body := _mat(sh, 0.0)
	var m_core := _mat(sh, 1.0)
	var m_soft := _mat(sh, 0.0)
	m_soft.set_shader_parameter("base_col", Color(0.55, 0.25, 1.0))
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	body.position.y = 1.2
	# тело — перевёрнутый острый конус-«капля», грани как у битого полигона
	_part(body, _cyl(2.5, 0.25, 6.6, 7), m_body, Vector3(0, 6.2, 0))
	_part(body, _cyl(1.6, 0.9, 1.2, 7), m_soft, Vector3(0, 9.0, 0))                # воротник
	_part(body, _box(Vector3(6.4, 0.9, 2.3)), m_body, Vector3(0, 9.55, 0), Vector3(0, 0, 0.04))  # плечи
	# сердце-ошибка в груди: крутящийся кубик
	var heart := _part(body, _box(Vector3(1.0, 1.0, 1.0)), m_core, Vector3(0, 7.6, 1.45), Vector3(0.6, 0.7, 0.2))
	heart.name = "Heart"
	# голова: «экран» со злыми глазами и рваной улыбкой
	head = Node3D.new()
	head.name = "Head"
	body.add_child(head)
	head.position = Vector3(0, 12.0, 0)
	_part(head, _box(Vector3(3.6, 3.0, 2.8)), m_body, Vector3.ZERO)
	_part(head, _box(Vector3(3.9, 0.35, 3.1)), m_soft, Vector3(0, 1.62, 0))
	for s in [-1.0, 1.0]:
		var horn := _part(head, _cyl(0.0, 0.5, 2.4, 4), m_body, Vector3(s * 1.45, 2.55, -0.2), Vector3(0, 0, -s * 0.42))
		horn.name = "Horn"
		var eye := _part(head, _box(Vector3(0.95, 0.42, 0.14)), m_core, Vector3(s * 0.78, 0.35, 1.45), Vector3(0, 0, s * 0.24))
		eyes.append(eye)
	# улыбка-зигзаг из семи пикселей
	for i in 7:
		var x := -1.15 + i * (2.3 / 6.0)
		var y := -0.62 + (0.13 if i % 2 == 0 else -0.13) - absf(x) * -0.18
		var tooth := _part(head, _box(Vector3(0.42, 0.16, 0.12)), m_core, Vector3(x, y, 1.45), Vector3(0, 0, 0.62 if i % 2 == 0 else -0.62))
		mouth.append(tooth)
		_mouth_rest.append(tooth.position)
	# руки на плечевых шарнирах; правая умеет показывать пальцем
	arm_l = _arm(m_body, m_soft, m_core, 1.0)
	arm_r = _arm(m_body, m_soft, m_core, -1.0)
	_rest_l = arm_l.quaternion
	_rest_r = arm_r.quaternion
	elbow_l = arm_l.get_node("Elbow")
	elbow_r = arm_r.get_node("Elbow")
	finger = elbow_r.get_node("Wrist/Finger")
	finger.scale = Vector3(1, 0.05, 1)
	# пиксели, осыпающиеся вместо ног
	tail = GPUParticles3D.new()
	tail.amount = 70
	tail.lifetime = 1.8
	tail.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.1, 0.6, 1.1)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0, -2.2, 0)
	pm.scale_min = 0.25
	pm.scale_max = 0.7
	pm.angle_min = 0.0
	pm.angle_max = 90.0
	tail.process_material = pm
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.5, 0.5)
	bm.material = m_core.duplicate()
	(bm.material as ShaderMaterial).set_shader_parameter("core", 0.25)
	_mats.append(bm.material)
	tail.draw_pass_1 = bm
	body.add_child(tail)
	tail.position = Vector3(0, 3.2, 0)
	# обломки, кружащие вокруг
	for i in 18:
		var b := _part(self, _box(Vector3.ONE * randf_range(0.25, 0.7)), m_body if i % 3 else m_core, Vector3.ZERO)
		_bits.append({"n": b, "r": randf_range(4.0, 7.5), "h": randf_range(2.0, 13.5), "a": randf() * TAU,
			"s": randf_range(0.4, 1.1) * (1.0 if randf() < 0.5 else -1.0), "spin": Vector3(randf(), randf(), randf()) * 3.0})
	# слова-ошибки
	for i in 6:
		var l := Label3D.new()
		l.text = WORDS[i % WORDS.size()]
		l.font = UiKit.mono()
		l.font_size = 72
		l.pixel_size = 0.018
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.modulate = Color(1.0, 0.3, 0.75) if i % 2 == 0 else Color(0.4, 1.0, 0.92)
		l.outline_size = 0
		l.shaded = false
		l.no_depth_test = false
		add_child(l)
		_words.append({"n": l, "r": randf_range(6.5, 9.0), "h": randf_range(3.0, 14.0), "a": TAU * i / 6.0, "s": randf_range(0.15, 0.35)})
	# свет от голограммы и кольцо-проекция на полу
	light = OmniLight3D.new()
	light.light_color = Color(0.3, 1.0, 0.9)
	light.omni_range = 38.0
	light.omni_attenuation = 1.2
	light.light_energy = 0.0
	light.shadow_enabled = false
	add_child(light)
	light.position = Vector3(0, 8.0, 3.0)
	floor_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 3.4
	tor.outer_radius = 3.9
	tor.rings = 40
	tor.ring_segments = 6
	floor_ring.mesh = tor
	floor_ring.material_override = m_soft
	add_child(floor_ring)
	floor_ring.position = Vector3(0, 0.15, 0)
	floor_ring.scale = Vector3(1, 0.2, 1)
	_apply()


func _mat(sh: Shader, core: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("core", core)
	_mats.append(m)
	return m


func _cyl(top: float, bottom: float, h: float, seg: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 3
	return c


func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	mi.position = pos
	mi.rotation = rot
	return mi


## Рука: плечо → локоть → кисть. s = +1 левая (на +X), −1 правая. Висит вниз (ось −Y).
func _arm(m_body: Material, m_soft: Material, m_core: Material, s: float) -> Node3D:
	var sh := Node3D.new()
	sh.name = "ArmL" if s > 0 else "ArmR"
	body.add_child(sh)
	sh.position = Vector3(s * 3.35, 9.5, 0)
	sh.rotation = Vector3(0.05, 0, s * 0.22)
	_part(sh, _box(Vector3(0.95, 0.95, 0.95)), m_soft, Vector3.ZERO)
	_part(sh, _box(Vector3(0.78, 3.0, 0.78)), m_body, Vector3(0, -1.7, 0))
	var el := Node3D.new()
	el.name = "Elbow"
	sh.add_child(el)
	el.position = Vector3(0, -3.25, 0)
	el.rotation = Vector3(-0.25, 0, 0)
	_part(el, _box(Vector3(0.7, 2.7, 0.7)), m_body, Vector3(0, -1.4, 0))
	var wr := Node3D.new()
	wr.name = "Wrist"
	el.add_child(wr)
	wr.position = Vector3(0, -2.85, 0)
	_part(wr, _box(Vector3(1.15, 1.0, 0.7)), m_soft, Vector3(0, -0.4, 0))
	# три пальца-«пикселя»; у правой — отдельный указательный
	for k in 3:
		_part(wr, _box(Vector3(0.26, 0.6, 0.3)), m_body, Vector3(-0.38 + k * 0.38, -1.15, 0.05))
	var f := Node3D.new()
	f.name = "Finger"
	wr.add_child(f)
	f.position = Vector3(0.1, -0.9, 0.0)
	_part(f, _box(Vector3(0.28, 1.5, 0.3)), m_core, Vector3(0, -0.75, 0))
	if s > 0:
		f.visible = false
	return sh


func _process(delta: float) -> void:
	_t += delta
	# случайные «сбои» сами по себе
	_burst_in -= delta
	if _burst_in <= 0.0:
		_burst_in = randf_range(0.5, 2.2)
		glitch = maxf(glitch, randf_range(0.4, 0.9))
	glitch = move_toward(glitch, 0.0, delta * 2.2)
	_bob = sin(_t * 1.3) * 0.45
	body.position.y = 1.2 + _bob
	body.rotation.z = sin(_t * 0.9) * 0.025
	# хохот: голова и плечи трясутся
	_laugh = move_toward(_laugh, 0.0, delta)
	var shake := _laugh * sin(_t * 38.0) * 0.12
	head.position = Vector3(0, 12.0 + absf(shake) * 2.0, 0)
	head.rotation = Vector3(-0.08 - _laugh * 0.25 + shake, sin(_t * 0.7) * 0.08, 0)
	var hrt := body.get_node_or_null("Heart") as Node3D
	if hrt:
		hrt.rotation += Vector3(1.3, 2.1, 0.4) * delta
		hrt.scale = Vector3.ONE * (1.0 + 0.15 * sin(_t * 6.0))
	for e in eyes:
		e.scale = Vector3(1.0, maxf(0.02, eyes_open * (1.0 - 0.9 * float(randf() < glitch * 0.08))), 1.0)
	var mo := maxf(mouth_open, _laugh * (0.5 + 0.5 * absf(sin(_t * 19.0))))
	for i in mouth.size():
		var r: Vector3 = _mouth_rest[i]
		mouth[i].position = r + Vector3(0, (0.25 if i % 2 == 0 else -0.25) * mo, 0)
	for b in _bits:
		b.a += float(b.s) * delta
		var n := b.n as Node3D
		n.position = Vector3(cos(b.a) * float(b.r), float(b.h) + sin(_t * 1.7 + float(b.r)) * 0.6 + _bob, sin(b.a) * float(b.r))
		n.rotation += (b.spin as Vector3) * delta
		n.visible = power > 0.05 and randf() > glitch * 0.25
	for w in _words:
		w.a += float(w.s) * delta
		var l := w.n as Label3D
		l.position = Vector3(cos(w.a) * float(w.r), float(w.h) + _bob, sin(w.a) * float(w.r))
		l.modulate.a = power * (0.55 + 0.45 * sin(_t * 3.0 + float(w.r))) * (0.2 if randf() < glitch * 0.3 else 1.0)
	_apply()


func _apply() -> void:
	for m in _mats:
		m.set_shader_parameter("power", power)
		m.set_shader_parameter("glitch", glitch)
		m.set_shader_parameter("dissolve", dissolve)
	if light:
		light.light_energy = power * (2.6 + glitch * 3.0) * (1.0 - dissolve)
	if tail:
		tail.emitting = power > 0.2 and dissolve < 0.5


# ================================================================== анимации

func appear(time := 0.7) -> void:
	var tw := create_tween()
	tw.tween_method(func(k: float):
		power = k * (0.6 + 0.4 * float(randf() > 0.3 * (1.0 - k))), 0.0, 1.0, time)
	tw.tween_callback(func(): power = 1.0)
	burst(1.0)


func open_eyes(time := 0.35) -> void:
	var tw := create_tween()
	tw.tween_property(self, "eyes_open", 1.0, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func burst(strength := 1.0) -> void:
	glitch = maxf(glitch, strength)


func laugh(time := 1.6) -> void:
	_laugh = time


## Правая рука показывает на точку в мире (палец вытягивается).
func point_at(target: Vector3, time := 0.7) -> void:
	var sh_pos := arm_r.global_position
	var d := (body.global_basis.inverse() * (target - sh_pos)).normalized()
	var q := Quaternion(Vector3.DOWN, d)
	var tw := create_tween().set_parallel()
	tw.tween_property(arm_r, "quaternion", q, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(elbow_r, "rotation", Vector3.ZERO, time * 0.8)
	tw.tween_property(finger, "scale", Vector3.ONE, time * 0.6).set_delay(time * 0.4)


## Обе руки вверх — «сейчас всё сломаю».
func raise_arms(time := 0.6) -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(arm_l, "quaternion", Quaternion(Vector3.DOWN, Vector3(0.55, 0.8, 0.25).normalized()), time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(arm_r, "quaternion", Quaternion(Vector3.DOWN, Vector3(-0.55, 0.8, 0.25).normalized()), time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(elbow_l, "rotation", Vector3(-0.5, 0, 0), time)
	tw.tween_property(elbow_r, "rotation", Vector3(-0.5, 0, 0), time)
	tw.tween_property(finger, "scale", Vector3(1, 0.05, 1), time * 0.5)


func arms_down(time := 0.6) -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(arm_l, "quaternion", _rest_l, time)
	tw.tween_property(arm_r, "quaternion", _rest_r, time)


## Рассыпается на пиксели и исчезает.
func vanish(time := 1.2) -> Signal:
	burst(1.0)
	var tw := create_tween()
	tw.tween_property(self, "dissolve", 1.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "power", 0.0, time).set_delay(time * 0.5)
	return tw.finished


## Точка на лице (для кадров камеры).
func face_pos() -> Vector3:
	return head.global_position + head.global_basis.z * 1.4


func chest_pos() -> Vector3:
	return body.global_transform * Vector3(0, 7.5, 0)
