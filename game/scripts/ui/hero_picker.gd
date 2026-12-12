class_name HeroPicker
extends Control
## Живой выбор на титульном экране. Стрелки меняют героя, фокус остаётся на «Играть».

const TINT := {"Iskra": Color("ff965c"), "Stella": Color("ff89b2"), "Volt": Color("72c9ff")}

var preview: HeroPortrait
var buttons := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview = HeroPortrait.new()
	preview.full_body = true
	preview.position = Vector2(30, 0)
	preview.size = Vector2(540, 660)
	add_child(preview)
	var heading := UiKit.caption("Выбор героя", 20, UiKit.CREAM)
	heading.position = Vector2(0, 661)
	heading.size = Vector2(600, 36)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	heading.add_theme_constant_override("shadow_offset_y", 2)
	add_child(heading)
	var row := HBoxContainer.new()
	row.position = Vector2(18, 710)
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	for id: String in Game.HERO_NAMES:
		var b := Button.new()
		b.name = id
		b.text = Game.HERO_NAMES[id]
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.custom_minimum_size = Vector2(180, 66)
		b.add_theme_font_override("font", UiKit.font(740))
		b.add_theme_font_size_override("font_size", 25)
		b.pressed.connect(_choose.bind(id))
		row.add_child(b)
		buttons[id] = b
	Game.hero_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	for id: String in buttons:
		var b: Button = buttons[id]
		var chosen := Game.hero_id == id
		var tint: Color = TINT[id]
		var ink := Color("181323")
		var bg := tint if chosen else Color(UiKit.INK_DEEP, 0.94)
		var outline := tint if chosen else Color(tint, 0.46)
		b.add_theme_stylebox_override("normal", UiKit.panel(bg, 17, 10, outline))
		b.add_theme_stylebox_override("hover", UiKit.panel(bg.lerp(tint, 0.26), 17, 10, tint))
		b.add_theme_stylebox_override("pressed", UiKit.panel(tint, 17, 10, tint))
		b.add_theme_color_override("font_color", ink if chosen else UiKit.CREAM)
		b.add_theme_color_override("font_hover_color", ink if chosen else Color.WHITE)
		b.add_theme_color_override("font_pressed_color", ink)
	queue_redraw()


func _choose(id: String) -> void:
	if id != Game.hero_id:
		Game.select_hero(id)
		Sfx.play("ui_select", -8.0)
	preview.express("laugh", 0.52)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var step := int(event.is_action_pressed("ui_right")) - int(event.is_action_pressed("ui_left"))
	if step != 0:
		var ids := Game.HERO_NAMES.keys()
		var index := maxi(ids.find(Game.hero_id), 0)
		_choose(ids[posmod(index + step, ids.size())])
		get_viewport().set_input_as_handled()


func _draw() -> void:
	var tint: Color = TINT.get(Game.hero_id, UiKit.AMBER)
	# Мягкая подсветка и овальная опора на уровне подошв.
	for i in 20:
		draw_circle(Vector2(300, 330), 336.0 - i * 12, Color(tint, 0.012))
	draw_set_transform(Vector2(300, 616), 0, Vector2(1, 0.19))
	draw_circle(Vector2.ZERO, 218, Color(0.025, 0.019, 0.06, 0.76))
	draw_arc(Vector2.ZERO, 217, 0, TAU, 120, Color(tint, 0.65), 4, true)
	draw_arc(Vector2.ZERO, 217, 0.98, 2.16, 60, tint, 12, true)
