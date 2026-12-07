class_name TouchJoystick
extends Control
## Joystick flotante: aparece donde pones el dedo dentro de su zona (la mitad de la
## pantalla donde está su base, 70 % inferior) y mueve al luchador.
## Convierte el arrastre en las acciones move_* para que PlayerController
## no necesite saber si es táctil o teclado.
##
## La base (`home`) se puede mover en la pantalla «Controles» del perfil; si se lleva a
## la mitad derecha (zurdos), la zona de toque pasa a ese lado.

signal edited  ## modo edición: el jugador soltó la base en otro sitio

const RADIUS := 120.0
const DEADZONE := 0.18
const IDLE_CENTER := Vector2(250, -215)  # desde la esquina inferior izquierda
const ZONE_WIDTH := 0.45
const ZONE_TOP := 0.3

## Centro de la base respecto a la esquina inferior izquierda de la pantalla.
var home := IDLE_CENTER
## Modo edición: arrastrar la base la mueve.
var editing := false

var _touch_index := -1
var _center := Vector2.ZERO
var _knob := Vector2.ZERO
var _grab := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


## Base en coordenadas de este control (que ocupa toda la pantalla).
func _home_point() -> Vector2:
	return Vector2(home.x, size.y + home.y)


## Zona donde un dedo hace aparecer el joystick: la mitad del lado de la base.
func _zone() -> Rect2:
	var width := size.x * ZONE_WIDTH
	var left := 0.0 if _home_point().x < size.x * 0.5 else size.x - width
	return Rect2(global_position + Vector2(left, size.y * ZONE_TOP), Vector2(width, size.y * (1.0 - ZONE_TOP)))


## Lo mete dentro de la pantalla si quedó fuera.
func keep_inside() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var p := _home_point()
	p.x = clampf(p.x, RADIUS, maxf(RADIUS, size.x - RADIUS))
	p.y = clampf(p.y, RADIUS, maxf(RADIUS, size.y - RADIUS))
	home = Vector2(p.x, p.y - size.y)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if editing:
		_edit_input(event)
		return
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed and _touch_index == -1 and is_visible_in_tree() and _zone().has_point(touch.position):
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


func _edit_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		var at := global_position + _home_point()
		if touch.pressed and _touch_index == -1 and touch.position.distance_to(at) <= RADIUS * 1.1:
			_touch_index = touch.index
			_grab = touch.position - at
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif not touch.pressed and touch.index == _touch_index:
			_touch_index = -1
			keep_inside()
			edited.emit()
		return
	var drag := event as InputEventScreenDrag
	if drag != null and drag.index == _touch_index:
		var p := drag.position - _grab - global_position
		p.x = clampf(p.x, RADIUS, maxf(RADIUS, size.x - RADIUS))
		p.y = clampf(p.y, RADIUS, maxf(RADIUS, size.y - RADIUS))
		home = Vector2(p.x, p.y - size.y)
		queue_redraw()
		get_viewport().set_input_as_handled()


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
	if not editing:
		_apply(Vector2.ZERO)


func _draw() -> void:
	var active := _touch_index != -1 and not editing
	var center := _center if active else _home_point()
	var knob := _knob if active else center
	var alpha := 0.55 if active or (editing and _touch_index != -1) else 0.3
	if editing:  # en la pantalla «Controles»: se ve la zona donde funciona
		var zone := _zone()
		draw_rect(Rect2(zone.position - global_position, zone.size), Color(0.4, 0.8, 1.0, 0.07))
		draw_rect(Rect2(zone.position - global_position, zone.size), Color(0.4, 0.8, 1.0, 0.35), false, 2.0)
		draw_arc(center, RADIUS + 6.0, 0.0, TAU, 64, Color(0.4, 0.8, 1.0, 0.8), 3.0, true)
	draw_circle(center, RADIUS, Color(0, 0, 0, alpha * 0.6))
	draw_arc(center, RADIUS, 0.0, TAU, 64, Color(1, 1, 1, alpha), 4.0, true)
	draw_circle(knob, RADIUS * 0.42, Color(1, 1, 1, alpha + 0.15))
