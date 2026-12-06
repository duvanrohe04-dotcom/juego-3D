class_name WorldEvents
extends Node3D
## Sucesos del mundo: la arena está viva y reacciona a la pelea. Cada mundo tiene el suyo
## (géiseres de lava, grietas de hielo, esporas, torbellinos de arena, pilares de luz,
## grietas del vacío, cometas...). Avisan antes con un círculo brillante en el suelo y
## ocurren cada pocos segundos; los ataques grandes (ondas de choque) los provocan cerca
## de los luchadores. Son solo visuales y baratos: ningún suceso hace daño.

const MIN_RADIUS := 34.0
const MAX_RADIUS := 78.0

var _arena: Node3D
var _kind := ""
var _color := Color.WHITE
var _rng := RandomNumberGenerator.new()
var _timer := 4.0
var _fast := false
var _react_cooldown := 0.0


func setup(arena: Node3D, world: WorldData) -> void:
	_arena = arena
	_kind = world.resource_path.get_file().get_basename()
	_color = world.accent_color
	_rng.seed = world.random_seed + 77
	_timer = _rng.randf_range(2.5, 5.0)
	_fast = "--events-fast" in OS.get_cmdline_user_args()  # pruebas: sucesos seguidos y cerca
	if _fast:
		_timer = 1.0


func _process(delta: float) -> void:
	_react_cooldown = maxf(0.0, _react_cooldown - delta)
	_timer -= delta
	if _timer > 0.0:
		return
	var every := 1.4 if Platform.is_mobile() else 1.0  # en el teléfono, un poco más espaciados
	_timer = _rng.randf_range(5.0, 10.0) * every
	if _fast:
		_timer = 2.5
	_spawn(_random_spot())


## Un ataque grande hace que el mundo responda cerca de los luchadores.
func react(pos: Vector3, strength: float) -> void:
	if _react_cooldown > 0.0 or strength < 0.5:
		return
	_react_cooldown = 3.0
	_timer = maxf(_timer, 2.0)
	var angle := _rng.randf() * TAU
	var spot := pos + Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(16.0, 26.0)
	spot.y = 0.0
	_spawn(spot)


func _random_spot() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if _fast and camera:  # pruebas: justo delante de la cámara
		var forward := -camera.global_transform.basis.z
		forward.y = 0.0
		var side := forward.cross(Vector3.UP)
		return camera.global_position * Vector3(1, 0, 1) + forward.normalized() * 22.0 + side * _rng.randf_range(-8.0, 8.0)
	var angle := _rng.randf() * TAU
	var radius := _rng.randf_range(16.0, 24.0) if _fast else _rng.randf_range(MIN_RADIUS, MAX_RADIUS)
	return Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)


func _spawn(spot: Vector3) -> void:
	match _kind:
		"scarlet_crater":
			_telegraph(spot, Color(1.0, 0.45, 0.1), 5.0, 1.1, _geyser)
		"frost_glacier":
			_telegraph(spot, Color(0.6, 0.9, 1.0), 4.0, 0.9, _ice_burst)
		"jade_jungle":
			_telegraph(spot, Color(0.55, 1.0, 0.5), 5.0, 1.0, _spore_bloom)
		"golden_ruins":
			_telegraph(spot, Color(1.0, 0.8, 0.4), 4.0, 0.8, _sand_devil)
		"celestial_sanctum":
			_telegraph(spot, Color(1.0, 0.95, 0.7), 6.0, 1.0, _light_pillar)
		"void_abyss":
			_telegraph(spot, Color(0.8, 0.3, 1.0), 6.0, 1.2, _void_rift)
		"star_nebula":
			_comet()
		_:
			_telegraph(spot, _color, 4.0, 0.9, _crystal_pulse)


## Círculo brillante en el suelo que crece y avisa; al terminar llama a `then`.
func _telegraph(spot: Vector3, color: Color, radius: float, wait: float, then: Callable) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = spot + Vector3.UP * 0.15
	holder.scale = Vector3(radius * 0.4, 1.0, radius * 0.4)
	var disc := MeshInstance3D.new()
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.5
	disc_mesh.bottom_radius = 0.5
	disc_mesh.height = 0.02
	disc_mesh.radial_segments = 32
	disc_mesh.rings = 1
	disc.mesh = disc_mesh
	var disc_mat := Effects.glow_material(color, 1.5, 0.0)
	disc.material_override = disc_mat
	var edge := MeshInstance3D.new()
	var edge_mesh := TorusMesh.new()
	edge_mesh.inner_radius = 0.47
	edge_mesh.outer_radius = 0.5
	edge_mesh.rings = 32
	edge_mesh.ring_segments = 4
	edge.mesh = edge_mesh
	edge.scale = Vector3(1.0, 0.2, 1.0)
	var edge_mat := Effects.glow_material(color.lightened(0.3), 4.0, 0.0)
	edge.material_override = edge_mat
	for part in [disc, edge]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(part)
	var tween := holder.create_tween().set_parallel(true)
	tween.tween_property(disc_mat, "albedo_color:a", 0.35, wait)
	tween.tween_property(edge_mat, "albedo_color:a", 0.9, wait)
	tween.tween_property(holder, "scale", Vector3(radius * 2.2, 1.0, radius * 2.2), wait)
	tween.chain().tween_callback(func() -> void:
		then.call(spot, color))
	tween.chain().tween_property(disc_mat, "albedo_color:a", 0.0, 0.6)
	tween.parallel().tween_property(edge_mat, "albedo_color:a", 0.0, 0.6)
	tween.chain().tween_callback(holder.queue_free)

func _rumble(spot: Vector3, strength: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var near := 1.0 - clampf(camera.global_position.distance_to(spot) / 110.0, 0.0, 1.0)
	if near > 0.15:
		GameEvents.camera_shake.emit(strength * near, 0.5)
		Audio.play(&"boom", -22.0 + near * 8.0)


func _geyser(spot: Vector3, color: Color) -> void:
	Effects.sparks(self, spot + Vector3.UP * 0.5, color, 34, 20.0)
	Effects.burst(self, spot + Vector3.UP * 3.0, color, 2.6, 0.6)
	Effects.puff(self, spot + Vector3.UP * 1.0, 3.0)
	Effects.dust(self, spot, 5.0)
	if _arena.has_method("add_scar"):
		_arena.add_scar(spot, 3.6, color, 1.0)  # el suelo queda marcado y brasa un rato
	_rumble(spot, 0.35)


func _ice_burst(spot: Vector3, color: Color) -> void:
	Effects.sparks(self, spot + Vector3.UP * 0.4, color, 30, 14.0)
	Effects.shockwave(self, spot + Vector3.UP * 0.3, color, 6.0)
	Effects.puff(self, spot + Vector3.UP * 0.8, 2.5)
	_rumble(spot, 0.2)


func _spore_bloom(spot: Vector3, color: Color) -> void:
	for i in 3:
		var at := spot + Vector3(_rng.randf_range(-2.5, 2.5), 0.4 + i * 0.9, _rng.randf_range(-2.5, 2.5))
		Effects.sparks(self, at, color, 16, 3.5)
		Effects.burst(self, at + Vector3.UP, color.lerp(Color(1.0, 0.9, 0.4), 0.5), 1.6, 0.9)
	Effects.puff(self, spot + Vector3.UP * 0.6, 3.0)


func _sand_devil(spot: Vector3, color: Color) -> void:
	# Torbellino: avanza unos metros levantando polvo.
	var heading := Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized()
	for i in 6:
		var at := spot + heading * (i * 3.0)
		get_tree().create_timer(i * 0.22).timeout.connect(func() -> void:
			if is_inside_tree():
				Effects.dust(self, at, 4.5)
				Effects.puff(self, at + Vector3.UP * 1.5, 2.6)
				Effects.sparks(self, at + Vector3.UP, color, 8, 6.0))
	_rumble(spot, 0.15)


func _light_pillar(spot: Vector3, color: Color) -> void:
	var pillar := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.4
	mesh.bottom_radius = 2.2
	mesh.height = 90.0
	mesh.radial_segments = 14
	mesh.rings = 1
	pillar.mesh = mesh
	var mat := Effects.glow_material(color, 3.0, 0.5)
	pillar.material_override = mat
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pillar)
	pillar.global_position = spot + Vector3.UP * 45.0
	pillar.scale = Vector3(0.1, 1.0, 0.1)
	var tween := pillar.create_tween()
	tween.tween_property(pillar, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.9)
	tween.set_parallel(true)
	tween.tween_property(pillar, "scale", Vector3(0.05, 1.0, 0.05), 1.2)
	tween.tween_property(mat, "albedo_color:a", 0.0, 1.2)
	tween.chain().tween_callback(pillar.queue_free)
	Effects.sparks(self, spot + Vector3.UP * 0.5, color, 26, 9.0)
	Effects.shockwave(self, spot + Vector3.UP * 0.3, color, 7.0)
	_rumble(spot, 0.2)


func _void_rift(spot: Vector3, color: Color) -> void:
	Effects.burst(self, spot + Vector3.UP * 4.0, color, 5.0, 0.8)
	Effects.shockwave(self, spot + Vector3.UP * 0.3, color, 9.0)
	Effects.sparks(self, spot + Vector3.UP * 3.0, color, 36, 16.0)
	Effects.vanish(self, spot + Vector3.UP * 2.0, color)
	if _arena.has_method("add_scar"):
		_arena.add_scar(spot, 3.0, color, 0.8)
	_rumble(spot, 0.4)


func _crystal_pulse(spot: Vector3, color: Color) -> void:
	Effects.sparks(self, spot + Vector3.UP * 0.5, color, 22, 10.0)
	Effects.shockwave(self, spot + Vector3.UP * 0.3, color, 5.0)
	_rumble(spot, 0.12)


## Cometa: una estela luminosa cruza el cielo.
func _comet() -> void:
	var start := Vector3(_rng.randf_range(-150.0, 150.0), _rng.randf_range(55.0, 95.0), _rng.randf_range(-170.0, -80.0))
	var finish := start + Vector3(_rng.randf_range(-200.0, 200.0), _rng.randf_range(-35.0, -15.0), _rng.randf_range(20.0, 80.0))
	var head := MeshInstance3D.new()
	head.mesh = Effects.sphere_mesh(1.4, 10)
	head.material_override = Effects.glow_material(Color(0.8, 0.9, 1.0), 6.0, 1.0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(head)
	head.global_position = start
	var trail := CPUParticles3D.new()
	trail.amount = 24
	trail.lifetime = 1.6
	trail.local_coords = false
	trail.mesh = Effects.sphere_mesh(0.8, 6)
	trail.mesh.material = Effects.glow_material(Color(0.6, 0.7, 1.0), 3.0, 0.5)
	trail.direction = Vector3.ZERO
	trail.gravity = Vector3.ZERO
	trail.initial_velocity_max = 1.0
	trail.scale_amount_min = 0.5
	trail.scale_amount_max = 1.0
	trail.scale_amount_curve = _shrink_curve()
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(trail)
	var tween := head.create_tween()
	tween.tween_property(head, "global_position", finish, 3.2)
	tween.tween_callback(head.queue_free)


func _shrink_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	return curve

