class_name HeroPortrait
extends Control
## Живой портрет Крохи в кружке (левый верхний угол): маленький отдельный 3D-мир с копией модели.
## Моргает, дышит, водит глазами; на событиях — смеётся, удивляется, грустит (express).

const RES := 320
const MASK := "shader_type canvas_item;
uniform float feather = 0.012;
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(c.rgb, c.a * (1.0 - smoothstep(1.0 - feather * 2.0, 1.0, r)));
}"

var full_body := false
var _camera: Camera3D
var vp: SubViewport
var _rig := KrokhiRig.new()
var model: Node3D
var _n := {}
var _rest := {}
var _t := 0.0
var _blink_in := 1.5
var _blink_t := -1.0
var _expr := "smile"
var _expr_t := 0.0
var _look := Vector2.ZERO
var _look_goal := Vector2.ZERO
var _look_in := 1.0
var ring_glow := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp = SubViewport.new()
	vp.size = Vector2i(540, 660) if full_body else Vector2i(RES, RES)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED if OS.has_feature("web") else Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.94, 0.89, 1.0)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.86, 0.72)
	key.light_energy = 1.5
	key.rotation = Vector3(deg_to_rad(-32), deg_to_rad(-28), 0)
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(1.0, 0.5, 0.25)
	rim.light_energy = 2.2
	rim.rotation = Vector3(deg_to_rad(-12), deg_to_rad(160), 0)
	vp.add_child(rim)
	var rim2 := DirectionalLight3D.new()
	rim2.light_color = Color(0.55, 0.45, 1.0)
	rim2.light_energy = 1.4
	rim2.rotation = Vector3(deg_to_rad(-10), deg_to_rad(-150), 0)
	vp.add_child(rim2)
	_camera = Camera3D.new()
	vp.add_child(_camera)
	if full_body:
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.size = 3.24
		_camera.look_at_from_position(Vector3(1.25, 2.04, 6.0), Vector3(0, 1.41, 0))
	else:
		_camera.look_at_from_position(Vector3(0.62, 1.98, 3.55), Vector3(0.0, 1.9, 0.0))
	_camera.current = true
	_load_hero()
	Game.hero_changed.connect(_load_hero)
	var tex := TextureRect.new()
	tex.texture = vp.get_texture()
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_SCALE
	tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not full_body:
		var sm := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = MASK
		sm.shader = sh
		tex.material = sm
	add_child(tex)


func _load_hero() -> void:
	if model:
		model.hide()
		model.queue_free()
	_n.clear()
	_rest.clear()
	_rig = KrokhiRig.new()
	if _rig.attach(vp, true):
		model = _rig.model
	else:
		model = (load("res://assets/models/hero.glb") as PackedScene).instantiate()
		vp.add_child(model)
		MaterialLibrary.apply(model)
	for k in ["Head", "EyeL", "EyeR", "BrowL", "BrowR", "MouthSmile", "MouthLaugh", "MouthO", "IronHand", "Body"]:
		var nd := model.find_child(k, true, false) as Node3D
		if nd:
			_n[k] = nd
			_rest[k] = nd.transform
	if _n.has("IronHand"):
		_n["IronHand"].visible = false
	_camera.fov = 30.5 if _rig.model else 25.0
	_show_mouth("MouthSmile")


func express(kind: String, sec := 1.6) -> void:
	_expr = kind
	_expr_t = sec
	ring_glow = 1.0


func _show_mouth(k: String) -> void:
	for m in ["MouthSmile", "MouthLaugh", "MouthO"]:
		if _n.has(m):
			(_n[m] as Node3D).visible = m == k


func _pose(k: String, rot: Vector3, off := Vector3.ZERO, scl := Vector3.ONE) -> void:
	if not _n.has(k):
		return
	var r: Transform3D = _rest[k]
	(_n[k] as Node3D).transform = Transform3D(r.basis * Basis.from_euler(rot) * Basis.from_scale(scl), r.origin + off)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	ring_glow = maxf(0.0, ring_glow - delta * 1.2)
	queue_redraw()
	# моргание
	_blink_in -= delta
	if _blink_in <= 0.0 and _blink_t < 0.0:
		_blink_t = 0.0
		_blink_in = randf_range(2.0, 4.5)
	var blink := 1.0
	if _blink_t >= 0.0:
		_blink_t += delta
		blink = 1.0 - sin(clampf(_blink_t / 0.14, 0.0, 1.0) * PI) * 0.92
		if _blink_t >= 0.14:
			_blink_t = -1.0
	# взгляд
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = randf_range(1.2, 3.2)
		_look_goal = Vector2(randf_range(-0.25, 0.3), randf_range(-0.06, 0.08)) if randf() < 0.6 else Vector2.ZERO
	_look = _look.lerp(_look_goal, 1.0 - exp(-4.0 * delta))
	# мимика
	_expr_t -= delta
	var e := _expr if _expr_t > 0.0 else "smile"
	if _rig.model:
		_rig.portrait_step(delta, _look, e, blink)
		return
	var m := "MouthSmile"
	var brow := Vector2.ZERO
	var squint := 0.0
	match e:
		"laugh":
			m = "MouthLaugh"
			brow = Vector2(0.02, -0.1)
			squint = 0.45
		"surprised":
			m = "MouthO"
			brow = Vector2(0.045, 0.1)
		"sad":
			m = "MouthO"
			brow = Vector2(0.015, -0.3)
		"angry":
			m = "MouthLaugh"
			brow = Vector2(-0.02, 0.36)
	_show_mouth(m)
	var ey := clampf(blink * (1.0 - squint), 0.06, 1.2)
	_pose("EyeL", Vector3.ZERO, Vector3.ZERO, Vector3(1, ey, 1))
	_pose("EyeR", Vector3.ZERO, Vector3.ZERO, Vector3(1, ey, 1))
	_pose("BrowL", Vector3(0, 0, brow.y), Vector3(0, brow.x, 0))
	_pose("BrowR", Vector3(0, 0, -brow.y), Vector3(0, brow.x, 0))
	var bounce := sin(_t * 9.0) * 0.04 if e == "laugh" else 0.0
	_pose("Head", Vector3(_look.y + sin(_t * 1.4) * 0.02 + bounce, _look.x, sin(_t * 0.9) * 0.03))
	_pose("Body", Vector3.ZERO, Vector3(0, sin(_t * 2.2) * 0.008, 0))


func _draw() -> void:
	if full_body:
		return
	# подложка-кружок и кольцо рисуются вокруг портрета (сам портрет — дочерний TextureRect)
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	var tint := UiKit.hero_tint()
	draw_circle(c, r + 4.0, UiKit.PLUM)
	for i in 12:
		var k := float(i) / 11.0
		draw_circle(c + Vector2(0, -r * 0.18 * k), r * (1.0 - 0.6 * k), Color(0.24, 0.14, 0.38).lerp(Color(0.5, 0.3, 0.55), k))
	draw_arc(c, r + 0.5, 0.0, TAU, 72, Color(tint.lightened(0.15), 0.95), 3.5, true)
	if ring_glow > 0.0:
		draw_arc(c, r + 6.0, 0.0, TAU, 72, Color(tint, ring_glow * 0.6), 4.0, true)
