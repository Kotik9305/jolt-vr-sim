class_name LabWorld
extends Node3D

## Реестр физических тел и обвязка над встроенной физикой Godot/Jolt.
##
## Мир не шагает вручную: Godot делает это сам. LabWorld только считает шаги,
## шлёт сигнал stepped и умеет ставить симуляцию на паузу (меню, повтор записи).
##
## Дочерние узлы создаются кодом, если их нет в сцене:
##   LabWorld
##   └── BodyRoot (все физические тела и игрок)

signal stepped(delta: float)
signal body_registered(body: LabBody)
signal body_unregistered(body: LabBody)

const FIXED_DELTA := 1.0 / 60.0

@export_group("Simulation")
## Гравитация для компенсации веса при захвате. Должна совпадать с
## physics/3d/default_gravity в project.godot.
@export var gravity := Vector3(0.0, -PhysicsConstants.G, 0.0)
@export var simulate := true:
	set(value):
		if simulate == value:
			return
		simulate = value
		_apply_simulation_state()

var body_root: Node3D

var _bodies: Array[LabBody] = []
var _sim_time := 0.0
var _step_count := 0
var _last_step_ms := 0.0
var _average_step_ms := 0.0
var _step_samples := 0


func _ready() -> void:
	_ensure_structure()
	_register_authored_bodies(body_root)
	# Сигнал должен прийти раньше, чем LabMain применит ввод и захват.
	process_physics_priority = -100
	_apply_simulation_state()


func _exit_tree() -> void:
	# Глобальная пауза физики не должна пережить сцену.
	if not simulate:
		PhysicsServer3D.set_active(true)


## Применить настройки симуляции после создания мира.
func apply_settings() -> void:
	_apply_simulation_state()


func _ensure_structure() -> void:
	body_root = get_node_or_null("BodyRoot") as Node3D
	if body_root == null:
		body_root = Node3D.new()
		body_root.name = "BodyRoot"
		add_child(body_root)


## Авторские тела живут прямо в lab.tscn (песочница) — регистрируем их,
## чтобы счётчики, отладка и очистка видели их наравне с созданными кодом.
func _register_authored_bodies(node: Node) -> void:
	for child in node.get_children():
		if child is LabBody:
			register_body(child as LabBody)
		_register_authored_bodies(child)


func _apply_simulation_state() -> void:
	if not is_inside_tree():
		return
	PhysicsServer3D.set_active(simulate)


func _physics_process(delta: float) -> void:
	if not simulate or delta <= 0.0:
		return

	# Внимание: _physics_process вызывается ДО шага физики. Потребители
	# stepped видят состояние после предыдущего шага. Для эксперимента это
	# учтено пропуском первого сигнала после старта.
	stepped.emit(delta)

	_sim_time += delta
	_step_count += 1
	_last_step_ms = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_step_samples += 1
	_average_step_ms += (_last_step_ms - _average_step_ms) / float(_step_samples)


## Создать тело по описанию и зарегистрировать его в лаборатории.
func create_body(
	spec: BodySpec,
	parent: Node3D = null,
	xform: Transform3D = Transform3D.IDENTITY,
	body_name: String = ""
) -> LabBody:
	var target_parent := parent if parent != null else body_root
	var body := BodyFactory.create(spec, target_parent, xform, body_name)
	register_body(body)
	return body


func register_body(body: LabBody) -> void:
	if body == null or _bodies.has(body):
		return
	_bodies.append(body)
	body.tree_exiting.connect(_on_body_tree_exiting.bind(body))
	body_registered.emit(body)


func _on_body_tree_exiting(body: LabBody) -> void:
	if _bodies.has(body):
		_bodies.erase(body)
		body_unregistered.emit(body)


## Разместить нефизический узел (игрока, маркер) внутри BodyRoot.
func add_actor(node: Node3D) -> void:
	if node.get_parent() == body_root:
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	body_root.add_child(node)


func raycast(
	from: Vector3,
	to: Vector3,
	mask: int = 0xFFFFFFFF,
	exclude: Array[RID] = []
) -> Dictionary:
	if not is_inside_tree():
		return {}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var result := space.intersect_ray(query)
	if result.is_empty():
		return {}
	# Вызывающий код проверяет hit.get("hit", false).
	result["hit"] = true
	return result


## Удалить динамические тела. root ограничивает область (например,
## SandboxRoot), чтобы сброс песочницы не задел эксперимент.
func clear_dynamic_bodies(root: Node = null) -> int:
	var doomed: Array[LabBody] = []
	for body in _bodies:
		if not is_instance_valid(body):
			continue
		if body.body_type != LabBody.DYNAMIC:
			continue
		if root != null and not root.is_ancestor_of(body):
			continue
		doomed.append(body)

	for body in doomed:
		_detach_and_free(body)

	_prune_registry()
	return doomed.size()


## Удалить одно тело. Нужно для смены экспериментального объекта.
func remove_body(body: LabBody) -> void:
	if body == null or not is_instance_valid(body):
		return
	_detach_and_free(body)
	_prune_registry()


func _detach_and_free(body: LabBody) -> void:
	var parent := body.get_parent()
	if parent != null:
		parent.remove_child(body)
	body.queue_free()


func _prune_registry() -> void:
	var alive: Array[LabBody] = []
	for body in _bodies:
		if is_instance_valid(body) and body.is_inside_tree():
			alive.append(body)
	_bodies = alive


func get_body_count() -> int:
	return _bodies.size()


func get_dynamic_body_count() -> int:
	var count := 0
	for body in _bodies:
		if is_instance_valid(body) and body.body_type == LabBody.DYNAMIC:
			count += 1
	return count


func get_bodies() -> Array[LabBody]:
	return _bodies.duplicate()


func get_sim_time() -> float:
	return _sim_time


func get_step_count() -> int:
	return _step_count


## Время физического процесса, мс. Монитор стабильности показывает его
## как «Jolt».
func get_last_step_ms() -> float:
	return _last_step_ms


func get_average_step_ms() -> float:
	return _average_step_ms
