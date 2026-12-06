class_name AudioToggles
extends RefCounted
## Botones para pausar/reanudar la música y silenciar/activar los efectos.
## Se usan en la barra superior de los menús, en Editar perfil y en la pausa de la pelea.
## Todos se mantienen sincronizados entre sí (Audio.audio_changed).


## Botón de música ("music") o de efectos ("sfx"). Compacto = solo el icono (barra superior).
static func make(kind: String, compact := false) -> Button:
	var is_music := kind == "music"
	var accent := UIStyle.GOLD if is_music else UIStyle.CYAN
	var button := UIStyle.button("", accent, false, "music" if is_music else "speaker")
	if compact:
		button.custom_minimum_size = Vector2(56, 52)
		button.tooltip_text = "Música: pausar / reanudar" if is_music else "Efectos: silenciar / activar"
	else:
		button.add_theme_font_size_override("font_size", 18)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	var refresh := func() -> void:
		var on: bool = Audio.music_enabled if is_music else Audio.sfx_enabled
		var icon_name := ("music" if is_music else "speaker") + ("" if on else "_off")
		button.icon = UIIcons.get_icon(icon_name, 24)
		var color := UIStyle.TEXT if on else Color(UIStyle.MUTED, 0.75)
		for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "font_color", "font_hover_color"]:
			button.add_theme_color_override(state, color)
		if not compact:
			var name := "Música" if is_music else "Sonido"
			button.text = "%s %s" % [name, "ON" if on else "OFF"]
	refresh.call()
	button.pressed.connect(func() -> void:
		if is_music:
			Audio.set_music_enabled(not Audio.music_enabled)
		else:
			Audio.set_sfx_enabled(not Audio.sfx_enabled))
	Audio.audio_changed.connect(refresh)
	button.tree_exiting.connect(func() -> void:
		if Audio.audio_changed.is_connected(refresh):
			Audio.audio_changed.disconnect(refresh))
	return button


## Los dos botones juntos en una fila.
static func row(compact := false) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.add_child(make("music", compact))
	box.add_child(make("sfx", compact))
	return box
