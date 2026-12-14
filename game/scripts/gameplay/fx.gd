class_name Fx
extends RefCounted
## Эффекты: дымок канифоли, искры, вспышки, «волны» ИК-сигнала. Всё процедурное.

static var _soft_tex: GradientTexture2D


static func soft_texture() -> GradientTexture2D:
	if _soft_tex:
		return _soft_tex
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	_soft_tex = GradientTexture2D.new()
	_soft_tex.gradient = g
	_soft_tex.fill = GradientTexture2D.FILL_RADIAL
	_soft_tex.fill_from = Vector2(0.5, 0.5)
	_soft_tex.fill_to = Vector2(1.0, 0.5)
	_soft_tex.width = 128
	_soft_tex.height = 128
	return _soft_tex


static func _billboard_mat(color: Color, emissive := false, energy := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft_texture()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Мягкий край читает глубину сцены. В браузере (WebGL + MSAA) глубина не копируется.
	m.proximity_fade_enabled = not Visuals.is_compat()
	m.proximity_fade_distance = 0.6
	if emissive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = color * energy
	return m


## Дымок (непрерывный, пока emitting = true).
static func smoke(parent: Node, pos: Vector3, amount := 26, strength := 1.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 2.6
	p.preprocess = 0.0
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	pm.direction = Vector3.UP
	pm.spread = 25.0
	pm.initial_velocity_min = 0.8 * strength
	pm.initial_velocity_max = 2.0 * strength
	pm.gravity = Vector3(0.15, 1.1, 0.0)
	pm.damping_min = 0.4
	pm.damping_max = 0.8
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -40.0
	pm.angular_velocity_max = 40.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.35))
	sc.add_point(Vector2(1, 1.0))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	pm.scale_min = 1.2 * strength
	pm.scale_max = 2.2 * strength
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	ramp.colors = PackedColorArray([Color(0.85, 0.85, 0.88, 0.0), Color(0.82, 0.82, 0.86, 0.32), Color(0.6, 0.6, 0.66, 0.0)])
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _billboard_mat(Color(1, 1, 1, 1))
	p.draw_pass_1 = quad
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	return p


## Искры: короткий выброс раскалённых точек.
static func sparks(parent: Node, pos: Vector3, amount := 36, speed := 9.0, color := Color(1.0, 0.6, 0.2)) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.7
	p.one_shot = true
	p.explosiveness = 0.9
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 70.0
	pm.initial_velocity_min = speed * 0.5
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -38, 0)
	pm.particle_flag_align_y = true
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 0.8, 0.5, 1), Color(1, 0.4, 0.1, 0)])
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.45)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color * 4.0
	quad.material = m
	p.draw_pass_1 = quad
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## Вспышка света (затухает сама).
static func flash(parent: Node, pos: Vector3, color: Color, energy: float, rng: float, time := 0.5) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.shadow_enabled = false
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(l.queue_free)
	return l


## Волна ИК-сигнала: светящееся кольцо летит вдоль dir, растёт и тает.
static func signal_ring(parent: Node, from: Vector3, dir: Vector3, dist: float, time: float, strength := 1.0) -> void:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 8
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1.0, 0.25, 0.55, 0.9) * Color(2.5, 2.5, 2.5, strength)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	torus.material = m
	mi.mesh = torus
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = from
	# кольцо лежит в плоскости, перпендикулярной полёту
	mi.global_basis = Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	mi.scale = Vector3.ONE * 0.6
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_position", from + dir.normalized() * dist, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(mi, "scale", Vector3.ONE * (2.5 + dist * 0.02), time)
	tw.tween_property(m, "albedo_color:a", 0.0, time).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.chain().tween_callback(mi.queue_free)


## Пылинки в воздухе цеха: медленно плывут, вспыхивают в свете ламп.
static func dust(parent: Node, center: Vector3, extents: Vector3, amount := 140) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Dust"
	p.amount = amount
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.local_coords = false
	p.visibility_aabb = AABB(-extents - Vector3.ONE * 4.0, (extents + Vector3.ONE * 4.0) * 2.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.direction = Vector3(0.2, 1.0, 0.1)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.3
	pm.gravity = Vector3(0.03, 0.04, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 9.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.07
	pm.scale_min = 0.02
	pm.scale_max = 0.045
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.85, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	var hue := Gradient.new()
	hue.offsets = PackedFloat32Array([0.0, 0.6, 0.85, 1.0])
	hue.colors = PackedColorArray([Color(1.0, 0.82, 0.55), Color(1.0, 0.7, 0.5), Color(1.0, 0.55, 0.75), Color(0.55, 0.85, 1.0)])
	var ht := GradientTexture1D.new()
	ht.gradient = hue
	pm.color_initial_ramp = ht
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var dm := _billboard_mat(Color(1, 0.85, 0.65, 0.8), true, 0.55)
	# у самой камеры пылинки тают (иначе в размытии ближнего плана — «снежки»)
	dm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	dm.distance_fade_min_distance = 3.0
	dm.distance_fade_max_distance = 9.0
	quad.material = dm
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = center
	p.emitting = true
	return p


## Маркер цели задания: голограмма-куб, кольцо на полу, искорки вверх, тёплый свет.
## pos — точка на полу, size — размер куба. Убрать: beacon_remove(b).
static func beacon(parent: Node, pos: Vector3, size: Vector3, color := Color(1.0, 0.78, 0.28)) -> Node3D:
	var root := Node3D.new()
	root.name = "Beacon"
	parent.add_child(root)
	root.global_position = pos
	var cube := MeshInstance3D.new()
	cube.name = "Holo"
	var bm := BoxMesh.new()
	bm.size = size
	cube.mesh = bm
	var hm := ShaderMaterial.new()
	hm.shader = load("res://shaders/holo.gdshader")
	hm.set_shader_parameter("color", color)
	hm.set_shader_parameter("half_size", size * 0.5)
	hm.set_shader_parameter("fade", 0.0)
	cube.material_override = hm
	cube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cube.position = Vector3(0, size.y * 0.5, 0)
	root.add_child(cube)
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var pl := PlaneMesh.new()
	var rr := Vector2(size.x, size.z).length() * 0.62 + 1.0
	pl.size = Vector2(rr, rr) * 2.0
	ring.mesh = pl
	var rm := ShaderMaterial.new()
	rm.shader = load("res://shaders/ring_glow.gdshader")
	rm.set_shader_parameter("color", color)
	rm.set_shader_parameter("fade", 0.0)
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, 0.06, 0)
	root.add_child(ring)
	var p := GPUParticles3D.new()
	p.name = "Sparkles"
	p.amount = 18
	p.lifetime = 1.8
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(size.x * 0.45, 0.2, size.z * 0.45)
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = size.y * 0.35
	pm.initial_velocity_max = size.y * 0.8
	pm.gravity = Vector3.ZERO
	pm.damping_min = 0.2
	pm.damping_max = 0.6
	pm.scale_min = 0.05
	pm.scale_max = 0.11
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _billboard_mat(color, true, 3.0)
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	var l := OmniLight3D.new()
	l.name = "Glow"
	l.light_color = color
	l.light_energy = 0.0
	l.omni_range = maxf(size.x, size.z) * 1.2 + 6.0
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	l.position = Vector3(0, size.y * 0.6, 0)
	root.add_child(l)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_method(func(v: float):
		hm.set_shader_parameter("fade", v)
		rm.set_shader_parameter("fade", v), 0.0, 1.0, 0.45)
	tw.tween_property(l, "light_energy", 1.3, 0.45)
	return root


static func beacon_remove(b: Node3D) -> void:
	if b == null or not is_instance_valid(b):
		return
	var hm := (b.get_node("Holo") as MeshInstance3D).material_override as ShaderMaterial
	var rm := (b.get_node("Ring") as MeshInstance3D).material_override as ShaderMaterial
	(b.get_node("Sparkles") as GPUParticles3D).emitting = false
	var tw := b.create_tween().set_parallel(true)
	tw.tween_method(func(v: float):
		hm.set_shader_parameter("fade", v)
		rm.set_shader_parameter("fade", v), 1.0, 0.0, 0.3)
	tw.tween_property(b.get_node("Glow"), "light_energy", 0.0, 0.3)
	tw.chain().tween_callback(b.queue_free)
