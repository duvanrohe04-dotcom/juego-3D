class_name Fighter
extends CharacterBody3D
## Luchador: física, máquina de estados y combate.
## Recibe órdenes de un FighterController (jugador o IA) y delega
## lo visual a FighterModel.

enum State { NORMAL, ATTACK, HITSTUN, KNOCKBACK, BLOCK, CHARGE, BEAM_CHARGE, BEAM_FIRE, TRANSFORMING, KO }

const GRAVITY := 30.0
const ARENA_RADIUS := 120.0
const MAX_ALTITUDE := 70.0
const CHEST_HEIGHT := 1.4
const COMBO_MAX := 4
const COMBO_WINDOW := 0.6

const KI_REGEN := 4.0
## Distancia máxima a la que un golpe se lanza solo hacia el rival.
const LUNGE_RANGE := 14.0
const LUNGE_SPEED := 22.0
## Acometida de melee: al golpear, el luchador vuela hacia el rival desde cualquier
## distancia hasta alcanzarlo (estilo combate aéreo), con un tope de tiempo si huye.
const MELEE_RUSH_SPEED := 48.0
const MELEE_RUSH_MAX := 0.9
## Si el rival ataca a esta distancia, el dash se convierte en esquiva (teletransporte).
const DODGE_RANGE := 6.0
const KI_CHARGE_RATE := 30.0
const BLAST_KI_COST := 3.0
const DASH_KI_COST := 6.0
const TELEPORT_KI_COST := 20.0
const BEAM_KI_COST := 35.0
const TRANSFORM_KI_COST := 50.0
const TRANSFORM_DRAIN := 1.5
const TRANSFORM_TIME := 1.6
const BEAM_MIN_CHARGE := 0.5
const BEAM_MAX_CHARGE := 1.5

const ATTACKS := {
	"light": {"duration": 0.30, "hit_time": 0.12, "range": 3.0, "launch": false, "damage_mult": 1.0},
	"finisher": {"duration": 0.50, "hit_time": 0.22, "range": 3.2, "launch": true, "damage_mult": 1.8},
	"heavy": {"duration": 0.62, "hit_time": 0.32, "range": 3.4, "launch": true, "damage_mult": 1.0},
}

var data: CharacterData
var opponent: Fighter
var controller: FighterController
var model: FighterModel
var controls_enabled := true

var health := 0.0
var ki := 0.0
var state: State = State.NORMAL
var state_time := 0.0
var flying := false
var transformed := false
## Dinámicas de jefe (las ajusta StageDirector; en pelea normal no cambian nada).
## rage: fases de furia superadas (cada una suma poder y velocidad).
var rage := 0
## La transformación no gasta ki ni se puede cancelar.
var permanent_transform := false
## Superarmadura: los golpes ligeros no interrumpen lo que está haciendo.
var super_armor := false
## Multiplicador del daño recibido (< 1 = coraza).
var damage_taken_mult := 1.0

# Leídos por FighterModel para animar
var attack_kind := ""
var combo_step := 0
var blast_hand := 0
var blast_anim_time := 0.0

var _attack_hit_done := false
var _queued_light := false
var _queued_heavy := false
var _combo_timer := 0.0
var _dash_timer := 0.0
var _dash_dir := Vector3.ZERO
var _blast_cooldown := 0.0
var _beam_charge := 0.0
var _beam: Beam
var _stun_duration := 0.0
var _knock_velocity := Vector3.ZERO


func setup(character: CharacterData, fighter_controller: FighterController) -> void:
	data = character
	health = data.max_health
	ki = data.max_ki * 0.3
	collision_layer = 2
	collision_mask = 1 | 2
	add_to_group(&"fighters")  # la arena los consulta para la hierba reactiva y el viento al cargar

	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4 * data.body_scale
	capsule.height = 2.0 * data.body_scale
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	add_child(shape)

	model = FighterModel.new()
	add_child(model)
	model.build(data)

	controller = fighter_controller
	controller.fighter = self
	add_child(controller)


# --- Consultas públicas -------------------------------------------------------

func get_chest_position() -> Vector3:
	return global_position + Vector3.UP * CHEST_HEIGHT * data.body_scale


func speed_multiplier() -> float:
	return (data.transform_speed_mult if transformed else 1.0) * (1.0 + 0.08 * rage)


func power_multiplier() -> float:
	return (data.transform_power_mult if transformed else 1.0) * (1.0 + 0.15 * rage)


## Transformación inmediata (sin la animación de carga): la usan los jefes.
func force_transform() -> void:
	if state == State.KO:
		return
	ki = data.max_ki
	_set_transformed(true)


func is_dashing() -> bool:
	return _dash_timer > 0.0


func attack_progress() -> float:
	if state != State.ATTACK:
		return 0.0
	var duration: float = ATTACKS[attack_kind]["duration"]
	return clampf(state_time / duration, 0.0, 1.0)


func is_beam_clashing() -> bool:
	return _beam != null and is_instance_valid(_beam) and _beam.clashing


# --- Bucle principal ----------------------------------------------------------

func _physics_process(delta: float) -> void:
	if opponent == null:
		return
	state_time += delta
	controller.tick(delta)
	_tick_timers(delta)

	match state:
		State.NORMAL: _state_normal(delta)
		State.ATTACK: _state_attack(delta)
		State.HITSTUN: _state_hitstun(delta)
		State.KNOCKBACK: _state_knockback(delta)
		State.BLOCK: _state_block(delta)
		State.CHARGE: _state_charge(delta)
		State.BEAM_CHARGE: _state_beam_charge(delta)
		State.BEAM_FIRE: _state_beam_fire(delta)
		State.TRANSFORMING: _state_transforming(delta)
		State.KO: _state_ko(delta)

	if state != State.KO:
		_face_opponent(delta)
	move_and_slide()
	_after_move()
	model.animate(delta, self)


func _tick_timers(delta: float) -> void:
	_dash_timer -= delta
	_combo_timer -= delta
	_blast_cooldown -= delta
	blast_anim_time -= delta
	if transformed and permanent_transform:
		if state == State.NORMAL:
			ki += KI_REGEN * delta
	elif transformed:
		ki -= TRANSFORM_DRAIN * delta
		if ki <= 0.0:
			ki = 0.0
			_set_transformed(false)
	elif state == State.NORMAL:
		ki += KI_REGEN * delta
	ki = clampf(ki, 0.0, data.max_ki)


func _enter(new_state: State) -> void:
	state = new_state
	state_time = 0.0


# --- Estados ------------------------------------------------------------------

func _state_normal(delta: float) -> void:
	if _try_actions():
		return
	if _dash_timer > 0.0:
		velocity = _dash_dir * data.dash_speed * speed_multiplier()
		return

	var move_input := _move_input()
	var forward := _flat_direction_to_opponent()
	var right := forward.cross(Vector3.UP)
	var wish := forward * move_input.y + right * move_input.x
	if wish.length() > 1.0:
		wish = wish.normalized()

	var speed := (data.fly_speed if flying else data.ground_speed) * speed_multiplier()
	var accel := 10.0 if flying else 14.0
	var weight := minf(1.0, accel * delta)
	velocity.x = lerpf(velocity.x, wish.x * speed, weight)
	velocity.z = lerpf(velocity.z, wish.z * speed, weight)

	var vertical := _vertical_input()
	if not flying and vertical > 0.1:
		flying = true
	if flying:
		velocity.y = lerpf(velocity.y, vertical * speed * 0.8, weight)
	else:
		velocity.y -= GRAVITY * delta

	if _held(&"blast") and _blast_cooldown <= 0.0 and ki >= BLAST_KI_COST:
		_fire_blast()


## Devuelve true si la acción cambió de estado.
func _try_actions() -> bool:
	if _pressed(&"toggle_flight"):
		flying = not flying
	if _pressed(&"transform"):
		if transformed:
			if not permanent_transform:
				_set_transformed(false)
		elif ki >= TRANSFORM_KI_COST:
			_enter(State.TRANSFORMING)
			Audio.play(&"transform")
			GameEvents.camera_shake.emit(0.25, TRANSFORM_TIME)
			return true
	if _pressed(&"teleport") and ki >= TELEPORT_KI_COST:
		_teleport_behind_opponent()
	if _pressed(&"dash"):
		if _should_dodge():
			_teleport_behind_opponent()
		elif ki >= DASH_KI_COST and _dash_timer <= 0.0:
			_start_dash()
	if _pressed(&"light"):
		_start_light_attack()
		return true
	if _pressed(&"heavy"):
		_start_attack("heavy")
		return true
	if _pressed(&"beam") and ki >= BEAM_KI_COST:
		_enter(State.BEAM_CHARGE)
		Audio.play(&"beam_charge")
		return true
	if _held(&"block"):
		_enter(State.BLOCK)
		return true
	if _held(&"charge") and ki < data.max_ki:
		_enter(State.CHARGE)
		return true
	return false


func _state_attack(delta: float) -> void:
	var spec: Dictionary = ATTACKS[attack_kind]
	var hit_time: float = spec["hit_time"]
	var duration: float = spec["duration"]
	var attack_range: float = spec["range"]
	var to_opponent := opponent.get_chest_position() - get_chest_position()
	var dist := to_opponent.length()

	# Acometida teledirigida: mientras no haya golpeado, vuela hacia el rival desde
	# CUALQUIER distancia para que el puño/patada conecte (clave en un juego de vuelo).
	if not _attack_hit_done and dist > attack_range:
		if absf(to_opponent.y) > 1.0:
			flying = true
		velocity = to_opponent.normalized() * MELEE_RUSH_SPEED * speed_multiplier()
	else:
		velocity = velocity.move_toward(Vector3.ZERO, 60.0 * delta)
	if not flying:
		velocity.y -= GRAVITY * delta

	# Golpea al llegar al alcance (no antes del momento del golpe, para que cuadre
	# con la animación); si llegó tarde por perseguir, golpea en cuanto está cerca.
	if not _attack_hit_done and dist <= attack_range and state_time >= hit_time:
		_attack_hit_done = true
		_land_melee(spec)

	if state_time > hit_time and _pressed(&"light"):
		_queued_light = true
	if attack_kind != "heavy" and _pressed(&"heavy"):
		_queued_heavy = true

	# Termina al cumplir la duración (si ya golpeó o está en alcance) o si el rival huyó.
	var finished := state_time >= duration and (_attack_hit_done or dist <= attack_range)
	if finished or state_time >= MELEE_RUSH_MAX:
		_combo_timer = COMBO_WINDOW
		_enter(State.NORMAL)
		if _queued_heavy:
			_queued_heavy = false
			_queued_light = false
			_start_attack("heavy")
		elif _queued_light:
			_queued_light = false
			_start_light_attack()


func _state_hitstun(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, 30.0 * delta)
	if not flying:
		velocity.y -= GRAVITY * delta
	if state_time >= _stun_duration:
		_enter(State.NORMAL)


func _state_knockback(delta: float) -> void:
	velocity = _knock_velocity
	_knock_velocity = _knock_velocity.move_toward(Vector3.ZERO, 40.0 * delta)
	if state_time >= 0.65:
		_enter(State.NORMAL)


func _state_block(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, 40.0 * delta)
	if not flying:
		velocity.y -= GRAVITY * delta
	if not _held(&"block"):
		_enter(State.NORMAL)


func _state_charge(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, 40.0 * delta)
	if not flying:
		velocity.y -= GRAVITY * delta
	ki = minf(ki + KI_CHARGE_RATE * delta, data.max_ki)
	if fmod(state_time, 0.25) < delta:
		GameEvents.camera_shake.emit(0.08, 0.25)
	if fmod(state_time, 0.85) < delta:  # el rugido dura 1 s: se encadena, no se amontona
		Audio.play(&"charge", -3.5)  # rugido del aura mientras carga
	if not _held(&"charge") or ki >= data.max_ki:
		_enter(State.NORMAL)


func _state_beam_charge(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, 40.0 * delta)
	if not flying:
		velocity.y -= GRAVITY * delta
	_beam_charge = minf(state_time, BEAM_MAX_CHARGE)
	var released := not _held(&"beam") and state_time >= BEAM_MIN_CHARGE
	if released or state_time >= BEAM_MAX_CHARGE:
		_fire_beam()


func _state_beam_fire(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, 60.0 * delta)
	if not flying:
		velocity.y -= GRAVITY * delta
	if _beam == null or not is_instance_valid(_beam) or state_time > 10.0:
		_beam = null
		_enter(State.NORMAL)


func _state_transforming(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, 40.0 * delta)
	if not flying:
		velocity.y -= GRAVITY * delta
	if state_time >= TRANSFORM_TIME:
		ki -= TRANSFORM_KI_COST
		_set_transformed(true)
		_enter(State.NORMAL)


func _state_ko(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
	velocity.y -= GRAVITY * delta


# --- Acciones -----------------------------------------------------------------

func _start_light_attack() -> void:
	if _combo_timer <= 0.0:
		combo_step = 0
	combo_step += 1
	if combo_step >= COMBO_MAX:
		_start_attack("finisher")
		combo_step = 0
	else:
		_start_attack("light")


func _start_attack(kind: String) -> void:
	attack_kind = kind
	_attack_hit_done = false
	_queued_light = false
	_queued_heavy = false
	_enter(State.ATTACK)
	Audio.play(&"whoosh" if kind == "light" else &"whoosh_heavy")


func _land_melee(spec: Dictionary) -> void:
	var launch: bool = spec["launch"]
	var mult: float = spec["damage_mult"]
	var base := data.heavy_damage if attack_kind == "heavy" else data.melee_damage
	var damage := base * mult * power_multiplier()
	var direction := (opponent.get_chest_position() - get_chest_position()).normalized()
	var knockback := direction * (30.0 if launch else 3.0)
	if launch:
		knockback.y += 5.0
	opponent.receive_hit(damage, knockback, self, launch, &"finisher" if attack_kind == "finisher" else &"")
	ki = minf(ki + 3.0, data.max_ki)


func _fire_blast() -> void:
	_blast_cooldown = 0.13
	ki -= BLAST_KI_COST
	blast_hand = 1 - blast_hand
	blast_anim_time = 0.15
	Audio.play(&"blast", -3.0)
	var side := global_basis.x * (0.35 if blast_hand == 0 else -0.35)
	var origin := get_chest_position() - global_basis.z * 0.8 + side
	var direction := (opponent.get_chest_position() - origin).normalized()
	var blast := KiBlast.new()
	get_parent().add_child(blast)
	blast.launch(self, origin, direction, data.blast_damage * power_multiplier(), data.ki_color)


func _fire_beam() -> void:
	ki -= BEAM_KI_COST
	var charge_ratio := _beam_charge / BEAM_MAX_CHARGE
	var power := (0.6 + charge_ratio * 0.6) * power_multiplier()
	var origin := get_chest_position() - global_basis.z * 0.9
	var direction := (opponent.get_chest_position() - origin).normalized()
	_beam = Beam.new()
	get_parent().add_child(_beam)
	_beam.launch(self, origin, direction, data.beam_damage * power, data.ki_color, 0.45 + 0.35 * power)
	_beam.finished.connect(_on_beam_finished)
	_enter(State.BEAM_FIRE)
	Audio.play(&"beam_fire")
	GameEvents.announce.emit(data.beam_name, data.ki_color.lightened(0.3))
	GameEvents.camera_shake.emit(0.3, 0.4)


func _on_beam_finished() -> void:
	_beam = null
	if state == State.BEAM_FIRE:
		_enter(State.NORMAL)


func _cancel_beam() -> void:
	if _beam != null and is_instance_valid(_beam):
		_beam.stop()
	_beam = null


func _start_dash() -> void:
	var move_input := _move_input()
	var forward := _flat_direction_to_opponent()
	var right := forward.cross(Vector3.UP)
	var direction := forward * move_input.y + right * move_input.x
	if flying:
		direction.y = _vertical_input()
	if direction.length() < 0.1:
		direction = (opponent.get_chest_position() - get_chest_position()) if flying else forward
	_dash_dir = direction.normalized()
	if _dash_dir.y > 0.2:
		flying = true
	_dash_timer = 0.22
	ki -= DASH_KI_COST
	Audio.play(&"dash")
	Effects.burst(get_parent(), get_chest_position(), data.aura_color, 1.6, 0.25)


## Esquiva automática: dash justo cuando el rival ataca de cerca o lanza un rayo.
func _should_dodge() -> bool:
	if ki < TELEPORT_KI_COST:
		return false
	if opponent.state == State.BEAM_FIRE:
		return true
	var close := global_position.distance_to(opponent.global_position) <= DODGE_RANGE
	return close and opponent.state == State.ATTACK


func _teleport_behind_opponent() -> void:
	ki -= TELEPORT_KI_COST
	Audio.play(&"teleport")
	Effects.vanish(get_parent(), get_chest_position(), data.aura_color)
	var behind := opponent.global_position + _flat_direction_to_opponent() * 2.6
	behind.y = maxf(opponent.global_position.y, 0.0)
	global_position = behind
	velocity = Vector3.ZERO
	if behind.y > 0.5:
		flying = true
	_face_opponent(1.0, true)
	Effects.vanish(get_parent(), get_chest_position(), data.aura_color)


func _set_transformed(active: bool) -> void:
	if transformed == active:
		return
	transformed = active
	model.set_transformed(active)
	if active:
		var color := data.aura_transformed_color
		Effects.burst(get_parent(), get_chest_position(), color, 9.0, 0.6)
		Effects.shockwave(get_parent(), global_position + Vector3.UP * 0.2, color, 18.0)
		# La energía recorre el suelo de la arena (más fuerte si está cerca del suelo).
		Effects.ground_shock(get_parent(), global_position, clampf(1.3 - global_position.y / 12.0, 0.3, 1.3), color)
		GameEvents.camera_shake.emit(0.9, 0.5)
		GameEvents.announce.emit(data.transform_name, color.lightened(0.3))


# --- Recibir daño -------------------------------------------------------------

## `impact_sound` reemplaza el golpe por defecto (remate del combo, impacto de ki...).
func receive_hit(amount: float, knockback: Vector3, attacker: Fighter, launch: bool, impact_sound := &"") -> void:
	if state == State.KO or state == State.TRANSFORMING:
		return
	var hit_position := get_chest_position()
	amount *= damage_taken_mult

	if state == State.BLOCK and _is_facing(attacker.global_position):
		health = maxf(health - amount * 0.2, 1.0)
		velocity += knockback * 0.15
		ki = minf(ki + 2.0, data.max_ki)
		Effects.sparks(get_parent(), hit_position, Color(0.7, 0.9, 1.0), 14, 7.0)
		Audio.play(&"block")
		model.react(true, false)
		GameEvents.fighter_damaged.emit(self, amount * 0.2, attacker)
		return

	health = maxf(health - amount, 0.0)
	model.react(false, launch)
	if impact_sound != &"":
		Audio.play(impact_sound)
	else:
		Audio.play(&"hit_heavy" if launch or amount >= 60.0 else &"hit_light")
	GameEvents.fighter_damaged.emit(self, amount, attacker)
	_cancel_beam()
	Effects.burst(get_parent(), hit_position, Color(1.0, 0.95, 0.8), 1.4 if not launch else 2.6, 0.18)
	Effects.sparks(get_parent(), hit_position, attacker.data.ki_color, 10 if not launch else 18, 10.0)

	if health <= 0.0:
		_knock_out(knockback)
		return
	if super_armor and not launch:
		# Aguanta el golpe sin inmutarse: solo un leve empujón.
		velocity += knockback * 0.2
		GameEvents.hit_stop.emit(0.02)
		return
	if launch:
		_knock_velocity = knockback
		flying = true
		_enter(State.KNOCKBACK)
		GameEvents.camera_shake.emit(0.5, 0.25)
		GameEvents.hit_stop.emit(0.07)
	else:
		_stun_duration = 0.35
		velocity = knockback
		_enter(State.HITSTUN)
		GameEvents.hit_stop.emit(0.025)


## KO directo (p. ej. cuando se acaba el tiempo en un nivel contrarreloj).
func force_knock_out() -> void:
	if state == State.KO:
		return
	health = 0.0
	_knock_out(Vector3.UP * 4.0)


func _knock_out(knockback: Vector3) -> void:
	_set_transformed(false)
	flying = false
	velocity = knockback * 1.3 + Vector3.UP * 6.0
	_enter(State.KO)
	Audio.play(&"ko")
	GameEvents.camera_shake.emit(1.0, 0.6)
	GameEvents.fighter_ko.emit(self)


# --- Utilidades ---------------------------------------------------------------

func _after_move() -> void:
	for i in get_slide_collision_count():
		var rock := get_slide_collision(i).get_collider() as DestructibleRock
		if rock != null and (state == State.KNOCKBACK or state == State.KO or is_dashing()):
			rock.shatter()

	if state == State.KNOCKBACK and is_on_floor() and state_time > 0.1:
		Effects.crater(get_parent(), global_position, 2.5)
		Audio.play(&"boom", -4.0)
		Effects.burst(get_parent(), global_position, Color(1, 0.85, 0.6), 4.0, 0.35)
		GameEvents.camera_shake.emit(0.6, 0.3)
		flying = false
		_stun_duration = 0.4
		_enter(State.HITSTUN)

	if flying and state == State.NORMAL and is_on_floor() and _vertical_input() < -0.1:
		flying = false

	var flat := Vector2(global_position.x, global_position.z)
	if flat.length() > ARENA_RADIUS:
		flat = flat.normalized() * ARENA_RADIUS
		global_position.x = flat.x
		global_position.z = flat.y
	global_position.y = minf(global_position.y, MAX_ALTITUDE)


func _face_opponent(delta: float, instant := false) -> void:
	var to_opponent := opponent.global_position - global_position
	to_opponent.y = 0.0
	if to_opponent.length_squared() < 0.0001:
		return
	var target_yaw := atan2(-to_opponent.x, -to_opponent.z)
	rotation.y = target_yaw if instant else lerp_angle(rotation.y, target_yaw, minf(1.0, 14.0 * delta))


func _flat_direction_to_opponent() -> Vector3:
	var to_opponent := opponent.global_position - global_position
	to_opponent.y = 0.0
	if to_opponent.length_squared() < 0.0001:
		return -global_basis.z
	return to_opponent.normalized()


func _is_facing(point: Vector3) -> bool:
	var to_point := point - global_position
	to_point.y = 0.0
	return to_point.normalized().dot(-global_basis.z) > 0.2


func _move_input() -> Vector2:
	return controller.get_move() if controls_enabled else Vector2.ZERO


func _vertical_input() -> float:
	return controller.get_vertical() if controls_enabled else 0.0


func _pressed(action: StringName) -> bool:
	return controls_enabled and controller.is_pressed(action)


func _held(action: StringName) -> bool:
	return controls_enabled and controller.is_held(action)
