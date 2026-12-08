class_name ForceDisplay
extends Node3D

## Мини-экран на стенде: крупные цифры сил рядом с наклонной плоскостью.
## Это не CanvasLayer, а настоящий 3D-экран, поэтому он виден в орбитальной
## камере и на скриншотах. Текст обновляется редко (5 раз в секунду), чтобы
## Label3D не перестраивал глифы каждый кадр.
##
## Корпус экрана и подписи — авторские узлы ForceDisplay.tscn; скрипт только
## обновляет две строки текста.

const REFRESH_INTERVAL := 0.18

@onready var _body_label: Label3D = $ScreenValues
@onready var _state_label: Label3D = $ScreenState

var _experiment: InclineExperiment
var _accum := REFRESH_INTERVAL
var _last_text := ""
var _last_state := ""


func setup(experiment: InclineExperiment) -> void:
	_experiment = experiment
	_refresh()


func _process(delta: float) -> void:
	if _experiment == null:
		return
	_accum += delta
	if _accum < REFRESH_INTERVAL:
		return
	_accum = 0.0
	_refresh()


func _refresh() -> void:
	if _experiment == null or _body_label == null:
		return
	var snapshot := _experiment.get_force_snapshot()
	var state_label := str(snapshot.get("state_label", "—"))
	if _experiment.state == InclineExperiment.State.FINISHED and not _experiment.is_replay_active():
		state_label = "ОБЪЕКТ В ЛОТКЕ"
	var text := ForceModel.format_screen_lines(snapshot)
	if text != _last_text:
		_last_text = text
		_body_label.text = text
	if state_label != _last_state:
		_last_state = state_label
		_state_label.text = state_label
	var color := Color(0.68, 0.9, 1.0)
	if _experiment.is_replay_active():
		color = Color(0.55, 1.0, 0.7)
	elif _experiment.is_running():
		color = Color(1.0, 0.78, 0.36)
	elif _experiment.state == InclineExperiment.State.FINISHED:
		color = Color(0.62, 0.82, 0.95)
	_state_label.modulate = color
