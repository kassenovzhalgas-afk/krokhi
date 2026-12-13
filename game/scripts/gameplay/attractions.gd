class_name Attractions
extends Node3D
## Аттракционы детской — всё, что можно потрогать, кроме сломанных устройств:
## экскаватор-лифт на стол, две канатки, поезд, три машинки, барабаны-батуты, горка,
## телефон с калькулятором, компьютер с Блокнотом (кнопка питания на столе), ксилофон, домино, мяч.
## Героя везёт аттракцион (Hero.riding) или он рулит машинкой (Hero.driving).
## Подсказки «E …» — через OpenWorld.add_interactable; живёт внутри Playroom (уходит вместе с комнатой).

const HIP := 1.15            ## таз над ступнями: сидя таз ставим на сиденье
const HANG := 2.9            ## от ступней до ладоней, когда кроха висит на руках

## Экскаватор: (вылет пальца ковша от оси стрелы, высота пальца над осью, поворот стрелы).
## Грузится сбоку (стрела к окну), поднимает, разворачивается к столу и выдвигает ковш над столешницей.
const EXC_LOAD := Vector3(21.0, -10.2, PI * 0.5)
const EXC_LIFT := Vector3(15.0, 50.0, PI * 0.5)
const EXC_SWING := Vector3(12.0, 68.0, 0.0)
const EXC_DROP := Vector3(28.5, 67.0, 0.0)
const EXC_DESK := Vector3(126.0, 75.3, -47.0)
const EXC_FLOOR := Vector3(101.0, 0.5, -72.0)

const CAR_MAX := 34.0
const CAR_REV := 12.0
const CAR_ACC := 24.0
const CAR_BRAKE := 70.0
const CAR_DRAG := 14.0
const CAR_TURN := 2.3
const CAR_SEAT := Vector3(0.0, 3.75 - HIP, -1.2)

const BTN_POS := Vector3(127.0, 75.0, -34.0)
const PC_CAM := Vector3(128.5, 106.4, -88.0)   ## экран 52,6×29,6 при FOV 50° целиком влезает с 37 ед.

## Физические клавиши → огромные клавиши на столе (ряды ЙЦУКЕН).
const PHYS := [
	[KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0],
	[KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y, KEY_U, KEY_I, KEY_O, KEY_P, KEY_BRACKETLEFT],
	[KEY_A, KEY_S, KEY_D, KEY_F, KEY_G, KEY_H, KEY_J, KEY_K, KEY_L, KEY_SEMICOLON, KEY_APOSTROPHE],
	[KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B, KEY_N, KEY_M, KEY_COMMA, KEY_PERIOD],
]

var world: OpenWorld
var room: Playroom
var hero: Hero
var rig: CameraRig
var hud: Hud
var anim: HeroAnimator

## Что сейчас везёт кроху: exc / zip / train / car / car_in / car_out / drum / slide / pc.
var ride := ""
var _track := false
var _track_off := Vector3.ZERO
var _hopping := false
var _hold := false
var _t := 0.0
var _mouse_idle := 0.0
var _said := {}

# экскаватор
var exc := {}
var _exc_v := EXC_LOAD
var _exc_busy := false
var _exc_snd: AudioStreamPlayer
var _it_exc_up := {}

# канатки
var zips := {}
var _zip_cur := ""
var _zip_snd: AudioStreamPlayer
signal _zip_end

# поезд
var _train_seat := Vector3.ZERO
var _train_snd: AudioStreamPlayer3D
var _whistle_cd := 0.0
var _train_stopped := false

# машинки
var cars: Array = []
var _car_i := -1
var _car_yaw := 0.0
var _car_speed := 0.0
var _car_steer := 0.0
var _car_up := Vector3.UP
var _car_box: CollisionShape3D
var _car_spin := 0.0
var _car_t := 0.0
var _horn_cd := 0.0
var _bump_cd := 0.0
var _car_hop := 0.0
var _engine: AudioStreamPlayer
var _zoom_before := -1.0

# горка
var _slide_pts := PackedVector3Array()
var _slide_snd: AudioStreamPlayer

# телефон
var phone_ui: PhoneCalc
var _phone_xf := Transform3D.IDENTITY
var _phone_size := Vector2(7.0, 14.9)
var _phone_key := -1
var _it_phone := {}

# компьютер
var pc_ui: PcDesktop
var pc_on := false
var _pc_light: OmniLight3D
var _keys: Array = []
var _key_hover := -1
var _hover_mat: StandardMaterial3D
var _btn_cap: Node3D
var _btn_ring: StandardMaterial3D
var _it_key := {}
var _it_btn := {}
var _phys_map := {}

# ксилофон, домино, мяч
var _bars: Array = []
var _bar_cur := -1
var _doms: Array = []
var _dom_state := "up"
var _dom_size := Vector3.ZERO
var _dom_pitch := 0.0
var _dom_taps := 0
var ball: RigidBody3D
var _kick_cd := 0.0
var _bounce_cd := 0.0
var _ball_before := Vector3.ZERO


# На время ремонта детская выходит из дерева. Останавливаем звук, но оставляем
# плееры дочерними узлами — они снова понадобятся после возвращения героя.
func _exit_tree() -> void:
	for player in [_exc_snd, _zip_snd, _train_snd, _engine, _slide_snd]:
		if is_instance_valid(player):
			player.stop()


func _room_player(key: String) -> AudioStreamPlayer:
	var player := Sfx.loop_player(key)
	player.reparent(self)
	return player


func _release(player: AudioStreamPlayer, seconds: float) -> void:
	var fade := create_tween()
	fade.tween_property(player, "volume_db", -60.0, seconds)
	fade.tween_callback(player.stop)


func setup(w: OpenWorld) -> void:
	world = w
	room = w.room
	hero = w.hero
	rig = w.rig
	hud = w.hud
	anim = hero.get_node("Animator") as HeroAnimator
	process_priority = 5
	process_physics_priority = -5
	rig.process_priority = 10
	hero.landed.connect(_on_landed)
	_setup_excavator()
	_setup_zip("desk", 111.0, -1.0)
	_setup_zip("shelf", -140.0, 1.0)
	_setup_train()
	_setup_cars()
	_setup_drums()
	_setup_slide()
	_setup_phone()
	_setup_pc()
	_setup_xylo()
	_setup_dominoes()
	_setup_ball()
	for r in PHYS.size():
		for c in (PHYS[r] as Array).size():
			_phys_map[PHYS[r][c]] = [0, 10, 21, 32][r] + c
	_phys_map[KEY_BACKSPACE] = 41
	_phys_map[KEY_ENTER] = 42
	_phys_map[KEY_KP_ENTER] = 42
	_phys_map[KEY_SPACE] = 43


# ================================================================== общее

func _begin(kind: String, pose := "") -> void:
	ride = kind
	hero.riding = true
	hero.driving = false
	hero.ride_pose = pose
	hero.velocity = Vector3.ZERO
	hero.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	hud.hide_prompt()


func _finish(pos: Vector3) -> void:
	hero.riding = false
	hero.driving = false
	hero.ride_pose = ""
	hero.visual.position = Vector3.ZERO
	hero.visual.rotation = Vector3(0.0, hero.facing_yaw, 0.0)
	hero.global_position = pos
	hero.velocity = Vector3.ZERO
	hero.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	hero.reset_physics_interpolation()
	ride = ""
	_hold = false


func _face(dir: Vector3) -> void:
	if Vector2(dir.x, dir.z).length_squared() < 1e-6:
		return
	hero.facing_yaw = atan2(dir.x, dir.z)
	hero.visual.rotation = Vector3(0.0, hero.facing_yaw, 0.0)


## Катсценный прыжок крохи по дуге.
func _hop(to: Vector3, time := 0.45, height := 3.0) -> void:
	_hopping = true
	var from := hero.global_position
	_face(to - from)
	Sfx.play("jump", -9.0, 0.06)
	var tw := create_tween()
	tw.tween_method(func(k: float):
		hero.global_position = from.lerp(to, k) + Vector3.UP * sin(k * PI) * height, 0.0, 1.0, time)
	await tw.finished
	_hopping = false


## Кинокамера, которая летит рядом с крохой на фиксированном смещении (аттракционы, где обычную камеру зажмёт).
func _track_begin(off: Vector3) -> void:
	_track_off = off
	_track = true
	rig.cutscene(rig.camera.global_position, hero.global_position + Vector3.UP * 1.4, 0.0, off.length())


func _track_end(time := 0.7) -> void:
	if not _track:
		return
	_track = false
	rig.cutscene_release(time)


func _track_update(delta: float) -> void:
	if not _track or rig.cut_cam == null:
		return
	# позиция догоняет мягко, а взгляд всегда точно на крохе — даже в быстром полёте с барабана
	var hp := hero.global_position + Vector3.UP * 1.4
	var pos := rig.cut_cam.global_position.lerp(hp + _track_off, 1.0 - exp(-5.0 * delta))
	var dir := hp - pos
	if dir.length_squared() > 0.01:
		rig.cut_cam.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), pos)


func _say_once(key: String, lines: Array) -> void:
	if _said.has(key):
		return
	_said[key] = true
	hud.say(lines)


func _mat(c: Color, rough := 0.45, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.clearcoat_enabled = true
	m.clearcoat = 0.25
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m


func _mesh(mesh: Mesh, m: Material, parent: Node3D, xf := Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	parent.add_child(mi)
	mi.transform = xf
	return mi


## Где пол под точкой (для спрыгиваний): null — там крыша или препятствие.
func _ground_at(p: Vector3) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 10.0, p + Vector3.DOWN * 30.0, 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return null
	var hp: Vector3 = r["position"]
	if hp.y > p.y + 3.0:
		return null
	return hp


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_idle = 0.0
	if ride == "pc" and event is InputEventKey and event.pressed:
		_pc_key_event(event as InputEventKey)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t += delta
	_mouse_idle += delta
	_whistle_cd -= delta
	_track_update(delta)
	if not exc.is_empty():
		_it_exc_up["pos"] = _exc_floor()
		if ride == "exc" and not _hopping and not _hold:
			hero.global_position = _exc_floor()
			_face((exc["bucket"] as Node3D).global_basis.x)
	if ride == "zip":
		_zip_update(delta)
	if ride == "train" and not _hopping:
		var w1: Node3D = room.dyn["TRAIN_W1"]
		hero.global_position = w1.global_transform * _train_seat + Vector3.DOWN * HIP
		_face(w1.global_basis.z)
	_train_audio(delta)
	if ride == "car":
		_car_visual(delta)
	for c: Dictionary in cars:
		(c["it"] as Dictionary)["pos"] = (c["node"] as Node3D).global_position
	_prompts()


func _prompts() -> void:
	match ride:
		"":
			pass
		"train":
			if room.train_wait > 0.3:
				hud.show_prompt("E", "Выйти на станции «Кроховка»")
			else:
				hud.show_prompt("E", "Гудок!   ·   ПРОБЕЛ — спрыгнуть")
		"car":
			hud.show_prompt("E", "Выйти из машинки   ·   ПРОБЕЛ — бибикнуть")
		"pc":
			hud.show_prompt("ESC", "Встать из-за компьютера")
		_:
			hud.hide_prompt()


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	_kick_cd -= delta
	_bounce_cd -= delta
	_horn_cd -= delta
	_bump_cd -= delta
	_car_t += delta
	if ball:
		_ball_before = ball.linear_velocity
	match ride:
		"train":
			if _hopping:
				return
			if Input.is_action_just_pressed("interact"):
				if room.train_wait > 0.3:
					_train_leave()
				elif _whistle_cd <= 0.0:
					_whistle_cd = 1.6
					Sfx.at_point(room, _train_snd.global_position, "train_whistle", -5.0)
					anim.express("laugh", 1.5)
			elif Input.is_action_just_pressed("jump"):
				_train_jump_off()
		"car":
			_car_physics(delta)
			if Input.is_action_just_pressed("interact") and _car_t > 0.4:
				_car_exit()
			elif Input.is_action_just_pressed("jump"):
				if _horn_cd <= 0.0:
					_horn_cd = 0.27
					Sfx.play("car_horn", -6.0, 0.015)
				_car_hop = 1.0
				anim.express("laugh", 1.2)
	if not world.active or world.busy:
		return
	_update_phone()
	_update_keys()
	_update_xylo()
	_update_ball()


func _on_landed(impact: float) -> void:
	if not is_inside_tree():
		return
	if ride == "car" and impact > 5.0:
		Sfx.play("toy_bump", clampf(-19.0 + impact * 0.5, -17.0, -6.0), 0.03, 0.88)
	if ride != "":
		return
	if _phone_key >= 0:
		_phone_press()
	if _key_hover >= 0:
		_key_press(_key_hover)
	if _bar_cur >= 0:
		_bar_play(_bar_cur)


# ================================================================== экскаватор

func _setup_excavator() -> void:
	var m := room.mark("excavator")
	if m.is_empty() or not room.dyn.has("EXC_BOOM"):
		return
	exc = {"boom": room.dyn["EXC_BOOM"], "stick": room.dyn["EXC_STICK"], "bucket": room.dyn["EXC_BUCKET"],
		"pivot": room.v(m["boom_pivot"]), "l1": float(m["boom_len"]), "l2": float(m["stick_len"])}
	_exc_apply(EXC_LOAD)
	_exc_snd = _room_player("hydraulic")
	_it_exc_up = world.add_interactable(_exc_floor(), "Залезть в ковш — экскаватор поднимет на стол", _exc_up, 8.0,
		{"ok": func() -> bool: return not _exc_busy and ride == "", "h": 6.0})
	world.add_interactable(EXC_DESK, "Спуститься на экскаваторе", _exc_down, 7.0,
		{"ok": func() -> bool: return not _exc_busy and ride == "", "h": 4.0})


## Двухзвенный манипулятор: стрела и рукоять по закону косинусов (локоть вверх), ковш всегда ровно.
func _exc_apply(v: Vector3) -> void:
	_exc_v = v
	var l1: float = exc["l1"]
	var l2: float = exc["l2"]
	var t := Vector2(v.x, v.y)
	var dist := clampf(t.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.01)
	var phi := atan2(t.y, t.x)
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var th1 := phi + acos(ca)
	var e := Vector2(cos(th1), sin(th1)) * l1
	var th2 := atan2(t.y - e.y, t.x - e.x)
	var yb := Basis(Vector3.UP, v.z)
	var p: Vector3 = exc["pivot"]
	(exc["boom"] as Node3D).global_transform = Transform3D(yb * Basis(Vector3.BACK, th1), p)
	(exc["stick"] as Node3D).global_transform = Transform3D(yb * Basis(Vector3.BACK, th2), p + yb * Vector3(e.x, e.y, 0.0))
	(exc["bucket"] as Node3D).global_transform = Transform3D(yb, p + yb * Vector3(t.x, t.y, 0.0))


func _exc_floor() -> Vector3:
	return (exc["bucket"] as Node3D).global_transform * Vector3(4.5, -5.0, 0.0)


func _exc_go(pts: Array, times: Array) -> void:
	_exc_snd.volume_db = -40.0
	_exc_snd.pitch_scale = 0.73
	_exc_snd.play()
	var tw := create_tween()
	for i in pts.size():
		var from: Vector3 = _exc_v if i == 0 else pts[i - 1]
		# Скорость механизма — производная синусоидального движения ковша.
		var duration := float(times[i])
		tw.tween_method(_exc_apply, from, pts[i], duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_method(_exc_sound, 0.0, 1.0, duration)
	await tw.finished
	_release(_exc_snd, 0.17)
	if world.active:
		Sfx.play("clink", -14.0, 0.05, 0.6)


func _exc_sound(phase: float) -> void:
	var speed := sin(phase * PI)
	_exc_snd.pitch_scale = 0.73 + 0.46 * speed
	_exc_snd.volume_db = (-22.0 if ride == "exc" else -30.0) + 11.0 * speed


func _exc_up() -> void:
	if _exc_busy or ride != "":
		return
	_exc_busy = true
	_begin("exc")
	_track_begin(Vector3(-20.0, 12.0, -17.0))
	await _hop(_exc_floor(), 0.45, 3.2)
	hero.ride_pose = "cheer"
	anim.express("laugh", 6.5)
	await _exc_go([EXC_LIFT, EXC_SWING, EXC_DROP], [2.0, 2.3, 1.5])
	hero.ride_pose = ""
	await _hop(EXC_DESK, 0.5, 3.0)
	_track_end()
	_finish(EXC_DESK)
	_say_once("desk", ["Ого, ты на столе! Видишь большую красную кнопку? Нажми — компьютер проснётся."])
	await _exc_go([EXC_SWING, EXC_LIFT, EXC_LOAD], [1.4, 1.8, 1.8])
	_exc_busy = false


func _exc_down() -> void:
	if _exc_busy or ride != "":
		return
	_exc_busy = true
	_begin("exc")
	_track_begin(Vector3(-20.0, 12.0, -17.0))
	_hold = true
	_face(Vector3(-1, 0, 0))
	await _exc_go([EXC_LIFT, EXC_SWING, EXC_DROP], [1.4, 1.8, 1.3])
	_hold = false
	await _hop(_exc_floor(), 0.45, 2.5)
	hero.ride_pose = "cheer"
	anim.express("laugh", 6.0)
	await _exc_go([EXC_SWING, EXC_LIFT, EXC_LOAD], [1.5, 2.2, 2.0])
	hero.ride_pose = ""
	await _hop(EXC_FLOOR, 0.5, 3.0)
	_track_end()
	_finish(EXC_FLOOR)
	_exc_busy = false


# ================================================================== канатки

func _setup_zip(id: String, rest_x: float, dir: float) -> void:
	var pts := room.path_points("zip_" + id)
	var node: Node3D = room.dyn.get("ZIP_" + id)
	if pts.size() < 2 or node == null:
		return
	var acc := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		acc.append(acc[i - 1] + pts[i].distance_to(pts[i - 1]))
	var rest := 0.0
	for i in pts.size():
		if (pts[i].x - rest_x) * dir > 0.0:
			rest = acc[i]
			break
	var z := {"pts": pts, "acc": acc, "len": acc[acc.size() - 1], "node": node, "s": rest, "v": 0.0, "busy": false, "rest": rest}
	zips[id] = z
	_zip_place(z)
	z["it"] = world.add_interactable(_zip_handle(z), "Схватиться за канатку", _zip_go.bind(id), 7.5,
		{"ok": func() -> bool: return ride == "" and not z["busy"], "h": 9.0})
	if _zip_snd == null:
		_zip_snd = _room_player("zip_whirr")


func _path_at(pts: PackedVector3Array, acc: PackedFloat32Array, s: float) -> Array:
	s = clampf(s, 0.0, acc[acc.size() - 1])
	var lo := 0
	var hi := acc.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if acc[mid] <= s:
			lo = mid
		else:
			hi = mid
	var seg := maxf(0.0001, acc[hi] - acc[lo])
	var k := (s - acc[lo]) / seg
	return [pts[lo].lerp(pts[hi], k), (pts[hi] - pts[lo]).normalized()]


func _zip_place(z: Dictionary) -> void:
	var a := _path_at(z["pts"], z["acc"], float(z["s"]))
	var t: Vector3 = a[1]
	(z["node"] as Node3D).global_transform = Transform3D(Basis(Vector3.UP, atan2(t.x, t.z)), a[0])


func _zip_handle(z: Dictionary) -> Vector3:
	return (z["node"] as Node3D).global_position + Vector3(0.0, -3.0, 0.0)


func _zip_go(id: String) -> void:
	var z: Dictionary = zips[id]
	if z["busy"] or ride != "":
		return
	z["busy"] = true
	_begin("zip")
	await _hop(_zip_handle(z) + Vector3.DOWN * HANG, 0.4, 2.2)
	hero.ride_pose = "hang"
	anim.express("laugh", 12.0)
	Sfx.play("pickup", -6.0)
	z["v"] = 9.0
	_zip_cur = id
	_zoom_before = rig._zoom_target
	rig._zoom_target = maxf(rig._zoom_target, 12.0)
	_zip_snd.volume_db = -30.0
	_zip_snd.play()
	await _zip_end
	# стопор в конце троса: ролик отскакивает, кроха отпускает руки
	_zip_cur = ""
	Sfx.play("clink", -6.0, 0.05, 0.7)
	_release(_zip_snd, 0.12)
	rig.shake(0.2, 0.2)
	if _zoom_before > 0.0:
		rig._zoom_target = _zoom_before
	var drop := hero.global_position
	_finish(drop)
	hero.velocity = Vector3(0.0, 2.0, 0.0)
	var back := create_tween()
	back.tween_method(func(s: float):
		z["s"] = s
		_zip_place(z), float(z["s"]), float(z["rest"]), maxf(1.2, (float(z["s"]) - float(z["rest"])) / 70.0)).set_delay(0.8).set_trans(Tween.TRANS_SINE)
	await back.finished
	(z["it"] as Dictionary)["pos"] = _zip_handle(z)
	z["busy"] = false


func _zip_update(delta: float) -> void:
	if _zip_cur == "":
		return
	var z: Dictionary = zips[_zip_cur]
	var a := _path_at(z["pts"], z["acc"], float(z["s"]))
	var t: Vector3 = a[1]
	var v := clampf(float(z["v"]) + (7.0 - t.y * 75.0) * delta, 8.0, 46.0)
	z["v"] = v
	var end := float(z["len"]) - 3.5
	z["s"] = minf(float(z["s"]) + v * delta, end)
	_zip_place(z)
	var sway := sin(_t * 3.2) * 0.35
	hero.global_position = _zip_handle(z) + Vector3.DOWN * HANG - t * (0.3 + v * 0.012) + Vector3(t.z, 0.0, -t.x) * sway
	_face(t)
	if _mouse_idle > 0.8:
		rig.yaw = lerp_angle(rig.yaw, atan2(-t.x, -t.z) + 0.75, 1.0 - exp(-1.8 * delta))
	_zip_snd.pitch_scale = 0.75 + v / 46.0 * 0.7
	_zip_snd.volume_db = lerpf(_zip_snd.volume_db, -16.0 + v / 46.0 * 8.0, 1.0 - exp(-5.0 * delta))
	if float(z["s"]) >= end - 0.01:
		_zip_end.emit()


# ================================================================== поезд

func _setup_train() -> void:
	_train_seat = room._v(room.mark("train")["seat_w1"])
	var loco: Node3D = room.dyn.get("TRAIN_LOCO")
	if loco == null:
		return
	var sm := Fx.smoke(loco, loco.global_position, 16, 0.75)
	sm.position = Vector3(0.0, 10.6, 5.0)
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.82, 0.55)
	lamp.light_energy = 4.0
	lamp.spot_range = 46.0
	lamp.spot_angle = 26.0
	lamp.spot_attenuation = 0.6
	lamp.shadow_enabled = false
	loco.add_child(lamp)
	lamp.position = Vector3(0.0, 4.6, 8.2)
	lamp.rotation = Vector3(-0.12, PI, 0.0)
	_train_snd = Sfx.emitter(loco, "train_chug", -60.0)
	var st := room.mark_pos("station")
	world.add_interactable(st, "Сесть в поезд", _train_board, 24.0,
		{"ok": func() -> bool: return ride == "" and room.train_wait > 0.8, "h": 4.0})
	world.add_interactable(st, "Поезд скоро приедет — жди на станции", func(): pass, 24.0,
		{"ok": func() -> bool: return ride == "" and room.train_wait <= 0.8, "h": 4.0, "key": "!"})


## Один и тот же стук колёс слышен и мимоходом, и из вагона.
## Вне зоны слышимости не держим активный голос.
func _train_audio(delta: float) -> void:
	if not _train_snd:
		return
	var aboard := ride == "train"
	var stopped := room.train_wait > 0.0
	var gain := -60.0
	if world.active and not world.busy and room.train_running:
		var loco: Node3D = room.dyn["TRAIN_LOCO"]
		var distance := hero.global_position.distance_to(loco.global_position)
		var near := 1.0 - smoothstep(10.0, 56.0, distance)
		if aboard or near > 0.01:
			gain = -13.0 if aboard else -19.0 + linear_to_db(near)
			if stopped and not _train_stopped:
				Sfx.at_point(room, loco.global_position, "train_brake", gain + 3.0)
	_train_stopped = stopped
	if stopped:
		gain = -60.0
	if gain > -56.0 and not _train_snd.playing:
		_train_snd.volume_db = -60.0
		_train_snd.play()
	if _train_snd.playing:
		_train_snd.volume_db = lerpf(_train_snd.volume_db, gain, 1.0 - exp(-8.0 * delta))
		if gain <= -56.0 and _train_snd.volume_db <= -55.0:
			_train_snd.stop()


func _train_board() -> void:
	if ride != "":
		return
	_begin("train")
	var w1: Node3D = room.dyn["TRAIN_W1"]
	await _hop(w1.global_transform * _train_seat + Vector3.DOWN * HIP, 0.5, 4.0)
	hero.ride_pose = "sit"
	anim.express("laugh", 3.0)
	Sfx.at_point(room, _train_snd.global_position, "train_whistle", -6.0)
	_whistle_cd = 1.6
	_say_once("train", ["Ту-ту! Поезд «Кроховка — Тумбочка». На станции выйдешь по [b]E[/b], спрыгнуть — пробел."])


func _train_leave() -> void:
	var p := hero.global_position
	var to := Vector3(clampf(p.x, -12.0, 27.0), 3.45, -49.0)
	ride = "train_out"
	hero.ride_pose = ""
	await _hop(to, 0.45, 3.0)
	_finish(to)


func _train_jump_off() -> void:
	var p := hero.global_position
	var out := Vector3(p.x - 7.5, 0.0, p.z - 5.0)
	out = out.normalized() if out.length() > 0.1 else Vector3.RIGHT
	var g: Variant = _ground_at(Vector3(p.x, 0.4, p.z) + out * 9.0)
	if g == null:
		hud.say(["Тут не спрыгнуть — тоннель! Подожди немного."])
		return
	ride = "train_out"
	hero.ride_pose = ""
	var to: Vector3 = g + Vector3.UP * 0.05
	await _hop(to, 0.55, 4.0)
	_finish(to)


# ================================================================== машинки

func _setup_cars() -> void:
	for i in 3:
		var node: Node3D = room.dyn.get("CAR_%d" % i)
		if node == null:
			continue
		var m := room.mark("car_%d" % i)
		var wheels: Array = []
		var rest: Array = []
		for k in 4:
			var w: Node3D = room.dyn.get("CAR_%d_W%d" % [i, k])
			if w:
				wheels.append(w)
				rest.append(w.transform)
		var c := {"node": node, "wheels": wheels, "rest": rest, "rw": float(m.get("wheel_r", 1.5)), "yaw": 0.0}
		cars.append(c)
		var name_: String = {"SPORT": "гоночную", "BUGGY": "багги", "RETRO": "ретро-машинку"}.get(str(m.get("kind", "")), "машинку")
		c["it"] = world.add_interactable(node.global_position, "Сесть в %s" % name_, _car_enter.bind(cars.size() - 1), 7.5,
			{"ok": func() -> bool: return ride == "", "h": 6.0})
	_engine = _room_player("car_engine")


func _car_basis() -> Basis:
	var up := _car_up.normalized()
	var f := Vector3(sin(_car_yaw), 0.0, cos(_car_yaw))
	f = (f - up * f.dot(up)).normalized()
	var x := up.cross(f).normalized()
	return Basis(x, up, f)


func _car_enter(i: int) -> void:
	if ride != "":
		return
	var c: Dictionary = cars[i]
	var node: Node3D = c["node"]
	_begin("car_in")
	var b := node.global_basis.orthonormalized()
	_car_yaw = atan2(b.z.x, b.z.z)
	await _hop(node.global_position + Basis(Vector3.UP, _car_yaw) * CAR_SEAT, 0.42, 2.6)
	_car_i = i
	_car_speed = 0.0
	_car_steer = 0.0
	_car_up = Vector3.UP
	_car_t = 0.0
	ride = "car"
	hero.riding = false
	hero.driving = true
	hero.drive_velocity = Vector3.ZERO
	hero.ride_pose = "drive"
	hero.global_position = node.global_position + Vector3.UP * 0.1
	hero.velocity = Vector3.ZERO
	hero.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	hero.reset_physics_interpolation()
	_car_box = CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(4.4, 2.0, 9.0)
	_car_box.shape = bx
	hero.add_child(_car_box)
	_car_box.transform = Transform3D(_car_basis(), _car_basis() * Vector3(0.0, 3.1, 0.0))
	_engine.pitch_scale = 0.62
	_engine.volume_db = -40.0
	_engine.play()
	Sfx.play("power_click", -8.0)
	_zoom_before = rig._zoom_target
	rig._zoom_target = maxf(rig._zoom_target, 11.0)
	anim.express("laugh", 2.0)
	_say_once("car", ["Би-би! W — газ, S — назад, A и D — руль. Пробел — гудок, E — выйти. Попробуй трамплин у дороги!"])


func _car_physics(delta: float) -> void:
	if _car_i < 0:
		return
	var thr := Input.get_axis("move_back", "move_forward")
	var steer := Input.get_axis("move_right", "move_left")
	var target := thr * (CAR_MAX if thr > 0.0 else CAR_REV)
	var a := CAR_DRAG
	if absf(thr) > 0.01:
		a = CAR_ACC if (signf(target) == signf(_car_speed) or absf(_car_speed) < 0.5) else CAR_BRAKE
	_car_speed = move_toward(_car_speed, target, a * delta)
	_car_steer = lerpf(_car_steer, steer, 1.0 - exp(-9.0 * delta))
	var grip := clampf(absf(_car_speed) / 10.0, 0.0, 1.0)
	_car_yaw += _car_steer * CAR_TURN * grip * signf(_car_speed) * delta
	var fwd := Vector3(sin(_car_yaw), 0.0, cos(_car_yaw))
	# упёрлись в стену — машинка теряет скорость, искры и «бум»
	if hero.is_on_wall() and absf(_car_speed) > 10.0:
		var along := hero.get_real_velocity().dot(fwd)
		if absf(_car_speed) - absf(along) > 9.0:
			if _bump_cd <= 0.0:
				var loss := absf(_car_speed) - absf(along)
				Sfx.play("toy_bump", clampf(-15.0 + loss * 0.33, -12.0, -4.0), 0.04)
				_bump_cd = 0.58
			_car_speed = along * 0.25
			rig.shake(0.3, 0.25)
			Fx.sparks(self, hero.global_position + fwd * 5.0 + Vector3.UP * 2.0, 24, 7.0)
			anim.express("surprised", 0.8)
	hero.drive_velocity = fwd * _car_speed
	if hero.is_on_floor():
		_car_up = _car_up.slerp(hero.get_floor_normal(), 1.0 - exp(-10.0 * delta))
	else:
		_car_up = _car_up.slerp(Vector3.UP, 1.0 - exp(-1.2 * delta))
	if _car_box:
		var b := _car_basis()
		_car_box.transform = Transform3D(b, b * Vector3(0.0, 3.1, 0.0))


func _car_visual(delta: float) -> void:
	if _car_i < 0:
		return
	var c: Dictionary = cars[_car_i]
	var node: Node3D = c["node"]
	var p := hero.get_global_transform_interpolated().origin
	var b := _car_basis()
	var k := clampf(absf(_car_speed) / CAR_MAX, 0.0, 1.0)
	b = b * Basis(Vector3.BACK, -_car_steer * 0.07 * k)
	_car_hop = move_toward(_car_hop, 0.0, delta * 3.0)
	var lift := sin(_car_hop * PI) * 0.8
	node.global_transform = Transform3D(b, p + b.y * lift)
	hero.visual.transform = Transform3D(b, b * CAR_SEAT + b.y * lift)
	hero.facing_yaw = _car_yaw
	_car_spin += _car_speed / float(c["rw"]) * delta
	var wheels: Array = c["wheels"]
	var rest: Array = c["rest"]
	for i in wheels.size():
		var r: Transform3D = rest[i]
		var steer := _car_steer * 0.45 if i < 2 else 0.0
		(wheels[i] as Node3D).transform = Transform3D(Basis(Vector3.UP, steer) * Basis(Vector3.RIGHT, _car_spin) * r.basis, r.origin)
	_engine.pitch_scale = lerpf(_engine.pitch_scale, 0.62 + k, 1.0 - exp(-8.0 * delta))
	_engine.volume_db = lerpf(_engine.volume_db, -19.0 + k * 9.0, 1.0 - exp(-6.0 * delta))
	if _mouse_idle > 0.9 and absf(_car_speed) > 4.0:
		rig.yaw = lerp_angle(rig.yaw, _car_yaw + PI, 1.0 - exp(-2.2 * delta))
		rig.pitch = lerpf(rig.pitch, -0.42, 1.0 - exp(-1.5 * delta))


func _car_exit() -> void:
	if _car_i < 0 or ride != "car":
		return
	var c: Dictionary = cars[_car_i]
	var node: Node3D = c["node"]
	hero.driving = false
	hero.drive_velocity = Vector3.ZERO
	if _car_box:
		_car_box.queue_free()
		_car_box = null
	_release(_engine, 0.19)
	if _zoom_before > 0.0:
		rig._zoom_target = _zoom_before
	# машинка встаёт на колёса ровно
	_car_up = Vector3.UP
	node.global_transform = Transform3D(_car_basis(), node.global_position)
	hero.visual.transform = Transform3D(Basis(Vector3.UP, _car_yaw), Vector3.ZERO)
	var side := node.global_basis.x.normalized()
	var spot := node.global_position + side * 5.5
	var g: Variant = _ground_at(spot)
	if g == null:
		spot = node.global_position - side * 5.5
		g = _ground_at(spot)
	if g != null:
		spot = g + Vector3.UP * 0.05
	_begin("car_out")
	hero.global_position = node.global_position + b_seat(node)
	_car_i = -1
	await _hop(spot, 0.4, 2.6)
	_finish(spot)


func b_seat(node: Node3D) -> Vector3:
	return node.global_basis * CAR_SEAT


# ================================================================== барабаны-батуты и горка

func _setup_drums() -> void:
	for id in ["top", "shelf"]:
		var m := room.mark("drum_" + id)
		if m.is_empty():
			continue
		var txt := "Прыгнуть на барабан — до верхней полки!" if id == "top" else "Прыгнуть на барабан — на полку с книжками"
		world.add_interactable(room.v(m["pos"]), txt, _drum_go.bind(id), float(m["r"]) + 5.0,
			{"ok": func() -> bool: return ride == "", "h": 4.0})


func _drum_go(id: String) -> void:
	if ride != "":
		return
	var m := room.mark("drum_" + id)
	var top := room.v(m["pos"]) + Vector3(0.0, float(m["top"]), 0.0)
	var target := room.v(m["target"])
	_begin("drum")
	_track_begin(Vector3(21.0, 6.0, 12.0))
	await _hop(top, 0.4, 3.5)
	var drum: Node3D = room.dyn.get("DRUM_" + id)
	if drum:
		var sq := create_tween()
		sq.tween_property(drum, "scale", Vector3(1.08, 0.78, 1.08), 0.07)
		sq.tween_property(drum, "scale", Vector3(0.95, 1.12, 0.95), 0.1)
		sq.tween_property(drum, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	Sfx.play("drum_boing", -2.0, 0.04)
	rig.shake(0.25, 0.25)
	Fx.sparks(self, top + Vector3.UP, 30, 8.0, Color(1.0, 0.85, 0.4))
	anim.express("laugh", 3.0)
	hero.ride_pose = "fly"
	var time := 1.9 if id == "top" else 1.3
	var h := maxf(top.y, target.y) + 9.0 - (top.y + target.y) * 0.5
	_face(target - top)
	var tw := create_tween()
	tw.tween_method(func(k: float):
		hero.global_position = top.lerp(target, k) + Vector3.UP * (4.0 * h * k * (1.0 - k))
		# сальто вокруг середины тела
		var a := TAU * smoothstep(0.18, 0.78, k)
		hero.visual.rotation = Vector3(a, hero.facing_yaw, 0.0)
		hero.visual.position = Vector3(0.0, 1.15, 0.0) - hero.visual.basis * Vector3(0.0, 1.15, 0.0), 0.0, 1.0, time)
	await tw.finished
	Sfx.play("land", -5.0)
	hero.visual.position = Vector3.ZERO
	_track_end(0.9)
	_finish(target)


func _setup_slide() -> void:
	_slide_pts = room.path_points("slide")
	if _slide_pts.size() < 2:
		return
	_slide_snd = _room_player("slide_glide")
	_slide_snd.volume_db = -7.0
	world.add_interactable(_slide_pts[0], "Скатиться с горки", _slide_go, 7.0, {"ok": func() -> bool: return ride == "", "h": 4.0})


func _slide_go() -> void:
	if ride != "":
		return
	var pts := PackedVector3Array()
	for p in _slide_pts:
		pts.append(p + Vector3.UP * (0.85 - HIP))
	var tail := (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized()
	tail.y = 0.0
	tail = tail.normalized()
	var end := _slide_pts[_slide_pts.size() - 1] + tail * 12.0 + Vector3.UP * 0.4
	pts.append(end + Vector3.UP * (0.45 - HIP))
	var acc := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		acc.append(acc[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total := acc[acc.size() - 1]
	_begin("slide")
	# жёлоб глубокий (бортики 2,6) — смотрим сверху, иначе сидящую кроху не видно
	_track_begin(Vector3(-6.0, 12.5, 10.0))
	await _hop(pts[0], 0.35, 1.5)
	hero.ride_pose = "sit"
	anim.express("laugh", 4.0)
	_slide_snd.play()
	var tw := create_tween()
	tw.tween_method(func(k: float):
		var a := _path_at(pts, acc, total * k)
		hero.global_position = a[0]
		_face(a[1]), 0.0, 1.0, 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	Sfx.play("land", -6.0)
	_track_end(0.9)
	_finish(end)


# ================================================================== телефон-калькулятор

func _screen(vp: SubViewport, mesh: Mesh, xf: Transform3D, shaded: bool) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = vp.get_texture()
	if shaded:
		m.roughness = 0.12
		m.emission_enabled = true
		m.emission_texture = vp.get_texture()
		m.emission_energy_multiplier = 0.85
	else:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_transform = xf
	return mi


func _setup_phone() -> void:
	var m := room.mark("phone")
	if m.is_empty():
		return
	_phone_size = Vector2(float(m["size"][0]), float(m["size"][1]))
	_phone_xf = Transform3D(Basis(Vector3.UP, deg_to_rad(float(m["yaw"]))), room.v(m["pos"]))
	var vp := SubViewport.new()
	vp.size = Vector2i(352, 750)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	phone_ui = PhoneCalc.new()
	phone_ui.size = Vector2(vp.size)
	vp.add_child(phone_ui)
	phone_ui.error_shown.connect(func(): Sfx.play("fail", -10.0))
	var pm := PlaneMesh.new()
	pm.size = _phone_size
	_screen(vp, pm, _phone_xf.translated_local(Vector3(0.0, 0.03, 0.0)), true)
	var l := OmniLight3D.new()
	l.light_color = Color(0.75, 0.8, 1.0)
	l.light_energy = 0.7
	l.omni_range = 16.0
	l.shadow_enabled = false
	add_child(l)
	l.global_position = _phone_xf.origin + Vector3.UP * 5.0
	_it_phone = world.add_interactable(_phone_xf.origin, "", _phone_press, 12.0,
		{"ok": func() -> bool: return _phone_key >= 0 and ride == "", "h": 4.0})


func _update_phone() -> void:
	if phone_ui == null:
		return
	var lp := _phone_xf.affine_inverse() * hero.global_position
	var k := -1
	if absf(lp.x) < _phone_size.x * 0.5 and absf(lp.z) < _phone_size.y * 0.5 and lp.y > -0.8 and lp.y < 4.0 and ride == "":
		k = phone_ui.key_at(Vector2((lp.x / _phone_size.x + 0.5) * phone_ui.size.x, (lp.z / _phone_size.y + 0.5) * phone_ui.size.y))
	_phone_key = k
	phone_ui.hover = k
	if k >= 0:
		_it_phone["text"] = "Нажать «%s»   (или прыгни на кнопку)" % phone_ui.label_of(k)
		_say_once("phone", ["Это телефон с калькулятором! Прыгай по кнопкам: 2, плюс, 2, равно — проверим?"])


func _phone_press() -> void:
	if _phone_key < 0:
		return
	phone_ui.press(_phone_key)


# ================================================================== компьютер и клавиатура

func _setup_pc() -> void:
	var m := room.mark("pc_screen")
	if m.is_empty():
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(1052, 592)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	pc_ui = PcDesktop.new()
	pc_ui.size = Vector2(vp.size)
	vp.add_child(pc_ui)
	pc_ui.glitched.connect(func():
		Sfx.play("glitch_short", -6.0)
		anim.express("surprised", 1.0))
	var qm := QuadMesh.new()
	qm.size = Vector2(float(m["size"][0]), float(m["size"][1]))
	var n := room.v(m["normal"]) - room.v([0, 0, 0])
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(m["yaw"]))), room.v(m["pos"]) + n.normalized() * 0.08)
	_screen(vp, qm, xf, false)
	_pc_light = OmniLight3D.new()
	_pc_light.light_color = Color(0.6, 0.55, 1.0)
	_pc_light.light_energy = 0.0
	_pc_light.omni_range = 60.0
	_pc_light.shadow_enabled = false
	add_child(_pc_light)
	_pc_light.global_position = xf.origin + n.normalized() * 14.0
	# огромные клавиши
	_hover_mat = StandardMaterial3D.new()
	_hover_mat.albedo_color = Color(1.0, 0.85, 0.3, 0.42)
	_hover_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hover_mat.emission_enabled = true
	_hover_mat.emission = Color(1.0, 0.75, 0.25)
	_hover_mat.emission_energy_multiplier = 1.4
	_hover_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var kb := room.mark("keyboard")
	for k in kb.get("keys", []):
		var kd: Dictionary = k
		var node: Node3D = room.dyn.get(str(kd["node"]).trim_prefix("DYN_"))
		if node == null:
			continue
		_keys.append({"node": node, "ch": str(kd["ch"]), "pos": room.v(kd["pos"]), "w": float(kd["w"]), "rest": node.position})
	_build_power_button()
	_it_key = world.add_interactable(room.v(kb["pos"]), "", func(): _key_press(_key_hover), 30.0,
		{"ok": func() -> bool: return _key_hover >= 0 and ride == "", "h": 4.0})
	world.add_interactable(Vector3(122.5, 75.3, -88.0), "Сесть за компьютер — печатать своей клавиатурой", _pc_sit, 6.0,
		{"ok": func() -> bool: return pc_on and ride == "" and _key_hover < 0, "h": 3.0})


func _build_power_button() -> void:
	var root := Node3D.new()
	root.name = "PowerButton"
	add_child(root)
	root.global_position = BTN_POS
	var dark := _mat(Color(0.12, 0.1, 0.16), 0.35)
	var base := CylinderMesh.new()
	base.top_radius = 3.4
	base.bottom_radius = 3.8
	base.height = 1.0
	_mesh(base, dark, root, Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)))
	_btn_ring = _mat(Color(1.0, 0.25, 0.2), 0.3, 2.5)
	var ring := CylinderMesh.new()
	ring.top_radius = 3.05
	ring.bottom_radius = 3.05
	ring.height = 0.25
	_mesh(ring, _btn_ring, root, Transform3D(Basis.IDENTITY, Vector3(0, 1.05, 0)))
	_btn_cap = Node3D.new()
	root.add_child(_btn_cap)
	var cap := CylinderMesh.new()
	cap.top_radius = 2.55
	cap.bottom_radius = 2.65
	cap.height = 0.7
	var red := _mat(Color(0.92, 0.16, 0.14), 0.25)
	_mesh(cap, red, _btn_cap, Transform3D(Basis.IDENTITY, Vector3(0, 1.4, 0)))
	var dome := SphereMesh.new()
	dome.radius = 2.55
	dome.height = 1.3
	dome.is_hemisphere = true
	_mesh(dome, red, _btn_cap, Transform3D(Basis.IDENTITY, Vector3(0, 1.75, 0)))
	var lab := Label3D.new()
	lab.text = "ВКЛ"
	lab.font = load("res://assets/fonts/Montserrat-Black.ttf")
	lab.font_size = 72
	lab.pixel_size = 0.018
	lab.modulate = Color(1, 0.95, 0.9)
	lab.outline_size = 0
	lab.rotation = Vector3(-PI * 0.5, PI * 0.5, 0.0)
	_btn_cap.add_child(lab)
	lab.position = Vector3(0, 2.42, 0)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 3.6
	cy.height = 2.0
	cs.shape = cy
	sb.add_child(cs)
	root.add_child(sb)
	cs.position = Vector3(0, 1.0, 0)
	# провод к монитору
	var cable := PackedVector3Array([BTN_POS + Vector3(3.4, 0.3, -1.0), Vector3(140.0, 75.35, -42.0), Vector3(158.0, 75.35, -60.0),
		Vector3(164.0, 75.35, -80.0)])
	_mesh(_tube(cable, 0.35), _mat(Color(0.1, 0.08, 0.14), 0.4), self)
	_it_btn = world.add_interactable(BTN_POS, "Нажать большую кнопку — включить компьютер", _btn_press, 6.5,
		{"ok": func() -> bool: return ride == "", "h": 4.0})


func _btn_press() -> void:
	var tw := create_tween()
	tw.tween_property(_btn_cap, "position:y", -0.55, 0.08)
	tw.tween_property(_btn_cap, "position:y", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("power_click", -2.0)
	rig.shake(0.12, 0.15)
	pc_on = not pc_on
	_it_btn["text"] = "Нажать кнопку — выключить компьютер" if pc_on else "Нажать большую кнопку — включить компьютер"
	var col := Color(0.3, 1.0, 0.45) if pc_on else Color(1.0, 0.25, 0.2)
	_btn_ring.albedo_color = col
	_btn_ring.emission = col
	var lt := create_tween()
	lt.tween_property(_pc_light, "light_energy", 1.6 if pc_on else 0.0, 1.2)
	if pc_on:
		pc_ui.power_on()
		anim.express("laugh", 1.5)
		_say_once("pc", ["Компьютер ожил! Прыгай по огромным буквам — или подойди к клавиатуре и садись печатать."])
	else:
		pc_ui.power_off()


func _update_keys() -> void:
	if _keys.is_empty():
		return
	var hp := hero.global_position
	var k := -1
	if ride == "" and hp.y > 76.0 and hp.y < 80.5 and absf(hp.x - 133.0) < 9.5 and absf(hp.z + 88.0) < 24.0:
		for i in _keys.size():
			var kd: Dictionary = _keys[i]
			var kp: Vector3 = kd["pos"]
			if absf(hp.x - kp.x) < 1.2 and absf(hp.z - kp.z) < float(kd["w"]) * 0.5 + 0.14:
				k = i
				break
	if k != _key_hover:
		if _key_hover >= 0:
			((_keys[_key_hover] as Dictionary)["node"] as MeshInstance3D).material_overlay = null
		if k >= 0:
			((_keys[k] as Dictionary)["node"] as MeshInstance3D).material_overlay = _hover_mat
		_key_hover = k
	if k >= 0:
		var ch: String = (_keys[k] as Dictionary)["ch"]
		var shown := {"⌫": "стереть", "ВВОД": "новая строка", "ПРОБЕЛ": "пробел"}.get(ch, "«%s»" % ch) as String
		_it_key["text"] = ("Нажать %s   (или прыгни на клавишу)" % shown) if pc_on else "Компьютер выключен — нажми большую кнопку у края стола"


func _key_press(i: int) -> void:
	if i < 0 or i >= _keys.size():
		return
	var kd: Dictionary = _keys[i]
	var node: Node3D = kd["node"]
	var rest: Vector3 = kd["rest"]
	var tw := create_tween()
	tw.tween_property(node, "position", rest + Vector3.DOWN * 0.5, 0.05)
	tw.tween_property(node, "position", rest, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("key_click", -3.0, 0.08)
	if pc_on:
		pc_ui.type(str(kd["ch"]))


func _pc_sit() -> void:
	if ride != "" or not pc_on:
		return
	_begin("pc")
	_face(Vector3(1, 0, 0))
	var m := room.mark("pc_screen")
	rig.cutscene(PC_CAM, room.v(m["pos"]), 0.8, 37.0)
	_say_once("pc_type", ["Печатай на своей клавиатуре — огромные клавиши на столе нажимаются вместе с твоими!"])


func _pc_stand() -> void:
	rig.cutscene_release(0.6)
	_finish(hero.global_position)


func _pc_key_event(e: InputEventKey) -> void:
	if e.keycode == KEY_ESCAPE:
		_pc_stand()
		return
	var idx: int = _phys_map.get(e.physical_keycode, -1)
	if idx >= 0 and idx < _keys.size():
		var kd: Dictionary = _keys[idx]
		var node: Node3D = kd["node"]
		var rest: Vector3 = kd["rest"]
		var tw := create_tween()
		tw.tween_property(node, "position", rest + Vector3.DOWN * 0.5, 0.04)
		tw.tween_property(node, "position", rest, 0.16)
	Sfx.play("key_click", -6.0, 0.1)
	if e.keycode == KEY_BACKSPACE:
		pc_ui.type("⌫")
	elif e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER:
		pc_ui.type("ВВОД")
	elif e.unicode >= 32:
		pc_ui.type(String.chr(e.unicode))


## Труба-провод по точкам (Катмулл-Ром), для проводов и кабелей.
func _tube(points: PackedVector3Array, radius: float, sides := 8) -> ArrayMesh:
	var pts := PackedVector3Array()
	for i in points.size() - 1:
		var p0 := points[maxi(i - 1, 0)]
		var p1 := points[i]
		var p2 := points[i + 1]
		var p3 := points[mini(i + 2, points.size() - 1)]
		for s in 8:
			var t := s / 8.0
			pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	pts.append(points[points.size() - 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	var rings: Array = []
	for i in pts.size():
		var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if absf(t.dot(up)) > 0.95:
			up = Vector3.RIGHT
		var nn := t.cross(up).normalized()
		var bb := nn.cross(t).normalized()
		up = bb
		var ring: Array = []
		for j in sides:
			var a := TAU * j / sides
			var d := nn * cos(a) + bb * sin(a)
			ring.append([pts[i] + d * radius, d])
		rings.append(ring)
	for i in rings.size() - 1:
		for j in sides:
			var j1 := (j + 1) % sides
			var q := [rings[i][j], rings[i][j1], rings[i + 1][j1], rings[i + 1][j]]
			for kk in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[kk][1])
				st.add_vertex(q[kk][0])
	return st.commit()


# ================================================================== ксилофон

func _setup_xylo() -> void:
	var m := room.mark("xylophone")
	if m.is_empty():
		return
	var sb := StaticBody3D.new()
	sb.name = "XyloBars"
	add_child(sb)
	for b in m["bars"]:
		var bd: Dictionary = b
		var node: Node3D = room.dyn.get(str(bd["node"]).trim_prefix("DYN_"))
		var p := room.v(bd["pos"])
		var ln := float(bd["len"])
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(ln, 0.8, 2.2)
		cs.shape = bx
		sb.add_child(cs)
		cs.global_position = p
		_bars.append({"node": node, "pos": p, "len": ln, "note": int(bd["note"]), "rest": node.position if node else Vector3.ZERO})


func _update_xylo() -> void:
	if _bars.is_empty():
		return
	var hp := hero.global_position
	var cur := -1
	if ride == "" and hp.y > 2.4 and hp.y < 4.5:
		for i in _bars.size():
			var bd: Dictionary = _bars[i]
			var p: Vector3 = bd["pos"]
			if absf(hp.z - p.z) < 1.3 and absf(hp.x - p.x) < float(bd["len"]) * 0.5:
				cur = i
				break
	if cur != _bar_cur and cur >= 0 and hero.is_on_floor():
		_bar_play(cur)
	_bar_cur = cur


func _bar_play(i: int) -> void:
	var bd: Dictionary = _bars[i]
	Sfx.play("xylo_%d" % int(bd["note"]), -4.0)
	var node: Node3D = bd["node"]
	if node:
		var rest: Vector3 = bd["rest"]
		var tw := create_tween()
		tw.tween_property(node, "position", rest + Vector3.DOWN * 0.105, 0.055)
		tw.tween_property(node, "position", rest, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var note := Label3D.new()
	note.text = "♪"
	note.font = UiKit.mono()
	note.font_size = 96
	note.pixel_size = 0.02
	note.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	note.modulate = Color.from_hsv(float(bd["note"]) / 8.0, 0.6, 1.0)
	note.outline_size = 12
	note.outline_modulate = Color(0.1, 0.05, 0.2)
	note.no_depth_test = false
	add_child(note)
	note.global_position = hero.global_position + Vector3(randf_range(-1.0, 1.0), 3.2, randf_range(-1.0, 1.0))
	var nt := create_tween()
	nt.tween_property(note, "position", note.position + Vector3(0, 4.0, 0), 1.1)
	nt.parallel().tween_property(note, "modulate:a", 0.0, 1.1).set_delay(0.3)
	nt.tween_callback(note.queue_free)


# ================================================================== домино

func _setup_dominoes() -> void:
	var m := room.mark("dominoes")
	if m.is_empty():
		return
	var size := room._v(m["size"])
	for d in m["list"]:
		var key := str((d as Dictionary)["node"]).trim_prefix("DYN_")
		var node: Node3D = room.dyn.get(key)
		if node:
			room.attach_box(node, size, Vector3.UP * size.y * 0.5)
			_doms.append({"node": node, "rest": room.dyn_rest[key]})
	if _doms.size() < 2:
		return
	var r0: Transform3D = _doms[0]["rest"]
	var r1: Transform3D = _doms[1]["rest"]
	_dom_pitch = r0.origin.distance_to(r1.origin)
	_dom_size = size
	var start := room.to_global(r0.origin - r0.basis.z.normalized() * 4.0)
	world.add_interactable(start, "Толкнуть домино", _dom_push, 6.0,
		{"ok": func() -> bool: return _dom_state == "up" and ride == "", "h": 4.0})


## Пока следующая костяшка стоит, предыдущая касается её верхним ребром.
## Дальше угол задаётся плоскостью соседней грани. Все вращения локальные.
func _dom_wave(front: float) -> void:
	var ahead := 0.0
	var edge := Vector3.BACK * (_dom_size.z * 0.5 + 0.012) # выступ краски на грани
	for i in range(_doms.size() - 1, -1, -1):
		var t := clampf(front - i, 0.0, 1.0)
		var limit := PI * 0.5
		if i < _doms.size() - 1:
			var gap := _dom_pitch * cos(ahead) - _dom_size.z
			limit = ahead + asin(clampf(gap / _dom_size.y, -1.0, 1.0))
		ahead = limit * t * t
		var turn := Basis(Vector3.RIGHT, ahead)
		var rest: Transform3D = _doms[i]["rest"]
		(_doms[i]["node"] as Node3D).transform = rest * Transform3D(turn, edge - turn * edge)
	if _dom_state == "falling":
		while _dom_taps < mini(floori(front), _doms.size()):
			Sfx.play("wood_tap", -5.0, 0.05, 0.9 + _dom_taps * 0.025)
			_dom_taps += 1


func _dom_push() -> void:
	if _dom_state != "up":
		return
	_dom_state = "falling"
	_dom_taps = 0
	anim.express("laugh", 2.5)
	var n := float(_doms.size())
	var fall := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	fall.tween_method(_dom_wave, 0.0, n, n * 0.125)
	await fall.finished
	var last: Node3D = _doms.back()["node"]
	Sfx.play("chime_up", -8.0)
	Fx.sparks(self, last.global_position + Vector3.UP * 2.0, 40, 9.0, Color(0.6, 0.9, 1.0))
	await get_tree().create_timer(4.0).timeout
	_dom_state = "rising"
	Sfx.play("tp_in", -14.0)
	var rise := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	rise.tween_method(_dom_wave, n, 0.0, n * 0.085).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await rise.finished
	_dom_state = "up"


# ================================================================== мяч

func _setup_ball() -> void:
	var n: Node3D = room.dyn.get("BALL")
	if n == null:
		return
	var m := room.mark("ball")
	ball = RigidBody3D.new()
	ball.name = "Ball"
	ball.mass = 0.5
	ball.collision_layer = 8
	ball.collision_mask = 1
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.55
	pm.friction = 0.8
	ball.physics_material_override = pm
	ball.linear_damp = 0.35
	ball.angular_damp = 0.8
	ball.continuous_cd = true
	ball.max_contacts_reported = 4
	ball.contact_monitor = true
	ball.body_entered.connect(_ball_hit)
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = float(m.get("r", 6.0))
	cs.shape = sp
	ball.add_child(cs)
	add_child(ball)
	ball.global_position = n.global_position
	n.reparent(ball, true)


func _ball_hit(_body: Node) -> void:
	# При повторном входе детской в дерево сигнал может прийти раньше, чем
	# родитель и мяч вернутся в физический мир.
	if not ball.is_inside_tree() or not world.active or world.busy or _bounce_cd > 0.0:
		return
	# Изменение импульса отличает отскок от спокойного качения по доскам.
	var impact := ball.linear_velocity.distance_to(_ball_before)
	var distance := ball.global_position.distance_to(hero.global_position)
	if impact < 6.0 or distance > 60.0:
		return
	_bounce_cd = 0.13
	var gain := clampf(-20.0 + impact * 0.43, -18.0, -7.0)
	Sfx.play("ball_bounce", gain - distance * 0.29, 0.04, 1.07)


func _update_ball() -> void:
	if ball == null or _kick_cd > 0.0:
		return
	var hp := hero.global_position
	var bp := ball.global_position
	var d := Vector3(bp.x - hp.x, 0.0, bp.z - hp.z)
	var hv := Vector3(hero.velocity.x, 0.0, hero.velocity.z)
	var reach := 7.2
	if ride == "car":
		hv = Vector3(sin(_car_yaw), 0.0, cos(_car_yaw)) * _car_speed
		reach = 10.5
	elif ride != "":
		return
	if d.length() > reach or absf(bp.y - hp.y) > 9.0 or hv.length() < 2.0 or hv.dot(d) <= 0.0:
		return
	var dir := (d.normalized() * 0.6 + hv.normalized() * 0.4).normalized()
	var power := 10.0 + hv.length() * 1.3
	ball.linear_velocity = dir * power + Vector3.UP * (6.0 + power * 0.35)
	ball.angular_velocity = Vector3(dir.z, 0.0, -dir.x) * power * 0.3
	_kick_cd = 0.45
	_bounce_cd = 0.12
	Sfx.play("ball_kick", clampf(-13.0 + power * 0.3, -10.0, -4.0), 0.035)
	anim.express("laugh", 1.2)


# ================================================================== отладка

func dev_ride(kind: String, arg := "") -> void:
	match kind:
		"exc_up":
			hero.place(_exc_floor() + Vector3(0, 0, 6), 180.0)
			_exc_up()
		"exc_down":
			hero.place(EXC_DESK, -90.0)
			_exc_down()
		"zip":
			var z: Dictionary = zips[arg]
			hero.place(_zip_handle(z) + Vector3(0, -2.0, 0), 0.0)
			_zip_go(arg)
		"train":
			room.train_s = room._closest_s(room.mark_pos("station")) + 0.5
			room.train_wait = 5.0
			room._place_train()
			_train_board()
		"car":
			_car_enter(int(arg))
		"car_exit":
			_car_exit()
		"drum":
			var m := room.mark("drum_" + arg)
			hero.place(room.v(m["pos"]) + Vector3(0, 0.1, 9), 180.0)
			_drum_go(arg)
		"slide":
			hero.place(_slide_pts[0] + Vector3(-2, 0.2, 0), 90.0)
			_slide_go()
		"btn":
			_btn_press()
		"pc_sit":
			_pc_sit()
		"pc_stand":
			_pc_stand()
		"type":
			for ch in arg:
				pc_ui.type(ch.to_upper())
		"keys":
			# как будто печатают на настоящей клавиатуре в русской раскладке
			for ch in arg:
				var e := InputEventKey.new()
				e.pressed = true
				var up := ch.to_upper()
				for phys in _phys_map:
					var idx: int = _phys_map[phys]
					if idx < _keys.size() and str((_keys[idx] as Dictionary)["ch"]) == up:
						e.physical_keycode = phys
						e.keycode = phys
				if ch == " ":
					e.physical_keycode = KEY_SPACE
					e.keycode = KEY_SPACE
				e.unicode = ch.unicode_at(0)
				Input.parse_input_event(e)
		"phone":
			for ch in arg:
				var i: int = phone_ui._labels.find(ch)
				if i >= 0:
					phone_ui.press(i)
		"dom":
			_dom_push()
		"kick":
			ball.linear_velocity = Vector3(14, 10, -6)
