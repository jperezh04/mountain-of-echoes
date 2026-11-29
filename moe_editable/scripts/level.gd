extends Node2D
## The scene owns the layout. This script connects nodes, manages telemetry,
## controls the mountain's adaptive rules, and coordinates the Echo Shadow.

const TelemetryManagerScript = preload("res://moe_editable/scripts/telemetry.gd")
const EchoShadowScene = preload("res://moe_editable/prefabs/shadow.tscn")

@export var level_title := "01 / EL PASO DE LOS GUARDIANES"
@export var fall_limit := 680.0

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

func _ready() -> void:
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
	if btn_main_menu and not btn_main_menu.pressed.is_connected(_return_to_main_menu):
		btn_main_menu.pressed.connect(_return_to_main_menu)
	
	_register_input()
	player.fall_limit = fall_limit
	
	# Detectar guardianes en la escena
	for node in find_children("*", "CharacterBody2D", true, false):
		if node.has_method("reset_guardian"):
			guardians.append(node)
			node.target = player
			
	# Detectar items (runas, ecos, checkpoints, salida)
	for node in find_children("*", "Area2D", true, false):
		if node.has_method("activate"):
			items.append(node)
			if node.kind == "rune":
				total_runes += 1
			elif node.kind == "echo":
				total_echoes += 1
			node.body_entered.connect(_on_item_entered.bind(node))
			
	# Conexiones con el jugador
	player.hurt.connect(_on_hurt)
	player.jumped.connect(_on_jump)
	player.dashed.connect(_on_dash)
	player.stomped.connect(_on_stomp)
	if player.has_signal("shield_broken"):
		player.shield_broken.connect(_on_shield_broken)
	
	# Conexión con el sistema de telemetría y adaptación
	telemetry.adaptation_triggered.connect(_on_adaptation_triggered)
	
	# Instanciar la Sombra Echo [ENM-02]
	_setup_shadow()
	
	# Posicionar según zona elegida en Selección de Niveles
	if "start_checkpoint_index" in player:
		if player.start_checkpoint_index == 1:
			player.global_position = Vector2(1410, 320)
			player.spawn = Vector2(1410, 320)
			level_title = "02 / VALLE DE LA SOMBRA DEL ECO"
		elif player.start_checkpoint_index == 2:
			player.global_position = Vector2(2620, 304)
			player.spawn = Vector2(2620, 304)
			level_title = "03 / EL SANTUARIO DE LA CUMBRE"
		else:
			level_title = "01 / EL PASO DE LOS GUARDIANES"
		if player.camera:
			player.camera.reset_smoothing()
	
	notice.text = ""
	win_panel.hide()
	
	if DisplayServer.get_name() != "headless":
		music.play()
		
	_update_hud()

func _setup_shadow() -> void:
	if EchoShadowScene:
		shadow = EchoShadowScene.instantiate()
		shadow.trigger_x = 1750.0  # Despierta en la zona del segundo tramo
		shadow.deactivate_x = 3850.0 # Se retira ante la entrada al santuario
		shadow.delay = 2.2
		shadow.set_target(player)
		add_child(shadow)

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
		note_time = maxf(0, note_time - delta)
		if note_time <= 0:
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

func _on_item_entered(body: Node2D, item: Area2D) -> void:
	if body != player or finished or item.activated:
		return
	match item.kind:
		"rune":
			item.activate()
			runes += 1
			if "saved_runes" in player:
				player.saved_runes = maxi(player.saved_runes, runes)
			_play(preload("res://moe_editable/audio/power_up.wav"))
			_show_note("Runa recuperada · x%d" % runes, 2.5)
		"echo":
			item.activate()
			echoes += 1
			if "saved_echoes" in player:
				player.saved_echoes = maxi(player.saved_echoes, echoes)
			_play(preload("res://moe_editable/audio/coin.wav"))
		"checkpoint":
			item.activate()
			active_checkpoint = item
			player.spawn = item.global_position
			if player.has_method("recharge_shield"):
				player.recharge_shield()
			_play(preload("res://moe_editable/audio/power_up.wav"))
			_show_note("Refugio activado. La montaña guarda tu avance.", 3)
		"exit":
			if "start_checkpoint_index" in player and player.start_checkpoint_index == 0:
				_trigger_entrance_collapse()
			elif runes == total_runes or ("start_checkpoint_index" in player and player.start_checkpoint_index == 2 and runes >= 1):
				_finish()
			else:
				_show_note("Aún faltan runas por despertar en la montaña.", 3.5)

func _on_shield_broken() -> void:
	_play(preload("res://assets/audio/sounds/explosion.wav"))
	_show_note("🛡 El Amuleto de tu hermano absorbió el golpe.", 3.0)

func _trigger_entrance_collapse() -> void:
	if finished:
		return
	finished = true
	player.locked = true
	if "saved_runes" in player:
		player.saved_runes = maxi(player.saved_runes, runes)
		player.saved_echoes = maxi(player.saved_echoes, echoes)
	for guardian in guardians:
		guardian.set_physics_process(false)
	if is_instance_valid(shadow):
		shadow.deactivate_shadow()

	_play(preload("res://assets/audio/sounds/explosion.wav"))
	if player.has_method("shake_camera"):
		player.shake_camera(9.0, 1.5)
	_show_note("¡EL PUENTE DE LA ENTRADA CEDE BAJO TUS PIES!", 4.0)

	# Fragmentos de roca y hielo que caen junto al jugador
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
		if ResourceLoader.exists("res://moe_editable/shadow_abyss_level.tscn"):
			get_tree().change_scene_to_file("res://moe_editable/shadow_abyss_level.tscn")
	)

func _on_hurt() -> void:
	deaths += 1
	telemetry.record_death(elapsed)
	for guardian in guardians:
		guardian.reset_guardian()
	if is_instance_valid(shadow):
		shadow.reset_shadow()
	_play(preload("res://moe_editable/audio/hurt.wav"))
	_show_note("De vuelta al refugio · Los ecos perduran.", 3)

func _play(stream: AudioStream) -> void:
	if DisplayServer.get_name() != "headless":
		sound.stream = stream
		sound.play()

func _show_note(text: String, duration: float) -> void:
	notice.text = text
	note_time = duration

func _update_hud() -> void:
	var shield_tag := "   🛡" if ("shield_active" in player and player.shield_active) else ""
	stats.text = "◆ Runas x%d   ✦ Ecos x%d%s" % [runes, echoes, shield_tag]
	if has_node("HUD/TopPanel"):
		$HUD/TopPanel.offset_right = 236.0 if shield_tag != "" else 204.0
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
			guardian.debug_visible = debug_visible
	if event.is_action_pressed("moee_mute"):
		muted = not muted
		music.volume_db = -80 if muted else -23
	if event.is_action_pressed("moee_restart"):
		if finished:
			get_tree().reload_current_scene()
		elif not paused:
			player.take_hit(true)
	if event.is_action_pressed("moee_pause") and not finished:
		paused = not paused
		player.locked = paused
		for guardian in guardians:
			guardian.set_physics_process(not paused)
		if is_instance_valid(shadow):
			shadow.set_physics_process(not paused)
		_show_note("PAUSA · [ESC] Continuar · [Q] Menú Principal" if paused else "", 999 if paused else 0.1)
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode if event.keycode != 0 else event.physical_keycode
		if k == KEY_Q and (paused or finished):
			get_viewport().set_input_as_handled()
			_return_to_main_menu()

func _finish() -> void:
	finished = true
	player.locked = true
	if "saved_runes" in player:
		player.saved_runes = maxi(player.saved_runes, runes)
		player.saved_echoes = maxi(player.saved_echoes, echoes)
	for guardian in guardians:
		guardian.set_physics_process(false)
	if is_instance_valid(shadow):
		shadow.deactivate_shadow()

	var has_abel_proof: bool = ("shield_unlocked" in player and player.shield_unlocked) or (echoes >= 5)
	var expose_council: bool = ("decision_expose_council" in player and player.decision_expose_council)
	var rancor_cnt: int = player.rancor_traps_triggered if "rancor_traps_triggered" in player else 0

	var ending_header := ""
	var ending_story := ""
	if expose_council and has_abel_proof:
		ending_header = "★ FINAL VERDADERO (1/3): LA CAÍDA DEL CONSEJO Y EL RENACER DEL PACTO"
		ending_story = (
			"Al sonar el Arpa en el Santuario, las nubes congeladas se abren y la lluvia vuelve al valle. "
			+ "Junto a Abel muestras el Amuleto y los Ecos grabados: partiendo desde los niños —los primeros en escuchar sin prejuicios—, "
			+ "todo el pueblo descubre que los políticos acapararon el agua, provocaron la tragedia del mejor amigo de Abel y mintieron sobre su huida.\n"
			+ "Los antiguos políticos quedan en evidencia, son destituidos con su final merecido, y Abel ve por fin a un pueblo feliz, agradecido y libre."
		)
	elif not expose_council and rancor_cnt >= 2:
		ending_header = "🌑 FINAL SOMBRÍO (3/3): EL ECO HELADO DEL RENCOR"
		ending_story = (
			"Desatas una tormenta sobre la cumbre para devolver el agua por tus padres, pero el rencor por las calumnias contra Abel pesó más.\n"
			+ "Guardas silencio y te marchas con tu familia lejos del valle. Sin nadie que muestre la verdad, los políticos corruptos "
			+ "se adueñan del relato y el pueblo queda atrapado bajo su propia ceguera."
		)
	else:
		ending_header = "⚖ FINAL POLÍTICO (2/3): LA LLUVIA DISFRAZADA POR LOS DÉSPOTAS"
		ending_story = (
			"La lluvia regresa al valle y salvas el hogar de tus padres, pero sin exponer el Amuleto de Abel ante el pueblo, "
			+ "los políticos corruptos del Consejo disfrazan el milagro diciendo que todo fue parte de su plan.\n"
			+ "Los mismos déspotas conservan el poder sobre los niños. [Pista: Recupera el Amuleto de Abel en el Sur del Nivel 02 y elige [1] para destituirlos]."
		)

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
	win_label.text = "%s\n\n%s\n\nTiempo %02d:%02d  ·  Runas x%d  ·  Ecos x%d  ·  Reintentos %d  ·  Estilo: %s\n[R] Volver a ascender   ·   [Q] Menú Principal" % [
		ending_header, ending_story, int(elapsed) / 60, int(elapsed) % 60, runes, echoes, deaths, telemetry.current_profile
	]
	_play(preload("res://moe_editable/audio/power_up.wav"))
