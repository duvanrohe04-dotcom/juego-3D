class_name TouchButton
extends Control
## Botón táctil redondo. Mientras el dedo está encima mantiene pulsada
## una acción de InputMap; o, si tiene `key`, envía esa tecla (menús).
## Soporta multitáctil: cada botón sigue su propio dedo.

var action: StringName
var key: Key = KEY_NONE
var label := ""
var radius := 70.0
var color := Color(1, 1, 1)

var _touch_index := -1


static func create(button_label: String, button_action: StringName, button_radius: float, button_color: Color) -> TouchButton:
	var button := TouchButton.new()
	button.label = button_label
	button.action = button_action
	button.radius = button_radius
	button.color = button_color
	return button


## Coloca el centro del botón respecto a una esquina de la pantalla (anclas 0..1).
func place(anchor: Vector2, center_offset: Vector2) -> void:
	anchor_left = anchor.x
	anchor_right = anchor.x
	anchor_top = anchor.y
	anchor_bottom = anchor.y
	offset_left = center_offset.x - radius
	offset_right = center_offset.x + radius
	offset_top = center_offset.y - radius
	offset_bottom = center_offset.y + radius


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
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
	if _touch_index != -1 and key == KEY_NONE:
		Input.action_release(action)


func _draw() -> void:
	var center := size * 0.5
	var pressed := _touch_index != -1
	draw_circle(center, radius, Color(color.r, color.g, color.b, 0.55 if pressed else 0.28))
	draw_arc(center, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.9 if pressed else 0.55), 3.0, true)
	var font := ThemeDB.fallback_font
	var font_size := int(clampf(radius * 0.32, 16.0, 30.0))
	var text_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var baseline := center + Vector2(-text_size.x * 0.5, font_size * 0.35)
	draw_string_outline(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0, 0, 0, 0.8))
	draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1))
