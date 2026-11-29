extends CharacterBody2D

signal hurt
signal jumped
signal dashed
signal stomped
signal shield_broken

@export_range(50, 600) var speed := 260.0
@export_range(100, 900) var jump_speed := 490.0
@export_range(100, 2500) var gravity := 1200.0
@export var fall_limit := 680.0
@export var dash_speed := 620.0
@export var dash_duration := 0.15
@export var dash_recharge := 0.8

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var camera: Camera2D = $Camera2D

var spawn := Vector2.ZERO
var invulnerable := 0.0
var coyote := 0.0
var buffer := 0.0
var dash_time := 0.0
var cooldown := 0.0
var facing := 1.0
var locked := false

# Adaptabilidad y pulido visual/game feel
var gravity_scale := 1.0
var target_gravity_scale := 1.0
var shake_intensity := 0.0
var shake_timer := 0.0
var ghost_timer := 0.0
var was_on_floor := true
static var cat_skin_unlocked := false
static var shield_unlocked := false
static var start_checkpoint_index := 0
static var saved_runes := 0
static var saved_echoes := 0
static var decision_expose_council := true
static var rancor_traps_triggered := 0
static var choice_made_in_abyss := false
var has_cat_skin := false
var shield_active := false
var _default_frames: SpriteFrames = null

# Pulido visual: squash & stretch, estela de nieve en los pies y aura del Amuleto
var visual_squash := Vector2.ONE
var step_dust_timer := 0.0
var fx_clock := 0.0
var snow_puffs: Array[Dictionary] = [] # {pos, vel, size, life, max_life, col}

# Efectos ambientales (hielo, ráfagas, corrientes) aportados por zonas del nivel.
# Cada zona registra su efecto con una clave única: { "slip": float, "wind": float, "lift": float }
var env_effects: Dictionary = {}
var slip_scale := 1.0      # 1 = suelo normal; < 1 = hielo resbaladizo
var wind_push := 0.0       # px/s añadidos al desplazamiento horizontal
var lift_speed := 0.0      # > 0 = corriente ascendente (velocidad objetivo hacia arriba)

func set_env_effect(key: int, effect: Dictionary) -> void:
	env_effects[key] = effect

func clear_env_effect(key: int) -> void:
	env_effects.erase(key)

func _refresh_env_effects() -> void:
	slip_scale = 1.0
	wind_push = 0.0
	lift_speed = 0.0
	for effect in env_effects.values():
		slip_scale = minf(slip_scale, float(effect.get("slip", 1.0)))
		wind_push += float(effect.get("wind", 0.0))
		lift_speed = maxf(lift_speed, float(effect.get("lift", 0.0)))

func _ready() -> void:
	spawn = global_position
	shield_active = shield_unlocked
	if sprite:
		_default_frames = sprite.sprite_frames
	if cat_skin_unlocked:
		apply_cat_skin()
	elif sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation("idle"):
		sprite.play("idle")

func recharge_shield() -> void:
	if shield_unlocked:
		shield_active = true

func apply_panda_skin() -> void:
	cat_skin_unlocked = false
	has_cat_skin = false
	if sprite and _default_frames:
		sprite.sprite_frames = _default_frames
		sprite.scale = Vector2(2.0, 2.0)
		sprite.position = Vector2(0, -32)
		sprite.play("idle")

func apply_cat_skin() -> void:
	cat_skin_unlocked = true
	has_cat_skin = true
	var tex_path := "res://moe_editable/art/nyanko_ranger_skin.png"
	if not ResourceLoader.exists(tex_path) or not sprite:
		return
	var sheet: Texture2D = load(tex_path)
	if not sheet:
		return

	var frames := SpriteFrames.new()
	if frames.has_animation("default"):
		frames.remove_animation("default")

	# Row 0: idle (8 frames of 64x64)
	frames.add_animation("idle")
	frames.set_animation_speed("idle", 9.0)
	frames.set_animation_loop("idle", true)
	for i in range(8):
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(i * 64, 0, 64, 64)
		frames.add_frame("idle", atlas)

	# Row 2: run (8 frames of 64x64)
	frames.add_animation("run")
	frames.set_animation_speed("run", 12.0)
	frames.set_animation_loop("run", true)
	for i in range(8):
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(i * 64, 128, 64, 64)
		frames.add_frame("run", atlas)

	# Row 3: dash / sword slash (8 frames of 64x64)
	frames.add_animation("dash")
	frames.set_animation_speed("dash", 16.0)
	frames.set_animation_loop("dash", false)
	for i in range(8):
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(i * 64, 192, 64, 64)
		frames.add_frame("dash", atlas)

	# Row 4: hurt (4 frames of 64x64)
	frames.add_animation("hurt")
	frames.set_animation_speed("hurt", 8.0)
	frames.set_animation_loop("hurt", false)
	for i in range(4):
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(i * 64, 256, 64, 64)
		frames.add_frame("hurt", atlas)

	sprite.sprite_frames = frames
	sprite.scale = Vector2(1.0, 1.0)
	sprite.position = Vector2(0, -32)
	sprite.play("idle")

func shake_camera(intensity: float = 4.0, duration: float = 0.2) -> void:
	shake_intensity = intensity
	shake_timer = duration

func on_stomp() -> void:
	shake_camera(3.5, 0.15)
	stomped.emit()

func _physics_process(delta: float) -> void:
	if locked:
		return
		
	invulnerable = maxf(0, invulnerable - delta)
	cooldown = maxf(0, cooldown - delta)
	
	var on_floor := is_on_floor()
	coyote = 0.11 if on_floor else maxf(0, coyote - delta)
	buffer = maxf(0, buffer - delta)
	_refresh_env_effects()

	# Suavizado de la escala de gravedad adaptativa
	gravity_scale = move_toward(gravity_scale, target_gravity_scale, 0.8 * delta)

	# Reducción del temblor de cámara
	if shake_timer > 0.0:
		shake_timer -= delta
		camera.offset = Vector2(
			randf_range(-shake_intensity, shake_intensity),
			randf_range(-shake_intensity, shake_intensity)
		)
		if shake_timer <= 0.0:
			camera.offset = Vector2.ZERO

	var axis := Input.get_axis("moee_left", "moee_right")
	if axis != 0:
		facing = signf(axis)
		
	if Input.is_action_just_pressed("moee_jump"):
		buffer = 0.13
		
	if Input.is_action_just_pressed("moee_dash") and cooldown <= 0:
		dash_time = dash_duration
		cooldown = dash_recharge
		ghost_timer = 0.0
		dashed.emit()
		_spawn_dash_ghost()

	if dash_time > 0:
		dash_time -= delta
		velocity = Vector2(facing * dash_speed, 0)
		ghost_timer -= delta
		if ghost_timer <= 0.0:
			ghost_timer = 0.04
			_spawn_dash_ghost()
	else:
		# El hielo reduce la aceleración horizontal: cuesta arrancar y frenar.
		velocity.x = move_toward(velocity.x, axis * speed, 1600 * delta * slip_scale)
		var current_gravity := gravity * gravity_scale
		velocity.y = minf(780, velocity.y + current_gravity * delta)
		if lift_speed > 0.0:
			# Corriente ascendente: empuja hacia arriba hasta una velocidad objetivo.
			velocity.y = move_toward(velocity.y, -lift_speed, 2600.0 * delta)
		if coyote > 0 and buffer > 0:
			velocity.y = -jump_speed
			coyote = 0
			buffer = 0
			visual_squash = Vector2(0.84, 1.20)
			_spawn_foot_burst(5, Color(0.90, 0.97, 1.0, 0.85))
			jumped.emit()
		if Input.is_action_just_released("moee_jump") and velocity.y < -220 and lift_speed <= 0.0:
			velocity.y = -220

	# Las ráfagas desplazan sin alterar la velocidad que controla el jugador.
	var wind_applied := wind_push if dash_time <= 0 else 0.0
	velocity.x += wind_applied
	move_and_slide()
	if is_on_wall():
		velocity.x = 0.0
	else:
		velocity.x -= wind_applied
	if velocity.y < 0:
		coyote = 0

	sprite.flip_h = facing < 0

	# Control de animaciones
	if invulnerable > 1.2 and sprite.sprite_frames.has_animation("hurt"):
		sprite.play("hurt")
	elif dash_time > 0 and sprite.sprite_frames.has_animation("dash"):
		sprite.play("dash")
	elif not on_floor:
		sprite.play("run")
		sprite.pause()
		if velocity.y < 0:
			sprite.frame = 3 # Ascenso
		else:
			sprite.frame = 5 # Caída
	else:
		if absf(velocity.x) > 5:
			sprite.play("run")
		else:
			sprite.play("idle")

	sprite.modulate = Color(0.65, 1.0, 1.0) if dash_time > 0 else Color.WHITE
	sprite.visible = invulnerable <= 0 or fmod(invulnerable, 0.16) < 0.08

	# Squash & Stretch suave + polvo de nieve al aterrizar y correr
	if on_floor and not was_on_floor:
		visual_squash = Vector2(1.22, 0.82)
		_spawn_foot_burst(6, Color(0.86, 0.96, 1.0, 0.90))
	visual_squash = visual_squash.lerp(Vector2.ONE, clampf(14.0 * delta, 0.0, 1.0))
	var base_sc := Vector2(1.0, 1.0) if has_cat_skin else Vector2(2.0, 2.0)
	sprite.scale = Vector2(base_sc.x * visual_squash.x, base_sc.y * visual_squash.y)

	if on_floor and absf(velocity.x) > 85.0:
		step_dust_timer -= delta
		if step_dust_timer <= 0.0:
			step_dust_timer = 0.12 if slip_scale < 0.8 else 0.16
			var p_col := Color(0.58, 0.94, 1.0, 0.90) if slip_scale < 0.8 else Color(0.88, 0.96, 1.0, 0.72)
			_spawn_foot_burst(2, p_col)

	fx_clock += delta
	_update_snow_puffs(delta)
	queue_redraw()

	was_on_floor = on_floor
	
	if global_position.y > fall_limit:
		take_hit(true)

func _spawn_dash_ghost() -> void:
	if not sprite or not get_parent():
		return
	var ghost := Sprite2D.new()
	var current_anim := sprite.animation
	var current_frame := sprite.frame
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(current_anim):
		ghost.texture = sprite.sprite_frames.get_frame_texture(current_anim, current_frame)
	if not ghost.texture:
		ghost.queue_free()
		return
	ghost.global_position = sprite.global_position
	ghost.scale = sprite.scale
	ghost.flip_h = sprite.flip_h
	ghost.modulate = Color(0.4, 0.85, 1.0, 0.6)
	ghost.z_index = z_index - 1
	get_parent().add_child(ghost)
	
	var tween := create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tween.tween_callback(ghost.queue_free)

func take_hit(force := false) -> void:
	if locked or (not force and (invulnerable > 0 or dash_time > 0)):
		return
	if not force and shield_active:
		shield_active = false
		invulnerable = 1.6
		velocity = Vector2(-facing * 150.0, -260.0)
		shake_camera(4.5, 0.2)
		shield_broken.emit()
		return
	global_position = spawn
	velocity = Vector2.ZERO
	dash_time = 0
	coyote = 0
	buffer = 0
	env_effects.clear()
	_refresh_env_effects()
	invulnerable = 1.6
	shake_camera(6.0, 0.25)
	camera.reset_smoothing()
	hurt.emit()


func _spawn_foot_burst(count: int, col: Color) -> void:
	for _i in range(count):
		snow_puffs.append({
			"pos": global_position + Vector2(randf_range(-8.0, 8.0), -2.0),
			"vel": Vector2(randf_range(-42.0, 42.0) - facing * 18.0, randf_range(-52.0, -16.0)),
			"size": randf_range(2.2, 4.0),
			"life": randf_range(0.22, 0.38),
			"max_life": 0.38,
			"col": col,
		})


func _update_snow_puffs(delta: float) -> void:
	for i in range(snow_puffs.size() - 1, -1, -1):
		var p := snow_puffs[i]
		p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
		p["vel"] = (p["vel"] as Vector2) + Vector2(0.0, 140.0 * delta)
		p["life"] = float(p["life"]) - delta
		if float(p["life"]) <= 0.0:
			snow_puffs.remove_at(i)


func _draw() -> void:
	# Partículas de nieve/hielo en los pies
	for p in snow_puffs:
		var lp := to_local(p["pos"] as Vector2)
		var a := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var c := p["col"] as Color
		var sz := float(p["size"]) * a
		draw_rect(Rect2(lp - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(c.r, c.g, c.b, c.a * a))

	# Aura cristalina giratoria cuando llevas el Amuleto de Abel activo
	if shield_active:
		var center := Vector2(0, -18)
		var pulse := 22.0 + sin(fx_clock * 4.2) * 1.8
		draw_arc(center, pulse, 0.0, TAU, 32, Color(0.42, 0.94, 1.0, 0.42), 1.8)
		for k in range(2):
			var ang := fx_clock * 2.6 + float(k) * PI
			var orb := center + Vector2.from_angle(ang) * pulse
			draw_circle(orb, 2.6, Color(0.84, 0.99, 1.0, 0.92))
