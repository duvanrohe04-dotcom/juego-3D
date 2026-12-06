class_name WorldData
extends Resource
## Ficha de un mundo. Cada mundo es un .tres: cielo, luz, suelo,
## tipo de rocas destructibles y astros en el cielo.

@export_group("Identidad")
@export var display_name := "Mundo"
@export var subtitle := ""
@export var random_seed := 1

@export_group("Cielo y luz")
@export var sky_top_color := Color(0.2, 0.4, 0.85)
@export var sky_horizon_color := Color(0.6, 0.8, 0.95)
@export var sun_color := Color(1, 0.95, 0.85)
@export var sun_energy := 1.3
@export var sun_pitch := -48.0
@export var sun_yaw := 35.0
@export var ambient_energy := 0.6
@export var fog_color := Color(0.6, 0.8, 0.95)
@export var fog_density := 0.002

@export_group("Terreno")
@export var ground_color_a := Color(0.2, 0.42, 0.38)
@export var ground_color_b := Color(0.12, 0.28, 0.3)
@export var rock_color := Color(0.32, 0.4, 0.55)
@export_enum("Agujas", "Rocas", "Pilares") var rock_style := 0
@export var rock_count := 40
@export var mountain_color := Color(0.25, 0.35, 0.5)
## Altura de la cordillera que rodea la arena (1 = normal).
@export var mountain_height := 1.0
## Color y cantidad de lo que cubre las cumbres (nieve, arena, polvo de estrellas…).
@export var snow_color := Color(0.92, 0.95, 1.0)
@export_range(0.0, 1.0) var snow_amount := 0.8
## La arena es una meseta: al borde hay un acantilado y abajo un mar de nubes.
@export var cloud_sea := false
@export var floating_islands := false
## Color de la energía del mundo: cristales, runas de la arena y nebulosa.
@export var accent_color := Color(0.35, 0.9, 1.0)
## Matas de hierba que se mecen con el viento (0 = sin vegetación).
@export var flora_amount := 0
@export var flora_base_color := Color(0.1, 0.3, 0.32)
@export var flora_tip_color := Color(0.45, 0.85, 0.8)
## Fuerza del viento base sobre la hierba (sube sola cuando un luchador carga energía).
@export_range(0.0, 1.0) var wind_strength := 0.22
## Cuántas nubes hay cerca del horizonte (0 = cielo despejado).
@export_range(0.0, 1.0) var cloud_amount := 0.6
## Las nubes derivan y se deforman con el tiempo (cielo vivo).
@export var animated_clouds := true
## Aurora boreal ondulante en lo alto del cielo (mejor en cielos oscuros).
@export var aurora := false
## Vida en el cielo: bandada de aves, pétalos al viento o brasas que ascienden.
@export_enum("Ninguna", "Aves", "Pétalos", "Brasas") var sky_life := 0
## Clima que cae sobre la arena (sigue a la cámara).
@export_enum("Despejado", "Nieve", "Lluvia", "Ceniza", "Arena") var weather := 0
@export_range(0.0, 1.5) var weather_amount := 1.0
## Relámpagos lejanos que iluminan el cielo de vez en cuando.
@export var lightning := false
## Suelo mojado o helado: charcos / placas de hielo que reflejan el cielo (0 = seco).
@export_range(0.0, 1.0) var ground_gloss := 0.12

@export_group("Astros")
@export var planet_color := Color(0.85, 0.7, 0.95)
@export var planet_size := 0.0
@export var planet_direction := Vector3(0.6, 0.35, -0.7)
@export var planet_ring := false
@export var moon_color := Color(0.95, 0.95, 1.0)
@export var moon_size := 0.0
@export var moon_direction := Vector3(-0.5, 0.5, -0.6)
