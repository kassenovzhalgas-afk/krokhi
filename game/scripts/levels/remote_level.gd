extends Node3D
## Уровень «Пульт»: плата внутри открытого пульта на журнальном столике.
## Система координат: 1 единица = 1 мм, верх платы — y = 0,
## длинная ось пульта — Z (батарейки на +Z, ИК-светодиод на −Z, телевизор далеко по −Z).
## Геометрию строит Блендер (art/build_remote.py), точки геймплея — data/layout.json.

const LEVEL_GLB := "res://assets/models/remote_level.glb"
const ROOM_GLB := "res://assets/models/room.glb"

var layout: Dictionary = {}
var moon: DirectionalLight3D
var tv_light: DirectionalLight3D
var lamp_light: DirectionalLight3D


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
	_setup_invisible_walls(remote)
	_build_lights()
	_build_reflections()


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
	# Лунный свет из окна справа-спереди: контровой, длинные тени к камере.
	moon = _dir_light("Moon", Color(0.60, 0.70, 1.0), 1.1, Vector3(-0.42, -0.50, 0.76), true)
	moon.light_angular_distance = 0.8
	moon.shadow_blur = 1.2
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.directional_shadow_max_distance = 260.0
	moon.light_volumetric_fog_energy = 1.6
	moon.light_specular = 0.22
	# Телевизор в режиме ожидания почти не светит; включится — зальёт плату цветом.
	tv_light = _dir_light("TVGlow", Color(0.35, 0.45, 1.0), 0.06, Vector3(0.0, -0.22, 1.0), true)
	tv_light.shadow_blur = 2.0
	tv_light.directional_shadow_max_distance = 200.0
	# Тёплый торшер сзади-слева — заполняющий свет.
	lamp_light = _dir_light("LampGlow", Color(1.0, 0.60, 0.30), 0.32, Vector3(0.55, -0.42, -0.72), false)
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
