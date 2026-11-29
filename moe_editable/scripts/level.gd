extends Node2D
## Controlador principal de los niveles de plataforma (Nivel 01: Paso y Nivel 03: Cumbre).
## La escena posee el terreno y los prefabs; este script coordina telemetría,
## Sombra del Eco, zonas ambientales, narrativa, pausa y guardado en GameProgress.

const TelemetryManagerScript = preload("res://moe_editable/scripts/telemetry.gd")
const GameProgressScript = preload("res://moe_editable/scripts/game_progress.gd")
const EchoShadowScene = preload("res://moe_editable/prefabs/shadow.tscn")

@export var level_number := 1
@export var level_title := "01 / EL PASO DE LOS GUARDIANES"
@export var level_subtitle := "Atraviesa la cordillera hasta el Puente Antiguo"
@export var next_scene_path := "res://moe_editable/shadow_abyss_level.tscn"
@export var fall_limit := 680.0
@export var shadow_trigger_x := 2960.0
@export var shadow_deactivate_x := 6120.0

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

var guardians: Array[Node] = []
var items: Array[Node] = []
var crumble_platforms: Array[Node] = []
var moving_platforms: Array[Node] = []
var lore_cairns: Array[Node] = []

var total_runes := 0
var total_echoes := 0
var runes := 0
var echoes := 0
var deaths := 0
var elapsed := 0.0
var note_time := 0.0
var finished := false
var paused := false
var debug_visible := false
var muted := false
var active_checkpoint: Node2D

var pause_overlay: Control = null
var pause_btn_music: Button = null
var intro_banner: Panel = null
var env_pill: Label = null


func _ready() -> void:
	GameProgressScript.load_game()
	muted = GameProgressScript.music_muted
	_apply_saved_audio()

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

	# Ajustar límites de cámara al tamaño real del terreno para evitar recortes
	_fit_camera_limits()

	# Detectar guardianes en la escena
	for node in find_children("*", "CharacterBody2D", true, false):
		if node.has_method("reset_guardian"):
			guardians.append(node)
			node.target = player

	# Detectar plataformas frágiles y móviles
	for node in find_children("*", "StaticBody2D", true, false):
		if node.has_method("reset_platform"):
			crumble_platforms.append(node)
	for node in find_children("*", "AnimatableBody2D", true, false):
		if node.has_method("reset_platform"):
			moving_platforms.append(node)

	# Detectar items (runas, ecos, checkpoints, salida) e hitos narrativos
	for node in find_children("*", "Area2D", true, false):
		if node.has_method("activate"):
			items.append(node)
			if node.kind == "rune":
				total_runes += 1
			elif node.kind == "echo":
				total_echoes += 1
			if not node.body_entered.is_connected(_on_item_entered):
				node.body_entered.connect(_on_item_entered.bind(node))
		elif node.has_signal("lore_discovered"):
			lore_cairns.append(node)
			if not node.lore_discovered.is_connected(_on_lore_cairn_discovered):
				node.lore_discovered.connect(_on_lore_cairn_discovered)

	# Conexiones con el jugador
	player.hurt.connect(_on_hurt)
	player.jumped.connect(_on_jump)
	player.dashed.connect(_on_dash)
	player.stomped.connect(_on_stomp)
	if player.has_signal("shield_broken"):
		player.shield_broken.connect(_on_shield_broken)

	# Conexión con telemetría adaptativa
	telemetry.adaptation_triggered.connect(_on_adaptation_triggered)

	# Instanciar Sombra del Eco [ENM-02]
	_setup_shadow()

	# Compatibilidad si alguien lanza el antiguo snow_level.tscn con start_checkpoint_index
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
	_show_intro_banner()

	notice.text = ""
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
	env_pill.offset_top = 46.0
	env_pill.offset_right = 340.0
	env_pill.offset_bottom = 66.0
	env_pill.add_theme_font_size_override("font_size", 11)
	env_pill.add_theme_color_override("font_color", Color(0.62, 0.94, 1.0, 0.95))
	env_pill.text = ""
	$HUD.add_child(env_pill)


func _show_intro_banner() -> void:
	if GameProgressScript.intro_seen.get(level_number, false):
		return
	GameProgressScript.intro_seen[level_number] = true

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


func _toggle_pause() -> void:
	if finished or has_node("CatcadeOverlay"):
		return
	paused = not paused
	player.locked = paused
	for guardian in guardians:
		if is_instance_valid(guardian):
			guardian.set_physics_process(not paused)
	if is_instance_valid(shadow):
		shadow.set_physics_process(not paused)
	for mp in moving_platforms:
		if is_instance_valid(mp):
			mp.set_physics_process(not paused)
	for cp in crumble_platforms:
		if is_instance_valid(cp):
			cp.set_physics_process(not paused)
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
	if not paused and not finished:
		elapsed += delta
		note_time = maxf(0.0, note_time - delta)
		if note_time <= 0.0:
			notice.text = ""
		telemetry.update(delta, elapsed, player)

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
	if is_instance_valid(player):
		player.target_gravity_scale = target_gravity_scale
	if has_node("Backdrop/Background"):
		var bg = $Backdrop/Background
		if state_name == "VIENTO GÉLIDO":
			bg.wind_factor = 2.4
		elif state_name == "ALIENTO SERENO":
			bg.wind_factor = 0.5
		else:
			bg.wind_factor = 1.0


func _on_lore_cairn_discovered(cairn: Node) -> void:
	if finished:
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
	if body != player or finished or item.activated:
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
			if player.has_method("recharge_shield"):
				player.recharge_shield()
			_play(preload("res://moe_editable/audio/power_up.wav"))
			_show_note("Refugio activado · La montaña guarda tu avance.", 3.0)
		"exit":
			if level_number == 1:
				_trigger_entrance_collapse()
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


func _on_hurt() -> void:
	deaths += 1
	telemetry.record_death(elapsed)
	for guardian in guardians:
		if is_instance_valid(guardian):
			guardian.reset_guardian()
	for cp in crumble_platforms:
		if is_instance_valid(cp):
			cp.reset_platform()
	if is_instance_valid(shadow):
		shadow.reset_shadow()
	_play(preload("res://moe_editable/audio/hurt.wav"))
	_show_note("De vuelta al refugio · Los ecos perduran.", 2.6)


func _play(stream: AudioStream) -> void:
	if DisplayServer.get_name() != "headless":
		sound.stream = stream
		sound.play()


func _show_note(text: String, duration: float) -> void:
	notice.text = text
	note_time = duration


func _update_hud() -> void:
	var shield_tag := "   🛡" if ("shield_active" in player and player.shield_active) else ""
	stats.text = "◆ Runas %d/%d   ✦ Ecos %d%s" % [runes, maxi(1, total_runes), echoes, shield_tag]
	if has_node("HUD/TopPanel"):
		$HUD/TopPanel.offset_right = 258.0 if shield_tag != "" else 224.0
	if env_pill and is_instance_valid(player):
		var tags: Array[String] = []
		if "slip_scale" in player and player.slip_scale < 0.8:
			tags.append("❄ HIELO")
		if "wind_push" in player and absf(player.wind_push) > 12.0:
			tags.append("〰 VIENTO →" if player.wind_push > 0.0 else "〰 ← VIENTO")
		if "lift_speed" in player and player.lift_speed > 0.0:
			tags.append("↑ CORRIENTE")
		env_pill.text = "  ·  ".join(tags)
	if debug_visible:
		$HUD/Debug.text = telemetry.get_debug_text() + "\n" + \
			"IA Guardianes: WANDER (explora) · SEEK (persigue) · STUNNED (aturdido)"


func _return_to_main_menu() -> void:
	paused = false
	get_tree().paused = false
	get_tree().change_scene_to_file("res://moe_editable/ui/main_menu.tscn")


func _unhandled_key_input(event: InputEvent) -> void:
	if has_node("CatcadeOverlay"):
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
		if finished:
			_restart_level()
		elif not paused:
			player.take_hit(true)
	if event.is_action_pressed("moee_pause") and not finished:
		_toggle_pause()
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode if event.keycode != 0 else event.physical_keycode
		if k == KEY_Q and (paused or finished):
			get_viewport().set_input_as_handled()
			_return_to_main_menu()


func _finish() -> void:
	finished = true
	player.locked = true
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
		ending_header = "★ FINAL VERDADERO (1/3): EL DESHIELO Y LAS COMPUERTAS ABIERTAS"
		ending_story = (
			"La última cuerda suena en el Santuario y la lluvia rompe el silencio de la cima. "
			+ "Abajo, los niños son los primeros en salir a la plaza y seguir el eco del amuleto hasta las cisternas selladas.\n"
			+ "Las llaves y registros hallados en el abismo dejan en silencio al antiguo estrado: sus engaños caen frente a todo el valle. "
			+ "Desde la ladera, Abel contempla por fin a un pueblo agradecido que aprende de sus niños a no olvidar jamás a la montaña."
		)
	elif not expose_council and rancor_cnt >= 2:
		ending_id = 3
		ending_header = "🌑 FINAL SOMBRÍO (3/3): EL SILENCIO DE LA ESCARCHA"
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
	win_label.text = "%s\n\n%s\n\nTiempo %02d:%02d  ·  Runas %d/%d  ·  Vestigios %d  ·  Reintentos %d  ·  Estilo: %s\n[R] Volver a ascender   ·   [Q] Menú Principal" % [
		ending_header, ending_story, int(elapsed) / 60, int(elapsed) % 60, runes, maxi(1, total_runes), GameProgressScript.vestige_count(), deaths, telemetry.current_profile
	]
	_play(preload("res://moe_editable/audio/power_up.wav"))
