@tool
class_name LoreCairn
extends Area2D
## Hito de narrativa ambiental (mojón de piedra, poste de madera o clavijero de Abel).
## Susurra un detalle sutil del mundo al pasar cerca sin interrumpir el movimiento.

signal lore_discovered(cairn: LoreCairn)

@export var vestige_id := ""
@export var caption := ""
@export_enum("cairn", "signpost", "harp_peg") var prop_style := "cairn":
	set(value):
		prop_style = value
		queue_redraw()

var discovered := false
var _clock := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false
	if not Engine.is_editor_hint():
		if not body_entered.is_connected(_on_body_entered):
			body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if body.name != "Player":
		return
	if not discovered:
		discovered = true
		lore_discovered.emit(self)


func _draw() -> void:
	var pulse := 0.55 + 0.35 * sin(_clock * 3.0)
	var glow_col := Color(0.45, 0.95, 1.0, 0.22 * pulse) if not discovered else Color(0.95, 0.84, 0.45, 0.14)
	draw_circle(Vector2(0, -14), 16.0, glow_col)

	match prop_style:
		"cairn":
			# Pilote de piedras apiladas con glifo brillante
			draw_colored_polygon(PackedVector2Array([Vector2(-12, 0), Vector2(-9, -9), Vector2(9, -9), Vector2(12, 0)]), Color(0.26, 0.34, 0.46, 1.0))
			draw_colored_polygon(PackedVector2Array([Vector2(-8, -9), Vector2(-6, -18), Vector2(6, -18), Vector2(8, -9)]), Color(0.34, 0.44, 0.58, 1.0))
			draw_colored_polygon(PackedVector2Array([Vector2(-5, -18), Vector2(0, -25), Vector2(5, -18)]), Color(0.50, 0.62, 0.76, 1.0))
			var gem := Color(0.45, 0.95, 1.0, 0.95) if not discovered else Color(1.0, 0.85, 0.42, 0.95)
			draw_circle(Vector2(0, -13), 2.4, gem)

		"signpost":
			# Poste de madera helado
			draw_rect(Rect2(-2.5, -26, 5, 26), Color(0.36, 0.25, 0.18, 1.0))
			draw_rect(Rect2(-14, -24, 28, 10), Color(0.46, 0.33, 0.22, 1.0))
			draw_rect(Rect2(-14, -24, 28, 2.5), Color(0.84, 0.95, 1.0, 0.9))
			draw_line(Vector2(-10, -19), Vector2(9, -19), Color(0.22, 0.15, 0.10, 0.85), 1.2)
			if not discovered:
				draw_circle(Vector2(0, -30), 2.2, Color(0.55, 0.96, 1.0, pulse))

		"harp_peg":
			# Clavijero roto del arpa de Abel clavado en la nieve
			draw_line(Vector2(-7, 0), Vector2(5, -22), Color(0.76, 0.56, 0.26, 1.0), 3.0)
			draw_line(Vector2(2, -16), Vector2(10, -12), Color(0.95, 0.84, 0.45, 0.9), 1.6)
			draw_circle(Vector2(5, -22), 3.0, Color(1.0, 0.86, 0.42, 0.95))
			if not discovered:
				draw_circle(Vector2(5, -22), 7.0, Color(1.0, 0.85, 0.42, 0.28 * pulse))
