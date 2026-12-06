class_name CharacterData
extends Resource
## Ficha de un luchador. Cada personaje es un .tres con estos valores:
## añadir uno nuevo no requiere tocar código.

@export_group("Identidad")
@export var display_name := "Luchador"
@export var title := ""
@export var beam_name := "Rayo"
@export var transform_name := "Transformación"

@export_group("Estadísticas")
@export var max_health := 1000.0
@export var max_ki := 100.0
@export var ground_speed := 9.0
@export var fly_speed := 15.0
@export var dash_speed := 42.0
@export var melee_damage := 32.0
@export var heavy_damage := 85.0
@export var blast_damage := 22.0
@export var beam_damage := 210.0
@export var transform_power_mult := 1.45
@export var transform_speed_mult := 1.25

@export_group("Aspecto")
@export var body_scale := 1.0
## Complexión: < 1 más fino (hombros, brazos y piernas), > 1 más corpulento.
@export_range(0.8, 1.3, 0.01) var bulk := 1.0
## 0 = cresta en abanico, 1 = trenza con cuernos, 2 = moño
@export_enum("Cresta", "Trenza", "Moño") var hair_style := 0
@export var armored := false
## Tela con física: bufanda (dos colas al viento) o capa.
@export_enum("Nada", "Bufanda", "Capa") var cloth := 0
@export var cloth_color := Color(0.8, 0.16, 0.14)
## Celebración al ganar.
@export_enum("Puño al cielo", "Brazos cruzados", "Bíceps") var victory_pose := 0
@export var skin_color := Color(0.95, 0.8, 0.66)
@export var outfit_color := Color(0.1, 0.45, 0.5)
@export var undersuit_color := Color(0.08, 0.08, 0.12)
@export var accent_color := Color(0.95, 0.72, 0.2)
@export var hair_color := Color(0.9, 0.9, 0.95)
@export var hair_transformed_color := Color(0.45, 0.9, 1.0)
@export var eye_color := Color(0.2, 0.5, 0.9)
@export var eye_transformed_color := Color(0.6, 1.0, 1.0)

@export_group("Energía")
@export var aura_color := Color(0.6, 0.85, 1.0)
@export var aura_transformed_color := Color(0.3, 0.95, 1.0)
@export var ki_color := Color(0.35, 0.85, 1.0)
