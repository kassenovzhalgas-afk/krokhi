extends "res://scripts/main.gd"
## Godot 4.8, из корня проекта:
## godot --headless --fixed-fps 12 --path game res://tools/test_repairs.tscn
## Два круга по всем девяти устройствам. Сохранения игрока не затрагиваются.
## Передвижение между точками заменено телепортацией, диалоги пропускаются.

var failures := 0
var checks := 0
var finished := 0
var current := ""


func _ready() -> void:
	Dev.args["shots"] = "audit"
	Progress.reset(false)
	Progress.tutorial_done = true
	super()
	_audit.call_deferred()


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("%s — %s" % [current, msg])


func _frames(n := 1) -> void:
	for i in n:
		await get_tree().process_frame
		if hud.dialog_active:
			hud.skip_all()


func _solve_remote() -> void:
	episode._take_wire()
	hero.place(episode.p_bat_plus + Vector3(1, 2, 1), 0.0)
	await episode._solder_wire()
	await _frames(3)
	hero.place(episode.p_r1 + Vector3(1, 2, 1), 0.0)
	await episode._desolder()
	await _frames(3)
	await episode._drop()
	await _frames(4)
	hero.place(episode.slot_pos.R100 + Vector3(1, 2, 1), 0.0)
	episode._take_from_tray("R100")
	await _frames(10)
	hero.place(episode.p_r1 + Vector3(1, 2, 1), 0.0)
	await episode._install()
	await _frames(4)
	_check(episode.r1 == "R100" and episode.wire_state == "soldered" and episode.stage == "power", "Сборка платы")
	# Реальное приземление должно нажать POWER без вызова _press_power из теста.
	hero.place(episode.p_power + Vector3.UP * 3.8, 0.0)
	hero.velocity = Vector3.DOWN * 2.0
	await _frames(12)
	_check(episode.busy and episode.attempts == 1, "Приземление на POWER")


func _solve_other(id: String) -> void:
	if id == "garland":
		var dead: int = repair.st.dead
		await repair._led_act(dead)
		await _frames(2)
		_check(repair.st.probed[dead] == 2, "Тестер нашёл разрыв")
		await repair._led_act(dead)
		for i in 60:
			if not repair.busy:
				break
			await _frames()
		await repair._choose("led5_red")
	else:
		await repair.dev_solve()
	await _frames(4)
	_check(not repair.busy, "Сборка завершена")
	hero.place(repair.test_pos + Vector3(0, 1.0, 3.0), 0.0)
	var action := repair._find_action()
	var ready := action.has("fn") and (action.fn as Callable).get_method() == "_press_test"
	_check(ready, "Кнопка проверки доступна")
	if ready:
		(action.fn as Callable).call()


func _audit() -> void:
	await _frames(5)
	dev_room()
	await _frames(20)
	for round_id in 2:
		for id in TaskDefs.ids():
			current = id
			_check(Progress.is_unlocked(id), "Доступ к устройству")
			_check(world.active and not world.busy and mode == "room", "Управление в комнате")
			var stand := playroom.v(world.dev_mark(id).stand)
			hero.place(stand + Vector3.UP * 0.3, 0.0)
			await _frames(6)
			var cmd := world._find_action()
			_check(cmd.has("fn") and cmd.fn.get_method() == "open_lid", "Снять крышку")
			world.open_lid(id)
			await _frames(15)
			cmd = world._find_action()
			_check(cmd.has("fn") and cmd.fn.get_method() == "dive", "Нырнуть внутрь")
			world.dive(id)
			for frame in 200:
				if mode == "device" and ((id == "remote" and episode.active and episode.stage == "wire")
						or (id != "remote" and repair and repair.active and not repair.intro)):
					break
				await _frames()
			_check(mode == "device" and device_id == id, "Вход в устройство")
			if mode != "device":
				get_tree().quit(2)
				return
			if id == "remote":
				await _solve_remote()
			else:
				await _solve_other(id)
			for frame in 360:
				if world.stars.is_open:
					break
				await _frames()
			if not world.stars.is_open:
				push_error("Нет итогов ремонта %s" % id)
				get_tree().quit(3)
				return
			_check(Progress.get_stars(id) == 3 and world.stars.stars_ctl.got == [true, true, true], "Три звезды")
			_check(world.task_state(id) == "done" and mode == "room" and world.active and not world.busy, "Возврат")
			_check(hero.input_enabled and hero.global_position.is_finite(), "Возобновление управления")
			finished += 1
			await world.stars.close()
			await _frames(6)
			if id == "remote":
				# Снятая с дерева плата не должна продолжать испускать ИК-кольца.
				var count := level.get_child_count()
				await _frames(28)
				_check(episode.led_light.light_energy == 0 and level.get_child_count() == count, "Выключение ИК-передатчика")
				if world.tutorial == "open_map":
					world.open_map("flashlight")
					await _frames(12)
					await world.map.close()
					await _frames(10)
			print("REPAIR round=", round_id + 1, " id=", id, " stars=", Progress.total_stars())
		_check(Progress.done_count() == 9 and Progress.total_stars() == 27, "Итог за круг")
	print("REPAIRS finished=", finished, " checks=", checks, " failures=", failures)
	await Sfx.drain()
	get_tree().quit(1 if failures else 0)
