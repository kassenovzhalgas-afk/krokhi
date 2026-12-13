extends Node3D
## Рендер клипов для презентации: Глюк (его голограмма, свечение как в игре)
## на чёрном фоне и крохи на прозрачном. Кадры PNG по сегментам; склейку,
## зацикливание и видео делает ffmpeg (tools/deck_encode.sh).
##
## engine/Godot_v4.8-stable_win64_console.exe --path game res://tools/deck_render.tscn
##     --fixed-fps 30 --resolution 360x240 -- --job=g1 --out=C:/путь/к/кадрам
##
## Задания: g1 появление+петля с разворотом, g2 телепорт-уход, g3 телепорт-приход+
## «вся техника моя»+петля, g4 указывает пальцем, h_<Id> кроха прыгает+петля,
## r_<Id> бег сбоку (спрайт).

const FPS := 30.0
const PRE := 12 # кадров перед петлёй — для бесшовной склейки

var vp: SubViewport
var cam: Camera3D
var out_dir := ""
var events: Array = []
var segs: Array = [] # [имя, первый кадр, кадров]
var update: Callable = func(_t: float) -> void: pass
var glitch: GlitchVillain
var fx: TeleportFx
var glow: ShaderMaterial
var transparent := false


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out_dir = args.get("out", OS.get_user_data_dir() + "/deck")
	AudioServer.set_bus_mute(0, true)
	var job: String = args.get("job", "g1")
	print("deck_render: ", job, " -> ", out_dir)
	if job.begins_with("g"):
		await _glitch_job(job)
	elif job.begins_with("h_"):
		await _hero_job(job.trim_prefix("h_"), false)
	elif job.begins_with("r_"):
		await _hero_job(job.trim_prefix("r_"), true)
	get_tree().quit()


# ------------------------------------------------------------------ общее

func _make_vp(size: Vector2i, env: Environment) -> void:
	vp = SubViewport.new()
	vp.size = size
	vp.transparent_bg = transparent
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true


func at(t: float, f: Callable) -> void:
	events.append([t, f])


func seg(name_: String, t0: float, t1: float) -> void:
	segs.append([name_, int(round(t0 * FPS)), int(round((t1 - t0) * FPS))])


func _run(total: float) -> void:
	events.sort_custom(func(a, b): return a[0] < b[0])
	for s in segs:
		DirAccess.make_dir_recursive_absolute("%s/%s" % [out_dir, s[0]])
	# прогрев шейдеров
	for i in 8:
		await RenderingServer.frame_post_draw
	var n := int(round(total * FPS))
	for f in n:
		var t := f / FPS
		while events.size() > 0 and events[0][0] <= t + 0.0001:
			(events.pop_front()[1] as Callable).call()
		update.call(t)
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		if not transparent:
			img.convert(Image.FORMAT_RGB8)
		for s in segs:
			var k: int = f - int(s[1])
			if k >= 0 and k < int(s[2]):
				img.save_png("%s/%s/%04d.png" % [out_dir, s[0], k])
	print("deck_render: готово, кадров ", n)


func _tw() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_IDLE)


# ------------------------------------------------------------------ Глюк

func _glitch_env() -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color.BLACK
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.30, 0.66)
	e.ambient_light_energy = 0.3
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.12
	e.glow_enabled = true
	e.glow_normalized = true
	e.glow_intensity = 1.0
	e.glow_strength = 1.0
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 0.9
	e.glow_hdr_scale = 2.2
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for i in 7:
		e.set_glow_level(i, [0.0, 0.6, 1.0, 1.0, 0.9, 0.6, 0.3][i])
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 1.18
	return e


func _glitch_job(job: String) -> void:
	_make_vp(Vector2i(1080, 1200), _glitch_env())
	cam.fov = 30.0
	cam.position = Vector3(0, 7.4, 42.0)
	cam.look_at(Vector3(0, 9.6, 0))
	glitch = GlitchVillain.new()
	vp.add_child(glitch)
	match job:
		"g1":
			# Появление: глаз открывается, оглядывается, злится, смеётся. Потом петля
			# 9,6 с (три цикла Idle): стоит, разворачивается на 360°, стоит.
			at(0.1, func(): glitch.appear(0.9))
			at(1.05, func(): glitch.open_eyes(0.35))
			at(4.0, func(): glitch.laugh(1.6); glitch.burst(0.6))
			var a := 6.4
			var loop := 9.6
			update = func(t: float) -> void:
				var k := clampf((t - a - 3.2) / 3.2, 0.0, 1.0)
				glitch.rotation.y = TAU * (k * k * k * (k * (k * 6.0 - 15.0) + 10.0))
			seg("g_intro", 0.0, a)
			seg("g_loop", a, a + loop)
			seg("g_loop_pre", a - PRE / FPS, a)
			await _run(a + loop)
		"g2":
			# Телепорт-уход: смешок, заряд столба, «нить», вспышка.
			at(0.0, func(): glitch.show_now())
			at(0.1, func(): glitch.laugh(1.6))
			at(0.5, _tp_charge)
			at(1.45, _tp_stretch)
			at(1.75, _tp_gone)
			seg("g_tp_out", 0.0, 3.0)
			await _run(3.0)
		"g3":
			# Телепорт-приход, «вся техника — моя!», петля 6,4 с.
			at(0.0, _tp_arrive_start)
			at(0.35, _tp_arrive_pop)
			at(1.5, func(): glitch.raise_arms(0.5))
			at(3.6, func(): glitch.arms_down(0.6); glitch.burst(0.5))
			var a := 4.8
			seg("g_tp_in", 0.0, a)
			seg("g_loop2", a, a + 6.4)
			seg("g_loop2_pre", a - PRE / FPS, a)
			await _run(a + 6.4)
		"g4":
			# Показывает пальцем в зал и посмеивается.
			at(0.0, func(): glitch.show_now())
			at(0.4, func(): glitch.point_at(Vector3(-30.0, 9.0, 14.0), 0.75))
			at(1.3, func(): glitch.laugh(1.4))
			at(3.3, func(): glitch.arms_down(0.6))
			seg("g_point", 0.0, 4.4)
			await _run(4.4)


func _new_fx() -> TeleportFx:
	var f := TeleportFx.new()
	f.tint = Color(0.55, 0.45, 1.0)
	vp.add_child(f)
	# Глюк в 6 раз выше крохи: масштабируем весь эффект, столб делаем пониже.
	f.scale = Vector3.ONE * 4.2
	var cm := f.beam.mesh as CylinderMesh
	cm.height = 7.0
	f.beam.position.y = 3.5
	f.position = Vector3(0, 0.2, 0)
	return f


func _tp_charge() -> void:
	fx = _new_fx()
	fx.sparks.emitting = true
	fx.motes.emitting = true
	glow = TeleportFx.hero_glow(glitch, fx.tint)
	glitch.burst(0.7)
	var tw := _tw()
	tw.tween_method(fx.set_power, 0.0, 0.7, 0.9).set_ease(Tween.EASE_IN)
	tw.parallel().tween_method(func(x: float): glow.set_shader_parameter("power", x), 0.0, 1.3, 0.9)
	tw.parallel().tween_property(glitch, "position:y", 1.6, 0.9).set_trans(Tween.TRANS_SINE)


func _tp_stretch() -> void:
	glitch.burst(1.0)
	var tw := _tw()
	tw.tween_property(glitch, "scale", Vector3(1.25, 0.8, 1.25), 0.08)
	tw.tween_property(glitch, "scale", Vector3(0.14, 1.9, 0.14), 0.16).set_ease(Tween.EASE_IN)
	tw.parallel().tween_method(fx.set_power, 0.7, 1.6, 0.16)
	tw.tween_property(glitch, "scale", Vector3(0.01, 2.6, 0.01), 0.06)


func _tp_gone() -> void:
	glitch.visible = false
	fx.shockwave(0.8)
	Fx.flash(fx, fx.global_position + Vector3(0, 9, 0), Color(0.75, 0.7, 1.0), 4.0, 120.0, 0.5)
	Fx.sparks(fx, fx.global_position + Vector3(0, 9, 0), 60, 12.0, Color(0.7, 0.62, 1.0))
	fx.sparks.emitting = false
	fx.motes.emitting = false
	_tw().tween_method(fx.set_power, 1.6, 0.0, 0.7).set_ease(Tween.EASE_OUT)


func _tp_arrive_start() -> void:
	fx = _new_fx()
	glitch.visible = false
	glitch.scale = Vector3(0.01, 2.6, 0.01)
	fx.motes.emitting = true
	_tw().tween_method(fx.set_power, 0.0, 1.0, 0.35).set_ease(Tween.EASE_IN)


func _tp_arrive_pop() -> void:
	glitch.visible = true
	glitch.show_now()
	glitch.burst(1.0)
	glow = TeleportFx.hero_glow(glitch, fx.tint)
	glow.set_shader_parameter("power", 1.6)
	fx.shockwave(0.9)
	Fx.flash(fx, fx.global_position + Vector3(0, 9, 0), Color(0.75, 0.7, 1.0), 3.0, 120.0, 0.6)
	Fx.sparks(fx, fx.global_position + Vector3(0, 3, 0), 50, 9.0, Color(0.7, 0.62, 1.0))
	var tw := _tw()
	tw.tween_property(glitch, "scale", Vector3(0.15, 1.7, 0.15), 0.1)
	tw.tween_property(glitch, "scale", Vector3(1.3, 0.75, 1.3), 0.14).set_ease(Tween.EASE_OUT)
	tw.tween_property(glitch, "scale", Vector3(0.93, 1.08, 0.93), 0.12)
	tw.tween_property(glitch, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(fx.set_power, 1.0, 0.0, 0.8)
	tw.parallel().tween_method(func(x: float): glow.set_shader_parameter("power", x), 1.6, 0.0, 0.9)
	fx.motes.emitting = false
	Fx.smoke(fx, fx.global_position + Vector3(0, 0.3, 0), 10, 0.6)


# ------------------------------------------------------------------ крохи

func _hero_env() -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.94, 0.89, 1.0)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.25
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.15
	return e


func _hero_job(id: String, running: bool) -> void:
	transparent = true
	RenderingServer.set_default_clear_color(Color(0, 0, 0, 0))
	var size := Vector2i(300, 330) if running else Vector2i(760, 1000)
	_make_vp(size, _hero_env())
	var tint := UiKit.hero_tint(id)
	for l in [[Color(1.0, 0.86, 0.72), 1.5, -32.0, -28.0], [Color(1.0, 0.5, 0.25), 2.0, -12.0, 160.0],
			[Color(0.55, 0.45, 1.0), 1.4, -10.0, -150.0], [tint.lerp(Color.WHITE, 0.3), 1.6, -20.0, 120.0]]:
		var d := DirectionalLight3D.new()
		d.light_color = l[0]
		d.light_energy = l[1]
		d.rotation = Vector3(deg_to_rad(l[2]), deg_to_rad(l[3]), 0)
		vp.add_child(d)
	var holder := Node3D.new()
	vp.add_child(holder)
	var kr := KrokhiRig.new()
	if not kr.attach(holder, true, id):
		push_error("нет героя " + id)
		return
	cam.fov = 24.0
	if running:
		holder.rotation.y = PI * 0.5
		cam.position = Vector3(0, 1.55, 10.2)
		cam.look_at(Vector3(0, 1.4, 0))
		var run: StringName = kr._clips["Run"]
		kr.player.play(run, 0.0)
		update = func(_t: float) -> void:
			kr._remove_look()
			kr.player.advance(1.0 / FPS)
			kr.express(1.0 / FPS, "laugh", 1.0)
		seg("r_" + id, 0.0, 0.8)
		await _run(0.8)
		return
	cam.position = Vector3(0, 1.75, 10.8)
	cam.look_at(Vector3(0, 1.62, 0))
	# прыжок со смехом (как на экране выбора), потом стоит и улыбается
	var hop_t := 0.64
	update = func(t: float) -> void:
		var dt := 1.0 / FPS
		var jump := -1.0
		var h := 0.0
		var p := (t - 0.15) / hop_t
		if p >= 0.0 and p < 1.0:
			if p < 0.15:
				jump = lerpf(0.0, 0.17, p / 0.15)
			elif p < 0.85:
				var q := (p - 0.15) / 0.7
				jump = lerpf(0.17, 0.9, q)
				h = sin(q * PI) * 0.85
			else:
				jump = lerpf(0.9, 0.97, (p - 0.85) / 0.15)
		holder.position.y = h
		var expr := "laugh" if t < 1.5 else ""
		# моргание каждые ~2,4 с, взгляд чуть гуляет
		var blink := 1.0
		var bp := fposmod(t - 2.0, 2.4)
		if t > 2.0 and bp < 0.14:
			blink = 1.0 - sin(bp / 0.14 * PI) * 0.95
		var look := Vector2(0.10 * sin(t * 0.9), -0.04 + 0.03 * sin(t * 1.3))
		kr.showcase_step(dt, look, expr, blink, jump)
	seg("h_" + id + "_cheer", 0.0, 1.6)
	seg("h_" + id + "_loop", 1.6, 6.4)
	seg("h_" + id + "_loop_pre", 1.6 - PRE / FPS, 1.6)
	await _run(6.4)
