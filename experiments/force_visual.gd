class_name ForceVisual
extends Node3D

## Стрелки сил, привязанные к экспериментальному телу. Геометрия не участвует
## в физике: это только визуализация векторов из ForceModel. В режиме WORK
## стрелки обновляются на частоте рендера и остаются на объекте даже во время
## покадрового повтора.
##
## Четыре стрелки — авторские узлы ForceVisual.tscn. Скрипт лишь находит их
## части и двигает по векторам сил.

const MAX_LENGTH := 0.52
const MIN_LENGTH := 0.06
const HEAD_LENGTH := 0.055
const LABEL_OFFSET := 0.035

const ACTION_KEYS := ["gravity", "normal", "friction", "net"]
const ACTION_CAPTIONS := ["mg", "N", "Fтр", "F"]

var _experiment: InclineExperiment
var _actions: Array[Dictionary] = []
var _active := false


func setup(experiment: InclineExperiment) -> void:
	_experiment = experiment
	_actions.clear()
	for index in ACTION_KEYS.size():
		_actions.append(_make_action(ACTION_KEYS[index], ACTION_CAPTIONS[index]))
	set_active(false)


func set_active(value: bool) -> void:
	_active = value
	visible = value


func is_active() -> bool:
	return _active


func _process(_delta: float) -> void:
	if not _active or _experiment == null or _experiment.block == null:
		return
	if not is_instance_valid(_experiment.block):
		return
	var snapshot := _experiment.get_force_snapshot()
	if snapshot.is_empty() or not bool(snapshot.get("show_forces", false)):
		visible = false
		return
	visible = true

	var origin := _experiment.block.global_position
	var weight := float(snapshot.get("weight", 1.0))
	var reference := maxf(weight, 1.0)
	_update_arrow("gravity", origin, snapshot.get("weight_vec", Vector3.ZERO), reference,
		"mg %.1f Н" % float(snapshot.get("weight", 0.0)))
	_update_arrow("normal", origin, snapshot.get("normal_vec", Vector3.ZERO), reference,
		"N %.1f Н" % float(snapshot.get("normal", 0.0)))
	_update_arrow("friction", origin, snapshot.get("friction_vec", Vector3.ZERO), reference,
		"Fтр %.1f Н" % float(snapshot.get("friction", 0.0)))
	_update_arrow("net", origin, snapshot.get("net_free_vec", Vector3.ZERO), reference,
		"F %.1f Н" % float(snapshot.get("net_free", 0.0)))


func _make_action(key: String, caption: String) -> Dictionary:
	var root := get_node_or_null("Arrow_%s" % key) as Node3D
	if root == null:
		return {}
	return {
		"key": key,
		"root": root,
		"shaft": root.get_node_or_null("Shaft") as MeshInstance3D,
		"head": root.get_node_or_null("Head") as MeshInstance3D,
		"label": root.get_node_or_null("Label") as Label3D,
		"caption": caption,
		"last_length": -1.0,
		"last_text": "",
	}


func _update_arrow(
	key: String,
	origin: Vector3,
	force_vec: Vector3,
	reference_force: float,
	caption: String
) -> void:
	var action := _find_action(key)
	if action.is_empty():
		return
	var root: Node3D = action.get("root")
	var shaft: MeshInstance3D = action.get("shaft")
	var head: MeshInstance3D = action.get("head")
	var label: Label3D = action.get("label")
	var length := 0.0
	if force_vec.length_squared() > 0.000001:
		length = clampf(force_vec.length() / reference_force * MAX_LENGTH, MIN_LENGTH, MAX_LENGTH)

	if length <= 0.001:
		root.visible = false
		return
	root.visible = true
	root.global_transform = Transform3D(
		Basis(Quaternion(Vector3.UP, force_vec.normalized())),
		origin
	)
	var shaft_length := maxf(length - HEAD_LENGTH, 0.012)
	shaft.position = Vector3(0.0, shaft_length * 0.5, 0.0)
	shaft.scale = Vector3(1.0, shaft_length, 1.0)
	head.position = Vector3(0.0, shaft_length + HEAD_LENGTH * 0.5, 0.0)
	label.position = Vector3(0.0, length + LABEL_OFFSET, 0.0)
	if action.get("last_text", "") != caption:
		label.text = caption
		action["last_text"] = caption
	


func _find_action(key: String) -> Dictionary:
	for action in _actions:
		if action.get("key", "") == key:
			return action
	return {}
