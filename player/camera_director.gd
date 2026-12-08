class_name CameraDirector
extends Node

## Переключение FPS ↔ WORK со вспышкой затемнения. Камера — единственное,
## чем владеет этот класс; физика и эксперимент о режимах не знают.

signal mode_changed(mode: int)

enum Mode { EXPLORE, WORK }

var mode: Mode = Mode.EXPLORE

var _fps: FpsRig
var _orbit: OrbitRig
var _router: InputRouter
var _shell: LabShell
var _transitioning := false
var _tween_seq := 0
var _curred_tween: Tween


func setup(fps: FpsRig, orbit: OrbitRig, router: InputRouter, shell: LabShell) -> void:
	_fps = fps
	_orbit = orbit
	_router = router
	_shell = shell
	mode = Mode.EXPLORE
	_fps.set_active(true)
	_orbit.set_active(false)
	_router.set_mode(InputRouter.Mode.EXPLORE)
	_shell.set_explore_hud()


func is_work() -> bool:
	return mode == Mode.WORK


func is_transitioning() -> bool:
	return _transitioning


func enter_work(ws: Workstation) -> void:
	if _transitioning or mode == Mode.WORK or ws == null:
		return
	_start_transition()
	_shell.set_prompt("")
	var seq := _tween_seq
	var tween := create_tween()
	_curred_tween = tween
	tween.tween_method(Callable(_shell, "set_fade"), 0.0, 1.0, 0.12)
	tween.tween_callback(_apply_enter.bind(ws, seq))
	tween.tween_method(Callable(_shell, "set_fade"), 1.0, 0.0, 0.12)
	tween.finished.connect(_finish_transition.bind(seq))


func exit_work() -> void:
	if _transitioning or mode != Mode.WORK:
		return
	_start_transition()
	var seq := _tween_seq
	var tween := create_tween()
	_curred_tween = tween
	tween.tween_method(Callable(_shell, "set_fade"), 0.0, 1.0, 0.12)
	tween.tween_callback(_apply_exit.bind(seq))
	tween.tween_method(Callable(_shell, "set_fade"), 1.0, 0.0, 0.12)
	tween.finished.connect(_finish_transition.bind(seq))


func _start_transition() -> void:
	#Убираем предыдущий tween, если есть.
	if _curred_tween != null and _curred_tween.is_valid():
		_curred_tween.kill()
		
	_transitioning = true
	_tween_seq += 1
	_router.set_mode(InputRouter.Mode.UI)


func _apply_enter(ws: Workstation, seq: int) -> void:
	if seq != _tween_seq:
		return
	mode = Mode.WORK
	_fps.set_active(false)
	_orbit.activate(ws.get_focus_global(), ws.orbit_distance, ws.orbit_pitch_deg, _fps.global_position)
	_orbit.set_active(true)
	_router.set_mode(InputRouter.Mode.WORK)
	_shell.set_work_hud(ws.title, ws.subtitle, ws.get_panel_body())
	mode_changed.emit(mode)


func _apply_exit(seq: int) -> void:
	if seq != _tween_seq:
		return
	mode = Mode.EXPLORE
	_orbit.deactivate()
	_orbit.set_active(false)
	_fps.set_active(true)
	_router.set_mode(InputRouter.Mode.EXPLORE)
	_shell.set_explore_hud()
	mode_changed.emit(mode)


func _finish_transition(seq: int) -> void:
	
	if seq == _tween_seq:
		_transitioning = false
