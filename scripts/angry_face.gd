class_name AngryFace
extends RefCounted
## The brow and eye shapes of a face, for Mouth's moving head: angry (brows down to the nose and up at the temples, thicker,
## eyes narrowed) and excited (brows up). The pack's faces have no bones: brows and eyes are small loose pieces of the head's mesh.

const INNER := -0.011       # m (the model's own size) the brows' inner ends drop ...
const OUTER := 0.007        # ... and their outer ends rise
const PINCH := 0.004        # ... and all of it comes in towards the nose
const THICK := 1.5
const LIFT := 0.0075        # excited: the brows go up this far, the middle of each the most
const SQUINT := 0.007       # the eyes' lower edge comes up


## The vertices with the brows and eyes moved. They are the loose pieces of the mesh in front, at eye height.
static func _angry(arrays: Array, happy := false) -> PackedVector3Array:
	var verts: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size()))
	var at := {}               # position -> first vertex there (flat shading splits them)
	var up := PackedInt32Array()
	up.resize(verts.size())
	for v in verts.size():
		var key := verts[v].snapped(Vector3.ONE * 0.0001)
		if not at.has(key):
			at[key] = v
		up[v] = at[key]
	for t in range(0, idx.size(), 3):
		var a := _root(up, idx[t])
		for k in [1, 2]:
			up[_root(up, idx[t + k])] = a
	var pieces := {}
	for v in verts.size():
		var r := _root(up, v)
		if not pieces.has(r):
			pieces[r] = []
		pieces[r].append(v)
	for r: int in pieces:
		var box := AABB(verts[r], Vector3.ZERO)
		for v: int in pieces[r]:
			box = box.expand(verts[v])
		var c := box.get_center()
		if box.position.z < 0.12 or box.position.y < 1.66 or box.end.y > 1.73 or absf(c.x) < 0.01 or box.size.x > 0.08:
			continue
		var side := signf(c.x)
		if c.y > 1.7015:       # a brow
			for v: int in pieces[r]:
				var p := verts[v]
				var u := clampf((p.x * side - 0.012) / 0.055, 0.0, 1.0)
				if happy:              # (brows up instead)
					verts[v] = p + Vector3(0.0, LIFT * (0.75 + 0.25 * sin(u * PI)), lerpf(0.001, 0.0045, u))   # (forward too: the forehead slopes)
					continue
				p.y = c.y + (p.y - c.y) * THICK + lerpf(INNER, OUTER, u)
				p.x -= PINCH * side
				p.z += lerpf(0.005, 0.001, u)
				verts[v] = p
		elif not happy:        # an eye
			for v: int in pieces[r]:
				verts[v].y += SQUINT * clampf((c.y - verts[v].y) / (box.size.y * 0.5), 0.0, 1.0)
	return verts


static func _root(up: PackedInt32Array, v: int) -> int:
	while up[v] != v:
		v = up[v]
	return v
