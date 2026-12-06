extends Node
## Autocarga «MobileSupport»: lo que necesitan los teléfonos (Android, iPhone y web móvil).
##
## - Botón / gesto «atrás» de Android: ya no cierra el juego. Si el teclado está abierto
##   lo cierra; si no, hace lo mismo que Esc (pausa en la pelea, volver en los menús).
## - Teclado en pantalla: la interfaz sube para que el campo donde se escribe quede
##   visible encima del teclado, y tocar fuera del campo cierra el teclado.

var _shifted: CanvasLayer
var _shift := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back()


func _on_back() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		focus.release_focus()  # cierra el teclado y nada más
		return
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.physical_keycode = KEY_ESCAPE
		key.pressed = pressed
		Input.parse_input_event(key)


func _input(event: InputEvent) -> void:
	# Tocar fuera del campo de texto cierra el teclado (como en cualquier app).
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed:
		return
	var focus := get_viewport().gui_get_focus_owner() as LineEdit
	if focus == null:
		return
	var offset := _shifted.offset if _shifted else Vector2.ZERO
	if not focus.get_global_rect().grow(12.0).has_point(touch.position - offset):
		focus.release_focus.call_deferred()


func _process(delta: float) -> void:
	if not Platform.is_touch() and _shifted == null:
		return
	var focus := get_viewport().gui_get_focus_owner() as LineEdit
	var layer := _layer_of(focus) if focus else null
	var target := 0.0
	if layer:
		var keyboard := _keyboard_height()
		var window_h := float(DisplayServer.window_get_size().y)
		if keyboard > 0.0 and window_h > 0.0:
			var view_h := get_viewport().get_visible_rect().size.y
			var keyboard_top := view_h - keyboard * view_h / window_h
			target = clampf(focus.get_global_rect().end.y + 28.0 - keyboard_top, 0.0, view_h * 0.6)
	if layer != _shifted and _shifted:
		if is_instance_valid(_shifted):
			_shifted.offset.y = 0.0
		_shifted = null
		_shift = 0.0
	if layer:
		_shifted = layer
	if _shifted == null:
		return
	_shift = lerpf(_shift, target, clampf(delta * 14.0, 0.0, 1.0))
	if target == 0.0 and _shift < 0.5:
		_shift = 0.0
	_shifted.offset.y = -_shift
	if _shift == 0.0 and target == 0.0:
		_shifted = null


## Alto del teclado en píxeles reales de la ventana (0 si está cerrado).
func _keyboard_height() -> float:
	if OS.has_feature("web"):
		var value: Variant = JavaScriptBridge.eval(
			"window.visualViewport ? Math.max(0, window.innerHeight - window.visualViewport.height) * window.devicePixelRatio : 0", true)
		return float(value) if value != null else 0.0
	return float(DisplayServer.virtual_keyboard_get_height())


func _layer_of(node: Node) -> CanvasLayer:
	while node:
		if node is CanvasLayer:
			return node
		node = node.get_parent()
	return null
