class_name FX
extends RefCounted
## Pixel-art particle effects. Textures are drawn in code from tiny ASCII grids.

const PATTERNS := {
	"splash": ["..ww..", ".wbbw.", "wbbbbw", "wbbbbw", ".wbbw.", "..ww.."],
	"rain": ["w", "b", "b", "b", "b", "b"],
	"cash": ["..g..", ".GGG.", "G.g..", ".GGG.", "..g.G", ".GGG.", "..g.."],
	"spark": ["..y..", "..y..", "yyWyy", "..y..", "..y.."],
	"pow": ["y..y..y", ".yyyyy.", ".yWWWy.", "yyWWWyy", ".yWWWy.", ".yyyyy.", "y..y..y"],
	"dust": [".ss.", "ssss", "ssss", ".ss."],
}
const PALETTE := {
	"w": Color(1, 1, 1), "b": Color(0.55, 0.85, 1.0), "g": Color(0.2, 0.75, 0.25),
	"G": Color(0.35, 1.0, 0.4), "y": Color(1.0, 0.85, 0.2), "W": Color(1, 1, 0.85),
	"s": Color(0.95, 0.85, 0.6),
}

static var _tex_cache := {}
static var _mat_cache := {}


static func texture(kind: String) -> ImageTexture:
	if _tex_cache.has(kind):
		return _tex_cache[kind]
	var rows: Array = PATTERNS[kind]
	var h := rows.size()
	var w: int = rows[0].length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		for x in w:
			var ch: String = rows[y][x]
			if PALETTE.has(ch):
				img.set_pixel(x, y, PALETTE[ch])
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[kind] = tex
	return tex


static func material(kind: String) -> StandardMaterial3D:
	if _mat_cache.has(kind):
		return _mat_cache[kind]
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture(kind)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	_mat_cache[kind] = m
	return m


static func quad(kind: String, size: Vector2) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	q.material = material(kind)
	return q


## One-shot burst of pixel sprites at a world position.
static func burst(parent: Node, pos: Vector3, kind: String, count: int = 12, speed: float = 3.0, size: float = 0.12) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.mesh = quad(kind, Vector2(size, size))
	p.amount = count
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	parent.get_tree().create_timer(1.6).timeout.connect(p.queue_free)
