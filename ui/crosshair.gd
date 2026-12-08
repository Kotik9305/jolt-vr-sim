class_name Crosshair
extends Control

## Прицел в центре экрана. Меняет цвет в зависимости от цели, чтобы игрок
## видел, что под лучом: предмет, стенд или ничего.

var color := Color(0.86, 0.88, 0.9, 0.9)
var gap := 4.0
var arm := 7.0
var thickness := 1.6

var _dot_radius := 1.4


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_color(value: Color) -> void:
	if color == value:
		return
	color = value
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	draw_line(center + Vector2(-gap - arm, 0.0), center + Vector2(-gap, 0.0), color, thickness, true)
	draw_line(center + Vector2(gap, 0.0), center + Vector2(gap + arm, 0.0), color, thickness, true)
	draw_line(center + Vector2(0.0, -gap - arm), center + Vector2(0.0, -gap), color, thickness, true)
	draw_line(center + Vector2(0.0, gap), center + Vector2(0.0, gap + arm), color, thickness, true)
	draw_circle(center, _dot_radius, color)
