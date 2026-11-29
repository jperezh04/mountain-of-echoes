extends Area2D
## Objeto coleccionable / interactivo (rune, echo, checkpoint, exit) con halos
## luminosos y partículas ambientales para darle vida a la montaña.
@export_enum("rune", "echo", "checkpoint", "exit") var kind := "rune"
var activated := false
var initial_pos_y := 0.0
var time_offset := 0.0
var fx_clock := 0.0


func _ready() -> void:
	initial_pos_y = position.y
	time_offset = randf_range(0.0, 6.28)


func _process(delta: float) -> void:
	fx_clock += delta
	if kind in ["rune", "echo"] and not activated:
		var t := fx_clock + time_offset
		position.y = initial_pos_y + sin(t * 3.5) * 3.0
		if has_node("Visual"):
			var pulse := 0.92 + 0.09 * sin(t * 5.0)
			$Visual.scale = Vector2(pulse, pulse)
		queue_redraw()
	elif kind == "checkpoint":
		if activated and has_node("Visual/Flame"):
			var flicker := 1.0 + 0.12 * sin(fx_clock * 15.0)
			$Visual/Flame.scale = Vector2(flicker, flicker)
		queue_redraw()
	elif kind == "exit":
		queue_redraw()


func activate() -> void:
	activated = true
	if kind in ["rune", "echo"]:
		hide()
		set_deferred("monitoring", false)
	elif kind == "checkpoint":
		if has_node("Visual/Flame"):
			$Visual/Flame.color = Color("ffdb95")
			var tw := create_tween()
			tw.tween_property($Visual/Flame, "scale", Vector2(1.8, 1.8), 0.15)
			tw.tween_property($Visual/Flame, "scale", Vector2(1.0, 1.0), 0.2)
	queue_redraw()


func _draw() -> void:
	var t := fx_clock + time_offset
	match kind:
		"rune":
			if not activated:
				var r := 16.0 + sin(t * 4.0) * 2.5
				draw_circle(Vector2(0, -14), r, Color(0.95, 0.80, 0.32, 0.16))
				draw_arc(Vector2(0, -14), r * 0.85, t, t + PI * 1.4, 20, Color(1.0, 0.90, 0.50, 0.52), 1.4)
		"echo":
			if not activated:
				var r2 := 12.0 + sin(t * 5.0) * 2.0
				draw_circle(Vector2(0, -10), r2, Color(0.38, 0.94, 1.0, 0.18))
		"checkpoint":
			var lamp_pos := Vector2(0, -55)
			if activated:
				var glow_r := 36.0 + sin(t * 5.5) * 3.5
				draw_circle(lamp_pos, glow_r, Color(1.0, 0.78, 0.34, 0.13))
				draw_circle(lamp_pos, glow_r * 0.55, Color(1.0, 0.88, 0.56, 0.22))
				# Pequeñas chispas cálidas elevándose
				for i in range(4):
					var prog := fposmod(t * 0.65 + float(i) * 0.25, 1.0)
					var sx := sin(t * 3.0 + float(i) * 2.1) * 8.0
					var sy := lamp_pos.y - 6.0 - prog * 28.0
					draw_rect(Rect2(sx, sy, 2.2, 2.2), Color(1.0, 0.86, 0.45, (1.0 - prog) * 0.85))
			else:
				draw_circle(lamp_pos, 18.0, Color(0.45, 0.72, 0.92, 0.10))
		"exit":
			# Portal rúnico animado con motas elevándose y halo en el dintel
			var pulse := 0.68 + 0.32 * sin(t * 2.8)
			draw_rect(Rect2(-28, -102, 56, 102), Color(0.38, 0.96, 0.88, 0.10 * pulse))
			draw_line(Vector2(-32, -102), Vector2(32, -102), Color(0.70, 0.98, 1.0, 0.55 * pulse), 2.0)
			for i in range(7):
				var prog := fposmod(t * 0.55 + float(i) * 0.143, 1.0)
				var mx := -22.0 + float((i * 19) % 44) + sin(t * 3.0 + float(i)) * 3.0
				var my := -4.0 - prog * 96.0
				draw_rect(Rect2(mx, my, 2.5, 2.5), Color(0.75, 0.99, 1.0, (1.0 - prog) * 0.82))
