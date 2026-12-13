extends Node
## Инструменты разработчика: съёмка кадров из командной строки.
##
##   Godot_console.exe --path game --resolution 1600x900 -- --shots=res://tools/shots.json --out=C:/путь
##
## Файл съёмки: {"shots":[{"name":"a","cam":[x,y,z],"look":[x,y,z],
##   "hero":[x,y,z], "hero_yaw":deg, "focus":dist, "frames":n, "call":"метод",
##   "press":["move_forward"], "jump_frame":n, "cam_rel":[x,y,z], "look_rel":[x,y,z]}]}
## press — зажать действия на время кадра; jump_frame — нажать прыжок на n-м кадре;
## cam_rel/look_rel — камера едет за героем с этим смещением (для бега и прыжков).

var args := {}
var beacons := false   ## маркеры целей в режиме съёмки (по умолчанию выключены — чистые кадры)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("shots"):
		Engine.max_fps = 60
		_run_shots.call_deferred()


func is_shooting() -> bool:
	return args.has("shots")


func _v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _run_shots() -> void:
	var f := FileAccess.open(args["shots"], FileAccess.READ)
	if f == null:
		push_error("Dev: нет файла съёмки " + str(args["shots"]))
		get_tree().quit(1)
		return
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	var out_dir: String = args.get("out", "user://shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	# дать сцене загрузиться
	for i in 5:
		await get_tree().process_frame
	var main := get_tree().current_scene
	for shot: Dictionary in data.get("shots", []):
		if shot.has("call") and main.has_method(shot["call"]):
			main.callv(shot["call"], shot.get("args", []))
		if shot.has("hero") and main.has_method("dev_place_hero"):
			main.dev_place_hero(_v3(shot["hero"]), float(shot.get("hero_yaw", 0.0)))
		if shot.has("cam") and main.has_method("dev_camera"):
			main.dev_camera(_v3(shot["cam"]), _v3(shot["look"]), float(shot.get("focus", -1.0)))
		elif main.has_method("dev_camera_release"):
			main.dev_camera_release()
		var frames := int(shot.get("frames", data.get("frames", 90)))
		var press: Array = shot.get("press", [])
		for a in press:
			Input.action_press(a)
		var jump_frame := int(shot.get("jump_frame", -1))
		var hero := main.get_node_or_null("Hero") as Node3D
		var mouse: Array = shot.get("mouse", [])   # [dx, dy] за кадр — как настоящая мышь
		var wheel: Array = shot.get("wheel", [])   # [щелчков за кадр (+ ближе, − дальше), сколько кадров]
		if mouse.size() == 2 or wheel.size() == 2:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		for i in frames:
			if i == jump_frame:
				Input.action_press("jump")
			elif jump_frame >= 0 and i == jump_frame + 14:
				Input.action_release("jump")
			if shot.has("cam_rel") and hero:
				var hp := hero.get_global_transform_interpolated().origin
				main.dev_camera(hp + _v3(shot["cam_rel"]), hp + _v3(shot.get("look_rel", [0, 1.4, 0])), float(shot.get("focus", -1.0)))
			if mouse.size() == 2:
				var ev := InputEventMouseMotion.new()
				var d := Vector2(float(mouse[0]), float(mouse[1]))
				ev.relative = d
				ev.screen_relative = d
				ev.position = get_viewport().get_visible_rect().size * 0.5
				ev.global_position = ev.position
				Input.parse_input_event(ev)
			if wheel.size() == 2 and i < int(wheel[1]):
				var wb := InputEventMouseButton.new()
				wb.button_index = MOUSE_BUTTON_WHEEL_UP if float(wheel[0]) > 0.0 else MOUSE_BUTTON_WHEEL_DOWN
				wb.factor = absf(float(wheel[0]))
				wb.position = get_viewport().get_visible_rect().size * 0.5
				wb.pressed = true
				Input.parse_input_event(wb)
				var wr := wb.duplicate() as InputEventMouseButton
				wr.pressed = false
				Input.parse_input_event(wr)
			await get_tree().process_frame
		for a in press:
			Input.action_release(a)
		if jump_frame >= 0:
			Input.action_release("jump")
		var img := get_viewport().get_texture().get_image()
		var path: String = out_dir.path_join(str(shot["name"]) + ".png")
		img.save_png(path)
		print("Dev: кадр ", path)
		var rig_n = main.get("rig")
		if rig_n:
			print("Dev: камера yaw=%.2f pitch=%.2f dist=%.2f hit=%.2f" % [rig_n.yaw, rig_n.pitch, rig_n.distance, rig_n.spring.get_hit_length()])
	await Sfx.drain()
	get_tree().quit()
