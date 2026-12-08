class_name InputRouter
extends Node

## Единственный читатель сырого ввода. Остальные системы получают готовые
## состояния и сигналы, поэтому ПК, телефон и VR подключаются здесь, а не
## переписывают игрока и захват.
##
## Состояния:
##   EXPLORE — FPS: мышь захвачена, WASD, ЛКМ-захват, E-стенд;
##   WORK    — стенд: курсор виден, ПКМ-орбита, колесо-зум;
##   UI      — меню/диалог: 3D-ввод полностью заблокирован.

signal interact_pressed
signal cancel_pressed
signal reset_pressed
signal debug_toggle_pressed
signal vsync_toggle_pressed
signal zoom_requested(direction: float)

enum Mode { EXPLORE, WORK, UI }

## Инвертировать колесо: по умолчанию вверх — приближение, вниз — отдаление.
@export var invert_zoom := false

var mode: Mode = Mode.EXPLORE
var move_axis := Vector2.ZERO
var run_held := false
var grab_held := false

## Накопленный обзор в пикселях. Забирается через consume_look() каждый
## кадр рендера — мышь не привязана к 60 Гц физики.
var _look_accum := Vector2.ZERO
var _right_down := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		debug_toggle_pressed.emit()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("toggle_vsync"):
		vsync_toggle_pressed.emit()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		if mode == Mode.EXPLORE:
			_look_accum += event.relative
		elif mode == Mode.WORK and _right_down:
			_look_accum += event.relative
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_right_down = event.pressed and mode == Mode.WORK
			return
		if not event.pressed or mode == Mode.UI:
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_requested.emit(1.0 if invert_zoom else -1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_requested.emit(-1.0 if invert_zoom else 1.0)
		return

	if event.is_action_pressed("ui_cancel"):
		cancel_pressed.emit()
		get_viewport().set_input_as_handled()


## Вызывать один раз за физический тик, до применения ввода.
func poll() -> void:
	if mode == Mode.EXPLORE:
		move_axis = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		run_held = Input.is_action_pressed("run")
		grab_held = Input.is_action_pressed("grab_left")
		if Input.is_action_just_pressed("interact"):
			interact_pressed.emit()
		if Input.is_action_just_pressed("reset"):
			reset_pressed.emit()
	else:
		move_axis = Vector2.ZERO
		run_held = false
		grab_held = false
		# На стенде R сбрасывает опыт, а не предметы в комнате.
		if mode == Mode.WORK and Input.is_action_just_pressed("reset"):
			reset_pressed.emit()


## Забрать накопленный обзор. Вызывается из _process, а не из физики:
## при 144/180 Гц камера должна поворачиваться каждый кадр рендера.
func consume_look() -> Vector2:
	var result := _look_accum
	_look_accum = Vector2.ZERO
	return result


func set_mode(new_mode: Mode) -> void:
	mode = new_mode
	_look_accum = Vector2.ZERO
	move_axis = Vector2.ZERO
	grab_held = false
	run_held = false
	_right_down = false
	_apply_mouse_mode()


func _apply_mouse_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var wanted := Input.MOUSE_MODE_CAPTURED if mode == Mode.EXPLORE else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != wanted:
		Input.set_mouse_mode(wanted)
