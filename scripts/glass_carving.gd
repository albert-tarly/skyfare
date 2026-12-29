class_name GlassCarving
extends MeshInstance3D
## What passengers did to the taxi's partition glass: one long thin scratch and a word carved with a key (CAB_CARVING, owner,
## 2026-12-29; "Punk" / "Синяк"). Carved from the back seat, so it reads right from there and in the driver's mirror (which
## flips the picture once more). Looks only; the big crack at 50 % damage is car_fx.gd's. Letters = strokes, no font.

const TALL := 0.053            # a capital letter, m
const WIDE := 0.0015           # a stroke
const TILT := 0.13             # rad, uphill
const WORD_AT := Vector2(0.46, 0.215)     # the word's start on the glass (x to the right from the back seat, y up; cab space)
## The word sits by the door post on the passenger's side (owner, 2026-12-29), past their arm; the scratch over the empty seat: in the hello close-up (fares.gd CAB_CAM) nothing crosses their face.
const SCRATCH := [Vector2(-0.53, 0.33), Vector2(-0.42, 0.352), Vector2(-0.33, 0.385), Vector2(-0.21, 0.418), Vector2(-0.13, 0.47),
	Vector2(-0.07, 0.492)]
const SLIP := [Vector2(-0.29, 0.396), Vector2(-0.23, 0.394), Vector2(-0.18, 0.404)]   # where the key slipped

## Strokes per letter: x 0.. to the right, y 0 (line) .. 1 (capital). The next letter starts after the last number.
const LETTERS := {
	"P": [[[0.02, 0.0, 0.0, 1.03], [-0.03, 0.96, 0.4, 0.98, 0.55, 0.78, 0.42, 0.52, 0.0, 0.45]], 0.68],
	"u": [[[0.0, 0.6, 0.02, 0.15, 0.17, 0.0, 0.38, 0.17], [0.41, 0.62, 0.43, -0.03]], 0.6],
	"n": [[[0.0, 0.6, 0.03, -0.02], [0.01, 0.36, 0.2, 0.6, 0.38, 0.47, 0.42, 0.0]], 0.58],
	"k": [[[0.0, 1.04, 0.03, -0.02], [0.4, 0.62, 0.02, 0.24], [0.13, 0.33, 0.47, -0.05]], 0.6],
	"С": [[[0.55, 0.82, 0.36, 1.0, 0.1, 0.84, 0.0, 0.45, 0.13, 0.08, 0.34, -0.02, 0.58, 0.14]], 0.72],
	"и": [[[0.0, 0.62, 0.02, 0.0, 0.38, 0.6], [0.4, 0.63, 0.41, -0.03]], 0.58],
	"н": [[[0.0, 0.62, 0.02, -0.02], [0.4, 0.61, 0.41, -0.02], [-0.02, 0.27, 0.43, 0.32]], 0.58],
	"я": [[[0.4, 0.62, 0.41, -0.03], [0.42, 0.6, 0.12, 0.57, 0.04, 0.42, 0.16, 0.27, 0.41, 0.28], [0.22, 0.27, -0.01, -0.02]], 0.58],
	"к": [[[0.0, 0.62, 0.02, -0.02], [0.38, 0.62, 0.02, 0.27], [0.12, 0.35, 0.44, -0.04]], 0.56],
}

static var _mat: ShaderMaterial


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/glass_carving.gdshader")
		_mat.render_priority = 1   # (over the glass)
	material_override = _mat
	_carve()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_carve()


func _carve() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_stroke(st, PackedVector2Array(SCRATCH), 0.0009, 0.38)
	_stroke(st, PackedVector2Array(SLIP), 0.0007, 0.26)
	var x := 0.0
	var word := tr("CAB_CARVING")
	for i in word.length():
		if not LETTERS.has(word[i]):
			x += 0.5
			continue
		var letter: Array = LETTERS[word[i]]
		for s: Array in letter[0]:
			var line := PackedVector2Array()
			var again := PackedVector2Array()   # gone over a second time, not quite in the same groove
			for k in range(0, s.size(), 2):
				var p := Vector2(x + float(s[k]), float(s[k + 1]) + 0.05 * sin(i * 2.3))
				line.append(WORD_AT + (p * TALL).rotated(TILT))
				again.append(WORD_AT + ((p + Vector2(0.035 * sin(k * 1.7 + i), 0.03 * cos(k * 2.1 + i * 3.0))) * TALL).rotated(TILT))
			_stroke(st, line, WIDE, 0.55)
			_stroke(st, again, WIDE * 0.5, 0.35)
		x += float(letter[1])
	mesh = st.commit()


## A groove along `line` (rounded where it bends), thinner towards both ends. The shader makes it wide.
func _stroke(st: SurfaceTool, line: PackedVector2Array, wide: float, strength: float) -> void:
	var pts := PackedVector2Array()
	var n := line.size()
	for i in n - 1:
		var before := line[i - 1] if i > 0 else line[0]
		var after := line[i + 2] if i + 2 < n else line[n - 1]
		for k in 4:
			pts.append(line[i].cubic_interpolate(line[i + 1], before, after, k / 4.0))
	pts.append(line[n - 1])
	st.set_color(Color(0.86, 0.88, 0.92, strength))
	var last := pts.size() - 1
	for i in last:
		for c: Vector2i in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(0, 1), Vector2i(1, -1), Vector2i(0, -1)]:
			var at := i + c.x
			var way := (pts[mini(at + 1, last)] - pts[maxi(at - 1, 0)]).normalized().orthogonal()
			st.set_normal(Vector3(way.x, way.y, 0.0))
			st.set_uv(Vector2(c.y, 0.0))
			st.set_uv2(Vector2(wide * 0.5 * clampf(minf(at, last - at) / 2.0, 0.3, 1.0), 0.0))
			st.add_vertex(Vector3(pts[at].x, pts[at].y, 0.0))
