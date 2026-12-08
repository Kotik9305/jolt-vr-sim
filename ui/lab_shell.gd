class_name LabShell
extends CanvasLayer

## Весь 2D-интерфейс лаборатории: прицел, подсказка, панель стенда, меню.
## Не знает про физику и не читает Input — только показывает то, что передал
## LabMain, и присылает сигналы кнопок.
##
## Все элементы — авторские узлы LabShell.tscn. Скрипт связывает их сигналы
## и обновляет текст; ничего не строит во время игры.

signal work_exit_requested
signal continue_requested
signal reset_requested
signal quit_requested

signal experiment_angle_changed(value: float)
signal experiment_object_changed(preset_id: String)
signal experiment_mu_changed(value: float)
signal experiment_mass_changed(value: float)
signal experiment_sensor_a_changed(value: float)
signal experiment_sensor_b_changed(value: float)
signal experiment_start_requested
signal experiment_reset_requested
signal experiment_replay_requested
signal experiment_replay_play_toggled
signal experiment_replay_step_requested(delta: int)
signal experiment_replay_frame_requested(index: int)
signal experiment_replay_exit_requested

const COLOR_MUTED := Color(0.64, 0.71, 0.8)
const COLOR_ACCENT := Color(0.42, 0.78, 1.0)

@onready var _root: Control = $Root
@onready var _crosshair: Crosshair = $Root/Crosshair
@onready var _prompt_panel: PanelContainer = $Root/Prompt
@onready var _prompt_label: Label = $Root/Prompt/PromptLabel
@onready var _mode_label: Label = $Root/ModeLabel
@onready var _controls_label: Label = $Root/ControlsLabel
@onready var _work_panel: PanelContainer = $Root/WorkPanel
@onready var _work_box: VBoxContainer = $"Root/WorkPanel/WorkScroll/WorkContent"
@onready var _work_title: Label = $"Root/WorkPanel/WorkScroll/WorkContent/WorkTitle"
@onready var _work_subtitle: Label = $"Root/WorkPanel/WorkScroll/WorkContent/WorkSubtitle"
@onready var _work_body: Label = $"Root/WorkPanel/WorkScroll/WorkContent/WorkBody"
@onready var _object_option: OptionButton = $"Root/WorkPanel/WorkScroll/WorkContent/ObjectRow/ObjectOption"
@onready var _angle_slider: HSlider = $"Root/WorkPanel/WorkScroll/WorkContent/AngleSlider"
@onready var _angle_value: Label = $"Root/WorkPanel/WorkScroll/WorkContent/AngleRow/AngleValue"
@onready var _mu_slider: HSlider = $"Root/WorkPanel/WorkScroll/WorkContent/MuSlider"
@onready var _mu_value: Label = $"Root/WorkPanel/WorkScroll/WorkContent/MuRow/MuValue"
@onready var _mass_slider: HSlider = $"Root/WorkPanel/WorkScroll/WorkContent/MassSlider"
@onready var _mass_value: Label = $"Root/WorkPanel/WorkScroll/WorkContent/MassRow/MassValue"
@onready var _sensor_a_slider: HSlider = $"Root/WorkPanel/WorkScroll/WorkContent/SensorASlider"
@onready var _sensor_a_value: Label = $"Root/WorkPanel/WorkScroll/WorkContent/SensorARow/SensorAValue"
@onready var _sensor_b_slider: HSlider = $"Root/WorkPanel/WorkScroll/WorkContent/SensorBSlider"
@onready var _sensor_b_value: Label = $"Root/WorkPanel/WorkScroll/WorkContent/SensorBRow/SensorBValue"
@onready var _experiment_start: Button = $"Root/WorkPanel/WorkScroll/WorkContent/Actions/StartButton"
@onready var _exit_button: Button = $Root/WorkPanel/WorkScroll/WorkContent/Actions/ExitButton
@onready var _experiment_reset: Button = $"Root/WorkPanel/WorkScroll/WorkContent/Actions/ExperimentResetButton"
@onready var _experiment_status: Label = $"Root/WorkPanel/WorkScroll/WorkContent/ExperimentStatus"
@onready var _force_label: Label = $"Root/WorkPanel/WorkScroll/WorkContent/ForceLabel"
@onready var _record_label: Label = $"Root/WorkPanel/WorkScroll/WorkContent/RecordRow/RecordLabel"
@onready var _replay_button: Button = $"Root/WorkPanel/WorkScroll/WorkContent/RecordRow/ReplayButton"
@onready var _replay_box: VBoxContainer = $"Root/WorkPanel/WorkScroll/WorkContent/ReplayBox"
@onready var _replay_time_label: Label = $"Root/WorkPanel/WorkScroll/WorkContent/ReplayBox/ReplayTimeLabel"
@onready var _replay_slider: HSlider = $"Root/WorkPanel/WorkScroll/WorkContent/ReplayBox/ReplaySlider"
@onready var _replay_play: Button = $"Root/WorkPanel/WorkScroll/WorkContent/ReplayBox/ReplayActions/ReplayPlay"
@onready var _replay_step_back: Button = $"Root/WorkPanel/WorkScroll/WorkContent/ReplayBox/ReplayActions/ReplayStepBack"
@onready var _replay_step_forward: Button = $"Root/WorkPanel/WorkScroll/WorkContent/ReplayBox/ReplayActions/ReplayStepForward"
@onready var _replay_exit: Button = $"Root/WorkPanel/WorkScroll/WorkContent/ReplayBox/ReplayActions/ReplayExit"
@onready var _menu_root: Control = $Root/Menu
@onready var _menu_continue: Button = $Root/Menu/MenuPanel/MenuBox/MenuContinue
@onready var _menu_reset: Button = $Root/Menu/MenuPanel/MenuBox/MenuReset
@onready var _menu_quit: Button = $Root/Menu/MenuPanel/MenuBox/MenuQuit
@onready var _fade_rect: ColorRect = $Root/Fade
@onready var _debug_monitor: DebugMonitor = $Root/DebugMonitor

var _last_prompt := ""
var _syncing_controls := false
var _syncing_replay := false
var _preset_ids: Array[String] = []
var _experiment_running := false
var _replay_active := false
var _has_recording := false
var _recording_active := false
var _current_state := "idle"


func _ready() -> void:
	_object_option.item_selected.connect(_on_object_selected)
	_angle_slider.value_changed.connect(_on_angle_slider_changed)
	_mu_slider.value_changed.connect(_on_mu_slider_changed)
	_mass_slider.value_changed.connect(_on_mass_slider_changed)
	_sensor_a_slider.value_changed.connect(_on_sensor_a_changed)
	_sensor_b_slider.value_changed.connect(_on_sensor_b_changed)
	_replay_slider.value_changed.connect(_on_replay_slider_changed)
	_exit_button.pressed.connect(func() -> void: work_exit_requested.emit())
	_experiment_start.pressed.connect(func() -> void: experiment_start_requested.emit())
	_experiment_reset.pressed.connect(func() -> void: experiment_reset_requested.emit())
	_replay_button.pressed.connect(func() -> void: experiment_replay_requested.emit())
	_replay_play.pressed.connect(func() -> void: experiment_replay_play_toggled.emit())
	_replay_step_back.pressed.connect(func() -> void: experiment_replay_step_requested.emit(-1))
	_replay_step_forward.pressed.connect(func() -> void: experiment_replay_step_requested.emit(1))
	_replay_exit.pressed.connect(func() -> void: experiment_replay_exit_requested.emit())
	_menu_continue.pressed.connect(func() -> void: continue_requested.emit())
	_menu_reset.pressed.connect(func() -> void: reset_requested.emit())
	_menu_quit.pressed.connect(func() -> void: quit_requested.emit())
	set_explore_hud()


func set_explore_hud() -> void:
	_crosshair.visible = true
	_work_panel.visible = false
	set_prompt("")
	set_reticle_color(Color(0.86, 0.88, 0.9, 0.9))
	_controls_label.text = "WASD — ходьба   ·   Shift — бег   ·   E — стенд   ·   ЛКМ — взять образец   ·   R — сброс   ·   F3 — монитор   ·   Esc — меню"
	_mode_label.text = "ФИЗИЧЕСКАЯ ЛАБОРАТОРИЯ"


func set_work_hud(title: String, subtitle: String, body: String) -> void:
	_crosshair.visible = false
	_work_panel.visible = true
	set_prompt("")
	_work_title.text = title
	_work_subtitle.text = subtitle
	_work_body.text = body
	_controls_label.text = "ПКМ — обзор   ·   колесо — зум   ·   R — сбросить опыт   ·   F3 — монитор   ·   Esc — выйти"
	_mode_label.text = "РЕЖИМ СТЕНДА"
	_fit_work_panel()


## Подготовить панель эксперимента при входе в WORK: диапазоны, пресеты,
## текущий угол и параметры. Дополнительные аргументы сделаны необязательными,
## чтобы панель можно было наполнять постепенно.
func configure_experiment(
	min_angle: float,
	max_angle: float,
	current_angle: float,
	presets: Array = [],
	current_preset: String = "",
	current_mu: float = 0.20,
	current_mass: float = 2.0,
	sensor_a: float = 1.17,
	sensor_b: float = 0.62,
	sensor_a_limits: Vector2 = Vector2(0.58, 1.25),
	sensor_b_limits: Vector2 = Vector2(0.18, 1.10)
) -> void:
	if _angle_slider == null:
		return
	_angle_slider.min_value = min_angle
	_angle_slider.max_value = max_angle
	_set_angle_controls(current_angle)
	_fill_presets(presets, current_preset)
	_set_slider_controls(_mu_slider, _mu_value, current_mu, "", 2)
	_set_slider_controls(_mass_slider, _mass_value, current_mass, "", 1)
	_sensor_a_slider.min_value = sensor_a_limits.x
	_sensor_a_slider.max_value = sensor_a_limits.y
	_sensor_b_slider.min_value = sensor_b_limits.x
	_sensor_b_slider.max_value = sensor_b_limits.y
	_set_slider_controls(_sensor_a_slider, _sensor_a_value, sensor_a, " м", 2)
	_set_slider_controls(_sensor_b_slider, _sensor_b_value, sensor_b, " м", 2)
	_apply_control_state()
	_fit_work_panel()


## Состояние опыта: "idle", "running", "finished", "failed" или "replay".
func update_experiment(
	angle_deg: float,
	status: String,
	result: String,
	state_name: String
) -> void:
	if _angle_slider == null:
		return
	_current_state = state_name
	_set_angle_controls(angle_deg)
	_experiment_status.text = status
	_work_body.text = result
	_experiment_running = state_name == "running"

	var color := COLOR_MUTED
	if state_name == "running":
		color = COLOR_ACCENT
	elif state_name == "replay":
		color = Color(0.55, 1.0, 0.7)
	elif state_name == "failed":
		color = Color(1.0, 0.62, 0.32)
	elif state_name == "finished":
		color = Color(0.55, 0.95, 0.65)
	_experiment_status.add_theme_color_override("font_color", color)
	_apply_control_state()
	_fit_work_panel()


func update_experiment_parameters(
	preset_id: String,
	mu_value: float,
	mass_value: float,
	sensor_a: float,
	sensor_b: float,
	sensor_a_limits: Vector2 = Vector2(0.58, 1.25),
	sensor_b_limits: Vector2 = Vector2(0.18, 1.10)
) -> void:
	_select_preset(preset_id)
	_set_slider_controls(_mu_slider, _mu_value, mu_value, "", 2)
	_set_slider_controls(_mass_slider, _mass_value, mass_value, "", 1)
	_sensor_a_slider.min_value = minf(sensor_a_limits.x, sensor_a_limits.y)
	_sensor_a_slider.max_value = maxf(sensor_a_limits.x, sensor_a_limits.y)
	_sensor_b_slider.min_value = minf(sensor_b_limits.x, sensor_b_limits.y)
	_sensor_b_slider.max_value = maxf(sensor_b_limits.x, sensor_b_limits.y)
	_set_slider_controls(_sensor_a_slider, _sensor_a_value, sensor_a, " м", 2)
	_set_slider_controls(_sensor_b_slider, _sensor_b_value, sensor_b, " м", 2)
	_apply_control_state()
	_fit_work_panel()


func update_experiment_forces(summary: String) -> void:
	if _force_label != null:
		_force_label.text = summary


## Меняются только две строки, без пересборки всех слайдеров. Нужно при
## покадровом просмотре записи, когда статус обновляется на каждом кадре.
func update_experiment_readout(status: String, result: String) -> void:
	if _experiment_status != null:
		_experiment_status.text = status
	if _work_body != null:
		_work_body.text = result


func update_replay(info: Dictionary) -> void:
	if _replay_box == null:
		return
	_has_recording = bool(info.get("has_frames", false))
	_recording_active = bool(info.get("recording", false))
	_replay_active = bool(info.get("active", false))
	var count := int(info.get("count", 0))
	var index := clampi(int(info.get("index", 0)), 0, maxi(count - 1, 0))
	var replay_time := float(info.get("time", 0.0))
	var duration := float(info.get("duration", 0.0))

	if _recording_active:
		_record_label.text = "Запись: %d кадров…" % count
	elif _has_recording:
		_record_label.text = "Запись: %d кадров · %.2f с" % [count, duration]
	else:
		_record_label.text = "Запись появится после запуска"
	_record_label.add_theme_color_override(
		"font_color", Color(1.0, 0.75, 0.4) if _recording_active else COLOR_MUTED
	)

	_replay_box.visible = _replay_active
	if _replay_active:
		var playing := bool(info.get("playing", false))
		_replay_time_label.text = "Кадр %d / %d · t %.3f с" % [index + 1, count, replay_time]
		_syncing_replay = true
		_replay_slider.max_value = maxf(float(count - 1), 1.0)
		_replay_slider.value = float(index)
		_syncing_replay = false
		_replay_play.text = "⏸" if playing else "▶"
	_apply_control_state()
	_fit_work_panel()


## Панель не тянется на весь экран: высота равна содержимому, но ограничена
## доступной областью. Если параметров стало больше, включается прокрутка.
func _fit_work_panel() -> void:
	if _work_panel == null or not _work_panel.is_inside_tree() or _work_box == null:
		return
	var content_height := _work_box.get_combined_minimum_size().y + 30.0
	var viewport_height := _root.size.y if _root != null and _root.size.y > 1.0 else 1080.0
	var max_height := maxf(viewport_height - _work_panel.offset_top - 16.0, 260.0)
	var height := minf(content_height, max_height)
	_work_panel.offset_bottom = _work_panel.offset_top + height


func get_experiment_angle() -> float:
	return _angle_slider.value if _angle_slider != null else 0.0


func is_work_panel_visible() -> bool:
	return _work_panel != null and _work_panel.visible


func get_experiment_status_text() -> String:
	return _experiment_status.text if _experiment_status != null else ""


func get_experiment_result_text() -> String:
	return _work_body.text if _work_body != null else ""


func get_experiment_angle_slider() -> HSlider:
	return _angle_slider


func get_experiment_start_button() -> Button:
	return _experiment_start


func get_experiment_reset_button() -> Button:
	return _experiment_reset


func get_replay_button() -> Button:
	return _replay_button


func get_replay_exit_button() -> Button:
	return _replay_exit


func is_replay_box_visible() -> bool:
	return _replay_box != null and _replay_box.visible


func set_prompt(text: String) -> void:
	if text == _last_prompt:
		return
	_last_prompt = text
	_prompt_label.text = text
	_prompt_panel.visible = not text.is_empty()


func set_reticle_color(color: Color) -> void:
	_crosshair.set_color(color)


func set_menu_visible(value: bool) -> void:
	_menu_root.visible = value
	if value:
		_menu_continue.grab_focus()
	else:
		_menu_continue.release_focus()


func bind_debug_monitor(lab: LabWorld) -> void:
	if _debug_monitor != null:
		_debug_monitor.bind(lab)


func toggle_debug_monitor() -> void:
	if _debug_monitor != null:
		_debug_monitor.toggle()


func is_debug_monitor_visible() -> bool:
	return _debug_monitor != null and _debug_monitor.visible


func get_debug_monitor() -> DebugMonitor:
	return _debug_monitor


func refresh_debug_monitor() -> void:
	if _debug_monitor != null:
		_debug_monitor.refresh_now()


func set_fade(alpha: float) -> void:
	_fade_rect.color = Color(0.0, 0.0, 0.0, clampf(alpha, 0.0, 1.0))


func _fill_presets(presets: Array, current_preset: String) -> void:
	_syncing_controls = true
	_preset_ids.clear()
	_object_option.clear()
	for preset in presets:
		var preset_id := str(preset.get("id", ""))
		var index := _object_option.item_count
		_object_option.add_item(str(preset.get("title", preset_id)))
		_object_option.set_item_metadata(index, preset_id)
		_preset_ids.append(preset_id)
	_select_preset(current_preset)
	_syncing_controls = false


func _select_preset(preset_id: String) -> void:
	if _object_option == null or preset_id.is_empty():
		return
	for index in _preset_ids.size():
		if _preset_ids[index] == preset_id:
			_syncing_controls = true
			_object_option.select(index)
			_syncing_controls = false
			return


func _apply_control_state() -> void:
	if _angle_slider == null:
		return
	var live := not _experiment_running and not _replay_active
	_object_option.disabled = not live
	_angle_slider.editable = live
	_mu_slider.editable = live
	_mass_slider.editable = live
	_sensor_a_slider.editable = live
	_sensor_b_slider.editable = live
	_experiment_start.disabled = not live
	_experiment_reset.disabled = _current_state == "idle" and not _replay_active
	_replay_button.disabled = (
		not _has_recording
		or _recording_active
		or _experiment_running
		or _replay_active
	)
	_replay_slider.editable = _replay_active
	_replay_play.disabled = not _replay_active
	_replay_step_back.disabled = not _replay_active
	_replay_step_forward.disabled = not _replay_active
	_replay_exit.disabled = not _replay_active


func _on_angle_slider_changed(value: float) -> void:
	_angle_value.text = "%d°" % roundi(value)
	if _syncing_controls:
		return
	experiment_angle_changed.emit(value)


func _on_object_selected(index: int) -> void:
	if _syncing_controls or index < 0 or index >= _preset_ids.size():
		return
	experiment_object_changed.emit(_preset_ids[index])


func _on_mu_slider_changed(value: float) -> void:
	_mu_value.text = _format_value(value, "", 2)
	if _syncing_controls:
		return
	experiment_mu_changed.emit(value)


func _on_mass_slider_changed(value: float) -> void:
	_mass_value.text = _format_value(value, "", 1)
	if _syncing_controls:
		return
	experiment_mass_changed.emit(value)


func _on_sensor_a_changed(value: float) -> void:
	_sensor_a_value.text = _format_value(value, " м", 2)
	if _syncing_controls:
		return
	experiment_sensor_a_changed.emit(value)


func _on_sensor_b_changed(value: float) -> void:
	_sensor_b_value.text = _format_value(value, " м", 2)
	if _syncing_controls:
		return
	experiment_sensor_b_changed.emit(value)


func _on_replay_slider_changed(value: float) -> void:
	if _syncing_replay:
		return
	experiment_replay_frame_requested.emit(roundi(value))


func _set_angle_controls(value: float) -> void:
	_syncing_controls = true
	_angle_slider.value = clampf(value, _angle_slider.min_value, _angle_slider.max_value)
	_angle_value.text = "%d°" % roundi(_angle_slider.value)
	_syncing_controls = false


func _set_slider_controls(
	slider: HSlider,
	value_label: Label,
	value: float,
	suffix: String,
	decimals: int
) -> void:
	if slider == null or value_label == null:
		return
	_syncing_controls = true
	slider.value = clampf(value, slider.min_value, slider.max_value)
	value_label.text = _format_value(slider.value, suffix, decimals)
	_syncing_controls = false


func _format_value(value: float, suffix: String, decimals: int) -> String:
	if decimals <= 0:
		return "%d%s" % [roundi(value), suffix]
	return ("%." + str(decimals) + "f%s") % [value, suffix]
