# Furia Astral

Juego de peleas 3D estilo anime hecho en **Godot 4.3+** con personajes y mundos **originales**.
Combate aéreo y en tierra, combos, ráfagas de ki, rayos con choque de rayos,
transformaciones con aura, teletransporte y escenarios destructibles.

## Cómo abrirlo

1. Instala Godot 4.3 o superior (versión estándar, no hace falta la de .NET): https://godotengine.org/download
2. Abre Godot → **Importar** → elige el archivo `project.godot` de esta carpeta.
3. Pulsa **F5** para jugar.

## Controles

Controles simplificados: el ratón hace casi todo y las acciones están alrededor de WASD.
Las teclas antiguas (J, K, L, I, U, O) siguen funcionando.

| Acción | Teclado / ratón | Móvil (táctil) | Mando |
|---|---|---|---|
| Moverse | WASD o flechas | Joystick (toca en la mitad izquierda) | Stick izquierdo |
| Subir / bajar volando | Espacio / Ctrl o C | SUBIR / BAJAR | A / gatillo izq. |
| Combo (4 golpes, se lanza solo hacia el rival) | Clic izq. | GOLPE | X |
| Golpe fuerte (lanza al rival) | Mantener clic izq. | Mantener GOLPE | Y |
| Ráfagas de ki (mantener) | Clic der. | KI | B |
| Rayo (mantener para cargar, soltar para disparar) | E | RAYO | Cruceta → |
| Choque de rayos | E o clic izq. muy rápido | RAYO muy rápido | Cruceta → |
| Dash · si te atacan de cerca o te lanzan un rayo: **esquiva** (teletransporte) | Shift | ESQUIVA | RB |
| Cargar ki | Q (mantener) | CARGAR | Cruceta ← |
| Bloquear | F (mantener) | BLOQ. | LB |
| Transformarse (cuesta 50 de ki) | T | TRANSF. | Cruceta ↓ |

En pantalla aparecen consejos según la situación (ki listo para transformarte, sin ki, choque de rayos).
Los controles táctiles salen solos en móvil o al tocar una pantalla táctil; para probarlos en PC:
`godot --path . res://main.tscn -- --touch` (el ratón hace de dedo).

| Menú y partida | Teclado | Móvil |
|---|---|---|
| Elegir luchador | 1 / 2 / 3 | |
| Cambiar de mundo | Tab | |
| Reiniciar | R | REVANCHA (tras el KO) |
| Mostrar / ocultar la guía de controles | H | |
| Pausa (continuar, reiniciar, salir y controles) | Esc | MENÚ (arriba al centro) |
| Siguiente nivel (tras ganar) | Enter | SIGUIENTE |

## Pantallas

El juego arranca en el login. Cada pantalla es su propia escena y comparte la base
`ui/common/menu_screen.gd` (fondo 3D con el mundo y un luchador flotando en su aura,
barra superior con el logo y tu ficha de jugador).

| Pantalla | Escena | Qué tiene |
|---|---|---|
| Login | `ui/account/login_screen.tscn` | Pestañas **Iniciar sesión** / **Crear cuenta**, «Recordarme» |
| Perfil | `ui/account/profile_screen.tscn` | Izquierda: tarjeta de guerrero y estadísticas · Centro: luchador favorito · Derecha: Jugar, últimas peleas y cuenta |
| Editar perfil | `ui/account/settings_screen.tscn` | **Personalizar** (emblema y lema) y **Seguridad** (contraseña, eliminar cuenta) |
| Modo Niveles | `ui/campaign/stage_select.tscn` | Los 8 niveles, ficha del nivel elegido y su rival en 3D |

- Usuario de 3 a 16 letras, números o `_`; contraseña de al menos 6 caracteres.
- **Experiencia**: victoria en pelea libre +120 XP, en un nivel su recompensa (80 a 500 XP);
  derrota +40; y +4 por golpe del último combo (máx. 20). Subir del nivel N al N+1 cuesta 100·N XP.
  Rangos: Aprendiz de Aura (1), Guerrero de Ki (3), Rompecielos (6), Señor del Rayo (10), Leyenda Astral (15).

Las cuentas se guardan **solo en este equipo** en `user://players.json`
(en Windows: `%APPDATA%\Godot\app_userdata\Furia Astral\players.json`). La contraseña no se
guarda: solo una sal aleatoria y un hash SHA-256 iterado. Es un sistema local, sin servidor.
Las peleas se registran solas (`core/player_profiles.gd` escucha `GameEvents`); `--demo` no cuenta.
Para probar sin tocar tus cuentas: `-- --profiles-file=C:/ruta/prueba.json`.

## Modo Niveles

Ocho niveles en orden; ganar uno abre el siguiente. Cada nivel sube la vida y el daño del rival
y hace que la IA sea más agresiva y reaccione más rápido.

| Nivel | Nombre | Rival | Dificultad | Vida rival | Recompensa |
|---|---|---|---|---|---|
| 1 | La Puerta de Hierro | **Rook**, Centinela de Hierro *(nuevo)* | ★ | 675 | 80 XP |
| 2 | Sombra en el Desierto | Vexa | ★ | 828 | 100 XP |
| 3 | Ojo de la Tormenta | **Nyra**, Cazadora de Tormentas *(nueva)* | ★★ | 880 | 130 XP |
| 4 | El Muro de Bronce | Brann | ★★ | 1375 | 160 XP |
| 5 | Corazón del Volcán (jefe) | **Ozrik**, el Devorasoles *(nuevo)* | ★★★ | 1687 | 220 XP |
| 6 | Duelo Astral | Kairo | ★★★★ | 1350 | 260 XP |
| 7 | Tempestad Eterna | Nyra (revancha) | ★★★★ | 1320 | 320 XP |
| 8 | El Trono del Vacío (jefe final) | **Malvek**, Emperador del Vacío *(nuevo)* | ★★★★★ | 2520 | 500 XP |

Al terminar la pelea, el panel de resultado muestra botones con lo que sigue (también con teclas):
**Enter** pasa al siguiente nivel tras ganar, **R** lo repite y **Esc** vuelve a la lista.
Durante la pelea, **Esc** abre la pausa; la guía de controles se pliega sola tras unos segundos (**H** la vuelve a mostrar).
Para probar uno directamente: `godot --path . res://main.tscn -- --stage=3`.

### Añadir un nivel
1. Duplica un `.tres` de `campaign/data/` y elige rival, mundo, dificultad (agresividad,
   tiempo de reacción, choque de rayos, vida y daño) y recompensa.
2. Añade la ruta a `STAGES` en `core/game_session.gd` (el orden es el de desbloqueo).
   Los rivales nuevos van en `characters/data/enemies/`.
## Personajes

| Luchador | Estilo | Transformación | Rayo |
|---|---|---|---|
| **Kairo**, el Viajero de las Estrellas | Equilibrado | Forma Astral | Lanza Astral |
| **Vexa**, Reina del Eclipse | Rápida, menos vida | Forma Eclipse | Colapso Eclipse |
| **Brann**, el Coloso de Bronce | Lento, pega fuerte, más vida | Furia Titánica | Rugido Tectónico |

## Mundos

- **Planeta Veyra**: llanuras de cobalto con agujas de piedra, un planeta con anillo y una luna.
- **Desierto de Ónix**: cráter escarlata al atardecer bajo una gigante roja.
- **Santuario Celeste**: ruinas de pilares con islas flotantes.

## Estructura

```
core/            Autoloads: controles (input_setup), eventos (game_events), sesión y niveles
                 (game_session), cuentas (player_profiles), plataforma (platform), árbitro (battle_manager)
                 y transiciones entre escenas (scene_transition)
characters/      fighter.gd           física, máquina de estados y combate
                 fighter_model.gd     cuerpo, sombreado anime (toon + contorno) y animación
                 character_data.gd    ficha de un luchador
                 controllers/         jugador e IA (misma interfaz)
                 data/heroes/         luchadores elegibles: kairo, vexa, brann
                 data/enemies/        rivales del Modo Niveles: rook, nyra, ozrik, malvek
combat/          ki_blast.gd, beam.gd, beam_clash.gd
worlds/          arena.gd (construye el mundo), destructible_rock.gd, world_data.gd + data/
campaign/        stage_data.gd + data/stage_01..08.tres (una ficha por nivel)
camera/          fight_camera.gd
vfx/             effects.gd (explosiones, estrella de impacto, chispas, ondas, cráteres, polvo)
ui/common/       ui_style.gd (estilo único de todo el juego), ui_icons.gd (iconos SVG) y menu_screen.gd (base de los menús)
ui/account/      login, perfil y editar perfil (una escena cada uno)
ui/campaign/     stage_select (Modo Niveles)
ui/battle/       battle_hud.gd (interfaz de combate) y slant_bar.gd (barras inclinadas de vida, ki y XP)
ui/touch/        controles táctiles para móvil
```

## Identidad visual

- **Paleta**: azul noche de fondo, **dorado** para lo importante (títulos, botones principales, recompensas),
  **cian** para el jugador y la energía, **violeta** para jefes y el vacío. Todo sale de las constantes de `ui_style.gd`.
- **Forma de esquirla**: paneles, botones y barras tienen dos esquinas cortadas e inclinación, como cristales de ki.
  Se crean con `UIStyle.shard()`, `UIStyle.panel_style()` y `SlantBar`.
- **Tipografía**: Bahnschrift (o Segoe UI / Roboto si no está), en cursiva forzada para títulos.
- **Iconos**: dibujados en SVG dentro de `ui_icons.gd` (`UIStyle.icon("crown", color)`), sin archivos de imagen.
- **Mundos**: cielo con nebulosa, estrellas y nubes; suelo con círculo rúnico y emblema que brillan con el `accent_color`
  de cada mundo; rocas y montañas con piedra estilizada (degradado por altura, estratos, polvo o nieve arriba);
  hierba que se mece con el viento (`flora_*` en cada mundo, una sola malla instanciada) y polvo de luz flotando.
- **Rendimiento**: renderizador *Mobile*, mallas y materiales compartidos, partículas por CPU y pocas luces con sombra.

## Personajes por dentro

Cada luchador se arma por código con piezas y articulaciones: cadera, pecho, cabeza,
hombros, **codos**, caderas y **rodillas**. Así puede ponerse en guardia (puños a la altura
del mentón), doblar las piernas al correr y al volar, y estirar el brazo al golpear.
Los materiales usan sombreado **toon** y un **contorno negro** (la malla inflada y vista por
dentro) para el aspecto de anime. Los ojos tienen blanco, iris, pupila y brillo.
Para retocar el diseño, todo está en `characters/fighter_model.gd`:
`_build_legs`, `_build_torso`, `_build_head`, `_build_arms` y `_guard_pose`.
### Añadir un personaje
1. Duplica `characters/data/heroes/kairo.tres`, cambia nombre, colores, estadísticas y estilo de pelo.
2. Añade la ruta a `ROSTER` en `core/game_session.gd`.

### Añadir un mundo
1. Duplica un `.tres` de `worlds/data/` y ajusta cielo, suelo, rocas y astros.
2. Añade la ruta a `WORLDS` en `core/game_session.gd`.

## Próximos pasos

- Cambiar los cuerpos hechos con piezas por modelos 3D propios (Blender o VRoid Studio)
  con animaciones de Mixamo. Solo hay que reemplazar `fighter_model.gd`.
- Texturas 4K y cielos HDRI de Poly Haven (CC0) para los mundos.
- Sonido y música, menú de selección y más ataques especiales por personaje.
