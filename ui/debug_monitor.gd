class_name DebugMonitor
extends Control

## F3-монитор стабильности. Показывает FPS, время кадра и его распределение,
## срывы, частоту экрана, V-Sync, время физики и шага Jolt, количество тел
## и нагрузку рендера. Работает поверх любого режима (EXPLORE/WORK/UI).
##
## Панель и график — авторские узлы DebugMonitor.tscn; скрипт только считает
## статистику. Монитор включается по F3 через InputRouter. Когда он скрыт,
## _process отключён и монитор не тратит кадровое время.

const HISTORY_SIZE := 240
const SAMPLE_INTERVAL := 0.25
const WINDOW_INTERVAL := 1.0
## Кадр считается сорванным, если он в 1.5 раза длиннее целевого.
const STUTTER_FACTOR := 1.5
## Первые кадры после включения пропускаем: панель только появилась, шейдеры
## и шрифты компилируются, и стартовый выброс портит график и статистику.
const WARMUP_FRAMES := 10

@onready var _stats: Label = $Panel/StatsBox/Stats
@onready var _graph: FrameGraph = $Panel/StatsBox/FrameGraph

var _lab: LabWorld
var _history := PackedFloat32Array()
var _sample_accum := 0.0
var _window_accum := 0.0
var _window_frames := 0
var _window_stutters := 0
var _window_max_ms := 0.0
var _last_frames := 0
var _last_stutters := 0
var _last_max_ms := 0.0
var _window_complete := false
var _warmup_left := 0
var _refresh_hz := 60.0
var _refresh_raw := -1.0
var _target_ms := 1000.0 / 60.0


func _ready() -> void:
	visible = false
	set_process(false)


func bind(lab: LabWorld) -> void:
	_lab = lab


func toggle() -> void:
	visible = not visible
	set_process(visible)
	if visible:
		_history.clear()
		_sample_accum = 0.0
		_window_accum = 0.0
		_window_frames = 0
		_window_stutters = 0
		_window_max_ms = 0.0
		_last_frames = 0
		_last_stutters = 0
		_last_max_ms = 0.0
		_window_complete = false
		_warmup_left = WARMUP_FRAMES
		_refresh_target()
		_graph.set_samples(_history)
		_update_text()


## Перечитать состояние V-Sync/частоты сразу после переключения.
func refresh_now() -> void:
	_refresh_target()
	_update_text()


func get_stats_text() -> String:
	if _stats == null:
		return ""
	return _stats.text


func _process(delta: float) -> void:
	if _warmup_left > 0:
		_warmup_left -= 1
		return

	var frame_ms := delta * 1000.0
	_history.append(frame_ms)
	if _history.size() > HISTORY_SIZE:
		_history.remove_at(0)

	if frame_ms > _target_ms * STUTTER_FACTOR:
		_window_stutters += 1
	_window_frames += 1
	_window_max_ms = maxf(_window_max_ms, frame_ms)

	_window_accum += delta
	if _window_accum >= WINDOW_INTERVAL:
		_last_frames = _window_frames
		_last_stutters = _window_stutters
		_last_max_ms = _window_max_ms
		_window_complete = true
		_window_accum = fmod(_window_accum, WINDOW_INTERVAL)
		_window_frames = 0
		_window_stutters = 0
		_window_max_ms = 0.0

	_graph.set_samples(_history)

	_sample_accum += delta
	if _sample_accum >= SAMPLE_INTERVAL:
		_sample_accum = 0.0
		_update_text()


func _refresh_target() -> void:
	_refresh_raw = DisplayServer.screen_get_refresh_rate()
	_refresh_hz = _refresh_raw if _refresh_raw > 1.0 else 60.0
	_target_ms = 1000.0 / _refresh_hz
	_graph.target_ms = _target_ms


func _update_text() -> void:
	var frame_count := _history.size()
	var sum_ms := 0.0
	var max_ms := 0.0
	for value in _history:
		sum_ms += value
		max_ms = maxf(max_ms, value)
	var avg_ms := sum_ms / maxf(float(frame_count), 1.0)

	var p95_ms := 0.0
	var p99_ms := 0.0
	if frame_count > 0:
		var sorted := _history.duplicate()
		sorted.sort()
		p95_ms = sorted[clampi(int(float(frame_count) * 0.95), 0, frame_count - 1)]
		p99_ms = sorted[clampi(int(float(frame_count) * 0.99), 0, frame_count - 1)]

	var low_1 := 0.0
	if p99_ms > 0.001:
		low_1 = 1000.0 / p99_ms

	var stutter_rate := 0.0
	if _last_frames > 0:
		stutter_rate = 100.0 * float(_last_stutters) / float(_last_frames)

	# FPS считаем по времени кадра, а не Engine.get_frames_per_second():
	# встроенный счётчик обновляется редко и врёт после сворачивания окна.
	var fps := 0.0
	if avg_ms > 0.001:
		fps = 1000.0 / avg_ms
	if _window_complete and _last_frames > 0:
		fps = float(_last_frames) / WINDOW_INTERVAL

	# Один случайный выброс не должен сжимать весь график: масштаб держим
	# около p95, но не меньше 2.2 целевых кадров.
	_graph.scale_ms = maxf(_target_ms * 2.2, p95_ms * 1.4)

	var refresh_text := "%.0f Гц" % _refresh_hz
	if _refresh_raw <= 1.0:
		refresh_text = "н/д"

	var vsync_text := _vsync_label()
	var max_fps := Engine.max_fps
	var limit_text := "off" if max_fps <= 0 else str(max_fps)

	var physics_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var node_count := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0

	var body_count := 0
	var dynamic_count := 0
	var step_ms := 0.0
	var avg_step_ms := 0.0
	var step_count := 0
	var sim_time := 0.0
	if _lab != null and is_instance_valid(_lab):
		body_count = _lab.get_body_count()
		dynamic_count = _lab.get_dynamic_body_count()
		step_ms = _lab.get_last_step_ms()
		avg_step_ms = _lab.get_average_step_ms()
		step_count = _lab.get_step_count()
		sim_time = _lab.get_sim_time()

	var gpu := RenderingServer.get_video_adapter_name().strip_edges()
	if gpu.is_empty():
		gpu = "GPU н/д"
	var window_size := DisplayServer.window_get_size()
	var renderer := _renderer_label()

	var lines := PackedStringArray()
	var last_ms := _history[frame_count - 1] if frame_count > 0 else 0.0
	var fps_text := "—" if frame_count == 0 else "%.0f" % fps
	var frame_text := "—" if frame_count == 0 else "%.1f" % last_ms
	var avg_text := "—" if frame_count == 0 else "%.1f" % avg_ms
	var p95_text := "—" if frame_count == 0 else "%.1f" % p95_ms
	var max_text := "—" if frame_count == 0 else "%.1f" % max_ms
	var low_text := "—" if frame_count == 0 else "%.0f" % low_1
	var stutter_text := "—"
	var worst_text := "—"
	if _window_complete:
		stutter_text = "%d/%d (%.1f%%)" % [_last_stutters, _last_frames, stutter_rate]
		worst_text = "%.1f мс" % _last_max_ms

	lines.append("FPS %s   кадр %s мс   avg %s   p95 %s   max %s" % [
		fps_text, frame_text, avg_text, p95_text, max_text,
	])
	lines.append("1%% low %s   срывы %s   худший %s" % [
		low_text, stutter_text, worst_text,
	])
	lines.append("Дисплей %s   V-Sync %s   лимит FPS %s" % [
		refresh_text, vsync_text, limit_text,
	])
	lines.append("Физика %d Гц   %.1f мс   Jolt %.2f мс (avg %.2f)" % [
		Engine.physics_ticks_per_second, physics_ms, step_ms, avg_step_ms,
	])
	lines.append("Тела %d (дин. %d)   шагов %d   сим. %.1f с" % [
		body_count, dynamic_count, step_count, sim_time,
	])
	lines.append("%s   %s   %d×%d" % [gpu, renderer, window_size.x, window_size.y])
	lines.append("draw calls %d   nodes %d   VRAM %.0f МБ" % [
		draw_calls, node_count, vram_mb,
	])

	_stats.text = "\n".join(lines)


func _vsync_label() -> String:
	match DisplayServer.window_get_vsync_mode():
		DisplayServer.VSYNC_DISABLED:
			return "выкл"
		DisplayServer.VSYNC_ENABLED:
			return "вкл"
		DisplayServer.VSYNC_ADAPTIVE:
			return "адапт."
		DisplayServer.VSYNC_MAILBOX:
			return "mailbox"
		_:
			return "?"


func _renderer_label() -> String:
	match str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")):
		"forward_plus":
			return "Forward+"
		"mobile":
			return "Mobile"
		"gl_compatibility":
			return "Compatibility"
		_:
			return "renderer ?"
