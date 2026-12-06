class_name Platform
extends RefCounted
## Detección de plataforma y estado de los controles táctiles.

## true en cuanto se muestran los controles táctiles (móvil o primer toque en pantalla).
static var touch_active := false


static func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


## Mostrar controles táctiles desde el inicio (móvil o `-- --touch` para probar en PC).
static func wants_touch_controls() -> bool:
	return is_mobile() or "--touch" in OS.get_cmdline_user_args()


## ¿Se juega con los dedos? (para elegir textos: «toca RAYO» en vez de «pulsa E»).
static func is_touch() -> bool:
	return touch_active or wants_touch_controls()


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
