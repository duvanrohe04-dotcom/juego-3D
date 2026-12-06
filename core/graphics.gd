extends Node
## Sistema de calidad gráfica escalable (Bajo → Ultra) + escala de resolución (hasta
## supermuestreo tipo 4K). Mantiene el renderizador Mobile fluido en GPU integrada y
## enciende SSAO / SSIL / reflejos automáticamente cuando el proyecto corre en Forward+
## (PCs potentes). Un solo sitio decide TODO el post-proceso, el AA y las sombras del juego.
##
## - apply_global(): AA, escala de resolución y calidad de sombras en el viewport raíz.
## - apply_environment(env): tonemapping, bloom, color grading y (si hay) AO/reflejos.
## - configure_sun(light): distancia y suavidad de las sombras según la calidad.
## La elección se guarda en user://graphics.cfg y se puede cambiar desde Editar perfil.

enum Quality { BAJO, MEDIO, ALTO, ULTRA }

const NAMES := ["Bajo", "Medio", "Alto", "Ultra"]
const CONFIG_PATH := "user://graphics.cfg"

var level := Quality.ALTO
## Multiplicador manual de resolución 3D: < 1 más rápido, > 1 supermuestreo (nitidez 4K).
var resolution_scale := 1.0
## Ajuste automático (solo teléfonos): si el juego va lento, baja la resolución 3D y,
## si no basta, la calidad. Así cada teléfono encuentra solo su punto fluido.
var _auto_scale := 1.0
var _window_time := 0.0
var _window_frames := 0
var _window_slow := 0
var _good_windows := 0
var _settle := 2.5
var _scene_id := 0

signal changed


func _ready() -> void:
	_load()
	apply_global()
	set_process(Platform.is_mobile() or "--auto-quality" in OS.get_cmdline_user_args())


func _process(delta: float) -> void:
	# Tras cambiar de escena se espera a que todo cargue antes de medir.
	var scene := get_tree().current_scene
	var id := scene.get_instance_id() if scene else 0
	if id != _scene_id:
		_scene_id = id
		_settle = 2.5
		_reset_window()
	if get_tree().paused:
		return
	# Un cuadro larguísimo = app en segundo plano, pestaña oculta o carga: no cuenta.
	if delta > 0.25:
		_reset_window()
		_settle = maxf(_settle, 1.0)
		return
	_settle -= delta
	if _settle > 0.0:
		return
	_window_time += delta
	_window_frames += 1
	if delta > 0.0255:  # más lento que ~40 FPS
		_window_slow += 1
	if _window_time < 2.0:
		return
	# Va lento si muchos cuadros (no uno suelto, como un tirón al compilar) pasan de 25 ms.
	var slow_ratio := float(_window_slow) / maxf(_window_frames, 1)
	_reset_window()
	if slow_ratio > 0.4:
		_good_windows = 0
		if _auto_scale > 0.66:
			_auto_scale = maxf(0.62, _auto_scale - 0.15)
			apply_global()
		elif level > Quality.BAJO:
			_auto_scale = 0.85
			set_level(level - 1)
		_settle = 1.0
	elif slow_ratio < 0.03 and _auto_scale < 1.0:
		_good_windows += 1
		if _good_windows >= 4:  # solo sube si va sobrado un buen rato
			_good_windows = 0
			_auto_scale = minf(1.0, _auto_scale + 0.07)
			apply_global()


func _reset_window() -> void:
	_window_time = 0.0
	_window_frames = 0
	_window_slow = 0

## Renderizador OpenGL (web y teléfonos): sin FXAA ni efectos de pantalla de Vulkan.
func is_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## ¿El proyecto corre en Forward+? Solo ahí existen SSAO / SSIL / SSR / TAA.
func is_forward_plus() -> bool:
	return str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "mobile")) == "forward_plus"


func quality_name() -> String:
	return NAMES[level]


# --- Persistencia -------------------------------------------------------------------

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		level = clampi(int(cfg.get_value("graphics", "level", Quality.ALTO)), 0, Quality.ULTRA)
		resolution_scale = clampf(float(cfg.get_value("graphics", "resolution_scale", 1.0)), 0.6, 2.0)
	elif Platform.is_mobile():
		# El navegador del teléfono rinde bastante menos que la app: empieza en Bajo.
		level = Quality.BAJO if OS.has_feature("web") else Quality.MEDIO
	# Override por línea de comandos para pruebas: godot -- --quality=0..3 --res-scale=1.5
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality="):
			level = clampi(int(arg.get_slice("=", 1)), 0, Quality.ULTRA)
		elif arg.begins_with("--res-scale="):
			resolution_scale = clampf(float(arg.get_slice("=", 1)), 0.6, 2.0)


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "level", level)
	cfg.set_value("graphics", "resolution_scale", resolution_scale)
	cfg.save(CONFIG_PATH)


func set_level(new_level: int) -> void:
	level = clampi(new_level, 0, Quality.ULTRA)
	_save()
	apply_global()
	changed.emit()


func set_resolution_scale(scale: float) -> void:
	resolution_scale = clampf(scale, 0.6, 2.0)
	_save()
	apply_global()
	changed.emit()


# --- Viewport: antialiasing, escala de resolución y sombras -------------------------

func apply_global() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	# Escala de resolución: las calidades bajas rinden por debajo del nativo; en alta se
	# respeta el nativo y se puede supermuestrear (resolution_scale > 1) para nitidez 4K.
	var scale: float = resolution_scale * float([0.75, 0.9, 1.0, 1.0][level])
	if Platform.is_mobile():
		# Las pantallas de móvil tienen muchísimos píxeles (2400×1080 o más) y la GPU es
		# modesta: el 3D se dibuja a una altura razonable y se escala (la interfaz sigue nítida).
		var target_height := float([600, 720, 860, 1000][level])
		var height := float(DisplayServer.window_get_size().y)  # píxeles reales de la pantalla
		if height > 0.0:
			scale = minf(scale, target_height / height)
		scale *= _auto_scale
		# 60 FPS como tope: suficiente para pelear y ahorra batería y calor.
		Engine.max_fps = 60
	scale = clampf(scale, 0.4, 2.0)
	vp.scaling_3d_scale = scale
	# FSR1 solo existe en Forward+; en Mobile el escalado usa bilineal (igual de válido).
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if (scale < 0.98 and is_forward_plus()) \
		else Viewport.SCALING_3D_MODE_BILINEAR
	# Antialiasing: MSAA sube con la calidad; FXAA solo en las bajas (ya suaviza barato).
	# MSAA 4x es caro (cada píxel ×4): el contorno toon ya define bien los bordes, así que
	# 2x basta en Medio/Alto y 4x queda para Ultra.
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][level]
	if Platform.is_mobile():
		# En el teléfono cada muestra extra cuesta mucho: MSAA solo desde Alto.
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X][level]
	var fxaa := level <= Quality.MEDIO and not is_compatibility()  # FXAA no existe en OpenGL
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	if is_forward_plus():
		vp.use_taa = level >= Quality.ALTO
	# Sombras direccionales más suaves (PCSS) en calidad alta.
	# Densidad de partículas de efectos (chispas, polvo) según la calidad.
	Effects.vfx_scale = [0.5, 0.7, 0.85, 1.0][level]
	RenderingServer.directional_soft_shadow_filter_set_quality([
		RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		RenderingServer.SHADOW_QUALITY_SOFT_HIGH][level])


# --- Entorno: tonemapping cinematográfico, bloom, color grading y AO ----------------

## Capa de calidad sobre un Environment ya montado con el cielo/niebla del mundo.
func apply_environment(env: Environment) -> void:
	# Tonemapping ACES: filmico y con color vivo (AgX lavaba demasiado los personajes).
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0

	# Bloom / glow: resplandor cinematográfico que crece con la calidad.
	# En el teléfono, calidad Baja sin resplandor (es de lo más caro en móvil).
	env.glow_enabled = not (Platform.is_mobile() and level == Quality.BAJO)
	env.glow_intensity = [0.55, 0.7, 0.85, 1.0][level]
	env.glow_strength = 1.0
	# Poco "bloom" global y umbral alto: solo brillan de verdad las auras y la energía,
	# no la piel ni el pelo iluminados (eso era lo que los dejaba pálidos y lavados).
	env.glow_bloom = [0.0, 0.0, 0.01, 0.015][level]
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	# Halos más anchos (más niveles de mezcla) en calidad alta.
	for i in 7:
		var on := i >= 1 and i <= (3 + level)
		env.set_glow_level(i, 1.0 if on else 0.0)

	# Color grading: contraste y saturación cinematográficos.
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = [1.04, 1.07, 1.1, 1.12][level]
	env.adjustment_saturation = [1.08, 1.12, 1.16, 1.2][level]

	# Oclusión ambiental, luz indirecta y reflejos: solo en Forward+ (PCs potentes).
	if is_forward_plus():
		env.ssao_enabled = level >= Quality.ALTO
		env.ssao_intensity = 2.0
		env.ssao_radius = 1.2
		env.ssil_enabled = level >= Quality.ULTRA
		env.ssr_enabled = level >= Quality.ULTRA
		env.ssr_max_steps = 32


## Distancia de sombra direccional según la calidad (lo lejano no necesita sombra).
func shadow_distance() -> float:
	if Platform.is_mobile():
		return float([35.0, 45.0, 55.0, 65.0][level])
	return float([45.0, 70.0, 95.0, 130.0][level])


## Ajusta la luz del sol (suavidad y división de sombras) a la calidad.
func configure_sun(light: DirectionalLight3D) -> void:
	# Calidad Baja en el teléfono: sin sombras del sol (ahorra una pasada entera de dibujo).
	light.shadow_enabled = not (Platform.is_mobile() and level == Quality.BAJO)
	light.directional_shadow_max_distance = shadow_distance()
	light.shadow_blur = [1.8, 1.5, 1.2, 1.0][level]
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if Platform.is_mobile() and level <= Quality.MEDIO \
		else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if level <= Quality.MEDIO or Platform.is_mobile() \
		else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS


## Factor para escalar la densidad de adornos del mundo (partículas, flora, etc.).
func detail_scale() -> float:
	return float([0.55, 0.8, 1.0, 1.25][level])
