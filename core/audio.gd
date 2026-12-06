extends Node
## Autoload «Audio»: música y efectos de sonido 100 % procedurales.
## No hay archivos de audio: todo se sintetiza por código (osciladores, ruido filtrado,
## envolventes y eco) en un hilo aparte al arrancar, así el juego no se bloquea.
##
## - Audio.play(&"hit_light")        efecto puntual (con leve variación de tono)
## - Audio.play_music(&"menu")       música con fundido cruzado (&"" = silencio)
## - Audio.stinger(gano)             fanfarria de victoria / derrota
## - Audio.set_music_volume(0..1) / set_sfx_volume(0..1), guardado en user://audio.cfg
## Los botones de toda la interfaz suenan solos (se enganchan al añadirse al árbol).
## Se silencia en modo headless y en capturas/benchmarks (--capture, --bench, --mute).

const RATE := 44100      # música (calidad de CD; antes 22 kHz sonaba apagada y con aliasing)
const SFX_RATE := 32000  # efectos: más brillo y transientes más nítidos
const SFX_VOICES := 32
const MAX_SAME := 3  # como mucho 3 copias del mismo efecto sonando a la vez
const CONFIG_PATH := "user://audio.cfg"

## nombre -> [duración en s (incluye la cola de reverberación), nivel de pico, variantes]
## Con varias variantes, cada reproducción elige una al azar: los combos no suenan repetidos.
const SFX := {
	&"hit_light": [0.55, 0.7, 3],
	&"hit_heavy": [1.1, 0.8, 3],
	&"finisher": [1.5, 0.85, 2],
	&"energy_hit": [0.9, 0.75, 3],
	&"block": [0.75, 0.65, 2],
	&"whoosh": [0.45, 0.5, 3],
	&"whoosh_heavy": [0.75, 0.6, 2],
	&"blast": [0.65, 0.7, 3],
	&"beam_charge": [2.0, 0.65, 1],
	&"beam_fire": [2.7, 0.8, 1],
	&"charge": [1.0, 0.6, 2],
	&"dash": [0.5, 0.55, 2],
	&"teleport": [0.75, 0.6, 1],
	&"transform": [3.0, 0.8, 1],
	&"boom": [2.0, 0.85, 2],
	&"ko": [2.6, 0.85, 1],
	&"announce": [1.8, 0.6, 1],
	&"clash": [0.6, 0.65, 2],
	&"rock": [0.95, 0.7, 2],
	&"ui_click": [0.16, 0.4, 1],
	&"ui_hover": [0.1, 0.2, 1],
	&"ui_whoosh": [0.65, 0.35, 1],
	&"victory": [3.6, 0.8, 1],
	&"defeat": [3.4, 0.75, 1],
}

const STEADY_PITCH := [&"ui_click", &"ui_hover", &"ui_whoosh", &"announce", &"victory", &"defeat"]

var music_volume := 0.6
var sfx_volume := 1.0
## Interruptores: la música se pausa (y sigue donde iba) y los efectos se silencian.
var music_enabled := true
var sfx_enabled := true

signal audio_changed

var _enabled := true
var _sfx := {}
var _music := {}
var _voices: Array[AudioStreamPlayer] = []
var _voice_sound: Array[StringName] = []
var _voice_start: Array[int] = []
var _voice_end: Array[int] = []  # ms en que termina lo que suena en cada voz
var _last_play := {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_active: AudioStreamPlayer
var _fade_tween: Tween
var _web_music := OS.has_feature("web")  # música en modo «muestra» (la toca el navegador)
var _current_music := &""
var _wanted_music := &""
var _thread: Thread
var _cancel := [false]  # compartido con el hilo de síntesis (Array = referencia)


func _ready() -> void:
	var _t0 := Time.get_ticks_msec()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	_setup_buses()
	for i in SFX_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		# Web: los efectos (PCM sin comprimir) los toca el navegador, como la música; si los
		# mezclara el motor en el hilo del juego, cada fotograma lento los entrecortaría.
		p.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE if _web_music else AudioServer.PLAYBACK_TYPE_STREAM
		add_child(p)
		_voices.append(p)
		_voice_sound.append(&"")
		_voice_start.append(0)
		_voice_end.append(0)
	_music_a = _make_music_player()
	_music_b = _make_music_player()
	_music_active = _music_a

	var args := OS.get_cmdline_user_args()
	var silent_test := "--silent-audio" in args  # pruebas: todo activo pero sin salida
	var quiet := DisplayServer.get_name() == "headless"
	for arg in args:
		if arg.begins_with("--bench") or arg.begins_with("--capture") or arg == "--mute":
			quiet = true
	if quiet and not silent_test:
		_enabled = false
		return
	if silent_test:
		AudioServer.set_bus_mute(0, true)
	get_tree().node_added.connect(_on_node_added)
	GameEvents.announce.connect(func(_text: String, _color: Color) -> void: play(&"announce", -5.0))
	# Lo normal: cargar los sonidos ya generados (res://audio, ver tools/render_audio.gd).
	# Si faltaran, se sintetizan como antes en un hilo.
	if not _load_prerendered():
		_thread = Thread.new()
		_thread.start(_render_all)
	if "--time-build" in OS.get_cmdline_user_args():
		print("AUTOLOAD Audio: %d ms, arranque en %d ms, efectos %d, musica %d, hilo %s" % [Time.get_ticks_msec() - _t0, _t0, _sfx.size(), _music.size(), _thread != null])


func _exit_tree() -> void:
	_cancel[0] = true
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


# --- API ------------------------------------------------------------------------------

func play(sound: StringName, volume_db := 0.0) -> void:
	if not _enabled or not sfx_enabled or not _sfx.has(sound):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(sound, -1000)) < 35:
		return  # el mismo sonido dos veces en el mismo instante solo satura
	_last_play[sound] = now
	var i := _pick_voice(sound, now)
	var p := _voices[i]
	var variants: Array = _sfx[sound]
	var stream: AudioStream = variants[randi() % variants.size()]
	var pitch := 1.0 if sound in STEADY_PITCH else randf_range(0.95, 1.05)
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
	_voice_sound[i] = sound
	_voice_start[i] = now
	_voice_end[i] = now + int(stream.get_length() / pitch * 1000.0)


## Elige con qué voz suena un efecto. Antes se usaban en rueda sin mirar si seguían
## sonando: en plena pelea una explosión de 2 s se cortaba en seco a la mitad para tocar
## otro golpe (se oía «bugueado»). Ahora: una voz libre; si el mismo efecto ya suena
## MAX_SAME veces, se reemplaza el más viejo de ellos; y si no queda ninguna libre, la
## que está más cerca de terminar (ya casi en silencio).
func _pick_voice(sound: StringName, now: int) -> int:
	var same: Array[int] = []
	for i in _voices.size():
		if _voice_end[i] > now and _voice_sound[i] == sound:
			same.append(i)
	if same.size() >= MAX_SAME:
		var oldest := same[0]
		for i in same:
			if _voice_start[i] < _voice_start[oldest]:
				oldest = i
		return oldest
	var best := 0
	var best_left := 1 << 30
	for i in _voices.size():
		var left := _voice_end[i] - now
		if left <= 0:
			return i
		if left < best_left:
			best_left = left
			best = i
	return best


func play_music(track: StringName) -> void:
	_wanted_music = track
	if not _enabled or track == _current_music:
		return
	if track != &"" and not _music.has(track):
		return  # aún se está generando: arranca sola al terminar
	_current_music = track
	if _fade_tween:
		_fade_tween.kill()
	var outgoing := _music_active
	var incoming := _music_b if _music_active == _music_a else _music_a
	incoming.stop()
	_fade_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	if _web_music:
		outgoing.stop()
	else:
		_fade_tween.tween_property(outgoing, "volume_db", -60.0, 0.9)
	if track != &"":
		incoming.stream = _music[track]
		if _web_music:
			# Modo «muestra»: el navegador no sigue bien los cambios de volumen continuos;
			# entra a volumen pleno (el silenciado lo hace el bus).
			# Un poco más baja que en PC: en la web no pasa por el limitador del bus de música.
			incoming.volume_db = -3.0
			incoming.play()
		else:
			incoming.volume_db = -50.0
			incoming.play()
			incoming.stream_paused = not music_enabled
			_fade_tween.tween_property(incoming, "volume_db", 0.0, 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fade_tween.chain().tween_callback(outgoing.stop)
	_music_active = incoming


## Fin del combate: baja la música, suena la fanfarria y vuelve el tema tranquilo.
func stinger(won: bool) -> void:
	if not _enabled:
		return
	play_music(&"")
	# Fanfarria de victoria o tema de derrota. La música no vuelve en la pantalla de
	# resultado (sigue siendo la pelea): la del menú arranca al salir a los menús.
	play(&"victory" if won else &"defeat")


func set_music_enabled(on: bool) -> void:
	music_enabled = on
	_save()
	_apply_volumes()
	audio_changed.emit()


func set_sfx_enabled(on: bool) -> void:
	sfx_enabled = on
	_save()
	_apply_volumes()
	audio_changed.emit()


func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()
	_save()


func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()
	_save()


# --- Buses, volumen y botones -----------------------------------------------------------

## Los buses vienen de res://default_bus_layout.tres. Crearlos aquí en tiempo de ejecución
## (respaldo) en la web dejaba el grafo del navegador conectado en círculo y la música en
## modo «muestra» salía muda.
func _setup_buses() -> void:
	for bus_name in [&"Music", &"SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")
			# Limitador: muchos golpes a la vez no distorsionan.
			var limiter := AudioEffectLimiter.new()
			if bus_name == &"Music":
				# El «soft clip» de fábrica sube +2 dB y recorta los picos de la música
				# (ondas aplastadas = chasquidos medidos en la salida real).
				limiter.soft_clip_db = 0.0
				limiter.ceiling_db = -1.0
			AudioServer.add_bus_effect(idx, limiter)
	# Salida general con limitador de verdad (res://default_bus_layout.tres): antes, una
	# explosión con varios golpes a la vez sumaba más del máximo y la tarjeta de sonido
	# recortaba la onda = chasquidos. En la web música y efectos los toca el navegador y
	# el limitador es un compresor del propio navegador (export_presets.cfg, head_include).
	_apply_volumes()


func _apply_volumes() -> void:
	for pair in [[&"Music", music_volume], [&"SFX", sfx_volume]]:
		var idx := AudioServer.get_bus_index(pair[0])
		if idx == -1:
			continue
		var v: float = pair[1]
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
		var on: bool = music_enabled if pair[0] == &"Music" else sfx_enabled
		AudioServer.set_bus_mute(idx, v <= 0.001 or not on)
	# Pausa real de la música (reanuda donde iba, no desde el principio).
	for player in [_music_a, _music_b]:
		if player != null and not _web_music:
			player.stream_paused = not music_enabled


func _make_music_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = &"Music"
	# Web: la música la reproduce el propio navegador (modo «muestra», PCM sin comprimir).
	# En modo flujo la mezcla el motor en el hilo del juego y, cada vez que un fotograma
	# tarda, el audio se queda sin datos: tirones y chasquidos. Fuera de la web da igual.
	p.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE if _web_music else AudioServer.PLAYBACK_TYPE_STREAM
	add_child(p)
	return p


func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button == null or button.pressed.is_connected(_on_button_pressed):
		return
	button.pressed.connect(_on_button_pressed)
	button.mouse_entered.connect(_on_button_hover.bind(button))


func _on_button_pressed() -> void:
	play(&"ui_click")


func _on_button_hover(button: BaseButton) -> void:
	if is_instance_valid(button) and not button.disabled:
		play(&"ui_hover")


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
		music_enabled = bool(cfg.get_value("audio", "music_on", true))
		sfx_enabled = bool(cfg.get_value("audio", "sfx_on", true))


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "music_on", music_enabled)
	cfg.set_value("audio", "sfx_on", sfx_enabled)
	cfg.save(CONFIG_PATH)


# --- Síntesis (hilo aparte) -------------------------------------------------------------

## Carga los efectos y la música generados de antemano. Devuelve false si falta alguno.
func _load_prerendered() -> bool:
	var loaded := {}
	for sound in SFX:
		var variants: Array = []
		for v in int(SFX[sound][2]):
			var path := "res://audio/sfx/%s_%d.res" % [sound, v]  # PCM sin comprimir (sin QOA)
			if not ResourceLoader.exists(path):
				return false
			variants.append(load(path))
		loaded[sound] = variants
	var tracks := {}
	for track in [&"menu"]:  # en la pelea no hay música
		var path := "res://audio/%s.res" % track  # sin importar: así no pasa por la compresión QOA
		if not ResourceLoader.exists(path):
			return false
		var stream := load(path) as AudioStreamWAV
		if stream == null:
			return false
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		tracks[track] = stream
	_sfx.merge(loaded, true)
	_music.merge(tracks, true)
	if _wanted_music != &"":
		play_music(_wanted_music)
	return true

## Respaldo si faltan los archivos: sintetiza en un hilo. Orden pensado para lo que se oye
## primero: sonidos de interfaz, música del menú y efectos de combate.
func _render_all() -> void:
	var t0 := Time.get_ticks_msec()
	var ui: Array = []
	var combat: Array = []
	for sound in SFX:
		if String(sound).begins_with("ui_"):
			ui.append(sound)
		else:
			combat.append(sound)
	_render_sfx_group(ui)
	if _cancel[0]:
		return
	var t1 := Time.get_ticks_msec()
	_on_music_ready.call_deferred(&"menu", _render_menu().to_stream(0.7))
	var t2 := Time.get_ticks_msec()
	_render_sfx_group(combat)
	if _cancel[0]:
		return
	if "--time-build" in OS.get_cmdline_user_args():
		print("AUDIO ui: %d ms  menu: %d ms  combate: %d ms  total %d" % [t1 - t0, t2 - t1, Time.get_ticks_msec() - t2, Time.get_ticks_msec() - t0])


func _render_sfx_group(names: Array) -> void:
	var group := {}
	for sound in names:
		var variants: Array = []
		for v in int(SFX[sound][2]):
			if _cancel[0]:
				return
			variants.append(_build_sfx(sound, v).to_stream(float(SFX[sound][1])))
		group[sound] = variants
	_on_sfx_ready.call_deferred(group)


func _on_sfx_ready(sfx: Dictionary) -> void:
	_sfx.merge(sfx, true)


func _on_music_ready(track: StringName, stream: AudioStreamWAV) -> void:
	_music[track] = stream
	if _wanted_music == track:
		play_music(track)


static func _hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


## Efectos de sonido: capas realistas con ruido por filtros resonantes (s.band): el «paf»
## de la piel o el metal, el aire, el rugido; más un grave de cuerpo (s.tone) y una sala
## corta (s.room). Sin saturación, sin FM áspera ni chasquidos al azar; las notas entran
## y se apagan suave (s.smooth) y cada efecto se normaliza dejando margen.
## `variant` cambia ligeramente el tono para que los combos no suenen repetidos.
func _build_sfx(sound: StringName, variant := 0) -> Synth:
	var s := Synth.new(float(SFX[sound][0]), SFX_RATE, false, _cancel)
	s.rng.seed = 7 + variant * 101
	s.smooth = true
	var p: float = [1.0, 0.92, 1.08][variant % 3]
	match sound:
		&"hit_light":  # puñetazo: «paf» de piel + golpe sordo
			s.band(0.0, 0.07, 0.9, 0.0005, 0.018, 2600.0 * p, 1000.0 * p, 0.9, 1)
			s.band(0.0, 0.2, 0.7, 0.001, 0.05, 1000.0 * p, 250.0 * p, 1.0, 0)
			s.tone(0.0, 0.2, 140.0 * p, 60.0 * p, 0.8, 0, 0.001, 0.06)
			s.room(0.4, 0.35, 0.12)
		&"hit_heavy":  # golpe fuerte: chasquido seco, cuerpo grave y retumbe
			s.band(0.0, 0.09, 0.9, 0.0005, 0.025, 2200.0 * p, 700.0 * p, 0.9, 1)
			s.band(0.0, 0.45, 1.0, 0.001, 0.12, 800.0 * p, 110.0 * p, 1.3, 0)
			s.tone(0.0, 0.5, 110.0 * p, 42.0 * p, 1.0, 0, 0.001, 0.15)
			s.tone(0.02, 0.7, 55.0 * p, 34.0 * p, 0.5, 0, 0.004, 0.3)
			s.room(0.7, 0.45, 0.18)
		&"finisher":  # remate: latigazo brillante, impacto enorme y onda grave
			s.band(0.0, 0.05, 0.6, 0.0005, 0.012, 4500.0, 3000.0, 0.8, 2)
			s.band(0.0, 0.12, 1.0, 0.0005, 0.035, 2000.0 * p, 600.0 * p, 0.9, 1)
			s.band(0.0, 0.9, 1.0, 0.001, 0.3, 700.0 * p, 60.0 * p, 1.2, 0)
			s.tone(0.0, 0.9, 95.0 * p, 30.0 * p, 1.0, 0, 0.001, 0.3)
			s.tone(0.0, 1.2, 50.0 * p, 30.0 * p, 0.55, 0, 0.005, 0.45)
			s.room(1.0, 0.55, 0.22)
		&"energy_hit":  # impacto de ki: zumbido que cae, chisporroteo filtrado y golpe
			s.tone(0.0, 0.25, 1600.0 * p, 300.0 * p, 0.3, 3, 0.001, 0.06, 0.0, 0.5)
			s.band(0.0, 0.22, 0.5, 0.001, 0.07, 3500.0 * p, 700.0 * p, 3.0, 1)
			s.tone(0.0, 0.4, 120.0 * p, 45.0 * p, 0.85, 0, 0.001, 0.11)
			s.band(0.0, 0.35, 0.6, 0.001, 0.1, 700.0 * p, 120.0 * p, 1.0, 0)
			s.room(0.8, 0.5, 0.2)
		&"block":  # bloqueo: golpe sordo con un timbre metálico corto
			s.tone(0.0, 0.2, 180.0 * p, 90.0 * p, 0.7, 0, 0.001, 0.045)
			s.band(0.0, 0.3, 0.45, 0.0008, 0.07, 1900.0 * p, 1800.0 * p, 7.0, 1)
			s.band(0.0, 0.25, 0.3, 0.0008, 0.05, 3100.0 * p, 3000.0 * p, 7.0, 1)
			s.band(0.0, 0.06, 0.5, 0.0005, 0.015, 1500.0, 800.0, 0.9, 1)
			s.room(0.5, 0.45, 0.15)
		&"whoosh":  # el aire cortado por el golpe
			s.band(0.0, 0.28, 0.9, 0.06, 0.09, 450.0 * p, 2400.0 * p, 1.6, 1)
			s.room(0.4, 0.35, 0.1)
		&"whoosh_heavy":  # golpe cargado: el aire ruge antes del impacto
			s.band(0.0, 0.45, 1.0, 0.12, 0.15, 220.0 * p, 1300.0 * p, 1.3, 1)
			s.tone(0.0, 0.45, 70.0 * p, 120.0 * p, 0.25, 3, 0.12, 0.15, 0.0, 0.15)
			s.room(0.5, 0.4, 0.12)
		&"blast":  # disparo de ki: «fiuuu» brillante que cae y golpe
			s.tone(0.0, 0.26, 950.0 * p, 220.0 * p, 0.35, 3, 0.001, 0.08, 0.0, 0.4)
			s.band(0.0, 0.25, 0.6, 0.001, 0.08, 2600.0 * p, 500.0 * p, 2.5, 1)
			s.tone(0.0, 0.25, 100.0 * p, 45.0 * p, 0.6, 0, 0.002, 0.08)
			s.room(0.6, 0.45, 0.18)
		&"beam_charge":  # energía que sube y silba cada vez más aguda
			s.band(0.0, 1.8, 0.5, 0.9, 9.0, 200.0, 2600.0, 4.0, 1)
			for det in [0.996, 1.004]:
				s.tone(0.0, 1.8, 140.0 * det, 700.0 * det, 0.1, 3, 0.6, 9.0, 0.02, 0.3)
			s.tone(0.0, 1.8, 60.0, 200.0, 0.3, 0, 0.5, 9.0)
			s.room(0.8, 0.5, 0.18)
		&"beam_fire":  # rayo: estallido de salida y rugido continuo con chisporroteo
			s.band(0.0, 0.15, 0.8, 0.0008, 0.05, 2400.0, 600.0, 1.0, 1)
			s.tone(0.0, 0.45, 110.0, 34.0, 1.0, 0, 0.001, 0.16)
			s.band(0.02, 2.3, 0.8, 0.03, 1.4, 1100.0, 650.0, 2.0, 0)
			s.band(0.05, 2.2, 0.3, 0.08, 1.2, 1700.0, 1500.0, 5.0, 1)
			for det in [0.993, 1.007]:
				s.tone(0.02, 2.3, 82.0 * det, 66.0 * det, 0.16, 3, 0.04, 1.4, 0.02, 0.25)
			s.tone(0.0, 2.3, 48.0, 38.0, 0.55, 0, 0.03, 1.2)
			s.room(1.0, 0.5, 0.18)
		&"charge":  # aura que ruge (se encadena mientras se carga)
			s.band(0.0, 0.95, 0.7, 0.15, 0.6, 300.0 * p, 650.0 * p, 2.0, 1)
			s.band(0.0, 0.95, 0.6, 0.15, 0.6, 240.0 * p, 200.0 * p, 1.0, 0)
			s.tone(0.0, 0.95, 60.0 * p, 75.0 * p, 0.3, 3, 0.15, 0.6, 0.04, 0.15)
			s.room(0.7, 0.45, 0.15)
		&"dash":  # ráfaga de velocidad
			s.band(0.0, 0.25, 0.85, 0.02, 0.08, 600.0 * p, 3200.0 * p, 1.4, 1)
			s.tone(0.0, 0.14, 120.0, 55.0, 0.4, 0, 0.001, 0.04)
			s.room(0.45, 0.4, 0.12)
		&"teleport":  # «zip» espacial
			s.tone(0.0, 0.2, 400.0, 2600.0, 0.3, 0, 0.002, 0.07)
			s.band(0.03, 0.25, 0.3, 0.002, 0.08, 4500.0, 1500.0, 4.0, 1)
			s.tone(0.0, 0.14, 110.0, 60.0, 0.3, 0, 0.001, 0.04)
			s.room(0.8, 0.55, 0.25)
		&"transform":  # oleada de poder que sube y estalla al completarse (1,6 s)
			s.band(0.0, 1.6, 0.6, 1.4, 9.0, 150.0, 3000.0, 3.0, 1)
			for m in [45.0, 52.0, 57.0, 64.0, 69.0]:
				s.tone(0.05, 1.55, _hz(m) * 0.5, _hz(m), 0.07, 3, 1.2, 9.0, 0.01, 0.35)
			s.tone(0.0, 1.6, 40.0, 110.0, 0.3, 0, 1.2, 9.0)
			s.band(1.6, 1.3, 1.0, 0.002, 0.35, 1500.0, 80.0, 1.0, 0)
			s.tone(1.6, 1.0, 100.0, 30.0, 1.0, 0, 0.002, 0.3)
			for m in [57.0, 64.0, 69.0]:
				s.tone(1.6, 1.0, _hz(m), _hz(m), 0.12, 3, 0.005, 0.45, 0.008, 0.4)
			s.room(1.1, 0.55, 0.22)
		&"boom":  # explosión: crujido, rugido que se apaga y retumbe profundo
			s.band(0.0, 0.12, 0.55, 0.0008, 0.04, 1800.0 * p, 400.0 * p, 1.0, 1)
			s.band(0.0, 1.7, 1.0, 0.002, 0.45, 2500.0 * p, 70.0 * p, 0.9, 0)
			s.tone(0.0, 1.4, 80.0 * p, 26.0 * p, 1.0, 0, 0.002, 0.4)
			s.tone(0.0, 1.8, 45.0 * p, 30.0 * p, 0.5, 0, 0.005, 0.6)
			for k in 5:  # escombros que caen
				s.band(0.15 + k * 0.12 + s.rng.randf() * 0.05, 0.08, 0.18 * (1.0 - k / 6.0), 0.002, 0.025, 1300.0, 900.0, 2.0, 1)
			s.room(1.3, 0.55, 0.2)
		&"ko":  # golpe final: impacto, explosión y caída
			s.band(0.0, 0.1, 0.9, 0.0005, 0.03, 2200.0, 700.0, 0.9, 1)
			s.tone(0.0, 0.6, 110.0, 36.0, 1.0, 0, 0.001, 0.16)
			s.band(0.0, 1.8, 0.9, 0.002, 0.5, 2000.0, 60.0, 0.9, 0)
			s.tone(0.0, 1.5, 50.0, 28.0, 0.6, 0, 0.004, 0.5)
			s.tone(0.05, 1.6, 500.0, 80.0, 0.15, 3, 0.01, 0.6, 0.0, 0.3)
			s.room(1.2, 0.6, 0.25)
		&"announce":  # gong para los carteles
			s.band(0.0, 0.04, 0.5, 0.0008, 0.012, 1500.0, 900.0, 0.9, 1)
			s.band(0.0, 1.5, 0.35, 0.004, 0.55, 620.0, 600.0, 9.0, 1)
			for f in [220.0, 277.2, 330.0, 440.0]:
				s.tone(0.0, 1.5, f, f * 0.997, 0.08, 3, 0.008, 0.55, 0.003, 0.35)
			s.tone(0.0, 1.5, 110.0, 108.0, 0.35, 0, 0.004, 0.5)
			s.room(1.0, 0.6, 0.28)
		&"clash":  # choque de rayos: chisporroteo eléctrico y zumbido
			s.band(0.0, 0.5, 0.6, 0.002, 0.18, 2600.0 * p, 1800.0 * p, 3.0, 1)
			s.tone(0.0, 0.5, 1000.0 * p, 800.0 * p, 0.1, 3, 0.002, 0.18, 0.1, 0.5)
			s.tone(0.0, 0.5, 90.0, 70.0, 0.4, 0, 0.002, 0.2)
			s.room(0.7, 0.5, 0.18)
		&"rock":  # roca que estalla en pedazos
			s.band(0.0, 0.5, 0.9, 0.001, 0.12, 1500.0 * p, 200.0 * p, 1.0, 0)
			s.tone(0.0, 0.35, 110.0 * p, 45.0 * p, 0.6, 0, 0.001, 0.09)
			for k in 6:
				s.band(0.04 + k * 0.06 + s.rng.randf() * 0.03, 0.07, 0.3 * (1.0 - k / 7.0), 0.002, 0.02, 2000.0 - k * 150.0, 900.0, 2.0, 1)
			s.room(0.7, 0.5, 0.18)
		&"ui_click":
			s.tone(0.0, 0.07, 1500.0, 1100.0, 0.35, 0, 0.002, 0.018)
			s.tone(0.0, 0.05, 220.0, 140.0, 0.25, 0, 0.002, 0.012)
			s.room(0.3, 0.3, 0.08)
		&"ui_hover":
			s.tone(0.0, 0.05, 2200.0, 2400.0, 0.1, 0, 0.003, 0.01)
			s.room(0.3, 0.3, 0.08)
		&"ui_whoosh":  # barrido de las transiciones
			s.band(0.0, 0.5, 0.6, 0.15, 0.15, 300.0, 1600.0, 1.3, 1)
			s.room(0.7, 0.5, 0.18)
		&"victory":  # fanfarria de metales: llamada heroica, timbales y acorde final con platillo
			var calls := [[0.0, 67.0, 0.14], [0.15, 72.0, 0.14], [0.3, 76.0, 0.14], [0.45, 79.0, 0.45],
				[0.95, 76.0, 0.14], [1.1, 79.0, 0.18]]
			for c in calls:
				_brass(s, float(c[0]), float(c[1]), float(c[2]), 0.16)
			for m in [60.0, 64.0, 67.0, 72.0, 76.0]:
				_brass(s, 1.3, m, 2.0, 0.09)
			for t in [0.45, 1.3]:
				s.tone(t, 0.7, 98.0, 88.0, 0.7, 0, 0.002, 0.25)
				s.band(t, 0.3, 0.25, 0.002, 0.08, 400.0, 200.0, 1.0, 0)
			for k in 6:  # redoble del timbal antes del acorde
				s.tone(1.0 + k * 0.05, 0.12, 92.0, 86.0, 0.18 + k * 0.05, 0, 0.002, 0.06)
			s.band(1.3, 1.8, 0.35, 0.003, 0.7, 4500.0, 3500.0, 0.7, 1)
			s.room(1.1, 0.55, 0.25)
		&"defeat":  # trombón triste que baja («uah uah uah uaaah») sobre un grave sombrío
			var falls := [[0.0, 64.0, 0.42], [0.5, 63.0, 0.42], [1.0, 62.0, 0.42], [1.5, 61.0, 1.5]]
			for c in falls:
				var t0: float = c[0]
				var f := _hz(float(c[1]))
				var dur: float = c[2]
				var bend := 0.94 if c == falls[falls.size() - 1] else 1.0
				s.tone(t0, dur, f, f * bend, 0.16, 2, 0.06, dur * 2.0, 0.006, 0.12)
				s.tone(t0, dur, f * 0.5, f * 0.5 * bend, 0.12, 3, 0.06, dur * 2.0, 0.006, 0.3)
			s.tone(0.0, 3.0, _hz(40.0), _hz(40.0), 0.25, 0, 0.6, 3.0)
			s.tone(1.5, 1.2, 70.0, 40.0, 0.4, 0, 0.004, 0.4)
			s.room(1.1, 0.55, 0.25)
	return s


## Nota de metal (trompeta) para la fanfarria: sierra suave + octava baja triangular,
## con entrada breve y un leve vibrato.
func _brass(s: Synth, t: float, midi: float, dur: float, amp: float) -> void:
	var f := _hz(midi)
	s.tone(t, dur, f, f, amp, 2, 0.025, dur * 3.0, 0.004, 0.22)
	s.tone(t, dur, f * 0.5, f * 0.5, amp * 0.6, 3, 0.025, dur * 3.0, 0.004, 0.4)
	s.tone(t, dur, f * 1.003, f * 1.003, amp * 0.4, 2, 0.03, dur * 3.0, 0.004, 0.15)


## Tema de menú «Horizonte»: sereno y amplio en re menor (Rem–Sib–Fa–Do). Solo ondas
## suaves (senos y triángulos filtrados), notas que entran y se apagan despacio, sin ecos
## ni ruido: suena limpio también en altavoces de teléfono.
func _render_menu() -> Synth:
	var beat := 60.0 / 72.0
	var bars := 8
	var s := Synth.new(bars * 4 * beat, RATE, true, _cancel)
	s.fk = 22050.0 / RATE
	s.smooth = true
	var roots := [38, 34, 41, 36, 38, 34, 41, 36]
	var chords := [[62, 65, 69], [58, 62, 65], [60, 65, 69], [60, 64, 67],
		[62, 65, 69], [58, 62, 65], [60, 65, 69], [60, 64, 67]]
	for bar in bars:
		var t0 := bar * 4 * beat
		var chord: Array = chords[bar]
		# Colchón: cada nota en dos triángulos apenas desafinados (coro cálido).
		for m in chord:
			var f := _hz(float(m))
			s.tone(t0, 4.6 * beat, f * 1.002, f * 1.002, 0.03, 3, 1.1, 1.0e6, 0.0, 0.3)
			s.tone(t0, 4.6 * beat, f * 0.998, f * 0.998, 0.03, 3, 1.3, 1.0e6, 0.0, 0.3)
		# Bajo: seno profundo con la octava muy suave encima.
		var root := _hz(float(roots[bar]) + 12.0)
		s.tone(t0, 4.3 * beat, root, root, 0.2, 0, 0.12, 6.0)
		s.tone(t0, 4.3 * beat, root * 2.0, root * 2.0, 0.04, 0, 0.12, 6.0)
		# Arpegio de campanitas (seno + armónico breve), suave y en corcheas.
		var order := [0, 1, 2, 1, 0, 1, 2, 1]
		for e in 8:
			var f2 := _hz(float(chord[order[e]]) + 12.0)
			var amp := 0.05 if e % 2 == 0 else 0.035
			s.tone(t0 + e * beat * 0.5, 0.9, f2, f2, amp, 0, 0.006, 0.4)
			s.tone(t0 + e * beat * 0.5, 0.25, f2 * 2.0, f2 * 2.0, amp * 0.18, 0, 0.004, 0.08)
	# Melodía en la segunda mitad: seno con un vibrato leve.
	var melody := [
		[4, 0.0, 74, 2.0], [4, 2.0, 77, 1.0], [4, 3.0, 76, 1.0],
		[5, 0.0, 74, 2.0], [5, 2.0, 70, 2.0],
		[6, 0.0, 72, 1.5], [6, 1.5, 69, 0.5], [6, 2.0, 72, 1.0], [6, 3.0, 77, 1.0],
		[7, 0.0, 76, 3.0], [7, 3.0, 72, 1.0],
	]
	for n in melody:
		var t: float = (int(n[0]) * 4 + float(n[1])) * beat
		var f3 := _hz(float(n[2]))
		var length: float = float(n[3]) * beat
		s.tone(t, length * 1.1, f3, f3, 0.08, 0, 0.05, length * 2.5, 0.003)
		s.tone(t, length * 1.1, f3 * 2.0, f3 * 2.0, 0.012, 0, 0.05, length)
	s.widen()
	return s


## Sintetizador mínimo: mezcla osciladores, FM y ruido en un búfer mono; la
## reverberación de los efectos lo abre a estéreo (golpe al centro, sala a los lados).
class Synth:
	var rate: int
	var loop := false
	var buf := PackedFloat32Array()
	var buf_r := PackedFloat32Array()  # canal derecho (vacío = mono)
	var cancel: Array
	var rng := RandomNumberGenerator.new()
	var smooth := false  # apagado suave de las notas (solo música)
	var fk := 1.0  # escala de los filtros (la música se afinó a 22 kHz; a 44 kHz vale 0.5)

	func _init(seconds: float, sample_rate: int, looped: bool, cancel_flag: Array) -> void:
		rate = sample_rate
		loop = looped
		cancel = cancel_flag
		rng.seed = 7
		buf.resize(maxi(1, int(seconds * rate)))

	## Tono con barrido de frecuencia f0→f1, envolvente ataque/caída exponencial.
	## wave: 0 seno, 1 cuadrada, 2 sierra, 3 triángulo. soft < 1 = filtro paso bajo.
	func tone(at: float, dur: float, f0: float, f1: float, amp: float, wave := 0,
			attack := 0.004, decay := 1.0e6, vibrato := 0.0, soft := 1.0) -> void:
		if cancel[0]:
			return
		var size := buf.size()
		var start := int(at * rate)
		var n := int(dur * rate)
		if not loop:
			n = mini(n, size - start)
		if n <= 0:
			return
		var sweep := not is_equal_approx(f0, f1)
		var ratio := log(f1 / f0)
		var att := maxf(attack * rate, 1.0)
		var fall := exp(-1.0 / maxf(decay * rate, 1.0))
		var rel := maxf(0.008 * rate, 1.0)
		if smooth:  # música: la nota se apaga despacio (cortada en seco, cada compás «chasqueaba»)
			rel = clampf(n * 0.3, 0.02 * rate, 0.6 * rate)
		var vib := TAU * 5.5 / rate
		var inv_rate := 1.0 / rate
		# Bucle interno sin llamadas a funciones salvo sin(): es lo que más se repite.
		var phase := 0.0
		if soft < 1.0:
			soft *= fk
		var step := f0 * inv_rate
		var sweep_mul := exp(ratio / n) if sweep else 1.0  # barrido exponencial incremental
		var env := amp
		var y := 0.0
		var filtered := soft < 1.0
		var release_from := n - rel
		var idx := start
		for i in n:
			var inc := step
			if vibrato > 0.0:
				inc *= 1.0 + vibrato * sin(vib * i)
			step *= sweep_mul
			phase += inc
			if phase >= 1.0:
				phase -= 1.0
			var v: float
			if wave == 0:
				v = sin(TAU * phase)
			elif wave == 1:
				v = 0.6 if phase < 0.5 else -0.6
			elif wave == 2:
				v = (2.0 * phase - 1.0) * 0.7
			else:
				v = 4.0 * (phase - 0.5 if phase > 0.5 else 0.5 - phase) - 1.0
			if filtered:
				y += soft * (v - y)
				v = y
			env *= fall
			var shape := env
			if i < att:
				shape *= i / att
			if i > release_from:
				shape *= (n - i) / rel
			if idx >= size:
				idx -= size
			buf[idx] += v * shape
			idx += 1

	## Síntesis FM: portadora f0→f1 modulada por otra a `ratio` veces su frecuencia, con
	## índice idx0→idx1. Índice alto = timbre áspero y eléctrico (zaps, gruñidos de energía);
	## ratio 0.5 da un rugido grave con muchos armónicos.
	func fm(at: float, dur: float, f0: float, f1: float, ratio: float, idx0: float, idx1: float,
			amp: float, attack := 0.004, decay := 1.0e6, soft := 1.0) -> void:
		if cancel[0]:
			return
		var size := buf.size()
		var start := int(at * rate)
		var n := int(dur * rate)
		if not loop:
			n = mini(n, size - start)
		if n <= 0:
			return
		var att := maxf(attack * rate, 1.0)
		var fall := exp(-1.0 / maxf(decay * rate, 1.0))
		var rel := maxf(0.008 * rate, 1.0)
		if smooth:
			rel = clampf(n * 0.3, 0.02 * rate, 0.6 * rate)
		var step := f0 / rate
		var sweep_mul := exp(log(f1 / f0) / n)
		var index := idx0
		var didx := (idx1 - idx0) / n
		var pc := 0.0
		var pm := 0.0
		var env := amp
		var y := 0.0
		var filtered := soft < 1.0
		var release_from := n - rel
		var idx := start
		for i in n:
			pc += step
			if pc >= 1.0:
				pc -= 1.0
			pm += step * ratio
			if pm >= 1.0:
				pm -= floorf(pm)
			var v := sin(TAU * pc + index * sin(TAU * pm))
			index += didx
			step *= sweep_mul
			if filtered:
				y += soft * (v - y)
				v = y
			env *= fall
			var shape := env
			if i < att:
				shape *= i / att
			if i > release_from:
				shape *= (n - i) / rel
			if idx >= size:
				idx -= size
			buf[idx] += v * shape
			idx += 1

	## Chisporroteo: `count` chispazos breves y brillantes repartidos al azar en el tramo.
	func crackle(at: float, dur: float, count: int, amp: float, bright := 0.88) -> void:
		for k in count:
			var t := at + rng.randf() * dur
			noise(t, 0.01 + rng.randf() * 0.018, amp * (0.45 + 0.55 * rng.randf()), 0.0004, 0.005, bright, bright, 0.35)

	## Ruido filtrado: paso bajo que barre lp0→lp1 (0..1) y paso alto opcional.
	func noise(at: float, dur: float, amp: float, attack: float, decay: float,
			lp0: float, lp1: float, hp := 0.0) -> void:
		if cancel[0]:
			return
		var size := buf.size()
		var start := int(at * rate)
		var n := int(dur * rate)
		if not loop:
			n = mini(n, size - start)
		if n <= 0:
			return
		var att := maxf(attack * rate, 1.0)
		var fall := exp(-1.0 / maxf(decay * rate, 1.0))
		var rel := maxf(0.006 * rate, 1.0)
		lp0 = minf(lp0 * fk, 1.0)
		lp1 = minf(lp1 * fk, 1.0)
		hp *= fk
		# Filtro y compensación de volumen interpolados de forma incremental.
		var a := lp0
		var da := (lp1 - lp0) / n
		var norm := 1.0 / sqrt(lp0 / (2.0 - lp0))  # mismo volumen sea cual sea el filtro
		var dnorm := (1.0 / sqrt(lp1 / (2.0 - lp1)) - norm) / n
		var env := amp
		var y := 0.0
		var z := 0.0
		var high := hp > 0.0
		var release_from := n - rel
		var idx := start
		for i in n:
			y += a * (rng.randf() * 2.0 - 1.0 - y)
			a += da
			var v := y * norm
			norm += dnorm
			if high:
				z += hp * (v - z)
				v -= z
			env *= fall
			var shape := env
			if i < att:
				shape *= i / att
			if i > release_from:
				shape *= (n - i) / rel
			if idx >= size:
				idx -= size
			buf[idx] += v * shape
			idx += 1

	## Ruido por un filtro resonante (variable de estado): kind 0 paso bajo, 1 paso banda,
	## 2 paso alto. La frecuencia barre f0→f1 (Hz) y q la resonancia. Es lo que da cuerpo
	## realista: el «paf» de un golpe (banda media), el aire de un barrido (banda que sube),
	## el rugido de una explosión (paso bajo que se cierra).
	func band(at: float, dur: float, amp: float, attack: float, decay: float,
			f0: float, f1: float, q := 0.8, kind := 1) -> void:
		if cancel[0]:
			return
		var size := buf.size()
		var start := int(at * rate)
		var n := int(dur * rate)
		if not loop:
			n = mini(n, size - start)
		if n <= 0:
			return
		var att := maxf(attack * rate, 1.0)
		var fall := exp(-1.0 / maxf(decay * rate, 1.0))
		var rel := clampf(n * 0.3, 0.01 * rate, 0.5 * rate)
		var top := rate / 6.5  # límite de estabilidad del filtro
		var fc := minf(f0, top)
		var fmul := exp(log(minf(f1, top) / fc) / n)
		var damp := 1.0 / maxf(q, 0.5)
		var low := 0.0
		var mid := 0.0
		var env := amp
		var idx := start
		var release_from := n - rel
		for i in n:
			var f := 2.0 * sin(PI * fc / rate)
			var x := rng.randf() * 2.0 - 1.0
			low += f * mid
			var high := x - low - damp * mid
			mid += f * high
			var v: float
			if kind == 0:
				v = low
			elif kind == 1:
				v = mid * damp
			else:
				v = high
			# Compensa la energía: un filtro estrecho o grave deja pasar menos ruido.
			var width := fc * (damp if kind == 1 else 1.0)
			v *= minf(sqrt(0.25 * rate / maxf(width, 20.0)), 12.0) * 0.35
			fc *= fmul
			env *= fall
			var shape := env
			if i < att:
				shape *= i / att
			if i > release_from:
				shape *= (n - i) / rel
			if idx >= size:
				idx -= size
			buf[idx] += v * shape
			idx += 1

	## Saturación suave: normaliza y comprime los picos para dar pegada y presencia
	## (más volumen percibido y armónicos, sin distorsión áspera).
	func drive(amount: float) -> void:
		var peak := 0.0001
		for v in buf:
			if v > peak:
				peak = v
			elif -v > peak:
				peak = -v
		var k := amount / peak
		for i in buf.size():
			var x := buf[i] * k
			buf[i] = x / (1.0 + (x if x > 0.0 else -x))

	## Reverberación (cuatro filtros peine en paralelo por canal, estilo Schroeder).
	## Cada canal usa retardos distintos: la sala suena ancha y envolvente en estéreo
	## mientras el golpe seco queda al centro, con todo su peso.
	## size escala la sala; decay es la realimentación; mix, la mezcla del eco.
	func room(size: float, decay: float, mix: float) -> void:
		var n := buf.size()
		var g := mix * 0.25
		var wet_l := _combs(PackedFloat32Array([29.7, 37.1, 41.1, 43.7]), size, decay)
		if loop:
			for i in n:
				buf[i] += wet_l[i] * g
			return
		var wet_r := _combs(PackedFloat32Array([31.3, 35.9, 42.7, 47.3]), size, decay)
		buf_r = buf.duplicate()
		for i in n:
			buf[i] += wet_l[i] * g
			buf_r[i] += wet_r[i] * g

	func _combs(delays_ms: PackedFloat32Array, size: float, decay: float) -> PackedFloat32Array:
		var n := buf.size()
		var wet := PackedFloat32Array()
		wet.resize(n)
		var comb := PackedFloat32Array()
		comb.resize(n)
		for ms in delays_ms:
			if cancel[0]:
				return wet
			var d := maxi(1, int(ms * 0.001 * size * rate))
			for i in n:
				var v := buf[i]
				if i >= d:
					v += comb[i - d] * decay
				comb[i] = v
				wet[i] += v
		return wet

	## Estéreo limpio para la música: cada oído oye el mismo sonido con un retardo mínimo
	## distinto (efecto Haas, sin eco audible ni cola) y el bucle sigue sin costuras.
	func widen() -> void:
		var size := buf.size()
		var dl := int(0.007 * rate)
		var dr := int(0.013 * rate)
		var left := PackedFloat32Array()
		left.resize(size)
		buf_r = PackedFloat32Array()
		buf_r.resize(size)
		for i in size:
			left[i] = buf[i] * 0.78 + buf[(i - dl + size) % size] * 0.3
			buf_r[i] = buf[i] * 0.78 + buf[(i - dr + size) % size] * 0.3
		buf = left

	## Eco simple (en bucle, la cola vuelve al principio sin cortes).
	func echo(delay: float, feedback: float) -> void:
		var size := buf.size()
		var d := int(delay * rate)
		for i in size:
			var j := i - d
			if j < 0:
				if not loop:
					continue
				j += size
			buf[i] += buf[j] * feedback

	func to_stream(level: float) -> AudioStreamWAV:
		var stereo := buf_r.size() == buf.size()
		var peak := 0.0001
		for v in buf:
			peak = maxf(peak, absf(v))
		if stereo:
			for v in buf_r:
				peak = maxf(peak, absf(v))
		var gain := level / peak
		var data := PackedByteArray()
		var frame := 4 if stereo else 2
		data.resize(buf.size() * frame)
		for i in buf.size():
			var v := clampf(buf[i] * gain, -1.0, 1.0)
			v = v * (1.5 - 0.5 * v * v)  # saturación suave
			data.encode_s16(i * frame, int(v * 32000.0))
			if stereo:
				var r := clampf(buf_r[i] * gain, -1.0, 1.0)
				r = r * (1.5 - 0.5 * r * r)
				data.encode_s16(i * 4 + 2, int(r * 32000.0))
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = rate
		stream.stereo = stereo
		stream.data = data
		if loop:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = buf.size()
		return stream
