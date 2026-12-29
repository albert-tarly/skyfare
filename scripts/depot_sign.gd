class_name DepotSign
extends Node3D
## Fly-By-Night's neon sign (main.gd _build_depot): a board standing off the tower wall, facing +Z. The tubes that are
## pictures are drawn by shaders/depot_sign.gdshader, the words are labels: a white-hot letter in a coloured
## glass rim, over a wide dim copy of it (the glow). The last line has a bad contact and stutters.

const SIZE := Vector2(21.0, 6.2)
const DEPTH := 0.35
const FONT := preload("res://assets/ui/fonts/neon_font.tres")
const SMALL_FONT := preload("res://assets/ui/fonts/ui_font.tres")   # upright: readable from across the street
const FONT_PX := 160
## [text key, middle on the board, widest, highest (m), colour, rim in font pixels, font]
const LINES := [
	["SIGN_LEASE_NAME", Vector2(1.5, 1.05), 14.2, 2.9, Color(1.0, 0.2, 0.65), 22, FONT],
	["SIGN_LEASE", Vector2(-3.6, -0.98), 7.4, 1.45, Color(0.1, 0.8, 1.0), 18, SMALL_FONT],
	["SIGN_LEASE_TAG", Vector2(-3.0, -2.08), 10.5, 0.95, Color(1.0, 0.5, 0.08), 14, SMALL_FONT],
]

var _labels: Array = []       # per line: its layers
var _stutter := 3.0


func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(SIZE.x, SIZE.y, DEPTH)
	var back := StandardMaterial3D.new()
	back.albedo_color = Color(0.09, 0.08, 0.11)
	back.roughness = 0.6
	Sonar.apply(back)
	box.material = back
	var board := MeshInstance3D.new()
	board.mesh = box
	board.position.z = -DEPTH / 2.0
	add_child(board)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/depot_sign.gdshader")
	mat.set_shader_parameter("size", SIZE)
	var quad := QuadMesh.new()
	quad.size = SIZE
	quad.material = mat
	var face := MeshInstance3D.new()
	face.mesh = quad
	face.position.z = 0.02
	add_child(face)
	for line: Array in LINES:
		var layers: Array[Label3D] = []
		var color: Color = line[4]
		var wide: int = line[5]
		for layer: Array in [[wide * 3, Color(color, 0.22)], [wide, color]]:
			layers.append(_label(line, layer[0], layer[1], layers.size()))
		_labels.append(layers)
	_fit()


func _label(line: Array, outline: int, color: Color, layer: int) -> Label3D:
	var l := Label3D.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.font = line[6]
	l.font_size = FONT_PX
	l.outline_size = outline
	l.outline_modulate = color
	l.modulate = Color.WHITE.lerp(color, 0.12) if layer == 1 else color
	l.shaded = false
	l.double_sided = false
	l.render_priority = layer * 2 + 1
	l.outline_render_priority = layer * 2
	var at: Vector2 = line[1]
	l.position = Vector3(at.x, at.y, 0.06 + layer * 0.01)
	add_child(l)
	return l


## The words in the current language, as big as their place on the board lets them.
func _fit() -> void:
	for i in LINES.size():
		var text := tr(LINES[i][0])
		var need: Vector2 = (LINES[i][6] as Font).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX)
		var px := minf(float(LINES[i][2]) / need.x, float(LINES[i][3]) / need.y)
		for l: Label3D in _labels[i]:
			l.text = text
			l.pixel_size = px


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _labels.is_empty():
		_fit()


func _process(delta: float) -> void:
	_stutter -= delta
	if _stutter < -0.7:
		_stutter = randf_range(2.5, 7.0)
	var on := _stutter > 0.0 or fmod(-_stutter, 0.19) > 0.1
	for l: Label3D in _labels[2]:
		l.visible = on
