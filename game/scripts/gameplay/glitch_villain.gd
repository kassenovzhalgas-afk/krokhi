class_name GlitchVillain
extends Node3D
## Глюк в детской. Позы и вторичное движение записаны в GLB. Здесь связываем
## их с репликами, направляем палец в мировую точку и управляем проекцией.

signal vanished

const MODEL := preload("res://assets/models/krokhi/Glitch.glb")
const HOLOGRAM := preload("res://shaders/glitch_hologram.gdshader")
const RING := preload("res://shaders/ring_glow.gdshader")
const SURFACES := ["Mantle", "Casing", "CRT", "Flux", "Iris"]
const EXPRESSIONS := ["Blink", "Rage", "Skeptic", "Shock", "LookL", "LookR", "Laughing"]
const REST_EYE := Vector3(0, 345, 63) * 0.00625
const REST_CHEST := Vector3(0, 264, 22) * 0.00625
const PIXELS := 40

var model: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var face: MeshInstance3D
var wave_material: StandardMaterial3D
var power := 0.0
var glitch := 0.0
var dissolve := 0.0
var eyes_open := 0.0

var _head: int
var _chest: int
var _arm: int
var _index: int
var _tip: int
var _morphs := {}
var _layers: Array[ShaderMaterial] = []
var _ring: ShaderMaterial
var _light: OmniLight3D
var _pixels: MultiMesh
var _motion: StringName
var _elapsed := 0.0
var _duration := 0.0
var _t := 0.0
var _awake := -1.0
var _open_time := 0.3
var _chuckle := 0.0
var _target: Vector3
var _pitch := 0.0
var _watch_heroes := false
var _start_loss := 0.0
var _start_power := 0.0
var _arm_pose: Quaternion
var _head_pose: Quaternion


func _ready() -> void:
	model = MODEL.instantiate()
	add_child(model)
	model.scale = Vector3.ONE * 5.9
	model.position.y = 0.54
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in [&"Idle", &"Laugh", &"Surge"]:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_head = _bone("Head")
	_chest = _bone("Chest")
	_arm = _bone("UpperArm.R")
	_index = _bone("Index.01.R")
	_tip = _bone("Index.02.R")
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 1.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			var mat := ShaderMaterial.new()
			mat.shader = HOLOGRAM
			mat.set_shader_parameter("layer", SURFACES.find(base.resource_name))
			mat.set_shader_parameter("palette", base.albedo_texture)
			mi.set_surface_override_material(i, mat)
			_layers.append(mat)
		if mi.find_blend_shape_by_name("Blink") >= 0:
			face = mi
	for key: String in EXPRESSIONS:
		_morphs[key] = face.find_blend_shape_by_name(key)
	_projector()
	_play(&"Idle", 0.0, 0.0)
	player.advance(0.0)
	_arm_pose = skeleton.get_bone_pose_rotation(_arm)
	_head_pose = skeleton.get_bone_pose_rotation(_head)
	_expression(1.0)
	_transmit()


func _bone(key: String) -> int:
	var i := skeleton.find_bone(key)
	return i if i >= 0 else skeleton.find_bone(key.replace(".", "_"))


func _anchor(i: int, rest: Vector3) -> Vector3:
	var p := skeleton.get_bone_global_rest(i).affine_inverse() * rest
	return skeleton.to_global(skeleton.get_bone_global_pose(i) * p)


func face_pos() -> Vector3:
	return _anchor(_head, REST_EYE)


func chest_pos() -> Vector3:
	return _anchor(_chest, REST_CHEST)


func _play(clip: StringName, time := 0.0, blend := 0.12) -> void:
	_motion = clip
	_elapsed = 0.0
	var length := player.get_animation(clip).length
	_duration = time if time > 0.0 else length
	var speed := 1.0 if clip == &"Laugh" else length / _duration
	player.play(clip, blend, speed)


func appear(time := 0.8) -> void:
	_awake = -1.0
	power = 0.0
	eyes_open = 0.0
	dissolve = 0.0
	_watch_heroes = false
	_play(&"Appear", time, 0.0)
	burst()


func open_eyes(time := 0.3) -> void:
	_awake = 0.0
	_open_time = maxf(time, 0.001)


## Пропуск первой части возможен даже до первого кадра проявления.
func show_now() -> void:
	_awake = 4.0
	eyes_open = 1.0
	power = 1.0
	dissolve = 0.0
	_chuckle = 0.0
	_play(&"Idle", 0.0, 0.0)
	_transmit()


func burst(strength := 1.0) -> void:
	glitch = maxf(glitch, strength)


func point_at(target: Vector3, time := 0.75) -> void:
	_target = target
	_play(&"Point", time, 0.09)


func laugh(time := 1.6) -> void:
	if _motion == &"Point":
		# В первой реплике палец продолжает указывать на выбранную цель.
		_chuckle = time
	else:
		_play(&"Laugh", time, 0.18)


func raise_arms(time := 0.6) -> void:
	_play(&"Raise", time, 0.08)


func arms_down(time := 0.6) -> void:
	_watch_heroes = true
	_chuckle = 0.0
	_play(&"Idle", 0.0, time)


func vanish(time := 1.1) -> Signal:
	_start_loss = dissolve
	_start_power = power
	if _motion == &"Vanish":
		# Повторный пропуск во время распада не возвращает силуэт.
		_elapsed = 0.0
		_duration = maxf(time, 0.001)
	else:
		_play(&"Vanish", time, 0.15)
	burst()
	return vanished


func _advance(delta: float) -> void:
	# Удерживаем последний кадр до склейки, сохраняя возможность плавного выхода.
	if _motion == &"Point":
		player.advance(clampf(_duration - _elapsed - 0.0001, 0.0, delta))
	else:
		player.advance(delta)
	_elapsed += delta
	var k := clampf(_elapsed / _duration, 0.0, 1.0)
	match _motion:
		&"Appear":
			power = smoothstep(0.0, 1.0, k)
			if k >= 1.0:
				_play(&"Idle")
		&"Laugh":
			if k >= 1.0:
				_play(&"Idle", 0.0, 0.2)
		&"Raise":
			if k >= 1.0:
				_play(&"Surge", 0.0, 0.05)
				burst(0.85)
		&"Vanish":
			dissolve = lerpf(_start_loss, 1.0, k * k)
			power = _start_power * (1.0 - smoothstep(0.65, 1.0, k))
			if k >= 1.0:
				_motion = &"Off"
				vanished.emit()


func _turn(i: int, delta: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(i)
	var q := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var pose := skeleton.get_bone_pose_rotation(i)
	skeleton.set_bone_pose_rotation(i, (q.inverse() * delta * q * pose).normalized())


func _aim() -> void:
	var k := smoothstep(0.65, 1.0, _elapsed / _duration)
	if k <= 0.0:
		return
	var pivot := skeleton.get_bone_global_pose(_arm).origin
	var p := skeleton.get_bone_global_pose(_index).origin - pivot
	var axis := (skeleton.get_bone_global_pose(_tip).origin - pivot - p).normalized()
	var goal := skeleton.to_local(_target) - pivot
	if goal.length_squared() < 0.00001:
		return
	# Пересекаем луч пальца со сферой радиуса |цель − плечо|. После поворота
	# вокруг плеча через цель проходит именно луч пальца, даже при согнутом локте.
	var a := p.dot(axis)
	var d := a * a + goal.length_squared() - p.length_squared()
	var ray := p + axis * (sqrt(maxf(d, 0.0)) - a)
	var correction := Quaternion(ray.normalized(), goal.normalized())
	_turn(_arm, Quaternion.IDENTITY.slerp(correction, k))


func _expression(delta: float) -> void:
	var key := ""
	var strength := 0.0
	var chuckle := 0.64 + 0.28 * sin(18.0 * _elapsed)
	var blink := 0.0
	if _awake > 3.0:
		var phase := fposmod(_awake - 3.0, 4.3)
		blink = 1.0 - smoothstep(0.0, 0.085, absf(phase - 0.92))
	match _motion:
		&"Point":
			key = "Laughing" if _chuckle > 0.0 else "Rage"
			strength = chuckle if _chuckle > 0.0 else 0.78
		&"Laugh":
			key = "Laughing"
			strength = chuckle
		&"Raise", &"Surge":
			key = "Rage"
			strength = 1.0
		&"Vanish":
			key = "Shock"
			strength = 0.85
		_:
			if _awake < 0.4:
				key = "Shock"
				strength = 0.56
			elif _awake < 1.0:
				key = "LookL"
				strength = 0.66
			elif _awake < 1.48:
				key = "LookR"
				strength = 0.71
			elif _awake < 2.45:
				key = "Skeptic"
				strength = 0.83
			else:
				key = "Rage"
				strength = 0.38 + 0.14 * sin(_t * 2.2)
	var closed := maxf(blink, 1.0 - eyes_open)
	# Одна и та же скорость для всех ключей: выпуклая смесь, сумма всегда ≤ 1.
	var response := 1.0 - exp(-delta * (42.0 if closed > 0.0 else 19.0))
	for name_: String in EXPRESSIONS:
		var i: int = _morphs[name_]
		var weight := (1.0 - closed) * strength if key == name_ else 0.0
		if name_ == "Blink":
			weight = closed
		face.set_blend_shape_value(i, lerpf(face.get_blend_shape_value(i), weight, response))


func _process(delta: float) -> void:
	if _motion == &"Off":
		return
	_t += delta
	glitch = move_toward(glitch, 0.0, delta * 2.4)
	if _awake >= 0.0:
		_awake += delta
		eyes_open = smoothstep(0.0, _open_time, _awake)
	# Снимаем процедурные поправки перед выборкой следующего кадра.
	skeleton.set_bone_pose_rotation(_arm, _arm_pose)
	skeleton.set_bone_pose_rotation(_head, _head_pose)
	_advance(delta)
	_arm_pose = skeleton.get_bone_pose_rotation(_arm)
	_head_pose = skeleton.get_bone_pose_rotation(_head)
	model.position.y = 0.54 + 0.082 * sin(_t * 2.0)
	_pitch = lerpf(_pitch, 0.21 if _watch_heroes else 0.0, 1.0 - exp(-delta * 5.0))
	_chuckle = maxf(0.0, _chuckle - delta)
	var shake := smoothstep(0.0, 0.15, _chuckle) * sin(_chuckle * 24.0)
	_turn(_head, Quaternion(Vector3.RIGHT, _pitch + 0.066 * shake))
	if _motion == &"Point":
		_aim()
	_expression(delta)
	_transmit()


func _projector() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color(0.47, 0.33, 1.0)
	_light.omni_range = 38.0
	_light.omni_attenuation = 1.2
	_light.position = Vector3(0, 7.8, 1.4)
	add_child(_light)
	_ring = ShaderMaterial.new()
	_ring.shader = RING
	_ring.set_shader_parameter("color", Color(0.52, 0.51, 1.0))
	_ring.set_shader_parameter("energy", 2.3)
	var plane := PlaneMesh.new()
	plane.size = Vector2(9.2, 9.2)
	var emitter := MeshInstance3D.new()
	emitter.mesh = plane
	emitter.material_override = _ring
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.position.y = 0.22 # верх ковра в мировых координатах y = 0.43
	add_child(emitter)
	wave_material = StandardMaterial3D.new()
	wave_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wave_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	wave_material.albedo_color = Color(0.54, 0.68, 1.0)
	var shard := BoxMesh.new()
	var tint := StandardMaterial3D.new()
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.vertex_color_use_as_albedo = true
	shard.material = tint
	_pixels = MultiMesh.new()
	_pixels.transform_format = MultiMesh.TRANSFORM_3D
	_pixels.use_colors = true
	_pixels.mesh = shard
	_pixels.instance_count = PIXELS
	var bits := MultiMeshInstance3D.new()
	bits.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	bits.multimesh = _pixels
	bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bits)
	var colors := [Color(0.12, 0.51, 1.0), Color(0.34, 0.13, 1.0), Color(0.83, 0.14, 0.95)]
	for i in PIXELS:
		_pixels.set_instance_color(i, colors[i % 3])


func _transmit() -> void:
	model.visible = power > 0.001 and dissolve < 1.0
	var pulse := pow(maxf(0.0, cos(_t * 3.3)), 48.0) * 0.16
	var data := Vector4(power, maxf(glitch, pulse), dissolve, eyes_open)
	for mat in _layers:
		mat.set_shader_parameter("transmission", data)
	_light.light_energy = (2.6 + 2.4 * glitch) * power * (1.0 - dissolve)
	_ring.set_shader_parameter("fade", power)
	# Один MultiMesh. В покое — редкие осколки, при распаде — фронт пикселей.
	var sweep := sin(PI * clampf(1.0 - power + dissolve, 0.0, 1.0))
	var count := 12 + int((PIXELS - 12) * sweep)
	_pixels.visible_instance_count = count if model.visible else 0
	for i in _pixels.visible_instance_count:
		var a := i * 2.4 + _t * 0.46
		var k := fposmod(i * 0.618 + _t * 0.16, 1.0)
		var r := 3.6 + 0.52 * sin(i * 7.0 + _t)
		var p := Vector3(cos(a) * r, 0.5 + 15.0 * k, sin(a) * r)
		if i >= 12:
			p.y = 0.7 + 15.0 * dissolve + (k - 0.5) * 6.0
			p.x *= 0.75
		elif p.y > 10.7:
			p.z = -absf(p.z)
		var s := (0.13 + 0.08 * (i % 3)) * sin(PI * k) * power
		var basis_ := Basis(Vector3.UP, 0.15 * sin(a * 2.0)).scaled(Vector3(1.6, 1.0, 0.5) * s)
		_pixels.set_instance_transform(i, Transform3D(basis_, p))
