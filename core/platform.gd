class_name Platform
extends RefCounted
## Detección de plataforma y estado de los controles táctiles.

## true en cuanto se muestran los controles táctiles (móvil o primer toque en pantalla).
static var touch_active := false


## Para pruebas en PC: `-- --mobile` hace que el juego se comporte como en un teléfono.
static var _force_mobile := "--mobile" in OS.get_cmdline_user_args()


static func is_mobile() -> bool:
	return _force_mobile or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


## Mostrar controles táctiles desde el inicio (móvil o `-- --touch` para probar en PC).
static func wants_touch_controls() -> bool:
	return is_mobile() or "--touch" in OS.get_cmdline_user_args()


## ¿Se juega con los dedos? (para elegir textos: «toca RAYO» en vez de «pulsa E»).
static func is_touch() -> bool:
	return touch_active or wants_touch_controls()


## Márgenes de la zona segura (muesca, cámara perforada, esquinas redondeadas) en
## unidades de la interfaz: izquierda, arriba, derecha, abajo. Cero fuera del móvil.
static func safe_margins(viewport: Viewport) -> Vector4:
	if not OS.has_feature("mobile") or viewport == null:
		return Vector4.ZERO
	var safe := DisplayServer.get_display_safe_area()
	var screen := Vector2(DisplayServer.screen_get_size())
	var window := Vector2(DisplayServer.window_get_size())
	if safe.size.x <= 0 or safe.size.y <= 0 or window.x <= 0.0 or window.y <= 0.0:
		return Vector4.ZERO
	var to_ui := viewport.get_visible_rect().size / window
	var limit := 0.12  # nunca más del 12 % por lado (valores raros de algunos teléfonos)
	return Vector4(
		clampf(safe.position.x, 0.0, screen.x * limit) * to_ui.x,
		clampf(safe.position.y, 0.0, screen.y * limit) * to_ui.y,
		clampf(screen.x - safe.end.x, 0.0, screen.x * limit) * to_ui.x,
		clampf(screen.y - safe.end.y, 0.0, screen.y * limit) * to_ui.y)


## Escala de la interfaz de combate: en un móvil la pantalla es pequeña y se mira de
## cerca, así que HUD y botones se agrandan para leerse y pulsarse bien.
## `-- --ui-scale=1.3` la fuerza (para probar en PC).
static func ui_scale() -> float:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ui-scale="):
			return clampf(arg.trim_prefix("--ui-scale=").to_float(), 0.75, 2.0)
	if not is_mobile():
		return 1.0
	var dpi := maxf(float(DisplayServer.screen_get_dpi()), 96.0)
	var inches := Vector2(DisplayServer.screen_get_size()).length() / dpi
	# Teléfono (< 7,5") → bastante más grande; tableta → un poco.
	return 1.3 if inches < 7.5 else 1.1
