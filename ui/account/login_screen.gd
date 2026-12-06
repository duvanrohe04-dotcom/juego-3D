extends MenuScreen
## Pantalla de entrada (escena inicial): pestañas «Iniciar sesión» y «Crear cuenta»
## en una tarjeta a la derecha; el luchador flota a la izquierda.

const CARD_WIDTH := 600.0

var _tab_login: Button
var _tab_register: Button
var _content: VBoxContainer
var _status: Label


func _init() -> void:
	requires_login = false
	model_screen_x = -1.0


func _ready() -> void:
	# --demo (pruebas IA contra IA) va directo a la pelea; con sesión abierta, al perfil.
	if "--demo" in OS.get_cmdline_user_args():
		go.call_deferred(BATTLE_SCENE)
		return
	if PlayerProfiles.is_signed_in() or PlayerProfiles.try_auto_sign_in():
		go.call_deferred(PROFILE_SCENE)
		return
	super()


func _build_screen() -> void:
	var row := HBoxContainer.new()
	body.add_child(row)
	row.add_child(UIStyle.spacer(true, false))

	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(center)

	var eyebrow := UIStyle.label("CREA TU LEYENDA", 16, UIStyle.CYAN)
	eyebrow.add_theme_font_override("font", _spaced_font())
	center.add_child(eyebrow)
	var welcome := UIStyle.label("BIENVENIDO, GUERRERO", 40, UIStyle.TEXT)
	welcome.add_theme_font_override("font", UIStyle.font("title"))
	center.add_child(welcome)
	var underline := UIStyle.fade_line(UIStyle.GOLD, 3)
	underline.custom_minimum_size.x = 340
	center.add_child(underline)
	var gap0 := Control.new()
	gap0.custom_minimum_size.y = 6
	center.add_child(gap0)
	center.add_child(UIStyle.label("Tu leyenda empieza con una cuenta. Sube de rango, supera los 8 niveles\ny derrota al Emperador del Vacío.", 18, UIStyle.MUTED))
	center.add_child(UIStyle.spacer(false, false))
	var parts := card("", UIStyle.GOLD, CARD_WIDTH)
	center.add_child(parts[0])
	var column: VBoxContainer = parts[1]
	column.add_theme_constant_override("separation", 16)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 0)
	column.add_child(tabs)
	_tab_login = _tab("INICIAR SESIÓN")
	_tab_register = _tab("CREAR CUENTA")
	tabs.add_child(_tab_login)
	tabs.add_child(_tab_register)
	_tab_login.pressed.connect(_show_login)
	_tab_register.pressed.connect(_show_register)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 14)
	column.add_child(_content)
	_show_login()

	var gap := Control.new()
	gap.custom_minimum_size.y = 14
	center.add_child(gap)
	center.add_child(_steps())

	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 12
	center.add_child(gap2)
	center.add_child(_reassurance())


## Línea de confianza al pie: cuenta local, sin servidor, contraseña a salvo.
func _reassurance() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var lock := UIStyle.icon("lock", UIStyle.MUTED, 16)
	lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lock)
	var text := UIStyle.label("Cuenta local en este equipo · tu contraseña nunca se guarda en texto plano", 15, UIStyle.MUTED)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	return row


## Cómo empezar, en tres pasos numerados bajo la tarjeta.
func _steps() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size.x = CARD_WIDTH
	var steps := [["Crea tu cuenta", UIStyle.CYAN], ["Elige luchador", UIStyle.GOLD], ["Supera 8 niveles", UIStyle.VOID.lightened(0.3)]]
	for i in steps.size():
		var color: Color = steps[i][1]
		var chip := PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var style := UIStyle.shard(Color(UIStyle.PANEL_BG, 0.72), Color(color, 0.3), 1, 10)
		style.border_width_bottom = 3
		style.border_color = Color(color, 0.7)
		style.content_margin_top = 8
		style.content_margin_bottom = 8
		style.content_margin_left = 12
		style.content_margin_right = 10
		chip.add_theme_stylebox_override("panel", style)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		chip.add_child(line)
		line.add_child(UIStyle.keycap(str(i + 1), color, 16))
		var text := UIStyle.label(steps[i][0], 17, UIStyle.TEXT)
		text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(text)
		row.add_child(chip)
	return row


func _tab(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 58
	b.add_theme_font_override("font", UIStyle.font("title"))
	b.add_theme_font_size_override("font_size", 23)
	b.add_theme_color_override("font_color", UIStyle.MUTED)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(0.05, 0.05, 0.1))
	b.add_theme_color_override("font_hover_pressed_color", Color(0.05, 0.05, 0.1))
	var normal := UIStyle.shard(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.12), 1, 10, UIStyle.SKEW)
	normal.border_width_bottom = 3
	var hover := UIStyle.shard(Color(UIStyle.GOLD, 0.12), Color(UIStyle.GOLD, 0.5), 1, 10, UIStyle.SKEW)
	hover.border_width_bottom = 3
	var pressed := UIStyle.shard(UIStyle.GOLD, UIStyle.GOLD.lightened(0.4), 1, 10, UIStyle.SKEW)
	pressed.border_width_bottom = 3
	pressed.shadow_color = Color(UIStyle.GOLD, 0.35)
	pressed.shadow_size = 12
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	UIStyle.animate(b, 1.02)
	return b


## Enlace sutil bajo el botón para saltar a la otra pestaña ("¿Primera vez? Crear cuenta").
func _switch_hint(question: String, action: String, callback: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var q := UIStyle.label(question, 17, UIStyle.MUTED)
	q.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(q)
	var link := Button.new()
	link.flat = true
	link.text = action
	link.focus_mode = Control.FOCUS_NONE
	link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	link.add_theme_font_override("font", UIStyle.font("strong"))
	link.add_theme_font_size_override("font_size", 18)
	for state in ["font_color", "font_focus_color"]:
		link.add_theme_color_override(state, UIStyle.GOLD)
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		link.add_theme_color_override(state, UIStyle.GOLD.lightened(0.35))
	link.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	link.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	link.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	link.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	link.pressed.connect(callback)
	row.add_child(link)
	return row


func _reset_content(login_tab: bool) -> void:
	_tab_login.set_pressed_no_signal(login_tab)
	_tab_register.set_pressed_no_signal(not login_tab)
	for child in _content.get_children():
		child.queue_free()
	_status = status_label()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and _tab_register and _tab_register.button_pressed:
		_show_login()
		get_viewport().set_input_as_handled()


# --- Iniciar sesión ---------------------------------------------------------------

func _show_login() -> void:
	_reset_content(true)
	_content.add_child(wrapped(UIStyle.label("Entra para guardar tu nivel, tu progreso en el Modo Niveles y tu luchador favorito.", 19, UIStyle.MUTED)))

	var user := UIStyle.field("Usuario", false, "user")
	user.text = PlayerProfiles.last_username()
	_content.add_child(user)
	var password := UIStyle.field("Contraseña", true, "lock")
	_content.add_child(password)

	# Casilla dibujada con texto: la de por defecto casi no se ve sobre el panel oscuro.
	var remember := Button.new()
	remember.toggle_mode = true
	remember.flat = true
	remember.alignment = HORIZONTAL_ALIGNMENT_LEFT
	remember.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	remember.text = "Recordarme en este equipo"
	remember.icon = _check_box(false)
	_tint_check(remember, false)
	remember.add_theme_constant_override("h_separation", 12)
	remember.add_theme_font_override("font", UIStyle.font("strong"))
	remember.add_theme_font_size_override("font_size", 20)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color", "font_pressed_color"]:
		remember.add_theme_color_override(state, UIStyle.TEXT)
	remember.toggled.connect(func(on: bool) -> void:
		remember.icon = _check_box(on)
		_tint_check(remember, on))
	_content.add_child(remember)
	_content.add_child(_status)

	var enter := UIStyle.button("ENTRAR", UIStyle.GOLD, true, "play")
	_content.add_child(enter)
	_content.add_child(_switch_hint("¿Primera vez por aquí?", "Crear cuenta", _show_register))

	var submit := func() -> void:
		var error := PlayerProfiles.sign_in(user.text, password.text, remember.button_pressed)
		if error.is_empty():
			go(PROFILE_SCENE)
		else:
			set_status(_status, error)
			password.clear()
			if not Platform.is_touch():
				password.grab_focus()
	enter.pressed.connect(submit)
	password.text_submitted.connect(func(_t: String) -> void: submit.call())
	user.text_submitted.connect(func(_t: String) -> void: password.grab_focus())
	# En el teléfono el teclado no se abre solo: tapaba la pantalla nada más entrar.
	if not Platform.is_touch():
		(password if not user.text.is_empty() else user).grab_focus.call_deferred()


# --- Crear cuenta -----------------------------------------------------------------

func _show_register() -> void:
	_reset_content(false)
	_content.add_child(wrapped(UIStyle.label("La cuenta se guarda en este equipo y la contraseña nunca se almacena en texto plano.", 19, UIStyle.MUTED)))

	var user := UIStyle.field("Usuario (3 a 16 letras, números o _)", false, "user")
	user.max_length = 16
	_content.add_child(user)
	var password := UIStyle.field("Contraseña (mínimo %d caracteres)" % PlayerProfiles.MIN_PASSWORD, true, "lock")
	_content.add_child(password)
	var confirm := UIStyle.field("Repite la contraseña", true, "lock")
	_content.add_child(confirm)
	_content.add_child(_status)

	var create := UIStyle.button("CREAR CUENTA", UIStyle.GOLD, true, "star")
	_content.add_child(create)
	_content.add_child(_switch_hint("¿Ya tienes cuenta?", "Iniciar sesión", _show_login))

	var submit := func() -> void:
		var error := PlayerProfiles.register(user.text, password.text, confirm.text)
		if error.is_empty():
			go(PROFILE_SCENE)
		else:
			set_status(_status, error)
	create.pressed.connect(submit)
	confirm.text_submitted.connect(func(_t: String) -> void: submit.call())
	user.text_submitted.connect(func(_t: String) -> void: password.grab_focus())
	password.text_submitted.connect(func(_t: String) -> void: confirm.grab_focus())
	if not Platform.is_touch():
		user.grab_focus.call_deferred()

## Casilla dibujada: rombo vacío o marcado con el check dorado.
func _check_box(on: bool) -> Texture2D:
	return UIIcons.get_icon("check" if on else "spark", 26)

func _tint_check(button: Button, on: bool) -> void:
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(state, UIStyle.GOLD if on else UIStyle.MUTED)
