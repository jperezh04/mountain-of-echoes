class_name TelemetryManager
extends RefCounted

## Telemetry & Adaptive Habit-Learning Director
## Observa en línea las "mañas" (hábitos repetitivos) del jugador con refuerzo
## y decaimiento exponencial. En el Nivel 01 observa y aprende; en el Nivel 03
## activa contramedidas activas y visibles para castigar las mañas repetitivas
## hasta que el jugador adapte su estilo de juego.

signal adaptation_triggered(state_name: String, message: String, gravity_scale: float)
signal habit_punishment_changed(habit_id: String, habit_label: String, severity: float, whisper: String)

const WINDOW_DURATION := 10.0
const GRAVITY_DEFAULT := 1.0
const GRAVITY_HIGH := 1.15
const GRAVITY_LOW := 0.88

const HABIT_LABELS := {
	"none": "SIN MAÑA DOMINANTE",
	"dash_spam": "ABUSO DE DASH",
	"jump_spam": "SALTO COMPULSIVO",
	"speed_rush": "PRISA IMPRUDENTE",
	"camper": "INMOVILIDAD / CAUTELA",
	"stomp_spam": "ABUSO DE PISOTÓN",
}

const HABIT_WHISPERS := {
	"none": "La montaña calma su gravedad y sus vientos al ver que cambias tu paso.",
	"dash_spam": "◈ LA MONTAÑA APRENDE: «Abusas del dash...» · Hielo más resbaladizo, viento fuerte y recarga lenta.",
	"jump_spam": "◈ LA MONTAÑA APRENDE: «Saltas sin cesar...» · Gravedad pesada y corrientes debilitadas.",
	"speed_rush": "◈ LA MONTAÑA APRENDE: «Corres sin frenar...» · Hielo frágil, puentes acelerados y estalactitas.",
	"camper": "◈ LA MONTAÑA APRENDE: «Te quedas quieto...» · Frío cortante, ráfagas rápidas y Guardianes en alerta.",
	"stomp_spam": "◈ LA MONTAÑA APRENDE: «Siempre pisoteas...» · Gravedad flotante y coronas de espinas.",
}

# Contadores acumulados
var total_dashes := 0
var total_jumps := 0
var total_deaths := 0
var total_stomps := 0
var total_distance := 0.0

# Historial en ventana deslizante
var dash_history: Array[float] = []
var jump_history: Array[float] = []
var death_history: Array[float] = []

# Métricas de estado
var time_in_air := 0.0
var time_on_ground := 0.0
var last_position := Vector2.ZERO
var current_speed := 0.0
var last_dash_timestamp := -10.0
var last_jump_timestamp := -10.0
var idle_streak := 0.0
var rush_streak := 0.0

# Modelo de aprendizaje online de mañas (0.0 .. 1.0)
var habit_scores: Dictionary = {
	"dash_spam": 0.0,
	"jump_spam": 0.0,
	"speed_rush": 0.0,
	"camper": 0.0,
	"stomp_spam": 0.0,
}
var active_habit := "none"
var active_severity := 0.0
var last_punish_change := -10.0
var punish_cooldown := 4.0

# Estados clásicos de adaptación atmosférica
var current_profile := "EQUILIBRADO"
var current_adaptation := "CALMA"
var gravity_multiplier := 1.0
var last_adaptation_time := -10.0
var cooldown_between_adaptations := 6.0


func load_prior_habits(prior: Dictionary, carry_weight: float = 0.78) -> void:
	for k in habit_scores.keys():
		if prior.has(k):
			habit_scores[k] = clampf(float(prior[k]) * carry_weight, 0.0, 1.0)
	_evaluate_habit_punishment(0.0, true)


func export_habits() -> Dictionary:
	return habit_scores.duplicate()


func record_dash(timestamp: float) -> void:
	total_dashes += 1
	dash_history.append(timestamp)
	var rapid_bonus := 0.18 if (timestamp - last_dash_timestamp) < 1.8 else 0.0
	last_dash_timestamp = timestamp
	habit_scores["dash_spam"] = clampf(float(habit_scores["dash_spam"]) + 0.28 + rapid_bonus, 0.0, 1.0)
	habit_scores["camper"] = maxf(0.0, float(habit_scores["camper"]) - 0.12)


func record_jump(timestamp: float) -> void:
	total_jumps += 1
	jump_history.append(timestamp)
	var rapid_bonus := 0.14 if (timestamp - last_jump_timestamp) < 0.95 else 0.0
	last_jump_timestamp = timestamp
	habit_scores["jump_spam"] = clampf(float(habit_scores["jump_spam"]) + 0.15 + rapid_bonus, 0.0, 1.0)
	habit_scores["camper"] = maxf(0.0, float(habit_scores["camper"]) - 0.08)


func record_death(timestamp: float) -> void:
	total_deaths += 1
	death_history.append(timestamp)
	idle_streak = 0.0
	rush_streak = 0.0


func record_stomp() -> void:
	total_stomps += 1
	habit_scores["stomp_spam"] = clampf(float(habit_scores["stomp_spam"]) + 0.42, 0.0, 1.0)


func update(delta: float, current_time: float, player: CharacterBody2D) -> void:
	if not is_instance_valid(player):
		return

	var window_threshold := current_time - WINDOW_DURATION
	while not dash_history.is_empty() and dash_history[0] < window_threshold:
		dash_history.pop_front()
	while not jump_history.is_empty() and jump_history[0] < window_threshold:
		jump_history.pop_front()
	while not death_history.is_empty() and death_history[0] < window_threshold:
		death_history.pop_front()

	if player.is_on_floor():
		time_on_ground += delta
	else:
		time_in_air += delta

	if last_position != Vector2.ZERO:
		var frame_dist := player.global_position.distance_to(last_position)
		if frame_dist < 500.0:
			total_distance += frame_dist
			current_speed = frame_dist / maxf(delta, 0.001)
	last_position = player.global_position

	# Aprendizaje continuo: decaimiento natural + refuerzo por velocidad o inmovilidad
	habit_scores["dash_spam"] = maxf(0.0, float(habit_scores["dash_spam"]) - 0.032 * delta)
	habit_scores["jump_spam"] = maxf(0.0, float(habit_scores["jump_spam"]) - 0.034 * delta)
	habit_scores["stomp_spam"] = maxf(0.0, float(habit_scores["stomp_spam"]) - 0.020 * delta)

	if current_speed > 205.0:
		rush_streak += delta
		idle_streak = maxf(0.0, idle_streak - delta * 2.5)
		if rush_streak > 1.3:
			habit_scores["speed_rush"] = clampf(float(habit_scores["speed_rush"]) + 0.14 * delta, 0.0, 1.0)
		habit_scores["camper"] = maxf(0.0, float(habit_scores["camper"]) - 0.16 * delta)
	elif current_speed < 18.0 and player.is_on_floor():
		idle_streak += delta
		rush_streak = maxf(0.0, rush_streak - delta * 2.0)
		if idle_streak > 1.8:
			habit_scores["camper"] = clampf(float(habit_scores["camper"]) + 0.18 * delta, 0.0, 1.0)
		habit_scores["speed_rush"] = maxf(0.0, float(habit_scores["speed_rush"]) - 0.12 * delta)
	else:
		idle_streak = maxf(0.0, idle_streak - delta * 1.5)
		rush_streak = maxf(0.0, rush_streak - delta * 1.0)
		habit_scores["speed_rush"] = maxf(0.0, float(habit_scores["speed_rush"]) - 0.045 * delta)
		habit_scores["camper"] = maxf(0.0, float(habit_scores["camper"]) - 0.065 * delta)

	if not player.is_on_floor() and jump_history.size() >= 4:
		habit_scores["jump_spam"] = clampf(float(habit_scores["jump_spam"]) + 0.06 * delta, 0.0, 1.0)

	_evaluate_adaptation(current_time)
	_evaluate_habit_punishment(current_time, false)


func _evaluate_habit_punishment(current_time: float, force_eval: bool) -> void:
	var best_id := "none"
	var best_val := 0.0
	for k in habit_scores.keys():
		var v := float(habit_scores[k])
		if v > best_val:
			best_val = v
			best_id = String(k)

	# Histéresis para evitar cambios frenéticos: activa >= 0.50, libera < 0.34
	var desired := active_habit
	if best_val >= 0.50:
		if active_habit == "none" or best_id == active_habit or best_val >= float(habit_scores.get(active_habit, 0.0)) + 0.12:
			desired = best_id
	elif active_habit != "none" and float(habit_scores.get(active_habit, 0.0)) < 0.34:
		desired = "none"

	active_severity = float(habit_scores.get(desired, 0.0)) if desired != "none" else 0.0

	if desired != active_habit and (force_eval or (current_time - last_punish_change) >= punish_cooldown):
		active_habit = desired
		last_punish_change = current_time
		var label := String(HABIT_LABELS.get(active_habit, "EQUILIBRADO"))
		var whisper := String(HABIT_WHISPERS.get(active_habit, ""))
		habit_punishment_changed.emit(active_habit, label, active_severity, whisper)


func _evaluate_adaptation(current_time: float) -> void:
	if current_time - last_adaptation_time < cooldown_between_adaptations:
		return

	var recent_dashes := dash_history.size()
	var recent_deaths := death_history.size()

	var new_profile := "EQUILIBRADO"
	var new_adaptation := "CALMA"
	var new_scale := GRAVITY_DEFAULT
	var message := ""

	if recent_deaths >= 2:
		new_profile = "EN DIFICULTAD"
		new_adaptation = "ALIENTO SERENO"
		new_scale = GRAVITY_LOW
	elif active_habit != "none":
		new_profile = String(HABIT_LABELS.get(active_habit, "ADAPTADO"))
		new_adaptation = "VIENTO GÉLIDO" if active_habit in ["dash_spam", "jump_spam", "speed_rush"] else "CALMA"
		new_scale = GRAVITY_HIGH if active_habit == "jump_spam" else GRAVITY_DEFAULT
	elif recent_dashes >= 3:
		new_profile = "ÁGIL / IMPETUOSO"
		new_adaptation = "VIENTO GÉLIDO"
		new_scale = GRAVITY_HIGH
	else:
		new_profile = "EXPLORADOR"
		new_adaptation = "CALMA"
		new_scale = GRAVITY_DEFAULT

	current_profile = new_profile

	if new_adaptation != current_adaptation:
		current_adaptation = new_adaptation
		gravity_multiplier = new_scale
		last_adaptation_time = current_time
		adaptation_triggered.emit(new_adaptation, message, new_scale)


func get_knn_feature_vector() -> Array[float]:
	var total_time := time_in_air + time_on_ground
	var air_ratio := time_in_air / maxf(total_time, 1.0)
	var dash_rate := float(dash_history.size()) / WINDOW_DURATION
	var jump_rate := float(jump_history.size()) / WINDOW_DURATION
	var death_rate := float(death_history.size()) / WINDOW_DURATION
	return [dash_rate, jump_rate, air_ratio, current_speed / 600.0, death_rate]


func get_debug_text() -> String:
	var total_time := time_in_air + time_on_ground
	var air_pct := int((time_in_air / maxf(total_time, 1.0)) * 100.0)
	return """[ IA DE APRENDIZAJE DE MAÑAS (F3) ]
Maña dominante: %s (%.0f%%) | Estado: %s
Pesos -> Dash: %.0f%% | Salto: %.0f%% | Prisa: %.0f%% | Quieto: %.0f%% | Pisotón: %.0f%%
Saltos: %d | Dashes: %d | Stomps: %d | Aire: %d%% | Vel: %.0f px/s""" % [
		String(HABIT_LABELS.get(active_habit, "NINGUNA")),
		active_severity * 100.0,
		current_adaptation,
		float(habit_scores["dash_spam"]) * 100.0,
		float(habit_scores["jump_spam"]) * 100.0,
		float(habit_scores["speed_rush"]) * 100.0,
		float(habit_scores["camper"]) * 100.0,
		float(habit_scores["stomp_spam"]) * 100.0,
		total_jumps,
		total_dashes,
		total_stomps,
		air_pct,
		current_speed,
	]
