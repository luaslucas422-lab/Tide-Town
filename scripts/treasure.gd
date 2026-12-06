extends Node3D
## Treasure that can only be grabbed when the tide is low enough to uncover it.

var value := 150
var respawn_time := 240.0
var is_chest := false
var _ready_to_take := true
var _sparkle: CPUParticles3D
var _visual: Node3D
var _hint: Label3D


func _ready() -> void:
	add_to_group("treasure")
	_visual = Node3D.new()
	add_child(_visual)
	if is_chest:
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 0.5, 0.6)
		body.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.5, 0.3, 0.15)
		body.material_override = m
		body.position.y = 0.25
		_visual.add_child(body)
		var lid := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.95, 0.15, 0.65)
		lid.mesh = lm
		var g := StandardMaterial3D.new()
		g.albedo_color = Color(1.0, 0.8, 0.2)
		g.metallic = 0.8
		g.roughness = 0.3
		lid.material_override = g
		lid.position.y = 0.55
		_visual.add_child(lid)
	else:
		# an "X" marks the spot, dug into the sand
		for a in [0.785, -0.785]:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.2, 0.03, 0.18)
			bar.mesh = bm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.75, 0.15, 0.1)
			bar.material_override = m
			bar.rotation.y = a
			bar.position.y = 0.02
			_visual.add_child(bar)
	_sparkle = CPUParticles3D.new()
	_sparkle.mesh = FX.quad("spark", Vector2(0.15, 0.15))
	_sparkle.amount = 6
	_sparkle.lifetime = 1.2
	_sparkle.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparkle.emission_sphere_radius = 0.5
	_sparkle.gravity = Vector3(0, 0.6, 0)
	_sparkle.initial_velocity_max = 0.2
	add_child(_sparkle)
	_sparkle.position.y = 0.4
	_hint = Label3D.new()
	_hint.font_size = 48
	_hint.pixel_size = 0.006
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.outline_size = 10
	_hint.position.y = 1.2
	add_child(_hint)


func uncovered() -> bool:
	return Game.water_y_at(global_position) < global_position.y - 0.05


func _process(_delta: float) -> void:
	var dry := uncovered()
	_visual.visible = _ready_to_take
	_sparkle.emitting = _ready_to_take and dry
	_hint.visible = _ready_to_take and Game.player != null and Game.player.global_position.distance_to(global_position) < 8.0
	if _hint.visible:
		_hint.text = "GRAB IT! $%d" % value if dry else "Underwater... wait for low tide"


func collect(hand: Node3D) -> bool:
	if not _ready_to_take or not uncovered():
		return false
	_ready_to_take = false
	Game.add_money(value)
	FX.burst(get_parent(), global_position + Vector3(0, 0.4, 0), "cash", 20, 3.0, 0.12)
	FX.burst(get_parent(), global_position + Vector3(0, 0.2, 0), "dust", 10, 2.0, 0.1)
	if hand and hand.has_method("buzz"):
		hand.buzz(0.8, 0.25)
	get_tree().create_timer(respawn_time).timeout.connect(func(): _ready_to_take = true)
	return true
