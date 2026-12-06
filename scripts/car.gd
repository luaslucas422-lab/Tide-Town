extends CharacterBody3D
## Arcade beach car. Grab the steering wheel with your real hands, or use the left stick.
## Right trigger = gas, left trigger = brake / reverse.

const MAX_SPEED := 30.0
const MAX_REVERSE := 8.0
const WHEELBASE := 2.6
const WHEEL_LIMIT := 2.35     # ~135 degrees each way

var body_color := Color(1, 0.4, 0.45)
var driver: Node3D = null
var speed := 0.0
var wheel_angle := 0.0
var seat: Node3D
var door: Node3D
var wheel_base: Node3D
var _wheel_spin: Node3D
var _tyres: Array[Node3D] = []
var _front_pivots: Array[Node3D] = []
var _wheel_hands := {}          # hand -> previous angle
var _splash_t := 0.0
var _lights_mat := StandardMaterial3D.new()


func _ready() -> void:
	add_to_group("car")
	collision_layer = 8
	collision_mask = 1 | 2 | 4 | 16
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(50)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.9, 1.0, 4.2)
	cs.shape = sh
	cs.position.y = 0.85
	add_child(cs)
	_build_model()


func _m(c: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _box(parent: Node3D, pos: Vector3, size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_model() -> void:
	var paint := _m(body_color, 0.35, 0.2)
	var dark := _m(Color(0.12, 0.12, 0.14), 0.8)
	var glass := _m(Color(0.5, 0.75, 0.9), 0.1)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.35
	var chrome := _m(Color(0.9, 0.9, 0.92), 0.2, 0.9)
	# convertible beach cruiser: low body, open top, windshield
	_box(self, Vector3(0, 0.7, 0), Vector3(1.9, 0.55, 4.2), paint)
	_box(self, Vector3(0, 1.05, 1.55), Vector3(1.9, 0.2, 1.1), paint)       # rear deck
	_box(self, Vector3(0, 1.05, -1.45), Vector3(1.9, 0.2, 1.3), paint)      # hood
	_box(self, Vector3(0, 0.98, 0.25), Vector3(1.9, 0.08, 1.3), dark)       # cabin floor/seats
	_box(self, Vector3(-0.42, 1.05, 0.45), Vector3(0.6, 0.15, 0.55), _m(Color(0.95, 0.9, 0.8)))
	_box(self, Vector3(0.42, 1.05, 0.45), Vector3(0.6, 0.15, 0.55), _m(Color(0.95, 0.9, 0.8)))
	_box(self, Vector3(-0.42, 1.35, 0.75), Vector3(0.6, 0.55, 0.12), _m(Color(0.95, 0.9, 0.8)))
	_box(self, Vector3(0.42, 1.35, 0.75), Vector3(0.6, 0.55, 0.12), _m(Color(0.95, 0.9, 0.8)))
	var ws := _box(self, Vector3(0, 1.45, -0.75), Vector3(1.8, 0.6, 0.05), glass)
	ws.rotation.x = -0.35
	_box(self, Vector3(0, 0.55, -2.12), Vector3(1.95, 0.18, 0.1), chrome)  # bumpers
	_box(self, Vector3(0, 0.55, 2.12), Vector3(1.95, 0.18, 0.1), chrome)
	_lights_mat.albedo_color = Color(1, 1, 0.85)
	_lights_mat.emission_enabled = true
	_lights_mat.emission = Color(1, 0.95, 0.7)
	for side in [-0.7, 0.7]:
		_box(self, Vector3(side, 0.85, -2.11), Vector3(0.3, 0.14, 0.04), _lights_mat)
		var tail := _m(Color(1, 0.1, 0.1))
		tail.emission_enabled = true
		tail.emission = Color(1, 0, 0)
		tail.emission_energy_multiplier = 0.6
		_box(self, Vector3(side, 0.85, 2.11), Vector3(0.3, 0.12, 0.04), tail)
	# dashboard
	_box(self, Vector3(0, 1.12, -0.62), Vector3(1.8, 0.2, 0.3), dark)
	# tyres
	for p in [Vector3(-0.95, 0.4, -1.35), Vector3(0.95, 0.4, -1.35), Vector3(-0.95, 0.4, 1.35), Vector3(0.95, 0.4, 1.35)]:
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.position = p
		var spin := Node3D.new()
		pivot.add_child(spin)
		var t := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.4
		cm.bottom_radius = 0.4
		cm.height = 0.3
		cm.radial_segments = 10
		t.mesh = cm
		t.material_override = dark
		t.rotation.z = PI / 2
		spin.add_child(t)
		_box(spin, Vector3.ZERO, Vector3(0.32, 0.3, 0.12), chrome)
		_tyres.append(spin)
		if p.z < 0:
			_front_pivots.append(pivot)
	# driver seat (left-hand drive) + steering wheel
	seat = Node3D.new()
	add_child(seat)
	seat.position = Vector3(-0.42, 1.12, 0.45)
	wheel_base = Node3D.new()
	add_child(wheel_base)
	wheel_base.position = Vector3(-0.42, 1.42, -0.3)
	wheel_base.rotation.x = 0.45
	_wheel_spin = Node3D.new()
	wheel_base.add_child(_wheel_spin)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.15
	tm.outer_radius = 0.19
	tm.rings = 16
	tm.ring_segments = 6
	ring.mesh = tm
	ring.material_override = dark
	ring.rotation.x = PI / 2
	_wheel_spin.add_child(ring)
	_box(_wheel_spin, Vector3.ZERO, Vector3(0.32, 0.03, 0.02), dark)
	_box(_wheel_spin, Vector3(0, -0.08, 0), Vector3(0.03, 0.16, 0.02), dark)
	_box(_wheel_spin, Vector3(0, 0.15, 0.0), Vector3(0.04, 0.04, 0.03), _m(Color(1, 0.8, 0.2)))  # top marker
	door = Node3D.new()
	add_child(door)
	door.position = Vector3(-1.6, 0.2, 0.3)


# --- steering wheel grabbing ----------------------------------------------
func _hand_angle(hand: Node3D) -> float:
	var local := wheel_base.global_transform.affine_inverse() * hand.global_position
	return atan2(local.y, local.x)

func try_grab_wheel(hand: Node3D) -> bool:
	if driver == null:
		return false
	var local := wheel_base.global_transform.affine_inverse() * hand.global_position
	var r := Vector2(local.x, local.y).length()
	if r > 0.05 and r < 0.34 and abs(local.z) < 0.22:
		_wheel_hands[hand] = _hand_angle(hand)
		return true
	return false

func release_wheel(hand: Node3D) -> void:
	_wheel_hands.erase(hand)


# --- driving ----------------------------------------------------------------
func _physics_process(delta: float) -> void:
	var gas := 0.0
	var brake := 0.0
	var stick := 0.0
	if driver:
		gas = driver.gas()
		brake = driver.brake()
		stick = driver.steer_stick()

	# steering wheel
	if not _wheel_hands.is_empty():
		var total := 0.0
		for hand in _wheel_hands.keys():
			if not is_instance_valid(hand):
				_wheel_hands.erase(hand)
				continue
			var a := _hand_angle(hand)
			total += wrapf(a - _wheel_hands[hand], -PI, PI)
			_wheel_hands[hand] = a
		wheel_angle = clamp(wheel_angle + total / max(1, _wheel_hands.size()), -WHEEL_LIMIT, WHEEL_LIMIT)
	elif abs(stick) > 0.1:
		wheel_angle = move_toward(wheel_angle, -stick * WHEEL_LIMIT, delta * 6.0)
	else:
		wheel_angle = move_toward(wheel_angle, 0.0, delta * 3.0)
	_wheel_spin.rotation.z = wheel_angle
	var steer := wheel_angle / WHEEL_LIMIT

	# throttle / brake
	if gas > 0.05:
		if speed < -0.5:
			speed = move_toward(speed, 0, 20.0 * delta)
		else:
			speed += gas * 11.0 * delta * (1.0 - speed / MAX_SPEED)
	if brake > 0.05:
		if speed > 0.5:
			speed = move_toward(speed, 0, brake * 22.0 * delta)
		else:
			speed -= brake * 6.0 * delta
	speed = move_toward(speed, 0, (1.2 + abs(speed) * 0.04) * delta)

	# water drowns the engine
	var wy := Game.water_y_at(global_position)
	var submerged := wy - global_position.y
	if submerged > 0.3:
		speed *= pow(0.25, delta)
		_splash_t -= delta
		if _splash_t <= 0.0 and abs(speed) > 1.0:
			_splash_t = 0.15
			FX.burst(get_parent(), global_position + Vector3(0, 0.5, 0), "splash", 6, 3.0, 0.12)
	if submerged > 1.3:
		speed = 0.0
	speed = clamp(speed, -MAX_REVERSE, MAX_SPEED)

	var yaw_rate := speed * tan(steer * 0.6) / WHEELBASE
	rotate_y(yaw_rate * delta)
	var fwd := -global_transform.basis.z
	velocity.x = fwd.x * speed
	velocity.z = fwd.z * speed
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 22.0 * delta
	if submerged > 0.5:
		velocity.y = max(velocity.y, -1.0)
	move_and_slide()

	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var other := c.get_collider()
		if other == null:
			continue
		if other.is_in_group("npc") and abs(speed) > 3.0:
			if not other.is_down():
				other.hit(fwd * speed * 0.7 + Vector3.UP * 4.0, driver != null)
				if driver:
					driver.buzz_both(0.8, 0.15)
		elif other is RigidBody3D:
			other.apply_central_impulse(fwd * speed * 0.3 + Vector3.UP)
		elif other is StaticBody3D and abs(c.get_normal().y) < 0.5 and abs(speed) > 4.0:
			if driver:
				driver.buzz_both(min(1.0, abs(speed) / 15.0), 0.2)
			speed *= -0.25

	# visuals
	for t in _tyres:
		t.rotate_x(-speed * delta / 0.4)
	for p in _front_pivots:
		p.rotation.y = steer * 0.6
	var night := 1.0 - Game.daylight()
	_lights_mat.emission_energy_multiplier = 0.3 + night * 3.0
