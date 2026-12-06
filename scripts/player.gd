extends CharacterBody2D

@export var move_speed := 215.0
@export var accel := 1850.0
@export var friction := 1900.0
@export var jump_velocity := -385.0
@export var gravity_up := 960.0
@export var gravity_down := 1420.0
@export var dash_speed := 440.0
@export var dash_duration := 0.18

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var slash_vfx: AnimatedSprite2D = $SlashVFX
@onready var hitbox: Area2D = $AttackHitbox
@onready var hitbox_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var camera: Camera2D = $Camera2D

enum State {IDLE, RUN, JUMP, LAND, COMBO1, COMBO2, COMBO3, COMBO4, DASH, HURT, GUARD_ENTER, GUARD_HOLD, GUARD_EXIT, PARRY_DEFLECT}
var state: State = State.IDLE
# 0 = [1] WIDE LUNGE (separated Body + SlashVFX), 1 = [2] CLASSIC (compact)
var combo_style := 0
var vfx_color_idx := 0

const STANCE_NAMES := ["[1] WIDE LUNGE", "[2] KLING CLEAN"]
const STANCE_PREFIX := ["lunge", "combo"]
const VFX_NAMES := ["SILVER", "EMERALD", "CRIMSON", "VIOLET", "GOLD", "OFF"]
const VFX_COLORS := [
	Color(1.25, 1.25, 1.30, 1.0),
	Color(0.55, 1.80, 1.50, 1.0),
	Color(1.90, 0.45, 0.40, 1.0),
	Color(1.35, 0.55, 1.95, 1.0),
	Color(1.90, 1.45, 0.45, 1.0),
	Color(1.0, 1.0, 1.0, 0.0),
]

var facing := 1
var was_on_floor := true
var coyote_timer := 0.0
var jump_buffer := 0.0
var combo_queued := false
var hit_count_in_state := 0
var hitstop_timer := 0.0
var dash_timer := 0.0
var ghost_timer := 0.0
var deflect_window := 0.0
var current_reach_px := 0

func _ready() -> void:
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_frame_changed)
	slash_vfx.visible = false
	# Ensure hitbox has a unique RectangleShape2D instance for dynamic per-hit sizing
	if hitbox_shape.shape is RectangleShape2D:
		hitbox_shape.shape = hitbox_shape.shape.duplicate()
	sprite.play("idle")

func _physics_process(delta: float) -> void:
	if hitstop_timer > 0.0:
		hitstop_timer -= delta
		if hitstop_timer <= 0.0:
			sprite.speed_scale = 1.0
		return

	var on_floor := is_on_floor()

	if on_floor:
		coyote_timer = 0.1
	else:
		coyote_timer = max(coyote_timer - delta, 0.0)

	if Input.is_action_just_pressed("jump"):
		jump_buffer = 0.12
	else:
		jump_buffer = max(jump_buffer - delta, 0.0)

	deflect_window = max(deflect_window - delta, 0.0)

	if Input.is_action_just_pressed("switch_combo"):
		_toggle_combo_style()

	if Input.is_action_just_pressed("cycle_element"):
		_cycle_vfx_color()

	if Input.is_action_just_pressed("test_hurt") and state != State.HURT and state != State.PARRY_DEFLECT:
		_receive_incoming_attack()
		return

	if not on_floor and state != State.DASH:
		var g := gravity_up if velocity.y < 0.0 else gravity_down
		velocity.y = min(velocity.y + g * delta, 640.0)
	if Input.is_action_just_released("jump") and velocity.y < -120.0:
		velocity.y *= 0.55

	var dir := Input.get_axis("move_left", "move_right")

	match state:
		State.IDLE, State.RUN, State.JUMP:
			_handle_locomotion(dir, delta, on_floor)
			if Input.is_action_just_pressed("attack"):
				_start_attack(State.COMBO1)
			elif on_floor and Input.is_action_pressed("guard"):
				_start_guard()
			elif Input.is_action_just_pressed("dash"):
				_start_dash()

		State.LAND:
			velocity.x = move_toward(velocity.x, 0.0, friction * delta)
			if Input.is_action_just_pressed("attack"):
				_start_attack(State.COMBO1)
			elif Input.is_action_pressed("guard"):
				_start_guard()
			elif Input.is_action_just_pressed("dash"):
				_start_dash()
			elif jump_buffer > 0.0 or abs(dir) > 0.1:
				_handle_locomotion(dir, delta, on_floor)

		State.GUARD_ENTER, State.GUARD_HOLD:
			velocity.x = move_toward(velocity.x, 0.0, friction * 1.1 * delta)
			if not Input.is_action_pressed("guard") or not on_floor:
				state = State.GUARD_EXIT
				sprite.play("guard_exit")
			elif Input.is_action_just_pressed("dash"):
				_start_dash()

		State.GUARD_EXIT:
			velocity.x = move_toward(velocity.x, 0.0, friction * delta)
			if Input.is_action_just_pressed("attack"):
				_start_attack(State.COMBO1)
			elif Input.is_action_just_pressed("guard"):
				_start_guard()
			elif Input.is_action_just_pressed("dash"):
				_start_dash()
			elif jump_buffer > 0.0 or abs(dir) > 0.1:
				_handle_locomotion(dir, delta, on_floor)

		State.PARRY_DEFLECT:
			velocity.x = move_toward(velocity.x, 0.0, friction * 0.9 * delta)
			# Allow Sekiro counter-attack / dash cancel after deflection follow-through (frame >= 5)
			if sprite.frame >= 5:
				if Input.is_action_just_pressed("attack"):
					_start_attack(State.COMBO1)
				elif Input.is_action_just_pressed("dash"):
					_start_dash()
				elif Input.is_action_just_pressed("guard") and on_floor:
					_start_guard()

		State.COMBO1, State.COMBO2, State.COMBO3:
			velocity.x = move_toward(velocity.x, 0.0, friction * 0.85 * delta)
			if Input.is_action_just_pressed("attack"):
				combo_queued = true
			elif Input.is_action_just_pressed("dash") and hit_count_in_state > 0:
				_start_dash()

		State.COMBO4:
			velocity.x = move_toward(velocity.x, 0.0, friction * 0.85 * delta)
			if Input.is_action_just_pressed("dash") and hit_count_in_state > 0:
				_start_dash()

		State.DASH:
			velocity.y = 0.0
			velocity.x = facing * dash_speed
			dash_timer -= delta
			ghost_timer -= delta
			if ghost_timer <= 0.0:
				_spawn_dash_ghost()
				ghost_timer = 0.042
			if dash_timer <= 0.0:
				state = State.IDLE
				sprite.play("idle")

		State.HURT:
			velocity.x = move_toward(velocity.x, 0.0, friction * 0.6 * delta)

	was_on_floor = on_floor
	move_and_slide()
	_sync_slash_vfx()
	_update_hud()

func _handle_locomotion(dir: float, delta: float, on_floor: bool) -> void:
	if dir != 0.0:
		facing = 1 if dir > 0.0 else -1
		sprite.flip_h = (facing < 0)
		hitbox.scale.x = facing
		velocity.x = move_toward(velocity.x, dir * move_speed, accel * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)

	if jump_buffer > 0.0 and coyote_timer > 0.0:
		velocity.y = jump_velocity
		jump_buffer = 0.0
		coyote_timer = 0.0
		state = State.JUMP
		sprite.play("jump")
		return

	if not on_floor:
		state = State.JUMP
		var air_anim := "jump" if velocity.y < 0.0 else "fall"
		if sprite.animation != air_anim:
			sprite.play(air_anim)
	elif not was_on_floor and abs(dir) < 0.1:
		state = State.LAND
		sprite.play("land")
	elif abs(velocity.x) > 10.0:
		if state != State.RUN:
			state = State.RUN
			sprite.play("run")
	else:
		if state != State.IDLE:
			state = State.IDLE
			sprite.play("idle")

func _set_hitbox(box_size: Vector2, box_pos: Vector2) -> void:
	var rect := hitbox_shape.shape as RectangleShape2D
	if rect:
		rect.size = box_size
	hitbox_shape.position = box_pos
	current_reach_px = int(round(box_pos.x + box_size.x * 0.5))

func _configure_hitbox_for_attack(attack_state: State, phase: int = 0) -> void:
	if combo_style == 0:
		# [1] WIDE LUNGE (measured pixel reach +4px generosity, H = 75px)
		match attack_state:
			State.COMBO1:
				_set_hitbox(Vector2(80.0, 68.0), Vector2(42.0, -36.0)) # +2..+82 px (sprite +78, 1.09H)
			State.COMBO2:
				_set_hitbox(Vector2(72.0, 68.0), Vector2(38.0, -38.0)) # +2..+74 px (sprite +70, 0.99H)
			State.COMBO3:
				if phase == 0:
					_set_hitbox(Vector2(114.0, 68.0), Vector2(-3.0, -36.0)) # -60..+54 px (sprite -59..+49)
				else:
					_set_hitbox(Vector2(80.0, 68.0), Vector2(42.0, -36.0)) # +2..+82 px (sprite +78, 1.09H)
			State.COMBO4:
					_set_hitbox(Vector2(82.0, 80.0), Vector2(43.0, -42.0)) # +2..+84 px (sprite +80, 1.12H)
	else:
		# [2] KLING CLEAN (bare steel 4-hit, measured pixel reach +4..5px generosity)
		match attack_state:
			State.COMBO1:
				_set_hitbox(Vector2(84.0, 66.0), Vector2(44.0, -36.0)) # +2..+86 px (sprite +81, 1.15H)
			State.COMBO2:
				_set_hitbox(Vector2(66.0, 74.0), Vector2(35.0, -42.0)) # +2..+68 px (sprite +64, 0.91H)
			State.COMBO3:
				if phase == 0:
					_set_hitbox(Vector2(88.0, 66.0), Vector2(4.0, -36.0)) # -40..+48 px (360 spin)
				else:
					_set_hitbox(Vector2(52.0, 66.0), Vector2(28.0, -36.0)) # +2..+54 px (sprite +49)
			State.COMBO4:
				_set_hitbox(Vector2(62.0, 78.0), Vector2(33.0, -40.0)) # +2..+64 px (sprite +59, 0.85H)

func _start_attack(attack_state: State) -> void:
	var dir := Input.get_axis("move_left", "move_right")
	if dir != 0.0:
		facing = 1 if dir > 0.0 else -1
		sprite.flip_h = (facing < 0)
		hitbox.scale.x = facing

	state = attack_state
	combo_queued = false
	hit_count_in_state = 0
	_configure_hitbox_for_attack(attack_state, 0)

	var prefix: String = STANCE_PREFIX[combo_style]
	var hit_num := ""
	match attack_state:
		State.COMBO1:
			velocity.x = facing * (140.0 if combo_style == 0 else 115.0)
			hit_num = "1"
		State.COMBO2:
			velocity.x = facing * (155.0 if combo_style == 0 else 130.0)
			hit_num = "2"
		State.COMBO3:
			velocity.x = facing * (170.0 if combo_style == 0 else 150.0)
			hit_num = "3"
		State.COMBO4:
			velocity.x = facing * (195.0 if combo_style == 0 else 175.0)
			hit_num = "4"

	sprite.play(prefix + hit_num)

func _toggle_combo_style() -> void:
	combo_style = (combo_style + 1) % STANCE_NAMES.size()
	var cols := [Color(0.55, 1.8, 1.65, 1.0), Color(1.8, 0.75, 0.55, 1.0)]
	sprite.modulate = cols[combo_style]
	var tw := create_tween()
	tw.tween_property(sprite, "modulate", Color(1, 1, 1, 1), 0.22)
	_update_hud()

func _cycle_vfx_color() -> void:
	vfx_color_idx = (vfx_color_idx + 1) % VFX_NAMES.size()
	_sync_slash_vfx()
	_update_hud()

func _sync_slash_vfx() -> void:
	var is_lunge_attack := (combo_style == 0) and (state in [State.COMBO1, State.COMBO2, State.COMBO3, State.COMBO4])
	var vfx_enabled := (vfx_color_idx < VFX_NAMES.size() - 1)
	if is_lunge_attack and vfx_enabled and slash_vfx.sprite_frames.has_animation(sprite.animation):
		slash_vfx.visible = true
		if slash_vfx.animation != sprite.animation:
			slash_vfx.animation = sprite.animation
		slash_vfx.frame = sprite.frame
		slash_vfx.flip_h = sprite.flip_h
		slash_vfx.modulate = VFX_COLORS[vfx_color_idx]
	else:
		slash_vfx.visible = false

func _start_guard() -> void:
	state = State.GUARD_ENTER
	deflect_window = 0.22
	sprite.play("guard_enter")

func _receive_incoming_attack() -> void:
	if state in [State.GUARD_ENTER, State.GUARD_HOLD]:
		if deflect_window > 0.0:
			_trigger_parry_deflect()
		else:
			_trigger_block()
		return
	_enter_hurt()

func _trigger_parry_deflect() -> void:
	state = State.PARRY_DEFLECT
	deflect_window = 0.0
	velocity.x = -facing * 85.0
	sprite.play("parry_deflect")
	sprite.frame = 1
	hitstop_timer = 0.085
	sprite.speed_scale = 0.0
	_spawn_parry_spark(true)
	if camera.has_method("add_trauma"):
		camera.add_trauma(0.45)

func _trigger_block() -> void:
	velocity.x = -facing * 125.0
	_spawn_parry_spark(false)
	if camera.has_method("add_trauma"):
		camera.add_trauma(0.18)

func _spawn_parry_spark(is_deflect: bool) -> void:
	var root := Node2D.new()
	root.global_position = global_position + Vector2(facing * 24.0, -44.0)
	root.z_index = 4
	get_parent().add_child(root)

	# Core HDR star flash (separated procedural VFX, triggers WorldEnvironment Glow)
	var star := Polygon2D.new()
	var r_out := 28.0 if is_deflect else 14.0
	var r_in := 5.0 if is_deflect else 3.0
	var pts := PackedVector2Array()
	for i in range(8):
		var ang := i * PI * 0.25
		var rad := r_out if (i % 2 == 0) else r_in
		pts.append(Vector2(cos(ang) * rad, sin(ang) * rad))
	star.polygon = pts
	star.color = Color(2.4, 1.75, 0.45, 1.0) if is_deflect else Color(1.4, 1.5, 1.7, 0.9)
	root.add_child(star)

	# Expanding shock ring for perfect deflect
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(star, "scale", Vector2(1.65, 1.65), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(star, "rotation", 0.45, 0.16)
	tw.tween_property(star, "modulate:a", 0.0, 0.16)
	tw.chain().tween_callback(root.queue_free)

func _start_dash() -> void:
	state = State.DASH
	hit_count_in_state = 0
	dash_timer = dash_duration
	ghost_timer = 0.0
	sprite.play("dash")
	_spawn_dash_ghost()

func _enter_hurt() -> void:
	state = State.HURT
	velocity = Vector2(-facing * 150.0, -110.0)
	sprite.play("hurt")
	if camera.has_method("add_trauma"):
		camera.add_trauma(0.35)

func _on_frame_changed() -> void:
	# Active strike frame per stance (0 = WIDE LUNGE, 1 = KLING CLEAN)
	match state:
		State.COMBO1:
			var f: int = [3, 4][combo_style]
			if sprite.frame == f and hit_count_in_state == 0:
				_trigger_hit(0.04, 0.28)
		State.COMBO2:
			var f: int = [3, 1][combo_style]
			if sprite.frame == f and hit_count_in_state == 0:
				_trigger_hit(0.048, 0.34)
		State.COMBO3:
			var f1: int = [2, 2][combo_style]
			var f2: int = [7, 4][combo_style]
			if sprite.frame == f1 and hit_count_in_state == 0:
				_trigger_hit(0.036, 0.32)
				# Prepare forward follow-through hitbox ahead of hit 2
				_configure_hitbox_for_attack(State.COMBO3, 1)
			elif sprite.frame == f2 and hit_count_in_state == 1:
				_trigger_hit(0.05, 0.40)
		State.COMBO4:
			var f: int = [6, 2][combo_style]
			if sprite.frame == f and hit_count_in_state == 0:
				_trigger_hit(0.075, 0.65)

func _trigger_hit(stop_sec: float, trauma: float) -> void:
	hit_count_in_state += 1
	var hit_any := false
	for body in hitbox.get_overlapping_bodies():
		if body.has_method("take_hit"):
			body.take_hit(facing)
			hit_any = true
	if hit_any:
		hitstop_timer = stop_sec
		sprite.speed_scale = 0.0
		if camera.has_method("add_trauma"):
			camera.add_trauma(trauma)
	elif state == State.COMBO4:
		if camera.has_method("add_trauma"):
			camera.add_trauma(0.28)

func _spawn_dash_ghost() -> void:
	var tex := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.global_position = sprite.global_position
	ghost.flip_h = sprite.flip_h
	ghost.modulate = Color(0.45, 1.25, 1.35, 0.55)
	ghost.z_index = -1
	get_parent().add_child(ghost)
	var tw := create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tw.tween_callback(ghost.queue_free)

func _on_animation_finished() -> void:
	if combo_queued:
		match state:
			State.COMBO1:
				_start_attack(State.COMBO2)
				return
			State.COMBO2:
				_start_attack(State.COMBO3)
				return
			State.COMBO3:
				_start_attack(State.COMBO4)
				return

	if state == State.GUARD_ENTER:
		if Input.is_action_pressed("guard"):
			state = State.GUARD_HOLD
			sprite.play("guard_hold")
		else:
			state = State.GUARD_EXIT
			sprite.play("guard_exit")
		return

	if state in [State.COMBO1, State.COMBO2, State.COMBO3, State.COMBO4, State.LAND, State.DASH, State.HURT, State.GUARD_EXIT, State.PARRY_DEFLECT]:
		state = State.IDLE
		sprite.play("idle")

func _update_hud() -> void:
	var label := get_tree().root.find_child("AnimInfo", true, false) as Label
	if label:
		var reach_txt := ("%dpx (%.2fH)" % [current_reach_px, current_reach_px / 75.0]) if current_reach_px > 0 else "--"
		var vfx_txt: String = VFX_NAMES[vfx_color_idx] if combo_style == 0 else "BAKED"
		label.text = "Stance: %s | VFX: %s | Reach: %s | Anim: %s (%d/%d)" % [
			STANCE_NAMES[combo_style],
			vfx_txt,
			reach_txt,
			sprite.animation,
			sprite.frame + 1,
			sprite.sprite_frames.get_frame_count(sprite.animation)
		]
