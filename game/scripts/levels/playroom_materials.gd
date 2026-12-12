class_name PlayroomMaterials
extends RefCounted
## Спецматериалы детской (имена «pr_…» из art/build_playroom.py): небо, луна, неон,
## гирлянды, экраны, стекло. Всё остальное в комнате — палитра-сетка «pg».

const GARLAND := {
	"pr_garland_r": Color(1.0, 0.16, 0.12), "pr_garland_y": Color(1.0, 0.72, 0.18),
	"pr_garland_g": Color(0.3, 1.0, 0.4), "pr_garland_b": Color(0.25, 0.55, 1.0),
	"pr_garland_p": Color(1.0, 0.3, 0.75),
}


static func _std(color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func _glow(c: Color, energy: float, unshaded := true) -> StandardMaterial3D:
	var m := _std(c, 0.4)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func _glass(c: Color, alpha: float, rim := 0.5) -> StandardMaterial3D:
	var g := _std(Color(c.r, c.g, c.b, alpha), 0.03)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.metallic_specular = 0.9
	g.rim_enabled = true
	g.rim = rim
	g.rim_tint = 0.3
	return g


static func _shader(path: String, params := {}) -> ShaderMaterial:
	var s := ShaderMaterial.new()
	s.shader = load(path)
	for k in params:
		s.set_shader_parameter(k, params[k])
	return s


static func make(key: String) -> Material:
	if GARLAND.has(key):
		# гирлянда на окне сломана: лампочки тёмные, пока её не починят
		var gm := _std(GARLAND[key].darkened(0.55), 0.25)
		gm.emission_enabled = true
		gm.emission = GARLAND[key]
		gm.emission_energy_multiplier = 0.0
		return gm
	match key:
		"pr_wallpaper":
			return _shader("res://shaders/pr_wallpaper.gdshader")
		"pr_sky":
			return _shader("res://shaders/pr_sky.gdshader")
		"pr_moon":
			return _glow(Color(1.0, 0.96, 0.86), 6.0)
		"pr_halo":
			return _shader("res://shaders/pr_halo.gdshader")
		"pr_city_window":
			return _glow(Color(1.0, 0.70, 0.36), 2.2)
		"pr_glow_star":
			# фосфорные звёздочки-наклейки: мягко светятся зелёным
			return _glow(Color(0.62, 1.0, 0.55), 2.4)
		"pr_door_glow":
			return _glow(Color(1.0, 0.56, 0.24), 4.0)
		"pr_neon_orange":
			return _glow(Color(1.0, 0.42, 0.08), 7.0)
		"pr_neon_pink":
			return _glow(Color(1.0, 0.25, 0.6), 6.5)
		"pr_neon_cyan":
			return _glow(Color(0.22, 0.88, 1.0), 6.0)
		"pr_neon_backplate":
			return _glass(Color(0.6, 0.5, 0.9), 0.12, 0.3)
		"pr_tv_screen":
			# экран телевизора смотрит в −Z: ширина с минусом — мультик не зеркалится
			return _shader("res://shaders/tv_screen.gdshader", {"tv_center": Vector3(-10.0, 80.8, 138.1),
				"tv_size": Vector2(-89.5, 50.3), "energy": 1.6})
		"pr_led_red":
			return _glow(Color(1.0, 0.1, 0.06), 6.0)
		"pr_led_green":
			return _glow(Color(0.25, 1.0, 0.4), 5.0)
		"pr_fairy_warm":
			return _glow(Color(1.0, 0.66, 0.32), 9.0)
		"pr_lamp_bulb":
			return _glow(Color(1.0, 0.78, 0.48), 8.0)
		"pr_camp_fire":
			return _glow(Color(1.0, 0.48, 0.12), 12.0)
		"pr_flash_lens":
			# фонарик сломан: стекло тёмное, после починки — горит
			var fl := _std(Color(0.9, 0.9, 0.8, 0.6), 0.05)
			fl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fl.emission_enabled = true
			fl.emission = Color(1.0, 0.92, 0.75)
			fl.emission_energy_multiplier = 0.0
			return fl
		"pr_proj_led", "pr_lamp_glow":
			var pl := _std(Color(0.9, 0.85, 0.7), 0.3)
			pl.emission_enabled = true
			pl.emission = Color(1.0, 0.85, 0.6)
			pl.emission_energy_multiplier = 0.0
			return pl
		"pr_proj_star":
			var ps := _std(Color(0.95, 0.85, 0.5), 0.3)
			ps.emission_enabled = true
			ps.emission = Color(1.0, 0.85, 0.45)
			ps.emission_energy_multiplier = 0.0
			return ps
		"pr_speaker_grille":
			var sg := _std(Color(0.08, 0.09, 0.14), 0.85)
			sg.uv1_triplanar = true
			sg.uv1_scale = Vector3.ONE * 2.6
			sg.normal_enabled = true
			sg.normal_texture = MaterialLibrary.noise_normal(0.3, 6.0, 41)
			return sg
		"pr_console_strip":
			var cs := _glow(Color(0.2, 0.6, 1.0), 0.0, false)
			return cs
		"pr_lcd_clock":
			var lc := _std(Color(0.05, 0.012, 0.014), 0.08)
			lc.metallic_specular = 0.8
			return lc
		"pr_hazard":
			return _shader("res://shaders/hazard.gdshader", {"period": 3.2})
		"pr_beacon_orange":
			return _glow(Color(1.0, 0.5, 0.1), 0.6, false)
		"pr_road_mat":
			return _shader("res://shaders/pr_road.gdshader")
		"pr_phone_screen":
			return _std(Color(0.02, 0.02, 0.03), 0.08)
		"pr_pc_screen":
			return _std(Color(0.02, 0.02, 0.03), 0.08)
		"pr_glass_window":
			return _glass(Color(0.55, 0.7, 1.0), 0.08, 0.6)
		"pr_glass_clear":
			return _glass(Color(0.85, 0.92, 1.0), 0.18, 0.55)
		"pr_water":
			return _glass(Color(0.5, 0.75, 1.0), 0.35, 0.3)
		"pr_juice":
			var j := _std(Color(1.0, 0.45, 0.05, 0.82), 0.1)
			j.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			j.emission_enabled = true
			j.emission = Color(1.0, 0.35, 0.05)
			j.emission_energy_multiplier = 0.2
			return j
		"pr_lava":
			return _shader("res://shaders/pr_lava.gdshader")
		"pr_ps_glow":
			return _glow(Color(1.0, 0.22, 0.12), 4.0)
	return null
