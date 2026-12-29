class_name Deck
extends RefCounted
## The metal people stand on (shaders/deck.gdshader): landing pads, the taxi's landing plate and escalator, the
## stations' pads. Looks only: the shapes stay where they are made.

enum Kind { TREAD_PLATE, RIBS, PAD, SIDE, PANELS, SHUTTER, ENAMEL, PLANKS, TILES, WOOD }
enum Stripes { FRONT, ALL_ROUND, ROUND_PAD }

const TAGS := preload("res://assets/textures/graffiti.png")   # 4 x 4 made-up tags (tools/make_graffiti.py)

static var _dirt: ImageTexture


static func material(kind: Kind, color: Color, size := Vector3.ZERO, stripes := 0.0, at := Stripes.FRONT, in_world := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/deck.gdshader")
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("hazard", stripes)
	m.set_shader_parameter("hazard_at", at)
	m.set_shader_parameter("in_world", in_world)
	m.set_shader_parameter("dirt_tex", dirt())
	Sonar.apply(m)
	return m


## Graffiti number `tag` (0-15) on a wall `wide` m across, for a flat piece facing +z of its parent.
static func graffiti(tag: int, wide: float) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = TAGS
	m.uv1_scale = Vector3(0.25, 0.25, 1.0)
	m.uv1_offset = Vector3((tag % 4) * 0.25, (tag / 4) * 0.25, 0.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.6
	Sonar.apply(m)
	var quad := QuadMesh.new()
	quad.size = Vector2(wide, wide / 2.0)
	quad.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Soft seamless noise: dirt on the walls, wear on the metal. Made once (city_streamer.gd, at the launch).
static func dirt() -> ImageTexture:
	if _dirt == null:
		var n := FastNoiseLite.new()
		n.seed = 7
		n.noise_type = FastNoiseLite.TYPE_PERLIN
		n.frequency = 0.05
		n.fractal_octaves = 3
		var img := n.get_seamless_image(128, 128)
		img.generate_mipmaps()
		_dirt = ImageTexture.create_from_image(img)
	return _dirt
