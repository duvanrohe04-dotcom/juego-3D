extends Node3D
## Escena principal: arma la batalla (mundo, luchadores, cámara, HUD y árbitro).

const SPAWN_DISTANCE := 14.0


func _ready() -> void:
	Engine.time_scale = 1.0
	# Opciones de desarrollo: godot --path . -- --demo --world=1 --player=2 --stage=3 --capture=ruta.png --capture-time=6
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--world="):
			GameSession.world_index = clampi(arg.trim_prefix("--world=").to_int(), 0, GameSession.WORLDS.size() - 1)
		elif arg.begins_with("--player="):
			GameSession.select_player(arg.trim_prefix("--player=").to_int())
		elif arg.begins_with("--stage="):  # 1..20: juega ese nivel del Modo Niveles
			GameSession.start_stage(arg.trim_prefix("--stage=").to_int() - 1)
	var world := GameSession.get_world_data()

	var arena := Arena.new()
	arena.name = "Arena"
	add_child(arena)
	arena.build(world)

	var player_controller: FighterController = AIController.new() if "--demo" in args else PlayerController.new()
	var player := _spawn_fighter(GameSession.get_player_data(), player_controller, Vector3(0, 0, SPAWN_DISTANCE))
	var rival := _spawn_fighter(GameSession.get_rival_data(), GameSession.make_rival_controller(), Vector3(0, 0, -SPAWN_DISTANCE))
	player.opponent = rival
	rival.opponent = player

	# Dinámicas del nivel (jefes con fases, regeneración, peligros del escenario...).
	var stage := GameSession.get_stage()
	if stage and stage.has_dynamics():
		var director := StageDirector.new()
		director.name = "StageDirector"
		add_child(director)
		director.setup(stage, player, rival)

	var camera := FightCamera.new()
	add_child(camera)
	camera.follow(player)

	var hud := BattleHUD.new()
	add_child(hud)
	hud.setup(player, rival, world)

	add_child(TouchControls.new())  # se muestran solos en móvil o al tocar la pantalla
	# En un teléfono, HUD y botones más grandes para leerse y pulsarse bien.
	get_tree().root.content_scale_factor = Platform.ui_scale() if Platform.wants_touch_controls() else 1.0

	var battle := BattleManager.new()
	battle.name = "BattleManager"
	add_child(battle)
	battle.start(player, rival)
	_handle_capture(args)
	_handle_bench(args)
	if "--pause-test" in args:  # abre el menú de pausa a los 3 s (para capturas)
		await get_tree().create_timer(3.0).timeout
		GameEvents.pause_requested.emit()
	if "--ko-test" in args:  # el rival cae a los 3 s: pantalla de resultado (para capturas)
		await get_tree().create_timer(3.0).timeout
		rival.force_knock_out()


func _exit_tree() -> void:
	# Los menús están diseñados a escala normal.
	get_tree().root.content_scale_factor = 1.0


## Mide el rendimiento sin vsync y lo imprime (para pruebas): --bench=segundos
func _handle_bench(args: PackedStringArray) -> void:
	var seconds := 0.0
	for arg in args:
		if arg.begins_with("--bench="):
			seconds = arg.trim_prefix("--bench=").to_float()
	if seconds <= 0.0:
		return
	print("BENCH carga: %d ms" % Time.get_ticks_msec())
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await get_tree().create_timer(1.5).timeout  # deja que arranque la pelea
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var gpu := 0.0
	var cpu_render := 0.0
	var logic := 0.0
	var physics := 0.0
	var frames := 0
	var worst := 0.0
	var draws := 0.0
	var prims := 0.0
	var objs := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < int(seconds * 1000000.0):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu_render += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		logic += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var elapsed := (Time.get_ticks_usec() - start) / 1000000.0
	print("BENCH gpu: %.1f ms  cpu render: %.1f ms  proceso: %.1f ms  fisica: %.1f ms" % [gpu / frames, cpu_render / frames, logic / frames, physics / frames])
	print("BENCH fps: %.1f  frame: %.2f ms  peor: %.1f ms  draw calls: %d  triangulos: %d  objetos: %d  vram: %.0f MB" % [
		frames / elapsed, elapsed * 1000.0 / frames, worst, draws / frames, prims / frames, objs / frames,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	get_tree().quit()


## Guarda una captura de pantalla tras unos segundos y cierra (para pruebas).
func _handle_capture(args: PackedStringArray) -> void:
	var path := ""
	var delay := 6.0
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


func _spawn_fighter(character: CharacterData, controller: FighterController, spawn_position: Vector3) -> Fighter:
	var fighter := Fighter.new()
	fighter.name = character.display_name
	fighter.setup(character, controller)
	add_child(fighter)
	fighter.global_position = spawn_position
	return fighter
