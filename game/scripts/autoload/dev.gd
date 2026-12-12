extends Node
## Инструменты разработчика: съёмка кадров из командной строки.
##
##   Godot_console.exe --path game --resolution 1600x900 -- --shots=res://tools/shots.json --out=C:/путь
##
## Файл съёмки: {"shots":[{"name":"a","cam":[x,y,z],"look":[x,y,z],
##   "hero":[x,y,z], "hero_yaw":deg, "focus":dist, "frames":n, "call":"метод"}]}

var args := {}
var beacons := false   ## маркеры целей в режиме съёмки (по умолчанию выключены — чистые кадры)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("shots"):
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
		for i in frames:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path: String = out_dir.path_join(str(shot["name"]) + ".png")
		img.save_png(path)
		print("Dev: кадр ", path)
	get_tree().quit()
