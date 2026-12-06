class_name Backdrop
extends Node3D
## Fondo propio de cada mundo: grandes monumentos lejanos que se alzan sobre la cordillera
## (obeliscos y un portal, volcanes con humo, ciudadelas flotantes, espigas de hielo,
## zigurat y árboles colosales, un ojo del vacío con su disco, pirámides y colosos, un halo
## con asteroides). Se construyen con formas simples y un sombreador de roca teñido por la
## altura, con venas de luz y la bruma del mundo; algunos giran o flotan despacio.

const SHADER := """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform vec3 low_color : source_color;
uniform vec3 high_color : source_color;
uniform vec3 rim_color : source_color;
uniform vec3 emit_color : source_color;
uniform float emit_amount = 0.0;
uniform float h0 = -10.0;
uniform float h1 = 260.0;
uniform sampler2D noise_tex : repeat_enable;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = smoothstep(h0, h1, wpos.y);
	float n = texture(noise_tex, wpos.xz * 0.004 + vec2(wpos.y * 0.003, wpos.y * 0.002)).r;
	vec3 col = mix(low_color, high_color, clamp(h + (n - 0.5) * 0.5, 0.0, 1.0));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	ALBEDO = col + rim_color * rim * 0.4;
	float vein = smoothstep(0.6, 0.68, texture(noise_tex, vec2(wpos.x + wpos.z, wpos.y * 1.6) * 0.0055).r);
	EMISSION = emit_color * emit_amount * (vein * 1.6 + 0.12);
	ROUGHNESS = 1.0;
}
"""

var _arena: Node3D
var _data: WorldData
var _rng := RandomNumberGenerator.new()
var _shader: Shader
var _spin: Array[Dictionary] = []
var _bob: Array[Dictionary] = []
var _lite := false
var _time := 0.0


func setup(arena: Node3D, world: WorldData) -> void:
	_arena = arena
	_data = world
	_rng.seed = world.random_seed + 303
	_lite = Platform.is_mobile()
	_shader = Shader.new()
	_shader.code = SHADER
	match world.resource_path.get_file().get_basename():
		"cobalt_plains": _cobalt()
		"scarlet_crater": _scarlet()
		"celestial_sanctum": _celestial()
		"frost_glacier": _frost()
		"jade_jungle": _jade()
		"void_abyss": _void()
		"golden_ruins": _golden()
		"star_nebula": _nebula()
	set_process(not _spin.is_empty() or not _bob.is_empty())


func _process(delta: float) -> void:
	_time += delta
	for s in _spin:
		var node: Node3D = s["node"]
		node.rotate_object_local(s["axis"], s["speed"] * delta)
	for b in _bob:
		var node: Node3D = b["node"]
		node.position.y = b["base"] + sin(_time * b["speed"] + b["phase"]) * b["amp"]


# --- Herramientas ------------------------------------------------------------------------

func _rock(low: Color, high: Color, emit := 0.0, emit_color := Color.WHITE, h0 := -10.0, h1 := 260.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("low_color", low)
	mat.set_shader_parameter("high_color", high)
	mat.set_shader_parameter("rim_color", _data.sky_horizon_color)
	mat.set_shader_parameter("emit_color", emit_color)
	mat.set_shader_parameter("emit_amount", emit)
	mat.set_shader_parameter("h0", h0)
	mat.set_shader_parameter("h1", h1)
	mat.set_shader_parameter("noise_tex", _arena._shared_noise())
	return mat


## Roca teñida con el color de las montañas del mundo.
func _stone(emit := 0.0, emit_color := Color.WHITE, h1 := 260.0) -> ShaderMaterial:
	return _rock(_data.mountain_color.darkened(0.3), _data.mountain_color.lightened(0.4), emit, emit_color, -10.0, h1)


func _glow(color: Color, energy := 2.5, alpha := 1.0) -> StandardMaterial3D:
	return Effects.glow_material(color, energy, alpha)


func _pos(az: float, dist: float, y: float) -> Vector3:
	var a := deg_to_rad(az)
	return Vector3(sin(a) * dist, y, -cos(a) * dist)


func _add(mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else self).add_child(instance)
	instance.position = at
	instance.rotation_degrees = rot
	return instance


## Nodo que mira al centro de la arena (para anillos y portales).
func _holder(at: Vector3) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	node.position = at
	node.look_at(Vector3(0.0, at.y, 0.0))
	return node


func _cone(radius: float, height: float, sides := 7, rough := 0.0, top := 0.0) -> Mesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 4 if rough > 0.0 else 1
	return _arena._roughen(mesh, rough, 0.04) if rough > 0.0 else mesh


func _blob(radius: float, rough := 0.0, squash := 1.0) -> Mesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0 * squash
	mesh.radial_segments = 12
	mesh.rings = 6
	return _arena._roughen(mesh, rough, 0.05) if rough > 0.0 else mesh


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _torus(inner: float, outer: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 48 if not _lite else 32
	mesh.ring_segments = 8
	return mesh


func _spin_add(node: Node3D, axis: Vector3, speed: float) -> void:
	_spin.append({"node": node, "axis": axis, "speed": speed})


func _bob_add(node: Node3D, amp: float, speed: float) -> void:
	_bob.append({"node": node, "base": node.position.y, "amp": amp, "speed": speed, "phase": _rng.randf() * TAU})


## Humo que sube despacio y se estira con el viento (volcanes).
func _smoke(at: Vector3, radius: float, color: Color) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = UIStyle.glow_texture(false)
	quad.material = mat
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(color, 0.0), Color(color, 0.55), Color(color, 0.35), Color(color, 0.0)])
	var p := CPUParticles3D.new()
	p.amount = 14 if _lite else 28
	p.lifetime = 16.0
	p.preprocess = 16.0
	p.mesh = quad
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(5.0, 3.0, 1.0)
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 9.0
	p.scale_amount_min = radius * 1.6
	p.scale_amount_max = radius * 3.4
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.position = at


# --- Mundos ------------------------------------------------------------------------------

func _cobalt() -> void:
	var accent := _data.accent_color
	var mat := _stone(0.7, accent, 300.0)
	var spires := [[-22.0, 300.0, 20.0], [3.0, 240.0, 16.0], [28.0, 280.0, 18.0]]
	for s in (spires.slice(0, 2) if _lite else spires):
		var height: float = s[1]
		var at := _pos(s[0], 340.0, height * 0.5 - 15.0)
		_add(_cone(s[2], height, 5, 0.0, s[2] * 0.15), mat, at)
		var gem := _add(_blob(8.0, 0.0, 2.2), _glow(accent, 3.0), at + Vector3(0.0, height * 0.5 + 10.0, 0.0))
		_bob_add(gem, 5.0, 0.8)
	# Portal antiguo: un gran anillo de luz que gira con sus gemas.
	var holder := _holder(_pos(-58.0, 330.0, 125.0))
	var ring := _add(_torus(56.0, 66.0), _glow(accent, 2.2), Vector3.ZERO, Vector3(90.0, 0.0, 0.0), holder)
	for i in 4:
		var angle := TAU * i / 4.0
		_add(_blob(7.0, 0.0, 1.6), _glow(Color.WHITE.lerp(accent, 0.4), 3.5), Vector3(cos(angle) * 61.0, 0.0, sin(angle) * 61.0), Vector3.ZERO, ring)
	_spin_add(ring, Vector3.UP, 0.12)
	_add(_blob(52.0, 0.0, 0.05), _glow(accent, 0.8, 0.22), Vector3.ZERO, Vector3(90.0, 0.0, 0.0), holder)
	# Monolitos que flotan.
	for i in (4 if _lite else 8):
		var mono := _add(_box(Vector3(6.0, 30.0, 6.0)), mat, _pos(_rng.randf_range(-90.0, 90.0), _rng.randf_range(230.0, 300.0), _rng.randf_range(55.0, 115.0)), Vector3(0.0, _rng.randf() * 90.0, _rng.randf_range(-8.0, 8.0)))
		_bob_add(mono, 4.0, _rng.randf_range(0.4, 0.8))


func _scarlet() -> void:
	var lava := Color(1.0, 0.4, 0.1)
	var rock := _rock(Color(0.12, 0.05, 0.05), Color(0.45, 0.2, 0.15), 1.6, lava, -10.0, 220.0)
	var volcanoes := [[-12.0, 380.0, 240.0, 175.0, 30.0], [62.0, 330.0, 150.0, 120.0, 20.0], [-75.0, 340.0, 180.0, 140.0, 24.0]]
	for v in (volcanoes.slice(0, 2) if _lite else volcanoes):
		var height: float = v[2]
		var cone := CylinderMesh.new()
		cone.bottom_radius = v[3]
		cone.top_radius = v[4]
		cone.height = height
		cone.radial_segments = 12
		cone.rings = 6
		var base := _pos(v[0], v[1], height * 0.5 - 15.0)
		_add(_arena._roughen(cone, 9.0, 0.03), rock, base)
		var top := base + Vector3(0.0, height * 0.5, 0.0)
		var crater := CylinderMesh.new()
		crater.top_radius = v[4] * 0.95
		crater.bottom_radius = v[4] * 0.95
		crater.height = 2.0
		crater.radial_segments = 16
		crater.rings = 1
		_add(crater, _glow(lava, 4.0), top + Vector3(0.0, 1.0, 0.0))
		_smoke(top, v[4] * 0.9, Color(0.18, 0.1, 0.1))


func _celestial() -> void:
	var accent := _data.accent_color
	var marble := _rock(Color(0.7, 0.66, 0.78), Color(1.0, 0.95, 0.98), 0.2, accent, 0.0, 200.0)
	var under := _stone(0.0, accent, 200.0)
	var citadels := [[-15.0, 330.0, 120.0, 110.0], [55.0, 300.0, 90.0, 70.0], [-72.0, 310.0, 150.0, 60.0]]
	for c in (citadels.slice(0, 2) if _lite else citadels):
		var size: float = c[3]
		var holder := Node3D.new()
		add_child(holder)
		holder.position = _pos(c[0], c[1], c[2])
		_add(_cone(size * 0.9, size * 0.12, 14, size * 0.05, size * 0.9), marble, Vector3.ZERO, Vector3.ZERO, holder)
		_add(_cone(size * 0.88, size * 0.9, 9, size * 0.12), under, Vector3(0.0, -size * 0.5, 0.0), Vector3(180.0, 0.0, 0.0), holder)
		for i in 8:
			var angle := TAU * i / 8.0
			var column := CylinderMesh.new()
			column.top_radius = size * 0.04
			column.bottom_radius = size * 0.045
			column.height = size * 0.4
			column.radial_segments = 8
			column.rings = 1
			_add(column, marble, Vector3(cos(angle) * size * 0.6, size * 0.26, sin(angle) * size * 0.6), Vector3.ZERO, holder)
		_add(_torus(size * 0.58, size * 0.62), _glow(accent, 2.4), Vector3(0.0, size * 0.48, 0.0), Vector3.ZERO, holder)
		_add(_blob(size * 0.1, 0.0, 1.5), _glow(Color(1.0, 0.95, 0.75), 3.5), Vector3(0.0, size * 0.34, 0.0), Vector3.ZERO, holder)
		_bob_add(holder, size * 0.05, 0.35)
	# Haces de luz que bajan entre las nubes.
	for i in (3 if _lite else 6):
		var shaft := CylinderMesh.new()
		shaft.top_radius = 6.0
		shaft.bottom_radius = 18.0
		shaft.height = 320.0
		shaft.radial_segments = 10
		shaft.rings = 1
		_add(shaft, _glow(Color(1.0, 0.92, 0.7), 1.0, 0.14), _pos(_rng.randf_range(-100.0, 100.0), _rng.randf_range(240.0, 360.0), 90.0))


func _frost() -> void:
	var accent := _data.accent_color
	var ice := _rock(Color(0.3, 0.5, 0.75), Color(0.9, 0.97, 1.0), 0.4, accent, -10.0, 320.0)
	var spires := [[-34.0, 260.0, 26.0], [-10.0, 330.0, 30.0], [16.0, 230.0, 24.0], [40.0, 290.0, 28.0]]
	for s in (spires.slice(0, 3) if _lite else spires):
		var height: float = s[1]
		_add(_cone(s[2], height, 6, 0.0, s[2] * 0.08), ice, _pos(s[0], 330.0, height * 0.5 - 15.0), Vector3(0.0, _rng.randf() * 60.0, _rng.randf_range(-4.0, 4.0)))
	# Cascada helada: un muro de hielo con vetas.
	_add(_box(Vector3(170.0, 200.0, 30.0)), ice, _pos(70.0, 300.0, 85.0), Vector3(0.0, -70.0, 0.0))
	# Arco de hielo medio enterrado.
	var holder := _holder(_pos(-64.0, 320.0, 0.0))
	_add(_torus(68.0, 84.0), ice, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), holder)
	# Fragmentos de hielo flotando.
	for i in (3 if _lite else 7):
		var shard := _add(_cone(8.0, 36.0, 5, 0.0, 1.0), _glow(accent, 1.2, 0.8), _pos(_rng.randf_range(-100.0, 100.0), _rng.randf_range(220.0, 300.0), _rng.randf_range(50.0, 130.0)), Vector3(_rng.randf_range(-20.0, 20.0), 0.0, _rng.randf_range(-20.0, 20.0)))
		_bob_add(shard, 3.0, _rng.randf_range(0.5, 1.0))


func _jade() -> void:
	var accent := _data.accent_color
	var temple := _rock(Color(0.3, 0.28, 0.2), Color(0.85, 0.8, 0.6), 0.35, accent, -10.0, 200.0)
	var sizes := [190.0, 150.0, 112.0, 78.0, 46.0]
	var y := -15.0
	var center := _pos(-12.0, 270.0, 0.0)
	for size in sizes:
		_add(_box(Vector3(size, 30.0, size)), temple, center + Vector3(0.0, y + 15.0, 0.0), Vector3(0.0, 12.0, 0.0))
		y += 30.0
	_add(_blob(11.0), _glow(accent, 4.0), center + Vector3(0.0, y + 12.0, 0.0))
	var beam := CylinderMesh.new()
	beam.top_radius = 3.0
	beam.bottom_radius = 7.0
	beam.height = 240.0
	beam.radial_segments = 10
	beam.rings = 1
	_add(beam, _glow(accent, 1.5, 0.3), center + Vector3(0.0, y + 120.0, 0.0))
	# Árboles colosales.
	var bark := _rock(Color(0.16, 0.1, 0.07), Color(0.4, 0.28, 0.16), 0.0, accent, -10.0, 160.0)
	var leaf := _rock(Color(0.08, 0.28, 0.14), Color(0.4, 0.72, 0.3), 0.25, accent, 100.0, 220.0)
	var tree_az := [-62.0, -38.0, 32.0, 58.0, 86.0, -88.0]
	for i in (3 if _lite else tree_az.size()):
		var at := _pos(tree_az[i], _rng.randf_range(240.0, 290.0), 0.0)
		var trunk := CylinderMesh.new()
		trunk.top_radius = 8.0
		trunk.bottom_radius = 15.0
		trunk.height = 95.0
		trunk.radial_segments = 9
		trunk.rings = 1
		_add(trunk, bark, at + Vector3(0.0, 32.0, 0.0))
		_add(_blob(70.0, 5.0, 0.5), leaf, at + Vector3(0.0, 98.0, 0.0))
		_add(_blob(46.0, 4.0, 0.5), leaf, at + Vector3(30.0, 126.0, 10.0))


func _void() -> void:
	var accent := _data.accent_color
	var center := _pos(-12.0, 400.0, 175.0)
	_add(_blob(80.0), _rock(Color(0.01, 0.0, 0.03), Color(0.06, 0.02, 0.12), 0.0, accent, 90.0, 260.0), center)
	_add(_blob(83.0, 0.0), _glow(accent, 0.9, 0.18), center)
	var disc_holder := Node3D.new()
	add_child(disc_holder)
	disc_holder.position = center
	disc_holder.rotation_degrees = Vector3(74.0, 0.0, 12.0)
	var disc := _add(_torus(104.0, 185.0), _glow(accent, 2.2, 0.8), Vector3.ZERO, Vector3.ZERO, disc_holder)
	_spin_add(disc, Vector3.UP, 0.05)
	# Escombros que orbitan el agujero.
	var chunk := _rock(Color(0.08, 0.04, 0.14), Color(0.35, 0.18, 0.5), 0.6, accent, 60.0, 300.0)
	for i in (4 if _lite else 8):
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.position = center
		pivot.rotation_degrees = Vector3(0.0, _rng.randf() * 360.0, 0.0)
		_add(_blob(_rng.randf_range(8.0, 20.0), 3.0), chunk, Vector3(_rng.randf_range(230.0, 290.0), _rng.randf_range(-40.0, 40.0), 0.0), Vector3.ZERO, pivot)
		_spin_add(pivot, Vector3.UP, _rng.randf_range(0.03, 0.08))
	# Torres rotas que flotan boca abajo.
	for i in (3 if _lite else 5):
		var tower := _add(_cone(14.0, 95.0, 6, 3.0), chunk, _pos(_rng.randf_range(-100.0, 100.0), _rng.randf_range(260.0, 320.0), _rng.randf_range(70.0, 140.0)), Vector3(180.0, 0.0, _rng.randf_range(-10.0, 10.0)))
		_bob_add(tower, 4.0, _rng.randf_range(0.3, 0.7))


func _golden() -> void:
	var accent := _data.accent_color
	var sand := _rock(Color(0.55, 0.36, 0.18), Color(1.0, 0.82, 0.52), 0.25, accent, -10.0, 220.0)
	var pyramids := [[-28.0, 380.0, 190.0, 210.0], [8.0, 340.0, 140.0, 155.0], [40.0, 320.0, 110.0, 120.0]]
	for p in (pyramids.slice(0, 2) if _lite else pyramids):
		var height: float = p[2]
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = p[3]
		mesh.height = height
		mesh.radial_segments = 4
		mesh.rings = 1
		var at := _pos(p[0], p[1], height * 0.5 - 12.0)
		_add(mesh, sand, at, Vector3(0.0, 45.0 + p[0] * 0.5, 0.0))
		_add(_cone(p[3] * 0.06, height * 0.12, 4, 0.0, 0.0), _glow(accent, 3.0), at + Vector3(0.0, height * 0.5 - height * 0.05, 0.0), Vector3(0.0, 45.0 + p[0] * 0.5, 0.0))
	# Dos colosos sentados que vigilan el desierto.
	var stone := _rock(Color(0.5, 0.34, 0.18), Color(0.95, 0.75, 0.45), 0.15, accent, -10.0, 150.0)
	for az in [-64.0, 62.0]:
		var base := _pos(az, 300.0, 0.0)
		var face := _holder(base)
		_add(_box(Vector3(56.0, 26.0, 62.0)), stone, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, face)
		_add(_box(Vector3(40.0, 56.0, 30.0)), stone, Vector3(0.0, 40.0, 4.0), Vector3.ZERO, face)
		_add(_box(Vector3(46.0, 50.0, 26.0)), stone, Vector3(0.0, 92.0, 8.0), Vector3.ZERO, face)
		_add(_box(Vector3(26.0, 28.0, 24.0)), stone, Vector3(0.0, 134.0, 8.0), Vector3.ZERO, face)
		_add(_cone(18.0, 26.0, 4, 0.0, 6.0), _glow(accent, 2.0), Vector3(0.0, 162.0, 8.0), Vector3.ZERO, face)
	# Obelisco del sol.
	_add(_cone(12.0, 230.0, 4, 0.0, 4.0), sand, _pos(24.0, 260.0, 100.0), Vector3(0.0, 20.0, 0.0))


func _nebula() -> void:
	var accent := _data.accent_color
	var halo := _holder(_pos(-22.0, 420.0, 175.0))
	halo.rotation_degrees.z = 14.0
	var ring := _add(_torus(150.0, 168.0), _glow(accent, 2.0, 0.85), Vector3.ZERO, Vector3(78.0, 0.0, 0.0), halo)
	for i in 6:
		var angle := TAU * i / 6.0
		_add(_blob(10.0, 0.0, 1.7), _glow(Color.WHITE.lerp(accent, 0.3), 4.0), Vector3(cos(angle) * 159.0, 0.0, sin(angle) * 159.0), Vector3.ZERO, ring)
	_spin_add(ring, Vector3.UP, 0.06)
	_add(_torus(110.0, 118.0), _glow(Color(1.0, 0.7, 0.9), 1.4, 0.6), Vector3.ZERO, Vector3(78.0, 0.0, 0.0), halo)
	# Campo de asteroides con vetas de cristal.
	var rock := _rock(Color(0.08, 0.1, 0.22), Color(0.4, 0.45, 0.7), 0.8, accent, 20.0, 260.0)
	for i in (7 if _lite else 14):
		var asteroid := _add(_blob(_rng.randf_range(7.0, 26.0), 4.0), rock, _pos(_rng.randf_range(-110.0, 110.0), _rng.randf_range(200.0, 340.0), _rng.randf_range(40.0, 200.0)))
		_bob_add(asteroid, _rng.randf_range(3.0, 8.0), _rng.randf_range(0.2, 0.6))
	# Torre de cristal.
	var crystal := _rock(Color(0.2, 0.3, 0.6), Color(0.7, 0.9, 1.0), 1.2, accent, -10.0, 300.0)
	_add(_cone(22.0, 300.0, 6, 0.0, 3.0), crystal, _pos(52.0, 340.0, 135.0))
