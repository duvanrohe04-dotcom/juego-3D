extends CanvasLayer
## Autocarga «Transition»: cambia de escena con un barrido diagonal de esquirlas
## (índigo con filo dorado) y una estrella que gira mientras la pantalla está
## cubierta. Uso: Transition.go("res://...tscn")  /  Transition.reload()
## También aplica el tema global (letra del juego) a toda la ventana.

const COVER_TIME := 0.32
const REVEAL_TIME := 0.38

const SHADER := """
shader_type canvas_item;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform bool reverse = false;
uniform vec4 base_color : source_color = vec4(0.03, 0.035, 0.09, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.78, 0.24, 1.0);
uniform vec4 glow_color : source_color = vec4(0.32, 0.88, 1.0, 1.0);

void fragment() {
	vec2 uv = UV;
	// Borde dentado en bandas horizontales, como esquirlas de cristal.
	float band = floor(uv.y * 9.0);
	float jag = fract(sin(band * 12.9898) * 43758.5453) * 0.06;
	float t = (uv.x * 1.0 + uv.y * 0.32) / 1.38 + jag;
	if (reverse) {
		t = 1.0 - t + 0.06;
	}
	float edge = 0.07;
	float p = progress * (1.0 + edge + 0.06);
	float covered = 1.0 - step(p - edge, t);
	float rim = smoothstep(p - edge, p - edge * 0.45, t) * (1.0 - smoothstep(p - edge * 0.45, p, t));
	float sheen = smoothstep(p - edge - 0.12, p - edge, t) * covered;
	vec3 col = base_color.rgb + glow_color.rgb * sheen * 0.18;
	col = mix(col, edge_color.rgb, rim);
	COLOR = vec4(col, max(covered, rim));
}
"""

var _rect: ColorRect
var _star: TextureRect
var _material: ShaderMaterial
var _busy := false


func _ready() -> void:
	var _t0 := Time.get_ticks_msec()
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.theme = UIStyle.theme()

	_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SHADER
	_material.shader = shader
	_rect = ColorRect.new()
	_rect.material = _material
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.visible = false
	add_child(_rect)

	_star = TextureRect.new()
	_star.texture = UIIcons.get_icon("star", 128)
	_star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_star.custom_minimum_size = Vector2(72, 72)
	_star.size = Vector2(72, 72)
	_star.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_star.offset_left = -36
	_star.offset_top = -36
	_star.offset_right = 36
	_star.offset_bottom = 36
	_star.pivot_offset = Vector2(36, 36)
	_star.modulate = Color(UIStyle.GOLD, 0.0)
	_star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_star)
	if "--time-build" in OS.get_cmdline_user_args():
		print("AUTOLOAD Transition (tema+iconos): %d ms, arranque en %d ms" % [Time.get_ticks_msec() - _t0, _t0])


func _process(delta: float) -> void:
	if _star.modulate.a > 0.0:
		_star.rotation += delta * 4.0


## Cubre la pantalla, cambia de escena y la descubre.
func go(scene_path: String) -> void:
	await _run(func() -> void: get_tree().change_scene_to_file(scene_path))


## Recarga la escena actual con un barrido corto.
func reload() -> void:
	await _run(func() -> void: get_tree().reload_current_scene(), 0.5)


func _run(change: Callable, speed := 1.0) -> void:
	if _busy:
		return
	_busy = true
	Audio.play(&"ui_whoosh")
	_rect.visible = true
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_material.set_shader_parameter("reverse", false)
	var cover := create_tween().set_parallel(true).set_ignore_time_scale(true)
	cover.tween_method(_set_progress, 0.0, 1.0, COVER_TIME * speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	cover.tween_property(_star, "modulate:a", 1.0, COVER_TIME * speed).set_delay(COVER_TIME * speed * 0.5)
	cover.tween_property(_star, "scale", Vector2.ONE, COVER_TIME * speed).from(Vector2.ONE * 0.3).set_trans(Tween.TRANS_BACK)
	await cover.finished
	change.call()
	# Dos cuadros para que la escena nueva se arme antes de descubrirla.
	await get_tree().process_frame
	await get_tree().process_frame
	_material.set_shader_parameter("reverse", true)
	var reveal := create_tween().set_parallel(true).set_ignore_time_scale(true)
	reveal.tween_method(_set_progress, 1.0, 0.0, REVEAL_TIME * speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reveal.tween_property(_star, "modulate:a", 0.0, REVEAL_TIME * speed * 0.5)
	reveal.tween_property(_star, "scale", Vector2.ONE * 1.8, REVEAL_TIME * speed * 0.5)
	await reveal.finished
	_rect.visible = false
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false


func _set_progress(value: float) -> void:
	_material.set_shader_parameter("progress", value)
