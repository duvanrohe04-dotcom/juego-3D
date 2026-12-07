extends Node
## Pantalla «Controles» (desde el perfil): el jugador arrastra cada botón táctil y el
## joystick a donde le quede cómodo y elige el tamaño de los botones. Se guarda en su
## perfil y la pelea usa esa distribución.
##
## Se ve a la misma escala que en la pelea (en el teléfono la interfaz de combate se
## agranda): lo que se coloca aquí queda exactamente igual al jugar.

const PROFILE_SCENE := "res://ui/account/profile_screen.tscn"
const LOGIN_SCENE := "res://ui/account/login_screen.tscn"

var _controls: TouchControls
var _size_label: Label
var _status: Label
var _old_emulate := false


func _ready() -> void:
	Engine.time_scale = 1.0
	Audio.play_music(&"menu")
	if not PlayerProfiles.is_signed_in():
		Transition.go.call_deferred(LOGIN_SCENE)
		return
	# Igual que main.gd: misma escala que los controles en la pelea.
	get_tree().root.content_scale_factor = Platform.ui_scale() if Platform.wants_touch_controls() else 1.0
	# En la PC se arrastra con el ratón.
	_old_emulate = Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true

	_build_background()
	_controls = TouchControls.new()
	_controls.editing = true
	_controls.layout = PlayerProfiles.touch_layout()
	add_child(_controls)
	_build_toolbar()
	_update_size_label()


func _exit_tree() -> void:
	get_tree().root.content_scale_factor = 1.0  # los menús están diseñados a escala normal
	Input.emulate_touch_from_mouse = _old_emulate


func _build_background() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.07, 0.1, 0.22))
	gradient.set_color(1, Color(0.02, 0.02, 0.07))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.5, 0.0)
	texture.fill_to = Vector2(0.5, 1.0)
	var back := TextureRect.new()
	back.texture = texture
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_SCALE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(back)
	# Referencia: arriba van las barras de vida durante la pelea.
	var bars := ColorRect.new()
	bars.color = Color(1, 1, 1, 0.04)
	bars.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bars.offset_bottom = 180
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bars)
	var hint := UIStyle.label("zona de las barras de vida", 18, Color(UIStyle.MUTED, 0.5))
	hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	hint.position = Vector2(40, 140)
	layer.add_child(hint)


func _build_toolbar() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.theme = UIStyle.theme()
	layer.add_child(holder)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(UIStyle.CYAN, 18))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.offset_top = 16
	holder.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var title := UIStyle.label("CONTROLES · ARRASTRA CADA BOTÓN A TU GUSTO", 24, UIStyle.CYAN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	row.add_child(UIStyle.label("Tamaño", 22, UIStyle.MUTED))
	var smaller := UIStyle.button("−", UIStyle.CYAN)
	smaller.custom_minimum_size = Vector2(64, 0)
	smaller.pressed.connect(func() -> void: _resize(-0.1))
	row.add_child(smaller)
	_size_label = UIStyle.label("100 %", 24, UIStyle.TEXT)
	_size_label.custom_minimum_size.x = 90
	_size_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_size_label)
	var bigger := UIStyle.button("+", UIStyle.CYAN)
	bigger.custom_minimum_size = Vector2(64, 0)
	bigger.pressed.connect(func() -> void: _resize(0.1))
	row.add_child(bigger)
	row.add_child(UIStyle.spacer(true, false))
	var reset := UIStyle.button("Restablecer", UIStyle.MUTED, false, "retry")
	reset.pressed.connect(_on_reset)
	row.add_child(reset)
	var cancel := UIStyle.button("Cancelar", UIStyle.MUTED, false, "back")
	cancel.pressed.connect(func() -> void: Transition.go(PROFILE_SCENE))
	row.add_child(cancel)
	var save := UIStyle.button("Guardar", UIStyle.GOLD, true, "check")
	save.pressed.connect(_on_save)
	row.add_child(save)

	_status = UIStyle.label("", 18, UIStyle.SUCCESS)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_status)


func _resize(step: float) -> void:
	_controls.set_button_scale(_controls.button_scale + step)
	_update_size_label()


func _update_size_label() -> void:
	_size_label.text = "%d %%" % roundi(_controls.button_scale * 100.0)


func _on_reset() -> void:
	_controls.reset_layout()
	_update_size_label()
	_status.text = "Distribución de fábrica (pulsa Guardar para quedártela)."


func _on_save() -> void:
	PlayerProfiles.set_touch_layout(_controls.current_layout())
	_status.text = "¡Guardado! Así quedarán en tus peleas."
	await get_tree().create_timer(0.6).timeout
	Transition.go(PROFILE_SCENE)
