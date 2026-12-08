class_name OrbitRig
extends Node3D

## Орбитальная камера вокруг рабочего стенда. НЕ читает Input: движение
## приходит из InputRouter. Используется только в режиме WORK.

@export var look_sensitivity := 0.16
@export var min_distance := 1.15
@export var max_distance := 4.2
## Во сколько раз меняется дистанция за один щелчок колеса.
@export var zoom_factor := 1.12
@export var min_pitch_deg := 3.0
@export var max_pitch_deg := 72.0
@export var smoothing := 14.0

## Камера — авторский узел OrbitRig.tscn; интерполяция физики у неё
## отключена, потому что орбита сглаживается в _process.
@onready var camera: Camera3D = $OrbitCamera

var _active := false
var _focus := Vector3.ZERO
var _yaw := 0.0
var _pitch := deg_to_rad(18.0)
var _distance := 2.6


func activate(
	focus: Vector3,
	distance: float,
	pitch_deg: float,
	from_position: Vector3
) -> void:
	_active = true
	_focus = focus
	_distance = clampf(distance, min_distance, max_distance)
	_pitch = clampf(deg_to_rad(pitch_deg), deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

	var to_player := from_position - focus
	to_player.y = 0.0
	_yaw = atan2(to_player.x, to_player.z) if to_player.length_squared() > 0.0001 else 0.0

	_place_immediately()


func deactivate() -> void:
	_active = false


func set_active(active: bool) -> void:
	_active = active
	camera.current = active
	if active:
		_place_immediately()


func is_active() -> bool:
	return _active


func apply_look(pixels: Vector2) -> void:
	if not _active:
		return
	var sensitivity := deg_to_rad(look_sensitivity)
	_yaw -= pixels.x * sensitivity
	_pitch -= pixels.y * sensitivity
	_pitch = clampf(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))


func zoom(direction: float) -> void:
	if is_zero_approx(direction):
		return
	_distance = clampf(_distance * pow(zoom_factor, direction), min_distance, max_distance)


func update_camera(delta: float) -> void:
	if not _active:
		return
	var target := _get_target_position()
	var blend := 1.0 - exp(-smoothing * delta)
	camera.global_position = camera.global_position.lerp(target, blend)
	camera.look_at(_focus, Vector3.UP)


func _get_target_position() -> Vector3:
	var planar := cos(_pitch) * _distance
	var offset := Vector3(sin(_yaw) * planar, sin(_pitch) * _distance, cos(_yaw) * planar)
	return _focus + offset


func _place_immediately() -> void:
	camera.global_position = _get_target_position()
	camera.look_at(_focus, Vector3.UP)
