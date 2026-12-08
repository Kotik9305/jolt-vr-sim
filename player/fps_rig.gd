class_name FpsRig
extends CharacterBody3D

## Игрок от первого лица: капсула CharacterBody3D, ходьба WASD, обзор
## мышью. Риг — только тело для ходьбы, а обзор хранится в камере: так
## интерполяция физики не размазывает поворот мыши между тиками 60 Гц.
##
## Риг не читает Input: направление и обзор приходят из InputRouter через
## LabMain. Такой же риг позже сможет двигать VR-адаптер.

@export_group("Movement")
@export var walk_speed := 3.2
@export var run_speed := 5.4
@export var acceleration := 18.0
@export var deceleration := 24.0
@export var gravity := PhysicsConstants.G

@export_group("Look")
@export var mouse_sensitivity := 0.12
@export var max_pitch_deg := 89.0

## Капсула и камера — авторские узлы Player.tscn. Камера поворачивается на
## частоте рендера, поэтому в сцене у неё отключена физическая интерполяция.
@onready var camera: Camera3D = $Camera

var _yaw := 0.0
var _pitch := 0.0
var _vertical_velocity := 0.0
var _horizontal_velocity := Vector3.ZERO
var _on_floor := false
var _spawn_position := Vector3(0.0, 0.9, 3.5)


func _ready() -> void:
	_apply_rotation()


func set_active(active: bool) -> void:
	camera.current = active


func is_active() -> bool:
	return camera.current


func spawn_at(spawn_position: Vector3, yaw_deg: float = 0.0) -> void:
	_spawn_position = spawn_position
	global_position = spawn_position
	reset_physics_interpolation()
	_yaw = deg_to_rad(yaw_deg)
	_pitch = 0.0
	_vertical_velocity = 0.0
	_horizontal_velocity = Vector3.ZERO
	velocity = Vector3.ZERO
	_apply_rotation()


func apply_look(pixels: Vector2) -> void:
	if pixels == Vector2.ZERO:
		return
	var sensitivity := deg_to_rad(mouse_sensitivity)
	_yaw -= pixels.x * sensitivity
	_pitch -= pixels.y * sensitivity
	_pitch = clampf(_pitch, -deg_to_rad(max_pitch_deg), deg_to_rad(max_pitch_deg))
	_apply_rotation()


func move(input_axis: Vector2, run: bool, delta: float) -> void:
	var basis := Basis(Vector3.UP, _yaw)
	var wish := basis * Vector3(input_axis.x, 0.0, input_axis.y)
	if wish.length_squared() > 1.0:
		wish = wish.normalized()

	var speed := run_speed if run else walk_speed
	var target_velocity := wish * speed
	var rate := acceleration if wish.length_squared() > 0.0001 else deceleration
	_horizontal_velocity = _horizontal_velocity.move_toward(target_velocity, rate * delta)

	if _on_floor:
		_vertical_velocity = -1.0
	else:
		_vertical_velocity -= gravity * delta

	velocity = _horizontal_velocity + Vector3(0.0, _vertical_velocity, 0.0)
	move_and_slide()
	_horizontal_velocity = Vector3(velocity.x, 0.0, velocity.z)

	_on_floor = is_on_floor()
	if _on_floor and _vertical_velocity < 0.0:
		_vertical_velocity = 0.0

	if global_position.y < -20.0:
		spawn_at(_spawn_position, rad_to_deg(_yaw))


func _apply_rotation() -> void:
	# Риг не трогаем: он интерполируется между физическими тиками, а запись
	# rotation из _process сломала бы интерполяцию. Курс и наклон живут в
	# локальном повороте камеры, у которой интерполяция отключена.
	if camera != null:
		camera.rotation = Vector3(_pitch, _yaw, 0.0)
