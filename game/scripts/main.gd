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
## Открытый мир: детская (1 = 1 см). «Внутри устройства» — свой уровень (пульт: 1 = 1 мм).
var playroom: Playroom
var area := "room"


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
	hero.footstep.connect(Sfx.step)
	hero.jumped.connect(func(): Sfx.play("jump", -10.0, 0.06))
	hero.landed.connect(func(i: float): Sfx.play("land", clampf(-20.0 + i * 1.2, -20.0, -6.0), 0.08))
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	episode = Episode1.new()
	episode.name = "Episode"
	add_child(episode)
	episode.setup(self)
	playroom = Playroom.new()
	playroom.name = "Playroom"
	add_child(playroom)
	set_area("room")
	var sp := playroom.spawn_point()
	hero.place(sp.origin, rad_to_deg(sp.basis.get_euler().y))
	hud.bind(self)
	menu = Menu.new()
	menu.name = "Menu"
	add_child(menu)
	Game.apply_settings()
	rig.mouse_sensitivity = 0.0024 * float(Game.settings["mouse"])
	Game.quality_changed.connect(_apply_quality)
	_apply_quality(Game.quality)
	if Dev.is_shooting():
		pass
	elif Game.skip_menu_once:
		Game.skip_menu_once = false
		episode.start()
	else:
		menu.play_pressed.connect(_on_play)
		menu.show_page("main")
		episode.menu_idle()


# Автоподстройка: если в первые секунды игры кадров меньше 30 — графика на ступень ниже.
var _perf_t := 0.0
var _perf_frames := 0
var _perf_checks := 0


func _process(delta: float) -> void:
	if Dev.is_shooting() or _perf_checks >= 2 or menu.is_open() or episode.stage in ["menu", "intro"]:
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


## «Играть» → экран выбора крохи → интро эпизода.
func _on_play() -> void:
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
	episode.start()


func _on_select_cancelled() -> void:
	if select:
		select.close()
		select = null
	menu.show_page("main")
	episode.menu_idle(true)


## Где сейчас крохи: «room» — детская, «remote» — внутри пульта.
## Неактивный мир убирается из дерева целиком (свет, коллизии, обработка).
func set_area(a: String) -> void:
	area = a
	if a == "room":
		if level.is_inside_tree():
			remove_child(level)
		if not playroom.is_inside_tree():
			add_child(playroom)
	else:
		if playroom.is_inside_tree():
			remove_child(playroom)
		if not level.is_inside_tree():
			add_child(level)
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
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q <= Game.Quality.MEDIUM else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = [0.67, 0.8, 1.0, 1.0][q]
	vp.positional_shadow_atlas_size = 2048 if q == Game.Quality.LOW else 4096
	RenderingServer.directional_shadow_atlas_set_size(2048 if q == Game.Quality.LOW else 4096, true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if not menu.is_open() and episode.stage != "menu":
			menu.set_paused(true)
			get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	# клик по окну во время игры снова захватывает мышь (после Alt+Tab и т.п.)
	if event is InputEventMouseButton and event.pressed and not menu.is_open() \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and episode.stage != "menu":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- Хуки для Dev-съёмки -------------------------------------------------

func dev_place_hero(pos: Vector3, yaw_deg: float) -> void:
	hero.place(pos, yaw_deg)


func dev_camera(cam_pos: Vector3, look_pos: Vector3, focus: float) -> void:
	rig.dev_pose(cam_pos, look_pos, focus)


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
	if p == "main" and episode.stage != "menu":
		episode.stage = "menu"
		episode.menu_idle()
	# как в настоящем запуске: «Играть» ведёт на выбор героя
	if p == "main" and not menu.play_pressed.is_connected(_on_play):
		menu.play_pressed.connect(_on_play)
	menu.show_page(p, "main")


func dev_quality(q: int) -> void:
	Game.set_quality(q)


func dev_fps(tag := "") -> void:
	print("FPS ", tag, " q=", Game.quality, " fps=", Engine.get_frames_per_second(), " ms=", snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01))


func dev_start() -> void:
	episode.stage = "menu"
	menu.hide_all()
	_on_hero_confirmed(Game.hero_id)


## Экран выбора героя для съёмки: id — кого выбрать заранее (без сохранения).
func dev_select(id := "") -> void:
	if id != "":
		Game.hero_id = id
	episode.stage = "menu"
	hero.input_enabled = false
	menu.hide_all()
	_on_play()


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


func dev_task(text: String) -> void:
	hud.set_task(text)


func dev_face(face: int) -> void:
	level.screens_react(face, 999.0)


func dev_env(prop: String, value) -> void:
	world_env.environment.set(prop, value)
	print("dev_env ", prop, " = ", value)


func dev_area(a: String) -> void:
	set_area(a)


func dev_fixed(id: String, on := true) -> void:
	playroom.set_fixed(id, on)


func dev_beacons(on: bool) -> void:
	Dev.beacons = on
