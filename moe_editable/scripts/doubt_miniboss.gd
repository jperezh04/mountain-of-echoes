@tool
class_name DoubtMiniboss
extends Node2D
## Miniboss del Nivel 03: "EL ECO DE LA DUDA".
## Encarna los temores del protagonista sobre si vale la pena salvar a un pueblo
## ingrato. Incluye fase INTRO_WAIT para la entrada WARNING + diálogo con el prota,
## barreras espectrales en la arena y combate en 3 fases.

signal boss_intro_requested(boss_name: String)
signal boss_awakened(boss_name: String, taunt: String)
signal boss_taunted(taunt: String, hp: int, max_hp: int)
signal boss_damaged(hp: int, max_hp: int)
signal boss_defeated()

enum State { DORMANT, INTRO_WAIT, HOVER_CAST, SWEEP_TELEGRAPH, SWEEP_DASH, VULNERABLE, HURT_RECOIL, DEFEATED }

const PHASE_TAUNTS := {
	3: "«¿De verdad vale la pena salvar a un pueblo que cerró sus puertas y marcó tu casa con cal?»",
	2: "«Aunque traigas la lluvia, los viejos del estrado se llevarán los aplausos... nadie recordará a Abel.»",
	1: "«¡Sálvate solo con tu familia! ¿Por qué arriesgar la vida por gente que te condenó sin escuchar?»",
}

@export var max_hp := 3
@export var arena_left_x := 3680.0
@export var arena_right_x := 4240.0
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
var arena_locked := false
var intro_seen_once := false
var hit_ring_timer := 0.0
var projectiles: Array[Dictionary] = [] # {pos, vel, life}


func _ready() -> void:
	home_pos = global_position
	hp = max_hp


func reset_boss() -> void:
	if state == State.DEFEATED:
		return
	hp = max_hp
	state = State.DORMANT
	arena_locked = false
	global_position = home_pos
	projectiles.clear()
	state_timer = 0.0
	attack_cycle = 0
	queue_redraw()


func start_combat_after_intro() -> void:
	if state == State.DEFEATED:
		return
	intro_seen_once = true
	arena_locked = true
	state = State.HOVER_CAST
	state_timer = 1.05
	attack_cycle = 0
	var line := String(PHASE_TAUNTS.get(hp, PHASE_TAUNTS[3]))
	boss_awakened.emit("EL ECO DE LA DUDA", line)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		clock += delta
		queue_redraw()
		return
	if state == State.DEFEATED:
		return

	clock += delta
	hit_ring_timer = maxf(0.0, hit_ring_timer - delta)
	_update_projectiles(delta)

	if not is_instance_valid(target):
		queue_redraw()
		return

	# Durante la entrada WARNING + diálogo, el jefe flota imponente frente al prota
	if state == State.INTRO_WAIT:
		global_position = home_pos + Vector2(0.0, sin(clock * 3.0) * 6.0)
		queue_redraw()
		return

	if target.locked:
		queue_redraw()
		return

	# Mantener al jugador dentro de la arena mientras el duelo está activo
	if arena_locked and state != State.DORMANT:
		if target.global_position.x < arena_left_x + 14.0:
			target.global_position.x = arena_left_x + 14.0
			target.velocity.x = maxf(0.0, target.velocity.x)
		elif target.global_position.x > arena_right_x - 14.0:
			target.global_position.x = arena_right_x - 14.0
			target.velocity.x = minf(0.0, target.velocity.x)

	match state:
		State.DORMANT:
			global_position = home_pos + Vector2(0.0, sin(clock * 2.4) * 7.0)
			if target.global_position.x >= arena_left_x + 56.0 and global_position.distance_to(target.global_position) <= trigger_distance + 130.0:
				_trigger_intro_or_combat()

		State.HOVER_CAST:
			state_timer -= delta
			var desired_x := clampf(target.global_position.x + sin(clock * 2.2) * 115.0, arena_left_x + 52.0, arena_right_x - 52.0)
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
			var edge_x := arena_right_x - 38.0 if sweep_dir < 0.0 else arena_left_x + 38.0
			global_position = global_position.lerp(Vector2(edge_x, sweep_y), clampf(delta * 8.0, 0.0, 1.0))
			if state_timer <= 0.0:
				state = State.SWEEP_DASH
				state_timer = 1.15

		State.SWEEP_DASH:
			state_timer -= delta
			var dash_spd := 345.0 + float(max_hp - hp) * 42.0
			global_position.x += sweep_dir * dash_spd * delta
			_check_body_collision()
			if state_timer <= 0.0 or global_position.x <= arena_left_x + 28.0 or global_position.x >= arena_right_x - 28.0:
				global_position.x = clampf(global_position.x, arena_left_x + 38.0, arena_right_x - 38.0)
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


func _trigger_intro_or_combat() -> void:
	arena_locked = true
	if boss_intro_requested.get_connections().size() > 0:
		state = State.INTRO_WAIT
		boss_intro_requested.emit("EL ECO DE LA DUDA")
	else:
		start_combat_after_intro()


func _awaken() -> void:
	start_combat_after_intro()


func _fire_doubt_orbs() -> void:
	if not is_instance_valid(target):
		return
	var p_center := target.global_position + Vector2(0, -18)
	var base_dir := (p_center - global_position).normalized()
	var orb_speed := 180.0 + float(max_hp - hp) * 22.0
	var angles: PackedFloat32Array = PackedFloat32Array([-0.26, 0.0, 0.26]) if hp >= 2 else PackedFloat32Array([-0.40, -0.15, 0.15, 0.40])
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
	state_timer = 3.2


func _update_projectiles(delta: float) -> void:
	var p_pos := target.global_position + Vector2(0, -18) if is_instance_valid(target) else Vector2(-9999, -9999)
	for i in range(projectiles.size() - 1, -1, -1):
		if i >= projectiles.size():
			continue
		var pr := projectiles[i]
		pr["pos"] = (pr["pos"] as Vector2) + (pr["vel"] as Vector2) * delta
		pr["life"] = float(pr["life"]) - delta
		var pos := pr["pos"] as Vector2
		if is_instance_valid(target) and not target.locked and pos.distance_to(p_pos) < 16.0:
			projectiles.remove_at(i)
			target.take_hit(false)
			# take_hit() puede disparar reset_boss() y vaciar projectiles; salimos del loop de forma segura.
			return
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
	if global_position.distance_to(p_center) < 38.0:
		var is_stomp: bool = target.velocity.y > 35.0 and target.global_position.y < global_position.y + 8.0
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
	hit_ring_timer = 0.45
	projectiles.clear()
	boss_damaged.emit(hp, max_hp)
	if hp <= 0:
		state = State.DEFEATED
		arena_locked = false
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

	# Barreras espectrales con bruma y destellos rúnicos en los extremos de la arena
	if arena_locked and not Engine.is_editor_hint():
		var wall_a := 0.40 + 0.16 * sin(clock * 7.0)
		for bx in [arena_left_x, arena_right_x]:
			var top_l := to_local(Vector2(bx, arena_floor_y - 196.0))
			var bot_l := to_local(Vector2(bx, arena_floor_y))
			draw_rect(Rect2(top_l.x - 6.0, top_l.y, 12.0, bot_l.y - top_l.y), Color(0.62, 0.14, 0.38, wall_a * 0.28))
			draw_line(top_l, bot_l, Color(0.92, 0.26, 0.48, wall_a), 3.0)
			draw_line(top_l, bot_l, Color(1.0, 0.78, 0.88, wall_a * 1.15), 1.2)
			for r in range(5):
				var ry := lerpf(bot_l.y - 10.0, top_l.y + 12.0, fposmod(clock * 0.35 + float(r) * 0.2, 1.0))
				draw_circle(Vector2(top_l.x, ry), 2.5, Color(1.0, 0.72, 0.84, 0.78))

	# Onda de choque dorada al recibir un golpe
	if hit_ring_timer > 0.0:
		var prog := 1.0 - (hit_ring_timer / 0.45)
		draw_arc(Vector2.ZERO, lerpf(16.0, 88.0, prog), 0.0, TAU, 36, Color(1.0, 0.90, 0.48, (1.0 - prog) * 0.9), 3.0)

	# Línea de telegrafiado del Barrido de Rencor
	if state == State.SWEEP_TELEGRAPH:
		var left_local := to_local(Vector2(arena_left_x + 20.0, sweep_y))
		var right_local := to_local(Vector2(arena_right_x - 20.0, sweep_y))
		var pulse := 0.45 + 0.45 * absf(sin(clock * 18.0))
		draw_line(left_local, right_local, Color(1.0, 0.25, 0.36, pulse), 4.0)

	# Proyectiles de Duda con halo y estela
	for pr in projectiles:
		var lp := to_local(pr["pos"] as Vector2)
		var vdir := (pr["vel"] as Vector2).normalized()
		draw_line(lp, lp - vdir * 14.0, Color(0.90, 0.26, 0.56, 0.45), 3.5)
		draw_circle(lp, 10.5, Color(0.75, 0.20, 0.48, 0.26))
		draw_circle(lp, 5.8, Color(1.0, 0.34, 0.52, 0.96))
		draw_circle(lp, 2.3, Color(1.0, 0.90, 0.94, 1.0))

	# Cuerpo espectral del Eco de la Duda en doble capa con corona rota y motas oscuras
	var bob := sin(clock * 5.0) * 4.0
	var sway := sin(clock * 6.5) * 3.0
	var is_vuln := (state == State.VULNERABLE)
	var is_hurt := (state == State.HURT_RECOIL)
	var aura_col := Color(1.0, 0.86, 0.38, 0.36) if is_vuln else Color(0.66, 0.22, 0.84, 0.28)
	var outer_cloak := Color(0.20, 0.34, 0.54, 0.88) if is_vuln else Color(0.28, 0.12, 0.40, 0.84)
	var cloak_col := Color(0.30, 0.48, 0.68, 0.98) if is_vuln else (Color(1.0, 0.82, 0.82, 1.0) if is_hurt else Color(0.14, 0.08, 0.24, 0.98))
	var core_col := Color(1.0, 0.92, 0.45, 1.0) if is_vuln else Color(1.0, 0.30, 0.46, 0.98)

	draw_circle(Vector2(0, bob), 40.0 if is_vuln else 34.0, Color(aura_col.r, aura_col.g, aura_col.b, aura_col.a * 0.45))
	draw_circle(Vector2(0, bob), 28.0 if is_vuln else 24.0, aura_col)

	# Capa exterior ondeante
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-25 + sway, 26 + bob), Vector2(-17, -18 + bob), Vector2(0, -33 + bob),
			Vector2(17, -18 + bob), Vector2(25 + sway, 26 + bob), Vector2(10 + sway * 0.5, 16 + bob),
			Vector2(0 + sway, 28 + bob), Vector2(-10 + sway * 0.5, 16 + bob)
		]),
		outer_cloak
	)
	# Silueta interior de arpa sombría
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-19, 21 + bob), Vector2(-13, -17 + bob), Vector2(0, -29 + bob),
			Vector2(13, -17 + bob), Vector2(19, 21 + bob), Vector2(7, 13 + bob),
			Vector2(0, 23 + bob), Vector2(-7, 13 + bob)
		]),
		cloak_col
	)
	# Corona rota de cristal sobre la cabeza
	var crown_col := Color(1.0, 0.88, 0.44, 0.95) if is_vuln else Color(0.84, 0.42, 0.96, 0.92)
	draw_colored_polygon(PackedVector2Array([Vector2(-10, -24 + bob), Vector2(-6, -37 + bob), Vector2(-2, -26 + bob)]), crown_col)
	draw_colored_polygon(PackedVector2Array([Vector2(2, -26 + bob), Vector2(7, -38 + bob), Vector2(10, -24 + bob)]), crown_col)
	# Cuerdas rotas doradas vibrando
	for s in [-1.0, 1.0]:
		var vib := sin(clock * 22.0 + s) * 1.5
		draw_line(Vector2(s * 12.0, -14.0 + bob), Vector2(s * 24.0 + vib, 10.0 + bob), Color(0.98, 0.82, 0.40, 0.82), 1.6)
	# Ojos luminosos con halo
	draw_circle(Vector2(-5.5, -8 + bob), 5.0, Color(core_col.r, core_col.g, core_col.b, 0.35))
	draw_circle(Vector2(5.5, -8 + bob), 5.0, Color(core_col.r, core_col.g, core_col.b, 0.35))
	draw_rect(Rect2(-8, -10 + bob, 5, 4), core_col)
	draw_rect(Rect2(3, -10 + bob, 5, 4), core_col)

	# Motas oscuras orbitando alrededor
	for m in range(5):
		var ma := clock * 2.2 + float(m) * (TAU / 5.0)
		var mp := Vector2(cos(ma) * 32.0, sin(ma) * 18.0 + bob)
		draw_circle(mp, 2.2, Color(1.0, 0.88, 0.45, 0.78) if is_vuln else Color(0.82, 0.32, 0.92, 0.65))

	if is_vuln:
		var arrow_y := -48.0 + sin(clock * 10.0) * 4.0
		draw_colored_polygon(
			PackedVector2Array([Vector2(-7, arrow_y - 6), Vector2(7, arrow_y - 6), Vector2(0, arrow_y + 4)]),
			Color(1.0, 0.90, 0.42, 0.98)
		)
		draw_arc(Vector2(0, bob), 30.0, 0.0, TAU, 32, Color(1.0, 0.90, 0.42, 0.88), 2.2)
