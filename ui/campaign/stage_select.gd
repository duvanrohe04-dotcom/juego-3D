extends MenuScreen
## Modo Niveles: cuadrícula de niveles (cada uno más difícil) y la ficha del nivel
## elegido. El rival del nivel flota a la derecha con su placa de nombre.
## Ganar un nivel abre el siguiente.

const TILE_SIZE := Vector2(196, 138)
const COLUMNS := 5

var _selected := 0
var _chapter := 0
var _tiles: Array[Button] = []
var _chapter_tabs: Array[Button] = []
var _grid: GridContainer
var _details: VBoxContainer
var _rival_plate: PanelContainer


func _init() -> void:
	model_screen_x = 1.6


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		go(PROFILE_SCENE)
		get_viewport().set_input_as_handled()


func _build_screen() -> void:
	var row := HBoxContainer.new()
	body.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 18)
	row.add_child(left)
	row.add_child(UIStyle.spacer(true, false))
	# Derecha: el rival en 3D (fondo) y, debajo, su placa de nombre
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 600
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right)
	right.add_child(UIStyle.spacer(false, true))
	_rival_plate = PanelContainer.new()
	_rival_plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rival_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_rival_plate)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	left.add_child(header)
	var back := UIStyle.button("Perfil" if Platform.is_touch() else "Perfil (Esc)", UIStyle.GOLD, false, "back")
	back.custom_minimum_size.x = 200
	back.pressed.connect(func() -> void: go(PROFILE_SCENE))
	header.add_child(back)
	var title := UIStyle.label("MODO NIVELES", 44, UIStyle.GOLD)
	header.add_child(title)
	var map_icon := UIStyle.icon("map", UIStyle.CYAN, 30)
	map_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(map_icon)
	var cleared := PlayerProfiles.stages_cleared()
	header.add_child(UIStyle.spacer(true, false))
	var progress := VBoxContainer.new()
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress.add_theme_constant_override("separation", 4)
	header.add_child(progress)
	var count := UIStyle.label("%d / %d superados" % [cleared, GameSession.STAGES.size()], 20, UIStyle.TEXT)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	progress.add_child(count)
	progress.add_child(UIStyle.bar(cleared, GameSession.STAGES.size(), UIStyle.GOLD, Vector2(220, 8)))

	# Pestañas de capítulo: cada una muestra sus cinco niveles (el último, un jefe).
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	left.add_child(tabs)
	for c in GameSession.CHAPTERS.size():
		var tab := _chapter_tab(c)
		_chapter_tabs.append(tab)
		tabs.add_child(tab)

	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	left.add_child(_grid)

	var parts := card("", UIStyle.GOLD)
	parts[0].size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(parts[0])
	_details = parts[1]

	# Empieza en el siguiente nivel por jugar (o en el último si ya se completó todo).
	var first := mini(cleared, GameSession.STAGES.size() - 1)
	_show_chapter(first / GameSession.CHAPTER_SIZE)
	_select(first)


func _chapter_tab(chapter: int) -> Button:
	var first := chapter * GameSession.CHAPTER_SIZE
	var unlocked := PlayerProfiles.is_stage_unlocked(first)
	var done := PlayerProfiles.stages_cleared() >= first + GameSession.CHAPTER_SIZE
	var text := "%d · %s" % [chapter + 1, String(GameSession.CHAPTERS[chapter]).to_upper()]
	var color := UIStyle.SUCCESS if done else (UIStyle.GOLD if unlocked else UIStyle.MUTED)
	var tab := UIStyle.button(text, color, false, "check" if done else ("map" if unlocked else "lock"))
	tab.toggle_mode = true
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.disabled = not unlocked
	tab.pressed.connect(func() -> void:
		_show_chapter(chapter)
		_select(clampi(PlayerProfiles.stages_cleared(), first, first + GameSession.CHAPTER_SIZE - 1)))
	return tab


func _show_chapter(chapter: int) -> void:
	_chapter = chapter
	for c in _chapter_tabs.size():
		_chapter_tabs[c].set_pressed_no_signal(c == chapter)
	for tile in _tiles:
		tile.queue_free()
	_tiles.clear()
	var first := chapter * GameSession.CHAPTER_SIZE
	for i in range(first, mini(first + GameSession.CHAPTER_SIZE, GameSession.STAGES.size())):
		var tile := _stage_tile(i)
		_tiles.append(tile)
		_grid.add_child(tile)


## Rival que se muestra (en el combate espejo, la sombra de tu luchador).
func _rival_of(stage: StageData) -> CharacterData:
	return stage.preview_rival(GameSession.get_player_data())


func _stage_tile(index: int) -> Button:
	var stage := GameSession.load_stage(index)
	var unlocked := PlayerProfiles.is_stage_unlocked(index)
	var done := index < PlayerProfiles.stages_cleared()
	var rival := _rival_of(stage)
	var aura := rival.aura_color

	var tile := Button.new()
	tile.custom_minimum_size = TILE_SIZE
	tile.toggle_mode = true
	var border := UIStyle.SUCCESS if done else (aura if unlocked else Color(1, 1, 1, 0.15))
	var normal := UIStyle.shard(Color(aura.darkened(0.88), 0.88), Color(border, 0.55), 1, 18)
	normal.border_width_bottom = 4
	normal.border_color = Color(border, 0.8)
	var hover := UIStyle.shard(Color(aura.darkened(0.75), 0.92), aura.lightened(0.4), 2, 18)
	hover.border_width_bottom = 4
	hover.shadow_color = Color(aura, 0.4)
	hover.shadow_size = 14
	var chosen := UIStyle.shard(Color(aura.darkened(0.6), 0.95), UIStyle.GOLD, 3, 18)
	chosen.border_width_bottom = 5
	chosen.shadow_color = Color(UIStyle.GOLD, 0.45)
	chosen.shadow_size = 18
	var locked_style := UIStyle.shard(Color(0.015, 0.015, 0.035, 0.75), Color(1, 1, 1, 0.08), 1, 18)
	tile.add_theme_stylebox_override("normal", normal)
	tile.add_theme_stylebox_override("hover", hover)
	tile.add_theme_stylebox_override("pressed", chosen)
	tile.add_theme_stylebox_override("hover_pressed", chosen)
	tile.add_theme_stylebox_override("disabled", locked_style)
	tile.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if unlocked:
		UIStyle.animate(tile, 1.04)
	tile.disabled = not unlocked
	tile.pressed.connect(_select.bind(index))

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 16
	box.offset_right = -16
	box.offset_top = 12
	box.offset_bottom = -12
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(box)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	top.add_child(_tile_label("NIVEL %d" % (index + 1), 17, UIStyle.GOLD if unlocked else UIStyle.MUTED))
	top.add_child(UIStyle.spacer(true, false))
	if stage.is_boss:
		top.add_child(UIStyle.icon("crown", UIStyle.VOID.lightened(0.3), 18))
		top.add_child(_tile_label("JEFE", 17, UIStyle.VOID.lightened(0.3)))
	elif done:
		top.add_child(UIStyle.icon("check", UIStyle.SUCCESS, 18))

	if unlocked:
		var name_label := _tile_label(stage.display_name, 17, UIStyle.TEXT)
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.custom_minimum_size.x = 10
		box.add_child(name_label)
		box.add_child(_tile_label("vs %s" % rival.display_name, 15, aura.lightened(0.3)))
		box.add_child(UIStyle.spacer(false, true))
		# Abajo: dificultad y estado a la izquierda, emblema del rival a la derecha
		var bottom := HBoxContainer.new()
		box.add_child(bottom)
		var state := VBoxContainer.new()
		state.size_flags_vertical = Control.SIZE_SHRINK_END
		state.add_theme_constant_override("separation", 0)
		bottom.add_child(state)
		state.add_child(UIStyle.stars(stage.stars, 15))
		var tag := "SUPERADO" if done else ("%d DINÁMICAS" % stage.dynamics().size() if stage.has_dynamics() else "DISPONIBLE")
		state.add_child(_tile_label(tag, 13, UIStyle.SUCCESS if done else (UIStyle.ERROR.lightened(0.25) if stage.has_dynamics() else UIStyle.CYAN)))
		bottom.add_child(UIStyle.spacer(true, false))
		bottom.add_child(UIStyle.emblem(rival.display_name.left(1), aura, 40.0))
	else:
		box.add_child(UIStyle.spacer(false, true))
		var lock_icon := UIStyle.icon("lock", Color(UIStyle.MUTED, 0.55), 30)
		lock_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(lock_icon)
		var hint := _tile_label("Supera el nivel %d" % index, 14, Color(UIStyle.MUTED, 0.8))
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(hint)
		box.add_child(UIStyle.spacer(false, true))
	_ignore_all(box)
	return tile


func _ignore_all(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in control.get_children():
		if child is Control:
			_ignore_all(child)


func _tile_label(text: String, size: int, color: Color) -> Label:
	var label := UIStyle.label(text, size, color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _stars(count: int) -> String:
	return "★".repeat(count) + "☆".repeat(5 - count)


func _select(index: int) -> void:
	_selected = index
	var first := _chapter * GameSession.CHAPTER_SIZE
	for i in _tiles.size():
		_tiles[i].set_pressed_no_signal(first + i == index)
	var stage := GameSession.load_stage(index)
	show_fighter(_rival_of(stage))
	_fill_details(stage, index)


func _fill_details(stage: StageData, index: int) -> void:
	for child in _details.get_children():
		child.queue_free()
	var rival := _rival_of(stage)
	_fill_rival_plate(stage)

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 16)
	_details.add_child(heading)
	heading.add_child(UIStyle.label("NIVEL %d · %s" % [index + 1, stage.display_name.to_upper()], 30, UIStyle.GOLD))
	heading.add_child(UIStyle.spacer(true, false))
	var star_row := UIStyle.stars(stage.stars, 26)
	star_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(star_row)
	_details.add_child(wrapped(UIStyle.label(stage.description, 19, UIStyle.TEXT)))

	# Dinámicas especiales del nivel (jefe con fases, coraza, peligros...)
	var dynamics := stage.dynamics()
	if not dynamics.is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 6)
		_details.add_child(flow)
		for text in dynamics:
			flow.add_child(_dynamic_tag(text))

	# Lo esencial en tres fichas: contra quién, dónde y qué ganas
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 12)
	_details.add_child(chips)
	chips.add_child(_info_chip("user", "RIVAL", rival.display_name, rival.aura_color.lightened(0.3)))
	chips.add_child(_info_chip("planet", "MUNDO", stage.world.display_name, UIStyle.CYAN))
	chips.add_child(_info_chip("star", "RECOMPENSA", "+%d XP" % stage.xp_reward, UIStyle.GOLD))

	# Dificultad: barras comparadas con un rival normal (marca a la mitad = 100 %)
	var bars := GridContainer.new()
	bars.columns = 3
	bars.add_theme_constant_override("h_separation", 16)
	bars.add_theme_constant_override("v_separation", 12)
	_details.add_child(bars)
	_difficulty_row(bars, "Vida del rival", stage.health_mult, "%d  (%d%%)" % [roundi(rival.max_health * stage.health_mult), roundi(stage.health_mult * 100)])
	_difficulty_row(bars, "Daño del rival", stage.damage_mult, "%d%%" % roundi(stage.damage_mult * 100))

	_details.add_child(UIStyle.spacer(false, true))
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 22)
	_details.add_child(bottom)
	var fighter := GameSession.get_player_data()
	var you := VBoxContainer.new()
	you.add_theme_constant_override("separation", 0)
	you.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	you.custom_minimum_size.x = 210
	bottom.add_child(you)
	you.add_child(UIStyle.label("TU LUCHADOR", 14, UIStyle.MUTED))
	you.add_child(UIStyle.label(fighter.display_name.to_upper(), 26, fighter.aura_color.lightened(0.3)))
	you.add_child(UIStyle.label("Cámbialo en el perfil", 14, UIStyle.MUTED))
	var fight := UIStyle.button("¡PELEAR!", UIStyle.GOLD, true, "swords")
	fight.custom_minimum_size.y = 64
	fight.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fight.pressed.connect(func() -> void:
		GameSession.start_stage(index)
		go(BATTLE_SCENE))
	bottom.add_child(fight)
	fight.grab_focus.call_deferred()


## Etiqueta de una dinámica del nivel.
func _dynamic_tag(text: String) -> PanelContainer:
	var tag := PanelContainer.new()
	var color := UIStyle.ERROR.lightened(0.15)
	var style := UIStyle.shard(Color(color.darkened(0.8), 0.7), Color(color, 0.6), 1, 8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	tag.add_theme_stylebox_override("panel", style)
	tag.add_child(UIStyle.label(text.to_upper(), 14, color.lightened(0.3)))
	return tag


## Ficha pequeña con icono, rótulo y valor.
func _info_chip(icon_name: String, caption: String, value: String, color: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := UIStyle.shard(Color(color.darkened(0.85), 0.55), Color(color, 0.3), 1, 10)
	style.border_width_bottom = 3
	style.border_color = Color(color, 0.6)
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	chip.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	chip.add_child(row)
	var icon := UIStyle.icon(icon_name, color, 26)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", -2)
	row.add_child(text)
	text.add_child(UIStyle.label(caption, 13, UIStyle.MUTED))
	text.add_child(UIStyle.label(value, 22, color))
	return chip


## Fila de dificultad: rótulo, barra (verde = fácil, dorado = normal, rojo = duro) y valor.
func _difficulty_row(grid: GridContainer, caption: String, mult: float, value: String) -> void:
	grid.add_child(UIStyle.label(caption, 17, UIStyle.MUTED))
	var color := UIStyle.SUCCESS if mult < 1.0 else (UIStyle.GOLD if mult < 1.3 else UIStyle.ERROR)
	var bar := SlantBar.new()
	bar.custom_minimum_size = Vector2(420, 18)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.slant = 6.0
	bar.segments = 4
	bar.fill_color = color
	bar.trail_color = Color(0, 0, 0, 0)
	bar.value = clampf(mult / 2.0, 0.0, 1.0)
	bar.trail = bar.value
	grid.add_child(bar)
	grid.add_child(UIStyle.label(value, 19, color.lightened(0.2)))


## Placa con el nombre del rival, bajo su figura 3D.
func _fill_rival_plate(stage: StageData) -> void:
	for child in _rival_plate.get_children():
		child.queue_free()
	var rival := _rival_of(stage)
	var style := UIStyle.shard(Color(UIStyle.PANEL_BG, 0.8), Color(rival.aura_color, 0.5), 1, 16)
	style.border_width_bottom = 4
	style.border_color = Color(rival.aura_color, 0.85)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 10
	style.content_margin_bottom = 12
	style.shadow_color = Color(rival.aura_color, 0.25)
	style.shadow_size = 16
	_rival_plate.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_rival_plate.add_child(box)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 8)
	box.add_child(top)
	if stage.is_boss:
		top.add_child(UIStyle.icon("crown", UIStyle.VOID.lightened(0.3), 18))
		top.add_child(UIStyle.label("JEFE · RIVAL DEL NIVEL", 15, UIStyle.VOID.lightened(0.3)))
	else:
		top.add_child(UIStyle.label("RIVAL DEL NIVEL", 15, UIStyle.MUTED))
	var name_label := UIStyle.label(rival.display_name.to_upper(), 46, rival.aura_color.lightened(0.35))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_label)
	var title := UIStyle.label(rival.title, 19, UIStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_ignore_all(_rival_plate)