extends SceneTree
## Godot 4.8 после импорта. Отдельный HOME для настроек и прогресса.
## HOME="$(mktemp -d)/motion-qa" godot --headless --fixed-fps 60 --path game --script res://tools/test_motion.gd

var main: Node
var hero: CharacterBody3D
var rig: Node3D
var failures := {}
var jumps := 0
var landings := 0
var reachable := 0


func _initialize() -> void:
	if not OS.get_user_data_dir().contains("/motion-qa/"):
		printerr("Запустите тест во временном HOME по инструкции в test_motion.gd.")
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok and not failures.has(message):
		failures[message] = true
		printerr("FAIL ", message)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _contact(pos: Vector3, y: float, id: String) -> void:
	hero.place(pos)
	await _frames(30)
	_check(hero.is_on_floor() and absf(hero.position.y - y) < 0.025, id + " • опора")
	var skeleton: Skeleton3D = hero.get_node("Animator")._rig.skeleton
	for side in ["L", "R"]:
		var ankle: int = hero.get_node("Animator")._rig._bone("Foot." + side)
		_check(ankle >= 0, id + " • стопа " + side)
		var pose := skeleton.get_bone_global_pose(ankle) * skeleton.get_bone_global_rest(ankle).affine_inverse()
		var x := 0.23125 if side == "L" else -0.23125
		var sole := skeleton.to_global(pose * Vector3(x, 0, 0.08125))
		_check(absf(sole.y - y) < 0.03, id + " • подошва " + side + " " + str(sole.y))


## Не отпускаем кнопку для одиночного прыжка. При двойном делаем и третье нажатие.
func _jump(id: String, twice := true, cargo := false) -> float:
	var start := hero.position.y
	var apex := 0.0
	jumps = 0
	landings = 0
	var second := 16 if cargo else 22
	for i in 90:
		if i == 0 or (twice and i in [second, second + 8]):
			Input.action_press("jump")
		if twice and i in [second - 1, second + 7]:
			Input.action_release("jump")
		await physics_frame
		apex = maxf(apex, hero.position.y - start)
	_check(jumps == (2 if twice else 1), id + " • число толчков " + str(jumps))
	_check(landings == 1 and hero.is_on_floor(), id + " • приземление")
	_check(absf(hero.position.y - start) < 0.025, id + " • возврат на опору")
	Input.action_release("jump")
	return apex


## Заполняем свободный участок платы от входа капсулой игрока и
## проверяем наличие подхода к каждому действию даже без прыжков.
func _approach(id: String) -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = hero.get_node("Collision").shape
	query.collision_mask = hero.collision_mask
	var space := hero.get_world_3d().direct_space_state
	var start := Vector2i(roundi(hero.position.x), roundi(hero.position.z))
	var pending := [start]
	var visited := {start: true}
	var acts: Array = main.repair.acts.duplicate()
	var total := acts.size()
	while not pending.is_empty() and not acts.is_empty():
		var cell: Vector2i = pending.pop_back()
		var p := Vector3(cell.x, 0.04, cell.y)
		query.transform = Transform3D(Basis.IDENTITY, p) * hero.get_node("Collision").transform
		if not space.intersect_shape(query, 1).is_empty():
			continue
		for j in range(acts.size() - 1, -1, -1):
			var target: Vector3 = acts[j].pos
			if Vector2(cell.x - target.x, cell.y - target.z).length() < float(acts[j].r):
				acts.remove_at(j)
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + offset * 2
			if not visited.has(next) and absi(next.x) < 61 and absi(next.y) < 61:
				visited[next] = true
				pending.append(next)
	for act in acts:
		_check(false, id + " • нет подхода к " + str(act.pos))
	reachable += total - acts.size()


## Проходим через щель выключателя и через пустую подставку часов.
func _walk(start: Vector3, height: float) -> void:
	hero.place(start)
	await _frames(18)
	Input.action_press("move_forward")
	var top := 0.0
	var prev := hero.position.y
	for i in 88:
		await physics_frame
		_check(hero.is_on_floor(), "Отрыв от опоры при ходьбе")
		_check(absf(hero.position.y - prev) < 0.14, "Перепад высоты при ходьбе")
		top = maxf(top, hero.position.y)
		prev = hero.position.y
	Input.action_release("move_forward")
	_check(hero.position.z < start.z - 11.0, "Не удалось пройти через " + str(start))
	_check(absf(top - height) < 0.03, "Высота опоры " + str(top))


func _run() -> void:
	var game := root.get_node("Game")
	game.settings.fullscreen = false
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.menu.hide_all()
	main.world.stop_menu()
	hero = main.hero
	rig = main.rig
	rig.cutscene_release(0.0)
	rig.input_enabled = true
	hero.input_enabled = true
	hero.jumped.connect(func(): jumps += 1)
	hero.landed.connect(func(_v): landings += 1)
	for id in ["Iskra", "Stella", "Volt"]:
		game.hero_id = id
		game.hero_changed.emit()
		await _contact(Vector3(82, 1, -75), 0.0, id + " • паркет")
		await _contact(Vector3(137, 1, 74), 0.25, id + " • дорога")
		await _contact(Vector3(-20, 1, -15), 0.4, id + " • ковёр")
		var single := await _jump(id, false)
		var double := await _jump(id)
		main.dev_carry_on()
		var cargo := await _jump(id, true, true)
		main.dev_free_hands()
		_check(single > 2.0 and single < 2.5 and double > 3.8 and double < 4.5, id + " • высота")
		_check(cargo > 2.0 and cargo < 2.6, id + " • прыжок с грузом")
		print("%s • прыжок %.3f, двойной %.3f, с грузом %.3f" % [id, single, double, cargo])
	hero.input_enabled = false
	Input.action_press("jump")
	await _frames(5)
	Input.action_release("jump")
	hero.input_enabled = true
	await _frames(5)
	_check(hero.is_on_floor() and jumps == 2, "Заблокированный ввод")
	Input.action_press("zoom_in")
	await _frames(95)
	Input.action_release("zoom_in")
	_check(absf(rig.distance - 3.0) < 0.01, "Ближний зум")
	main.set_area("remote")
	main._set_device_zoom()
	main.hud.set_mode("episode")
	rig.yaw = 0.0
	rig.pitch = -0.42
	await _contact(main.level.spawn_point().origin, 0.0, "Пульт")
	_check(absf(rig.distance - 12.0) < 0.01 and rig.spring.get_hit_length() > 11.7, "Пульт • начальный зум")
	await _jump("Пульт")
	for id in ["flashlight", "nightlight", "lamp", "speaker", "rc", "console", "garland", "clock"]:
		main.dev_device(id, false)
		var start: Vector3 = main.dev_level.spawn_point().origin
		await _frames(30)
		_check(hero.is_on_floor() and hero.position.distance_to(start) < 0.22, id + " • вход")
		_check(absf(rig.distance - 12.0) < 0.01 and rig.spring.get_hit_length() > 11.7, id + " • начальный зум")
		_approach(id)
		Input.action_press("zoom_out")
		await _frames(52)
		Input.action_release("zoom_out")
		_check(absf(rig.distance - 19.0) < 0.01 and rig.spring.get_hit_length() > 18.7, id + " • дальний зум")
		await _jump(id)
		if id == "flashlight":
			await _walk(Vector3(0, 0.2, 2), 0.0)
		if id == "clock":
			await _walk(Vector3(-18, 0.2, 36), 0.45)
			await _frames(30)
	# Максимальная дальность никогда не должна увести камеру за стену.
	var wall: Node = main.dev_level.block(hero.position + Vector3(0, 3, 3), Vector3(6, 6, 0.5))
	await _frames(24)
	_check(rig.spring.get_hit_length() < 3.0 and rig.camera.position.z < 3.0, "Камера за стеной")
	wall.queue_free()
	await _frames(24)
	_check(rig.spring.get_hit_length() > 18.7, "Камера после препятствия")
	main._close_device()
	_check(absf(rig._zoom_target - 3.0) < 0.01, "Восстановление зума")
	main.queue_free()
	# При --fixed-fps аудиопоток отстаёт от цикла физики.
	for audio: AudioStreamPlayer in root.get_node("Sfx").get_children():
		audio.stop()
	OS.delay_msec(100)
	await process_frame
	await process_frame
	print("Проверено 3 героя и 9 отсеков. Доступно действий: %d. Ошибок: %d" % [reachable, failures.size()])
	quit(0 if failures.is_empty() else 1)
