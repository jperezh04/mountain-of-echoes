@tool
class_name EnvZone
extends Area2D
## Zona ambiental modular del Paso y la Cumbre:
## - "ice": superficie de escarcha resbaladiza (reduce fricción / aceleración)
## - "wind": ráfaga de montaña horizontal (continua o por ciclos con aviso visual)
## - "updraft": corriente ascendente que eleva al jugador a repisas altas

@export_enum("ice", "wind", "updraft") var zone_kind := "ice":
	set(value):
		zone_kind = value
		_sync_shape()
		queue_redraw()

@export var zone_size := Vector2(160.0, 32.0):
	set(value):
		zone_size = Vector2(maxf(16.0, value.x), maxf(12.0, value.y))
		_sync_shape()
		queue_redraw()

## Factor de tracción sobre hielo (1.0 = normal, 0.22 = muy resbaladizo).
@export_range(0.08, 1.0) var slip_scale := 0.22
## Empuje horizontal en px/s para zonas de viento (negativo = viento en contra hacia la izquierda).
@export var wind_strength := -120.0
## Ciclo de ráfagas en segundos (0 = viento constante).
@export var gust_period := 3.8
## Proporción del ciclo en que la ráfaga sopla con fuerza.
@export_range(0.2, 1.0) var gust_duty := 0.55
@export var gust_phase := 0.0
## Velocidad objetivo de elevación en corrientes ascendentes.
@export var lift_speed := 355.0

var _bodies: Array[Node2D] = []
var _clock := 0.0
var _gust_factor := 1.0

# Modificadores dinámicos inyectados por el Director IA de Hábitos del escenario
var ai_slip_mult := 1.0      # < 1.0 hace el hielo más resbaladizo; > 1.0 da más agarre
var ai_wind_mult := 1.0      # > 1.0 amplifica el viento en contra; < 1.0 lo calma
var ai_gust_speed := 1.0     # > 1.0 acelera la frecuencia de ráfagas
var ai_lift_mult := 1.0      # < 1.0 debilita ligeramente corrientes ascendentes
var ai_alert_tint := Color(0.0, 0.0, 0.0, 0.0) ## Tinte sutil cuando la IA altera esta zona


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false
	_sync_shape()
	if not Engine.is_editor_hint():
		if not body_entered.is_connected(_on_body_entered):
			body_entered.connect(_on_body_entered)
		if not body_exited.is_connected(_on_body_exited):
			body_exited.connect(_on_body_exited)


func _sync_shape() -> void:
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null:
		return
	var rect := shape_node.shape as RectangleShape2D
	if rect == null:
		rect = RectangleShape2D.new()
		shape_node.shape = rect
	else:
		rect = rect.duplicate() as RectangleShape2D
		shape_node.shape = rect
	rect.size = zone_size


func _physics_process(delta: float) -> void:
	_clock += delta * (ai_gust_speed if zone_kind == "wind" else 1.0)
	if zone_kind == "wind":
		if gust_period > 0.1:
			var phase := fposmod(_clock + gust_phase, gust_period) / gust_period
			if phase < gust_duty:
				var edge := minf(phase / 0.12, (gust_duty - phase) / 0.12)
				_gust_factor = clampf(edge, 0.0, 1.0)
			else:
				# Brisa suave de aviso antes de la próxima ráfaga
				var calm := (phase - gust_duty) / maxf(0.01, 1.0 - gust_duty)
				_gust_factor = 0.15 if calm > 0.72 else 0.0
		else:
			_gust_factor = 1.0
	else:
		_gust_factor = 1.0

	if not Engine.is_editor_hint():
		var effect := _current_effect()
		for i in range(_bodies.size() - 1, -1, -1):
			var b := _bodies[i]
			if not is_instance_valid(b):
				_bodies.remove_at(i)
				continue
			if b.has_method("set_env_effect"):
				b.set_env_effect(get_instance_id(), effect)

	queue_redraw()


func _current_effect() -> Dictionary:
	match zone_kind:
		"ice":
			return {"slip": clampf(slip_scale * ai_slip_mult, 0.10, 1.0), "wind": 0.0, "lift": 0.0}
		"wind":
			# Solo amplificamos el viento en contra (negativo); si es de cola lo dejamos justo
			var w_mult := ai_wind_mult if wind_strength < 0.0 else (1.0 if ai_wind_mult >= 1.0 else ai_wind_mult)
			return {"slip": 1.0, "wind": wind_strength * w_mult * _gust_factor, "lift": 0.0}
		"updraft":
			return {"slip": 1.0, "wind": 0.0, "lift": maxf(295.0, lift_speed * ai_lift_mult)}
	return {}


func reset_ai_modifiers() -> void:
	ai_slip_mult = 1.0
	ai_wind_mult = 1.0
	ai_gust_speed = 1.0
	ai_lift_mult = 1.0
	ai_alert_tint = Color(0.0, 0.0, 0.0, 0.0)


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("set_env_effect"):
		if not _bodies.has(body):
			_bodies.append(body)
		body.set_env_effect(get_instance_id(), _current_effect())


func _on_body_exited(body: Node2D) -> void:
	_bodies.erase(body)
	if is_instance_valid(body) and body.has_method("clear_env_effect"):
		body.clear_env_effect(get_instance_id())


func _draw() -> void:
	var half := zone_size * 0.5
	var rect := Rect2(-half, zone_size)

	match zone_kind:
		"ice":
			# Capa cristalina helada apoyada sobre el terreno
			draw_rect(Rect2(-half.x, half.y - 7.0, zone_size.x, 7.0), Color(0.55, 0.90, 1.0, 0.42))
			draw_line(Vector2(-half.x, half.y - 6.0), Vector2(half.x, half.y - 6.0), Color(0.84, 0.98, 1.0, 0.85), 2.0)
			var count := maxi(3, int(zone_size.x / 26.0))
			for i in range(count):
				var t := (float(i) + 0.5) / float(count)
				var sx := lerpf(-half.x + 8.0, half.x - 8.0, t)
				var twinkle := 0.35 + 0.45 * absf(sin(_clock * 2.4 + float(i) * 1.7))
				draw_line(Vector2(sx - 5.0, half.y - 3.0), Vector2(sx + 4.0, half.y - 6.0), Color(0.92, 0.99, 1.0, twinkle), 1.5)
				if i % 2 == 0:
					draw_circle(Vector2(sx, half.y - 9.0 - fposmod(_clock * 8.0 + float(i) * 5.0, 10.0)), 1.3, Color(0.75, 0.96, 1.0, twinkle * 0.7))

		"wind":
			var dir := signf(wind_strength) if absf(wind_strength) > 1.0 else -1.0
			var alpha_bg := 0.04 + 0.10 * _gust_factor
			draw_rect(rect, Color(0.62, 0.88, 1.0, alpha_bg))
			var lines := maxi(4, int(zone_size.y / 22.0))
			var speed_vis := (48.0 + 170.0 * _gust_factor) * dir
			for i in range(lines):
				var ly := lerpf(-half.y + 10.0, half.y - 10.0, float(i) / float(maxi(1, lines - 1)))
				var span := zone_size.x
				var offset := fposmod(float(i) * 53.0 + _clock * speed_vis, span)
				var x0 := -half.x + offset
				var seg := 24.0 + 26.0 * _gust_factor
				var x1 := clampf(x0 + seg * dir, -half.x, half.x)
				var col := Color(0.78, 0.95, 1.0, 0.16 + 0.52 * _gust_factor)
				draw_line(Vector2(x0, ly), Vector2(x1, ly), col, 1.5 + _gust_factor)
			# Pequeños galones direccionales
			var chev_alpha := 0.22 + 0.50 * _gust_factor
			var chev_col := Color(0.84, 0.97, 1.0, chev_alpha)
			for c in range(2):
				var cx := lerpf(-half.x * 0.45, half.x * 0.45, float(c))
				draw_line(Vector2(cx - 5.0 * dir, -6.0), Vector2(cx + 4.0 * dir, 0.0), chev_col, 1.6)
				draw_line(Vector2(cx - 5.0 * dir, 6.0), Vector2(cx + 4.0 * dir, 0.0), chev_col, 1.6)

		"updraft":
			# Columna térmica ascendente de color cian luminoso
			draw_rect(rect, Color(0.32, 0.88, 0.98, 0.09))
			draw_line(Vector2(-half.x, half.y), Vector2(half.x, half.y), Color(0.55, 0.96, 1.0, 0.72), 2.5)
			var streams := maxi(3, int(zone_size.x / 16.0))
			for i in range(streams):
				var sx := lerpf(-half.x + 8.0, half.x - 8.0, float(i) / float(maxi(1, streams - 1)))
				var rise := fposmod(_clock * 125.0 + float(i) * 37.0, zone_size.y)
				var y_bot := half.y - rise
				var y_top := maxf(-half.y, y_bot - 28.0)
				var fade := clampf(1.0 - absf((y_bot + y_top) * 0.5) / maxf(1.0, half.y), 0.15, 1.0)
				var wave := sin(_clock * 5.0 + float(i) * 1.4) * 2.5
				draw_line(Vector2(sx + wave, y_bot), Vector2(sx - wave, y_top), Color(0.68, 0.98, 1.0, 0.58 * fade), 2.0)
			# Flechas suaves indicando ascenso
			for a in range(2):
				var ay := lerpf(half.y * 0.35, -half.y * 0.35, float(a)) - fposmod(_clock * 32.0, 16.0) + 8.0
				draw_line(Vector2(-7.0, ay + 4.0), Vector2(0.0, ay - 4.0), Color(0.76, 0.99, 1.0, 0.55), 1.6)
				draw_line(Vector2(7.0, ay + 4.0), Vector2(0.0, ay - 4.0), Color(0.76, 0.99, 1.0, 0.55), 1.6)

	if ai_alert_tint.a > 0.01:
		draw_rect(rect, ai_alert_tint)
	if Engine.is_editor_hint():
		draw_rect(rect, Color(0.45, 0.95, 1.0, 0.65), false, 1.0)
