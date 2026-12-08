class_name ExperimentPreset
extends Resource

## Описание сменного тела для наклонной плоскости. Пока все пресеты — боксы:
## для них формула скольжения a = g(sin α − μ cos α) остаётся точной.
## Пресет не создаёт тела сам: этим занимается ExperimentCatalog + BodyFactory.
##
## Пресеты лежат в experiments/presets/*.tres и редактируются в инспекторе.

@export var id := ""
@export var title := ""
@export var short_title := ""
@export var size := Vector3(0.18, 0.12, 0.16)
@export var mass := 2.0
@export_range(0.0, 1.0, 0.01) var friction := 0.20
@export var color := Color(0.9, 0.55, 0.22)


func half_height() -> float:
	return size.y * 0.5


func half_length_x() -> float:
	return size.x * 0.5
