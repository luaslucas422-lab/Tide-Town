extends Node3D
## Boots OpenXR, builds the world, spawns everything and runs sky / weather / police.

const NPC_COUNT := 26

var world: Node3D
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var player: CharacterBody3D
var _flash := 0.0
var _flash_timer := 6.0
var _police_timer := 0.0
var _shot_mode := false
var _xr := false


func _ready() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr and xr.is_initialized():
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.physics_ticks_per_second = 72
		_xr = true
	_shot_mode = "--shots" in OS.get_cmdline_user_args()

	_setup_environment()
	world = load("res://scripts/world.gd").new()
	world.name = "World"
	add_child(world)
	world.build()
	Game.world = world

	player = load("res://scripts/player.gd").new()
	player.name = "Player"
	add_child(player)
	player.global_position = Vector3(0, 1.7, 6.5)

	_spawn_car(Vector3(8, 1.6, 17), Color(1.0, 0.42, 0.5), PI / 2)
	_spawn_car(Vector3(-30, 1.6, 19.5), Color(0.35, 0.8, 1.0), -PI / 2)
	_spawn_car(Vector3(95, 1.6, 60), Color(1.0, 0.85, 0.3), 0.0)
	_spawn_car(Vector3(-20, 1.8, -8), Color(0.5, 1.0, 0.6), 0.4)    # beach buggy spot

	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var pts: Array[Vector3] = world.sidewalk_points
	for i in NPC_COUNT:
		var n := _spawn_npc(false)
		n.global_position = pts[rng.randi() % pts.size()]

	# treasure: one on the sandbar (low tide only), one chest deep in the cave
	var t1: Node3D = load("res://scripts/treasure.gd").new()
	t1.value = 150
	add_child(t1)
	t1.global_position = Vector3(85, world.beach_height(85, -75), -75)
	var t2: Node3D = load("res://scripts/treasure.gd").new()
	t2.value = 400
	t2.is_chest = true
	add_child(t2)
	t2.global_position = Vector3(-178, world.beach_height(-178, -37), -37)

	Game.toast.emit("Welcome to TIDE TOWN", Color(1, 0.85, 0.5))
	if _shot_mode:
		_run_screenshots()


func _spawn_car(pos: Vector3, color: Color, yaw: float) -> Node3D:
	var car: CharacterBody3D = load("res://scripts/car.gd").new()
	car.body_color = color
	add_child(car)
	car.global_position = pos
	car.rotation.y = yaw
	return car


func _spawn_npc(police: bool) -> CharacterBody3D:
	var n: CharacterBody3D = load("res://scripts/npc.gd").new()
	n.is_police = police
	n.points = world.sidewalk_points
	add_child(n)
	return n


func _setup_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = 0.002
	env.fog_sky_affect = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = not _xr   # shadows are too heavy for Quest
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.0
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(moon)


func _process(delta: float) -> void:
	_update_sky(delta)
	_update_police(delta)


func _update_sky(delta: float) -> void:
	var a := Game.sun_angle()
	var s := sin(a)
	var day := Game.daylight()
	var sunset: float = clamp(1.0 - abs(s - 0.08) / 0.3, 0.0, 1.0)
	var dark := Game.storm_dark
	var sun_dir := Vector3(cos(a), s, -0.35).normalized()
	sun.look_at_from_position(Vector3.ZERO, -sun_dir, Vector3.UP if abs(sun_dir.y) < 0.99 else Vector3.FORWARD)
	sun.light_energy = clamp(s * 4.0, 0.0, 1.0) * (1.0 - dark * 0.7) * 0.55
	sun.light_color = Color(1, 0.95, 0.85).lerp(Color(1, 0.6, 0.35), sunset)
	sun.visible = sun.light_energy > 0.01
	var moon_dir := -sun_dir
	moon.look_at_from_position(Vector3.ZERO, -moon_dir + Vector3(0.001, 0, 0), Vector3.UP)
	moon.light_energy = (1.0 - day) * 0.25

	var top := Color(0.02, 0.03, 0.09).lerp(Color(0.18, 0.45, 0.85), day)
	var hor := Color(0.06, 0.08, 0.17).lerp(Color(0.68, 0.84, 0.96), day)
	hor = hor.lerp(Color(1.0, 0.55, 0.32), sunset * 0.85)
	top = top.lerp(Color(0.35, 0.3, 0.55), sunset * 0.4)
	var grey := Color(0.32, 0.34, 0.38) * (0.25 + day * 0.75)
	top = top.lerp(grey, dark)
	hor = hor.lerp(grey * 1.2, dark)
	# lightning
	_flash = max(0.0, _flash - delta * 6.0)
	if Game.storm_dark > 0.4:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_flash_timer = randf_range(3.0, 12.0) * (1.6 - Game.storm_dark)
			_flash = 1.0
	top = top.lerp(Color(0.9, 0.92, 1.0), _flash * 0.8)
	hor = hor.lerp(Color(0.9, 0.92, 1.0), _flash * 0.8)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	sky_mat.ground_bottom_color = hor * 0.5
	env.ambient_light_color = hor.lerp(top, 0.5)
	env.ambient_light_energy = 0.35 + day * 0.15 + _flash * 1.5
	env.fog_light_color = hor
	env.fog_density = 0.0015 + Game.fog * 0.03 + dark * 0.004


func _update_police(delta: float) -> void:
	_police_timer -= delta
	if _police_timer > 0.0 or player == null:
		return
	_police_timer = 2.0
	var cops := get_tree().get_nodes_in_group("police")
	var want: int = 0 if Game.wanted == 0 else mini(6, 1 + Game.wanted)
	if cops.size() < want:
		# spawn on a sidewalk point 25-60 m away
		var pts: Array[Vector3] = world.sidewalk_points
		for i in 20:
			var p: Vector3 = pts[randi() % pts.size()]
			var d := p.distance_to(player.global_position)
			if d > 25.0 and d < 60.0:
				var cop := _spawn_npc(true)
				cop.global_position = p
				break
	elif Game.wanted == 0:
		for c in cops:
			if c.global_position.distance_to(player.global_position) > 40.0:
				c.queue_free()


# --- automated screenshots for checking the look without a headset -------------
func _run_screenshots() -> void:
	var shots := [
		["beach_day", 11.0, Vector3(-12, 3.5, -2), Vector3(40, 2.0, -40), Game.Weather.CLEAR],
		["city_street", 13.0, Vector3(22, 3.0, 30), Vector3(-30, 6.0, 120), Game.Weather.CLEAR],
		["pier_sunset", 17.8, Vector3(52, 4.5, -60), Vector3(60, 2.0, 5), Game.Weather.CLEAR],
		["night_city", 22.0, Vector3(0, 8.0, -20), Vector3(0, 10, 60), Game.Weather.CLEAR],
		["storm_sea", 14.0, Vector3(30, 3.5, -8), Vector3(40, 0.0, -80), Game.Weather.HURRICANE],
		["cave_lowtide", 12.0, Vector3(-178, 1.8, -62), Vector3(-178, 0.3, -38), Game.Weather.CLEAR],
	]
	await get_tree().create_timer(1.0).timeout
	player.set_physics_process(false)
	for s in shots:
		Game.hours = s[1]
		Game.weather = s[4]
		var storm: bool = s[4] == Game.Weather.HURRICANE
		Game.wave_amp = 1.25 if storm else 0.3
		Game.rain = 1.0 if storm else 0.0
		Game.storm_dark = 0.8 if storm else 0.0
		Game.fog = 0.45 if storm else 0.0
		Game.clock = 0.0 if s[0] != "cave_lowtide" else Game.TIDE_PERIOD * 0.5 - 0.6 * Game.TIDE_PERIOD / TAU
		player.global_position = s[2] - Vector3(0, 1.65, 0)
		player.camera.global_position = s[2]
		player.camera.look_at(s[3], Vector3.UP)
		for i in 12:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("/tmp/shots/%s.png" % s[0])
		print("shot ", s[0])
	get_tree().quit()
