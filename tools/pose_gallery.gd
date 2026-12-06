extends Node3D
## Galería de poses (herramienta de desarrollo): muestra luchadores en varias poses a la
## vez para revisar el diseño y la animación sin tener que jugar.
##   godot --path . res://tools/pose_gallery.tscn -- --chars=0,1,2 --poses=guard,run,fly
## Opciones: --chars=all · --poses=all · --world=0..2 · --zoom=1.5 · --at=0.5 (fase de los
## golpes, de 0 a 1) · --turn=90 (girarlos, en grados) · --capture=ruta.png --capture-time=4 (guarda una captura y cierra).

const CHARACTERS := [
	"res://characters/data/heroes/kairo.tres",
	"res://characters/data/heroes/vexa.tres",
	"res://characters/data/heroes/brann.tres",
	"res://characters/data/enemies/rook.tres",
	"res://characters/data/enemies/nyra.tres",
	"res://characters/data/enemies/ozrik.tres",
	"res://characters/data/enemies/malvek.tres",
]
const ALL_POSES := [
	"guard", "run", "strafe", "back", "hover", "fly", "dash", "blast",
	"jab", "uppercut", "kick", "hammer", "roundhouse", "block", "charge",
	"beam_charge", "beam_fire", "transform", "hit", "knockback", "ko", "victory", "salute",
]
const AIR_POSES := ["hover", "fly", "dash", "knockback"]

var _entries: Array = []
var _at := -1.0
var _time := 0.0
var _hit_timer := 0.0


func _ready() -> void:
	var chars: Array = [0]
	var poses: Array = ["guard", "run", "hover", "fly", "jab", "victory"]
	var world := 0
	var zoom := 1.0
	var turn := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--chars="):
			var value := arg.trim_prefix("--chars=")
			chars = range(CHARACTERS.size()) if value == "all" else Array(value.split(",")).map(func(x: String) -> int: return x.to_int())
		elif arg.begins_with("--poses="):
			var value := arg.trim_prefix("--poses=")
			poses = ALL_POSES if value == "all" else Array(value.split(","))
		elif arg.begins_with("--world="):
			world = arg.trim_prefix("--world=").to_int()
		elif arg.begins_with("--zoom="):
			zoom = arg.trim_prefix("--zoom=").to_float()
		elif arg.begins_with("--turn="):
			turn = deg_to_rad(arg.trim_prefix("--turn=").to_float())
		elif arg.begins_with("--at="):
			_at = arg.trim_prefix("--at=").to_float()

	var arena := Arena.new()
	add_child(arena)
	arena.build(load(GameSession.WORLDS[clampi(world, 0, GameSession.WORLDS.size() - 1)]))
	arena.clear_zone(Rect2(-40.0, -30.0, 80.0, 50.0))
	arena.clear_flora(Rect2(-40.0, -30.0, 80.0, 50.0))
	arena.set_emblem(0.0)

	var spacing := 2.3
	var columns := poses.size()
	for row in chars.size():
		for column in columns:
			var pose: String = poses[column]
			var fighter := Fighter.new()
			fighter.setup(load(CHARACTERS[chars[row]]), FighterController.new())
			add_child(fighter)
			fighter.set_physics_process(false)
			fighter.position = Vector3((column - (columns - 1) * 0.5) * spacing, 1.3 if pose in AIR_POSES else 0.0, -row * 3.2)
			fighter.rotation.y = PI + turn  # de frente a la cámara (--turn=90 para verlo de lado)
			if pose in ["victory", "salute"]:
				fighter.model.showcase = pose
			_entries.append([fighter, pose])
			var label := Label3D.new()
			label.text = pose
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.font_size = 40
			label.pixel_size = 0.005
			label.outline_size = 10
			label.position = Vector3(fighter.position.x, 3.0, fighter.position.z)
			add_child(label)

	var camera := Camera3D.new()
	camera.fov = 38.0
	var width := columns * spacing
	var depth := (chars.size() - 1) * 3.2
	var distance := maxf(4.8, width * 1.25 + depth * 0.4) / zoom
	camera.position = Vector3(0.0, 1.6 + depth * 0.25, distance)
	add_child(camera)
	camera.look_at(Vector3(0.0, 1.15, -depth * 0.5))
	camera.make_current()
	_handle_capture()


func _process(delta: float) -> void:
	_time += delta
	_hit_timer -= delta
	var hit_now := _hit_timer <= 0.0
	if hit_now:
		_hit_timer = 1.3
	for entry in _entries:
		var fighter: Fighter = entry[0]
		var pose: String = entry[1]
		_set_state(fighter, pose, hit_now)
		fighter.model.animate(delta, fighter)


func _set_state(f: Fighter, pose: String, hit_now: bool) -> void:
	var forward := f.global_basis * Vector3.FORWARD
	f.flying = pose in AIR_POSES
	f.velocity = Vector3.ZERO
	f.state = Fighter.State.NORMAL
	f.blast_anim_time = 0.0
	f._dash_timer = 0.0
	match pose:
		"run":
			f.velocity = forward * f.data.ground_speed
		"strafe":
			f.velocity = f.global_basis * Vector3.RIGHT * f.data.ground_speed
		"back":
			f.velocity = -forward * f.data.ground_speed * 0.8
		"fly":
			f.velocity = forward * f.data.fly_speed
		"dash":
			f._dash_timer = 1.0
			f.velocity = forward * f.data.dash_speed
		"blast":
			f.blast_anim_time = 0.1
			f.blast_hand = int(_time * 7.0) % 2
		"jab", "uppercut", "kick", "hammer", "roundhouse":
			f.state = Fighter.State.ATTACK
			f.attack_kind = {"hammer": "finisher", "roundhouse": "heavy"}.get(pose, "light")
			f.combo_step = {"jab": 1, "uppercut": 2, "kick": 3}.get(pose, 0)
			var duration: float = Fighter.ATTACKS[f.attack_kind]["duration"]
			f.state_time = duration * _at if _at >= 0.0 else minf(fmod(_time, duration + 0.5), duration)
		"block":
			f.state = Fighter.State.BLOCK
		"charge":
			f.state = Fighter.State.CHARGE
		"beam_charge":
			f.state = Fighter.State.BEAM_CHARGE
			f.state_time = 1.0
		"beam_fire":
			f.state = Fighter.State.BEAM_FIRE
		"transform":
			f.state = Fighter.State.TRANSFORMING
			f.state_time = 1.0
		"hit":
			f.state = Fighter.State.HITSTUN
			if hit_now:
				f.model.react(false, false)
		"knockback":
			f.state = Fighter.State.KNOCKBACK
		"ko":
			f.state = Fighter.State.KO


func _handle_capture() -> void:
	var path := ""
	var delay := 4.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			path = arg.trim_prefix("--capture=")
		elif arg.begins_with("--capture-time="):
			delay = arg.trim_prefix("--capture-time=").to_float()
	if path.is_empty():
		return
	await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()
