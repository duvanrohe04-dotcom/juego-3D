class_name BattleManager
extends Node
## Árbitro de la pelea: cuenta regresiva, choques de rayos, KO,
## cámara lenta / hit-stop y teclas de menú (reiniciar, mundo, personaje).

const CLASH_MIN_OPPOSITION := -0.6
const PROFILE_SCENE := "res://ui/account/profile_screen.tscn"
const STAGE_SELECT_SCENE := "res://ui/campaign/stage_select.tscn"

var fighters: Array[Fighter] = []
var _over := false
var _player_won := false
var _slow_motion := false


func _ready() -> void:
	GameEvents.fighter_ko.connect(_on_fighter_ko)
	GameEvents.hit_stop.connect(_on_hit_stop)


func start(player: Fighter, rival: Fighter) -> void:
	fighters = [player, rival]
	Audio.play_music(&"")  # en la pelea, sin música: solo los golpes y el escenario
	for fighter in fighters:
		fighter.controls_enabled = false
	var stage := GameSession.get_stage()
	if stage:
		if stage.is_boss:
			GameEvents.announce.emit("¡JEFE! · NIVEL %d\n%s" % [GameSession.stage_index + 1, stage.display_name.to_upper()], Color(0.85, 0.5, 1.0))
		else:
			GameEvents.announce.emit("NIVEL %d\n%s" % [GameSession.stage_index + 1, stage.display_name.to_upper()], Color(1.0, 0.8, 0.25))
		await get_tree().create_timer(1.6).timeout
	GameEvents.announce.emit("¡PREPÁRATE!", Color(1, 1, 1))
	await get_tree().create_timer(1.4).timeout
	GameEvents.announce.emit("¡A PELEAR!", Color(1.0, 0.8, 0.25))
	for fighter in fighters:
		fighter.controls_enabled = true


func _physics_process(_delta: float) -> void:
	_detect_beam_clashes()


func _detect_beam_clashes() -> void:
	var beams := get_tree().get_nodes_in_group(&"beams")
	for i in beams.size():
		for j in range(i + 1, beams.size()):
			var a := beams[i] as Beam
			var b := beams[j] as Beam
			if a == null or b == null or a.clashing or b.clashing or not a.active or not b.active:
				continue
			if a.owner_fighter == b.owner_fighter:
				continue
			if a.direction.dot(b.direction) > CLASH_MIN_OPPOSITION:
				continue
			var gap := a.global_position.distance_to(b.global_position)
			if a.length + b.length >= gap - 1.0:
				var clash := BeamClash.new()
				get_parent().add_child(clash)
				clash.start(a, b)


func _on_fighter_ko(fighter: Node) -> void:
	if _over:
		return
	_over = true
	var loser := fighter as Fighter
	var winner: Fighter = loser.opponent
	_player_won = winner.controller is PlayerController
	Audio.stinger(_player_won)
	for f in fighters:
		f.controls_enabled = false
	GameEvents.announce.emit("¡%s GANA!" % winner.data.display_name.to_upper(), winner.data.aura_color.lightened(0.3))
	_slow_motion = true
	Engine.time_scale = 0.3
	await get_tree().create_timer(1.6, true, false, true).timeout
	Engine.time_scale = 1.0
	_slow_motion = false
	# En táctil el panel de resultado y los botones grandes de abajo ya lo dicen todo:
	# este aviso (que nombra teclas) taparía los botones.
	var touch := Platform.is_touch()
	if not GameSession.is_stage_mode():
		GameEvents.prompt.emit("" if touch else "R: revancha  ·  Tab: otro mundo  ·  1-5: otro luchador  ·  Esc: perfil", Color(1, 1, 1))
	elif not _player_won:
		GameEvents.prompt.emit("" if touch else "NIVEL FALLIDO\nR: reintentar  ·  Esc: niveles", Color(1.0, 0.45, 0.4))
	elif GameSession.has_next_stage():
		GameEvents.prompt.emit("" if touch else "¡NIVEL SUPERADO!\nEnter: siguiente nivel  ·  R: repetir  ·  Esc: niveles", Color(0.45, 1.0, 0.55))
	else:
		GameEvents.prompt.emit("¡HAS DERROTADO A %s, %s!\nModo Niveles completado%s" % [
			GameSession.get_stage().rival.display_name.to_upper(), GameSession.get_stage().rival.title.to_upper(),
			"" if touch else "  ·  Esc: niveles"], Color(1.0, 0.8, 0.25))


func _on_hit_stop(duration: float) -> void:
	if _slow_motion:
		return
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration, true, false, true).timeout
	if not _slow_motion:
		Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_R:
			_reload()
		KEY_TAB:
			if not GameSession.is_stage_mode():  # en un nivel el mundo es fijo
				GameSession.next_world()
				_reload()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			if key.physical_keycode - KEY_1 < GameSession.ROSTER.size():
				GameSession.select_player(key.physical_keycode - KEY_1)
				_reload()
		KEY_ENTER, KEY_KP_ENTER:
			if _over and _player_won and GameSession.has_next_stage():
				GameSession.start_stage(GameSession.stage_index + 1)
				_reload()
		KEY_ESCAPE:
			if _over:
				Engine.time_scale = 1.0
				Transition.go(STAGE_SELECT_SCENE if GameSession.is_stage_mode() else PROFILE_SCENE)
			else:
				# En plena pelea, Esc pausa (el menú ofrece continuar, reiniciar o salir).
				get_viewport().set_input_as_handled()
				GameEvents.pause_requested.emit()


func _reload() -> void:
	Engine.time_scale = 1.0
	Transition.reload()
