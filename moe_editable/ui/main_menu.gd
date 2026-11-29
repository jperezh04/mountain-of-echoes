class_name MainMenu
extends Control
## Menú Principal de producción de Mountain of Echoes.
## Lee y persiste el progreso real desde GameProgress:
## - Empieza con solo el Nivel 01 desbloqueado.
## - Niveles 02 y 03 se desbloquean al completar el capítulo anterior.
## - Cat-a-pult se revela al descubrir la recreativa secreta en el Nivel 01.
## - La skin Red Nyanko Ranger se equipa solo tras desbloquearla en Cat-a-pult.

const GAME_PROGRESS := preload("res://moe_editable/scripts/game_progress.gd")
const PLAYER_SCRIPT := preload("res://moe_editable/scripts/player.gd")
const CATCADE_SCENE := preload("res://moe_editable/minigames/catcade/catcade.tscn")
const CATCADE_SCORE := preload("res://moe_editable/minigames/catcade/scripts/score_manager.gd")

const FONT_TITLE_PATH := "res://moe_editable/ui/fonts/CinzelDecorative-Bold.ttf"
const FONT_SERIF_PATH := "res://moe_editable/ui/fonts/Cinzel.ttf"
const FONT_SANS_PATH := "res://moe_editable/ui/fonts/SpaceGrotesk.ttf"

const TEX_BG_TITLE := "res://moe_editable/ui/art/bg_title.png"
const TEX_BG_SELECT := "res://moe_editable/ui/art/bg_level_select.png"
const TEX_THUMB_01 := "res://moe_editable/ui/art/thumb_level01.png"
const TEX_THUMB_02 := "res://moe_editable/ui/art/thumb_level02.png"
const TEX_THUMB_CAT := "res://moe_editable/ui/art/thumb_catapult.png"
const TEX_PANDA := "res://moe_editable/art/panda.png"
const TEX_NYANKO := "res://moe_editable/art/nyanko_ranger_skin.png"
const MUSIC_HARP_PATH := "res://Arpa de Abel.mp3"

var font_title: Font
var font_serif: Font
var font_sans: Font

var main_view: Control
var level_select_view: Control
var settings_modal: Control
var bgm_player: AudioStreamPlayer
var sfx_player: AudioStreamPlayer

# Botones vista principal
var btn_primary: Button
var btn_new_game_secondary: Button
var btn_level_select: Button
var btn_catapult: Button
var btn_settings: Button
var btn_quit: Button
var btn_music_pill: Button
var btn_skin_card: Button

# Perfil vista principal
var lbl_skin_hint: Label
var lbl_skin_name: Label
var lbl_skin_sub: Label
var skin_avatar_rect: TextureRect
var lbl_runes_main: Label
var lbl_echoes_main: Label
var lbl_chapter_main: Label

# Selector de capítulos (refrescado dinámicamente según GameProgress)
var btn_back_to_menu: Button
var lbl_top_stats_select: Label
var card_lvl1: Panel
var card_lvl2: Panel
var card_lvl3: Panel
var card_lvl4: Panel
var card_arcade: Panel

var lbl_l1_status: Label
var lbl_l1_stats: Label
var lbl_l1_arcade_badge: Panel
var btn_play_lvl_01: Button

var lbl_l2_kicker: Label
var lbl_l2_status: Label
var thumb_l2: TextureRect
var lbl_l2_desc: Label
var lbl_l2_stats: Label
var btn_play_lvl_02: Button

var lbl_l3_kicker: Label
var lbl_l3_status: Label
var lbl_l3_seal_icon: Label
var lbl_l3_seal_text: Label
var lbl_l3_desc: Label
var lbl_l3_stats: Label
var btn_play_lvl_03: Button

var lbl_l4_kicker: Label
var lbl_l4_status: Label
var lbl_l4_seal_icon: Label
var lbl_l4_seal_text: Label
var lbl_l4_desc: Label
var lbl_l4_stats: Label
var btn_play_lvl_04: Button

var lbl_arc_kicker: Label
var lbl_arc_status: Label
var thumb_arc: TextureRect
var lbl_arc_score: Label
var lbl_arc_title: Label
var lbl_arc_desc: Label
var lbl_arc_reward_top: Label
var lbl_arc_reward_sub: Label
var btn_play_catapult_select: Button

# Ajustes
var slider_volume: HSlider
var btn_toggle_music: Button
var btn_toggle_skin: Button
var btn_toggle_fullscreen: Button
var btn_reset_progress: Button
var btn_close_settings: Button

var active_catcade_overlay: CanvasLayer = null
var is_music_muted: bool = false
var is_transitioning: bool = false
var confirm_new_game: bool = false
var confirm_reset: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GAME_PROGRESS.load_game(true)
	is_music_muted = GAME_PROGRESS.music_muted

	get_window().content_scale_size = Vector2i(1280, 720)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	if DisplayServer.get_name() != "headless":
		if GAME_PROGRESS.fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_apply_volume(GAME_PROGRESS.master_volume)

	font_title = load(FONT_TITLE_PATH) if ResourceLoader.exists(FONT_TITLE_PATH) else ThemeDB.fallback_font
	font_serif = load(FONT_SERIF_PATH) if ResourceLoader.exists(FONT_SERIF_PATH) else ThemeDB.fallback_font
	font_sans = load(FONT_SANS_PATH) if ResourceLoader.exists(FONT_SANS_PATH) else ThemeDB.fallback_font

	_build_audio()
	_build_ui()
	_refresh_all_ui()


func _build_audio() -> void:
	bgm_player = AudioStreamPlayer.new()
	bgm_player.name = "MusicHarp"
	if ResourceLoader.exists(MUSIC_HARP_PATH):
		var stream: AudioStream = load(MUSIC_HARP_PATH)
		if stream is AudioStreamMP3:
			stream.loop = true
		bgm_player.stream = stream
	bgm_player.volume_db = -80.0 if is_music_muted else -5.0
	bgm_player.finished.connect(func() -> void:
		if not is_music_muted and active_catcade_overlay == null and is_inside_tree():
			bgm_player.play()
	)
	add_child(bgm_player)
	if DisplayServer.get_name() != "headless" and bgm_player.stream:
		bgm_player.play()

	sfx_player = AudioStreamPlayer.new()
	sfx_player.name = "SfxUI"
	sfx_player.volume_db = -10.0
	if ResourceLoader.exists("res://assets/audio/sounds/tap.wav"):
		sfx_player.stream = load("res://assets/audio/sounds/tap.wav")
	add_child(sfx_player)


func _play_click() -> void:
	if DisplayServer.get_name() != "headless" and sfx_player and sfx_player.stream:
		sfx_player.play()


func _apply_volume(val: float) -> void:
	if val <= 1.0:
		AudioServer.set_bus_volume_db(0, -80.0)
	else:
		AudioServer.set_bus_volume_db(0, linear_to_db(val / 100.0))


func _make_stylebox(bg: Color, border: Color, border_w: int = 1, radius: int = 12, left_accent: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	if left_accent > 0:
		sb.border_width_left = left_accent
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _style_button(btn: Button, bg: Color, border: Color, hover_bg: Color, hover_border: Color, text_col: Color, hover_text_col: Color, font: Font, fsize: int, radius: int = 12, left_accent: int = 0) -> void:
	var normal_sb := _make_stylebox(bg, border, 1, radius, left_accent)
	var hover_sb := _make_stylebox(hover_bg, hover_border, 2, radius, maxi(left_accent, 2))
	var pressed_sb := _make_stylebox(hover_bg.darkened(0.15), hover_border, 2, radius, maxi(left_accent, 2))
	var disabled_sb := _make_stylebox(Color(0.04, 0.06, 0.10, 0.72), Color(0.14, 0.19, 0.26, 0.65), 1, radius, left_accent)
	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", pressed_sb)
	btn.add_theme_stylebox_override("focus", hover_sb)
	btn.add_theme_stylebox_override("disabled", disabled_sb)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", hover_text_col)
	btn.add_theme_color_override("font_pressed_color", hover_text_col)
	btn.add_theme_color_override("font_focus_color", hover_text_col)
	btn.add_theme_color_override("font_disabled_color", Color(0.42, 0.49, 0.58, 0.85))
	if font:
		btn.add_theme_font_override("font", font)
	btn.add_theme_font_size_override("font_size", fsize)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _add_label(parent: Node, text: String, pos: Vector2, rect_size: Vector2, font: Font, fsize: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.position = pos
	lbl.size = rect_size
	lbl.horizontal_alignment = align
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font:
		lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", fsize)
	lbl.add_theme_color_override("font_color", col)
	parent.add_child(lbl)
	return lbl


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_main_view()
	_build_level_select_view()
	_build_settings_modal()


# =============================================================================
# 1. VISTA PRINCIPAL
# =============================================================================
func _build_main_view() -> void:
	main_view = Control.new()
	main_view.name = "MainView"
	main_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(main_view)

	var bg_rect := TextureRect.new()
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(TEX_BG_TITLE):
		bg_rect.texture = load(TEX_BG_TITLE)
	main_view.add_child(bg_rect)

	var vignette := ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.color = Color(0.02, 0.05, 0.1, 0.40)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_view.add_child(vignette)

	var motes := CPUParticles2D.new()
	motes.position = Vector2(640, 360)
	motes.amount = 36
	motes.lifetime = 6.0
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = Vector2(640, 360)
	motes.gravity = Vector2(-6, -10)
	motes.scale_amount_min = 1.5
	motes.scale_amount_max = 3.2
	motes.color = Color(0.4, 0.95, 1.0, 0.35)
	main_view.add_child(motes)

	# Encabezado superior izquierdo (coherente y de producción)
	var badge_pill := Panel.new()
	badge_pill.position = Vector2(54, 28)
	badge_pill.size = Vector2(52, 20)
	badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_pill.add_theme_stylebox_override("panel", _make_stylebox(Color(0.05, 0.2, 0.28, 0.78), Color(0.4, 0.95, 1.0, 0.65), 1, 10))
	main_view.add_child(badge_pill)
	_add_label(badge_pill, "v1.0", Vector2(0, 2), Vector2(52, 16), font_sans, 10, Color(0.75, 0.96, 1.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	_add_label(main_view, "EDICIÓN COMPLETA  ·  EL PACTO DEL ECO", Vector2(116, 30), Vector2(360, 20), font_sans, 11, Color(0.72, 0.82, 0.92, 0.92))

	var lbl_mountain := _add_label(main_view, "MOUNTAIN", Vector2(52, 48), Vector2(520, 72), font_title, 54, Color(0.84, 0.96, 1.0, 1.0))
	lbl_mountain.add_theme_color_override("font_shadow_color", Color(0.15, 0.75, 0.95, 0.35))
	lbl_mountain.add_theme_constant_override("shadow_offset_y", 3)

	_add_label(main_view, "O F", Vector2(55, 114), Vector2(60, 28), font_serif, 15, Color(1.0, 0.82, 0.4, 1.0))

	var lbl_echoes := _add_label(main_view, "ECHOES", Vector2(104, 100), Vector2(420, 56), font_title, 44, Color(0.82, 0.75, 0.98, 1.0))
	lbl_echoes.add_theme_color_override("font_shadow_color", Color(0.66, 0.47, 1.0, 0.35))
	lbl_echoes.add_theme_constant_override("shadow_offset_y", 2)

	_add_label(main_view, "────────   ASCENSO Y ESCAPE EN CUATRO ACTOS   ────────", Vector2(54, 154), Vector2(440, 22), font_sans, 11, Color(0.50, 0.88, 0.96, 0.82))

	# Pastilla musical superior derecha
	btn_music_pill = Button.new()
	btn_music_pill.name = "BtnMusicPill"
	btn_music_pill.position = Vector2(888, 28)
	btn_music_pill.size = Vector2(338, 36)
	_style_button(
		btn_music_pill,
		Color(0.05, 0.09, 0.16, 0.86),
		Color(0.22, 0.34, 0.46, 0.85),
		Color(0.08, 0.15, 0.25, 0.95),
		Color(0.4, 0.95, 1.0, 0.9),
		Color(0.82, 0.9, 0.96, 1.0),
		Color(0.4, 0.95, 1.0, 1.0),
		font_sans,
		12,
		10
	)
	btn_music_pill.pressed.connect(_on_toggle_music_pressed)
	main_view.add_child(btn_music_pill)

	# Pila izquierda de botones principales
	btn_primary = Button.new()
	btn_primary.name = "BtnNewGame"
	btn_primary.position = Vector2(54, 272)
	btn_primary.size = Vector2(448, 56)
	btn_primary.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_button(
		btn_primary,
		Color(0.28, 0.84, 0.99, 1.0),
		Color(0.65, 0.95, 1.0, 1.0),
		Color(0.48, 0.91, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.02, 0.05, 0.1, 1.0),
		Color(0.02, 0.04, 0.08, 1.0),
		font_serif,
		17,
		12
	)
	btn_primary.pressed.connect(_on_primary_play_pressed)
	main_view.add_child(btn_primary)

	btn_new_game_secondary = Button.new()
	btn_new_game_secondary.name = "BtnResetNewGame"
	btn_new_game_secondary.position = Vector2(54, 338)
	btn_new_game_secondary.size = Vector2(448, 42)
	btn_new_game_secondary.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_button(
		btn_new_game_secondary,
		Color(0.05, 0.09, 0.16, 0.88),
		Color(0.2, 0.3, 0.42, 0.85),
		Color(0.14, 0.12, 0.22, 0.96),
		Color(1.0, 0.72, 0.35, 0.95),
		Color(0.84, 0.9, 0.96, 1.0),
		Color(1.0, 0.86, 0.52, 1.0),
		font_serif,
		13,
		10,
		3
	)
	btn_new_game_secondary.pressed.connect(_on_secondary_new_game_pressed)
	main_view.add_child(btn_new_game_secondary)

	btn_level_select = Button.new()
	btn_level_select.name = "BtnLevelSelect"
	btn_level_select.position = Vector2(54, 390)
	btn_level_select.size = Vector2(448, 50)
	btn_level_select.text = "  △    SELECCIÓN DE CAPÍTULOS"
	btn_level_select.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_button(
		btn_level_select,
		Color(0.05, 0.09, 0.16, 0.9),
		Color(0.18, 0.3, 0.42, 0.9),
		Color(0.08, 0.16, 0.26, 0.96),
		Color(0.4, 0.95, 1.0, 1.0),
		Color(0.92, 0.96, 1.0, 1.0),
		Color(0.4, 0.95, 1.0, 1.0),
		font_serif,
		15,
		12,
		4
	)
	btn_level_select.pressed.connect(_on_level_select_pressed)
	main_view.add_child(btn_level_select)

	btn_catapult = Button.new()
	btn_catapult.name = "BtnCatapult"
	btn_catapult.position = Vector2(54, 452)
	btn_catapult.size = Vector2(448, 58)
	btn_catapult.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_button(
		btn_catapult,
		Color(0.08, 0.11, 0.18, 0.92),
		Color(0.72, 0.56, 0.18, 0.9),
		Color(0.14, 0.18, 0.28, 0.98),
		Color(1.0, 0.82, 0.25, 1.0),
		Color(1.0, 0.82, 0.35, 1.0),
		Color(1.0, 0.92, 0.55, 1.0),
		font_serif,
		13,
		12
	)
	btn_catapult.pressed.connect(_on_catapult_pressed)
	main_view.add_child(btn_catapult)

	btn_settings = Button.new()
	btn_settings.name = "BtnSettings"
	btn_settings.position = Vector2(54, 522)
	btn_settings.size = Vector2(448, 46)
	btn_settings.text = "  ⚙     AJUSTES & CONTROLES"
	btn_settings.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_button(
		btn_settings,
		Color(0.05, 0.09, 0.15, 0.88),
		Color(0.16, 0.25, 0.36, 0.85),
		Color(0.09, 0.15, 0.24, 0.95),
		Color(0.4, 0.95, 1.0, 0.9),
		Color(0.8, 0.86, 0.92, 1.0),
		Color(1.0, 1.0, 1.0, 1.0),
		font_serif,
		14,
		12
	)
	btn_settings.pressed.connect(_on_settings_pressed)
	main_view.add_child(btn_settings)

	btn_quit = Button.new()
	btn_quit.name = "BtnQuit"
	btn_quit.position = Vector2(54, 580)
	btn_quit.size = Vector2(448, 44)
	btn_quit.text = "  ↪     SALIR AL ESCRITORIO                                      [ESC]"
	btn_quit.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_button(
		btn_quit,
		Color(0.03, 0.06, 0.11, 0.85),
		Color(0.14, 0.2, 0.28, 0.8),
		Color(0.22, 0.06, 0.1, 0.92),
		Color(0.95, 0.3, 0.4, 0.95),
		Color(0.64, 0.72, 0.8, 1.0),
		Color(1.0, 0.75, 0.8, 1.0),
		font_serif,
		13,
		12
	)
	btn_quit.pressed.connect(_on_quit_pressed)
	main_view.add_child(btn_quit)

	# Tarjeta inferior derecha de perfil y progreso real
	var profile_card := Panel.new()
	profile_card.position = Vector2(822, 508)
	profile_card.size = Vector2(404, 184)
	profile_card.add_theme_stylebox_override("panel", _make_stylebox(Color(0.04, 0.08, 0.14, 0.92), Color(0.16, 0.26, 0.38, 0.9), 1, 14))
	main_view.add_child(profile_card)

	var avatar_box := Panel.new()
	avatar_box.position = Vector2(18, 16)
	avatar_box.size = Vector2(52, 52)
	avatar_box.add_theme_stylebox_override("panel", _make_stylebox(Color(0.08, 0.13, 0.22, 1.0), Color(0.4, 0.95, 1.0, 0.75), 1, 10))
	profile_card.add_child(avatar_box)

	skin_avatar_rect = TextureRect.new()
	skin_avatar_rect.position = Vector2(6, 6)
	skin_avatar_rect.size = Vector2(40, 40)
	skin_avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skin_avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar_box.add_child(skin_avatar_rect)

	lbl_skin_hint = _add_label(profile_card, "PERFIL DEL VIAJERO", Vector2(82, 14), Vector2(304, 16), font_sans, 10, Color(0.6, 0.68, 0.78, 1.0))
	lbl_skin_name = _add_label(profile_card, "PANDA DEL ECO", Vector2(82, 30), Vector2(304, 22), font_serif, 14, Color(1.0, 1.0, 1.0, 1.0))
	lbl_skin_sub = _add_label(profile_card, "Portador del Arpa de Abel", Vector2(82, 50), Vector2(304, 18), font_sans, 11, Color(0.4, 0.95, 1.0, 0.9))

	btn_skin_card = Button.new()
	btn_skin_card.name = "BtnSkinCard"
	btn_skin_card.position = Vector2(14, 12)
	btn_skin_card.size = Vector2(376, 60)
	btn_skin_card.flat = true
	btn_skin_card.pressed.connect(_on_toggle_skin_pressed)
	profile_card.add_child(btn_skin_card)

	var box_runes := Panel.new()
	box_runes.position = Vector2(18, 84)
	box_runes.size = Vector2(178, 54)
	box_runes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box_runes.add_theme_stylebox_override("panel", _make_stylebox(Color(0.03, 0.06, 0.11, 0.9), Color(0.14, 0.22, 0.32, 0.8), 1, 8))
	profile_card.add_child(box_runes)
	_add_label(box_runes, "RUNAS DESPERTADAS", Vector2(12, 8), Vector2(154, 16), font_sans, 10, Color(0.6, 0.68, 0.78, 1.0))
	lbl_runes_main = _add_label(box_runes, "◆ 0 / 9", Vector2(12, 26), Vector2(154, 22), font_sans, 15, Color(1.0, 0.82, 0.35, 1.0))

	var box_echoes := Panel.new()
	box_echoes.position = Vector2(208, 84)
	box_echoes.size = Vector2(178, 54)
	box_echoes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box_echoes.add_theme_stylebox_override("panel", _make_stylebox(Color(0.03, 0.06, 0.11, 0.9), Color(0.14, 0.22, 0.32, 0.8), 1, 8))
	profile_card.add_child(box_echoes)
	_add_label(box_echoes, "VESTIGIOS HALLADOS", Vector2(12, 8), Vector2(154, 16), font_sans, 10, Color(0.6, 0.68, 0.78, 1.0))
	lbl_echoes_main = _add_label(box_echoes, "✦ 0 / 20", Vector2(12, 26), Vector2(154, 22), font_sans, 15, Color(0.4, 0.95, 1.0, 1.0))

	_add_label(profile_card, "Progreso:", Vector2(18, 150), Vector2(90, 20), font_sans, 11, Color(0.65, 0.72, 0.82, 1.0))
	lbl_chapter_main = _add_label(profile_card, "I. El Paso de los Guardianes", Vector2(106, 150), Vector2(280, 20), font_sans, 11, Color(0.72, 0.84, 1.0, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)


# =============================================================================
# 2. SELECTOR DE CAPÍTULOS (COHERENTE CON PROGRESIÓN REAL)
# =============================================================================
func _build_level_select_view() -> void:
	level_select_view = Control.new()
	level_select_view.name = "LevelSelectView"
	level_select_view.visible = false
	level_select_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(level_select_view)

	var bg_sel := TextureRect.new()
	bg_sel.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_sel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_sel.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(TEX_BG_SELECT):
		bg_sel.texture = load(TEX_BG_SELECT)
	level_select_view.add_child(bg_sel)

	var sel_dim := ColorRect.new()
	sel_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	sel_dim.color = Color(0.02, 0.05, 0.1, 0.68)
	sel_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_select_view.add_child(sel_dim)

	# Barra superior
	var top_header := Panel.new()
	top_header.position = Vector2(0, 0)
	top_header.size = Vector2(1280, 88)
	top_header.add_theme_stylebox_override("panel", _make_stylebox(Color(0.03, 0.06, 0.11, 0.94), Color(0.14, 0.24, 0.35, 0.9), 1, 0))
	level_select_view.add_child(top_header)

	btn_back_to_menu = Button.new()
	btn_back_to_menu.name = "BtnBackToMenu"
	btn_back_to_menu.position = Vector2(32, 22)
	btn_back_to_menu.size = Vector2(284, 44)
	btn_back_to_menu.text = "←    VOLVER AL MENÚ PRINCIPAL    [ESC]"
	_style_button(
		btn_back_to_menu,
		Color(0.06, 0.11, 0.18, 0.92),
		Color(0.2, 0.34, 0.46, 0.9),
		Color(0.1, 0.18, 0.28, 0.98),
		Color(0.4, 0.95, 1.0, 1.0),
		Color(0.86, 0.92, 0.98, 1.0),
		Color(0.4, 0.95, 1.0, 1.0),
		font_sans,
		12,
		10
	)
	btn_back_to_menu.pressed.connect(_on_back_to_menu_pressed)
	level_select_view.add_child(btn_back_to_menu)

	_add_label(level_select_view, "HISTORIA PRINCIPAL · 4 CAPÍTULOS + BONUS SECRETO", Vector2(360, 18), Vector2(560, 20), font_sans, 11, Color(0.4, 0.95, 1.0, 0.95), HORIZONTAL_ALIGNMENT_CENTER)
	_add_label(level_select_view, "EL SENDERO DE LA MONTAÑA", Vector2(340, 38), Vector2(600, 36), font_sans, 26, Color(0.96, 0.98, 1.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	var stats_pill := Panel.new()
	stats_pill.position = Vector2(968, 25)
	stats_pill.size = Vector2(280, 38)
	stats_pill.add_theme_stylebox_override("panel", _make_stylebox(Color(0.06, 0.11, 0.18, 0.92), Color(0.2, 0.34, 0.46, 0.9), 1, 18))
	level_select_view.add_child(stats_pill)
	lbl_top_stats_select = _add_label(stats_pill, "◆ RUNAS 0/9  ·  ✦ VESTIGIOS 0/23", Vector2(8, 9), Vector2(264, 22), font_sans, 11, Color(1.0, 0.86, 0.42, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	# 4 Tarjetas de Capítulos alineadas arriba (ancho 286, alto 414, separación 22, inicio x = 36)
	var card_y := 110.0
	var card_w := 286.0
	var card_h := 414.0
	var gap := 22.0

	# --- TARJETA 1: NIVEL 01 ---
	card_lvl1 = Panel.new()
	card_lvl1.position = Vector2(36, card_y)
	card_lvl1.size = Vector2(card_w, card_h)
	level_select_view.add_child(card_lvl1)

	_add_label(card_lvl1, "● CAPÍTULO I", Vector2(16, 14), Vector2(120, 20), font_sans, 11, Color(0.4, 0.95, 1.0, 1.0))
	lbl_l1_status = _add_label(card_lvl1, "DISPONIBLE", Vector2(138, 14), Vector2(132, 20), font_sans, 11, Color(1.0, 0.82, 0.35, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)

	var thumb1 := TextureRect.new()
	thumb1.position = Vector2(16, 40)
	thumb1.size = Vector2(254, 112)
	thumb1.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb1.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(TEX_THUMB_01):
		thumb1.texture = load(TEX_THUMB_01)
	card_lvl1.add_child(thumb1)

	lbl_l1_arcade_badge = Panel.new()
	lbl_l1_arcade_badge.position = Vector2(24, 122)
	lbl_l1_arcade_badge.size = Vector2(148, 22)
	lbl_l1_arcade_badge.add_theme_stylebox_override("panel", _make_stylebox(Color(0.11, 0.1, 0.06, 0.94), Color(1.0, 0.82, 0.35, 0.88), 1, 10))
	card_lvl1.add_child(lbl_l1_arcade_badge)
	_add_label(lbl_l1_arcade_badge, "★ Recreativa hallada", Vector2(8, 3), Vector2(132, 16), font_sans, 10, Color(1.0, 0.86, 0.35, 1.0))

	_add_label(card_lvl1, "01 · El Paso de los Guardianes", Vector2(16, 162), Vector2(254, 24), font_sans, 14, Color(1.0, 1.0, 1.0, 1.0))
	var d1 := _add_label(card_lvl1, "Cuatro actos sobre hielo, ráfagas, corrientes térmicas y placas frágiles hasta el Puente Antiguo.", Vector2(16, 188), Vector2(254, 68), font_sans, 11, Color(0.7, 0.78, 0.88, 1.0))
	d1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var box1 := Panel.new()
	box1.position = Vector2(16, 282)
	box1.size = Vector2(254, 52)
	box1.add_theme_stylebox_override("panel", _make_stylebox(Color(0.03, 0.06, 0.11, 0.9), Color(0.14, 0.24, 0.34, 0.8), 1, 8))
	card_lvl1.add_child(box1)
	lbl_l1_stats = _add_label(box1, "◆ Runas 0/3  ·  ⏱ --:--\n✦ Vestigios 0/10", Vector2(10, 7), Vector2(234, 38), font_sans, 11, Color(0.84, 0.92, 0.98, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	btn_play_lvl_01 = Button.new()
	btn_play_lvl_01.name = "BtnPlayLevel01"
	btn_play_lvl_01.position = Vector2(16, 350)
	btn_play_lvl_01.size = Vector2(254, 46)
	btn_play_lvl_01.text = "JUGAR NIVEL 01   →"
	btn_play_lvl_01.pressed.connect(func() -> void: _launch_level(1))
	card_lvl1.add_child(btn_play_lvl_01)

	# --- TARJETA 2: NIVEL 02 ---
	card_lvl2 = Panel.new()
	card_lvl2.position = Vector2(36 + (card_w + gap) * 1.0, card_y)
	card_lvl2.size = Vector2(card_w, card_h)
	level_select_view.add_child(card_lvl2)

	lbl_l2_kicker = _add_label(card_lvl2, "🔒 CAPÍTULO II", Vector2(16, 14), Vector2(130, 20), font_sans, 11, Color(0.68, 0.48, 1.0, 1.0))
	lbl_l2_status = _add_label(card_lvl2, "BLOQUEADO", Vector2(146, 14), Vector2(124, 20), font_sans, 11, Color(0.55, 0.62, 0.72, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)

	thumb_l2 = TextureRect.new()
	thumb_l2.position = Vector2(16, 40)
	thumb_l2.size = Vector2(254, 112)
	thumb_l2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb_l2.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(TEX_THUMB_02):
		thumb_l2.texture = load(TEX_THUMB_02)
	card_lvl2.add_child(thumb_l2)

	_add_label(card_lvl2, "02 · El Abismo de los Ecos", Vector2(16, 162), Vector2(254, 24), font_sans, 14, Color(0.96, 0.97, 1.0, 1.0))
	lbl_l2_desc = _add_label(card_lvl2, "", Vector2(16, 188), Vector2(254, 68), font_sans, 11, Color(0.66, 0.74, 0.84, 1.0))
	lbl_l2_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var box2 := Panel.new()
	box2.position = Vector2(16, 282)
	box2.size = Vector2(254, 52)
	box2.add_theme_stylebox_override("panel", _make_stylebox(Color(0.03, 0.06, 0.11, 0.9), Color(0.16, 0.22, 0.34, 0.8), 1, 8))
	card_lvl2.add_child(box2)
	lbl_l2_stats = _add_label(box2, "", Vector2(10, 7), Vector2(234, 38), font_sans, 11, Color(0.8, 0.85, 0.94, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	btn_play_lvl_02 = Button.new()
	btn_play_lvl_02.name = "BtnPlayLevel02"
	btn_play_lvl_02.position = Vector2(16, 350)
	btn_play_lvl_02.size = Vector2(254, 46)
	btn_play_lvl_02.pressed.connect(func() -> void: _launch_level(2))
	card_lvl2.add_child(btn_play_lvl_02)

	# --- TARJETA 3: NIVEL 03 ---
	card_lvl3 = Panel.new()
	card_lvl3.position = Vector2(36 + (card_w + gap) * 2.0, card_y)
	card_lvl3.size = Vector2(card_w, card_h)
	level_select_view.add_child(card_lvl3)

	lbl_l3_kicker = _add_label(card_lvl3, "🔒 CAPÍTULO III", Vector2(16, 14), Vector2(130, 20), font_sans, 11, Color(1.0, 0.82, 0.38, 1.0))
	lbl_l3_status = _add_label(card_lvl3, "BLOQUEADO", Vector2(146, 14), Vector2(124, 20), font_sans, 11, Color(0.55, 0.62, 0.72, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)

	var seal_box := Panel.new()
	seal_box.position = Vector2(16, 40)
	seal_box.size = Vector2(254, 112)
	seal_box.add_theme_stylebox_override("panel", _make_stylebox(Color(0.03, 0.05, 0.1, 0.92), Color(0.22, 0.28, 0.38, 0.78), 1, 10))
	card_lvl3.add_child(seal_box)
	lbl_l3_seal_icon = _add_label(seal_box, "🔒", Vector2(0, 18), Vector2(254, 42), font_sans, 28, Color(0.65, 0.72, 0.82, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	lbl_l3_seal_text = _add_label(seal_box, "SELLADO", Vector2(0, 68), Vector2(254, 22), font_sans, 11, Color(0.65, 0.72, 0.82, 0.9), HORIZONTAL_ALIGNMENT_CENTER)

	_add_label(card_lvl3, "03 · El Santuario de la Cumbre", Vector2(16, 162), Vector2(254, 24), font_sans, 14, Color(0.96, 0.97, 1.0, 1.0))
	lbl_l3_desc = _add_label(card_lvl3, "", Vector2(16, 188), Vector2(254, 68), font_sans, 11, Color(0.66, 0.74, 0.84, 1.0))
	lbl_l3_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var box3 := Panel.new()
	box3.position = Vector2(16, 282)
	box3.size = Vector2(254, 52)
	box3.add_theme_stylebox_override("panel", _make_stylebox(Color(0.03, 0.06, 0.11, 0.9), Color(0.16, 0.22, 0.34, 0.8), 1, 8))
	card_lvl3.add_child(box3)
	lbl_l3_stats = _add_label(box3, "", Vector2(10, 7), Vector2(234, 38), font_sans, 11, Color(0.8, 0.85, 0.94, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	btn_play_lvl_03 = Button.new()
	btn_play_lvl_03.name = "BtnPlayLevel03"
	btn_play_lvl_03.position = Vector2(16, 350)
	btn_play_lvl_03.size = Vector2(254, 46)
	btn_play_lvl_03.pressed.connect(func() -> void: _launch_level(3))
	card_lvl3.add_child(btn_play_lvl_03)

	# --- TARJETA 4: NIVEL 04 (EL ESCAPE DE LA MONTAÑA) ---
	card_lvl4 = Panel.new()
	card_lvl4.position = Vector2(36 + (card_w + gap) * 3.0, card_y)
	card_lvl4.size = Vector2(card_w, card_h)
	level_select_view.add_child(card_lvl4)

	lbl_l4_kicker = _add_label(card_lvl4, "🔒 CAPÍTULO IV", Vector2(16, 14), Vector2(130, 20), font_sans, 11, Color(1.0, 0.62, 0.38, 1.0))
	lbl_l4_status = _add_label(card_lvl4, "BLOQUEADO", Vector2(146, 14), Vector2(124, 20), font_sans, 11, Color(0.55, 0.62, 0.72, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)

	var seal_box4 := Panel.new()
	seal_box4.position = Vector2(16, 40)
	seal_box4.size = Vector2(254, 112)
	seal_box4.add_theme_stylebox_override("panel", _make_stylebox(Color(0.05, 0.04, 0.09, 0.92), Color(0.28, 0.22, 0.34, 0.78), 1, 10))
	card_lvl4.add_child(seal_box4)
	lbl_l4_seal_icon = _add_label(seal_box4, "🔒", Vector2(0, 18), Vector2(254, 42), font_sans, 28, Color(0.65, 0.72, 0.82, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	lbl_l4_seal_text = _add_label(seal_box4, "DESHIELO SELLADO", Vector2(0, 68), Vector2(254, 22), font_sans, 11, Color(0.65, 0.72, 0.82, 0.9), HORIZONTAL_ALIGNMENT_CENTER)

	_add_label(card_lvl4, "04 · El Escape de la Montaña", Vector2(16, 162), Vector2(254, 24), font_sans, 14, Color(0.96, 0.97, 1.0, 1.0))
	lbl_l4_desc = _add_label(card_lvl4, "", Vector2(16, 188), Vector2(254, 68), font_sans, 11, Color(0.66, 0.74, 0.84, 1.0))
	lbl_l4_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var box4 := Panel.new()
	box4.position = Vector2(16, 282)
	box4.size = Vector2(254, 52)
	box4.add_theme_stylebox_override("panel", _make_stylebox(Color(0.03, 0.06, 0.11, 0.9), Color(0.24, 0.18, 0.28, 0.8), 1, 8))
	card_lvl4.add_child(box4)
	lbl_l4_stats = _add_label(box4, "", Vector2(10, 7), Vector2(234, 38), font_sans, 11, Color(0.84, 0.86, 0.94, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	btn_play_lvl_04 = Button.new()
	btn_play_lvl_04.name = "BtnPlayLevel04"
	btn_play_lvl_04.position = Vector2(16, 350)
	btn_play_lvl_04.size = Vector2(254, 46)
	btn_play_lvl_04.pressed.connect(func() -> void: _launch_level(4))
	card_lvl4.add_child(btn_play_lvl_04)

	# --- FRANJA INFERIOR DEDICADA: BONUS SECRETO CAT-A-PULT ---
	card_arcade = Panel.new()
	card_arcade.position = Vector2(36, 544)
	card_arcade.size = Vector2(1208, 144)
	level_select_view.add_child(card_arcade)

	thumb_arc = TextureRect.new()
	thumb_arc.position = Vector2(18, 18)
	thumb_arc.size = Vector2(210, 108)
	thumb_arc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb_arc.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(TEX_THUMB_CAT):
		thumb_arc.texture = load(TEX_THUMB_CAT)
	card_arcade.add_child(thumb_arc)

	lbl_arc_kicker = _add_label(card_arcade, "🔒 BONUS SECRETO", Vector2(246, 16), Vector2(220, 20), font_sans, 11, Color(1.0, 0.82, 0.3, 1.0))
	lbl_arc_status = _add_label(card_arcade, "OCULTO", Vector2(476, 16), Vector2(120, 20), font_sans, 11, Color(0.6, 0.66, 0.76, 1.0))
	lbl_arc_score = _add_label(card_arcade, "", Vector2(610, 16), Vector2(260, 20), font_sans, 11, Color(1.0, 0.88, 0.35, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	lbl_arc_title = _add_label(card_arcade, "??? · Cámara Secreta", Vector2(246, 40), Vector2(620, 26), font_sans, 17, Color(1.0, 1.0, 1.0, 1.0))
	lbl_arc_desc = _add_label(card_arcade, "", Vector2(246, 68), Vector2(620, 56), font_sans, 12, Color(0.7, 0.76, 0.84, 1.0))
	lbl_arc_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var reward_box := Panel.new()
	reward_box.position = Vector2(890, 18)
	reward_box.size = Vector2(296, 48)
	reward_box.add_theme_stylebox_override("panel", _make_stylebox(Color(0.05, 0.06, 0.1, 0.92), Color(0.45, 0.38, 0.18, 0.75), 1, 8))
	card_arcade.add_child(reward_box)
	lbl_arc_reward_top = _add_label(reward_box, "", Vector2(10, 6), Vector2(276, 18), font_sans, 11, Color(1.0, 0.82, 0.3, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	lbl_arc_reward_sub = _add_label(reward_box, "", Vector2(10, 24), Vector2(276, 18), font_sans, 11, Color(0.84, 0.88, 0.94, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	btn_play_catapult_select = Button.new()
	btn_play_catapult_select.name = "BtnPlayCatapultSelect"
	btn_play_catapult_select.position = Vector2(890, 78)
	btn_play_catapult_select.size = Vector2(296, 48)
	btn_play_catapult_select.pressed.connect(_on_catapult_pressed)
	card_arcade.add_child(btn_play_catapult_select)


# =============================================================================
# 3. MODAL DE AJUSTES & CONTROLES
# =============================================================================
func _build_settings_modal() -> void:
	settings_modal = Control.new()
	settings_modal.name = "SettingsModal"
	settings_modal.visible = false
	settings_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(settings_modal)

	var modal_dim := ColorRect.new()
	modal_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_dim.color = Color(0.01, 0.03, 0.07, 0.78)
	settings_modal.add_child(modal_dim)

	var modal_card := Panel.new()
	modal_card.position = Vector2(360, 92)
	modal_card.size = Vector2(560, 536)
	modal_card.add_theme_stylebox_override("panel", _make_stylebox(Color(0.05, 0.09, 0.16, 0.97), Color(0.4, 0.95, 1.0, 0.9), 2, 16))
	settings_modal.add_child(modal_card)

	_add_label(modal_card, "⚙   AJUSTES & CONTROLES", Vector2(28, 22), Vector2(504, 32), font_serif, 22, Color(0.4, 0.95, 1.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	_add_label(modal_card, "Audio, pantalla, apariencia y gestión de partida guardada", Vector2(28, 54), Vector2(504, 20), font_sans, 12, Color(0.68, 0.76, 0.85, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	_add_label(modal_card, "VOLUMEN GENERAL", Vector2(36, 94), Vector2(220, 20), font_sans, 12, Color(0.88, 0.94, 1.0, 1.0))
	slider_volume = HSlider.new()
	slider_volume.position = Vector2(240, 94)
	slider_volume.size = Vector2(284, 22)
	slider_volume.min_value = 0.0
	slider_volume.max_value = 100.0
	slider_volume.step = 1.0
	slider_volume.value = GAME_PROGRESS.master_volume
	slider_volume.value_changed.connect(_on_volume_changed)
	modal_card.add_child(slider_volume)

	btn_toggle_music = Button.new()
	btn_toggle_music.name = "BtnToggleMusic"
	btn_toggle_music.position = Vector2(36, 132)
	btn_toggle_music.size = Vector2(488, 42)
	_style_button(
		btn_toggle_music,
		Color(0.07, 0.13, 0.22, 0.95),
		Color(0.24, 0.4, 0.56, 0.9),
		Color(0.11, 0.2, 0.32, 1.0),
		Color(0.4, 0.95, 1.0, 1.0),
		Color(0.92, 0.96, 1.0, 1.0),
		Color(0.4, 0.95, 1.0, 1.0),
		font_sans,
		13,
		10
	)
	btn_toggle_music.pressed.connect(_on_toggle_music_pressed)
	modal_card.add_child(btn_toggle_music)

	btn_toggle_skin = Button.new()
	btn_toggle_skin.name = "BtnToggleSkin"
	btn_toggle_skin.position = Vector2(36, 184)
	btn_toggle_skin.size = Vector2(488, 42)
	_style_button(
		btn_toggle_skin,
		Color(0.08, 0.12, 0.2, 0.95),
		Color(0.7, 0.55, 0.2, 0.9),
		Color(0.14, 0.18, 0.28, 1.0),
		Color(1.0, 0.82, 0.3, 1.0),
		Color(1.0, 0.86, 0.4, 1.0),
		Color(1.0, 0.95, 0.65, 1.0),
		font_sans,
		13,
		10
	)
	btn_toggle_skin.pressed.connect(_on_toggle_skin_pressed)
	modal_card.add_child(btn_toggle_skin)

	btn_toggle_fullscreen = Button.new()
	btn_toggle_fullscreen.name = "BtnToggleFullscreen"
	btn_toggle_fullscreen.position = Vector2(36, 236)
	btn_toggle_fullscreen.size = Vector2(488, 42)
	_style_button(
		btn_toggle_fullscreen,
		Color(0.07, 0.13, 0.22, 0.95),
		Color(0.24, 0.4, 0.56, 0.9),
		Color(0.11, 0.2, 0.32, 1.0),
		Color(0.4, 0.95, 1.0, 1.0),
		Color(0.92, 0.96, 1.0, 1.0),
		Color(0.4, 0.95, 1.0, 1.0),
		font_sans,
		13,
		10
	)
	btn_toggle_fullscreen.pressed.connect(_on_toggle_fullscreen_pressed)
	modal_card.add_child(btn_toggle_fullscreen)

	var controls_box := Panel.new()
	controls_box.position = Vector2(36, 290)
	controls_box.size = Vector2(488, 88)
	controls_box.add_theme_stylebox_override("panel", _make_stylebox(Color(0.03, 0.06, 0.11, 0.92), Color(0.16, 0.26, 0.38, 0.8), 1, 10))
	modal_card.add_child(controls_box)
	var lbl_ctrl := _add_label(
		controls_box,
		"CORDILLERA (Nivel 01 y 03): [A/D o ←/→] Mover · [ESPACIO] Saltar · [SHIFT] Dash\nABISMO (Nivel 02): [WASD] Mover · [SHIFT] Correr · [E] Ocultar luz en estatuas\nGENERAL: [E] Interactuar · [R] Reintentar · [M] Música · [ESC] Pausa",
		Vector2(12, 12),
		Vector2(464, 66),
		font_sans,
		11,
		Color(0.76, 0.84, 0.92, 1.0),
		HORIZONTAL_ALIGNMENT_CENTER
	)
	lbl_ctrl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	btn_reset_progress = Button.new()
	btn_reset_progress.name = "BtnResetProgress"
	btn_reset_progress.position = Vector2(36, 392)
	btn_reset_progress.size = Vector2(488, 42)
	_style_button(
		btn_reset_progress,
		Color(0.14, 0.05, 0.08, 0.92),
		Color(0.65, 0.22, 0.28, 0.85),
		Color(0.26, 0.07, 0.12, 0.98),
		Color(1.0, 0.35, 0.42, 1.0),
		Color(1.0, 0.72, 0.76, 1.0),
		Color(1.0, 0.88, 0.9, 1.0),
		font_sans,
		12,
		10
	)
	btn_reset_progress.pressed.connect(_on_reset_progress_pressed)
	modal_card.add_child(btn_reset_progress)

	btn_close_settings = Button.new()
	btn_close_settings.name = "BtnCloseSettings"
	btn_close_settings.position = Vector2(36, 464)
	btn_close_settings.size = Vector2(488, 46)
	btn_close_settings.text = "GUARDAR Y VOLVER   [ESC]"
	_style_button(
		btn_close_settings,
		Color(0.28, 0.84, 0.99, 1.0),
		Color(0.65, 0.95, 1.0, 1.0),
		Color(0.48, 0.91, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.02, 0.05, 0.1, 1.0),
		Color(0.02, 0.04, 0.08, 1.0),
		font_sans,
		14,
		10
	)
	btn_close_settings.pressed.connect(func() -> void:
		_play_click()
		confirm_reset = false
		GAME_PROGRESS.save_game()
		settings_modal.visible = false
	)
	modal_card.add_child(btn_close_settings)


# =============================================================================
# REFRESCO COHERENTE DE TODO EL ESTADO VISUAL DESDE GAME_PROGRESS
# =============================================================================
func _refresh_all_ui() -> void:
	var has_progress := GAME_PROGRESS.highest_unlocked > 1 or GAME_PROGRESS.completed_levels.size() > 0 or GAME_PROGRESS.vestige_count() > 0 or GAME_PROGRESS.arcade_found
	var cont_lvl := GAME_PROGRESS.continue_level()

	# 1. Botones del Menú Principal
	if has_progress:
		btn_primary.text = "  ➜    CONTINUAR  ·  NIVEL %02d" % cont_lvl
		btn_new_game_secondary.visible = true
		btn_new_game_secondary.text = "  ⚠    ¿BORRAR PROGRESO Y EMPEZAR DESDE NIVEL 01?" if confirm_new_game else "  ↺    NUEVA PARTIDA (DESDE NIVEL 01)"
	else:
		btn_primary.text = "  ➜    INICIAR AVENTURA"
		btn_new_game_secondary.visible = false

	# Botón Cat-a-pult coherente con descubrimiento en Nivel 01
	if GAME_PROGRESS.arcade_found:
		btn_catapult.disabled = false
		btn_catapult.text = "  🐾    CAT-A-PULT ARCADE\n         RECREATIVA DESBLOQUEADA"
		btn_catapult.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		btn_catapult.disabled = true
		btn_catapult.text = "  🔒    RECREATIVA OCULTA\n         DESCÚBRELA EN EL NIVEL 01"
		btn_catapult.mouse_default_cursor_shape = Control.CURSOR_ARROW

	# Música
	btn_music_pill.text = "○   |   ♫  Arpa de Abel (Silenciada)" if is_music_muted else "●   |   ♫  Arpa de Abel — Tema Principal"
	btn_toggle_music.text = "♫   MÚSICA (ARPA DE ABEL): SILENCIADA" if is_music_muted else "♫   MÚSICA (ARPA DE ABEL): ENCENDIDA"
	btn_toggle_fullscreen.text = "🖥   PANTALLA: COMPLETA" if GAME_PROGRESS.fullscreen else "🖥   PANTALLA: VENTANA"
	btn_reset_progress.text = "⚠   CONFIRMAR: BORRAR TODO EL PROGRESO GUARDADO" if confirm_reset else "🗑   REINICIAR PROGRESO DE PARTIDA"

	# 2. Tarjeta de Perfil y Skin
	var skin_unlocked := GAME_PROGRESS.skin_unlocked
	var use_nyanko := skin_unlocked and GAME_PROGRESS.skin_equipped
	var runes_total := GAME_PROGRESS.total_runes()
	var runes_max := GAME_PROGRESS.max_runes()
	var vest_total := GAME_PROGRESS.vestige_count()
	var vest_max := GAME_PROGRESS.max_vestiges()

	lbl_runes_main.text = "◆ %d / %d" % [runes_total, runes_max]
	lbl_echoes_main.text = "✦ %d / %d" % [vest_total, vest_max]

	var ending_names := {
		1: "★ Final Verdadero (1/3)",
		2: "⚖ Final Político (2/3)",
		3: "🌑 Final Sombrío (3/3)",
	}
	if GAME_PROGRESS.ending_id > 0:
		lbl_chapter_main.text = String(ending_names.get(GAME_PROGRESS.ending_id, "Historia completada"))
	else:
		lbl_chapter_main.text = String(GAME_PROGRESS.LEVEL_CHAPTERS.get(cont_lvl, "I. El Paso de los Guardianes"))

	var shield_tag := "  ·  🛡 AMULETO" if GAME_PROGRESS.shield_found else ""
	lbl_top_stats_select.text = "◆ %d/%d  ·  ✦ %d/%d%s" % [runes_total, runes_max, vest_total, vest_max, shield_tag]

	if use_nyanko:
		lbl_skin_hint.text = "SKIN ACTIVA  (CLICK PARA ALTERNAR)"
		lbl_skin_name.text = "RED NYANKO RANGER"
		lbl_skin_sub.text = "Héroe Felino · Desbloqueada en Cat-a-pult"
		btn_toggle_skin.disabled = false
		btn_toggle_skin.text = "★   SKIN ACTIVA: RED NYANKO RANGER"
		btn_skin_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if ResourceLoader.exists(TEX_NYANKO):
			var atlas := AtlasTexture.new()
			atlas.atlas = load(TEX_NYANKO)
			atlas.region = Rect2(0, 0, 64, 64)
			skin_avatar_rect.texture = atlas
	else:
		lbl_skin_hint.text = "SKIN ACTIVA  (CLICK PARA ALTERNAR)" if skin_unlocked else "PERFIL DEL VIAJERO"
		lbl_skin_name.text = "PANDA DEL ECO"
		lbl_skin_sub.text = "Portador del Arpa · [Click para Nyanko]" if skin_unlocked else "Portador del Arpa de Abel"
		btn_toggle_skin.disabled = not skin_unlocked
		btn_toggle_skin.text = "★   SKIN ACTIVA: PANDA DEL ECO" if skin_unlocked else "🔒   SKIN EXTRA: COMPLETA CAT-A-PULT"
		btn_skin_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if skin_unlocked else Control.CURSOR_ARROW
		if ResourceLoader.exists(TEX_PANDA):
			var atlas := AtlasTexture.new()
			atlas.atlas = load(TEX_PANDA)
			atlas.region = Rect2(0, 0, 32, 32)
			skin_avatar_rect.texture = atlas

	# 3. Tarjetas del Selector de Capítulos
	_refresh_level_cards()


func _refresh_level_cards() -> void:
	# --- NIVEL 01 (Siempre desbloqueado) ---
	var l1_done := GAME_PROGRESS.is_completed(1)
	card_lvl1.add_theme_stylebox_override("panel", _make_stylebox(Color(0.05, 0.1, 0.17, 0.94), Color(0.4, 0.95, 1.0, 0.95), 2, 16))
	lbl_l1_status.text = "✓ COMPLETADO" if l1_done else "ACTIVO"
	lbl_l1_status.add_theme_color_override("font_color", Color(0.45, 0.95, 0.65, 1.0) if l1_done else Color(1.0, 0.82, 0.35, 1.0))
	lbl_l1_arcade_badge.visible = GAME_PROGRESS.arcade_found
	lbl_l1_stats.text = "◆ Runas %d/3  ·  ⏱ %s\n✦ Vestigios %d/10" % [
		int(GAME_PROGRESS.level_runes.get(1, 0)),
		GAME_PROGRESS.format_time(float(GAME_PROGRESS.best_times.get(1, 0.0))),
		GAME_PROGRESS.vestiges_in_level(1),
	]
	btn_play_lvl_01.text = "REJUGAR NIVEL 01   →" if l1_done else "INICIAR NIVEL 01   →"
	_style_button(
		btn_play_lvl_01,
		Color(0.4, 0.95, 1.0, 1.0),
		Color(0.75, 0.98, 1.0, 1.0),
		Color(0.58, 0.97, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.02, 0.05, 0.1, 1.0),
		Color(0.02, 0.04, 0.08, 1.0),
		font_sans,
		13,
		12
	)

	# --- NIVEL 02 (Desbloqueado al completar Nivel 01) ---
	var l2_open := GAME_PROGRESS.is_level_unlocked(2)
	var l2_done := GAME_PROGRESS.is_completed(2)
	if l2_open:
		card_lvl2.add_theme_stylebox_override("panel", _make_stylebox(Color(0.06, 0.09, 0.17, 0.94), Color(0.64, 0.46, 1.0, 0.92), 2, 16))
		lbl_l2_kicker.text = "● CAPÍTULO II"
		lbl_l2_kicker.add_theme_color_override("font_color", Color(0.72, 0.56, 1.0, 1.0))
		lbl_l2_status.text = "✓ COMPLETADO" if l2_done else "DISPONIBLE"
		lbl_l2_status.add_theme_color_override("font_color", Color(0.45, 0.95, 0.65, 1.0) if l2_done else Color(0.8, 0.7, 1.0, 1.0))
		thumb_l2.modulate = Color(1, 1, 1, 1)
		lbl_l2_desc.text = "Laberinto en penumbra tras el derrumbe del puente. Evita a la Sombra con A*, oculta tu luz y halla las 3 Runas de Memoria."
		var amuleto_txt := "🛡 Amuleto hallado" if GAME_PROGRESS.shield_found else "Reliquia del Sur oculta"
		lbl_l2_stats.text = "◆ Runas %d/3  ·  ⏱ %s\n%s" % [
			int(GAME_PROGRESS.level_runes.get(2, 0)),
			GAME_PROGRESS.format_time(float(GAME_PROGRESS.best_times.get(2, 0.0))),
			amuleto_txt,
		]
		btn_play_lvl_02.disabled = false
		btn_play_lvl_02.text = "REJUGAR NIVEL 02   →" if l2_done else "DESCENDER AL ABISMO   →"
		_style_button(
			btn_play_lvl_02,
			Color(0.32, 0.22, 0.56, 0.95),
			Color(0.72, 0.56, 1.0, 0.95),
			Color(0.58, 0.42, 0.95, 1.0),
			Color(0.92, 0.84, 1.0, 1.0),
			Color(0.95, 0.9, 1.0, 1.0),
			Color(0.05, 0.03, 0.1, 1.0),
			font_sans,
			12,
			12
		)
	else:
		card_lvl2.add_theme_stylebox_override("panel", _make_stylebox(Color(0.04, 0.06, 0.10, 0.86), Color(0.18, 0.22, 0.30, 0.75), 1, 16))
		lbl_l2_kicker.text = "🔒 CAPÍTULO II"
		lbl_l2_kicker.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 0.9))
		lbl_l2_status.text = "BLOQUEADO"
		lbl_l2_status.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 0.9))
		thumb_l2.modulate = Color(0.28, 0.32, 0.40, 0.85)
		lbl_l2_desc.text = "Cruza el Puente Antiguo al final del Nivel 01 para descubrir qué aguarda bajo la nieve."
		lbl_l2_stats.text = "Requisito:\nCompletar Nivel 01"
		btn_play_lvl_02.disabled = true
		btn_play_lvl_02.text = "🔒  BLOQUEADO"
		_style_button(btn_play_lvl_02, Color(0.06, 0.08, 0.12, 0.8), Color(0.18, 0.22, 0.3, 0.7), Color(0.06, 0.08, 0.12, 0.8), Color(0.18, 0.22, 0.3, 0.7), Color(0.45, 0.5, 0.6, 0.9), Color(0.45, 0.5, 0.6, 0.9), font_sans, 12, 12)
		btn_play_lvl_02.mouse_default_cursor_shape = Control.CURSOR_ARROW

	# --- NIVEL 03 (Desbloqueado al completar Nivel 02) ---
	var l3_open := GAME_PROGRESS.is_level_unlocked(3)
	var l3_done := GAME_PROGRESS.is_completed(3)
	if l3_open:
		card_lvl3.add_theme_stylebox_override("panel", _make_stylebox(Color(0.06, 0.1, 0.16, 0.94), Color(1.0, 0.82, 0.36, 0.9), 2, 16))
		lbl_l3_kicker.text = "● CAPÍTULO III"
		lbl_l3_kicker.add_theme_color_override("font_color", Color(1.0, 0.84, 0.4, 1.0))
		lbl_l3_status.text = "✓ COMPLETADO" if l3_done else "DISPONIBLE"
		lbl_l3_status.add_theme_color_override("font_color", Color(0.45, 0.95, 0.65, 1.0) if l3_done else Color(1.0, 0.84, 0.4, 1.0))
		lbl_l3_seal_icon.text = "✦"
		lbl_l3_seal_icon.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42, 1.0))
		lbl_l3_seal_text.text = "CUMBRE ABIERTA"
		lbl_l3_seal_text.add_theme_color_override("font_color", Color(0.72, 0.95, 1.0, 0.95))
		lbl_l3_desc.text = "La Cumbre aprende tus mañas (dash, salto, prisa, quietud o pisotón) y adapta sus castigos en vivo. Reúne las 3 Runas y decide el final."
		var end_tag := "Final %d/3 obtenido" % GAME_PROGRESS.ending_id if GAME_PROGRESS.ending_id > 0 else "3 finales posibles"
		lbl_l3_stats.text = "◆ Runas %d/3  ·  ⏱ %s\n%s" % [
			int(GAME_PROGRESS.level_runes.get(3, 0)),
			GAME_PROGRESS.format_time(float(GAME_PROGRESS.best_times.get(3, 0.0))),
			end_tag,
		]
		btn_play_lvl_03.disabled = false
		btn_play_lvl_03.text = "REJUGAR CUMBRE   →" if l3_done else "ASCENDER AL SANTUARIO   →"
		_style_button(
			btn_play_lvl_03,
			Color(0.2, 0.16, 0.08, 0.96),
			Color(1.0, 0.82, 0.35, 0.95),
			Color(0.95, 0.78, 0.25, 1.0),
			Color(1.0, 0.94, 0.65, 1.0),
			Color(1.0, 0.88, 0.48, 1.0),
			Color(0.04, 0.05, 0.08, 1.0),
			font_sans,
			12,
			12
		)
	else:
		card_lvl3.add_theme_stylebox_override("panel", _make_stylebox(Color(0.04, 0.06, 0.10, 0.86), Color(0.18, 0.22, 0.30, 0.75), 1, 16))
		lbl_l3_kicker.text = "🔒 CAPÍTULO III"
		lbl_l3_kicker.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 0.9))
		lbl_l3_status.text = "BLOQUEADO"
		lbl_l3_status.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 0.9))
		lbl_l3_seal_icon.text = "🔒"
		lbl_l3_seal_icon.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 0.85))
		lbl_l3_seal_text.text = "SELLO ANCESTRAL"
		lbl_l3_seal_text.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 0.85))
		lbl_l3_desc.text = "Sobrevive al Abismo de los Ecos y abre la Escalinata del Noroeste para alcanzar la cima."
		lbl_l3_stats.text = "Requisito:\nCompletar Nivel 02"
		btn_play_lvl_03.disabled = true
		btn_play_lvl_03.text = "🔒  BLOQUEADO"
		_style_button(btn_play_lvl_03, Color(0.06, 0.08, 0.12, 0.8), Color(0.18, 0.22, 0.3, 0.7), Color(0.06, 0.08, 0.12, 0.8), Color(0.18, 0.22, 0.3, 0.7), Color(0.45, 0.5, 0.6, 0.9), Color(0.45, 0.5, 0.6, 0.9), font_sans, 12, 12)
		btn_play_lvl_03.mouse_default_cursor_shape = Control.CURSOR_ARROW

	# --- NIVEL 04 (Desbloqueado al vencer al Eco de la Duda y despertar el Santuario) ---
	var l4_open := GAME_PROGRESS.is_level_unlocked(4)
	var l4_done := GAME_PROGRESS.is_completed(4)
	if l4_open:
		card_lvl4.add_theme_stylebox_override("panel", _make_stylebox(Color(0.09, 0.07, 0.14, 0.94), Color(1.0, 0.62, 0.34, 0.94), 2, 16))
		lbl_l4_kicker.text = "● CAPÍTULO IV"
		lbl_l4_kicker.add_theme_color_override("font_color", Color(1.0, 0.68, 0.36, 1.0))
		lbl_l4_status.text = "✓ COMPLETADO" if l4_done else "DISPONIBLE"
		lbl_l4_status.add_theme_color_override("font_color", Color(0.45, 0.95, 0.65, 1.0) if l4_done else Color(1.0, 0.72, 0.40, 1.0))
		lbl_l4_seal_icon.text = "☀"
		lbl_l4_seal_icon.add_theme_color_override("font_color", Color(1.0, 0.78, 0.42, 1.0))
		lbl_l4_seal_text.text = "AVALANCHA DE DESHIELO"
		lbl_l4_seal_text.add_theme_color_override("font_color", Color(1.0, 0.84, 0.56, 0.95))
		lbl_l4_desc.text = "La cumbre se desploma tras despertar el canto. Huye de la avalancha hacia el valle y descubre tu epílogo."
		var end_tag4 := "Final %d/3 alcanzado" % GAME_PROGRESS.ending_id if GAME_PROGRESS.ending_id > 0 else "Epílogo cinematográfico"
		lbl_l4_stats.text = "⏱ %s  ·  ✦ Ecos %d/3\n%s" % [
			GAME_PROGRESS.format_time(float(GAME_PROGRESS.best_times.get(4, 0.0))),
			GAME_PROGRESS.vestiges_in_level(4),
			end_tag4,
		]
		btn_play_lvl_04.disabled = false
		btn_play_lvl_04.text = "REJUGAR ESCAPE   →" if l4_done else "ESCAPAR AL VALLE   →"
		_style_button(
			btn_play_lvl_04,
			Color(0.95, 0.56, 0.24, 1.0),
			Color(1.0, 0.84, 0.52, 1.0),
			Color(1.0, 0.68, 0.34, 1.0),
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.05, 0.04, 0.08, 1.0),
			Color(0.02, 0.02, 0.05, 1.0),
			font_sans,
			12,
			12
		)
	else:
		card_lvl4.add_theme_stylebox_override("panel", _make_stylebox(Color(0.04, 0.06, 0.10, 0.86), Color(0.18, 0.22, 0.30, 0.75), 1, 16))
		lbl_l4_kicker.text = "🔒 CAPÍTULO IV"
		lbl_l4_kicker.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 0.9))
		lbl_l4_status.text = "BLOQUEADO"
		lbl_l4_status.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 0.9))
		lbl_l4_seal_icon.text = "🔒"
		lbl_l4_seal_icon.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 0.85))
		lbl_l4_seal_text.text = "DESHIELO SELLADO"
		lbl_l4_seal_text.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 0.85))
		lbl_l4_desc.text = "Derrota al Eco de la Duda y despierta el Santuario en el Nivel 03 para iniciar el escape final."
		lbl_l4_stats.text = "Requisito:\nCompletar Nivel 03"
		btn_play_lvl_04.disabled = true
		btn_play_lvl_04.text = "🔒  BLOQUEADO"
		_style_button(btn_play_lvl_04, Color(0.06, 0.08, 0.12, 0.8), Color(0.18, 0.22, 0.3, 0.7), Color(0.06, 0.08, 0.12, 0.8), Color(0.18, 0.22, 0.3, 0.7), Color(0.45, 0.5, 0.6, 0.9), Color(0.45, 0.5, 0.6, 0.9), font_sans, 12, 12)
		btn_play_lvl_04.mouse_default_cursor_shape = Control.CURSOR_ARROW

	# --- BONUS: CAT-A-PULT (Desbloqueado al descubrir la recreativa en Nivel 01) ---
	if GAME_PROGRESS.arcade_found:
		card_arcade.add_theme_stylebox_override("panel", _make_stylebox(Color(0.08, 0.09, 0.14, 0.95), Color(0.95, 0.76, 0.18, 0.95), 2, 16))
		lbl_arc_kicker.text = "🕹 RECREATIVA HALLADA"
		lbl_arc_kicker.add_theme_color_override("font_color", Color(1.0, 0.84, 0.32, 1.0))
		lbl_arc_status.text = "BONUS"
		lbl_arc_status.add_theme_color_override("font_color", Color(1.0, 0.84, 0.32, 1.0))
		thumb_arc.modulate = Color(1, 1, 1, 1)

		var sm = CATCADE_SCORE.new()
		var best_total: int = sm.get_high_score(1) + sm.get_high_score(2) + sm.get_high_score(3)
		lbl_arc_score.text = ("RÉCORD: %d PTS" % best_total) if best_total > 0 else "SIN RÉCORD AÚN"
		lbl_arc_title.text = "The Battle Cat-a-pult"
		lbl_arc_desc.text = "Minijuego balístico rescatado de la cámara secreta del Paso. Supera las 3 fases para desbloquear la skin especial."

		if GAME_PROGRESS.skin_unlocked:
			lbl_arc_reward_top.text = "✓ Skin Desbloqueada"
			lbl_arc_reward_sub.text = "Red Nyanko Ranger (disponible)"
		else:
			lbl_arc_reward_top.text = "Recompensa al completar"
			lbl_arc_reward_sub.text = "Skin Red Nyanko Ranger"

		btn_play_catapult_select.disabled = false
		btn_play_catapult_select.text = "JUGAR CAT-A-PULT   ⚡"
		_style_button(
			btn_play_catapult_select,
			Color(0.96, 0.76, 0.12, 1.0),
			Color(1.0, 0.9, 0.45, 1.0),
			Color(1.0, 0.84, 0.25, 1.0),
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.04, 0.06, 0.1, 1.0),
			Color(0.02, 0.03, 0.06, 1.0),
			font_sans,
			13,
			12
		)
	else:
		card_arcade.add_theme_stylebox_override("panel", _make_stylebox(Color(0.04, 0.05, 0.09, 0.86), Color(0.24, 0.22, 0.18, 0.72), 1, 16))
		lbl_arc_kicker.text = "🔒 BONUS OCULTO"
		lbl_arc_kicker.add_theme_color_override("font_color", Color(0.6, 0.56, 0.45, 0.9))
		lbl_arc_status.text = "SECRETO"
		lbl_arc_status.add_theme_color_override("font_color", Color(0.55, 0.52, 0.44, 0.9))
		thumb_arc.modulate = Color(0.14, 0.16, 0.22, 0.9)
		lbl_arc_score.text = ""
		lbl_arc_title.text = "??? · Cámara Secreta"
		lbl_arc_desc.text = "Se rumorea que bajo el primer barranco del Nivel 01 alguien dejó encendida una vieja máquina recreativa..."
		lbl_arc_reward_top.text = "Recompensa oculta"
		lbl_arc_reward_sub.text = "Explora el Acto I del Nivel 01"
		btn_play_catapult_select.disabled = true
		btn_play_catapult_select.text = "🔒  SIN DESCUBRIR"
		_style_button(btn_play_catapult_select, Color(0.06, 0.08, 0.12, 0.8), Color(0.18, 0.22, 0.3, 0.7), Color(0.06, 0.08, 0.12, 0.8), Color(0.18, 0.22, 0.3, 0.7), Color(0.45, 0.5, 0.6, 0.9), Color(0.45, 0.5, 0.6, 0.9), font_sans, 12, 12)
		btn_play_catapult_select.mouse_default_cursor_shape = Control.CURSOR_ARROW


# =============================================================================
# ACCIONES Y NAVEGACIÓN
# =============================================================================
func _on_primary_play_pressed() -> void:
	confirm_new_game = false
	_launch_level(GAME_PROGRESS.continue_level())


func _on_secondary_new_game_pressed() -> void:
	_play_click()
	if not confirm_new_game:
		confirm_new_game = true
		_refresh_all_ui()
		return
	confirm_new_game = false
	GAME_PROGRESS.new_game()
	_launch_level(1)


func _launch_level(level: int) -> void:
	if is_transitioning:
		return
	if not GAME_PROGRESS.is_level_unlocked(level):
		return
	var scene_path := GAME_PROGRESS.level_scene(level)
	if not ResourceLoader.exists(scene_path):
		return
	is_transitioning = true
	_play_click()
	GAME_PROGRESS.save_game()
	get_tree().change_scene_to_file(scene_path)


func _on_level_select_pressed() -> void:
	_play_click()
	confirm_new_game = false
	_refresh_all_ui()
	main_view.visible = false
	level_select_view.visible = true
	settings_modal.visible = false


func _on_back_to_menu_pressed() -> void:
	_play_click()
	confirm_new_game = false
	_refresh_all_ui()
	level_select_view.visible = false
	settings_modal.visible = false
	main_view.visible = true


func _on_settings_pressed() -> void:
	_play_click()
	confirm_new_game = false
	confirm_reset = false
	_refresh_all_ui()
	settings_modal.visible = true


func _on_toggle_music_pressed() -> void:
	_play_click()
	is_music_muted = not is_music_muted
	GAME_PROGRESS.music_muted = is_music_muted
	GAME_PROGRESS.save_game()
	if bgm_player:
		bgm_player.volume_db = -80.0 if is_music_muted else -5.0
	_refresh_all_ui()


func _on_toggle_skin_pressed() -> void:
	if not GAME_PROGRESS.skin_unlocked:
		return
	_play_click()
	GAME_PROGRESS.skin_equipped = not GAME_PROGRESS.skin_equipped
	PLAYER_SCRIPT.cat_skin_unlocked = GAME_PROGRESS.skin_equipped
	GAME_PROGRESS.save_game()
	_refresh_all_ui()


func _on_toggle_fullscreen_pressed() -> void:
	_play_click()
	GAME_PROGRESS.fullscreen = not GAME_PROGRESS.fullscreen
	GAME_PROGRESS.save_game()
	if DisplayServer.get_name() != "headless":
		if GAME_PROGRESS.fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	_refresh_all_ui()


func _on_volume_changed(val: float) -> void:
	GAME_PROGRESS.master_volume = val
	_apply_volume(val)


func _on_reset_progress_pressed() -> void:
	_play_click()
	if not confirm_reset:
		confirm_reset = true
		_refresh_all_ui()
		return
	confirm_reset = false
	GAME_PROGRESS.new_game()
	_refresh_all_ui()


func _on_catapult_pressed() -> void:
	if active_catcade_overlay != null or not GAME_PROGRESS.arcade_found:
		return
	_play_click()
	if bgm_player:
		bgm_player.stream_paused = true

	get_window().content_scale_size = Vector2i(640, 360)
	main_view.visible = false
	level_select_view.visible = false
	settings_modal.visible = false

	var catcade = CATCADE_SCENE.instantiate()
	catcade.name = "CatcadeMain"
	catcade.exited_to_game.connect(_on_catcade_closed)
	if catcade.has_signal("minigame_completed"):
		catcade.minigame_completed.connect(func(_score: int) -> void:
			GAME_PROGRESS.unlock_skin()
			_refresh_all_ui()
		)

	var overlay := CanvasLayer.new()
	overlay.name = "CatcadeOverlay"
	overlay.layer = 100
	overlay.add_child(catcade)
	add_child(overlay)
	active_catcade_overlay = overlay


func _on_catcade_closed() -> void:
	if active_catcade_overlay and is_instance_valid(active_catcade_overlay):
		active_catcade_overlay.queue_free()
	active_catcade_overlay = null

	get_window().content_scale_size = Vector2i(1280, 720)
	main_view.visible = true
	level_select_view.visible = false
	settings_modal.visible = false
	_refresh_all_ui()

	if bgm_player:
		bgm_player.stream_paused = false
		if DisplayServer.get_name() != "headless" and not bgm_player.playing and not is_music_muted:
			bgm_player.play()


func _on_quit_pressed() -> void:
	_play_click()
	GAME_PROGRESS.save_game()
	get_tree().quit(0)


func _input(event: InputEvent) -> void:
	if active_catcade_overlay != null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode if event.keycode != 0 else event.physical_keycode
		if k == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if settings_modal and settings_modal.visible:
				_play_click()
				confirm_reset = false
				GAME_PROGRESS.save_game()
				settings_modal.visible = false
			elif level_select_view and level_select_view.visible:
				_on_back_to_menu_pressed()
			else:
				_on_quit_pressed()
