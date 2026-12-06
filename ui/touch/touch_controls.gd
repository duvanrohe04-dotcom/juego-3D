class_name TouchControls
extends CanvasLayer
## Controles táctiles para móvil: joystick flotante a la izquierda y botones
## de acción a la derecha (pensados para el pulgar). Se muestran solos en
## móvil o al primer toque en una pantalla táctil.
##
## Todo se traduce a acciones de InputMap, así el combate funciona igual
## con teclado, mando o táctil. En móvil, los golpes fuertes vibran el teléfono.

const RIGHT_BOTTOM := Vector2(1, 1)
const LEFT_BOTTOM := Vector2(0, 1)
const LEFT_TOP := Vector2(0, 0)
const CENTER_BOTTOM := Vector2(0.5, 1)

var _root: Control
var _combat: Control
var _after_match: Control
var _next_button: TouchButton
var _vibrate_cooldown := 0.0


func _ready() -> void:
	layer = 5
	# Sigue atento en pausa: oculta los botones (no tapan el menú) y suelta los dedos.
	process_mode = Node.PROCESS_MODE_ALWAYS
	if "--touch" in OS.get_cmdline_user_args():
		Input.emulate_touch_from_mouse = true

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_root = root
	# Los botones quedan fuera de la muesca / cámara del teléfono (zona segura).
	var safe := Platform.safe_margins(get_viewport())
	root.offset_left = safe.x
	root.offset_top = safe.y
	root.offset_right = -safe.z
	root.offset_bottom = -safe.w

	_combat = Control.new()
	_combat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_combat)
	_combat.add_child(TouchJoystick.new())

	# Mano derecha, en abanico alrededor del pulgar: el botón grande es el más usado
	# y los de energía quedan más lejos. Compacto para caber en pantallas bajas.
	_add(_combat, "GOLPE", &"attack_light", 104, Color(1.0, 0.55, 0.25), RIGHT_BOTTOM, Vector2(-165, -165))
	_add(_combat, "KI", &"ki_blast", 70, Color(0.35, 0.8, 1.0), RIGHT_BOTTOM, Vector2(-350, -105))
	_add(_combat, "RAYO", &"beam", 70, Color(0.75, 0.4, 1.0), RIGHT_BOTTOM, Vector2(-325, -285))
	_add(_combat, "ESQUIVA", &"dash", 62, Color(0.4, 1.0, 0.6), RIGHT_BOTTOM, Vector2(-150, -365))
	_add(_combat, "CARGAR", &"charge_ki", 56, Color(1.0, 0.85, 0.3), RIGHT_BOTTOM, Vector2(-515, -85))
	_add(_combat, "BLOQ.", &"block", 56, Color(0.7, 0.75, 0.85), RIGHT_BOTTOM, Vector2(-495, -225))
	_add(_combat, "TRANSF.", &"transform", 56, Color(1.0, 0.35, 0.45), RIGHT_BOTTOM, Vector2(-465, -375))
	# Mano izquierda, encima del joystick: subir / bajar volando
	_add(_combat, "SUBIR", &"fly_up", 56, Color(0.6, 0.9, 1.0), LEFT_BOTTOM, Vector2(85, -478))
	_add(_combat, "BAJAR", &"fly_down", 56, Color(0.6, 0.9, 1.0), LEFT_BOTTOM, Vector2(85, -360))

	# Pausa: arriba a la izquierda, bajo la barra de vida (no tapa el título del nivel).
	var menu := _add(_combat, "II", &"", 36, Color(0.2, 0.2, 0.25), LEFT_TOP, Vector2(62, 222))
	menu.key = KEY_ESCAPE

	_after_match = Control.new()
	_after_match.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_after_match.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_after_match.visible = false
	root.add_child(_after_match)
	var stage_mode := GameSession.is_stage_mode()
	var buttons: Array = [["REVANCHA" if not stage_mode else "REPETIR", KEY_R, Color(1.0, 0.6, 0.3)]]
	if stage_mode:
		buttons.append(["SIGUIENTE", KEY_ENTER, Color(0.4, 1.0, 0.55)])
	else:
		buttons.append(["MUNDO", KEY_TAB, Color(0.35, 0.8, 1.0)])
	buttons.append(["SALIR", KEY_ESCAPE, Color(0.55, 0.55, 0.65)])
	var spacing := 190.0
	for i in buttons.size():
		var spec: Array = buttons[i]
		var x := (i - (buttons.size() - 1) * 0.5) * spacing
		var button := _add(_after_match, spec[0], &"", 78, spec[2], CENTER_BOTTOM, Vector2(x, -140))
		button.key = spec[1]
		if spec[1] == KEY_ENTER:
			_next_button = button

	GameEvents.fighter_ko.connect(_on_fighter_ko)
	GameEvents.camera_shake.connect(_on_camera_shake)
	_set_active(Platform.wants_touch_controls())


func _process(delta: float) -> void:
	_vibrate_cooldown -= delta
	_root.visible = not get_tree().paused


func _input(event: InputEvent) -> void:
	# Primer toque real en una pantalla táctil: mostrar los controles
	if not visible and event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_set_active(true)


func _exit_tree() -> void:
	if Platform.touch_active:
		InputSetup.set_mouse_actions(true)


func _set_active(active: bool) -> void:
	visible = active
	Platform.touch_active = active
	# Los clics emulados a partir de los toques no deben golpear por su cuenta.
	InputSetup.set_mouse_actions(not active)


## Vibración háptica en los impactos fuertes (solo móvil; requiere permiso VIBRATE).
func _on_camera_shake(strength: float, _duration: float) -> void:
	if not visible or not Platform.is_mobile() or strength < 0.45 or _vibrate_cooldown > 0.0:
		return
	_vibrate_cooldown = 0.12
	Input.vibrate_handheld(int(clampf(strength * 55.0, 20.0, 90.0)))


func _on_fighter_ko(fighter: Node) -> void:
	var player_lost := (fighter as Fighter) != null and (fighter as Fighter).controller is PlayerController
	_combat.visible = false
	if _next_button:
		_next_button.visible = not player_lost and GameSession.has_next_stage()
	await get_tree().create_timer(1.7, true, false, true).timeout
	_after_match.visible = true


func _add(parent: Control, text: String, action: StringName, radius: float, color: Color, anchor: Vector2, center: Vector2) -> TouchButton:
	var button := TouchButton.create(text, action, radius, color)
	parent.add_child(button)
	button.place(anchor, center)
	return button
