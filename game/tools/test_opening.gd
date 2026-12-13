extends "res://scripts/main.gd"
## Проверка входа в игру. Использовать отдельную папку сохранений и --fixed-fps 30.

var checks := 0
var failures := 0
var out := ""


func _ready() -> void:
	Dev.args["shots"] = "audit"
	Progress.reset(false)
	Progress.tutorial_done = true
	Game.hero_id = "Iskra"
	super()
	out = Dev.args.get("capture", "")
	_audit.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(ok: bool, info: String) -> void:
	checks += 1
	if not ok:
		push_error(info)
		failures += 1


func _shot(label: String) -> void:
	if not out.is_empty():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join(label + ".png"))


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var key := InputEventJoypadButton.new()
		key.button_index = button
		key.pressed = pressed
		get_viewport().push_input(key)


func _click(p: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = p
		get_viewport().push_input(event, true)


func _audit() -> void:
	dev_menu("main")
	world.menu_idle()
	await _frames(38)
	var first := get_viewport().gui_get_focus_owner() as Button
	_check(first != null and first.name == "Play", "Начальный фокус")
	await _shot("menu")
	for name_ in ["book", "sliders"]:
		var b := menu.pages.main.find_child(name_, true, false) as Button
		b.grab_focus()
		b.pressed.emit()
		await _frames(8)
		_check(menu.page == ("settings" if name_ == "sliders" else "controls"), "Раздел меню")
		_pad(JOY_BUTTON_B)
		await _frames(5)
		_check(b.has_focus(), "Возврат фокуса")
	if out.is_empty():
		first.pressed.emit()
		await _frames(10)
		dev_intro_skip()
		await _frames(80)
		var prior := intro.select
		_click(prior.plates.rect_for(2).get_center())
		await _frames(3)
		_check(prior.card.id == "Volt" and not prior.busy, "Выбор мышью")
		_pad(JOY_BUTTON_B)
		await _frames(18)
		_check(menu.page == "main" and intro == null and hud.visible, "Отмена выбора")
		_check(not is_instance_valid(prior), "Удаление сцены выбора")
		_check(not world.active and not get_tree().paused, "Возврат в меню")
	_click(first.get_global_rect().get_center())
	await _frames(8)
	dev_intro_skip()
	await _frames(84)
	var pick := intro.select
	_check(is_instance_valid(pick) and not pick.busy and pick._follow, "Переход к выбору")
	var layouts := [Vector2i(1920, 1080), Vector2i(1920, 1200), Vector2i(1920, 1440), Vector2i(2560, 1080)]
	if not out.is_empty():
		layouts.resize(1)
	for layout in layouts:
		if out.is_empty():
			get_window().content_scale_size = layout
			get_window().size = layout
			await _frames(5)
		var baseline := 0.0
		var prev := 0.0
		for i in 3:
			pick.select(i)
			await _frames(28)
			var id: String = HeroSelect.IDS[i]
			_check(pick.card.id == id and pick.go.caption.ends_with(Game.hero_info(id).acc), "Профиль " + id)
			for line in str(Game.hero_info(id).desc).split("\n"):
				_check(UiKit.text_width(UiKit.toy(0.48), line, 28) < pick.card.size.x - 98, "Текст " + line)
			var go_rect := pick.go.get_global_rect()
			_check(UiKit.text_width(UiKit.toy(1.05), pick.go.caption, 40) + 158 < go_rect.size.x, "Кнопка " + id)
			_check(go_rect.position.y - pick.card.get_global_rect().end.y >= 34, "Кнопка под листком")
			_check(go_rect.end.y < pick.hints.position.y, "Подсказки и выбор")
			_check(pick._pick(go_rect.get_center()) == -1, "Перехват кнопки")
			for j in 3:
				var tag := pick.plates.rect_for(j)
				var pt := pick._screen_head(j)
				if j == 0:
					baseline = tag.position.y
					prev = go_rect.end.x
				_check(tag.position.x > prev and absf(tag.position.y - baseline) <= 1, "Интервал имён")
				_check(tag.end.x < pick.ui.size.x and tag.end.y < pick.hints.position.y, "Имя обрезано")
				_check(pt.x > go_rect.end.x + 85 and pt.x < pick.ui.size.x - 85, "Герой за краем")
				_check(pick._pick(pt) == j and pick._pick(tag.get_center()) == j, "Нажатие по герою или имени")
				prev = tag.end.x
			await _shot(id)
		print("OPENING ", pick.ui.size, " nameplates y=", baseline, " edge=", prev)
	pick.step(1)
	pick.step(1)
	pick.step(-1)
	_check(pick.card.id == "Iskra" and pick.go.caption.ends_with("Искру"), "Быстрый выбор")
	_pad(JOY_BUTTON_A)
	await _frames(45)
	_check(intro.phase == "b", "Подтверждение с геймпада")
	dev_intro_skip()
	for i in 120:
		await _frames(1)
		if intro and intro.title_box.visible:
			break
	_check(intro and intro.title_box.visible, "Заставка")
	await _frames(34)
	await _shot("title")
	await _frames(96)
	_check(mode == "room" and world.active and hud.hints.visible, "Управление в комнате")
	var kb := InputEventKey.new()
	kb.keycode = KEY_W
	get_viewport().push_input(kb)
	await _frames(3)
	_check(not hud.hints.pad, "Подсказки клавиатуры")
	await _shot("room")
	_pad(JOY_BUTTON_X)
	_check(hud.hints.pad, "Подсказки геймпада")
	print("OPENING checks=", checks, " failures=", failures)
	await Sfx.drain()
	get_tree().quit(1 if failures else 0)
