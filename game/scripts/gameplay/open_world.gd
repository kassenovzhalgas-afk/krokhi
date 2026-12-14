class_name OpenWorld
extends Node
## Открытый мир «Детская» (1 = 1 см): метки поломок над устройствами, крышки, вход внутрь,
## карта на M, телепорт к починенным местам, обучение (первая цель — пульт у лагеря)
## и итоги со звёздами после каждой починки.

signal dive_requested(id: String)

const HERO_LAYER := 1 << 11     ## герой на своём слое — карта снимает комнату без него
const NEAR := 12.0              ## см: подсказка «E» появляется на таком расстоянии от устройства

const LINES := {
	"tut_start": [
		"{hero}, приём! Это Дед Ом. Глюк переломал всю технику в детской.",
		"Детская огромная — пешком не набегаешься. Я собрал тебе ховерборд из старой платы и батарейки!",
		"Нажми [b]F[/b] — доска прилетит прямо под ноги.",
	],
	"tut_board": [
		"Летит! Две медные катушки держат доску над полом — магнитная подушка, чистая физика.",
		"[b]W A S D[/b] — лететь, [b]ПРОБЕЛ[/b] — прыжок, [b]SHIFT[/b] — турбо, [b]F[/b] — сойти. Лети к пульту — он у лагеря, видишь метку?",
	],
	"tut_near": ["Вот он, пульт. Сначала сними крышку — нажми [b]E[/b]."],
	"tut_lid": ["Плата видна! Залезай внутрь — посмотрим, что там натворил Глюк."],
	"tut_map": [
		"Телевизор снова работает! Но Глюк сломал ещё много чего.",
		"Открой карту — клавиша [b]M[/b]. На ней видно все поломки.",
	],
	"tut_map_done": [
		"Сначала лёгкие поломки, потом средние и трудные. Выбери цель на карте — я поведу тебя стрелкой.",
		"А в уже починенные места можно телепортироваться прямо с карты.",
	],
	"tier_1": ["Все лёгкие поломки починены! Открылись средние — загляни в карту."],
	"tier_2": ["Средние готовы! Остались самые трудные. Глюк где-то рядом — будь начеку."],
	"all_done": ["Всё починено! Детская снова живая — Глюк проиграл. Ты настоящий мастер, {hero}!"],
	"locked": ["Это пока не по зубам: сначала почини все {need} поломки."],
}

var main: Node
var hero: Hero
var rig: CameraRig
var hud: Hud
var room: Playroom
var markers: WorldMarkers
var map: WorldMap
var stars: StarsPanel
var attractions: Attractions
var hover: Hoverboard

var active := false
var busy := false
var lid := {}                ## id → крышка открыта
var _inside := {}            ## id → свет и искры внутри открытого устройства
var tutorial := ""           ## go_remote / open_lid / dive / open_map / ""
var interactables: Array = []   ## аттракционы и игрушки: {pos, r, key, text, fn, h}
var _task_text := ""
var _locked_cd := 0.0
var _menu := false
var _lid_tweens := {}
var _board_hint := false
var _clock_tick: AudioStreamPlayer3D
var _clock_second := -1


func setup(m: Node) -> void:
	main = m
	hero = m.hero
	rig = m.rig
	hud = m.hud
	room = m.playroom
	markers = WorldMarkers.new()
	markers.name = "WorldMarkers"
	markers.world = self
	hud.game_ui.add_child(markers)
	hud.game_ui.move_child(markers, 0)
	map = WorldMap.new()
	map.name = "WorldMap"
	map.world = self
	main.add_child(map)
	map.teleport_requested.connect(teleport_to)
	map.closed.connect(_on_map_closed)
	stars = StarsPanel.new()
	stars.name = "StarsPanel"
	main.add_child(stars)
	hud.world = self
	hud.room_map.world = self
	hud.room_map.texture = map.vp.get_texture()
	attractions = Attractions.new()
	attractions.name = "Attractions"
	room.add_child(attractions)
	attractions.setup(self)
	hover = Hoverboard.new()
	hover.name = "Hoverboard"
	room.add_child(hover)
	hover.setup(self)
	hover.mounted.connect(_on_board_mounted)
	_clock_tick = Sfx.emitter(room, "fix_tick", -11.0, 48.0)
	_clock_tick.global_position = room.v(dev_mark("clock")["top"])
	_tag_hero()
	Game.hero_changed.connect(func(): _tag_hero.call_deferred())
	for id in TaskDefs.ids():
		room.set_fixed(id, Progress.is_done(id))


func _tag_hero() -> void:
	for vi in hero.find_children("*", "GeometryInstance3D", true, false):
		(vi as GeometryInstance3D).layers = HERO_LAYER


# ------------------------------------------------------------------ меню: комната как фон

## Главное меню: камера медленно плывёт по ночной детской, играет колыбельная.
func menu_idle(fly := false) -> void:
	_menu = true
	active = false
	hud.set_mode("room")
	Sfx.play_music("music_lullaby", -7.5, 1.3)
	Sfx.play_ambience(-18.0, 1.3)
	var shots := [
		[Vector3(150, 150, 130), Vector3(-20, 40, -40), Vector3(110, 120, 140), Vector3(-40, 50, -30)],
		[Vector3(-40, 18, 130), Vector3(-30, 8, 80), Vector3(-6, 14, 128), Vector3(-28, 6, 82)],
		[Vector3(40, 70, 60), Vector3(-60, 90, -146), Vector3(10, 60, 40), Vector3(-80, 85, -146)],
		[Vector3(70, 110, 0), Vector3(150, 85, -100), Vector3(80, 100, -30), Vector3(158, 90, -110)],
	]
	var i := 0
	var s: Array = shots[0]
	if fly:
		await rig.cutscene(s[0], s[1], 1.6, 240.0)
	else:
		rig.cutscene(s[0], s[1], 0.0, 240.0)
	while _menu:
		s = shots[i % shots.size()]
		if i > 0:
			await hud.fade_to(1.0, 0.8)
			if not _menu:
				break
			rig.cutscene(s[0], s[1], 0.0, s[0].distance_to(s[1]))
			hud.fade_to(0.0, 0.9)
		await rig.cutscene(s[2], s[3], 14.0, s[2].distance_to(s[3]))
		i += 1


func stop_menu() -> void:
	_menu = false


# ------------------------------------------------------------------ старт мира

func start() -> void:
	_menu = false
	active = true
	busy = false
	hud.set_mode("room")
	hero.input_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	refresh_snapshot()
	if not Progress.tutorial_done:
		_tutorial_begin()
	else:
		_update_task(true)
		if not _board_hint:
			_board_hint = true
			get_tree().create_timer(1.2, false).timeout.connect(func():
				if active and not hover.active:
					hud.show_toast("Ховерборд — быстрее по детской", 3.5, "F"))


## Снимок комнаты сверху для мини-карты и карты на M.
func refresh_snapshot() -> void:
	map.render_snapshot()


func _tutorial_begin() -> void:
	tutorial = "board"
	Progress.tracked = "remote"
	hud.set_task("Вызови ховерборд — клавиша F")
	await get_tree().create_timer(0.6, false).timeout
	await hud.say(_lines("tut_start"))
	if tutorial == "board" and not hover.active:
		hud.show_toast("Ховерборд — нажми", 4.0, "F")


## Первый раз на доске в обучении: Дед Ом объясняет управление и ведёт к пульту.
func _on_board_mounted() -> void:
	if tutorial != "board":
		return
	tutorial = "go_remote"
	hud.set_task("Подлети к пульту — он у лагеря")
	hud.skip_all()
	hud.say(_lines("tut_board"))


func _lines(key: String, need := "") -> Array:
	var out := []
	for l in LINES[key]:
		out.append(str(l).replace("{hero}", Game.hero_name()).replace("{need}", need))
	return out


# ------------------------------------------------------------------ задания и метки

func dev_mark(id: String) -> Dictionary:
	return room.mark("dev_" + id)


func task_state(id: String) -> String:
	if Progress.is_done(id):
		return "done"
	return "open" if Progress.is_unlocked(id) else "locked"


func marker_points() -> Array:
	var out := []
	for t in TaskDefs.LIST:
		var id: String = t["id"]
		var m := dev_mark(id)
		if m.is_empty():
			continue
		out.append({"id": id, "pos": room.v(m["top"]) + Vector3(0, 4.0, 0), "tier": int(t["tier"]),
			"state": task_state(id), "stars": Progress.get_stars(id), "title": t["title"],
			"tracked": Progress.tracked == id})
	return out


func tracked_pos() -> Variant:
	if Progress.tracked == "":
		return null
	var m := dev_mark(Progress.tracked)
	return null if m.is_empty() else room.v(m["stand"])


## Текст задачи справа сверху: обучение или «почини лёгкие · 1 / 3».
func _update_task(force := false) -> void:
	if tutorial != "":
		return
	var text := ""
	for tier in 3:
		var total := 0
		var done := 0
		for t in TaskDefs.LIST:
			if int(t["tier"]) == tier:
				total += 1
				if Progress.is_done(t["id"]):
					done += 1
		if done < total:
			text = "Почини %s поломки · %d / %d" % [["лёгкие", "средние", "трудные"][tier], done, total]
			break
	if text == "":
		text = "Всё починено! Можно гулять и играть"
	if Progress.tracked != "" and not Progress.is_done(Progress.tracked):
		text += "\nЦель: " + str(TaskDefs.get_task(Progress.tracked).get("title", ""))
	if force or text != _task_text:
		_task_text = text
		hud.set_task(text)


# ------------------------------------------------------------------ главный цикл

func _physics_process(delta: float) -> void:
	_locked_cd -= delta
	if not active:
		return
	# Двоеточие на ЖК-дисплее и тихий тик используют одни и те же часы.
	if not busy and room.fixed.get("clock", false):
		var second := floori(room._t)
		if _clock_second != second:
			_clock_second = second
			if hero.global_position.distance_squared_to(_clock_tick.global_position) < 48.0 * 48.0:
				_clock_tick.play()
	if attractions.ride != "":
		return
	if busy or map.is_open or stars.is_open or main.menu.is_open() or rig.is_cutscene():
		hud.hide_prompt()
		return
	var act := _find_action()
	if act.is_empty():
		hud.hide_prompt()
	else:
		hud.show_prompt(act["key"], act["text"], act.get("pos"))
	if Input.is_action_just_pressed("interact") and not act.is_empty() and act.get("fn") is Callable:
		# с ховерборда сначала спрыгиваем, потом действие (крышка, вход, аттракцион)
		if hover.active:
			hover.dismount(true)
		(act["fn"] as Callable).call()
	elif Input.is_action_just_pressed("map"):
		open_map()
	# обучение: дошёл до пульта (можно и пешком, не вызывая доску)
	if tutorial in ["board", "go_remote"] and _flat(hero.global_position, room.v(dev_mark("remote")["stand"])) < NEAR + 6.0:
		tutorial = "open_lid"
		hud.set_task("Сними крышку пульта")
		hud.say(_lines("tut_near"))


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _find_action() -> Dictionary:
	var hp := hero.global_position
	var best := {}
	var bd := 1e9
	for t in TaskDefs.LIST:
		var id: String = t["id"]
		var m := dev_mark(id)
		if m.is_empty():
			continue
		var stand := room.v(m["stand"])
		var pos := room.v(m["pos"])
		if absf(hp.y - stand.y) > 9.0:
			continue
		var d := minf(_flat(hp, stand), _flat(hp, pos) - 5.0)
		if d > NEAR or d >= bd:
			continue
		bd = d
		var state := task_state(id)
		if state == "locked":
			var need := "лёгкие" if int(t["tier"]) == 1 else "средние"
			best = {"key": "!", "text": "Закрыто — сначала почини все %s" % need}
		elif _lid_tweens.has(id) and _lid_tweens[id].is_running():
			best = {}
		elif not lid.get(id, false):
			best = {"key": "E", "text": "Снять крышку", "fn": open_lid.bind(id)}
		else:
			var txt := "Залезть внутрь" if state == "open" else "Починить ещё раз  (%d ★)" % Progress.get_stars(id)
			best = {"key": "E", "text": txt, "fn": dive.bind(id)}
		if not best.is_empty():
			best.pos = room.v(m.get("dive", m["pos"]))
	for it: Dictionary in interactables:
		if it.has("ok") and not (it["ok"] as Callable).call():
			continue
		var p: Vector3 = it["pos"]
		var d := _flat(hp, p)
		if d > float(it.get("r", 8.0)) or absf(hp.y - p.y) > float(it.get("h", 8.0)) or d >= bd:
			continue
		bd = d
		best = {"key": it.get("key", "E"), "text": it["text"], "fn": it.get("fn")}
	return best


## Аттракционы регистрируют себя здесь (экскаватор, поезд, машинки, телефон…).
func add_interactable(pos: Vector3, text: String, fn: Callable, r := 8.0, extra := {}) -> Dictionary:
	var it := {"pos": pos, "text": text, "fn": fn, "r": r}
	it.merge(extra, true)
	interactables.append(it)
	return it


# ------------------------------------------------------------------ крышки

func open_lid(id: String, on := true, time := 0.8) -> void:
	if lid.get(id, false) == on:
		return
	lid[id] = on
	var m := dev_mark(id)
	var key := String(m.get("lid", "")).trim_prefix("DYN_")
	var node: Node3D = room.dyn.get(key)
	if on:
		Sfx.play("lid_open", -4.0, 0.05)
		_inside_glow(id, true)
		if tutorial == "open_lid" and id == "remote":
			tutorial = "dive"
			hud.set_task("Залезь внутрь пульта")
			hud.say(_lines("tut_lid"))
	else:
		_inside_glow(id, false)
	if node == null:
		return
	var rest: Transform3D = room.dyn_rest[key]
	var parent_b := (node.get_parent() as Node3D).global_transform.basis if node.get_parent() is Node3D else Basis()
	var to_local := func(v_room: Vector3) -> Vector3:
		return parent_b.inverse() * (room.global_transform.basis * v_room)
	var kind := String(m.get("open", "hinge"))
	var axis: Vector3 = (to_local.call(room._v(m.get("axis", [1, 0, 0])))).normalized()
	var off: Vector3 = to_local.call(room._v(m.get("offset", [0, 0, 0])))
	var slide := float(m.get("slide", 3.0))
	var ang := deg_to_rad(float(m.get("angle", -110.0)))
	var f := func(k: float) -> void:
		match kind:
			"hinge":
				node.transform = Transform3D(Basis(axis, ang * k) * rest.basis, rest.origin)
			"unscrew", "unscrew_up":
				var spin := Basis(axis, TAU * 1.5 * clampf(k / 0.7, 0.0, 1.0))
				var out := axis * slide * k
				if id == "flashlight":
					# При наклоне дальний край муфты остаётся над ворсом ковра.
					out += Vector3.UP * 0.34 * clampf((k - 0.7) / 0.3, 0, 1)
				# в конце крышка чуть заваливается набок
				var tip := Basis(axis.cross(Vector3.UP).normalized() if absf(axis.y) < 0.9 else Vector3.RIGHT, 0.35 * clampf((k - 0.7) / 0.3, 0.0, 1.0))
				node.transform = Transform3D(tip * spin * rest.basis, rest.origin + out)
			_:
				node.transform = Transform3D(rest.basis, rest.origin + off * k)
	if _lid_tweens.has(id):
		_lid_tweens[id].kill()
	var tw := create_tween()
	_lid_tweens[id] = tw
	if on:
		tw.tween_method(f, 0.0, 1.0, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_method(f, 1.0, 0.0, time * 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if on:
		var top := room.v(m["top"])
		var dp := room.v(m.get("dive", m["pos"]))
		Fx.sparks(room, dp + Vector3(0, 1.5, 0), 24, 6.0, Color(1.0, 0.75, 0.35))
		rig.shake(0.05, 0.25)
		if top.distance_to(hero.global_position) < 40.0:
			var an := hero.get_node_or_null("Animator")
			if an and an.has_method("express"):
				an.express("surprised", 0.8)


## Изнутри открытого устройства пробивается свет цвета сложности и летят искорки.
func _inside_glow(id: String, on: bool) -> void:
	if not on:
		if _inside.has(id):
			for n: Node in _inside[id]:
				if is_instance_valid(n):
					n.queue_free()
			_inside.erase(id)
		return
	var m := dev_mark(id)
	var dp := room.v(m.get("dive", m["pos"]))
	var col: Color = TaskDefs.TIER_COLORS[TaskDefs.tier_of(id)] if not Progress.is_done(id) else Color(0.5, 0.95, 0.7)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 0.0
	l.omni_range = 14.0
	l.omni_attenuation = 1.6
	l.shadow_enabled = false
	room.add_child(l)
	l.global_position = dp + Vector3(0, 1.2, 0)
	create_tween().tween_property(l, "light_energy", 2.2, 0.6)
	var sp := Fx.dust(room, dp + Vector3(0, 3, 0), Vector3(5, 4, 5), 18)
	_inside[id] = [l, sp]


# ------------------------------------------------------------------ залезть внутрь

func dive(id: String) -> void:
	if busy:
		return
	busy = true
	hud.hide_prompt()
	hud.skip_all()
	if tutorial == "dive":
		tutorial = ""
	var m := dev_mark(id)
	var dp := room.v(m.get("dive", m["pos"]))
	var start := hero.global_position
	hero.input_enabled = false
	hero.velocity = Vector3.ZERO
	_face(dp)
	var away := Vector3(start.x - dp.x, 0, start.z - dp.z).normalized()
	if away.length() < 0.1:
		away = Vector3(0, 0, 1)
	var cam := dp + away * 16.0 + Vector3(0, 12.0, 0) + away.cross(Vector3.UP) * 5.0
	await rig.cutscene(cam, dp + Vector3(0, 1.0, 0), 0.8, cam.distance_to(dp))
	# прыжок дугой внутрь с уменьшением
	Sfx.play("jump", -6.0, 0.05)
	Sfx.play("dive", -4.0)
	hero.set_physics_process(false)
	var vis := hero.get_node("Visual") as Node3D
	var tw := create_tween()
	tw.tween_method(func(k: float):
		var p := start.lerp(dp, k)
		p.y = lerpf(start.y, dp.y, k) + sin(k * PI) * 7.0
		hero.global_position = p
		vis.scale = Vector3.ONE * lerpf(1.0, 0.25, k * k), 0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(rig.cut_cam, "fov", 30.0, 0.7).set_ease(Tween.EASE_IN)
	await tw.finished
	Fx.sparks(room, dp + Vector3(0, 1, 0), 30, 7.0, Color(1.0, 0.8, 0.4))
	hud.flash(Color(0.9, 0.8, 1.0, 0.9), 0.5)
	await hud.fade_to(1.0, 0.35)
	vis.scale = Vector3.ONE
	if rig.cut_cam:
		rig.cut_cam.fov = rig.camera.fov
	hero.set_physics_process(true)
	active = false
	dive_requested.emit(id)


## Возврат из устройства: кроха выпрыгивает наружу рядом с ним.
func come_back(id: String) -> void:
	active = true
	busy = true
	hud.set_mode("room")
	var m := dev_mark(id)
	var stand := room.v(m["stand"])
	var pos := room.v(m["pos"])
	hero.place(stand + Vector3(0, 0.3, 0), rad_to_deg(atan2(pos.x - stand.x, pos.z - stand.z)))
	_snap_camera(stand, pos)
	open_lid(id, false, 0.01)
	await get_tree().physics_frame
	await get_tree().physics_frame
	busy = false


func _face(p: Vector3) -> void:
	var d := p - hero.global_position
	if Vector2(d.x, d.z).length() > 0.01:
		hero.facing_yaw = atan2(d.x, d.z)
		hero.visual.rotation.y = hero.facing_yaw


## Камера сразу за спиной крохи, лицом к устройству.
func _snap_camera(from: Vector3, look: Vector3) -> void:
	var d := Vector3(look.x - from.x, 0, look.z - from.z)
	if d.length() > 0.01:
		d = d.normalized()
		rig.yaw = atan2(-d.x, -d.z)
	rig.pitch = -0.32
	rig.global_position = from + Vector3.UP * rig.pivot_height
	rig._apply_rotation()


## После починки: итоги со звёздами, устройство оживает, дальше — по обучению или к карте.
func finish_repair(id: String, mistakes: int, secs: float) -> void:
	var t := TaskDefs.get_task(id)
	var got := Progress.rate(mistakes, secs, float(t.get("par", 180.0)))
	var n := 0
	for g in got:
		if g:
			n += 1
	var was_done := Progress.is_done(id)
	var res := Progress.record(id, n, secs, got)
	if Progress.tracked == id:
		Progress.tracked = ""
	markers.pop(id)
	await _celebrate(id)
	stars.open(id, got, mistakes, secs, res)
	await stars.closed
	var ut: int = res.get("unlocked_tier", -1)
	if ut > 0:
		for tt in TaskDefs.LIST:
			if int(tt["tier"]) == ut:
				markers.pop(tt["id"])
	if id == "remote" and not was_done:
		tutorial = "open_map"
		hud.set_task("Открой карту — клавиша M")
		await hud.say(_lines("tut_map"))
	elif ut == 1:
		await hud.say(_lines("tier_1"))
	elif ut == 2:
		await hud.say(_lines("tier_2"))
	elif Progress.done_count() == TaskDefs.LIST.size() and not was_done:
		Sfx.finale()
		await hud.say(_lines("all_done"))
		await _finale()
	_update_task(true)


## Финал эпизода: итоги по всем приборам. Enter — играть дальше, Esc — главное меню.
func _finale() -> void:
	busy = true
	hero.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var secs := 0.0
	var clean := 0
	for t in TaskDefs.LIST:
		secs += float(Progress.best_time.get(t["id"], 0.0))
		var g: Variant = Progress.best_goals.get(t["id"], [])
		if g is Array and g.size() == 3 and g[1]:
			clean += 1
	hud.show_end({"stars": Progress.total_stars(), "max_stars": TaskDefs.LIST.size() * 3,
		"time": Progress.fmt_time(secs), "clean": clean, "total": TaskDefs.LIST.size()})
	var to_menu: bool = await hud.end_closed
	if to_menu:
		main.menu._restart(false)
		return
	await hud.hide_end()
	busy = false
	hero.input_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Починенное устройство оживает на глазах: камера показывает, как оно заработало.
func _celebrate(id: String) -> void:
	busy = true
	hero.input_enabled = false
	hero.velocity = Vector3.ZERO
	var m := dev_mark(id)
	var pos := room.v(m["pos"])
	var top := room.v(m["top"])
	var stand := room.v(m["stand"])
	var h := maxf(top.y - pos.y, 6.0)
	if id == "remote":
		var ir := room.v(m.get("ir", m["pos"]))
		var tv := room.mark_pos("tv_screen")
		var dir := (tv - ir).normalized()
		var back := Vector3(ir.x - tv.x, 0, ir.z - tv.z).normalized()
		var side := back.cross(Vector3.UP).normalized()
		var cam := ir + back * 46.0 + side * 10.0 + Vector3(0, 30.0, 0)
		await rig.cutscene(cam, ir.lerp(tv, 0.5), 1.2, cam.distance_to(tv))
		for i in 6:
			Fx.signal_ring(room, ir, dir, ir.distance_to(tv) * 0.95, 1.3, 1.0)
			Sfx.play("ir_pulse", -10.0, 0.02)
			await get_tree().create_timer(0.26, false).timeout
		await get_tree().create_timer(0.7, false).timeout
		room.set_fixed(id, true)
		Sfx.play("tv_on", -4.0)
		Sfx.duck("tv", -14.0, 0.55)
		create_tween().tween_callback(func(): Sfx.play_tv("cartoon", -8.0)).set_delay(0.6)
		var cam2 := tv + Vector3(24, -10, -88)
		await rig.cutscene(cam2, tv + Vector3(0, -3, 0), 1.6, cam2.distance_to(tv))
		await get_tree().create_timer(1.4, false).timeout
	else:
		var away := Vector3(stand.x - pos.x, 0, stand.z - pos.z)
		away = away.normalized() if away.length() > 0.01 else Vector3(0, 0, 1)
		var side := away.cross(Vector3.UP).normalized()
		var cam := pos + away * (h * 2.4 + 10.0) + side * h * 0.8 + Vector3(0, h * 1.1 + 4.0, 0)
		var look := pos.lerp(top, 0.5)
		await rig.cutscene(cam, look, 1.1, cam.distance_to(look))
		room.set_fixed(id, true)
		Sfx.play("power_click", -4.0)
		Sfx.at_point(room, top, "revive_" + id, -4.0)
		Fx.sparks(room, top, 34, 8.0, Color(0.6, 1.0, 0.7))
		Fx.flash(room, top, Color(0.7, 1.0, 0.8), 3.0, 30.0, 0.8)
		await rig.cutscene(cam + side * h * 0.9 - away * h * 0.4, look, 2.4, cam.distance_to(look))
	if id == "remote":
		Sfx.stop_tv()
	# обратно за спину крохи
	await rig.cutscene_release(0.9)
	hero.input_enabled = true
	busy = false


# ------------------------------------------------------------------ карта и телепорт

func open_map(focus := "") -> void:
	if map.is_open or busy:
		return
	hud.hide_prompt()
	map.open(focus)


func _on_map_closed() -> void:
	if tutorial == "open_map":
		tutorial = ""
		_update_task(true)
		hud.say(_lines("tut_map_done"))
	else:
		_update_task()


func teleport_to(id: String) -> void:
	if busy or not active or (id != "camp" and not Progress.is_done(id)):
		return
	if hover.active:
		hover.dismount(true)
	busy = true
	hud.hide_prompt()
	var dest: Vector3
	var look: Vector3
	if id == "camp":
		dest = room.mark_pos("spawn")
		look = room.mark_pos("camp")
	else:
		var m := dev_mark(id)
		dest = room.v(m["stand"])
		look = room.v(m["pos"])
	var col := UiKit.hero_tint()
	await get_tree().create_timer(0.25, false).timeout
	await TeleportFx.depart(hero, rig, hud, col)
	await hud.fade_to(1.0, 0.3)
	hero.place(dest + Vector3(0, 0.3, 0), rad_to_deg(atan2(look.x - dest.x, look.z - dest.z)))
	hero.velocity = Vector3.ZERO
	_snap_camera(dest, look)
	await get_tree().physics_frame
	await get_tree().physics_frame
	hud.fade_to(0.0, 0.35)
	await get_tree().create_timer(0.15, false).timeout
	await TeleportFx.arrive(hero, rig, hud, col)
	busy = false
