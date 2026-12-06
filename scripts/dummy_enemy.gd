extends CharacterBody2D

var knockback_x := 0.0
var flash_timer := 0.0
var hits := 0

@onready var body_poly: Polygon2D = $BodyPoly
@onready var hit_label: Label = $HitLabel

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += 980.0 * delta
	velocity.x = knockback_x
	knockback_x = move_toward(knockback_x, 0.0, 650.0 * delta)
	move_and_slide()

	if flash_timer > 0.0:
		flash_timer -= delta
		body_poly.color = Color(1, 1, 1, 1) if flash_timer > 0.0 else Color(0.58, 0.2, 0.28, 1)

func take_hit(dir: int) -> void:
	hits += 1
	knockback_x = dir * 135.0
	velocity.y = -75.0
	flash_timer = 0.09
	hit_label.text = "HIT x%d" % hits
