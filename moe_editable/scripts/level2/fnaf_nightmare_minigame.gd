class_name FnafNightmareMinigame
extends Node2D
## Minijuego Tétrico 8-Bit al Morir estilo FNaF 2 ("S-A-V-E-T-H-E-M" / Laboratorio 08 Flocking Boids).
## Sin carteles obvios: todos los personajes son figuras 8-bit de bloques estilo Atari 2600 que se
## agrupan mediante el algoritmo Boids (Separación, Alineamiento y Cohesión), mientras una voz
## robótica sintetizada deletrea letra por letra en inglés: T-R-A-I-T-O-R, L-I-A-R, G-U-I-L-T-Y...

signal nightmare_finished(survived: bool)

const MurmurBoidScene = preload("res://moe_editable/prefabs/level2/murmur_boid.tscn")

const SPELLED_WORDS_EN := [
	"TRAITOR",
	"LIAR",
	"GUILTY",
	"COWARD",
	"MURDERER",
	"ABANDONED",
]

@export_group("Parámetros de Pesadilla 8-Bit FNaF")
@export var survival_duration: float = 12.5
@export var player_move_speed: float = 108.0
@export var flashlight_range: float = 185.0
@export var flashlight_half_angle_deg: float = 31.0
@export var harp_pulse_cooldown: float = 2.6
@export var harp_pulse_radius: float = 135.0
@export var letter_spell_interval: float = 1.45 ## Deletreo lento y pesado: 1 sola palabra por minijuego
@export var intro_static_duration: float = 0.78 ## Mini pausa con estática televisiva CRT antes de empezar

@onready var player_node: CharacterBody2D = $NightmarePlayer
@onready var boids_container: Node2D = $MurmurSwarm
@onready var sfx_player: AudioStreamPlayer = $Audio/Sfx
@onready var drone_player: AudioStreamPlayer = $Audio/Drone

var boids: Array[MurmurBoid] = []
var time_remaining: float = 10.5
var pulse_cd_timer: float = 0.0
var pulse_ring_timer: float = 0.0
var pulse_ring_origin: Vector2 = Vector2.ZERO
var static_glitch_alpha: float = 0.14
var aim_dir: Vector2 = Vector2.RIGHT
var player_walk_clock: float = 0.0
var player_is_moving: bool = false

# Estado del deletreo robótico en inglés estilo FNaF 2 (1 sola palabra elegida al azar por minijuego)
var chosen_word: String = "TRAITOR"
var current_letter_idx: int = 0
var spell_timer: float = 0.65
var spelling_completed: bool = false
var spelled_display_text: String = ""
var letter_voice_cache: Dictionary = {}

var is_standalone: bool = true
var debug_boids_visible: bool = false
var end_outcome_timer: float = 0.0
var outcome_survived: bool = false
var outcome_resolved: bool = false
var intro_static_timer: float = 0.0

# Nodos UI estilo Atari CRT 8-bit
var hud_layer: CanvasLayer = null
var crt_canvas: Control = null
var lbl_spelled_word: Label = null
var lbl_sub_hint: Label = null
var lbl_debug_boids: Label = null

var sfx_abel_chord_stream: AudioStreamWAV = null
var sfx_jumpscare_chord_stream: AudioStreamWAV = null
var sfx_crt_static_stream: AudioStreamWAV = null


func _ready() -> void:
	is_standalone = (get_tree().current_scene == self)
	if is_standalone:
		get_window().content_scale_size = Vector2i(640, 360)
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	time_remaining = survival_duration
	chosen_word = SPELLED_WORDS_EN[randi() % SPELLED_WORDS_EN.size()]
	current_letter_idx = 0
	spelling_completed = false
	spell_timer = 0.65
	intro_static_timer = intro_static_duration

	_setup_audio()
	_setup_boids_swarm()
	_setup_fnaf_crt_hud()

	# Congelar Boids y ocultar avisos mientras corre la mini pausa de estática CRT
	if intro_static_timer > 0.0:
		for b in boids:
			if is_instance_valid(b):
				b.set_physics_process(false)
		if lbl_sub_hint:
			lbl_sub_hint.visible = false
		if drone_player and drone_player.playing:
			drone_player.stop()
		if sfx_player and sfx_crt_static_stream and DisplayServer.get_name() != "headless":
			sfx_player.stream = sfx_crt_static_stream
			sfx_player.pitch_scale = 1.0
			sfx_player.volume_db = -6.0
			sfx_player.play()


func _setup_audio() -> void:
	sfx_abel_chord_stream = AbyssVoiceSynth.make_brother_blip(293.66)
	sfx_jumpscare_chord_stream = AbyssVoiceSynth.make_rancor_chord()
	sfx_crt_static_stream = AbyssVoiceSynth.make_crt_static_burst(maxf(0.25, intro_static_duration))

	# Pre-cachear los fonemas robóticos 8-bit de las letras en inglés usadas
	for word in SPELLED_WORDS_EN:
		for i in range(word.length()):
			var ch: String = word[i]
			if not letter_voice_cache.has(ch):
				letter_voice_cache[ch] = AbyssVoiceSynth.make_fnaf_8bit_letter_voice(ch)

	if drone_player:
		drone_player.stream = AbyssVoiceSynth.make_lavender_drone_loop()
		drone_player.pitch_scale = 0.68
		drone_player.volume_db = -12.0
		if DisplayServer.get_name() != "headless":
			drone_player.play()


func _setup_boids_swarm() -> void:
	boids.clear()
	if is_instance_valid(boids_container):
		for ch in boids_container.get_children():
			if ch is MurmurBoid:
				var mb := ch as MurmurBoid
				mb.target_player = player_node
				boids.append(mb)

	if boids.is_empty() and is_instance_valid(boids_container):
		var spawn_offsets := [
			Vector2(-220, -110), Vector2(-195, -80), Vector2(-235, -65),
			Vector2(220, -105), Vector2(198, -72), Vector2(236, -55),
			Vector2(-180, 118), Vector2(-145, 132),
			Vector2(185, 115), Vector2(152, 132),
		]
		for i in range(spawn_offsets.size()):
			var mb: MurmurBoid = MurmurBoidScene.instantiate()
			mb.position = Vector2(320, 180) + spawn_offsets[i]
			mb.target_player = player_node
			boids_container.add_child(mb)
			boids.append(mb)


func _setup_fnaf_crt_hud() -> void:
	hud_layer = $HUD if has_node("HUD") else CanvasLayer.new()
	if not hud_layer.is_inside_tree():
		hud_layer.name = "HUD"
		hud_layer.layer = 25
		add_child(hud_layer)

	for ch in hud_layer.get_children():
		ch.queue_free()

	crt_canvas = Control.new()
	crt_canvas.name = "FnafCrtOverlay"
	crt_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	crt_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crt_canvas.draw.connect(_draw_crt_overlay)
	hud_layer.add_child(crt_canvas)

	# Deletreo 8-bit gigante estilo FNaF 2 ("T - R - A - I - T - O - R")
	lbl_spelled_word = Label.new()
	lbl_spelled_word.position = Vector2(20, 16)
	lbl_spelled_word.size = Vector2(600, 36)
	lbl_spelled_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_spelled_word.text = ""
	lbl_spelled_word.add_theme_font_size_override("font_size", 22)
	lbl_spelled_word.add_theme_color_override("font_color", Color(0.92, 0.16, 0.24, 0.96))
	lbl_spelled_word.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 1.0))
	lbl_spelled_word.add_theme_constant_override("shadow_offset_x", 2)
	lbl_spelled_word.add_theme_constant_override("shadow_offset_y", 2)
	hud_layer.add_child(lbl_spelled_word)

	lbl_sub_hint = Label.new()
	lbl_sub_hint.position = Vector2(20, 332)
	lbl_sub_hint.size = Vector2(600, 18)
	lbl_sub_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_sub_hint.text = "[WASD] MOVE   ·   [MOUSE] FLASHLIGHT   ·   [SPACE] PULSE   ·   [F3] BOIDS"
	lbl_sub_hint.add_theme_font_size_override("font_size", 9)
	lbl_sub_hint.add_theme_color_override("font_color", Color(0.45, 0.42, 0.54, 0.78))
	hud_layer.add_child(lbl_sub_hint)

	lbl_debug_boids = Label.new()
	lbl_debug_boids.position = Vector2(18, 52)
	lbl_debug_boids.size = Vector2(460, 44)
	lbl_debug_boids.visible = debug_boids_visible
	lbl_debug_boids.add_theme_font_size_override("font_size", 9)
	lbl_debug_boids.add_theme_color_override("font_color", Color(0.48, 0.98, 0.78, 0.95))
	hud_layer.add_child(lbl_debug_boids)


func _physics_process(delta: float) -> void:
	pulse_cd_timer = maxf(0.0, pulse_cd_timer - delta)
	pulse_ring_timer = maxf(0.0, pulse_ring_timer - delta)
	static_glitch_alpha = lerpf(static_glitch_alpha, 0.10 + 0.05 * sin(Time.get_ticks_msec() * 0.02), 6.0 * delta)

	if crt_canvas:
		crt_canvas.queue_redraw()
	queue_redraw()

	# Mini pausa con estática CRT estilo FNaF antes de revelar el minijuego 8-bit
	if intro_static_timer > 0.0:
		intro_static_timer = maxf(0.0, intro_static_timer - delta)
		if intro_static_timer <= 0.0:
			for b in boids:
				if is_instance_valid(b):
					b.set_physics_process(true)
			if lbl_sub_hint:
				lbl_sub_hint.visible = true
			if drone_player and DisplayServer.get_name() != "headless" and not drone_player.playing:
				drone_player.play()
			static_glitch_alpha = 0.45
		return

	if outcome_resolved:
		end_outcome_timer -= delta
		if end_outcome_timer <= 0.0 and not is_standalone:
			nightmare_finished.emit(outcome_survived)
		return

	_update_english_letter_spelling(delta)

	time_remaining = maxf(0.0, time_remaining - delta)
	if time_remaining <= 0.0:
		_resolve_nightmare(true)
		return

	_update_player_and_flashlight(delta)
	_evaluate_boids_light_and_contact()
	_update_hud_labels()


func _update_english_letter_spelling(delta: float) -> void:
	if spelling_completed:
		return

	spell_timer -= delta
	if spell_timer <= 0.0:
		spell_timer = letter_spell_interval
		if current_letter_idx < chosen_word.length():
			var ch: String = chosen_word[current_letter_idx]
			current_letter_idx += 1
			var letters := PackedStringArray()
			for i in range(current_letter_idx):
				letters.append(chosen_word[i])
			spelled_display_text = " - ".join(letters)
			if lbl_spelled_word:
				lbl_spelled_word.text = spelled_display_text
			_play_letter_phoneme(ch)
			if current_letter_idx >= chosen_word.length():
				# Ya deletreó la única palabra de este minijuego: queda fija en pantalla
				spelling_completed = true


func _play_letter_phoneme(ch: String) -> void:
	if DisplayServer.get_name() == "headless" or not sfx_player:
		return
	var stream: AudioStreamWAV = letter_voice_cache.get(ch, null)
	if not stream:
		stream = AbyssVoiceSynth.make_fnaf_8bit_letter_voice(ch)
		letter_voice_cache[ch] = stream
	sfx_player.stream = stream
	sfx_player.pitch_scale = 0.86
	sfx_player.volume_db = -3.5
	sfx_player.play()


func _update_player_and_flashlight(delta: float) -> void:
	if not is_instance_valid(player_node):
		return

	var input_vec := Vector2(
		Input.get_axis("moee_left", "moee_right"),
		Input.get_axis("moee_up", "moee_down")
	)
	if input_vec.length() > 1.0:
		input_vec = input_vec.normalized()

	player_is_moving = input_vec.length() > 0.08
	if player_is_moving:
		player_walk_clock += delta

	player_node.velocity = input_vec * player_move_speed
	player_node.move_and_slide()
	player_node.global_position.x = clampf(player_node.global_position.x, 48.0, 592.0)
	player_node.global_position.y = clampf(player_node.global_position.y, 64.0, 308.0)

	var mouse_world := get_viewport().get_mouse_position()
	var to_mouse := mouse_world - player_node.global_position
	if to_mouse.length() > 6.0:
		aim_dir = to_mouse.normalized()
	elif input_vec.length() > 0.1:
		aim_dir = input_vec.normalized()


func _evaluate_boids_light_and_contact() -> void:
	if not is_instance_valid(player_node):
		return
	var p_pos := player_node.global_position
	var cos_half := cos(deg_to_rad(flashlight_half_angle_deg))

	for b in boids:
		if not is_instance_valid(b):
			continue
		var to_boid := b.global_position - p_pos
		var dist := to_boid.length()

		var in_cone := false
		if dist <= flashlight_range and dist > 0.001:
			var dir_unit := to_boid / dist
			if aim_dir.dot(dir_unit) >= cos_half:
				in_cone = true
		b.is_dazzled_by_light = in_cone

		if dist <= 14.5 and b.pulse_repel_timer <= 0.0:
			_resolve_nightmare(false)
			return


func trigger_abel_harp_pulse() -> void:
	if intro_static_timer > 0.0 or outcome_resolved or pulse_cd_timer > 0.0 or not is_instance_valid(player_node):
		return
	pulse_cd_timer = harp_pulse_cooldown
	pulse_ring_timer = 0.45
	pulse_ring_origin = player_node.global_position
	static_glitch_alpha = 0.34

	if sfx_player and sfx_abel_chord_stream and DisplayServer.get_name() != "headless":
		sfx_player.stream = sfx_abel_chord_stream
		sfx_player.pitch_scale = 1.0
		sfx_player.play()

	for b in boids:
		if is_instance_valid(b):
			if b.global_position.distance_to(pulse_ring_origin) <= harp_pulse_radius:
				b.apply_harp_pulse_repel(pulse_ring_origin, 1.2)


func _resolve_nightmare(survived: bool) -> void:
	if outcome_resolved:
		return
	outcome_resolved = true
	outcome_survived = survived
	end_outcome_timer = 1.45

	for b in boids:
		if is_instance_valid(b):
			b.set_physics_process(false)

	if survived:
		static_glitch_alpha = 0.06
		if lbl_spelled_word:
			lbl_spelled_word.add_theme_color_override("font_color", Color(0.55, 0.94, 1.0, 0.98))
			lbl_spelled_word.text = "A - W - A - K - E"
		if sfx_player and sfx_abel_chord_stream and DisplayServer.get_name() != "headless":
			sfx_player.stream = sfx_abel_chord_stream
			sfx_player.pitch_scale = 1.0
			sfx_player.play()
	else:
		static_glitch_alpha = 0.85
		if lbl_spelled_word:
			lbl_spelled_word.add_theme_color_override("font_color", Color(1.0, 0.12, 0.20, 1.0))
			lbl_spelled_word.text = "G - U - I - L - T - Y"
		if sfx_player and sfx_jumpscare_chord_stream and DisplayServer.get_name() != "headless":
			sfx_player.stream = sfx_jumpscare_chord_stream
			sfx_player.pitch_scale = 0.85
			sfx_player.play()


func _update_hud_labels() -> void:
	if debug_boids_visible and lbl_debug_boids and not boids.is_empty():
		var sample_b := boids[0]
		lbl_debug_boids.text = (
			"LAB 08 FLOCKING (BOIDS) · Agentes: %d · Capa Física: 4 (Enemy)\n"
			+ "Radio Vecindad: %.0f px · Pesos -> Separación: %.1f | Alineamiento: %.1f | Cohesión: %.1f"
		) % [
			boids.size(),
			sample_b.detection_distance,
			sample_b.separation_weight,
			sample_b.alignment_weight,
			sample_b.cohesion_weight,
		]


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		trigger_abel_harp_pulse()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode if event.keycode != 0 else event.physical_keycode
		if k == KEY_SPACE:
			trigger_abel_harp_pulse()
		elif k == KEY_F3:
			debug_boids_visible = not debug_boids_visible
			if lbl_debug_boids:
				lbl_debug_boids.visible = debug_boids_visible
			for b in boids:
				if is_instance_valid(b):
					b.debug_draw_boids = debug_boids_visible
					b.queue_redraw()
		elif is_standalone and k == KEY_R:
			get_tree().reload_current_scene()
		elif is_standalone and (k == KEY_Q or k == KEY_ESCAPE):
			get_tree().change_scene_to_file("res://moe_editable/ui/main_menu.tscn")


func _draw() -> void:
	# Fondo negro puro de consola 8-bit Atari 2600 / FNaF 2
	draw_rect(Rect2(0, 0, 640, 360), Color(0.01, 0.01, 0.02, 1.0), true)

	# Muros de ladrillos 8-bit en bloques discretos alrededor de la sala
	var brick_col := Color(0.22, 0.10, 0.24, 1.0)
	for bx in range(28, 608, 16):
		draw_rect(Rect2(bx, 50, 14, 6), brick_col, true)
		draw_rect(Rect2(bx, 318, 14, 6), brick_col, true)
	for by in range(58, 316, 16):
		draw_rect(Rect2(28, by, 6, 14), brick_col, true)
		draw_rect(Rect2(606, by, 6, 14), brick_col, true)

	if not is_instance_valid(player_node):
		return
	var p_pos := player_node.global_position

	# Cono de linterna 8-bit escalonado estilo Atari
	var half_rad := deg_to_rad(flashlight_half_angle_deg)
	var base_ang := aim_dir.angle()
	var cone_pts := PackedVector2Array([p_pos])
	var steps := 8
	for i in range(steps + 1):
		var a := base_ang - half_rad + (half_rad * 2.0) * (float(i) / float(steps))
		cone_pts.append((p_pos + Vector2.from_angle(a) * flashlight_range).snapped(Vector2(4, 4)))
	var flicker := 1.0 if int(floorf(float(Time.get_ticks_msec()) / 90.0)) % 7 != 0 else 0.45
	draw_colored_polygon(cone_pts, Color(0.95, 0.88, 0.55, 0.16 * flicker))

	# Onda cuadrada/octagonal 8-bit del pulso [ESPACIO]
	if pulse_ring_timer > 0.0:
		var prog := 1.0 - (pulse_ring_timer / 0.45)
		var r := roundf(lerpf(16.0, harp_pulse_radius, prog) / 4.0) * 4.0
		draw_rect(Rect2(pulse_ring_origin - Vector2(r, r), Vector2(r * 2.0, r * 2.0)), Color(0.55, 0.90, 1.0, (1.0 - prog) * 0.85), false, 3.0)

	# Protagonista en sprite 8-bit de bloques (Atari 2600 Panda/Hermano de Abel)
	_draw_8bit_player(p_pos.snapped(Vector2(2, 2)))


func _draw_8bit_player(pos: Vector2) -> void:
	var P := 2.0
	var step := (int(player_walk_clock * 6.0) % 2) if player_is_moving else 0
	var fur_col := Color(0.86, 0.38, 0.22, 1.0)
	var cream_col := Color(0.95, 0.90, 0.82, 1.0)
	var dark_col := Color(0.06, 0.04, 0.08, 1.0)
	var lamp_col := Color(1.0, 0.92, 0.45, 1.0)

	# Orejas 8-bit
	draw_rect(Rect2(pos.x - 3.5 * P, pos.y - 8.5 * P, 2.0 * P, 2.0 * P), cream_col, true)
	draw_rect(Rect2(pos.x + 1.5 * P, pos.y - 8.5 * P, 2.0 * P, 2.0 * P), cream_col, true)
	# Cabeza 8-bit
	draw_rect(Rect2(pos.x - 3.0 * P, pos.y - 6.5 * P, 6.0 * P, 5.0 * P), fur_col, true)
	# Ojos 8-bit
	draw_rect(Rect2(pos.x - 2.0 * P, pos.y - 5.0 * P, 1.5 * P, 1.5 * P), dark_col, true)
	draw_rect(Rect2(pos.x + 0.5 * P, pos.y - 5.0 * P, 1.5 * P, 1.5 * P), dark_col, true)
	draw_rect(Rect2(pos.x - 1.5 * P, pos.y - 5.0 * P, 1.0 * P, 1.0 * P), cream_col, true)
	draw_rect(Rect2(pos.x + 1.0 * P, pos.y - 5.0 * P, 1.0 * P, 1.0 * P), cream_col, true)
	# Torso 8-bit
	draw_rect(Rect2(pos.x - 2.5 * P, pos.y - 1.5 * P, 5.0 * P, 4.5 * P), fur_col, true)
	# Piernas 8-bit en 2 frames
	var l_h := 3.0 * P if step == 0 else 1.5 * P
	var r_h := 1.5 * P if step == 0 else 3.0 * P
	draw_rect(Rect2(pos.x - 2.5 * P, pos.y + 3.0 * P, 2.0 * P, l_h), dark_col, true)
	draw_rect(Rect2(pos.x + 0.5 * P, pos.y + 3.0 * P, 2.0 * P, r_h), dark_col, true)
	# Linterna 8-bit apuntando hacia aim_dir
	var lamp_pos := (pos + aim_dir * (5.0 * P)).snapped(Vector2(2, 2))
	draw_rect(Rect2(lamp_pos.x - P, lamp_pos.y - P, 2.0 * P, 2.0 * P), lamp_col, true)


func _draw_crt_overlay() -> void:
	if not crt_canvas:
		return
	# Mini pausa de estática CRT a pantalla completa (estilo transición FNaF 2)
	if intro_static_timer > 0.0:
		var tick := int(floorf(float(Time.get_ticks_msec()) / 28.0))
		crt_canvas.draw_rect(Rect2(0, 0, 640, 360), Color(0.05, 0.05, 0.07, 1.0), true)
		var seed_v := (tick * 1103515245 + 12345) & 0x7fffffff
		for row in range(0, 360, 6):
			for col in range(0, 640, 16):
				seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
				var v := float(seed_v % 100) / 100.0
				if v > 0.36:
					var gray := lerpf(0.14, 0.88, v)
					crt_canvas.draw_rect(Rect2(col, row, 16.0, 5.0), Color(gray, gray, gray * 1.04, 0.88), true)
		# Bandas de desfase horizontal CRT
		var band_y := fposmod(float(tick * 29), 360.0)
		crt_canvas.draw_rect(Rect2(0, band_y, 640, 22.0), Color(0.95, 0.96, 1.0, 0.42), true)
		crt_canvas.draw_rect(Rect2(0, fposmod(band_y + 150.0, 360.0), 640, 9.0), Color(0.0, 0.0, 0.0, 0.65), true)
		for y in range(0, 360, 3):
			crt_canvas.draw_rect(Rect2(0, y, 640, 1.0), Color(0.0, 0.0, 0.0, 0.48), true)
		return

	# Scanlines gruesas 8-bit cada 3 píxeles estilo televisor CRT de FNaF 2
	for y in range(0, 360, 3):
		crt_canvas.draw_rect(Rect2(0, y, 640, 1.0), Color(0.0, 0.0, 0.0, 0.34), true)

	# Barras de interferencia Atari
	if static_glitch_alpha > 0.02:
		for i in range(12):
			var ry := fposmod(float(i * 43) + float(Time.get_ticks_msec()) * 0.125, 360.0)
			crt_canvas.draw_rect(Rect2(0, ry, 640, 3.0), Color(0.85, 0.78, 0.95, static_glitch_alpha * 0.25), true)
