class_name StarsPanel
extends CanvasLayer
## Итоги починки: «ПОЧИНЕНО!», три звезды выпрыгивают по одной (каждая — своё условие),
## время и ошибки, «Новый рекорд», а если открылся новый уровень сложности — ленточка.

signal closed

var root: Control
var title: UiFx.WaveText
var sub: Label
var stars_ctl: BigStars
var crit_box: HBoxContainer
var record: Label
var unlock_box: PanelContainer
var unlock_label: Label
var btn: UiFx.StickerButton
var is_open := false


func _ready() -> void:
	layer = 28
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.material = UiFx.shader_material("shader_type canvas_item;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.42)) * vec2(1.7, 1.0);
	float r = length(p);
	vec3 c = mix(vec3(0.16, 0.08, 0.26), vec3(0.03, 0.015, 0.07), smoothstep(0.0, 0.9, r));
	float rays = 0.5 + 0.5 * sin(atan(p.y, p.x) * 14.0 + TIME * 0.4);
	c += vec3(1.0, 0.75, 0.3) * rays * 0.05 * smoothstep(0.9, 0.1, r);
	COLOR = vec4(c, 0.93);
}")
	root.add_child(bg)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	root.add_child(col)
	title = UiFx.WaveText.new("ПОЧИНЕНО!", 96, [UiKit.AMBER, Color(1.0, 0.85, 0.4)], 1.7)
	title.custom_minimum_size = Vector2(0, 130)
	col.add_child(title)
	sub = UiKit.title("Пульт", 34, UiKit.CREAM, 1.3)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	stars_ctl = BigStars.new()
	stars_ctl.custom_minimum_size = Vector2(0, 170)
	col.add_child(stars_ctl)
	crit_box = HBoxContainer.new()
	crit_box.alignment = BoxContainer.ALIGNMENT_CENTER
	crit_box.add_theme_constant_override("separation", 26)
	col.add_child(crit_box)
	record = UiKit.title("НОВЫЙ РЕКОРД!", 26, Color(0.55, 1.0, 0.7), 1.3)
	record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(record)
	var uc := CenterContainer.new()
	col.add_child(uc)
	unlock_box = PanelContainer.new()
	unlock_box.add_theme_stylebox_override("panel", UiKit.sticker(Color(0.2, 0.1, 0.06, 0.95), 24, 18.0, Color(1.0, 0.7, 0.3, 0.7), 3))
	unlock_label = UiKit.title("Открыты СРЕДНИЕ поломки!", 26, UiKit.AMBER, 1.3)
	unlock_box.add_child(unlock_label)
	uc.add_child(unlock_box)
	var bc := CenterContainer.new()
	bc.custom_minimum_size = Vector2(0, 96)
	col.add_child(bc)
	btn = UiFx.StickerButton.new("ДАЛЬШЕ", 32, UiKit.AMBER)
	btn.solid = true
	btn.arrow = true
	btn.pressed.connect(close)
	bc.add_child(btn)


func _crit(ok: bool, text: String, detail: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(230, 0)
	v.add_theme_constant_override("separation", 2)
	var l := UiKit.label(("✔  " if ok else "✘  ") + text, 21, Color(0.55, 1.0, 0.65) if ok else Color(1.0, 0.55, 0.5), UiKit.toy(1.1))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var d := UiKit.label(detail, 16, UiKit.DIM, UiKit.toy(0.4))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(d)
	return v


## got — [починил, без ошибок, вовремя]; res — ответ Progress.record().
func open(id: String, got: Array, mistakes: int, secs: float, res: Dictionary) -> void:
	is_open = true
	var t := TaskDefs.get_task(id)
	sub.text = str(t.get("title", id))
	for c in crit_box.get_children():
		c.queue_free()
	crit_box.add_child(_crit(got[0], "Починено", str(t.get("topic", ""))))
	crit_box.add_child(_crit(got[1], "Без ошибок", "ошибок: %d" % mistakes))
	crit_box.add_child(_crit(got[2], "Быстрее %s" % Progress.fmt_time(float(t.get("par", 180))), "время: %s" % Progress.fmt_time(secs)))
	record.visible = res.get("new_best", false)
	var ut: int = res.get("unlocked_tier", -1)
	unlock_box.visible = ut > 0
	if ut > 0:
		unlock_label.text = "Открыты %s поломки!" % ("СРЕДНИЕ" if ut == 1 else "ТРУДНЫЕ")
		unlock_label.add_theme_color_override("font_color", TaskDefs.TIER_COLORS[ut])
	stars_ctl.got = got.duplicate()
	stars_ctl.shown = [0.0, 0.0, 0.0]
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	root.modulate.a = 0.0
	title.appear = 0.0
	for c in crit_box.get_children():
		c.modulate.a = 0.0
	record.modulate.a = 0.0
	unlock_box.modulate.a = 0.0
	btn.modulate.a = 0.0
	Sfx.play("success", -4.0)
	var tw := create_tween()
	tw.tween_property(root, "modulate:a", 1.0, 0.35)
	tw.parallel().tween_property(title, "appear", 1.0, 1.0)
	await tw.finished
	var vs := root.get_viewport_rect().size
	for i in 3:
		var k := i
		var st := create_tween()
		st.tween_method(func(x: float): stars_ctl.shown[k] = x, 0.0, 1.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if got[i]:
			Sfx.play("star", -4.0, 0.0, 1.0 + i * 0.12)
			UiFx.burst(root, stars_ctl.global_position + stars_ctl.star_center(i), Color(1.0, 0.8, 0.3), 30)
		else:
			Sfx.play("ui_back", -10.0)
		var ct := create_tween()
		ct.tween_property(crit_box.get_child(i), "modulate:a", 1.0, 0.3)
		await get_tree().create_timer(0.42).timeout
	if record.visible:
		create_tween().tween_property(record, "modulate:a", 1.0, 0.3)
		Sfx.play("chime_up", -6.0)
	if unlock_box.visible:
		await get_tree().create_timer(0.35).timeout
		unlock_box.pivot_offset = unlock_box.size * 0.5
		unlock_box.scale = Vector2(0.6, 0.6)
		var ut2 := create_tween().set_parallel(true)
		ut2.tween_property(unlock_box, "modulate:a", 1.0, 0.25)
		ut2.tween_property(unlock_box, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Sfx.play("unlock", -3.0)
	if got[0] and got[1] and got[2]:
		UiFx.confetti(root, Vector2(vs.x * 0.3, vs.y + 20), 110)
		UiFx.confetti(root, Vector2(vs.x * 0.7, vs.y + 20), 110)
	create_tween().tween_property(btn, "modulate:a", 1.0, 0.3)
	btn.grab_focus()


func close() -> void:
	if not is_open:
		return
	is_open = false
	Sfx.play("ui_select", -8.0)
	var tw := create_tween()
	tw.tween_property(root, "modulate:a", 0.0, 0.25)
	await tw.finished
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _input(event: InputEvent) -> void:
	if not is_open or btn.modulate.a < 0.5:
		return
	if event.is_action_pressed("advance") or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		close()


class BigStars extends Control:
	var got: Array = [false, false, false]
	var shown: Array = [0.0, 0.0, 0.0]
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func star_center(i: int) -> Vector2:
		var r := size.y * 0.36
		var y := size.y * 0.55 - (14.0 if i == 1 else 0.0)
		return Vector2(size.x * 0.5 + (i - 1) * r * 2.7, y)

	func _draw() -> void:
		var r := size.y * 0.36
		for i in 3:
			var s: float = shown[i]
			if s <= 0.001:
				continue
			var c := star_center(i)
			var rr := r * s * (1.12 if i == 1 else 1.0)
			if got[i]:
				for k in 8:
					var a := _t * 0.6 + k * TAU / 8.0
					draw_line(c + Vector2(cos(a), sin(a)) * rr * 1.25, c + Vector2(cos(a), sin(a)) * rr * 1.75, Color(1.0, 0.8, 0.3, 0.25 * s), 4.0, true)
			TaskIcons.draw_star(self, c, rr, got[i], 1.0 if got[i] else 0.0)
