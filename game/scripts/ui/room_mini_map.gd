class_name RoomMiniMap
extends Control
## Круглая мини-карта детской: настоящий вид комнаты сверху (тот же снимок, что у карты на M),
## поворачивается вместе с камерой; метки поломок цвета сложности, стрелка крохи по центру,
## выбранная цель — пульсирует, а если за краем — висит на ободке стрелкой.

const PX_PER_CM := 1.15
var hud: Node
var world: Node
var texture: Texture2D
var _t := 0.0
var _yaw := 0.0
var clip: Control
var layer: Control
var over: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip = Control.new()
	clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.draw.connect(func(): clip.draw_circle(size * 0.5, _radius(), Color(0.05, 0.03, 0.1, 0.92)))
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
	if not is_visible_in_tree() or hud == null or hud.rig == null or world == null:
		return
	_yaw = lerp_angle(_yaw, hud.rig.yaw, 1.0 - exp(-10.0 * delta))
	clip.queue_redraw()
	layer.queue_redraw()
	over.queue_redraw()


func _radius() -> float:
	return minf(size.x, size.y) * 0.5


func _hero_xz() -> Vector2:
	var p: Vector3 = hud.hero.get_global_transform_interpolated().origin
	return Vector2(p.x, p.z)


func _to_map(w: Vector2) -> Vector2:
	return size * 0.5 + ((w - _hero_xz()) * PX_PER_CM).rotated(_yaw)


func _draw_map() -> void:
	if hud == null or hud.hero == null or world == null:
		return
	var h := _hero_xz()
	var c := size * 0.5
	layer.draw_set_transform(c - (h * PX_PER_CM).rotated(_yaw), _yaw, Vector2(PX_PER_CM, PX_PER_CM))
	var rw := WorldMap.ROOM_W
	var rh := WorldMap.ROOM_H
	if texture:
		layer.draw_texture_rect(texture, Rect2(-rw * 0.5, -rh * 0.5, rw, rh), false, Color(1.0, 0.96, 1.05))
	else:
		layer.draw_rect(Rect2(-rw * 0.5, -rh * 0.5, rw, rh), Color(0.2, 0.14, 0.3))
	layer.draw_rect(Rect2(-180, -150, 360, 300), Color(1.0, 0.93, 0.8, 0.5), false, 2.0)
	layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# лёгкая виньетка
	for i in 6:
		layer.draw_arc(c, _radius() - i * 3.0, 0, TAU, 48, Color(0.03, 0.01, 0.07, 0.16 - i * 0.025), 3.5, true)


func _draw_over() -> void:
	if hud == null or hud.hero == null or world == null:
		return
	var c := size * 0.5
	var r := _radius()
	# обод-наклейка
	over.draw_arc(c, r + 4.0, 0, TAU, 72, UiKit.PLUM, 9.0, true)
	over.draw_arc(c, r + 1.0, 0, TAU, 72, Color(1.0, 0.93, 0.8, 0.85), 3.0, true)
	# метки
	var points: Array = world.marker_points()
	points.sort_custom(func(a, b): return not a.tracked and b.tracked)
	for it: Dictionary in points:
		var p := _to_map(Vector2(it["pos"].x, it["pos"].z))
		var d := p - c
		var tracked: bool = it.get("tracked", false)
		var state: String = it["state"]
		var tc: Color = TaskDefs.TIER_COLORS[int(it["tier"])]
		var col := tc if state == "open" else (Color(0.4, 0.9, 0.62) if state == "done" else Color(0.45, 0.4, 0.55))
		if d.length() > r - 12.0:
			if not tracked:
				continue
			var heading := d.normalized()
			p = c + heading * (r - 18.0)
			var perp := heading.orthogonal() * 6
			over.draw_colored_polygon(PackedVector2Array([p + heading * 24, p + heading * 10 + perp, p + heading * 10 - perp]), UiKit.CREAM)
		if tracked and d.length() < 24:
			p = c + (d.normalized() if d.length() > 0.1 else Vector2.UP) * 24
		var rad := 10.0 if tracked else 7.0
		if state == "open" and tracked:
			var k := fmod(_t * 0.9, 1.0)
			over.draw_arc(p, rad + 3.0 + k * 12.0, 0, TAU, 24, Color(tc, 0.7 * (1.0 - k)), 2.0, true)
		over.draw_circle(p, rad + 2.5, UiKit.PLUM)
		over.draw_circle(p, rad, col)
		if state == "locked":
			TaskIcons.draw_lock(over, p, rad * 1.3, Color(UiKit.CREAM, 0.8))
		elif state == "open":
			over.draw_rect(Rect2(p + Vector2(-1.2, -rad * 0.55), Vector2(2.4, rad * 0.62)), UiKit.PLUM)
			over.draw_circle(p + Vector2(0, rad * 0.42), 1.5, UiKit.PLUM)
		else:
			over.draw_polyline(PackedVector2Array([p + Vector2(-3.5, 0), p + Vector2(-1, 2.8), p + Vector2(3.8, -3)]), UiKit.PLUM, 2.0, true)
	# лагерь
	var cp := _to_map(Vector2(world.room.mark_pos("camp").x, world.room.mark_pos("camp").z))
	if (cp - c).length() < r - 10.0:
		TaskIcons.draw(over, "camp", cp, 18.0, Color(UiKit.AMBER, 0.9))
	# кроха: стрелка смотрит туда, куда смотрит герой (с учётом поворота карты)
	var yaw: float = hud.hero.facing_yaw
	var fwd := Vector2(sin(yaw), cos(yaw)).rotated(_yaw)
	var nrm := Vector2(-fwd.y, fwd.x)
	var col2 := UiKit.hero_tint()
	over.draw_circle(c, 13.0, Color(col2, 0.22))
	over.draw_colored_polygon(PackedVector2Array([c + fwd * 13.0, c - fwd * 8.0 + nrm * 10.0, c - fwd * 8.0 - nrm * 10.0]), UiKit.PLUM)
	over.draw_colored_polygon(PackedVector2Array([c + fwd * 10.0, c - fwd * 6.0 + nrm * 7.5, c - fwd * 3.0, c - fwd * 6.0 - nrm * 7.5]), col2)
	# подсказка «M»
	var kr := Rect2(c + Vector2(r * 0.62, r * 0.6), Vector2(34, 32))
	UiKit.draw_key(over, kr, "RB" if hud._pad else "M", 15)
