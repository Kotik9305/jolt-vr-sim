class_name InclineExperiment
extends Node3D

## Эксперимент «брусок на наклонной плоскости».
##
## Геометрия задана в локальных координатах наклонного узла: X — вверх по
## плоскости, Y — нормаль к ней. Сам узел (`_pivot`) поворачивается на угол α,
## поэтому доска, брусок и фотогейты всегда остаются на одной линии.
##
## Измерение: брусок стартует из состояния покоя у фотогейта A, пересекает
## фотогейт B на расстоянии s. Время t измеряется по шагам LabWorld, ускорение
## считается как a = 2s/t² и сравнивается с a = g(sin α − μ cos α).
##
## Датчики A и B можно двигать независимо: A задаёт точку старта и упор, B —
## конец измерительной базы. Сменный брусок берётся из ExperimentCatalog,
## а после датчика B угловые блокировки снимаются, чтобы объект естественно
## упал в лоток, а не застыл наклонённым.
##
## Эксперимент не читает ввод и не знает про UI: LabMain вызывает start_run(),
## reset_run() и set_*(), а результат забирает через геттеры.

signal state_changed
signal measurement_ready
signal recording_finished
signal replay_mode_changed(active: bool)

enum State { IDLE, RUNNING, FINISHED }

const STOPPER_GAP := 0.001
const CLEARANCE := 0.001
const DEFAULT_ANGLE := 20.0
const MIN_ANGLE := 15.0
const MAX_ANGLE := 60.0
const DEFAULT_START_X := 1.17
const DEFAULT_GATE_B_X := 0.62
const SENSOR_A_MIN := 0.58
const SENSOR_A_MAX := 1.25
const SENSOR_B_MIN := 0.18
const SENSOR_B_MAX := 1.10
const MIN_GATE_DISTANCE := 0.20
const MU_MIN := 0.0
const MU_MAX := 0.60
const MASS_MIN := 0.10
const MASS_MAX := 10.0
const MAX_RUN_TIME := 8.0
const POST_RUN_RECORD := 2.4
const MIN_RECORD_TIME := 1.2

var state: State = State.IDLE
var angle_deg := DEFAULT_ANGLE
var preset_id := ExperimentCatalog.DEFAULT_ID
var mu := 0.20
var mass := 2.0

var block: LabBody
var recorder := RunRecorder.new()

@onready var _pivot: Node3D = $InclinePivot
@onready var board: StaticBody3D = $InclinePivot/InclineBoard
@onready var _stopper: StaticBody3D = $InclinePivot/InclineStopper
@onready var _gate_a: Node3D = $InclinePivot/GateA
@onready var _gate_b: Node3D = $InclinePivot/GateB

var _preset: ExperimentPreset
var _lab: LabWorld
var _pivot_statics: Array[StaticBody3D] = []
var _board_length := 1.35
var _stopper_size := Vector3(0.03, 0.10, 0.24)
var _start_x := DEFAULT_START_X
var _gate_b_x := DEFAULT_GATE_B_X
var _stopper_x := 0.0
var _stopper_local := Vector3.ZERO
var _last_x := 0.0
var _elapsed := 0.0
var _run_time := 0.0
var _measured_acceleration := 0.0
var _failed := false
## Первый stepped после старта ещё показывает стартовую позу: его пропускаем,
## чтобы время совпадало с состоянием после шага физики.
var _skip_next_step := false

var _recording := false
var _record_elapsed := 0.0
var _finish_record_until := 0.0

var _replay_active := false
var _replay_playing := false
var _replay_time := 0.0
var _replay_index := 0


func setup(lab: LabWorld) -> void:
	if _lab != null:
		return
	_lab = lab
	_preset = ExperimentCatalog.get_by_id(preset_id)
	if _preset == null:
		push_error("InclineExperiment: неизвестный пресет %s" % preset_id)
		return

	mu = clampf(_preset.friction, MU_MIN, MU_MAX)
	mass = clampf(_preset.mass, MASS_MIN, MASS_MAX)
	_read_authored_geometry()

	_start_x = _clamped_sensor_a(_gate_a.position.x)
	_gate_b_x = _clamped_sensor_b(_gate_b.position.x)
	_stopper_x = _stopper_x_for(_start_x)
	_pivot.rotation.z = deg_to_rad(angle_deg)

	_pivot_statics.clear()
	_pivot_statics.append(board)
	_pivot_statics.append(_stopper)
	for body in _pivot_statics:
		if body.physics_material_override != null:
			body.physics_material_override = body.physics_material_override.duplicate()

	_apply_friction()
	_build_block()
	_sync_pivot_bodies()
	_refresh_sensor_visuals()
	_reset_state(true)
	_lab.stepped.connect(_on_stepped)


## Размеры берём из авторских коллайдеров, а не из констант: изменение
## доски или упора в редакторе сразу согласует пределы датчиков.
func _read_authored_geometry() -> void:
	var board_shape := board.get_node("CollisionShape3D").shape as BoxShape3D
	if board_shape != null:
		_board_length = board_shape.size.x * board.scale.x
	var stopper_shape := _stopper.get_node("CollisionShape3D").shape as BoxShape3D
	if stopper_shape != null:
		_stopper_size = stopper_shape.size * _stopper.scale


func set_angle_deg(value: float) -> void:
	if not _can_change_setup():
		return
	var next := clampf(value, MIN_ANGLE, MAX_ANGLE)
	if is_equal_approx(next, angle_deg):
		return
	angle_deg = next
	_pivot.rotation.z = deg_to_rad(angle_deg)
	# Поворот родителя не двигает тела-дети — переставляем статику вручную.
	_sync_pivot_bodies()
	_reset_state(true)
	state_changed.emit()


func set_mu(value: float) -> void:
	if not _can_change_setup():
		return
	var next := clampf(value, MU_MIN, MU_MAX)
	if is_equal_approx(next, mu):
		return
	mu = next
	_apply_friction()
	_reset_state(true)
	state_changed.emit()


func set_mass(value: float) -> void:
	if not _can_change_setup():
		return
	var next := clampf(value, MASS_MIN, MASS_MAX)
	if is_equal_approx(next, mass):
		return
	mass = next
	if block != null and is_instance_valid(block):
		block.set_mass_data(mass, Vector3.ZERO)
		block.wake()
	_reset_state(true)
	state_changed.emit()


## Положение датчика A (точка старта). Датчик B при этом не двигается.
func set_sensor_a(value: float) -> void:
	if not _can_change_setup():
		return
	var next := clampf(value, SENSOR_A_MIN, _sensor_a_max())
	next = clampf(next, _gate_b_x + MIN_GATE_DISTANCE, _sensor_a_max())
	if is_equal_approx(next, _start_x):
		return
	_start_x = next
	_stopper_x = _stopper_x_for(_start_x)
	_refresh_sensor_visuals()
	_reset_state(true)
	state_changed.emit()


## Положение датчика B (конец измерительной базы). Датчик A не двигается.
func set_sensor_b(value: float) -> void:
	if not _can_change_setup():
		return
	var next := clampf(value, SENSOR_B_MIN, minf(SENSOR_B_MAX, _start_x - MIN_GATE_DISTANCE))
	if is_equal_approx(next, _gate_b_x):
		return
	_gate_b_x = next
	_refresh_sensor_visuals()
	_reset_state(true)
	state_changed.emit()


## Сменить объект, создав новое тело. Старое удаляется из мира. Полка
## использует этот же путь и отдельно поддерживает инвентарь пресетов.
func replace_with_preset(new_preset_id: String) -> bool:
	if not _can_change_setup():
		return false
	if new_preset_id == preset_id:
		return false
	var preset := ExperimentCatalog.get_by_id(new_preset_id)
	if preset == null:
		return false
	_remove_block()
	_preset = preset
	preset_id = preset.id
	mu = clampf(preset.friction, MU_MIN, MU_MAX)
	mass = clampf(preset.mass, MASS_MIN, MASS_MAX)
	_start_x = clampf(_start_x, SENSOR_A_MIN, _sensor_a_max())
	_gate_b_x = clampf(_gate_b_x, SENSOR_B_MIN, _start_x - MIN_GATE_DISTANCE)
	_stopper_x = _stopper_x_for(_start_x)
	_apply_friction()
	_build_block()
	_refresh_sensor_visuals()
	_reset_state(true)
	state_changed.emit()
	return true


func start_run() -> void:
	if state == State.RUNNING or _replay_active:
		return
	_reset_state(true)
	# Убираем упор под доску и прячем его: брусок больше ничто не держит.
	_stopper.visible = false
	_stopper_local = Vector3(_stopper_x, -0.45, 0.0)
	_stopper.global_transform = _pivot.global_transform * Transform3D(
		Basis.IDENTITY, _stopper_local
	)
	_stopper.set_meta("pivot_local", Transform3D(Basis.IDENTITY, _stopper_local))
	_elapsed = 0.0
	_record_elapsed = 0.0
	_finish_record_until = 0.0
	_recording = true
	_skip_next_step = true
	recorder.start(0.0, block.global_transform)
	state = State.RUNNING
	state_changed.emit()


func reset_run() -> void:
	if _replay_active:
		_leave_replay_state()
	_reset_state(true)
	state_changed.emit()


func is_running() -> bool:
	return state == State.RUNNING


func is_replay_active() -> bool:
	return _replay_active


func is_replay_playing() -> bool:
	return _replay_playing


func get_state_name() -> String:
	if _replay_active:
		return "replay"
	match state:
		State.IDLE:
			return "idle"
		State.RUNNING:
			return "running"
		_:
			return "failed" if _failed else "finished"


func get_run_time() -> float:
	return _run_time


func get_measured_acceleration() -> float:
	return _measured_acceleration


func get_gate_distance() -> float:
	return maxf(_start_x - _gate_b_x, 0.0)


func get_theoretical_acceleration() -> float:
	var snapshot := ForceModel.compute(angle_deg, mass, mu, _pivot.global_transform.basis)
	return float(snapshot.get("acceleration", 0.0))


func get_error_percent() -> float:
	var theory := get_theoretical_acceleration()
	if theory <= 0.0001 or _measured_acceleration <= 0.0001:
		return 0.0
	return (_measured_acceleration - theory) / theory * 100.0


func get_start_x() -> float:
	return _start_x


func get_gate_b_x() -> float:
	return _gate_b_x


func get_start_world() -> Vector3:
	if _preset == null:
		return global_position
	return _pivot.global_transform * Vector3(
		_start_x, _preset.half_height() + CLEARANCE, 0.0
	)


func is_near_start(world_point: Vector3, radius := 0.45) -> bool:
	return world_point.distance_to(get_start_world()) <= radius


func get_sensor_a_limits() -> Vector2:
	return Vector2(SENSOR_A_MIN, _sensor_a_max())


func get_sensor_b_limits() -> Vector2:
	return Vector2(SENSOR_B_MIN, minf(SENSOR_B_MAX, _start_x - MIN_GATE_DISTANCE))


func get_status_text() -> String:
	if _replay_active:
		return "Просмотр записи: %d / %d" % [_replay_index + 1, recorder.frame_count()]
	match state:
		State.IDLE:
			return "Готов к запуску"
		State.RUNNING:
			return "Идёт измерение…"
		_:
			return "Опыт не удался" if _failed else "Измерение готово"


func get_result_text() -> String:
	var title := _preset.title if _preset != null else "объект"
	if _replay_active:
		return "Объект: %s\nЗапись: %d кадров, t = %.3f с\nКадр %d из %d" % [
			title, recorder.frame_count(), _replay_time,
			_replay_index + 1, recorder.frame_count(),
		]
	if state == State.IDLE:
		return "Объект: %s\ns = %.2f м   μ = %.2f\nЗапустите опыт: брусок пройдёт A → B." % [
			title, get_gate_distance(), mu,
		]
	if state == State.RUNNING:
		return "Объект: %s\ns = %.2f м   μ = %.2f\nA → B, идёт измерение…" % [
			title, get_gate_distance(), mu,
		]
	if _failed:
		return "Объект: %s\nБрусок не дошёл до фотогейта B.\nПроверьте угол наклона и трение." % title
	return "Объект: %s\ns = %.2f м   μ = %.2f\nt = %.3f с\na = %.2f м/с²\na теор. = %.2f м/с²\nошибка = %+.1f %%" % [
		title, get_gate_distance(), mu, _run_time, _measured_acceleration,
		get_theoretical_acceleration(), get_error_percent(),
	]


func get_force_snapshot() -> Dictionary:
	if _pivot == null:
		return {}
	var snapshot := ForceModel.compute(angle_deg, mass, mu, _pivot.global_transform.basis)
	var label := "УПОР"
	if _replay_active:
		label = "ПОВТОР"
	elif state == State.RUNNING:
		label = "ДВИЖЕНИЕ"
	elif state == State.FINISHED:
		label = "ЛОТОК"
	snapshot["state_label"] = label
	snapshot["state_name"] = get_state_name()
	snapshot["show_forces"] = state != State.FINISHED or _replay_active
	if _replay_active:
		snapshot["show_forces"] = true
	return snapshot


func get_force_summary() -> String:
	return ForceModel.format_summary(get_force_snapshot())


func get_replay_info() -> Dictionary:
	return {
		"active": _replay_active,
		"playing": _replay_playing,
		"has_frames": recorder.has_frames(),
		"recording": _recording,
		"count": recorder.frame_count(),
		"duration": recorder.get_duration(),
		"index": _replay_index,
		"time": _replay_time,
	}


func start_replay() -> bool:
	if not recorder.has_frames() or state == State.RUNNING or _recording:
		return false
	if _replay_active:
		return true
	_replay_active = true
	_replay_playing = false
	_replay_time = 0.0
	_replay_index = 0
	block.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_apply_replay_transform(recorder.get_transform(0))
	replay_mode_changed.emit(true)
	state_changed.emit()
	return true


func toggle_replay_playback() -> void:
	if not _replay_active:
		start_replay()
		return
	if _replay_playing:
		_replay_playing = false
		return
	if _replay_time >= recorder.get_duration() - 0.0005:
		_replay_time = 0.0
		_replay_index = 0
		_apply_replay_transform(recorder.get_transform(0))
	_replay_playing = true


func advance_replay(delta: float) -> void:
	if not _replay_active or not _replay_playing:
		return
	_replay_time += delta
	var duration := recorder.get_duration()
	if _replay_time >= duration:
		_replay_time = duration
		_replay_playing = false
		_replay_index = maxi(recorder.frame_count() - 1, 0)
		_apply_replay_transform(recorder.get_transform(_replay_index))
		return
	var sample := recorder.sample_at(_replay_time)
	_replay_index = int(sample.get("index", 0))
	_apply_replay_transform(sample.get("transform", Transform3D.IDENTITY))


func set_replay_frame(index: int) -> void:
	if not _replay_active:
		return
	_replay_playing = false
	_replay_index = clampi(index, 0, maxi(recorder.frame_count() - 1, 0))
	_replay_time = recorder.get_time(_replay_index)
	_apply_replay_transform(recorder.get_transform(_replay_index))


func step_replay(delta_frames: int) -> void:
	if not _replay_active:
		if not start_replay():
			return
	set_replay_frame(_replay_index + delta_frames)


## Выйти из просмотра, вернув брусок на старт, но сохранив запись: её можно
## открыть снова, пока не начат новый прогон или не сброшены настройки.
func exit_replay() -> void:
	if not _replay_active:
		return
	_leave_replay_state()
	_reset_state(false)
	state_changed.emit()


func _leave_replay_state() -> void:
	_replay_active = false
	_replay_playing = false
	_replay_time = 0.0
	_replay_index = 0
	if block != null and is_instance_valid(block):
		block.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	replay_mode_changed.emit(false)


func _apply_replay_transform(xform: Transform3D) -> void:
	if block == null or not is_instance_valid(block):
		return
	block.teleport(xform)
	block.linear_velocity = Vector3.ZERO
	block.angular_velocity = Vector3.ZERO
	


func _on_stepped(delta: float) -> void:
	if _skip_next_step:
		_skip_next_step = false
		return

	if _recording:
		_record_elapsed += delta
		recorder.capture(_record_elapsed, block.global_transform)
		if state == State.FINISHED and (
			_record_elapsed >= _finish_record_until
			or _record_elapsed >= RunRecorder.MAX_SECONDS
		):
			_recording = false
			recording_finished.emit()

	if state != State.RUNNING:
		return

	_elapsed += delta
	var x := block.position.x
	if x < -0.5 or block.position.y < -0.5:
		_finish_failed()
		return
	if x <= _gate_b_x:
		var traveled := _last_x - x
		var frac := 0.0
		if traveled > 0.000001:
			frac = clampf((_last_x - _gate_b_x) / traveled, 0.0, 1.0)
		var measured_time := _elapsed - delta + frac * delta
		if measured_time > 0.01:
			_run_time = measured_time
			_measured_acceleration = 2.0 * get_gate_distance() / (measured_time * measured_time)
			_failed = false
			state = State.FINISHED
			_finish_record_until = maxf(_record_elapsed + POST_RUN_RECORD, MIN_RECORD_TIME)
			# После датчика B измерение уже состоялось: пусть объект свободно
			# кувыркается и падает в лоток, а не застывает под углом доски.
			_unlock_angular()
			state_changed.emit()
			measurement_ready.emit()
			return
	_last_x = x
	if _elapsed >= MAX_RUN_TIME:
		_finish_failed()


func _finish_failed() -> void:
	_run_time = 0.0
	_measured_acceleration = 0.0
	_failed = true
	state = State.FINISHED
	_finish_record_until = maxf(_record_elapsed + POST_RUN_RECORD, MIN_RECORD_TIME)
	_unlock_angular()
	state_changed.emit()


func _reset_state(clear_recording: bool) -> void:
	state = State.IDLE
	_failed = false
	_elapsed = 0.0
	_run_time = 0.0
	_measured_acceleration = 0.0
	_last_x = _start_x
	_skip_next_step = true
	_place_block_at_start()
	_restore_stopper()
	_lock_angular()
	_refresh_sensor_visuals()
	if clear_recording:
		_recording = false
		_record_elapsed = 0.0
		_finish_record_until = 0.0
		recorder.clear()


func _place_block_at_start() -> void:
	if block == null or _preset == null:
		return
	var local := Transform3D(
		Basis.IDENTITY,
		Vector3(_start_x, _preset.half_height() + CLEARANCE, 0.0)
	)
	block.teleport(_pivot.global_transform * local)
	block.linear_velocity = Vector3.ZERO
	block.angular_velocity = Vector3.ZERO
	block.reset_physics_interpolation()


func _restore_stopper() -> void:
	if _stopper == null:
		return
	_stopper.visible = true
	_stopper_local = Vector3(_stopper_x, _stopper_size.y * 0.5, 0.0)
	_stopper.global_transform = _pivot.global_transform * Transform3D(
		Basis.IDENTITY, _stopper_local
	)
	_stopper.set_meta("pivot_local", Transform3D(Basis.IDENTITY, _stopper_local))


func _lock_angular() -> void:
	if block == null or not is_instance_valid(block):
		return
	block.lock_angular_x = true
	block.lock_angular_y = true
	block.lock_angular_z = true
	block.wake()


func _unlock_angular() -> void:
	if block == null or not is_instance_valid(block):
		return
	block.lock_angular_x = false
	block.lock_angular_y = false
	block.lock_angular_z = false
	block.wake()


func _apply_friction() -> void:
	if board != null and is_instance_valid(board):
		var material := board.physics_material_override
		if material == null:
			material = PhysicsMaterial.new()
			board.physics_material_override = material
		material.friction = mu
	if block != null and is_instance_valid(block):
		block.friction = mu
		block.wake()


func _can_change_setup() -> bool:
	return _lab != null and state != State.RUNNING and not _replay_active


func _sensor_a_max() -> float:
	return minf(SENSOR_A_MAX, _board_length - _preset.half_length_x() - 0.012)


func _clamped_sensor_a(value: float) -> float:
	return clampf(value, SENSOR_A_MIN, _sensor_a_max())


func _clamped_sensor_b(value: float) -> float:
	return clampf(value, SENSOR_B_MIN, minf(SENSOR_B_MAX, _start_x - MIN_GATE_DISTANCE))


func _stopper_x_for(start_x: float) -> float:
	return start_x - _preset.half_length_x() - _stopper_size.x * 0.5 - STOPPER_GAP


func _refresh_sensor_visuals() -> void:
	if _gate_a != null:
		_gate_a.position.x = _start_x
		_gate_b.position.x = _gate_b_x
		_refresh_gate_heights()
		_restore_stopper()


func _refresh_gate_heights() -> void:
	if _preset == null:
		return
	var beam_y := _preset.half_height() + 0.004
	for gate in [_gate_a, _gate_b]:
		if gate == null:
			continue
		var beam := gate.get_node_or_null("Beam") as MeshInstance3D
		if beam != null:
			beam.position.y = beam_y


func _sync_pivot_bodies() -> void:
	for body in _pivot_statics:
		if body != null and is_instance_valid(body):
			var local: Transform3D = body.get_meta("pivot_local", body.transform)
			body.global_transform = _pivot.global_transform * local


func _remove_block() -> void:
	if block != null and is_instance_valid(block):
		_lab.remove_body(block)
		block = null


func _build_block() -> void:
	if _preset == null:
		return
	var spec := ExperimentCatalog.make_spec(_preset, mass, mu)
	block = _lab.create_body(
		spec,
		_pivot,
		Transform3D(
			Basis.IDENTITY,
			Vector3(_start_x, _preset.half_height() + CLEARANCE, 0.0)
		),
		"InclineBlock"
	)
	block.set_meta("preset_id", preset_id)
