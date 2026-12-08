class_name LabBody
extends RigidBody3D

## Универсальное физическое тело лаборатории.
##
## Хранит тип тела, форму и материал, а также даёт методы (teleport, wake,
## set_mass_data, apply_force_at), которыми пользуются эксперимент, захват и
## полка.

enum BodyType { STATIC, KINEMATIC, DYNAMIC }
enum ShapeType { BOX, SPHERE, CAPSULE, CYLINDER, CONE }

const STATIC := BodyType.STATIC
const KINEMATIC := BodyType.KINEMATIC
const DYNAMIC := BodyType.DYNAMIC

const BOX := ShapeType.BOX
const SPHERE := ShapeType.SPHERE
const CAPSULE := ShapeType.CAPSULE
const CYLINDER := ShapeType.CYLINDER
const CONE := ShapeType.CONE

@export_enum("Static", "Kinematic", "Dynamic") var body_type: int = DYNAMIC:
	set(value):
		body_type = value
		_apply_body_type()

@export_enum("Box", "Sphere", "Capsule", "Cylinder", "Cone") var shape_type: int = BOX

@export_range(0.0, 2.0, 0.01) var friction := 0.6:
	set(value):
		friction = value
		_refresh_material()

@export_range(0.0, 1.0, 0.01) var restitution := 0.0:
	set(value):
		restitution = value
		_refresh_material()

## Признак сенсора: захват не берёт такие тела.
var is_sensor := false

var lock_linear_x := false:
	set(value):
		lock_linear_x = value
		axis_lock_linear_x = value

var lock_linear_y := false:
	set(value):
		lock_linear_y = value
		axis_lock_linear_y = value

var lock_linear_z := false:
	set(value):
		lock_linear_z = value
		axis_lock_linear_z = value

var lock_angular_x := false:
	set(value):
		lock_angular_x = value
		axis_lock_angular_x = value

var lock_angular_y := false:
	set(value):
		lock_angular_y = value
		axis_lock_angular_y = value

var lock_angular_z := false:
	set(value):
		lock_angular_z = value
		axis_lock_angular_z = value

var _physics_material: PhysicsMaterial


func _ready() -> void:
	_refresh_material()
	_apply_body_type()


func _apply_body_type() -> void:
	match body_type:
		STATIC:
			freeze = true
			freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		KINEMATIC:
			freeze = true
			freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		_:
			freeze = false


func _refresh_material() -> void:
	if _physics_material == null:
		_physics_material = PhysicsMaterial.new()
		physics_material_override = _physics_material
	_physics_material.friction = friction
	_physics_material.bounce = restitution


## Переставить тело, не дожидаясь следующего шага физики.
func teleport(xform: Transform3D) -> void:
	global_transform = xform
	if is_inside_tree():
		PhysicsServer3D.body_set_state(
			get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xform
		)
	reset_physics_interpolation()
	sleeping = false


func wake() -> void:
	sleeping = false


func set_mass_data(value: float, center_of_mass_offset := Vector3.ZERO) -> void:
	mass = maxf(value, 0.001)
	if center_of_mass_offset != Vector3.ZERO:
		center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = center_of_mass_offset


func get_point_velocity(point: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(point - global_position)


## Приложить силу в мировой точке. В Godot apply_force() принимает смещение
## от начала тела, а не мировую точку, поэтому пересчитываем.
func apply_force_at(force: Vector3, world_point: Vector3) -> void:
	apply_force(force, world_point - global_position)
