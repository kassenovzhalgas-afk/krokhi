extends Node
## Глобальное: управление (WASD работает и на русской раскладке —
## клавиши привязаны по физическому положению), качество графики, пауза.

signal quality_changed(level: int)
signal hero_changed

const HERO_NAMES := {"Iskra": "Искра", "Stella": "Стелла", "Volt": "Вольт"}
const DEFAULT_HERO := "Iskra"
## Карточки героев для экрана выбора (характер — только для настроения, на игру не влияет).
const HERO_INFO := {
	"Iskra": {
		"acc": "Искру",
		"tag": "Мастер пайки",
		"desc": "За работой поёт. Если вдруг\nстало тихо, значит, что-то\nуже искрит.",
		"quip": "Паяльник остывает! Давай скорее назад.",
	},
	"Stella": {
		"acc": "Стеллу",
		"tag": "Знаток схем",
		"desc": "Даже на обратной стороне\nфантика у неё поместится\nсхема целого телевизора.",
		"quip": "Пока стоим — пересчитаю ток ещё разок.",
	},
	"Volt": {
		"acc": "Вольта",
		"tag": "Изобретатель",
		"desc": "В карманах гремят винтики.\nВольт помнит, из какой\nигрушки каждый из них.",
		"quip": "Перерыв? Ладно, протру очки.",
	},
}
var hero_id := DEFAULT_HERO

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

var quality: int = Quality.HIGH
## Перезапуск эпизода без главного меню.
var skip_menu_once := false

const SETTINGS_PATH := "user://settings.cfg"
var settings := {
	"quality": -1,
	"music": 0.8,
	"sfx": 0.9,
	"ambience": 0.8,
	"fullscreen": true,
	"mouse": 1.0,
	"hero": DEFAULT_HERO,
}


var _quitting := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	get_tree().root.close_requested.connect(request_quit)
	if Visuals.is_compat():
		# Свет создают десятки скриптов. Правка после кадра видит их итоговые настройки.
		get_tree().node_added.connect(func(n: Node):
			if n is Light3D:
				Visuals.adapt_light.call_deferred(n))
	_setup_input()
	load_settings()
	hero_id = str(settings["hero"])
	if not HERO_NAMES.has(hero_id):
		hero_id = DEFAULT_HERO
	# Аргумент для съёмки и тестов действует только до конца сеанса.
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--hero="):
			var value := option.trim_prefix("--hero=")
			for id: String in HERO_NAMES.keys() + ["Original"]:
				if id.nocasecmp_to(value) == 0:
					hero_id = id


## Кнопка окна и выход из меню одинаково завершают воспроизведение звука.
func request_quit() -> void:
	if _quitting:
		return
	_quitting = true
	await Sfx.drain()
	get_tree().quit()


func hero_name(id := "") -> String:
	return HERO_NAMES.get(id if id != "" else hero_id, HERO_NAMES[DEFAULT_HERO])


func hero_info(id := "") -> Dictionary:
	return HERO_INFO.get(id if id != "" else hero_id, HERO_INFO[DEFAULT_HERO])


func select_hero(id: String) -> void:
	if not HERO_NAMES.has(id):
		return
	hero_id = id
	settings["hero"] = id
	save_settings()
	hero_changed.emit()


func set_quality(level: int) -> void:
	quality = clampi(level, Quality.LOW, Quality.ULTRA)
	settings["quality"] = quality
	quality_changed.emit(quality)


## Браузерная версия (itch.io): WebGL 2, рендер Compatibility.
func is_web() -> bool:
	return OS.has_feature("web")


## Первый запуск: качество по видеокарте (встроенной — пониже, чтобы было плавно).
## В браузере пресеты меняют только сглаживание и тени, 3D всегда в полном разрешении окна.
func guess_quality() -> int:
	if is_web():
		return Quality.HIGH
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	if gpu.contains("uhd") or gpu.contains("hd graphics") or gpu.contains("intel(r) graphics"):
		return Quality.LOW
	if gpu.contains("iris") or gpu.contains("radeon(tm) graphics") or gpu.contains("vega") or gpu.contains("arc(tm) graphics"):
		return Quality.MEDIUM
	return Quality.HIGH


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		for k in settings.keys():
			settings[k] = cfg.get_value("settings", k, settings[k])
	# Испорченный или чужой файл настроек не должен ломать запуск.
	if typeof(settings["quality"]) not in [TYPE_INT, TYPE_FLOAT] or int(settings["quality"]) < 0 \
			or int(settings["quality"]) > Quality.ULTRA:
		settings["quality"] = guess_quality()
	for k in ["music", "sfx", "ambience", "mouse"]:
		if typeof(settings[k]) not in [TYPE_INT, TYPE_FLOAT]:
			settings[k] = 1.0
	settings["fullscreen"] = bool(settings["fullscreen"]) if typeof(settings["fullscreen"]) == TYPE_BOOL else true
	quality = int(settings["quality"])


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in settings.keys():
		cfg.set_value("settings", k, settings[k])
	cfg.save(SETTINGS_PATH)


## Звук, окно — всё, кроме качества (его применяет сцена через quality_changed).
func apply_settings() -> void:
	Sfx.set_bus_linear("Music", float(settings["music"]))
	Sfx.set_bus_linear("SFX", float(settings["sfx"]))
	Sfx.set_bus_linear("Ambience", float(settings["ambience"]))
	# В браузере полный экран включает кнопка itch.io: без клика игрока вкладка откажет.
	if not Dev.is_shooting() and not is_web():
		var fs: bool = settings["fullscreen"]
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)


# --- Управление ---------------------------------------------------------

func _setup_input() -> void:
	_keys("move_forward", [KEY_W, KEY_UP])
	_keys("move_back", [KEY_S, KEY_DOWN])
	_keys("move_left", [KEY_A, KEY_LEFT])
	_keys("move_right", [KEY_D, KEY_RIGHT])
	_keys("jump", [KEY_SPACE])
	_keys("interact", [KEY_E])
	_keys("drop", [KEY_Q])
	_keys("advance", [KEY_ENTER, KEY_KP_ENTER])
	_keys("notebook", [KEY_TAB])
	_keys("pause", [KEY_ESCAPE])
	_keys("hint", [KEY_H])
	_keys("map", [KEY_M])
	_keys("board", [KEY_F])
	_keys("boost", [KEY_SHIFT])

	# У UI-действий в стандартной раскладке Godot могут быть только клавиши.
	_joy_button("ui_accept", JOY_BUTTON_A)
	_joy_button("ui_cancel", JOY_BUTTON_B)
	_joy_button("jump", JOY_BUTTON_A)
	_joy_button("advance", JOY_BUTTON_A)
	_joy_button("interact", JOY_BUTTON_X)
	_joy_button("drop", JOY_BUTTON_B)
	_joy_button("pause", JOY_BUTTON_START)
	_joy_button("hint", JOY_BUTTON_Y)
	_joy_button("notebook", JOY_BUTTON_BACK)
	_joy_button("map", JOY_BUTTON_RIGHT_SHOULDER)
	_joy_button("board", JOY_BUTTON_LEFT_SHOULDER)
	_joy_axis("boost", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_joy_button("zoom_in", JOY_BUTTON_DPAD_UP)
	_joy_button("zoom_out", JOY_BUTTON_DPAD_DOWN)
	_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_joy_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_joy_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_joy_axis("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_joy_axis("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_joy_axis("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_joy_axis("look_down", JOY_AXIS_RIGHT_Y, 1.0)

	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	_ensure("advance")
	InputMap.action_add_event("advance", click)


func _ensure(action: StringName) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)


func _keys(action: StringName, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _joy_button(action: StringName, button: JoyButton) -> void:
	_ensure(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	if not InputMap.action_has_event(action, ev):
		InputMap.action_add_event(action, ev)


func _joy_axis(action: StringName, axis: JoyAxis, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)
