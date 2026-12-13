class_name PcDesktop
extends Control
## Экран компьютера в детской: «КРОХИ OS» с открытым Блокнотом.
## Буквы набирает кроха, прыгая по огромной клавиатуре, или игрок — своей клавиатурой.
## Выключен — чёрный экран с плашкой «Нет сигнала»; кнопка питания на столе запускает загрузку.

signal glitched

const LINE_H := 38.0
const TEXT_FS := 30

var state := "off"           ## off / boot / desk
var text := ""
var _t := 0.0
var _st := 0.0
var _glitch := 0.0
var _toast := 0.0
var _win := 0.0
var _sky: GradientTexture2D
var _startup: AudioStreamPlayer
var _stars: Array = []


func _ready() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0.09, 0.06, 0.24), Color(0.22, 0.12, 0.42), Color(0.5, 0.24, 0.5)])
	_sky = GradientTexture2D.new()
	_sky.gradient = g
	_sky.fill_from = Vector2(0, 0)
	_sky.fill_to = Vector2(0, 1)
	_sky.width = 8
	_sky.height = 256
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for i in 46:
		_stars.append([Vector2(rng.randf_range(0, size.x), rng.randf_range(0, size.y * 0.62)), rng.randf_range(1.0, 2.6), rng.randf() * TAU])


func power_on() -> void:
	if state == "off":
		state = "boot"
		_st = 0.0
		_startup = Sfx.play("pc_boot", -8.0)


func power_off() -> void:
	# Пул Sfx к этому моменту уже мог отдать плеер другому звуку.
	if is_instance_valid(_startup) and _startup.stream == Sfx.streams.get("pc_boot"):
		_startup.stop()
	_startup = null
	if state != "off":
		Sfx.play("fix_pc_off", -9.0)
	state = "off"
	_st = 0.0


func type(k: String) -> void:
	if state != "desk":
		return
	match k:
		"⌫":
			if text.length() > 0:
				text = text.left(text.length() - 1)
		"ВВОД":
			text += "\n"
		"ПРОБЕЛ":
			text += " "
		_:
			text += k
	if text.length() > 700:
		text = text.right(700)
	if text.to_upper().ends_with("ГЛЮК") or text.to_upper().ends_with("GLUK"):
		_glitch = 0.9
		glitched.emit()


func _process(delta: float) -> void:
	_t += delta
	_st += delta
	_glitch = maxf(0.0, _glitch - delta)
	_toast -= delta
	if state == "boot" and _st > 2.6:
		state = "desk"
		_st = 0.0
		_toast = 7.0
		_win = 0.0
	if state == "desk":
		_win = minf(1.0, _win + delta * 3.0)
	queue_redraw()


func _draw() -> void:
	match state:
		"off":
			_draw_off()
		"boot":
			_draw_boot()
		_:
			_draw_desk()
	if _glitch > 0.0:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(_t * 30.0)
		for i in 9:
			var y := rng.randf_range(0, size.y)
			var c := Color(1.0, 0.1, 0.8, 0.5 * _glitch) if i % 2 == 0 else Color(0.1, 1.0, 0.95, 0.5 * _glitch)
			draw_rect(Rect2(rng.randf_range(-40, 40), y, size.x, rng.randf_range(4, 26)), c)
		var f := UiKit.toy(1.5)
		draw_string(f, Vector2(size.x * 0.5 - 220, size.y * 0.5), "ГЛЮК, УХОДИ!", HORIZONTAL_ALIGNMENT_LEFT, -1, 64, Color(1, 1, 1, _glitch))


func _draw_off() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.012, 0.012, 0.02))
	# плашка «нет сигнала» плавает по экрану, как у настоящего монитора
	var bw := 300.0
	var bh := 86.0
	var px := absf(fmod(_t * 46.0, (size.x - bw) * 2.0) - (size.x - bw))
	var py := absf(fmod(_t * 31.0, (size.y - bh) * 2.0) - (size.y - bh))
	UiKit.round_rect(self, Rect2(px, py, bw, bh), 14, Color(0.12, 0.12, 0.2, 0.9))
	draw_string(UiKit.font(700), Vector2(px + 22, py + 38), "Нет сигнала", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.8, 0.8, 0.95))
	draw_string(UiKit.font(500), Vector2(px + 22, py + 66), "нажми большую кнопку на столе", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1.0, 0.75, 0.3))


func _draw_boot() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.015, 0.05))
	var k := clampf((_st - 0.3) / 0.5, 0.0, 1.0)
	if k <= 0.0:
		return
	var c := size * 0.5 + Vector2(0, -40)
	var r := 70.0 * (0.6 + 0.4 * k)
	draw_circle(c, r + 8.0, Color(UiKit.hero_tint(), 0.35 * k))
	draw_circle(c, r, Color(1.0, 0.72, 0.25, k))
	var f := UiKit.toy(1.6)
	var kw := f.get_string_size("К", HORIZONTAL_ALIGNMENT_LEFT, -1, 92).x
	draw_string(f, c + Vector2(-kw * 0.5, 32), "К", HORIZONTAL_ALIGNMENT_LEFT, -1, 92, Color(0.2, 0.08, 0.3, k))
	var t := "КРОХИ OS"
	var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x
	draw_string(f, Vector2(size.x * 0.5 - tw * 0.5, c.y + r + 70), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Color(1, 1, 1, k))
	var p := clampf((_st - 0.6) / 1.8, 0.0, 1.0)
	var bar := Rect2(size.x * 0.5 - 160, c.y + r + 100, 320, 12)
	UiKit.round_rect(self, bar, 6, Color(1, 1, 1, 0.15 * k))
	UiKit.round_rect(self, Rect2(bar.position, Vector2(maxf(12.0, bar.size.x * p), bar.size.y)), 6, Color(1.0, 0.72, 0.25, k))


func _draw_desk() -> void:
	draw_texture_rect(_sky, Rect2(Vector2.ZERO, size), false)
	for s: Array in _stars:
		var a := 0.45 + 0.45 * sin(_t * 1.6 + float(s[2]))
		draw_circle(s[0], s[1], Color(1, 1, 0.9, a))
	# луна и холмы
	draw_circle(Vector2(930, 96), 46, Color(1.0, 0.96, 0.82))
	draw_circle(Vector2(950, 82), 40, Color(0.12, 0.08, 0.3))
	draw_colored_polygon(PackedVector2Array([Vector2(0, 470), Vector2(170, 400), Vector2(360, 450), Vector2(560, 380),
		Vector2(780, 440), Vector2(1052, 390), Vector2(1052, 592), Vector2(0, 592)]), Color(0.16, 0.08, 0.28))
	draw_colored_polygon(PackedVector2Array([Vector2(0, 520), Vector2(260, 470), Vector2(520, 510), Vector2(820, 465),
		Vector2(1052, 500), Vector2(1052, 592), Vector2(0, 592)]), Color(0.1, 0.05, 0.19))
	# значки на рабочем столе
	var icons := [["Мой комп", Color(0.35, 0.7, 1.0)], ["Мультики", Color(1.0, 0.45, 0.5)], ["Корзина", Color(0.55, 0.85, 0.55)]]
	for i in icons.size():
		var p := Vector2(38, 34 + i * 116)
		UiKit.round_rect(self, Rect2(p, Vector2(68, 68)), 16, icons[i][1])
		UiKit.round_rect(self, Rect2(p + Vector2(10, 8), Vector2(48, 18)), 8, Color(1, 1, 1, 0.3))
		var lf := UiKit.font(600)
		var lw := lf.get_string_size(icons[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_string(lf, p + Vector2(34 - lw * 0.5, 90), icons[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.95))
	_draw_notepad()
	# панель задач
	draw_rect(Rect2(0, size.y - 46, size.x, 46), Color(0.05, 0.03, 0.1, 0.82))
	draw_circle(Vector2(30, size.y - 23), 16, Color(1.0, 0.72, 0.25))
	draw_string(UiKit.toy(1.4), Vector2(21, size.y - 13), "К", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.2, 0.08, 0.3))
	UiKit.round_rect(self, Rect2(62, size.y - 40, 34, 34), 8, Color(1, 1, 1, 0.16))
	UiKit.round_rect(self, Rect2(70, size.y - 34, 18, 22), 3, Color(1.0, 0.9, 0.45))
	draw_rect(Rect2(70, size.y - 5, 18, 3), Color(1.0, 0.72, 0.25))
	var tm := Time.get_time_dict_from_system()
	draw_string(UiKit.font(600), Vector2(size.x - 86, size.y - 16), "%02d:%02d" % [tm["hour"], tm["minute"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.9))
	draw_string(UiKit.font(600), Vector2(size.x - 130, size.y - 16), "RU", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.6))
	if _toast > 0.0:
		var a := clampf(_toast, 0.0, 1.0) * clampf((7.0 - _toast) * 3.0, 0.0, 1.0)
		var r := Rect2(size.x - 380, 18 + (1.0 - a) * -20.0, 360, 74)
		UiKit.round_rect(self, r, 14, Color(0.1, 0.06, 0.2, 0.92 * a))
		draw_circle(r.position + Vector2(36, 37), 22, Color(UiKit.hero_tint(), a))
		draw_string(UiKit.font(700), r.position + Vector2(68, 32), "Привет, %s!" % Game.hero_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1, 1, 1, a))
		draw_string(UiKit.font(500), r.position + Vector2(68, 56), "Прыгай по буквам — я всё запишу", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 0.85, 0.5, a))


func _draw_notepad() -> void:
	var k := 1.0 - pow(1.0 - _win, 3.0)
	var full := Rect2(200, 40, 660, 470)
	var r := Rect2(full.get_center() - full.size * 0.5 * (0.85 + 0.15 * k), full.size * (0.85 + 0.15 * k))
	UiKit.round_rect(self, Rect2(r.position + Vector2(0, 10), r.size), 16, Color(0, 0, 0, 0.35 * k))
	UiKit.round_rect(self, r, 16, Color(0.93, 0.9, 1.0, k))
	# заголовок
	UiKit.round_rect(self, Rect2(r.position, Vector2(r.size.x, 44)), 16, Color(0.75, 0.66, 0.98, k), Vector4(16, 16, 0, 0))
	UiKit.round_rect(self, Rect2(r.position + Vector2(14, 12), Vector2(16, 20)), 3, Color(1.0, 0.9, 0.45, k))
	draw_string(UiKit.font(700), r.position + Vector2(40, 29), "Блокнот — привет.txt", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.15, 0.08, 0.3, k))
	for i in 3:
		var cc: Color = [Color(1.0, 0.75, 0.2), Color(0.35, 0.85, 0.45), Color(1.0, 0.35, 0.35)][i]
		draw_circle(r.position + Vector2(r.size.x - 84 + i * 28, 22), 8, Color(cc, k))
	# страница в линейку
	var page := Rect2(r.position + Vector2(10, 52), r.size - Vector2(20, 62))
	UiKit.round_rect(self, page, 10, Color(1.0, 0.99, 0.95, k))
	var lines := int(page.size.y / LINE_H)
	for i in range(1, lines + 1):
		var y := page.position.y + 10.0 + i * LINE_H
		draw_line(Vector2(page.position.x + 8, y), Vector2(page.end.x - 8, y), Color(0.55, 0.75, 1.0, 0.45 * k), 1.5)
	draw_line(Vector2(page.position.x + 56, page.position.y + 4), Vector2(page.position.x + 56, page.end.y - 4), Color(1.0, 0.45, 0.45, 0.6 * k), 2.0)
	if k < 0.99:
		return
	var f := UiKit.toy(0.6)
	var x0 := page.position.x + 70.0
	var maxw := page.size.x - 90.0
	if text.is_empty():
		draw_string(f, Vector2(x0, page.position.y + 10.0 + LINE_H - 8), "Прыгай по буквам на клавиатуре —", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.5, 0.45, 0.6, 0.7))
		draw_string(f, Vector2(x0, page.position.y + 10.0 + LINE_H * 2 - 8), "они появятся здесь!", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.5, 0.45, 0.6, 0.7))
	var wrapped := _wrap(f, text, maxw)
	var first := maxi(0, wrapped.size() - lines)
	var caret := fmod(_t, 1.0) < 0.55
	for i in range(first, wrapped.size()):
		var y := page.position.y + 10.0 + (i - first + 1) * LINE_H - 8.0
		var s: String = wrapped[i]
		draw_string(f, Vector2(x0, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_FS, Color(0.16, 0.1, 0.3))
		if i == wrapped.size() - 1 and caret:
			var cx := x0 + f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_FS).x + 3.0
			draw_rect(Rect2(cx, y - 26, 3, 32), UiKit.hero_tint())


## Перенос по словам: строки не шире maxw.
func _wrap(f: Font, s: String, maxw: float) -> Array:
	var out := []
	for para in s.split("\n"):
		var line := ""
		for ch in para:
			var cand := line + ch
			if f.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_FS).x > maxw and line != "":
				var cut := line.rfind(" ")
				if cut > 0 and ch != " ":
					out.append(line.left(cut))
					line = line.substr(cut + 1) + ch
				else:
					out.append(line)
					line = "" if ch == " " else ch
			else:
				line = cand
		out.append(line)
	return out
