class_name PlayerController
extends FighterController
## Traduce teclado/ratón/mando/táctil a acciones del luchador.
## Ayudas para que sea fácil de jugar:
## - Mantener GOLPE lanza el golpe fuerte (no hace falta otro botón).
## - Durante un choque de rayos sirve pulsar RAYO o GOLPE.

const HEAVY_HOLD_TIME := 0.35

const ACTIONS := {
	&"light": &"attack_light",
	&"heavy": &"attack_heavy",
	&"blast": &"ki_blast",
	&"beam": &"beam",
	&"charge": &"charge_ki",
	&"block": &"block",
	&"dash": &"dash",
	&"teleport": &"teleport",
	&"transform": &"transform",
	&"toggle_flight": &"toggle_flight",
}

var _attack_hold := 0.0
var _heavy_fired := false
var _heavy_pending := false


func tick(delta: float) -> void:
	_heavy_pending = false
	if Input.is_action_pressed(&"attack_light"):
		_attack_hold += delta
		if _attack_hold >= HEAVY_HOLD_TIME and not _heavy_fired:
			_heavy_fired = true
			_heavy_pending = true
	else:
		_attack_hold = 0.0
		_heavy_fired = false


func get_move() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward")


func get_vertical() -> float:
	return Input.get_axis(&"fly_down", &"fly_up")


func is_pressed(action: StringName) -> bool:
	match action:
		&"heavy":
			return _heavy_pending or Input.is_action_just_pressed(&"attack_heavy")
		&"beam":
			if fighter != null and fighter.is_beam_clashing():
				return Input.is_action_just_pressed(&"beam") or Input.is_action_just_pressed(&"attack_light")
	return ACTIONS.has(action) and Input.is_action_just_pressed(ACTIONS[action])


func is_held(action: StringName) -> bool:
	return ACTIONS.has(action) and Input.is_action_pressed(ACTIONS[action])
