extends Node3D
## Builds the whole coastal city in code: beach, sea, boardwalk, roads, buildings, pier, cave.
## Layout: X runs along the coast, the sea is toward -Z, the city toward +Z.

const L_WORLD := 1
const L_PROPS := 16

const AVENUES := [-150.0, -90.0, -30.0, 30.0, 90.0, 150.0]   # roads running inland (along Z)
const STREETS := [17.0, 80.0, 140.0, 200.0]                   # roads running along the coast (along X)
const ROAD_W := 10.0
const CITY_X := 205.0
const CITY_Z := 255.0

var rng := RandomNumberGenerator.new()
var sidewalk_points: Array[Vector3] = []
var ocean_mat: ShaderMaterial
var ocean_node: MeshInstance3D
var sand_mat: ShaderMaterial
var night_mats: Array[ShaderMaterial] = []
var lamp_mat: StandardMaterial3D
var _mats := {}


func build() -> void:
	rng.seed = 4242
	_build_beach()
	_build_sea()
	_build_city_ground()
	_build_roads()
	_build_blocks()
	_build_boardwalk()
	_build_pier(Vector3(60, 0, 0))
	_build_cave(Vector3(-178, 0, -40))
	_build_lifeguard_tower(Vector3(-40, 0, -11))
	_build_beach_props()
	_build_bounds()


func _process(_delta: float) -> void:
	var night := 1.0 - Game.daylight()
	if ocean_node:
		ocean_node.position.y = Game.tide
	if ocean_mat:
		ocean_mat.set_shader_parameter("tide", Game.tide)
		ocean_mat.set_shader_parameter("wtime", Game.clock)
		ocean_mat.set_shader_parameter("amp", Game.wave_amp)
		ocean_mat.set_shader_parameter("night", night)
		ocean_mat.set_shader_parameter("dark", Game.storm_dark)
	if sand_mat:
		sand_mat.set_shader_parameter("tide", Game.tide)
	for m in night_mats:
		m.set_shader_parameter("night", night)
	if lamp_mat:
		lamp_mat.emission_energy_multiplier = 0.2 + night * 3.0


# --- helpers ---------------------------------------------------------------
func mat(color: Color, rough := 0.9) -> StandardMaterial3D:
	var key := "%s_%s" % [color.to_html(), rough]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic_specular = 0.2
	_mats[key] = m
	return m

func shader_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	night_mats.append(m)
	return m

func box(pos: Vector3, size: Vector3, material: Material, collide := true, parent: Node = null, rot_y := 0.0) -> MeshInstance3D:
	if parent == null:
		parent = self
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = L_WORLD
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
		mi.add_child(body)
	parent.add_child(mi)
	mi.position = pos
	mi.rotation.y = rot_y
	return mi

func cylinder(pos: Vector3, radius: float, height: float, material: Material, collide := false, sides := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = material
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = L_WORLD
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = radius
		sh.height = height
		cs.shape = sh
		body.add_child(cs)
		mi.add_child(body)
	add_child(mi)
	mi.position = pos
	return mi

static func beach_height(x: float, z: float) -> float:
	var h := Game.BEACH_TOP + z * Game.BEACH_SLOPE
	# sandbar off the pier, only dry at low tide
	h += 1.25 * exp(-pow((z + 75.0) / 7.0, 2.0)) * exp(-pow((x - 85.0) / 28.0, 2.0))
	# gentle dunes on the upper beach
	if z > -20.0:
		h += 0.25 * sin(x * 0.11) * sin(z * 0.3) * smoothstep(-20.0, -8.0, z)
	return min(h, Game.BEACH_TOP)


# --- beach & sea -----------------------------------------------------------
func _build_beach() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 2.0
	var x0 := -CITY_X - 5.0
	var x1 := CITY_X + 5.0
	var z0 := -140.0
	var z1 := 0.0
	var nx := int((x1 - x0) / step)
	var nz := int((z1 - z0) / step)
	for iz in nz:
		for ix in nx:
			var xa := x0 + ix * step
			var za := z0 + iz * step
			var pts := [
				Vector3(xa, beach_height(xa, za), za),
				Vector3(xa + step, beach_height(xa + step, za), za),
				Vector3(xa + step, beach_height(xa + step, za + step), za + step),
				Vector3(xa, beach_height(xa, za + step), za + step),
			]
			for idx in [0, 1, 2, 0, 2, 3]:
				var v: Vector3 = pts[idx]
				var e := 0.5
				var n := Vector3(beach_height(v.x - e, v.z) - beach_height(v.x + e, v.z), 2.0 * e,
					beach_height(v.x, v.z - e) - beach_height(v.x, v.z + e)).normalized()
				st.set_normal(n)
				st.set_color(Color(1, 1, 1))
				st.add_vertex(v)
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	sand_mat = shader_mat("res://shaders/sand.gdshader")
	mi.material_override = sand_mat
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = L_WORLD
	var cs := CollisionShape3D.new()
	var tri := mesh.create_trimesh_shape()
	tri.backface_collision = true
	cs.shape = tri
	body.add_child(cs)
	mi.add_child(body)
	# deep sea floor beyond the beach mesh
	box(Vector3(0, -4.7, -400), Vector3(900, 1, 520), mat(Color(0.55, 0.48, 0.35)))

func _build_sea() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 520)
	pm.subdivide_width = 180
	pm.subdivide_depth = 110
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	ocean_mat = ShaderMaterial.new()
	ocean_mat.shader = load("res://shaders/ocean.gdshader")
	mi.material_override = ocean_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Ocean"
	add_child(mi)
	mi.position = Vector3(0, 0, -260)
	ocean_node = mi


# --- city ------------------------------------------------------------------
func _build_city_ground() -> void:
	box(Vector3(0, 0.5, CITY_Z / 2.0), Vector3(CITY_X * 2.0 + 10, 2.0, CITY_Z), mat(Color(0.52, 0.5, 0.47)))
	# seawall lip between beach and boardwalk
	box(Vector3(0, 1.45, 0.4), Vector3(CITY_X * 2.0 + 10, 0.3, 0.8), mat(Color(0.66, 0.62, 0.55)))

func _road(center: Vector3, size: Vector3, axis: float, c: float) -> void:
	var m := shader_mat("res://shaders/road.gdshader")
	m.set_shader_parameter("axis", axis)
	m.set_shader_parameter("center", c)
	box(center, size, m, false)

func _build_roads() -> void:
	for z in STREETS:
		_road(Vector3(0, 1.52, z), Vector3(CITY_X * 2.0, 0.04, ROAD_W), 0.0, z)
	for x in AVENUES:
		var zs: float = STREETS[0] + ROAD_W / 2.0
		_road(Vector3(x, 1.515, (zs + CITY_Z) / 2.0), Vector3(ROAD_W, 0.04, CITY_Z - zs), 1.0, x)

func _build_blocks() -> void:
	var xs := [-CITY_X] + AVENUES + [CITY_X]
	var zs := STREETS + [CITY_Z]
	var palette := [Color(0.93, 0.6, 0.52), Color(0.45, 0.76, 0.72), Color(0.93, 0.78, 0.45),
		Color(0.66, 0.58, 0.88), Color(0.82, 0.8, 0.74), Color(0.5, 0.64, 0.88), Color(0.93, 0.52, 0.66)]
	var bmats: Array[ShaderMaterial] = []
	for i in palette.size():
		var m := shader_mat("res://shaders/building.gdshader")
		m.set_shader_parameter("base_color", palette[i])
		m.set_shader_parameter("seed", float(i) * 3.1)
		bmats.append(m)
	var sidewalk := mat(Color(0.6, 0.58, 0.55))
	var grass := mat(Color(0.42, 0.7, 0.35))
	var police_done := false
	for iz in range(zs.size() - 1):
		for ix in range(xs.size() - 1):
			var bx0: float = xs[ix] + (ROAD_W / 2.0 if ix > 0 else 0.0)
			var bx1: float = xs[ix + 1] - (ROAD_W / 2.0 if ix + 1 < xs.size() - 1 else 0.0)
			var bz0: float = zs[iz] + ROAD_W / 2.0
			var bz1: float = zs[iz + 1] - (ROAD_W / 2.0 if iz + 1 < zs.size() - 1 else 0.0)
			var cx := (bx0 + bx1) / 2.0
			var cz := (bz0 + bz1) / 2.0
			var w := bx1 - bx0
			var d := bz1 - bz0
			# raised sidewalk slab
			box(Vector3(cx, 1.55, cz), Vector3(w, 0.1, d), sidewalk, false)
			for k in 10:
				var t := float(k) / 10.0
				sidewalk_points.append(Vector3(lerp(bx0 + 1.5, bx1 - 1.5, t), 1.7, bz0 + 1.5))
				sidewalk_points.append(Vector3(lerp(bx0 + 1.5, bx1 - 1.5, t), 1.7, bz1 - 1.5))
			var inner_x0 := bx0 + 3.5
			var inner_x1 := bx1 - 3.5
			var inner_z0 := bz0 + 3.5
			var inner_z1 := bz1 - 3.5
			# police station: first block behind the coast road, west side
			if not police_done and iz == 1 and ix == 2:
				police_done = true
				var pm := shader_mat("res://shaders/building.gdshader")
				pm.set_shader_parameter("base_color", Color(0.25, 0.4, 0.8))
				var ph := 12.0
				box(Vector3(cx, 1.5 + ph / 2.0, (inner_z0 + inner_z1) / 2.0 + 6.0), Vector3(inner_x1 - inner_x0, ph, inner_z1 - inner_z0 - 12.0), pm)
				_sign(Vector3(cx, 1.5 + ph + 1.2, inner_z0 + 6.0), "POLICE", Color(0.5, 0.7, 1.0))
				Game.police_spawn = Vector3(cx, 1.7, bz0 + 2.0)
				continue
			if rng.randf() < 0.15 and iz > 0:
				# small park with palms
				box(Vector3(cx, 1.62, cz), Vector3(w - 6, 0.1, d - 6), grass, false)
				for p in 5:
					_palm(Vector3(rng.randf_range(inner_x0, inner_x1), 1.6, rng.randf_range(inner_z0, inner_z1)))
				continue
			# split block into a grid of lots
			var lots_x := 2 if w < 60 else 3
			var lots_z := 2
			var lw := (inner_x1 - inner_x0) / lots_x
			var ld := (inner_z1 - inner_z0) / lots_z
			var far: float = clamp((cz - 20.0) / 220.0, 0.0, 1.0)
			for lx in lots_x:
				for lz in lots_z:
					if rng.randf() < 0.12:
						continue
					var sx := lw * rng.randf_range(0.7, 0.95)
					var sz := ld * rng.randf_range(0.7, 0.95)
					var h := rng.randf_range(7.0, 16.0) + far * rng.randf_range(4.0, 34.0)
					var px := inner_x0 + lw * (lx + 0.5)
					var pz := inner_z0 + ld * (lz + 0.5)
					box(Vector3(px, 1.5 + h / 2.0, pz), Vector3(sx, h, sz), bmats[rng.randi() % bmats.size()])
					if rng.randf() < 0.35:
						# rooftop box (AC unit / water tank)
						box(Vector3(px + rng.randf_range(-2, 2), 1.5 + h + 0.8, pz), Vector3(2.5, 1.6, 2.5), mat(Color(0.6, 0.6, 0.62)), false)
	# street lamps along the coast road
	lamp_mat = StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1, 0.9, 0.6)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1, 0.82, 0.5)
	var pole := mat(Color(0.25, 0.27, 0.3))
	var x := -CITY_X + 8.0
	while x < CITY_X:
		cylinder(Vector3(x, 3.6, 11.0), 0.08, 4.2, pole)
		box(Vector3(x, 5.7, 11.0), Vector3(0.5, 0.25, 0.5), lamp_mat, false)
		x += 24.0

func _sign(pos: Vector3, text: String, color: Color, px := 0.02) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 160
	l.pixel_size = px
	l.modulate = color
	l.outline_size = 24
	l.outline_modulate = Color(0, 0, 0)
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	add_child(l)
	l.position = pos
	l.rotation.y = PI


func _build_boardwalk() -> void:
	var wood := mat(Color(0.66, 0.48, 0.3))
	box(Vector3(0, 1.56, 6.0), Vector3(CITY_X * 2.0, 0.12, 9.0), wood, false)
	var x := -CITY_X + 6.0
	while x < CITY_X:
		sidewalk_points.append(Vector3(x, 1.7, 4.0))
		sidewalk_points.append(Vector3(x, 1.7, 8.5))
		if int(x) % 2 == 0 and abs(x - 60.0) > 8.0:
			_palm(Vector3(x, 1.6, 10.4))
		x += 14.0
	# kiosks (future job spots)
	_kiosk(Vector3(-20, 1.6, 6.5), Color(1.0, 0.55, 0.7), "ICE CREAM")
	_kiosk(Vector3(110, 1.6, 6.5), Color(0.4, 0.8, 1.0), "SURF SHOP")
	_kiosk(Vector3(-110, 1.6, 6.5), Color(1.0, 0.8, 0.3), "BAIT & TACKLE")

func _kiosk(pos: Vector3, color: Color, text: String) -> void:
	box(pos + Vector3(0, 1.2, 0), Vector3(4, 2.4, 3), mat(color))
	box(pos + Vector3(0, 2.6, 0.4), Vector3(4.6, 0.25, 4.0), mat(Color(1, 1, 1)), false)
	var l := Label3D.new()
	l.text = text
	l.font_size = 90
	l.pixel_size = 0.012
	l.outline_size = 16
	l.outline_modulate = Color(0, 0, 0)
	add_child(l)
	l.position = pos + Vector3(0, 3.1, -1.6)
	l.rotation.y = PI

func _palm(base: Vector3) -> void:
	var trunk := mat(Color(0.55, 0.4, 0.25))
	var leaf := mat(Color(0.2, 0.62, 0.3))
	var h := rng.randf_range(5.0, 8.0)
	var lean := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
	var segs := 5
	for i in segs:
		var t := float(i) / segs
		var p := base + Vector3(0, h * (t + 0.1), 0) + lean * t * t * 2.0
		var c := cylinder(p, 0.22 - t * 0.06, h / segs + 0.05, trunk, false, 6)
	var top := base + Vector3(0, h, 0) + lean * 2.0
	for i in 7:
		var a := TAU * i / 7.0 + rng.randf() * 0.3
		var lf := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.06, 2.8)
		lf.mesh = bm
		lf.material_override = leaf
		add_child(lf)
		lf.position = top
		lf.rotation = Vector3(0.45, a, 0)
		lf.translate_object_local(Vector3(0, 0, -1.3))
	# trunk collision
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.25
	sh.height = h
	cs.shape = sh
	body.add_child(cs)
	add_child(body)
	body.position = base + Vector3(0, h / 2.0, 0)


func _build_pier(origin: Vector3) -> void:
	var wood := mat(Color(0.58, 0.42, 0.28))
	var deck_y := 2.3
	var length := 95.0
	# ramp from boardwalk up to the deck
	var ramp := box(Vector3(origin.x, 1.9, -3.0), Vector3(7, 0.3, 6.4), wood)
	ramp.rotation.x = 0.12
	box(Vector3(origin.x, deck_y, -6.0 - length / 2.0), Vector3(7, 0.3, length), wood)
	box(Vector3(origin.x, deck_y, -6.0 - length - 6.0), Vector3(16, 0.3, 12), wood)
	var z := -8.0
	while z > -length - 10.0:
		for side in [-3.2, 3.2]:
			cylinder(Vector3(origin.x + side, deck_y - 4.5, z), 0.22, 9.0, mat(Color(0.35, 0.28, 0.2)))
			box(Vector3(origin.x + side, deck_y + 0.6, z), Vector3(0.15, 1.0, 0.15), wood, false)
		z -= 8.0
	# rails
	for side in [-3.45, 3.45]:
		box(Vector3(origin.x + side, deck_y + 1.1, -6.0 - length / 2.0), Vector3(0.12, 0.1, length), wood)
	_sign(Vector3(origin.x, deck_y + 4.0, -4.0), "TIDE TOWN PIER", Color(1, 0.85, 0.4), 0.012)
	var arch := mat(Color(1, 1, 1))
	box(Vector3(origin.x - 3.6, deck_y + 1.5, -4.0), Vector3(0.3, 4.0, 0.3), arch, false)
	box(Vector3(origin.x + 3.6, deck_y + 1.5, -4.0), Vector3(0.3, 4.0, 0.3), arch, false)


func _build_cave(center: Vector3) -> void:
	var rock := mat(Color(0.38, 0.36, 0.38))
	var rock2 := mat(Color(0.3, 0.29, 0.31))
	var floor_y := beach_height(center.x, center.z)
	# chunky walls on both sides + back + roof, opening faces the sea (-Z)
	for i in 6:
		var z := center.z - 10.0 + i * 3.4
		box(Vector3(center.x - 5.5 + rng.randf_range(-0.5, 0.5), floor_y + 2.5, z), Vector3(3.5, 7, 3.6), rock if i % 2 == 0 else rock2, true, self, rng.randf_range(-0.2, 0.2))
		box(Vector3(center.x + 5.5 + rng.randf_range(-0.5, 0.5), floor_y + 2.5, z), Vector3(3.5, 7, 3.6), rock2 if i % 2 == 0 else rock, true, self, rng.randf_range(-0.2, 0.2))
	box(Vector3(center.x, floor_y + 2.5, center.z + 10.5), Vector3(14, 7, 3), rock)
	box(Vector3(center.x, floor_y + 5.2, center.z), Vector3(14, 2.5, 22), rock2)
	box(Vector3(center.x, floor_y + 7.0, center.z + 2.0), Vector3(10, 2.5, 14), rock)
	_sign(Vector3(center.x, floor_y + 6.8, center.z - 11.6), "SMUGGLER'S CAVE", Color(0.9, 0.9, 1.0), 0.007)


func _build_lifeguard_tower(base: Vector3) -> void:
	base.y = beach_height(base.x, base.z)
	var white := mat(Color(0.95, 0.95, 0.95))
	var red := mat(Color(0.9, 0.25, 0.2))
	for dx in [-1.2, 1.2]:
		for dz in [-1.2, 1.2]:
			box(base + Vector3(dx, 1.6, dz), Vector3(0.18, 3.2, 0.18), white, false)
	box(base + Vector3(0, 3.3, 0), Vector3(3.2, 0.25, 3.2), white)
	box(base + Vector3(0, 4.3, 0.3), Vector3(2.6, 1.8, 2.4), red)
	box(base + Vector3(0, 5.35, 0), Vector3(3.4, 0.2, 3.4), white, false)
	var ladder := box(base + Vector3(0, 1.6, 2.6), Vector3(1.0, 0.15, 3.8), white)
	ladder.rotation.x = 1.0


func _build_beach_props() -> void:
	var colors := [Color(1, 0.3, 0.3), Color(0.3, 0.6, 1), Color(1, 0.85, 0.2), Color(0.3, 0.9, 0.5), Color(1, 0.5, 0.8)]
	for i in 22:
		var x := rng.randf_range(-190.0, 190.0)
		if abs(x - 60.0) < 8.0:
			continue
		var z := rng.randf_range(-14.0, -3.0)
		var y := beach_height(x, z)
		var c: Color = colors[i % colors.size()]
		# umbrella
		cylinder(Vector3(x, y + 1.2, z), 0.04, 2.4, mat(Color(0.9, 0.9, 0.9)))
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 1.6
		cm.height = 0.6
		cm.radial_segments = 8
		cone.mesh = cm
		cone.material_override = mat(c)
		add_child(cone)
		cone.position = Vector3(x, y + 2.3, z)
		# towel
		box(Vector3(x + 1.2, y + 0.03, z - 0.5), Vector3(1.0, 0.04, 1.9), mat(colors[(i + 2) % colors.size()]), false, self, rng.randf_range(-0.4, 0.4))
	for i in 5:
		var x := rng.randf_range(-80.0, 40.0)
		var z := rng.randf_range(-12.0, -3.0)
		spawn_beach_ball(Vector3(x, beach_height(x, z) + 0.6, z), colors[i % colors.size()])

func spawn_beach_ball(pos: Vector3, c: Color) -> RigidBody3D:
	var rb: RigidBody3D = load("res://scripts/floaty.gd").new()
	rb.collision_layer = L_PROPS
	rb.collision_mask = 1 | 2 | 4 | 8 | 16
	rb.mass = 0.3
	rb.linear_damp = 0.3
	var pmat := PhysicsMaterial.new()
	pmat.bounce = 0.6
	rb.physics_material_override = pmat
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.3
	cs.shape = sh
	rb.add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.6
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	mi.material_override = mat(c, 0.4)
	rb.add_child(mi)
	var stripe := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.27
	tm.outer_radius = 0.31
	tm.rings = 10
	tm.ring_segments = 4
	stripe.mesh = tm
	stripe.material_override = mat(Color(1, 1, 1), 0.4)
	rb.add_child(stripe)
	rb.add_to_group("grabbable")
	add_child(rb)
	rb.global_position = pos
	return rb


func _build_bounds() -> void:
	var inv := StandardMaterial3D.new()
	for spec in [
		[Vector3(CITY_X + 6, 10, -120), Vector3(2, 40, 800)],
		[Vector3(-CITY_X - 6, 10, -120), Vector3(2, 40, 800)],
		[Vector3(0, 10, CITY_Z + 2), Vector3(CITY_X * 2 + 20, 40, 2)],
		[Vector3(0, 10, -420), Vector3(CITY_X * 2 + 20, 40, 2)],
	]:
		var b := box(spec[0], spec[1], inv)
		b.visible = false
