class_name KrokhiRig
extends RefCounted
## Общий драйвер персонажа в мире и в портрете. Разные экземпляры имеют
## независимые часы, мимику и AnimationTree. Данные GLB разделяются.

const PATH := "res://assets/models/krokhi/%s.glb"
const CLIPS := ["Idle", "Run", "Jump", "Carry", "Solder"]
const EMOTIONS := {"laugh": "Happy", "sad": "Sad", "angry": "Angry", "surprised": "Surprise"}

var model: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var face: MeshInstance3D
var tree: AnimationTree
var _clips := {}
var _morph := {}
var _weights := {}
var _grip_l := -1
var _grip_r := -1
var _hips := -1
var _head := -1
var _chest := -1
var _hold_delta := Quaternion.IDENTITY
var _carry_lead := Vector3.ZERO
var _prev_anchor := Vector3.INF
var _head_delta := Quaternion.IDENTITY
var _iron: Node3D
var _pouch: Node3D
var _run_length := 0.8
var _jump_length := 1.0
var _feet: Array[int] = []
var _crouch := 0.0


static func selection() -> String:
	return Game.hero_id


func _bone(key: String) -> int:
	var index := skeleton.find_bone(key)
	return index if index >= 0 else skeleton.find_bone(key.replace(".", "_"))


func _invalid(reason: String) -> bool:
	push_warning("КРОХИ · %s. Включена штатная модель." % reason)
	model.free()
	model = null
	return false


## id — какого героя поставить (по умолчанию — выбранного в Game; экран выбора ставит всех троих).
func attach(parent: Node, portrait := false, id := "") -> bool:
	var choice := id if id != "" else selection()
	if choice == "Original":
		return false
	var path := PATH % choice
	if not ResourceLoader.exists(path):
		push_warning("КРОХИ · нет %s. Включена штатная модель." % path)
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		return false
	model = packed.instantiate() as Node3D
	skeleton = model as Skeleton3D
	for node in model.find_children("*", "Skeleton3D", true, false):
		skeleton = node
		break
	for node in model.find_children("*", "AnimationPlayer", true, false):
		player = node
		break
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		# В экстремальных позах руки и хвост выходят за исходный AABB.
		mi.extra_cull_margin = 0.65
		# Один ряд градиента занимает 8 текселей. Линейная фильтрация
		# без mip-уровней не смешивает соседние строки палитры.
		for surface in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(surface) as StandardMaterial3D
			if mat:
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
				mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
				mat.rim_enabled = true
				mat.rim = 0.24
				mat.rim_tint = 0.68
		if mi.find_blend_shape_by_name("Blink") >= 0:
			face = mi
	if skeleton == null or player == null or face == null:
		return _invalid("У %s отсутствует скелет, анимация или мимика" % choice)
	_head = _bone("Head")
	_chest = _bone("Chest")
	_hips = _bone("Hips")
	_grip_l = _bone("Grip.L")
	_grip_r = _bone("Grip.R")
	if _grip_l < 0 or _grip_r < 0:
		_grip_l = _bone("Hand.L")
		_grip_r = _bone("Hand.R")
	if mini(mini(_grip_l, _grip_r), mini(_head, _hips)) < 0:
		return _invalid("Отсутствуют опорные кости %s" % choice)
	for key in EMOTIONS.values() + ["Blink"]:
		var index := face.find_blend_shape_by_name(key)
		if index < 0:
			return _invalid("Не найдена форма %s" % key)
		_morph[key] = index
	for clip: String in CLIPS:
		for name in player.get_animation_list():
			if name == clip or name.ends_with("|" + clip) or name.ends_with("/" + clip):
				_clips[clip] = name
				break
		if not _clips.has(clip):
			return _invalid("У %s нет клипа %s" % [choice, clip])
		var anim := player.get_animation(_clips[clip])
		anim.loop_mode = Animation.LOOP_NONE if clip == "Jump" else Animation.LOOP_LINEAR
	_run_length = player.get_animation(_clips.Run).length
	_jump_length = player.get_animation(_clips.Jump).length
	parent.add_child(model)
	player.stop()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if portrait:
		player.play(_clips.Idle)
		player.advance(0.0)
	else:
		for side in [".L", ".R"]:
			var foot := _bone("Foot" + side)
			if foot >= 0:
				_feet.append(foot)
		_setup_tree()
	return true


## Поверх бега и прыжка накладываем только руки из Carry. Таз, ноги и
## вторичные движения остаются у базового клипа. Пайка имеет приоритет.
func _setup_tree() -> void:
	tree = AnimationTree.new()
	tree.name = "KrokhiMotion"
	player.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.root_node = tree.get_path_to(player.get_node(player.root_node))
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var graph := AnimationNodeBlendTree.new()
	var rows := {"Idle": 0, "Run": 1, "Jump": 2, "Carry": 3, "Solder": 4}
	for key: String in rows:
		var node := AnimationNodeAnimation.new()
		node.animation = _clips[key]
		graph.add_node(key, node, Vector2(-1920, 205 * rows[key]))
	for key: String in ["Run", "Jump"]:
		var seek := AnimationNodeTimeSeek.new()
		graph.add_node(key + "Time", seek, Vector2(-1650, 205 * rows[key]))
		graph.connect_node(key + "Time", 0, key)
	var base := "Idle"
	for key: String in ["Run", "Jump", "Carry", "Solder"]:
		var layer := AnimationNodeBlend2.new()
		if key == "Carry":
			layer.filter_enabled = true
			var root := player.get_node(player.root_node)
			var path := str(root.get_path_to(skeleton))
			for side in [".L", ".R"]:
				var start := _bone("Clavicle" + side)
				if start < 0:
					start = _bone("UpperArm" + side)
				if start >= 0:
					_filter_arm(layer, path, start)
		var name := "Mix" + key
		graph.add_node(name, layer, Vector2(-1620 + rows[key] * 305, 160 * rows[key]))
		graph.connect_node(name, 0, base)
		graph.connect_node(name, 1, key + "Time" if key in ["Run", "Jump"] else key)
		base = name
	graph.connect_node("output", 0, base)
	tree.tree_root = graph
	tree.active = true
	tree.advance(0.0)


func _filter_arm(layer: AnimationNodeBlend2, path: String, i: int) -> void:
	layer.set_filter_path(NodePath(path + ":" + skeleton.get_bone_name(i)), true)
	for child in skeleton.get_bone_children(i):
		_filter_arm(layer, path, child)


func _remove_look() -> void:
	# У клипа может отсутствовать ключ Head. Исключаем накопление поворота.
	var q := skeleton.get_bone_pose_rotation(_head)
	skeleton.set_bone_pose_rotation(_head, (q * _head_delta.inverse()).normalized())


func _look(angles: Vector2) -> void:
	var basis := skeleton.get_bone_global_rest(_head).basis.orthonormalized()
	var turn := Basis.from_euler(Vector3(angles.y, angles.x, 0))
	_head_delta = (basis.inverse() * turn * basis).get_rotation_quaternion()
	var q := skeleton.get_bone_pose_rotation(_head)
	skeleton.set_bone_pose_rotation(_head, (q * _head_delta).normalized())


func portrait_step(delta: float, look: Vector2, expression: String, blink: float) -> void:
	_remove_look()
	player.advance(delta)
	_look(look)
	express(delta, expression, blink)


## Экран выбора героя: Idle или прыжок на месте. jump — доля клипа Jump (0..1), −1 — стоим.
## Клип ведём по времени прыжка, чтобы поза совпадала с подъёмом модели.
func showcase_step(delta: float, look: Vector2, expression: String, blink: float, jump := -1.0) -> void:
	_remove_look()
	if jump >= 0.0:
		if player.current_animation != _clips.Jump:
			player.play(_clips.Jump, 0.1)
		var dt := _jump_length * minf(jump, 0.97) - player.current_animation_position
		player.advance(maxf(dt, 0.0))
	else:
		if player.current_animation != _clips.Idle:
			player.play(_clips.Idle, 0.3)
		player.advance(delta)
	_look(look)
	express(delta, expression, blink)


func motion(delta: float, hero: Hero, arc: float, run: float, air: float, carry: float,
		solder: float, squash: float, turn: float, look: Vector2, boost: float) -> void:
	_remove_look()
	if _chest >= 0:
		var q := skeleton.get_bone_pose_rotation(_chest)
		skeleton.set_bone_pose_rotation(_chest, (_hold_delta.inverse() * q).normalized())
		_hold_delta = Quaternion.IDENTITY
	tree.set("parameters/RunTime/seek_request", _run_length * hero.step_phase / TAU)
	tree.set("parameters/JumpTime/seek_request", _jump_length * arc)
	tree.set("parameters/MixRun/blend_amount", clampf(run * 1.48, 0.0, 1.0))
	tree.set("parameters/MixJump/blend_amount", air)
	tree.set("parameters/MixCarry/blend_amount", carry)
	tree.set("parameters/MixSolder/blend_amount", solder)
	tree.advance(delta)
	if _chest >= 0 and carry > 0.001:
		# Корпус слегка поворачивается на каждом шаге. Удерживаем кисти
		# на одной глубине относительно горизонтального резистора.
		var span := skeleton.get_bone_global_pose(_grip_l).origin - skeleton.get_bone_global_pose(_grip_r).origin
		var yaw := clampf(atan2(span.z, span.x), -0.23, 0.23) * carry * (1.0 - solder)
		var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(_chest))
		var base := parent.basis.orthonormalized().get_rotation_quaternion()
		_hold_delta = base.inverse() * Quaternion(Vector3.UP, yaw) * base
		var q := skeleton.get_bone_pose_rotation(_chest)
		skeleton.set_bone_pose_rotation(_chest, (_hold_delta * q).normalized())
	_look(look * (1.0 - carry * 0.6) * (1.0 - solder))
	# Второй толчок: подтягиваем колено, выносим противоположную руку.
	# Кисти остаются на детали, если она в руках.
	if boost > 0.001:
		_aim(_bone("Thigh.L"), Vector3(0.24, -0.26, 1.0), boost * 0.88)
		_aim(_bone("Shin.L"), Vector3(0.16, -1.0, -0.8), boost)
		_aim(_bone("UpperArm.R"), Vector3(-0.58, 1.0, 0.16), boost * (1.0 - carry))
		_aim(_bone("Forearm.R"), Vector3(-0.12, 1.0, 0.25), boost * (1.0 - carry))
	var bank := boost * (1.0 - carry)
	model.rotation = Vector3(-0.07 * bank, 0.0, turn * 0.45 + 0.13 * bank)
	model.scale = Vector3(1.0 - squash * 0.1, 1.0 + squash * 0.21, 1.0 - squash * 0.1)
	model.position = Vector3.ZERO
	if hero.is_on_floor() and not hero.riding and not hero.driving:
		_plant_feet(hero, delta)
	elif not hero.riding and not hero.driving:
		_crouch = move_toward(_crouch, 0.0, delta * 2.8)
		model.position.y = _crouch
	else:
		_crouch = 0.0
	# Episode1 интерполирует положение детали с коэффициентом 0.6.
	# Компенсируем задержку на равномерном ходу, исключая телепорты.
	_carry_lead = Vector3.ZERO
	if carry > 0.01:
		var center := _anchor()
		if _prev_anchor.is_finite() and center.distance_to(_prev_anchor) < 0.34:
			_carry_lead = (center - _prev_anchor) * (0.4 / 0.6)
		_prev_anchor = center
	else:
		_prev_anchor = Vector3.INF
	_place_tools()


## Контакт обуви. У всех троих одна колодка (art/krokhi/garments.py).
## Во время смешивания клипов проверяем весь край подошвы. На склоне
## дополнительно учитываем касание капсулы и наклоняем каждую стопу.
func _plant_feet(hero: Hero, delta: float) -> void:
	if _feet.size() != 2:
		return
	var up := hero.get_floor_normal()
	var n := skeleton.global_basis.transposed() * up
	if n.y < 0.5:
		return
	var gap := hero.foot_radius * (1.0 - up.y) / n.length()
	n = n.normalized()
	var tilt := Basis(Quaternion(Vector3.UP, n))
	var shifts := Vector2.ZERO
	for i in 2:
		var foot := _feet[i]
		var ankle := skeleton.get_bone_global_pose(foot)
		var skin := ankle * skeleton.get_bone_global_rest(foot).affine_inverse()
		var sole := skin * Vector3(0.23125 if i == 0 else -0.23125, 0.0, 0.08125)
		var low := sole.y - 0.188 * absf(skin.basis.x.y) - 0.213 * absf(skin.basis.z.y)
		var correction := ankle.origin.y - n.dot(ankle.origin) - gap - minf(0.0, low)
		shifts[i] = correction / n.y
	# На ровной поверхности сохраняем авторский шаг и его фазу полёта.
	if up.y > 0.9999 and _crouch > -0.002:
		_crouch = 0.0
		model.position.y = maxf(0.0, maxf(shifts.x, shifts.y)) * model.scale.y
		return
	var goal := clampf(minf(shifts.x, shifts.y), -0.31, 0.0) if up.y < 0.9999 else 0.0
	_crouch = lerpf(_crouch, goal, 1.0 - exp(-22.0 * delta))
	model.position.y = _crouch * model.scale.y
	for i in 2:
		_fit_leg(_feet[i], shifts[i] - _crouch, tilt)


## Решение для бедра и голени с сохранением длины обеих костей.
func _fit_leg(foot: int, height: float, tilt: Basis) -> void:
	var shin := skeleton.get_bone_parent(foot)
	var thigh := skeleton.get_bone_parent(shin)
	var hip := skeleton.get_bone_global_pose(thigh).origin
	var knee := skeleton.get_bone_global_pose(shin).origin
	var ankle := skeleton.get_bone_global_pose(foot)
	var a := hip.distance_to(knee)
	var b := knee.distance_to(ankle.origin)
	var target := ankle.origin + Vector3.UP * height
	var axis := (target - hip).normalized()
	var d := clampf(hip.distance_to(target), absf(a - b) + 0.001, a + b - 0.001)
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var bend := Vector3.BACK.slide(axis).normalized() * sqrt(maxf(0.0, a * a - along * along))
	_aim(thigh, axis * along + bend, 1.0)
	_aim(shin, axis * (d - along) - bend, 1.0)
	var parent := skeleton.get_bone_global_pose(shin).basis.orthonormalized()
	var foot_basis := parent.inverse() * tilt * ankle.basis.orthonormalized()
	skeleton.set_bone_pose_rotation(foot, foot_basis.get_rotation_quaternion())


## Позы аттракционов поверх клипов. «sit» — сидит (поезд), «drive» — сидит и держит руль,
## «hang» — висит на руках (канатка), «cheer» — руки вверх (ковш экскаватора).
## k — вес позы (плавный вход и выход), t — время для покачивания.
func ride(kind: String, k: float, t: float) -> void:
	if k <= 0.001 or kind == "" or kind == "fly":
		return
	if kind == "board":
		_board(k, t)
		return
	for side in [".L", ".R"]:
		var s := 1.0 if side == ".L" else -1.0
		match kind:
			"sit", "drive":
				_aim(_bone("Thigh" + side), Vector3(0.2 * s, -0.08, 1.0), k)
				_aim(_bone("Shin" + side), Vector3(0.05 * s, -1.0, 0.3), k)
				if kind == "drive":
					_aim(_bone("UpperArm" + side), Vector3(0.32 * s, -0.5, 1.0), k)
					_aim(_bone("Forearm" + side), Vector3(-0.2 * s, 0.05, 1.0), k)
				else:
					_aim(_bone("UpperArm" + side), Vector3(0.55 * s, -1.0, 0.25), k)
					_aim(_bone("Forearm" + side), Vector3(0.1 * s, -0.4, 1.0), k)
			"hang":
				var sw := sin(t * 3.4 + s) * 0.22
				_aim(_bone("UpperArm" + side), Vector3(0.24 * s, 1.0, 0.06), k)
				_aim(_bone("Forearm" + side), Vector3(0.06 * s, 1.0, 0.0), k)
				_aim(_bone("Thigh" + side), Vector3(0.12 * s, -1.0, 0.3 + sw), k)
				_aim(_bone("Shin" + side), Vector3(0.0, -1.0, -0.25 + sw * 0.5), k)
			"cheer":
				var wv := sin(t * 9.0 + s * 1.3) * 0.25
				_aim(_bone("UpperArm" + side), Vector3(0.7 * s, 1.0, 0.1), k)
				_aim(_bone("Forearm" + side), Vector3((0.3 + wv) * s, 1.0, 0.15), k)


## Наклон на ховерборде (0 — стоит, 1 — турбо, низкая стойка). Ставит HeroAnimator.
var board_lean := 0.0


## Стойка на ховерборде: левая нога впереди, правая сзади, колени согнуты,
## руки в стороны для равновесия; на турбо — ниже и руки назад. Ступни стоят
## на деке: модель опускается на глубину приседа, ноги решаются IK до деки.
func _board(k: float, t: float) -> void:
	if _feet.size() != 2:
		return
	var lean := board_lean
	var scale := skeleton.global_basis.get_scale().y
	if scale < 1e-5:
		return
	var drop := (0.17 + 0.13 * lean) * k          # см: насколько присели
	var sway := sin(t * 2.2) * 0.012
	model.position.y = -drop + sway * k
	for i in 2:
		var foot := _feet[i]
		var s := 1.0 if i == 0 else -1.0           # 0 — левая (+X скелета), 1 — правая
		var rest := skeleton.get_bone_global_rest(foot).origin
		var goal := rest + Vector3(0.05 * s, drop - sway * k, (0.3 if i == 0 else -0.3) - 0.04 * lean) / scale
		var now := skeleton.get_bone_global_pose(foot).origin
		_leg_to(foot, now.lerp(goal, k), 1.0)
	# корпус чуть вперёд, на турбо — сильнее
	# у Chest первый ребёнок — ключица, поэтому наклоняем Spine (его ребёнок — Chest)
	_aim(_bone("Spine"), Vector3(0.0, 1.0, 0.1 + 0.42 * lean), k)
	var wob := sin(t * 2.7) * 0.08
	for side in [".L", ".R"]:
		var s := 1.0 if side == ".L" else -1.0
		var arm := Vector3(0.95 * s, -0.5 + wob * s, 0.28).lerp(Vector3(0.45 * s, -0.75, -0.7), lean)
		var fore := Vector3(0.6 * s, -0.25, 0.75).lerp(Vector3(0.25 * s, -0.55, -0.8), lean)
		_aim(_bone("UpperArm" + side), arm, k)
		_aim(_bone("Forearm" + side), fore, k)


## Двухзвенная нога: щиколотка в точку target (пространство скелета), колено — вперёд.
func _leg_to(foot: int, target: Vector3, k: float) -> void:
	var shin := skeleton.get_bone_parent(foot)
	var thigh := skeleton.get_bone_parent(shin)
	if shin < 0 or thigh < 0:
		return
	var hip := skeleton.get_bone_global_pose(thigh).origin
	var knee := skeleton.get_bone_global_pose(shin).origin
	var ankle := skeleton.get_bone_global_pose(foot)
	var a := hip.distance_to(knee)
	var b := knee.distance_to(ankle.origin)
	var to := target - hip
	var d := clampf(to.length(), absf(a - b) + 0.001, a + b - 0.001)
	var axis := to.normalized()
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var bend := Vector3.BACK.slide(axis).normalized() * sqrt(maxf(0.0, a * a - along * along))
	var foot_basis := ankle.basis.orthonormalized()
	_aim(thigh, axis * along + bend, k)
	_aim(shin, axis * (d - along) - bend, k)
	# стопа сохраняет мировой поворот клипа (подошва параллельна деке)
	var parent := skeleton.get_bone_global_pose(shin).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(foot, (parent.inverse() * foot_basis).get_rotation_quaternion())


## Повернуть кость так, чтобы она смотрела на свою дочернюю кость в направлении dir
## (пространство скелета: +Y вверх, +Z вперёд, +X — левая сторона).
func _aim(i: int, dir: Vector3, k: float) -> void:
	if i < 0:
		return
	var kids := skeleton.get_bone_children(i)
	if kids.is_empty():
		return
	var g := skeleton.get_bone_global_pose(i)
	var c := skeleton.get_bone_global_pose(kids[0]).origin
	var cur := c - g.origin
	if cur.length_squared() < 1e-8:
		return
	var q := Quaternion(cur.normalized(), dir.normalized())
	q = Quaternion.IDENTITY.slerp(q, clampf(k, 0.0, 1.0))
	var p := skeleton.get_bone_parent(i)
	var pb := skeleton.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis.IDENTITY
	var nb := pb.inverse() * (Basis(q) * g.basis.orthonormalized())
	skeleton.set_bone_pose_rotation(i, nb.get_rotation_quaternion())


func express(delta: float, kind: String, openness: float) -> void:
	var goal: String = EMOTIONS.get(kind, "")
	var k := 1.0 - exp(-15.0 * delta)
	for key in EMOTIONS.values():
		_weights[key] = lerpf(_weights.get(key, 0.0), 1.0 if key == goal else 0.0, k)
	# В Happy веки закрыты. При моргании гасим другие формы лица.
	var blink := clampf(1.0 - openness, 0.0, 1.0) * (1.0 - float(_weights.Happy))
	for key in EMOTIONS.values():
		face.set_blend_shape_value(_morph[key], _weights[key] * (1.0 - blink))
	face.set_blend_shape_value(_morph.Blink, blink)


func _point(i: int) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(i).origin


func hands_point() -> Vector3:
	return (_point(_grip_l) + _point(_grip_r)) * 0.5


func carry_point() -> Vector3:
	return _anchor() + _carry_lead


func _anchor() -> Vector3:
	# Центр цилиндра R1 смещён от поверхностей ладоней на радиус детали.
	var visual := model.get_parent() as Node3D
	var local := visual.to_local(hands_point())
	return visual.to_global(Vector3(0.0, local.y + 0.27, maxf(1.62, local.z + 1.105)))


## Используем паяльник и чехол из art/build_imp.py вместе с материалом
## iron_tip. Смещения соответствуют геометрии в исходном hero.glb.
func equip(iron: Node3D, pouch: Node3D, tip: Node3D) -> void:
	_iron = iron
	_pouch = pouch
	if iron:
		iron.reparent(model, false)
		if tip:
			if tip.get_parent() != iron:
				tip.reparent(iron, false)
			tip.position = Vector3(-0.371, 0.397, 0.630)
	if pouch:
		pouch.reparent(model, false)
	_place_tools()


func _place_tools() -> void:
	if _pouch:
		var hip_delta := skeleton.get_bone_global_pose(_hips) * skeleton.get_bone_global_rest(_hips).affine_inverse()
		_pouch.global_transform = skeleton.global_transform * hip_delta
	if _iron:
		var aim := Basis(Vector3.RIGHT, 0.38) * Basis(Vector3.UP, 0.22)
		_iron.transform = Transform3D(aim, model.to_local(_point(_grip_r)) - aim * Vector3(-0.393, 0.554, 0.182))
