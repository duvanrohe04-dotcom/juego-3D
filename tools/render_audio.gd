extends SceneTree
## Genera TODOS los sonidos y la música del juego como archivos .wav en res://audio/.
## El juego los carga ya hechos (antes los sintetizaba al abrir: 4+ s en una PC y mucho
## más en un teléfono, y en la web congelaba la pantalla de carga).
##
## Volver a generarlos tras cambiar el diseño de un sonido en core/audio.gd:
##   godot --headless --path . -s tools/render_audio.gd
## Después, en el editor, ya quedan importados (los .import fijan la compresión QOA).

const OUT := "res://audio"


func _initialize() -> void:
	var audio: Node = root.get_node("Audio")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "/sfx"))
	var count := 0
	for sound in audio.SFX:
		var info: Array = audio.SFX[sound]
		for v in int(info[2]):
			var stream: AudioStreamWAV = audio._build_sfx(sound, v).to_stream(float(info[1]))
			ResourceSaver.save(stream, "%s/sfx/%s_%d.res" % [OUT, sound, v])  # sin QOA (con pérdida)
			count += 1
	var menu: AudioStreamWAV = audio._render_menu().to_stream(0.7)
	# La música se guarda como recurso .res (PCM sin comprimir): un .wav se importaría como
	# QOA (con pérdida) y la música sonaría granulada.
	ResourceSaver.save(menu, OUT + "/menu.res")
	var battle: AudioStreamWAV = audio._render_battle().to_stream(0.75)
	ResourceSaver.save(battle, OUT + "/battle.res")
	print("Audio generado: %d efectos + 2 músicas en %s" % [count, OUT])
	quit()
