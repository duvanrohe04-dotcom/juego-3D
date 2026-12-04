class_name SlantBar
extends Control
## Barra inclinada del HUD (vida, ki, XP): fondo, franja de daño rezagado,
## relleno en dos tonos con brillo arriba, tramos y borde. Se dibuja a mano
## para lograr la forma de esquirla del juego. `mirrored` la vacía hacia la
## derecha (barra del rival).

@export var value := 1.0:
	set(v):
		v = clampf(v, 0.0, 1.0)
		if not is_equal_approx(v, value):
			value = v
			queue_redraw()
@export var trail := 1.0:
	set(v):
		v = clampf(v, 0.0, 1.0)
		if not is_equal_approx(v, trail):
			trail = v
			queue_redraw()
@export var fill_color := Color(0.35, 0.95, 0.5):
	set(v):
		if v != fill_color:
			fill_color = v
			queue_redraw()
@export var trail_color := Color(1.0, 0.92, 0.75)
@export var back_color := Color(0.0, 0.0, 0.03, 0.7)
@export var border_color := Color(1, 1, 1, 0.35)
@export var segments := 0
@export var mirrored := false
## Desplazamiento horizontal del borde superior respecto del inferior (píxeles).
@export var slant := 12.0
## Brillo extra (0..1), p. ej. cuando el ki está lleno.
var glow := 0.0:
	set(v):
		if not is_equal_approx(v, glow):
			glow = v
			queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var s := -slant if mirrored else slant
	_draw_span(0.0, 1.0, back_color, s)
	if trail > value:
		_draw_span(value, trail, trail_color, s)
	if value > 0.0:
		_draw_span(0.0, value, fill_color, s)
		# Brillo: franja clara en el tercio superior
		var top := Color(fill_color.lightened(0.55), 0.55 + glow * 0.4)
		_draw_span(0.0, value, top, s, 0.0, 0.34)
		# Sombra en el borde inferior
		_draw_span(0.0, value, Color(0, 0, 0, 0.22), s, 0.75, 1.0)
	var inset := absf(s)
	for i in range(1, segments):
		var t := float(i) / segments
		var x := _x_at(t, w - inset)
		var top_x := x + (inset if s > 0.0 else 0.0)
		var bottom_x := x + (0.0 if s > 0.0 else inset)
		draw_line(Vector2(top_x, 0), Vector2(bottom_x, h), Color(0, 0, 0, 0.75), 2.0, true)
	var outline := PackedVector2Array([
		Vector2(maxf(s, 0.0), 0), Vector2(w + minf(s, 0.0), 0),
		Vector2(w - maxf(s, 0.0), h), Vector2(-minf(s, 0.0), h), Vector2(maxf(s, 0.0), 0)])
	draw_polyline(outline, Color(border_color, border_color.a + glow * 0.5), 1.5 + glow, true)


func _x_at(t: float, w: float) -> float:
	return (1.0 - t) * w if mirrored else t * w


## Dibuja el tramo [from, to] de la barra (0..1), entre las alturas v0 y v1 (0..1).
func _draw_span(from: float, to: float, color: Color, s: float, v0 := 0.0, v1 := 1.0) -> void:
	var w := size.x
	var h := size.y
	var inset := absf(s)
	var usable := w - inset
	var a := (1.0 - to) * usable if mirrored else from * usable
	var b := (1.0 - from) * usable if mirrored else to * usable
	# El lado izquierdo de la barra está inclinado: arriba se desplaza `s`.
	var off_top := inset if s > 0.0 else 0.0
	var off_bottom := 0.0 if s > 0.0 else inset
	var y0 := h * v0
	var y1 := h * v1
	var top_off := lerpf(off_top, off_bottom, v0)
	var bottom_off := lerpf(off_top, off_bottom, v1)
	var points := PackedVector2Array([
		Vector2(a + top_off, y0), Vector2(b + top_off, y0),
		Vector2(b + bottom_off, y1), Vector2(a + bottom_off, y1)])
	draw_colored_polygon(points, color)
