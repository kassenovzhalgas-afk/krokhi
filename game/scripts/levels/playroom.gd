class_name Playroom
extends Node3D
## Детская ночью — открытый мир «КРОХИ». Масштаб: 1 единица = 1 см (кроха ростом 2,3 см).
## Геометрию строит Блендер (art/build_playroom.py), точки геймплея и пути — data/playroom.json.
## Здесь: свет (луна в окно, гирлянды, неон, лампы), «живые» мелочи (часы, поезд, огоньки)
## и включение починенных устройств.

const GLB := "res://assets/models/playroom.glb"
const DATA := "res://data/playroom.json"

const MOON_DIR := Vector3(-0.22, -0.70, 0.68)
const CEILING_LAYER := 1 << 10

var data := {}
var marks := {}
var paths := {}
var room: Node3D
## Подвижные детали: «LID_remote» → узел DYN_LID_remote (крышки, поезд, экскаватор…).
var dyn := {}
var dyn_rest := {}

var moon: DirectionalLight3D
var tv_light: SpotLight3D
var desk_light: SpotLight3D
var flash_light: SpotLight3D
var proj_light: SpotLight3D
var garland_lights: Array[OmniLight3D] = []
var lights: Array[Light3D] = []
var lcd: Label3D

## Поезд: длина пути, где сейчас паровоз (дуговая координата), скорость, стоянка.
var train_len := 0.0
var train_s := 0.0
var train_speed := 13.0
var train_wait := 0.0
var train_running := true
var _train_pts: PackedVector3Array
var _train_acc: PackedFloat32Array

var tv_on := false
var _tv_t := 0.0
var _t := 0.0
var _live := {}
var _buzz_t := 5.0
var _flicker := 0.0
var fixed := {}
var _fairy_i := 0


func _ready() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	marks = data["marks"]
	paths = data["paths"]
	room = (load(GLB) as PackedScene).instantiate()
	room.name = "Room"
	add_child(room)
	MaterialLibrary.apply(room)
	for n in room.find_children("DYN_*", "", true, false):
		var key := String(n.name).substr(4)
		dyn[key] = n
		dyn_rest[key] = (n as Node3D).transform
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		# небо, город и ветка за окном не должны заслонять лунный свет
		if nm.begins_with("PR_Outside") or nm.begins_with("PR_WindowGlass") or nm.begins_with("PR_Curtains"):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nm.begins_with("PR_Outside"):
			(mi as MeshInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		# потолок — на своём слое: тень от него даёт только луна, «верхний» мягкий свет проходит
		if nm.begins_with("PR_Ceiling"):
			(mi as MeshInstance3D).layers = CEILING_LAYER
	for n in room.find_children("L_*", "", true, false):
		_spawn_light(n as Node3D)
	_setup_covers()
	_build_lights()
	_build_probe()
	_setup_train()
	_setup_live()
	_setup_clock_lcd()


## Коллизия следует за шарниром детали, в том числе при открытой крышке.
func attach_box(part: Node3D, size: Vector3, offset: Vector3, yaw := 0.0) -> void:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), offset)
	body.add_child(cs)
	part.add_child(body)


func _setup_covers() -> void:
	var remote := mark("dev_remote")
	if remote.has("lid_box") and dyn.has("LID_remote"):
		var size := _v(remote["lid_box"])
		var yaw := deg_to_rad(float(remote["yaw"]))
		var offset := Basis(Vector3.UP, yaw) * Vector3(-2.5, size.y / 2.0, 0)
		attach_box(dyn["LID_remote"], size, offset, yaw)
	if dyn.has("LID_flashlight"):
		attach_box(dyn["LID_flashlight"], Vector3(2.16, 3.9, 3.8), Vector3(0.1, 0, 0))


# --- Данные -------------------------------------------------------------------

func mark(key: String) -> Dictionary:
	return marks.get(key, {})


func mark_pos(key: String) -> Vector3:
	var m: Dictionary = marks.get(key, {})
	if m.is_empty():
		return Vector3.ZERO
	return to_global(_v(m["pos"]))


func v(a) -> Vector3:
	return to_global(_v(a))


func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func path_points(key: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in paths.get(key, []):
		out.append(to_global(_v(p)))
	return out


func spawn_point() -> Transform3D:
	var m := mark("spawn")
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(m.get("yaw", 180.0)))), mark_pos("spawn") + Vector3(0, 0.2, 0))


# --- Свет ---------------------------------------------------------------------

func _build_lights() -> void:
	# Луна светит в окно: косой голубой луч с тенью рамы на полу и ковре.
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.62, 0.68, 1.0)
	moon.light_energy = 3.4
	moon.shadow_enabled = true
	moon.shadow_blur = 1.4
	moon.light_angular_distance = 0.8
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.directional_shadow_max_distance = 650.0
	moon.directional_shadow_split_1 = 0.06
	moon.directional_shadow_split_2 = 0.18
	moon.directional_shadow_split_3 = 0.45
	moon.light_volumetric_fog_energy = 1.4
	moon.light_specular = 0.7
	add_child(moon)
	moon.basis = Basis.looking_at(MOON_DIR.normalized(), Vector3.UP)
	# Телевизор: в режиме ожидания чуть-чуть синит комнату, включится — зальёт мультиком.
	tv_light = SpotLight3D.new()
	tv_light.name = "TVLight"
	tv_light.light_color = Color(0.32, 0.45, 1.0)
	tv_light.light_energy = 0.6
	tv_light.spot_range = 420.0
	tv_light.spot_angle = 68.0
	tv_light.spot_attenuation = 0.9
	tv_light.shadow_enabled = false
	tv_light.light_volumetric_fog_energy = 0.6
	add_child(tv_light)
	tv_light.position = mark_pos("tv_screen") + Vector3(0, 0, -3)
	tv_light.look_at(tv_light.position + Vector3(0, -0.18, -1), Vector3.UP)
	# Тёплый «уют» у лагеря крох: светит костёр-светодиод и угол у телевизора.
	var camp := _omni("CampWarm", mark_pos("camp") + Vector3(4, 16, -6), Color(1.0, 0.52, 0.22), 2.6, 110.0, 0.3)
	camp.shadow_enabled = true
	camp.shadow_blur = 2.5
	camp.shadow_normal_bias = 1.2
	# Мягкая заливка — тени в комнате не чёрные, а сиреневые.
	_omni("FillViolet", Vector3(20, 170, 60), Color(0.62, 0.45, 1.0), 0.4, 430.0, 0.0, 0.7)
	# Отражённая луна на полу подсвечивает потолок и стену с окном.
	_omni("MoonBounce", Vector3(-10, 30, 10), Color(0.5, 0.55, 1.0), 0.4, 260.0, 0.0, 0.9)
	# Тёплый угол у кровати и стола: гирлянда над изголовьем и неон добавляют оранжевого.
	var bw := _omni("BedWarm", Vector3(-130, 110, -120), Color(1.0, 0.55, 0.28), 1.6, 150.0, 0.2)
	bw.shadow_enabled = true
	bw.shadow_blur = 3.0
	var ns := _omni("NeonSpill", Vector3(150, 120, -45), Color(1.0, 0.42, 0.2), 1.8, 170.0, 0.25)
	ns.shadow_enabled = true
	ns.shadow_blur = 3.0
	# Мягкий «свет с неба» строго сверху: у каждой вещи и у крохи под ногами есть тень —
	# так видно, куда приземлишься (как в платформерах).
	var sky := DirectionalLight3D.new()
	sky.name = "SoftTop"
	sky.light_color = Color(0.55, 0.5, 0.95)
	sky.light_energy = 0.75
	sky.light_specular = 0.1
	sky.shadow_enabled = true
	sky.shadow_blur = 2.2
	sky.light_angular_distance = 6.0
	sky.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sky.directional_shadow_max_distance = 360.0
	sky.directional_shadow_split_1 = 0.2
	sky.shadow_caster_mask = 0xFFFFF & ~CEILING_LAYER
	sky.light_volumetric_fog_energy = 0.0
	# Браузер: жёсткая тень сверху темнее мягкой из Forward+ (замер 14.12: 87,7 против 87,1).
	sky.set_meta("compat_shadow_opacity", 0.46)
	add_child(sky)
	sky.basis = Basis.looking_at(Vector3(0.05, -1.0, 0.08).normalized(), Vector3.FORWARD)
	# Лампа на столе (сломана — не горит), фонарик под кроватью, ночник-проектор.
	desk_light = _spot("DeskLamp", Vector3.ZERO, Color(1.0, 0.78, 0.5), 0.0, 140.0, 46.0)
	var dl := mark("dev_lamp")
	if not dl.is_empty():
		desk_light.position = v(dl["head"])
		desk_light.look_at(desk_light.position + Vector3(-0.25, -1, 0.12), Vector3.UP)
		desk_light.shadow_enabled = true
	flash_light = _spot("Flashlight", Vector3.ZERO, Color(1.0, 0.93, 0.78), 0.0, 260.0, 18.0)
	var fl := mark("dev_flashlight")
	if not fl.is_empty():
		flash_light.position = v(fl["beam"])
		flash_light.look_at(flash_light.position + _v(fl["beam_dir"]) + Vector3(0, 0.12, 0), Vector3.UP)
		flash_light.shadow_enabled = true
	proj_light = _spot("StarProjector", Vector3.ZERO, Color(1.0, 0.86, 0.55), 0.0, 260.0, 80.0)
	var nl := mark("dev_nightlight")
	if not nl.is_empty():
		proj_light.position = v(nl["proj"])
		proj_light.look_at(proj_light.position + Vector3(0.01, 1, 0), Vector3.FORWARD)
		proj_light.light_projector = _star_projector()
		proj_light.spot_attenuation = 0.3
	# Гирлянда на окне: огоньки появятся после починки.
	var gw := mark("dev_garland")
	for i in 5:
		var t := float(i) / 4.0
		var p := Vector3(lerpf(-28.0, 88.0, t), 208.0, -146.0)
		var o := _omni("Garland%d" % i, p, PlayroomMaterials.GARLAND.values()[i], 0.0, 60.0, 0.4)
		garland_lights.append(o)


func _omni(name_: String, pos: Vector3, color: Color, energy: float, rng: float, fog := 0.25, att := 1.2) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.name = name_
	o.light_color = color
	o.light_energy = energy
	o.omni_range = rng
	o.omni_attenuation = att
	o.shadow_enabled = false
	o.light_volumetric_fog_energy = fog
	o.light_specular = 0.35
	add_child(o)
	o.position = pos
	o.set_meta("base_energy", energy)
	return o


func _spot(name_: String, pos: Vector3, color: Color, energy: float, rng: float, angle: float) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.name = name_
	s.light_color = color
	s.light_energy = energy
	s.spot_range = rng
	s.spot_angle = angle
	s.spot_attenuation = 0.8
	s.spot_angle_attenuation = 1.4
	s.light_volumetric_fog_energy = 1.0
	add_child(s)
	s.position = pos
	return s


## Пустышка «L_<вид>_<r>_<g>_<b>_<энергия*100>_<радиус*10>_<имя>_<№>» -> лампа.
func _spawn_light(n: Node3D) -> void:
	var t := String(n.name).split("_")
	if t.size() < 8:
		return
	var col := Color(t[2].to_float() / 100.0, t[3].to_float() / 100.0, t[4].to_float() / 100.0)
	var energy := t[5].to_float() / 100.0
	var rng := t[6].to_float() / 10.0
	var tag := t[7]
	var l: Light3D
	if t[1] == "spot":
		return   # лампы-прожекторы ставит _build_lights (они включаются после починки)
	if tag == "fairy":
		# гирлянда на изголовье: каждая третья лампочка светит за троих (свет мягче и дешевле)
		_fairy_i += 1
		if _fairy_i % 3 != 1:
			return
	var om := OmniLight3D.new()
	om.omni_range = rng
	om.omni_attenuation = 1.3
	l = om
	l.name = "Lamp_" + tag
	l.light_color = col
	l.light_energy = energy * (1.2 if tag == "fairy" else 2.2)
	om.omni_range = rng * (1.0 if tag == "fairy" else 1.4)
	l.light_specular = 0.35
	l.shadow_enabled = false
	l.light_volumetric_fog_energy = 0.5
	add_child(l)
	l.global_position = n.global_position
	l.set_meta("base_energy", l.light_energy)
	l.set_meta("tag", tag)
	lights.append(l)


func _build_probe() -> void:
	var probe := ReflectionProbe.new()
	probe.name = "RoomReflections"
	probe.position = Vector3(0, 90, 0)
	probe.size = Vector3(366, 256, 306)
	probe.origin_offset = Vector3(0, -60, 0)
	probe.box_projection = true
	probe.interior = true
	probe.max_distance = 900.0
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.8
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.16, 0.13, 0.3)
	probe.ambient_color_energy = 0.5
	add_child(probe)


## Картинка для ночника-проектора: звёзды и месяц на тёмном.
func _star_projector() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 70:
		var c := Vector2(rng.randf_range(10, 246), rng.randf_range(10, 246))
		var r := rng.randf_range(1.2, 3.6)
		for y in range(int(c.y - r - 1), int(c.y + r + 2)):
			for x in range(int(c.x - r - 1), int(c.x + r + 2)):
				if x < 0 or y < 0 or x > 255 or y > 255:
					continue
				var d := Vector2(x, y).distance_to(c)
				var a := clampf(1.0 - d / r, 0.0, 1.0)
				if a > 0.0:
					var old := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(maxf(old.r, a), maxf(old.g, a * 0.9), maxf(old.b, a * 0.6), 1))
	# месяц
	for y in 256:
		for x in 256:
			var p := Vector2(x, y)
			if p.distance_to(Vector2(70, 80)) < 26.0 and p.distance_to(Vector2(84, 72)) > 24.0:
				img.set_pixel(x, y, Color(1, 0.92, 0.6, 1))
	return ImageTexture.create_from_image(img)


# --- Живая комната ----------------------------------------------------------

func _setup_live() -> void:
	for key in ["pr_fairy_warm", "pr_neon_orange", "pr_neon_pink", "pr_glow_star", "pr_camp_fire", "pr_led_red",
			"pr_led_green", "pr_beacon_orange", "pr_ps_glow"]:
		var m := MaterialLibrary.get_material(key) as StandardMaterial3D
		if m:
			_live[key] = [m, m.emission_energy_multiplier]
	Fx.dust(self, Vector3(20, 110, -20), Vector3(300, 200, 260))


func _live_set(key: String, k: float) -> void:
	var e = _live.get(key)
	if e:
		(e[0] as StandardMaterial3D).emission_energy_multiplier = float(e[1]) * k


func _process(delta: float) -> void:
	_t += delta
	_update_clock()
	_update_train(delta)
	_update_tv(delta)
	var k := 1.0
	_buzz_t -= delta
	if _buzz_t <= 0.0:
		_buzz_t = randf_range(6.0, 13.0)
		_flicker = 0.18
	if _flicker > 0.0:
		_flicker -= delta
		k = 0.15 if randf() < 0.5 else 1.0
	_live_set("pr_neon_orange", k)
	_live_set("pr_neon_pink", k * (0.9 + 0.1 * sin(_t * 3.0)))
	_live_set("pr_fairy_warm", 0.75 + 0.25 * sin(_t * 1.7) * sin(_t * 0.6 + 1.0))
	_live_set("pr_glow_star", 0.75 + 0.25 * sin(_t * 0.5))
	var fire := 0.75 + 0.15 * sin(_t * 13.0) + 0.1 * sin(_t * 29.0 + 1.0)
	_live_set("pr_camp_fire", fire)
	_live_set("pr_led_red", 1.0 if fmod(_t, 1.4) < 0.7 else 0.1)
	_live_set("pr_led_green", 0.5 + 0.5 * (0.5 + 0.5 * sin(_t * 2.0)))
	_live_set("pr_beacon_orange", 0.4 + 2.6 * maxf(0.0, sin(_t * 5.0)))
	for l in lights:
		var tag: String = l.get_meta("tag", "")
		var be: float = l.get_meta("base_energy")
		match tag:
			"neon", "neon2":
				l.light_energy = be * k
			"campfire":
				l.light_energy = be * fire
			"fairy":
				l.light_energy = be * (0.8 + 0.2 * sin(_t * 1.7))
			"lava":
				l.light_energy = be * (0.85 + 0.15 * sin(_t * 0.7))
	if fixed.get("garland", false):
		_update_garland()


func _update_clock() -> void:
	var h: Node3D = dyn.get("CLOCK_H")
	if h == null:
		return
	var tm := Time.get_time_dict_from_system()
	var sec := float(tm["second"]) + fmod(Time.get_ticks_msec() / 1000.0, 1.0)
	var mins := float(tm["minute"]) + sec / 60.0
	var hrs := fmod(float(tm["hour"]), 12.0) + mins / 60.0
	h.rotation.z = hrs / 12.0 * TAU
	(dyn["CLOCK_M"] as Node3D).rotation.z = mins / 60.0 * TAU
	# секундная — тикает рывками
	(dyn["CLOCK_S"] as Node3D).rotation.z = floorf(sec) / 60.0 * TAU


func _setup_clock_lcd() -> void:
	var d := mark("dev_clock")
	if d.is_empty():
		return
	lcd = Label3D.new()
	lcd.name = "AlarmLCD"
	lcd.text = "--:--"
	lcd.font = load("res://assets/fonts/Montserrat-Black.ttf")
	lcd.font_size = 96
	lcd.pixel_size = 0.03
	lcd.modulate = Color(1.0, 0.18, 0.12)
	lcd.outline_size = 0
	lcd.shaded = false
	lcd.double_sided = false
	add_child(lcd)
	lcd.position = v(d["lcd"]) + Vector3(0.05, 0, 0)
	lcd.rotation.y = deg_to_rad(float(d["yaw"]))


# --- Поезд --------------------------------------------------------------------

func _setup_train() -> void:
	_train_pts = path_points("train")
	if _train_pts.size() < 3:
		train_running = false
		return
	_train_acc = PackedFloat32Array([0.0])
	for i in range(1, _train_pts.size() + 1):
		var a := _train_pts[i - 1]
		var b := _train_pts[i % _train_pts.size()]
		_train_acc.append(_train_acc[i - 1] + a.distance_to(b))
	train_len = _train_acc[_train_acc.size() - 1]
	# паровоз начинает у станции
	train_s = _closest_s(mark_pos("station"))
	_place_train()


func _closest_s(p: Vector3) -> float:
	var best := 1e9
	var bs := 0.0
	for i in _train_pts.size():
		var d := _train_pts[i].distance_squared_to(p)
		if d < best:
			best = d
			bs = _train_acc[i]
	return bs


## Точка и касательная пути на дуговой координате s (кольцо).
func train_at(s: float) -> Array:
	s = fposmod(s, train_len)
	var lo := 0
	var hi := _train_acc.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if _train_acc[mid] <= s:
			lo = mid
		else:
			hi = mid
	var a := _train_pts[lo % _train_pts.size()]
	var b := _train_pts[(lo + 1) % _train_pts.size()]
	var seg := maxf(0.0001, _train_acc[lo + 1] - _train_acc[lo])
	var t := (s - _train_acc[lo]) / seg
	return [a.lerp(b, t), (b - a).normalized()]


func _place_car(node: Node3D, s: float) -> void:
	var a: Array = train_at(s + 3.0)
	var b: Array = train_at(s - 3.0)
	var p: Vector3 = (a[0] + b[0]) * 0.5
	var fwd: Vector3 = (a[0] - b[0]).normalized()
	node.global_transform = Transform3D(Basis.looking_at(-fwd, Vector3.UP), p)


func _place_train() -> void:
	var loco: Node3D = dyn.get("TRAIN_LOCO")
	if loco == null:
		return
	_place_car(loco, train_s)
	_place_car(dyn["TRAIN_W1"], train_s - 7.0 - 1.4 - 5.5)
	_place_car(dyn["TRAIN_W2"], train_s - 7.0 - 1.4 - 11.0 - 1.4 - 5.5)


func _update_train(delta: float) -> void:
	if not train_running or train_len <= 0.0:
		return
	if train_wait > 0.0:
		train_wait -= delta
		return
	var st := _closest_s(mark_pos("station"))
	var before := fposmod(st - train_s, train_len)
	train_s = fposmod(train_s + train_speed * delta, train_len)
	var after := fposmod(st - train_s, train_len)
	if after > before and before < 30.0:
		train_wait = 5.0      # стоянка у станции «Кроховка»
	_place_train()


# --- Телевизор ----------------------------------------------------------------

func set_tv(on: bool) -> void:
	tv_on = on
	var tv := MaterialLibrary.get_material("pr_tv_screen") as ShaderMaterial
	var tw := create_tween()
	tw.tween_method(func(x: float):
		tv.set_shader_parameter("on", x)
		tv.set_shader_parameter("standby", 1.0 - x), 0.0 if on else 1.0, 1.0 if on else 0.0, 0.6)
	var tw2 := create_tween()
	tw2.tween_property(tv_light, "light_energy", 5.0 if on else 0.6, 0.9)


func _update_tv(delta: float) -> void:
	if not tv_on:
		return
	_tv_t += delta
	var c := Color.from_hsv(fmod(0.55 + 0.08 * sin(_tv_t * 0.9) + 0.05 * sin(_tv_t * 2.3), 1.0), 0.4, 1.0)
	tv_light.light_color = tv_light.light_color.lerp(c, delta * 3.0)


# --- Починенные устройства оживают ------------------------------------------

func set_fixed(id: String, on := true) -> void:
	fixed[id] = on
	match id:
		"remote":
			set_tv(on)
		"lamp":
			_tween_energy(desk_light, 9.0 if on else 0.0)
			_mat_energy("pr_lamp_glow", 9.0 if on else 0.0)
		"flashlight":
			_tween_energy(flash_light, 14.0 if on else 0.0)
			_mat_energy("pr_flash_lens", 8.0 if on else 0.0)
		"nightlight":
			_tween_energy(proj_light, 6.0 if on else 0.0)
			_mat_energy("pr_proj_led", 6.0 if on else 0.0)
			_mat_energy("pr_proj_star", 4.0 if on else 0.0)
		"garland":
			if not on:
				for g in PlayroomMaterials.GARLAND:
					_mat_energy(g, 0.0)
				for l in garland_lights:
					l.light_energy = 0.0
		"console":
			_mat_energy("pr_console_strip", 5.0 if on else 0.0)
		"clock":
			if lcd:
				lcd.modulate = Color(0.3, 1.0, 0.5) if on else Color(1.0, 0.18, 0.12)


func _tween_energy(l: Light3D, e: float) -> void:
	if l == null:
		return
	create_tween().tween_property(l, "light_energy", e, 0.8)


func _mat_energy(key: String, e: float) -> void:
	var m := MaterialLibrary.get_material(key) as StandardMaterial3D
	if m:
		create_tween().tween_property(m, "emission_energy_multiplier", e, 0.6)


func _update_garland() -> void:
	var keys := PlayroomMaterials.GARLAND.keys()
	for i in keys.size():
		var ph := fmod(_t * 0.9 + float(i) * 0.2, 1.0)
		var k := 0.35 + 0.65 * smoothstep(0.0, 0.25, ph) * (1.0 - smoothstep(0.55, 0.9, ph))
		(MaterialLibrary.get_material(keys[i]) as StandardMaterial3D).emission_energy_multiplier = 9.0 * k
		if i < garland_lights.size():
			garland_lights[i].light_energy = 1.4 * k


func _process_lcd() -> void:
	if lcd == null:
		return
	if fixed.get("clock", false):
		var tm := Time.get_time_dict_from_system()
		var colon := ":" if fmod(_t, 1.0) < 0.5 else " "
		lcd.text = "%02d%s%02d" % [tm["hour"], colon, tm["minute"]]
	else:
		lcd.text = "88:88" if fmod(_t, 0.8) < 0.4 else "--:--"


func _physics_process(_delta: float) -> void:
	_process_lcd()
