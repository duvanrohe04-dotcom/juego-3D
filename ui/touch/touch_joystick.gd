class_name TouchJoystick
extends Control
## Joystick flotante: aparece donde pones el dedo dentro de su zona
## (mitad izquierda de la pantalla) y mueve al luchador.
## Convierte el arrastre en las acciones move_* para que PlayerController
## no necesite saber si es táctil o teclado.

const RADIUS := 120.0
const DEADZONE := 0.18
const IDLE_CENTER := Vector2(250, -215)  # desde la esquina inferior izquierda

var _touch_index := -1
var _center := Vector2.ZERO
var _knob := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Zona: mitad izquierda, 70 % inferior de la pantalla
	anchor_left = 0.0
	anchor_right = 0.45
	anchor_top = 0.3
	anchor_bottom = 1.0
	offset_left = 0
	offset_right = 0
	offset_top = 0
	offset_bottom = 0


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed and _touch_index == -1 and is_visible_in_tree() and get_global_rect().has_point(touch.position):
			_touch_index = touch.index
			_center = touch.position - global_position
			_knob = _center
			queue_redraw()
		elif not touch.pressed and touch.index == _touch_index:
			_release()
		return
	var drag := event as InputEventScreenDrag
	if drag != null and drag.index == _touch_index:
		var offset := (drag.position - global_position) - _center
		_knob = _center + offset.limit_length(RADIUS)
		_apply(offset / RADIUS)
		queue_redraw()


func _release() -> void:
	_touch_index = -1
	_apply(Vector2.ZERO)
	queue_redraw()


func _apply(vector: Vector2) -> void:
	var v := vector.limit_length(1.0)
	if v.length() < DEADZONE:
		v = Vector2.ZERO
	_set_axis(&"move_right", &"move_left", v.x)
	_set_axis(&"move_back", &"move_forward", v.y)  # en pantalla +y es hacia abajo


func _set_axis(positive: StringName, negative: StringName, value: float) -> void:
	if value > 0.0:
		Input.action_press(positive, value)
		Input.action_release(negative)
	elif value < 0.0:
		Input.action_press(negative, -value)
		Input.action_release(positive)
	else:
		Input.action_release(positive)
		Input.action_release(negative)


func _exit_tree() -> void:
	_apply(Vector2.ZERO)


func _draw() -> void:
	var center := _center if _touch_index != -1 else Vector2(IDLE_CENTER.x, size.y + IDLE_CENTER.y)
	var knob := _knob if _touch_index != -1 else center
	var alpha := 0.55 if _touch_index != -1 else 0.3
	draw_circle(center, RADIUS, Color(0, 0, 0, alpha * 0.6))
	draw_arc(center, RADIUS, 0.0, TAU, 64, Color(1, 1, 1, alpha), 4.0, true)
	draw_circle(knob, RADIUS * 0.42, Color(1, 1, 1, alpha + 0.15))
