extends Camera2D

var trauma := 0.0

func add_trauma(amount: float) -> void:
	trauma = min(trauma + amount, 1.0)

func _process(delta: float) -> void:
	if trauma > 0.0:
		var shake := trauma * trauma * 6.0
		offset = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
		trauma = max(trauma - delta * 2.8, 0.0)
	else:
		offset = Vector2.ZERO
