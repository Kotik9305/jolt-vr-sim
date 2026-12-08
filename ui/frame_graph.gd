class_name FrameGraph
extends Control

## График времени кадра для F3-монитора. Рисует последние N кадров как
## ломаную: зелёный — в пределах цели, жёлтый — до 2× цели, красный — срыв.
## Горизонтальные линии показывают целевое время кадра и порог 2×.

const COLOR_BG := Color(0.02, 0.03, 0.05, 0.9)
const COLOR_BORDER := Color(0.3, 0.45, 0.6, 0.45)
const COLOR_GRID := Color(0.25, 0.35, 0.45, 0.18)
const COLOR_TARGET := Color(0.35, 0.85, 0.55, 0.45)
const COLOR_STALL := Color(0.95, 0.7, 0.3, 0.4)
const COLOR_GOOD := Color(0.35, 0.95, 0.55)
const COLOR_WARN := Color(0.98, 0.78, 0.3)
const COLOR_BAD := Color(1.0, 0.38, 0.32)

var samples := PackedFloat32Array()
## Целевое время кадра, мс (1000 / частота экрана).
var target_ms := 16.6667
## Верхняя граница графика, мс. Монитор выставляет её по p95, чтобы один
## случайный выброс не сжимал всю остальную картину к нулю.
var scale_ms := 16.6667


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(420.0, 58.0)


func set_samples(values: PackedFloat32Array) -> void:
	samples = values
	queue_redraw()


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	draw_rect(full, COLOR_BG, true)

	var max_ms := maxf(scale_ms, target_ms * 1.2)
	max_ms = clampf(max_ms, target_ms * 1.2, 100.0)

	for i in range(1, 4):
		var x := size.x * float(i) / 4.0
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), COLOR_GRID, 1.0)

	var y_target := size.y - target_ms / max_ms * size.y
	var y_stall := size.y - target_ms * 2.0 / max_ms * size.y
	draw_line(Vector2(0.0, y_target), Vector2(size.x, y_target), COLOR_TARGET, 1.0)
	draw_line(Vector2(0.0, y_stall), Vector2(size.x, y_stall), COLOR_STALL, 1.0)

	if samples.size() >= 2:
		var step_x := size.x / float(samples.size() - 1)
		var prev_y := size.y - clampf(samples[0] / max_ms, 0.0, 1.0) * size.y
		for i in range(1, samples.size()):
			var x := float(i) * step_x
			var y := size.y - clampf(samples[i] / max_ms, 0.0, 1.0) * size.y
			var color := _sample_color(samples[i])
			draw_line(Vector2(x - step_x, prev_y), Vector2(x, y), color, 1.2, true)
			prev_y = y

	draw_rect(full, COLOR_BORDER, false, 1.0)


func _sample_color(ms: float) -> Color:
	if ms <= target_ms * 1.35:
		return COLOR_GOOD
	if ms <= target_ms * 2.0:
		return COLOR_WARN
	return COLOR_BAD
