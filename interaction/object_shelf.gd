class_name ObjectShelf
extends Node3D

## Полка сменных образцов рядом со стендом. У каждого пресета есть свой слот:
## когда объект уходит в эксперимент, слот пустеет, а старый объект опыта
## возвращается в слот своего пресета. Поэтому инвентарь всегда согласован и
## подписи не переезжают между предметами.
##
## Стеллаж, подписи и индикаторы авторские (ObjectShelf.tscn). Код создаёт
## только динамические образцы — по одному LabBody на слот.

const SLOT_TOP_Y := 1.01

var _lab: LabWorld
var _slots: Array[Dictionary] = []


func setup(lab: LabWorld, empty_preset_ids: Array = []) -> void:
	if _lab != null:
		return
	_lab = lab

	var slots_root := get_node_or_null("Slots") as Node3D
	if slots_root == null:
		push_error("ObjectShelf: в сцене нет узла Slots")
		return

	for slot_node in slots_root.get_children():
		var preset_id := String(slot_node.name).trim_prefix("Slot_")
		if preset_id == String(slot_node.name):
			continue
		var preset := ExperimentCatalog.get_by_id(preset_id)
		if preset == null:
			continue
		var indicator := slot_node.get_node_or_null("Indicator") as MeshInstance3D
		if indicator != null and indicator.material_override != null:
			# Материалы индикаторов меняются на месте: не делим их между
			# экземплярами сцены.
			indicator.material_override = indicator.material_override.duplicate()
		var slot := {
			"preset_id": preset_id,
			"position": (slot_node as Node3D).position
				+ Vector3(0.0, SLOT_TOP_Y + preset.half_height() + 0.003, 0.0),
			
			"indicator": indicator,
			"body": null,
		}
		var index := _slots.size()
		_slots.append(slot)
		if not empty_preset_ids.has(preset_id):
			_fill_slot(index)


func get_body_count() -> int:
	var count := 0
	for slot in _slots:
		var body: LabBody = slot.get("body")
		if body != null and is_instance_valid(body):
			count += 1
	return count


func get_bodies() -> Array[LabBody]:
	var bodies: Array[LabBody] = []
	for slot in _slots:
		var body: LabBody = slot.get("body")
		if body != null and is_instance_valid(body):
			bodies.append(body)
	return bodies


func has_preset(preset_id: String) -> bool:
	var index := _slot_index(preset_id)
	if index < 0:
		return false
	var body: LabBody = _slots[index].get("body")
	return body != null and is_instance_valid(body)


## Забрать образец пресета. Тело удаляется, эксперимент создаст своё.
func take_preset(preset_id: String) -> Dictionary:
	var index := _slot_index(preset_id)
	if index < 0:
		return {}
	var slot := _slots[index]
	var body: LabBody = slot.get("body")
	if body == null or not is_instance_valid(body):
		return {}
	_lab.remove_body(body)
	slot["body"] = null
	_update_slot_indicator(index)
	return {"preset_id": preset_id, "slot": index}


func fill_preset(preset_id: String) -> bool:
	var index := _slot_index(preset_id)
	if index < 0:
		return false
	var slot := _slots[index]
	var body: LabBody = slot.get("body")
	if body != null and is_instance_valid(body):
		return false
	_fill_slot(index)
	return true


func find_slot_of(body: LabBody) -> int:
	if body == null:
		return -1
	for index in _slots.size():
		if _slots[index].get("body") == body:
			return index
	return -1


func body_preset_id(body: LabBody) -> String:
	var index := find_slot_of(body)
	if index < 0:
		return ""
	return str(_slots[index].get("preset_id", ""))


## Вернуть все тела на места. Вызывается по R в EXPLORE. Объект, ушедший в
## эксперимент, в списке полки уже отсутствует и остаётся на доске.
func reset_positions() -> void:
	for index in _slots.size():
		var slot := _slots[index]
		var body: LabBody = slot.get("body")
		if body == null or not is_instance_valid(body):
			continue
		var xform := Transform3D(Basis.IDENTITY, slot.get("position", Vector3.ZERO))
		body.teleport(global_transform * xform)
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.reset_physics_interpolation()


func _fill_slot(index: int) -> void:
	var slot := _slots[index]
	var preset := ExperimentCatalog.get_by_id(str(slot.get("preset_id", "")))
	var spec := ExperimentCatalog.make_spec(preset, preset.mass, preset.friction)
	spec.lock_angular_x = false
	spec.lock_angular_y = false
	spec.lock_angular_z = false
	var body := _lab.create_body(
		spec, self, Transform3D(Basis.IDENTITY, slot.get("position", Vector3.ZERO)),
		"Sample_%s" % preset.id
	)
	body.set_meta("preset_id", preset.id)
	slot["body"] = body
	_update_slot_indicator(index)


func _slot_index(preset_id: String) -> int:
	for index in _slots.size():
		if str(_slots[index].get("preset_id", "")) == preset_id:
			return index
	return -1


func _update_slot_indicator(index: int) -> void:
	if index < 0 or index >= _slots.size():
		return
	var indicator: MeshInstance3D = _slots[index].get("indicator")
	if indicator == null:
		return
	var material := indicator.material_override as StandardMaterial3D
	if material == null:
		return
	var filled := _slots[index].get("body") != null
	var color := Color(0.2, 0.7, 0.9) if filled else Color(0.65, 0.38, 0.12)
	material.albedo_color = color
	material.emission = color
	material.emission_energy_multiplier = 0.65 if filled else 0.45
