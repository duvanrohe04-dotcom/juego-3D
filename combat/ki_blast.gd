class_name KiBlast
extends Node3D
## Ráfaga de ki: proyectil rápido con un poco de persecución.

const SPEED := 42.0
const HOMING := 1.6
const LIFETIME := 2.5
const HIT_RADIUS := 1.0

var owner_fighter: Fighter
var velocity := Vector3.ZERO
var damage := 0.0
var color := Color.WHITE
var _age := 0.0
var _homing := true


func launch(fighter: Fighter, origin: Vector3, direction: Vector3, blast_damage: float, blast_color: Color) -> void:
	owner_fighter = fighter
	global_position = origin
	velocity = direction.normalized() * SPEED
	damage = blast_damage
	color = blast_color

	var core := MeshInstance3D.new()
	core.mesh = Effects.sphere_mesh(0.14, 12)
	core.material_override = Effects.glow_material(Color(1, 1, 1), 6.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)

	var shell := MeshInstance3D.new()
	shell.mesh = Effects.sphere_mesh(0.3, 12)
	shell.material_override = Effects.glow_material(color, 4.0, 0.6)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.0
	light.omni_range = 4.0
	add_child(light)

	# Estela: chispas que se quedan atrás en el mundo mientras la ráfaga avanza.
	var trail := CPUParticles3D.new()
	trail.local_coords = false
	trail.amount = 18
	trail.lifetime = 0.22
	trail.mesh = Effects.sphere_mesh(0.13, 6)
	trail.material_override = Effects.glow_material(color, 4.0)
	trail.spread = 180.0
	trail.initial_velocity_min = 0.2
	trail.initial_velocity_max = 1.0
	trail.gravity = Vector3.ZERO
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	trail.scale_amount_curve = shrink
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)

func _physics_process(delta: float) -> void:
	_age += delta
	if _age > LIFETIME:
		queue_free()
		return

	var target := owner_fighter.opponent
	if target != null and target.state != Fighter.State.KO:
		var to_target := target.get_chest_position() - global_position
		if to_target.length() < HIT_RADIUS:
			target.receive_hit(damage, velocity.normalized() * 3.0, owner_fighter, false, &"energy_hit")
			_explode(0.9)
			return
		# Deja de perseguir si ya pasó de largo
		if _homing and to_target.normalized().dot(velocity.normalized()) < 0.0:
			_homing = false
		if _homing:
			velocity = velocity.normalized().slerp(to_target.normalized(), minf(1.0, HOMING * delta)) * SPEED

	global_position += velocity * delta

	for node in get_tree().get_nodes_in_group(&"destructible"):
		var rock := node as DestructibleRock
		if rock != null and rock.hits_sphere(global_position, 0.3):
			rock.shatter()
			_explode(1.4)
			return
	if global_position.y < 0.1:
		Effects.scorch(get_parent(), global_position, 1.1, color)
		_explode(1.6)


func _explode(size: float) -> void:
	Effects.burst(get_parent(), global_position, color, size, 0.25)
	queue_free()
