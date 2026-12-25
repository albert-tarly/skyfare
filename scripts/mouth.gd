class_name Mouth
extends RefCounted
## Lips and a mouth for any person (plan approved by the owner 2026-12-25; the pack's faces have none). A small mesh laid on the
## flat of the face between nose and chin: two lips, a dark inside, two rows of teeth. Its blend shapes are the mouth shapes of
## speech (SHAPES), mixed freely: set_shape(person, {"open": 0.7, "oo": 0.3}). Lips are darker and redder than the skin on
## every face (owner); some women wear lipstick.

## Metres in the model's own size. w = half width, up / lo = lip thickness, gu / gl = the gap above / below the lips' line, dy = the
## corners' height, sq = how square the opening is, tu / tl = teeth showing, push = lips forward.
const REST := {"w": 0.0205, "up": 0.0042, "lo": 0.0056, "gu": 0.0002, "gl": 0.0005, "dy": 0.0, "sq": 2.0, "tu": 0.0, "tl": 0.0, "push": 0.0}
const SHAPES := {
	"open": {"w": 0.0195, "gu": 0.003, "gl": 0.0125, "tu": 0.0035, "sq": 2.4},                    # a
	"ee": {"w": 0.0255, "up": 0.0036, "lo": 0.0048, "gu": 0.0028, "gl": 0.0042, "dy": 0.0015, "tu": 0.003, "tl": 0.0016, "sq": 3.0},   # e, i
	"oo": {"w": 0.0118, "up": 0.0052, "lo": 0.0062, "gu": 0.0026, "gl": 0.0046, "push": 0.004},   # o, u
	"teeth": {"w": 0.022, "gu": 0.0018, "gl": 0.0022, "tu": 0.0020, "tl": 0.0020, "sq": 3.0},     # s, f, z
	"angry": {"w": 0.0245, "up": 0.0036, "lo": 0.0046, "gu": 0.0058, "gl": 0.0058, "dy": -0.0032, "tu": 0.0056, "tl": 0.0054, "sq": 4.0},
}
const AT := Vector2(0.0, 1.612)      # where the lips meet
const FULLER_F := 1.15               # women's lips
## How much of the fuller lips and the wider nose a skin tone gets (index = Models.SKINS; owner, 2026-12-25: darker skin).
const FEATURES := [0.0, 0.0, 0.0, 0.2, 0.55, 1.0, 1.0]
const FULL_LIPS := 0.8               # so much thicker at 1 ...
const FULL_WIDE := 0.14              # ... wider ...
const FULL_OUT := 0.7                # ... and further out from the face
const NOSE_WINGS := 0.85             # the nostrils: so much wider at 1
const NOSE_TIP := 0.6
const NOSE_BRIDGE := 0.2
const NOSE_FLAT := 0.12              # and the nose stands out so much less
const JAW := Vector3(0.0, -0.0095, -0.003)   # the chin at "open"
const JAW_SHARE := {"open": 1.0, "ee": 0.15, "oo": 0.25, "teeth": 0.0, "angry": 0.5}
const LIP := Vector3(0.0, 0.0042, 0.0012)    # a moustache with the top lip up
const LIP_SHARE := {"open": 0.8, "ee": 0.75, "oo": 0.55, "teeth": 0.45, "angry": 1.0}
const HEAD_SHAPES := ["angry", "jaw", "lip", "up"]
const BEARD_DOWN := 0.004            # m: the lips in a beard, clear of the moustache
const N := 10                        # pieces across
const INSIDE := Color(0.10, 0.025, 0.025)
const TEETH := Color(0.86, 0.83, 0.75)
const LIPSTICKS := ["a3182b", "8c1f3f", "b8323c", "6e1428"]
const LIPSTICK_SHARE := 0.4


## The lips' colour for this skin: redder and more saturated, and darker, on every tone.
static func lip_color(skin: Color) -> Color:
	var h := skin.h if skin.h < 0.5 else skin.h - 1.0
	return Color.from_hsv(fposmod(lerpf(h, 0.0, 0.8), 1.0), clampf(skin.s * 0.75 + 0.30, 0.0, 0.82), skin.v * lerpf(1.75, 0.74, sqrt(skin.v)))   # (on deep skin darker lips would vanish: there they are only redder)


static func lipstick(look: int) -> Color:
	var parts := Models.look_parts(look)
	if not Models.is_female(look) or int(parts.style) == Models.STYLE_ELDER:
		return Color(0, 0, 0, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(parts.outfit), int(parts.model), "lips"])
	return Color(LIPSTICKS[rng.randi() % LIPSTICKS.size()]) if rng.randf() < LIPSTICK_SHARE else Color(0, 0, 0, 0)


## Weights 0..1 per shape; the ones left out go to 0. "brows" = angry brows and eyes apart from the mouth,
## "up" = brows raised, "shake" (Vector2, m) = the lips trembling.
static func set_shape(person: Node3D, weights: Dictionary) -> void:
	if not person.has_meta("mouth"):
		wear(person)
		if not person.has_meta("mouth"):
			return
	var m := person.get_meta("mouth") as MeshInstance3D
	if m:
		var i := 0
		for s: String in SHAPES:
			m.set_blend_shape_value(i, float(weights.get(s, 0.0)))
			i += 1
		var off: Vector2 = weights.get("shake", Vector2.ZERO)
		m.transform = (m.get_meta("bind") as Transform3D) * Transform3D(Basis(), Vector3(off.x, off.y, 0.0))
	var head := person.get_meta("mouth_head") as MeshInstance3D
	if head:
		var jaw := 0.0
		var lip := 0.0
		for s: String in JAW_SHARE:
			jaw += float(weights.get(s, 0.0)) * float(JAW_SHARE[s])
			lip += float(weights.get(s, 0.0)) * float(LIP_SHARE[s])
		head.set_blend_shape_value(0, float(weights.get("brows", weights.get("angry", 0.0))))
		head.set_blend_shape_value(1, clampf(jaw, 0.0, 1.5))
		head.set_blend_shape_value(2, clampf(lip, 0.0, 1.0))
		head.set_blend_shape_value(3, float(weights.get("up", 0.0)))


## The head with blend shapes (HEAD_SHAPES): the angry brows and eyes (AngryFace), the dropped chin, the moustache up, the brows up.
static func _moving_head(head: MeshInstance3D) -> void:
	var src := head.mesh as ArrayMesh
	if not src.has_meta("talks"):
		var out := ArrayMesh.new()
		for k: String in HEAD_SHAPES:
			out.add_blend_shape(k)
		out.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		for s in src.get_surface_count():
			var arrays := src.surface_get_arrays(s)
			var mat := src.surface_get_material(s)
			var shapes: Array[Array] = []
			for k in HEAD_SHAPES.size():
				var a := []
				a.resize(3)
				a[Mesh.ARRAY_VERTEX] = _jaw(arrays[Mesh.ARRAY_VERTEX], mat.resource_name if mat else "") if k == 1 else \
					_lip(arrays[Mesh.ARRAY_VERTEX], mat.resource_name if mat else "") if k == 2 else AngryFace._angry(arrays, k == 3)
				a[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
				a[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
				shapes.append(a)
			out.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays, shapes, {}, src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			out.surface_set_material(s, mat)
			out.surface_set_name(s, src.surface_get_name(s))
		src.set_meta("talks", out)
	var over: Array[Material] = []
	for s in src.get_surface_count():
		over.append(head.get_surface_override_material(s))
	head.mesh = src.get_meta("talks")
	for s in over.size():
		head.set_surface_override_material(s, over[s])


## The moustache alone, or the one in a full beard, goes with the top lip; its ends stay.
static func _lip(from: PackedVector3Array, what: String) -> PackedVector3Array:
	var verts := from.duplicate()
	if what in ["Moustache", "Hair"]:
		for v in verts.size():
			var p := verts[v]
			if p.y < 1.66 and p.z > 0.13 and absf(p.x) < 0.06:
				verts[v] += LIP * (smoothstep(1.606, 1.622, p.y) * smoothstep(0.138, 0.15, p.z) if what == "Hair" else 1.0) * (1.0 - 0.8 * smoothstep(0.012, 0.045, absf(p.x)))
	return verts


static func _jaw(from: PackedVector3Array, what: String) -> PackedVector3Array:
	var verts := from.duplicate()
	if not what in ["Moustache", "Black"]:   # (black = the choker and the nose ring)
		for v in verts.size():
			var p := verts[v]
			verts[v] += JAW * (1.0 - smoothstep(1.590, 1.614, p.y)) * smoothstep(0.03, 0.10, p.z) * (1.0 - smoothstep(0.045, 0.075, absf(p.x))) \
				* maxf(smoothstep(1.550, 1.566, p.y), smoothstep(0.09, 0.11, p.z))   # (the neck stays, what hangs from the chin goes along)
	return verts


static func features(person: Node3D) -> float:
	return FEATURES[int(person.get_meta("skin", 0))]


## The nose as wide as goes with the skin. A changed copy of the head's mesh, kept on the mesh it was made from.
static func shape_nose(person: Node3D) -> void:
	var w := features(person)
	if w <= 0.0:
		return
	for head: MeshInstance3D in person.find_children("*Head*", "MeshInstance3D", true, false):
		if not head.skin or not head.mesh is ArrayMesh or head.mesh.get_blend_shape_count() > 0:
			continue
		var src := head.mesh as ArrayMesh
		var key := "nose_%d" % roundi(w * 100.0)
		if not src.has_meta(key):
			src.set_meta(key, _wide_nose(src, w))
		var over: Array[Material] = []
		for s in src.get_surface_count():
			over.append(head.get_surface_override_material(s))
		head.mesh = src.get_meta(key)
		for s in over.size():
			head.set_surface_override_material(s, over[s])


static func _wide_nose(src: ArrayMesh, w: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var mat := src.surface_get_material(s)
		if mat and mat.resource_name.begins_with("Skin"):
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var moved := {}
			for v in verts.size():
				var p := verts[v]
				if absf(p.x) > 0.018 or p.y < 1.625 or p.y > 1.698 or p.z < 0.145:
					continue
				var low := 1.0 - smoothstep(1.650, 1.690, p.y)
				var front := smoothstep(0.156, 0.172, p.z)
				p.x *= 1.0 + w * lerpf(NOSE_BRIDGE, lerpf(NOSE_WINGS, NOSE_TIP, front), low)
				p.z -= w * NOSE_FLAT * maxf(0.0, p.z - 0.153) * low
				if p != verts[v]:
					verts[v] = p
					moved[v] = Vector3.ZERO
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size()))
			var fresh := {}
			for t in range(0, idx.size(), 3):
				if moved.has(idx[t]) or moved.has(idx[t + 1]) or moved.has(idx[t + 2]):
					var n := (verts[idx[t + 2]] - verts[idx[t]]).cross(verts[idx[t + 1]] - verts[idx[t]])
					for k in 3:
						fresh[idx[t + k]] = (fresh.get(idx[t + k], Vector3.ZERO) as Vector3) + n
			for v: int in fresh:
				var n := (fresh[v] as Vector3).normalized()
				if n != Vector3.ZERO:
					normals[v] = n
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays, [], {}, src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(s, mat)
		out.surface_set_name(s, src.surface_get_name(s))
	return out


static var _paints := {}      # [colour, roughness] -> material


static func _paint(color: Color, rough: float) -> StandardMaterial3D:
	var key := [color, rough]
	if not _paints.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = rough
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paints[key] = mat
	return _paints[key]


## `paint` = lipstick, if any. Models.person() does it for everybody; again = other lipstick. The meshes are made once per
## head and kept on the head's mesh (WarmUp makes them after the launch).
static func wear(person: Node3D, paint := Color(0, 0, 0, 0)) -> void:
	if person.has_meta("mouth"):
		var worn := person.get_meta("mouth") as MeshInstance3D
		worn.set_surface_override_material(2, _paint(paint, 0.45) if paint.a > 0.0 else _paint(worn.get_meta("bare"), 0.75))
		return
	shape_nose(person)
	for head: MeshInstance3D in person.find_children("*Head*", "MeshInstance3D", true, false):
		if not head.skin or not head.mesh is ArrayMesh:
			continue
		var src := head.mesh as ArrayMesh
		var tone := Color(0.8, 0.6, 0.45)
		for s in src.get_surface_count():
			var mat := src.surface_get_material(s)
			if mat and mat.resource_name == "Skin":
				tone = (head.get_active_material(s) as BaseMaterial3D).albedo_color
		if not src.has_meta("lips"):   # (a nose of its own = a mesh of its own, so one per mesh is enough)
			src.set_meta("lips", _fitted(person, src))
		var out := MeshInstance3D.new()
		out.name = "Lips"
		out.mesh = src.get_meta("lips")
		out.set_meta("bare", lip_color(tone))
		out.set_surface_override_material(0, _paint(INSIDE, 0.75))
		out.set_surface_override_material(1, _paint(TEETH, 0.75))
		out.set_surface_override_material(2, _paint(paint, 0.45) if paint.a > 0.0 else _paint(lip_color(tone), 0.75))
		out.layers = head.layers
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hang(head, out)
		person.set_meta("mouth", out)
		_moving_head(head)
		person.set_meta("mouth_head", head)
		return


## The mouth's mesh for this head.
static func _fitted(person: Node3D, head: ArrayMesh) -> ArrayMesh:
	var faces := PackedVector3Array()   # the skin alone: a moustache isn't the face
	var hair := PackedVector3Array()
	for s in head.get_surface_count():
		var mat := head.surface_get_material(s)
		var is_skin := mat != null and mat.resource_name.begins_with("Skin")
		var arrays := head.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size()))
		for t in range(0, idx.size(), 3):
			var a := verts[idx[t]]
			var b := verts[idx[t + 1]]
			var c := verts[idx[t + 2]]
			# (only what can lie behind the lips: _build shoots a ray at each of these for every point)
			if maxf(a.z, maxf(b.z, c.z)) > 0.05 and minf(a.y, minf(b.y, c.y)) < 1.66 and maxf(a.y, maxf(b.y, c.y)) > 1.55 \
					and maxf(a.x, maxf(b.x, c.x)) > -0.045 and minf(a.x, minf(b.x, c.x)) < 0.045:
				(faces if is_skin else hair).append_array([a, b, c])
	var at := AT
	if _face_z(hair, 0.0, AT.y - 0.006) > _face_z(faces, 0.0, AT.y - 0.006):   # a full beard: the lips show in it, under the moustache
		at.y -= BEARD_DOWN
		faces = _smooth_front(hair, at.y)
	var woman := int(person.get_meta("model", 0)) >= 6
	return _build(faces, FULLER_F if woman else 1.0, at, features(person))


static func _hang(head: MeshInstance3D, out: MeshInstance3D) -> void:
	var sk := head.get_node(head.skeleton) as Skeleton3D
	var bone := sk.find_bone("Head")
	var bind := Transform3D()
	for i in head.skin.get_bind_count():
		if head.skin.get_bind_name(i) == "Head" or (head.skin.get_bind_name(i) == "" and head.skin.get_bind_bone(i) == bone):
			bind = head.skin.get_bind_pose(i)
	var on := BoneAttachment3D.new()
	sk.add_child(on)
	on.bone_name = "Head"
	out.transform = bind
	out.set_meta("bind", bind)
	on.add_child(out)


## A smooth sheet over the front of a beard round the mouth (locks and curls are too rough to lay lips on).
static func _smooth_front(hair: PackedVector3Array, y: float) -> PackedVector3Array:
	var peak := func(x0: float, x1: float) -> float:
		var best := 0.0
		for i in 5:
			for k in 7:
				for side: float in [-1.0, 1.0]:
					best = maxf(best, _face_z(hair, side * lerpf(x0, x1, i / 4.0), y + (k - 3) * 0.003))
		return best
	var mid: float = peak.call(0.0, 0.008)
	var edge: float = minf(peak.call(0.018, 0.024), mid - 0.002)
	var out := PackedVector3Array()
	const W := 0.036
	for i in 12:
		var xa := lerpf(-W, W, i / 12.0)
		var xb := lerpf(-W, W, (i + 1) / 12.0)
		var za := mid - (mid - edge) * xa * xa / (0.021 * 0.021)
		var zb := mid - (mid - edge) * xb * xb / (0.021 * 0.021)
		out.append_array([Vector3(xa, y - 0.04, za), Vector3(xb, y - 0.04, zb), Vector3(xa, y + 0.04, za),
			Vector3(xa, y + 0.04, za), Vector3(xb, y - 0.04, zb), Vector3(xb, y + 0.04, zb)])
	return out


static func _build(faces: PackedVector3Array, fuller: float, at: Vector2, full_lips := 0.0) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for s: String in SHAPES:
		mesh.add_blend_shape(s)
	var rest := _surfaces(faces, REST, fuller, at, full_lips)
	var others := []
	for s: String in SHAPES:
		var p := REST.duplicate()
		p.merge(SHAPES[s], true)
		others.append(_surfaces(faces, p, fuller, at, full_lips))
	for part in 3:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = rest[part][0]
		arrays[Mesh.ARRAY_NORMAL] = rest[part][1]
		var shapes: Array[Array] = []
		for o: Array in others:
			var a := []
			a.resize(3)
			a[Mesh.ARRAY_VERTEX] = o[part][0]
			a[Mesh.ARRAY_NORMAL] = o[part][1]
			shapes.append(a)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
	return mesh


## [inside, teeth, lips], each [vertices, normals], for one mouth shape. The same triangles in the same order for every shape.
static func _surfaces(faces: PackedVector3Array, p: Dictionary, fuller: float, mid: Vector2, full_lips := 0.0) -> Array:
	fuller *= 1.0 + FULL_LIPS * full_lips
	var wide := 1.0 + FULL_WIDE * full_lips
	var fat := 1.0 + FULL_OUT * full_lips
	var up := float(p.up) * fuller
	var lo := float(p.lo) * fuller
	var rows := {}
	for k: String in ["top", "ridge_u", "in_u", "in_l", "ridge_l", "low", "t_u", "t_l"]:
		rows[k] = PackedVector3Array()
	for i in N + 1:
		var x := float(i) / N * 2.0 - 1.0
		var ax := absf(x)
		var px := x * float(p.w) * wide
		var line := mid.y + float(p.dy) * ax * ax                      # where the lips meet
		var gape := 1.0 - pow(ax, float(p.sq))
		var full := 1.0 - pow(ax, 2.2)
		var bow := 1.0 - 0.22 * maxf(0.0, 1.0 - ax * 4.0)             # the dip under the nose
		var in_u := line + float(p.gu) * gape
		var in_l := line - float(p.gl) * gape
		var out_u := in_u + up * (0.12 + 0.88 * full) * bow
		var out_l := in_l - lo * (0.12 + 0.88 * full)
		var push := float(p.push) * full
		var at := func(y: float, off: float) -> Vector3: return Vector3(px, y, _face_z(faces, px, y) + off)
		rows.top.append(at.call(out_u, 0.0008))
		rows.ridge_u.append(at.call(lerpf(in_u, out_u, 0.45), 0.0022 + 0.0032 * full * fat + push))
		rows.in_u.append(at.call(in_u, 0.0024 + 0.0012 * full * fat + push))
		rows.in_l.append(at.call(in_l, 0.0024 + 0.0012 * full * fat + push))
		rows.ridge_l.append(at.call(lerpf(in_l, out_l, 0.45), 0.0022 + 0.0042 * full * fat + push))
		rows.low.append(at.call(out_l, 0.0008))
		rows.t_u.append(at.call(maxf(in_u - float(p.tu) * gape, in_l), 0.0019))
		rows.t_l.append(at.call(minf(in_l + float(p.tl) * gape, in_u), 0.0019))
	var back := func(k: String, z: float) -> PackedVector3Array:
		var r := PackedVector3Array()
		for v: Vector3 in rows[k]:
			r.append(Vector3(v.x, v.y, _face_z(faces, v.x, v.y) + z))
		return r
	return [_strips([[back.call("in_u", 0.0012), back.call("in_l", 0.0012)]]),
		_strips([[back.call("in_u", 0.0019), rows.t_u], [rows.t_l, back.call("in_l", 0.0019)]]),
		_strips([[rows.top, rows.ridge_u], [rows.ridge_u, rows.in_u], [rows.in_l, rows.ridge_l], [rows.ridge_l, rows.low]])]


## Flat-shaded strips between pairs of rows (upper, lower).
static func _strips(pairs: Array) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for pair: Array in pairs:
		var a: PackedVector3Array = pair[0]
		var b: PackedVector3Array = pair[1]
		for i in a.size() - 1:
			var n := (b[i] - a[i]).cross(a[i + 1] - a[i]) + (b[i + 1] - a[i + 1]).cross(b[i + 1] - b[i])
			n = n.normalized() if n.length() > 1e-9 else Vector3.BACK
			if n.z < 0.0:
				n = -n
			for v: Vector3 in [a[i], a[i + 1], b[i], b[i], a[i + 1], b[i + 1]]:
				verts.append(v)
				normals.append(n)
	return [verts, normals]


## How far out the face is at (x, y): the frontmost triangle there.
static func _face_z(tris: PackedVector3Array, x: float, y: float) -> float:
	var best := 0.1
	for t in range(0, tris.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(x, y, 1.0), Vector3.FORWARD, tris[t], tris[t + 1], tris[t + 2])
		if hit != null:
			best = maxf(best, (hit as Vector3).z)
	return best
