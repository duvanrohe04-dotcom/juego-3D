class_name TouchControls
extends CanvasLayer
## Controles táctiles para móvil: joystick flotante a la izquierda y botones
## de acción a la derecha (pensados para el pulgar). Se muestran solos en
## móvil o al primer toque en una pantalla táctil.
##
## Todo se traduce a acciones de InputMap, así el combate funciona igual
## con teclado, mando o táctil.

const RIGHT_BOTTOM := Vector2(1, 1)
const LEFT_BOTTOM := Vector2(0, 1)
const CENTER_TOP := Vector2(0.5, 0)
const CENTER_BOTTOM := Vector2(0.5, 1)

var _combat: Control
var _after_match: Control


func _ready() -> void:
	layer = 5
	if "--touch" in OS.get_cmdline_user_args():
		Input.emulate_touch_from_mouse = true

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_combat = Control.new()
	_combat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_combat)
	_combat.add_child(TouchJoystick.new())

	# Mano derecha: el botón grande es el que más se usa
	_add(_combat, "GOLPE", &"attack_light", 110, Color(1.0, 0.55, 0.25), RIGHT_BOTTOM, Vector2(-200, -210))
	_add(_combat, "KI", &"ki_blast", 78, Color(0.35, 0.8, 1.0), RIGHT_BOTTOM, Vector2(-410, -150))
	_add(_combat, "RAYO", &"beam", 78, Color(0.75, 0.4, 1.0), RIGHT_BOTTOM, Vector2(-390, -345))
	_add(_combat, "ESQUIVA", &"dash", 70, Color(0.4, 1.0, 0.6), RIGHT_BOTTOM, Vector2(-200, -430))
	_add(_combat, "CARGAR", &"charge_ki", 60, Color(1.0, 0.85, 0.3), RIGHT_BOTTOM, Vector2(-590, -130))
	_add(_combat, "BLOQ.", &"block", 60, Color(0.7, 0.75, 0.85), RIGHT_BOTTOM, Vector2(-590, -285))
	_add(_combat, "TRANSF.", &"transform", 60, Color(1.0, 0.35, 0.45), RIGHT_BOTTOM, Vector2(-575, -450))
	# Mano izquierda, encima del joystick: subir / bajar volando
	_add(_combat, "SUBIR", &"fly_up", 62, Color(0.6, 0.9, 1.0), LEFT_BOTTOM, Vector2(95, -600))
	_add(_combat, "BAJAR", &"fly_down", 62, Color(0.6, 0.9, 1.0), LEFT_BOTTOM, Vector2(95, -460))

	var menu := _add(root, "MENÚ", &"", 46, Color(0.2, 0.2, 0.25), CENTER_TOP, Vector2(0, 70))
	menu.key = KEY_ESCAPE

	_after_match = Control.new()
	_after_match.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_after_match.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_after_match.visible = false
	root.add_child(_after_match)
	var retry := _add(_after_match, "REVANCHA", &"", 85, Color(1.0, 0.6, 0.3), CENTER_BOTTOM, Vector2(-130, -330))
	retry.key = KEY_R
	if GameSession.is_stage_mode():
		var next := _add(_after_match, "SIGUIENTE", &"", 85, Color(0.4, 1.0, 0.55), CENTER_BOTTOM, Vector2(130, -330))
		next.key = KEY_ENTER

	GameEvents.fighter_ko.connect(_on_fighter_ko)
	_set_active(Platform.wants_touch_controls())


func _input(event: InputEvent) -> void:
	# Primer toque real en una pantalla táctil: mostrar los controles
	if not visible and event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_set_active(true)


func _set_active(active: bool) -> void:
	visible = active
	Platform.touch_active = active


func _on_fighter_ko(_fighter: Node) -> void:
	_combat.visible = false
	await get_tree().create_timer(1.7, true, false, true).timeout
	_after_match.visible = true


func _add(parent: Control, text: String, action: StringName, radius: float, color: Color, anchor: Vector2, center: Vector2) -> TouchButton:
	var button := TouchButton.create(text, action, radius, color)
	parent.add_child(button)
	button.place(anchor, center)
	return button
