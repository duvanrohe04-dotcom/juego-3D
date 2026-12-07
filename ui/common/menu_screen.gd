class_name MenuScreen
extends Node3D
## Base de todas las pantallas de menú (login, perfil, editar perfil, niveles):
## fondo 3D con el mundo y un luchador flotando en su aura, polvo de estrellas,
## viñeta, barra superior con el logo y la ficha del jugador, y entrada animada
## de las tarjetas. Cada pantalla es su propia escena y solo implementa
## _build_screen().

const LOGIN_SCENE := "res://ui/account/login_screen.tscn"
const PROFILE_SCENE := "res://ui/account/profile_screen.tscn"
const SETTINGS_SCENE := "res://ui/account/settings_screen.tscn"
const CONTROLS_SCENE := "res://ui/account/controls_screen.tscn"
const STAGE_SELECT_SCENE := "res://ui/campaign/stage_select.tscn"
const BATTLE_SCENE := "res://main.tscn"

const TOP_BAR_HEIGHT := 150
const MODEL_HOVER := 0.7

## Dónde queda el luchador: -1 a la izquierda, 0 al centro, 1 a la derecha.
var model_screen_x := -1.0
## Si no hay sesión iniciada, la pantalla manda al login.
var requires_login := true
## Ficha del jugador arriba a la derecha (el perfil no la usa: ya muestra todo eso).
var show_player_chip := true

var ui: Control              ## raíz de la interfaz a pantalla completa
var body: MarginContainer    ## zona bajo la barra superior
var bar_right: HBoxContainer ## lado derecho de la barra superior (ficha o botones)

var _camera: Camera3D
var _model_root: Node3D
var _model: FighterModel
var _logo_star: TextureRect
var _time := 0.0


func _ready() -> void:
	Engine.time_scale = 1.0
	Audio.play_music(&"menu")
	if requires_login and not PlayerProfiles.is_signed_in() and not PlayerProfiles.try_auto_sign_in():
		go.call_deferred(LOGIN_SCENE)
		return
	var timing := "--time-build" in OS.get_cmdline_user_args()
	var t0 := Time.get_ticks_msec()
	_build_backdrop()
	var t1 := Time.get_ticks_msec()
	_build_frame()
	var t2 := Time.get_ticks_msec()
	_build_screen()
	if timing:
		print("MENU motor+autoloads: %d ms | fondo 3D+luchador: %d ms | marco: %d ms | pantalla: %d ms" % [t0, t1 - t0, t2 - t1, Time.get_ticks_msec() - t2])
	_intro()
	_handle_capture(OS.get_cmdline_user_args())


## Cada pantalla arma aquí su contenido dentro de `body`.
func _build_screen() -> void:
	pass


func _process(delta: float) -> void:
	if _camera == null:
		return
	_time += delta
	_model.look_target = _cursor_offset()
	_model.animate_preview(delta)
	_model_root.position.y = MODEL_HOVER + sin(_time * 1.6) * 0.12
	_model_root.rotation.y = sin(_time * 0.45) * 0.35
	var base_x := 1.45 * model_screen_x
	_camera.position.x = base_x + sin(_time * 0.2) * 0.2
	_camera.look_at(Vector3(_camera.position.x, 1.55, 0.0))
	if _logo_star:
		_logo_star.rotation = sin(_time * 0.8) * 0.25
		_logo_star.pivot_offset = _logo_star.size * 0.5


func go(scene_path: String) -> void:
	Transition.go(scene_path)


# --- Interacción con el luchador ------------------------------------------------------

## Dónde está el cursor respecto a la cabeza del luchador (-1..1): el luchador lo sigue
## con la mirada. Sin ratón (móvil) mira al frente.
func _cursor_offset() -> Vector2:
	if _model == null or Platform.is_mobile():
		return Vector2.ZERO
	var head := _camera.unproject_position(_model.global_position + Vector3.UP * 1.65 * _model.data.body_scale)
	var view := get_viewport().get_visible_rect().size
	var d := get_viewport().get_mouse_position() - head
	return Vector2(d.x / (view.x * 0.45), -d.y / (view.y * 0.45))


## Clic (o toque) sobre el luchador: hace su pose de poder con un estallido de aura.
func _input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT or _model == null or _camera == null:
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered is BaseButton or hovered is LineEdit or hovered is PanelContainer or hovered is ScrollContainer:
		return  # el clic es para la interfaz
	var body_scale: float = _model.data.body_scale
	var feet := _camera.unproject_position(_model.global_position)
	var top := _camera.unproject_position(_model.global_position + Vector3.UP * 1.95 * body_scale)
	var half_width := absf(feet.y - top.y) * 0.32
	var p := button.position
	if p.y < top.y or p.y > feet.y or absf(p.x - (feet.x + top.x) * 0.5) > half_width:
		return
	if _model.preview_react():
		Audio.play(&"charge")
		GameEvents.camera_shake.emit(0.15, 0.25)


# --- Fondo 3D ---------------------------------------------------------------------

func _build_backdrop() -> void:
	var arena := Arena.new()
	arena.name = "Arena"
	add_child(arena)
	arena.build(GameSession.get_world_data())
	# Despeja las rocas justo detrás del luchador para que se lea su silueta.
	arena.clear_zone(Rect2(-16.0, -4.0, 32.0, 60.0))
	arena.set_emblem(0.0)  # la estrella del suelo competiría con el luchador
	arena.clear_flora(Rect2(-12.0, -9.0, 24.0, 20.0))  # sin hierba gigante pegada a la cámara

	_model_root = Node3D.new()
	add_child(_model_root)

	_camera = Camera3D.new()
	_camera.fov = 48.0
	_camera.far = 4000.0
	_camera.position = Vector3(1.45 * model_screen_x, 1.7, -5.6)
	add_child(_camera)
	_camera.make_current()

	# Luz de contorno: separa al luchador del fondo (como en una pantalla de selección).
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.6, 0.8, 1.0)
	rim.light_energy = 0.8
	rim.rotation_degrees = Vector3(-15, 160, 0)
	rim.light_cull_mask = 1 << 1
	add_child(rim)

	show_fighter(GameSession.get_player_data())


func show_fighter(character: CharacterData) -> void:
	if _model:
		_model.queue_free()
	_model = FighterModel.new()
	_model_root.add_child(_model)
	_model.build(character)
	_model.set_preview_aura(true)
	_model.set_light_layer(1 << 1)
	# Pequeña aparición: el luchador crece desde el aura.
	_model.scale = Vector3.ONE * character.body_scale * 0.85
	var tween := _model.create_tween()
	tween.tween_property(_model, "scale", Vector3.ONE * character.body_scale, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Marco: viñeta, polvo de estrellas, barra superior y cuerpo ------------------

func _build_frame() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = UIStyle.theme()
	layer.add_child(ui)
	# Fuera de la muesca / cámara del teléfono (zona segura).
	var safe := Platform.safe_margins(get_viewport())
	ui.offset_left = safe.x
	ui.offset_top = safe.y
	ui.offset_right = -safe.z
	ui.offset_bottom = -safe.w

	ui.add_child(_vignette())
	ui.add_child(_shade(Vector2(0, 0), Vector2(0, 1), 0.7, 0.32))   # arriba
	ui.add_child(_shade(Vector2(0, 1), Vector2(0, 0), 0.5, 0.25))   # abajo
	# Del lado de los paneles, un velo índigo para que se lean sobre cualquier mundo.
	if model_screen_x < 0.0:
		ui.add_child(_shade(Vector2(1, 0), Vector2(0, 0), 0.55, 0.6))
	elif model_screen_x > 0.0:
		ui.add_child(_shade(Vector2(0, 0), Vector2(1, 0), 0.55, 0.6))
	ui.add_child(_stardust())

	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 56
	bar.offset_right = -56
	bar.offset_top = 26
	bar.custom_minimum_size.y = TOP_BAR_HEIGHT - 40
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(bar)
	bar.add_child(_logo())
	bar.add_child(UIStyle.spacer(true, false))
	bar_right = HBoxContainer.new()
	bar_right.add_theme_constant_override("separation", 12)
	bar_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(bar_right)
	bar_right.add_child(AudioToggles.row(true))  # música y efectos: pausar / silenciar
	if show_player_chip and PlayerProfiles.is_signed_in():
		bar_right.add_child(_player_chip())

	body = MarginContainer.new()
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_theme_constant_override("margin_left", 56)
	body.add_theme_constant_override("margin_right", 56)
	body.add_theme_constant_override("margin_top", TOP_BAR_HEIGHT)
	body.add_theme_constant_override("margin_bottom", 44)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(body)


func _logo() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo_star = UIStyle.icon("star", UIStyle.GOLD, 56)
	_logo_star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_logo_star)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", -4)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	var title := UIStyle.label("FURIA ASTRAL", 64, UIStyle.GOLD)
	text.add_child(title)
	var line := UIStyle.fade_line(UIStyle.GOLD, 3)
	text.add_child(line)
	var tagline := UIStyle.label("PELEAS DE HONOR Y KI", 17, UIStyle.CYAN)
	tagline.add_theme_font_override("font", _spaced_font())
	text.add_child(tagline)
	return row


func _spaced_font() -> Font:
	var spaced := FontVariation.new()
	spaced.base_font = UIStyle.font("strong")
	spaced.spacing_glyph = 5
	return spaced


func _player_chip() -> Control:
	var accent := PlayerProfiles.emblem_color()
	var panel := PanelContainer.new()
	var style := UIStyle.shard(Color(UIStyle.PANEL_BG, 0.75), Color(accent, 0.6), 1, 16)
	style.border_width_right = 4
	style.content_margin_left = 22
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var chip := HBoxContainer.new()
	chip.add_theme_constant_override("separation", 16)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(chip)
	var info := VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 2)
	chip.add_child(info)
	var name_label := UIStyle.label(String(PlayerProfiles.current["username"]).to_upper(), 28, accent.lightened(0.3))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(name_label)
	var level := PlayerProfiles.level()
	var rank: Array = PlayerProfiles.rank_for_level(level)
	var rank_label := UIStyle.label("NV %d · %s" % [level, rank[1]], 17, rank[2])
	rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(rank_label)
	var progress := PlayerProfiles.level_progress(int(PlayerProfiles.current["xp"]))
	var xp := UIStyle.bar(progress.x, progress.y, UIStyle.GOLD, Vector2(220, 8))
	xp.size_flags_horizontal = Control.SIZE_SHRINK_END
	info.add_child(xp)
	var emblem := UIStyle.emblem(PlayerProfiles.emblem_symbol(), accent, 70.0)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(emblem)
	return panel


func _shade(from: Vector2, to: Vector2, alpha: float, reach: float) -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.01, 0.01, 0.05, alpha))
	gradient.set_color(1, Color(0.01, 0.01, 0.05, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = from
	texture.fill_to = from.lerp(to, reach)
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _vignette() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0.01, 0.0, 0.05, 0.12), Color(0.01, 0.0, 0.05, 0.6)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.05, 1.05)
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Polvo de estrellas dorado y cian que sube despacio por toda la pantalla.
func _stardust() -> Control:
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var particles := CPUParticles2D.new()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	particles.material = add
	particles.texture = UIStyle.glow_texture()
	particles.amount = 70
	particles.lifetime = 9.0
	particles.preprocess = 9.0
	particles.position = Vector2(960, 1140)
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = Vector2(1100, 60)
	particles.direction = Vector2(0, -1)
	particles.spread = 25.0
	particles.gravity = Vector2(0, -6)
	particles.initial_velocity_min = 40.0
	particles.initial_velocity_max = 120.0
	particles.scale_amount_min = 0.03
	particles.scale_amount_max = 0.11
	var tints := Gradient.new()
	tints.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	tints.colors = PackedColorArray([UIStyle.GOLD, Color(1, 1, 1), UIStyle.CYAN])
	particles.color_initial_ramp = tints
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	particles.color_ramp = fade
	holder.add_child(particles)
	return holder


# --- Entrada animada ---------------------------------------------------------------

## Las tarjetas aparecen una tras otra (desvanecido + pequeño crecimiento).
func _intro() -> void:
	var panels: Array[Control] = []
	_collect_panels(body, panels)
	for i in panels.size():
		var panel := panels[i]
		panel.modulate.a = 0.0
		var tween := panel.create_tween().set_parallel(true)
		tween.tween_property(panel, "modulate:a", 1.0, 0.3).set_delay(0.08 + i * 0.06)
		tween.tween_method(func(s: float) -> void:
			panel.pivot_offset = panel.size * 0.5
			panel.scale = Vector2.ONE * s, 0.94, 1.0, 0.4).set_delay(0.08 + i * 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _collect_panels(node: Node, out: Array[Control]) -> void:
	for child in node.get_children():
		if child is PanelContainer or (child is Button and child.custom_minimum_size.x > 200):
			out.append(child)
		elif child is Control:
			_collect_panels(child, out)


# --- Piezas comunes ---------------------------------------------------------------

## Tarjeta con título. Devuelve [panel, columna donde añadir contenido].
func card(title: String, accent: Color, width := 0.0) -> Array:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(accent, 26))
	panel.custom_minimum_size.x = width
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	if not title.is_empty():
		column.add_child(UIStyle.heading(title, accent))
	return [panel, column]


func wrapped(label: Label) -> Label:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 160
	return label


func status_label() -> Label:
	return wrapped(UIStyle.label("", 19, UIStyle.ERROR))


func set_status(label: Label, text: String, ok := false) -> void:
	label.text = text
	label.add_theme_color_override("font_color", UIStyle.SUCCESS if ok else UIStyle.ERROR)
	if text.is_empty():
		return
	# Pequeña sacudida para que el aviso se note.
	var start := label.position
	var tween := label.create_tween()
	for offset in [8.0, -6.0, 4.0, 0.0]:
		tween.tween_property(label, "position:x", start.x + offset, 0.04)


# --- Pruebas ----------------------------------------------------------------------

## Igual que en main.gd: godot --path . res://ui/... -- --capture=ruta.png --capture-time=3
func _handle_capture(args: PackedStringArray) -> void:
	var path := ""
	var delay := 3.0
	for arg in args:
		if arg.begins_with("--capture="):
			path = arg.trim_prefix("--capture=")
		elif arg.begins_with("--capture-time="):
			delay = arg.trim_prefix("--capture-time=").to_float()
	if path.is_empty():
		return
	await get_tree().create_timer(delay, true, false, true).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()
