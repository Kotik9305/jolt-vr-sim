class_name ExperimentCatalog
extends RefCounted

## Каталог сменных брусков. Пресеты — ресурсы experiments/presets/*.tres,
## поэтому размер, масса, трение и цвет редактируются в инспекторе.
## Один и тот же список используют полка, панель WORK и опыт.

const DEFAULT_ID := "wood"

const PRESET_PATHS := [
	"res://experiments/presets/wood.tres",
	"res://experiments/presets/steel.tres",
	"res://experiments/presets/plastic.tres",
	"res://experiments/presets/stone.tres",
]

static var _presets: Array[ExperimentPreset] = []


static func all() -> Array[ExperimentPreset]:
	_ensure_built()
	return _presets.duplicate()


static func get_by_id(preset_id: String) -> ExperimentPreset:
	_ensure_built()
	for preset in _presets:
		if preset.id == preset_id:
			return preset
	return _presets[0]


## Готовое описание тела для конкретного материала. μ применяется и к бруску:
## эффективное трение Jolt для одинаковых поверхностей должно совпасть с μ.
static func make_spec(preset: ExperimentPreset, mass_override: float, mu: float) -> BodySpec:
	var spec := BodySpec.new()
	spec.body_type = LabBody.DYNAMIC
	spec.shape_type = LabBody.BOX
	spec.box_size = preset.size
	spec.mass_override = maxf(mass_override, 0.05)
	spec.friction = clampf(mu, 0.0, 1.0)
	spec.restitution = 0.0
	spec.linear_damping = 0.0
	spec.angular_damping = 0.05
	spec.continuous = true
	spec.color = preset.color
	spec.auto_visual = true
	# До пересечения датчика B брусок должен скользить, а не кувыркаться.
	spec.lock_angular_x = true
	spec.lock_angular_y = true
	spec.lock_angular_z = true
	return spec


static func _ensure_built() -> void:
	if not _presets.is_empty():
		return
	for path in PRESET_PATHS:
		var preset := load(path) as ExperimentPreset
		if preset == null:
			push_error("ExperimentCatalog: не удалось загрузить %s" % path)
			continue
		_presets.append(preset)
