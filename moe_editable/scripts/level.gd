extends Node2D
## Controlador principal de los niveles de plataforma (Nivel 01: Paso y Nivel 03: Cumbre).
## Coordina:
## - Sistema de 3 vidas + minijuego de muerte FNaF 8-bit (probabilidad 1/100 al perder las 3 vidas,
##   con mini pausa de estática CRT, además de [F4] / códigos 1987 y ABEL).
## - Director IA de Aprendizaje de Mañas: aprende en Nivel 01 y castiga activamente en Nivel 03
##   (Escarcha Anti-Dash, Intercepción Aérea, Estalactitas Predictivas, Hipotermia y Coronas de Espinas).

const TelemetryManagerScript = preload("res://moe_editable/scripts/telemetry.gd")
const GameProgressScript = preload("res://moe_editable/scripts/game_progress.gd")
const EchoShadowScene = preload("res://moe_editable/prefabs/shadow.tscn")
const FnafNightmareScene = preload("res://moe_editable/fnaf_nightmare_minigame.tscn")

@export var level_number := 1
@export var level_title := "01 / EL PASO DE LOS GUARDIANES"
@export var level_subtitle := "Atraviesa la cordillera hasta el Puente Antiguo"
@export var next_scene_path := "res://moe_editable/shadow_abyss_level.tscn"
@export var fall_limit := 680.0
@export var shadow_trigger_x := 2960.0
@export var shadow_deactivate_x := 6120.0
@export var starting_lives := 3
@export_range(0.0, 1.0, 0.001) var fnaf_minigame_chance := 0.01 ## 1/100 al perder las 3 vidas

@onready var player = $Player
@onready var ground: TileMapLayer = $Ground
@onready var music: AudioStreamPlayer = $Audio/Music
@onready var sound: AudioStreamPlayer = $Audio/Effect
@onready var jump_sound: AudioStreamPlayer = $Audio/Jump
@onready var stats: Label = $HUD/Stats
@onready var notice: Label = $HUD/Notice
@onready var win_panel: Panel = $HUD/WinPanel
@onready var win_label: Label = $HUD/WinPanel/WinText
@onready var btn_main_menu: Button = $HUD/BtnMainMenu

var telemetry = TelemetryManagerScript.new()
var shadow: EchoShadow = null
var miniboss: Node2D = null
var avalanche: Node2D = null

var guardians: Array[Node] = []
var items: Array[Node] = []
var crumble_platforms: Array[Node] = []
var moving_platforms: Array[Node] = []
var env_zones: Array[Node] = []
var lore_cairns: Array[Node] = []

var lives := 3
var total_runes := 0
var total_echoes := 0
var runes := 0
var echoes := 0
var deaths := 0
var elapsed := 0.0
var note_time := 0.0
var finished := false
var game_over := false
var in_fnaf_minigame := false
var paused := false
var debug_visible := false
var muted := false
var active_checkpoint: Node2D

# Easter egg / debug para probar el minijuego de muerte en cualquier nivel
var fnaf_forced_next_gameover := false
var secret_code_buffer := ""

# Estado del Director IA de Castigo de Mañas (Nivel 03)
var active_punishment_id := "none"
var active_punishment_label := "OBSERVANDO"
var camper_frost := 0.0
var icicle_cooldown := 3.5
var base_dash_recharge := 0.8
var active_icicles: Array[Node2D] = []

# Elementos UI dinámicos
var pause_overlay: Control = null
var pause_btn_music: Button = null
var intro_banner: Panel = null
var env_pill: Label = null
var director_panel: Panel = null
var director_label: Label = null
var director_bar_fill: ColorRect = null
var frost_vignette: ColorRect = null
var boss_panel: Panel = null
var boss_label: Label = null
var boss_hp_bar: ColorRect = null
var avalanche_label: Label = null
var escape_icicle_timer := 2.4

# Entrada WARNING y diálogo en chat con el Miniboss
var in_boss_dialogue := false
var boss_warning_timer := 0.0
var boss_warning_panel: Panel = null
var boss_warning_title: Label = null
var dialogue_panel: Panel = null
var dialogue_speaker: Label = null
var dialogue_text: Label = null
var dialogue_hint: Label = null
var dialogue_portrait_hero: TextureRect = null
var dialogue_portrait_boss: ColorRect = null
var dialogue_lines: Array[Dictionary] = []
var dialogue_idx := 0
var dialogue_post_victory := false


func _ready() -> void:
	GameProgressScript.load_game()
	muted = GameProgressScript.music_muted
	_apply_saved_audio()
	lives = maxi(1, starting_lives)

	$HUD.show()
	$Backdrop.show()
	get_window().content_scale_size = Vector2i(800, 450)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	if has_node("HUD/Title"):
		$HUD/Title.hide()
	if has_node("HUD/Subtitle"):
		$HUD/Subtitle.hide()
	if has_node("HUD/Objective"):
		$HUD/Objective.hide()
	if has_node("HUD/BottomPanel"):
		$HUD/BottomPanel.hide()
	if has_node("HUD/Controls"):
		$HUD/Controls.hide()
	if btn_main_menu:
		btn_main_menu.text = "☰  PAUSA"
		if not btn_main_menu.pressed.is_connected(_toggle_pause):
			btn_main_menu.pressed.connect(_toggle_pause)

	_register_input()
	player.fall_limit = fall_limit
	base_dash_recharge = player.dash_recharge

	_fit_camera_limits()

	# Detectar guardianes en la escena
	for node in find_children("*", "CharacterBody2D", true, false):
		if node.has_method("reset_guardian"):
			guardians.append(node)
			node.target = player

	# Detectar plataformas frágiles y móviles (AnimatableBody2D hereda de StaticBody2D)
	for node in find_children("*", "StaticBody2D", true, false):
		if node is AnimatableBody2D:
			if node.has_method("reset_platform"):
				moving_platforms.append(node)
		elif "shake_speed_multiplier" in node:
			crumble_platforms.append(node)

	# Detectar items, zonas ambientales (hielo/viento/corrientes) e hitos narrativos
	for node in find_children("*", "Area2D", true, false):
		if node.has_method("activate"):
			items.append(node)
			if node.kind == "rune":
				total_runes += 1
			elif node.kind == "echo":
				total_echoes += 1
			var cb := _on_item_entered.bind(node)
			if not node.body_entered.is_connected(cb):
				node.body_entered.connect(cb)
		elif node.has_method("reset_ai_modifiers"):
			env_zones.append(node)
		elif node.has_signal("lore_discovered"):
			lore_cairns.append(node)
			if not node.lore_discovered.is_connected(_on_lore_cairn_discovered):
				node.lore_discovered.connect(_on_lore_cairn_discovered)

	# Detectar Miniboss (Nivel 3) y Muro de Avalancha (Nivel 4)
	for node in find_children("*", "Node2D", true, false):
		if node.has_signal("boss_defeated"):
			miniboss = node
			miniboss.target = player
			if miniboss.has_signal("boss_intro_requested"):
				miniboss.boss_intro_requested.connect(_on_boss_intro_requested)
			miniboss.boss_awakened.connect(_on_boss_awakened)
			miniboss.boss_taunted.connect(_on_boss_taunted)
			miniboss.boss_damaged.connect(_on_boss_damaged)
			miniboss.boss_defeated.connect(_on_boss_defeated)
		elif node.has_method("reset_behind") and node.has_method("distance_to_player"):
			avalanche = node
			avalanche.target = player

	# Conexiones con el jugador
	player.hurt.connect(_on_hurt)
	player.jumped.connect(_on_jump)
	player.dashed.connect(_on_dash)
	player.stomped.connect(_on_stomp)
	if player.has_signal("shield_broken"):
		player.shield_broken.connect(_on_shield_broken)

	# Conexiones con telemetría y Director IA de Mañas
	telemetry.adaptation_triggered.connect(_on_adaptation_triggered)
	telemetry.habit_punishment_changed.connect(_on_habit_punishment_changed)

	# Instanciar Sombra del Eco [ENM-02]
	_setup_shadow()

	# Compatibilidad si alguien lanza snow_level.tscn heredado
	if scene_file_path.ends_with("snow_level.tscn") and "start_checkpoint_index" in player:
		if player.start_checkpoint_index == 2:
			level_number = 3
			player.global_position = Vector2(2620, 304)
			player.spawn = Vector2(2620, 304)
			level_title = "03 / EL SANTUARIO DE LA CUMBRE"
			if player.camera:
				player.camera.reset_smoothing()

	_build_pause_menu()
	_build_env_indicator()

	# Director IA activo en TODOS los niveles de plataforma (01, 03 y 04) afectando al escenario
	_build_director_hud()
	if level_number >= 3:
		telemetry.load_prior_habits(GameProgressScript.habit_profile, 0.78 if level_number == 3 else 0.55)
		var remembered := GameProgressScript.dominant_habit()
		if remembered != "" and level_number == 3:
			var lbl := String(TelemetryManagerScript.HABIT_LABELS.get(remembered, remembered))
			_show_note("◈ La Cumbre recuerda tus mañas del Paso: %s" % lbl, 4.4)
		if telemetry.active_habit != "none":
			active_punishment_id = telemetry.active_habit
			active_punishment_label = String(TelemetryManagerScript.HABIT_LABELS.get(active_punishment_id, "ADAPTADO"))
			_apply_habit_countermeasures(active_punishment_id)

	if miniboss != null:
		_build_boss_hud()
	if avalanche != null:
		_build_avalanche_hud()

	_show_intro_banner()

	if note_time <= 0.0:
		notice.text = ""
	# Contorno oscuro en los avisos del HUD para máxima legibilidad sobre la luna y la nieve
	notice.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.08, 0.96))
	notice.add_theme_constant_override("outline_size", 4)
	win_panel.hide()

	if DisplayServer.get_name() != "headless":
		music.volume_db = -80.0 if muted else -23.0
		music.play()

	_update_hud()


func _apply_saved_audio() -> void:
	var vol := GameProgressScript.master_volume
	if vol <= 1.0:
		AudioServer.set_bus_volume_db(0, -80.0)
	else:
		AudioServer.set_bus_volume_db(0, linear_to_db(vol / 100.0))


func _fit_camera_limits() -> void:
	if not is_instance_valid(player) or not player.camera or not is_instance_valid(ground):
		return
	var used := ground.get_used_rect()
	if used.size.x > 0:
		var right_px := (used.position.x + used.size.x) * 16
		player.camera.limit_left = mini(0, used.position.x * 16)
		player.camera.limit_right = maxi(800, right_px)
		player.camera.limit_top = -160
		player.camera.limit_bottom = int(fall_limit)


func _setup_shadow() -> void:
	if EchoShadowScene and shadow_trigger_x > 0.0:
		shadow = EchoShadowScene.instantiate()
		shadow.trigger_x = shadow_trigger_x
		shadow.deactivate_x = shadow_deactivate_x
		shadow.delay = 2.2
		shadow.set_target(player)
		add_child(shadow)


func _build_env_indicator() -> void:
	env_pill = Label.new()
	env_pill.name = "EnvIndicator"
	env_pill.offset_left = 18.0
	env_pill.offset_top = 76.0 if level_number == 4 else 46.0
	env_pill.offset_right = 460.0
	env_pill.offset_bottom = 96.0 if level_number == 4 else 66.0
	env_pill.add_theme_font_size_override("font_size", 11)
	env_pill.add_theme_color_override("font_color", Color(0.62, 0.94, 1.0, 0.95))
	env_pill.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.08, 0.92))
	env_pill.add_theme_constant_override("outline_size", 3)
	env_pill.text = ""
	$HUD.add_child(env_pill)


func _build_director_hud() -> void:
	# Viñeta de congelación si el jugador se queda quieto (castigo camper)
	frost_vignette = ColorRect.new()
	frost_vignette.name = "FrostVignette"
	frost_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	frost_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frost_vignette.color = Color(0.45, 0.85, 1.0, 0.0)
	$HUD.add_child(frost_vignette)
	$HUD.move_child(frost_vignette, 0)

	# Panel discreto mostrando el hábito que aprende y adapta el escenario
	# En Nivel 04 se ubica a la izquierda bajo el panel de vidas para no chocar con el aviso de avalancha
	var is_l4 := (level_number == 4)
	var panel_w := 284.0 if is_l4 else 326.0
	director_panel = Panel.new()
	director_panel.name = "DirectorPanel"
	director_panel.offset_left = 18.0 if is_l4 else 340.0
	director_panel.offset_top = 46.0 if is_l4 else 12.0
	director_panel.offset_right = director_panel.offset_left + panel_w
	director_panel.offset_bottom = director_panel.offset_top + 28.0
	director_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.15, 0.86)
	sb.border_color = Color(0.45, 0.78, 0.95, 0.65)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	director_panel.add_theme_stylebox_override("panel", sb)
	$HUD.add_child(director_panel)

	director_label = Label.new()
	director_label.offset_left = 10.0
	director_label.offset_top = 3.0
	director_label.offset_right = panel_w - 10.0
	director_label.offset_bottom = 19.0
	director_label.add_theme_font_size_override("font_size", 10)
	director_label.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0, 0.96))
	director_label.text = "◈ LA MONTAÑA OBSERVA TU ESTILO..."
	director_panel.add_child(director_label)

	var bar_bg := ColorRect.new()
	bar_bg.position = Vector2(10.0, 20.0)
	bar_bg.size = Vector2(panel_w - 20.0, 4.0)
	bar_bg.color = Color(0.12, 0.18, 0.28, 0.9)
	director_panel.add_child(bar_bg)

	director_bar_fill = ColorRect.new()
	director_bar_fill.position = Vector2(10.0, 20.0)
	director_bar_fill.size = Vector2(0.0, 4.0)
	director_bar_fill.color = Color(0.42, 0.92, 1.0, 0.95)
	director_panel.add_child(director_bar_fill)


func _show_intro_banner() -> void:
	if GameProgressScript.intro_seen.get(level_number, false):
		return
	GameProgressScript.intro_seen[level_number] = true

	# Micro-prólogo breve al empezar el Nivel 01 por primera vez (contexto inmediato sin saturar)
	if level_number == 1 and DisplayServer.get_name() != "headless":
		var pro := ColorRect.new()
		pro.name = "PrologueCard"
		pro.set_anchors_preset(Control.PRESET_FULL_RECT)
		pro.color = Color(0.02, 0.04, 0.08, 0.94)
		pro.mouse_filter = Control.MOUSE_FILTER_IGNORE
		$HUD.add_child(pro)

		var plbl := Label.new()
		plbl.offset_left = 90.0
		plbl.offset_top = 164.0
		plbl.offset_right = 710.0
		plbl.offset_bottom = 290.0
		plbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		plbl.add_theme_font_size_override("font_size", 15)
		plbl.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0, 1.0))
		plbl.text = "Tres lunas sin lluvia. El Consejo señaló a mi hermano Abel cuando no volvió de la montaña.\n\nHoy subo con lo que quedó de su arpa para descubrir la verdad… y despertar la cumbre."
		pro.add_child(plbl)

		var ptw := create_tween()
		ptw.tween_interval(3.2)
		ptw.tween_property(pro, "modulate:a", 0.0, 0.85)
		ptw.tween_callback(pro.queue_free)

	intro_banner = Panel.new()
	intro_banner.name = "IntroBanner"
	intro_banner.offset_left = 170.0
	intro_banner.offset_top = 92.0
	intro_banner.offset_right = 630.0
	intro_banner.offset_bottom = 158.0
	intro_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.07, 0.13, 0.88)
	sb.border_color = Color(0.4, 0.92, 1.0, 0.78)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	intro_banner.add_theme_stylebox_override("panel", sb)
	$HUD.add_child(intro_banner)

	var lbl_t := Label.new()
	lbl_t.offset_left = 12.0
	lbl_t.offset_top = 10.0
	lbl_t.offset_right = 448.0
	lbl_t.offset_bottom = 34.0
	lbl_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_t.add_theme_font_size_override("font_size", 15)
	lbl_t.add_theme_color_override("font_color", Color(0.88, 0.97, 1.0, 1.0))
	lbl_t.text = level_title
	intro_banner.add_child(lbl_t)

	var lbl_sub := Label.new()
	lbl_sub.offset_left = 12.0
	lbl_sub.offset_top = 36.0
	lbl_sub.offset_right = 448.0
	lbl_sub.offset_bottom = 56.0
	lbl_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_sub.add_theme_font_size_override("font_size", 11)
	lbl_sub.add_theme_color_override("font_color", Color(0.62, 0.84, 0.94, 0.95))
	lbl_sub.text = level_subtitle
	intro_banner.add_child(lbl_sub)

	if DisplayServer.get_name() != "headless":
		var tw := create_tween()
		tw.tween_interval(2.4)
		tw.tween_property(intro_banner, "modulate:a", 0.0, 0.75)
		tw.tween_callback(intro_banner.queue_free)


func _build_pause_menu() -> void:
	pause_overlay = Control.new()
	pause_overlay.name = "PauseOverlay"
	pause_overlay.visible = false
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	$HUD.add_child(pause_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.03, 0.07, 0.72)
	pause_overlay.add_child(dim)

	var card := Panel.new()
	card.offset_left = 235.0
	card.offset_top = 86.0
	card.offset_right = 565.0
	card.offset_bottom = 364.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.08, 0.14, 0.96)
	sb.border_color = Color(0.4, 0.92, 1.0, 0.88)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	card.add_theme_stylebox_override("panel", sb)
	pause_overlay.add_child(card)

	var header := Label.new()
	header.offset_left = 16.0
	header.offset_top = 16.0
	header.offset_right = 314.0
	header.offset_bottom = 42.0
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 18)
	header.add_theme_color_override("font_color", Color(0.45, 0.95, 1.0, 1.0))
	header.text = "PAUSA"
	card.add_child(header)

	var sub := Label.new()
	sub.offset_left = 16.0
	sub.offset_top = 42.0
	sub.offset_right = 314.0
	sub.offset_bottom = 60.0
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color(0.68, 0.78, 0.88, 1.0))
	sub.text = level_title
	card.add_child(sub)

	_add_pause_button(card, "▶  CONTINUAR  [ESC]", 74.0, true, _toggle_pause)
	_add_pause_button(card, "↺  REINICIAR NIVEL", 120.0, false, _restart_level)
	pause_btn_music = _add_pause_button(card, "♫  MÚSICA: ENCENDIDA", 166.0, false, _toggle_music)
	_add_pause_button(card, "←  VOLVER AL MENÚ PRINCIPAL", 212.0, false, _return_to_main_menu)

	_refresh_pause_music_label()


func _add_pause_button(parent: Node, label: String, y: float, primary: bool, callback: Callable) -> Button:
	var btn := Button.new()
	btn.offset_left = 26.0
	btn.offset_top = y
	btn.offset_right = 304.0
	btn.offset_bottom = y + 36.0
	btn.text = label
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.28, 0.84, 0.99, 1.0) if primary else Color(0.08, 0.14, 0.22, 0.95)
	sb.border_color = Color(0.75, 0.98, 1.0, 1.0) if primary else Color(0.24, 0.38, 0.52, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = sb.bg_color.lightened(0.12)
	sb_h.border_color = Color(0.55, 0.96, 1.0, 1.0)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	var txt_col := Color(0.02, 0.05, 0.1, 1.0) if primary else Color(0.9, 0.95, 1.0, 1.0)
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", txt_col)
	btn.add_theme_font_size_override("font_size", 12)
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


func _refresh_pause_music_label() -> void:
	if pause_btn_music:
		pause_btn_music.text = "♫  MÚSICA: SILENCIADA" if muted else "♫  MÚSICA: ENCENDIDA"


func _toggle_music() -> void:
	muted = not muted
	GameProgressScript.music_muted = muted
	GameProgressScript.save_game()
	if music:
		music.volume_db = -80.0 if muted else -23.0
	_refresh_pause_music_label()


func _set_world_active(active: bool) -> void:
	if is_instance_valid(player):
		player.locked = not active
	for guardian in guardians:
		if is_instance_valid(guardian):
			guardian.set_physics_process(active)
	if is_instance_valid(shadow):
		shadow.set_physics_process(active)
	for mp in moving_platforms:
		if is_instance_valid(mp):
			mp.set_physics_process(active)
	for cp in crumble_platforms:
		if is_instance_valid(cp):
			cp.set_physics_process(active)
	if is_instance_valid(miniboss):
		miniboss.set_physics_process(active)
	if is_instance_valid(avalanche):
		avalanche.set_physics_process(active)


func _toggle_pause() -> void:
	if finished or game_over or in_fnaf_minigame or in_boss_dialogue or boss_warning_timer > 0.0 or has_node("CatcadeOverlay"):
		return
	paused = not paused
	_set_world_active(not paused)
	if pause_overlay:
		pause_overlay.visible = paused
	_refresh_pause_music_label()


func _restart_level() -> void:
	paused = false
	get_tree().paused = false
	get_tree().reload_current_scene()


func _register_input() -> void:
	var bindings := {
		"moee_left": [KEY_A, KEY_LEFT],
		"moee_right": [KEY_D, KEY_RIGHT],
		"moee_up": [KEY_W, KEY_UP],
		"moee_down": [KEY_S, KEY_DOWN],
		"moee_jump": [KEY_SPACE, KEY_W, KEY_UP],
		"moee_dash": [KEY_SHIFT],
		"moee_restart": [KEY_R],
		"moee_debug": [KEY_F3],
		"moee_mute": [KEY_M],
		"moee_pause": [KEY_ESCAPE]
	}
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			for key in bindings[action]:
				var event := InputEventKey.new()
				event.physical_keycode = key
				InputMap.action_add_event(action, event)


func _process(delta: float) -> void:
	if boss_warning_timer > 0.0:
		boss_warning_timer = maxf(0.0, boss_warning_timer - delta)
		if boss_warning_panel:
			var flash := 0.72 + 0.28 * sin(Time.get_ticks_msec() * 0.022)
			boss_warning_panel.modulate.a = flash
		if boss_warning_timer <= 0.0:
			if boss_warning_panel:
				boss_warning_panel.visible = false
			_begin_boss_intro_chat()
		return

	if not paused and not finished and not game_over and not in_fnaf_minigame and not in_boss_dialogue:
		elapsed += delta
		note_time = maxf(0.0, note_time - delta)
		if note_time <= 0.0:
			notice.text = ""
		telemetry.update(delta, elapsed, player)
		_update_summit_punishments(delta)
		if avalanche != null:
			_update_escape_hazards(delta)

	if is_instance_valid(player):
		$Backdrop/Background.camera_x = player.camera.get_screen_center_position().x

	_update_hud()


func _on_jump() -> void:
	telemetry.record_jump(elapsed)
	if DisplayServer.get_name() != "headless":
		jump_sound.play()


func _on_dash() -> void:
	telemetry.record_dash(elapsed)
	_play(preload("res://assets/audio/sounds/tap.wav"))


func _on_stomp() -> void:
	telemetry.record_stomp()
	_play(preload("res://assets/audio/sounds/explosion.wav"))


func _on_adaptation_triggered(state_name: String, _message: String, target_gravity_scale: float) -> void:
	if is_instance_valid(player) and active_punishment_id != "jump_spam" and active_punishment_id != "stomp_spam":
		player.target_gravity_scale = target_gravity_scale
	if active_punishment_id == "none":
		for ez in env_zones:
			if is_instance_valid(ez):
				if state_name == "ALIENTO SERENO":
					ez.ai_slip_mult = 1.25
					ez.ai_wind_mult = 0.78
					ez.ai_lift_mult = 1.06
				else:
					ez.reset_ai_modifiers()
	if has_node("Backdrop/Background"):
		var bg = $Backdrop/Background
		if state_name == "VIENTO GÉLIDO":
			bg.wind_factor = 2.4
		elif state_name == "ALIENTO SERENO":
			bg.wind_factor = 0.5
		else:
			bg.wind_factor = 1.0


# =============================================================================
# DIRECTOR IA EN TODOS LOS STAGES: CASTIGOS DINÁMICOS QUE ALTERAN EL ESCENARIO
# =============================================================================
func _on_habit_punishment_changed(habit_id: String, habit_label: String, _severity: float, whisper: String) -> void:
	active_punishment_id = habit_id
	active_punishment_label = habit_label
	_apply_habit_countermeasures(habit_id)
	if whisper != "":
		_show_note(whisper, 4.4)


func _apply_habit_countermeasures(habit_id: String) -> void:
	var is_l1 := (level_number == 1)
	var is_l4 := (level_number == 4)

	# 1. Restablecer valores base del jugador, enemigos y elementos del escenario
	if is_instance_valid(player):
		player.dash_recharge = base_dash_recharge
		player.target_gravity_scale = 1.0
	for g in guardians:
		if is_instance_valid(g):
			g.spiked_crown = false
			g.predictive_pursuit = false
			g.anti_dash_counter = false
			g.sense_multiplier = 1.0
	for cp in crumble_platforms:
		if is_instance_valid(cp):
			cp.shake_speed_multiplier = 1.0
	for mp in moving_platforms:
		if is_instance_valid(mp):
			mp.ai_speed_mult = 1.0
	for ez in env_zones:
		if is_instance_valid(ez):
			ez.reset_ai_modifiers()
	if is_instance_valid(shadow):
		shadow.delay = 2.2
	if has_node("Backdrop/Background"):
		$Backdrop/Background.wind_factor = 1.0

	# 2. Activar contramedidas en el escenario según la maña aprendida
	match habit_id:
		"dash_spam":
			if is_instance_valid(player):
				player.dash_recharge = base_dash_recharge * (1.45 if is_l1 else (1.55 if is_l4 else 1.75))
			for ez in env_zones:
				if is_instance_valid(ez):
					if ez.zone_kind == "ice":
						ez.ai_slip_mult = 0.72 if is_l1 else 0.64
						ez.ai_alert_tint = Color(0.55, 0.25, 0.95, 0.14)
					elif ez.zone_kind == "wind":
						ez.ai_wind_mult = 1.22 if is_l1 else 1.32
						ez.ai_alert_tint = Color(0.85, 0.32, 0.55, 0.10)
			if not is_l1:
				for g in guardians:
					if is_instance_valid(g):
						g.anti_dash_counter = true
			if has_node("Backdrop/Background"):
				$Backdrop/Background.wind_factor = 2.2
		"jump_spam":
			if is_instance_valid(player):
				player.target_gravity_scale = 1.18 if is_l1 else (1.22 if is_l4 else 1.26)
			for ez in env_zones:
				if is_instance_valid(ez) and ez.zone_kind == "updraft":
					ez.ai_lift_mult = 0.86 if is_l1 else 0.82
					ez.ai_alert_tint = Color(0.95, 0.38, 0.45, 0.13)
			if not is_l1:
				for g in guardians:
					if is_instance_valid(g):
						g.predictive_pursuit = true
			if has_node("Backdrop/Background"):
				$Backdrop/Background.wind_factor = 2.0
		"speed_rush":
			for cp in crumble_platforms:
				if is_instance_valid(cp):
					cp.shake_speed_multiplier = 0.65 if is_l1 else (0.62 if is_l4 else 0.48)
			for mp in moving_platforms:
				if is_instance_valid(mp):
					mp.ai_speed_mult = 1.24 if is_l1 else (1.30 if is_l4 else 1.40)
			if is_instance_valid(shadow):
				shadow.delay = 1.55 if is_l1 else 1.35
			if has_node("Backdrop/Background"):
				$Backdrop/Background.wind_factor = 2.3
		"camper":
			for g in guardians:
				if is_instance_valid(g):
					g.sense_multiplier = 1.28 if is_l1 else 1.48
			for ez in env_zones:
				if is_instance_valid(ez) and ez.zone_kind == "wind":
					ez.ai_gust_speed = 1.28 if is_l1 else 1.42
					ez.ai_alert_tint = Color(0.45, 0.85, 1.0, 0.10)
		"stomp_spam":
			if is_instance_valid(player):
				# Gravedad ligera flotante que altera el ritmo de caída para el pisotón
				player.target_gravity_scale = 0.90 if is_l1 else 0.87
			for g in guardians:
				if is_instance_valid(g):
					if is_l1:
						g.sense_multiplier = 1.25
					else:
						g.spiked_crown = true


func _update_summit_punishments(delta: float) -> void:
	# 1. Castigo CAMPER: congelación progresiva si el jugador se queda quieto (no hace falta en L4 por la avalancha)
	if active_punishment_id == "camper" and level_number != 4 and telemetry.idle_streak > 1.5:
		var frost_rate := 0.16 if level_number == 1 else 0.24
		camper_frost = minf(1.0, camper_frost + delta * frost_rate)
		if camper_frost >= 1.0:
			camper_frost = 0.0
			_show_note("❄ ¡El hielo de la montaña te alcanzó por permanecer quieto!", 3.2)
			player.take_hit(false)
	else:
		camper_frost = maxf(0.0, camper_frost - delta * 0.65)

	if frost_vignette:
		frost_vignette.color = Color(0.45, 0.85, 1.0, camper_frost * 0.34)

	# 2. Castigo SPEED_RUSH: estalactita predictiva telegrafiada delante de tu carrera (L1 y L3; L4 ya tiene avalancha)
	if active_punishment_id == "speed_rush" and level_number != 4:
		icicle_cooldown -= delta
		if icicle_cooldown <= 0.0 and telemetry.current_speed > 185.0 and is_instance_valid(player):
			icicle_cooldown = 5.2 if level_number == 1 else 4.0
			_spawn_predictive_icicle(player.global_position + Vector2(player.facing * 124.0, 0.0))
	else:
		icicle_cooldown = minf(icicle_cooldown, 2.2)

	# 3. Actualizar HUD del Director IA
	if director_label and director_bar_fill and director_panel:
		var bar_max_w := director_panel.size.x - 20.0
		var best_val := 0.0
		var best_id := "none"
		for k in telemetry.habit_scores.keys():
			var v := float(telemetry.habit_scores[k])
			if v > best_val:
				best_val = v
				best_id = String(k)

		if active_punishment_id != "none":
			var counter_names := {
				"dash_spam": "HIELO & ANTI-DASH",
				"jump_spam": "GRAVEDAD PESADA",
				"speed_rush": "PUENTES RÁPIDOS & HIELO",
				"camper": "FRÍO DEL QUIETO",
				"stomp_spam": "GRAVEDAD BAJA & ESPINAS",
			}
			director_label.text = "◈ IA STAGE: %s" % String(counter_names.get(active_punishment_id, active_punishment_label))
			director_label.add_theme_color_override("font_color", Color(1.0, 0.52, 0.45, 1.0))
			director_bar_fill.color = Color(1.0, 0.38, 0.42, 0.96)
			director_bar_fill.size.x = clampf(telemetry.active_severity, 0.0, 1.0) * bar_max_w
		else:
			var watch_lbl := String(TelemetryManagerScript.HABIT_LABELS.get(best_id, "ESTILO EQUILIBRADO"))
			director_label.text = "◈ IA OBSERVA: %s (%.0f%%)" % [watch_lbl, best_val * 100.0]
			director_label.add_theme_color_override("font_color", Color(0.72, 0.92, 1.0, 0.95))
			director_bar_fill.color = Color(0.42, 0.92, 1.0, 0.92)
			director_bar_fill.size.x = clampf(best_val / 0.50, 0.0, 1.0) * bar_max_w


func _spawn_predictive_icicle(target_ground_pos: Vector2) -> void:
	var icicle := Node2D.new()
	icicle.name = "PredictiveIcicle"
	icicle.global_position = Vector2(target_ground_pos.x, target_ground_pos.y - 148.0)
	icicle.z_index = 7
	add_child(icicle)
	active_icicles.append(icicle)

	# Línea de advertencia telegrafiada (termina exactamente en el suelo)
	var warn := Polygon2D.new()
	warn.polygon = PackedVector2Array([Vector2(-2, 0), Vector2(2, 0), Vector2(2, 148), Vector2(-2, 148)])
	warn.color = Color(1.0, 0.36, 0.44, 0.48)
	icicle.add_child(warn)

	# Estalactita cristalina
	var spike := Polygon2D.new()
	spike.polygon = PackedVector2Array([Vector2(-9, -20), Vector2(9, -20), Vector2(0, 12)])
	spike.color = Color(0.66, 0.94, 1.0, 0.96)
	icicle.add_child(spike)

	var tw := create_tween()
	tw.tween_property(warn, "color:a", 0.85, 0.35)
	tw.tween_property(warn, "color:a", 0.25, 0.38)
	tw.tween_callback(func() -> void:
		if is_instance_valid(warn):
			warn.visible = false
	)
	tw.tween_property(icicle, "global_position:y", target_ground_pos.y - 6.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(player) and not finished and not game_over and not paused:
			var dist: float = (player.global_position as Vector2).distance_to(Vector2(icicle.global_position.x, target_ground_pos.y))
			if dist < 24.0:
				player.take_hit(false)
		active_icicles.erase(icicle)
		if is_instance_valid(icicle):
			icicle.queue_free()
	)


func _on_lore_cairn_discovered(cairn: Node) -> void:
	if finished or game_over:
		return
	var vid: String = cairn.vestige_id if "vestige_id" in cairn else ""
	var cap: String = cairn.caption if "caption" in cairn else ""
	if vid != "":
		if GameProgressScript.add_vestige(vid):
			GameProgressScript.save_game()
	_play(preload("res://moe_editable/audio/coin.wav"))
	if cap != "":
		_show_note("✦ " + cap, 4.4)


func _on_item_entered(body: Node2D, item: Area2D) -> void:
	if body != player or finished or game_over or item.activated:
		return
	match item.kind:
		"rune":
			item.activate()
			runes += 1
			GameProgressScript.level_runes[level_number] = maxi(int(GameProgressScript.level_runes.get(level_number, 0)), runes)
			GameProgressScript.save_game()
			if "saved_runes" in player:
				player.saved_runes = GameProgressScript.total_runes()
			_play(preload("res://moe_editable/audio/power_up.wav"))
			_show_note("◆ Runa despertada (%d/%d)" % [runes, maxi(1, total_runes)], 2.8)
		"echo":
			item.activate()
			echoes += 1
			var vest_key := "l%d_echo_%s" % [level_number, item.name]
			if GameProgressScript.add_vestige(vest_key):
				GameProgressScript.save_game()
			if "saved_echoes" in player:
				player.saved_echoes = GameProgressScript.vestige_count()
			_play(preload("res://moe_editable/audio/coin.wav"))
			var whispers := [
				"✦ Vestigio en la nieve: «Las compuertas del valle tenían candado por dentro antes de la helada...»",
				"✦ Vestigio en la roca: «Dos pares de huellas subieron a la represa; solo uno regresó al estrado...»",
				"✦ Vestigio del paso: «Un clavijero de madera rota entre el hielo... lleva tallada la inicial 'A'.»",
				"✦ Vestigio de altura: «Los ancianos ya no subían al altar; decían que el agua caería por costumbre.»",
				"✦ Vestigio del puente: «Las sogas no cedieron solas: alguien aflojó los amarres del lado del valle.»",
				"✦ Vestigio de cumbre: «En las ventanas bajas, los niños aún dejan cuencos vacíos esperando la lluvia.»",
			]
			_show_note(whispers[(echoes - 1) % whispers.size()], 3.8)
		"checkpoint":
			item.activate()
			active_checkpoint = item
			player.spawn = item.global_position
			var healed := false
			if lives < starting_lives:
				lives = mini(starting_lives, lives + 1)
				healed = true
			if player.has_method("recharge_shield"):
				player.recharge_shield()
			_play(preload("res://moe_editable/audio/power_up.wav"))
			_show_note("Refugio activado · +1 vida restaurada (♥ %d/%d)" % [lives, starting_lives] if healed else "Refugio activado · La montaña guarda tu avance.", 3.0)
		"exit":
			if level_number == 1:
				_trigger_entrance_collapse()
			elif level_number == 3:
				if miniboss != null and miniboss.hp > 0:
					_show_note("◈ El Eco de la Duda bloquea el Altar · Véncelo para despertar el Santuario.", 3.6)
				elif runes >= total_runes:
					_trigger_summit_thaw_to_escape()
				else:
					var missing := maxi(1, total_runes - runes)
					_show_note("El Santuario permanece sellado · Faltan %d runa(s) en la cumbre." % missing, 3.6)
			elif level_number == 4:
				_finish_escape_to_epilogue()
			elif runes >= total_runes:
				_finish()
			else:
				var missing := maxi(1, total_runes - runes)
				_show_note("El Santuario permanece sellado · Faltan %d runa(s) en la cumbre." % missing, 3.6)


func _on_shield_broken() -> void:
	_play(preload("res://assets/audio/sounds/explosion.wav"))
	_show_note("🛡 El Amuleto de Abel absorbió el golpe.", 3.0)


func _trigger_entrance_collapse() -> void:
	if finished:
		return
	finished = true
	player.locked = true
	# Guardar tanto la finalización del Nivel 01 como las mañas aprendidas para el Nivel 03
	GameProgressScript.merge_habits(telemetry.export_habits())
	GameProgressScript.complete_level(1, elapsed, runes)

	for guardian in guardians:
		if is_instance_valid(guardian):
			guardian.set_physics_process(false)
	if is_instance_valid(shadow):
		shadow.deactivate_shadow()

	_play(preload("res://assets/audio/sounds/explosion.wav"))
	if player.has_method("shake_camera"):
		player.shake_camera(9.0, 1.5)
	_show_note("¡EL PUENTE ANTIGUO CEDE BAJO TUS PIES! · Nivel 02 desbloqueado", 4.2)

	for i in range(14):
		var shard := Polygon2D.new()
		shard.polygon = PackedVector2Array([Vector2(-4, -3), Vector2(5, -2), Vector2(3, 4), Vector2(-3, 5)])
		shard.color = Color(0.55, 0.72, 0.88, 0.95) if i % 2 == 0 else Color(0.24, 0.26, 0.36, 0.95)
		shard.global_position = player.global_position + Vector2(randf_range(-36.0, 36.0), randf_range(-8.0, 14.0))
		shard.z_index = 8
		add_child(shard)
		var stw := create_tween()
		stw.set_parallel(true)
		stw.tween_property(shard, "global_position", shard.global_position + Vector2(randf_range(-28.0, 28.0), randf_range(260.0, 420.0)), 1.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		stw.tween_property(shard, "rotation", randf_range(-5.0, 5.0), 1.25)

	var curtain := ColorRect.new()
	curtain.color = Color(0.02, 0.02, 0.05, 0.0)
	curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HUD.add_child(curtain)

	var fall_tw := create_tween()
	fall_tw.tween_interval(0.28)
	fall_tw.tween_callback(func() -> void:
		if is_instance_valid(ground):
			ground.collision_enabled = false
		_play(preload("res://moe_editable/audio/hurt.wav"))
	)
	fall_tw.tween_property(player, "global_position:y", player.global_position.y + 380.0, 1.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall_tw.parallel().tween_property(curtain, "color:a", 1.0, 1.05)
	fall_tw.tween_interval(0.2)
	fall_tw.tween_callback(func() -> void:
		if next_scene_path != "" and ResourceLoader.exists(next_scene_path):
			get_tree().change_scene_to_file(next_scene_path)
	)


# =============================================================================
# SISTEMA DE 3 VIDAS Y DISPARO 1/100 DEL MINIJUEGO FNAF AL PERDERLAS
# =============================================================================
func _on_hurt() -> void:
	if finished or game_over or in_fnaf_minigame:
		return
	deaths += 1
	lives = maxi(0, lives - 1)
	camper_frost = 0.0
	telemetry.record_death(elapsed)

	for guardian in guardians:
		if is_instance_valid(guardian):
			guardian.reset_guardian()
	for cp in crumble_platforms:
		if is_instance_valid(cp):
			cp.reset_platform()
	if is_instance_valid(shadow):
		shadow.reset_shadow()
	if is_instance_valid(miniboss):
		miniboss.reset_boss()
		in_boss_dialogue = false
		boss_warning_timer = 0.0
		if boss_panel:
			boss_panel.visible = false
		if boss_warning_panel:
			boss_warning_panel.visible = false
		if dialogue_panel:
			dialogue_panel.visible = false
	if is_instance_valid(avalanche):
		avalanche.reset_behind(player.spawn.x - 230.0)
	_play(preload("res://moe_editable/audio/hurt.wav"))

	if lives > 0:
		_show_note("De vuelta al refugio · Te quedan %d/%d vidas (♥)" % [lives, starting_lives], 2.8)
		return

	# ¡Perdió las 3 vidas! Chance de 1/100 (o forzado por Easter Egg / F4) de abrir la Pesadilla 8-bit
	var trigger_fnaf := fnaf_forced_next_gameover or (randf() < fnaf_minigame_chance)
	fnaf_forced_next_gameover = false

	if trigger_fnaf and FnafNightmareScene:
		_launch_fnaf_death_minigame()
	else:
		_enter_game_over()


func _launch_fnaf_death_minigame() -> void:
	in_fnaf_minigame = true
	_set_world_active(false)
	$HUD.visible = false
	if music:
		music.stream_paused = true

	var prev_scale := get_window().content_scale_size
	get_window().content_scale_size = Vector2i(640, 360)

	var fnaf_layer := CanvasLayer.new()
	fnaf_layer.name = "FnafNightmareOverlay"
	fnaf_layer.layer = 40
	add_child(fnaf_layer)

	var minigame := FnafNightmareScene.instantiate() as FnafNightmareMinigame
	minigame.is_standalone = false
	fnaf_layer.add_child(minigame)

	minigame.nightmare_finished.connect(func(survived: bool) -> void:
		if is_instance_valid(fnaf_layer):
			fnaf_layer.queue_free()
		get_window().content_scale_size = prev_scale
		$HUD.visible = true
		if music:
			music.stream_paused = false
		in_fnaf_minigame = false
		if not is_inside_tree():
			return
		if survived:
			lives = 1
			_set_world_active(true)
			player.invulnerable = 1.6
			_show_note("✦ Venciste la Pesadilla de los Murmullos · El eco de Abel te devolvió 1 vida (♥ 1/%d)" % starting_lives, 4.4)
		else:
			_enter_game_over()
	)


func _enter_game_over() -> void:
	game_over = true
	_set_world_active(false)
	win_panel.offset_left = 130.0
	win_panel.offset_top = 128.0
	win_panel.offset_right = 670.0
	win_panel.offset_bottom = 326.0
	win_label.offset_left = 20.0
	win_label.offset_top = 24.0
	win_label.offset_right = 520.0
	win_label.offset_bottom = 178.0
	win_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	win_label.add_theme_font_size_override("font_size", 14)
	win_panel.show()
	win_label.text = (
		"HAS PERDIDO TUS 3 VIDAS\n\n"
		+ "La tormenta apagó tu aliento en %s.\n"
		+ "Runas reunidas: %d/%d   ·   Ecos: %d\n\n"
		+ "[R] Reintentar Nivel   ·   [Q] Volver al Menú Principal"
	) % [level_title, runes, maxi(1, total_runes), echoes]


func _play(stream: AudioStream) -> void:
	if DisplayServer.get_name() != "headless":
		sound.stream = stream
		sound.play()


func _show_note(text: String, duration: float) -> void:
	notice.text = text
	note_time = duration


func _update_hud() -> void:
	var hearts := ""
	for i in range(starting_lives):
		hearts += "♥" if i < lives else "♡"
	var shield_tag := "  🛡" if ("shield_active" in player and player.shield_active) else ""
	if total_runes > 0:
		stats.text = "%s   ◆ %d/%d   ✦ %d%s" % [hearts, runes, total_runes, echoes, shield_tag]
		if has_node("HUD/TopPanel"):
			$HUD/TopPanel.offset_right = 264.0 if shield_tag != "" else 234.0
	else:
		stats.text = "%s   ✦ %d%s" % [hearts, echoes, shield_tag]
		if has_node("HUD/TopPanel"):
			$HUD/TopPanel.offset_right = 196.0 if shield_tag != "" else 166.0
	if env_pill and is_instance_valid(player):
		var tags: Array[String] = []
		if "gravity_scale" in player and absf(player.gravity_scale - 1.0) > 0.05:
			if player.gravity_scale > 1.0:
				tags.append("⬇ GRAVEDAD %.2fx" % player.gravity_scale)
			else:
				tags.append("⬆ GRAVEDAD %.2fx" % player.gravity_scale)
		if "slip_scale" in player and player.slip_scale < 0.8:
			tags.append("❄ HIELO")
		if "wind_push" in player and absf(player.wind_push) > 12.0:
			tags.append("〰 VIENTO →" if player.wind_push > 0.0 else "〰 ← VIENTO")
		if "lift_speed" in player and player.lift_speed > 0.0:
			tags.append("↑ CORRIENTE")
		env_pill.text = "  ·  ".join(tags)
	if debug_visible:
		$HUD/Debug.text = telemetry.get_debug_text() + "\n" + \
			"IA Guardianes: WANDER · SEEK/PURSUIT · STUNNED  |  FNaF 1/100 al perder 3 vidas ([F4] forzar)"


func _return_to_main_menu() -> void:
	paused = false
	get_tree().paused = false
	get_tree().change_scene_to_file("res://moe_editable/ui/main_menu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if not in_boss_dialogue:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_advance_boss_dialogue()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode if event.keycode != 0 else event.physical_keycode
		if k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_E:
			get_viewport().set_input_as_handled()
			_advance_boss_dialogue()
		elif k == KEY_TAB or k == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_finish_boss_dialogue()


func _unhandled_key_input(event: InputEvent) -> void:
	if has_node("CatcadeOverlay") or in_fnaf_minigame or in_boss_dialogue or boss_warning_timer > 0.0:
		return
	if event.is_action_pressed("moee_debug"):
		debug_visible = not debug_visible
		$HUD/Debug.visible = debug_visible
		for guardian in guardians:
			if is_instance_valid(guardian):
				guardian.debug_visible = debug_visible
	if event.is_action_pressed("moee_mute"):
		_toggle_music()
	if event.is_action_pressed("moee_restart"):
		if finished or game_over:
			_restart_level()
		elif not paused:
			player.take_hit(true)
	if event.is_action_pressed("moee_pause") and not finished and not game_over:
		_toggle_pause()
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode if event.keycode != 0 else event.physical_keycode
		if k == KEY_Q and (paused or finished or game_over):
			get_viewport().set_input_as_handled()
			_return_to_main_menu()
		elif k == KEY_F4 and not finished and not game_over:
			fnaf_forced_next_gameover = true
			_show_note("◈ Frecuencia sintonizada · El minijuego 8-bit saltará al perder tus 3 vidas.", 3.6)
		elif not finished and not game_over and not paused:
			var ch := ""
			if k >= KEY_0 and k <= KEY_9:
				ch = char(k)
			elif k >= KEY_A and k <= KEY_Z:
				ch = char(k)
			if ch != "":
				secret_code_buffer = (secret_code_buffer + ch).right(6)
				if secret_code_buffer.ends_with("1987") or secret_code_buffer.ends_with("ABEL"):
					secret_code_buffer = ""
					fnaf_forced_next_gameover = true
					_show_note("◈ ...alguien susurra en la estática... (minijuego garantizado al caer)", 3.8)


func _finish() -> void:
	finished = true
	player.locked = true
	GameProgressScript.merge_habits(telemetry.export_habits())
	GameProgressScript.complete_level(level_number, elapsed, runes)

	for guardian in guardians:
		if is_instance_valid(guardian):
			guardian.set_physics_process(false)
	if is_instance_valid(shadow):
		shadow.deactivate_shadow()

	var has_abel_proof: bool = GameProgressScript.shield_found or ("shield_unlocked" in player and player.shield_unlocked) or (GameProgressScript.vestige_count() >= 6)
	var expose_council: bool = ("decision_expose_council" in player and player.decision_expose_council)
	var rancor_cnt: int = player.rancor_traps_triggered if "rancor_traps_triggered" in player else 0

	var ending_id := 2
	var ending_header := ""
	var ending_story := ""
	if expose_council and has_abel_proof:
		ending_id = 1
		ending_header = "★ FINAL FELIZ (1/3): EL AMANECER DEL VALLE"
		ending_story = (
			"La última cuerda suena en el Santuario y la lluvia rompe el silencio de la cima. "
			+ "Abajo, los niños son los primeros en salir a la plaza y seguir el eco del amuleto hasta las cisternas selladas.\n"
			+ "Las llaves y registros hallados en el abismo dejan en silencio al viejo estrado: el nombre de Abel queda limpio frente a todo el valle."
		)
	elif not expose_council and rancor_cnt >= 2:
		ending_id = 3
		ending_header = "🌑 FINAL SOMBRÍO (3/3): EL SILENCIO DEL INVIERNO"
		ending_story = (
			"El hielo cede sobre la cumbre y el agua baja turbia hacia los tejados, pero decidiste guardar el canto solo para tu hogar.\n"
			+ "Las puertas que se cerraron a tu paso siguen cerradas. Te alejas con los tuyos bajo la tormenta mientras el valle "
			+ "bebe sin saber quién pagó el precio del deshielo."
		)
	else:
		ending_id = 2
		ending_header = "⚖ FINAL POLÍTICO (2/3): LA LLUVIA EN MANOS AJENAS"
		ending_story = (
			"El agua vuelve a correr por las acequias y el hogar de tus padres respira aliviado. Sin embargo, al volver con las manos vacías de pruebas, "
			+ "las voces del estrado proclaman en la plaza que el deshielo fue obra de sus decretos.\n"
			+ "Los niños escuchan la versión oficial sin que nadie la desmienta. [Aún quedan vestigios ocultos en el Sur del Abismo...]"
		)

	GameProgressScript.record_ending(ending_id)

	win_panel.offset_left = 54.0
	win_panel.offset_top = 62.0
	win_panel.offset_right = 746.0
	win_panel.offset_bottom = 396.0
	win_label.offset_left = 18.0
	win_label.offset_top = 14.0
	win_label.offset_right = 674.0
	win_label.offset_bottom = 320.0
	win_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	win_label.add_theme_font_size_override("font_size", 13)
	win_panel.show()
	win_label.text = "%s\n\n%s\n\nTiempo %02d:%02d  ·  Runas %d/%d  ·  Vestigios %d  ·  Estilo: %s\n[R] Volver a ascender   ·   [Q] Menú Principal" % [
		ending_header, ending_story, int(floorf(elapsed / 60.0)), int(elapsed) % 60, runes, maxi(1, total_runes), GameProgressScript.vestige_count(), telemetry.current_profile
	]
	_play(preload("res://moe_editable/audio/power_up.wav"))


# =============================================================================
# MINIBOSS DEL NIVEL 03 (EL ECO DE LA DUDA) Y ESCAPE DEL NIVEL 04 (AVALANCHA)
# =============================================================================
func _build_boss_hud() -> void:
	boss_panel = Panel.new()
	boss_panel.name = "BossPanel"
	boss_panel.visible = false
	boss_panel.offset_left = 200.0
	boss_panel.offset_top = 384.0
	boss_panel.offset_right = 600.0
	boss_panel.offset_bottom = 434.0
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.03, 0.10, 0.90)
	sb.border_color = Color(0.95, 0.34, 0.52, 0.88)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	boss_panel.add_theme_stylebox_override("panel", sb)
	$HUD.add_child(boss_panel)

	boss_label = Label.new()
	boss_label.offset_left = 12.0
	boss_label.offset_top = 5.0
	boss_label.offset_right = 388.0
	boss_label.offset_bottom = 24.0
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.add_theme_font_size_override("font_size", 11)
	boss_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.72, 1.0))
	boss_label.text = "◈ EL ECO DE LA DUDA (3/3) · Pisa o haz Dash cuando brille en dorado"
	boss_panel.add_child(boss_label)

	var bg := ColorRect.new()
	bg.position = Vector2(18.0, 29.0)
	bg.size = Vector2(364.0, 10.0)
	bg.color = Color(0.16, 0.08, 0.18, 0.95)
	boss_panel.add_child(bg)

	boss_hp_bar = ColorRect.new()
	boss_hp_bar.position = Vector2(18.0, 29.0)
	boss_hp_bar.size = Vector2(364.0, 10.0)
	boss_hp_bar.color = Color(0.96, 0.30, 0.48, 1.0)
	boss_panel.add_child(boss_hp_bar)

	# --- FRANJA DE ENTRADA "⚠ WARNING" ---
	boss_warning_panel = Panel.new()
	boss_warning_panel.name = "BossWarningBanner"
	boss_warning_panel.visible = false
	boss_warning_panel.offset_left = 0.0
	boss_warning_panel.offset_top = 156.0
	boss_warning_panel.offset_right = 800.0
	boss_warning_panel.offset_bottom = 256.0
	boss_warning_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wsb := StyleBoxFlat.new()
	wsb.bg_color = Color(0.24, 0.03, 0.09, 0.92)
	wsb.border_color = Color(1.0, 0.28, 0.42, 0.98)
	wsb.border_width_top = 3
	wsb.border_width_bottom = 3
	boss_warning_panel.add_theme_stylebox_override("panel", wsb)
	$HUD.add_child(boss_warning_panel)

	boss_warning_title = Label.new()
	boss_warning_title.offset_left = 20.0
	boss_warning_title.offset_top = 14.0
	boss_warning_title.offset_right = 780.0
	boss_warning_title.offset_bottom = 52.0
	boss_warning_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_warning_title.add_theme_font_size_override("font_size", 24)
	boss_warning_title.add_theme_color_override("font_color", Color(1.0, 0.38, 0.48, 1.0))
	boss_warning_title.text = "⚠   WARNING  ·  PRESENCIA EN EL ALTAR   ⚠"
	boss_warning_panel.add_child(boss_warning_title)

	var wsub := Label.new()
	wsub.offset_left = 20.0
	wsub.offset_top = 56.0
	wsub.offset_right = 780.0
	wsub.offset_bottom = 84.0
	wsub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wsub.add_theme_font_size_override("font_size", 13)
	wsub.add_theme_color_override("font_color", Color(0.95, 0.88, 0.96, 0.96))
	wsub.text = "EL ECO DE LA DUDA  —  LO QUE CALLASTE DURANTE EL ASCENSO"
	boss_warning_panel.add_child(wsub)

	# --- CAJA DE CHAT INTERACTIVO ENTRE EL PROTA Y EL MINIBOSS ---
	dialogue_panel = Panel.new()
	dialogue_panel.name = "BossDialoguePanel"
	dialogue_panel.visible = false
	dialogue_panel.offset_left = 48.0
	dialogue_panel.offset_top = 294.0
	dialogue_panel.offset_right = 752.0
	dialogue_panel.offset_bottom = 432.0
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0.04, 0.06, 0.12, 0.95)
	dsb.border_color = Color(0.66, 0.44, 0.95, 0.92)
	dsb.set_border_width_all(2)
	dsb.set_corner_radius_all(10)
	dialogue_panel.add_theme_stylebox_override("panel", dsb)
	$HUD.add_child(dialogue_panel)

	var portrait_frame := Panel.new()
	portrait_frame.position = Vector2(14, 18)
	portrait_frame.size = Vector2(84, 84)
	var pfb := StyleBoxFlat.new()
	pfb.bg_color = Color(0.08, 0.12, 0.20, 1.0)
	pfb.border_color = Color(0.45, 0.88, 1.0, 0.78)
	pfb.set_border_width_all(1)
	pfb.set_corner_radius_all(8)
	portrait_frame.add_theme_stylebox_override("panel", pfb)
	dialogue_panel.add_child(portrait_frame)

	dialogue_portrait_hero = TextureRect.new()
	dialogue_portrait_hero.position = Vector2(8, 8)
	dialogue_portrait_hero.size = Vector2(68, 68)
	dialogue_portrait_hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dialogue_portrait_hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var hero_tex_path := "res://moe_editable/art/nyanko_ranger_skin.png" if (GameProgressScript.skin_unlocked and GameProgressScript.skin_equipped) else "res://moe_editable/art/panda.png"
	if ResourceLoader.exists(hero_tex_path):
		var at := AtlasTexture.new()
		at.atlas = load(hero_tex_path)
		at.region = Rect2(0, 0, 64, 64) if hero_tex_path.contains("nyanko") else Rect2(0, 0, 32, 32)
		dialogue_portrait_hero.texture = at
	portrait_frame.add_child(dialogue_portrait_hero)

	dialogue_portrait_boss = ColorRect.new()
	dialogue_portrait_boss.position = Vector2(10, 10)
	dialogue_portrait_boss.size = Vector2(64, 64)
	dialogue_portrait_boss.color = Color(0.18, 0.08, 0.26, 1.0)
	dialogue_portrait_boss.visible = false
	portrait_frame.add_child(dialogue_portrait_boss)
	var b_eye1 := ColorRect.new()
	b_eye1.position = Vector2(16, 24)
	b_eye1.size = Vector2(10, 8)
	b_eye1.color = Color(1.0, 0.28, 0.44, 1.0)
	dialogue_portrait_boss.add_child(b_eye1)
	var b_eye2 := ColorRect.new()
	b_eye2.position = Vector2(38, 24)
	b_eye2.size = Vector2(10, 8)
	b_eye2.color = Color(1.0, 0.28, 0.44, 1.0)
	dialogue_portrait_boss.add_child(b_eye2)

	dialogue_speaker = Label.new()
	dialogue_speaker.position = Vector2(114, 12)
	dialogue_speaker.size = Vector2(570, 22)
	dialogue_speaker.add_theme_font_size_override("font_size", 13)
	dialogue_panel.add_child(dialogue_speaker)

	dialogue_text = Label.new()
	dialogue_text.position = Vector2(114, 38)
	dialogue_text.size = Vector2(572, 68)
	dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text.add_theme_font_size_override("font_size", 12)
	dialogue_text.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0, 0.98))
	dialogue_panel.add_child(dialogue_text)

	dialogue_hint = Label.new()
	dialogue_hint.position = Vector2(114, 112)
	dialogue_hint.size = Vector2(572, 18)
	dialogue_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dialogue_hint.add_theme_font_size_override("font_size", 10)
	dialogue_hint.add_theme_color_override("font_color", Color(0.62, 0.80, 0.94, 0.90))
	dialogue_hint.text = "[ESPACIO / ENTER / CLICK] Continuar   ·   [TAB] Saltar"
	dialogue_panel.add_child(dialogue_hint)


func _build_avalanche_hud() -> void:
	avalanche_label = Label.new()
	avalanche_label.name = "AvalancheHud"
	avalanche_label.offset_left = 300.0
	avalanche_label.offset_top = 15.0
	avalanche_label.offset_right = 665.0
	avalanche_label.offset_bottom = 39.0
	avalanche_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avalanche_label.add_theme_font_size_override("font_size", 13)
	avalanche_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.42, 1.0))
	avalanche_label.text = "⚠ AVALANCHA DETRÁS DE TI · ¡CORRE AL VALLE!"
	$HUD.add_child(avalanche_label)


func _on_boss_intro_requested(_boss_name: String) -> void:
	if in_boss_dialogue or boss_warning_timer > 0.0:
		return
	# Detener al prota y mostrar mini-entrada tipo WARNING antes del chat
	if is_instance_valid(player):
		player.locked = true
		player.velocity = Vector2.ZERO
	if is_instance_valid(shadow):
		shadow.set_physics_process(false)
	_play(preload("res://assets/audio/sounds/explosion.wav"))
	if player.has_method("shake_camera"):
		player.shake_camera(6.5, 0.9)
	if has_node("Backdrop/Background") and $Backdrop/Background.has_method("trigger_lightning"):
		$Backdrop/Background.trigger_lightning(0.38)

	if miniboss and miniboss.intro_seen_once:
		# En reintentos: warning cortito y vuelve al duelo sin repetir toda la charla
		boss_warning_timer = 0.55
	else:
		boss_warning_timer = 1.35
	if boss_warning_panel:
		boss_warning_panel.visible = true


func _begin_boss_intro_chat() -> void:
	if miniboss and miniboss.intro_seen_once:
		if is_instance_valid(player):
			player.locked = false
		miniboss.start_combat_after_intro()
		return

	var has_proof: bool = GameProgressScript.shield_found or ("shield_unlocked" in player and player.shield_unlocked) or (GameProgressScript.vestige_count() >= 6)
	var expose_council: bool = ("decision_expose_council" in player and player.decision_expose_council)

	var hero_answer := ""
	if has_proof and expose_council:
		hero_answer = "No subí por sus aplausos. Subí por mi familia, por Abel... y por los niños que aún dejan flores esperando la música. ¡Con el Amuleto y los registros del Abismo, la verdad bajará junto con la lluvia!"
	elif expose_council:
		hero_answer = "Sé que el estrado intentará mentir otra vez... pero si callo ahora, el invierno nos destruirá a todos. Aunque nadie me dé las gracias, los niños del valle merecen volver a escuchar el agua."
	else:
		hero_answer = "Quizás tienes razón sobre el estrado y las puertas cerradas... pero mamá y papá siguen esperando en casa. Despertaré el deshielo por ellos, sin importarme lo que grite el pueblo."

	dialogue_post_victory = false
	dialogue_lines = [
		{"who": "boss", "name": "EL ECO DE LA DUDA", "text": "Detente antes de tocar el Altar. Estás agotado y aún así sigues subiendo... ¿de verdad no te detuviste a pensar por quién arriesgas la vida?"},
		{"who": "boss", "name": "EL ECO DE LA DUDA", "text": "Ese pueblo allá abajo cerró sus puertas, marcó tu casa con cal y creyó cada mentira del estrado cuando tu hermano Abel desapareció aquí arriba. ¿Merecen que les devuelvas la lluvia?"},
		{"who": "hero", "name": "PANDA (TÚ)", "text": "...Escuché sus murmullos en el Abismo y vi dónde quedó el amuleto de Abel. No voy a mentirte: más de una vez pensé en dar la vuelta y dejarlos solos."},
		{"who": "boss", "name": "EL ECO DE LA DUDA", "text": "¡Entonces hazlo! Aunque despiertes el Santuario, mañana los viejos políticos se subirán a la plaza a celebrar el milagro como suyo... y nadie recordará lo que le hicieron a tu hermano."},
		{"who": "hero", "name": "PANDA (TÚ)", "text": hero_answer},
		{"who": "boss", "name": "EL ECO DE LA DUDA", "text": "Palabras firmes para alguien que carga tanto rencor... Veamos si tu convicción resiste cuando tus propias dudas caigan sobre ti. ¡DEMUÉSTRALO!"},
	]
	_open_dialogue_box()


func _open_dialogue_box() -> void:
	in_boss_dialogue = true
	dialogue_idx = 0
	if is_instance_valid(player):
		player.locked = true
		player.velocity = Vector2.ZERO
	if dialogue_panel:
		dialogue_panel.visible = true
	_render_current_dialogue_line()


func _render_current_dialogue_line() -> void:
	if dialogue_idx < 0 or dialogue_idx >= dialogue_lines.size():
		_finish_boss_dialogue()
		return
	var entry := dialogue_lines[dialogue_idx]
	var is_boss: bool = (String(entry["who"]) == "boss")
	if dialogue_speaker:
		dialogue_speaker.text = "%s   (%d/%d)" % [String(entry["name"]), dialogue_idx + 1, dialogue_lines.size()]
		dialogue_speaker.add_theme_color_override("font_color", Color(1.0, 0.42, 0.56, 1.0) if is_boss else Color(0.45, 0.95, 1.0, 1.0))
	if dialogue_text:
		dialogue_text.text = String(entry["text"])
	if dialogue_portrait_hero:
		dialogue_portrait_hero.visible = not is_boss
	if dialogue_portrait_boss:
		dialogue_portrait_boss.visible = is_boss
	_play(preload("res://assets/audio/sounds/tap.wav"))


func _advance_boss_dialogue() -> void:
	dialogue_idx += 1
	if dialogue_idx >= dialogue_lines.size():
		_finish_boss_dialogue()
	else:
		_render_current_dialogue_line()


func _finish_boss_dialogue() -> void:
	in_boss_dialogue = false
	if dialogue_panel:
		dialogue_panel.visible = false
	if is_instance_valid(player):
		player.locked = false
	if not dialogue_post_victory:
		if is_instance_valid(miniboss):
			miniboss.start_combat_after_intro()
	else:
		_show_note("★ El Altar está libre · Toca el Santuario para desatar el deshielo.", 4.6)


func _on_boss_awakened(boss_name: String, taunt: String) -> void:
	if boss_panel:
		boss_panel.visible = true
	if boss_label:
		boss_label.text = "◈ %s (%d/%d) · Espera su brillo dorado y golpéalo" % [boss_name, miniboss.hp, miniboss.max_hp]
	_play(preload("res://assets/audio/sounds/explosion.wav"))
	if player.has_method("shake_camera"):
		player.shake_camera(5.5, 0.35)
	_show_note(taunt, 5.2)


func _on_boss_taunted(taunt: String, hp_now: int, hp_max: int) -> void:
	if boss_label:
		boss_label.text = "◈ EL ECO DE LA DUDA (%d/%d)" % [hp_now, hp_max]
	if boss_hp_bar:
		boss_hp_bar.size.x = 364.0 * (float(hp_now) / float(maxi(1, hp_max)))
	if taunt != "":
		_show_note(taunt, 5.0)


func _on_boss_damaged(hp_now: int, hp_max: int) -> void:
	if boss_hp_bar:
		boss_hp_bar.size.x = 364.0 * (float(hp_now) / float(maxi(1, hp_max)))
	_play(preload("res://assets/audio/sounds/explosion.wav"))


func _on_boss_defeated() -> void:
	if boss_panel:
		boss_panel.visible = false
	_play(preload("res://moe_editable/audio/power_up.wav"))
	if player.has_method("shake_camera"):
		player.shake_camera(6.5, 0.45)
	dialogue_post_victory = true
	dialogue_lines = [
		{"who": "boss", "name": "EL ECO DE LA DUDA", "text": "...Así que incluso frente a tu propio rencor eliges tocar la última cuerda. El Altar es tuyo... pero escucha el crujido bajo la nieve: en cuanto rompas el hielo, la montaña entera se desplomará tras de ti."},
		{"who": "hero", "name": "PANDA (TÚ)", "text": "Que caiga la nieve. Correré hasta el valle... ¡por Abel y por todos los que esperan la lluvia!"},
	]
	_open_dialogue_box()


func _update_escape_hazards(delta: float) -> void:
	if not is_instance_valid(avalanche) or not is_instance_valid(player):
		return
	var dist_px: float = avalanche.distance_to_player()
	if avalanche_label:
		if not avalanche.active:
			avalanche_label.text = "✦ ¡A SALVO EN LA LADERA DEL VALLE! Cruza al amanecer →"
			avalanche_label.add_theme_color_override("font_color", Color(0.55, 0.98, 0.72, 1.0))
		else:
			var meters := int(roundf(dist_px / 16.0))
			avalanche_label.text = "⚠ AVALANCHA A %d m · ¡NO TE DETENGAS!" % meters
			avalanche_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.36, 1.0) if meters < 12 else Color(1.0, 0.84, 0.42, 1.0))

	if avalanche.active:
		escape_icicle_timer -= delta
		if escape_icicle_timer <= 0.0 and player.global_position.x < avalanche.stop_x - 160.0:
			escape_icicle_timer = 2.35 if player.global_position.x > 4600.0 else 2.75
			if has_node("Backdrop/Background") and $Backdrop/Background.has_method("trigger_lightning"):
				$Backdrop/Background.trigger_lightning(0.28)
			_spawn_predictive_icicle(player.global_position + Vector2(165.0, 0.0))
			# En los últimos tramos del escape cae una segunda estalactita escalonada
			if player.global_position.x > 4600.0:
				_spawn_predictive_icicle(player.global_position + Vector2(265.0, 0.0))


func _compute_ending_id() -> int:
	var has_abel_proof: bool = GameProgressScript.shield_found or ("shield_unlocked" in player and player.shield_unlocked) or (GameProgressScript.vestige_count() >= 6)
	var expose_council: bool = ("decision_expose_council" in player and player.decision_expose_council)
	var rancor_cnt: int = player.rancor_traps_triggered if "rancor_traps_triggered" in player else 0
	if expose_council and has_abel_proof:
		return 1
	elif not expose_council and rancor_cnt >= 2:
		return 3
	return 2


func _trigger_summit_thaw_to_escape() -> void:
	if finished:
		return
	finished = true
	player.locked = true
	GameProgressScript.merge_habits(telemetry.export_habits())
	GameProgressScript.complete_level(3, elapsed, runes)
	GameProgressScript.record_ending(_compute_ending_id())

	_set_world_active(false)
	_play(preload("res://assets/audio/sounds/explosion.wav"))
	if player.has_method("shake_camera"):
		player.shake_camera(9.5, 1.5)
	if has_node("Backdrop/Background") and $Backdrop/Background.has_method("trigger_lightning"):
		$Backdrop/Background.trigger_lightning(0.65)
	_show_note("★ ¡EL SANTUARIO DESPIERTA! ¡LA CUMBRE SE DESHIELA — ESCAPA DE LA MONTAÑA!", 4.2)

	var curtain := ColorRect.new()
	curtain.color = Color(0.92, 0.96, 1.0, 0.0)
	curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HUD.add_child(curtain)

	var tw := create_tween()
	tw.tween_interval(0.55)
	tw.tween_property(curtain, "color:a", 1.0, 0.95)
	tw.tween_callback(func() -> void:
		if next_scene_path != "" and ResourceLoader.exists(next_scene_path):
			get_tree().change_scene_to_file(next_scene_path)
	)


func _finish_escape_to_epilogue() -> void:
	if finished:
		return
	finished = true
	player.locked = true
	var ending_id := _compute_ending_id()
	GameProgressScript.complete_level(4, elapsed, runes)
	GameProgressScript.record_ending(ending_id)

	_set_world_active(false)
	_play(preload("res://moe_editable/audio/power_up.wav"))
	_show_note("✦ ¡ESCAPASTE DE LA MONTAÑA! Descendiendo al valle...", 3.0)

	var curtain := ColorRect.new()
	curtain.color = Color(1.0, 0.94, 0.78, 0.0) if ending_id == 1 else Color(0.03, 0.04, 0.09, 0.0)
	curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HUD.add_child(curtain)

	var tw := create_tween()
	tw.tween_property(curtain, "color:a", 1.0, 1.05)
	tw.tween_callback(func() -> void:
		if next_scene_path != "" and ResourceLoader.exists(next_scene_path):
			get_tree().change_scene_to_file(next_scene_path)
	)
