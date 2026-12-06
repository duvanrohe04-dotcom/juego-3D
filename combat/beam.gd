class_name Beam
extends Node3D
## Rayo de energía cargado. Crece desde las manos hacia el rival;
## si se encuentra con otro rayo, BattleManager inicia un BeamClash.

signal finished

const SPEED := 55.0
const MAX_LENGTH := 140.0

var owner_fighter: Fighter
var direction := Vector3.FORWARD
var damage := 0.0
var color := Color.WHITE
var width := 0.6
var length := 0.0
var clashing := false
var active := true

var _core: MeshInstance3D
var _shell: MeshInstance3D
var _tip: MeshInstance3D
var _muzzle: MeshInstance3D
var _tip_light: OmniLight3D
var _time := 0.0


func launch(fighter: Fighter, origin: Vector3, beam_direction: Vector3, beam_damage: float, beam_color: Color, beam_width: float) -> void:
	owner_fighter = fighter
	damage = beam_damage
	color = beam_color
	width = beam_width
	global_position = origin
	aim(beam_direction)
	_build_visuals()
	add_to_group(&"beams")


func aim(new_direction: Vector3) -> void:
	direction = new_direction.normalized()
	var up := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	look_at(global_position + direction, up)


func tip_position() -> Vector3:
	return global_position + direction * length


func stop() -> void:
	if not active:
		return
	active = false
	clashing = false
	remove_from_group(&"beams")
	finished.emit()
	var tween := create_tween().set_parallel(true)
	for part in [_core, _shell, _tip, _muzzle]:
		tween.tween_property(part, "scale", Vector3(0.01, part.scale.y, 0.01), 0.3)
	tween.tween_property(_tip_light, "light_energy", 0.0, 0.3)
	tween.chain().tween_callback(queue_free)


func _physics_process(delta: float) -> void:
	if not active:
		return
	_time += delta
	if not clashing:
		length = minf(length + SPEED * delta, MAX_LENGTH)
		_check_hits()
	if active:
		_update_visuals()


func _check_hits() -> void:
	var tip := tip_position()
	var target := owner_fighter.opponent
	if target != null and target.state != Fighter.State.KO:
		var chest := target.get_chest_position()
		var closest := Geometry3D.get_closest_point_to_segment(chest, global_position, tip)
		if closest.distance_to(chest) < width + 0.9:
			target.receive_hit(damage, direction * 32.0 + Vector3.UP * 4.0, owner_fighter, true)
			Effects.burst(get_parent(), chest, color, 7.0, 0.6)
			Effects.shockwave(get_parent(), chest, color, 10.0)
			Audio.play(&"boom")
			GameEvents.camera_shake.emit(0.9, 0.5)
			stop()
			return

	for node in get_tree().get_nodes_in_group(&"destructible"):
		var rock := node as DestructibleRock
		if rock != null and rock.hits_sphere(tip, width):
			rock.shatter()

	if tip.y <= 0.2:
		Effects.burst(get_parent(), tip, color, 9.0, 0.7)
		Effects.crater(get_parent(), tip, 5.0, color)
		Audio.play(&"boom")
		GameEvents.camera_shake.emit(0.7, 0.4)
		stop()
	elif length >= MAX_LENGTH:
		stop()


func _build_visuals() -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.height = 1.0
	cylinder.radial_segments = 24

	_core = _make_part(cylinder, Effects.glow_material(Color(1, 1, 1), 8.0))
	_shell = _make_part(cylinder, Effects.glow_material(color, 4.0, 0.55))
	for part in [_core, _shell]:
		part.rotation_degrees.x = -90.0

	_tip = _make_part(Effects.sphere_mesh(1.0), Effects.glow_material(color.lightened(0.3), 6.0, 0.8))
	_muzzle = _make_part(Effects.sphere_mesh(1.0), Effects.glow_material(color.lightened(0.3), 6.0, 0.8))

	# Chispas que salen despedidas de la punta del rayo.
	var tip_sparks := CPUParticles3D.new()
	tip_sparks.local_coords = false
	tip_sparks.amount = 30
	tip_sparks.lifetime = 0.35
	var streak := BoxMesh.new()
	streak.size = Vector3(0.05, 0.5, 0.05)
	tip_sparks.mesh = streak
	tip_sparks.material_override = Effects.glow_material(color.lightened(0.4), 6.0)
	tip_sparks.particle_flag_align_y = true
	tip_sparks.direction = Vector3(0, 0, 1)
	tip_sparks.spread = 70.0
	tip_sparks.initial_velocity_min = 8.0
	tip_sparks.initial_velocity_max = 18.0
	tip_sparks.gravity = Vector3.ZERO
	tip_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tip.add_child(tip_sparks)

	_tip_light = OmniLight3D.new()
	_tip_light.light_color = color
	_tip_light.light_energy = 8.0
	_tip_light.omni_range = 12.0
	add_child(_tip_light)


func _make_part(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func _update_visuals() -> void:
	var pulse := 1.0 + sin(_time * 40.0) * 0.06
	var visible_length := maxf(length, 0.01)
	var w := width * pulse
	_core.scale = Vector3(w * 0.9, visible_length, w * 0.9)
	_core.position = Vector3(0, 0, -visible_length * 0.5)
	_shell.scale = Vector3(w * 2.0, visible_length, w * 2.0)
	_shell.position = _core.position
	_tip.scale = Vector3.ONE * w * 1.6
	_tip.position = Vector3(0, 0, -visible_length)
	_muzzle.scale = Vector3.ONE * w * 1.3
	_tip_light.position = _tip.position
