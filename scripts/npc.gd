extends CharacterBody3D
## Blocky beach-goer / cop. Walks between sidewalk points, panics, gets knocked down, chases.

enum State { WALK, PANIC, DOWN, CHASE }

var is_police := false
var state: int = State.WALK
var target := Vector3.ZERO
var wallet := 0
var points: Array[Vector3] = []

var _model: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _walk_t := 0.0
var _down_t := 0.0
var _panic_t := 0.0
var _panic_from := Vector3.ZERO
var _stuck_t := 0.0
var _catch_t := 0.0
var _speed := 1.4
var _rng := RandomNumberGenerator.new()

const SKIN := [Color(0.98, 0.84, 0.7), Color(0.87, 0.67, 0.5), Color(0.67, 0.47, 0.32), Color(0.45, 0.3, 0.2)]
const SHIRTS := [Color(1, 0.5, 0.5), Color(0.5, 0.8, 1), Color(1, 0.9, 0.4), Color(0.6, 1, 0.7), Color(1, 0.6, 0.9), Color(1, 1, 1), Color(0.95, 0.6, 0.3)]
const SHORTS := [Color(0.2, 0.3, 0.6), Color(0.9, 0.85, 0.7), Color(0.3, 0.3, 0.3), Color(0.9, 0.3, 0.3), Color(0.3, 0.6, 0.6)]


func _ready() -> void:
	_rng.randomize()
	add_to_group("npc")
	if is_police:
		add_to_group("police")
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 8
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	_build_model()
	wallet = 0 if is_police else _rng.randi_range(15, 120)
	_speed = 5.4 if is_police else _rng.randf_range(1.1, 1.6)
	_pick_target()


func _m(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m


func _part(parent: Node3D, pos: Vector3, size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_model() -> void:
	_model = Node3D.new()
	add_child(_model)
	var skin := _m(SKIN[_rng.randi() % SKIN.size()])
	var shirt := _m(Color(0.15, 0.25, 0.6) if is_police else SHIRTS[_rng.randi() % SHIRTS.size()])
	var shorts := _m(Color(0.1, 0.12, 0.25) if is_police else SHORTS[_rng.randi() % SHORTS.size()])
	for side in [-1, 1]:
		var hip := Node3D.new()
		_model.add_child(hip)
		hip.position = Vector3(0.11 * side, 0.85, 0)
		_part(hip, Vector3(0, -0.2, 0), Vector3(0.17, 0.4, 0.18), shorts)
		_part(hip, Vector3(0, -0.6, 0), Vector3(0.14, 0.42, 0.14), shorts if is_police else skin)
		_part(hip, Vector3(0, -0.82, -0.04), Vector3(0.15, 0.06, 0.24), _m(Color(0.1, 0.1, 0.1)) if is_police else _m(Color(0.95, 0.95, 0.9)))
		_legs.append(hip)
		var sh := Node3D.new()
		_model.add_child(sh)
		sh.position = Vector3(0.29 * side, 1.42, 0)
		_part(sh, Vector3(0, -0.15, 0), Vector3(0.13, 0.3, 0.14), shirt)
		_part(sh, Vector3(0, -0.45, 0), Vector3(0.11, 0.32, 0.11), skin)
		_arms.append(sh)
	_part(_model, Vector3(0, 1.17, 0), Vector3(0.46, 0.6, 0.26), shirt)
	_part(_model, Vector3(0, 1.66, 0), Vector3(0.3, 0.32, 0.3), skin)
	_part(_model, Vector3(0, 1.72, -0.151), Vector3(0.22, 0.05, 0.01), _m(Color(0.1, 0.1, 0.1)))  # eyes / sunglasses
	if is_police:
		_part(_model, Vector3(0, 1.86, 0), Vector3(0.34, 0.1, 0.34), _m(Color(0.1, 0.12, 0.3)))
		_part(_model, Vector3(0, 1.82, -0.18), Vector3(0.3, 0.03, 0.12), _m(Color(0.1, 0.12, 0.3)))
		_part(_model, Vector3(0.12, 1.32, -0.135), Vector3(0.07, 0.08, 0.01), _m(Color(1, 0.85, 0.2)))
	else:
		var hair := _m([Color(0.15, 0.1, 0.05), Color(0.9, 0.75, 0.4), Color(0.4, 0.2, 0.1), Color(0.05, 0.05, 0.05)][_rng.randi() % 4])
		_part(_model, Vector3(0, 1.84, 0.02), Vector3(0.32, 0.08, 0.32), hair)
		# back pocket wallet bump
		_part(_model, Vector3(0.1, 0.8, 0.14), Vector3(0.1, 0.12, 0.03), _m(Color(0.35, 0.2, 0.1)))


func pocket_position() -> Vector3:
	return global_transform * Vector3(0.1, 0.8, 0.16)


func is_down() -> bool:
	return state == State.DOWN


func _pick_target() -> void:
	if points.is_empty():
		target = global_position + Vector3(_rng.randf_range(-10, 10), 0, _rng.randf_range(-10, 10))
		return
	# prefer nearby points so people stroll rather than cross the map
	var best := points[_rng.randi() % points.size()]
	for i in 6:
		var c: Vector3 = points[_rng.randi() % points.size()]
		var d := c.distance_to(global_position)
		if d > 6.0 and d < best.distance_to(global_position):
			best = c
	target = best


func panic(from: Vector3) -> void:
	if is_police or state == State.DOWN:
		return
	state = State.PANIC
	_panic_t = 6.0
	_panic_from = from


func hit(force: Vector3, by_player: bool) -> void:
	if state == State.DOWN:
		return
	state = State.DOWN
	_down_t = 4.0
	velocity = force
	var flat := Vector3(force.x, 0, force.z)
	if flat.length() > 0.1:
		look_at(global_position - flat, Vector3.UP)
	_model.rotation.x = PI / 2.2
	_model.position = Vector3(0, 0.2, 0)
	if wallet > 0 and _rng.randf() < 0.75:
		_drop_wallet()
	if by_player:
		Game.crime(global_position, self, 2 if is_police else 1)


func try_pickpocket(hand: Node3D) -> void:
	if is_police or state == State.DOWN:
		return
	if wallet <= 0:
		Game.toast.emit("Empty pockets", Color(0.8, 0.8, 0.8))
		return
	var to_player: Vector3 = Game.player.global_position - global_position
	to_player.y = 0
	var fwd := -global_transform.basis.z
	var sneaky: bool = fwd.dot(to_player.normalized()) < 0.25 and hand.velocity.length() < 1.6
	if sneaky or _rng.randf() < 0.35:
		Game.add_money(wallet)
		wallet = 0
		FX.burst(get_parent(), pocket_position(), "cash", 10, 1.5, 0.08)
		hand.buzz(0.4, 0.1)
		if not sneaky:
			panic(Game.player.global_position)
			Game.crime(global_position, null)
	else:
		Game.toast.emit("They felt that!", Color(1, 0.6, 0.3))
		panic(Game.player.global_position)
		Game.crime(global_position, null)


func _drop_wallet() -> void:
	var w: RigidBody3D = load("res://scripts/floaty.gd").new()
	w.cash = wallet
	w.float_radius = 0.06
	wallet = 0
	w.collision_layer = 16
	w.collision_mask = 1 | 16
	w.mass = 0.2
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.14, 0.04, 0.1)
	cs.shape = sh
	w.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sh.size
	mi.mesh = bm
	mi.material_override = _m(Color(0.4, 0.22, 0.1))
	w.add_child(mi)
	w.add_to_group("grabbable")
	get_parent().add_child(w)
	w.global_position = global_position + Vector3(0, 1.0, 0)
	w.linear_velocity = Vector3(_rng.randf_range(-1, 1), 2.5, _rng.randf_range(-1, 1))


func _physics_process(delta: float) -> void:
	var player := Game.player
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	var move := Vector3.ZERO
	match state:
		State.DOWN:
			velocity.x = move_toward(velocity.x, 0, 8 * delta)
			velocity.z = move_toward(velocity.z, 0, 8 * delta)
			_down_t -= delta
			if _down_t <= 0.0:
				_model.rotation = Vector3.ZERO
				_model.position = Vector3.ZERO
				state = State.CHASE if (is_police and Game.wanted > 0) else (State.WALK if is_police else State.PANIC)
				_panic_t = 5.0
				_panic_from = player.global_position if player else global_position
			move_and_slide()
			return
		State.WALK:
			if is_police and Game.wanted > 0:
				state = State.CHASE
			var to := target - global_position
			to.y = 0
			if to.length() < 1.2:
				_pick_target()
			move = to.normalized() * _speed * (0.35 if is_police else 1.0)
		State.PANIC:
			_panic_t -= delta
			var away := global_position - _panic_from
			away.y = 0
			move = away.normalized() * 4.2
			if _panic_t <= 0.0:
				state = State.WALK
				_pick_target()
		State.CHASE:
			if Game.wanted <= 0 or player == null:
				state = State.WALK
			else:
				var to2 := player.global_position - global_position
				to2.y = 0
				move = to2.normalized() * _speed
				var driving: bool = player.driving != null
				if to2.length() < 1.4 and not driving:
					_catch_t += delta
					if _catch_t > 1.0:
						_catch_t = 0.0
						Game.busted()
						return
				else:
					_catch_t = max(0.0, _catch_t - delta)
	# in the sea? swim slowly and turn back
	if Game.water_y_at(global_position) > global_position.y + 1.0:
		move *= 0.4
		velocity.y = max(velocity.y, 1.0)
		if state == State.WALK:
			_pick_target()
	velocity.x = move.x
	velocity.z = move.z
	move_and_slide()
	# face movement + walk cycle
	var flat := Vector3(velocity.x, 0, velocity.z)
	var spd := flat.length()
	if spd > 0.2:
		var look_target := global_position + flat
		var desired := global_transform.looking_at(look_target, Vector3.UP).basis
		global_transform.basis = global_transform.basis.slerp(desired.orthonormalized(), clamp(delta * 8.0, 0.0, 1.0)).orthonormalized()
	_walk_t += delta * spd * 2.4
	var swing: float = sin(_walk_t) * clamp(spd / 2.0, 0.0, 0.9)
	_legs[0].rotation.x = swing
	_legs[1].rotation.x = -swing
	_arms[0].rotation.x = -swing
	_arms[1].rotation.x = swing
	if state == State.PANIC:
		_arms[0].rotation.x = PI * 0.9
		_arms[1].rotation.x = PI * 0.9
	# stuck against a wall -> new target
	if state == State.WALK and spd < 0.3:
		_stuck_t += delta
		if _stuck_t > 1.5:
			_stuck_t = 0.0
			_pick_target()
	else:
		_stuck_t = 0.0
