extends Node3D
## Корень игры: окружение, уровень, герой, камера, интерфейс.

@onready var level: Node3D = $Level
@onready var hero: Hero = $Hero
@onready var rig: CameraRig = $CameraRig

var world_env: WorldEnvironment
var hud: Hud
var episode: Episode1
var menu: Menu
var select: HeroSelect
var intro: IntroCutscene
var intro_seen := false        ## катсцена с Глюком — один раз за запуск, дальше сразу выбор крохи
## Открытый мир: детская (1 = 1 см). «Внутри устройства» — свой уровень (пульт: 1 = 1 мм).
var playroom: Playroom
var area := "room"
var world: OpenWorld
var mode := "menu"              ## menu — главное меню, room — детская, device — внутри устройства
var device_id := ""
var _repair_seconds := 0.0
var dev_level: DeviceLevel        ## отсек внутри устройства (кроме пульта)
var repair: DeviceRepair
var _zoom_before := -1.0          ## дальность камеры до входа в отсек


# Неактивный уровень вынут из дерева в set_area(). При перезапуске он тоже принадлежит сцене.
func _exit_tree() -> void:
	for n in [level, playroom, dev_level]:
		if is_instance_valid(n) and not n.get_parent() and not n.is_queued_for_deletion():
			n.free()


func _ready() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = Visuals.make_environment(Game.quality)
	add_child(world_env)
	rig.attributes = Visuals.make_camera_attributes(Game.quality)
	rig.camera.attributes = rig.attributes

	rig.set_target(hero)
	hero.camera_rig = rig
	if level.has_method("spawn_point"):
		var sp: Transform3D = level.spawn_point()
		hero.place(sp.origin, rad_to_deg(sp.basis.get_euler().y))
	hero.footstep.connect(func(): Sfx.step(hero.step_surface()))
	hero.jumped.connect(func():
		if not hero.driving:
			Sfx.play("jump_air" if hero.air_jumping else "jump", -10.0, 0.03))
	hero.landed.connect(func(i: float):
		if mode != "menu" and not hero.driving and i > 2.0:
			Sfx.play("land" + hero.step_surface(), clampf(-20.0 + i * 1.2, -20.0, -6.0), 0.05))
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	episode = Episode1.new()
	episode.name = "Episode"
	add_child(episode)
	episode.setup(self)
	episode.finished.connect(_on_episode_finished)
	hero.input_enabled = Dev.is_shooting()
	hud.fade_rect.color.a = 0.0
	playroom = Playroom.new()
	playroom.name = "Playroom"
	add_child(playroom)
	set_area("room")
	var sp := playroom.spawn_point()
	hero.place(sp.origin, rad_to_deg(sp.basis.get_euler().y))
	hud.bind(self)
	world = OpenWorld.new()
	world.name = "OpenWorld"
	add_child(world)
	world.setup(self)
	world.dive_requested.connect(_enter_device)
	menu = Menu.new()
	menu.name = "Menu"
	add_child(menu)
	Game.apply_settings()
	rig.mouse_sensitivity = 0.0024 * float(Game.settings["mouse"])
	Game.quality_changed.connect(_apply_quality)
	_apply_quality(Game.quality)
	if Dev.is_shooting():
		hud.set_mode("room")
	elif Game.skip_menu_once:
		Game.skip_menu_once = false
		_start_room()
	else:
		menu.play_pressed.connect(_on_play)
		menu.show_page("main")
		world.menu_idle()
	if Game.is_web():
		# Страница itch.io прячет заставку загрузки, когда готов первый кадр меню.
		RenderingServer.frame_post_draw.connect(func():
			JavaScriptBridge.eval("window.krokhiReady && window.krokhiReady()"), CONNECT_ONE_SHOT)


# Автоподстройка: если в первые секунды игры кадров меньше 30 — графика на ступень ниже.
var _perf_t := 0.0
var _perf_frames := 0
var _perf_checks := 0


## Браузер сам отпускает захват мыши по Esc и не передаёт игре эту клавишу.
## Если захват пропал посреди игры — открыть паузу, как по Esc в настольной версии.
var _was_captured := false


var _free_mouse_t := 0.0


func _watch_pointer_lock(delta: float) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var playing := mode != "menu" and not menu.is_open() and not world.map.is_open and not world.stars.is_open \
			and select == null and intro == null and not hud.end_screen.visible
	if _was_captured and not captured and playing:
		captured = false
		menu.set_paused(true)
	_was_captured = captured
	# Захват мыши браузер даёт только сразу после клика или клавиши. Если игра попросила
	# его после ролика, вкладка откажет — подсказать, что нужно щёлкнуть по игре.
	_free_mouse_t = _free_mouse_t + delta if playing and not captured and Input.mouse_mode != Input.MOUSE_MODE_HIDDEN else 0.0
	if _free_mouse_t > 1.2:
		_free_mouse_t = -8.0
		hud.show_toast("Щёлкни по игре — камера будет крутиться за мышью", 3.5)


## Страховка от «дыр»: если кроха провалился сквозь коллизию, через полсекунды
## он стоит на последней надёжной опоре (её запоминаем каждые 0,4 с на полу).
const FALL_Y := -40.0
var _safe_pos := Vector3.ZERO
var _safe_area := ""
var _safe_t := 0.0


func _fall_guard(delta: float) -> void:
	if mode == "menu" or hero.riding:
		return
	if hero.global_position.y < FALL_Y:
		if hero.driving:
			world.hover.dismount(true)
		var target := _safe_pos
		if _safe_area != area:
			var lvl: Node3D = playroom if area == "room" else (dev_level if area == "device" else level)
			if not (lvl and lvl.has_method("spawn_point")):
				return
			target = (lvl.spawn_point() as Transform3D).origin
		hero.place(target, rad_to_deg(hero.facing_yaw))
		return
	_safe_t += delta
	if _safe_t >= 0.4 and hero.is_on_floor() and not hero.driving:
		_safe_t = 0.0
		_safe_pos = hero.global_position + Vector3(0, 0.2, 0)
		_safe_area = area


func _process(delta: float) -> void:
	if Game.is_web():
		_watch_pointer_lock(delta)
	_fall_guard(delta)
	# Время попытки идёт от передачи управления до решения. Пауза останавливает _process.
	if mode == "device":
		if device_id == "remote":
			if episode.active and episode.stage not in ["intro", "menu", "done"]:
				_repair_seconds += delta
		elif repair and repair.active and not repair.intro and repair.step < repair.steps.size():
			_repair_seconds += delta
	if Dev.is_shooting() or _perf_checks >= 2 or menu.is_open() or mode == "menu" or (episode.active and episode.stage == "intro"):
		return
	_perf_t += delta
	if _perf_t < 2.0:
		return
	_perf_frames += 1
	if _perf_t >= 8.0:
		var fps := _perf_frames / (_perf_t - 2.0)
		_perf_checks += 1
		_perf_t = 0.0
		_perf_frames = 0
		if fps < 30.0 and Game.quality > Game.Quality.LOW:
			Game.set_quality(Game.quality - 1)
			Game.save_settings()
			hud.show_toast("Графика снижена до «%s» для плавности · Esc → Настройки" % Menu.QUALITY_NAMES[Game.quality], 3.5)
		else:
			_perf_checks = 2


## «Играть» → катсцена с Глюком (внутри неё — выбор крохи) → детская.
func _on_play() -> void:
	if select or intro:
		return
	if intro_seen:
		_open_select_only()
		return
	intro = IntroCutscene.new()
	intro.name = "Intro"
	add_child(intro)
	intro.setup(self)
	intro.finished.connect(_on_intro_finished)
	intro.cancelled.connect(_on_select_cancelled)
	intro.play()


func _on_intro_finished(id: String) -> void:
	intro = null
	intro_seen = true
	Game.select_hero(id)
	_start_room()


## Старый путь без катсцены: сразу экран выбора.
func _open_select_only() -> void:
	if select:
		return
	select = HeroSelect.new()
	select.name = "HeroSelect"
	add_child(select)
	select.setup(self)
	select.confirmed.connect(_on_hero_confirmed)
	select.cancelled.connect(_on_select_cancelled)
	select.open()


func _on_hero_confirmed(id: String) -> void:
	Game.select_hero(id)
	await hud.fade_to(1.0, 0.55)
	if select:
		select.close()
		select = null
	_start_room()


func _on_select_cancelled() -> void:
	intro = null
	if select:
		select.close()
		select = null
	menu.show_page("main")
	world.menu_idle(true)


## Детская: кроха у лагеря, камера за спиной, дальше — открытый мир.
func _start_room() -> void:
	mode = "room"
	world.stop_menu()
	set_area("room")
	var sp := playroom.spawn_point()
	hero.place(sp.origin, rad_to_deg(sp.basis.get_euler().y))
	hero.velocity = Vector3.ZERO
	world._snap_camera(sp.origin, sp.origin + hero.forward() * 10.0)
	rig.cutscene_release(0.0)
	Sfx.room_mix()
	await get_tree().physics_frame
	await get_tree().physics_frame
	hud.fade_to(0.0, 1.0)
	world.start()


## Кроха залез внутрь устройства (OpenWorld.dive уже закрыл экран шторкой).
func _enter_device(id: String) -> void:
	mode = "device"
	device_id = id
	_repair_seconds = 0.0
	if id == "remote":
		if episode.stage != "menu":
			_fresh_remote()
		set_area("remote")
		_set_device_zoom()
		hud.set_mode("episode")
		episode.begin_dive()
	else:
		_open_device(id)


## Отсек устройства: плата, корпус, детали и головоломка (DeviceRepair).
func _open_device(id: String, intro := true) -> void:
	_close_device()
	hud.skip_all()
	hud.reset_task()
	dev_level = DeviceLevel.new(id)
	dev_level.name = "DeviceBay"
	set_area("device")
	Sfx.board_mix(id)
	repair = DeviceRepair.new()
	repair.name = "Repair"
	add_child(repair)
	repair.setup(self, dev_level, id)
	hud.device = repair
	hud.set_mode("device")
	var sp := dev_level.spawn_point()
	hero.place(sp.origin, rad_to_deg(sp.basis.get_euler().y))
	hero.velocity = Vector3.ZERO
	world._snap_camera(sp.origin, sp.origin + Vector3(0, 0, -10))
	# детали в отсеке крупные — камера дальше и выше, чтобы видеть стол целиком
	_set_device_zoom()
	rig.pitch = -0.42
	rig._apply_rotation()
	repair.finished.connect(func(fixed: bool, mistakes: int):
		_leave_device(id, fixed, mistakes, _repair_seconds))
	if intro:
		repair.start()
	else:
		repair.start_quick()


func _set_device_zoom() -> void:
	if _zoom_before < 0.0:
		_zoom_before = rig._zoom_target
	rig._zoom_target = maxf(_zoom_before, 12.0)
	rig.distance = rig._zoom_target


func _close_device() -> void:
	if _zoom_before > 0.0:
		rig._zoom_target = _zoom_before
		rig.distance = _zoom_before
		_zoom_before = -1.0
	if repair:
		repair.active = false
		repair.queue_free()
		repair = null
	if hud:
		hud.device = null
	if dev_level:
		if dev_level.is_inside_tree():
			remove_child(dev_level)
		dev_level.queue_free()
		dev_level = null


func _on_episode_finished(fixed: bool, mistakes: int) -> void:
	_leave_device("remote", fixed, mistakes, _repair_seconds)


## Повторная починка пульта: новая плата и новый эпизод (старые — со всеми впаянными деталями).
func _fresh_remote() -> void:
	var old_level := level
	var old_ep := episode
	if old_level.is_inside_tree():
		remove_child(old_level)
	old_level.queue_free()
	remove_child(old_ep)
	old_ep.queue_free()
	level = (load("res://scenes/levels/remote.tscn") as PackedScene).instantiate() as Node3D
	level.name = "Level"
	add_child(level)
	episode = Episode1.new()
	episode.name = "Episode"
	add_child(episode)
	episode.setup(self)
	episode.finished.connect(_on_episode_finished)
	hud.level = level
	hud.episode = episode
	hud.minimap._L = {}
	hud.minimap._keys.clear()


## Выход из устройства: обратно в детскую, а если починил — итоги со звёздами.
func _leave_device(id: String, fixed: bool, mistakes: int, secs: float) -> void:
	await hud.fade_to(1.0, 0.45)
	episode.active = false
	set_area("room")
	_close_device()
	Sfx.room_mix()
	mode = "room"
	device_id = ""
	rig.cutscene_release(0.0)
	await world.come_back(id)
	await hud.fade_to(0.0, 0.6)
	if fixed:
		await world.finish_repair(id, mistakes, secs)


## Где сейчас крохи: «room» — детская, «remote» — внутри пульта.
## Неактивный мир убирается из дерева целиком (свет, коллизии, обработка).
func set_area(a: String) -> void:
	area = a
	var want: Node3D = playroom if a == "room" else (dev_level if a == "device" else level)
	for n: Node3D in [playroom, level, dev_level]:
		if n and n != want and n.is_inside_tree():
			remove_child(n)
	if want and not want.is_inside_tree():
		add_child(want)
	if world_env:
		_apply_quality(Game.quality)


## Пресеты графики: окружение, глубина резкости, масштаб рендера и тени.
func _apply_quality(q: int) -> void:
	world_env.environment = Visuals.make_environment(q)
	rig.attributes = Visuals.make_camera_attributes(q)
	if area == "room":
		Visuals.tune_room(world_env.environment, rig.attributes, q)
	rig.camera.attributes = rig.attributes
	if rig.cut_cam:
		rig.cut_cam.attributes = rig.attributes
	var vp := get_viewport()
	if Visuals.is_compat():
		# Браузер: FSR и TAA нет, а растянутое 3D мылит кадр. 3D рисуется в CSS-пикселях
		# окна с запасом под ретину (×1, ×1,25, ×1,5, ×2), края сглаживает MSAA.
		var dpr := maxf(DisplayServer.screen_get_scale(), 1.0)
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = clampf([1.0, 1.25, 1.5, 2.0][q] / dpr, 0.5, 1.0)
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][q]
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q <= Game.Quality.MEDIUM else Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = [0.67, 0.8, 1.0, 1.0][q]
	vp.positional_shadow_atlas_size = 2048 if q == Game.Quality.LOW else 4096
	RenderingServer.directional_shadow_atlas_set_size(2048 if q == Game.Quality.LOW else 4096, true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if not menu.is_open() and mode != "menu" and not world.map.is_open and not world.stars.is_open:
			menu.set_paused(true)
			get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	# клик по окну во время игры снова захватывает мышь (после Alt+Tab и т.п.)
	if event is InputEventMouseButton and event.pressed and not menu.is_open() and mode != "menu" \
			and not world.map.is_open and not world.stars.is_open and select == null \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- Хуки для Dev-съёмки -------------------------------------------------

func dev_place_hero(pos: Vector3, yaw_deg: float) -> void:
	hero.place(pos, yaw_deg)


func dev_camera(cam_pos: Vector3, look_pos: Vector3, focus: float) -> void:
	rig.dev_pose(cam_pos, look_pos, focus)


func dev_ride(kind: String, arg := "") -> void:
	world.attractions.dev_ride(kind, arg)


## Прогресс с нуля только в памяти (сохранение игрока не трогаем) — для кадров обучения.
func dev_fresh() -> void:
	Progress.reset(false)
	for id in TaskDefs.ids():
		playroom.set_fixed(id, false)


## Ховерборд для съёмки: "on" — встать, "off" — сойти, "pose" — сразу на доске без анимации появления.
func dev_board(cmd := "on") -> void:
	match cmd:
		"on":
			world.hover.mount()
		"off":
			world.hover.dismount()
		"fast_off":
			world.hover.dismount(true)


func dev_camera_release() -> void:
	rig.dev_release()


func dev_carry_on() -> void:
	var dummy := Node3D.new()
	dummy.name = "DevCarry"
	add_child(dummy)
	hero.carried = dummy
	($Hero/Animator as HeroAnimator).soldering = false


func dev_solder_on() -> void:
	hero.carried = null
	($Hero/Animator as HeroAnimator).soldering = true


func dev_free_hands() -> void:
	hero.carried = null
	($Hero/Animator as HeroAnimator).soldering = false


func dev_pcb(param: String, value: float) -> void:
	var m := MaterialLibrary.get_material("pcb_mask") as ShaderMaterial
	m.set_shader_parameter(param, value)


func dev_skip(to: String) -> void:
	episode.dev_skip(to)


func dev_say() -> void:
	hud.say(Episode1.LINES["intro"])


func dev_notebook(on := true) -> void:
	hud.skip_all()
	hud.notebook_unlocked = true
	hud.show_notebook(on)


func dev_info() -> void:
	var w := episode.wire
	print("WIRE anchor=", w.anchor, " end=", w.end_point(), " len=", w.length)
	for i in range(0, w.segments + 1, 5):
		print("  p", i, " = ", w.p[i])


func dev_ep(method: String, args := []) -> void:
	episode.callv(method, args)


func dev_menu(p: String) -> void:
	if p == "":
		menu.hide_all()
		return
	if p == "main":
		world.active = false
	if p == "main" and mode != "menu":
		mode = "menu"
		world.menu_idle()
	# как в настоящем запуске: «Играть» ведёт на выбор героя
	if p == "main" and not menu.play_pressed.is_connected(_on_play):
		menu.play_pressed.connect(_on_play)
	menu.show_page(p, "main")


func dev_quality(q: int) -> void:
	Game.set_quality(q)


func dev_fps(tag := "") -> void:
	print("FPS ", tag, " q=", Game.quality, " fps=", Engine.get_frames_per_second(), " ms=", snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01))


func dev_start() -> void:
	mode = "menu"
	menu.hide_all()
	_on_hero_confirmed(Game.hero_id)


## Сразу в детскую (без меню и выбора героя).
func dev_room() -> void:
	menu.hide_all()
	hud.fade_rect.color.a = 0.0
	_start_room()


func dev_map(on := true, focus := "") -> void:
	if on:
		world.open_map(focus)
	else:
		world.map.close()


func dev_map_select(id: String) -> void:
	world.map.select(id)


func dev_teleport(id: String) -> void:
	world.teleport_to(id)


func dev_lid(id: String, on := true) -> void:
	world.open_lid(id, on)


func dev_stars(id: String, mistakes := 0, secs := 60.0) -> void:
	world.finish_repair(id, mistakes, secs)


func dev_track(id: String) -> void:
	Progress.tracked = id


## Экран выбора героя для съёмки: id — кого выбрать заранее (без сохранения).
func dev_select(id := "") -> void:
	if id != "":
		Game.hero_id = id
	mode = "menu"
	hero.input_enabled = false
	menu.hide_all()
	_open_select_only()


func dev_intro() -> void:
	intro_seen = false
	mode = "menu"
	hero.input_enabled = false
	menu.hide_all()
	_on_play()


func dev_intro_pick(id: String) -> void:
	if intro and intro.select:
		var s := intro.select
		s.busy = false
		s.select(HeroSelect.IDS.find(id))
		s.busy = false
		s._confirm()


func dev_intro_cancel() -> void:
	if intro and intro.select:
		intro.select.busy = false
		intro.select._cancel()


func dev_intro_skip() -> void:
	if intro:
		intro._skip = true
		intro._skip_now()


func dev_select_step(d: int) -> void:
	if select:
		select.busy = false
		select.step(d)


func dev_select_confirm() -> void:
	if select:
		select.busy = false
		select._confirm()


func dev_pause(on := true) -> void:
	menu.set_paused(on)


## Настоящее нажатие клавиши (через очередь ввода, как с клавиатуры).
func dev_key(key_name: String) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = OS.find_keycode_from_string(key_name)
		ev.physical_keycode = ev.keycode
		ev.pressed = down
		Input.parse_input_event(ev)


## Настоящий клик мышью в точке экрана (сначала наведение, потом нажатие и отпускание).
func dev_click(x: float, y: float) -> void:
	var at := Vector2(x, y)
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	Input.parse_input_event(mv)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = down
		Input.parse_input_event(ev)


## Сменить героя без сохранения настроек (кадры для всех трёх).
func dev_hero(id: String) -> void:
	Game.hero_id = id
	Game.hero_changed.emit()


func dev_hud(on: bool) -> void:
	hud.visible = on


func dev_hud_call(method: String, args := []) -> void:
	hud.callv(method, args)


func dev_set(node_name: String, prop: String, value) -> void:
	var n: Node = find_child(node_name, true, false)
	if n:
		n.set(prop, value)
		print("dev_set ", node_name, ".", prop, " = ", value)
	else:
		print("dev_set: нет узла ", node_name)


## Свойство у всех источников света класса cls (Light3D, OmniLight3D, SpotLight3D, DirectionalLight3D).
func dev_lights(cls: String, prop: String, value) -> void:
	var n := 0
	for l in find_children("*", cls, true, false):
		l.set(prop, value)
		n += 1
	print("dev_lights ", cls, ".", prop, " = ", value, " × ", n)


func dev_task(text: String) -> void:
	hud.set_task(text)


func dev_face(face: int) -> void:
	level.screens_react(face, 999.0)


func dev_env(prop: String, value) -> void:
	world_env.environment.set(prop, value)
	print("dev_env ", prop, " = ", value)


func dev_area(a: String) -> void:
	set_area(a)
	episode.active = a == "remote"
	hud.set_mode("episode" if a == "remote" else "room")


func dev_fixed(id: String, on := true) -> void:
	playroom.set_fixed(id, on)


func dev_beacons(on: bool) -> void:
	Dev.beacons = on


func dev_dive(id: String) -> void:
	world.dive(id)


## Сразу внутрь устройства (без нырка из детской).
func dev_device(id: String, intro := true) -> void:
	if world.stars.is_open:
		world.stars.close()
	menu.hide_all()
	world.stop_menu()
	world.active = false
	world.busy = false
	mode = "device"
	device_id = id
	_repair_seconds = 0.0
	hud.fade_to(1.0, 0.0)
	_open_device(id, intro)


func dev_speed(k: float) -> void:
	Engine.time_scale = k


## Вызов метода починки: dev_rep("dev_choose", ["copper"]).
func dev_rep(method: String, args := []) -> void:
	if repair:
		repair.callv(method, args)


func dev_finish(mistakes := 0) -> void:
	episode.active = false
	episode.finished.emit(true, mistakes)
