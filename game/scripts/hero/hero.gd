class_name Hero
extends CharacterBody3D
## Искра — крошечный мастер. Масштаб мира: 1 единица = 1 мм, рост героя ≈ 2,4 мм.
## Управление относительно камеры, прыжок с «койот-временем» и буфером,
## переменная высота прыжка (отпустил пробел — прыжок ниже).

signal jumped
signal landed(impact_speed: float)
signal footstep

@export var run_speed := 9.0
@export var carry_speed := 6.2
@export var accel := 70.0
@export var air_accel := 26.0
@export var decel := 85.0
@export var jump_velocity := 11.5
@export var carry_jump_velocity := 8.5
@export var gravity_up := 30.0
@export var gravity_down := 46.0
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.12
@export var turn_speed := 13.0
@export var step_distance := 1.35

## Камера, относительно которой считается направление (её yaw).
var camera_rig: Node3D
var input_enabled := true
## Что герой держит над головой (провод, резистор) — null, если руки свободны.
var carried: Node3D = null
## Положение «рук над головой» в локальных координатах героя.
var carry_anchor_height := 3.05

var move_input := Vector2.ZERO
var facing_yaw := 0.0

## Аттракцион везёт героя (поезд, ковш, канатка, батут): физика и ввод выключены,
## положение ставит аттракцион.
var riding := false
## Поза на аттракционе: "" / "sit" / "drive" / "hang" / "fly" / "cheer".
var ride_pose := ""
## За рулём машинки: горизонтальную скорость задаёт машинка, гравитация и столкновения остаются.
var driving := false
var drive_velocity := Vector3.ZERO

var _coyote := 0.0
var _buffer := 0.0
var _was_on_floor := true
var _step_accum := 0.0

@onready var visual: Node3D = $Visual


func _ready() -> void:
	facing_yaw = visual.rotation.y


func _physics_process(delta: float) -> void:
	if riding:
		velocity = Vector3.ZERO
		_was_on_floor = true
		_buffer = 0.0
		return
	if driving:
		_drive(delta)
		return
	var on_floor := is_on_floor()
	_coyote = coyote_time if on_floor else _coyote - delta
	_buffer -= delta

	var dir := Vector3.ZERO
	move_input = Vector2.ZERO
	if input_enabled:
		move_input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var yaw: float = camera_rig.yaw if camera_rig else 0.0
		dir = Basis(Vector3.UP, yaw) * Vector3(move_input.x, 0.0, move_input.y)
		if Input.is_action_just_pressed("jump"):
			_buffer = jump_buffer_time

	var speed := carry_speed if carried else run_speed
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var a := air_accel
	if on_floor:
		a = accel if dir.length_squared() > 0.0001 else decel
	horiz = horiz.move_toward(dir * speed, a * delta)
	velocity.x = horiz.x
	velocity.z = horiz.z

	if not on_floor:
		var rising := velocity.y > 0.0 and Input.is_action_pressed("jump") and input_enabled
		velocity.y -= (gravity_up if rising else gravity_down) * delta
		velocity.y = maxf(velocity.y, -60.0)

	if _buffer > 0.0 and _coyote > 0.0:
		velocity.y = carry_jump_velocity if carried else jump_velocity
		_buffer = 0.0
		_coyote = 0.0
		jumped.emit()

	var vy_before := velocity.y
	move_and_slide()

	var now_floor := is_on_floor()
	if now_floor and not _was_on_floor:
		landed.emit(-vy_before)
		_step_accum = 0.0
	_was_on_floor = now_floor

	# шаги — для звука и анимации
	if now_floor:
		_step_accum += horiz.length() * delta
		if _step_accum >= step_distance:
			_step_accum = 0.0
			footstep.emit()

	# поворот к направлению движения (модель смотрит вдоль +Z)
	if dir.length_squared() > 0.0025:
		var target_yaw := atan2(dir.x, dir.z)
		facing_yaw = lerp_angle(facing_yaw, target_yaw, 1.0 - exp(-turn_speed * delta))
		visual.rotation.y = facing_yaw


func _drive(delta: float) -> void:
	velocity.x = drive_velocity.x
	velocity.z = drive_velocity.z
	if not is_on_floor():
		velocity.y = maxf(velocity.y - gravity_down * delta, -60.0)
	var vy_before := velocity.y
	move_and_slide()
	var now_floor := is_on_floor()
	if now_floor and not _was_on_floor:
		landed.emit(-vy_before)
	_was_on_floor = now_floor


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Мгновенно поставить героя (для катсцен и отладки).
func place(pos: Vector3, yaw_deg: float = 0.0) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	facing_yaw = deg_to_rad(yaw_deg)
	visual.rotation.y = facing_yaw
	reset_physics_interpolation()


func forward() -> Vector3:
	return Vector3(sin(facing_yaw), 0.0, cos(facing_yaw))
