extends Node3D
## Уровень «Пульт»: плата внутри открытого пульта на журнальном столике.
## Система координат: 1 единица = 1 мм, верх платы — y = 0,
## длинная ось пульта — Z (батарейки на +Z, ИК-светодиод на −Z, телевизор далеко по −Z).

const BOARD_LEN := 150.0
const BOARD_W := 42.0
const BOARD_T := 1.6


func _ready() -> void:
	_build_placeholder()
	_build_lights()


func spawn_point() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), Vector3(-6, 0.2, 62))


func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
		mi.add_child(body)
	return mi


func _cyl(r: float, h: float, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	body.add_child(cs)
	mi.add_child(body)


func _build_placeholder() -> void:
	var pcb := _mat(Color(0.02, 0.2, 0.1), 0.3)
	pcb.clearcoat_enabled = true
	pcb.clearcoat = 0.6
	pcb.clearcoat_roughness = 0.15
	_box(Vector3(BOARD_W, BOARD_T, BOARD_LEN), Vector3(0, -BOARD_T * 0.5, 0), pcb)
	var case_mat := _mat(Color(0.05, 0.05, 0.055), 0.55)
	_box(Vector3(BOARD_W + 6, 2, BOARD_LEN + 60), Vector3(0, -7, 20), case_mat)
	_box(Vector3(2, 14, BOARD_LEN + 60), Vector3(BOARD_W * 0.5 + 2, 0, 20), case_mat)
	_box(Vector3(2, 14, BOARD_LEN + 60), Vector3(-BOARD_W * 0.5 - 2, 0, 20), case_mat)
	var cap := _mat(Color(0.05, 0.12, 0.35), 0.35)
	_cyl(3.15, 11, Vector3(-14, 5.5, 20), cap)
	_box(Vector3(6.35, 3.3, 19.3), Vector3(8, 1.65 + 0.6, 5), _mat(Color(0.03, 0.03, 0.03), 0.45))
	var table := _mat(Color(0.25, 0.14, 0.07), 0.5)
	_box(Vector3(1200, 20, 700), Vector3(0, -18, 0), table, false)
	var tv := _mat(Color(0.1, 0.1, 0.1), 0.2)
	tv.emission_enabled = true
	tv.emission = Color(0.25, 0.4, 1.0)
	tv.emission_energy_multiplier = 1.5
	_box(Vector3(1300, 750, 30), Vector3(0, 600, -2600), tv, false)


func _build_lights() -> void:
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.62, 0.72, 1.0)
	moon.light_energy = 0.9
	moon.shadow_enabled = true
	moon.light_angular_distance = 0.6
	moon.directional_shadow_max_distance = 220.0
	moon.rotation_degrees = Vector3(-38, -62, 0)
	add_child(moon)

	var lamp := DirectionalLight3D.new()
	lamp.name = "LampGlow"
	lamp.light_color = Color(1.0, 0.62, 0.32)
	lamp.light_energy = 0.35
	lamp.shadow_enabled = false
	lamp.rotation_degrees = Vector3(-24, 128, 0)
	add_child(lamp)
