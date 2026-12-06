class_name DestructibleRock
extends StaticBody3D
## Roca que se rompe en pedazos con golpes fuertes, rayos o ráfagas.

var radius := 1.0
var height := 1.0
var _material: Material
var _color := Color.GRAY
var _broken := false


func setup(mesh: Mesh, mat: Material, shape: Shape3D, shape_offset: Vector3, rock_radius: float, rock_height: float, color: Color) -> void:
	radius = rock_radius
	height = rock_height
	_material = mat
	_color = color
	collision_layer = 1
	collision_mask = 0
	add_to_group(&"destructible")

	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = shape_offset
	add_child(instance)

	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = shape_offset
	add_child(collision)


func center() -> Vector3:
	return global_position + Vector3.UP * height * 0.5


## ¿Una esfera en `point` con radio `r` toca la roca? (eje vertical de la roca)
func hits_sphere(point: Vector3, r: float) -> bool:
	if point.y < global_position.y - r or point.y > global_position.y + height + r:
		return false
	var flat := Vector2(point.x - global_position.x, point.z - global_position.z)
	return flat.length() <= radius + r


func shatter() -> void:
	if _broken:
		return
	_broken = true
	Audio.play(&"rock")
	var parent := get_parent()
	var origin := center()
	Effects.burst(parent, origin, Color(1, 0.8, 0.5), radius * 2.5, 0.45)
	Effects.sparks(parent, origin, _color.lightened(0.3), 20, 10.0)
	GameEvents.camera_shake.emit(0.35, 0.25)

	var pieces := clampi(int(radius * 5.0), 6, 14)
	for i in pieces:
		_spawn_debris(parent, origin + Vector3(randf_range(-radius, radius), randf_range(-height, height) * 0.4, randf_range(-radius, radius)))
	queue_free()


func _spawn_debris(parent: Node, pos: Vector3) -> void:
	var size := Vector3.ONE * randf_range(0.25, 0.6) * clampf(radius, 1.0, 3.0)
	var box := BoxMesh.new()
	box.size = size
	var shape := BoxShape3D.new()
	shape.size = size

	var body := RigidBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 1
	var instance := MeshInstance3D.new()
	instance.mesh = box
	instance.material_override = _material
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	body.global_position = pos
	body.linear_velocity = Vector3(randf_range(-8, 8), randf_range(5, 14), randf_range(-8, 8))
	body.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))

	var tween := body.create_tween()
	tween.tween_interval(3.5)
	tween.tween_property(instance, "scale", Vector3.ONE * 0.01, 0.6)
	tween.tween_callback(body.queue_free)
