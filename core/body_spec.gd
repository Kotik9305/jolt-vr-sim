class_name BodySpec
extends Resource

## Описание тела для BodyFactory. Параметры задаются до add_child:
## в этот момент BodyFactory создаёт коллайдер, меш и материал.

@export_enum("Static", "Kinematic", "Dynamic") var body_type: int = LabBody.DYNAMIC
@export_enum("Box", "Sphere", "Capsule", "Cylinder", "Cone") var shape_type: int = LabBody.BOX

@export_group("Shape")
## Полные габариты бокса, м.
@export var box_size := Vector3.ONE * 0.25
@export var sphere_radius := 0.12
@export var capsule_radius := 0.1
## Полная высота капсулы, включая два полушария, м.
@export var capsule_height := 0.4
@export var cylinder_radius := 0.12
@export var cylinder_height := 0.4
@export_range(3, 64, 1) var cylinder_sides := 16

@export_group("Material")
## Плотность, кг/м³. Для дерева ~500, воды 1000, стали ~7800.
@export var density := 500.0
## > 0 — задать массу напрямую, кг (плотность тогда игнорируется).
@export var mass_override := 0.0
@export_range(0.0, 2.0, 0.01) var friction := 0.6
@export_range(0.0, 1.0, 0.01) var restitution := 0.0
@export var linear_damping := 0.0
@export var angular_damping := 0.05
@export var gravity_scale := 1.0
@export var color := Color(0.65, 0.65, 0.7)
@export var material: Material

@export_group("Simulation")
@export var auto_visual := true
@export var continuous := false
@export var is_sensor := false
@export var contact_monitor := false
@export var collision_layer := 1
@export var collision_mask := 0xFFFFFFFF

@export_group("Motion locks")
@export var lock_linear_x := false
@export var lock_linear_y := false
@export var lock_linear_z := false
@export var lock_angular_x := false
@export var lock_angular_y := false
@export var lock_angular_z := false
