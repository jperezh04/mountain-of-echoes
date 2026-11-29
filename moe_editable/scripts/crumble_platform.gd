@tool
class_name CrumblePlatform
extends StaticBody2D
## Plataforma de hielo frágil: al pisarla vibra brevemente, se quiebra en fragmentos
## y se regenera tras unos segundos. Se restaura al reaparecer el jugador.

enum State { SOLID, SHAKING, BROKEN }

@export var platform_width := 80.0:
	set(value):
		platform_width = maxf(32.0, value)
		_sync_shapes()
		queue_redraw()

@export var shake_duration := 0.55
@export var respawn_duration := 2.6

var state := State.SOLID
var timer := 0.0
var shake_offset := Vector2.ZERO
var _shards: Array[Dictionary] = []
var shake_speed_multiplier := 1.0  # Castigo speed_rush en Nivel 3: tiembla y cae más rápido


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_sync_shapes()
	var detector := get_node_or_null("TopDetector") as Area2D
	if detector and not Engine.is_editor_hint():
		detector.collision_layer = 0
		detector.collision_mask = 2
		if not detector.body_entered.is_connected(_on_top_entered):
			detector.body_entered.connect(_on_top_entered)


func _sync_shapes() -> void:
	var body_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if body_shape:
		var rect := RectangleShape2D.new()
		rect.size = Vector2(platform_width, 16.0)
		body_shape.shape = rect
	var det_shape := get_node_or_null("TopDetector/CollisionShape2D") as CollisionShape2D
	if det_shape:
		var trect := RectangleShape2D.new()
		trect.size = Vector2(platform_width - 4.0, 8.0)
		det_shape.shape = trect
		det_shape.position = Vector2(0.0, -10.0)


func _on_top_entered(body: Node2D) -> void:
	if state != State.SOLID:
		return
	if body.name == "Player" or body is CharacterBody2D:
		state = State.SHAKING
		timer = maxf(0.18, shake_duration * shake_speed_multiplier)


func reset_platform() -> void:
	state = State.SOLID
	timer = 0.0
	shake_offset = Vector2.ZERO
	_shards.clear()
	collision_layer = 1
	queue_redraw()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	if state == State.SHAKING:
		timer -= delta
		var intensity := 2.4 + 2.2 * (1.0 - clampf(timer / maxf(0.05, shake_duration), 0.0, 1.0))
		shake_offset = Vector2(randf_range(-intensity, intensity), randf_range(-1.2, 1.2))
		if timer <= 0.0:
			_break_platform()
		queue_redraw()
	elif state == State.BROKEN:
		timer -= delta
		for s in _shards:
			s["vel"] = (s["vel"] as Vector2) + Vector2(0.0, 520.0 * delta)
			s["pos"] = (s["pos"] as Vector2) + (s["vel"] as Vector2) * delta
			s["alpha"] = maxf(0.0, float(s["alpha"]) - delta * 1.15)
		if timer <= 0.0:
			reset_platform()
		else:
			queue_redraw()


func _break_platform() -> void:
	state = State.BROKEN
	timer = respawn_duration
	shake_offset = Vector2.ZERO
	collision_layer = 0
	_shards.clear()
	var count := maxi(4, int(platform_width / 16.0))
	for i in range(count):
		var sx := lerpf(-platform_width * 0.44, platform_width * 0.44, float(i) / float(maxi(1, count - 1)))
		_shards.append({
			"pos": Vector2(sx, 0.0),
			"vel": Vector2(randf_range(-38.0, 38.0), randf_range(-40.0, 20.0)),
			"size": Vector2(randf_range(7.0, 12.0), randf_range(6.0, 10.0)),
			"alpha": 0.95,
		})


func _draw() -> void:
	var half_w := platform_width * 0.5
	if state == State.BROKEN:
		# Silueta tenue mostrando dónde volverá a cristalizarse
		var reform := clampf(1.0 - timer / maxf(0.1, respawn_duration), 0.0, 1.0)
		draw_rect(Rect2(-half_w, -8.0, platform_width, 16.0), Color(0.55, 0.90, 1.0, 0.08 + 0.18 * reform), false, 1.2)
		for s in _shards:
			var a := float(s["alpha"])
			if a > 0.02:
				var p := s["pos"] as Vector2
				var sz := s["size"] as Vector2
				draw_rect(Rect2(p - sz * 0.5, sz), Color(0.72, 0.93, 1.0, a))
		return

	var off := shake_offset
	var base_rect := Rect2(-half_w + off.x, -8.0 + off.y, platform_width, 16.0)
	var body_col := Color(0.42, 0.72, 0.88, 0.96) if state == State.SOLID else Color(0.76, 0.94, 1.0, 1.0)
	var top_col := Color(0.86, 0.98, 1.0, 1.0)
	var under_col := Color(0.19, 0.34, 0.50, 0.95)

	draw_rect(base_rect, body_col)
	draw_rect(Rect2(base_rect.position.x, base_rect.position.y, platform_width, 4.0), top_col)
	draw_rect(Rect2(base_rect.position.x, base_rect.position.y + 12.0, platform_width, 4.0), under_col)
	draw_rect(base_rect, Color(0.14, 0.25, 0.38, 0.9), false, 1.2)

	# Grietas visibles (se iluminan al temblar)
	var crack_col := Color(0.95, 1.0, 1.0, 0.95) if state == State.SHAKING else Color(0.18, 0.38, 0.54, 0.65)
	var segments := maxi(2, int(platform_width / 24.0))
	for i in range(segments):
		var cx := lerpf(-half_w + 14.0, half_w - 14.0, float(i) / float(maxi(1, segments - 1))) + off.x
		draw_line(Vector2(cx, -5.0 + off.y), Vector2(cx - 4.0, 1.0 + off.y), crack_col, 1.4)
		draw_line(Vector2(cx - 4.0, 1.0 + off.y), Vector2(cx + 3.0, 7.0 + off.y), crack_col, 1.4)
