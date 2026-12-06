extends Node
## Autocarga «UpdateChecker»: avisa cuando hay una versión nueva del juego.
##
## El APK y el .exe instalados no se actualizan solos (son archivos sueltos), así que al
## abrir el juego, si hay internet, consulta `version.json` en la página de descargas.
## Si hay una compilación más nueva, muestra un aviso OBLIGATORIO con el botón que abre
## la descarga. Sin internet no pasa nada: el juego funciona igual, sin conexión.
## La versión web no lo necesita: se actualiza sola (ver el service worker de la PWA).
##
## El número de compilación lo escribe la acción de GitHub en `application/config/version`;
## en tus pruebas locales vale 0 y no se comprueba nada.

const BASE_URL := "https://duvanrohe04-dotcom.github.io/juego-3D/"
const RECHECK_SECONDS := 1800.0  # al volver a la app, como mucho cada 30 min

var _http: HTTPRequest
var _layer: CanvasLayer
var _last_check := -RECHECK_SECONDS
var _waiting_for_menu := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if "--update-test" in OS.get_cmdline_user_args():  # para capturas: muestra el aviso ya
		get_tree().create_timer(2.0, true, false, true).timeout.connect(func() -> void: _show_notice("9.9"))
		return
	if not _enabled():
		return
	_http = HTTPRequest.new()
	_http.timeout = 8.0
	_http.request_completed.connect(_on_response)
	add_child(_http)
	# Un instante después de abrir, cuando ya se ve la pantalla de entrada.
	get_tree().create_timer(1.5, true, false, true).timeout.connect(check)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and _http != null:
		check()


func current_build() -> int:
	return int(str(ProjectSettings.get_setting("application/config/version", "0")))


func _enabled() -> bool:
	return current_build() > 0 and not OS.has_feature("web") and not OS.has_feature("editor") \
		and DisplayServer.get_name() != "headless"


func check() -> void:
	if _http == null or _layer != null:
		return
	if Time.get_ticks_msec() / 1000.0 - _last_check < RECHECK_SECONDS and _last_check >= 0.0:
		return
	_last_check = Time.get_ticks_msec() / 1000.0
	# El parámetro evita que una copia vieja en caché oculte la versión nueva.
	_http.request(BASE_URL + "version.json?t=%d" % int(Time.get_unix_time_from_system()))


func _on_response(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return  # sin internet (o sin respuesta): se juega normal
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		return
	if int(data.get("build", 0)) > current_build():
		_show_when_idle(str(data.get("name", "")))


## No corta una pelea en curso: espera a estar en un menú.
func _show_when_idle(version_name: String) -> void:
	while is_inside_tree():
		var scene := get_tree().current_scene
		if scene and scene.scene_file_path != "res://main.tscn":
			break
		await get_tree().create_timer(5.0, true, false, true).timeout
	if _layer == null:
		_show_notice(version_name)


func _download_url() -> String:
	if OS.get_name() == "Android":
		return BASE_URL + "descargas/FuriaAstral-Android.apk"
	if OS.get_name() == "Windows":
		return BASE_URL + "descargas/FuriaAstral-Windows.zip"
	return BASE_URL


func _show_notice(version_name: String) -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 200
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP  # nada de debajo recibe toques
	root.theme = UIStyle.theme()
	_layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.05, 0.9)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(UIStyle.GOLD, 34))
	panel.custom_minimum_size.x = 640
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)

	var title := UIStyle.label("HAY UNA VERSIÓN NUEVA", 36, UIStyle.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var text := "Se añadieron mejoras y arreglos al juego.\nDescarga e instala la actualización para seguir jugando.\nTu cuenta y tu progreso se conservan."
	if not version_name.is_empty():
		text = "Versión %s disponible.\n%s" % [version_name, text]
	var body := UIStyle.label(text, 22, UIStyle.TEXT)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(body)
	var button := UIStyle.button("DESCARGAR ACTUALIZACIÓN", UIStyle.GOLD, true, "star")
	button.custom_minimum_size.y = 72
	button.pressed.connect(func() -> void: OS.shell_open(_download_url()))
	column.add_child(button)
	get_tree().paused = true
	button.grab_focus.call_deferred()
