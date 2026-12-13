class_name DeviceLevel
extends Node3D
## Отсек для починки (все устройства, кроме пульта): плата-пол 128 x 128 мм, стенки и потолок корпуса
## и набор деталей (art/build_devkit.py -> devkit.glb). Масштаб как у пульта: 1 единица = 1 мм.
## Детали конкретного устройства расставляет DeviceRepair через part().

const GLB := "res://assets/models/devkit.glb"
const HALF := 64.0

## маска платы, корпус, ключевой свет, цветной заполняющий
const THEMES := {
	"flashlight": [Color(0.06, 0.16, 0.42), Color(0.95, 0.5, 0.16), Color(1.0, 0.78, 0.52), Color(0.35, 0.5, 1.0)],
	"nightlight": [Color(0.06, 0.07, 0.3), Color(0.55, 0.4, 0.92), Color(0.8, 0.66, 1.0), Color(0.3, 0.8, 1.0)],
	"lamp": [Color(0.04, 0.3, 0.16), Color(0.22, 0.64, 0.66), Color(1.0, 0.84, 0.6), Color(0.4, 0.9, 0.8)],
	"speaker": [Color(0.42, 0.05, 0.07), Color(0.2, 0.2, 0.25), Color(1.0, 0.55, 0.45), Color(0.65, 0.42, 1.0)],
	"rc": [Color(0.09, 0.09, 0.11), Color(0.96, 0.74, 0.12), Color(1.0, 0.84, 0.52), Color(0.4, 0.7, 1.0)],
	"console": [Color(0.05, 0.05, 0.08), Color(0.24, 0.26, 0.33), Color(0.62, 0.74, 1.0), Color(1.0, 0.35, 0.72)],
	"garland": [Color(0.36, 0.06, 0.3), Color(0.2, 0.52, 0.32), Color(1.0, 0.62, 0.52), Color(0.5, 1.0, 0.62)],
	"clock": [Color(0.07, 0.3, 0.34), Color(0.93, 0.88, 0.8), Color(1.0, 0.88, 0.7), Color(0.4, 0.8, 1.0)],
}

var id := ""
var proto := {}
var key_light: DirectionalLight3D
var fill_light: DirectionalLight3D
var accents: Array[OmniLight3D] = []
var _kit: Node3D
var _t := 0.0


func _init(device_id := "") -> void:
	id = device_id


func _ready() -> void:
	_kit = (load(GLB) as PackedScene).instantiate() as Node3D
	_kit.name = "Bay"
	add_child(_kit)
	MaterialLibrary.apply(_kit)
	for n in _kit.get_children():
		var nm := String(n.name)
		if nm.begins_with("K_"):
			_kit.remove_child(n)
			proto[nm.substr(2)] = n
	var th: Array = THEMES.get(id, THEMES["flashlight"])
	_tint(_kit, "dk_mask", _pcb_material(th[0]))
	_tint(_kit, "dk_shell", _shell_material(th[1]))
	for n in _kit.find_children("*", "MeshInstance3D", true, false):
		var nm := String(n.name)
		if nm.begins_with("BAY_Walls") or nm.begins_with("BAY_Ceiling"):
			(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_lights(th)
	var probe := ReflectionProbe.new()
	probe.name = "BayReflections"
	probe.position = Vector3(0, 30, 0)
	probe.size = Vector3(132, 66, 132)
	probe.box_projection = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(probe)
	Fx.dust(self, Vector3(0, 22, 0), Vector3(56, 20, 56), 150)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for p in proto.values():
			if is_instance_valid(p):
				(p as Node).free()


func _process(delta: float) -> void:
	_t += delta
	# живой свет: заполняющие огоньки чуть «дышат»
	for i in accents.size():
		var l := accents[i]
		l.light_energy = l.get_meta("base", 1.0) * (0.85 + 0.15 * sin(_t * 1.3 + i * 1.7))


func spawn_point() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.2, 45))


# ------------------------------------------------------------------ детали

## Копия детали K_<name> из набора: на позиции pos, повёрнута на yaw (градусы) вокруг Y.
func part(name_: String, pos := Vector3.ZERO, yaw := 0.0, scale_ := 1.0) -> Node3D:
	var src: Node3D = proto.get(name_)
	if src == null:
		push_warning("devkit: нет детали " + name_)
		var n := Node3D.new()
		add_child(n)
		return n
	var n := src.duplicate() as Node3D
	n.name = name_
	n.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)).scaled(Vector3.ONE * scale_), pos)
	add_child(n)
	# Размеры неподвижных опор из art/build_devkit.py. Сменные детали
	# перелетают над игроком, поэтому не получают неподвижную стенку.
	match name_:
		"pedestal":
			_pedestal_base(pos)
		"switch_contacts":
			# Две пружины с проходимой щелью между ними.
			for side in [-1.0, 1.0]:
				block(n.transform * Vector3(side * 6.2, 1.6, 0), Vector3(3, 3.2, 5) * scale_, yaw)
		"chip555":
			block(n.transform * Vector3(0, 1.9, 0), Vector3(10, 3.8, 7.8) * scale_, yaw)
		"regulator":
			block(n.transform * Vector3(0, 6, 0), Vector3(10, 12, 4.5) * scale_, yaw)
			block(n.transform * Vector3(0, 15.25, -1.6), Vector3(10, 6.5, 1.3) * scale_, yaw)
		"crystal":
			block(n.transform * Vector3(0, 2.2, 0), Vector3(11, 4.4, 4.6) * scale_, yaw)
		"buzzer":
			cylinder_block(n.transform * Vector3(0, 2.5, 0), 6.0 * scale_, 5.0 * scale_)
	return n


## Пологая кромка позволяет взойти на подставку обычным шагом.
func _pedestal_base(pos: Vector3) -> void:
	var vertices := PackedVector3Array()
	for i in 24:
		var edge := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0)
		vertices.append(edge * 3.55)
		vertices.append(edge * 2.9 + Vector3.UP * 0.45)
	var hull := ConvexPolygonShape3D.new()
	hull.points = vertices
	var cs := CollisionShape3D.new()
	cs.shape = hull
	var base := StaticBody3D.new()
	base.position = pos
	base.add_child(cs)
	add_child(base)


## Невидимое препятствие (коробка) — чтобы герой не проходил сквозь крупные детали.
func block(center: Vector3, size: Vector3, yaw := 0.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	# Вносим форму в физический мир сразу на месте. Иначе при входе
	# в отсек блок батарей успевает вытолкнуть героя к задней стенке.
	b.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), center)
	add_child(b)
	return b


func cylinder_block(center: Vector3, r: float, h: float) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = r
	c.height = h
	cs.shape = c
	b.add_child(cs)
	b.position = center
	add_child(b)
	return b


## Подпись в мире (всегда лицом к камере).
func label(text: String, pos: Vector3, size := 64, col := Color(1, 0.96, 0.88), pixel := 0.03, billboard := true) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UiKit.toy(0.6)
	l.font_size = size
	l.outline_size = int(size * 0.22)
	l.outline_modulate = Color(0.1, 0.05, 0.16, 0.95)
	l.modulate = col
	l.pixel_size = pixel
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	l.double_sided = true
	l.no_depth_test = false
	l.render_priority = 2
	add_child(l)
	l.position = pos
	return l


## Провод в изоляции по точкам (гладкий сплайн Катмулла — Рома).
func wire(points: PackedVector3Array, radius := 0.7, col := Color(0.6, 0.04, 0.03)) -> MeshInstance3D:
	var pts := _smooth(points, 6)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 10
	var rings: Array = []
	var up := Vector3.UP
	for i in pts.size():
		var t: Vector3
		if i == 0:
			t = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			t = (pts[i] - pts[i - 1]).normalized()
		else:
			t = (pts[i + 1] - pts[i - 1]).normalized()
		if absf(t.dot(up)) > 0.95:
			up = Vector3.RIGHT
		var n := t.cross(up).normalized()
		var b := n.cross(t).normalized()
		up = b
		var ring: Array = []
		for j in sides:
			var a := TAU * j / sides
			var d := n * cos(a) + b * sin(a)
			ring.append([pts[i] + d * radius, d])
		rings.append(ring)
	for i in rings.size() - 1:
		for j in sides:
			var j1 := (j + 1) % sides
			var q := [rings[i][j], rings[i][j1], rings[i + 1][j1], rings[i + 1][j]]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[k][1])
				st.add_vertex(q[k][0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.32
	m.clearcoat_enabled = true
	m.clearcoat = 0.4
	mi.material_override = m
	add_child(mi)
	return mi


func _smooth(p: PackedVector3Array, steps: int) -> PackedVector3Array:
	if p.size() < 3:
		return p
	var out := PackedVector3Array()
	for i in p.size() - 1:
		var p0 := p[maxi(i - 1, 0)]
		var p1 := p[i]
		var p2 := p[i + 1]
		var p3 := p[mini(i + 2, p.size() - 1)]
		for s in steps:
			var t := float(s) / steps
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(p[p.size() - 1])
	return out


## Светящаяся сердцевина детали («dk_led_core»): своя копия материала на экземпляр.
func set_core(node: Node3D, col: Color, energy: float) -> void:
	for mi in _meshes(node):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null or src.resource_name != "dk_led_core":
				continue
			var m := mi.get_surface_override_material(i) as StandardMaterial3D
			if m == null or not m.has_meta("core"):
				m = StandardMaterial3D.new()
				m.set_meta("core", true)
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mi.set_surface_override_material(i, m)
			m.albedo_color = col.lerp(Color.WHITE, 0.35) * (0.25 + minf(energy, 1.0) * 0.75)
			m.emission_enabled = energy > 0.0
			m.emission = col
			m.emission_energy_multiplier = energy * 6.0


## Перекрасить один материал детали (например, корпус динамика стал красным от перегрева).
func tint_part(node: Node3D, mat_name: String, m: Material) -> void:
	for mi in _meshes(node):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src and src.resource_name == mat_name:
				mi.set_surface_override_material(i, m)


func _meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		out.append(node as MeshInstance3D)
	for c in node.find_children("*", "MeshInstance3D", true, false):
		if (c as MeshInstance3D).mesh:
			out.append(c as MeshInstance3D)
	return out


func omni(pos: Vector3, col: Color, energy: float, rng: float, shadows := false) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.light_color = col
	o.light_energy = energy
	o.omni_range = rng
	o.omni_attenuation = 1.2
	o.shadow_enabled = shadows
	o.light_volumetric_fog_energy = 1.5
	add_child(o)
	o.position = pos
	return o


func spot(pos: Vector3, dir: Vector3, col: Color, energy: float, rng: float, angle: float) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.light_color = col
	s.light_energy = energy
	s.spot_range = rng
	s.spot_angle = angle
	s.spot_attenuation = 0.9
	s.shadow_enabled = true
	s.light_volumetric_fog_energy = 3.0
	add_child(s)
	s.position = pos
	s.basis = Basis.looking_at(dir.normalized(), Vector3.UP if absf(dir.normalized().y) < 0.95 else Vector3.FORWARD)
	return s


## Звёздное небо ночника-проектора: звёздочки на потолке и верхней половине стен.
## Яркость — параметр шейдера «power» (0 — не видно), каждая звезда мерцает в своём ритме.
func star_field(n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm.mesh = q
	mm.instance_count = n
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var tints := [Color(1.0, 1.0, 1.0), Color(0.75, 0.85, 1.0), Color(1.0, 0.9, 0.65), Color(0.85, 0.75, 1.0)]
	for i in n:
		var s := rng.randf_range(1.2, 3.6) * (2.2 if rng.randf() < 0.08 else 1.0)
		var b := Basis.IDENTITY
		var p := Vector3.ZERO
		var r := rng.randf()
		if r < 0.5:
			b = Basis(Vector3.RIGHT, PI * 0.5)
			p = Vector3(rng.randf_range(-60, 60), 60.6, rng.randf_range(-60, 60))
		else:
			var side := rng.randi() % 4
			var u := rng.randf_range(-60, 60)
			var y := rng.randf_range(24, 58)
			match side:
				0:
					p = Vector3(u, y, -62.6)
				1:
					b = Basis(Vector3.UP, PI)
					p = Vector3(u, y, 62.6)
				2:
					b = Basis(Vector3.UP, PI * 0.5)
					p = Vector3(-62.6, y, u)
				_:
					b = Basis(Vector3.UP, -PI * 0.5)
					p = Vector3(62.6, y, u)
		mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * s), p))
		var c: Color = tints[rng.randi() % tints.size()]
		c.a = rng.randf()
		mm.set_instance_color(i, c)
	var mi := MultiMeshInstance3D.new()
	mi.name = "StarField"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D tex : source_color, filter_linear;
uniform float power = 0.0;
void fragment() {
	vec4 t = texture(tex, UV);
	float tw = 0.55 + 0.45 * sin(TIME * (1.3 + COLOR.a * 2.2) + COLOR.a * 40.0);
	ALBEDO = COLOR.rgb * t.rgb * 2.6 * power * tw;
	ALPHA = t.a * power;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tex", star_sprite())
	mi.material_override = m
	add_child(mi)
	return mi


## Звёздочка: мягкая точка с четырьмя лучами.
static func star_sprite() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5) / (n * 0.5)
			var core := pow(clampf(1.0 - d.length() * 2.6, 0.0, 1.0), 2.0)
			var halo := pow(clampf(1.0 - d.length(), 0.0, 1.0), 4.0) * 0.45
			var rays := exp(-absf(d.x) * 26.0) * pow(clampf(1.0 - absf(d.y), 0.0, 1.0), 3.0) \
				+ exp(-absf(d.y) * 26.0) * pow(clampf(1.0 - absf(d.x), 0.0, 1.0), 3.0)
			var a := clampf(core + halo + rays * 0.8, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Текстура для проектора звёзд ночника (как в детской, только звёзд больше).
static func star_texture() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	for i in 110:
		var c := Vector2(rng.randf_range(8, 248), rng.randf_range(8, 248))
		var r := rng.randf_range(1.0, 3.4)
		for y in range(int(c.y - r - 1), int(c.y + r + 2)):
			for x in range(int(c.x - r - 1), int(c.x + r + 2)):
				if x < 0 or y < 0 or x > 255 or y > 255:
					continue
				var a := clampf(1.0 - Vector2(x, y).distance_to(c) / r, 0.0, 1.0)
				if a > 0.0:
					var old := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(maxf(old.r, a * 0.85), maxf(old.g, a * 0.9), maxf(old.b, a), 1))
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ вид

func _tint(root: Node, key: String, m: Material) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if inst.mesh == null:
			continue
		for i in inst.mesh.get_surface_count():
			var src := inst.mesh.surface_get_material(i)
			if src and src.resource_name == key:
				inst.set_surface_override_material(i, m)


func _pcb_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.5
	m.metallic_specular = 0.45
	m.clearcoat_enabled = true
	m.clearcoat = 0.35
	m.clearcoat_roughness = 0.45
	m.normal_enabled = true
	m.normal_texture = MaterialLibrary.noise_normal(0.35, 0.25, 4)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.05, 0.05, 0.05)
	return m


func _shell_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.62
	m.metallic_specular = 0.4
	m.normal_enabled = true
	m.normal_texture = MaterialLibrary.noise_normal(0.6, 0.35, 9)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.08, 0.08, 0.08)
	m.rim_enabled = true
	m.rim = 0.25
	return m


func _build_lights(th: Array) -> void:
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyWarm"
	key_light.light_color = th[2]
	key_light.light_energy = 2.3
	key_light.light_specular = 0.55
	key_light.shadow_enabled = true
	key_light.shadow_blur = 1.4
	key_light.light_angular_distance = 1.2
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key_light.directional_shadow_max_distance = 160.0
	key_light.light_volumetric_fog_energy = 1.6
	add_child(key_light)
	# свет сбоку-спереди: тени ложатся вглубь отсека, блика солнца в лаке платы не видно
	key_light.basis = Basis.looking_at(Vector3(-0.55, -0.62, -0.42).normalized(), Vector3.UP)
	fill_light = DirectionalLight3D.new()
	fill_light.name = "Fill"
	fill_light.light_color = th[3]
	fill_light.light_energy = 0.42
	fill_light.light_specular = 0.2
	add_child(fill_light)
	fill_light.basis = Basis.looking_at(Vector3(0.5, -0.55, 0.66).normalized(), Vector3.UP)
	var corners := [Vector3(-52, 40, -52), Vector3(52, 40, -52), Vector3(-52, 40, 52), Vector3(52, 40, 52)]
	for i in corners.size():
		var c: Color = th[3] if i % 2 == 0 else th[2]
		var o := omni(corners[i], c, 0.9, 70.0)
		o.set_meta("base", 0.9)
		accents.append(o)
