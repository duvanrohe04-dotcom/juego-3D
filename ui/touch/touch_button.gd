class_name TouchButton
extends Control
## Botón táctil redondo. Mientras el dedo está encima mantiene pulsada
## una acción de InputMap; o, si tiene `key`, envía esa tecla (menús).
## Soporta multitáctil: cada botón sigue su propio dedo.

signal edited  ## modo edición: el jugador lo soltó en otro sitio

var action: StringName
var key: Key = KEY_NONE
var label := ""
var radius := 70.0
var color := Color(1, 1, 1)
var id := ""  ## nombre con que se guarda su posición en el perfil
## Modo edición (pantalla «Controles»): arrastrarlo lo mueve en vez de pulsarlo.
var editing := false

var _touch_index := -1
var _anchor := Vector2.ZERO
var _grab := Vector2.ZERO


static func create(button_label: String, button_action: StringName, button_radius: float, button_color: Color) -> TouchButton:
	var button := TouchButton.new()
	button.label = button_label
	button.action = button_action
	button.radius = button_radius
	button.color = button_color
	return button


## Coloca el centro del botón respecto a una esquina de la pantalla (anclas 0..1).
func place(anchor: Vector2, center_offset: Vector2) -> void:
	_anchor = anchor
	anchor_left = anchor.x
	anchor_right = anchor.x
	anchor_top = anchor.y
	anchor_bottom = anchor.y
	offset_left = center_offset.x - radius
	offset_right = center_offset.x + radius
	offset_top = center_offset.y - radius
	offset_bottom = center_offset.y + radius


## Centro actual respecto a su esquina de anclaje (lo que se guarda en el perfil).
func center_offset() -> Vector2:
	var parent_size := (get_parent() as Control).size
	return position + size * 0.5 - parent_size * _anchor


## Lo mete dentro de la pantalla si quedó fuera (otra pantalla más pequeña, otro tamaño).
func keep_inside() -> void:
	var parent_size := (get_parent() as Control).size
	if parent_size.x <= 0.0 or parent_size.y <= 0.0:
		return
	var center := position + size * 0.5
	var fixed := Vector2(clampf(center.x, radius, maxf(radius, parent_size.x - radius)),
		clampf(center.y, radius, maxf(radius, parent_size.y - radius)))
	if not fixed.is_equal_approx(center):
		place(_anchor, fixed - parent_size * _anchor)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if editing:
		_edit_input(event)
		return
	var touch := event as InputEventScreenTouch
	if touch == null:
		return
	# Soltar el dedo siempre cuenta (aunque el botón esté oculto, p. ej. en pausa):
	# si no, la acción se quedaría pulsada.
	if not touch.pressed and touch.index == _touch_index:
		_touch_index = -1
		_set_pressed(false)
		return
	if not is_visible_in_tree():
		return
	if touch.pressed and _touch_index == -1:
		var center := global_position + size * 0.5
		if touch.position.distance_to(center) <= radius * 1.1:
			_touch_index = touch.index
			_set_pressed(true)
			get_viewport().set_input_as_handled()


## Modo edición: se agarra con el dedo y se suelta donde se quiera.
func _edit_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed and _touch_index == -1 and is_visible_in_tree():
			var center := global_position + size * 0.5
			if touch.position.distance_to(center) <= radius * 1.1:
				_touch_index = touch.index
				_grab = touch.position - center
				move_to_front()  # encima de los demás mientras se arrastra
				queue_redraw()
				get_viewport().set_input_as_handled()
		elif not touch.pressed and touch.index == _touch_index:
			_touch_index = -1
			keep_inside()
			queue_redraw()
			edited.emit()
		return
	var drag := event as InputEventScreenDrag
	if drag != null and drag.index == _touch_index:
		var parent := get_parent() as Control
		var center := drag.position - _grab - parent.global_position
		center.x = clampf(center.x, radius, maxf(radius, parent.size.x - radius))
		center.y = clampf(center.y, radius, maxf(radius, parent.size.y - radius))
		place(_anchor, center - parent.size * _anchor)
		get_viewport().set_input_as_handled()


func _set_pressed(pressed: bool) -> void:
	if key != KEY_NONE:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
	elif pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
	queue_redraw()


func _exit_tree() -> void:
	if _touch_index != -1 and key == KEY_NONE and not editing:
		Input.action_release(action)


func _draw() -> void:
	var center := size * 0.5
	var pressed := _touch_index != -1
	draw_circle(center, radius, Color(color.r, color.g, color.b, 0.55 if pressed else 0.28))
	draw_arc(center, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.9 if pressed else 0.55), 3.0, true)
	if editing:  # se nota que se puede mover: aro de color y, al agarrarlo, un halo
		draw_arc(center, radius + 6.0, 0.0, TAU, 48, Color(color, 0.95 if pressed else 0.6), 3.0, true)
		if pressed:
			draw_circle(center, radius + 14.0, Color(color, 0.12))
	var font := ThemeDB.fallback_font
	var font_size := int(clampf(radius * 0.32, 16.0, 30.0))
	var text_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var baseline := center + Vector2(-text_size.x * 0.5, font_size * 0.35)
	draw_string_outline(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0, 0, 0, 0.8))
	draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1))
