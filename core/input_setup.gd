extends Node
## Registra los controles al iniciar (teclado, ratón y mando).
## Diseño simplificado: el ratón hace casi todo y las teclas de acción
## están alrededor de WASD (Q, E, F, T, Shift, Espacio).
## Las teclas antiguas (J, K, L, I, U, O) siguen funcionando como alternativa.

const KEYS := {
	&"move_forward": [KEY_W, KEY_UP],
	&"move_back": [KEY_S, KEY_DOWN],
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"fly_up": [KEY_SPACE],
	&"fly_down": [KEY_C, KEY_CTRL],
	&"dash": [KEY_SHIFT],
	&"attack_light": [KEY_J],
	&"ki_blast": [KEY_K, KEY_L],
	&"beam": [KEY_E, KEY_I],
	&"charge_ki": [KEY_Q, KEY_U],
	&"block": [KEY_F, KEY_O],
	&"transform": [KEY_T],
}

const MOUSE_BUTTONS := {
	&"attack_light": [MOUSE_BUTTON_LEFT],
	&"ki_blast": [MOUSE_BUTTON_RIGHT],
}

const JOY_BUTTONS := {
	&"attack_light": [JOY_BUTTON_X],
	&"attack_heavy": [JOY_BUTTON_Y],
	&"ki_blast": [JOY_BUTTON_B],
	&"fly_up": [JOY_BUTTON_A],
	&"dash": [JOY_BUTTON_RIGHT_SHOULDER],
	&"block": [JOY_BUTTON_LEFT_SHOULDER],
	&"teleport": [JOY_BUTTON_DPAD_UP],
	&"transform": [JOY_BUTTON_DPAD_DOWN],
	&"charge_ki": [JOY_BUTTON_DPAD_LEFT],
	&"beam": [JOY_BUTTON_DPAD_RIGHT],
	&"toggle_flight": [JOY_BUTTON_LEFT_STICK],
}

## acción -> [eje, dirección]
const JOY_AXES := {
	&"move_left": [JOY_AXIS_LEFT_X, -1.0],
	&"move_right": [JOY_AXIS_LEFT_X, 1.0],
	&"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
	&"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	&"fly_down": [JOY_AXIS_TRIGGER_LEFT, 1.0],
}

## Acciones que existen aunque no tengan tecla (las usan mando y controles táctiles).
const EXTRA_ACTIONS := [&"attack_heavy", &"teleport", &"toggle_flight"]


func _enter_tree() -> void:
	for action in EXTRA_ACTIONS:
		_ensure_action(action)

	for action in KEYS:
		_ensure_action(action)
		for key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)

	for action in MOUSE_BUTTONS:
		_ensure_action(action)
		for button in MOUSE_BUTTONS[action]:
			var event := InputEventMouseButton.new()
			event.button_index = button
			InputMap.action_add_event(action, event)

	for action in JOY_BUTTONS:
		_ensure_action(action)
		for button in JOY_BUTTONS[action]:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			InputMap.action_add_event(action, event)

	for action in JOY_AXES:
		_ensure_action(action)
		var event := InputEventJoypadMotion.new()
		event.axis = JOY_AXES[action][0]
		event.axis_value = JOY_AXES[action][1]
		InputMap.action_add_event(action, event)


## En táctil cada toque genera también un clic de ratón «emulado»: si el clic izquierdo
## sigue siendo GOLPE, mover el joystick o pulsar otro botón hace golpear sin querer.
## Los controles táctiles desactivan los botones del ratón mientras están activos.
func set_mouse_actions(enabled: bool) -> void:
	for action in MOUSE_BUTTONS:
		if not InputMap.has_action(action):
			continue
		for event in InputMap.action_get_events(action):
			if event is InputEventMouseButton:
				InputMap.action_erase_event(action, event)
		if enabled:
			for button in MOUSE_BUTTONS[action]:
				var event := InputEventMouseButton.new()
				event.button_index = button
				InputMap.action_add_event(action, event)
		Input.action_release(action)


func _ensure_action(action: StringName) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.25)
