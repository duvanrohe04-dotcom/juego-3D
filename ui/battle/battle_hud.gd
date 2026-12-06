class_name BattleHUD
extends CanvasLayer
## Interfaz de combate con la identidad del juego (UIStyle):
## - arriba, la placa de cada luchador (cresta, nombre, vida inclinada con daño
##   rezagado y ki por tramos que brilla al llenarse) y la placa del lugar;
## - en medio, contador de combo, cartel de anuncios con franja de luz,
##   números de daño que saltan del golpe y consejos según la situación;
## - al recibir daño, un destello rojo en los bordes; al KO, destello blanco;
## - al terminar, el panel de resultado con la XP ganada y la subida de nivel;
## - abajo, la guía de controles por grupos con teclas dibujadas (se pliega sola);
## - con Esc, el menú de pausa (continuar, reiniciar, salir y los controles).


const HEALTH_SIZE := Vector2(560, 30)
const KI_SIZE := Vector2(380, 13)
const HEALTH_OK := Color(0.32, 0.95, 0.55)
const HEALTH_MID := Color(1.0, 0.8, 0.25)
const HEALTH_LOW := Color(1.0, 0.32, 0.28)
const TRAIL_COLOR := Color(1.0, 0.95, 0.8)
## El daño recibido se queda marcado un momento antes de bajar.
const TRAIL_DELAY := 0.45
const TRAIL_SPEED := 0.45  # fracción por segundo
const COMBO_TIME := 1.3
## Segundos de pelea tras los que la guía de controles se pliega a una línea.
const HELP_AUTO_HIDE := 12.0
const TIPS := [
	"Bloquea con F los golpes fuertes y responde con un combo.",
	"Pulsa Shift justo cuando te ataquen para esquivar.",
	"Con 50 de ki pulsa T: te transformas y ganas fuerza y velocidad mientras dure el ki.",
	"Mantén Q para recargar ki cuando estés lejos del rival.",
	"Si dos rayos chocan, pulsa E muy rápido para ganar el choque.",
	"Mantén el clic izquierdo para cargar un golpe fuerte.",
]
## Los mismos consejos con los botones táctiles.
const TOUCH_TIPS := [
	"Mantén BLOQ. ante los golpes fuertes y responde con un combo.",
	"Toca ESQUIVA justo cuando te ataquen para esquivar.",
	"Con 50 de ki toca TRANSF.: ganas fuerza y velocidad mientras dure el ki.",
	"Mantén CARGAR para recargar ki cuando estés lejos del rival.",
	"Si dos rayos chocan, toca RAYO muy rápido para ganar el choque.",
	"Mantén GOLPE para lanzar un golpe fuerte.",
	"El joystick aparece donde apoyes el pulgar izquierdo.",
]

var _fighters: Array[Fighter] = []
var _widgets := {}  # Fighter -> {health, ki, tag, trail_wait, shown}
var _root: Control
var _announcer: Label
var _banner: Control
var _combo_box: VBoxContainer
var _combo_number: Label
var _combo_timer_bar: SlantBar
var _help_full: PanelContainer
var _help_chip: PanelContainer
var _help_auto_done := false
var _fight_time := 0.0
var _pause: Control
var _pause_continue: Button
var _ko_seen := false
var _prompt: Label
var _prompt_panel: PanelContainer
var _hint: Label
var _hint_row: HBoxContainer
var _numbers: Control
var _hurt: TextureRect
var _flash: ColorRect
var _announce_tween: Tween
var _combo_tween: Tween
var _combo := 0
var _combo_timer := 0.0
var _xp_start := -1


func setup(player: Fighter, rival: Fighter, world: WorldData) -> void:
	_fighters = [player, rival]
	process_mode = Node.PROCESS_MODE_ALWAYS  # el menú de pausa funciona con el juego en pausa
	if PlayerProfiles.is_signed_in():
		_xp_start = int(PlayerProfiles.current["xp"])

	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UIStyle.theme()
	add_child(_root)

	# Capas de pantalla completa (detrás de todo): daño recibido y destello.
	_hurt = _full_rect_texture(_vignette_texture(Color(1.0, 0.1, 0.15)))
	_hurt.modulate.a = 0.0
	_root.add_child(_hurt)
	_numbers = Control.new()
	_numbers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_numbers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_numbers)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Fuera de la muesca / cámara del teléfono (zona segura).
	var safe := Platform.safe_margins(get_viewport())
	var sides := {"left": safe.x, "top": safe.y, "right": safe.z, "bottom": safe.w}
	for side in sides:
		margin.add_theme_constant_override("margin_" + side, 26 + int(sides[side]))
	_root.add_child(margin)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)

	# Arriba: jugador · lugar · rival
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top)
	top.add_child(_fighter_plate(player, false))
	top.add_child(_ignore(UIStyle.spacer(true, false)))
	top.add_child(_place_badge(world))
	top.add_child(_ignore(UIStyle.spacer(true, false)))
	top.add_child(_fighter_plate(rival, true))

	column.add_child(_ignore(UIStyle.spacer(false, true)))

	# Abajo: guía de controles por grupos; tras unos segundos de pelea se pliega a una línea
	var help_holder := VBoxContainer.new()
	help_holder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_help_full = _glass_panel(Color(1, 1, 1, 0.2))
	_help_full.add_child(_controls_guide(true))
	help_holder.add_child(_help_full)
	_help_chip = _glass_panel(Color(1, 1, 1, 0.2))
	var chip_row := HBoxContainer.new()
	chip_row.add_theme_constant_override("separation", 20)
	chip_row.add_child(UIStyle.key_hint("H", "ver controles"))
	chip_row.add_child(UIStyle.key_hint("Esc", "pausa"))
	_help_chip.add_child(chip_row)
	_help_chip.visible = false
	help_holder.add_child(_help_chip)
	column.add_child(_ignore(help_holder))

	# Combo: a la izquierda, a media altura
	_combo_box = VBoxContainer.new()
	_combo_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_combo_box.position = Vector2(70, -90)
	_combo_box.add_theme_constant_override("separation", -8)
	_combo_box.modulate.a = 0.0
	_combo_number = UIStyle.label("0", 110, UIStyle.GOLD)
	_combo_box.add_child(_combo_number)
	var combo_caption := UIStyle.label("GOLPES", 30, Color.WHITE)
	combo_caption.add_theme_font_override("font", UIStyle.font("title"))
	_combo_box.add_child(combo_caption)
	_combo_timer_bar = SlantBar.new()
	_combo_timer_bar.custom_minimum_size = Vector2(170, 7)
	_combo_timer_bar.fill_color = UIStyle.GOLD
	_combo_timer_bar.slant = 4.0
	_combo_box.add_child(_combo_timer_bar)
	_root.add_child(_ignore(_combo_box))

	# Cartel de anuncios: franja de luz detrás del texto
	_banner = _make_banner()
	_root.add_child(_banner)
	_announcer = UIStyle.label("", 88, Color.WHITE)
	_announcer.add_theme_font_override("font", UIStyle.font("title"))
	_announcer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_announcer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announcer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_announcer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_announcer.modulate.a = 0.0
	_root.add_child(_ignore(_announcer))

	# Mensaje persistente (fin de la pelea) sobre una placa
	_prompt_panel = _glass_panel(Color(UIStyle.GOLD, 0.6))
	_prompt_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_panel.position.y -= 150
	_prompt_panel.visible = false
	_prompt = UIStyle.label("", 26, Color.WHITE)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt)
	_root.add_child(_ignore(_prompt_panel))

	# Consejo según la situación (ki lleno, sin ki, choque de rayos...)
	_hint_row = HBoxContainer.new()
	_hint_row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hint_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_hint_row.position.y += 200
	_hint_row.add_theme_constant_override("separation", 10)
	_hint_row.add_child(UIStyle.icon("bolt", UIStyle.GOLD, 26))
	_hint = UIStyle.label("", 25, Color(1, 0.95, 0.65))
	_hint_row.add_child(_hint)
	_root.add_child(_ignore(_hint_row))

	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash)

	_build_pause_menu()

	GameEvents.announce.connect(_on_announce)
	GameEvents.pause_requested.connect(_set_paused.bind(true))
	GameEvents.prompt.connect(_on_prompt)
	GameEvents.fighter_damaged.connect(_on_fighter_damaged)
	GameEvents.fighter_ko.connect(_on_fighter_ko)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	for fighter in _fighters:
		var w: Dictionary = _widgets[fighter]
		var health_bar: SlantBar = w["health"]
		var ki_bar: SlantBar = w["ki"]
		var health_pct := fighter.health / fighter.data.max_health
		var shown := lerpf(float(w["shown"]), health_pct, minf(1.0, delta * 14.0))
		w["shown"] = shown
		health_bar.value = shown
		# La franja clara marca el último daño y baja despacio
		if health_bar.trail < health_pct:
			health_bar.trail = health_pct
		elif health_bar.trail > health_pct:
			w["trail_wait"] = float(w["trail_wait"]) - delta
			if float(w["trail_wait"]) <= 0.0:
				health_bar.trail = maxf(health_pct, health_bar.trail - TRAIL_SPEED * delta)
		if health_pct > 0.5:
			health_bar.fill_color = HEALTH_OK
		elif health_pct > 0.25:
			health_bar.fill_color = HEALTH_MID
		else:
			health_bar.fill_color = HEALTH_LOW.lerp(Color.WHITE, 0.2 * (sin(Time.get_ticks_msec() * 0.012) + 1.0))
		var ki_pct := fighter.ki / fighter.data.max_ki
		ki_bar.value = lerpf(ki_bar.value, ki_pct, minf(1.0, delta * 12.0))
		ki_bar.glow = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008) if ki_pct >= 0.999 else 0.0
		var tag: Label = w["tag"]
		tag.text = "» " + fighter.data.transform_name if fighter.transformed else ""

	if Platform.touch_active:
		# En táctil los botones ya dicen qué hacen y la ayuda les estorba
		_help_full.visible = false
		_help_chip.visible = false
	elif not _help_auto_done and _fighters[0].controls_enabled:
		_fight_time += delta
		if _fight_time > HELP_AUTO_HIDE:
			_help_auto_done = true
			if _help_full.visible:
				_set_help(false)
	_hint.text = _hint_for(_fighters[0])
	_hint_row.visible = not _hint.text.is_empty() and not _ko_seen

	_combo_timer -= delta
	_combo_timer_bar.value = clampf(_combo_timer / COMBO_TIME, 0.0, 1.0)
	if _combo_timer <= 0.0 and _combo > 0:
		_combo = 0
		var fade := create_tween()
		fade.tween_property(_combo_box, "modulate:a", 0.0, 0.25)


func _hint_for(player: Fighter) -> String:
	if not player.controls_enabled or player.state == Fighter.State.KO:
		return ""
	var touch := Platform.touch_active
	if player.is_beam_clashing():
		return "¡Toca RAYO muy rápido!" if touch else "¡Pulsa E o clic izquierdo muy rápido!"
	if player.state == Fighter.State.BEAM_CHARGE:
		return "Suelta RAYO para disparar" if touch else "Suelta E para disparar"
	if not player.transformed and player.ki >= Fighter.TRANSFORM_KI_COST:
		return "¡Ki listo! Toca TRANSF. para transformarte" if touch else "¡Ki listo! Pulsa T para transformarte"
	if player.ki < Fighter.BLAST_KI_COST * 2.0:
		return "Sin ki: mantén CARGAR" if touch else "Sin ki: mantén Q para cargar"
	return ""


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if get_tree().paused:
		if key.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_set_paused(false)
		return
	if key.physical_keycode == KEY_H and not Platform.touch_active and not _ko_seen:
		_help_auto_done = true
		_set_help(not _help_full.visible)


func _set_help(full: bool) -> void:
	_help_full.visible = full
	_help_chip.visible = not full
	var shown: Control = _help_full if full else _help_chip
	shown.modulate.a = 0.0
	create_tween().tween_property(shown, "modulate:a", 1.0, 0.25)


# --- Pausa ------------------------------------------------------------------------------

func _set_paused(on: bool) -> void:
	if on == get_tree().paused or (on and _ko_seen):
		return
	get_tree().paused = on
	_pause.visible = on
	if on:
		_pause.modulate.a = 0.0
		var tween := create_tween().set_ignore_time_scale(true)
		tween.tween_property(_pause, "modulate:a", 1.0, 0.18)
		_pause_continue.grab_focus.call_deferred()


func _restart() -> void:
	_unpause_for_exit()
	Transition.reload()


func _next_world() -> void:
	GameSession.next_world()
	_restart()


func _next_stage() -> void:
	GameSession.start_stage(GameSession.stage_index + 1)
	_restart()


func _leave() -> void:
	_unpause_for_exit()
	Transition.go(BattleManager.STAGE_SELECT_SCENE if GameSession.is_stage_mode() else BattleManager.PROFILE_SCENE)


## La escena nueva no debe empezar en pausa ni a cámara lenta.
func _unpause_for_exit() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0


# --- Eventos ------------------------------------------------------------------------

func _on_announce(text: String, color: Color) -> void:
	_announcer.text = text
	_announcer.add_theme_color_override("font_color", color)
	_announcer.add_theme_color_override("font_shadow_color", Color(color.darkened(0.4), 0.7))
	if _announce_tween:
		_announce_tween.kill()
	_announcer.pivot_offset = _announcer.size * 0.5
	_banner.pivot_offset = _banner.size * 0.5
	_banner.modulate = Color(color.lightened(0.2), 0.0)
	_announce_tween = create_tween().set_ignore_time_scale(true)
	_announce_tween.set_parallel(true)
	_announce_tween.tween_property(_announcer, "modulate:a", 1.0, 0.12).from(0.0)
	_announce_tween.tween_property(_announcer, "scale", Vector2.ONE, 0.22).from(Vector2(1.35, 0.7)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_announce_tween.tween_property(_announcer, "position:x", 0.0, 0.25).from(90.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_announce_tween.tween_property(_banner, "modulate:a", 1.0, 0.15)
	_announce_tween.tween_property(_banner, "scale", Vector2.ONE, 0.25).from(Vector2(1.0, 0.0)).set_trans(Tween.TRANS_BACK)
	_announce_tween.chain().tween_interval(0.95)
	_announce_tween.chain().set_parallel(true)
	_announce_tween.tween_property(_announcer, "modulate:a", 0.0, 0.3)
	_announce_tween.tween_property(_announcer, "position:x", -70.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_announce_tween.tween_property(_banner, "modulate:a", 0.0, 0.3)


func _on_prompt(text: String, color: Color) -> void:
	if _ko_seen:
		return  # tras el KO, el panel de resultado ya muestra qué sigue
	_prompt.text = text
	_prompt.add_theme_color_override("font_color", color)
	_prompt_panel.visible = not text.is_empty()
	_prompt_panel.modulate.a = 0.0
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_property(_prompt_panel, "modulate:a", 1.0, 0.3)


func _on_fighter_damaged(target: Node, amount: float, attacker: Node) -> void:
	var fighter := target as Fighter
	if _widgets.has(target):
		_widgets[target]["trail_wait"] = TRAIL_DELAY
	if fighter != null:
		var blocked := fighter.state == Fighter.State.BLOCK
		_damage_number(fighter, amount, blocked, attacker as Fighter)
		if fighter == _fighters[0] and not blocked:
			_hurt.modulate.a = clampf(0.25 + amount / 120.0, 0.3, 0.75)
			var tween := create_tween().set_ignore_time_scale(true)
			tween.tween_property(_hurt, "modulate:a", 0.0, 0.45)
	if attacker != _fighters[0] or target != _fighters[1]:
		return
	_combo += 1
	_combo_timer = COMBO_TIME
	if _combo >= 2:
		_combo_number.text = str(_combo)
		_combo_box.modulate.a = 1.0
		_combo_box.pivot_offset = Vector2(0, _combo_box.size.y * 0.5)
		if _combo_tween:
			_combo_tween.kill()
		_combo_tween = create_tween().set_ignore_time_scale(true)
		_combo_tween.tween_property(_combo_box, "scale", Vector2.ONE, 0.18).from(Vector2.ONE * 1.4).set_trans(Tween.TRANS_BACK)
		var hot := UIStyle.GOLD.lerp(Color(1.0, 0.4, 0.25), clampf((_combo - 2) / 10.0, 0.0, 1.0))
		_combo_number.add_theme_color_override("font_color", hot)


func _on_fighter_ko(fighter: Node) -> void:
	_ko_seen = true
	_set_paused(false)
	_prompt_panel.visible = false
	_hint_row.visible = false  # «¡Ki listo!» ya no tiene sentido con la pelea acabada
	# La pelea terminó: la guía (y su «Esc pausa») ya no aplica
	_help_auto_done = true
	_help_full.visible = false
	_help_chip.visible = false
	_flash.color = Color(1, 1, 1, 0.75)
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_property(_flash, "color:a", 0.0, 0.6)
	var player_won := fighter != _fighters[0]
	await get_tree().create_timer(1.7, true, false, true).timeout
	if is_inside_tree():
		_show_results(player_won)


## Número de daño que salta desde el pecho del luchador golpeado.
func _damage_number(target: Fighter, amount: float, blocked: bool, attacker: Fighter) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or amount < 0.5:
		return
	var world_pos := target.get_chest_position() + Vector3(randf_range(-0.4, 0.4), 0.5, 0)
	if camera.is_position_behind(world_pos):
		return
	var screen := camera.unproject_position(world_pos)
	var big := amount >= 60.0
	var text := "BLOQUEO" if blocked else str(roundi(amount))
	var color := UIStyle.CYAN if blocked else (UIStyle.GOLD if big else Color.WHITE)
	if not blocked and attacker != null and target == _fighters[0]:
		color = Color(1.0, 0.45, 0.4)
	var size := 26 if blocked else clampi(30 + int(amount / 4.0), 30, 64)
	var label := UIStyle.label(text, size, color)
	label.add_theme_font_override("font", UIStyle.font("title"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_numbers.add_child(label)
	label.reset_size()
	label.position = screen - label.size * 0.5
	label.pivot_offset = label.size * 0.5
	var drift := Vector2(randf_range(-40, 40), -70.0 - size)
	var tween := label.create_tween().set_ignore_time_scale(true).set_parallel(true)
	tween.tween_property(label, "scale", Vector2.ONE, 0.18).from(Vector2.ONE * (1.8 if big else 1.4)).set_trans(Tween.TRANS_BACK)
	tween.tween_property(label, "position", label.position + drift, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.5)
	tween.chain().tween_callback(label.queue_free)


# --- Resultado ------------------------------------------------------------------------

func _show_results(player_won: bool) -> void:
	var accent := UIStyle.GOLD if player_won else UIStyle.ERROR
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(accent, 28))
	panel.custom_minimum_size = Vector2(620, 0)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 14)
	column.add_child(title_row)
	title_row.add_child(UIStyle.icon("trophy" if player_won else "skull", accent, 52))
	title_row.add_child(UIStyle.label("VICTORIA" if player_won else "DERROTA", 72, accent))
	var player := _fighters[0]
	var rival := _fighters[1]
	var subtitle := UIStyle.label("%s  vs  %s" % [player.data.display_name.to_upper(), rival.data.display_name.to_upper()], 22, UIStyle.TEXT)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)
	if GameSession.is_stage_mode():
		var status_text := "NIVEL FALLIDO · ¡inténtalo otra vez!"
		var status_color := UIStyle.ERROR
		if player_won:
			status_text = "¡NIVEL %d SUPERADO!" % (GameSession.stage_index + 1) if GameSession.has_next_stage() else "¡MODO NIVELES COMPLETADO!"
			status_color = UIStyle.SUCCESS
		var status := UIStyle.label(status_text, 24, status_color)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(status)
	column.add_child(UIStyle.fade_line(accent, 2, true))

	var gained := 0
	if _xp_start >= 0 and PlayerProfiles.is_signed_in():
		gained = int(PlayerProfiles.current["xp"]) - _xp_start
	if gained > 0:
		var xp_row := HBoxContainer.new()
		xp_row.alignment = BoxContainer.ALIGNMENT_CENTER
		xp_row.add_theme_constant_override("separation", 10)
		column.add_child(xp_row)
		xp_row.add_child(UIStyle.icon("star", UIStyle.GOLD, 30))
		var xp_label := UIStyle.label("+0 XP", 40, UIStyle.GOLD)
		xp_row.add_child(xp_label)
		var level_before := PlayerProfiles.level_for_xp(_xp_start)
		var level_after := PlayerProfiles.level_for_xp(_xp_start + gained)
		var level_label := UIStyle.label("NIVEL %d" % level_before, 20, UIStyle.MUTED)
		level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(level_label)
		var bar := SlantBar.new()
		bar.custom_minimum_size = Vector2(0, 16)
		bar.fill_color = UIStyle.GOLD
		bar.trail_color = Color(1, 1, 1, 0.9)
		var start_progress := PlayerProfiles.level_progress(_xp_start)
		bar.value = float(start_progress.x) / start_progress.y
		bar.trail = bar.value
		column.add_child(bar)
		# La XP sube contando y la barra se llena (si sube de nivel, se reinicia).
		var tween := create_tween().set_ignore_time_scale(true)
		tween.tween_interval(0.35)
		tween.tween_method(func(v: float) -> void:
			var xp := _xp_start + int(v)
			xp_label.text = "+%d XP" % int(v)
			var progress := PlayerProfiles.level_progress(xp)
			bar.value = float(progress.x) / progress.y
			bar.trail = bar.value
			var lvl := PlayerProfiles.level_for_xp(xp)
			level_label.text = "NIVEL %d" % lvl if lvl == level_before else "¡SUBES A NIVEL %d!" % lvl
			level_label.add_theme_color_override("font_color", UIStyle.MUTED if lvl == level_before else UIStyle.GOLD),
			0.0, float(gained), 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if level_after > level_before:
			tween.tween_callback(func() -> void: _reward_burst(level_label))
	# Qué sigue: botones claros (las teclas de siempre también funcionan).
	# En táctil ya hay botones grandes propios, así que no se repiten.
	if not Platform.touch_active:
		var gap := Control.new()
		gap.custom_minimum_size.y = 6
		column.add_child(gap)
		var actions := HBoxContainer.new()
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		actions.add_theme_constant_override("separation", 14)
		column.add_child(actions)
		for action in _result_actions(player_won):
			var button := UIStyle.button(action["text"], action["color"], action["primary"], action["icon"])
			button.custom_minimum_size = Vector2(200, 56)
			button.focus_mode = Control.FOCUS_NONE  # Espacio/Enter no deben pulsarlo sin querer
			button.pressed.connect(action["call"])
			actions.add_child(button)
	_root.add_child(panel)
	panel.reset_size()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	panel.position.y -= 60
	panel.pivot_offset = panel.size * 0.5
	var intro := panel.create_tween().set_ignore_time_scale(true).set_parallel(true)
	intro.tween_property(panel, "modulate:a", 1.0, 0.3).from(0.0)
	intro.tween_property(panel, "scale", Vector2.ONE, 0.4).from(Vector2.ONE * 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if player_won:
		_reward_burst(panel)


## Botones del panel de resultado según el modo y el resultado.
func _result_actions(player_won: bool) -> Array:
	var list := []
	if GameSession.is_stage_mode():
		if player_won and GameSession.has_next_stage():
			list.append({"text": "Siguiente nivel  ·  Enter", "icon": "next", "primary": true, "color": UIStyle.GOLD, "call": _next_stage})
			list.append({"text": "Repetir  ·  R", "icon": "retry", "primary": false, "color": UIStyle.CYAN, "call": _restart})
		elif player_won:
			list.append({"text": "Repetir  ·  R", "icon": "retry", "primary": false, "color": UIStyle.CYAN, "call": _restart})
		else:
			list.append({"text": "Reintentar  ·  R", "icon": "retry", "primary": true, "color": UIStyle.GOLD, "call": _restart})
		list.append({"text": "Niveles  ·  Esc", "icon": "map", "primary": false, "color": UIStyle.MUTED, "call": _leave})
	else:
		list.append({"text": "Revancha  ·  R", "icon": "retry", "primary": true, "color": UIStyle.GOLD, "call": _restart})
		list.append({"text": "Otro mundo  ·  Tab", "icon": "planet", "primary": false, "color": UIStyle.CYAN, "call": _next_world})
		list.append({"text": "Perfil  ·  Esc", "icon": "exit", "primary": false, "color": UIStyle.MUTED, "call": _leave})
	return list


## Lluvia de estrellas doradas desde el centro de un control (recompensas).
func _reward_burst(around: Control) -> void:
	var particles := CPUParticles2D.new()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	particles.material = add
	particles.texture = UIIcons.get_icon("star", 48)
	particles.one_shot = true
	particles.explosiveness = 0.9
	particles.amount = 40
	particles.lifetime = 1.4
	particles.spread = 180.0
	particles.gravity = Vector2(0, 520)
	particles.initial_velocity_min = 260.0
	particles.initial_velocity_max = 620.0
	particles.angular_velocity_min = -360.0
	particles.angular_velocity_max = 360.0
	particles.scale_amount_min = 0.35
	particles.scale_amount_max = 0.9
	var tints := Gradient.new()
	tints.offsets = PackedFloat32Array([0.0, 1.0])
	tints.colors = PackedColorArray([UIStyle.GOLD, Color(1, 0.95, 0.7)])
	particles.color_initial_ramp = tints
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	particles.color_ramp = fade
	particles.position = around.global_position + around.size * 0.5
	_root.add_child(particles)
	particles.emitting = true
	get_tree().create_timer(2.0, true, false, true).timeout.connect(particles.queue_free)


# --- Piezas -----------------------------------------------------------------------

func _control_groups() -> Array:
	if Platform.is_touch():
		return [
			{"title": "MOVERSE", "icon": "user", "color": UIStyle.CYAN, "keys": [
				["Joystick", "mover"], ["SUBIR", "volar arriba"], ["BAJAR", "volar abajo"], ["ESQUIVA", "dash"]]},
			{"title": "ATACAR", "icon": "swords", "color": Color(1.0, 0.55, 0.3), "keys": [
				["GOLPE", "toca: combo · mantén: fuerte"], ["KI", "ráfagas de ki"], ["RAYO", "mantén y suelta"]]},
			{"title": "ENERGÍA", "icon": "bolt", "color": UIStyle.GOLD, "keys": [
				["CARGAR", "recargar ki"], ["BLOQ.", "bloquear"], ["TRANSF.", "transformarse"]]},
		]
	return [
		{"title": "MOVERSE", "icon": "user", "color": UIStyle.CYAN, "keys": [
			["WASD", "mover"], ["Espacio", "subir"], ["Ctrl", "bajar"], ["Shift", "dash · esquivar"]]},
		{"title": "ATACAR", "icon": "swords", "color": Color(1.0, 0.55, 0.3), "keys": [
			["Clic izq.", "golpe · mantén: fuerte"], ["Clic der.", "ráfagas de ki"], ["E", "rayo · mantén y suelta"]]},
		{"title": "ENERGÍA", "icon": "bolt", "color": UIStyle.GOLD, "keys": [
			["Q", "cargar ki"], ["F", "bloquear"], ["T", "transformarse"]]},
	]


## Guía de controles en tres columnas (moverse, atacar, energía) con teclas dibujadas.
func _controls_guide(with_header: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	if with_header:
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 16)
		head.add_child(UIStyle.icon("keys", UIStyle.TEXT, 20))
		var title := UIStyle.label("CONTROLES", 18, UIStyle.TEXT)
		title.add_theme_font_override("font", UIStyle.font("title"))
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		head.add_child(UIStyle.key_hint("H", "ocultar", UIStyle.MUTED, 13))
		head.add_child(UIStyle.key_hint("Esc", "pausa", UIStyle.MUTED, 13))
		box.add_child(head)
		box.add_child(UIStyle.fade_line(Color(1, 1, 1, 0.45), 1))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 30)
	box.add_child(columns)
	for group in _control_groups():
		var color: Color = group["color"]
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		var group_head := HBoxContainer.new()
		group_head.add_theme_constant_override("separation", 7)
		group_head.add_child(UIStyle.icon(group["icon"], color, 16))
		var group_title := UIStyle.label(group["title"], 15, color)
		group_title.add_theme_font_override("font", UIStyle.font("title"))
		group_head.add_child(group_title)
		col.add_child(group_head)
		for pair in group["keys"]:
			col.add_child(UIStyle.key_hint(pair[0], pair[1], color.lerp(Color.WHITE, 0.15), 14))
		columns.add_child(col)
	return box


## Menú de pausa: acciones a la izquierda; controles, atajos y un consejo a la derecha.
func _build_pause_menu() -> void:
	_pause = Control.new()
	_pause.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.visible = false
	_root.add_child(_pause)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.012, 0.04, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(dim)
	_pause.add_child(_full_rect_texture(_vignette_texture(Color(0.0, 0.0, 0.02))))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(UIStyle.GOLD, 34))
	center.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 44)
	panel.add_child(row)

	# Izquierda: qué hacer
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 340
	left.add_theme_constant_override("separation", 14)
	row.add_child(left)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 14)
	var pause_icon := UIStyle.icon("pause", UIStyle.GOLD, 36)
	pause_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(pause_icon)
	title_row.add_child(UIStyle.label("PAUSA", 54, UIStyle.GOLD))
	left.add_child(title_row)
	var stage := GameSession.get_stage()
	var where := "Nivel %d · %s" % [GameSession.stage_index + 1, stage.display_name] if stage \
		else "Pelea libre · %s" % GameSession.get_world_data().display_name
	left.add_child(UIStyle.label(where, 18, UIStyle.MUTED))
	left.add_child(UIStyle.fade_line(UIStyle.GOLD, 2))
	_pause_continue = UIStyle.button("Continuar", UIStyle.GOLD, true, "play")
	_pause_continue.pressed.connect(_set_paused.bind(false))
	left.add_child(_pause_continue)
	var restart := UIStyle.button("Reiniciar pelea", UIStyle.CYAN, false, "retry")
	restart.pressed.connect(_restart)
	left.add_child(restart)
	if not GameSession.is_stage_mode():
		var world_button := UIStyle.button("Cambiar de mundo", UIStyle.CYAN, false, "planet")
		world_button.pressed.connect(_next_world)
		left.add_child(world_button)
	left.add_child(AudioToggles.row())  # música y sonido: pausar / silenciar
	var leave := UIStyle.button("Salir a niveles" if GameSession.is_stage_mode() else "Salir al perfil", UIStyle.ERROR, false, "exit")
	leave.pressed.connect(_leave)
	left.add_child(leave)
	left.add_child(UIStyle.spacer(false, true))
	if not Platform.is_touch():
		left.add_child(UIStyle.key_hint("Esc", "volver a la pelea", UIStyle.MUTED, 14))

	# Derecha: cómo se juega
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 14)
	row.add_child(right)
	right.add_child(UIStyle.heading("CÓMO SE JUEGA", UIStyle.CYAN, 22))
	right.add_child(_controls_guide(false))
	var shortcuts := HBoxContainer.new()
	shortcuts.add_theme_constant_override("separation", 20)
	shortcuts.add_child(UIStyle.key_hint("R", "reiniciar", UIStyle.MUTED, 14))
	if not GameSession.is_stage_mode():
		shortcuts.add_child(UIStyle.key_hint("Tab", "mundo", UIStyle.MUTED, 14))
		shortcuts.add_child(UIStyle.key_hint("1 2 3", "luchador", UIStyle.MUTED, 14))
	shortcuts.add_child(UIStyle.key_hint("H", "guía en pantalla", UIStyle.MUTED, 14))
	if not Platform.is_touch():  # atajos de teclado: en el móvil no existen
		right.add_child(shortcuts)
	var tip_box := PanelContainer.new()
	var tip_style := UIStyle.shard(Color(UIStyle.GOLD.darkened(0.8), 0.6), Color(UIStyle.GOLD, 0.45), 1, 10)
	tip_style.border_width_left = 4
	tip_style.content_margin_top = 10
	tip_style.content_margin_bottom = 10
	tip_box.add_theme_stylebox_override("panel", tip_style)
	var tip_row := HBoxContainer.new()
	tip_row.add_theme_constant_override("separation", 12)
	var bulb := UIStyle.icon("spark", UIStyle.GOLD, 22)
	bulb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tip_row.add_child(bulb)
	var tips: Array = TOUCH_TIPS if Platform.is_touch() else TIPS
	var tip := UIStyle.label("Consejo: " + str(tips[randi() % tips.size()]), 17, Color(1, 0.95, 0.8))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size.x = 560
	tip_row.add_child(tip)
	tip_box.add_child(tip_row)
	right.add_child(tip_box)


func _fighter_plate(fighter: Fighter, mirrored: bool) -> Control:
	var data := fighter.data
	var panel := PanelContainer.new()
	var style := UIStyle.shard(Color(0.02, 0.025, 0.07, 0.72), Color(data.aura_color, 0.5), 1, 18, -0.15 if mirrored else 0.15)
	style.border_width_bottom = 4
	style.border_color = Color(data.aura_color, 0.75)
	style.border_blend = true
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	style.shadow_color = Color(data.aura_color, 0.18)
	style.shadow_size = 16
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)

	var emblem := UIStyle.emblem(data.display_name.left(1), data.aura_color, 86.0)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 6)
	var align := HORIZONTAL_ALIGNMENT_RIGHT if mirrored else HORIZONTAL_ALIGNMENT_LEFT

	var names := HBoxContainer.new()
	names.add_theme_constant_override("separation", 12)
	names.alignment = BoxContainer.ALIGNMENT_END if mirrored else BoxContainer.ALIGNMENT_BEGIN
	var name_label := UIStyle.label(data.display_name.to_upper(), 36, data.aura_color.lightened(0.35))
	var title_label := UIStyle.label(data.title, 17, UIStyle.MUTED)
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if mirrored:
		names.add_child(title_label)
		names.add_child(name_label)
	else:
		names.add_child(name_label)
		names.add_child(title_label)
	info.add_child(names)

	var health := SlantBar.new()
	health.custom_minimum_size = HEALTH_SIZE
	health.mirrored = mirrored
	health.slant = 14.0
	health.fill_color = HEALTH_OK
	health.trail_color = TRAIL_COLOR
	health.border_color = Color(1, 1, 1, 0.45)
	info.add_child(health)

	var ki_row := HBoxContainer.new()
	ki_row.add_theme_constant_override("separation", 8)
	ki_row.alignment = BoxContainer.ALIGNMENT_END if mirrored else BoxContainer.ALIGNMENT_BEGIN
	var ki := SlantBar.new()
	ki.custom_minimum_size = KI_SIZE
	ki.mirrored = mirrored
	ki.slant = 7.0
	ki.segments = 4
	ki.fill_color = data.ki_color
	ki.trail_color = Color(0, 0, 0, 0)  # el ki no tiene franja de daño
	ki.value = 0.0
	ki.trail = 0.0
	ki.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ki_caption := UIStyle.label("KI", 16, data.ki_color.lightened(0.3))
	ki_caption.add_theme_font_override("font", UIStyle.font("title"))
	if mirrored:
		ki_row.add_child(ki)
		ki_row.add_child(ki_caption)
	else:
		ki_row.add_child(ki_caption)
		ki_row.add_child(ki)
	info.add_child(ki_row)

	var tag := UIStyle.label("", 20, data.aura_transformed_color.lightened(0.2))
	tag.add_theme_font_override("font", UIStyle.font("title"))
	tag.horizontal_alignment = align
	tag.custom_minimum_size.y = 24
	info.add_child(tag)

	if mirrored:
		row.add_child(info)
		row.add_child(emblem)
	else:
		row.add_child(emblem)
		row.add_child(info)

	_widgets[fighter] = {"health": health, "ki": ki, "tag": tag, "trail_wait": 0.0, "shown": 1.0}
	return _ignore(panel)


func _place_badge(world: WorldData) -> Control:
	var stage := GameSession.get_stage()
	var panel := _glass_panel(Color(UIStyle.GOLD, 0.55))
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	panel.add_child(box)
	var lines: Array[Control] = []
	if stage:
		var top := UIStyle.label("NIVEL %d" % (GameSession.stage_index + 1), 16, UIStyle.CYAN)
		lines.append(top)
		lines.append(UIStyle.label(stage.display_name.to_upper(), 24, UIStyle.GOLD))
		var star_row := UIStyle.stars(stage.stars, 16)
		star_row.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.append(star_row)
		if stage.is_boss:
			var boss := HBoxContainer.new()
			boss.alignment = BoxContainer.ALIGNMENT_CENTER
			boss.add_theme_constant_override("separation", 6)
			boss.add_child(UIStyle.icon("crown", UIStyle.VOID.lightened(0.3), 16))
			boss.add_child(UIStyle.label("JEFE", 15, UIStyle.VOID.lightened(0.3)))
			lines.append(boss)
	else:
		lines.append(UIStyle.label("PELEA LIBRE", 16, UIStyle.CYAN))
		lines.append(UIStyle.label(world.display_name.to_upper(), 24, UIStyle.TEXT))
		lines.append(UIStyle.label(world.subtitle, 15, UIStyle.MUTED))
	for line in lines:
		if line is Label:
			(line as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(line)
	return _ignore(panel)


func _glass_panel(border: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := UIStyle.shard(Color(0.02, 0.025, 0.07, 0.68), border, 1, 12)
	style.border_width_bottom = 3
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	return panel


## Franja horizontal que se desvanece hacia los lados, detrás de los anuncios.
func _make_banner() -> Control:
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	holder.offset_top = -95
	holder.offset_bottom = 95
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.modulate.a = 0.0
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0.02, 0.02, 0.07, 0.75), Color(0.02, 0.02, 0.07, 0.75), Color(0, 0, 0, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 1
	var band := TextureRect.new()
	band.texture = texture
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.stretch_mode = TextureRect.STRETCH_SCALE
	band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(band)
	for edge in [0, 1]:
		var line := UIStyle.fade_line(Color.WHITE, 3, true)
		line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if edge == 0 else Control.PRESET_BOTTOM_WIDE)
		if edge == 1:
			line.offset_top = -3
		else:
			line.offset_bottom = 3
		holder.add_child(line)
	return holder


func _vignette_texture(color: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(color, 0.0), Color(color, 0.05), Color(color, 0.85)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 1.0)
	return texture


func _full_rect_texture(texture: Texture2D) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## El HUD nunca debe robar clics ni toques (los controles táctiles van debajo).
func _ignore(control: Control) -> Control:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in control.get_children():
		if child is Control:
			_ignore(child)
	return control
