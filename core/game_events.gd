extends Node
## Bus de eventos global. Desacopla combate, cámara, HUD y efectos:
## quien emite no necesita saber quién escucha.

signal fighter_damaged(target: Node, amount: float, attacker: Node)
signal fighter_ko(fighter: Node)
signal camera_shake(strength: float, duration: float)
signal hit_stop(duration: float)
signal announce(text: String, color: Color)
## Mensaje fijo (no se desvanece), p. ej. las opciones tras un KO.
signal prompt(text: String, color: Color)
## Esc durante la pelea: el HUD abre el menú de pausa.
signal pause_requested
