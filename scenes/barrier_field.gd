class_name BarrierField
extends Node3D

## Визуальный барьер по краям открытой платформы.
##
## Физические стены невидимы и стоят чуть снаружи края. Здесь только четыре
## прозрачные панели с шейдером сот: они проявляются, когда активная камера
## подходит к соответствующему краю, и гаснут, когда игрок уходит в центр.
## Панели не участвуют в физике и не отбрасывают тени.
##
## Панели Barrier_west/east/north/south — авторские узлы BarrierField.tscn.
## Скрипт только собирает их и обновляет параметр близости.

@export var near_distance := 1.35
@export var far_distance := 4.6
@export var fade_speed := 7.5

var _panels: Array[Dictionary] = []
var _half_width := 6.0
var _half_depth := 7.0


func _ready() -> void:
	_collect_panels()
	update_proximity(_camera_position(), 0.0)
	


func _collect_panels() -> void:
	_panels.clear()
	for edge in ["west", "east", "north", "south"]:
		var panel := get_node_or_null("Barrier_%s" % edge) as MeshInstance3D
		if panel == null:
			continue
		var material := panel.material_override as ShaderMaterial
		if material == null:
			continue
		_panels.append({
			"edge": edge,
			"material": material,
			"proximity": 0.0,
		})
	var west := get_node_or_null("Barrier_west") as Node3D
	var east := get_node_or_null("Barrier_east") as Node3D
	var north := get_node_or_null("Barrier_north") as Node3D
	var south := get_node_or_null("Barrier_south") as Node3D
	if west != null:
		_half_width = absf(west.position.x)
	elif east != null:
		_half_width = absf(east.position.x)
	if north != null:
		_half_depth = absf(north.position.z)
	elif south != null:
		_half_depth = absf(south.position.z)


## Обновить проявление панелей по позиции камеры. delta <= 0 — сразу.
func update_proximity(camera_position: Vector3, delta: float) -> void:
	if _panels.is_empty():
		return
	for panel in _panels:
		var edge: String = panel.get("edge", "")
		var distance := _distance_to_edge(camera_position, edge)
		var target := 1.0 - smoothstep(near_distance, far_distance, distance)
		var current: float = panel.get("proximity", 0.0)
		if delta > 0.0:
			current = lerpf(current, target, 1.0 - exp(-fade_speed * delta))
		else:
			current = target
		current = clampf(current, 0.0, 1.0)
		panel["proximity"] = current
		var material: ShaderMaterial = panel.get("material") as ShaderMaterial
		if material != null:
			material.set_shader_parameter("proximity", current)


func _process(delta: float) -> void:
	update_proximity(_camera_position(), delta)


func _camera_position() -> Vector3:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return Vector3.ZERO
	return camera.global_position


## Расстояние до плоскости края. В углу близкими оказываются сразу две
## панели, поэтому барьер корректно подсвечивает обе стены.
func _distance_to_edge(point: Vector3, edge: String) -> float:
	match edge:
		"west":
			return absf(point.x + _half_width)
		"east":
			return absf(point.x - _half_width)
		"north":
			return absf(point.z + _half_depth)
		"south":
			return absf(point.z - _half_depth)
	return 999.0
