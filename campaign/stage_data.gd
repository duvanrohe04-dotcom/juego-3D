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

## 0..1: reflejos de la IA (bloquear combos y esquivar ráfagas de ki).
@export_range(0.0, 1.0) var reflex := 0.0

@export_group("Dinámicas")
## Fases de furia del jefe: 1 = al 50 % de vida; 2 = al 60 % y al 30 %.
## Cada fase lo transforma, le cura un poco y lo vuelve más rápido y fuerte.
@export_range(0, 2) var boss_phases := 0
## Empieza transformado y la transformación no se le acaba.
@export var start_transformed := false
## Vida que recupera el rival por segundo.
@export var regen := 0.0
## Daño que absorbe la coraza del rival (0 = nada, 0.3 = 30 % menos).
@export_range(0.0, 0.6) var armor := 0.0
## Los golpes ligeros no lo interrumpen.
@export var super_armor := false
## Peligro del escenario: golpea a los dos luchadores (avisa antes).
## Meteoritos y rayos marcan el suelo; el pulso es un anillo que sale del centro
## de la arena y solo se esquiva volando o saltando por encima.
@export_enum("Ninguno", "Lluvia de meteoritos", "Tormenta de rayos", "Pulso del vacío") var hazard := 0
## Segundos entre peligros.
@export var hazard_interval := 6.0
## El rival es tu propio luchador, en versión sombría.
@export var mirror_match := false
## Orbes de poder: aparecen por la arena y curan vida y ki a quien los toque.
@export var power_orbs := false
## Torretas de cristal que disparan ráfagas al jugador. Tócalas para destruirlas.
@export_range(0, 4) var turrets := 0
## Contrarreloj: segundos para ganar (0 = sin límite). Si se acaba, pierdes.
@export var time_limit := 0.0
## Aura opresiva: ki que pierde el jugador por segundo.
@export var ki_drain := 0.0

@export_group("Recompensa")
@export var xp_reward := 100


const HAZARD_NAMES := ["", "Lluvia de meteoritos", "Tormenta de rayos", "Pulso del vacío"]


## Lista corta de las dinámicas del nivel, para mostrarlas en la interfaz.
func dynamics() -> Array[String]:
	var list: Array[String] = []
	if boss_phases > 0:
		list.append("%d fase%s de furia" % [boss_phases, "s" if boss_phases > 1 else ""])
	if start_transformed:
		list.append("Transformado desde el inicio")
	if regen > 0.0:
		list.append("Regenera %d vida/s" % roundi(regen))
	if armor > 0.0:
		list.append("Coraza (-%d%% daño)" % roundi(armor * 100.0))
	if super_armor:
		list.append("Superarmadura")
	if hazard > 0:
		list.append(HAZARD_NAMES[hazard])
	if mirror_match:
		list.append("Combate contra tu reflejo")
	if turrets > 0:
		list.append("%d torreta%s de cristal" % [turrets, "s" if turrets > 1 else ""])
	if time_limit > 0.0:
		list.append("Contrarreloj: %d s" % roundi(time_limit))
	if ki_drain > 0.0:
		list.append("Aura opresiva (drena tu ki)")
	if power_orbs:
		list.append("Orbes de poder")
	return list


func has_dynamics() -> bool:
	return not dynamics().is_empty()


## Copia de la ficha del rival con la vida y el daño de este nivel.
## En un combate espejo, el rival es `player` con colores sombríos.
func build_rival(player: CharacterData = null) -> CharacterData:
	var data: CharacterData
	if mirror_match and player != null:
		data = _shadow_of(player)
	else:
		data = rival.duplicate() as CharacterData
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
	ai.reflex = reflex


## Rival tal como se muestra en los menús (sin los multiplicadores del nivel).
func preview_rival(player: CharacterData) -> CharacterData:
	if mirror_match and player != null:
		return _shadow_of(player)
	return rival


## Versión oscura de un luchador: mismas técnicas, colores del vacío.
static func _shadow_of(player: CharacterData) -> CharacterData:
	var data := player.duplicate() as CharacterData
	data.display_name = "Sombra de %s" % player.display_name
	data.title = "Tu reflejo sombrío"
	data.beam_name = "¡%s" % player.beam_name.trim_prefix("¡").to_upper().replace("!", " OSCURA!")
	data.transform_name = "FORMA SOMBRÍA"
	data.skin_color = player.skin_color.darkened(0.45).lerp(Color(0.45, 0.4, 0.55), 0.35)
	data.outfit_color = player.outfit_color.darkened(0.7)
	data.undersuit_color = Color(0.02, 0.02, 0.03)
	data.accent_color = Color(0.85, 0.12, 0.2)
	data.cloth_color = Color(0.12, 0.02, 0.05)
	data.hair_color = Color(0.06, 0.05, 0.08)
	data.hair_transformed_color = Color(0.85, 0.1, 0.25)
	data.eye_color = Color(1.0, 0.15, 0.2)
	data.eye_transformed_color = Color(1.0, 0.35, 0.35)
	data.aura_color = Color(0.55, 0.05, 0.2)
	data.aura_transformed_color = Color(0.9, 0.08, 0.3)
	data.ki_color = Color(1.0, 0.15, 0.35)
	return data
