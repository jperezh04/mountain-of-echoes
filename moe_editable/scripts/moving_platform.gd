@tool
class_name MovingPlatform
extends AnimatableBody2D
## Plataforma glacial móvil con parada suave en ambos extremos.

@export var platform_width := 80.0:
	set(value):
		platform_width = maxf(32.0, value)
		_sync_shape()
		queue_redraw()

@export var travel_offset := Vector2(144.0, 0.0):
	set(value):
		travel_offset = value
		queue_redraw()

@export var travel_duration := 2.6
@export var pause_duration := 0.5
@export var phase_offset := 0.0

var origin := Vector2.ZERO
var _clock := 0.0
var ai_speed_mult := 1.0 ## Multiplicador dinámico del Director IA (acelera puentes en speed_rush)


func _ready() -> void:
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	origin = position
	_clock = phase_offset
	_sync_shape()


func _sync_shape() -> void:
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null:
		return
	var rect := RectangleShape2D.new()
	rect.size = Vector2(platform_width, 16.0)
	shape_node.shape = rect


func reset_platform() -> void:
	_clock = phase_offset
	position = origin


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_clock += delta * ai_speed_mult
	var half_cycle := maxf(0.2, travel_duration) + maxf(0.0, pause_duration)
	var cycle := half_cycle * 2.0
	var t := fposmod(_clock, cycle)
	var ratio := 0.0
	if t < travel_duration:
		ratio = _smoothstep(t / maxf(0.05, travel_duration))
	elif t < half_cycle:
		ratio = 1.0
	elif t < half_cycle + travel_duration:
		ratio = 1.0 - _smoothstep((t - half_cycle) / maxf(0.05, travel_duration))
	else:
		ratio = 0.0
	position = origin + travel_offset * ratio
	queue_redraw()


func _smoothstep(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


func _draw() -> void:
	var half_w := platform_width * 0.5
	# Riel guía sutil en juego y editor para leer al instante hacia dónde se mueve el puente
	if travel_offset.length() > 1.0:
		var start_l := Vector2.ZERO if Engine.is_editor_hint() else (origin - position)
		var end_l := start_l + travel_offset
		draw_line(start_l, end_l, Color(0.45, 0.92, 1.0, 0.22), 1.5)
		draw_circle(start_l, 3.0, Color(0.45, 0.92, 1.0, 0.42))
		draw_circle(end_l, 3.0, Color(0.45, 0.92, 1.0, 0.42))

	var rect := Rect2(-half_w, -8.0, platform_width, 16.0)
	draw_rect(rect, Color(0.16, 0.27, 0.42, 0.98))
	draw_rect(Rect2(-half_w, -8.0, platform_width, 4.0), Color(0.86, 0.97, 1.0, 1.0))
	draw_rect(Rect2(-half_w, 4.0, platform_width, 4.0), Color(0.09, 0.16, 0.27, 0.95))
	draw_rect(rect, Color(0.48, 0.92, 1.0, 0.90), false, 1.4)
	# Gema rúnica central pulsante (cambia a carmesí cuando la IA acelera la plataforma)
	var glow := 0.72 + 0.28 * sin(_clock * 5.0)
	var core_col := Color(1.0, 0.44, 0.48, glow) if ai_speed_mult > 1.08 else Color(0.50, 0.97, 1.0, glow)
	draw_circle(Vector2(0, 1), 9.0, Color(core_col.r, core_col.g, core_col.b, 0.22 * glow))
	draw_colored_polygon(
		PackedVector2Array([Vector2(0, -3), Vector2(6, 1), Vector2(0, 5), Vector2(-6, 1)]),
		core_col
	)
