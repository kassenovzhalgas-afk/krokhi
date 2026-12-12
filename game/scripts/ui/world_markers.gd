class_name WorldMarkers
extends Control
## Метки поломок прямо в мире: значок устройства в круге цвета сложности, точки сложности,
## замочек у закрытых, звёзды у починенных. Выбранное на карте задание — со стрелкой у края экрана.

var world: Node          ## OpenWorld: marker_points() → [{id, pos, tier, state, stars, title}]
var _t := 0.0
var _show := 0.0         ## в катсценах и при телепорте метки плавно гаснут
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
	# дальние рисуем первыми
	items.sort_custom(func(a, b): return cam.global_position.distance_squared_to(a["pos"]) > cam.global_position.distance_squared_to(b["pos"]))
	for it: Dictionary in items:
		var p: Vector3 = it["pos"]
		var tracked: bool = it.get("tracked", false)
		var d := hero_p.distance_to(p)
		var behind := cam.is_position_behind(p)
		var sp := cam.unproject_position(p)
		var on_screen := not behind and Rect2(Vector2(40, 40), vs - Vector2(80, 80)).has_point(sp)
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
	var r := 23.0 * s
	var base := tc if state != "locked" else Color(0.36, 0.31, 0.46)
	if state == "done":
		base = Color(0.36, 0.86, 0.62)
	# хвостик-указатель вниз
	var tip := c + Vector2(0, r + 14.0 * s)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.5, r * 0.6), c + Vector2(r * 0.5, r * 0.6), tip + Vector2(0, 4)]),
		Color(UiKit.PLUM, a))
	draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.34, r * 0.6), c + Vector2(r * 0.34, r * 0.6), tip]), Color(base.darkened(0.15), a))
	# пульс у открытых
	if state == "open":
		var k := fmod(_t * 0.8, 1.0)
		draw_arc(c, r + 6.0 + k * 22.0 * s, 0, TAU, 40, Color(tc, 0.55 * (1.0 - k) * a), 3.0 * s, true)
	if tracked:
		draw_arc(c, r + 9.0 * s, _t * 2.0, _t * 2.0 + PI * 1.4, 32, Color(UiKit.CREAM, 0.9 * a), 3.5 * s, true)
	draw_circle(c + Vector2(0, 4 * s), r + 4.0 * s, Color(0.03, 0.01, 0.07, 0.4 * a))
	draw_circle(c, r + 4.0 * s, Color(UiKit.PLUM, a))
	draw_circle(c, r, Color(base, a))
	draw_circle(c + Vector2(0, r * 0.16), r * 0.84, Color(base.darkened(0.12), a))
	draw_circle(c + Vector2(-r * 0.34, -r * 0.38), r * 0.24, Color(1, 1, 1, 0.3 * a))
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
		var fs := int(15 * clampf(s, 0.8, 1.1))
		var txt: String = it["title"]
		if state == "locked":
			txt += "  ·  закрыто"
		elif tracked:
			txt += "  ·  %s" % _dist(d)
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var y := c.y + r + (26.0 if state != "done" else 30.0) * s
		var rr := Rect2(Vector2(c.x - w * 0.5 - 10, y - fs * 0.5 - 2), Vector2(w + 20, fs + 10))
		UiKit.round_rect(self, rr, rr.size.y * 0.5, Color(0.07, 0.04, 0.13, 0.82 * a))
		draw_string(f, Vector2(c.x - w * 0.5, y + fs * 0.42), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiKit.CREAM, a))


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
	draw_string(f, p + Vector2(-w * 0.5, r + 22.0) - dir * 0.0, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.CREAM)


## 1 единица детской = 1 см.
static func _dist(d: float) -> String:
	if d >= 100.0:
		return ("%.1f м" % (d / 100.0)).replace(".", ",")
	return "%d см" % roundi(d)
