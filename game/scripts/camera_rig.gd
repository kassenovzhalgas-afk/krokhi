class_name CameraRig
extends Node3D
## Камера от третьего лица: орбита мышью/стиком, пружина от стен,
## мягкое следование, фокус «макро-объектива» всегда на герое.

@export var target_path: NodePath
@export var pivot_height := 1.75
@export var distance := 7.5
@export var min_distance := 2.2
@export var mouse_sensitivity := 0.0024
@export var stick_sensitivity := 2.6
@export var pitch_min_deg := -62.0
@export var pitch_max_deg := 28.0
@export var follow_sharpness := 14.0
@export var zoom_min := 3.0     # колёсико: ближе всего
@export var zoom_max := 19.0    # ещё одно деление колеса для крупных деталей

var yaw := 0.0         # камера сзади (+Z), смотрит вдоль −Z — в сторону телевизора
var pitch := -0.22
var input_enabled := true
var attributes: CameraAttributesPractical

var _target: Node3D
var _dev_override := false
var _dev_focus := -1.0
var _zoom_target := -1.0

@onready var spring: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_target = get_node_or_null(target_path)
	spring.spring_length = distance
	_zoom_target = distance
	var shape := SphereShape3D.new()
	shape.radius = 0.28
	spring.shape = shape
	spring.margin = 0.12
	if _target is CollisionObject3D:
		spring.add_excluded_object((_target as CollisionObject3D).get_rid())
	if _target:
		global_position = _target.global_position + Vector3.UP * pivot_height
	_apply_rotation()


func set_target(t: Node3D) -> void:
	_target = t
	if t is CollisionObject3D:
		spring.add_excluded_object((t as CollisionObject3D).get_rid())


## Мышь читаем в _input, а не в _unhandled_input: курсор захвачен, и интерфейс
## не должен перехватывать её движение (раньше его съедал корневой Control меню).
func _input(event: InputEvent) -> void:
	if not input_enabled or _dev_override:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var d := mm.screen_relative
		if d == Vector2.ZERO:
			d = mm.relative
		yaw -= d.x * mouse_sensitivity
		pitch -= d.y * mouse_sensitivity
		pitch = clampf(pitch, deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# колёсико: вверх — ближе, вниз — дальше (каждый щелчок ~14 %)
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var steps := mb.factor if mb.factor > 0.0 else 1.0
			var k := 0.86 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.86
			_zoom_target = clampf(_zoom_target * pow(k, steps), zoom_min, zoom_max)
	elif event is InputEventMagnifyGesture and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_zoom_target = clampf(_zoom_target / maxf(0.1, event.factor), zoom_min, zoom_max)


func _process(delta: float) -> void:
	if _dev_override:
		_update_focus()
		return
	if input_enabled:
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		yaw -= look.x * stick_sensitivity * delta
		pitch = clampf(pitch - look.y * stick_sensitivity * delta,
				deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))
		var zoom := Input.get_axis("zoom_in", "zoom_out")   # крестовина геймпада
		if zoom != 0.0:
			_zoom_target = clampf(_zoom_target * exp(zoom * 1.5 * delta), zoom_min, zoom_max)
	# камера плавно доезжает до выбранного расстояния (в стену её всё равно не пустит пружина)
	distance = lerpf(distance, _zoom_target, 1.0 - exp(-12.0 * delta))
	spring.spring_length = distance
	if _target:
		var t_pos := _target.global_position
		if _target is Node3D and _target.is_physics_interpolated_and_enabled():
			t_pos = _target.get_global_transform_interpolated().origin
		# К стене пружина прижимается даже при дальнем зуме. Поднимаем
		# взгляд над головой, сохраняя саму камеру перед препятствием.
		var reach := minf(distance, spring.get_hit_length())
		var lift := 1.2 * (1.0 - smoothstep(min_distance, 5.5, reach))
		var goal := t_pos + Vector3.UP * (pivot_height + lift)
		global_position = global_position.lerp(goal, 1.0 - exp(-follow_sharpness * delta))
	_apply_rotation()
	_update_focus()


func _apply_rotation() -> void:
	rotation = Vector3(pitch, yaw, 0.0)


func _update_focus() -> void:
	if attributes == null:
		return
	var d := spring.get_hit_length() if not _dev_override else _dev_focus
	if _cut_active:
		d = _cut_focus
	if d <= 0.0:
		d = camera.global_position.distance_to(global_position)
	attributes.dof_blur_far_distance = d + 9.0
	attributes.dof_blur_near_distance = maxf(d * 0.42, 0.4)


## Отладка: поставить камеру в точку и навести на цель.
func dev_pose(cam_pos: Vector3, look_at_pos: Vector3, focus: float) -> void:
	_dev_override = true
	global_position = look_at_pos
	var d := cam_pos - look_at_pos
	yaw = atan2(d.x, d.z)
	pitch = -asin(clampf(d.normalized().y, -1.0, 1.0))
	rotation = Vector3(pitch, yaw, 0.0)
	spring.spring_length = d.length()
	spring.collision_mask = 0
	_dev_focus = focus if focus > 0.0 else d.length()


func dev_release() -> void:
	_dev_override = false
	spring.spring_length = distance
	spring.collision_mask = 1


# --- Катсцены: отдельная камера плавно перелетает между точками ----------

var cut_cam: Camera3D
var _cut_active := false
var _cut_focus := -1.0
var _cut_tween: Tween
var _shake_t := 0.0
var _shake_amp := 0.0


func _ensure_cut_cam() -> void:
	if cut_cam:
		return
	cut_cam = Camera3D.new()
	cut_cam.name = "CutCam"
	cut_cam.top_level = true
	cut_cam.fov = camera.fov
	cut_cam.near = camera.near
	cut_cam.far = camera.far
	add_child(cut_cam)


## Перелёт камеры в точку cam_pos с прицелом на look_pos за time секунд.
func cutscene(cam_pos: Vector3, look_pos: Vector3, time := 1.2, focus := -1.0) -> Signal:
	_ensure_cut_cam()
	if not _cut_active:
		cut_cam.global_transform = camera.global_transform
		cut_cam.attributes = attributes
		cut_cam.make_current()
		_cut_active = true
	_cut_focus = focus if focus > 0.0 else cam_pos.distance_to(look_pos)
	var to := Transform3D(Basis.looking_at(look_pos - cam_pos, Vector3.UP), cam_pos)
	var from := cut_cam.global_transform
	if _cut_tween:
		_cut_tween.kill()
	_cut_tween = create_tween()
	if time <= 0.0:
		cut_cam.global_transform = to
		_cut_tween.tween_interval(0.0)
	else:
		_cut_tween.tween_method(func(t: float):
			cut_cam.global_transform = from.interpolate_with(to, t), 0.0, 1.0, time)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return _cut_tween.finished


## Вернуться к камере за героем (плавно догоняя её текущее положение).
func cutscene_release(time := 0.8) -> Signal:
	_ensure_cut_cam()
	if _cut_tween:
		_cut_tween.kill()
	_cut_tween = create_tween()
	if not _cut_active:
		_cut_tween.tween_interval(0.0)
		return _cut_tween.finished
	var from := cut_cam.global_transform
	if time > 0.0:
		_cut_tween.tween_method(func(t: float):
			cut_cam.global_transform = from.interpolate_with(camera.global_transform, t), 0.0, 1.0, time)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cut_tween.tween_callback(func():
		camera.make_current()
		_cut_active = false)
	return _cut_tween.finished


func is_cutscene() -> bool:
	return _cut_active


## Тряска камеры (взрыв светодиода).
func shake(amp: float, time: float) -> void:
	_shake_amp = amp
	_shake_t = time


func _physics_process(delta: float) -> void:
	if _shake_t > 0.0:
		_shake_t -= delta
		var k := _shake_amp * clampf(_shake_t * 2.0, 0.0, 1.0)
		var cam := cut_cam if _cut_active else camera
		cam.h_offset = randf_range(-k, k)
		cam.v_offset = randf_range(-k, k)
		if _shake_t <= 0.0:
			cam.h_offset = 0.0
			cam.v_offset = 0.0
