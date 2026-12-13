extends Control
## Разворот полевого блокнота. Все подписи стоят на общих базовых линиях.
## Чертёж и образцы резисторов остаются чёткими при любом масштабе окна.

const PAPER := Vector2(936, 672)
const INK := Color("263d83")
const BLUE := Color("45608e")
const RED := Color("b83a39")
const GOLD := Color("cc882e")
const GRID := Color("96b2cd46")
const TRACE := Color("3d598f")
const BANDS := [Color("734124"), Color("1e2030"), Color("c1322b")]
var pad := false
var _body := UiKit.toy(0.55)
var _strong := UiKit.toy(1.0)


func _ready() -> void:
	custom_minimum_size = PAPER
	size = PAPER
	pivot_offset = PAPER * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	_page()
	_text("Закон Ома", 88, 75, 44, INK, _strong)
	_text("ПУЛЬТ     /     РЕЗИСТОР  R1", 892, 66, 17, RED, UiKit.toy(0.9, 1), 1.0)
	_stroke([Vector2(88, 93), Vector2(210, 90), Vector2(302, 92)], RED, 3.0)
	_stroke([Vector2(320, 92), Vector2(892, 92)], Color("576c994c"), 1.5)
	# Уравнение и экспликация к обозначениям.
	_text("I = U / R", 88, 161, 49, INK, _strong)
	_text("I — сила тока", 362, 132, 21, BLUE)
	_text("U — напряжение", 362, 163, 21, BLUE)
	_text("R — сопротивление", 362, 194, 21, BLUE)
	var y := 241
	for row in [["Две батарейки", "2 × 1,5 В = 3 В"], ["На светодиоде", "1,2 В"],
			["На резисторе", "3 В − 1,2 В = 1,8 В"], ["Нужный ток", "20 мА = 0,02 А"]]:
		_text(row[0], 88, y, 23, BLUE)
		_text(row[1], 321, y, 25, INK, _strong)
		y += 39
	_circuit()
	# Полупрозрачный штрих маркера за задачей.
	var mark := PackedVector2Array([Vector2(83, 391), Vector2(486, 387), Vector2(479, 435), Vector2(79, 440)])
	draw_colored_polygon(mark, Color("ffe17fa8"))
	_text("R = 1,8 В / 0,02 А = ?", 88, 425, 34, RED, _strong)
	_text("Какой номинал ближе всего?", 88, 486, 26, INK, _strong)
	var shortcut := "BACK" if pad else "TAB"
	var w := UiKit.key_width(shortcut)
	UiKit.draw_key(self, Rect2(785 - w, 460, w, 32), shortcut)
	_text("Закрыть", 800, 483, 20, BLUE)
	# Резисторы не соединены. Центр подписи совпадает с центром корпуса.
	for i in 3:
		var cx := 220 + 270 * i
		_resistor(Vector2(cx, 557), [1, 0, 2][i])
		_text(["10 Ом", "100 Ом", "1000 Ом"][i], cx, 633, 26, INK, _strong, 0.5)


func _page() -> void:
	var r := Rect2(Vector2.ZERO, PAPER)
	UiKit.round_rect(self, Rect2(4, 16, PAPER.x, PAPER.y), 18, Color("10092866"))
	UiKit.round_rect(self, Rect2(-3, 3, PAPER.x + 12, PAPER.y + 9), 17, Color("354d82"))
	UiKit.round_rect(self, Rect2(3, 5, PAPER.x, PAPER.y + 1), 14, Color("ddcaa6"))
	UiKit.round_rect(self, r, 13, Color("fff9e9"))
	for x in range(28, int(PAPER.x), 28):
		draw_line(Vector2(x, 1), Vector2(x, PAPER.y - 1), GRID, 1.0)
	for y in range(28, int(PAPER.y), 28):
		draw_line(Vector2(1, y), Vector2(PAPER.x - 1, y), GRID, 1.0)
	draw_line(Vector2(57, 1), Vector2(57, PAPER.y - 1), Color("de776daa"), 2.0)
	for y in range(42, 660, 54):
		var p := Vector2(24, y)
		draw_circle(p, 9, Color("e1ccaa"), true, -1, true)
		draw_circle(p + Vector2.DOWN, 7, Color("2a2a4d"), true, -1, true)
		var loop := PackedVector2Array()
		for k in 17:
			var a := PI + PI * k / 16.0
			loop.append(p + Vector2(-16 + cos(a) * 16, 2 + sin(a) * 13))
		draw_polyline(loop, Color("353151"), 8.0, true)
		draw_polyline(loop, Color("b2bfda"), 4.5, true)
		draw_polyline(loop.slice(3, 10), Color("edf4ff"), 2.5, true)


func _circuit() -> void:
	# Плюс батареи сверху. Ток идёт через R1, затем через анод светодиода.
	_stroke([Vector2(647, 250), Vector2(647, 184), Vector2(716, 184)])
	_stroke([Vector2(796, 184), Vector2(859, 184), Vector2(859, 240)])
	_stroke([Vector2(859, 273), Vector2(859, 344), Vector2(647, 344), Vector2(647, 294)])
	for y in [250, 278]:
		_stroke([Vector2(623, y), Vector2(671, y)])
		_stroke([Vector2(636, y + 15), Vector2(658, y + 15)], TRACE, 6.0)
	_stroke([Vector2(647, 265), Vector2(647, 278)])
	_text("+", 612, 244, 23, RED, _strong)
	_text("−", 612, 312, 23, BLUE, _strong)
	_text("3 В", 677, 277, 22, BLUE, _strong)
	draw_rect(Rect2(716, 169, 80, 30), Color("ffde8b"))
	draw_rect(Rect2(716, 169, 80, 30), TRACE, false, 3.5, true)
	_text("R1", 756, 152, 23, RED, _strong, 0.5)
	_stroke([Vector2(693, 218), Vector2(745, 218)], RED, 3.0)
	_stroke([Vector2(733, 211), Vector2(745, 218), Vector2(733, 225)], RED, 3.0)
	_text("I", 756, 225, 20, RED, _strong)
	draw_colored_polygon(PackedVector2Array([Vector2(838, 239), Vector2(880, 239), Vector2(859, 273)]), RED)
	_stroke([Vector2(837, 273), Vector2(881, 273)], RED, 4.0)
	for i in 2:
		var a := Vector2(882 + i * 9, 248 + i * 13)
		var b := a + Vector2(17, -17)
		_stroke([a, b], RED, 2.5)
		_stroke([b + Vector2(-9, 0), b, b + Vector2(0, 9)], RED, 2.5)
	_text("1,2 В", 827, 274, 22, BLUE, _strong, 1.0)
	_text("Светодиод", 827, 302, 19, BLUE, _body, 1.0)
	_text("Схема пульта", 754, 391, 20, BLUE, _strong, 0.5)


func _resistor(c: Vector2, band: int) -> void:
	draw_line(c - Vector2(111, 0), c + Vector2(111, 0), Color("858394"), 6.0)
	draw_line(c - Vector2(111, 1), c + Vector2(111, -1), Color("ccceda"), 2.0)
	for side in [-1, 1]:
		var p := c + Vector2(59 * side - 26, -26)
		UiKit.round_rect(self, Rect2(p, Vector2(52, 52)), 20, Color("aa713a"))
		UiKit.round_rect(self, Rect2(p + Vector2(2, 2), Vector2(48, 45)), 18, Color("f4ca86"))
	draw_rect(Rect2(c + Vector2(-57, -22), Vector2(114, 44)), Color("a37443"))
	draw_rect(Rect2(c + Vector2(-57, -20), Vector2(114, 38)), Color("f6d296"))
	for pair in [[-49, BANDS[0]], [-25, BANDS[1]], [-1, BANDS[band]], [50, GOLD]]:
		var h := 25.0 if absi(pair[0]) >= 48 else 22.0
		draw_rect(Rect2(c + Vector2(pair[0] - 6, -h), Vector2(12, 2 * h)), pair[1])
	UiKit.round_rect(self, Rect2(c + Vector2(-73, -14), Vector2(146, 6)), 3, Color("fff9df66"))
	UiKit.round_rect(self, Rect2(c + Vector2(-74, 11), Vector2(148, 8)), 4, Color("5e33222a"))


func _text(s: String, x: float, y: float, fs: int, col: Color, face: Font = _body, align := 0.0) -> void:
	var dx := roundf(UiKit.text_width(face, s, fs) * align)
	draw_string(face, Vector2(x - dx, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _stroke(points: Array, col := TRACE, width := 3.5) -> void:
	draw_polyline(PackedVector2Array(points), col, width, true)
