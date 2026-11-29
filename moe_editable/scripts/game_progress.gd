class_name GameProgress
extends RefCounted
## Progreso persistente de Mountain of Echoes (guardado en disco).
## Decide qué niveles están desbloqueados, qué bonus se descubrió y qué se ha conseguido,
## y lo sincroniza con las variables estáticas del jugador para que todas las escenas
## (menú, Nivel 1, Abismo, Santuario y minijuegos) hablen del mismo estado.

const PlayerScript = preload("res://moe_editable/scripts/player.gd")

const SAVE_VERSION := 1
const TOTAL_LEVELS := 4
const RUNES_PER_LEVEL := {1: 3, 2: 3, 3: 3, 4: 0}
const VESTIGES_PER_LEVEL := {1: 10, 2: 6, 3: 4, 4: 3}

const LEVEL_SCENES := {
	1: "res://moe_editable/level1_pass.tscn",
	2: "res://moe_editable/shadow_abyss_level.tscn",
	3: "res://moe_editable/level3_sanctuary.tscn",
	4: "res://moe_editable/level4_escape.tscn",
}
const LEVEL_NAMES := {
	1: "El Paso de los Guardianes",
	2: "El Abismo de los Ecos",
	3: "El Santuario de la Cumbre",
	4: "El Escape de la Montaña",
}
const LEVEL_CHAPTERS := {
	1: "I. El Paso de los Guardianes",
	2: "II. El Abismo de los Ecos",
	3: "III. El Santuario de la Cumbre",
	4: "IV. El Escape de la Montaña",
}

## Ruta del archivo de guardado (las pruebas automáticas la sustituyen por una temporal).
static var save_path: String = "user://mountain_of_echoes_save.json"

static var loaded: bool = false
static var highest_unlocked: int = 1
static var completed_levels: Array[int] = []
static var best_times: Dictionary = {}      # nivel (int) -> segundos (float)
static var level_runes: Dictionary = {}     # nivel (int) -> runas reunidas (int)
static var vestige_ids: Array[String] = []  # vestigios opcionales hallados (ids únicos)
static var arcade_found: bool = false       # la máquina secreta del Nivel 1 ya se descubrió
static var skin_unlocked: bool = false      # skin Nyanko Ranger ganada en el Cat-a-pult
static var skin_equipped: bool = false
static var shield_found: bool = false       # Amuleto de Abel recuperado en el Abismo
static var ending_id: int = 0               # 0 = ninguno, 1 = verdadero, 2 = político, 3 = sombrío
static var intro_seen: Dictionary = {}      # nivel (int) -> true (solo durante la sesión)
static var habit_profile: Dictionary = {    # Mañas aprendidas del jugador (0.0 .. 1.0)
	"dash_spam": 0.0,
	"jump_spam": 0.0,
	"speed_rush": 0.0,
	"camper": 0.0,
	"stomp_spam": 0.0,
}

# Ajustes de usuario persistentes
static var master_volume: float = 85.0
static var music_muted: bool = false
static var fullscreen: bool = false


static func has_save() -> bool:
	return FileAccess.file_exists(save_path)


## Carga el progreso una sola vez por sesión (o siempre con force = true).
static func load_game(force: bool = false) -> void:
	if loaded and not force:
		return
	loaded = true
	_reset_state()
	if FileAccess.file_exists(save_path):
		var f := FileAccess.open(save_path, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				_apply_dictionary(parsed)
	_push_to_player()


static func save_game() -> void:
	_pull_from_player()
	var times := {}
	for k in best_times.keys():
		times[str(k)] = best_times[k]
	var runes := {}
	for k in level_runes.keys():
		runes[str(k)] = level_runes[k]
	var data := {
		"version": SAVE_VERSION,
		"highest_unlocked": highest_unlocked,
		"completed_levels": completed_levels,
		"best_times": times,
		"level_runes": runes,
		"vestige_ids": vestige_ids,
		"arcade_found": arcade_found,
		"skin_unlocked": skin_unlocked,
		"skin_equipped": skin_equipped,
		"shield_found": shield_found,
		"ending_id": ending_id,
		"habit_profile": habit_profile,
		"master_volume": master_volume,
		"music_muted": music_muted,
		"fullscreen": fullscreen,
	}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()


## Borra todo el progreso y empieza una partida nueva desde el Nivel 1.
static func new_game() -> void:
	var keep_volume := master_volume
	var keep_muted := music_muted
	var keep_fullscreen := fullscreen
	_reset_state()
	master_volume = keep_volume
	music_muted = keep_muted
	fullscreen = keep_fullscreen
	loaded = true
	_push_to_player()
	save_game()


static func is_level_unlocked(level: int) -> bool:
	return level >= 1 and level <= highest_unlocked


static func is_completed(level: int) -> bool:
	return completed_levels.has(level)


static func level_scene(level: int) -> String:
	return String(LEVEL_SCENES.get(clampi(level, 1, TOTAL_LEVELS), LEVEL_SCENES[1]))


static func level_name(level: int) -> String:
	return String(LEVEL_NAMES.get(level, "Nivel %d" % level))


## Nivel recomendado al pulsar CONTINUAR: el más avanzado desbloqueado.
static func continue_level() -> int:
	return clampi(highest_unlocked, 1, TOTAL_LEVELS)


static func complete_level(level: int, time_seconds: float, runes: int) -> void:
	if not completed_levels.has(level):
		completed_levels.append(level)
	highest_unlocked = maxi(highest_unlocked, mini(level + 1, TOTAL_LEVELS))
	level_runes[level] = maxi(int(level_runes.get(level, 0)), runes)
	var prev: float = float(best_times.get(level, 0.0))
	if prev <= 0.0 or (time_seconds > 0.0 and time_seconds < prev):
		best_times[level] = time_seconds
	save_game()


static func add_vestige(id: String) -> bool:
	if id == "" or vestige_ids.has(id):
		return false
	vestige_ids.append(id)
	return true


static func vestige_count() -> int:
	return vestige_ids.size()


static func vestiges_in_level(level: int) -> int:
	var prefix := "l%d_" % level
	var n := 0
	for id in vestige_ids:
		if id.begins_with(prefix):
			n += 1
	return n


static func total_runes() -> int:
	var total := 0
	for k in level_runes.keys():
		total += int(level_runes[k])
	return total


static func max_runes() -> int:
	var total := 0
	for k in RUNES_PER_LEVEL.keys():
		total += int(RUNES_PER_LEVEL[k])
	return total


static func max_vestiges() -> int:
	var total := 0
	for k in VESTIGES_PER_LEVEL.keys():
		total += int(VESTIGES_PER_LEVEL[k])
	return total


static func mark_arcade_found() -> bool:
	if arcade_found:
		return false
	arcade_found = true
	save_game()
	return true


static func unlock_skin() -> void:
	skin_unlocked = true
	skin_equipped = true
	PlayerScript.cat_skin_unlocked = true
	save_game()


static func record_ending(id: int) -> void:
	ending_id = id
	save_game()


static func merge_habits(learned: Dictionary) -> void:
	for k in habit_profile.keys():
		if learned.has(k):
			var prev := float(habit_profile[k])
			var incoming := clampf(float(learned[k]), 0.0, 1.0)
			habit_profile[k] = clampf(maxf(prev * 0.65 + incoming * 0.55, incoming), 0.0, 1.0)
	save_game()


static func dominant_habit() -> String:
	var best_k := ""
	var best_v := 0.25
	for k in habit_profile.keys():
		var v := float(habit_profile[k])
		if v > best_v:
			best_v = v
			best_k = String(k)
	return best_k


static func format_time(seconds: float) -> String:
	if seconds <= 0.0:
		return "--:--"
	var mins := int(floorf(seconds / 60.0))
	var secs := int(seconds) % 60
	return "%02d:%02d" % [mins, secs]


# ---------------------------------------------------------------------------
# Internos
# ---------------------------------------------------------------------------

static func _reset_state() -> void:
	highest_unlocked = 1
	completed_levels = []
	best_times = {}
	level_runes = {}
	vestige_ids = []
	arcade_found = false
	skin_unlocked = false
	skin_equipped = false
	shield_found = false
	ending_id = 0
	intro_seen = {}
	habit_profile = {
		"dash_spam": 0.0,
		"jump_spam": 0.0,
		"speed_rush": 0.0,
		"camper": 0.0,
		"stomp_spam": 0.0,
	}
	master_volume = 85.0
	music_muted = false
	fullscreen = false


static func _apply_dictionary(d: Dictionary) -> void:
	highest_unlocked = clampi(int(d.get("highest_unlocked", 1)), 1, TOTAL_LEVELS)
	var comp: Array[int] = []
	for v in d.get("completed_levels", []):
		comp.append(int(v))
	completed_levels = comp
	best_times = {}
	var times = d.get("best_times", {})
	if times is Dictionary:
		for k in times.keys():
			best_times[int(k)] = float(times[k])
	level_runes = {}
	var runes = d.get("level_runes", {})
	if runes is Dictionary:
		for k in runes.keys():
			level_runes[int(k)] = int(runes[k])
	var vest: Array[String] = []
	for v in d.get("vestige_ids", []):
		vest.append(str(v))
	vestige_ids = vest
	arcade_found = bool(d.get("arcade_found", false))
	skin_unlocked = bool(d.get("skin_unlocked", false))
	skin_equipped = bool(d.get("skin_equipped", false)) and skin_unlocked
	shield_found = bool(d.get("shield_found", false))
	ending_id = int(d.get("ending_id", 0))
	var hp = d.get("habit_profile", {})
	if hp is Dictionary:
		for k in habit_profile.keys():
			habit_profile[k] = clampf(float(hp.get(k, 0.0)), 0.0, 1.0)
	master_volume = clampf(float(d.get("master_volume", 85.0)), 0.0, 100.0)
	music_muted = bool(d.get("music_muted", false))
	fullscreen = bool(d.get("fullscreen", false))


static func _push_to_player() -> void:
	PlayerScript.cat_skin_unlocked = skin_equipped and skin_unlocked
	PlayerScript.shield_unlocked = shield_found
	PlayerScript.saved_runes = total_runes()
	PlayerScript.saved_echoes = vestige_ids.size()


static func _pull_from_player() -> void:
	# El jugador puede haber ganado reliquias o cambiado de skin durante la sesión.
	if PlayerScript.shield_unlocked:
		shield_found = true
	if skin_unlocked:
		skin_equipped = PlayerScript.cat_skin_unlocked
