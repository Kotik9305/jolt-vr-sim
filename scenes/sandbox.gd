class_name Sandbox
extends Node3D

## Песочница с авторскими телами. Запоминает стартовые трансформы из сцены
## и возвращает предметы на места по R, не пересоздавая физические тела.

var _initial: Dictionary = {}


func _ready() -> void:
	for child in get_children():
		if child is LabBody:
			_initial[child] = (child as Node3D).transform


func reset_positions() -> void:
	for body in _initial:
		if not is_instance_valid(body):
			continue
		var rigid := body as LabBody
		rigid.teleport(global_transform * _initial[body])
		rigid.linear_velocity = Vector3.ZERO
		rigid.angular_velocity = Vector3.ZERO
		rigid.reset_physics_interpolation()
