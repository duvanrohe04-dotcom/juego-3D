class_name StageData
extends Resource
## Ficha de un nivel del Modo Niveles. Cada nivel es un .tres: rival, mundo
## y cuánto aprieta la IA. Para añadir uno, duplica un .tres de campaign/data/
## y añádelo a STAGES en core/game_session.gd (el orden es el de desbloqueo).

@export_group("Identidad")
@export var display_name := "Nivel"
@export_multiline var description := ""
@export var rival: CharacterData
@export var world: WorldData
@export var is_boss := false

@export_group("Dificultad")
## Solo informativo: estrellas que ve el jugador (1 a 5).
@export_range(1, 5) var stars := 1
## 0..1: qué tan seguido ataca la IA en vez de defenderse.
@export_range(0.0, 1.0) var aggression := 0.4
## Segundos entre decisiones de la IA: menos = reacciona más rápido.
@export var think_min := 0.4
@export var think_max := 0.7
## Pulsaciones por segundo de la IA en un choque de rayos.
@export var clash_mash_rate := 4.0
## Multiplicadores sobre la ficha del rival.
@export var health_mult := 1.0
@export var damage_mult := 1.0

@export_group("Recompensa")
@export var xp_reward := 100


## Copia de la ficha del rival con la vida y el daño de este nivel.
func build_rival() -> CharacterData:
	var data := rival.duplicate() as CharacterData
	data.max_health *= health_mult
	data.melee_damage *= damage_mult
	data.heavy_damage *= damage_mult
	data.blast_damage *= damage_mult
	data.beam_damage *= damage_mult
	return data


func configure_ai(ai: AIController) -> void:
	ai.aggression = aggression
	ai.think_min = think_min
	ai.think_max = think_max
	ai.clash_mash_rate = clash_mash_rate
