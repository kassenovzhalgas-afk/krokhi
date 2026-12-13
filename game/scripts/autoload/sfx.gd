extends Node
## Звук: короткие эффекты, музыка, фон комнаты и «телевизор».
## Громкость каждой группы — своя шина: Music, SFX, Ambience (меняется в настройках).

const DIR := "res://assets/audio/"
const NAMES := [
	"step_1", "step_2", "step_3", "step_4", "jump", "land", "pickup", "throw", "clink", "desolder",
	"solder", "power_click", "burn", "dim", "ir_pulse", "tv_on", "radio", "notebook", "ui_select",
	"ui_back", "success", "fail", "music_lullaby", "cartoon", "ambience_room",
	"tp_charge", "tp_out", "tp_in", "lid_open", "dive", "star", "glitch", "glitch_short", "villain_drone",
	"villain_laugh", "zap", "unlock", "beep", "key_click", "train_whistle", "toy_motor", "chime_up",
	"xylo_0", "xylo_1", "xylo_2", "xylo_3", "xylo_4", "xylo_5", "xylo_6", "xylo_7",
	"train_chug", "zip_whirr", "drum_boing", "wood_tap", "car_horn", "ball_kick", "hydraulic", "pc_boot",
	"car_engine", "hover_hum", "hover_on", "hover_off", "hover_boost",
]

var streams := {}
var music: AudioStreamPlayer
var ambience: AudioStreamPlayer
var tv: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _music_tw: Tween
var _amb_tw: Tween
var _last_step := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	for n in NAMES:
		var s: AudioStream = load(DIR + n + ".wav")
		if s:
			streams[n] = s
	for n in ["music_lullaby", "cartoon", "ambience_room", "train_chug", "zip_whirr", "hydraulic", "car_engine", "toy_motor", "villain_drone", "hover_hum"]:
		_loop(streams.get(n))
	for i in 14:
		_pool.append(_player("SFX"))
	music = _player("Music")
	ambience = _player("Ambience")
	tv = _player("TV")


func _make_buses() -> void:
	for b in ["Music", "SFX", "Ambience", "TV"]:
		if AudioServer.get_bus_index(b) != -1:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, b)
		AudioServer.set_bus_send(i, "Master")
	# Телевизор звучит издалека, через комнату: глуше и с эхом.
	var tvi := AudioServer.get_bus_index("TV")
	AudioServer.set_bus_send(tvi, "SFX")
	if AudioServer.get_bus_effect_count(tvi) == 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 2600.0
		AudioServer.add_bus_effect(tvi, lp)
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.55
		rv.damping = 0.6
		rv.wet = 0.25
		rv.dry = 0.85
		AudioServer.add_bus_effect(tvi, rv)


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _loop(s: AudioStream) -> void:
	var w := s as AudioStreamWAV
	if w and w.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(round(w.get_length() * w.mix_rate))


## Короткий звук. pitch_var — случайный разброс высоты, чтобы повторы не надоедали.
func play(n: String, vol_db := 0.0, pitch_var := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	var s: AudioStream = streams.get(n)
	if s == null:
		return null
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = s
	p.volume_db = vol_db
	p.pitch_scale = pitch * (1.0 + randf_range(-pitch_var, pitch_var))
	p.play()
	return p


## Свой плеер для долгого звука (мотор, поезд, канатка): громкость и высоту меняет аттракцион.
func loop_player(n: String, vol_db := -60.0) -> AudioStreamPlayer:
	var p := _player("SFX")
	p.stream = streams.get(n)
	p.volume_db = vol_db
	return p


func step() -> void:
	var k := randi_range(1, 4)
	if k == _last_step:
		k = k % 4 + 1
	_last_step = k
	play("step_%d" % k, -13.0, 0.09)


func play_music(n: String, vol_db := -10.0, fade := 2.5) -> void:
	if music.stream == streams.get(n) and music.playing:
		set_music_volume(vol_db, fade)
		return
	music.stream = streams.get(n)
	music.volume_db = -50.0
	music.play()
	set_music_volume(vol_db, fade)


func set_music_volume(vol_db: float, fade := 1.5) -> void:
	if _music_tw:
		_music_tw.kill()
	_music_tw = create_tween()
	_music_tw.tween_property(music, "volume_db", vol_db, fade)


func stop_music(fade := 1.5) -> void:
	if _music_tw:
		_music_tw.kill()
	_music_tw = create_tween()
	_music_tw.tween_property(music, "volume_db", -60.0, fade)
	_music_tw.tween_callback(music.stop)


func play_ambience(vol_db := -6.0, fade := 3.0) -> void:
	ambience.stream = streams.get("ambience_room")
	ambience.volume_db = -50.0
	ambience.play()
	if _amb_tw:
		_amb_tw.kill()
	_amb_tw = create_tween()
	_amb_tw.tween_property(ambience, "volume_db", vol_db, fade)


func play_tv(n: String, vol_db := -9.0) -> void:
	tv.stream = streams.get(n)
	tv.volume_db = -40.0
	tv.play()
	create_tween().tween_property(tv, "volume_db", vol_db, 1.2)


func stop_all() -> void:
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
