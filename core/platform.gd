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
