extends SceneTree
## Godot 4.8, после импорта проекта. Добавьте -- --skip для проверки отмены и пропуска.
## HOME="$(mktemp -d)/glitch-qa" godot --headless --fixed-fps 60 --path game --script res://tools/test_glitch.gd

const CLIPS := ["Idle", "Appear", "Point", "Laugh", "Raise", "Surge", "Vanish"]
var errors := {}
var seen := {}
var aim_samples := 0
var max_angle := 0.0
var face_bounds := Rect2(0.5, 0.5, 0.0, 0.0)
var hand_bounds := Rect2()


func _initialize() -> void:
	# Подтверждение выбора героя пишет settings.cfg даже в режиме без графики.
	if not OS.get_user_data_dir().contains("/glitch-qa/"):
		printerr("Запустите тест во временном HOME по инструкции в test_glitch.gd.")
		quit(2)
		return
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok and not errors.has(message):
		errors[message] = true
		printerr("FAIL ", message)


func _bone(sk: Skeleton3D, key: String) -> Vector3:
	var idx := sk.find_bone(key)
	if idx < 0:
		idx = sk.find_bone(key.replace(".", "_"))
	if idx < 0:
		_check(false, "Нет кости " + key)
		return Vector3.ZERO
	return sk.to_global(sk.get_bone_global_pose(idx).origin)


func _check_model(v: Node3D) -> void:
	_check(v.skeleton.get_bone_count() >= 46, "Скелет")
	for expression in v.EXPRESSIONS:
		_check(v.face.find_blend_shape_by_name(expression) >= 0, "Мимика " + expression)
	var layers := {}
	for mesh: MeshInstance3D in v.model.find_children("*", "MeshInstance3D", true, false):
		_check(mesh.skin != null and mesh.skin.get_bind_count() > 0, "Скин " + mesh.name)
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(i) as ShaderMaterial
			var layer: int = mat.get_shader_parameter("layer")
			_check(mat.get_shader_parameter("palette") is Texture2D, "Палитра " + mesh.name)
			layers[layer] = mesh.mesh.surface_get_material(i).resource_name
	for i in v.SURFACES.size():
		_check(layers.get(i) == v.SURFACES[i], "Материал " + v.SURFACES[i])
	print("Bones ", v.skeleton.get_bone_count(), ", layers ", layers)


func _inspect(cut: Node, t: float) -> void:
	var v: Node3D = cut.villain
	var cam: Camera3D = cut.rig.cut_cam
	var size := root.get_visible_rect().size
	seen[v.player.assigned_animation] = true
	var total := 0.0
	for i in v.face.get_blend_shape_count():
		var weight: float = v.face.get_blend_shape_value(i)
		_check(weight >= -0.001, "Отрицательный вес мимики")
		total += weight
	_check(total <= 1.001, "Сумма весов мимики больше единицы")
	if (cut.phase == "a" and t > 1.6) or (cut.phase == "b" and t > 1.0 and t < 6.6):
		var eye := _bone(v.skeleton, "Eye")
		_check(not cam.is_position_behind(eye), "Лицо позади камеры")
		face_bounds = face_bounds.expand(cam.unproject_position(eye) / size)
	if cut.phase == "a" and t > 5.8:
		var a := _bone(v.skeleton, "Index.01.R")
		var b := _bone(v.skeleton, "Index.02.R")
		var target: Vector3 = cut.center + Vector3.UP * 6.0 - cut.side * 4.0
		_check(a.distance_to(b) > 0.5, "Масштаб кисти")
		max_angle = maxf(max_angle, rad_to_deg((b - a).angle_to(target - a)))
		var joint := cam.unproject_position(b) / size
		if aim_samples == 0:
			hand_bounds.position = joint
		hand_bounds = hand_bounds.expand(joint)
		aim_samples += 1


func _run() -> void:
	create_timer(50.0).timeout.connect(func(): printerr("Тайм-аут катсцены"); quit(2))
	seed(42)
	root.get_node("Progress").reset(false)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	var main := current_scene
	var skip := OS.get_cmdline_user_args().has("--skip")
	var before := Node.get_orphan_node_ids().size()
	if skip:
		main.menu._on_play()
		main.dev_intro_skip()
		await create_timer(2.0).timeout
		main.intro.select._cancel()
		await create_timer(0.5).timeout
		_check(main.intro == null and main.menu.is_open(), "Возврат в меню")
		_check(not main.playroom.has_node("Glitch"), "Глюк остался после отмены")
	main.menu._on_play()
	var cut: Node = main.intro
	var v: Node3D = cut.villain
	_check(v.global_position.is_equal_approx(Vector3(-8, 0, 8)), "Позиция на ковре")
	_check_model(v)
	_check(cut.todo.size() == 9, "Начальный список устройств")
	var hero := "Volt" if skip else "Stella"
	for phase in ["a", "b"]:
		if skip:
			Input.action_press("jump")
		var t := 0.0
		while cut.phase == phase:
			if not skip:
				_inspect(cut, t)
			await process_frame
			t += main.get_process_delta_time()
		if skip:
			Input.action_release("jump")
			_check(t < 1.1, "Удержание пробела в части " + phase)
		if phase == "a":
			await create_timer(1.8).timeout
			_check(cut.phase == "select" and cut.select.actors.size() == 3, "Выбор из трёх крох")
			_check(v.power > 0.95 and v.eyes_open > 0.95, "Голограмма включена")
			cut.select.select(2 if skip else 1)
			cut.select._confirm()
			while cut.phase == "select":
				await process_frame
			_check(cut.phase == "b" and cut.hero_id == hero, "Подтверждение выбора")
	await create_timer(2.0).timeout
	_check(v.dissolve > 0.99 and v.power < 0.01, "Растворение голограммы")
	if not skip:
		for clip in CLIPS:
			_check(seen.has(clip), "Не сыграла анимация " + clip)
		print("Clips ", seen.keys(), ", face ", face_bounds, ", hand ", hand_bounds, ", aim ", max_angle, "°")
		# Сверху чёрная полоса, внизу с 81% высоты начинаются субтитры.
		var frame := Rect2(0.03, 0.09, 0.94, 0.71)
		_check(frame.encloses(face_bounds) and frame.encloses(hand_bounds), "Лицо и жест внутри кадра")
		_check(aim_samples >= 20 and max_angle < 1.0, "Точность указательного жеста")
	await create_timer(3.0).timeout
	_check(main.mode == "room" and main.world.active and main.hero.input_enabled, "Управление в детской")
	_check(root.get_node("Game").hero_id == hero, "Выбранный герой в игре")
	_check(main.intro == null and not is_instance_valid(v), "Очистка катсцены")
	_check(not main.playroom.fixed.values().has(true), "Все поломки в детской")
	_check(Node.get_orphan_node_ids().size() == before, "Остались отвязанные узлы")
	# В детской main.set_area временно отсоединяет уровень пульта.
	if not main.level.get_parent():
		main.add_child(main.level)
	unload_current_scene()
	# При --fixed-fps игровой цикл обгоняет поток звука.
	for audio: AudioStreamPlayer in root.get_node("Sfx").get_children():
		audio.stop()
	OS.delay_msec(80)
	await process_frame
	await process_frame
	print("Glitch ", "skip" if skip else "full", " / ", hero, " / errors ", errors.size())
	quit(errors.size())
