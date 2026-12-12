class_name MiniMap
extends Control
## Круглая мини-карта платы (правый нижний угол), как в больших играх: вид сверху вокруг героя,
## поворачивается вместе с камерой. Плата, батарейки, кнопки, чип, резистор, светодиод, лоток,
## живой провод, цель задачи (пульсирует; если далеко — стрелка на ободке), значок ТВ = «север».

const MM := 2.4             # пикселей на миллиметр
var hud: Node
var _t := 0.0
var _yaw := 0.0
var clip: Control
var layer: Control
var over: Control
var _keys: Array = []
var _L: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip = Control.new()
	clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.draw.connect(_draw_disc)
	add_child(clip)
	layer = Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.draw.connect(_draw_map)
	clip.add_child(layer)
	over = Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(_draw_over)
	add_child(over)


func _process(delta: float) -> void:
	_t += delta
	if hud == null or hud.get("rig") == null:
		return
	if _L.is_empty() and hud.level and hud.level.get("layout") is Dictionary:
		_L = hud.level.layout
		var keys: Dictionary = _L.get("case", {}).get("keys", {})
		for k in keys:
			_keys.append([k, Vector2(keys[k][0], keys[k][1])])
	_yaw = lerp_angle(_yaw, hud.rig.yaw, 1.0 - exp(-10.0 * delta))
	clip.queue_redraw()
	layer.queue_redraw()
	over.queue_redraw()


func _center() -> Vector2:
	return size * 0.5


func _radius() -> float:
	return minf(size.x, size.y) * 0.5


func _hero_xz() -> Vector2:
	var p: Vector3 = hud.hero.get_global_transform_interpolated().origin
	return Vector2(p.x, p.z)


## мир (x, z) -> экран карты
func _to_map(w: Vector2) -> Vector2:
	var d := (w - _hero_xz()) * MM
	return _center() + d.rotated(_yaw)


func _draw_disc() -> void:
	var c := _center()
	var r := _radius()
	clip.draw_circle(c, r, Color(0.05, 0.04, 0.1, 0.9))


func _v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[2]))


func _draw_map() -> void:
	if _L.is_empty() or hud.hero == null:
		return
	var h := _hero_xz()
	var c := _center()
	layer.draw_set_transform(c - (h * MM).rotated(_yaw), _yaw, Vector2(MM, MM))
	var cs: Dictionary = _L.get("case", {})
	var iw: float = cs.get("in_w", 76.0)
	var z0: float = cs.get("z0", -76.6)
	var z1: float = cs.get("z1", 124.8)
	# корпус пульта и плата
	layer.draw_rect(Rect2(-iw * 0.5, z0, iw, z1 - z0), Color(0.14, 0.11, 0.22))
	layer.draw_rect(Rect2(-iw * 0.5, z0, iw, z1 - z0), Color(0.46, 0.38, 0.62, 0.6), false, 0.8)
	var bw: float = _L["board"]["w"]
	var bl: float = _L["board"]["len"]
	layer.draw_rect(Rect2(-bw * 0.5, -bl * 0.5, bw, bl), Color(0.08, 0.3, 0.2))
	layer.draw_rect(Rect2(-bw * 0.5, -bl * 0.5, bw, bl), Color(0.4, 0.85, 0.55, 0.45), false, 0.6)
	# дорожки (условно): от батареек к чипу, от чипа к резистору и светодиоду
	var tr := Color(0.95, 0.72, 0.3, 0.35)
	var pads: Dictionary = _L["pads"]
	var bp := _v2(pads["bat_plus"])
	var bm := _v2(pads["bat_minus"])
	var u1 := _v2(_L["U1"])
	var r1 := _v2(_L["R1"]["center"])
	var led := _v2(_L["LED"]["die"])
	for path in [[bp, Vector2(bp.x, 50), Vector2(-3, 40), Vector2(-3, 10), u1 + Vector2(-6, 0)],
			[bm, Vector2(bm.x, 44), Vector2(12, 30), Vector2(12, 8), u1 + Vector2(6, 0)],
			[u1 + Vector2(0, -6), Vector2(u1.x, -20), Vector2(5.08, -36), Vector2(5.08, -46)],
			[Vector2(-5.08, -46), Vector2(-5.08, -60), led + Vector2(-1.3, 0)]]:
		layer.draw_polyline(PackedVector2Array(path), tr, 0.9, true)
	# батарейки
	for x in [-5.45, 5.45]:
		UiKit.round_rect(layer, Rect2(x - 5.2, 78.0, 10.4, 44.0), 5.0, Color(0.14, 0.2, 0.5))
		layer.draw_rect(Rect2(x - 5.2, 108.0, 10.4, 3.0), Color(0.9, 0.7, 0.25))
	# кнопочные гнёзда и кнопка питания
	for k in _keys:
		var p: Vector2 = k[1]
		if k[0] == "POWER":
			var pw := 1.0 if hud.episode and hud.episode.stage == "power" else 0.0
			layer.draw_circle(p, 5.2 + 0.6 * sin(_t * 6.0) * pw, Color(0.92, 0.28, 0.22))
			layer.draw_arc(p, 2.4, deg_to_rad(-60), deg_to_rad(240), 12, Color(1, 0.9, 0.85), 0.9, true)
			layer.draw_line(p + Vector2(0, -3.0), p + Vector2(0, -0.6), Color(1, 0.9, 0.85), 0.9, true)
		else:
			layer.draw_circle(p, 4.4, Color(0.2, 0.17, 0.3))
			layer.draw_arc(p, 4.4, 0.0, TAU, 20, Color(0.55, 0.48, 0.72, 0.5), 0.5, true)
	# чип U1
	layer.draw_rect(Rect2(u1 - Vector2(6, 6), Vector2(12, 12)), Color(0.07, 0.07, 0.09))
	for i in 4:
		for s in [-1.0, 1.0]:
			layer.draw_rect(Rect2(u1 + Vector2(s * 7.0 - 0.7, -4.5 + i * 3.0), Vector2(1.4, 1.2)), Color(0.75, 0.75, 0.8))
	# резистор R1: отверстия всегда, корпус — если стоит
	var r1_state: String = hud.episode.r1 if hud.episode else "empty"
	for hx in [-5.08, 5.08]:
		layer.draw_circle(r1 + Vector2(hx, 0), 1.1, Color(0.85, 0.68, 0.3))
	if r1_state != "empty":
		var col := Color(0.12, 0.08, 0.07) if r1_state == "burnt" else Color(0.86, 0.72, 0.52)
		UiKit.round_rect(layer, Rect2(r1 + Vector2(-3.2, -1.3), Vector2(6.4, 2.6)), 1.3, col)
	# светодиод и ИК-окно
	var lit: bool = hud.episode != null and hud.episode.stage == "done"
	layer.draw_circle(led, 2.6, Color(1.0, 0.3, 0.25) if lit else Color(0.55, 0.16, 0.16))
	var irw := _v2(_L["ir_window"])
	layer.draw_rect(Rect2(irw + Vector2(-8, -0.6), Vector2(16, 1.6)), Color(1.0, 0.55, 0.2))
	# лоток с запасными резисторами
	var tray: Dictionary = _L["tray"]
	var tc := _v2(tray["center"])
	UiKit.round_rect(layer, Rect2(tc + Vector2(-4.5, -8.5), Vector2(9, 17)), 2.0, Color(0.3, 0.26, 0.42))
	if hud.episode:
		var ids := ["R10", "R100", "R1K"]
		for i in 3:
			if hud.episode.tray.get(ids[i]) != null:
				var sp := _v2(tray["slots"][i])
				UiKit.round_rect(layer, Rect2(sp + Vector2(-3.2, -1.2), Vector2(6.4, 2.4)), 1.2, Color(0.86, 0.72, 0.52))
	# живой провод
	if hud.episode and hud.episode.wire:
		var pts := PackedVector2Array()
		for q in hud.episode.wire.p:
			pts.append(Vector2(q.x, q.z))
		if pts.size() > 1:
			layer.draw_polyline(pts, Color(0.95, 0.25, 0.2), 1.3, true)
	# цель задачи
	var tg := _target()
	if tg != Vector2.INF:
		var pulse := fmod(_t * 0.8, 1.0)
		layer.draw_arc(tg, 3.0 + pulse * 7.0, 0.0, TAU, 28, Color(UiKit.AMBER, 1.0 - pulse), 1.0, true)
		layer.draw_circle(tg, 2.6, Color(UiKit.AMBER, 0.9))
	layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _target() -> Vector2:
	if hud.episode == null or not hud.episode.has_method("_beacon_target"):
		return Vector2.INF
	var t: Dictionary = hud.episode._beacon_target()
	if t.is_empty():
		return Vector2.INF
	var p: Vector3 = t["pos"]
	return Vector2(p.x, p.z)


func _draw_over() -> void:
	var c := _center()
	var r := _radius()
	# мягкая виньетка по краю
	for i in 6:
		over.draw_arc(c, r - 2.0 - i * 2.5, 0.0, TAU, 64, Color(0.03, 0.02, 0.07, 0.22 - i * 0.035), 3.0, true)
	# ободок с рисками
	over.draw_arc(c, r, 0.0, TAU, 96, Color(UiKit.AMBER, 0.85), 2.5, true)
	for i in 24:
		var a := TAU * i / 24.0
		var l := 7.0 if i % 6 == 0 else 3.5
		var d := Vector2.from_angle(a)
		over.draw_line(c + d * (r - 3.0), c + d * (r - 3.0 - l), Color(UiKit.AMBER, 0.55 if i % 6 == 0 else 0.3), 1.5, true)
	if hud == null or hud.hero == null:
		return
	# «север» — направление на телевизор (−Z)
	var tv := Vector2(0, -1).rotated(_yaw)
	var tp := c + tv * (r + 1.0)
	over.draw_circle(tp, 13.0, Color(0.06, 0.05, 0.12))
	over.draw_arc(tp, 13.0, 0.0, TAU, 32, UiKit.AMBER, 2.0, true)
	UiKit.round_rect(over, Rect2(tp + Vector2(-7.5, -5.5), Vector2(15, 10)), 2.5, UiKit.AMBER)
	over.draw_rect(Rect2(tp + Vector2(-5.5, -3.5), Vector2(11, 6)), Color(0.12, 0.08, 0.2))
	over.draw_line(tp + Vector2(-3, 6.5), tp + Vector2(3, 6.5), UiKit.AMBER, 1.6, true)
	# цель за краем карты — стрелка на ободке
	var tg := _target()
	if tg != Vector2.INF:
		var m := _to_map(tg) - c
		if m.length() > r - 14.0:
			var dir := m.normalized()
			var ap := c + dir * (r - 15.0)
			var bob := sin(_t * 6.0) * 2.0
			ap += dir * bob
			var n := dir.orthogonal()
			over.draw_colored_polygon(PackedVector2Array([ap + dir * 9.0, ap - dir * 5.0 + n * 7.0, ap - dir * 2.0, ap - dir * 5.0 - n * 7.0]), UiKit.AMBER)
	# герой — стрелка по направлению взгляда
	var fy: float = hud.hero.facing_yaw
	var f := Vector2(sin(fy), cos(fy)).rotated(_yaw)
	var s := f.orthogonal()
	var tip := c + f * 11.0
	var poly := PackedVector2Array([tip, c - f * 7.0 + s * 8.0, c - f * 3.0, c - f * 7.0 - s * 8.0])
	over.draw_circle(c, 15.0, Color(1.0, 0.71, 0.24, 0.14 + 0.06 * sin(_t * 3.0)))
	over.draw_colored_polygon(poly, Color(0.2, 0.08, 0.04))
	var inner := PackedVector2Array()
	for p in poly:
		inner.append(c + (p - c) * 0.72)
	over.draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), UiKit.CREAM, 2.0, true)
	over.draw_colored_polygon(inner, Color(1.0, 0.45, 0.2))
