extends Node
## Autocarga «MobileSupport»: lo que necesitan los teléfonos (Android, iPhone y web móvil).
##
## - Botón / gesto «atrás» de Android: ya no cierra el juego. Si el teclado está abierto
##   lo cierra; si no, hace lo mismo que Esc (pausa en la pelea, volver en los menús).
## - Teclado en pantalla: la interfaz sube para que el campo donde se escribe quede
##   visible encima del teclado, y tocar fuera del campo cierra el teclado.
## - iPhone en vertical (el juego se gira solo): el teclado del sistema saldría vertical y
##   tapado, así que se usa un teclado propio, dibujado dentro del juego y ya en horizontal.

var _shifted: CanvasLayer
var _shift := 0.0
var _custom := false  # web con el juego girado (o --vkb): teclado propio en vez del del sistema
var _force_custom := false
var _poll := 0.0
var _edits: Array[LineEdit] = []

var _kb_layer: CanvasLayer
var _kb_panel: PanelContainer
var _kb_rows: VBoxContainer
var _kb_upper := false
var _kb_symbols := false

const LETTERS := ["1234567890", "qwertyuiop", "asdfghjklñ"]
const LETTERS_4 := "zxcvbnm"
const SYMBOLS := ["1234567890", "!@#$%&*()=", "-_+./:;,?'"]
const SYMBOLS_4 := "\"~^<>[]{}"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_force_custom = "--vkb" in OS.get_cmdline_user_args()
	get_tree().node_added.connect(_on_node_added)
	_check_rotation()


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


func _on_node_added(node: Node) -> void:
	if node is LineEdit:
		_edits.append(node)
		node.virtual_keyboard_enabled = not _custom


## ¿Está el juego girado (teléfono en vertical en la web)? Entonces se usa el teclado propio.
func _check_rotation() -> void:
	var value := _force_custom
	if not value and OS.has_feature("web"):
		var raw: Variant = JavaScriptBridge.eval("window.__furiaTeclado ? window.__furiaTeclado() : '0,0'", true)
		var parts := str(raw).split(",")
		value = parts.size() > 1 and parts[1] == "1"
	if value == _custom:
		return
	_custom = value
	var keep: Array[LineEdit] = []
	for edit in _edits:
		if is_instance_valid(edit):
			edit.virtual_keyboard_enabled = not _custom
			keep.append(edit)
	_edits = keep


func _input(event: InputEvent) -> void:
	# Tocar fuera del campo de texto cierra el teclado (como en cualquier app).
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed:
		return
	var focus := get_viewport().gui_get_focus_owner() as LineEdit
	if focus == null:
		return
	if _kb_layer and _kb_layer.visible and _kb_panel.get_global_rect().has_point(touch.position):
		return
	var offset := _shifted.offset if _shifted else Vector2.ZERO
	if not focus.get_global_rect().grow(12.0).has_point(touch.position - offset):
		focus.release_focus.call_deferred()


func _process(delta: float) -> void:
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.5
		_check_rotation()
	var focus := get_viewport().gui_get_focus_owner() as LineEdit
	if _force_custom and focus == null and "--vkb-focus" in OS.get_cmdline_user_args():
		for edit in _edits:  # prueba: enfoca el primer campo visible
			if is_instance_valid(edit) and edit.is_visible_in_tree():
				edit.grab_focus()
				break
	_update_keyboard(focus if _custom else null)
	if not _custom and not Platform.is_touch() and _shifted == null:
		return
	var layer := _layer_of(focus) if focus else null
	var target := 0.0
	if layer:
		var view_len := get_viewport().get_visible_rect().size.y
		var keyboard_start := -1.0
		if _custom:
			keyboard_start = view_len - _kb_panel.size.y
		else:
			var keyboard := _keyboard_height()
			var window_len := float(DisplayServer.window_get_size().y)
			if keyboard > 0.0 and window_len > 0.0:
				keyboard_start = view_len - keyboard * view_len / window_len
		if keyboard_start >= 0.0:
			target = clampf(focus.get_global_rect().end.y + 28.0 - keyboard_start, 0.0, view_len * 0.6)
	if layer != _shifted and _shifted:
		if is_instance_valid(_shifted):
			_shifted.offset = Vector2.ZERO
		_shifted = null
		_shift = 0.0
	if layer:
		_shifted = layer
	if _shifted == null:
		return
	_shift = lerpf(_shift, target, clampf(delta * 14.0, 0.0, 1.0))
	if target == 0.0 and _shift < 0.5:
		_shift = 0.0
	_shifted.offset = Vector2(0.0, -_shift)
	if _shift == 0.0 and target == 0.0:
		_shifted = null


## Alto del teclado del sistema en píxeles reales de la ventana (0 si está cerrado).
func _keyboard_height() -> float:
	if OS.has_feature("web"):
		var value: Variant = JavaScriptBridge.eval(
			"window.__furiaTeclado ? window.__furiaTeclado() : ((window.visualViewport ? Math.max(0, window.innerHeight - window.visualViewport.height) * window.devicePixelRatio : 0) + ',0')", true)
		return float(str(value).split(",")[0])
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return 0.0  # PC con pantalla táctil: no hay teclado del sistema que medir
	return float(DisplayServer.virtual_keyboard_get_height())


func _layer_of(node: Node) -> CanvasLayer:
	while node:
		if node is CanvasLayer:
			return node
		node = node.get_parent()
	return null


# --- Teclado propio (iPhone en vertical) ---------------------------------------------

func _update_keyboard(focus: LineEdit) -> void:
	if focus == null:
		if _kb_layer and _kb_layer.visible:
			_kb_layer.visible = false
		return
	if _kb_layer == null:
		_build_keyboard()
	if not _kb_layer.visible:
		_kb_layer.visible = true
		_kb_upper = false
		_kb_symbols = false
		_fill_keys()
	var height := roundf(get_viewport().get_visible_rect().size.y * 0.37)
	if absf(_kb_panel.custom_minimum_size.y - height) > 1.0:
		_kb_panel.custom_minimum_size.y = height
		_kb_panel.offset_top = -height


func _build_keyboard() -> void:
	_kb_layer = CanvasLayer.new()
	_kb_layer.layer = 120
	_kb_layer.visible = false
	add_child(_kb_layer)
	_kb_panel = PanelContainer.new()
	_kb_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.06, 0.14, 0.97)
	style.border_color = Color(0.3, 0.8, 1.0, 0.5)
	style.border_width_top = 2
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	_kb_panel.add_theme_stylebox_override("panel", style)
	_kb_layer.add_child(_kb_panel)
	_kb_rows = VBoxContainer.new()
	_kb_rows.add_theme_constant_override("separation", 5)
	_kb_panel.add_child(_kb_rows)


func _fill_keys() -> void:
	for child in _kb_rows.get_children():
		_kb_rows.remove_child(child)
		child.queue_free()
	var rows: Array = SYMBOLS if _kb_symbols else LETTERS
	for text in rows:
		_add_row(text)
	# Cuarta fila: mayúscula/símbolos + letras + borrar.
	var fourth := _new_row()
	var shift_key := _key("⇧" if not _kb_symbols else "", 1.5, func() -> void:
		_kb_upper = not _kb_upper
		_fill_keys())
	shift_key.visible = not _kb_symbols
	fourth.add_child(shift_key)
	for ch in (SYMBOLS_4 if _kb_symbols else LETTERS_4):
		fourth.add_child(_char_key(ch))
	fourth.add_child(_key("⌫", 1.5, _backspace))
	# Quinta fila: cambio de teclado, @ . espacio _ - y Listo.
	var last := _new_row()
	last.add_child(_key("ABC" if _kb_symbols else "?123", 1.5, func() -> void:
		_kb_symbols = not _kb_symbols
		_fill_keys()))
	last.add_child(_char_key("@"))
	last.add_child(_char_key("."))
	last.add_child(_key("espacio", 4.0, func() -> void: _type(" ")))
	last.add_child(_char_key("_"))
	last.add_child(_char_key("-"))
	last.add_child(_key("Listo", 2.0, _done, true))


func _new_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_kb_rows.add_child(row)
	return row


func _add_row(text: String) -> void:
	var row := _new_row()
	for ch in text:
		row.add_child(_char_key(ch))


func _char_key(ch: String) -> Button:
	var shown := ch.to_upper() if (_kb_upper and not _kb_symbols) else ch
	return _key(shown, 1.0, func() -> void:
		_type(shown)
		if _kb_upper:
			_kb_upper = false
			_fill_keys.call_deferred())


func _key(text: String, weight: float, action: Callable, accent := false) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE  # no le quita el foco al campo
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.size_flags_stretch_ratio = weight
	button.custom_minimum_size = Vector2(0, 24)
	button.add_theme_font_size_override("font_size", 22)
	var base := Color(0.1, 0.8, 1.0, 0.9) if accent else Color(0.14, 0.18, 0.32, 1.0)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = base if state != "pressed" else base.lightened(0.35)
		box.set_corner_radius_all(8)
		button.add_theme_stylebox_override(state, box)
	if accent:
		button.add_theme_color_override("font_color", Color(0.02, 0.05, 0.12))
		button.add_theme_color_override("font_hover_color", Color(0.02, 0.05, 0.12))
		button.add_theme_color_override("font_pressed_color", Color(0.02, 0.05, 0.12))
	button.pressed.connect(action)
	return button


func _type(text: String) -> void:
	var edit := get_viewport().gui_get_focus_owner() as LineEdit
	if edit and edit.editable:
		edit.insert_text_at_caret(text)


func _backspace() -> void:
	var edit := get_viewport().gui_get_focus_owner() as LineEdit
	if edit and edit.editable:
		edit.delete_char_at_caret()


func _done() -> void:
	var edit := get_viewport().gui_get_focus_owner() as LineEdit
	if edit == null:
		return
	edit.text_submitted.emit(edit.text)
	if get_viewport().gui_get_focus_owner() == edit:
		edit.release_focus()
