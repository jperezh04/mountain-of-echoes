@tool
class_name AvalancheWall
extends Node2D
## Muro de Avalancha del Nivel 04 ("El Escape de la Montaña").
## Avanza desde la izquierda con rubber-banding justo para mantener tensión
## cinematográfica sin volverse injusto, sacude la cámara al acercarse y se detiene
## al borde del valle cuando el jugador logra escapar.

@export var base_speed := 166.0
@export var catchup_speed := 218.0
@export var mercy_speed := 152.0
@export var stop_x := 4800.0
@export var wall_top_y := -240.0
@export var wall_bottom_y := 660.0

var target: CharacterBody2D = null
var active := true
var clock := 0.0
var boulders: Array[Vector4] = [] # x_off, y, r, phase


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	boulders.clear()
	for _i in range(22):
		boulders.append(Vector4(
			rng.randf_range(-160.0, 26.0),
			rng.randf_range(wall_top_y + 40.0, wall_bottom_y - 40.0),
			rng.randf_range(12.0, 34.0),
			rng.randf_range(0.0, TAU)
		))


func reset_behind(target_x: float) -> void:
	global_position.x = minf(target_x, stop_x - 320.0)
	active = true
	queue_redraw()


func _physics_process(delta: float) -> void:
	clock += delta
	if Engine.is_editor_hint() or not active:
		queue_redraw()
		return
	if not is_instance_valid(target) or target.locked:
		queue_redraw()
		return

	if global_position.x >= stop_x:
		active = false
		queue_redraw()
		return

	var dist := target.global_position.x - global_position.x
	var spd := base_speed
	if dist > 360.0:
		spd = catchup_speed
	elif dist < 150.0:
		spd = mercy_speed

	global_position.x = minf(stop_x, global_position.x + spd * delta)

	# Temblor progresivo cuanto más cerca está la avalancha
	if dist < 240.0 and dist > 0.0 and target.has_method("shake_camera"):
		var intensity := lerpf(4.2, 0.9, clampf(dist / 240.0, 0.0, 1.0))
		target.shake_camera(intensity, 0.12)

	# Si la avalancha alcanza al jugador
	if target.global_position.x <= global_position.x + 14.0:
		target.take_hit(true)

	queue_redraw()


func distance_to_player() -> float:
	if not is_instance_valid(target):
		return 999.0
	return maxf(0.0, target.global_position.x - global_position.x)


func _draw() -> void:
	var h := wall_bottom_y - wall_top_y
	# Masa sólida blanca-azulada de la avalancha detrás del borde
	draw_rect(Rect2(-540.0, wall_top_y, 534.0, h), Color(0.84, 0.93, 0.99, 0.97))
	draw_rect(Rect2(-60.0, wall_top_y, 64.0, h), Color(0.95, 0.98, 1.0, 0.92))
	draw_rect(Rect2(0.0, wall_top_y, 38.0, h), Color(0.75, 0.90, 1.0, 0.28))

	# Olas rodantes de nieve y rocas en el frente de la avalancha
	for i in range(boulders.size()):
		var b := boulders[i]
		var roll_y := fposmod(b.y - wall_top_y + clock * (55.0 + float(i % 4) * 20.0), h) + wall_top_y
		var wobble := sin(clock * 6.5 + b.w) * 10.0
		var p := Vector2(b.x + wobble, roll_y)
		if i % 3 == 0:
			draw_circle(p, b.z * 0.52, Color(0.28, 0.36, 0.48, 0.92))
		else:
			draw_circle(p, b.z, Color(0.92, 0.97, 1.0, 0.90))
			draw_circle(p + Vector2(6, -3), b.z * 0.65, Color(1.0, 1.0, 1.0, 0.72))
