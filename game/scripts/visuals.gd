class_name Visuals
extends RefCounted
## Настройки картинки: окружение (тон, GI, туман, свечение) и «макро-объектив».
## Пресеты качества, чтобы игра шла и на слабом ноутбуке жюри.


static func make_environment(quality: int) -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.010, 0.013, 0.026)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.28, 0.34, 0.52)
	e.ambient_light_energy = 0.16
	e.reflected_light_source = Environment.REFLECTION_SOURCE_BG

	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.05

	# Контактные тени и отражённый свет — главное для «макро» реализма.
	e.ssao_enabled = quality >= Game.Quality.MEDIUM
	e.ssao_radius = 0.9
	e.ssao_intensity = 1.8
	e.ssao_power = 1.4
	e.ssao_detail = 0.6
	e.ssao_light_affect = 0.15
	e.ssil_enabled = quality >= Game.Quality.HIGH
	e.ssil_radius = 3.0
	e.ssil_intensity = 0.8
	e.ssr_enabled = quality >= Game.Quality.HIGH
	e.ssr_max_steps = 96
	e.ssr_fade_in = 0.12
	e.ssr_fade_out = 2.5
	e.ssr_depth_tolerance = 0.25

	e.sdfgi_enabled = quality >= Game.Quality.HIGH
	e.sdfgi_use_occlusion = true
	e.sdfgi_min_cell_size = 0.06
	e.sdfgi_cascades = 6
	e.sdfgi_energy = 1.0
	e.sdfgi_bounce_feedback = 0.4

	e.glow_enabled = true
	e.glow_normalized = true
	e.glow_intensity = 0.9
	e.glow_strength = 1.0
	e.glow_bloom = 0.04
	e.glow_hdr_threshold = 0.95
	e.glow_hdr_scale = 2.0
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for i in 7:
		e.set_glow_level(i, 1.0 if i in [1, 2, 3, 4, 5] else 0.0)

	e.volumetric_fog_enabled = quality >= Game.Quality.HIGH
	e.volumetric_fog_density = 0.0035
	e.volumetric_fog_albedo = Color(0.72, 0.78, 0.95)
	e.volumetric_fog_anisotropy = 0.55
	e.volumetric_fog_length = 160.0
	e.volumetric_fog_detail_spread = 1.6
	e.volumetric_fog_ambient_inject = 0.05
	e.volumetric_fog_temporal_reprojection_enabled = true

	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 1.08
	return e


static func make_camera_attributes(quality: int) -> CameraAttributesPractical:
	var a := CameraAttributesPractical.new()
	# Малая глубина резкости — как у макросъёмки: фон превращается в боке.
	a.dof_blur_far_enabled = quality >= Game.Quality.MEDIUM
	a.dof_blur_far_distance = 10.0
	a.dof_blur_far_transition = 26.0
	a.dof_blur_near_enabled = quality >= Game.Quality.HIGH
	a.dof_blur_near_distance = 2.0
	a.dof_blur_near_transition = 1.6
	a.dof_blur_amount = 0.11
	return a
