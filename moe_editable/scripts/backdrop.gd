@tool
extends Node2D
## Fondo de montaña con 3 atmósferas dedicadas y cielo enriquecido:
## - "dusk_pass" (Nivel 01): atardecer glaciar con dithering, primeras estrellas, luna y nieve.
## - "starlit_summit" (Nivel 03): cielo nocturno de alta cumbre con estrellas centelleantes,
##   constelación del Arpa, aurora boreal animada y luna brillante.
## - "avalanche_escape" (Nivel 04): cielo tormentoso rompiéndose al amanecer con nubes veloces,
##   resplandor dorado en el horizonte, chispas de escarcha y destellos de derrumbe.

@export_enum("dusk_pass", "starlit_summit", "avalanche_escape") var sky_theme := "dusk_pass":
	set(value):
		sky_theme = value
		queue_redraw()

var camera_x := 0.0
var elapsed := 0.0
var wind_factor := 1.0
var flash_alpha := 0.0

var flakes: Array[Vector3] = []
var stars: Array[Vector4] = [] # x, y, size, phase


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2048
	flakes.clear()
	for _i in range(90):
		flakes.append(Vector3(rng.randf_range(0.0, 860.0), rng.randf_range(0.0, 450.0), rng.randf_range(0.45, 1.75)))
	stars.clear()
	for _i in range(115):
		stars.append(Vector4(
			rng.randf_range(6.0, 794.0),
			rng.randf_range(6.0, 238.0),
			rng.randf_range(1.0, 2.5),
			rng.randf_range(0.0, TAU)
		))


func trigger_lightning(intensity: float = 0.45) -> void:
	flash_alpha = maxf(flash_alpha, intensity)


func _process(delta: float) -> void:
	elapsed += delta
	if flash_alpha > 0.0:
		flash_alpha = maxf(0.0, flash_alpha - delta * 1.9)
	queue_redraw()


func _draw() -> void:
	var sky_top := Color("0c1830")
	var sky_mid := Color("203c5c")
	var sky_bot := Color("567c91")
	var moon_pos := Vector2(648, 78)
	var moon_radius := 28.0
	var moon_col := Color("d6f0f5")
	var mtn_cols: PackedColorArray = PackedColorArray([Color("274460"), Color("325872"), Color("1e3d56")])
	var snow_cap := Color("b4d0df")
	var star_visibility := 0.55

	match sky_theme:
		"starlit_summit":
			sky_top = Color("050714")
			sky_mid = Color("0e1836")
			sky_bot = Color("274569")
			moon_pos = Vector2(620, 74)
			moon_radius = 34.0
			moon_col = Color("e8f6ff")
			mtn_cols = PackedColorArray([Color("142442"), Color("1c3354"), Color("10223c")])
			snow_cap = Color("a2c8e8")
			star_visibility = 1.0
		"avalanche_escape":
			sky_top = Color("16122c")
			sky_mid = Color("442c4c")
			sky_bot = Color("d88254")
			moon_pos = Vector2(664, 152)
			moon_radius = 44.0
			moon_col = Color("ffe09e")
			mtn_cols = PackedColorArray([Color("2a223d"), Color("3a2f4f"), Color("221c33")])
			snow_cap = Color("f0c4a8")
			star_visibility = 0.35

	# 1. Cielo en bandas suaves con ligero dithering pixelado
	for y in range(0, 450, 5):
		var t := float(y) / 450.0
		var col := sky_top.lerp(sky_mid, clampf(t * 1.65, 0.0, 1.0)) if t < 0.55 else sky_mid.lerp(sky_bot, clampf((t - 0.55) / 0.45, 0.0, 1.0))
		draw_rect(Rect2(0, y, 800, 5), col)

	# 2. Estrellas centelleantes
	if star_visibility > 0.05:
		for s in stars:
			var sx := fposmod(s.x - camera_x * 0.012, 800.0)
			var sy := s.y
			var height_fade := clampf(1.0 - (sy / 250.0), 0.12, 1.0)
			var twinkle := 0.45 + 0.55 * sin(elapsed * (1.8 + s.z * 0.7) + s.w)
			var alpha := star_visibility * height_fade * twinkle
			var scol := Color(0.86, 0.94, 1.0, alpha) if int(s.w * 10.0) % 5 != 0 else Color(1.0, 0.92, 0.72, alpha)
			draw_rect(Rect2(sx, sy, s.z, s.z), scol)
			if s.z > 2.15 and twinkle > 0.75:
				draw_line(Vector2(sx - 2.0, sy + 1.0), Vector2(sx + 4.0, sy + 1.0), Color(scol.r, scol.g, scol.b, alpha * 0.55), 1.0)
				draw_line(Vector2(sx + 1.0, sy - 2.0), Vector2(sx + 1.0, sy + 4.0), Color(scol.r, scol.g, scol.b, alpha * 0.55), 1.0)

	# 3. Aurora boreal & Constelación del Arpa en la Cumbre (Nivel 3)
	if sky_theme == "starlit_summit":
		_draw_aurora()
		_draw_harp_constellation()

	# 4. Sol / Luna con halos atmosféricos
	draw_circle(moon_pos, moon_radius * 2.1, Color(moon_col.r, moon_col.g, moon_col.b, 0.06))
	draw_circle(moon_pos, moon_radius * 1.45, Color(moon_col.r, moon_col.g, moon_col.b, 0.12))
	draw_circle(moon_pos, moon_radius, moon_col)

	# 5. Cordilleras en 3 capas de paralaje
	for layer in range(3):
		var spacing := 245.0 - layer * 25.0
		var offset := fposmod(camera_x * (0.06 + layer * 0.055), spacing)
		for i in range(-1, 6):
			var x := i * spacing - offset
			var peak := 96.0 + layer * 64.0 + sin(float(i) * 8.0 + float(layer)) * 34.0
			var base := 386.0 + layer * 52.0
			draw_colored_polygon(
				PackedVector2Array([Vector2(x - 132.0, base), Vector2(x + 70.0, peak), Vector2(x + 272.0, base)]),
				mtn_cols[layer]
			)
			draw_colored_polygon(
				PackedVector2Array([
					Vector2(x + 70.0, peak),
					Vector2(x + 115.0, peak + 65.0),
					Vector2(x + 84.0, peak + 49.0),
					Vector2(x + 61.0, peak + 64.0),
					Vector2(x + 26.0, peak + 67.0),
				]),
				snow_cap.darkened(layer * 0.18)
			)

	# 6. Bandas de nubes suaves
	var cloud_speed := 16.0 if sky_theme == "avalanche_escape" else 4.0
	var cloud_col := Color(1.0, 0.80, 0.65, 0.14) if sky_theme == "avalanche_escape" else Color(0.75, 0.93, 1.0, 0.07)
	for i in range(5):
		var cx := fposmod(float(i) * 235.0 - elapsed * cloud_speed * wind_factor - camera_x * 0.04, 1080.0) - 220.0
		draw_rect(Rect2(cx, 104.0 + i * 44.0, 240.0, 3.0), cloud_col)

	# 7. Nieve / ventisca
	var snow_speed_x := 46.0 if sky_theme == "avalanche_escape" else 14.0
	var snow_col := Color(0.95, 0.96, 1.0, 0.68) if sky_theme == "avalanche_escape" else Color(0.85, 0.96, 1.0, 0.52)
	for flake in flakes:
		var x := fposmod(flake.x + elapsed * snow_speed_x * flake.z * wind_factor - camera_x * 0.08, 820.0) - 10.0
		var y := fposmod(flake.y + elapsed * 24.0 * flake.z * (0.8 + 0.25 * wind_factor), 450.0)
		draw_rect(Rect2(x, y, flake.z * 2.0, flake.z * 2.0), snow_col)

	# 8. Relámpago / destello de avalancha
	if flash_alpha > 0.01:
		draw_rect(Rect2(0, 0, 800, 450), Color(0.92, 0.96, 1.0, flash_alpha))


func _draw_aurora() -> void:
	for band in range(2):
		var base_y := 58.0 + float(band) * 34.0
		var col_main := Color(0.22, 0.92, 0.84, 0.12) if band == 0 else Color(0.62, 0.42, 0.98, 0.10)
		for seg in range(0, 800, 20):
			var wave := sin(float(seg) * 0.014 + elapsed * (0.65 + float(band) * 0.25) + float(band) * 2.1) * 18.0
			var h := 26.0 + sin(float(seg) * 0.022 - elapsed * 0.9) * 10.0
			draw_rect(Rect2(float(seg), base_y + wave, 22.0, h), col_main)


func _draw_harp_constellation() -> void:
	# Constelación sutil del Arpa de Abel en el cuadrante superior izquierdo
	var offset_x := -fposmod(camera_x * 0.008, 60.0)
	var pts: Array[Vector2] = [
		Vector2(170.0 + offset_x, 42.0),
		Vector2(198.0 + offset_x, 96.0),
		Vector2(246.0 + offset_x, 82.0),
		Vector2(228.0 + offset_x, 34.0),
		Vector2(170.0 + offset_x, 42.0),
	]
	var line_col := Color(0.64, 0.88, 1.0, 0.20)
	for i in range(pts.size() - 1):
		draw_line(pts[i], pts[i + 1], line_col, 1.0)
	# Dos "cuerdas" tenues
	draw_line(Vector2(196.0 + offset_x, 40.0), Vector2(212.0 + offset_x, 90.0), Color(1.0, 0.88, 0.52, 0.18), 1.0)
	draw_line(Vector2(214.0 + offset_x, 37.0), Vector2(228.0 + offset_x, 86.0), Color(1.0, 0.88, 0.52, 0.18), 1.0)
	for i in range(4):
		var pulse := 0.72 + 0.28 * sin(elapsed * 2.5 + float(i))
		draw_circle(pts[i], 2.2, Color(0.95, 0.97, 1.0, pulse))
