class_name MurmurBoid
extends CharacterBody2D
## Agente Boid ("Murmullo del Pueblo" 8-Bit) para el Minijuego Tétrico de Muerte estilo FNaF 2 (Lab 08).
## Implementa el algoritmo de Flocking de Craig Reynolds (Separación, Alineamiento y Cohesión)
## calibrado para mantener a los 24 aldeanos dentro del recinto amurallado rodeando al jugador
## en un radio medio-grande sin salirse jamás del mapa ni superponerse.

const ARENA_MIN := Vector2(44.0, 62.0)
const ARENA_MAX := Vector2(596.0, 310.0)
const WALL_MARGIN := 28.0

@export_group("Movimiento Base")
@export var move_speed: float = 84.0
@export var rotation_speed: float = 8.0
@export var stop_distance: float = 14.0
@export var surround_radius: float = 92.0 ## Radio medio-grande en el que la multitud rodea al jugador

@export_group("Boids (Flocking Lab 08)")
@export var detection_distance: float = 92.0
@export var desired_separation: float = 52.0
@export var min_personal_space: float = 36.0 ## Distancia mínima estricta centro a centro (0% solapamiento de sprites)
@export var separation_weight: float = 2.35
@export var alignment_weight: float = 0.85
@export var cohesion_weight: float = 0.80
@export var target_weight: float = 1.55

@export_group("Narrativa Tétrica")
@export var murmur_text: String = ""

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
var orbit_sign: float = 1.0


func _ready() -> void:
	# Capa 3 (bitmask value = 4): Colisiona con muros (1) y con otros Boids (4) -> mask = 5
	collision_layer = 4
	collision_mask = 5
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	jitter_seed = randf() * TAU
	forward_dir = Vector2.from_angle(randf() * TAU)
	orbit_sign = 1.0 if (get_index() % 2 == 0) else -1.0
	_clamp_inside_arena()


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

	_clamp_inside_arena()
	queue_redraw()


## Equivalente 2D de FollowTarget() en EnemyController.cs con confinamiento de arena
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
		var repel_vel := (pulse_repel_dir + _compute_wall_avoidance() * 1.5).normalized() * (move_speed * 1.45)
		velocity = velocity.move_toward(repel_vel, 620.0 * delta)
		move_and_slide()
		_clamp_inside_arena()
		return

	if distance > stop_distance:
		move_towards_target(delta)
	else:
		stop_move(delta)

	if neighbour_count > 0:
		_enforce_strict_no_overlap(neighbours)
	_clamp_inside_arena()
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


## 2. Regla de Separación: evita que los agentes se superpongan sin disparar fuerzas infinitas
func calculate_separation_force(neighbours: Array[MurmurBoid]) -> void:
	var sep := Vector2.ZERO
	var close_count := 0
	for neighbour in neighbours:
		var dir: Vector2 = neighbour.global_position - global_position
		var distance: float = dir.length()
		if distance > 0.001 and distance < desired_separation:
			var away: Vector2 = -dir / distance
			# Fuerza suave y acotada: más intensa cuanto más cerca están dentro de desired_separation
			var strength: float = clampf((desired_separation - distance) / desired_separation, 0.15, 1.0)
			sep += away * strength
			close_count += 1
	if close_count > 0:
		sep = (sep / float(close_count)).limit_length(1.0) * separation_weight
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
	var to_center: Vector2 = average_position - global_position
	var cohesion_dir: Vector2 = to_center.normalized() if to_center.length() > 4.0 else Vector2.ZERO
	last_cohesion_vec = cohesion_dir * cohesion_weight
	flocking_force += last_cohesion_vec


## Fuerza de contención suave cuando un Boid se acerca a los muros de ladrillo 8-bit
func _compute_wall_avoidance() -> Vector2:
	var wall_push := Vector2.ZERO
	if global_position.x < ARENA_MIN.x + WALL_MARGIN:
		wall_push.x += (ARENA_MIN.x + WALL_MARGIN - global_position.x) / WALL_MARGIN
	elif global_position.x > ARENA_MAX.x - WALL_MARGIN:
		wall_push.x -= (global_position.x - (ARENA_MAX.x - WALL_MARGIN)) / WALL_MARGIN

	if global_position.y < ARENA_MIN.y + WALL_MARGIN:
		wall_push.y += (ARENA_MIN.y + WALL_MARGIN - global_position.y) / WALL_MARGIN
	elif global_position.y > ARENA_MAX.y - WALL_MARGIN:
		wall_push.y -= (global_position.y - (ARENA_MAX.y - WALL_MARGIN)) / WALL_MARGIN

	return wall_push * 2.4


func _clamp_inside_arena() -> void:
	global_position.x = clampf(global_position.x, ARENA_MIN.x, ARENA_MAX.x)
	global_position.y = clampf(global_position.y, ARENA_MIN.y, ARENA_MAX.y)


## Resolución geométrica estricta anti-solapamiento: ningún par de sprites 8-bit puede acercarse a menos de min_personal_space
func _enforce_strict_no_overlap(neighbours: Array[MurmurBoid]) -> void:
	for neighbour in neighbours:
		if not is_instance_valid(neighbour) or neighbour == self:
			continue
		var diff: Vector2 = global_position - neighbour.global_position
		var dist: float = diff.length()
		if dist < min_personal_space:
			var push_dir: Vector2 = (diff / dist) if dist > 0.001 else Vector2.from_angle(jitter_seed)
			var penetration: float = min_personal_space - dist
			global_position += push_dir * (penetration * 0.55)
			neighbour.global_position -= push_dir * (penetration * 0.45)
			neighbour._clamp_inside_arena()
	_clamp_inside_arena()


## Combinación balanceada: Cerco de radio medio-grande + Boids (Separación/Alineamiento/Cohesión) + Muros
func move_towards_target(delta: float) -> void:
	var dist_to_player: float = current_direction.length()
	var radial_dir: Vector2 = current_direction.normalized()
	var tangent_dir := Vector2(-radial_dir.y, radial_dir.x) * orbit_sign

	# El anillo empieza en surround_radius (~92 px) y se va cerrando gradualmente si no los alumbras
	var active_ring_r: float = maxf(24.0, surround_radius - anim_clock * 4.5)
	var radial_weight: float = clampf((dist_to_player - active_ring_r) / 38.0, -0.45, 1.0)
	var goal_dir: Vector2 = (radial_dir * radial_weight + tangent_dir * 0.35).normalized()

	var wall_force: Vector2 = _compute_wall_avoidance()
	var total_steer: Vector2 = goal_dir * target_weight + flocking_force + wall_force
	var combined_direction: Vector2 = total_steer.normalized() if total_steer.length() > 0.01 else radial_dir

	var effective_speed: float = move_speed
	if is_dazzled_by_light:
		# Alumbrado por la linterna FNaF: se frena y retrocede ligeramente sin salirse de los muros
		effective_speed *= 0.30
		var retreat_vec: Vector2 = (-radial_dir * 0.70 + tangent_dir * 0.35 + wall_force).normalized()
		combined_direction = retreat_vec

	var target_vel: Vector2 = combined_direction * effective_speed
	velocity = velocity.move_toward(target_vel, 480.0 * delta)
	move_and_slide()
	_clamp_inside_arena()


func stop_move(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 480.0 * delta)
	move_and_slide()
	_clamp_inside_arena()


func rotate_towards_target(delta: float) -> void:
	var desired_forward: Vector2 = velocity.normalized() if velocity.length() > 8.0 else current_direction.normalized()
	if desired_forward != Vector2.ZERO:
		var cur_ang: float = forward_dir.angle()
		var target_ang: float = desired_forward.angle()
		var new_ang: float = lerp_angle(cur_ang, target_ang, clampf(delta * rotation_speed, 0.0, 1.0))
		forward_dir = Vector2.from_angle(new_ang)


func _draw() -> void:
	# Sprite 8-bit estilo Atari 2600 / FNaF 2 Death Minigame (bloques de 2x2 px sin textos flotantes obvios)
	var P := 2.0
	var step_frame := int((anim_clock * 4.5) + jitter_seed) % 2
	var glitch_x := roundf(sin(anim_clock * 36.0 + jitter_seed)) * P if is_dazzled_by_light else 0.0

	var body_col := Color(0.72, 0.68, 0.78, 0.95) if is_dazzled_by_light else Color(0.42, 0.18, 0.56, 0.94)
	var dark_col := Color(0.05, 0.03, 0.08, 1.0)
	var eye_col := Color(1.0, 0.18, 0.28, 1.0) if is_dazzled_by_light else Color(0.96, 0.96, 1.0, 1.0)
	var tear_col := Color(0.28, 0.52, 0.88, 0.90)

	# Cabeza cuadrada 8-bit
	draw_rect(Rect2(glitch_x - 3.5 * P, -7.0 * P, 7.0 * P, 6.0 * P), body_col, true)
	draw_rect(Rect2(glitch_x - 2.5 * P, -5.5 * P, 2.0 * P, 2.0 * P), dark_col, true)
	draw_rect(Rect2(glitch_x + 0.5 * P, -5.5 * P, 2.0 * P, 2.0 * P), dark_col, true)
	draw_rect(Rect2(glitch_x - 2.0 * P, -5.0 * P, 1.0 * P, 1.0 * P), eye_col, true)
	draw_rect(Rect2(glitch_x + 1.0 * P, -5.0 * P, 1.0 * P, 1.0 * P), eye_col, true)
	draw_rect(Rect2(glitch_x - 2.0 * P, -3.5 * P, 1.0 * P, 2.5 * P), tear_col, true)
	draw_rect(Rect2(glitch_x + 1.0 * P, -3.5 * P, 1.0 * P, 2.5 * P), tear_col, true)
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
		draw_line(Vector2.ZERO, last_separation_vec * 20.0, Color(1.0, 0.28, 0.36, 0.92), 1.8)
		draw_line(Vector2.ZERO, last_alignment_vec * 24.0, Color(0.28, 0.95, 1.0, 0.92), 1.8)
		draw_line(Vector2.ZERO, last_cohesion_vec * 24.0, Color(1.0, 0.88, 0.25, 0.92), 1.8)
		draw_line(Vector2.ZERO, velocity * 0.35, Color(0.35, 1.0, 0.52, 0.95), 2.0)
