class_name MurmurBoid
extends CharacterBody2D
## Agente Boid ("Murmullo del Pueblo") para el Minijuego Tétrico de Muerte estilo FNaF (Laboratorio 08).
## Implementa el algoritmo de Flocking de Craig Reynolds (Separación, Alineamiento y Cohesión)
## adaptado 1:1 a 2D desde EnemyController.cs, combinado con persecución al hermano de Abel
## y vulnerabilidad al cono de linterna estilo Five Nights at Freddy's.

@export_group("Movimiento Base")
@export var move_speed: float = 82.0
@export var rotation_speed: float = 8.0
@export var stop_distance: float = 13.5

@export_group("Boids (Flocking Lab 08)")
@export var detection_distance: float = 82.0
@export var separation_weight: float = 2.2
@export var alignment_weight: float = 1.1
@export var cohesion_weight: float = 1.0

@export_group("Narrativa Tétrica")
@export var murmur_text: String = "«¡Como Abel, nos abandonó!»"

var target_player: Node2D = null
var forward_dir: Vector2 = Vector2.RIGHT
var current_direction: Vector2 = Vector2.ZERO
var flocking_force: Vector2 = Vector2.ZERO
var last_separation_vec: Vector2 = Vector2.ZERO
var last_alignment_vec: Vector2 = Vector2.ZERO
var last_cohesion_vec: Vector2 = Vector2.ZERO

var is_dazzled_by_light: bool = false
var pulse_repel_timer: float = 0.0
var pulse_repel_dir: Vector2 = Vector2.ZERO
var debug_draw_boids: bool = false
var jitter_seed: float = 0.0
var anim_clock: float = 0.0
var neighbour_count: int = 0

var lbl_whisper: Label = null


func _ready() -> void:
	# Capa 3 (bitmask value = 4): Capa dedicada de enemigos/agentes para detección de vecindad Boids
	collision_layer = 4
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	jitter_seed = randf() * TAU
	forward_dir = Vector2.from_angle(randf() * TAU)


func apply_harp_pulse_repel(origin: Vector2, duration: float = 1.15) -> void:
	pulse_repel_dir = (global_position - origin).normalized()
	if pulse_repel_dir == Vector2.ZERO:
		pulse_repel_dir = Vector2.UP
	pulse_repel_timer = maxf(pulse_repel_timer, duration)


func _physics_process(delta: float) -> void:
	anim_clock += delta
	pulse_repel_timer = maxf(0.0, pulse_repel_timer - delta)

	if is_instance_valid(target_player):
		follow_target(delta)

	queue_redraw()


## Equivalente 2D de FollowTarget() en EnemyController.cs
func follow_target(delta: float) -> void:
	flocking_force = Vector2.ZERO
	last_separation_vec = Vector2.ZERO
	last_alignment_vec = Vector2.ZERO
	last_cohesion_vec = Vector2.ZERO

	current_direction = target_player.global_position - global_position
	var distance: float = current_direction.length()

	var neighbours: Array[MurmurBoid] = get_neighbours()
	neighbour_count = neighbours.size()

	if neighbour_count > 0:
		calculate_separation_force(neighbours)
		apply_alignment(neighbours)
		apply_cohesion(neighbours)

	if pulse_repel_timer > 0.0:
		velocity = pulse_repel_dir * (move_speed * 1.65)
		move_and_slide()
		return

	if distance > stop_distance:
		move_towards_target(delta)
	else:
		stop_move(delta)

	rotate_towards_target(delta)


## 1. Detección de Vecindad (Equivalente 2D de Physics.OverlapSphere con LayerMask "Enemy" = bit 4)
func get_neighbours() -> Array[MurmurBoid]:
	var result: Array[MurmurBoid] = []
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if not space_state:
		return result

	var circle := CircleShape2D.new()
	circle.radius = detection_distance

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = 4 # Capa 3 (valor 4): detecta únicamente otros agentes Boid/Enemigos
	query.exclude = [get_rid()]

	var hits: Array[Dictionary] = space_state.intersect_shape(query, 24)
	for hit in hits:
		var col = hit.get("collider")
		if col is MurmurBoid and col != self:
			result.append(col as MurmurBoid)
	return result


## 2. Regla de Separación: evita que los agentes se superpongan o colapsen en un mismo punto
func calculate_separation_force(neighbours: Array[MurmurBoid]) -> void:
	var sep := Vector2.ZERO
	for neighbour in neighbours:
		var dir: Vector2 = neighbour.global_position - global_position
		var distance: float = dir.length()
		var away: Vector2 = -dir.normalized()
		if distance > 0.001:
			# Inversamente proporcional a la distancia (normalizada a escala de radio 2D = 26 px)
			var norm_dist: float = maxf(distance / 26.0, 0.18)
			sep += (away / norm_dist) * separation_weight
	last_separation_vec = sep
	flocking_force += sep


## 3. Regla de Alineamiento: alinea la dirección de movimiento con el promedio de los vecinos
func apply_alignment(neighbours: Array[MurmurBoid]) -> void:
	var neighbours_forward := Vector2.ZERO
	for neighbour in neighbours:
		neighbours_forward += neighbour.forward_dir
	if neighbours_forward != Vector2.ZERO:
		neighbours_forward = neighbours_forward.normalized()
	last_alignment_vec = neighbours_forward * alignment_weight
	flocking_force += last_alignment_vec


## 4. Regla de Cohesión: mantiene unido al grupo dirigiéndose hacia la posición promedio vecina
func apply_cohesion(neighbours: Array[MurmurBoid]) -> void:
	var average_position := Vector2.ZERO
	for neighbour in neighbours:
		average_position += neighbour.global_position
	average_position /= float(neighbours.size())
	var cohesion_dir: Vector2 = (average_position - global_position).normalized()
	last_cohesion_vec = cohesion_dir * cohesion_weight
	flocking_force += last_cohesion_vec


## Combinación del vector objetivo con las 3 fuerzas de Boids + reacción a la linterna FNaF
func move_towards_target(delta: float) -> void:
	var goal_dir: Vector2 = current_direction.normalized()
	var combined_direction: Vector2 = (goal_dir + flocking_force).normalized()
	if combined_direction == Vector2.ZERO:
		combined_direction = goal_dir

	var effective_speed: float = move_speed
	if is_dazzled_by_light:
		# En el haz de la linterna FNaF: el murmullo tiembla, se frena drásticamente y duda en avanzar
		effective_speed *= 0.22
		var lateral_jitter := Vector2(-goal_dir.y, goal_dir.x) * sin(anim_clock * 38.0 + jitter_seed) * 0.75
		combined_direction = (combined_direction * 0.35 - goal_dir * 0.45 + lateral_jitter).normalized()

	var target_vel: Vector2 = combined_direction * effective_speed
	velocity = velocity.move_toward(target_vel, 520.0 * delta)
	move_and_slide()


func stop_move(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 480.0 * delta)
	move_and_slide()


func rotate_towards_target(delta: float) -> void:
	var desired_forward: Vector2 = velocity.normalized() if velocity.length() > 8.0 else current_direction.normalized()
	if desired_forward != Vector2.ZERO:
		var cur_ang: float = forward_dir.angle()
		var target_ang: float = desired_forward.angle()
		var new_ang: float = lerp_angle(cur_ang, target_ang, clampf(delta * rotation_speed, 0.0, 1.0))
		forward_dir = Vector2.from_angle(new_ang)


func _draw() -> void:
	# Sprite 8-bit estilo Atari 2600 / FNaF 2 Death Minigame (bloques de 2x2 px sin textos flotantes obvios)
	var P := 2.0 # Tamaño de macro-píxel 8-bit
	var step_frame := int((anim_clock * 4.5) + jitter_seed) % 2
	var glitch_x := roundf(sin(anim_clock * 36.0 + jitter_seed)) * P if is_dazzled_by_light else 0.0

	var body_col := Color(0.72, 0.68, 0.78, 0.95) if is_dazzled_by_light else Color(0.42, 0.18, 0.56, 0.94)
	var dark_col := Color(0.05, 0.03, 0.08, 1.0)
	var eye_col := Color(1.0, 0.18, 0.28, 1.0) if is_dazzled_by_light else Color(0.96, 0.96, 1.0, 1.0)
	var tear_col := Color(0.28, 0.52, 0.88, 0.90)

	# Cabeza cuadrada 8-bit (7x6 macro-píxeles)
	draw_rect(Rect2(glitch_x - 3.5 * P, -7.0 * P, 7.0 * P, 6.0 * P), body_col, true)
	# Cuencas oculares negras 8-bit
	draw_rect(Rect2(glitch_x - 2.5 * P, -5.5 * P, 2.0 * P, 2.0 * P), dark_col, true)
	draw_rect(Rect2(glitch_x + 0.5 * P, -5.5 * P, 2.0 * P, 2.0 * P), dark_col, true)
	# Pupilas 8-bit de 1 bloque brillante
	draw_rect(Rect2(glitch_x - 2.0 * P, -5.0 * P, 1.0 * P, 1.0 * P), eye_col, true)
	draw_rect(Rect2(glitch_x + 1.0 * P, -5.0 * P, 1.0 * P, 1.0 * P), eye_col, true)
	# Surcos de lágrimas / rostro acusador 8-bit estilo FNaF 2
	draw_rect(Rect2(glitch_x - 2.0 * P, -3.5 * P, 1.0 * P, 2.5 * P), tear_col, true)
	draw_rect(Rect2(glitch_x + 1.0 * P, -3.5 * P, 1.0 * P, 2.5 * P), tear_col, true)
	# Boca cuadrada 8-bit
	draw_rect(Rect2(glitch_x - 1.5 * P, -2.5 * P, 3.0 * P, 1.0 * P), dark_col, true)

	# Torso y brazos en bloques 8-bit
	draw_rect(Rect2(glitch_x - 2.5 * P, -1.0 * P, 5.0 * P, 4.5 * P), body_col, true)
	var arm_y := -1.0 * P if step_frame == 0 else -2.0 * P
	draw_rect(Rect2(glitch_x - 4.5 * P, arm_y, 2.0 * P, 3.5 * P), body_col, true)
	draw_rect(Rect2(glitch_x + 2.5 * P, arm_y, 2.0 * P, 3.5 * P), body_col, true)

	# Piernas 8-bit alternando en 2 frames secos estilo Atari
	var leg_l_h := 3.5 * P if step_frame == 0 else 2.0 * P
	var leg_r_h := 2.0 * P if step_frame == 0 else 3.5 * P
	draw_rect(Rect2(glitch_x - 2.5 * P, 3.5 * P, 2.0 * P, leg_l_h), body_col, true)
	draw_rect(Rect2(glitch_x + 0.5 * P, 3.5 * P, 2.0 * P, leg_r_h), body_col, true)

	# Visualización de depuración del Laboratorio 08 [F3]: Radio de vecindad y 3 vectores Boids
	if debug_draw_boids:
		draw_arc(Vector2.ZERO, detection_distance, 0.0, TAU, 36, Color(0.45, 0.85, 1.0, 0.22), 1.0)
		# Roja = Separación | Cian = Alineamiento | Amarilla = Cohesión | Verde = Velocidad final
		draw_line(Vector2.ZERO, last_separation_vec * 14.0, Color(1.0, 0.28, 0.36, 0.92), 1.8)
		draw_line(Vector2.ZERO, last_alignment_vec * 22.0, Color(0.28, 0.95, 1.0, 0.92), 1.8)
		draw_line(Vector2.ZERO, last_cohesion_vec * 22.0, Color(1.0, 0.88, 0.25, 0.92), 1.8)
		draw_line(Vector2.ZERO, velocity * 0.35, Color(0.35, 1.0, 0.52, 0.95), 2.0)
