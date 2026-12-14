class_name Visuals
extends RefCounted
## Картинка «игрушечного мира внутри пульта»: тёплый закатный ключевой свет,
## фиолетовые тени и дымка, сочное свечение, малая глубина резкости (миниатюра).
## Пресеты качества, чтобы игра шла и на слабом ноутбуке жюри.

## Цвета мира — одни на всю игру.
const AMBIENT := Color(0.50, 0.40, 0.80)
const HAZE := Color(0.46, 0.34, 0.70)
const BG := Color(0.07, 0.05, 0.13)


## Compatibility: браузер (WebGL 2) и OpenGL. SSAO, SSIL, SSR, SDFGI, объёмного тумана,
## TAA и глубины резкости там нет, а часть настроек теней работает иначе.
static func is_compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## Замеры 14.12 на кадре детской (Forward+ против Compatibility, линейный цвет):
## маска заслонителей (shadow_caster_mask) и каскады PSSM в Compatibility не затеняют,
## а пересвечивают свет в 2–3 раза. Здесь тень направленного света — один каскад
## и все слои. Потолок односторонний и сверху тени не даёт, поэтому маска не нужна.
static func adapt_light(l: Light3D) -> void:
	if not is_instance_valid(l) or not l.shadow_enabled:
		return
	if l is DirectionalLight3D:
		var d := l as DirectionalLight3D
		d.shadow_caster_mask = 0xFFFFFFFF
		d.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	# Мягкие тени (PCSS, каскады) в Forward+ пропускают часть света в тень, а Compatibility
	# рисует жёсткую тень. Свет с меткой compat_shadow_opacity получает полупрозрачную
	# тень — подобрано по средней яркости кадра против Forward+.
	if l.has_meta("compat_shadow_opacity"):
		l.shadow_opacity = float(l.get_meta("compat_shadow_opacity"))


static func make_environment(quality: int) -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = BG
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = AMBIENT
	e.ambient_light_energy = 0.4
	e.reflected_light_source = Environment.REFLECTION_SOURCE_BG

	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.08

	# Контактные тени — «игрушки» стоят на плате, а не висят.
	e.ssao_enabled = not is_compat() and quality >= Game.Quality.MEDIUM
	e.ssao_radius = 1.4
	e.ssao_intensity = 2.4
	e.ssao_power = 1.5
	e.ssao_detail = 0.5
	e.ssao_light_affect = 0.25
	var rd := not is_compat()   ## эффекты только Forward+: в браузере их нет
	e.ssil_enabled = rd and quality >= Game.Quality.HIGH
	e.ssil_radius = 4.0
	e.ssil_intensity = 1.0
	e.ssr_enabled = rd and quality >= Game.Quality.HIGH
	e.ssr_max_steps = 64
	e.ssr_fade_in = 0.12
	e.ssr_fade_out = 2.5
	e.ssr_depth_tolerance = 0.25

	e.sdfgi_enabled = rd and quality >= Game.Quality.HIGH
	e.sdfgi_use_occlusion = true
	e.sdfgi_min_cell_size = 0.08
	e.sdfgi_cascades = 5
	e.sdfgi_energy = 0.9
	e.sdfgi_bounce_feedback = 0.45

	# Свечение: широкий мягкий ореол вокруг всего, что светится.
	e.glow_enabled = true
	e.glow_normalized = true
	e.glow_intensity = 1.2
	e.glow_strength = 1.05
	e.glow_bloom = 0.08
	e.glow_hdr_threshold = 0.85
	e.glow_hdr_scale = 2.2
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for i in 7:
		e.set_glow_level(i, [0.0, 0.6, 1.0, 1.0, 1.0, 0.8, 0.5][i])

	# Воздушная перспектива: даль уходит в фиолетовую дымку.
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	e.fog_light_color = HAZE
	e.fog_light_energy = 0.4
	e.fog_density = 0.0016
	e.fog_aerial_perspective = 0.25
	e.fog_sun_scatter = 0.08
	e.fog_sky_affect = 0.0

	# Объёмный туман — лучи от ламп и тёплого света из окна.
	e.volumetric_fog_enabled = rd and quality >= Game.Quality.HIGH
	e.volumetric_fog_density = 0.0012
	e.volumetric_fog_albedo = Color(0.85, 0.75, 1.0)
	e.volumetric_fog_emission = HAZE * 0.0
	e.volumetric_fog_anisotropy = 0.45
	e.volumetric_fog_length = 140.0
	e.volumetric_fog_detail_spread = 1.6
	e.volumetric_fog_ambient_inject = 0.05
	e.volumetric_fog_temporal_reprojection_enabled = true

	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 1.22
	return e


static func make_camera_attributes(quality: int) -> CameraAttributesPractical:
	var a := CameraAttributesPractical.new()
	# Миниатюра: ближний передний план и даль мягко размыты.
	a.dof_blur_far_enabled = not is_compat() and quality >= Game.Quality.MEDIUM
	a.dof_blur_far_distance = 16.0
	a.dof_blur_far_transition = 40.0
	a.dof_blur_near_enabled = not is_compat() and quality >= Game.Quality.HIGH
	a.dof_blur_near_distance = 3.2
	a.dof_blur_near_transition = 2.4
	a.dof_blur_amount = 0.085
	return a


## Детская (1 = 1 см): ночь, луна в окно с объёмным лучом, тёплые огоньки,
## глубина резкости мягче — комнату должно быть видно целиком.
static func tune_room(e: Environment, a: CameraAttributesPractical, quality: int) -> void:
	e.background_color = Color(0.02, 0.02, 0.06)
	e.ambient_light_color = Color(0.42, 0.30, 0.66)
	e.ambient_light_energy = 0.34
	e.tonemap_exposure = 1.12
	e.ssao_radius = 3.2
	e.ssao_intensity = 2.2
	e.ssil_radius = 14.0
	e.ssr_fade_out = 4.0
	e.ssr_depth_tolerance = 1.0
	e.sdfgi_min_cell_size = 0.5
	e.sdfgi_cascades = 4
	e.sdfgi_energy = 0.8
	e.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_100_PERCENT
	e.fog_light_color = Color(0.24, 0.15, 0.36)
	e.fog_light_energy = 0.45
	e.fog_density = 0.00045
	e.fog_aerial_perspective = 0.0
	e.fog_sun_scatter = 0.15
	e.volumetric_fog_density = 0.0006
	e.volumetric_fog_albedo = Color(0.9, 0.86, 1.0)
	e.volumetric_fog_anisotropy = 0.6
	e.volumetric_fog_length = 460.0
	e.volumetric_fog_detail_spread = 2.2
	e.volumetric_fog_ambient_inject = 0.0
	e.glow_hdr_threshold = 0.9
	e.adjustment_saturation = 1.18
	a.dof_blur_far_distance = 95.0
	a.dof_blur_far_transition = 260.0
	a.dof_blur_near_distance = 2.4
	a.dof_blur_near_transition = 1.8
	a.dof_blur_amount = 0.06
