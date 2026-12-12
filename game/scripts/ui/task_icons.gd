class_name TaskIcons
extends RefCounted
## Векторные значки устройств для меток и карты (рисуются кодом — чётко на любом размере).
## c — центр, s — размер (≈ диаметр значка), col — цвет «чернил».


static func draw(ci: CanvasItem, id: String, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(1.5, s * 0.09)
	match id:
		"remote":
			UiKit.round_rect(ci, Rect2(c + Vector2(-s * 0.2, -s * 0.42), Vector2(s * 0.4, s * 0.84)), s * 0.12, col)
			ci.draw_circle(c + Vector2(0, -s * 0.26), s * 0.07, Color(1.0, 0.36, 0.3))
			for i in 3:
				for j in 2:
					ci.draw_circle(c + Vector2(-s * 0.08 + j * s * 0.16, -s * 0.06 + i * s * 0.14), s * 0.045, Color(0, 0, 0, 0.45))
		"flashlight":
			UiKit.round_rect(ci, Rect2(c + Vector2(-s * 0.42, -s * 0.11), Vector2(s * 0.46, s * 0.22)), s * 0.06, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.02, -0.11) * s, c + Vector2(0.2, -0.2) * s,
				c + Vector2(0.2, 0.2) * s, c + Vector2(0.02, 0.11) * s]), col)
			for k in [-1, 0, 1]:
				ci.draw_line(c + Vector2(0.27, k * 0.12) * s, c + Vector2(0.44, k * 0.22) * s, Color(col, 0.8), w * 0.8, true)
		"nightlight":
			ci.draw_arc(c + Vector2(0, s * 0.12), s * 0.3, PI, TAU, 20, col, w * 1.3, true)
			ci.draw_line(c + Vector2(-s * 0.36, s * 0.16), c + Vector2(s * 0.36, s * 0.16), col, w * 1.6, true)
			_star(ci, c + Vector2(0, -s * 0.02), s * 0.13, col)
			_star(ci, c + Vector2(s * 0.3, -s * 0.33), s * 0.07, col)
		"lamp":
			ci.draw_line(c + Vector2(-s * 0.3, s * 0.38), c + Vector2(s * 0.1, s * 0.38), col, w * 1.6, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-0.1, 0.36) * s, c + Vector2(-0.22, 0.0) * s,
				c + Vector2(0.08, -0.24) * s]), col, w * 1.1, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -0.36) * s, c + Vector2(0.38, -0.12) * s,
				c + Vector2(0.18, 0.06) * s]), col)
		"speaker":
			UiKit.round_rect(ci, Rect2(c + Vector2(-s * 0.3, -s * 0.4), Vector2(s * 0.6, s * 0.8)), s * 0.1, col)
			ci.draw_circle(c + Vector2(0, s * 0.1), s * 0.19, Color(0, 0, 0, 0.45))
			ci.draw_circle(c + Vector2(0, s * 0.1), s * 0.08, col)
			ci.draw_circle(c + Vector2(0, -s * 0.24), s * 0.07, Color(0, 0, 0, 0.45))
		"rc":
			UiKit.round_rect(ci, Rect2(c + Vector2(-s * 0.4, -s * 0.12), Vector2(s * 0.8, s * 0.26)), s * 0.1, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.2, -0.1) * s, c + Vector2(-0.08, -0.28) * s,
				c + Vector2(0.16, -0.28) * s, c + Vector2(0.26, -0.1) * s]), col)
			for x in [-0.24, 0.24]:
				ci.draw_circle(c + Vector2(x * s, s * 0.17), s * 0.11, col)
				ci.draw_circle(c + Vector2(x * s, s * 0.17), s * 0.05, Color(0, 0, 0, 0.45))
			ci.draw_line(c + Vector2(s * 0.3, -s * 0.12), c + Vector2(s * 0.38, -s * 0.42), col, w * 0.8, true)
		"console":
			UiKit.round_rect(ci, Rect2(c + Vector2(-s * 0.42, -s * 0.2), Vector2(s * 0.84, s * 0.4)), s * 0.2, col)
			var ink := Color(0, 0, 0, 0.5)
			ci.draw_line(c + Vector2(-s * 0.3, 0), c + Vector2(-s * 0.12, 0), ink, w, true)
			ci.draw_line(c + Vector2(-s * 0.21, -s * 0.09), c + Vector2(-s * 0.21, s * 0.09), ink, w, true)
			ci.draw_circle(c + Vector2(s * 0.18, -s * 0.05), s * 0.05, ink)
			ci.draw_circle(c + Vector2(s * 0.28, s * 0.05), s * 0.05, ink)
		"garland":
			var pts := PackedVector2Array()
			for i in 13:
				var x := -0.44 + i * 0.88 / 12.0
				pts.append(c + Vector2(x, -0.2 + 0.18 * sin(PI * (x + 0.44) / 0.88)) * s)
			ci.draw_polyline(pts, col, w * 0.8, true)
			var cols := [Color(1, 0.36, 0.3), Color(1, 0.8, 0.3), Color(0.4, 0.9, 0.5), Color(0.4, 0.7, 1.0)]
			for i in 4:
				var p := pts[2 + i * 3] + Vector2(0, s * 0.1)
				ci.draw_circle(p, s * 0.09, cols[i])
				ci.draw_circle(p, s * 0.09, col, false, w * 0.5, true)
		"clock":
			ci.draw_circle(c + Vector2(0, s * 0.04), s * 0.3, col)
			ci.draw_circle(c + Vector2(0, s * 0.04), s * 0.22, Color(0, 0, 0, 0.35))
			ci.draw_line(c + Vector2(0, s * 0.04), c + Vector2(0, -s * 0.13), col, w, true)
			ci.draw_line(c + Vector2(0, s * 0.04), c + Vector2(s * 0.12, s * 0.08), col, w, true)
			for x in [-1, 1]:
				ci.draw_circle(c + Vector2(x * s * 0.24, -s * 0.28), s * 0.1, col)
		"camp":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.4, 0.3) * s, c + Vector2(0, -0.3) * s,
				c + Vector2(0.4, 0.3) * s]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.09, 0.3) * s, c + Vector2(0, 0.12) * s,
				c + Vector2(0.09, 0.3) * s]), Color(0, 0, 0, 0.45))
			ci.draw_line(c + Vector2(0, -0.3) * s, c + Vector2(0, -0.46) * s, col, w * 0.7, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.46) * s, c + Vector2(0.18, -0.41) * s,
				c + Vector2(0, -0.36) * s]), Color(1.0, 0.45, 0.3))
		_:
			ci.draw_circle(c, s * 0.2, col)


static func _star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_colored_polygon(star_points(c, r, r * 0.45), col)


static func star_points(c: Vector2, r_out: float, r_in: float, rot := 0.0) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + i * PI / 5.0 + rot
		var r := r_out if i % 2 == 0 else r_in
		p.append(c + Vector2(cos(a), sin(a)) * r)
	return p


## Звезда-наклейка: тень, сливовый контур, заливка (или пустая), блик.
static func draw_star(ci: CanvasItem, c: Vector2, r: float, filled: bool, glow := 0.0) -> void:
	if glow > 0.0:
		ci.draw_circle(c, r * 1.5, Color(1.0, 0.8, 0.3, 0.18 * glow))
	ci.draw_colored_polygon(star_points(c + Vector2(0, r * 0.14), r * 1.12, r * 0.56), Color(0.03, 0.01, 0.07, 0.45))
	ci.draw_colored_polygon(star_points(c, r * 1.16, r * 0.6), UiKit.PLUM)
	if filled:
		ci.draw_colored_polygon(star_points(c, r, r * 0.48), Color(1.0, 0.78, 0.22))
		ci.draw_colored_polygon(star_points(c + Vector2(0, r * 0.12), r * 0.62, r * 0.3), Color(1.0, 0.64, 0.12))
		ci.draw_circle(c + Vector2(-r * 0.25, -r * 0.3), r * 0.18, Color(1, 1, 1, 0.55))
	else:
		ci.draw_colored_polygon(star_points(c, r, r * 0.48), Color(0.25, 0.18, 0.36))


## Замочек: дужка + корпус.
static func draw_lock(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_arc(c + Vector2(0, -s * 0.06), s * 0.2, PI, TAU, 16, col, s * 0.09, true)
	ci.draw_line(c + Vector2(-s * 0.2, -s * 0.06), c + Vector2(-s * 0.2, s * 0.02), col, s * 0.09, true)
	ci.draw_line(c + Vector2(s * 0.2, -s * 0.06), c + Vector2(s * 0.2, s * 0.02), col, s * 0.09, true)
	UiKit.round_rect(ci, Rect2(c + Vector2(-s * 0.3, -s * 0.02), Vector2(s * 0.6, s * 0.42)), s * 0.08, col)
	ci.draw_circle(c + Vector2(0, s * 0.16), s * 0.06, Color(0, 0, 0, 0.5))
