extends "res://scripts/main.gd"
## godot --headless --fixed-fps 30 --path game res://tools/test_fall.tscn
## Страховка от провала сквозь мир: кроха возвращается на последнюю опору
## или, если в этой зоне опоры ещё не было, на старт зоны.

var failures := 0
var checks := 0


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
		await get_tree().physics_frame


func _audit() -> void:
	await _frames(5)
	dev_room()
	mode = "room"
	await _frames(40)
	_check(hero.is_on_floor(), "Кроха стоит на полу детской")
	var p0 := hero.global_position
	hero.place(Vector3(p0.x, -120.0, p0.z), 0.0)
	await _frames(4)
	_check(hero.global_position.y > -5.0, "Детская: возврат после провала, y=%.1f" % hero.global_position.y)
	_check(hero.global_position.distance_to(p0) < 3.0, "Детская: возврат к последней опоре")
	# Провал на мосту между зонами: опоры в новой зоне ещё нет — старт зоны.
	dev_device("lamp", false)
	mode = "device"
	await _frames(2)
	hero.place(Vector3(0, -120.0, 0), 0.0)
	await _frames(4)
	var sp: Vector3 = dev_level.spawn_point().origin
	_check(hero.global_position.distance_to(sp) < 3.0, "Отсек: возврат на старт зоны, %s против %s" % [hero.global_position, sp])
	print("FALL checks=%d failures=%d" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
