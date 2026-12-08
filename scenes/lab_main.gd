extends Node3D

## Оркестратор лаборатории. Единственное место, где задан порядок кадра:
##   ввод → движение → захват → шаг физики → интерфейс.
##
## Сама сцена собрана в lab.tscn из обычных подсцен. LabMain только связывает
## авторские узлы, создаёт данные опыта и управляет режимами.

const INTERACT_REACH := 3.2

## Полка стоит справа от стенда, лицом к игроку. Образец, отпущенный рядом
## с датчиком A, автоматически занимает место бруска в эксперименте.
const SHELF_DROP_RADIUS := 0.6
const READOUT_INTERVAL := 0.15

@onready var _lab: LabWorld = $LabWorld
@onready var _shell: LabShell = $LabShell
@onready var _workstation: Workstation = $LabWorld/BodyRoot/Workstations/InclineStand
@onready var _shelf: ObjectShelf = $LabWorld/BodyRoot/ObjectShelf
@onready var _sandbox: Sandbox = $LabWorld/BodyRoot/SandboxRoot
@onready var _fps: FpsRig = $LabWorld/BodyRoot/Player
@onready var _orbit: OrbitRig = $OrbitRig
@onready var _router: InputRouter = $InputRouter
@onready var _director: CameraDirector = $CameraDirector

var _grab := GrabController.new()
var _pointer := Pointer.new()

var _look_body: LabBody
var _grab_candidate: LabBody
var _look_workstation: Workstation
var _menu_open := false
var _readout_accum := 0.0
var _last_replay_index := -1


func _ready() -> void:
	if _lab == null or _shell == null:
		push_error("LabMain: в сцене нет LabWorld или LabShell")
		return

	_lab.apply_settings()
	_setup_workstation()
	_setup_shelf()
	_setup_player()
	_setup_interaction()
	_connect_ui()
	_shell.bind_debug_monitor(_lab)

	_shell.set_explore_hud()
	_shell.set_prompt("")


## Обзор — на частоте рендера: при 144/180 Гц камера не должна ждать
## физический тик 60 Гц. Движение и физика остаются в _physics_process.
func _process(delta: float) -> void:
	if _lab == null or _router == null or _director == null:
		return
	var look := _router.consume_look()
	if _menu_open or _director.is_transitioning():
		return
	if _director.is_work():
		_orbit.apply_look(look)
		_orbit.update_camera(delta)
		_update_work_readouts(delta)
	else:
		_fps.apply_look(look)


## Панель и 3D-экран обновляются чаще, чем меняется состояние опыта, но реже
## кадра: перестройка Label3D на 180 Гц заметно дороже самой физики Jolt.
func _update_work_readouts(delta: float) -> void:
	var experiment := _get_experiment()
	if experiment == null:
		return
	if experiment.is_replay_playing():
		experiment.advance_replay(delta)
	_readout_accum += delta
	if _readout_accum < READOUT_INTERVAL:
		return
	_readout_accum = 0.0
	if _shell == null:
		return
	_shell.update_experiment_forces(experiment.get_force_summary())
	var replay_info := experiment.get_replay_info()
	if bool(replay_info.get("active", false)):
		var replay_index := int(replay_info.get("index", -1))
		if replay_index != _last_replay_index:
			_last_replay_index = replay_index
			_shell.update_experiment_readout(
				experiment.get_status_text(), experiment.get_result_text()
			)
	if bool(replay_info.get("recording", false)) \
		or bool(replay_info.get("active", false)) \
		or bool(replay_info.get("has_frames", false)):
		_shell.update_replay(replay_info)


func _physics_process(delta: float) -> void:
	if _router == null:
		return
	_router.poll()

	if _menu_open or _director.is_transitioning():
		return

	if not _director.is_work():
		_fps.move(_router.move_axis, _router.run_held, delta)
		_update_target()
		var held_before := _grab.held
		_grab.update(_pointer, _router.grab_held)
		if held_before != null and is_instance_valid(held_before) and not _grab.is_holding():
			_on_grab_released(held_before)
		_update_prompt()

	# Физику шагает Godot/Jolt. LabWorld только шлёт stepped и ведёт счётчики.


func _get_experiment() -> InclineExperiment:
	if _workstation == null:
		return null
	return _workstation.experiment


func _setup_workstation() -> void:
	_workstation.setup(_lab)
	if _workstation.experiment != null:
		_workstation.experiment.state_changed.connect(_on_experiment_state_changed)
		_workstation.experiment.measurement_ready.connect(_on_experiment_state_changed)
		_workstation.experiment.recording_finished.connect(_on_experiment_state_changed)
		_workstation.experiment.replay_mode_changed.connect(_on_replay_mode_changed)


func _setup_shelf() -> void:
	var occupied: Array = []
	var experiment := _get_experiment()
	if experiment != null:
		occupied.append(experiment.preset_id)
	_shelf.setup(_lab, occupied)


func _setup_player() -> void:
	_fps.spawn_at(_fps.global_position, 0.0)
	_pointer.exclude_rids = [_fps.get_rid()]

	_director.setup(_fps, _orbit, _router, _shell)
	_director.mode_changed.connect(_on_mode_changed)


func _setup_interaction() -> void:
	_grab.setup(_lab)
	_router.interact_pressed.connect(_on_interact)
	_router.cancel_pressed.connect(_on_cancel)
	_router.reset_pressed.connect(_on_reset)
	_router.zoom_requested.connect(_on_zoom)
	_router.debug_toggle_pressed.connect(_on_debug_toggle)
	_router.vsync_toggle_pressed.connect(_on_vsync_toggle)


func _connect_ui() -> void:
	_shell.work_exit_requested.connect(_on_work_exit_requested)
	_shell.continue_requested.connect(_close_menu)
	_shell.reset_requested.connect(_reset_sandbox)
	_shell.quit_requested.connect(func() -> void: get_tree().quit())
	_shell.experiment_angle_changed.connect(_on_experiment_angle_changed)
	_shell.experiment_object_changed.connect(_on_experiment_object_changed)
	_shell.experiment_mu_changed.connect(_on_experiment_mu_changed)
	_shell.experiment_mass_changed.connect(_on_experiment_mass_changed)
	_shell.experiment_sensor_a_changed.connect(_on_experiment_sensor_a_changed)
	_shell.experiment_sensor_b_changed.connect(_on_experiment_sensor_b_changed)
	_shell.experiment_start_requested.connect(_on_experiment_start_requested)
	_shell.experiment_reset_requested.connect(_on_experiment_reset_requested)
	_shell.experiment_replay_requested.connect(_on_experiment_replay_requested)
	_shell.experiment_replay_play_toggled.connect(_on_experiment_replay_play_toggled)
	_shell.experiment_replay_step_requested.connect(_on_experiment_replay_step_requested)
	_shell.experiment_replay_frame_requested.connect(_on_experiment_replay_frame_requested)
	_shell.experiment_replay_exit_requested.connect(_on_experiment_replay_exit_requested)


func _update_target() -> void:
	_pointer.update_from_camera(_fps.camera, INTERACT_REACH)
	_look_body = null
	_look_workstation = null
	_grab_candidate = null

	var hit := _pointer.ray(_lab)
	if not hit.get("hit", false):
		return
	var collider := hit.get("collider") as Node
	if collider == null:
		return
	# Стенд теперь авторский StaticBody3D, а не LabBody: сначала ищем стенд
	# по цепочке родителей, и только потом проверяем, что под лучом тело.
	_look_workstation = Workstation.find_from_node(collider)
	if _look_workstation != null:
		return
	var body := collider as LabBody
	if body == null:
		return
	_look_body = body
	if _grab.is_grabbable(body):
		_grab_candidate = body


func _update_prompt() -> void:
	if _grab.is_holding():
		_shell.set_prompt("ЛКМ — отпустить   ·   колесо — дистанция   ·   %s" % _grab.get_held_name())
		_shell.set_reticle_color(Color(0.45, 1.0, 0.55))
		return

	if _look_workstation != null:
		_shell.set_prompt("E — работать   ·   %s" % _look_workstation.title)
		_shell.set_reticle_color(Color(0.4, 0.85, 1.0))
		return

	if _look_body != null and _shelf != null and _shelf.find_slot_of(_look_body) >= 0:
		var preset := ExperimentCatalog.get_by_id(_shelf.body_preset_id(_look_body))
		if _grab.is_grabbable(_look_body):
			_shell.set_prompt("ЛКМ — взять образец   ·   %s   ·   %.1f кг" % [
				preset.title, _look_body.mass,
			])
			_shell.set_reticle_color(Color(0.6, 1.0, 0.7))
			return

	if _grab_candidate != null:
		_shell.set_prompt("ЛКМ — взять   ·   %s   ·   %.1f кг" % [_look_body.name, _look_body.mass])
		_shell.set_reticle_color(Color(0.6, 1.0, 0.7))
		return

	if _look_body != null and _look_body.body_type == LabBody.DYNAMIC and _grab.is_grabbable(_look_body) == false:
		_shell.set_prompt("Слишком тяжёлый предмет   ·   %.1f кг" % _look_body.mass)
		_shell.set_reticle_color(Color(1.0, 0.65, 0.3))
		return

	_shell.set_prompt("")
	_shell.set_reticle_color(Color(0.86, 0.88, 0.9, 0.9))


func _on_interact() -> void:
	if _menu_open or _director.is_transitioning() or _director.is_work():
		return
	if _look_workstation == null:
		return
	_grab.release()
	_shell.set_prompt("")
	_director.enter_work(_look_workstation)


func _on_cancel() -> void:
	if _menu_open:
		_close_menu()
		return
	if _director.is_transitioning():
		return
	if _director.is_work():
		_director.exit_work()
	else:
		_open_menu()


func _on_reset() -> void:
	if _menu_open or _director.is_transitioning():
		return
	if _director.is_work():
		_on_experiment_reset_requested()
		return
	_reset_sandbox()


func _on_zoom(direction: float) -> void:
	if _menu_open or _director.is_transitioning():
		return
	if _director.is_work():
		_orbit.zoom(direction)
	elif _grab.is_holding():
		# Для предмета колесо «на себя» (вниз) должно притягивать его ближе,
		# поэтому знак противоположен орбитальной камере.
		_grab.nudge(-direction)


func _on_debug_toggle() -> void:
	_shell.toggle_debug_monitor()


## F4 меняет только два понятных состояния: включён и выключен. Адаптивный
## режим и mailbox при следующем нажатии тоже сводятся к выключенному.
func _on_vsync_toggle() -> void:
	if not _shell.is_debug_monitor_visible():
		return
	var current := DisplayServer.window_get_vsync_mode()
	var next := DisplayServer.VSYNC_ENABLED
	if current != DisplayServer.VSYNC_DISABLED:
		next = DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(next)
	_shell.refresh_debug_monitor()


func _on_work_exit_requested() -> void:
	if _director.is_work() and not _director.is_transitioning():
		_director.exit_work()


func _on_mode_changed(mode: int) -> void:
	var working := mode == CameraDirector.Mode.WORK
	if _workstation != null:
		_workstation.set_work_active(working)
	if working:
		_readout_accum = 0.0
		_configure_experiment_panel()
		return
	# Просмотр записи останавливает LabWorld.simulate. Если игрок ушёл с
	# площадки стенда, симуляцию нужно вернуть, иначе «замрёт» вся платформа.
	var experiment := _get_experiment()
	if experiment != null and experiment.is_replay_active():
		experiment.exit_replay()
	_lab.simulate = true


func _configure_experiment_panel() -> void:
	var experiment := _get_experiment()
	if experiment == null:
		return
	_shell.configure_experiment(
		InclineExperiment.MIN_ANGLE,
		InclineExperiment.MAX_ANGLE,
		experiment.angle_deg,
		_preset_entries(),
		experiment.preset_id,
		experiment.mu,
		experiment.mass,
		experiment.get_start_x(),
		experiment.get_gate_b_x(),
		experiment.get_sensor_a_limits(),
		experiment.get_sensor_b_limits()
	)
	_update_experiment_panel()


func _update_experiment_panel() -> void:
	var experiment := _get_experiment()
	if experiment == null:
		return
	_shell.update_experiment(
		experiment.angle_deg,
		experiment.get_status_text(),
		experiment.get_result_text(),
		experiment.get_state_name()
	)
	_shell.update_experiment_parameters(
		experiment.preset_id,
		experiment.mu,
		experiment.mass,
		experiment.get_start_x(),
		experiment.get_gate_b_x(),
		experiment.get_sensor_a_limits(),
		experiment.get_sensor_b_limits()
	)
	_shell.update_experiment_forces(experiment.get_force_summary())
	_shell.update_replay(experiment.get_replay_info())


func _preset_entries() -> Array:
	var entries: Array = []
	for preset in ExperimentCatalog.all():
		entries.append({"id": preset.id, "title": preset.title})
	return entries


func _on_experiment_state_changed() -> void:
	if _director.is_work() and not _director.is_transitioning():
		_update_experiment_panel()


func _on_replay_mode_changed(active: bool) -> void:
	_lab.simulate = not active
	_last_replay_index = -1
	if _director.is_work() and not _director.is_transitioning():
		_update_experiment_panel()


func _is_experiment_operable() -> bool:
	return not _menu_open \
		and not _director.is_transitioning() \
		and _director.is_work() \
		and _workstation != null \
		and _workstation.experiment != null


func _on_experiment_angle_changed(value: float) -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.set_angle_deg(value)


func _on_experiment_object_changed(preset_id: String) -> void:
	if not _is_experiment_operable():
		return
	_swap_experiment_preset(preset_id)


func _on_experiment_mu_changed(value: float) -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.set_mu(value)


func _on_experiment_mass_changed(value: float) -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.set_mass(value)


func _on_experiment_sensor_a_changed(value: float) -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.set_sensor_a(value)


func _on_experiment_sensor_b_changed(value: float) -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.set_sensor_b(value)


## Обмен образцами между полкой и опытом. LabBody нельзя перенести другому
## родителю (reparent уничтожает физическое тело), поэтому старый брусок
## возвращается на полку новым телом, а новый создаётся в опыте.
func _swap_experiment_preset(preset_id: String) -> bool:
	var experiment := _get_experiment()
	if experiment == null or _shelf == null:
		return false
	if preset_id == experiment.preset_id:
		_update_experiment_panel()
		return false
	if experiment.is_running() or experiment.is_replay_active():
		return false
	if not _shelf.has_preset(preset_id):
		return false

	var old_preset_id := experiment.preset_id
	if _shelf.take_preset(preset_id).is_empty():
		return false
	if not experiment.replace_with_preset(preset_id):
		_shelf.fill_preset(preset_id)
		return false
	_shelf.fill_preset(old_preset_id)
	_update_experiment_panel()
	return true


## Игрок отпустил предмет. Если это образец с полки и он оказался рядом с
## датчиком A, образец занимает место бруска — ровно как в физической
## лаборатории. Иначе предмет просто остаётся лежать там, где его отпустили.
func _on_grab_released(body: LabBody) -> void:
	if _shelf == null or _director.is_work():
		return
	var preset_id := _shelf.body_preset_id(body)
	if preset_id.is_empty():
		return
	var experiment := _get_experiment()
	if experiment == null:
		return
	if not experiment.is_near_start(body.global_position, SHELF_DROP_RADIUS):
		return
	_swap_experiment_preset(preset_id)


func _on_experiment_start_requested() -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.start_run()


func _on_experiment_reset_requested() -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.reset_run()


func _on_experiment_replay_requested() -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.start_replay()


func _on_experiment_replay_play_toggled() -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.toggle_replay_playback()


func _on_experiment_replay_step_requested(delta_frames: int) -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.step_replay(delta_frames)


func _on_experiment_replay_frame_requested(index: int) -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.set_replay_frame(index)


func _on_experiment_replay_exit_requested() -> void:
	if not _is_experiment_operable():
		return
	_workstation.experiment.exit_replay()


func _reset_sandbox() -> void:
	_grab.release()
	if _sandbox != null:
		_sandbox.reset_positions()
	if _shelf != null:
		_shelf.reset_positions()


func _open_menu() -> void:
	if _menu_open:
		return
	_menu_open = true
	_grab.release()
	_router.set_mode(InputRouter.Mode.UI)
	_shell.set_prompt("")
	_shell.set_menu_visible(true)


func _close_menu() -> void:
	if not _menu_open:
		return
	_menu_open = false
	_shell.set_menu_visible(false)
	if _director.is_work():
		_router.set_mode(InputRouter.Mode.WORK)
	else:
		_router.set_mode(InputRouter.Mode.EXPLORE)
