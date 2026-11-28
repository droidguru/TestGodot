class_name VirtualJoystick
extends Control
## Экранный джойстик с поддержкой мультитача.
## Зона касания — прямоугольник этого Control. Рисуется через _draw(), без текстур.

signal pressed
## output — положение стика в момент отпускания. Vector2.ZERO означает «тап» (без оттягивания).
signal released(output: Vector2)

enum Mode {
	FIXED, ## Основание стоит на месте.
	DYNAMIC, ## Основание появляется там, куда коснулся палец.
}

@export var mode: Mode = Mode.FIXED
@export var base_radius := 90.0
@export var knob_radius := 38.0
@export_range(0.0, 1.0) var deadzone := 0.2
## Положение основания в покое, в долях размера зоны (0..1).
@export var rest_anchor := Vector2(0.5, 0.5)
@export var base_color := Color(1, 1, 1, 0.22)
@export var knob_color := Color(1, 1, 1, 0.75)
@export var show_progress := false
@export var progress_color := Color(1.0, 0.85, 0.1, 0.9)
## Неактивный джойстик не реагирует на касания и рисуется полупрозрачным.
@export var active := true:
	set(value):
		active = value
		if not active and is_held:
			_cancel()
		queue_redraw()

## Текущее отклонение стика (длина 0..1). Внутри мёртвой зоны — Vector2.ZERO.
var output := Vector2.ZERO
var is_held := false
var progress := 0.0:
	set(value):
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()

var _touch_index := -1
var _base_pos := Vector2.ZERO
var _knob_pos := Vector2.ZERO


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(_reset_position)
	_reset_position()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1 and active:
			var local := _to_local(touch.position)
			if Rect2(Vector2.ZERO, size).has_point(local):
				_touch_index = touch.index
				is_held = true
				if mode == Mode.DYNAMIC:
					_base_pos = local
				_update_knob(local)
				pressed.emit()
				get_viewport().set_input_as_handled()
		elif not touch.pressed and touch.index == _touch_index:
			var result := output
			_cancel()
			released.emit(result)
			get_viewport().set_input_as_handled()

	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_update_knob(_to_local(drag.position))
			get_viewport().set_input_as_handled()


func _draw() -> void:
	var alpha := 1.0 if active else 0.35
	var dim := Color(1, 1, 1, alpha)
	draw_circle(_base_pos, base_radius, base_color * dim)
	draw_arc(_base_pos, base_radius, 0.0, TAU, 64, Color(1, 1, 1, 0.35) * dim, 3.0, true)
	if show_progress:
		if progress >= 1.0:
			draw_arc(_base_pos, base_radius + 8.0, 0.0, TAU, 64, progress_color, 6.0, true)
		elif progress > 0.0:
			draw_arc(_base_pos, base_radius + 8.0, -PI / 2.0, -PI / 2.0 + TAU * progress,
				64, progress_color * Color(1, 1, 1, 0.6), 6.0, true)
	draw_circle(_knob_pos, knob_radius, knob_color * dim)


func _to_local(screen_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_pos


func _update_knob(local: Vector2) -> void:
	var offset := (local - _base_pos).limit_length(base_radius)
	_knob_pos = _base_pos + offset
	var value := offset / base_radius
	output = value if value.length() >= deadzone else Vector2.ZERO
	queue_redraw()


func _cancel() -> void:
	_touch_index = -1
	is_held = false
	output = Vector2.ZERO
	_reset_position()


func _reset_position() -> void:
	_base_pos = size * rest_anchor
	_knob_pos = _base_pos
	queue_redraw()
