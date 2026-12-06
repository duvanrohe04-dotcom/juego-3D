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
	"res://worlds/data/golden_ruins.tres",
	"res://worlds/data/star_nebula.tres",
]

## Modo Niveles: campaign/data/stage_01.tres … stage_50.tres, en orden de desbloqueo
## (cada uno más difícil que el anterior). Cinco capítulos de diez niveles; el último
## de cada capítulo es un jefe. Para añadir niveles, crea el .tres y sube STAGE_COUNT.
const STAGE_COUNT := 50
const CHAPTER_SIZE := 10
const CHAPTERS := ["Despertar", "Escarcha", "Infierno", "Abismo", "Génesis"]

var STAGES: Array[String] = []

func _init() -> void:
	for i in STAGE_COUNT:
		STAGES.append("res://campaign/data/stage_%02d.tres" % (i + 1))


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
