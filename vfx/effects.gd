class_name Effects
extends RefCounted
## Efectos visuales reutilizables (explosiones, chispas, ondas, cráteres), con el
## estilo anime del juego: estrella de impacto, estelas de chispas alineadas con
## su velocidad, doble onda de choque y polvo al caer. Todos se autodestruyen.

## Densidad de partículas según la calidad gráfica (la fija el autoload Graphics).
## Mantiene fluido el combate intenso en GPU integrada sin perder el espectáculo.
static var vfx_scale := 1.0

static var _star_material_cache := {}
# Mallas y materiales compartidos: los efectos salen muy seguido (cada golpe, cada paso).
static var _mesh_cache := {}
static var _spark_material_cache := {}
static var _dust_mesh: QuadMesh
static var _dust_fade: Gradient


static func glow_material(color: Color, energy := 3.0, alpha := 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r * 0.2, color.g * 0.2, color.b * 0.2, alpha)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.disable_receive_shadows = true
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return mat


static func sphere_mesh(radius: float, segments := 24) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = segments / 2
	return mesh


## Esfera de energía que crece y se desvanece, con luz y estrella de impacto.
static func burst(parent: Node, pos: Vector3, color: Color, size := 2.0, duration := 0.4) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = _cached_mesh("burst", func() -> Mesh: return sphere_mesh(0.5, 16))
	var mat := glow_material(color, 5.0, 0.9)
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	instance.global_position = pos
	instance.scale = Vector3.ONE * size * 0.2

	var tween := instance.create_tween().set_parallel(true)
	tween.tween_property(instance, "scale", Vector3.ONE * size, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color", Color(0, 0, 0, 0), duration)
	tween.tween_property(mat, "emission_energy_multiplier", 0.0, duration)
	# Luz dinámica solo en estallidos grandes (lanzamientos, KO, rayos): en cada golpe
	# pequeño salían decenas de luces por segundo y hundían los FPS en combate.
	if size >= 2.5:
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 6.0
		light.omni_range = size * 4.0
		instance.add_child(light)
		tween.tween_property(light, "light_energy", 0.0, duration)
	tween.chain().tween_callback(instance.queue_free)
	impact_star(parent, pos, color.lightened(0.4), size * 0.6)


## Estrella de cuatro puntas que mira a la cámara y gira al estallar (golpes, explosiones).
static func impact_star(parent: Node, pos: Vector3, color: Color, size := 1.5) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var instance := MeshInstance3D.new()
	instance.mesh = quad
	var mat := _star_material(color)
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	instance.global_position = pos
	instance.scale = Vector3.ONE * size * 0.3
	instance.rotation.z = randf() * TAU
	var tween := instance.create_tween().set_parallel(true)
	tween.tween_property(instance, "scale", Vector3.ONE * size * 1.4, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(instance, "rotation:z", instance.rotation.z + 0.6, 0.2)
	tween.tween_property(instance, "transparency", 1.0, 0.2).set_delay(0.05)
	tween.chain().tween_callback(instance.queue_free)


static func _star_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _star_material_cache.has(key):
		return _star_material_cache[key]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = UIIcons.get_icon("spark", 128)
	mat.albedo_color = color
	mat.no_depth_test = true
	mat.render_priority = 2
	mat.disable_receive_shadows = true
	_star_material_cache[key] = mat
	return mat


## Chispas que salen disparadas en todas direcciones, estiradas según su velocidad.
static func sparks(parent: Node, pos: Vector3, color: Color, amount := 24, speed := 12.0) -> void:
	var streak := _cached_mesh("streak", func() -> Mesh:
		var box := BoxMesh.new()
		box.size = Vector3(0.035, 0.42, 0.035)
		return box)
	var key := color.to_html()
	if not _spark_material_cache.has(key):
		_spark_material_cache[key] = glow_material(color.lightened(0.3), 7.0)
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = maxi(4, int(amount * vfx_scale))
	particles.lifetime = 0.4
	particles.mesh = streak
	particles.material_override = _spark_material_cache[key]
	particles.particle_flag_align_y = true
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.initial_velocity_min = speed * 0.5
	particles.initial_velocity_max = speed * 1.2
	particles.gravity = Vector3(0, -14, 0)
	particles.damping_min = 6.0
	particles.damping_max = 10.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = shrink
	particles.scale_amount_min = 0.7
	particles.scale_amount_max = 1.5
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	parent.get_tree().create_timer(1.0).timeout.connect(particles.queue_free)


## Doble anillo de energía que se expande en el plano horizontal.
static func shockwave(parent: Node, pos: Vector3, color: Color, radius := 8.0) -> void:
	for i in 2:
		var instance := MeshInstance3D.new()
		instance.mesh = _cached_mesh("ring%d" % i, func() -> Mesh:
			var torus := TorusMesh.new()
			torus.inner_radius = 0.88 if i == 0 else 0.94
			torus.outer_radius = 1.0
			torus.rings = 40
			torus.ring_segments = 6
			return torus)
		var mat := glow_material(color if i == 0 else color.lightened(0.5), 4.0 if i == 0 else 6.0, 0.8)
		instance.material_override = mat
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
		instance.global_position = pos
		instance.scale = Vector3(0.5, 0.3, 0.5)
		var time := 0.6 if i == 0 else 0.4
		var reach := radius if i == 0 else radius * 0.6
		var tween := instance.create_tween().set_parallel(true)
		tween.tween_property(instance, "scale", Vector3(reach, 0.3, reach), time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tween.tween_property(mat, "albedo_color", Color(0, 0, 0, 0), time)
		tween.tween_property(mat, "emission_energy_multiplier", 0.0, time)
		tween.chain().tween_callback(instance.queue_free)


## Destello corto para teletransportes.
static func vanish(parent: Node, pos: Vector3, color: Color) -> void:
	burst(parent, pos, color.lightened(0.4), 1.8, 0.2)
	sparks(parent, pos, color, 12, 6.0)


## Marca oscura en el suelo que se desvanece con el tiempo, con una nube de polvo.
## Si hay una arena, el cráter queda grabado en su suelo (chamuscado, con grietas y
## brasas del color de la energía) y los impactos grandes lanzan una onda de choque.
static func crater(parent: Node, pos: Vector3, radius := 3.0, color := Color(1.0, 0.45, 0.15)) -> void:
	var arena := parent.get_tree().get_first_node_in_group(&"arena") if parent.is_inside_tree() else null
	if arena:
		arena.add_scar(pos, radius, color, 1.0 if radius >= 2.0 else 0.6)
		if radius >= 4.0:
			arena.shock_wave(pos, 1.0, color)
		dust(parent, Vector3(pos.x, 0.3, pos.z), radius)
		return
	var instance := MeshInstance3D.new()
	instance.mesh = _cached_mesh("crater%.1f" % radius, func() -> Mesh:
		var disc := CylinderMesh.new()
		disc.top_radius = radius
		disc.bottom_radius = radius * 1.15
		disc.height = 0.06
		disc.radial_segments = 20
		return disc)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.04, 0.04, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	instance.global_position = Vector3(pos.x, 0.03, pos.z)
	var tween := instance.create_tween()
	tween.tween_interval(15.0)
	tween.tween_property(mat, "albedo_color:a", 0.0, 3.0)
	tween.tween_callback(instance.queue_free)
	dust(parent, Vector3(pos.x, 0.3, pos.z), radius)


## Quemadura pequeña en el suelo de la arena (ráfagas de ki). Sin arena, no hace nada.
static func scorch(parent: Node, pos: Vector3, radius: float, color: Color) -> void:
	if not parent.is_inside_tree():
		return
	var arena := parent.get_tree().get_first_node_in_group(&"arena")
	if arena:
		arena.add_scar(pos, radius, color, 0.7)


## Onda de energía por el suelo de la arena (p. ej. al transformarse).
static func ground_shock(parent: Node, pos: Vector3, strength: float, color: Color) -> void:
	if not parent.is_inside_tree():
		return
	var arena := parent.get_tree().get_first_node_in_group(&"arena")
	if arena:
		arena.shock_wave(pos, strength, color)


## Nube de polvo que se abre en anillo a ras de suelo.
static func dust(parent: Node, pos: Vector3, radius := 2.0) -> void:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = 14
	particles.lifetime = 0.9
	particles.mesh = _dust_quad()
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	particles.emission_ring_axis = Vector3.UP
	particles.emission_ring_radius = radius * 0.4
	particles.emission_ring_inner_radius = radius * 0.2
	particles.emission_ring_height = 0.1
	particles.direction = Vector3(1, 0.15, 0)
	particles.spread = 180.0
	particles.flatness = 0.9
	particles.initial_velocity_min = radius * 2.0
	particles.initial_velocity_max = radius * 3.5
	particles.damping_min = radius * 3.0
	particles.damping_max = radius * 4.0
	particles.scale_amount_min = 1.0
	particles.scale_amount_max = 2.2
	particles.color_ramp = _dust_ramp()
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	parent.get_tree().create_timer(1.5).timeout.connect(particles.queue_free)


## Bocanada pequeña de polvo (pasos, aterrizajes suaves).
static func puff(parent: Node, pos: Vector3, size := 1.0) -> void:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 0.9
	particles.amount = 6
	particles.lifetime = 0.6
	particles.mesh = _dust_quad()
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 0.15 * size
	particles.direction = Vector3(0, 0.4, 0)
	particles.spread = 80.0
	particles.flatness = 0.6
	particles.initial_velocity_min = 0.8 * size
	particles.initial_velocity_max = 2.0 * size
	particles.damping_min = 3.0
	particles.damping_max = 5.0
	particles.scale_amount_min = 0.35 * size
	particles.scale_amount_max = 0.8 * size
	particles.color_ramp = _dust_ramp()
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	parent.get_tree().create_timer(0.9).timeout.connect(particles.queue_free)


## Emisor continuo de polvo a ras de suelo (vuelo rasante). Se enciende con `emitting`.
static func dust_emitter() -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.emitting = false
	particles.local_coords = false
	particles.amount = 26
	particles.lifetime = 0.8
	particles.mesh = _dust_quad()
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	particles.emission_ring_axis = Vector3.UP
	particles.emission_ring_radius = 1.1
	particles.emission_ring_inner_radius = 0.4
	particles.emission_ring_height = 0.05
	particles.direction = Vector3(1, 0.25, 0)
	particles.spread = 180.0
	particles.flatness = 0.85
	particles.initial_velocity_min = 2.5
	particles.initial_velocity_max = 5.0
	particles.damping_min = 4.0
	particles.damping_max = 6.0
	particles.scale_amount_min = 0.7
	particles.scale_amount_max = 1.6
	particles.color_ramp = _dust_ramp()
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


static func _cached_mesh(key: String, make: Callable) -> Mesh:
	if not _mesh_cache.has(key):
		_mesh_cache[key] = make.call()
	return _mesh_cache[key]


static func _dust_quad() -> QuadMesh:
	if _dust_mesh == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = UIStyle.glow_texture()
		_dust_mesh = QuadMesh.new()
		_dust_mesh.size = Vector2.ONE * 1.4
		_dust_mesh.material = mat
	return _dust_mesh


static func _dust_ramp() -> Gradient:
	if _dust_fade == null:
		_dust_fade = Gradient.new()
		_dust_fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
		_dust_fade.colors = PackedColorArray([Color(0.8, 0.75, 0.7, 0.0), Color(0.75, 0.7, 0.65, 0.55), Color(0.7, 0.65, 0.6, 0.0)])
	return _dust_fade
