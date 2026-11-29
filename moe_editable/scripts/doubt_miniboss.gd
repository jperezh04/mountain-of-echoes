@tool
class_name DoubtMiniboss
extends Node2D
## Miniboss del Nivel 03: "EL ECO DE LA DUDA".
## Encarna los temores del protagonista sobre si vale la pena salvar a un pueblo
## ingrato que cerró sus puertas y se deja engañar por los políticos del estrado.
## Combate en 3 fases: lanza Dardos de Duda, hace Barridos de Rencor telegrafiados
## y queda Vulnerable al descender (pisa encima o golpea con Dash para romper su duda).

signal boss_awakened(boss_name: String, taunt: String)
signal boss_taunted(taunt: String, hp: int, max_hp: int)
signal boss_damaged(hp: int, max_hp: int)
signal boss_defeated()

enum State { DORMANT, HOVER_CAST, SWEEP_TELEGRAPH, SWEEP_DASH, VULNERABLE, HURT_RECOIL, DEFEATED }

const PHASE_TAUNTS := {
	3: "«¿De verdad vale la pena salvar a un pueblo que cerró sus puertas y marcó tu casa con cal?»",
	2: "«Aunque traigas la lluvia, los viejos del estrado se llevarán los aplausos... nadie recordará a Abel.»",
	1: "«¡Sálvate solo con tu familia! ¿Por qué arriesgar la vida por gente que te condenó sin escuchar?»",
}

@export var max_hp := 3
@export var arena_left_x := 3660.0
@export var arena_right_x := 4180.0
@export var arena_floor_y := 176.0
@export var trigger_distance := 280.0

var hp := 3
var state := State.DORMANT
var home_pos := Vector2.ZERO
var target: CharacterBody2D = null
var state_timer := 0.0
var clock := 0.0
var attack_cycle := 0
var sweep_dir := -1.0
var sweep_y := 148.0
var projectiles: Array[Dictionary] = [] # {pos, vel, life}


func _ready() -> void:
	home_pos = global_position
	hp = max_hp


func reset_boss() -> void:
	if state == State.DEFEATED:
		return
	hp = max_hp
	state = State.DORMANT
	global_position = home_pos
	projectiles.clear()
	state_timer = 0.0
	attack_cycle = 0
	queue_redraw()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		clock += delta
		queue_redraw()
		return
	if state == State.DEFEATED:
		return

	clock += delta
	_update_projectiles(delta)

	if not is_instance_valid(target) or target.locked:
		queue_redraw()
		return

	match state:
		State.DORMANT:
			global_position = home_pos + Vector2(0.0, sin(clock * 2.4) * 7.0)
			if target.global_position.x >= arena_left_x + 40.0 and global_position.distance_to(target.global_position) <= trigger_distance + 120.0:
				_awaken()

		State.HOVER_CAST:
			state_timer -= delta
			var desired_x := clampf(target.global_position.x + sin(clock * 2.2) * 115.0, arena_left_x + 50.0, arena_right_x - 50.0)
			var desired_y := arena_floor_y - 102.0 + sin(clock * 3.8) * 14.0
			global_position = global_position.lerp(Vector2(desired_x, desired_y), clampf(delta * 4.5, 0.0, 1.0))
			if state_timer <= 0.0:
				_fire_doubt_orbs()
				attack_cycle += 1
				if attack_cycle >= (2 if hp >= 2 else 3):
					attack_cycle = 0
					_begin_sweep_telegraph()
				else:
					state_timer = 1.05 if hp == 3 else (0.90 if hp == 2 else 0.78)

		State.SWEEP_TELEGRAPH:
			state_timer -= delta
			var edge_x := arena_right_x - 36.0 if sweep_dir < 0.0 else arena_left_x + 36.0
			global_position = global_position.lerp(Vector2(edge_x, sweep_y), clampf(delta * 8.0, 0.0, 1.0))
			if state_timer <= 0.0:
				state = State.SWEEP_DASH
				state_timer = 1.15

		State.SWEEP_DASH:
			state_timer -= delta
			var dash_spd := 360.0 + float(max_hp - hp) * 45.0
			global_position.x += sweep_dir * dash_spd * delta
			_check_body_collision()
			if state_timer <= 0.0 or global_position.x <= arena_left_x + 28.0 or global_position.x >= arena_right_x - 28.0:
				global_position.x = clampf(global_position.x, arena_left_x + 36.0, arena_right_x - 36.0)
				_enter_vulnerable()

		State.VULNERABLE:
			state_timer -= delta
			global_position.y = lerpf(global_position.y, arena_floor_y - 26.0, clampf(delta * 7.0, 0.0, 1.0))
			_check_vulnerable_hit()
			if state_timer <= 0.0:
				state = State.HOVER_CAST
				state_timer = 0.85

		State.HURT_RECOIL:
			state_timer -= delta
			global_position.y = lerpf(global_position.y, arena_floor_y - 108.0, clampf(delta * 6.0, 0.0, 1.0))
			if state_timer <= 0.0:
				state = State.HOVER_CAST
				state_timer = 0.95

	queue_redraw()


func _awaken() -> void:
	state = State.HOVER_CAST
	state_timer = 1.25
	attack_cycle = 0
	var line := String(PHASE_TAUNTS.get(hp, PHASE_TAUNTS[3]))
	boss_awakened.emit("EL ECO DE LA DUDA", line)


func _fire_doubt_orbs() -> void:
	if not is_instance_valid(target):
		return
	var p_center := target.global_position + Vector2(0, -18)
	var base_dir := (p_center - global_position).normalized()
	var orb_speed := 185.0 + float(max_hp - hp) * 24.0
	var angles: Array[float] = [-0.26, 0.0, 0.26] if hp >= 2 else [-0.40, -0.16, 0.16, 0.40]
	for ang in angles:
		projectiles.append({
			"pos": global_position + Vector2(0, 8),
			"vel": base_dir.rotated(ang) * orb_speed,
			"life": 3.4,
		})


func _begin_sweep_telegraph() -> void:
	state = State.SWEEP_TELEGRAPH
	state_timer = 0.72
	sweep_y = arena_floor_y - 24.0
	if is_instance_valid(target):
		sweep_dir = -1.0 if target.global_position.x < (arena_left_x + arena_right_x) * 0.5 else 1.0
	else:
		sweep_dir = -1.0


func _enter_vulnerable() -> void:
	state = State.VULNERABLE
	state_timer = 3.1


func _update_projectiles(delta: float) -> void:
	var p_pos := target.global_position + Vector2(0, -18) if is_instance_valid(target) else Vector2(-9999, -9999)
	for i in range(projectiles.size() - 1, -1, -1):
		var pr := projectiles[i]
		pr["pos"] = (pr["pos"] as Vector2) + (pr["vel"] as Vector2) * delta
		pr["life"] = float(pr["life"]) - delta
		var pos := pr["pos"] as Vector2
		if is_instance_valid(target) and not target.locked and pos.distance_to(p_pos) < 16.0:
			projectiles.remove_at(i)
			target.take_hit(false)
			continue
		if float(pr["life"]) <= 0.0 or pos.y > arena_floor_y + 120.0:
			projectiles.remove_at(i)


func _check_body_collision() -> void:
	if not is_instance_valid(target) or target.locked:
		return
	var p_center := target.global_position + Vector2(0, -18)
	if global_position.distance_to(p_center) < 28.0:
		target.take_hit(false)


func _check_vulnerable_hit() -> void:
	if not is_instance_valid(target) or target.locked:
		return
	var p_center := target.global_position + Vector2(0, -18)
	if global_position.distance_to(p_center) < 34.0:
		var is_stomp: bool = target.velocity.y > 45.0 and target.global_position.y < global_position.y + 4.0
		var is_dash: bool = ("dash_time" in target and float(target.dash_time) > 0.0)
		if is_stomp or is_dash:
			if is_stomp:
				target.velocity.y = -410.0
			else:
				target.velocity = Vector2(-signf(target.facing) * 200.0, -240.0)
			if target.has_method("on_stomp"):
				target.on_stomp()
			take_boss_hit()


func take_boss_hit() -> void:
	if state == State.DEFEATED:
		return
	hp = maxi(0, hp - 1)
	projectiles.clear()
	boss_damaged.emit(hp, max_hp)
	if hp <= 0:
		state = State.DEFEATED
		boss_defeated.emit()
		queue_redraw()
		return
	state = State.HURT_RECOIL
	state_timer = 0.75
	var next_taunt := String(PHASE_TAUNTS.get(hp, ""))
	boss_taunted.emit(next_taunt, hp, max_hp)


func _draw() -> void:
	if state == State.DEFEATED:
		return

	# Dibujar línea de telegrafiado del Barrido de Rencor
	if state == State.SWEEP_TELEGRAPH:
		var left_local := to_local(Vector2(arena_left_x + 20.0, sweep_y))
		var right_local := to_local(Vector2(arena_right_x - 20.0, sweep_y))
		var pulse := 0.45 + 0.45 * absf(sin(clock * 18.0))
		draw_line(left_local, right_local, Color(1.0, 0.25, 0.36, pulse), 4.0)

	# Dibujar proyectiles de Duda en coordenadas locales
	for pr in projectiles:
		var lp := to_local(pr["pos"] as Vector2)
		draw_circle(lp, 9.0, Color(0.75, 0.20, 0.48, 0.32))
		draw_circle(lp, 5.5, Color(1.0, 0.34, 0.50, 0.96))
		draw_circle(lp, 2.2, Color(1.0, 0.88, 0.92, 1.0))

	# Cuerpo espectral del Eco de la Duda
	var bob := sin(clock * 5.0) * 4.0
	var is_vuln := (state == State.VULNERABLE)
	var is_hurt := (state == State.HURT_RECOIL)
	var aura_col := Color(1.0, 0.86, 0.38, 0.35) if is_vuln else Color(0.66, 0.22, 0.84, 0.28)
	var cloak_col := Color(0.28, 0.42, 0.62, 0.96) if is_vuln else (Color(1.0, 0.8, 0.8, 1.0) if is_hurt else Color(0.16, 0.10, 0.26, 0.98))
	var core_col := Color(1.0, 0.90, 0.42, 1.0) if is_vuln else Color(1.0, 0.30, 0.46, 0.96)

	draw_circle(Vector2(0, bob), 30.0 if is_vuln else 26.0, aura_col)
	# Manto sombrío en forma de silueta de arpa rota
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-20, 22 + bob), Vector2(-14, -18 + bob), Vector2(0, -30 + bob),
			Vector2(14, -18 + bob), Vector2(20, 22 + bob), Vector2(8, 14 + bob),
			Vector2(0, 24 + bob), Vector2(-8, 14 + bob)
		]),
		cloak_col
	)
	# Cuerdas rotas doradas alrededor
	for s in [-1.0, 1.0]:
		draw_line(Vector2(s * 12.0, -14.0 + bob), Vector2(s * 22.0, 8.0 + bob), Color(0.95, 0.78, 0.36, 0.72), 1.4)
	# Ojos / máscara espectral
	draw_rect(Rect2(-8, -10 + bob, 5, 4), core_col)
	draw_rect(Rect2(3, -10 + bob, 5, 4), core_col)

	if is_vuln:
		# Indicador visual claro de vulnerabilidad (pisa encima o golpea con Dash)
		var arrow_y := -42.0 + sin(clock * 10.0) * 4.0
		draw_colored_polygon(
			PackedVector2Array([Vector2(-7, arrow_y - 6), Vector2(7, arrow_y - 6), Vector2(0, arrow_y + 4)]),
			Color(1.0, 0.90, 0.42, 0.98)
		)
		draw_arc(Vector2(0, bob), 28.0, 0.0, TAU, 32, Color(1.0, 0.90, 0.42, 0.85), 2.0)
