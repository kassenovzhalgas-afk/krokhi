class_name MaterialLibrary
extends RefCounted
## Материалы по имени: Блендер экспортирует детали с именами материалов
## («tin», «solder», «res_body»…), а здесь им подставляются настоящие
## PBR-материалы Godot. Так модели и внешний вид настраиваются раздельно.

static var _cache: Dictionary = {}
static var _noise_cache: Dictionary = {}

const BAND_COLORS := {
	"black": Color(0.02, 0.02, 0.022), "brown": Color(0.30, 0.13, 0.05), "red": Color(0.70, 0.06, 0.04),
	"orange": Color(0.90, 0.36, 0.04), "yellow": Color(0.92, 0.72, 0.06), "green": Color(0.06, 0.40, 0.12),
	"blue": Color(0.04, 0.14, 0.65), "violet": Color(0.36, 0.10, 0.56), "gray": Color(0.36, 0.36, 0.38),
	"white": Color(0.88, 0.88, 0.85), "gold": Color(0.86, 0.66, 0.26), "silver": Color(0.78, 0.79, 0.81),
}


static func get_material(key: String) -> Material:
	if _cache.has(key):
		return _cache[key]
	var m := _make(key)
	_cache[key] = m
	return m


## Пройти по всем мешам и подставить материалы по именам.
static func apply(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			var m := get_material(src.resource_name)
			if m:
				mi.set_surface_override_material(i, m)


static func noise_normal(scale: float, strength: float, seed := 1) -> NoiseTexture2D:
	var key := "n_%s_%s_%s" % [scale, strength, seed]
	if _noise_cache.has(key):
		return _noise_cache[key]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = scale
	n.seed = seed
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = strength
	t.noise = n
	_noise_cache[key] = t
	return t


## Ворс ковра: «ячейки» Вороного — круглые бугорки-петельки.
static func _cell_normal(freq: float, strength: float, seed := 1) -> NoiseTexture2D:
	var key := "c_%s_%s_%s" % [freq, strength, seed]
	if _noise_cache.has(key):
		return _noise_cache[key]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN_SQUARED
	n.frequency = freq
	n.seed = seed
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = strength
	t.noise = n
	_noise_cache[key] = t
	return t


## Волокна дерева: полосы разной ширины и яркости (растягиваются вдоль доски в шейдере).
static func _grain_gray() -> NoiseTexture2D:
	if _noise_cache.has("grain"):
		return _noise_cache["grain"]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.seed = 31
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n.fractal_octaves = 4
	n.fractal_gain = 0.55
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.noise = n
	var g := Gradient.new()
	g.set_color(0, Color(0.62, 0.62, 0.62))
	g.set_color(1, Color(1.0, 1.0, 1.0))
	g.add_point(0.55, Color(0.9, 0.9, 0.9))
	t.color_ramp = g
	_noise_cache["grain"] = t
	return t


static func noise_gray(scale: float, seed := 3, low := 0.0, high := 1.0) -> NoiseTexture2D:
	var key := "g_%s_%s_%s_%s" % [scale, seed, low, high]
	if _noise_cache.has(key):
		return _noise_cache[key]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = scale
	n.seed = seed
	n.fractal_octaves = 5
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.noise = n
	var g := Gradient.new()
	g.set_color(0, Color(low, low, low))
	g.set_color(1, Color(high, high, high))
	t.color_ramp = g
	_noise_cache[key] = t
	return t


static func _std(color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = 0.5
	return m


## Мелкая неровность в мировых координатах — UV не нужны.
static func _micro(m: StandardMaterial3D, scale: float, strength: float, rough_var := 0.0) -> StandardMaterial3D:
	m.normal_enabled = true
	m.normal_texture = noise_normal(0.02, strength, int(scale * 10.0))
	m.normal_scale = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.uv1_triplanar_sharpness = 4.0
	if rough_var > 0.0:
		m.roughness_texture = noise_gray(0.015, 5, 1.0 - rough_var, 1.0)
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return m


static func _metal(color: Color, rough: float, micro_scale := 0.6, strength := 2.0) -> StandardMaterial3D:
	# чуть меньше 1.0: в тёмной комнате чистый металл выглядит чёрным
	var m := _std(color, rough, 0.86)
	return _micro(m, micro_scale, strength, 0.35)


static func _make(key: String) -> Material:
	if key.begins_with("pr_"):
		return PlayroomMaterials.make(key)
	if key.begins_with("band_"):
		var c: Color = BAND_COLORS.get(key.substr(5), Color.MAGENTA)
		var b := _std(c, 0.32, 1.0 if key in ["band_gold", "band_silver"] else 0.0)
		b.clearcoat_enabled = true
		b.clearcoat = 0.5
		b.clearcoat_roughness = 0.2
		return b
	match key:
		"pg":
			# палитра-сетка: цвет и «запечённая» светотень из градиентных полос (art/palette.py)
			var pg := StandardMaterial3D.new()
			pg.albedo_texture = _tex("res://assets/textures/palette.png")
			pg.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
			pg.roughness = 0.58
			pg.metallic_specular = 0.34
			pg.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			pg.rim_enabled = true
			pg.rim = 0.2
			pg.rim_tint = 0.55
			return pg
		"pg_fab":
			# ткань (ковёр, одеяло, подушки, шторы, плюш): ворс-бугорки + мелкие волокна, мягкий «sheen»
			var fab := _shader("res://shaders/pg_detail.gdshader", {
				"top_scale": Vector2(0.2, 0.2), "side_scale": Vector2(0.2, 0.2), "micro_scale": 2.7,
				"normal_strength": 0.75, "micro_strength": 0.9, "gray_amount": 0.3, "rough": 0.96,
				"rough_var": 0.04, "spec": 0.08, "rim_amount": 0.0, "rim_tint_amount": 0.85, "sheen": 0.6})
			fab.set_shader_parameter("palette", _tex("res://assets/textures/palette.png"))
			fab.set_shader_parameter("nmap", noise_normal(0.07, 5.0, 11))
			fab.set_shader_parameter("nmap2", noise_normal(0.2, 7.0, 12))
			fab.set_shader_parameter("gmap", noise_gray(0.006, 13, 0.55, 1.0))
			return fab
		"pg_wood":
			# дерево (пол, мебель, рельсы): длинные волокна вдоль X (сверху) и вдоль Y (на боках)
			var wd := _shader("res://shaders/pg_detail.gdshader", {
				"top_scale": Vector2(0.006, 0.12), "side_scale": Vector2(0.12, 0.006), "micro_scale": 3.0,
				"normal_strength": 0.5, "micro_strength": 0.25, "gray_amount": 0.42, "rough": 0.5,
				"rough_var": 0.3, "spec": 0.42, "rim_amount": 0.0, "rim_tint_amount": 0.6, "sheen": 0.0})
			wd.set_shader_parameter("palette", _tex("res://assets/textures/palette.png"))
			wd.set_shader_parameter("nmap", noise_normal(0.035, 2.5, 21))
			wd.set_shader_parameter("nmap2", noise_normal(0.05, 1.5, 22))
			wd.set_shader_parameter("gmap", _grain_gray())
			return wd
		"pg_hero":
			# та же палитра, но у героя сильнее каёмка и мягче блик — силуэт читается на любом фоне
			var ph := StandardMaterial3D.new()
			ph.albedo_texture = _tex("res://assets/textures/palette.png")
			ph.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
			ph.roughness = 0.5
			ph.metallic_specular = 0.4
			ph.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			ph.rim_enabled = true
			ph.rim = 0.45
			ph.rim_tint = 0.4
			return ph
		"pcb_mask":
			var s := ShaderMaterial.new()
			s.shader = load("res://shaders/pcb_mask.gdshader")
			# игрушечная плата: сочный зелёный лак, почти без пыли и ткани
			s.set_shader_parameter("mask_color", Color(0.10, 0.42, 0.27))
			s.set_shader_parameter("weave_color", Color(0.13, 0.50, 0.32))
			s.set_shader_parameter("weave_amount", 0.08)
			s.set_shader_parameter("dust_amount", 0.04)
			s.set_shader_parameter("clearcoat_amount", 0.35)
			s.set_shader_parameter("roughness_base", 0.42)
			return s
		"pcb_trace", "trace_vbat", "trace_led":
			var s := ShaderMaterial.new()
			s.shader = load("res://shaders/pcb_mask.gdshader")
			s.set_shader_parameter("is_trace", true)
			s.set_shader_parameter("mask_color", Color(0.50, 0.80, 0.46))
			s.set_shader_parameter("weave_color", Color(0.62, 0.88, 0.55))
			s.set_shader_parameter("roughness_base", 0.4)
			s.set_shader_parameter("dust_amount", 0.0)
			return s
		"pcb_edge":
			var m := _std(Color(0.62, 0.58, 0.36), 0.55)
			return _micro(m, 1.5, 3.0, 0.3)
		"tin":
			return _metal(Color(0.84, 0.84, 0.86), 0.27, 0.9, 1.1)
		"solder":
			return _std(Color(0.86, 0.88, 0.97), 0.22, 0.55)
		"lead":
			return _metal(Color(0.80, 0.80, 0.82), 0.2, 1.4, 1.2)
		"hole":
			return _std(Color(0.012, 0.012, 0.012), 0.7)
		"silk":
			return _micro(_std(Color(0.90, 0.90, 0.86), 0.78), 1.6, 1.5, 0.2)
		"carbon":
			return _micro(_std(Color(0.035, 0.035, 0.035), 0.88), 1.8, 4.0)
		"res_body":
			var r := _micro(_std(Color(0.84, 0.70, 0.50), 0.38), 1.1, 1.2, 0.25)
			r.clearcoat_enabled = true
			r.clearcoat = 0.6
			r.clearcoat_roughness = 0.18
			return r
		"res_burnt":
			var bm := _micro(_std(Color(0.03, 0.026, 0.024), 0.95), 1.4, 6.0)
			bm.emission_enabled = true
			bm.emission = Color(1.0, 0.32, 0.06)
			bm.emission_energy_multiplier = 1.6
			bm.emission_texture = _cracks()
			bm.emission_on_uv2 = false
			return bm
		"epoxy_black":
			return _micro(_std(Color(0.032, 0.032, 0.036), 0.5), 1.2, 1.8, 0.25)
		"cap_sleeve":
			var c := _std(Color(0.05, 0.10, 0.30), 0.26)
			var tex := _tex("res://assets/textures/cap_sleeve.png")
			if tex:
				c.albedo_color = Color.WHITE
				c.albedo_texture = tex
			c.clearcoat_enabled = true
			c.clearcoat = 0.7
			c.clearcoat_roughness = 0.12
			return c
		"cap_top":
			return _metal(Color(0.84, 0.85, 0.87), 0.3, 1.0, 1.0)
		"cap_rubber":
			return _std(Color(0.03, 0.03, 0.03), 0.85)
		"ceramic_orange":
			var co := _micro(_std(Color(0.78, 0.36, 0.09), 0.3), 0.8, 1.0)
			co.clearcoat_enabled = true
			co.clearcoat = 0.5
			return co
		"resonator":
			return _micro(_std(Color(0.88, 0.58, 0.14), 0.42), 0.9, 1.5, 0.2)
		"led_epoxy":
			var e := _std(Color(0.80, 0.84, 1.0, 0.16), 0.03)
			e.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			e.refraction_enabled = not OS.has_feature("web")
			e.refraction_scale = 0.06
			e.metallic_specular = 0.9
			e.rim_enabled = true
			e.rim = 0.3
			e.rim_tint = 0.6
			return e
		"led_frame":
			return _metal(Color(0.86, 0.86, 0.88), 0.14)
		"led_die":
			var d := _std(Color(0.10, 0.04, 0.08), 0.3)
			d.emission_enabled = true
			d.emission = Color(0.9, 0.1, 0.35)
			d.emission_energy_multiplier = 0.0
			return d
		"gold_wire":
			return _std(Color(1.0, 0.78, 0.34), 0.2, 1.0)
		"steel":
			return _metal(Color(0.63, 0.64, 0.67), 0.3, 0.8, 1.6)
		"nickel":
			return _metal(Color(0.76, 0.75, 0.72), 0.2, 0.7, 1.2)
		"copper":
			return _metal(Color(0.96, 0.62, 0.47), 0.24)
		"pvc_red":
			# провод-верёвка (wire_rope.gd): гладкий мультяшный красный
			var pr := _rim(_std(Color(0.82, 0.13, 0.13), 0.42), 0.3, 0.5)
			pr.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			return pr
		"pvc_black":
			return _micro(_std(Color(0.025, 0.025, 0.028), 0.33), 0.8, 0.8)
		"battery_wrap":
			var bw := _std(Color(0.06, 0.12, 0.42), 0.28)
			var bt := _tex("res://assets/textures/battery_wrap.png")
			if bt:
				bw.albedo_color = Color.WHITE
				bw.albedo_texture = bt
			bw.clearcoat_enabled = true
			bw.clearcoat = 0.8
			bw.clearcoat_roughness = 0.1
			return bw
		"rubber_red":
			var rr := _micro(_std(Color(0.80, 0.08, 0.05), 0.5), 0.8, 1.2)
			rr.subsurf_scatter_enabled = true
			rr.subsurf_scatter_strength = 0.5
			rr.backlight_enabled = true
			rr.backlight = Color(0.6, 0.05, 0.03)
			return rr
		"case_plastic":
			return _micro(_std(Color(0.034, 0.034, 0.038), 0.6), 0.7, 2.5, 0.2)
		"ir_window":
			# ИК-окно светится тёплым «закатом» — самый яркий фон цеха (как арка на референсе)
			var w := _std(Color(0.9, 0.35, 0.12, 0.8), 0.05)
			w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			w.metallic_specular = 0.8
			w.emission_enabled = true
			w.emission = Color(1.0, 0.48, 0.2)
			w.emission_energy_multiplier = 2.2
			return w
		"plastic_clear":
			var p := _std(Color(0.92, 0.96, 1.0, 0.14), 0.06)
			p.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			p.refraction_enabled = not OS.has_feature("web")
			p.refraction_scale = 0.03
			p.metallic_specular = 0.8
			p.cull_mode = BaseMaterial3D.CULL_DISABLED
			return p
		"color_card":
			var card := _std(Color(0.95, 0.94, 0.9), 0.85)
			var ct := _tex("res://assets/textures/color_card.png")
			if ct:
				card.albedo_texture = ct
			return card
		"hair":
			return _std(Color(0.05, 0.03, 0.018), 0.42)
		"print_white":
			return _std(Color(0.9, 0.9, 0.88), 0.6)
	if key.begins_with("hero_") or key == "iron_tip":
		return _hero(key)
	var wm := _world(key)
	if wm:
		return wm
	return _room(key)


## Светящийся материал: неон, лампочки, светодиоды.
static func _glow(c: Color, energy: float, unshaded := false) -> StandardMaterial3D:
	var m := _std(c, 0.4)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func _shader(path: String, params := {}) -> ShaderMaterial:
	var s := ShaderMaterial.new()
	s.shader = load(path)
	for k in params:
		s.set_shader_parameter(k, params[k])
	return s


## «Цех крох» вокруг платы (art/build_world.py): неон, лампы, экраны-рожицы, колбы, «зебра».
static func _world(key: String) -> Material:
	match key:
		"neon_orange":
			return _glow(Color(1.0, 0.40, 0.08), 7.0, true)
		"neon_cyan":
			return _glow(Color(0.22, 0.85, 1.0), 6.0, true)
		"neon_pink":
			return _glow(Color(1.0, 0.25, 0.55), 6.0, true)
		"lamp_bulb":
			return _glow(Color(1.0, 0.80, 0.52), 10.0, true)
		"leak_warm":
			return _glow(Color(1.0, 0.62, 0.30), 6.0, true)
		"door_glow":
			return _glow(Color(1.0, 0.52, 0.20), 3.2, true)
		"window_sun":
			return _glow(Color(1.0, 0.55, 0.25), 2.5, true)
		"led_red":
			return _glow(Color(1.0, 0.10, 0.06), 6.0, true)
		"led_green":
			return _glow(Color(0.25, 1.0, 0.40), 5.0, true)
		"bolt_glow":
			return _glow(Color(0.35, 0.88, 1.0), 8.0, true)
		"glass_tube":
			var g := _std(Color(0.72, 0.90, 1.0, 0.16), 0.03)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.metallic_specular = 0.9
			g.rim_enabled = true
			g.rim = 0.7
			g.rim_tint = 0.2
			g.emission_enabled = true
			g.emission = Color(0.25, 0.65, 1.0)
			g.emission_energy_multiplier = 0.35
			return g
		"screen_face":
			return _shader("res://shaders/screen_face.gdshader", {"size": Vector2(7.44, 6.0)})
		"screen_ir":
			return _shader("res://shaders/screen_face.gdshader", {"size": Vector2(5.58, 4.5),
				"color": Color(1.0, 0.55, 0.28), "bg": Color(0.12, 0.04, 0.03), "face": 12})
		"chevron":
			return _shader("res://shaders/chevron.gdshader")
		"chevron_rev":
			return _shader("res://shaders/chevron.gdshader", {"reverse": true})
		"hazard":
			return _shader("res://shaders/hazard.gdshader")
	return null


## Ткань/резина героя: неровность в координатах самой модели (не «плывёт» при беге).
static func _local_micro(m: StandardMaterial3D, scale: float, strength: float, seed := 7) -> StandardMaterial3D:
	m.normal_enabled = true
	m.normal_texture = noise_normal(0.05, strength, seed)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE * scale
	m.uv1_triplanar_sharpness = 3.0
	return m


static func _rim(m: StandardMaterial3D, amount: float, tint := 0.5) -> StandardMaterial3D:
	m.rim_enabled = true
	m.rim = amount
	m.rim_tint = tint
	return m


## Материалы Искры: мультяшные цвета, но «дорогой» свет — подповерхностное
## рассеивание кожи, каёмка для силуэта в темноте, влажные глаза, искры-кончики волос.
static func _hero(key: String) -> Material:
	match key:
		"hero_skin":
			var s := _rim(_std(Color(0.98, 0.72, 0.58), 0.5), 0.3, 0.7)
			s.subsurf_scatter_enabled = true
			s.subsurf_scatter_strength = 0.5
			s.subsurf_scatter_skin_mode = true
			return s
		"hero_hair":
			var h := _rim(_std(Color(1.0, 0.40, 0.06), 0.34), 0.45, 0.35)
			h.clearcoat_enabled = true
			h.clearcoat = 0.4
			h.clearcoat_roughness = 0.25
			h.emission_enabled = true
			h.emission = Color(1.0, 0.32, 0.04)
			h.emission_energy_multiplier = 0.1
			return h
		"hero_hair_tip":
			var ht := _std(Color(1.0, 0.84, 0.32), 0.3)
			ht.emission_enabled = true
			ht.emission = Color(1.0, 0.7, 0.18)
			ht.emission_energy_multiplier = 1.5
			return ht
		"hero_overalls":
			return _local_micro(_rim(_std(Color(0.13, 0.27, 0.64), 0.84), 0.25), 7.0, 3.0)
		"hero_overalls_light":
			return _local_micro(_rim(_std(Color(0.26, 0.44, 0.8), 0.84), 0.25), 7.0, 3.0)
		"hero_shirt":
			return _local_micro(_rim(_std(Color(0.92, 0.25, 0.1), 0.85), 0.3), 8.0, 2.5, 9)
		"hero_glove":
			var g := _rim(_std(Color(1.0, 0.74, 0.06), 0.3), 0.2)
			g.clearcoat_enabled = true
			g.clearcoat = 0.6
			g.clearcoat_roughness = 0.2
			g.subsurf_scatter_enabled = true
			g.subsurf_scatter_strength = 0.25
			return g
		"hero_boot":
			var b := _rim(_std(Color(0.06, 0.08, 0.15), 0.34), 0.3)
			b.clearcoat_enabled = true
			b.clearcoat = 0.6
			b.clearcoat_roughness = 0.15
			return b
		"hero_sole":
			return _std(Color(1.0, 0.72, 0.1), 0.6)
		"hero_eye_white":
			var e := _std(Color(0.97, 0.97, 0.96), 0.08)
			e.clearcoat_enabled = true
			e.clearcoat = 1.0
			e.clearcoat_roughness = 0.03
			e.subsurf_scatter_enabled = true
			e.subsurf_scatter_strength = 0.2
			return e
		"hero_iris":
			var ir := _std(Color(0.66, 0.34, 0.08), 0.1)
			ir.clearcoat_enabled = true
			ir.clearcoat = 1.0
			ir.clearcoat_roughness = 0.02
			ir.emission_enabled = true
			ir.emission = Color(0.7, 0.34, 0.06)
			ir.emission_energy_multiplier = 0.35
			return ir
		"hero_iris_ring":
			return _std(Color(0.11, 0.045, 0.015), 0.1)
		"hero_pupil":
			var pu := _std(Color(0.004, 0.004, 0.006), 0.05)
			pu.clearcoat_enabled = true
			pu.clearcoat = 1.0
			return pu
		"hero_eye":
			var ey := _std(Color(0.11, 0.045, 0.03), 0.12)
			ey.clearcoat_enabled = true
			ey.clearcoat = 1.0
			ey.clearcoat_roughness = 0.03
			return ey
		"hero_tongue":
			var tg := _std(Color(0.95, 0.42, 0.46), 0.35)
			tg.subsurf_scatter_enabled = true
			tg.subsurf_scatter_strength = 0.4
			return tg
		"hero_eye_hl":
			var hl := _std(Color.WHITE, 0.1)
			hl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			hl.albedo_color = Color(1.6, 1.6, 1.6)
			return hl
		"hero_brow":
			return _std(Color(0.62, 0.2, 0.05), 0.6)
		"hero_mouth":
			return _std(Color(0.34, 0.05, 0.06), 0.4)
		"hero_blush":
			var bl := _std(Color(1.0, 0.52, 0.46), 0.6)
			bl.subsurf_scatter_enabled = true
			bl.subsurf_scatter_strength = 0.4
			return bl
		"hero_freckle":
			return _std(Color(0.62, 0.3, 0.14), 0.7)
		"hero_belt", "hero_pouch":
			var c := Color(0.3, 0.16, 0.07) if key == "hero_belt" else Color(0.36, 0.2, 0.09)
			return _local_micro(_std(c, 0.55), 6.0, 2.0, 11)
		"hero_metal":
			var mt := _std(Color(0.86, 0.86, 0.88), 0.22, 0.9)
			return mt
		"hero_patch":
			var pt := _std(Color(1.0, 0.8, 0.12), 0.55)
			pt.emission_enabled = true
			pt.emission = Color(1.0, 0.75, 0.1)
			pt.emission_energy_multiplier = 0.25
			return pt
		"hero_lamp_band":
			return _local_micro(_std(Color(0.06, 0.06, 0.07), 0.75), 10.0, 2.0, 13)
		"hero_lamp_body":
			var lb := _rim(_std(Color(1.0, 0.74, 0.08), 0.3), 0.2)
			lb.clearcoat_enabled = true
			lb.clearcoat = 0.7
			lb.clearcoat_roughness = 0.12
			return lb
		"hero_lamp_lens":
			var ll := _std(Color(1.0, 1.0, 1.0), 0.05)
			ll.emission_enabled = true
			ll.emission = Color(1.0, 0.94, 0.82)
			ll.emission_energy_multiplier = 9.0
			return ll
		"hero_iron_handle":
			var ih := _std(Color(0.08, 0.32, 0.86), 0.3)
			ih.clearcoat_enabled = true
			ih.clearcoat = 0.6
			return ih
		"iron_tip":
			var it := _std(Color(0.92, 0.56, 0.32), 0.3, 0.9)
			it.emission_enabled = true
			it.emission = Color(1.0, 0.36, 0.06)
			it.emission_energy_multiplier = 0.0
			return it
	return null


## Материалы комнаты (она обычно в размытии, но даёт огоньки боке и отражения).
static func _room(key: String) -> Material:
	if key.begins_with("bulb_"):
		var colors := {"bulb_red": Color(1.0, 0.18, 0.12), "bulb_yellow": Color(1.0, 0.72, 0.22),
			"bulb_blue": Color(0.25, 0.5, 1.0), "bulb_green": Color(0.3, 1.0, 0.45),
			"bulb_pink": Color(1.0, 0.35, 0.7), "bulb_warm": Color(1.0, 0.62, 0.3)}
		var b := _std(Color(0.1, 0.1, 0.1), 0.3)
		b.emission_enabled = true
		b.emission = colors.get(key, Color.WHITE)
		b.emission_energy_multiplier = 14.0
		return b
	if key.begins_with("ornament_"):
		var oc := {"ornament_red": Color(0.7, 0.05, 0.05), "ornament_gold": Color(0.9, 0.65, 0.2),
			"ornament_blue": Color(0.1, 0.25, 0.8)}
		return _std(oc.get(key, Color.WHITE), 0.12, 1.0)
	match key:
		"tv_screen":
			var s := ShaderMaterial.new()
			s.shader = load("res://shaders/tv_screen.gdshader")
			return s
		"night_sky":
			var ns := ShaderMaterial.new()
			ns.shader = load("res://shaders/night_sky.gdshader")
			return ns
		"moon":
			var mo := _std(Color.BLACK, 1.0)
			mo.emission_enabled = true
			mo.emission = Color(1.0, 0.97, 0.9)
			mo.emission_energy_multiplier = 9.0
			return mo
		"star_gold":
			var st := _std(Color(1, 0.8, 0.3), 0.3, 1.0)
			st.emission_enabled = true
			st.emission = Color(1.0, 0.78, 0.3)
			st.emission_energy_multiplier = 10.0
			return st
		"lamp_shade":
			var ls := _std(Color(0.9, 0.7, 0.5), 0.8)
			ls.emission_enabled = true
			ls.emission = Color(1.0, 0.6, 0.28)
			ls.emission_energy_multiplier = 3.5
			ls.cull_mode = BaseMaterial3D.CULL_DISABLED
			return ls
		"wood_floor":
			return _micro(_std(Color(0.15, 0.085, 0.045), 0.45), 0.01, 2.0, 0.3)
		"wood_table":
			var wt := _std(Color(0.30, 0.17, 0.09), 0.32)
			wt.albedo_texture = noise_gray(0.004, 9, 0.75, 1.0)
			wt.uv1_triplanar = true
			wt.uv1_world_triplanar = true
			wt.uv1_scale = Vector3(0.004, 0.004, 0.0006)
			wt.clearcoat_enabled = true
			wt.clearcoat = 0.5
			return wt
		"wallpaper":
			return _std(Color(0.19, 0.16, 0.145), 0.9)
		"ceiling":
			return _std(Color(0.22, 0.22, 0.22), 0.95)
		"skirting", "window_frame":
			return _std(Color(0.78, 0.77, 0.74), 0.45)
		"cabinet":
			return _std(Color(0.045, 0.04, 0.035), 0.4)
		"tv_bezel":
			return _std(Color(0.01, 0.01, 0.012), 0.22)
		"glass":
			var g := _std(Color(0.8, 0.9, 1.0, 0.08), 0.02)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.metallic_specular = 1.0
			return g
		"roof_dark":
			return _std(Color(0.015, 0.018, 0.03), 0.9)
		"snow":
			return _std(Color(0.55, 0.6, 0.72), 0.85)
		"curtain":
			var c := _std(Color(0.22, 0.07, 0.06), 0.92)
			c.backlight_enabled = true
			c.backlight = Color(0.3, 0.08, 0.05)
			return c
		"tree_needles":
			return _micro(_std(Color(0.02, 0.11, 0.05), 0.8), 0.02, 4.0)
		"tree_trunk":
			return _std(Color(0.12, 0.07, 0.03), 0.9)
		"sofa_fabric":
			return _micro(_std(Color(0.11, 0.12, 0.17), 0.95), 0.05, 2.0)
		"blanket":
			return _micro(_std(Color(0.38, 0.12, 0.08), 0.95), 0.05, 2.5)
		"pillow":
			return _std(Color(0.68, 0.66, 0.6), 0.9)
		"kid_skin":
			var ks := _std(Color(0.82, 0.56, 0.43), 0.6)
			ks.subsurf_scatter_enabled = true
			ks.subsurf_scatter_strength = 0.4
			return ks
		"kid_hair":
			return _std(Color(0.22, 0.11, 0.05), 0.7)
		"plush":
			return _micro(_std(Color(0.45, 0.28, 0.14), 1.0), 0.05, 3.0)
		"lamp_metal":
			return _std(Color(0.75, 0.58, 0.32), 0.3, 1.0)
		"rug":
			return _micro(_std(Color(0.2, 0.15, 0.2), 1.0), 0.03, 3.0)
		"picture_frame":
			return _std(Color(0.07, 0.05, 0.04), 0.5)
		"picture":
			return _std(Color(0.18, 0.22, 0.28), 0.7)
		"rubber_keys":
			var rk := _std(Color(0.33, 0.34, 0.36), 0.55)
			rk.subsurf_scatter_enabled = true
			rk.subsurf_scatter_strength = 0.3
			return rk
		"screwdriver_handle":
			var sh := _std(Color(0.75, 0.14, 0.02, 0.85), 0.18)
			sh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sh.refraction_enabled = not OS.has_feature("web")
			return sh
		"garland_wire":
			return _std(Color(0.02, 0.05, 0.02), 0.5)
		"mug":
			return _std(Color(0.86, 0.83, 0.78), 0.25)
		"tea":
			return _std(Color(0.16, 0.06, 0.015), 0.05)
	return null


static func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return null


static func _cracks() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	n.frequency = 0.03
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.noise = n
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.06, 0.16])
	g.colors = PackedColorArray([Color(1, 1, 1), Color(0.35, 0.35, 0.35), Color(0, 0, 0)])
	t.color_ramp = g
	return t
