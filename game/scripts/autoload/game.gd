extends Node
## Глобальное: управление (WASD работает и на русской раскладке —
## клавиши привязаны по физическому положению), качество графики, пауза.

signal quality_changed(level: int)

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

var quality: int = Quality.HIGH


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()


func set_quality(level: int) -> void:
	quality = clampi(level, Quality.LOW, Quality.ULTRA)
	quality_changed.emit(quality)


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

	_joy_button("jump", JOY_BUTTON_A)
	_joy_button("advance", JOY_BUTTON_A)
	_joy_button("interact", JOY_BUTTON_X)
	_joy_button("drop", JOY_BUTTON_B)
	_joy_button("pause", JOY_BUTTON_START)
	_joy_button("hint", JOY_BUTTON_Y)
	_joy_button("notebook", JOY_BUTTON_BACK)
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
	InputMap.action_add_event(action, ev)


func _joy_axis(action: StringName, axis: JoyAxis, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)
