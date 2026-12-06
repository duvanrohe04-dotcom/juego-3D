class_name UIStyle
extends RefCounted
## Identidad visual de FURIA ASTRAL, hecha por código («constelación astral»):
## - Paleta: índigo nocturno de fondo, ORO astral como color de marca, CIAN de ki
##   y VIOLETA de vacío para peligro y jefes.
## - Formas: «esquirlas» (esquinas opuestas cortadas e inclinación ligera), como
##   fragmentos de cristal de energía.
## - Letra: títulos gruesos e inclinados; texto limpio y legible.
## La usan todos los menús, el HUD de combate y las transiciones: cambiar algo
## aquí lo cambia en todo el juego.

const PANEL_BG := Color(0.035, 0.045, 0.1, 0.88)
const PANEL_BG_LIGHT := Color(0.08, 0.09, 0.17, 0.92)
const FIELD_BG := Color(0.01, 0.015, 0.04, 0.7)
const INK := Color(0.04, 0.03, 0.09)
const TEXT := Color(0.94, 0.95, 1.0)
const MUTED := Color(0.62, 0.67, 0.82)
const GOLD := Color(1.0, 0.78, 0.24)
const CYAN := Color(0.32, 0.88, 1.0)
const VOID := Color(0.75, 0.36, 1.0)
const ERROR := Color(1.0, 0.4, 0.4)
const SUCCESS := Color(0.4, 1.0, 0.62)

## Corte de las esquinas de las esquirlas y su inclinación.
const CUT := 14
const SKEW := 0.12

static var _fonts := {}


# --- Letra ----------------------------------------------------------------------

## "title": gruesa, condensada e inclinada. "strong": seminegrita. "body": normal.
static func font(kind := "body") -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var base := SystemFont.new()
	base.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Roboto", "Noto Sans", "Arial"])
	base.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	base.hinting = TextServer.HINTING_LIGHT
	base.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	match kind:
		"title":
			base.font_weight = 800
			base.font_stretch = 87
		"strong":
			base.font_weight = 600
		_:
			base.font_weight = 400
	var variation := FontVariation.new()
	variation.base_font = base
	if kind == "title":
		variation.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.16, 1.0), Vector2.ZERO)
		variation.spacing_glyph = 1
	_fonts[kind] = variation
	return variation


## Tema global (letra por defecto del juego). Lo aplica la autocarga Transition.
static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font("body")
	t.default_font_size = 20
	return t


static func label(text: String, size: int, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	var kind := "title" if size >= 28 else ("strong" if size >= 20 else "body")
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.01, 0.01, 0.04))
	l.add_theme_constant_override("outline_size", maxi(4, size / 5) if kind == "title" else maxi(3, size / 7))
	if kind == "title":
		l.add_theme_color_override("font_shadow_color", Color(color.darkened(0.5), 0.55))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", maxi(2, size / 14))
		l.add_theme_constant_override("shadow_outline_size", maxi(4, size / 5))
	return l


## Encabezado de sección: rombo de color + título inclinado + línea que se desvanece.
static func heading(text: String, accent: Color, size := 22) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var gem := icon("spark", accent, 18)
	gem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(gem)
	var title := label(text, size, accent.lightened(0.25))
	title.add_theme_font_override("font", font("title"))
	row.add_child(title)
	box.add_child(fade_line(accent, 2))
	return box


## Línea horizontal que se desvanece hacia la derecha (o hacia ambos lados).
static func fade_line(color: Color, height := 2, both_sides := false) -> TextureRect:
	var gradient := Gradient.new()
	if both_sides:
		gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		gradient.colors = PackedColorArray([Color(color, 0.0), Color(color, 0.9), Color(color, 0.0)])
	else:
		gradient.offsets = PackedFloat32Array([0.0, 1.0])
		gradient.colors = PackedColorArray([Color(color, 0.85), Color(color, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 1
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.custom_minimum_size = Vector2(0, height)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


# --- Cajas ------------------------------------------------------------------------

## Caja redondeada genérica (muestras de color, fondos simples).
static func box(color: Color, border: Color, border_width := 2, radius := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(border_width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(14)
	s.anti_aliasing = true
	return s


## Esquirla: esquinas superior-izquierda e inferior-derecha cortadas en diagonal.
static func shard(color: Color, border: Color, border_width := 2, cut := CUT, skew := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(border_width)
	s.corner_radius_top_left = cut
	s.corner_radius_bottom_right = cut
	s.corner_radius_top_right = 3
	s.corner_radius_bottom_left = 3
	s.corner_detail = 1
	s.anti_aliasing = true
	s.skew = Vector2(skew, 0.0)
	s.set_content_margin_all(14)
	return s


static func panel(accent: Color, min_width := 0.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(accent))
	p.custom_minimum_size.x = min_width
	return p


static func panel_style(accent: Color, margin := 30) -> StyleBoxFlat:
	var s := shard(PANEL_BG, Color(accent, 0.75), 1, 20)
	s.border_width_top = 3
	s.border_blend = true
	s.set_content_margin_all(margin)
	s.shadow_color = Color(accent.darkened(0.2), 0.28)
	s.shadow_size = 22
	return s


static func field(placeholder: String, secret := false, icon_name := "") -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.secret = secret
	# Teclado del teléfono adecuado: el de contraseña no sugiere ni recuerda palabras.
	e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD if secret else LineEdit.KEYBOARD_TYPE_DEFAULT
	e.custom_minimum_size = Vector2(0, 56)
	e.add_theme_font_override("font", font("strong"))
	e.add_theme_font_size_override("font_size", 22)
	e.add_theme_color_override("font_color", TEXT)
	e.add_theme_color_override("font_placeholder_color", Color(MUTED, 0.65))
	e.add_theme_color_override("caret_color", GOLD)
	e.add_theme_color_override("selection_color", Color(GOLD, 0.35))
	var normal := shard(FIELD_BG, Color(1, 1, 1, 0.22), 1, 10)
	normal.border_width_bottom = 2
	normal.border_color = Color(CYAN, 0.35)
	normal.content_margin_left = 18
	var focus := shard(Color(0.03, 0.04, 0.1, 0.85), GOLD, 2, 10)
	focus.content_margin_left = 18
	focus.shadow_color = Color(GOLD, 0.25)
	focus.shadow_size = 10
	e.add_theme_stylebox_override("normal", normal)
	e.add_theme_stylebox_override("focus", focus)
	if not icon_name.is_empty():
		e.right_icon = UIIcons.get_icon(icon_name, 24)
		e.add_theme_color_override("clear_button_color", MUTED)
	return e


# --- Botones ----------------------------------------------------------------------

static func button(text: String, accent: Color, primary := false, icon_name := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 58 if primary else 48)
	b.add_theme_font_override("font", font("title" if primary else "strong"))
	b.add_theme_font_size_override("font_size", 27 if primary else 20)
	var dark := INK
	var fg := dark if primary else TEXT
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", dark if primary else Color.WHITE)
	b.add_theme_color_override("font_pressed_color", dark if primary else accent.lightened(0.4))
	b.add_theme_color_override("font_hover_pressed_color", dark if primary else Color.WHITE)
	b.add_theme_color_override("font_focus_color", dark if primary else Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(MUTED, 0.5))
	b.add_theme_color_override("icon_normal_color", fg)
	b.add_theme_color_override("icon_hover_color", dark if primary else Color.WHITE)
	b.add_theme_color_override("icon_pressed_color", dark if primary else accent.lightened(0.4))
	b.add_theme_color_override("icon_focus_color", dark if primary else Color.WHITE)
	b.add_theme_constant_override("h_separation", 12)
	if primary:
		var normal := shard(accent, accent.lightened(0.45), 2, CUT, SKEW)
		normal.border_width_bottom = 4
		normal.border_color = accent.lightened(0.5)
		normal.shadow_color = Color(accent, 0.4)
		normal.shadow_size = 14
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = accent.lightened(0.22)
		hover.border_color = Color.WHITE
		hover.shadow_size = 22
		hover.shadow_color = Color(accent, 0.6)
		var pressed := normal.duplicate() as StyleBoxFlat
		pressed.bg_color = accent.darkened(0.12)
		pressed.shadow_size = 6
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", pressed)
		b.add_theme_stylebox_override("hover_pressed", hover)
		b.add_theme_stylebox_override("focus", _focus_ring())
		b.add_theme_stylebox_override("disabled", shard(Color(accent.darkened(0.6), 0.6), Color(accent, 0.3), 1, CUT, SKEW))
	else:
		var normal := shard(Color(accent.darkened(0.75), 0.55), Color(accent, 0.6), 1, 10, SKEW)
		normal.border_width_left = 4
		normal.border_color = Color(accent, 0.8)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(accent.darkened(0.35), 0.7)
		hover.border_color = accent.lightened(0.4)
		hover.shadow_color = Color(accent, 0.35)
		hover.shadow_size = 12
		var pressed := normal.duplicate() as StyleBoxFlat
		pressed.bg_color = Color(accent.darkened(0.1), 0.75)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", pressed)
		b.add_theme_stylebox_override("hover_pressed", hover)
		b.add_theme_stylebox_override("focus", _focus_ring())
		b.add_theme_stylebox_override("disabled", shard(Color(0, 0, 0, 0.35), Color(1, 1, 1, 0.1), 1, 10, SKEW))
	if not icon_name.is_empty():
		b.icon = UIIcons.get_icon(icon_name, 26 if primary else 22)
	animate(b)
	return b


static func _focus_ring() -> StyleBoxFlat:
	var s := shard(Color(0, 0, 0, 0), Color(1, 1, 1, 0.85), 2, CUT, SKEW)
	s.draw_center = false
	s.expand_margin_left = 3
	s.expand_margin_right = 3
	s.expand_margin_top = 3
	s.expand_margin_bottom = 3
	return s


## Tecla dibujada como pieza de teclado (guías de controles). Borde inferior grueso = relieve.
static func keycap(text: String, color := GOLD, size := 15) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(color.darkened(0.78), 0.9)
	s.border_color = Color(color, 0.75)
	s.set_border_width_all(1)
	s.border_width_bottom = 3
	s.set_corner_radius_all(5)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 1
	s.content_margin_bottom = 2
	s.anti_aliasing = true
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size.x = 30
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text, size, color.lightened(0.35))
	l.add_theme_font_override("font", font("strong"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


## Tecla + lo que hace, en una línea («[Esc] pausa»).
static func key_hint(key: String, action: String, color := GOLD, size := 15) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(keycap(key, color, size))
	var l := label(action, size + 1, Color(TEXT, 0.85))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	return row


## Botón de enlace (texto subrayado al pasar el ratón).
static func link_button(text: String) -> LinkButton:
	var b := LinkButton.new()
	b.text = text
	b.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	b.add_theme_font_override("font", font("strong"))
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", GOLD)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	return b


## Animación de respuesta: crece al pasar el ratón o con el foco y se hunde al pulsar.
static func animate(control: Control, hover_scale := 1.035) -> void:
	var state := {"tween": null}
	var to := func(target: float, time: float) -> void:
		if not control.is_inside_tree():
			return
		control.pivot_offset = control.size * 0.5
		if state["tween"]:
			(state["tween"] as Tween).kill()
		var tween := control.create_tween()
		tween.tween_property(control, "scale", Vector2.ONE * target, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		state["tween"] = tween
	control.mouse_entered.connect(func() -> void: to.call(hover_scale, 0.16))
	control.mouse_exited.connect(func() -> void: to.call(1.0, 0.16))
	control.focus_entered.connect(func() -> void: to.call(hover_scale, 0.16))
	control.focus_exited.connect(func() -> void: to.call(1.0, 0.16))
	if control is BaseButton:
		(control as BaseButton).button_down.connect(func() -> void: to.call(0.95, 0.06))
		(control as BaseButton).button_up.connect(func() -> void: to.call(hover_scale, 0.18))


# --- Barras, iconos y emblemas -----------------------------------------------------

static func bar(value: float, max_value: float, fill_color: Color, min_size: Vector2) -> ProgressBar:
	var bg := shard(Color(0, 0, 0, 0.6), Color(1, 1, 1, 0.22), 1, 4, 0.5)
	bg.set_content_margin_all(0)
	var fill := shard(fill_color, fill_color.lightened(0.55), 0, 4, 0.5)
	fill.border_width_top = maxi(1, int(min_size.y / 4))
	fill.border_blend = true
	fill.set_content_margin_all(0)
	var b := ProgressBar.new()
	b.custom_minimum_size = min_size
	b.max_value = max_value
	b.value = value
	b.show_percentage = false
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	return b


## Icono teñido listo para poner en un contenedor.
static func icon(kind: String, color: Color, size := 24) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = UIIcons.get_icon(kind, size * 2)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(size, size)
	rect.modulate = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Fila de estrellas de dificultad (llenas en oro, vacías apagadas).
static func stars(count: int, size := 20, total := 5) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in total:
		row.add_child(icon("star", GOLD if i < count else Color(1, 1, 1, 0.18), size))
	return row


## Emblema del jugador: cresta hexagonal con halo y el símbolo en el centro.
static func emblem(symbol: String, color: Color, diameter := 120.0) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(diameter, diameter)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var halo := TextureRect.new()
	halo.texture = glow_texture()
	halo.modulate = Color(color, 0.55)
	halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	halo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grow := diameter * 0.28
	halo.offset_left = -grow
	halo.offset_top = -grow
	halo.offset_right = grow
	halo.offset_bottom = grow
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(halo)
	var crest := TextureRect.new()
	crest.texture = UIIcons.crest(color, int(diameter * 1.5))
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(crest)
	var l := label(symbol, int(diameter * 0.44), color.lightened(0.45))
	l.add_theme_font_override("font", font("title"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return root


static var _glow := {}

## Mancha de luz radial (blanca) para halos y destellos. `additive`: versión
## premultiplicada (se apaga a negro) para materiales 3D en modo aditivo, que
## suman el color sin mirar el alfa.
static func glow_texture(additive := false) -> GradientTexture2D:
	if not _glow.has(additive):
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		if additive:
			gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.35, 0.35, 0.35, 0.35), Color(0, 0, 0, 0)])
		else:
			gradient.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(0.5, 0.0)
		texture.width = 128
		texture.height = 128
		_glow[additive] = texture
	return _glow[additive]


static func spacer(horizontal: bool, vertical: bool) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if horizontal:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if vertical:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func format_date(unix: int) -> String:
	var bias_minutes: int = Time.get_time_zone_from_system().get("bias", 0)
	var d := Time.get_datetime_dict_from_unix_time(unix + bias_minutes * 60)
	return "%02d/%02d/%d" % [d["day"], d["month"], d["year"]]
