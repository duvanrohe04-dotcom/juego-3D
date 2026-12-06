class_name BeamClash
extends Node3D
## Choque de rayos: dos rayos se empujan. Cada pulsación del botón de rayo
## empuja el punto de choque; quien llega al otro lado gana.

const MAX_DURATION := 7.0
const PUSH_PER_PRESS := 0.035
const PASSIVE_PUSH := 0.04
const WIN_THRESHOLD := 0.97

var a: Beam
var b: Beam
## Fracción de la distancia entre ambos que cubre el rayo "a".
var balance := 0.5
var _time := 0.0
var _shake_timer := 0.0
var _flare: MeshInstance3D
var _light: OmniLight3D
var _resolved := false


func start(beam_a: Beam, beam_b: Beam) -> void:
	a = beam_a
	b = beam_b
	a.clashing = true
	b.clashing = true
	var axis := b.global_position - a.global_position
	var total := maxf(axis.length(), 0.01)
	balance = clampf(a.length / total, 0.15, 0.85)
	# Alinea ambos rayos en la misma línea para que las puntas coincidan
	a.aim(axis)
	b.aim(-axis)

	var mixed := a.color.lerp(b.color, 0.5).lightened(0.4)
	_flare = MeshInstance3D.new()
	_flare.mesh = Effects.sphere_mesh(1.0)
	_flare.material_override = Effects.glow_material(mixed, 8.0, 0.85)
	_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flare)
	_light = OmniLight3D.new()
	_light.light_color = mixed
	_light.light_energy = 12.0
	_light.omni_range = 25.0
	add_child(_light)

	GameEvents.announce.emit("¡CHOQUE DE RAYOS! ¡Toca RAYO rápido!" if Platform.is_touch() else "¡CHOQUE DE RAYOS! ¡Pulsa E rápido!", Color(1, 0.9, 0.4))


func _physics_process(delta: float) -> void:
	if _resolved:
		return
	if not _beam_ok(a) or not _beam_ok(b):
		_finish()
		return
	_time += delta

	balance += _push(a, delta) - _push(b, delta)
	balance = clampf(balance, 0.0, 1.0)

	var total := a.global_position.distance_to(b.global_position)
	a.length = total * balance
	b.length = total * (1.0 - balance)
	global_position = a.tip_position()

	var size := 2.5 + sin(_time * 30.0) * 0.4
	_flare.scale = Vector3.ONE * size
	_shake_timer -= delta
	if _shake_timer <= 0.0:
		_shake_timer = 0.15
		GameEvents.camera_shake.emit(0.25, 0.2)
		Effects.sparks(get_parent(), global_position, a.color.lerp(b.color, randf()), 16, 14.0)
		Audio.play(&"clash", -2.0)

	if balance >= WIN_THRESHOLD:
		_resolve(a, b)
	elif balance <= 1.0 - WIN_THRESHOLD:
		_resolve(b, a)
	elif _time >= MAX_DURATION:
		_draw()


func _push(beam: Beam, delta: float) -> float:
	var fighter := beam.owner_fighter
	var push := PASSIVE_PUSH * delta * fighter.power_multiplier()
	if fighter.controls_enabled and fighter.controller.is_pressed(&"beam"):
		push += PUSH_PER_PRESS * fighter.power_multiplier()
	return push


func _resolve(winner: Beam, loser: Beam) -> void:
	_resolved = true
	var victim := loser.owner_fighter
	var hit_point := victim.get_chest_position()
	var push_dir := winner.direction
	var damage := winner.damage * 1.3
	var attacker := winner.owner_fighter
	loser.stop()
	winner.stop()
	victim.receive_hit(damage, push_dir * 38.0 + Vector3.UP * 5.0, attacker, true)
	Effects.burst(get_parent(), hit_point, winner.color, 12.0, 0.8)
	Effects.shockwave(get_parent(), hit_point, winner.color, 22.0)
	Audio.play(&"boom")
	GameEvents.camera_shake.emit(1.2, 0.6)
	_finish()


func _draw() -> void:
	_resolved = true
	var point := global_position
	var fighter_a := a.owner_fighter
	var fighter_b := b.owner_fighter
	var damage_a := a.damage * 0.4
	var damage_b := b.damage * 0.4
	a.stop()
	b.stop()
	fighter_a.receive_hit(damage_b, -a.direction * 25.0, fighter_b, true)
	fighter_b.receive_hit(damage_a, -b.direction * 25.0, fighter_a, true)
	Effects.burst(get_parent(), point, Color(1, 1, 1), 14.0, 0.9)
	Effects.shockwave(get_parent(), point, Color(1, 0.9, 0.7), 26.0)
	Audio.play(&"boom")
	GameEvents.camera_shake.emit(1.4, 0.7)
	_finish()


func _beam_ok(beam) -> bool:  # sin tipo: puede llegar una instancia ya liberada
	return beam != null and is_instance_valid(beam) and beam.active


func _finish() -> void:
	_resolved = true
	for beam in [a, b]:
		if _beam_ok(beam):
			beam.clashing = false
	queue_free()
