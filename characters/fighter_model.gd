class_name FighterModel
extends Node3D
## Cuerpo visual del luchador, armado por piezas con articulaciones
## (cadera, pecho, cabeza, hombros, codos, caderas y rodillas), con
## sombreado tipo anime (toon + contorno) y animación procedural por poses.
## Cuando haya modelos 3D propios (Blender/VRoid) se reemplaza esta clase
## sin tocar la lógica de combate: solo hace falta build(), animate(),
## animate_preview() y set_transformed().

const HIP_HEIGHT := 0.95
const JOINTS := [
	"hips", "chest", "head",
	"shoulder_l", "shoulder_r", "elbow_l", "elbow_r",
	"hip_l", "hip_r", "knee_l", "knee_r",
]
const OUTLINE_WIDTH := 0.014
const OUTLINE_COLOR := Color(0.03, 0.02, 0.05)

var data: CharacterData
var _joints := {}
var _hips: Node3D
var _spikes: Array[Node3D] = []
var _hair_material: StandardMaterial3D
var _eye_material: StandardMaterial3D
var _outline: StandardMaterial3D
var _aura: CPUParticles3D
var _sparks: CPUParticles3D
var _aura_light: OmniLight3D
var _energy: StandardMaterial3D
var _time := 0.0
var _transformed := false


func build(character: CharacterData) -> void:
	data = character
	scale = Vector3.ONE * data.body_scale
	_outline = _make_outline()

	var skin := _material(data.skin_color, 0.65)
	var outfit := _material(data.outfit_color, 0.7)
	var under := _material(data.undersuit_color, 0.85)
	var accent := _material(data.accent_color, 0.35, 0.2)
	_energy = _energy_material(data.ki_color)
	_hair_material = _material(data.hair_color, 0.5)
	_eye_material = _material(data.eye_color, 0.15, 0.0, false)
	_eye_material.emission_enabled = true
	_eye_material.emission = data.eye_color
	_eye_material.emission_energy_multiplier = 0.5

	_build_legs(under, outfit, accent)
	var chest := _build_torso(skin, outfit, under, accent)
	_build_head(chest, skin)
	_build_arms(chest, skin, outfit, under, accent)
	_build_aura()
	# Empieza ya en guardia (el menú y el primer cuadro de la pelea).
	_apply_pose(_guard_pose(), 1.0)


# --- Cuerpo -------------------------------------------------------------------

func _build_legs(under: StandardMaterial3D, outfit: StandardMaterial3D, accent: StandardMaterial3D) -> void:
	_hips = _joint("hips", self, Vector3(0, HIP_HEIGHT, 0))
	_part(_hips, _sphere(0.25), under, Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1.12, 0.78, 0.86))
	# Cinturón con hebilla
	_part(_hips, _torus(0.21, 0.26), accent, Vector3(0, 0.13, 0), Vector3.ZERO, Vector3(1.05, 1.0, 0.82))
	_part(_hips, _box(Vector3(0.12, 0.1, 0.05)), accent, Vector3(0, 0.13, -0.225))
	_part(_hips, _sphere(0.032), _energy, Vector3(0, 0.13, -0.255), Vector3.ZERO, Vector3(1, 1, 0.5))  # gema de ki
	if not data.armored:
		# Faldón del abrigo, abierto por delante
		for side in [-1, 1]:
			_part(_hips, _box(Vector3(0.24, 0.5, 0.035)), outfit, Vector3(0.14 * side, -0.2, 0.17), Vector3(-0.18, 0, 0.08 * side))

	for side in [-1, 1]:
		var suffix := "l" if side < 0 else "r"
		var hip := _joint("hip_" + suffix, _hips, Vector3(0.15 * side, -0.05, 0))
		_part(hip, _capsule(0.125, 0.5), under, Vector3(0, -0.23, 0))
		var knee := _joint("knee_" + suffix, hip, Vector3(0, -0.46, 0))
		_part(knee, _sphere(0.1), under, Vector3.ZERO)
		_part(knee, _capsule(0.1, 0.4), under, Vector3(0, -0.17, 0))
		# Bota: caña, puntera y franja de color
		_part(knee, _cylinder(0.115, 0.22, 0.1), accent, Vector3(0, -0.33, 0))
		_part(knee, _sphere(0.1), accent, Vector3(0, -0.4, -0.07), Vector3.ZERO, Vector3(1.0, 0.55, 1.5))
		_part(knee, _torus(0.1, 0.13), outfit, Vector3(0, -0.22, 0))


func _build_torso(skin: StandardMaterial3D, outfit: StandardMaterial3D, under: StandardMaterial3D, accent: StandardMaterial3D) -> Node3D:
	var chest := _joint("chest", _hips, Vector3(0, 0.2, 0))
	# Abdomen y pecho en forma de V
	_part(chest, _capsule(0.2, 0.42), under, Vector3(0, 0.08, 0), Vector3.ZERO, Vector3(1.05, 1.0, 0.82))
	_part(chest, _cylinder(0.31, 0.46, 0.21), outfit, Vector3(0, 0.36, 0), Vector3.ZERO, Vector3(1.0, 1.0, 0.68))
	_part(chest, _sphere(0.3), outfit, Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(1.05, 0.42, 0.7))
	_part(chest, _cylinder(0.085, 0.16), skin, Vector3(0, 0.66, 0))

	if data.armored:
		# Peto curvo con emblema y hombreras
		_part(chest, _sphere(0.3), accent, Vector3(0, 0.4, -0.1), Vector3.ZERO, Vector3(0.95, 0.72, 0.55))
		_part(chest, _sphere(0.22), accent, Vector3(0, 0.12, -0.06), Vector3.ZERO, Vector3(0.85, 0.6, 0.6))  # placas del abdomen
		_part(chest, _sphere(0.045), _energy, Vector3(0, 0.44, -0.265), Vector3.ZERO, Vector3(1, 1, 0.4))
	else:
		# Camiseta en V bajo el abrigo y cuello alto
		_part(chest, _box(Vector3(0.2, 0.36, 0.04)), under, Vector3(0, 0.36, -0.2), Vector3(0.12, 0, 0))
		_part(chest, _torus(0.1, 0.16), outfit, Vector3(0, 0.62, 0), Vector3(0.15, 0, 0), Vector3(1.0, 1.6, 0.9))
	return chest


func _build_head(chest: Node3D, skin: StandardMaterial3D) -> void:
	var head := _joint("head", chest, Vector3(0, 0.66, 0))
	_part(head, _sphere(0.2), skin, Vector3(0, 0.17, 0), Vector3.ZERO, Vector3(0.93, 1.04, 0.98))
	# Mentón afinado, estilo anime
	_part(head, _sphere(0.13), skin, Vector3(0, 0.06, -0.05), Vector3.ZERO, Vector3(0.95, 0.85, 0.9))
	for side in [-1, 1]:
		_part(head, _sphere(0.045), skin, Vector3(0.19 * side, 0.15, 0.01), Vector3.ZERO, Vector3(0.45, 1.0, 0.8))

	var white := _material(Color(0.97, 0.97, 1.0), 0.3, 0.0, false)
	var dark := _material(Color(0.07, 0.05, 0.08), 0.9, 0.0, false)
	var brow := _material(data.hair_color.darkened(0.25), 0.8, 0.0, false)
	var shine := _glow_material(Color.WHITE)
	for side in [-1, 1]:
		var eye := Vector3(0.074 * side, 0.165, -0.17)
		_part(head, _sphere(0.045), white, eye, Vector3.ZERO, Vector3(1.05, 1.25, 0.4))
		_part(head, _sphere(0.028), _eye_material, eye + Vector3(-0.005 * side, -0.004, -0.014), Vector3.ZERO, Vector3(1.0, 1.25, 0.45))
		_part(head, _sphere(0.016), dark, eye + Vector3(-0.005 * side, -0.004, -0.024), Vector3.ZERO, Vector3(1.0, 1.25, 0.4))
		_part(head, _sphere(0.008), shine, eye + Vector3(0.01 * side, 0.012, -0.03))
		# Ceja inclinada (mirada decidida)
		_part(head, _box(Vector3(0.085, 0.017, 0.02)), brow, Vector3(0.078 * side, 0.225, -0.18), Vector3(0, 0, -0.32 * side))
	_part(head, _box(Vector3(0.055, 0.01, 0.01)), dark, Vector3(0, 0.055, -0.165))

	var hair_root := Node3D.new()
	hair_root.position = Vector3(0, 0.2, 0)
	head.add_child(hair_root)
	_build_hair(hair_root, skin, _material(data.accent_color, 0.35, 0.2))


func _build_arms(chest: Node3D, skin: StandardMaterial3D, outfit: StandardMaterial3D, under: StandardMaterial3D, accent: StandardMaterial3D) -> void:
	for side in [-1, 1]:
		var suffix := "l" if side < 0 else "r"
		var shoulder := _joint("shoulder_" + suffix, chest, Vector3(0.38 * side, 0.52, 0))
		_part(shoulder, _sphere(0.12), outfit, Vector3.ZERO, Vector3.ZERO, Vector3(1.05, 0.95, 1.0))
		_part(shoulder, _capsule(0.09, 0.38), outfit if data.armored else skin, Vector3(0, -0.17, 0))
		if data.armored:
			_part(shoulder, _sphere(0.17), accent, Vector3(0.05 * side, 0.03, 0), Vector3(0, 0, -0.3 * side), Vector3(1.15, 0.65, 1.1))
		else:
			_part(shoulder, _sphere(0.13), outfit, Vector3(0.02 * side, 0.0, 0), Vector3.ZERO, Vector3(1.1, 0.8, 1.05))

		var elbow := _joint("elbow_" + suffix, shoulder, Vector3(0, -0.34, 0))
		_part(elbow, _sphere(0.08), skin, Vector3.ZERO)
		_part(elbow, _capsule(0.078, 0.32), skin, Vector3(0, -0.14, 0))
		# Muñequera y puño (guante)
		_part(elbow, _cylinder(0.09, 0.11, 0.085), accent, Vector3(0, -0.25, 0))
		_part(elbow, _torus(0.083, 0.098), _energy, Vector3(0, -0.3, 0))  # franja de energía
		_part(elbow, _sphere(0.1), under, Vector3(0, -0.37, -0.01), Vector3.ZERO, Vector3(0.9, 1.05, 1.0))
		_part(elbow, _sphere(0.045), under, Vector3(-0.07 * side, -0.35, -0.05))  # pulgar


# --- Pelo (diseños originales) ------------------------------------------------

func _build_hair(root: Node3D, skin: StandardMaterial3D, accent: StandardMaterial3D) -> void:
	match data.hair_style:
		0: _hair_crest(root)
		1: _hair_braid(root, accent)
		_: _hair_topknot(root, skin)


func _hair_crest(root: Node3D) -> void:
	_part(root, _sphere(0.215), _hair_material, Vector3(0, 0.04, 0.035), Vector3.ZERO, Vector3(1.03, 0.8, 1.0))
	for i in 7:
		var t := (i - 3) / 3.0
		_spike(root, Vector3(t * 0.13, 0.06, 0.03 + absf(t) * 0.04), Vector3(35 + absf(t) * 15, 0, -t * 40), 0.36 - absf(t) * 0.08, 0.08)
	for i in 3:
		var t := (i - 1) / 1.0
		_spike(root, Vector3(t * 0.1, -0.04, 0.17), Vector3(115, 0, -t * 20), 0.24, 0.07)
	# Mechones sobre la frente
	for i in 4:
		var t := (i - 1.5) / 1.5
		_spike(root, Vector3(t * 0.1, 0.02, -0.16), Vector3(-160 + absf(t) * 10, 0, t * 25), 0.15 - absf(t) * 0.03, 0.045)


func _hair_braid(root: Node3D, accent: StandardMaterial3D) -> void:
	_part(root, _sphere(0.215), _hair_material, Vector3(0, 0.03, 0.035), Vector3.ZERO, Vector3(1.04, 0.82, 1.02))
	# Trenza larga hacia la espalda con anillos de metal
	var braid := _spike(root, Vector3(0, -0.04, 0.18), Vector3(150, 0, 0), 0.0, 0.0)
	for i in 5:
		_part(braid, _sphere(0.085 - i * 0.008), _hair_material, Vector3(0, 0.1 + i * 0.13, 0), Vector3.ZERO, Vector3(1, 1.35, 1))
		if i % 2 == 1:
			_part(braid, _torus(0.06 - i * 0.006, 0.08 - i * 0.006), accent, Vector3(0, 0.16 + i * 0.13, 0))
	# Flequillo lateral
	for i in 4:
		_spike(root, Vector3(-0.1 + i * 0.06, 0.01, -0.15), Vector3(-155, 0, 30), 0.17 - i * 0.015, 0.05)
	# Cuernos de cristal (no cambian al transformarse)
	for side in [-1, 1]:
		var horn := Node3D.new()
		horn.position = Vector3(0.13 * side, 0.04, -0.03)
		horn.rotation_degrees = Vector3(30, 0, -28 * side)
		root.add_child(horn)
		_part(horn, _cone(0.045, 0.3), accent, Vector3(0, 0.15, 0))


func _hair_topknot(root: Node3D, skin: StandardMaterial3D) -> void:
	_part(root, _sphere(0.205), skin, Vector3(0, -0.04, 0.0))
	_part(root, _cylinder(0.05, 0.08), _hair_material, Vector3(0, 0.18, 0.05))
	var knot := _spike(root, Vector3(0, 0.2, 0.05), Vector3(15, 0, 0), 0.24, 0.07)
	_part(knot, _sphere(0.08), _hair_material, Vector3(0, 0.02, 0))
	_spike(root, Vector3(0, -0.35, -0.12), Vector3(160, 0, 0), 0.16, 0.06)  # barba
	for side in [-1, 1]:
		_part(root, _sphere(0.07), _hair_material, Vector3(0.18 * side, -0.07, 0.06), Vector3.ZERO, Vector3(0.6, 1.0, 1.2))


func _spike(parent: Node3D, pos: Vector3, rotation_deg: Vector3, length: float, radius: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.rotation_degrees = rotation_deg
	parent.add_child(pivot)
	if length > 0.0:
		_part(pivot, _cone(radius, length), _hair_material, Vector3(0, length * 0.5, 0))
	_spikes.append(pivot)
	return pivot


# --- Aura ---------------------------------------------------------------------

func _build_aura() -> void:
	var gradient := Gradient.new()
	# Premultiplicado: en modo aditivo el borde debe apagarse a negro (el alfa no cuenta).
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(0, 0, 0, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.6)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 64
	texture.height = 96

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = texture

	var quad := QuadMesh.new()
	quad.size = Vector2(0.7, 1.3)
	quad.material = mat

	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.3))
	scale_curve.add_point(Vector2(0.3, 1.0))
	scale_curve.add_point(Vector2(1.0, 0.0))

	var fade := Gradient.new()
	fade.set_color(0, Color(0.9, 0.9, 0.9, 0.9))
	fade.set_color(1, Color(0, 0, 0, 0))

	_aura = CPUParticles3D.new()
	_aura.emitting = false
	_aura.amount = 70
	_aura.lifetime = 0.55
	_aura.position = Vector3(0, 1.0, 0)
	_aura.mesh = quad
	_aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_aura.emission_sphere_radius = 0.55
	_aura.direction = Vector3.UP
	_aura.spread = 20.0
	_aura.gravity = Vector3(0, 6, 0)
	_aura.initial_velocity_min = 0.8
	_aura.initial_velocity_max = 2.5
	_aura.scale_amount_min = 0.6
	_aura.scale_amount_max = 1.3
	_aura.scale_amount_curve = scale_curve
	_aura.color = data.aura_color
	_aura.color_ramp = fade
	_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_aura)

	# Chispas: puntos brillantes que suben rápido entre las llamas.
	var spark_mat := mat.duplicate() as StandardMaterial3D
	var dot := QuadMesh.new()
	dot.size = Vector2(0.09, 0.09)
	dot.material = spark_mat
	_sparks = CPUParticles3D.new()
	_sparks.emitting = false
	_sparks.amount = 24
	_sparks.lifetime = 0.7
	_sparks.position = Vector3(0, 0.9, 0)
	_sparks.mesh = dot
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = 0.7
	_sparks.direction = Vector3.UP
	_sparks.spread = 12.0
	_sparks.gravity = Vector3(0, 9, 0)
	_sparks.initial_velocity_min = 1.5
	_sparks.initial_velocity_max = 4.0
	_sparks.scale_amount_min = 0.5
	_sparks.scale_amount_max = 1.4
	_sparks.color = data.aura_color.lightened(0.5)
	_sparks.color_ramp = fade
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sparks)

	_aura_light = OmniLight3D.new()
	_aura_light.position = Vector3(0, 1.1, 0)
	_aura_light.omni_range = 7.0
	_aura_light.light_energy = 0.0
	_aura_light.light_color = data.aura_color
	add_child(_aura_light)


## Aura suave y constante para los menús (la de combate es más fuerte).
func set_preview_aura(on: bool) -> void:
	_aura.amount = 20
	_aura.color = data.aura_color * 0.4  # aditivo: más tenue = más oscuro
	_aura.emitting = on
	_sparks.amount = 10
	_sparks.emitting = on
	_aura_light.omni_range = 3.0
	_aura_light.light_energy = 0.45 if on else 0.0


## Capas de render extra (los menús añaden una luz de contorno solo para el luchador).
func set_light_layer(mask: int) -> void:
	for node in find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).layers |= mask


func set_transformed(active: bool) -> void:
	_transformed = active
	var hair_color := data.hair_transformed_color if active else data.hair_color
	_hair_material.albedo_color = hair_color
	_hair_material.emission_enabled = active
	_hair_material.emission = hair_color
	_hair_material.emission_energy_multiplier = 1.4
	var eye_color := data.eye_transformed_color if active else data.eye_color
	_eye_material.albedo_color = eye_color
	_eye_material.emission = eye_color
	_eye_material.emission_energy_multiplier = 2.5 if active else 0.5
	var tween := create_tween().set_parallel(true)
	for spike in _spikes:
		tween.tween_property(spike, "scale", Vector3.ONE * (1.3 if active else 1.0), 0.3).set_trans(Tween.TRANS_BACK)


# --- Animación ----------------------------------------------------------------

func animate(delta: float, f: Fighter) -> void:
	_time += delta
	var fast := f.state in [Fighter.State.ATTACK, Fighter.State.HITSTUN, Fighter.State.KNOCKBACK]
	_apply_pose(_pose_for(f), minf(1.0, delta * (24.0 if fast else 10.0)))
	_update_aura(f, delta)


## Guardia con respiración, para los menús (no hace falta un Fighter).
func animate_preview(delta: float) -> void:
	_time += delta
	_apply_pose(_guard_pose(), minf(1.0, delta * 6.0))


func _apply_pose(pose: Dictionary, weight: float) -> void:
	for joint_name in JOINTS:
		var joint: Node3D = _joints[joint_name]
		joint.rotation = joint.rotation.lerp(pose[joint_name], weight)
	_hips.position.y = lerpf(_hips.position.y, pose["hips_y"], weight)


## Pose base: guardia de pelea con puños arriba, rodillas flexionadas y respiración.
func _guard_pose() -> Dictionary:
	var breath := sin(_time * 2.2)
	return {
		"hips": Vector3(0, 0.25, 0), "chest": Vector3(0.05 + breath * 0.02, -0.2, 0), "head": Vector3(-0.05, -0.05, 0),
		"shoulder_l": Vector3(0.85, 0, 0.4), "shoulder_r": Vector3(1.05, 0, -0.45),
		"elbow_l": Vector3(1.85 + breath * 0.04, 0, 0), "elbow_r": Vector3(1.7 + breath * 0.04, 0, 0),
		"hip_l": Vector3(0.35, 0, -0.08), "hip_r": Vector3(-0.1, 0, 0.12),
		"knee_l": Vector3(-0.45, 0, 0), "knee_r": Vector3(-0.3, 0, 0),
		"hips_y": HIP_HEIGHT - 0.06 + breath * 0.008,
	}


func _pose_for(f: Fighter) -> Dictionary:
	var p := _guard_pose()
	var local_velocity := f.global_basis.inverse() * f.velocity
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.03

	match f.state:
		Fighter.State.NORMAL:
			_pose_move(p, f, local_velocity)
		Fighter.State.ATTACK:
			_pose_attack(p, f)
		Fighter.State.HITSTUN:
			p.hips = Vector3(0.35, 0, 0)
			p.chest = Vector3(-0.25, 0, 0)
			p.head = Vector3(0.4, 0, 0)
			p.shoulder_l = Vector3(-0.3, 0, -0.4)
			p.shoulder_r = Vector3(-0.3, 0, 0.4)
			p.elbow_l = Vector3(0.4, 0, 0)
			p.elbow_r = Vector3(0.4, 0, 0)
			p.knee_l = Vector3(-0.6, 0, 0)
		Fighter.State.KNOCKBACK:
			p.hips = Vector3(1.1, 0, sin(_time * 20.0) * 0.3)
			p.chest = Vector3(-0.3, 0, 0)
			p.shoulder_l = Vector3(2.6, 0, -0.5)
			p.shoulder_r = Vector3(2.6, 0, 0.5)
			p.elbow_l = Vector3(0.3, 0, 0)
			p.elbow_r = Vector3(0.3, 0, 0)
			p.hip_l = Vector3(-0.3, 0, 0)
			p.hip_r = Vector3(0.4, 0, 0)
			p.knee_l = Vector3(-0.8, 0, 0)
			p.knee_r = Vector3(-0.2, 0, 0)
		Fighter.State.BLOCK:
			# Antebrazos cruzados delante de la cara
			p.hips = Vector3(0.05, 0.1, 0)
			p.chest = Vector3(0.2, 0, 0)
			p.head = Vector3(0.15, 0, 0)
			p.shoulder_l = Vector3(1.1, 0, 0.45)
			p.shoulder_r = Vector3(1.2, 0, -0.45)
			p.elbow_l = Vector3(1.7, 0, 0)
			p.elbow_r = Vector3(1.6, 0, 0)
			p.knee_l = Vector3(-0.6, 0, 0)
			p.knee_r = Vector3(-0.5, 0, 0)
			p.hips_y = HIP_HEIGHT - 0.12
		Fighter.State.CHARGE:
			# Puños cerrados a los costados, cuerpo tenso
			p.hips = Vector3.ZERO
			p.shoulder_l = Vector3(-0.15, 0, -0.55) + jitter
			p.shoulder_r = Vector3(-0.15, 0, 0.55) + jitter
			p.elbow_l = Vector3(0.9, 0, 0)
			p.elbow_r = Vector3(0.9, 0, 0)
			p.chest = Vector3(0.25, 0, 0) + jitter
			p.head = Vector3(-0.25, 0, 0)
			p.hip_l = Vector3(0.2, 0, -0.3)
			p.hip_r = Vector3(0.2, 0, 0.3)
			p.knee_l = Vector3(-0.55, 0, 0)
			p.knee_r = Vector3(-0.55, 0, 0)
			if not f.flying:
				p.hips_y = HIP_HEIGHT - 0.16
		Fighter.State.BEAM_CHARGE:
			# Manos juntas a un costado, cargando la energía
			p.hips = Vector3(0, 0.5, 0)
			p.chest = Vector3(0, 0.6, 0) + jitter
			p.head = Vector3(0, -0.6, 0)
			p.shoulder_l = Vector3(0.7, 0, 0.9)
			p.shoulder_r = Vector3(0.4, 0, 0.15)
			p.elbow_l = Vector3(1.2, 0, 0)
			p.elbow_r = Vector3(1.4, 0, 0)
			p.hip_l = Vector3(0.45, 0, -0.2)
			p.hip_r = Vector3(-0.3, 0, 0.2)
			p.knee_l = Vector3(-0.6, 0, 0)
			p.knee_r = Vector3(-0.2, 0, 0)
		Fighter.State.BEAM_FIRE:
			p.hips = Vector3.ZERO
			p.shoulder_l = Vector3(1.57, 0, 0.18) + jitter
			p.shoulder_r = Vector3(1.57, 0, -0.18) + jitter
			p.elbow_l = Vector3.ZERO
			p.elbow_r = Vector3.ZERO
			p.chest = Vector3(-0.1, 0, 0)
			p.head = Vector3.ZERO
			p.hip_l = Vector3(0.55, 0, -0.2)
			p.hip_r = Vector3(-0.35, 0, 0.2)
			p.knee_l = Vector3(-0.5, 0, 0)
			p.knee_r = Vector3(-0.15, 0, 0)
		Fighter.State.TRANSFORMING:
			p.hips = Vector3.ZERO
			p.shoulder_l = Vector3(-0.4, 0, -0.9) + jitter * 2.0
			p.shoulder_r = Vector3(-0.4, 0, 0.9) + jitter * 2.0
			p.elbow_l = Vector3(0.6, 0, 0)
			p.elbow_r = Vector3(0.6, 0, 0)
			p.chest = Vector3(0.35, 0, 0) + jitter * 2.0
			p.head = Vector3(-0.5, 0, 0)  # grito hacia el cielo
			p.hip_l = Vector3(0.25, 0, -0.35)
			p.hip_r = Vector3(0.25, 0, 0.35)
			p.knee_l = Vector3(-0.7, 0, 0)
			p.knee_r = Vector3(-0.7, 0, 0)
			if not f.flying:
				p.hips_y = HIP_HEIGHT - 0.2
		Fighter.State.KO:
			p.hips = Vector3(1.45, 0, 0)
			p.chest = Vector3.ZERO
			p.head = Vector3(0.3, 0, 0)
			p.shoulder_l = Vector3(0.3, 0, -1.2)
			p.shoulder_r = Vector3(0.3, 0, 1.2)
			p.elbow_l = Vector3(0.2, 0, 0)
			p.elbow_r = Vector3(0.2, 0, 0)
			p.hip_l = Vector3(0.1, 0, -0.15)
			p.hip_r = Vector3(0.1, 0, 0.15)
			p.knee_l = Vector3(-0.3, 0, 0)
			p.knee_r = Vector3.ZERO
			if f.is_on_floor():
				p.hips_y = 0.25
	return p


func _pose_move(p: Dictionary, f: Fighter, local_velocity: Vector3) -> void:
	if f.flying:
		var top_speed := f.data.fly_speed
		var forward := clampf(-local_velocity.z / top_speed, -1.0, 1.0)
		var side := clampf(local_velocity.x / top_speed, -1.0, 1.0)
		p.hips = Vector3(-0.9 * maxf(forward, 0.0) + 0.3 * maxf(-forward, 0.0), 0, -0.4 * side)
		p.hip_l = Vector3(0.45 - 0.4 * absf(forward), 0, -0.05)
		p.hip_r = Vector3(0.1 - 0.3 * absf(forward), 0, 0.05)
		p.knee_l = Vector3(-0.9 + 0.5 * absf(forward), 0, 0)
		p.knee_r = Vector3(-0.35, 0, 0)
		p.hips_y = HIP_HEIGHT + sin(_time * 2.0) * 0.05
		if f.is_dashing() or absf(forward) > 0.6:
			# Brazos hacia atrás, como cortando el viento
			p.shoulder_l = Vector3(-0.5, 0, -0.25)
			p.shoulder_r = Vector3(-0.5, 0, 0.25)
			p.elbow_l = Vector3(0.2, 0, 0)
			p.elbow_r = Vector3(0.2, 0, 0)
			p.chest = Vector3(-0.1, 0, 0)
		if f.is_dashing():
			p.hips.x = -1.25
	else:
		var speed := Vector2(local_velocity.x, local_velocity.z).length()
		if speed > 1.0:
			var amount := minf(speed / f.data.ground_speed, 1.0)
			var phase := _time * 12.0
			var swing := sin(phase) * amount
			p.hips = Vector3(-0.25 * amount, 0, 0)
			p.chest = Vector3(0.1 * amount, -swing * 0.15, 0)
			p.hip_l = Vector3(swing * 0.9, 0, 0)
			p.hip_r = Vector3(-swing * 0.9, 0, 0)
			# La rodilla se dobla cuando la pierna va hacia atrás
			p.knee_l = Vector3(-0.2 - maxf(-sin(phase), 0.0) * 1.1 * amount, 0, 0)
			p.knee_r = Vector3(-0.2 - maxf(sin(phase), 0.0) * 1.1 * amount, 0, 0)
			p.shoulder_l = Vector3(0.3 - swing * 0.7, 0, -0.15)
			p.shoulder_r = Vector3(0.3 + swing * 0.7, 0, 0.15)
			p.elbow_l = Vector3(1.2, 0, 0)
			p.elbow_r = Vector3(1.2, 0, 0)
			p.hips_y = HIP_HEIGHT - 0.04 + absf(sin(phase)) * 0.06 * amount

	if f.blast_anim_time > 0.0:
		var suffix := "r" if f.blast_hand == 0 else "l"
		p["shoulder_" + suffix] = Vector3(1.6, 0, 0)
		p["elbow_" + suffix] = Vector3.ZERO


func _pose_attack(p: Dictionary, f: Fighter) -> void:
	var t := f.attack_progress()
	# Curva: preparación (0..0.3) -> golpe (0.3..0.5) -> recuperación
	var strike := 0.0
	if t < 0.3:
		strike = -t / 0.3 * 0.3
	elif t < 0.5:
		strike = lerpf(-0.3, 1.0, (t - 0.3) / 0.2)
	else:
		strike = lerpf(1.0, 0.2, (t - 0.5) / 0.5)
	var hit := maxf(strike, 0.0)

	match f.attack_kind:
		"light":
			match f.combo_step % 3:
				1:  # directo de derecha
					p.shoulder_r = Vector3(lerpf(0.6, 1.6, hit), 0, -0.05)
					p.elbow_r = Vector3(lerpf(1.8, 0.05, hit), 0, 0)
					p.chest = Vector3(0, -0.5 * strike, 0)
					p.hips = Vector3(0, -0.2 * strike, 0)
				2:  # directo de izquierda
					p.shoulder_l = Vector3(lerpf(0.6, 1.6, hit), 0, 0.05)
					p.elbow_l = Vector3(lerpf(1.8, 0.05, hit), 0, 0)
					p.chest = Vector3(0, 0.5 * strike, 0)
					p.hips = Vector3(0, 0.2 * strike, 0)
				_:  # patada frontal
					p.hip_r = Vector3(1.6 * hit, 0, 0)
					p.knee_r = Vector3(lerpf(-1.4, -0.05, hit), 0, 0)
					p.hips = Vector3(0.25 * strike, 0, 0)
					p.chest = Vector3(-0.2 * hit, 0, 0)
		"finisher":
			# Martillo a dos manos desde arriba
			p.shoulder_l = Vector3(lerpf(3.0, 1.1, hit), 0, 0.2)
			p.shoulder_r = Vector3(lerpf(3.0, 1.1, hit), 0, -0.2)
			p.elbow_l = Vector3(lerpf(1.2, 0.1, hit), 0, 0)
			p.elbow_r = Vector3(lerpf(1.2, 0.1, hit), 0, 0)
			p.chest = Vector3(lerpf(0.3, -0.45, hit), 0, 0)
			p.knee_l = Vector3(-0.5, 0, 0)
		"heavy":
			# Patada giratoria
			p.hips = Vector3(0.2 * strike, -1.3 * strike, 0)
			p.hip_r = Vector3(1.4 * hit, 0, 0.9 * hit)
			p.knee_r = Vector3(lerpf(-1.3, -0.1, hit), 0, 0)
			p.shoulder_l = Vector3(0.3, 0, -0.6)
			p.shoulder_r = Vector3(0.3, 0, 0.6)
			p.elbow_l = Vector3(1.0, 0, 0)
			p.elbow_r = Vector3(1.0, 0, 0)


func _update_aura(f: Fighter, delta: float) -> void:
	var powering := f.state == Fighter.State.CHARGE or f.state == Fighter.State.TRANSFORMING
	var active := powering or f.transformed or f.is_dashing() or f.state == Fighter.State.BEAM_CHARGE
	_aura.emitting = active and f.state != Fighter.State.KO
	_sparks.emitting = _aura.emitting and (powering or _transformed)
	var color := data.aura_transformed_color if (_transformed or f.state == Fighter.State.TRANSFORMING) else data.aura_color
	_aura.color = color
	_sparks.color = color.lightened(0.5)
	_aura_light.light_color = color
	var target_energy := 0.0
	if powering:
		target_energy = 5.0
	elif active:
		target_energy = 1.8
	_aura_light.light_energy = lerpf(_aura_light.light_energy, target_energy, minf(1.0, delta * 8.0))
	_aura.speed_scale = 1.6 if powering else 1.0


# --- Constructores de piezas --------------------------------------------------

func _joint(joint_name: String, parent: Node3D, pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = joint_name
	node.position = pos
	parent.add_child(node)
	_joints[joint_name] = node
	return node


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = pos
	instance.rotation = rot
	instance.scale = scl
	# Las piezas pequeñas (ojos, cejas, pulgares) no necesitan proyectar sombra.
	if mesh.get_aabb().size.length() * maxf(scl.x, maxf(scl.y, scl.z)) < 0.15:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


## Material con sombreado tipo anime (toon) y, si se pide, contorno negro.
func _material(color: Color, roughness: float, metallic := 0.0, outlined := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	mat.rim_enabled = true
	mat.rim = 0.4
	mat.rim_tint = 0.7
	if outlined:
		mat.next_pass = _outline
	return mat


## Material que brilla (pasa el umbral del glow): gemas y franjas de ki.
func _energy_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.lightened(0.3)
	mat.emission_enabled = true
	mat.emission = color.lightened(0.2)
	mat.emission_energy_multiplier = 2.6
	mat.roughness = 0.3
	return mat


func _glow_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


## Contorno: la misma malla un poco inflada, de un solo color y vista por dentro.
func _make_outline() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = OUTLINE_COLOR
	mat.cull_mode = BaseMaterial3D.CULL_FRONT
	mat.grow = true
	mat.grow_amount = OUTLINE_WIDTH
	return mat


# Las mallas se comparten entre piezas y luchadores (misma forma = misma malla)
# y usan pocos segmentos: con el sombreado toon y el contorno no se nota, y
# cada luchador pasa de ~300 000 a ~15 000 triángulos.
static var _mesh_cache := {}


static func _cached(key: String, make: Callable) -> Mesh:
	if not _mesh_cache.has(key):
		_mesh_cache[key] = make.call()
	return _mesh_cache[key]


func _sphere(radius: float) -> Mesh:
	# Las esferas pequeñas (ojos, brillos) necesitan aún menos detalle.
	var segments := 8 if radius < 0.05 else 16
	return _cached("s%.4f" % radius, func() -> Mesh:
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = segments
		mesh.rings = segments / 2
		return mesh)


func _capsule(radius: float, height: float) -> Mesh:
	return _cached("c%.4f_%.4f" % [radius, height], func() -> Mesh:
		var mesh := CapsuleMesh.new()
		mesh.radius = radius
		mesh.height = height
		mesh.radial_segments = 14
		mesh.rings = 2
		return mesh)


## Cilindro; con bottom_radius distinto queda en forma de tronco de cono.
func _cylinder(radius: float, height: float, bottom_radius := -1.0) -> Mesh:
	var bottom := radius if bottom_radius < 0.0 else bottom_radius
	return _cached("y%.4f_%.4f_%.4f" % [radius, height, bottom], func() -> Mesh:
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = bottom
		mesh.height = height
		mesh.radial_segments = 14
		mesh.rings = 1
		return mesh)


func _cone(radius: float, height: float) -> Mesh:
	return _cached("k%.4f_%.4f" % [radius, height], func() -> Mesh:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 8
		mesh.rings = 1
		mesh.cap_top = false
		return mesh)


func _torus(inner: float, outer: float) -> Mesh:
	return _cached("t%.4f_%.4f" % [inner, outer], func() -> Mesh:
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = 16
		mesh.ring_segments = 6
		return mesh)


func _box(size: Vector3) -> Mesh:
	return _cached("b%s" % size, func() -> Mesh:
		var mesh := BoxMesh.new()
		mesh.size = size
		return mesh)
