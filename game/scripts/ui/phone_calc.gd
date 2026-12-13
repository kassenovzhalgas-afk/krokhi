class_name PhoneCalc
extends Control
## Экран телефона на кровати: включённый калькулятор. Кроха ходит по экрану —
## кнопка под ней подсвечивается, прыжок на кнопку (или E) — нажатие.
## Рисуется в SubViewport, текстура ложится на экран телефона в детской.

signal error_shown

const KEYS := [
	["C", "±", "%", "÷"],
	["7", "8", "9", "×"],
	["4", "5", "6", "−"],
	["1", "2", "3", "+"],
	["0", "", ",", "="],
]
# Цифры идут по пентатонике ре мажора. Опорный звук F♯5 (MIDI 78).
const DIGIT_NOTES := [62, 64, 66, 69, 71, 74, 76, 78, 81, 83]
const GRID_TOP := 292.0
const PAD := 14.0
const C_FUNC := Color(0.66, 0.66, 0.72)
const C_DIGIT := Color(0.2, 0.2, 0.26)
const C_OP := Color(1.0, 0.6, 0.1)

var hover := -1
var display := "0"
var expr := ""
var _flash := {}
var _acc := 0.0
var _op := ""
var _fresh := true
var _err := false
var _rects: Array[Rect2] = []
var _labels: Array[String] = []
var _t := 0.0
var _bump := 0.0


func _ready() -> void:
	_layout()


func _layout() -> void:
	_rects.clear()
	_labels.clear()
	var cw := (size.x - PAD * 5.0) / 4.0
	var ch := (size.y - GRID_TOP - PAD * 6.0) / 5.0
	for r in 5:
		for c in 4:
			var lab: String = KEYS[r][c]
			if lab == "":
				continue
			var w := cw * 2.0 + PAD if lab == "0" else cw
			_rects.append(Rect2(PAD + c * (cw + PAD), GRID_TOP + PAD + r * (ch + PAD), w, ch))
			_labels.append(lab)


## Кнопка под точкой экрана (пиксели), -1 — мимо.
func key_at(p: Vector2) -> int:
	for i in _rects.size():
		if _rects[i].grow(PAD * 0.5).has_point(p):
			return i
	return -1


func label_of(i: int) -> String:
	return _labels[i] if i >= 0 and i < _labels.size() else ""


func press(i: int) -> void:
	if i < 0 or i >= _labels.size():
		return
	_flash[i] = 0.3
	_bump = 1.0
	var key := _labels[i]
	_key(key)
	# Звук деления на ноль уже даёт error_shown.
	if not _err:
		match key:
			"=": Sfx.play("fix_result", -7.0)
			"C": Sfx.play("fix_clear", -8.0)
			"+", "−", "×", "÷", "%", "±":
				Sfx.play("fix_tap", -7.0, 0.0, 1.1892)
			_:
				var note: int = DIGIT_NOTES[int(key)] if key.is_valid_int() else 74
				Sfx.play("fix_tap", -7.0, 0.0, pow(2.0, (note - 78) / 12.0))
	queue_redraw()


# ------------------------------------------------------------------ калькулятор

func _key(k: String) -> void:
	if _err and k != "C":
		_clear()
	match k:
		"C":
			_clear()
		"±":
			if display != "0":
				display = display.substr(1) if display.begins_with("-") else "-" + display
		"%":
			display = _fmt(_num() / 100.0)
			_fresh = true
		"÷", "×", "−", "+":
			if _op != "" and not _fresh:
				_calc()
			else:
				_acc = _num()
			if _err:
				return
			_op = k
			_fresh = true
			expr = "%s %s" % [_fmt(_acc), k]
		"=":
			if _op != "":
				var b := _num()
				expr = "%s %s %s =" % [_fmt(_acc), _op, _fmt(b)]
				_calc()
				_op = ""
			_fresh = true
		",":
			if _fresh:
				display = "0,"
				_fresh = false
			elif not display.contains(","):
				display += ","
		_:
			if _fresh or display == "0":
				display = k
				_fresh = false
			elif display.replace("-", "").replace(",", "").length() < 9:
				display += k


func _clear() -> void:
	display = "0"
	expr = ""
	_acc = 0.0
	_op = ""
	_fresh = true
	_err = false


func _calc() -> void:
	var b := _num()
	var r := 0.0
	match _op:
		"+":
			r = _acc + b
		"−":
			r = _acc - b
		"×":
			r = _acc * b
		"÷":
			if absf(b) < 1e-12:
				_err = true
				display = "Ой! ÷ 0"
				expr = "на ноль делить нельзя :)"
				_op = ""
				error_shown.emit()
				return
			r = _acc / b
	_acc = r
	display = _fmt(r)


func _num() -> float:
	return display.replace(",", ".").to_float()


func _fmt(x: float) -> String:
	if absf(x) >= 1e9:
		return ("%.3e" % x).replace(".", ",")
	var s := "%.6f" % x
	s = s.rstrip("0").rstrip(".")
	if s == "-0" or s == "":
		s = "0"
	return s.replace(".", ",")


# ------------------------------------------------------------------ отрисовка

func _process(delta: float) -> void:
	_t += delta
	_bump = move_toward(_bump, 0.0, delta * 4.0)
	for k in _flash.keys():
		_flash[k] = float(_flash[k]) - delta
		if float(_flash[k]) <= 0.0:
			_flash.erase(k)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.045, 0.08))
	draw_rect(Rect2(0, 0, w, 260), Color(0.07, 0.07, 0.12))
	# строка статуса
	var tm := Time.get_time_dict_from_system()
	var f := UiKit.font(700)
	draw_string(f, Vector2(24, 40), "%02d:%02d" % [tm["hour"], tm["minute"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 1, 1, 0.9))
	draw_string(UiKit.font(600), Vector2(w - 200, 40), "КРОХИ 5G", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.6))
	UiKit.round_rect(self, Rect2(w - 74, 22, 44, 22), 6, Color(1, 1, 1, 0.75))
	UiKit.round_rect(self, Rect2(w - 71, 25, 28, 16), 4, Color(0.4, 0.95, 0.5))
	draw_rect(Rect2(w - 30, 28, 4, 10), Color(1, 1, 1, 0.75))
	# выражение и число
	var fe := UiKit.font(500)
	var ew := fe.get_string_size(expr, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	draw_string(fe, Vector2(w - 26 - ew, 170), expr, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 1, 1, 0.45))
	var fd := UiKit.font(300)
	var fs := 96
	while fs > 30 and fd.get_string_size(display, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w - 44:
		fs -= 4
	var dw := fd.get_string_size(display, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var dc := Color(1.0, 0.45, 0.4) if _err else Color(1, 1, 1)
	draw_string(fd, Vector2(w - 24 - dw, 262 - _bump * 4.0), display, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dc)
	# кнопки
	var tint := UiKit.hero_tint()
	for i in _rects.size():
		var r := _rects[i]
		var lab := _labels[i]
		var base := C_DIGIT
		var txt := Color(1, 1, 1)
		if lab in ["C", "±", "%"]:
			base = C_FUNC
			txt = Color(0.05, 0.05, 0.08)
		elif lab in ["÷", "×", "−", "+", "="]:
			base = C_OP
		if lab == _op and _fresh:
			base = Color(1, 1, 1)
			txt = C_OP
		var fl := clampf(float(_flash.get(i, 0.0)) / 0.3, 0.0, 1.0)
		var rr := r.grow(-fl * 4.0)
		if i == hover:
			var pulse := 0.5 + 0.5 * sin(_t * 7.0)
			UiKit.round_rect(self, r.grow(7.0 + pulse * 2.0), r.size.y * 0.5 + 8.0, Color(tint, 0.55 + 0.3 * pulse))
		UiKit.round_rect(self, rr, rr.size.y * 0.5, base.lightened(0.35 * fl + (0.12 if i == hover else 0.0)))
		UiKit.round_rect(self, Rect2(rr.position + Vector2(rr.size.y * 0.3, 6), Vector2(rr.size.x - rr.size.y * 0.6, rr.size.y * 0.22)),
			rr.size.y * 0.11, Color(1, 1, 1, 0.12))
		var ft := UiKit.toy(1.2)
		var ks := 44
		var kw := ft.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, ks).x
		var kx := rr.position.x + (rr.size.y * 0.5 - kw * 0.5 if lab == "0" else (rr.size.x - kw) * 0.5)
		draw_string(ft, Vector2(kx, rr.position.y + rr.size.y * 0.5 + ks * 0.35), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, ks, txt)
