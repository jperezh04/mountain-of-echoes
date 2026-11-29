@tool
extends Node2D
## Fondo atmosférico de montaña en múltiples planos de paralaje:
## - "dusk_pass" (Nivel 01): atardecer glaciar con dithering, primeras estrellas, luna con cráteres,
##   siluetas de pinos lejanos, neblina de valle y nieve en 2 profundidades.
## - "starlit_summit" (Nivel 03): cielo nocturno de alta cumbre con estrellas fugaces,
##   constelación del Arpa, cortinas verticales de aurora boreal y picos helados.
## - "avalanche_escape" (Nivel 04): amanecer tormentoso rompiéndose sobre la cordillera,
##   nubes veloces con bordes dorados, relámpagos y ventisca intensa.

@export_enum("dusk_pass", "starlit_summit", "avalanche_escape") var sky_theme := "dusk_pass":
	set(value):
		sky_theme = value
		queue_redraw()

var camera_x := 0.0
var elapsed := 0.0
var wind_factor := 1.0
var flash_alpha := 0.0

var flakes_far: Array[Vector3] = []
var flakes_near: Array[Vector3] = []
var stars: Array[Vector4] = [] # x, y, size, phase
var shooting_timer := 4.0
var shooting_active := false
var shooting_pos := Vector2.ZERO
var shooting_vel := Vector2.ZERO
var shooting_life := 0.0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2048
	flakes_far.clear()
	flakes_near.clear()
	for _i in range(55):
		flakes_far.append(Vector3(rng.randf_range(0.0, 860.0), rng.randf_range(0.0, 450.0), rng.randf_range(0.5, 1.0)))
	for _i in range(50):
		flakes_near.append(Vector3(rng.randf_range(0.0, 860.0), rng.randf_range(0.0, 450.0), rng.randf_range(1.1, 2.0)))
	stars.clear()
	for _i in range(135):
		stars.append(Vector4(
			rng.randf_range(6.0, 794.0),
			rng.randf_range(4.0, 236.0),
			rng.randf_range(1.0, 2.5),
			rng.randf_range(0.0, TAU)
		))


func trigger_lightning(intensity: float = 0.45) -> void:
	flash_alpha = maxf(flash_alpha, intensity)


func _process(delta: float) -> void:
	elapsed += delta
	if flash_alpha > 0.0:
		flash_alpha = maxf(0.0, flash_alpha - delta * 1.9)

	# Estrellas fugaces suaves en la Cumbre estrellada
	if sky_theme == "starlit_summit":
		if shooting_active:
			shooting_pos += shooting_vel * delta
			shooting_life -= delta
			if shooting_life <= 0.0:
				shooting_active = false
		else:
			shooting_timer -= delta
			if shooting_timer <= 0.0:
				shooting_timer = randf_range(4.5, 8.5)
				shooting_active = true
				shooting_pos = Vector2(randf_range(180.0, 740.0), randf_range(14.0, 96.0))
				shooting_vel = Vector2(randf_range(-260.0, -180.0), randf_range(65.0, 115.0))
				shooting_life = 0.65

	queue_redraw()


func _draw() -> void:
	var sky_top := Color("0b162c")
	var sky_mid := Color("1f3c5e")
	var sky_bot := Color("5b8399")
	var moon_pos := Vector2(648, 78)
	var moon_radius := 28.0
	var moon_col := Color("ddf4f8")
	var mtn_cols: PackedColorArray = PackedColorArray([Color("233f5b"), Color("2f5570"), Color("1b3750")])
	var snow_cap := Color("bed7e5")
	var mist_col := Color(0.55, 0.78, 0.90, 0.14)
	var star_visibility := 0.58

	match sky_theme:
		"starlit_summit":
			sky_top = Color("040612")
			sky_mid = Color("0d1736")
			sky_bot = Color("26466d")
			moon_pos = Vector2(620, 74)
			moon_radius = 34.0
			moon_col = Color("eef7ff")
			mtn_cols = PackedColorArray([Color("12223f"), Color("1a3254"), Color("0e1f38")])
			snow_cap = Color("a9cef0")
			mist_col = Color(0.32, 0.62, 0.88, 0.14)
			star_visibility = 1.0
		"avalanche_escape":
			sky_top = Color("15102a")
			sky_mid = Color("4a2d4e")
			sky_bot = Color("e08552")
			moon_pos = Vector2(664, 150)
			moon_radius = 46.0
			moon_col = Color("ffe4a4")
			mtn_cols = PackedColorArray([Color("28203c"), Color("3a2d4e"), Color("1f1930")])
			snow_cap = Color("f6c8aa")
			mist_col = Color(0.95, 0.64, 0.45, 0.15)
			star_visibility = 0.36

	# 1. Cielo degradado en bandas nítidas con sutil transición pixel-art
	for y in range(0, 450, 6):
		var t := float(y) / 450.0
		var col := sky_top.lerp(sky_mid, clampf(t * 1.65, 0.0, 1.0)) if t < 0.55 else sky_mid.lerp(sky_bot, clampf((t - 0.55) / 0.45, 0.0, 1.0))
		draw_rect(Rect2(0, y, 800, 6), col)

	# 2. Estrellas centelleantes + estrella fugaz
	if star_visibility > 0.05:
		for s in stars:
			var sx := fposmod(s.x - camera_x * 0.012, 800.0)
			var sy := s.y
			var height_fade := clampf(1.0 - (sy / 245.0), 0.12, 1.0)
			var twinkle := 0.42 + 0.58 * sin(elapsed * (1.8 + s.z * 0.7) + s.w)
			var alpha := star_visibility * height_fade * twinkle
			var scol := Color(0.88, 0.95, 1.0, alpha) if int(s.w * 10.0) % 5 != 0 else Color(1.0, 0.92, 0.72, alpha)
			draw_rect(Rect2(sx, sy, s.z, s.z), scol)
			if s.z > 2.15 and twinkle > 0.76:
				draw_line(Vector2(sx - 2.5, sy + 1.0), Vector2(sx + 4.5, sy + 1.0), Color(scol.r, scol.g, scol.b, alpha * 0.55), 1.0)
				draw_line(Vector2(sx + 1.0, sy - 2.5), Vector2(sx + 1.0, sy + 4.5), Color(scol.r, scol.g, scol.b, alpha * 0.55), 1.0)

	if shooting_active and sky_theme == "starlit_summit":
		var a_s := clampf(shooting_life / 0.65, 0.0, 1.0)
		var tail := shooting_pos - shooting_vel.normalized() * 44.0
		draw_line(tail, shooting_pos, Color(0.82, 0.96, 1.0, a_s * 0.72), 1.8)
		draw_circle(shooting_pos, 2.2, Color(1.0, 1.0, 1.0, a_s))

	# 3. Cortinas de Aurora Boreal y Constelación del Arpa en la Cumbre
	if sky_theme == "starlit_summit":
		_draw_aurora_curtains()
		_draw_harp_constellation()

	# 4. Sol / Luna con halos volumétricos y cráteres sutiles
	draw_circle(moon_pos, moon_radius * 2.4, Color(moon_col.r, moon_col.g, moon_col.b, 0.045))
	draw_circle(moon_pos, moon_radius * 1.65, Color(moon_col.r, moon_col.g, moon_col.b, 0.095))
	draw_circle(moon_pos, moon_radius * 1.22, Color(moon_col.r, moon_col.g, moon_col.b, 0.16))
	draw_circle(moon_pos, moon_radius, moon_col)
	if sky_theme != "avalanche_escape":
		# Cráteres suaves que dan profundidad a la luna
		var crater_col := moon_col.darkened(0.11)
		draw_circle(moon_pos + Vector2(-8, -5), moon_radius * 0.22, crater_col)
		draw_circle(moon_pos + Vector2(9, 6), moon_radius * 0.16, crater_col)
		draw_circle(moon_pos + Vector2(-3, 10), moon_radius * 0.12, crater_col)

	# 5. Nubes altas detrás de los picos
	var cloud_speed := 22.0 if sky_theme == "avalanche_escape" else 4.5
	var cloud_col := Color(1.0, 0.78, 0.56, 0.18) if sky_theme == "avalanche_escape" else Color(0.75, 0.93, 1.0, 0.09)
	for i in range(6):
		var cx := fposmod(float(i) * 210.0 - elapsed * cloud_speed * wind_factor - camera_x * 0.035, 1140.0) - 240.0
		var cy := 96.0 + float(i) * 34.0
		draw_rect(Rect2(cx, cy, 210.0, 6.0), cloud_col)
		draw_rect(Rect2(cx + 28.0, cy - 4.0, 130.0, 4.0), Color(cloud_col.r, cloud_col.g, cloud_col.b, cloud_col.a * 0.7))

	# 6. Cordilleras en 3 capas de paralaje con neblina atmosférica entre capas
	for layer in range(3):
		var spacing := 245.0 - layer * 25.0
		var offset := fposmod(camera_x * (0.055 + layer * 0.055), spacing)
		for i in range(-1, 6):
			var x := i * spacing - offset
			var peak := 94.0 + layer * 64.0 + sin(float(i) * 8.0 + float(layer)) * 34.0
			var base := 392.0 + layer * 48.0
			var base_col := mtn_cols[layer]
			# Cara principal y cara sombreada del pico (efecto volumen 3D)
			draw_colored_polygon(
				PackedVector2Array([Vector2(x - 134.0, base), Vector2(x + 70.0, peak), Vector2(x + 274.0, base)]),
				base_col
			)
			draw_colored_polygon(
				PackedVector2Array([Vector2(x - 134.0, base), Vector2(x + 70.0, peak), Vector2(x + 52.0, base)]),
				base_col.darkened(0.18)
			)
			draw_colored_polygon(
				PackedVector2Array([
					Vector2(x + 70.0, peak),
					Vector2(x + 116.0, peak + 64.0),
					Vector2(x + 84.0, peak + 48.0),
					Vector2(x + 61.0, peak + 63.0),
					Vector2(x + 26.0, peak + 66.0),
				]),
				snow_cap.darkened(layer * 0.16)
			)
		# Franja de neblina atmosférica separando cada plano de montaña
		draw_rect(Rect2(0, 290.0 + layer * 42.0, 800, 68.0), Color(mist_col.r, mist_col.g, mist_col.b, mist_col.a * (1.0 - layer * 0.18)))

	# 7. Silueta lejana de bosque de pinos en el fondo del valle
	var tree_spacing := 44.0
	var tree_off := fposmod(camera_x * 0.24, tree_spacing)
	var tree_col := mtn_cols[2].darkened(0.28)
	for i in range(-1, 21):
		var tx := float(i) * tree_spacing - tree_off
		var th := 28.0 + float((i * 17) % 18)
		var ty := 450.0
		draw_colored_polygon(PackedVector2Array([Vector2(tx - 14.0, ty), Vector2(tx, ty - th), Vector2(tx + 14.0, ty)]), tree_col)

	# 8. Nieve en 2 planos de profundidad
	var snow_speed_x := 52.0 if sky_theme == "avalanche_escape" else 14.0
	for flake in flakes_far:
		var x := fposmod(flake.x + elapsed * snow_speed_x * 0.55 * flake.z * wind_factor - camera_x * 0.05, 820.0) - 10.0
		var y := fposmod(flake.y + elapsed * 16.0 * flake.z, 450.0)
		draw_rect(Rect2(x, y, flake.z * 1.6, flake.z * 1.6), Color(0.84, 0.94, 1.0, 0.34))

	var near_col := Color(1.0, 0.92, 0.86, 0.72) if sky_theme == "avalanche_escape" else Color(0.90, 0.98, 1.0, 0.62)
	for flake in flakes_near:
		var x := fposmod(flake.x + elapsed * snow_speed_x * flake.z * wind_factor - camera_x * 0.11, 820.0) - 10.0
		var y := fposmod(flake.y + elapsed * 26.0 * flake.z * (0.8 + 0.25 * wind_factor), 450.0)
		var sz := flake.z * 1.8
		draw_rect(Rect2(x, y, sz, sz), near_col)

	# 9. Destello de relámpago / avalancha
	if flash_alpha > 0.01:
		draw_rect(Rect2(0, 0, 800, 450), Color(0.94, 0.97, 1.0, flash_alpha))


func _draw_aurora_curtains() -> void:
	# Cortinas verticales luminosas de aurora boreal (turquesa abajo -> violeta arriba)
	for seg in range(0, 800, 12):
		var fx := float(seg)
		var wave1 := sin(fx * 0.012 + elapsed * 0.75) * 20.0 + cos(fx * 0.025 - elapsed * 0.5) * 8.0
		var base_y := 86.0 + wave1
		var ribbon_h := 54.0 + sin(fx * 0.018 + elapsed * 1.1) * 18.0
		var shimmer := 0.72 + 0.28 * sin(fx * 0.04 + elapsed * 2.2)
		# Base turquesa brillante
		draw_rect(Rect2(fx, base_y, 13.0, ribbon_h * 0.34), Color(0.18, 0.96, 0.82, 0.15 * shimmer))
		# Centro esmeralda-cian
		draw_rect(Rect2(fx, base_y - ribbon_h * 0.36, 13.0, ribbon_h * 0.40), Color(0.24, 0.78, 0.95, 0.11 * shimmer))
		# Borde superior violeta etéreo
		draw_rect(Rect2(fx, base_y - ribbon_h * 0.74, 13.0, ribbon_h * 0.38), Color(0.62, 0.38, 0.98, 0.075 * shimmer))


func _draw_harp_constellation() -> void:
	var offset_x := -fposmod(camera_x * 0.008, 60.0)
	var pts: Array[Vector2] = [
		Vector2(170.0 + offset_x, 42.0),
		Vector2(198.0 + offset_x, 96.0),
		Vector2(246.0 + offset_x, 82.0),
		Vector2(228.0 + offset_x, 34.0),
		Vector2(170.0 + offset_x, 42.0),
	]
	var line_col := Color(0.68, 0.92, 1.0, 0.26)
	for i in range(pts.size() - 1):
		draw_line(pts[i], pts[i + 1], line_col, 1.2)
	draw_line(Vector2(196.0 + offset_x, 40.0), Vector2(212.0 + offset_x, 90.0), Color(1.0, 0.90, 0.56, 0.24), 1.0)
	draw_line(Vector2(214.0 + offset_x, 37.0), Vector2(228.0 + offset_x, 86.0), Color(1.0, 0.90, 0.56, 0.24), 1.0)
	for i in range(4):
		var pulse := 0.72 + 0.28 * sin(elapsed * 2.5 + float(i))
		draw_circle(pts[i], 3.8, Color(0.60, 0.90, 1.0, 0.18 * pulse))
		draw_circle(pts[i], 2.2, Color(0.96, 0.98, 1.0, pulse))
