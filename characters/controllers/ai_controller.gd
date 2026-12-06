class_name AIController
extends FighterController
## IA del rival: decide cada pocos décimos de segundo según la distancia,
## el ki, la vida y lo que esté haciendo el oponente.

## 0..1: qué tan seguido ataca en vez de defenderse.
@export var aggression := 0.65
## Pulsaciones por segundo durante un choque de rayos.
@export var clash_mash_rate := 6.5
## Segundos entre decisiones (los niveles fáciles piensan más lento).
@export var think_min := 0.15
@export var think_max := 0.4
## 0..1: reflejos (bloquear combos, esquivar ráfagas y castigar huecos).
@export var reflex := 0.0

var _move := Vector2.ZERO
var _vertical := 0.0
var _pressed := {}
var _held := {}  # acción -> segundos restantes
var _think_timer := 0.0


func tick(delta: float) -> void:
	_pressed.clear()
	for action in _held.keys():
		_held[action] -= delta
		if _held[action] <= 0.0:
			_held.erase(action)

	if fighter.is_beam_clashing():
		if randf() < delta * clash_mash_rate:
			_pressed[&"beam"] = true
		return

	_update_vertical()
	_think_timer -= delta
	if _think_timer <= 0.0:
		_think_timer = randf_range(think_min, think_max)
		_decide()


func get_move() -> Vector2:
	return _move


func get_vertical() -> float:
	return _vertical


func is_pressed(action: StringName) -> bool:
	return _pressed.has(action)


func is_held(action: StringName) -> bool:
	return _held.has(action)


func _press(action: StringName) -> void:
	_pressed[action] = true


func _hold(action: StringName, seconds: float) -> void:
	_pressed[action] = true
	_held[action] = seconds


func _update_vertical() -> void:
	var height_gap := fighter.opponent.global_position.y - fighter.global_position.y
	if height_gap > 1.0:
		_vertical = 1.0
	elif height_gap < -1.0 and fighter.flying:
		_vertical = -1.0
	else:
		_vertical = 0.0


func _decide() -> void:
	var opp := fighter.opponent
	var dist := fighter.global_position.distance_to(opp.global_position)
	var ki := fighter.ki
	_move = Vector2.ZERO
	if opp.state == Fighter.State.KO:
		return

	# Reacciones defensivas
	if opp.state == Fighter.State.BEAM_FIRE or opp.state == Fighter.State.BEAM_CHARGE:
		var roll := randf()
		if ki >= Fighter.BEAM_KI_COST and roll < 0.5:
			_hold(&"beam", randf_range(0.6, 1.2))  # responder para provocar un choque
		elif ki >= Fighter.TELEPORT_KI_COST and roll < 0.8:
			_press(&"teleport")
		else:
			_move = Vector2(1.0 if randf() < 0.5 else -1.0, 0.0)
			_press(&"dash")
		return
	if opp.state == Fighter.State.ATTACK and dist < 4.0 and (randf() > aggression or randf() < reflex * 0.7):
		_hold(&"block", 0.5)
		return
	# Esquivar la lluvia de ráfagas de ki con un dash lateral
	if opp.blast_anim_time > 0.0 and dist > 6.0 and randf() < reflex * 0.6 and ki >= Fighter.DASH_KI_COST:
		_move = Vector2(1.0 if randf() < 0.5 else -1.0, 0.3)
		_press(&"dash")
		return
	# Castigar al rival mientras recarga ki o queda aturdido
	if reflex > 0.0 and (opp.state == Fighter.State.CHARGE or opp.state == Fighter.State.HITSTUN) and randf() < reflex:
		if dist > 3.0:
			_move = Vector2(0.0, 1.0)
			if ki >= Fighter.DASH_KI_COST:
				_press(&"dash")
		else:
			_press(&"heavy" if randf() < 0.35 else &"light")
		return

	# Transformarse cuando la pelea se pone seria
	if not fighter.transformed and ki >= 60.0 and fighter.health < fighter.data.max_health * 0.7 and randf() < 0.35:
		_press(&"transform")
		return

	# Recargar ki si está lejos y vacío
	if ki < 25.0 and dist > 16.0 and randf() < 0.6:
		_hold(&"charge", randf_range(0.8, 1.6))
		return

	if dist > 14.0:
		var r := randf()
		if r < 0.15 and ki >= Fighter.BEAM_KI_COST:
			_hold(&"beam", randf_range(0.6, 1.4))
		elif r < 0.45:
			_hold(&"blast", randf_range(0.3, 0.7))
			_move = Vector2(randf_range(-1.0, 1.0), 0.0)
		elif r < 0.6 and ki >= Fighter.DASH_KI_COST:
			_move = Vector2(0.0, 1.0)
			_press(&"dash")
		else:
			_move = Vector2(randf_range(-0.6, 0.6), 1.0)
	elif dist > 3.0:
		_move = Vector2(randf_range(-0.4, 0.4), 1.0)
		if randf() < 0.3 and ki >= Fighter.DASH_KI_COST:
			_press(&"dash")
		elif randf() < 0.08 and ki >= Fighter.TELEPORT_KI_COST:
			_press(&"teleport")
	else:
		if randf() < aggression * 0.8 + 0.15:
			_press(&"light" if randf() < 0.8 else &"heavy")
		else:
			_move = Vector2(randf_range(-1.0, 1.0), -0.5)
