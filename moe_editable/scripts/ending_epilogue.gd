class_name EndingEpilogue
extends Node2D
## Escena Final Cinemática Pixel-Art (640x360) tras escapar de la montaña (Nivel 04).
## - Final 1 (Feliz / Verdadero): Amanecer cálido pixel-art sobre colinas verdes,
##   casitas con humo en las chimeneas, valla de madera con gallo al alba y niños celebrando.
## - Final 2 (Malo / Político): Pueblo de noche; el agua volvió, pero en la plaza iluminada
##   la multitud celebra y aplaude a los viejos políticos en el estrado mientras el Panda mira solo.
## - Final 3 (Sombrío): Noche fría de escarcha; solo brilla el hogar del Panda bajo la lluvia.

const GAME_PROGRESS := preload("res://moe_editable/scripts/game_progress.gd")

const FONT_SERIF_PATH := "res://moe_editable/ui/fonts/Cinzel.ttf"
const FONT_SANS_PATH := "res://moe_editable/ui/fonts/SpaceGrotesk.ttf"
const TEX_PANDA := "res://moe_editable/art/panda.png"
const TEX_NYANKO := "res://moe_editable/art/nyanko_ranger_skin.png"
const MUSIC_HARP_PATH := "res://Arpa de Abel.mp3"

@export var override_ending_id: int = 0 # 0 = lee de GameProgress.ending_id

var ending_id: int = 1
var clock: float = 0.0
var panda_x: float = -26.0
var panda_target_x: float = 104.0
var panda_arrived: bool = false

var panda_sprite: Sprite2D = null
var bgm_player: AudioStreamPlayer = null
var lbl_title: Label = null
var lbl_body: Label = null
var lbl_stats: Label = null
var btn_menu: Button = null
var btn_replay: Button = null

var stars: Array[Vector3] = []
var rain_drops: Array[Vector3] = []
var smoke_puffs: Array[Vector4] = [] # base_x, base_y, phase, speed


func _ready() -> void:
	GAME_PROGRESS.load_game()
	get_window().content_scale_size = Vector2i(640, 360)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	ending_id = override_ending_id if override_ending_id > 0 else maxi(1, GAME_PROGRESS.ending_id)

	var rng := RandomNumberGenerator.new()
	rng.seed = 9090
	for _i in range(65):
		stars.append(Vector3(rng.randf_range(6.0, 634.0), rng.randf_range(6.0, 140.0), rng.randf_range(0.0, TAU)))
	for _i in range(55):
		rain_drops.append(Vector3(rng.randf_range(0.0, 640.0), rng.randf_range(0.0, 260.0), rng.randf_range(160.0, 250.0)))

	# Chimeneas de las casitas para animar humo pixel-art
	for cx in [74.0, 148.0, 224.0, 566.0]:
		for k in range(5):
			smoke_puffs.append(Vector4(cx, 162.0, float(k) * 0.20, rng.randf_range(14.0, 20.0)))

	_setup_panda_sprite()
	_setup_audio()
	_setup_ui()
	_refresh_ending_texts()


func _setup_panda_sprite() -> void:
	panda_sprite = Sprite2D.new()
	panda_sprite.name = "HeroSprite"
	panda_sprite.z_index = 6
	var use_nyanko := GAME_PROGRESS.skin_unlocked and GAME_PROGRESS.skin_equipped
	if use_nyanko and ResourceLoader.exists(TEX_NYANKO):
		var atlas := AtlasTexture.new()
		atlas.atlas = load(TEX_NYANKO)
		atlas.region = Rect2(0, 0, 64, 64)
		panda_sprite.texture = atlas
		panda_sprite.scale = Vector2(0.85, 0.85)
	elif ResourceLoader.exists(TEX_PANDA):
		var atlas := AtlasTexture.new()
		atlas.atlas = load(TEX_PANDA)
		atlas.region = Rect2(0, 0, 32, 32)
		panda_sprite.texture = atlas
		panda_sprite.scale = Vector2(1.5, 1.5)
	panda_sprite.position = Vector2(panda_x, 220.0)
	add_child(panda_sprite)


func _setup_audio() -> void:
	bgm_player = AudioStreamPlayer.new()
	if ResourceLoader.exists(MUSIC_HARP_PATH):
		var st: AudioStream = load(MUSIC_HARP_PATH)
		if st is AudioStreamMP3:
			st.loop = true
		bgm_player.stream = st
	bgm_player.volume_db = -80.0 if GAME_PROGRESS.music_muted else -8.0
	bgm_player.pitch_scale = 1.0 if ending_id == 1 else (0.86 if ending_id == 2 else 0.78)
	add_child(bgm_player)
	if DisplayServer.get_name() != "headless" and bgm_player.stream:
		bgm_player.play()


func _setup_ui() -> void:
	var hud := CanvasLayer.new()
	hud.name = "EpilogueHUD"
	hud.layer = 10
	add_child(hud)

	var font_serif: Font = load(FONT_SERIF_PATH) if ResourceLoader.exists(FONT_SERIF_PATH) else ThemeDB.fallback_font
	var font_sans: Font = load(FONT_SANS_PATH) if ResourceLoader.exists(FONT_SANS_PATH) else ThemeDB.fallback_font

	var panel := Panel.new()
	panel.position = Vector2(20, 248)
	panel.size = Vector2(600, 102)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.11, 0.88)
	sb.border_color = Color(1.0, 0.84, 0.44, 0.85) if ending_id == 1 else Color(0.45, 0.56, 0.82, 0.80)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	hud.add_child(panel)

	lbl_title = Label.new()
	lbl_title.position = Vector2(14, 7)
	lbl_title.size = Vector2(572, 20)
	lbl_title.add_theme_font_override("font", font_serif)
	lbl_title.add_theme_font_size_override("font_size", 13)
	lbl_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.48, 1.0))
	panel.add_child(lbl_title)

	lbl_body = Label.new()
	lbl_body.position = Vector2(14, 27)
	lbl_body.size = Vector2(572, 44)
	lbl_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_body.add_theme_font_override("font", font_sans)
	lbl_body.add_theme_font_size_override("font_size", 10)
	lbl_body.add_theme_color_override("font_color", Color(0.90, 0.93, 0.98, 0.96))
	panel.add_child(lbl_body)

	lbl_stats = Label.new()
	lbl_stats.position = Vector2(14, 76)
	lbl_stats.size = Vector2(320, 18)
	lbl_stats.add_theme_font_override("font", font_sans)
	lbl_stats.add_theme_font_size_override("font_size", 9)
	lbl_stats.add_theme_color_override("font_color", Color(0.68, 0.78, 0.90, 0.95))
	panel.add_child(lbl_stats)

	btn_replay = Button.new()
	btn_replay.position = Vector2(342, 72)
	btn_replay.size = Vector2(114, 22)
	btn_replay.text = "↺ REJUGAR [R]"
	btn_replay.add_theme_font_size_override("font_size", 9)
	btn_replay.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://moe_editable/level4_escape.tscn")
	)
	panel.add_child(btn_replay)

	btn_menu = Button.new()
	btn_menu.position = Vector2(464, 72)
	btn_menu.size = Vector2(124, 22)
	btn_menu.text = "MENÚ PRINCIPAL [ENTER]"
	btn_menu.add_theme_font_size_override("font_size", 9)
	btn_menu.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://moe_editable/ui/main_menu.tscn")
	)
	panel.add_child(btn_menu)


func _refresh_ending_texts() -> void:
	match ending_id:
		1:
			lbl_title.text = "★ FINAL FELIZ (1/3) — EL AMANECER DEL VALLE"
			lbl_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45, 1.0))
			lbl_body.text = (
				"Al bajar de la montaña, el sol rompe por fin el invierno y las acequias rebosan agua limpia. "
				+ "Las pruebas del amuleto de Abel silenciaron al viejo estrado y limpiaron su nombre; abajo, los niños celebran en la plaza un futuro distinto."
			)
		2:
			lbl_title.text = "⚖ FINAL MALO / POLÍTICO (2/3) — LA NOCHE DE LOS APLAUSOS AJENOS"
			lbl_title.add_theme_color_override("font_color", Color(0.76, 0.70, 1.0, 1.0))
			lbl_body.text = (
				"Llegas al valle bajo la noche. El agua volvió y el pueblo se salvó en parte, "
				+ "pero en la plaza iluminada todos aplauden a los viejos políticos que se atribuyeron el milagro. Solo dos niños, apartados de la multitud, miran en silencio hacia tu colina."
			)
		_:
			lbl_title.text = "🌑 FINAL SOMBRÍO (3/3) — EL SILENCIO DEL INVIERNO"
			lbl_title.add_theme_color_override("font_color", Color(0.65, 0.76, 0.90, 1.0))
			lbl_body.text = (
				"La lluvia cae helada sobre un pueblo nocturno de puertas cerradas mientras los del estrado gritan sus decretos. "
				+ "Solo la pequeña ventana de tu hogar brilla cálida al pie de la ladera: salvaste a los tuyos, pero la verdad sobre Abel queda enterrada."
			)

	lbl_stats.text = "◆ Runas %d/%d  ·  ✦ Vestigios %d/%d  ·  Final %d/3" % [
		GAME_PROGRESS.total_runes(),
		GAME_PROGRESS.max_runes(),
		GAME_PROGRESS.vestige_count(),
		GAME_PROGRESS.max_vestiges(),
		ending_id,
	]


func _process(delta: float) -> void:
	clock += delta
	if not panda_arrived:
		panda_x = move_toward(panda_x, panda_target_x, 54.0 * delta)
		if absf(panda_x - panda_target_x) <= 0.5:
			panda_arrived = true
	if panda_sprite:
		var bob := sin(clock * 10.0) * 1.8 if not panda_arrived else sin(clock * 2.2) * 0.8
		panda_sprite.position = Vector2(roundf(panda_x), roundf(216.0 + bob))
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode if event.keycode != 0 else event.physical_keycode
		if k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE or k == KEY_ESCAPE:
			get_tree().change_scene_to_file("res://moe_editable/ui/main_menu.tscn")
		elif k == KEY_R:
			get_tree().change_scene_to_file("res://moe_editable/level4_escape.tscn")


func _draw() -> void:
	if ending_id == 1:
		_draw_happy_sunrise_epilogue()
	else:
		_draw_night_political_epilogue(ending_id == 3)


# =============================================================================
# FINAL 1 (FELIZ): AMANECER PIXEL-ART CON COLINAS VERDES, CASITAS Y NIÑOS CELEBRANDO
# =============================================================================
func _draw_happy_sunrise_epilogue() -> void:
	# 1. Cielo de amanecer pixel-art con bandas y dithering estilo retro (como la referencia)
	var bands: Array[Color] = [
		Color("6f628e"), Color("867aa2"), Color("9eb2c6"),
		Color("c6cbb8"), Color("ecc58a"), Color("fbe0a4"), Color("fff0be"),
	]
	var band_h := 24
	for i in range(bands.size()):
		var y0 := i * band_h
		draw_rect(Rect2(0, y0, 640, band_h), bands[i])
		if i + 1 < bands.size():
			# Dithering de cuadrícula pixel-art entre bandas
			for x in range(0, 640, 4):
				draw_rect(Rect2(x, y0 + band_h - 4, 2, 2), bands[i + 1])
				draw_rect(Rect2(x + 2, y0 + band_h - 2, 2, 2), bands[i + 1])

	# 2. Gran Sol Naciente con rayos suaves en abanico + pajaritos al alba
	var sun_center := Vector2(320, 148)
	for r_i in range(7):
		var ang := -PI + 0.22 + float(r_i) * 0.44 + sin(clock * 0.4) * 0.03
		var p1 := sun_center + Vector2.from_angle(ang - 0.09) * 260.0
		var p2 := sun_center + Vector2.from_angle(ang + 0.09) * 260.0
		draw_colored_polygon(PackedVector2Array([sun_center, p1, p2]), Color(1.0, 0.95, 0.72, 0.07))
	draw_circle(sun_center, 74.0, Color(1.0, 0.94, 0.72, 0.24))
	draw_circle(sun_center, 58.0, Color(1.0, 0.93, 0.68, 0.48))
	draw_circle(sun_center, 46.0, Color("fff3c4"))

	# Pajaritos cruzando el cielo del amanecer
	for b in range(4):
		var bx := fposmod(80.0 + float(b) * 145.0 + clock * (18.0 + float(b) * 3.0), 680.0) - 20.0
		var by := 52.0 + float(b % 2) * 22.0 + sin(clock * 4.5 + float(b)) * 4.0
		var flap := sin(clock * 9.0 + float(b) * 1.6) * 3.0
		draw_line(Vector2(bx - 5.0, by - flap), Vector2(bx, by), Color("3c3452"), 1.5)
		draw_line(Vector2(bx, by), Vector2(bx + 5.0, by - flap), Color("3c3452"), 1.5)

	# 3. Colinas verdes ondulantes iluminadas por el alba
	_draw_hill(152.0, 26.0, 0.0085, 0.4, Color("92a155"))
	_draw_hill(168.0, 22.0, 0.011, 2.2, Color("778b46"))
	_draw_hill(186.0, 14.0, 0.014, 4.1, Color("5a7439"))

	# 4. Arroyo / acequia brillante corriendo limpia hacia el valle
	draw_colored_polygon(
		PackedVector2Array([Vector2(290, 184), Vector2(348, 184), Vector2(405, 250), Vector2(240, 250)]),
		Color("5cc2e8")
	)
	for i in range(6):
		var wy := 190.0 + fposmod(float(i) * 11.0 + clock * 14.0, 52.0)
		draw_rect(Rect2(304.0 + sin(clock * 3.0 + float(i)) * 8.0, wy, 14, 2), Color(0.88, 0.98, 1.0, 0.85))

	# 5. Casitas pixel-art con tejados terracota, ventanas tibias y humo en chimeneas
	_draw_pixel_house(48, 166, 56, 46, Color("e6a278"), Color("c86848"), true)
	_draw_pixel_house(118, 174, 52, 42, Color("9a6a4e"), Color("b85a42"), true)
	_draw_pixel_house(190, 170, 56, 46, Color("a9b678"), Color("c86c4c"), true)
	_draw_pixel_house(532, 168, 62, 48, Color("e8b288"), Color("c86848"), true)

	# Humo blanco pixelado saliendo de las chimeneas
	for sp in smoke_puffs:
		var prog := fposmod(sp.z + clock * 0.18, 1.0)
		var sx := sp.x + sin(clock * 2.2 + prog * 6.0) * 6.0 + prog * 6.0
		var sy := sp.y - prog * 54.0
		var sz := lerpf(5.0, 12.0, prog)
		draw_rect(Rect2(roundf(sx), roundf(sy), sz, sz * 0.8), Color(0.96, 0.94, 0.88, (1.0 - prog) * 0.72))

	# 6. Niños celebrando y saltando alegres en la plaza soleada (x = 258 .. 495)
	var child_colors: Array[Color] = [
		Color("e85d5d"), Color("4aa8e8"), Color("f2c14e"), Color("6bc26b"),
		Color("d672c2"), Color("f08a4b"), Color("58c4b8"), Color("f5e06b"),
	]
	for i in range(child_colors.size()):
		var cx := 262.0 + float(i) * 30.0 + sin(clock * 2.5 + float(i)) * 4.0
		var jump := absf(sin(clock * 5.2 + float(i) * 1.1)) * 9.0
		var cy := 214.0 - jump
		# Cabeza, cuerpo y brazos arriba celebrando
		draw_rect(Rect2(cx - 2, cy - 12, 5, 5), Color("ffd8b0"))
		draw_rect(Rect2(cx - 3, cy - 7, 7, 7), child_colors[i])
		draw_rect(Rect2(cx - 5, cy - 11, 2, 5), child_colors[i])
		draw_rect(Rect2(cx + 4, cy - 11, 2, 5), child_colors[i])
		draw_rect(Rect2(cx - 2, cy, 2, 4), Color("362c28"))
		draw_rect(Rect2(cx + 1, cy, 2, 4), Color("362c28"))
		# Pequeño banderín / flor brillante
		if i % 2 == 0:
			draw_rect(Rect2(cx + 5, cy - 15, 4, 3), Color("fff5c0"))

	# Banderines festivos de colores colgando entre las casitas del pueblo
	var fest_cols: Array[Color] = [Color("f2c14e"), Color("e85d5d"), Color("4aa8e8"), Color("6bc26b"), Color("fff0a8")]
	draw_line(Vector2(246, 178), Vector2(532, 176), Color(0.28, 0.22, 0.20, 0.65), 1.0)
	for f in range(12):
		var fx := lerpf(256.0, 522.0, float(f) / 11.0)
		var sag := sin(float(f) / 11.0 * PI) * 9.0
		draw_colored_polygon(
			PackedVector2Array([Vector2(fx - 4, 177 + sag), Vector2(fx + 4, 177 + sag), Vector2(fx, 185 + sag)]),
			fest_cols[f % fest_cols.size()]
		)

	# 7. Primer plano: prado verde con sombras de la valla y flores blancas + gallito al alba
	draw_rect(Rect2(0, 224, 640, 136), Color("4f6e33"))
	draw_rect(Rect2(0, 224, 640, 10), Color("799648"))
	# Sombras largas de los postes de la valla proyectadas por el sol naciente (como tu referencia!)
	for sp_i in range(4):
		var sx := 392.0 + float(sp_i) * 44.0
		draw_colored_polygon(
			PackedVector2Array([Vector2(sx, 232), Vector2(sx + 10, 232), Vector2(sx + 38, 250), Vector2(sx + 26, 250)]),
			Color(0.14, 0.22, 0.12, 0.45)
		)
	for fx in range(12, 632, 22):
		var fy := 230.0 + float((fx * 7) % 16)
		var sway_f := sin(clock * 2.4 + float(fx) * 0.1) * 1.2
		draw_rect(Rect2(fx + sway_f, fy, 3, 3), Color("fffdf2"))
		draw_rect(Rect2(fx + 1 + sway_f, fy + 1, 1, 1), Color("f2c84b"))

	_draw_wooden_fence(392, 184, 4)
	_draw_pixel_rooster(456, 178)


# =============================================================================
# FINAL 2 & 3 (MALO / NOCTURNO): PUEBLO DE NOCHE CELEBRANDO A LOS VIEJOS POLÍTICOS
# =============================================================================
func _draw_night_political_epilogue(is_somber: bool) -> void:
	# 1. Cielo nocturno oscuro con estrellas frías y luna tras neblina
	var n_bands: Array[Color] = [
		Color("060916"), Color("0c1328"), Color("141e38"), Color("1c2a46"), Color("233452"),
	]
	for i in range(n_bands.size()):
		draw_rect(Rect2(0, i * 36, 640, 36), n_bands[i])

	for s in stars:
		var tw := 0.35 + 0.55 * absf(sin(clock * 1.9 + s.z))
		draw_rect(Rect2(s.x, s.y, 2, 2), Color(0.76, 0.86, 1.0, tw * (0.45 if is_somber else 0.85)))

	draw_circle(Vector2(540, 56), 24.0, Color(0.74, 0.82, 0.94, 0.14))
	draw_circle(Vector2(540, 56), 15.0, Color("c2d2e8"))

	# 2. Colinas nocturnas oscuras
	_draw_hill(152.0, 22.0, 0.0085, 0.4, Color("131b2e"))
	_draw_hill(170.0, 18.0, 0.011, 2.2, Color("0f1728"))
	_draw_hill(190.0, 10.0, 0.014, 4.1, Color("0b1220"))

	# 3. Casitas de noche (en sombrío solo brilla la casita del hogar a la izquierda)
	_draw_pixel_house(38, 170, 54, 44, Color("262d40"), Color("1c2030"), true)
	_draw_pixel_house(104, 176, 50, 40, Color("202638"), Color("181c2a"), not is_somber)
	_draw_pixel_house(524, 170, 58, 46, Color("242a3c"), Color("1a1e2e"), not is_somber)

	# Canal de agua nocturno (el pueblo sí recibió agua, aunque de noche y fría)
	draw_rect(Rect2(162, 212, 340, 10), Color("1f4666"))

	# 4. ESTRADO ELEVADO DE LOS VIEJOS POLÍTICOS EN LA PLAZA ILUMINADA CON ANTORCHAS
	var stage_x := 270.0
	var stage_y := 184.0
	# Resplandor cálido artificial de las antorchas sobre el estrado
	draw_circle(Vector2(stage_x + 86.0, stage_y - 10.0), 78.0, Color(1.0, 0.68, 0.24, 0.14))
	draw_rect(Rect2(stage_x, stage_y, 172, 28), Color("3c2432"))
	draw_rect(Rect2(stage_x, stage_y, 172, 5), Color("c48b38"))
	# Pancarta dorada/púrpura del Consejo en el estrado
	draw_rect(Rect2(stage_x + 42, stage_y + 7, 88, 16), Color("7a1f36"))
	draw_rect(Rect2(stage_x + 46, stage_y + 11, 80, 2), Color("f2c65a"))
	draw_rect(Rect2(stage_x + 46, stage_y + 16, 62, 2), Color("f2c65a"))

	# Antorchas flameando con haces de luz y chispas nocturnas
	for tx in [stage_x + 8.0, stage_x + 164.0]:
		draw_rect(Rect2(tx - 2, stage_y - 24, 4, 24), Color("4a3022"))
		var fl := 4.0 + sin(clock * 14.0 + tx) * 2.0
		draw_colored_polygon(
			PackedVector2Array([Vector2(tx, stage_y - 28), Vector2(tx - 34, stage_y + 38), Vector2(tx + 34, stage_y + 38)]),
			Color(1.0, 0.64, 0.22, 0.11)
		)
		draw_circle(Vector2(tx, stage_y - 28), fl + 3.0, Color(1.0, 0.52, 0.14, 0.45))
		draw_rect(Rect2(tx - 3, stage_y - 31, 6, 7), Color("ffcf54"))
		for sp_k in range(3):
			var sp_p := fposmod(clock * 0.7 + float(sp_k) * 0.33 + tx * 0.01, 1.0)
			draw_rect(Rect2(tx + sin(clock * 6.0 + float(sp_k)) * 5.0, stage_y - 34.0 - sp_p * 26.0, 2, 2), Color(1.0, 0.78, 0.34, (1.0 - sp_p) * 0.85))
		# Reflejo cálido de la antorcha sobre el canal de agua nocturno
		draw_rect(Rect2(tx - 6, 214, 12, 4), Color(1.0, 0.68, 0.24, 0.26))

	# 3 Viejos Políticos con sombreros altos, capas y brazos levantados adjudicándose el crédito
	var pol_offsets: Array[float] = [42.0, 86.0, 130.0]
	for i in range(pol_offsets.size()):
		var px: float = stage_x + pol_offsets[i]
		var wave := sin(clock * 4.2 + float(i) * 1.4) * 3.0
		# Capa / traje oscuro y banda dorada
		draw_rect(Rect2(px - 6, stage_y - 20, 12, 20), Color("1e182a"))
		draw_rect(Rect2(px - 4, stage_y - 18, 8, 4), Color("e5b84b"))
		# Cabeza y barba blanca de anciano político
		draw_rect(Rect2(px - 4, stage_y - 28, 8, 8), Color("e6c2a2"))
		draw_rect(Rect2(px - 3, stage_y - 22, 6, 4), Color("d8dde8"))
		# Sombrero de copa alto
		draw_rect(Rect2(px - 7, stage_y - 30, 14, 2), Color("100e18"))
		draw_rect(Rect2(px - 5, stage_y - 39, 10, 9), Color("181426"))
		# Brazos alzados dando discurso / brindando
		draw_rect(Rect2(px - 10, stage_y - 22 + wave, 4, 8), Color("1e182a"))
		draw_rect(Rect2(px + 6, stage_y - 24 - wave, 4, 9), Color("1e182a"))
		draw_rect(Rect2(px + 7, stage_y - 27 - wave, 3, 3), Color("ffd859")) # Copa dorada

	# Multitud nocturna abajo celebrando y aplaudiendo a los viejos políticos
	var crowd_count := 10 if not is_somber else 5
	for i in range(crowd_count):
		var cx := 236.0 + float(i) * 24.0
		var cheer := absf(sin(clock * 6.5 + float(i) * 0.9)) * 4.0
		var cy := 222.0 - cheer
		draw_rect(Rect2(cx - 2, cy - 11, 5, 5), Color("b8a89a"))
		draw_rect(Rect2(cx - 3, cy - 6, 7, 8), Color("283044") if i % 2 == 0 else Color("342c40"))
		# Brazos arriba aplaudiendo al estrado
		draw_rect(Rect2(cx - 5, cy - 11, 2, 6), Color("3c445c"))
		draw_rect(Rect2(cx + 4, cy - 11, 2, 6), Color("3c445c"))

	# Dos niños apartados de la multitud mirando callados hacia la colina del Panda (semilla de esperanza)
	if not is_somber:
		for k in range(2):
			var kx := 178.0 + float(k) * 16.0
			var ky := 222.0
			draw_rect(Rect2(kx - 2, ky - 9, 4, 4), Color("e6c8a8"))
			draw_rect(Rect2(kx - 2, ky - 5, 5, 5), Color("4aa0d8") if k == 0 else Color("e0b852"))
			draw_rect(Rect2(kx - 2, ky, 2, 3), Color("181c28"))
			draw_rect(Rect2(kx + 1, ky, 2, 3), Color("181c28"))
			# Pequeña flor blanca en la mano de uno de ellos
			if k == 0:
				draw_rect(Rect2(kx - 4, ky - 6, 2, 2), Color("fffef0"))

	# 5. Llovizna nocturna ligera
	for rd in rain_drops:
		var rx := fposmod(rd.x - clock * 26.0, 640.0)
		var ry := fposmod(rd.y + clock * rd.z, 250.0)
		draw_line(Vector2(rx, ry), Vector2(rx - 2.0, ry + 7.0), Color(0.55, 0.72, 0.92, 0.24), 1.0)

	# 6. Colina oscura en primer plano donde el Panda observa solo tras la valla
	draw_rect(Rect2(0, 226, 640, 134), Color("0a101d"))
	draw_rect(Rect2(0, 226, 640, 6), Color("162238"))
	_draw_wooden_fence(34, 188, 3)


func _draw_hill(base_y: float, amp: float, freq: float, phase: float, col: Color) -> void:
	var pts := PackedVector2Array()
	pts.append(Vector2(0, 260))
	for x in range(0, 650, 16):
		var y := base_y + sin(float(x) * freq + phase) * amp
		pts.append(Vector2(float(x), roundf(y)))
	pts.append(Vector2(640, 260))
	draw_colored_polygon(pts, col)


func _draw_pixel_house(x: float, y: float, w: float, h: float, wall: Color, roof: Color, lit: bool) -> void:
	# Chimenea
	draw_rect(Rect2(x + w * 0.44, y - 14, 10, 16), roof.darkened(0.2))
	# Paredes
	draw_rect(Rect2(x, y + 14, w, h - 14), wall)
	draw_rect(Rect2(x + w - 8, y + 14, 8, h - 14), wall.darkened(0.18))
	# Tejado triangular pixelado
	draw_colored_polygon(
		PackedVector2Array([Vector2(x - 6, y + 16), Vector2(x + w * 0.5, y - 4), Vector2(x + w + 6, y + 16)]),
		roof
	)
	# Ventanas y puerta
	var win_col := Color("ffe68a") if lit else Color("141a28")
	draw_rect(Rect2(x + 9, y + 22, 10, 10), win_col)
	draw_rect(Rect2(x + w - 20, y + 22, 10, 10), win_col)
	draw_rect(Rect2(x + w * 0.5 - 6, y + h - 16, 12, 16), Color("4f3222"))


func _draw_wooden_fence(start_x: float, y: float, posts: int) -> void:
	var span := float(posts - 1) * 44.0 + 18.0
	draw_rect(Rect2(start_x - 6, y + 12, span, 6), Color("5c3520"))
	draw_rect(Rect2(start_x - 6, y + 28, span, 6), Color("4e2b19"))
	for i in range(posts):
		var px := start_x + float(i) * 44.0
		draw_rect(Rect2(px, y, 10, 48), Color("6b3d24"))
		draw_rect(Rect2(px + 7, y, 3, 48), Color("3c1f11"))


func _draw_pixel_rooster(x: float, y: float) -> void:
	# Pequeño gallo pixel-art en la valla mirando el amanecer (guiño a la referencia)
	draw_rect(Rect2(x, y - 6, 12, 8), Color("281822"))
	draw_rect(Rect2(x - 4, y - 12, 6, 7), Color("281822"))
	draw_rect(Rect2(x - 6, y - 10, 3, 2), Color("f0a838")) # Pico
	draw_rect(Rect2(x - 3, y - 15, 4, 3), Color("d43535")) # Cresta
	draw_rect(Rect2(x + 11, y - 11, 5, 6), Color("1e121a")) # Cola
	draw_rect(Rect2(x + 3, y + 2, 2, 4), Color("e09a32"))
	draw_rect(Rect2(x + 7, y + 2, 2, 4), Color("e09a32"))
