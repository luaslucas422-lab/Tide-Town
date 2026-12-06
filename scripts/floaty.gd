extends RigidBody3D
## A grabbable prop that floats on the sea. If `cash` > 0, grabbing it collects the money.

var cash := 0
var float_radius := 0.3
var held := false


func _physics_process(_delta: float) -> void:
	if held or freeze:
		return
	var wy := Game.water_y_at(global_position)
	var depth := wy - (global_position.y - float_radius)
	if depth > 0.0:
		var k: float = clamp(depth / (float_radius * 2.0), 0.0, 1.0)
		apply_central_force(Vector3.UP * mass * 9.8 * (1.6 * k))
		linear_velocity *= 0.985
		angular_velocity *= 0.97
	if global_position.y < -30.0:
		queue_free()


func on_grabbed(hand: Node3D) -> bool:
	if cash > 0:
		Game.add_money(cash)
		FX.burst(get_parent(), global_position, "cash", 14, 2.5, 0.1)
		if hand.has_method("buzz"):
			hand.buzz(0.6, 0.15)
		queue_free()
		return false   # not held: it's gone
	return true
