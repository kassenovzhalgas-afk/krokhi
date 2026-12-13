extends Node
## Единый микшер. Score — фон под репликами, а музыкальные акценты идут
## напрямую в Music. Громкость, выбранная игроком, всегда остаётся на родительской шине.
signal cue_started(key: String)

const DIR := "res://assets/audio/"
const LOOPS := ["cartoon", "train_chug", "zip_whirr", "hydraulic", "car_engine", "toy_motor", "hover_hum"]
const POOL_SIZE := 24
var streams: Dictionary = {}
var music: AudioStreamPlayer
var ambience: AudioStreamPlayer
var tv: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _last_step := 0
var _hover_cooldown := 0.0
var _fades := {}
var _tail := {}
var _shots: Array[AudioStreamPlayer] = []
var _ducks := {}
var _duck_tw: Tween
var _tv_tw: Tween
var _coda: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	# ResourceLoader видит исходные имена и в редакторе, и в экспортированном PCK.
	for file in ResourceLoader.list_directory(DIR):
		if file.get_extension() not in ["wav", "ogg"]:
			continue
		var key := file.get_basename()
		var s := load(DIR + file) as AudioStream
		if s == null or streams.has(key):
			push_error("Ошибка загрузки звука " + file)
			continue
		if s is AudioStreamOggVorbis:
			s.loop = true
		elif s is AudioStreamWAV and key in LOOPS:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = roundi(s.get_length() * s.mix_rate)
		streams[key] = s
	for i in POOL_SIZE:
		_pool.append(_player("SFX"))
	music = _player("Score")
	ambience = _player("Ambience")
	tv = _player("TV")
	_coda = _player("Music")
	_coda.finished.connect(func(): duck("finale", 0.0, 1.3))


func _make_buses() -> void:
	for b in ["Music", "SFX", "Ambience", "TV", "Score"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	var tvi := AudioServer.get_bus_index("TV")
	AudioServer.set_bus_send(tvi, "SFX")
	AudioServer.set_bus_send(AudioServer.get_bus_index("Score"), "Music")
	if AudioServer.get_bus_effect_count(tvi) == 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 3200.0
		AudioServer.add_bus_effect(tvi, lp)
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.55
		rv.damping = 0.6
		rv.wet = 0.19
		rv.dry = 0.86
		AudioServer.add_bus_effect(tvi, rv)
	var limiter := AudioEffectHardLimiter.new()
	limiter.pre_gain_db = 4.5
	limiter.ceiling_db = -1.6
	limiter.release = 0.14
	AudioServer.add_bus_effect(0, limiter)


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _process(delta: float) -> void:
	_hover_cooldown = maxf(0.0, _hover_cooldown - delta)


func hover() -> void:
	if _hover_cooldown <= 0.0:
		_hover_cooldown = 0.085
		play("ui_hover", -17.0)


func _voice(n: String, db: float, pitch: float, bus: String) -> AudioStreamPlayer:
	if not streams.has(n):
		push_error("Нет звука " + n)
		return null
	var index := _next
	for offset in _pool.size():
		var slot := (_next + offset) % _pool.size()
		if not _pool[slot].playing and not _fades.has(_pool[slot]):
			index = slot
			break
	_next = (index + 1) % _pool.size()
	var p := _pool[index]
	_kill_fade(p)
	_shots.erase(p)
	p.bus = bus
	p.stream = streams[n]
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()
	cue_started.emit(n)
	return p


func play(n: String, vol_db := 0.0, pitch_var := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	return _voice(n, vol_db, pitch * (1.0 + randf_range(-pitch_var, pitch_var)), "SFX")


## Эти хвосты принадлежат только текущей части катсцены. При пропуске не глушим интерфейс.
func shot(n: String, db := -6.0, pitch := 1.0) -> void:
	var p := _voice(n, db, pitch, "Music" if n.begins_with("score_") else "SFX")
	if p:
		_shots.append(p)


func end_shots(fade := 0.09) -> void:
	for p in _shots:
		if p.playing:
			_fade(p, -70.0, fade, true)
	_shots.clear()


func loop_player(n: String, vol_db := -60.0) -> AudioStreamPlayer:
	var p := _player("SFX")
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.add_to_group("KrokhiWorldAudio")
	p.stream = streams[n]
	p.volume_db = vol_db
	return p


## Панорама следует за активной камерой. Для поезда дистанция уже считается
## от героя, а крупные планы ремонта не должны зависеть от отъезда камеры.
func emitter(parent: Node3D, key: String, db: float, radius := 0.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.add_to_group("KrokhiWorldAudio")
	p.bus = "SFX"
	p.stream = streams[key]
	p.volume_db = db
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.attenuation_filter_db = 0.0
	p.panning_strength = 0.82
	p.max_distance = radius
	parent.add_child(p)
	return p


func at_point(parent: Node3D, pos: Vector3, key: String, db: float) -> void:
	var p := emitter(parent, key, db)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.tree_exiting.connect(p.queue_free, CONNECT_ONE_SHOT)
	p.play()
	cue_started.emit(key)


func step(surface := "") -> void:
	var k := randi_range(1, 4)
	if k == _last_step:
		k = k % 4 + 1
	_last_step = k
	play("step%s_%d" % [surface, k], -13.0, 0.04)


func _kill_fade(p: AudioStreamPlayer) -> void:
	if _fades.has(p):
		_fades[p].kill()
		_fades.erase(p)


func _fade(p: AudioStreamPlayer, db: float, seconds: float, stop := false) -> void:
	_kill_fade(p)
	var tw := create_tween()
	_fades[p] = tw
	tw.tween_property(p, "volume_linear", db_to_linear(db), seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		if stop:
			p.stop()
		_fades.erase(p))


## Два голоса на слой. Разворот перехода возвращает прежний трек с той же позиции.
func _cross(p: AudioStreamPlayer, key: String, db: float, seconds: float) -> AudioStreamPlayer:
	var s: AudioStream = streams[key]
	if p.stream != s and p.playing:
		if not _tail.has(p.bus):
			_tail[p.bus] = _player(p.bus)
		var q: AudioStreamPlayer = _tail[p.bus]
		_tail[p.bus] = p
		_fade(p, -70, seconds, true)
		p = q
	if p.stream != s or not p.playing:
		p.stream = s
		p.volume_db = -70.0
		p.play()
	_fade(p, db, seconds)
	return p


func play_music(n: String, vol_db := -10.0, fade := 1.5) -> void:
	music = _cross(music, n, vol_db, fade)


func stop_music(fade := 1.5) -> void:
	_fade(music, -70.0, fade, true)
	if _tail.has("Score"):
		_fade(_tail["Score"], -70.0, fade, true)


func play_ambience(vol_db := -15.0, fade := 1.2, key := "ambience_room") -> void:
	ambience = _cross(ambience, key, vol_db, fade)


func board_mix(id: String) -> void:
	if _coda.playing:
		_fade(_coda, -70, 0.28, true)
		duck("finale", 0.0, 0.35)
	play_music("music_bench", -20.0 if id == "speaker" else -11.0, 1.15)
	play_ambience(-16, 1.1, "ambience_pcb")


func room_mix() -> void:
	play_music("music_room", -9.5, 1.2)
	play_ambience(-18.0, 1.5)


func finale() -> void:
	duck("finale", -22.0, 0.25)
	_kill_fade(_coda)
	_coda.stream = streams.score_finale
	_coda.volume_db = -6.0
	_coda.play()


## При совпадении паузы, реплики и телевизора берём максимальное приглушение.
func duck(reason: String, db: float, fade := 0.32) -> void:
	if db >= 0:
		_ducks.erase(reason)
	else:
		_ducks[reason] = db
	var target := 0.0
	for amount in _ducks.values():
		target = minf(target, amount)
	if _duck_tw:
		_duck_tw.kill()
	var i := AudioServer.get_bus_index("Score")
	_duck_tw = create_tween()
	_duck_tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(i, v), AudioServer.get_bus_volume_db(i), target, fade)


func play_tv(n: String, vol_db := -9.0) -> void:
	if _tv_tw:
		_tv_tw.kill()
	duck("tv", -14, 0.35)
	tv.stream = streams[n]
	tv.volume_db = -50.0
	tv.play()
	_fade(tv, vol_db, 0.45)
	_tv_tw = create_tween()
	_tv_tw.tween_interval(4.25)
	_tv_tw.tween_callback(stop_tv)


func stop_tv() -> void:
	if _tv_tw:
		_tv_tw.kill()
		_tv_tw = null
	_fade(tv, -70, 0.7, true)
	duck("tv", 0.0, 0.95)


func stop_all() -> void:
	get_tree().call_group("KrokhiWorldAudio", "stop")
	for tw in _fades.values():
		tw.kill()
	_fades.clear()
	_shots.clear()
	_ducks.clear()
	if _duck_tw:
		_duck_tw.kill()
	if _tv_tw:
		_tv_tw.kill()
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Score"), 0.0)
	for p in get_children():
		if p is AudioStreamPlayer:
			p.stop()


## Дать аудио-потоку закончить сведение. При --fixed-fps игровое время
## идёт быстрее системного, поэтому дожидаемся физического времени микшера.
func drain() -> void:
	get_tree().paused = true
	stop_all()
	var until := Time.get_ticks_msec() + 180
	while Time.get_ticks_msec() < until:
		if DisplayServer.get_name() == "headless":
			OS.delay_msec(8)
		await get_tree().process_frame


## Громкость шины: 0..1 → дБ.
func set_bus_linear(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)
