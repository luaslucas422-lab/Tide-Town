extends XRController3D
## A VR hand: blocky low-poly model, grabbing, throwing, punching and pickpocketing.

const GRAB_RADIUS := 0.16
const PUNCH_SPEED := 3.2

var player: Node3D
var is_left := false
var velocity := Vector3.ZERO
var held: RigidBody3D = null
var held_offset := Transform3D()
var on_wheel: Node3D = null     # car we are steering, if any

var _prev_pos := Vector3.ZERO
var _vel_hist: Array[Vector3] = []
var _grip_down := false
var _punch_cd := 0.0
var _fingers: Array[Node3D] = []
var _thumb: Node3D
var _skin := StandardMaterial3D.new()


func _ready() -> void:
	tracker = &"left_hand" if is_left else &"right_hand"
	_skin.albedo_color = Color(0.93, 0.74, 0.6)
	_skin.roughness = 0.8
	var model := Node3D.new()
	add_child(model)
	# palm, with a little cuff in the player's shirt colour
	_part(model, Vector3(0, 0, 0.02), Vector3(0.075, 0.03, 0.095), _skin)
	var cuff := StandardMaterial3D.new()
	cuff.albedo_color = Color(1.0, 0.45, 0.35)
	_part(model, Vector3(0, 0, 0.1), Vector3(0.08, 0.045, 0.06), cuff)
	for i in 4:
		var pivot := Node3D.new()
		model.add_child(pivot)
		pivot.position = Vector3(-0.027 + i * 0.018, 0, -0.03)
		_part(pivot, Vector3(0, 0, -0.03), Vector3(0.015, 0.018, 0.06 - abs(i - 1.5) * 0.008), _skin)
		_fingers.append(pivot)
	_thumb = Node3D.new()
	model.add_child(_thumb)
	_thumb.position = Vector3(0.04 * (1 if is_left else -1), 0, 0.01)
	_part(_thumb, Vector3(0.015 * (1 if is_left else -1), 0, -0.02), Vector3(0.018, 0.018, 0.045), _skin)
	_prev_pos = global_position


func _part(parent: Node3D, pos: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)


func grip() -> float:
	return get_float(&"grip")

func trigger() -> float:
	return get_float(&"trigger")

func stick() -> Vector2:
	return get_vector2(&"primary")

func buzz(amp: float = 0.5, dur: float = 0.1) -> void:
	trigger_haptic_pulse(&"haptic", 0.0, amp, dur, 0.0)


func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	var p := global_position
	_vel_hist.append((p - _prev_pos) / delta)
	if _vel_hist.size() > 5:
		_vel_hist.pop_front()
	_prev_pos = p
	velocity = Vector3.ZERO
	for v in _vel_hist:
		velocity += v
	velocity /= max(1, _vel_hist.size())

	var g := grip()
	var t := trigger()
	for i in _fingers.size():
		_fingers[i].rotation.x = -lerp(0.0, 1.5, max(g, t if i == 0 else g))
	_thumb.rotation.y = lerp(0.0, 0.9, g) * (-1 if is_left else 1)

	if g > 0.6 and not _grip_down:
		_grip_down = true
		_try_grab()
	elif g < 0.35 and _grip_down:
		_grip_down = false
		_release()

	if held:
		if not is_instance_valid(held):
			held = null
		else:
			held.global_transform = global_transform * held_offset

	_punch_cd -= delta
	if _punch_cd <= 0.0 and held == null and on_wheel == null and g > 0.4 and velocity.length() > PUNCH_SPEED:
		_try_punch()


func _try_grab() -> void:
	# 1. steering wheel
	if player and player.driving and player.driving.try_grab_wheel(self):
		on_wheel = player.driving
		buzz(0.3, 0.05)
		return
	var p := global_position
	# 2. treasure
	for t in get_tree().get_nodes_in_group("treasure"):
		if t.global_position.distance_to(p) < 0.9 and t.collect(self):
			return
	# 3. pickpocket
	for n in get_tree().get_nodes_in_group("npc"):
		if n.has_method("pocket_position") and n.pocket_position().distance_to(p) < 0.35:
			n.try_pickpocket(self)
			return
	# 4. physics props
	var best: RigidBody3D = null
	var best_d := GRAB_RADIUS + 0.35
	for b in get_tree().get_nodes_in_group("grabbable"):
		if b is RigidBody3D:
			var d: float = b.global_position.distance_to(p)
			if d < best_d:
				best = b
				best_d = d
	if best:
		var keep := true
		if best.has_method("on_grabbed"):
			keep = best.on_grabbed(self)
		if keep and is_instance_valid(best):
			held = best
			held.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			held.freeze = true
			if "held" in held:
				held.held = true
			held_offset = global_transform.affine_inverse() * held.global_transform
			buzz(0.4, 0.06)


func _release() -> void:
	if on_wheel:
		on_wheel.release_wheel(self)
		on_wheel = null
	if held and is_instance_valid(held):
		held.freeze = false
		if "held" in held:
			held.held = false
		held.linear_velocity = velocity * 1.3
		held.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	held = null


func _try_punch() -> void:
	var p := global_position
	for n in get_tree().get_nodes_in_group("npc"):
		if n.is_down():
			continue
		var chest: Vector3 = n.global_position + Vector3(0, 1.25, 0)
		if chest.distance_to(p) < 0.5 or (n.global_position + Vector3(0, 1.65, 0)).distance_to(p) < 0.35:
			n.hit(velocity * 0.9 + Vector3.UP * 2.0, true)
			FX.burst(get_tree().current_scene, p, "pow", 8, 2.0, 0.14)
			buzz(1.0, 0.12)
			_punch_cd = 0.4
			return
