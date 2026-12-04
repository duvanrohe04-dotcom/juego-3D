class_name FightCamera
extends Camera3D
## Cámara en tercera persona por detrás del jugador, siempre encuadrando
## al rival. Tiembla con los impactos (GameEvents.camera_shake).

@export var distance := 6.5
@export var height := 2.0
@export var side_offset := 1.3
@export var follow_speed := 8.0

var target: Fighter
var _shake_strength := 0.0
var _shake_time := 0.0
var _last_forward := Vector3.FORWARD


func _ready() -> void:
	fov = 65.0
	far = 4000.0
	make_current()
	GameEvents.camera_shake.connect(shake)


func follow(fighter: Fighter) -> void:
	target = fighter
	global_position = _desired_position()


func shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time = maxf(_shake_time, duration)


func _physics_process(delta: float) -> void:
	if target == null or target.opponent == null:
		return
	global_position = global_position.lerp(_desired_position(), minf(1.0, follow_speed * delta))

	var me := target.get_chest_position()
	var to_opponent := target.opponent.get_chest_position() - me
	var look_point := me + to_opponent.limit_length(12.0) * 0.5

	var offset := Vector3.ZERO
	if _shake_time > 0.0:
		_shake_time -= delta
		offset = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake_strength * 0.3
	else:
		_shake_strength = 0.0
	if global_position.distance_to(look_point) > 0.1:
		look_at(look_point + offset, Vector3.UP)


func _desired_position() -> Vector3:
	var me := target.get_chest_position()
	var to_opponent := target.opponent.get_chest_position() - me
	var flat := Vector3(to_opponent.x, 0, to_opponent.z)
	if flat.length() > 0.5:
		_last_forward = flat.normalized()
	var right := _last_forward.cross(Vector3.UP)
	var desired := me - _last_forward * distance + Vector3.UP * height + right * side_offset
	desired.y += clampf(-to_opponent.y * 0.25, -3.0, 3.0)
	desired.y = maxf(desired.y, 0.6)
	return desired
