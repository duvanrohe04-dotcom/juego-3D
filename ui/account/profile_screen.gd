extends MenuScreen
## Perfil del jugador, en tres columnas:
## izquierda = tarjeta de guerrero y estadísticas; centro = luchador favorito;
## derecha = jugar (Modo Niveles / pelea libre) y últimas peleas.
## Los botones de la cuenta van arriba a la derecha, en la barra del logo.

const SIDE_WIDTH := 540.0
const HISTORY_ROWS := 5


func _init() -> void:
	model_screen_x = 0.0
	show_player_chip = false  # la tarjeta de guerrero ya muestra nombre, nivel y XP


func _build_screen() -> void:
	var account := PlayerProfiles.current
	var accent := PlayerProfiles.emblem_color()

	bar_right.add_child(_account_buttons(accent))

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 32)
	body.add_child(columns)

	# --- Izquierda ---
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 20)
	left.custom_minimum_size.x = SIDE_WIDTH
	columns.add_child(left)
	left.add_child(_warrior_card(account, accent))
	left.add_child(_stats_card(account, accent))

	# --- Centro: el luchador se ve en 3D; abajo, el selector ---
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(middle)
	middle.add_child(UIStyle.spacer(false, true))
	middle.add_child(_fighter_picker(account))

	# --- Derecha ---
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 20)
	right.custom_minimum_size.x = SIDE_WIDTH
	columns.add_child(right)
	right.add_child(_play_card(accent))
	right.add_child(_history_card(account, accent))


# --- Tarjetas ---------------------------------------------------------------------

func _warrior_card(account: Dictionary, accent: Color) -> Control:
	var parts := card("TARJETA DE GUERRERO", accent)
	var column: VBoxContainer = parts[1]
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 22)
	column.add_child(header)
	var emblem := UIStyle.emblem(PlayerProfiles.emblem_symbol(), accent, 112.0)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(emblem)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(info)
	info.add_child(UIStyle.label(String(account["username"]).to_upper(), 40, accent.lightened(0.3)))
	var level := PlayerProfiles.level()
	var rank: Array = PlayerProfiles.rank_for_level(level)
	var rank_row := HBoxContainer.new()
	rank_row.add_theme_constant_override("separation", 8)
	rank_row.add_child(UIStyle.icon("crown", rank[2], 22))
	rank_row.add_child(UIStyle.label("NIVEL %d · %s" % [level, String(rank[1]).to_upper()], 21, rank[2]))
	info.add_child(rank_row)
	var progress := PlayerProfiles.level_progress(int(account["xp"]))
	info.add_child(UIStyle.bar(progress.x, progress.y, UIStyle.GOLD, Vector2(0, 16)))
	info.add_child(UIStyle.label("%d / %d XP para el nivel %d" % [progress.x, progress.y, level + 1], 16, UIStyle.MUTED))

	var motto := String(account["motto"])
	column.add_child(wrapped(UIStyle.label("«%s»" % motto if not motto.is_empty() else "Sin lema todavía: añádelo en Editar perfil.", 19, UIStyle.TEXT if not motto.is_empty() else UIStyle.MUTED)))
	column.add_child(UIStyle.label("Guerrero desde el %s" % UIStyle.format_date(int(account["created"])), 16, UIStyle.MUTED))
	return parts[0]


func _stats_card(account: Dictionary, accent: Color) -> Control:
	var parts := card("ESTADÍSTICAS", accent)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	parts[1].add_child(grid)
	var wins := int(account["wins"])
	var losses := int(account["losses"])
	grid.add_child(_stat_tile(str(wins), "VICTORIAS", UIStyle.SUCCESS, "trophy"))
	grid.add_child(_stat_tile(str(losses), "DERROTAS", UIStyle.ERROR, "skull"))
	grid.add_child(_stat_tile("%d%%" % roundi(PlayerProfiles.win_rate()), "EFECTIVIDAD", accent, "bolt"))
	grid.add_child(_stat_tile(str(wins + losses), "PELEAS", UIStyle.TEXT, "swords"))
	grid.add_child(_stat_tile(str(int(account["best_combo"])), "MEJOR COMBO", UIStyle.GOLD, "spark"))
	grid.add_child(_stat_tile("%d/%d" % [PlayerProfiles.stages_cleared(), GameSession.STAGES.size()], "NIVELES", UIStyle.CYAN, "map"))
	return parts[0]


func _stat_tile(value: String, caption: String, color: Color, icon_name: String) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := UIStyle.shard(Color(color.darkened(0.85), 0.6), Color(color, 0.35), 1, 10)
	style.border_width_bottom = 3
	style.border_color = Color(color, 0.6)
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	tile.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	tile.add_child(box)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 8)
	box.add_child(top)
	top.add_child(UIStyle.icon(icon_name, Color(color, 0.85), 24))
	var number := UIStyle.label(value, 34, color)
	top.add_child(number)
	var text := UIStyle.label(caption, 14, UIStyle.MUTED)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(text)
	return tile


func _fighter_picker(account: Dictionary) -> Control:
	var index := int(account["favorite"])
	var character := load(GameSession.ROSTER[index]) as CharacterData
	var parts := card("", character.aura_color)
	parts[0].size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parts[0].custom_minimum_size.x = 560
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parts[1].add_child(row)

	var previous := UIStyle.button("", character.aura_color, false, "back")
	previous.custom_minimum_size = Vector2(60, 60)
	previous.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	previous.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(previous)

	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(middle)
	var caption := UIStyle.label("TU LUCHADOR · %d DE %d" % [index + 1, GameSession.ROSTER.size()], 15, UIStyle.MUTED)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(caption)
	var name_label := UIStyle.label(character.display_name.to_upper(), 34, character.aura_color.lightened(0.3))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(name_label)
	var title := UIStyle.label(character.title, 18, UIStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(title)
	var record: Dictionary = account["fighters"].get(character.display_name, {"wins": 0, "losses": 0})
	var record_label := UIStyle.label("Tu luchador en todos los modos  ·  %d V · %d D" % [int(record["wins"]), int(record["losses"])], 15, UIStyle.MUTED)
	record_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(record_label)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	middle.add_child(gap)
	var bars := _fighter_stat_bars(character)
	bars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	middle.add_child(bars)

	var next := UIStyle.button("", character.aura_color, false, "next")
	next.custom_minimum_size = Vector2(60, 60)
	next.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(next)

	var choose := func(step: int) -> void:
		var count := GameSession.ROSTER.size()
		PlayerProfiles.update_profile({"favorite": (index + step + count) % count})
		Transition.reload()
	previous.pressed.connect(choose.bind(-1))
	next.pressed.connect(choose.bind(1))
	return parts[0]


## Barras comparativas del luchador (Vida / Velocidad / Poder), normalizadas sobre el roster.
func _fighter_stat_bars(character: CharacterData) -> Control:
	var max_hp := 1.0
	var max_spd := 1.0
	var max_pow := 1.0
	for path in GameSession.ROSTER:
		var c := load(path) as CharacterData
		max_hp = maxf(max_hp, c.max_health)
		max_spd = maxf(max_spd, c.ground_speed + c.fly_speed + c.dash_speed)
		max_pow = maxf(max_pow, c.melee_damage + c.heavy_damage)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	var rows := [
		["VIDA", character.max_health, max_hp, UIStyle.SUCCESS],
		["VELOCIDAD", character.ground_speed + character.fly_speed + character.dash_speed, max_spd, UIStyle.CYAN],
		["PODER", character.melee_damage + character.heavy_damage, max_pow, UIStyle.GOLD],
	]
	for r in rows:
		var caption := UIStyle.label(r[0], 14, UIStyle.MUTED)
		caption.custom_minimum_size.x = 92
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(caption)
		var bar := UIStyle.bar(r[1], r[2], r[3], Vector2(240, 12))
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(bar)
	return grid


func _play_card(accent: Color) -> Control:
	var parts := card("JUGAR", accent)
	var column: VBoxContainer = parts[1]
	var cleared := PlayerProfiles.stages_cleared()
	var total := GameSession.STAGES.size()

	var stages := UIStyle.button("MODO NIVELES", UIStyle.GOLD, true, "map")
	stages.custom_minimum_size.y = 72
	stages.pressed.connect(func() -> void: go(STAGE_SELECT_SCENE))
	column.add_child(stages)
	column.add_child(wrapped(UIStyle.label("%d niveles con rivales cada vez más fuertes. Gana para abrir el siguiente." % total, 17, UIStyle.TEXT)))
	var progress_text := "¡Completado! %d de %d niveles superados" % [cleared, total] if cleared >= total \
		else "Siguiente: nivel %d de %d · %s" % [cleared + 1, total, GameSession.load_stage(cleared).display_name]
	column.add_child(UIStyle.label(progress_text, 17, UIStyle.MUTED))
	column.add_child(UIStyle.bar(cleared, total, UIStyle.GOLD, Vector2(0, 10)))

	column.add_child(UIStyle.fade_line(Color(1, 1, 1, 0.25), 1))
	var free := UIStyle.button("PELEA LIBRE", accent, false, "swords")
	free.custom_minimum_size.y = 54
	free.pressed.connect(func() -> void:
		GameSession.start_free_fight()
		go(BATTLE_SCENE))
	column.add_child(free)
	column.add_child(wrapped(UIStyle.label("Entrena sin presión: al acabar puedes cambiar de mundo." if Platform.is_touch() else "Entrena sin presión: cambia de mundo (Tab) o de luchador (1 a 5).", 17, UIStyle.MUTED)))
	stages.grab_focus.call_deferred()
	return parts[0]


func _history_card(account: Dictionary, accent: Color) -> Control:
	var parts := card("ÚLTIMAS PELEAS", accent)
	var column: VBoxContainer = parts[1]
	column.add_theme_constant_override("separation", 8)
	var history: Array = account["history"]
	if history.is_empty():
		var empty := HBoxContainer.new()
		empty.add_theme_constant_override("separation", 10)
		empty.add_child(UIStyle.icon("clock", UIStyle.MUTED, 22))
		empty.add_child(UIStyle.label("Aún no has peleado. ¡Ve a la arena!", 18, UIStyle.MUTED))
		column.add_child(empty)
	for i in mini(history.size(), HISTORY_ROWS):
		column.add_child(_history_row(history[i]))
	return parts[0]


func _history_row(match_data: Dictionary) -> Control:
	var won: bool = match_data["won"]
	var tone := UIStyle.SUCCESS if won else UIStyle.ERROR
	var holder := PanelContainer.new()
	var style := UIStyle.shard(Color(tone.darkened(0.85), 0.45), Color(tone, 0.0), 0, 6)
	style.border_width_left = 4
	style.border_color = Color(tone, 0.8)
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	style.content_margin_left = 12
	holder.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	holder.add_child(row)
	row.add_child(UIStyle.icon("check" if won else "cross", tone, 18))
	var result := UIStyle.label("VICTORIA" if won else "DERROTA", 17, tone)
	result.custom_minimum_size.x = 96
	row.add_child(result)
	var stage_number := int(match_data.get("stage", 0))
	var where := "Nivel %d" % stage_number if stage_number > 0 else "Libre"
	var detail := UIStyle.label("%s vs %s · %s" % [match_data["fighter"], match_data["rival"], where], 17, UIStyle.TEXT)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.clip_text = true
	row.add_child(detail)
	row.add_child(UIStyle.label("+%d XP" % int(match_data["xp"]), 17, UIStyle.GOLD))
	return holder


## Cuenta, arriba a la derecha: controles táctiles, editar perfil y cerrar sesión.
func _account_buttons(accent: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var controls := UIStyle.button("Controles", UIStyle.CYAN, false, "fist")
	controls.custom_minimum_size.x = 200
	controls.pressed.connect(func() -> void: go(CONTROLS_SCENE))
	row.add_child(controls)
	var edit := UIStyle.button("Editar perfil", accent, false, "edit")
	edit.custom_minimum_size.x = 220
	edit.pressed.connect(func() -> void: go(SETTINGS_SCENE))
	row.add_child(edit)
	var sign_out := UIStyle.button("Cerrar sesión", UIStyle.MUTED, false, "exit")
	sign_out.custom_minimum_size.x = 220
	sign_out.pressed.connect(func() -> void:
		PlayerProfiles.sign_out()
		go(LOGIN_SCENE))
	row.add_child(sign_out)
	return row
