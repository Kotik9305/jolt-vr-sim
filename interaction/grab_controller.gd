class_name GrabController
extends RefCounted

## Захват предмета PD-силой за конкретную точку попадания.
##
## В отличие от жёсткого FixedJoint объект остаётся динамическим: он
## сталкивается с миром, качается и не получает бесконечных импульсов при
## резком движении мышью. Точка захвата запоминается в локальных координатах
## тела, поэтому предмет не «переезжает» в руку при повороте камеры.

const MIN_DISTANCE := 0.55
const MAX_DISTANCE := 4.0
## Шаг дистанции за один щелчок колеса при удержании предмета, м.
var nudge_step := 0.2

## Максимальная масса, которую вообще можно поднять, кг.
var max_lift_mass := 40.0
## Жёсткость пружины, 1/с²: ускорение на метр ошибки.
var stiffness := 22.0
## Демпфирование, 1/с.
var damping := 8.5
## Запас силы сверх веса: 1.0 — едва удерживает, 2.0 — уверенно тянет.
var force_headroom := 1.6

var held: LabBody = null

var _lab: LabWorld
var _local_grab_point := Vector3.ZERO
var _hold_distance := 1.6
var _was_pressed := false
var _marker: MeshInstance3D


func setup(lab: LabWorld) -> void:
	_lab = lab
	_marker = MeshInstance3D.new()
	_marker.name = "GrabMarker"
	var mesh := SphereMesh.new()
	mesh.radius = 0.035
	mesh.height = 0.07
	_marker.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.78, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.6, 0.1)
	mat.emission_energy_multiplier = 2.0
	mat.no_depth_test = true
	_marker.material_override = mat
	_marker.visible = false
	lab.body_root.add_child(_marker)


func is_holding() -> bool:
	return held != null and is_instance_valid(held)


func is_grabbable(body: LabBody) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	if not body.is_inside_tree():
		return false
	if body.body_type != LabBody.DYNAMIC:
		return false
	if body.is_sensor:
		return false
	return body.mass <= max_lift_mass + 0.01


## Каждый физический тик ДО шага мира.
func update(pointer: Pointer, wants_grab: bool) -> void:
	if held != null and not is_instance_valid(held):
		held = null
		_set_marker_visible(false)

	if wants_grab and not _was_pressed:
		_try_grab(pointer)
	elif not wants_grab and _was_pressed:
		release()
	_was_pressed = wants_grab

	if held == null:
		return
	_apply_force(pointer)


func nudge(direction: float) -> void:
	if not is_holding() or is_zero_approx(direction):
		return
	_hold_distance = clampf(_hold_distance + direction * nudge_step, MIN_DISTANCE, MAX_DISTANCE)


func release() -> void:
	if held != null and is_instance_valid(held):
		held.wake()
	held = null
	
	_set_marker_visible(false)


func get_held_name() -> String:
	if is_holding():
		return held.name
	return ""


func _try_grab(pointer: Pointer) -> void:
	if _lab == null or pointer == null:
		return
	var hit := pointer.ray(_lab)
	if not hit.get("hit", false):
		return
	var body := hit.get("collider") as LabBody
	if not is_grabbable(body):
		return
	var point: Vector3 = hit.get("position", pointer.point_at(pointer.reach))

	held = body
	_local_grab_point = body.to_local(point)
	_hold_distance = clampf((point - pointer.origin).dot(pointer.direction), MIN_DISTANCE, MAX_DISTANCE)
	body.wake()
	_marker.global_position = point
	_set_marker_visible(true)


func _apply_force(pointer: Pointer) -> void:
	if not is_instance_valid(held) or not held.is_inside_tree():
		release()
		return

	var target := pointer.point_at(_hold_distance)

	# Не проталкивать предмет сквозь стену: если между камерой и целью есть
	# препятствие, тянем только до него.
	var wall := pointer.ray(_lab, _hold_distance + 0.15)
	if wall.get("hit", false):
		var wall_body := wall.get("collider") as LabBody
		if wall_body != held:
			var wall_point: Vector3 = wall.get("position", target)
			target = wall_point - pointer.direction * 0.06

	var grab_point := held.to_global(_local_grab_point)
	var point_velocity := held.get_point_velocity(grab_point)
	var error := target - grab_point
	# Компенсация веса: без неё пружина проседает на g/k, и предмет ложится
	# на стол вместо того, чтобы висеть там, где его взяли.
	var gravity := _lab.gravity if _lab != null else Vector3.ZERO
	var accel := error * stiffness - point_velocity * damping - gravity
	var mass := maxf(held.mass, 0.01)
	var force := accel * mass

	var max_force := max_lift_mass * PhysicsConstants.G * force_headroom
	if force.length() > max_force:
		force = force.normalized() * max_force

	held.apply_force_at(force, grab_point)
	held.wake()
	_marker.global_position = grab_point


func _set_marker_visible(value: bool) -> void:
	if _marker != null and is_instance_valid(_marker):
		_marker.visible = value
