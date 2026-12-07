extends Node
## Cuentas de jugador guardadas en este equipo (user://players.json):
## registro, inicio de sesión, perfil y estadísticas de combate.
## Las contraseñas nunca se guardan: solo una sal aleatoria y su hash SHA-256 iterado.
## Las peleas se registran solas escuchando GameEvents (no hay que tocar el combate).

signal signed_in(username: String)
signal signed_out
signal profile_changed

const SAVE_PATH := "user://players.json"
const SAVE_VERSION := 1
const HASH_ROUNDS := 4000
const USERNAME_REGEX := "^[A-Za-z0-9_]{3,16}$"
const MIN_PASSWORD := 6
const MAX_HISTORY := 8
const COMBO_WINDOW_MS := 1300

const XP_WIN := 120
const XP_LOSS := 40
const XP_PER_COMBO_HIT := 4

## [nivel mínimo, nombre del rango, color]
const RANKS := [
	[1, "Aprendiz de Aura", Color(0.75, 0.8, 0.9)],
	[3, "Guerrero de Ki", Color(0.4, 0.85, 1.0)],
	[6, "Rompecielos", Color(0.55, 1.0, 0.6)],
	[10, "Señor del Rayo", Color(1.0, 0.8, 0.3)],
	[15, "Leyenda Astral", Color(1.0, 0.45, 0.85)],
]

## Colores de emblema que puede elegir el jugador.
const EMBLEM_COLORS := [
	Color(0.35, 0.85, 1.0),
	Color(1.0, 0.75, 0.25),
	Color(0.85, 0.35, 1.0),
	Color(1.0, 0.35, 0.3),
	Color(0.4, 1.0, 0.55),
	Color(0.95, 0.95, 1.0),
]

## Símbolos del emblema (letras griegas: originales y sin marcas).
const EMBLEM_SYMBOLS := ["Δ", "Ω", "Σ", "Ψ", "Λ", "Φ"]

var current: Dictionary = {}  # cuenta con sesión iniciada; vacía si no hay nadie

var _save_path := SAVE_PATH
var _data := {"version": SAVE_VERSION, "last_user": "", "remember": false, "accounts": {}}
var _recorded_matches := {}  # instance_id del luchador del jugador -> true
var _combo := 0
var _last_hit_ms := 0


func _ready() -> void:
	# Pruebas: godot --path . -- --profiles-file=C:/ruta/prueba.json (no toca las cuentas reales)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profiles-file="):
			_save_path = arg.trim_prefix("--profiles-file=")
	_load()
	GameEvents.fighter_ko.connect(_on_fighter_ko)
	GameEvents.fighter_damaged.connect(_on_fighter_damaged)


# --- Sesión ---------------------------------------------------------------------

func is_signed_in() -> bool:
	return not current.is_empty()


func validate_username(username: String) -> String:
	var regex := RegEx.create_from_string(USERNAME_REGEX)
	if regex.search(username) == null:
		return "El usuario debe tener de 3 a 16 letras, números o _."
	return ""


func validate_password(password: String) -> String:
	if password.length() < MIN_PASSWORD:
		return "La contraseña debe tener al menos %d caracteres." % MIN_PASSWORD
	return ""


## Crea la cuenta e inicia sesión. Devuelve "" si salió bien o el mensaje de error.
func register(username: String, password: String, confirm: String) -> String:
	username = username.strip_edges()
	var error := validate_username(username)
	if error.is_empty():
		error = validate_password(password)
	if error.is_empty() and password != confirm:
		error = "Las contraseñas no coinciden."
	if error.is_empty() and _data["accounts"].has(username.to_lower()):
		error = "Ese usuario ya existe."
	if not error.is_empty():
		return error

	var salt := Crypto.new().generate_random_bytes(16).hex_encode()
	var now := int(Time.get_unix_time_from_system())
	var account := {
		"username": username,
		"salt": salt,
		"hash": _hash_password(password, salt),
		"created": now,
		"last_login": now,
		"motto": "",
		"favorite": 0,
		"emblem_color": 0,
		"emblem_symbol": 0,
		"xp": 0,
		"wins": 0,
		"losses": 0,
		"best_combo": 0,
		"stages_cleared": 0,
		"fighters": {},
		"history": [],
	}
	_data["accounts"][username.to_lower()] = account
	_start_session(account, false)
	return ""


## Inicia sesión. Devuelve "" si salió bien o el mensaje de error.
func sign_in(username: String, password: String, remember: bool) -> String:
	var raw_account: Variant = _data["accounts"].get(username.strip_edges().to_lower(), {})
	# Mismo mensaje para usuario y contraseña: no revela qué cuentas existen.
	if not raw_account is Dictionary:
		return "Usuario o contraseña incorrectos."
	var account: Dictionary = raw_account
	var salt: Variant = account.get("salt", "")
	var expected_hash: Variant = account.get("hash", "")
	var stored_username: Variant = account.get("username", "")
	if not salt is String or not expected_hash is String or not stored_username is String \
			or salt.is_empty() or expected_hash.is_empty() or stored_username.is_empty():
		return "Usuario o contraseña incorrectos."
	var password_salt: String = salt
	var password_hash: String = expected_hash
	if _hash_password(password, password_salt) != password_hash:
		return "Usuario o contraseña incorrectos."
	_start_session(account, remember)
	return ""


## Entra solo si la última vez se marcó «Recordarme».
func try_auto_sign_in() -> bool:
	if not _data["remember"]:
		return false
	var raw_account: Variant = _data["accounts"].get(_data["last_user"], {})
	if not raw_account is Dictionary:
		return false
	var account: Dictionary = raw_account
	_start_session(account, true)
	return true


func sign_out() -> void:
	current = {}
	_data["remember"] = false
	_save()
	signed_out.emit()


func last_username() -> String:
	var account: Dictionary = _data["accounts"].get(_data["last_user"], {})
	return account.get("username", "")


func change_password(old_password: String, new_password: String, confirm: String) -> String:
	if not is_signed_in():
		return "No hay sesión iniciada."
	if _hash_password(old_password, current["salt"]) != current["hash"]:
		return "La contraseña actual no es correcta."
	var error := validate_password(new_password)
	if error.is_empty() and new_password != confirm:
		error = "Las contraseñas nuevas no coinciden."
	if not error.is_empty():
		return error
	current["salt"] = Crypto.new().generate_random_bytes(16).hex_encode()
	current["hash"] = _hash_password(new_password, current["salt"])
	_save()
	return ""


func delete_account(password: String) -> String:
	if not is_signed_in():
		return "No hay sesión iniciada."
	if _hash_password(password, current["salt"]) != current["hash"]:
		return "La contraseña no es correcta."
	_data["accounts"].erase(String(current["username"]).to_lower())
	sign_out()
	return ""


# --- Perfil -----------------------------------------------------------------------

func update_profile(changes: Dictionary) -> void:
	if not is_signed_in():
		return
	for key in ["motto", "favorite", "emblem_color", "emblem_symbol"]:
		if changes.has(key):
			current[key] = changes[key]
	current["motto"] = String(current["motto"]).strip_edges().left(60)
	current["favorite"] = clampi(int(current["favorite"]), 0, GameSession.ROSTER.size() - 1)
	current["emblem_color"] = clampi(int(current["emblem_color"]), 0, EMBLEM_COLORS.size() - 1)
	current["emblem_symbol"] = clampi(int(current["emblem_symbol"]), 0, EMBLEM_SYMBOLS.size() - 1)
	GameSession.select_player(current["favorite"])
	_save()
	profile_changed.emit()


## Distribución de los controles táctiles elegida por el jugador (vacía = la de fábrica):
## {"<id del botón>": [x, y], "joystick": [x, y], "scale": tamaño}. Las posiciones son el
## centro respecto a la esquina de pantalla de cada control (ver TouchControls).
func touch_layout() -> Dictionary:
	var layout: Variant = current.get("touch_layout", {})
	return layout if layout is Dictionary else {}


func set_touch_layout(layout: Dictionary) -> void:
	if not is_signed_in():
		return
	current["touch_layout"] = layout.duplicate(true)
	_save()


func emblem_color() -> Color:
	return EMBLEM_COLORS[int(current.get("emblem_color", 0))]


func emblem_symbol() -> String:
	return EMBLEM_SYMBOLS[int(current.get("emblem_symbol", 0))]


## Nivel a partir de la experiencia: subir del nivel N al N+1 cuesta 100·N de XP.
static func level_for_xp(xp: int) -> int:
	var level := 1
	while xp >= 100 * level:
		xp -= 100 * level
		level += 1
	return level


## [XP dentro del nivel actual, XP necesaria para el siguiente]
static func level_progress(xp: int) -> Vector2i:
	var level := 1
	while xp >= 100 * level:
		xp -= 100 * level
		level += 1
	return Vector2i(xp, 100 * level)


static func rank_for_level(level: int) -> Array:
	var rank: Array = RANKS[0]
	for candidate in RANKS:
		if level >= candidate[0]:
			rank = candidate
	return rank


func level() -> int:
	return level_for_xp(int(current.get("xp", 0)))


## Cuántos niveles seguidos ha superado (el siguiente es el que tiene abierto).
func stages_cleared() -> int:
	return int(current.get("stages_cleared", 0))


func is_stage_unlocked(index: int) -> bool:
	return index <= stages_cleared()


func win_rate() -> float:
	var total := int(current.get("wins", 0)) + int(current.get("losses", 0))
	return 0.0 if total == 0 else 100.0 * int(current["wins"]) / total


# --- Registro de peleas ---------------------------------------------------------

func _on_fighter_damaged(target: Node, _amount: float, attacker: Node) -> void:
	if not is_signed_in() or not _is_player(attacker) or target == attacker:
		return
	var now := Time.get_ticks_msec()
	_combo = _combo + 1 if now - _last_hit_ms <= COMBO_WINDOW_MS else 1
	_last_hit_ms = now
	if _combo > int(current["best_combo"]):
		current["best_combo"] = _combo


func _on_fighter_ko(fighter: Node) -> void:
	var loser := fighter as Fighter
	if not is_signed_in() or loser == null or loser.opponent == null:
		return
	var player: Fighter = loser if _is_player(loser) else loser.opponent
	if not _is_player(player) or _recorded_matches.has(player.get_instance_id()):
		return
	_recorded_matches[player.get_instance_id()] = true
	var won := player != loser
	record_match(won, player.data.display_name, player.opponent.data.display_name,
		GameSession.get_world_data().display_name, GameSession.stage_index)


## stage_index: -1 en pelea libre, o el nivel jugado (0..). Ganar un nivel desbloquea el siguiente.
func record_match(won: bool, fighter_name: String, rival_name: String, world_name: String, stage_index := -1) -> void:
	if not is_signed_in():
		return
	var level_before := level()
	var win_xp := XP_WIN
	if stage_index >= 0:
		win_xp = GameSession.load_stage(stage_index).xp_reward
		if won and stage_index >= stages_cleared():
			current["stages_cleared"] = stage_index + 1
	var gained := (win_xp if won else XP_LOSS) + XP_PER_COMBO_HIT * mini(_combo, 20)
	current["xp"] = int(current["xp"]) + gained
	current["wins" if won else "losses"] = int(current["wins" if won else "losses"]) + 1

	var stats: Dictionary = current["fighters"].get(fighter_name, {"wins": 0, "losses": 0})
	stats["wins" if won else "losses"] = int(stats["wins" if won else "losses"]) + 1
	current["fighters"][fighter_name] = stats

	var history: Array = current["history"]
	history.push_front({
		"won": won, "fighter": fighter_name, "rival": rival_name, "world": world_name,
		"stage": stage_index + 1, "xp": gained, "time": int(Time.get_unix_time_from_system()),
	})
	current["history"] = history.slice(0, MAX_HISTORY)
	_combo = 0
	_save()
	profile_changed.emit()

	var new_level := level()
	if new_level > level_before:
		# Se anuncia después del cartel de victoria del árbitro.
		await get_tree().create_timer(3.2, true, false, true).timeout
		GameEvents.announce.emit("¡NIVEL %d!  %s" % [new_level, rank_for_level(new_level)[1].to_upper()], rank_for_level(new_level)[2])


func _is_player(node: Node) -> bool:
	var fighter := node as Fighter
	return fighter != null and fighter.controller is PlayerController


# --- Guardado ---------------------------------------------------------------------

func _start_session(account: Dictionary, remember: bool) -> void:
	current = account
	var now := int(Time.get_unix_time_from_system())
	current["username"] = str(current.get("username", _data.get("last_user", "")))
	current["created"] = int(current.get("created", now))
	current["last_login"] = now
	current["motto"] = str(current.get("motto", ""))
	current["favorite"] = clampi(int(current.get("favorite", 0)), 0, GameSession.ROSTER.size() - 1)
	current["emblem_color"] = clampi(int(current.get("emblem_color", 0)), 0, EMBLEM_COLORS.size() - 1)
	current["emblem_symbol"] = clampi(int(current.get("emblem_symbol", 0)), 0, EMBLEM_SYMBOLS.size() - 1)
	current["xp"] = maxi(0, int(current.get("xp", 0)))
	current["wins"] = maxi(0, int(current.get("wins", 0)))
	current["losses"] = maxi(0, int(current.get("losses", 0)))
	current["best_combo"] = maxi(0, int(current.get("best_combo", 0)))
	current["stages_cleared"] = clampi(int(current.get("stages_cleared", 0)), 0, GameSession.STAGES.size())
	var fighters: Variant = current.get("fighters", {})
	current["fighters"] = fighters if fighters is Dictionary else {}
	var history: Variant = current.get("history", [])
	current["history"] = history if history is Array else []
	_data["last_user"] = String(current["username"]).to_lower()
	_data["remember"] = remember
	_recorded_matches.clear()
	_combo = 0
	GameSession.select_player(current["favorite"])
	_save()
	signed_in.emit(current["username"])


func _hash_password(password: String, salt: String) -> String:
	var digest := (salt + password).sha256_text()
	for i in HASH_ROUNDS:
		digest = (digest + salt).sha256_text()
	return digest


func _load() -> void:
	_migrate_old_save()
	if not FileAccess.file_exists(_save_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	if parsed is Dictionary and parsed.get("accounts") is Dictionary:
		# JSON guarda todos los números como float: se pasan a int al usarlos.
		_data.merge(parsed, true)
	else:
		push_warning("No se pudo leer %s; se empieza sin cuentas." % _save_path)


## El juego se llamaba "Aura Clash": Godot guardaba los datos en otra carpeta.
## Si existen ahí y aquí todavía no, se copian para no perder las cuentas.
func _migrate_old_save() -> void:
	if _save_path != SAVE_PATH or FileAccess.file_exists(_save_path):
		return
	var old_path := OS.get_user_data_dir().get_base_dir().path_join("Aura Clash").path_join("players.json")
	if FileAccess.file_exists(old_path):
		DirAccess.copy_absolute(old_path, ProjectSettings.globalize_path(SAVE_PATH))


func _save() -> void:
	var file := FileAccess.open(_save_path, FileAccess.WRITE)
	if file == null:
		push_error("No se pudo guardar %s (error %d)." % [_save_path, FileAccess.get_open_error()])
		return
	file.store_string(JSON.stringify(_data, "\t"))
