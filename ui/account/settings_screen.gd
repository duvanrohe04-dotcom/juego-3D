extends MenuScreen
## Editar perfil, en dos tarjetas separadas:
## «Personalizar» (emblema y lema) y «Seguridad» (contraseña y eliminar cuenta).

const CARD_WIDTH := 520.0

var _delete_armed := false


func _init() -> void:
	model_screen_x = -1.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		go(PROFILE_SCENE)
		get_viewport().set_input_as_handled()


func _build_screen() -> void:
	var accent := PlayerProfiles.emblem_color()
	var outer := HBoxContainer.new()
	body.add_child(outer)
	outer.add_child(UIStyle.spacer(true, false))

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 16)
	outer.add_child(stack)
	var back := UIStyle.button("Volver al perfil (Esc)", accent, false, "back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.custom_minimum_size.x = 300
	back.pressed.connect(func() -> void: go(PROFILE_SCENE))
	stack.add_child(back)

	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 28)
	stack.add_child(cards)
	var customize := _customize_card(accent)
	customize.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cards.add_child(customize)
	var security := _security_card()
	security.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cards.add_child(security)


# --- Personalizar -----------------------------------------------------------------

func _customize_card(accent: Color) -> Control:
	var account := PlayerProfiles.current
	var parts := card("PERSONALIZAR", accent, CARD_WIDTH)
	var column: VBoxContainer = parts[1]
	column.add_theme_constant_override("separation", 14)

	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 20)
	column.add_child(preview_row)
	preview_row.add_child(UIStyle.emblem(PlayerProfiles.emblem_symbol(), accent, 96.0))
	var preview_text := VBoxContainer.new()
	preview_text.alignment = BoxContainer.ALIGNMENT_CENTER
	preview_row.add_child(preview_text)
	preview_text.add_child(UIStyle.label(String(account["username"]).to_upper(), 32, accent.lightened(0.3)))
	preview_text.add_child(UIStyle.label("Así te ven los demás", 16, UIStyle.MUTED))

	column.add_child(_subheading("palette", "COLOR DEL EMBLEMA", accent))
	var colors := HBoxContainer.new()
	colors.add_theme_constant_override("separation", 10)
	column.add_child(colors)
	for i in PlayerProfiles.EMBLEM_COLORS.size():
		var color: Color = PlayerProfiles.EMBLEM_COLORS[i]
		var selected := i == int(account["emblem_color"])
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(52, 52)
		var normal := UIStyle.box(color, Color.WHITE if selected else Color(0, 0, 0, 0.6), 4 if selected else 2, 26)
		if selected:
			normal.shadow_color = Color(color, 0.7)
			normal.shadow_size = 12
		swatch.add_theme_stylebox_override("normal", normal)
		swatch.add_theme_stylebox_override("hover", UIStyle.box(color.lightened(0.2), Color.WHITE, 3, 26))
		swatch.add_theme_stylebox_override("pressed", UIStyle.box(color, Color.WHITE, 4, 26))
		swatch.add_theme_stylebox_override("focus", UIStyle.box(Color(0, 0, 0, 0), Color.WHITE, 2, 26))
		if selected:
			swatch.icon = UIIcons.get_icon("check", 26)
			swatch.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			swatch.add_theme_color_override("icon_normal_color", UIStyle.INK)
		UIStyle.animate(swatch, 1.1)
		swatch.pressed.connect(_apply.bind({"emblem_color": i}))
		colors.add_child(swatch)

	column.add_child(_subheading("shield", "SÍMBOLO", accent))
	var symbols := HBoxContainer.new()
	symbols.add_theme_constant_override("separation", 10)
	column.add_child(symbols)
	for i in PlayerProfiles.EMBLEM_SYMBOLS.size():
		var symbol := UIStyle.button(PlayerProfiles.EMBLEM_SYMBOLS[i], accent, i == int(account["emblem_symbol"]))
		symbol.custom_minimum_size = Vector2(52, 52)
		symbol.add_theme_font_size_override("font_size", 26)
		symbol.pressed.connect(_apply.bind({"emblem_symbol": i}))
		symbols.add_child(symbol)

	column.add_child(_subheading("edit", "LEMA DE BATALLA", accent))
	var motto := UIStyle.field("Escribe tu lema (opcional)", false, "edit")
	motto.max_length = 60
	motto.text = account["motto"]
	column.add_child(motto)
	var status := status_label()
	var save := UIStyle.button("Guardar lema", accent, false, "check")
	var save_motto := func() -> void:
		PlayerProfiles.update_profile({"motto": motto.text})
		set_status(status, "Lema guardado.", true)
	save.pressed.connect(save_motto)
	motto.text_submitted.connect(func(_t: String) -> void: save_motto.call())
	column.add_child(save)
	column.add_child(status)
	return parts[0]


func _apply(changes: Dictionary) -> void:
	PlayerProfiles.update_profile(changes)
	Transition.reload()  # el color se ve en todo: barra, tarjetas y emblema


# --- Seguridad --------------------------------------------------------------------

func _security_card() -> Control:
	var parts := card("SEGURIDAD", UIStyle.ERROR.lerp(UIStyle.GOLD, 0.4), CARD_WIDTH)
	var column: VBoxContainer = parts[1]
	column.add_theme_constant_override("separation", 12)
	var status := status_label()

	column.add_child(_subheading("lock", "CAMBIAR CONTRASEÑA", UIStyle.GOLD))
	var old_password := UIStyle.field("Contraseña actual", true)
	column.add_child(old_password)
	var new_password := UIStyle.field("Nueva contraseña", true)
	column.add_child(new_password)
	var confirm := UIStyle.field("Repite la nueva contraseña", true)
	column.add_child(confirm)
	var save := UIStyle.button("Guardar contraseña", UIStyle.GOLD, false, "shield")
	column.add_child(save)
	save.pressed.connect(func() -> void:
		var error := PlayerProfiles.change_password(old_password.text, new_password.text, confirm.text)
		for f in [old_password, new_password, confirm]:
			f.clear()
		if error.is_empty():
			set_status(status, "Contraseña actualizada.", true)
		else:
			set_status(status, error))

	# Zona de peligro: separada y en rojo, para no confundirla con lo demás
	var danger := PanelContainer.new()
	var danger_style := UIStyle.shard(Color(UIStyle.ERROR.darkened(0.85), 0.5), Color(UIStyle.ERROR, 0.45), 1, 12)
	danger_style.border_width_left = 4
	danger_style.set_content_margin_all(16)
	danger.add_theme_stylebox_override("panel", danger_style)
	column.add_child(danger)
	var danger_column := VBoxContainer.new()
	danger_column.add_theme_constant_override("separation", 10)
	danger.add_child(danger_column)
	danger_column.add_child(_subheading("skull", "ZONA DE PELIGRO", UIStyle.ERROR))
	danger_column.add_child(wrapped(UIStyle.label("Eliminar la cuenta borra tu perfil, nivel, progreso e historial de este equipo. No se puede deshacer.", 16, UIStyle.MUTED)))
	var delete_password := UIStyle.field("Contraseña para confirmar", true)
	danger_column.add_child(delete_password)
	var delete_button := UIStyle.button("Eliminar cuenta", UIStyle.ERROR, false, "skull")
	danger_column.add_child(delete_button)
	delete_button.pressed.connect(func() -> void:
		if not _delete_armed:
			_delete_armed = true
			delete_button.text = "Pulsa otra vez para eliminarla"
			return
		var error := PlayerProfiles.delete_account(delete_password.text)
		if error.is_empty():
			go(LOGIN_SCENE)
		else:
			_delete_armed = false
			delete_button.text = "Eliminar cuenta"
			delete_password.clear()
			set_status(status, error))
	column.add_child(status)
	return parts[0]


## Subtítulo de sección: icono + texto en mayúsculas del color de la tarjeta.
func _subheading(icon_name: String, text: String, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var icon := UIStyle.icon(icon_name, color.lightened(0.2), 18)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var label := UIStyle.label(text, 16, color.lightened(0.3))
	label.add_theme_font_override("font", UIStyle.font("title"))
	row.add_child(label)
	return row
