class_name FighterController
extends Node
## Interfaz común entre el luchador y quien lo controla (jugador o IA).
## Acciones: light, heavy, blast, beam, charge, block, dash, teleport,
## transform, toggle_flight.

var fighter: Fighter


## Se llama al inicio de cada frame de física del luchador.
func tick(_delta: float) -> void:
	pass


## x = derecha, y = adelante (hacia el rival).
func get_move() -> Vector2:
	return Vector2.ZERO


## -1 bajar, +1 subir.
func get_vertical() -> float:
	return 0.0


func is_pressed(_action: StringName) -> bool:
	return false


func is_held(_action: StringName) -> bool:
	return false
