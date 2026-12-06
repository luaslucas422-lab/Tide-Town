extends CharacterBody3D
## The player: VR body that follows your headset, stick movement, swimming, driving, wrist watch.
## Works without a headset too (WASD + mouse) for testing on a PC.

const WALK_SPEED := 3.6
const SPRINT_SPEED := 6.5
const SWIM_SPEED := 2.2
const JUMP := 5.0
const GRAVITY := 18.0
const SNAP_ANGLE := 0.5236   # 30 degrees

var xr_mode := false
var origin: XROrigin3D
var camera: XRCamera3D
var left: XRController3D
var right: XRController3D
var driving: Node3D = null
var swimming := false

var _snap_ready := true
var _prev_buttons := {}
var _watch: Label3D
var _toast: Label3D
var _toast_t := 0.0
var _rain: CPUParticles3D
var _mouse := Vector2.ZERO
var _was_in_water := false
var _collision: CollisionShape3D


func _ready() -> void:
	Game.player = self
	collision_layer = 2
	collision_mask = 1 | 4 | 8 | 16
	floor_snap_length = 0.3
	_collision = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	_collision.shape = cap
	_collision.position.y = 0.85
	add_child(_collision)

	origin = XROrigin3D.new()
	add_child(origin)
	camera = XRCamera3D.new()
	camera.near = 0.05
	camera.far = 900.0
	origin.add_child(camera)
	var hand_script := load("res://scripts/hand.gd")
	left = hand_script.new()
	left.is_left = true
	left.player = self
	origin.add_child(left)
	right = hand_script.new()
	right.player = self
	origin.add_child(right)

	xr_mode = get_viewport().use_xr
	if not xr_mode:
		camera.position = Vector3(0, 1.65, 0)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# wrist watch on the left hand
	var face := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.075, 0.012, 0.06)
	face.mesh = bm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.08, 0.1, 0.14)
	face.material_override = fm
	left.add_child(face)
	face.position = Vector3(0, 0.03, 0.12)
	_watch = Label3D.new()
	_watch.font_size = 40
	_watch.pixel_size = 0.0006
	_watch.outline_size = 0
	_watch.modulate = Color(0.6, 1.0, 0.9)
	_watch.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	left.add_child(_watch)
	_watch.position = Vector3(0, 0.037, 0.12)
	_watch.rotation = Vector3(-PI / 2, 0, 0)
	if not xr_mode:
		# no hands on desktop: put the watch text in the corner of the view
		_watch.reparent(camera, false)
		_watch.position = Vector3(-0.28, -0.17, -0.5)
		_watch.rotation = Vector3.ZERO
		_watch.pixel_size = 0.0012

	_toast = Label3D.new()
	_toast.font_size = 64
	_toast.pixel_size = 0.0012
	_toast.outline_size = 12
	_toast.no_depth_test = true
	_toast.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	camera.add_child(_toast)
	_toast.position = Vector3(0, 0.12, -0.9)
	Game.toast.connect(show_toast)

	_rain = CPUParticles3D.new()
	_rain.mesh = FX.quad("rain", Vector2(0.03, 0.35))
	_rain.amount = 500
	_rain.lifetime = 1.0
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(14, 1, 14)
	_rain.direction = Vector3(0.15, -1, 0)
	_rain.spread = 3.0
	_rain.gravity = Vector3(0, -12, 0)
	_rain.initial_velocity_min = 14.0
	_rain.initial_velocity_max = 18.0
	_rain.local_coords = false
	_rain.emitting = false
	add_child(_rain)
	_rain.top_level = true


# --- input abstraction (VR + keyboard) --------------------------------------
func _pressed(ctrl: XRController3D, action: StringName) -> bool:
	var key := str(ctrl.tracker) + str(action)
	var now := ctrl.is_button_pressed(action)
	var was: bool = _prev_buttons.get(key, false)
	_prev_buttons[key] = now
	return now and not was

func move_input() -> Vector2:
	if xr_mode:
		return left.stick()
	return Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))

func gas() -> float:
	return right.trigger() if xr_mode else float(Input.is_key_pressed(KEY_W))

func brake() -> float:
	return left.trigger() if xr_mode else float(Input.is_key_pressed(KEY_S))

func steer_stick() -> float:
	return left.stick().x if xr_mode else float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))

func buzz_both(amp: float, dur: float) -> void:
	left.buzz(amp, dur)
	right.buzz(amp, dur)


func _unhandled_input(event: InputEvent) -> void:
	if xr_mode:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		origin.rotate_y(-event.relative.x * 0.003)
		camera.rotation.x = clamp(camera.rotation.x - event.relative.y * 0.003, -1.4, 1.4)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E: _interact()
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _interact_pressed() -> bool:
	if not xr_mode:
		return false
	var a := _pressed(right, &"ax_button")
	var x := _pressed(left, &"ax_button")
	return a or x


# --- main loop ----------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if _interact_pressed():
		_interact()
	if driving:
		_drive_follow()
		_update_hud(delta)
		return

	# 1) keep the body under the headset (room-scale walking)
	if xr_mode:
		var off := camera.global_position - global_position
		off.y = 0
		if off.length() > 0.03:
			var before := global_position
			move_and_collide(off)
			origin.global_position -= global_position - before

	# 2) snap turn on right stick
	if xr_mode:
		var rx: float = right.stick().x
		if abs(rx) > 0.7 and _snap_ready:
			_snap_ready = false
			_rotate_around_head(-sign(rx) * SNAP_ANGLE)
		elif abs(rx) < 0.3:
			_snap_ready = true

	# 3) stick / keyboard movement relative to where you look
	var mv := move_input()
	var yaw_basis := Basis(Vector3.UP, _head_yaw())
	var dir := yaw_basis * Vector3(mv.x, 0, -mv.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var sprint := (left.is_button_pressed(&"primary_click") if xr_mode else Input.is_key_pressed(KEY_SHIFT))
	var water_y := Game.water_y_at(global_position)
	var head_y := camera.global_position.y
	swimming = water_y - global_position.y > 1.25
	if swimming != _was_in_water and swimming:
		FX.burst(get_parent(), Vector3(global_position.x, water_y, global_position.z), "splash", 16, 3.5, 0.14)
	_was_in_water = swimming

	var spd := SWIM_SPEED if swimming else (SPRINT_SPEED if sprint else WALK_SPEED)
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if swimming:
		# float with your head just above the surface, bob on the waves
		var want := water_y - (head_y - global_position.y) + 0.25
		velocity.y = clamp((want - global_position.y) * 3.0, -2.0, 2.5)
	else:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		var jump := _pressed(right, &"by_button") if xr_mode else Input.is_key_pressed(KEY_SPACE)
		if jump and is_on_floor():
			velocity.y = JUMP
	move_and_slide()
	if global_position.y < -20.0:
		teleport(Vector3(0, 2.0, 6))
	_update_hud(delta)


func _head_yaw() -> float:
	var f := -camera.global_transform.basis.z
	return atan2(-f.x, -f.z)


func _rotate_around_head(angle: float) -> void:
	var t := origin.global_transform
	var pivot := camera.global_position
	t.origin -= pivot
	t = t.rotated(Vector3.UP, angle)
	t.origin += pivot
	origin.global_transform = t


func teleport(pos: Vector3) -> void:
	if driving:
		_exit_car()
	var cam_off := camera.global_position - global_position
	cam_off.y = 0
	global_position = pos
	velocity = Vector3.ZERO
	origin.global_position -= cam_off


# --- cars ---------------------------------------------------------------------
func _interact() -> void:
	if driving:
		_exit_car()
		return
	var best: Node3D = null
	var best_d := 3.2
	for c in get_tree().get_nodes_in_group("car"):
		var d: float = c.global_position.distance_to(global_position)
		if d < best_d:
			best = c
			best_d = d
	if best:
		_enter_car(best)
	else:
		show_toast("Press A/X next to a car to drive", Color(0.8, 0.9, 1))


func _enter_car(car: Node3D) -> void:
	driving = car
	car.driver = self
	_collision.disabled = true
	global_transform = car.seat.global_transform
	velocity = Vector3.ZERO
	if xr_mode:
		# recenter: face forward and sit your eyes 0.7 m above the seat
		var f := -camera.transform.basis.z
		var cam_yaw := atan2(-f.x, -f.z)
		origin.rotation = Vector3(0, -cam_yaw, 0)
		var cp := origin.basis * camera.position
		origin.position = Vector3(-cp.x, 0.7 - camera.position.y, -cp.z)
	else:
		origin.rotation = Vector3.ZERO
		origin.position = Vector3(0, -0.85, 0)
	show_toast("Grab the wheel! RT gas, LT brake, A/X to get out", Color(1, 0.9, 0.5))


func _drive_follow() -> void:
	global_transform = driving.seat.global_transform


func _exit_car() -> void:
	var car := driving
	var keep := origin.global_transform
	driving = null
	car.driver = null
	for h in [left, right]:
		if h.on_wheel:
			car.release_wheel(h)
			h.on_wheel = null
	var exit_pos: Vector3 = car.door.global_position
	global_transform = Transform3D(Basis(), exit_pos + Vector3(0, 0.3, 0))
	origin.global_transform = keep
	origin.rotation.x = 0
	origin.rotation.z = 0
	origin.position.y = 0.0
	var cam_off := camera.global_position - global_position
	cam_off.y = 0
	origin.global_position -= cam_off
	if not xr_mode:
		origin.position = Vector3(0, 0, 0)
	_collision.disabled = false


# --- HUD ------------------------------------------------------------------------
func show_toast(text: String, color: Color = Color.WHITE) -> void:
	_toast.text = text
	_toast.modulate = color
	_toast.outline_modulate = Color(0, 0, 0, 1)
	_toast_t = 2.5


func _update_hud(delta: float) -> void:
	_toast_t -= delta
	_toast.visible = _toast_t > 0.0
	if _toast.visible and _toast_t < 0.6:
		_toast.modulate.a = _toast_t / 0.6
		_toast.outline_modulate.a = _toast_t / 0.6
	var stars := ""
	for i in 5:
		stars += "*" if i < Game.wanted else "."
	_watch.text = "$%d  %s\n%s  %s\n%s" % [Game.money, stars, Game.clock_text(), Game.WEATHER_NAMES[Game.weather], Game.tide_text()]
	var want_amount := 500 if Game.rain > 0.7 else 200
	if _rain.amount != want_amount:
		_rain.amount = want_amount
	_rain.emitting = Game.rain > 0.05
	_rain.global_position = camera.global_position + Vector3(0, 8, 0)
