class_name GlassCarving
extends MeshInstance3D
## What passengers did to the taxi's partition glass: scratches, a carved word or two, little drawings (glass_marks.gd has them
## and picks the places). Every car has its own: the seed is its number plate, so a new car after a wreck brings another glass and a
## loaded one keeps its own (owner, 2026-12-30). Carved from the back seat, so it reads right from there and in the driver's mirror
## (which flips the picture once more). Looks only; the big crack at 50 % damage is car_fx.gd's. Letters = strokes, no font.
## Photos of many cars: tools/render_carving.gd.

const WIDE := 0.0015           # a stroke

var car_id := "":              # the number plate (car.gd set_plate)
	set(v):
		if v != car_id:
			car_id = v
			if is_node_ready():
				_carve()

var _shaky := RandomNumberGenerator.new()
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
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("glass " + car_id)
	# The places must not depend on the language: a word gets the room of its widest translation.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for m: Dictionary in GlassMarks.plan(rng, _widest):
		_shaky.seed = hash("%s %s" % [car_id, m.id])   # (its own dice: the same hand in every language)
		var turn: float = m.turn
		var at: Vector2 = m.at
		match str(m.kind):
			"word":
				_word(st, tr("CAB_CARVING_%d" % int(m.id)), at, turn, m.tall)
			"drawing":
				var d: Array = GlassMarks.DRAWINGS[m.id]
				for s: Array in d[0]:
					_twice(st, s, Transform2D(0.0, Vector2(-float(d[1]) * 0.5, -0.5)), at, turn, m.tall, 0.6)
			"scratch":
				var c: Array = GlassMarks.SCRATCHES[m.id]
				for i in (c[0] as Array).size():
					var line := PackedVector2Array()
					for k in range(0, c[0][i].size(), 2):
						line.append(at + (Vector2(float(c[0][i][k]) * (-1.0 if m.flip else 1.0), c[0][i][k + 1]) * float(m.tall)).rotated(turn))
					_stroke(st, line, 0.0009, float(c[1]) * (1.0 if i == 0 else 0.8))
	mesh = st.commit()


static func _widest(id: int) -> float:
	var w := 0.0
	for lang in TranslationServer.get_loaded_locales():
		var t := TranslationServer.get_translation_object(lang)
		if t:
			w = maxf(w, GlassMarks.width(str(t.get_message("CAB_CARVING_%d" % id))))
	return w


## Cut in a hurry in a moving taxi (owner, 2026-12-30: rougher, more angular): every letter has its own size, tilt and height.
func _word(st: SurfaceTool, word: String, at: Vector2, turn: float, tall: float) -> void:
	var x := -GlassMarks.width(word) * 0.5
	var rough := _shaky.randf_range(0.75, 1.25)
	for i in word.length():
		var l := GlassMarks.letter(word[i])
		if l.is_empty():
			push_warning("no strokes for '%s' (glass_marks.gd)" % word[i])
			x += 0.4
			continue
		var big := Vector2(1.0 + _shaky.randf_range(-0.12, 0.1) * rough, 1.0 + _shaky.randf_range(-0.16, 0.2) * rough)
		var place := Transform2D(_shaky.randf_range(-0.15, 0.15) * rough, big, _shaky.randf_range(-0.1, 0.1),
				Vector2(x, -0.5 + _shaky.randf_range(-0.09, 0.09) * rough))
		for s: Array in l[0]:
			_twice(st, s, place, at, turn, tall, rough)
		x += float(l[1]) * maxf(big.x, 1.0) * _shaky.randf_range(0.94, 1.06)


## One stroke in straight cuts that overshoot, gone over a second time, not quite in the same groove.
func _twice(st: SurfaceTool, s: Array, place: Transform2D, at: Vector2, turn: float, tall: float, rough: float) -> void:
	var tiny := Vector2(s[0], s[1]).distance_to(Vector2(s[-2], s[-1])) < 0.2 and s.size() == 4   # (dots, the ticks of a skull)
	for pass_no in 2:
		var pts := PackedVector2Array()
		for k in range(0, s.size(), 2):
			var off := Vector2(_shaky.randf_range(-1, 1), _shaky.randf_range(-1, 1)) * (0.02 if tiny else 0.04) * rough
			pts.append(at + (place * (Vector2(float(s[k]), float(s[k + 1])) + off) * tall).rotated(turn))
		for k in pts.size() - 1:
			var way := pts[k + 1] - pts[k]
			var over := 0.0 if tiny else _shaky.randf_range(0.0, 0.07) * rough * tall
			_stroke(st, PackedVector2Array([pts[k], pts[k + 1] + way.normalized() * over]), WIDE if pass_no == 0 else WIDE * 0.5, 0.55 if pass_no == 0 else 0.35)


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
