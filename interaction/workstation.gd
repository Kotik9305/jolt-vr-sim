class_name Workstation
extends Node3D

## Рабочий стенд: стол, табличка, эксперимент, стрелки сил и 3D-экран с
## числами. Сама физика опыта живёт в InclineExperiment и о камере не знает.
##
## Геометрия стенда — обычные узлы Workstation.tscn. setup() только связывает
## подсцены и передаёт им мир; ничего не строит.

@export var title := "Наклонная плоскость"
@export var subtitle := "Опыт с бруском"
@export var focus_height := 1.35
@export var focus_offset_x := 0.05
@export var orbit_distance := 3.2
@export var orbit_pitch_deg := 18.0

var experiment: InclineExperiment
var force_visual: ForceVisual
var force_display: ForceDisplay

var _lab: LabWorld


func setup(lab: LabWorld) -> void:
	if _lab != null:
		return
	_lab = lab
	experiment = $InclineExperiment as InclineExperiment
	force_display = $ForceDisplay as ForceDisplay
	force_visual = $ForceVisual as ForceVisual

	var _sign_label := get_node_or_null("Sign") as Label3D
	if sign != null:
		_sign_label.text = "%s\n%s" % [title, subtitle]

	experiment.setup(lab)
	force_display.setup(experiment)
	force_visual.setup(experiment)


func set_work_active(active: bool) -> void:
	if force_visual != null:
		force_visual.set_active(active)


func get_focus_global() -> Vector3:
	return to_global(Vector3(focus_offset_x, focus_height, 0.0))


## Текст для панели WORK до первого обновления из LabMain.
func get_panel_body() -> String:
	if experiment != null:
		return experiment.get_result_text()
	return "Стенд в разработке."


## Ближайший стенд-предок узла, по которому попал луч. Так подсказка
## работает и по столешнице, и по ножке, не требуя невидимых коллайдеров.
static func find_from_node(node: Node) -> Workstation:
	var current := node
	while current != null:
		if current is Workstation:
			return current as Workstation
		current = current.get_parent()
	return null
