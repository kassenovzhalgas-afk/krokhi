class_name StarsPanel
extends CanvasLayer
## Итоги починки: «ПОЧИНЕНО!», три звезды выпрыгивают по одной (каждая — своё условие),
## время и ошибки, «Новый рекорд», а если открылся новый уровень сложности — ленточка.

signal closed

const CELL := 308.0
const GAP := 18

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
var _reveal: Tween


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
	c += vec3(1.0, 0.75, 0.3) * rays * 0.05 * (1.0 - smoothstep(0.1, 0.9, r));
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
	title.wave = 2.0
	title.tilt = 0.008
	col.add_child(title)
	sub = UiKit.title("Пульт", 34, UiKit.CREAM, 1.3)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	stars_ctl = BigStars.new()
	stars_ctl.custom_minimum_size = Vector2(0, 170)
	col.add_child(stars_ctl)
	crit_box = HBoxContainer.new()
	crit_box.alignment = BoxContainer.ALIGNMENT_CENTER
	crit_box.add_theme_constant_override("separation", GAP)
	col.add_child(crit_box)
	record = UiKit.caption("Новый рекорд", 21, Color(0.55, 1.0, 0.7))
	record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(record)
	var uc := CenterContainer.new()
	col.add_child(uc)
	unlock_box = PanelContainer.new()
	unlock_box.add_theme_stylebox_override("panel", Hud.surface(20, 20.0))
	unlock_label = UiKit.label("", 26, UiKit.AMBER, UiKit.toy(0.95))
	unlock_box.add_child(unlock_label)
	uc.add_child(unlock_box)
	var bc := CenterContainer.new()
	bc.custom_minimum_size = Vector2(0, 96)
	col.add_child(bc)
	btn = UiFx.StickerButton.new("ДАЛЬШЕ", 32, UiKit.AMBER)
	btn.solid = true
	btn.arrow = true
	btn.set_caption("ДАЛЬШЕ")
	btn.pressed.connect(close)
	bc.add_child(btn)


func _crit(ok: bool, text: String, detail: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(CELL, 96)
	var tint := UiKit.GREEN if ok else Color("ffab8c")
	var skin := Hud.surface(20, 14.0)
	skin.border_color = Color(tint, 0.42 if ok else 0.18)
	card.add_theme_stylebox_override("panel", skin)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 3)
	var l := UiKit.label(text, 23, tint, UiKit.toy(0.93))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var d := UiKit.label(detail, 18, UiKit.DIM, UiKit.toy(0.53))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	card.add_child(v)
	return card


## got — [починил, без ошибок, вовремя]; res — ответ Progress.record().
func open(id: String, got: Array, mistakes: int, secs: float, res: Dictionary) -> void:
	if is_open:
		return
	is_open = true
	var t := TaskDefs.get_task(id)
	sub.text = str(t.get("title", id))
	for c in crit_box.get_children():
		crit_box.remove_child(c)
		c.queue_free()
	crit_box.add_child(_crit(got[0], "Ремонт завершён", str(t.get("topic", ""))))
	crit_box.add_child(_crit(got[1], "Без ошибок", "Ошибок за ремонт  ·  %d" % mistakes))
	crit_box.add_child(_crit(got[2], "Уложиться в %s" % Progress.fmt_time(float(t.get("par", 180))), "Твоё время  ·  %s" % Progress.fmt_time(ceilf(secs))))
	record.visible = res.get("new_best", false)
	var ut: int = res.get("unlocked_tier", -1)
	unlock_box.visible = ut > 0
	if ut > 0:
		unlock_label.text = "Открыты %s поломки!" % ("средние" if ut == 1 else "трудные")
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
	btn.disabled = true
	Sfx.play("award", -6.0)
	# Одна временная шкала. При пропуске не остаётся отложенных звуков или фокуса.
	_reveal = create_tween().set_parallel(true)
	_reveal.tween_property(root, "modulate:a", 1.0, 0.25)
	_reveal.tween_property(title, "appear", 1.0, 0.8)
	for i in 3:
		var at := 0.65 + i * 0.35
		_reveal.tween_callback(_ping.bind(i)).set_delay(at)
		_reveal.tween_method(_set_star.bind(i), 0.0, 1.0, 0.4).set_delay(at).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_reveal.tween_property(crit_box.get_child(i), "modulate:a", 1.0, 0.24).set_delay(at)
	if record.visible:
		_reveal.tween_property(record, "modulate:a", 1.0, 0.3).set_delay(1.68)
		if not unlock_box.visible:
			_reveal.tween_callback(func(): Sfx.play("chime_up", -7.0)).set_delay(1.68)
	if unlock_box.visible:
		_reveal.tween_property(unlock_box, "modulate:a", 1.0, 0.32).set_delay(1.96)
		_reveal.tween_callback(func(): Sfx.play("unlock", -3.0)).set_delay(1.96)
	_reveal.tween_property(btn, "modulate:a", 1.0, 0.26).set_delay(2.1 if unlock_box.visible else 1.82)
	_reveal.chain().tween_callback(_ready_to_close)


func _set_star(x: float, i: int) -> void:
	stars_ctl.shown[i] = x


func _ping(i: int) -> void:
	if stars_ctl.got[i]:
		Sfx.play("star", -4.0, 0.0, [1.0, 1.259921, 1.498307][i])
		UiFx.burst(root, stars_ctl.global_position + stars_ctl.star_center(i), Color(1.0, 0.8, 0.3), 30)
	else:
		Sfx.play("ui_back", -10.0)


func _ready_to_close() -> void:
	if not is_open:
		return
	if stars_ctl.got.count(true) == 3:
		var vs := root.get_viewport_rect().size
		UiFx.confetti(root, Vector2(vs.x * 0.3, vs.y + 20), 100)
		UiFx.confetti(root, Vector2(vs.x * 0.7, vs.y + 20), 100)
	btn.disabled = false
	btn.grab_focus()


func close() -> void:
	if not is_open:
		return
	is_open = false
	if _reveal:
		_reveal.kill()
	btn.disabled = true
	Sfx.play("ui_select", -8.0)
	var tw := create_tween()
	tw.tween_property(root, "modulate:a", 0.0, 0.25)
	await tw.finished
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("advance") or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		if btn.disabled:
			_reveal.kill()
			root.modulate.a = 1.0
			title.appear = 1.0
			stars_ctl.shown = [1.0, 1.0, 1.0]
			for c in crit_box.get_children() + [record, unlock_box, btn]:
				c.modulate.a = 1.0
			_ready_to_close()
		else:
			close()


class BigStars extends Control:
	var got: Array = [false, false, false]
	var shown: Array = [0.0, 0.0, 0.0]
	var _t := 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		queue_redraw()

	func star_center(i: int) -> Vector2:
		return Vector2(size.x * 0.5 + (i - 1) * (StarsPanel.CELL + StarsPanel.GAP), size.y * 0.5)

	func _draw() -> void:
		var r := size.y * 0.36
		for i in 3:
			var s: float = shown[i]
			if s <= 0.001:
				continue
			var c := star_center(i)
			var rr := r * s
			if got[i]:
				for k in 8:
					var a := _t * 0.6 + k * TAU / 8.0
					draw_line(c + Vector2(cos(a), sin(a)) * rr * 1.10, c + Vector2(cos(a), sin(a)) * rr * 1.35, Color(1.0, 0.8, 0.3, 0.25 * s), 4.0, true)
			TaskIcons.draw_star(self, c, rr, got[i], 1.0 if got[i] else 0.0)
