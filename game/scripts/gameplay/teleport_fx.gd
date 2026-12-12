class_name TeleportFx
extends Node3D
## Телепорт крохи: столб света, кольцо-волна по полу, спиральные искры, вспышка,
## герой «стягивается» в нить и исчезает — а на месте прибытия всё в обратном порядке.
## Масштаб детской: 1 = 1 см, кроха ростом 2,3.

const BEAM_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.3, 1.0);
uniform float power = 0.0;
uniform float scroll = 1.0;
varying vec3 lp;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { lp = VERTEX; }
void fragment() {
	float v = UV.y;
	float nv = abs(dot(NORMAL, VIEW));
	float fres = pow(1.0 - nv, 2.2);
	float s1 = n2(vec2(UV.x * 26.0, v * 2.0 - TIME * 4.0 * scroll));
	float s2 = n2(vec2(UV.x * 61.0 + 7.0, v * 5.0 - TIME * 7.0 * scroll));
	float streak = smoothstep(0.62, 1.0, s1) * 0.8 + smoothstep(0.75, 1.0, s2) * 0.6;
	// столб тает к верху и мягко входит в пол
	float fade_v = pow(clamp(1.0 - v, 0.0, 1.0), 1.4) * smoothstep(0.0, 0.06, v);
	float core = fres * 1.3 + streak * (0.25 + fres);
	vec3 c = mix(tint.rgb * 1.2, vec3(1.0, 0.97, 0.92), clamp(streak * 0.6 + fres * 0.25, 0.0, 1.0));
	ALBEDO = c * core * fade_v * power * 2.0;
}
"

const RING_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.3, 1.0);
uniform float t = 0.0;
uniform float power = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float edge = t;
	float ring = exp(-pow((r - edge) * 9.0, 2.0)) * (1.0 - t);
	float glow = exp(-r * 3.0) * (1.0 - t) * 0.6;
	float ang = atan(p.y, p.x);
	float ticks = 0.6 + 0.4 * step(0.5, fract(ang * 6.0 / 3.14159 + t * 2.0));
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.35) * (ring * ticks * 2.4 + glow) * power;
}
"

const GLOW_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.3, 1.0);
uniform float power = 0.0;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	ALBEDO = tint.rgb * (0.12 + f * 2.4) * power;
}
"

static var _beam_sh: Shader
static var _ring_sh: Shader
static var _glow_sh: Shader

var tint := Color(1.0, 0.7, 0.3)
var beam: MeshInstance3D
var ring: MeshInstance3D
var light: OmniLight3D
var sparks: GPUParticles3D
var motes: GPUParticles3D
var beam_mat: ShaderMaterial
var ring_mat: ShaderMaterial


static func _sh(code: String) -> Shader:
	var s := Shader.new()
	s.code = code
	return s


func _ready() -> void:
	if _beam_sh == null:
		_beam_sh = _sh(BEAM_SHADER)
		_ring_sh = _sh(RING_SHADER)
		_glow_sh = _sh(GLOW_SHADER)
	beam = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.05
	cm.bottom_radius = 1.45
	cm.height = 16.0
	cm.radial_segments = 40
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	beam.mesh = cm
	beam.position.y = 8.0
	beam_mat = ShaderMaterial.new()
	beam_mat.shader = _beam_sh
	beam_mat.set_shader_parameter("tint", tint)
	beam.material_override = beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	ring = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(11, 11)
	ring.mesh = pm
	ring.position.y = 0.15
	ring_mat = ShaderMaterial.new()
	ring_mat.shader = _ring_sh
	ring_mat.set_shader_parameter("tint", tint)
	ring_mat.set_shader_parameter("t", 1.0)
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	light = OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 0.0
	light.omni_range = 26.0
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.position.y = 2.5
	add_child(light)
	sparks = _make_sparks(70, 1.0, Vector3(0, 1, 0), 4.0, 9.0, 0.6, 1.0, true)
	motes = _make_sparks(36, 1.6, Vector3(0, 1, 0), 1.0, 2.5, 0.05, 0.1)
	(motes.process_material as ParticleProcessMaterial).radial_velocity_min = -2.2
	(motes.process_material as ParticleProcessMaterial).radial_velocity_max = -1.0


func _make_sparks(amount: int, life: float, dir: Vector3, v0: float, v1: float, s0 := 0.08, s1 := 0.16, streak := false) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.one_shot = false
	p.explosiveness = 0.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 24, 20))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	m.emission_ring_axis = Vector3.UP
	m.emission_ring_radius = 1.9
	m.emission_ring_inner_radius = 0.9
	m.emission_ring_height = 0.4
	m.direction = dir
	m.spread = 14.0
	m.initial_velocity_min = v0
	m.initial_velocity_max = v1
	m.gravity = Vector3(0, -1.5, 0)
	m.damping_min = 2.0
	m.damping_max = 4.0
	m.tangential_accel_min = 6.0
	m.tangential_accel_max = 10.0
	m.scale_min = s0
	m.scale_max = s1
	m.particle_flag_align_y = streak
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.2))
	sc.add_point(Vector2(0.15, 1.0))
	sc.add_point(Vector2(1, 0))
	var sct := CurveTexture.new()
	sct.curve = sc
	m.scale_curve = sct
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.35, Color(tint, 1))
	g.set_color(g.get_point_count() - 1, Color(tint, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.36) if streak else Vector2(1, 1)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.vertex_color_use_as_albedo = true
	qm.albedo_color = Color(1.8, 1.8, 1.8, 1.0)
	if not streak:
		qm.albedo_texture = Fx.soft_texture()
	qm.emission_enabled = false
	q.material = qm
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func set_power(v: float) -> void:
	beam_mat.set_shader_parameter("power", v)
	light.light_energy = v * 3.0


func shockwave(time := 0.7) -> void:
	var tw := create_tween()
	tw.tween_method(func(x: float): ring_mat.set_shader_parameter("t", x), 0.0, 1.0, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## Свечение героя: полупрозрачная «аура» поверх всех его мешей.
static func hero_glow(hero: Node3D, col: Color) -> ShaderMaterial:
	if _glow_sh == null:
		_glow_sh = _sh(GLOW_SHADER)
	var m := ShaderMaterial.new()
	m.shader = _glow_sh
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("power", 0.0)
	for mi in hero.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = m
	return m


static func hero_glow_off(hero: Node3D) -> void:
	for mi in hero.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = null


## Исчезнуть: заряд (столб растёт, искры по спирали) → кроха стягивается в нить → вспышка.
static func depart(hero: Hero, rig: CameraRig, hud: Hud, col: Color) -> void:
	var tree := hero.get_tree()
	var fx := TeleportFx.new()
	fx.tint = col
	hero.get_parent().add_child(fx)
	fx.global_position = hero.global_position
	hero.input_enabled = false
	hero.velocity = Vector3.ZERO
	var vis := hero.get_node("Visual") as Node3D
	var glow := hero_glow(hero, col)
	Sfx.play("tp_charge", -6.0)
	fx.sparks.emitting = true
	fx.motes.emitting = true
	var tw := fx.create_tween()
	tw.tween_method(fx.set_power, 0.0, 0.7, 0.9).set_ease(Tween.EASE_IN)
	tw.parallel().tween_method(func(x: float): glow.set_shader_parameter("power", x), 0.0, 1.3, 0.9)
	tw.parallel().tween_property(vis, "position:y", 0.9, 0.9).set_trans(Tween.TRANS_SINE)
	rig.shake(0.06, 0.9)
	await tw.finished
	# рывок: сжаться — вытянуться в нить — исчезнуть
	Sfx.play("tp_out", -3.0)
	var t2 := fx.create_tween()
	t2.tween_property(vis, "scale", Vector3(1.3, 0.7, 1.3), 0.08)
	t2.tween_property(vis, "scale", Vector3(0.12, 3.2, 0.12), 0.16).set_ease(Tween.EASE_IN)
	t2.parallel().tween_method(fx.set_power, 0.7, 1.6, 0.16)
	t2.tween_property(vis, "scale", Vector3(0.01, 5.0, 0.01), 0.06)
	await t2.finished
	vis.visible = false
	fx.shockwave(0.8)
	Fx.flash(fx, fx.global_position + Vector3(0, 2, 0), col.lightened(0.4), 4.0, 30.0, 0.5)
	rig.shake(0.22, 0.35)
	hud.flash(Color(col.lightened(0.6), 0.4), 0.45)
	fx.sparks.emitting = false
	Fx.sparks(fx, fx.global_position + Vector3(0, 2, 0), 50, 12.0, col.lightened(0.3))
	var t3 := fx.create_tween()
	t3.tween_method(fx.set_power, 1.6, 0.0, 0.7).set_ease(Tween.EASE_OUT)
	fx.motes.emitting = false
	await tree.create_timer(0.35).timeout
	hero_glow_off(hero)
	vis.position.y = 0.0
	vis.scale = Vector3(0.01, 5.0, 0.01)
	tree.create_timer(2.5).timeout.connect(fx.queue_free)


## Появиться: столб с неба, искры стекаются в центр, кроха «вырастает» из нити с пружинкой.
static func arrive(hero: Hero, rig: CameraRig, hud: Hud, col: Color) -> void:
	var tree := hero.get_tree()
	var fx := TeleportFx.new()
	fx.tint = col
	hero.get_parent().add_child(fx)
	fx.global_position = hero.global_position
	var vis := hero.get_node("Visual") as Node3D
	vis.visible = false
	vis.scale = Vector3(0.01, 5.0, 0.01)
	var glow := hero_glow(hero, col)
	glow.set_shader_parameter("power", 1.6)
	Sfx.play("tp_in", -3.0)
	fx.motes.emitting = true
	var tw := fx.create_tween()
	tw.tween_method(fx.set_power, 0.0, 1.0, 0.35).set_ease(Tween.EASE_IN)
	await tw.finished
	vis.visible = true
	fx.shockwave(0.9)
	Fx.flash(fx, fx.global_position + Vector3(0, 2, 0), col.lightened(0.4), 3.0, 30.0, 0.6)
	hud.flash(Color(col.lightened(0.6), 0.3), 0.4)
	rig.shake(0.18, 0.3)
	Fx.sparks(fx, fx.global_position + Vector3(0, 0.6, 0), 40, 9.0, col.lightened(0.3))
	var t2 := fx.create_tween()
	t2.tween_property(vis, "scale", Vector3(0.15, 2.6, 0.15), 0.1)
	t2.tween_property(vis, "scale", Vector3(1.35, 0.72, 1.35), 0.14).set_ease(Tween.EASE_OUT)
	t2.tween_property(vis, "scale", Vector3(0.92, 1.1, 0.92), 0.12)
	t2.tween_property(vis, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t2.parallel().tween_method(fx.set_power, 1.0, 0.0, 0.8)
	t2.parallel().tween_method(func(x: float): glow.set_shader_parameter("power", x), 1.6, 0.0, 0.9)
	fx.motes.emitting = false
	Fx.smoke(fx, fx.global_position + Vector3(0, 0.3, 0), 10, 0.6)
	await t2.finished
	hero_glow_off(hero)
	vis.scale = Vector3.ONE
	hero.input_enabled = true
	tree.create_timer(2.5).timeout.connect(fx.queue_free)
