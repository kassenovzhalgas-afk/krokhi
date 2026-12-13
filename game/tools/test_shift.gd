extends "res://scripts/main.gd"
## godot --headless --path game res://tools/test_shift.tscn
## Изменения прогресса только в памяти, через тот же режим, что у съёмки кадров.

var failures := 0
var checks := 0
var photos: Image


func _ready() -> void:
	Dev.args["shots"] = "audit"
	Progress.reset(false)
	super()
	_audit.call_deferred()


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(msg)


func _frames(n := 3) -> void:
	for i in n:
		await get_tree().process_frame


func _audit() -> void:
	var capture := OS.get_cmdline_user_args().has("--photos")
	if capture:
		photos = Image.create(900, 846, false, Image.FORMAT_RGB8)
		photos.fill(Color.BLACK)
	await _frames(5)
	menu.show_page("controls", "main")
	await _frames()
	var keys: Array = menu.pages["controls"].find_children("*", "Control", true, false)
	var nkeys := 0
	for k in keys:
		if k is Menu.KeyRow:
			nkeys += 1
			var x := 0.0
			for key in k.keys:
				x += UiKit.key_width(key, 16) + 6
			_check(maxf(170, x + 10) + UiKit.text_width(UiKit.toy(0.6), k.text, 21) <= k.size.x, "Колонка " + k.text)
	_check(nkeys == 12, "Число строк управления")
	menu.hide_all()
	Progress.tutorial_done = true
	dev_room()
	await _frames(10)
	var map := world.map
	var ids := TaskDefs.ids()
	ids.append("camp")
	var layouts := [Vector2i(1920, 1080), Vector2i(1920, 1200), Vector2i(2560, 1080), Vector2i(1920, 1440)]
	if capture:
		layouts.resize(1)
	for layout in layouts:
		if not capture:
			get_window().content_scale_size = layout
			get_window().size = layout
			await _frames()
		map.open("lamp")
		await _frames(20 if capture else 4)
		print("MAP ", map.root.size, " card=", map.card.size, " plan=", map.view.size)
		_check(map.is_open and get_tree().paused, "Карта должна остановить мир")
		_check(map.header.get_rect().end.y + 14 <= map.view.position.y, "Заголовок заходит на рамку")
		_check(map.counters.position.x > map.header.get_rect().end.x, "Счётчик заходит на заголовок")
		_check(map.legend.position.y >= map.view.get_rect().end.y + 14, "Подпись заходит на план")
		_check(map.hint.get_rect().end.y < map.root.size.y, "Нижняя строка выходит за рамку")
		_check(map.view.pins.size() == 10, "Количество меток")
		for pin in map.view.pins:
			_check(map.view._pick(pin.p) == pin.id, "Промах по " + pin.id)
			for other in map.view.pins:
				if pin != other:
					_check(pin.p.distance_to(other.p) >= 90, "Метки наложились %s %s" % [pin.id,other.id])
		if capture:
			await RenderingServer.frame_post_draw
			var frame := get_viewport().get_texture().get_image()
			frame.convert(Image.FORMAT_RGB8)
			frame.resize(900, 506, Image.INTERPOLATE_LANCZOS)
			photos.blit_rect(frame, Rect2i(0, 0, 900, 506), Vector2i.ZERO)
		var first_image: Image
		if capture:
			first_image = map.pvp.get_texture().get_image()
		for i in ids.size():
			var id: String = ids[i]
			map.select(id)
			await _frames(4)
			_check(map.card.get_rect().end.y < map.root.size.y, "Карточка " + id)
			_check(map.card.size.x <= 564.5, "Слишком широкая карточка " + id)
			_check(map.c_title.get_line_count() <= 2, "Название " + id)
			_check(map.b_tp.visible == (id == "camp" or Progress.is_done(id)), "Телепорт " + id)
			if capture:
				await RenderingServer.frame_post_draw
				var photo := map.pvp.get_texture().get_image()
				if id == "lamp":
					var delta_photo := first_image.compute_image_metrics(photo, false)
					print("PHOTO_DELTA ", delta_photo)
					_check(float(delta_photo["mean"]) < 0.04, "Первый кадр лампы не совпадает с повторным")
				photo.convert(Image.FORMAT_RGB8)
				photo.resize(220, 112, Image.INTERPOLATE_LANCZOS)
				photos.blit_rect(photo, Rect2i(0, 0, 220, 112), Vector2i(i % 4 * 225, 506 + int(i / 4.0) * 113))
		map.select("remote")
		map._track()
		_check(Progress.tracked == "remote", "Установка цели")
		map._track()
		_check(Progress.tracked == "", "Удаление цели")
		await map.close()
		_check(not get_tree().paused, "Возобновление после карты")
	if capture:
		photos.save_png("user://review.png")
		print("PHOTO ", ProjectSettings.globalize_path("user://review.png"))
	else:
		for t in TaskDefs.LIST:
			_check(Progress.is_unlocked(t.id), "Заблокировано " + t.id)
			Progress.record(t.id, 2, t.par, [true, false, true])
			_check(Progress.best_goals[t.id] == [true, false, true], "Условия наград")
		_check(Progress.total_stars() == 18, "Сумма наград")
		map.open("rc")
		await _frames(4)
		_check(map.b_tp.visible and not map.b_tp.disabled and map.card.get_rect().end.y < map.root.size.y, "Телепорт после починки")
		await map.close()
		for t in TaskDefs.LIST:
			if t.id == "remote":
				continue
			dev_device(t.id, false)
			await _frames(7)
			_check(repair.active and dev_level.is_inside_tree() and not playroom.is_inside_tree(), "Загрузка " + t.id)
			_check(hero.global_position.is_finite() and hero.global_position.y >= -0.02, "Спавн " + t.id)
			_check(_repair_seconds > 0, "Ход времени " + t.id)
			var before := _repair_seconds
			get_tree().paused = true
			await _frames(3)
			_check(_repair_seconds == before, "Пауза " + t.id)
			get_tree().paused = false
		_close_device()
		set_area("room")
		_enter_device("remote")
		await _frames(6)
		_check(level.is_inside_tree() and episode.active and episode.stage == "intro", "Вход в пульт")
		_check(_repair_seconds == 0.0, "Таймер во вступлении")
	await Sfx.drain()
	print("SHIFT checks=", checks, " failures=", failures)
	get_tree().quit(1 if failures else 0)
