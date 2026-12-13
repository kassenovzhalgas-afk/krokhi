class_name WorldMarkers
extends Control
## Метки поломок прямо в мире: значок устройства в круге цвета сложности, точки сложности,
## замочек у закрытых, звёзды у починенных. Выбранное на карте задание — со стрелкой у края экрана.

var world: Node          ## OpenWorld: marker_points() → [{id, pos, tier, state, stars, title}]
var _t := 0.0
var _show := 0.0         ## в катсценах и при телепорте метки плавно гаснут
var _labels: Array[Rect2] = []
var _pop := {}           ## id → 0..1 (метка «выпрыгивает», когда задание открылось)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func pop(id: String) -> void:
	_pop[id] = 0.0


func _process(delta: float) -> void:
	_t += delta
	var on: bool = world != null and world.active and not world.busy and not world.rig.is_cutscene()
	_show = move_toward(_show, 1.0 if on else 0.0, delta * 4.0)
	modulate.a = _show
	for k in _pop.keys():
		_pop[k] = minf(1.0, float(_pop[k]) + delta * 1.4)
	queue_redraw()


func _draw() -> void:
	if world == null or not world.active or _show <= 0.01:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var vs := get_viewport_rect().size
	var hero_p: Vector3 = world.hero.global_position
	var items: Array = world.marker_points()
	_labels.clear()
	# Крупные элементы HUD занимают углы даже на широком мониторе.
	_labels.append(Rect2(0, 0, 590, 190))
	_labels.append(Rect2(vs.x - 535, 0, 535, 180))
	_labels.append(Rect2(0, vs.y - 267, 444, 267))
	_labels.append(Rect2(vs.x - 322, vs.y - 328, 322, 328))
	# дальние рисуем первыми
	items.sort_custom(func(a, b):
		if a.tracked != b.tracked:
			return b.tracked
		return cam.global_position.distance_squared_to(a["pos"]) > cam.global_position.distance_squared_to(b["pos"]))
	for it: Dictionary in items:
		var p: Vector3 = it["pos"]
		var tracked: bool = it.get("tracked", false)
		var d := hero_p.distance_to(world.room.v(world.dev_mark(it.id)["stand"]))
		var behind := cam.is_position_behind(p)
		var sp := cam.unproject_position(p)
		var on_screen := not behind and Rect2(Vector2(51, 56), vs - Vector2(102, 112)).has_point(sp)
		if not on_screen:
			if tracked:
				_draw_edge_arrow(sp, behind, vs, it, d)
			continue
		# вблизи метка уступает место подсказке «E»
		var near_fade := clampf((d - 15.0) / 10.0, 0.0, 1.0)
		var far := clampf(1.0 - (d - 140.0) / 260.0, 0.45, 1.0)
		var a := near_fade * (1.0 if tracked or it["state"] != "locked" else 0.75)
		if a <= 0.01:
			continue
		var s := lerpf(0.62, 1.0, far) * (1.12 if tracked else 1.0)
		var pk: float = _pop.get(it["id"], 1.0)
		if pk < 1.0:
			s *= 1.0 + 0.6 * sin(pk * PI) * (1.0 - pk)
		var bob := sin(_t * 2.6 + float(hash(it["id"]) % 100)) * 4.0 if it["state"] == "open" else 0.0
		_draw_pin(sp + Vector2(0, bob), s, a, it, d, tracked)


func _draw_pin(c: Vector2, s: float, a: float, it: Dictionary, d: float, tracked: bool) -> void:
	var tier: int = it["tier"]
	var tc: Color = TaskDefs.TIER_COLORS[tier]
	var state: String = it["state"]
	var r := 24.0 * s
	var base := tc if state != "locked" else Color(0.36, 0.31, 0.46)
	if state == "done":
		base = Color(0.36, 0.86, 0.62)
	# хвостик-указатель вниз
	var tip := c + Vector2(0, r + 14.0 * s)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.5, r * 0.6), c + Vector2(r * 0.5, r * 0.6), tip + Vector2(0, 4)]),
		Color(UiKit.PLUM, a))
	draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.34, r * 0.6), c + Vector2(r * 0.34, r * 0.6), tip]), Color(base.darkened(0.15), a))
	# пульс у открытых
	if state == "open" and tracked:
		var k := fmod(_t * 0.8, 1.0)
		draw_arc(c, r + 6.0 + k * 22.0 * s, 0, TAU, 40, Color(tc, 0.55 * (1.0 - k) * a), 3.0 * s, true)
	if tracked:
		draw_arc(c, r + 9.0 * s, _t * 2.0, _t * 2.0 + PI * 1.4, 32, Color(UiKit.CREAM, 0.9 * a), 3.5 * s, true)
	draw_circle(c + Vector2(0, 4 * s), r + 4.0 * s, Color(0.03, 0.01, 0.07, 0.4 * a))
	draw_circle(c, r + 4.0 * s, Color(UiKit.PLUM, a))
	draw_circle(c, r, Color(base, a))
	draw_circle(c + Vector2(0, r * 0.16), r * 0.84, Color(base.darkened(0.12), a))
	draw_arc(c, r - 3, 3.6, 5.3, 20, Color(1, 1, 1, 0.36 * a), 2.0, true)
	if state == "locked":
		TaskIcons.draw_lock(self, c, r * 1.1, Color(UiKit.CREAM, 0.85 * a))
	else:
		TaskIcons.draw(self, it["id"], c, r * 1.25, Color(UiKit.PLUM, a))
	# сложность: 1–3 точки над значком
	for i in tier + 1:
		var px := c + Vector2((i - tier * 0.5) * 11.0 * s, -r - 10.0 * s)
		draw_circle(px, 4.6 * s, Color(UiKit.PLUM, a))
		draw_circle(px, 3.2 * s, Color(tc, a))
	# починено — звёзды под меткой
	if state == "done":
		for i in 3:
			TaskIcons.draw_star(self, c + Vector2((i - 1) * 15.0 * s, r + 3.0 * s), 6.2 * s, i < int(it["stars"]))
	# подпись у выбранной или близкой
	if tracked or d < 60.0:
		var f := UiKit.toy(1.1)
		var fs := roundi(17 * clampf(s, 0.94, 1.08))
		var txt: String = it["title"]
		if state == "locked":
			txt += "  ·  закрыто"
		elif tracked:
			txt += "  ·  %s" % _dist(d)
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var vs := get_viewport_rect().size
		var y := c.y + r + 21.0 * s
		var rr := Rect2(Vector2(clampf(c.x - w * 0.5 - 13, 18.0, vs.x - w - 44.0), y).round(), Vector2(w + 26, fs + 14))
		if rr.end.y > vs.y - 14.0 or _labels.any(func(area): return area.intersects(rr)):
			rr.position.y = roundf(c.y - r - rr.size.y - 21.0 * s)
		if rr.position.y < 14.0 or _labels.any(func(area): return area.intersects(rr)):
			return
		_labels.append(rr.grow(4))
		UiKit.round_rect(self, rr, rr.size.y * 0.5, Color(0.07, 0.04, 0.13, 0.93 * a))
		draw_string(f, rr.position + Vector2(13, fs + 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiKit.CREAM, a))


func _draw_edge_arrow(sp: Vector2, behind: bool, vs: Vector2, it: Dictionary, d: float) -> void:
	var center := vs * 0.5
	var dir := (sp - center)
	if behind:
		dir = -dir
	if dir.length() < 1.0:
		dir = Vector2(0, 1)
	dir = dir.normalized()
	var m := 70.0
	var half := vs * 0.5 - Vector2(m, m)
	var k := minf(absf(half.x / dir.x) if absf(dir.x) > 0.001 else 1e9, absf(half.y / dir.y) if absf(dir.y) > 0.001 else 1e9)
	var p := center + dir * k
	# Не перекрывать радар, цель и портрет.
	if p.x > vs.x - 540.0 and p.y < 206.0:
		p.y = 226.0
	if p.x < 600.0 and p.y < 228.0:
		p.y = 245.0
	if p.x > vs.x - 342.0 and p.y > vs.y - 342.0:
		p.y = vs.y - 364.0
	if p.x < 430.0 and p.y > vs.y - 292.0:
		p.y = vs.y - 314.0
	var tc: Color = TaskDefs.TIER_COLORS[int(it["tier"])]
	var r := 22.0
	draw_circle(p + Vector2(0, 4), r + 4.0, Color(0.03, 0.01, 0.07, 0.4))
	draw_circle(p, r + 4.0, UiKit.PLUM)
	draw_circle(p, r, tc)
	TaskIcons.draw(self, it["id"], p, r * 1.2, UiKit.PLUM)
	var tip := p + dir * (r + 18.0)
	var nrm := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([tip, p + dir * (r + 4.0) + nrm * 10.0, p + dir * (r + 4.0) - nrm * 10.0]), UiKit.CREAM)
	var f := UiKit.toy(1.1)
	var txt := _dist(d)
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var base := p + Vector2(-w * 0.5, -r - 12.0 if dir.y > 0.38 else r + 22.0)
	UiKit.draw_text(self, f, base, txt, 14, UiKit.CREAM, 5, UiKit.PLUM_DEEP)


## 1 единица детской = 1 см.
static func _dist(d: float) -> String:
	if d >= 100.0:
		return ("%.1f м" % (d / 100.0)).replace(".", ",")
	return "%d см" % roundi(d)
