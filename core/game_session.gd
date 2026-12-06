extends Node
## Estado que sobrevive entre recargas de escena: luchadores, mundo elegido
## y nivel en curso del Modo Niveles (o pelea libre).
## Para añadir un personaje, mundo o nivel nuevo basta con crear su .tres y listarlo aquí.

const ROSTER := [
	"res://characters/data/heroes/kairo.tres",
	"res://characters/data/heroes/vexa.tres",
	"res://characters/data/heroes/brann.tres",
	"res://characters/data/heroes/lyra.tres",
	"res://characters/data/heroes/sena.tres",
]

const WORLDS := [
	"res://worlds/data/cobalt_plains.tres",
	"res://worlds/data/scarlet_crater.tres",
	"res://worlds/data/celestial_sanctum.tres",
	"res://worlds/data/frost_glacier.tres",
	"res://worlds/data/jade_jungle.tres",
	"res://worlds/data/void_abyss.tres",
]

## Modo Niveles, en orden de desbloqueo (cada uno más difícil que el anterior).
## Cuatro capítulos de cinco niveles; el último de cada capítulo es un jefe.
const STAGES := [
	"res://campaign/data/stage_01.tres",
	"res://campaign/data/stage_02.tres",
	"res://campaign/data/stage_03.tres",
	"res://campaign/data/stage_04.tres",
	"res://campaign/data/stage_05.tres",
	"res://campaign/data/stage_06.tres",
	"res://campaign/data/stage_07.tres",
	"res://campaign/data/stage_08.tres",
	"res://campaign/data/stage_09.tres",
	"res://campaign/data/stage_10.tres",
	"res://campaign/data/stage_11.tres",
	"res://campaign/data/stage_12.tres",
	"res://campaign/data/stage_13.tres",
	"res://campaign/data/stage_14.tres",
	"res://campaign/data/stage_15.tres",
	"res://campaign/data/stage_16.tres",
	"res://campaign/data/stage_17.tres",
	"res://campaign/data/stage_18.tres",
	"res://campaign/data/stage_19.tres",
	"res://campaign/data/stage_20.tres",
]

const CHAPTER_SIZE := 5
const CHAPTERS := ["El Despertar", "Hielo y Jade", "Fuego y Sombra", "El Trono del Vacío"]

var player_index := 0
var rival_index := 1
var world_index := 0
## -1 = pelea libre; 0.. = índice en STAGES.
var stage_index := -1


func get_player_data() -> CharacterData:
	return load(ROSTER[player_index]) as CharacterData


func get_rival_data() -> CharacterData:
	var stage := get_stage()
	if stage:
		return stage.build_rival(get_player_data())
	return load(ROSTER[rival_index]) as CharacterData


func get_world_data() -> WorldData:
	var stage := get_stage()
	if stage:
		return stage.world
	return load(WORLDS[world_index]) as WorldData


## IA del rival, con la dificultad del nivel si hay uno en curso.
func make_rival_controller() -> AIController:
	var ai := AIController.new()
	var stage := get_stage()
	if stage:
		stage.configure_ai(ai)
	return ai


func select_player(index: int) -> void:
	player_index = clampi(index, 0, ROSTER.size() - 1)
	rival_index = (player_index + 1) % ROSTER.size()


func next_world() -> void:
	world_index = (world_index + 1) % WORLDS.size()


# --- Modo Niveles -----------------------------------------------------------------

func get_stage() -> StageData:
	if stage_index < 0:
		return null
	return load(STAGES[stage_index]) as StageData


func load_stage(index: int) -> StageData:
	return load(STAGES[index]) as StageData


func is_stage_mode() -> bool:
	return stage_index >= 0


func start_stage(index: int) -> void:
	stage_index = clampi(index, 0, STAGES.size() - 1)


func start_free_fight() -> void:
	stage_index = -1


func has_next_stage() -> bool:
	return stage_index >= 0 and stage_index + 1 < STAGES.size()
