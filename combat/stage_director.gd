class_name StageDirector
extends Node3D
## Dinámicas de un nivel durante la pelea:
## - Jefes: fases de furia (se transforman, se curan un poco y aprietan más),
##   transformación permanente, regeneración, coraza y superarmadura.
## - Peligros del escenario: lluvia de meteoritos o tormenta de rayos. Cada impacto
##   se avisa con una marca en el suelo y golpea a quien esté dentro (¡también al rival!).
## Solo se añade en el Modo Niveles cuando el nivel tiene alguna dinámica.

const WARN_TIME := 1.3
const HAZARD_RADIUS := 4.2
const METEOR_COLOR := Color(1.0, 0.45, 0.12)
const LIGHTNING_COLOR := Color(0.6, 0.85, 1.0)

var stage: StageData
var player: Fighter
var rival: Fighter

const PULSE_SPEED := 22.0
const PULSE_MAX := 70.0
const PULSE_HEIGHT := 2.6
const ORB_INTERVAL := 8.0
const ORB_LIFETIME := 11.0
const ORB_RADIUS := 2.4
const TURRET_TOUCH := 3.0
const TURRET_HEIGHT := 3.0

var _thresholds: Array[float] = []
var _phase := 0
var _hazard_timer := 0.0
var _started := false
var _pulses: Array[Dictionary] = []
var _orbs: Array[Dictionary] = []
var _orb_timer := 4.0
var _turrets: Array[Dictionary] = []
var _time_left := 0.0
var _timer_label: Label
var _warned := {}


func setup(stage_data: StageData, player_fighter: Fighter, rival_fighter: Fighter) -> void:
	stage = stage_data
	player = player_fighter
	rival = rival_fighter
	rival.damage_taken_mult = 1.0 - stage.armor
	rival.super_armor = stage.super_armor
	if stage.boss_phases == 1:
		_thresholds = [0.5]
	elif stage.boss_phases >= 2:
		_thresholds = [0.6, 0.3]
	_hazard_timer = stage.hazard_interval * 0.6
	_time_left = stage.time_limit
	if stage.time_limit > 0.0:
		_make_timer_label()


func _physics_process(delta: float) -> void:
	_update_pulses(delta)  # los anillos ya lanzados terminan de expandirse
	if stage == null or not _fight_running():
		return
	if not _started:
		_started = true
		if stage.start_transformed:
			rival.permanent_transform = true
			rival.force_transform()
		for i in stage.turrets:
			_spawn_turret(i)

	if stage.ki_drain > 0.0:
		# Anula la recarga natural y además resta ki (cargar con Q sigue funcionando).
		var natural := Fighter.KI_REGEN if player.state == Fighter.State.NORMAL and not player.transformed else 0.0
		player.ki = maxf(player.ki - (stage.ki_drain + natural) * delta, 0.0)
	if stage.time_limit > 0.0:
		_update_timer(delta)
	if stage.power_orbs:
		_update_orbs(delta)
	if not _turrets.is_empty():
		_update_turrets(delta)

	if stage.regen > 0.0 and rival.health > 0.0:
		rival.health = minf(rival.health + stage.regen * delta, rival.data.max_health)

	if _phase < _thresholds.size() and rival.health <= rival.data.max_health * _thresholds[_phase]:
		_enter_rage()

	if stage.hazard > 0:
		_hazard_timer -= delta
		if _hazard_timer <= 0.0:
			# Con el jefe furioso los peligros caen más seguido.
			_hazard_timer = stage.hazard_interval * randf_range(0.8, 1.2) / (1.0 + 0.25 * _phase)
			_spawn_hazard()


func _fight_running() -> bool:
	return player.controls_enabled and rival.controls_enabled \
		and player.state != Fighter.State.KO and rival.state != Fighter.State.KO


# --- Fases de furia ---------------------------------------------------------------

func _enter_rage() -> void:
	_phase += 1
	rival.rage = _phase
	rival.permanent_transform = true
	rival.health = minf(rival.health + rival.data.max_health * 0.08, rival.data.max_health)
	rival.force_transform()
	var ai := rival.controller as AIController
	if ai:
		ai.aggression = minf(ai.aggression + 0.08, 1.0)
		ai.think_min *= 0.85
		ai.think_max *= 0.85
		ai.reflex = minf(ai.reflex + 0.12, 1.0)
		ai.clash_mash_rate += 1.0
	var color := rival.data.aura_transformed_color
	var parent := get_parent()
	Effects.shockwave(parent, rival.global_position + Vector3.UP * 0.3, color, 26.0)
	Effects.burst(parent, rival.get_chest_position(), color, 6.0, 0.7)
	GameEvents.camera_shake.emit(1.0, 0.8)
	Audio.play(&"boom")
	var label := "¡FURIA FINAL!" if _phase == _thresholds.size() and _thresholds.size() > 1 else "¡FASE %d!" % (_phase + 1)
	GameEvents.announce.emit("%s\n%s SE ENFURECE" % [label, rival.data.display_name.to_upper()], color.lightened(0.3))


# --- Peligros del escenario --------------------------------------------------------

func _spawn_hazard() -> void:
	if stage.hazard == 3:
		_spawn_pulse()
		return
	# Casi siempre apunta al jugador; a veces al rival o a un punto cercano.
	var target := player if randf() < 0.7 else rival
	var spot := target.global_position + Vector3(randf_range(-2.5, 2.5), 0.0, randf_range(-2.5, 2.5))
	spot.y = 0.0
	var lightning := stage.hazard == 2
	var color := LIGHTNING_COLOR if lightning else METEOR_COLOR
	var marker := _make_marker(spot, color)
	var meteor: Node3D = null
	if not lightning:
		meteor = _make_meteor(spot)
	await get_tree().create_timer(WARN_TIME, false).timeout
	if is_instance_valid(marker):
		marker.queue_free()
	if is_instance_valid(meteor):
		meteor.queue_free()
	if not is_inside_tree() or not _fight_running():
		return
	_strike(spot, color, lightning)


func _strike(spot: Vector3, color: Color, lightning: bool) -> void:
	var parent := get_parent()
	if lightning:
		_make_bolt(spot)
		Audio.play(&"clash")
	Audio.play(&"boom", -3.0)
	Effects.burst(parent, spot + Vector3.UP * 0.8, color, 4.0, 0.45)
	Effects.shockwave(parent, spot + Vector3.UP * 0.2, color, HAZARD_RADIUS * 1.6)
	Effects.crater(parent, spot, 2.6)
	Effects.sparks(parent, spot + Vector3.UP, color, 22, 14.0)
	GameEvents.camera_shake.emit(0.45, 0.3)
	var damage := 70.0 * stage.damage_mult
	for fighter in [player, rival]:
		var f := fighter as Fighter
		var offset := f.global_position - spot
		var flat := Vector2(offset.x, offset.z).length()
		# El rayo es una columna (alcanza a quien vuele encima); el meteorito, el suelo.
		var reach := offset.y < 60.0 if lightning else offset.y < 5.0
		if flat < HAZARD_RADIUS and reach:
			var push := Vector3(offset.x, 0.0, offset.z).normalized() * 22.0 + Vector3.UP * 8.0
			f.receive_hit(damage, push, f.opponent, true, &"energy_hit")


func _make_marker(spot: Vector3, color: Color) -> Node3D:
	var marker := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = HAZARD_RADIUS
	disc.bottom_radius = HAZARD_RADIUS
	disc.height = 0.04
	disc.radial_segments = 32
	marker.mesh = disc
	var mat := Effects.glow_material(color, 2.5, 0.35)
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(marker)
	marker.global_position = spot + Vector3.UP * 0.06
	marker.scale = Vector3(0.2, 1.0, 0.2)
	var tween := marker.create_tween()
	tween.tween_property(marker, "scale", Vector3.ONE, WARN_TIME * 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Parpadeo cada vez más rápido: avisa de que está por caer.
	for i in 5:
		var t := WARN_TIME * 0.1 * (1.0 - i * 0.12)
		tween.tween_property(mat, "emission_energy_multiplier", 6.0, t)
		tween.tween_property(mat, "emission_energy_multiplier", 1.5, t)
	return marker


func _make_meteor(spot: Vector3) -> Node3D:
	var meteor := MeshInstance3D.new()
	meteor.mesh = Effects.sphere_mesh(1.1, 12)
	meteor.material_override = Effects.glow_material(METEOR_COLOR, 6.0)
	meteor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(meteor)
	var start := spot + Vector3(randf_range(-30.0, 30.0), 70.0, randf_range(-30.0, 30.0))
	meteor.global_position = start
	var trail := CPUParticles3D.new()
	trail.amount = maxi(8, int(24 * Effects.vfx_scale))
	trail.lifetime = 0.4
	trail.mesh = Effects.sphere_mesh(0.5, 6)
	trail.material_override = Effects.glow_material(METEOR_COLOR, 4.0, 0.7)
	trail.spread = 25.0
	trail.gravity = Vector3.ZERO
	trail.scale_amount_min = 0.6
	trail.scale_amount_max = 1.4
	meteor.add_child(trail)
	var tween := meteor.create_tween()
	tween.tween_interval(WARN_TIME * 0.45)
	tween.tween_property(meteor, "global_position", spot, WARN_TIME * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return meteor


# --- Pulso del vacío: anillo que sale del centro; se esquiva volando o saltando ---------

func _spawn_pulse() -> void:
	var color := rival.data.aura_transformed_color
	var center := Vector3(0.0, 0.3, 0.0)
	Effects.burst(get_parent(), center + Vector3.UP, color, 3.5, 0.9)
	Audio.play(&"beam_charge", -4.0)
	GameEvents.announce.emit("¡PULSO DEL VACÍO! ¡VUELA!", color.lightened(0.35))
	await get_tree().create_timer(0.9, false).timeout
	if not is_inside_tree() or not _fight_running():
		return
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.93
	torus.outer_radius = 1.0
	torus.rings = 64
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = Effects.glow_material(color, 6.0, 0.85)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(ring)
	ring.global_position = center
	ring.scale = Vector3(1.0, PULSE_HEIGHT / 0.07, 1.0)
	Audio.play(&"boom", -2.0)
	GameEvents.camera_shake.emit(0.5, 0.4)
	_pulses.append({"node": ring, "radius": 1.0, "hit": {}})


func _update_pulses(delta: float) -> void:
	for pulse in _pulses.duplicate():
		var ring: MeshInstance3D = pulse["node"]
		if not is_instance_valid(ring):
			_pulses.erase(pulse)
			continue
		var r: float = pulse["radius"] + PULSE_SPEED * delta
		pulse["radius"] = r
		ring.scale = Vector3(r, PULSE_HEIGHT / 0.07, r)
		var mat := ring.material_override as StandardMaterial3D
		mat.emission_energy_multiplier = 6.0 * (1.0 - r / PULSE_MAX)
		if player != null and player.state != Fighter.State.KO and rival.state != Fighter.State.KO:
			for f in [player, rival]:
				var fighter := f as Fighter
				var flat := Vector2(fighter.global_position.x, fighter.global_position.z).length()
				if absf(flat - r) < 1.4 and fighter.global_position.y < PULSE_HEIGHT and not pulse["hit"].has(fighter):
					pulse["hit"][fighter] = true
					var push := Vector3(fighter.global_position.x, 0.0, fighter.global_position.z).normalized() * 18.0 + Vector3.UP * 10.0
					fighter.receive_hit(55.0 * stage.damage_mult, push, fighter.opponent, true, &"energy_hit")
		if r >= PULSE_MAX:
			ring.queue_free()
			_pulses.erase(pulse)


# --- Orbes de poder: curan vida y ki a quien los toque ---------------------------------

func _update_orbs(delta: float) -> void:
	_orb_timer -= delta
	if _orb_timer <= 0.0:
		_orb_timer = ORB_INTERVAL * randf_range(0.8, 1.25)
		if _orbs.size() < 2:
			_spawn_orb()
	for orb in _orbs.duplicate():
		var node: Node3D = orb["node"]
		orb["age"] += delta
		if not is_instance_valid(node) or orb["age"] > ORB_LIFETIME:
			if is_instance_valid(node):
				Effects.vanish(get_parent(), node.global_position, Color(0.5, 1.0, 0.6))
				node.queue_free()
			_orbs.erase(orb)
			continue
		node.position.y = 1.6 + sin(orb["age"] * 3.0) * 0.3
		node.rotate_y(delta * 2.0)
		for f in [player, rival]:
			var fighter := f as Fighter
			if fighter.get_chest_position().distance_to(node.global_position) < ORB_RADIUS:
				fighter.health = minf(fighter.health + fighter.data.max_health * 0.1, fighter.data.max_health)
				fighter.ki = minf(fighter.ki + 30.0, fighter.data.max_ki)
				Effects.burst(get_parent(), node.global_position, Color(0.5, 1.0, 0.6), 2.2, 0.35)
				Effects.sparks(get_parent(), node.global_position, Color(0.6, 1.0, 0.7), 16, 8.0)
				Audio.play(&"teleport")
				GameEvents.announce.emit("¡%s RECUPERA ENERGÍA!" % fighter.data.display_name.to_upper(), Color(0.55, 1.0, 0.65))
				node.queue_free()
				_orbs.erase(orb)
				break


func _spawn_orb() -> void:
	var angle := randf() * TAU
	var dist := randf_range(8.0, 24.0)
	var orb := MeshInstance3D.new()
	orb.mesh = Effects.sphere_mesh(0.6, 14)
	orb.material_override = Effects.glow_material(Color(0.45, 1.0, 0.6), 5.0)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo := MeshInstance3D.new()
	halo.mesh = Effects.sphere_mesh(1.1, 14)
	halo.material_override = Effects.glow_material(Color(0.45, 1.0, 0.6), 2.0, 0.3)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.add_child(halo)
	get_parent().add_child(orb)
	orb.global_position = Vector3(cos(angle) * dist, 1.6, sin(angle) * dist)
	Effects.vanish(get_parent(), orb.global_position, Color(0.5, 1.0, 0.6))
	_orbs.append({"node": orb, "age": 0.0})


# --- Torretas de cristal: disparan al jugador; tócalas para romperlas -----------------

func _spawn_turret(index: int) -> void:
	var angle := TAU * (index + 0.5) / maxf(stage.turrets, 1) + PI * 0.5
	var color := rival.data.ki_color
	var turret := MeshInstance3D.new()
	var prism := CylinderMesh.new()
	prism.top_radius = 0.0
	prism.bottom_radius = 0.9
	prism.height = 2.4
	prism.radial_segments = 5
	turret.mesh = prism
	turret.material_override = Effects.glow_material(color, 3.0)
	var bottom := MeshInstance3D.new()
	bottom.mesh = prism
	bottom.material_override = turret.material_override
	bottom.rotation.x = PI
	bottom.position.y = -2.4
	turret.add_child(bottom)
	get_parent().add_child(turret)
	turret.global_position = Vector3(cos(angle) * 22.0, TURRET_HEIGHT, sin(angle) * 22.0)
	Effects.burst(get_parent(), turret.global_position, color, 3.0, 0.5)
	_turrets.append({"node": turret, "timer": 2.5 + index * 0.9, "age": 0.0})
	if index == 0:
		GameEvents.announce.emit("¡TORRETAS DE CRISTAL!\nTócalas para destruirlas", color.lightened(0.3))


func _update_turrets(delta: float) -> void:
	for turret in _turrets.duplicate():
		var node: Node3D = turret["node"]
		if not is_instance_valid(node):
			_turrets.erase(turret)
			continue
		turret["age"] += delta
		node.rotate_y(delta * 1.5)
		node.global_position.y = TURRET_HEIGHT + sin(turret["age"] * 2.0) * 0.4
		if player.get_chest_position().distance_to(node.global_position) < TURRET_TOUCH:
			var color := rival.data.ki_color
			Effects.burst(get_parent(), node.global_position, color, 4.0, 0.4)
			Effects.sparks(get_parent(), node.global_position, color, 24, 12.0)
			Audio.play(&"rock")
			node.queue_free()
			_turrets.erase(turret)
			GameEvents.announce.emit("¡TORRETA DESTRUIDA!" if not _turrets.is_empty() else "¡TODAS LAS TORRETAS DESTRUIDAS!", Color(1.0, 0.85, 0.4))
			continue
		turret["timer"] -= delta
		if turret["timer"] <= 0.0:
			turret["timer"] = randf_range(3.0, 4.5) / (1.0 + 0.2 * _phase)
			var blast := KiBlast.new()
			get_parent().add_child(blast)
			var dir := player.get_chest_position() - node.global_position
			blast.launch(rival, node.global_position, dir, 16.0 * stage.damage_mult, rival.data.ki_color)
			Audio.play(&"blast", -6.0)


# --- Contrarreloj ------------------------------------------------------------------------

func _make_timer_label() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_timer_label = UIStyle.label("", 40, UIStyle.GOLD)
	_timer_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_timer_label.offset_top = 150
	_timer_label.offset_left = -160
	_timer_label.offset_right = 160
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_timer_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(_timer_label)
	_timer_label.text = "TIEMPO %d" % ceili(_time_left)


func _update_timer(delta: float) -> void:
	_time_left = maxf(_time_left - delta, 0.0)
	var secs := ceili(_time_left)
	_timer_label.text = "TIEMPO %d" % secs
	_timer_label.modulate = Color(1.0, 0.35, 0.3) if secs <= 10 else Color.WHITE
	for mark in [30, 10]:
		if secs == mark and not _warned.has(mark) and stage.time_limit > mark:
			_warned[mark] = true
			GameEvents.announce.emit("¡%d SEGUNDOS!" % mark, Color(1.0, 0.45, 0.35))
			Audio.play(&"announce")
	if _time_left <= 0.0:
		GameEvents.announce.emit("¡SE ACABÓ EL TIEMPO!", Color(1.0, 0.35, 0.3))
		player.force_knock_out()


func _make_bolt(spot: Vector3) -> void:
	var bolt := MeshInstance3D.new()
	var column := CylinderMesh.new()
	column.top_radius = 0.35
	column.bottom_radius = 0.6
	column.height = 90.0
	column.radial_segments = 8
	bolt.mesh = column
	var mat := Effects.glow_material(LIGHTNING_COLOR.lightened(0.4), 9.0, 0.9)
	bolt.material_override = mat
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(bolt)
	bolt.global_position = spot + Vector3.UP * 45.0
	var light := OmniLight3D.new()
	light.light_color = LIGHTNING_COLOR
	light.light_energy = 8.0
	light.omni_range = 30.0
	light.position = Vector3(0, -40.0, 0)
	bolt.add_child(light)
	var tween := bolt.create_tween().set_parallel(true)
	tween.tween_property(bolt, "scale", Vector3(0.2, 1.0, 0.2), 0.25)
	tween.tween_property(mat, "emission_energy_multiplier", 0.0, 0.25)
	tween.tween_property(light, "light_energy", 0.0, 0.25)
	tween.chain().tween_callback(bolt.queue_free)
