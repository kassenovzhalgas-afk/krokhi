extends Node3D
## Уровень «Пульт»: плата внутри открытого пульта на журнальном столике.
## Система координат: 1 единица = 1 мм, верх платы — y = 0,
## длинная ось пульта — Z (батарейки на +Z, ИК-светодиод на −Z, телевизор далеко по −Z).
## Геометрию строит Блендер (art/build_remote.py), точки геймплея — data/layout.json.

const LEVEL_GLB := "res://assets/models/remote_level.glb"
const ROOM_GLB := "res://assets/models/room.glb"
const WORLD_GLB := "res://assets/models/world.glb"

## Рожицы ЭЛТ-экранов (номера — порядок в art/build_shaders.py)
enum Face { SMILE, BLINK, HAPPY, WINK, WOW, LOVE, SAD, DEAD, ANGRY, BOLT, OHM, HEART, WAVE, WARN }
const IDLE_FACES := [Face.HAPPY, Face.WINK, Face.WOW, Face.LOVE, Face.BOLT, Face.OHM, Face.HEART, Face.WAVE]

var layout: Dictionary = {}
var moon: DirectionalLight3D
var tv_light: DirectionalLight3D
var lamp_light: DirectionalLight3D
var fans: Array[Node3D] = []
var screens: Array[Dictionary] = []
var world_lights: Array[Light3D] = []
var _t := 0.0


func _ready() -> void:
	layout = JSON.parse_string(FileAccess.get_file_as_string("res://data/layout.json"))
	var remote: Node3D = (load(LEVEL_GLB) as PackedScene).instantiate()
	remote.name = "Remote"
	add_child(remote)
	MaterialLibrary.apply(remote)
	if ResourceLoader.exists(ROOM_GLB):
		var room: Node3D = (load(ROOM_GLB) as PackedScene).instantiate()
		room.name = "Room"
		add_child(room)
		MaterialLibrary.apply(room)
		for mi in room.find_children("*", "MeshInstance3D", true, false):
			# комната далеко: тени от неё в макро-кадре не нужны
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		_build_room_placeholder()
	_build_world()
	_setup_invisible_walls(remote)
	_no_shadows(remote, ["Case"])
	_build_lights()
	_build_reflections()
	_setup_screens()
	_setup_live()


# --- Цех вокруг платы (art/build_world.py) ---------------------------------

func _build_world() -> void:
	if not ResourceLoader.exists(WORLD_GLB):
		return
	var w: Node3D = (load(WORLD_GLB) as PackedScene).instantiate()
	w.name = "World"
	add_child(w)
	MaterialLibrary.apply(w)
	# стены и потолок не бросают тень: ключевой свет «заглядывает» в цех сверху
	_no_shadows(w, ["World_Ceiling", "World_Walls", "World_Lamps", "World_Signs"])
	for n in w.find_children("FanBlades*", "", true, false):
		fans.append(n as Node3D)
	for n in w.find_children("L_*", "", true, false):
		_spawn_light(n as Node3D)


func _no_shadows(root: Node, prefixes: Array) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		for p in prefixes:
			if String(n.name).begins_with(p):
				(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Пустышка «L_<вид>_<r>_<g>_<b>_<энергия*100>_<радиус*10>_<имя>» -> лампа.
func _spawn_light(n: Node3D) -> void:
	var t := String(n.name).split("_")
	if t.size() < 7:
		return
	var col := Color(t[2].to_float() / 100.0, t[3].to_float() / 100.0, t[4].to_float() / 100.0)
	var energy := t[5].to_float() / 100.0
	var rng := t[6].to_float() / 10.0
	var tag := t[7] if t.size() > 7 else ""
	var l: Light3D
	if t[1] == "spot":
		var sp := SpotLight3D.new()
		sp.spot_range = rng
		sp.spot_angle = 38.0
		sp.spot_attenuation = 0.8
		sp.spot_angle_attenuation = 1.6
		l = sp
	else:
		var om := OmniLight3D.new()
		om.omni_range = rng
		om.omni_attenuation = 1.2
		l = om
	l.name = "Lamp_" + tag
	l.light_color = col
	l.light_energy = energy
	l.light_specular = 0.4
	l.shadow_enabled = false
	l.light_volumetric_fog_energy = 0.8 if tag in ["lamp", "door", "gate", "down"] else 0.25
	add_child(l)
	l.global_position = n.global_position
	if l is SpotLight3D:
		l.look_at(l.global_position + Vector3.DOWN, Vector3.FORWARD)
	l.set_meta("base_energy", energy)
	world_lights.append(l)


# --- Живые экраны: рожицы моргают, меняют настроение, реагируют на игру -----

func _setup_screens() -> void:
	for key in ["screen_face", "screen_ir"]:
		var m := MaterialLibrary.get_material(key) as ShaderMaterial
		if m == null:
			continue
		var base: int = Face.SMILE if key == "screen_face" else Face.WAVE
		screens.append({"m": m, "base": base, "face": base, "t": randf_range(1.5, 3.5),
			"sw": 1.0, "lock": 0.0})


func _set_face(s: Dictionary, f: int, glitch := true) -> void:
	if s.face == f:
		return
	var m: ShaderMaterial = s.m
	m.set_shader_parameter("prev_face", s.face)
	m.set_shader_parameter("face", f)
	s.face = f
	s.sw = 0.0 if glitch else 1.0
	m.set_shader_parameter("switch_t", s.sw)


## Все экраны показывают рожицу face на sec секунд (горит светодиод — «WARN», успех — «LOVE»…).
func screens_react(face: int, sec := 3.0) -> void:
	for s in screens:
		_set_face(s, face)
		s.lock = sec
		s.t = sec


func _update_screens(delta: float) -> void:
	for s in screens:
		if s.sw < 1.0:
			s.sw = minf(1.0, s.sw + delta * 3.5)
			(s.m as ShaderMaterial).set_shader_parameter("switch_t", s.sw)
		s.lock = maxf(0.0, s.lock - delta)
		s.t -= delta
		if s.t > 0.0:
			continue
		if s.face == Face.BLINK:
			_set_face(s, s.base, false)
			s.t = randf_range(2.0, 4.5)
		elif s.face != s.base:
			_set_face(s, s.base)
			s.t = randf_range(2.0, 4.0)
		elif s.base == Face.SMILE and randf() < 0.55:
			_set_face(s, Face.BLINK, false)
			s.t = 0.13
		else:
			_set_face(s, IDLE_FACES[randi() % IDLE_FACES.size()])
			s.t = randf_range(1.6, 2.8)


func _process(delta: float) -> void:
	_t += delta
	for f in fans:
		f.rotate_object_local(Vector3(0, 0, 1), delta * 7.0)
	_update_screens(delta)
	_update_live(delta)


# --- Живые мелочи: пылинки, мигающие светодиоды, треск молний в колбах, гудящий неон --

var _live := {}
var _flicker_t := 0.0
var _buzz_t := 6.0


func _setup_live() -> void:
	Fx.dust(self, Vector3(0, 8, 24), Vector3(36, 12, 98))
	for key in ["bolt_glow", "led_red", "led_green", "leak_warm", "neon_orange", "neon_cyan"]:
		var m := MaterialLibrary.get_material(key) as StandardMaterial3D
		if m:
			_live[key] = [m, m.emission_energy_multiplier]


## Неон, лампы и экраны «моргают» (скачок тока, сгорел светодиод).
func flicker(sec := 1.0) -> void:
	_flicker_t = maxf(_flicker_t, sec)


func _live_set(key: String, k: float) -> void:
	var e = _live.get(key)
	if e:
		(e[0] as StandardMaterial3D).emission_energy_multiplier = float(e[1]) * k


func _update_live(delta: float) -> void:
	if _live.is_empty():
		return
	var k := 1.0
	_buzz_t -= delta
	if _buzz_t <= 0.0:
		_buzz_t = randf_range(7.0, 14.0)
		_flicker_t = maxf(_flicker_t, 0.16)
	if _flicker_t > 0.0:
		_flicker_t -= delta
		k = 0.12 if randf() < 0.45 else 1.0
	# молнии в колбах трещат, иногда вспыхивают
	_live_set("bolt_glow", 0.5 + 0.4 * absf(sin(_t * 23.0) * sin(_t * 9.7)) + (0.9 if randf() < 0.04 else 0.0))
	_live_set("led_red", 1.0 if fmod(_t, 1.3) < 0.65 else 0.08)
	_live_set("led_green", 0.45 + 0.55 * (0.5 + 0.5 * sin(_t * 2.2)))
	_live_set("leak_warm", (0.8 + 0.2 * sin(_t * 0.9)) * (0.4 + 0.6 * k))
	_live_set("neon_orange", k)
	_live_set("neon_cyan", k)
	for l in world_lights:
		l.light_energy = float(l.get_meta("base_energy")) * (0.35 + 0.65 * k)
	for s in screens:
		(s.m as ShaderMaterial).set_shader_parameter("power", 0.3 + 0.7 * k)


## Невидимые стенки (не дают упасть с платы) — на отдельном слое 3,
## чтобы о них не спотыкалась камера.
func _setup_invisible_walls(root: Node) -> void:
	for body in root.find_children("stop*", "StaticBody3D", true, false):
		(body as StaticBody3D).collision_layer = 4


func _build_reflections() -> void:
	var probe := ReflectionProbe.new()
	probe.name = "RemoteReflections"
	probe.position = Vector3(0, 14, 20)
	probe.size = Vector3(90, 60, 260)
	probe.max_distance = 7000.0
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 1.0
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(probe)


func spawn_point() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), Vector3(-4, 0.2, 60))


func point(key: String) -> Vector3:
	var a: Array = layout[key]
	return Vector3(a[0], a[1], a[2])


# --- Свет ----------------------------------------------------------------

func _dir_light(name_: String, color: Color, energy: float, dir: Vector3, shadows: bool) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.name = name_
	l.light_color = color
	l.light_energy = energy
	l.shadow_enabled = shadows
	add_child(l)
	l.basis = Basis.looking_at(dir.normalized(), Vector3.UP)
	return l


func _build_lights() -> void:
	# Ключевой свет — тёплый «закат» из-за дальнего конца пульта (со стороны ИК-окна):
	# контровой, длинные мягкие тени к камере, золотые края у всех деталей.
	moon = _dir_light("KeyWarm", Color(1.0, 0.60, 0.32), 2.6, Vector3(0.38, -0.52, 0.76), true)
	moon.light_angular_distance = 1.6
	moon.shadow_blur = 1.6
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.directional_shadow_max_distance = 220.0
	moon.light_volumetric_fog_energy = 2.2
	moon.light_specular = 0.6
	# Телевизор в режиме ожидания почти не светит; включится — зальёт плату цветом.
	tv_light = _dir_light("TVGlow", Color(0.35, 0.45, 1.0), 0.06, Vector3(0.0, -0.22, 1.0), true)
	tv_light.shadow_blur = 2.0
	tv_light.directional_shadow_max_distance = 200.0
	# Холодно-фиолетовый заполняющий со стороны камеры — тени не чёрные, а сиреневые.
	lamp_light = _dir_light("FillViolet", Color(0.55, 0.50, 1.0), 0.45, Vector3(-0.45, -0.6, -0.66), false)
	lamp_light.light_specular = 0.15
	# Свет внутри комнаты (виден на стенах, ёлке и диване в размытом фоне).
	_omni("LampRoom", Vector3(-2150, 760, 1250), Color(1.0, 0.6, 0.3), 1.4, 3200.0)
	_omni("TreeGlow", Vector3(-1850, 600, -2250), Color(1.0, 0.55, 0.35), 0.7, 1500.0)
	_omni("GarlandGlow", Vector3(1500, 1780, -2950), Color(1.0, 0.5, 0.6), 0.6, 1200.0)


func _omni(name_: String, pos: Vector3, color: Color, energy: float, rng: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.name = name_
	o.position = pos
	o.light_color = color
	o.light_energy = energy
	o.omni_range = rng
	o.omni_attenuation = 0.6
	o.shadow_enabled = false
	o.light_volumetric_fog_energy = 0.0
	add_child(o)
	return o


# --- Временная комната (пока нет room.glb) -------------------------------

func _emissive(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func _mesh(mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _build_room_placeholder() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.20, 0.11, 0.06)
	wood.roughness = 0.45
	var table := BoxMesh.new()
	table.size = Vector3(1100, 24, 600)
	_mesh(table, Vector3(150, -7.5 - 12, 60), wood)
	var tv := BoxMesh.new()
	tv.size = Vector3(1440, 810, 40)
	_mesh(tv, Vector3(-150, 480, -2700), _emissive(Color(0.25, 0.32, 0.65), 0.35))
	var win := BoxMesh.new()
	win.size = Vector3(1100, 1400, 20)
	_mesh(win, Vector3(1500, 700, -2950), _emissive(Color(0.16, 0.24, 0.45), 0.5))
	var moon_disc := SphereMesh.new()
	moon_disc.radius = 70
	moon_disc.height = 140
	_mesh(moon_disc, Vector3(1750, 1150, -3100), _emissive(Color(0.9, 0.93, 1.0), 3.0))
	# гирлянда на окне и ёлка — огоньки для боке
	var bulb := SphereMesh.new()
	bulb.radius = 9
	bulb.height = 18
	var cols := [Color(1, 0.45, 0.1), Color(1, 0.8, 0.3), Color(0.3, 0.6, 1), Color(1, 0.2, 0.35), Color(0.4, 1, 0.5)]
	for i in 26:
		var t := float(i) / 25.0
		var p := Vector3(950 + t * 1100, 1380 - sin(t * PI * 3.0) * 60.0 - 40.0, -2930)
		_mesh(bulb, p, _emissive(cols[i % cols.size()], 14.0))
	for i in 60:
		var h := randf()
		var ang := randf() * TAU
		var r := (1.0 - h) * 520.0 + 30.0
		var p := Vector3(-1650 + cos(ang) * r, -420 + h * 1700.0, -2200 + sin(ang) * r)
		_mesh(bulb, p, _emissive(cols[i % cols.size()], 10.0))
