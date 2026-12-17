class_name TaxiDoors
## Opening rear doors for the model taxi, cut out of the taxi's own meshes so they fit exactly.
## The door outline was measured on the fitted Quaternius taxi (car body space, side view):
## from the B-pillar (z 0.22) back to just before the rear wheel arch (z 0.8), from the rocker
## (y -0.42) up to the roof rail (y 0.6). Every triangle on that side is clipped against the outline;
## the part inside becomes the door, the rest stays on the body, so the closed door is seamless.
## The same cut is applied to the cab lining and tinted glass (TaxiInterior), so the inside of the
## door (lining + glass) swings with it. Hinges at the front edge, swinging outwards like a real
## rear door.

const Z_FRONT := 0.22
const Z_BACK := 0.8
const Y_BOTTOM := -0.42     # a strip below stays on the body (rocker panel); the underside is at -0.45
const X_MIN := 0.6         # only the side skin (and window), not the underside or roof
const Y_TOP := 0.6
const SIDE_MIN := 0.3        # a triangle belongs to a side if its centre is at least this far out
const HINGE_X := 0.95        # body side surface
const OPEN_ANGLE := 1.45     # rad, fully open (~83°: room for the knees of someone in the opening)


## Cuts both rear doors out of every mesh under `roots` (nodes under `body`). Returns the two door
## pivots [right (+X), left (-X)], children of `body`, at their hinges. Rotate a pivot's y to open:
## use open(pivot, side, amount).
static func build(body: Node3D, roots: Array) -> Array[Node3D]:
	return build_outline(body, roots, {})


## The taxi's rear doors (outline {} = the constants above), or any car's doors: `o` may set
## z_front, z_back (hinge at z_front), y_bottom, y_top, x_min, hinge_x, open_angle, and "slope" =
## [z0, y0, z1, y1]: the door also stays below the line through those points (a raked pillar), and
## "glass": true = the model's window glass ignores that slope (the whole side window goes with the
## door) and the door's glass gets an inside face.
static func build_outline(body: Node3D, roots: Array, o: Dictionary) -> Array[Node3D]:
	var cut := {"z_front": Z_FRONT, "z_back": Z_BACK, "y_bottom": Y_BOTTOM, "y_top": Y_TOP,
		"x_min": X_MIN, "hinge_x": HINGE_X, "open_angle": OPEN_ANGLE}
	cut.merge(o, true)
	var pivots: Array[Node3D] = []
	for side in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.name = "DoorR" if side > 0.0 else "DoorL"
		pivot.position = Vector3(side * float(cut.hinge_x), 0.0, float(cut.z_front))
		pivot.set_meta("side", side)
		pivot.set_meta("open_angle", float(cut.open_angle))
		body.add_child(pivot)
		pivots.append(pivot)
	var meshes: Array[MeshInstance3D] = []
	for r: Node in roots:
		if r is MeshInstance3D:
			meshes.append(r)
		for mi in r.find_children("*", "MeshInstance3D", true, false):
			meshes.append(mi)
	for mi in meshes:
		if mi.mesh is CylinderMesh or mi.mesh is BoxMesh or mi.mesh is CapsuleMesh or mi.mesh == null:
			continue   # hover pads and primitive cabin parts
		_cut(mi, body, pivots, cut)
	return pivots


## 0 = shut, 1 = fully open, up to 1.3 = swung wide (108 degrees, for somebody loading a big bag: LoadMoves).
static func open(pivot: Node3D, amount: float) -> void:
	pivot.rotation.y = float(pivot.get_meta("side", 1.0)) * float(pivot.get_meta("open_angle", OPEN_ANGLE)) \
		* clampf(amount, 0.0, 1.3)


## World point near the rear (free) edge of a door, following it as it swings: `y` height in car
## body space, `out` metres outside the hinge line (negative = on the inside lining), `inset` in
## from the edge.
static func grip(pivot: Node3D, y: float, out: float, inset: float) -> Vector3:
	var side := float(pivot.get_meta("side", 1.0))
	return pivot.global_transform * Vector3(side * out, y, Z_BACK - Z_FRONT - inset)


static func _cut(mi: MeshInstance3D, body: Node3D, pivots: Array[Node3D], o: Dictionary) -> void:
	# Each plane: [normal, d]; the door side is where w.dot(normal) >= d.
	var planes_for := func(sgn: float) -> Array:
		var p := [[Vector3(sgn, 0, 0), float(o.x_min) * sgn * sgn], [Vector3(0, 0, 1), float(o.z_front)],
			[Vector3(0, 0, -1), -float(o.z_back)], [Vector3(0, 1, 0), float(o.y_bottom)], [Vector3(0, -1, 0), -float(o.y_top)]]
		if o.has("slope"):
			var sl: Array = o.slope
			var m := (float(sl[3]) - float(sl[1])) / (float(sl[2]) - float(sl[0]))   # y = y0 + m (z - z0); keep below
			p.append([Vector3(0, -1, m), -float(sl[1]) + m * float(sl[0])])
		return p
	var plane_sets := [planes_for.call(1.0), planes_for.call(-1.0)]
	var glass_sets := plane_sets
	var glass_mode: bool = o.get("glass", false)
	if glass_mode and o.has("slope"):
		glass_sets = [plane_sets[0].slice(0, 5), plane_sets[1].slice(0, 5)]   # the 5 box planes only
	var xf := Models._local_xform(mi, body)
	var src := mi.mesh
	var keep := ArrayMesh.new()
	var door_meshes := [ArrayMesh.new(), ArrayMesh.new()]
	var keep_map := {}          # original surface -> new surface index (for override materials)
	var door_maps := [{}, {}]
	var touched := false
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
		var src_mat := src.surface_get_material(s)
		var is_glass := glass_mode and src_mat != null and src_mat.resource_name == "Windows"
		var sets: Array = glass_sets if is_glass else plane_sets
		var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		var order := PackedInt32Array()
		if idx != null and (idx as PackedInt32Array).size() > 0:
			order = idx
		else:
			order.resize(verts.size())
			for i in verts.size():
				order[i] = i
		var out_keep := _Poly.new(normals != null, uvs != null)
		var out_door := [_Poly.new(normals != null, uvs != null), _Poly.new(normals != null, uvs != null)]
		for t in range(0, order.size() - 2, 3):
			var poly := []
			for k in 3:
				var vi := order[t + k]
				poly.append({"p": verts[vi], "w": xf * verts[vi],
					"n": (normals as PackedVector3Array)[vi] if normals != null else Vector3.ZERO,
					"uv": (uvs as PackedVector2Array)[vi] if uvs != null else Vector2.ZERO})
			var c: Vector3 = (poly[0].w + poly[1].w + poly[2].w) / 3.0
			var d := -1
			if c.x > SIDE_MIN:
				d = 0
			elif c.x < -SIDE_MIN:
				d = 1
			if d < 0:
				out_keep.add(poly)
				continue
			# Peel off the parts outside each edge of the door outline; what's left is the door.
			var rest := poly
			for plane: Array in sets[d]:
				var split := _split(rest, plane[0], float(plane[1]))
				if split[1].size() >= 3:
					out_keep.add(split[1])
				rest = split[0]
				if rest.size() < 3:
					break
			if rest.size() >= 3:
				out_door[d].add(rest)
				if is_glass:
					out_door[d].add_back(rest)   # seen from the cab too
				touched = true
		var mat := src.surface_get_material(s)
		var over := mi.get_surface_override_material(s)
		if out_keep.count() > 0:
			keep.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_keep.arrays())
			keep.surface_set_material(keep.get_surface_count() - 1, mat)
			keep_map[s] = [keep.get_surface_count() - 1, over]
		for d in 2:
			var dp: _Poly = out_door[d]
			if dp.count() > 0:
				var dm: ArrayMesh = door_meshes[d]
				dm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dp.arrays())
				dm.surface_set_material(dm.get_surface_count() - 1, mat)
				door_maps[d][s] = [dm.get_surface_count() - 1, over]
	if not touched:
		return
	var overrides := []
	for s in src.get_surface_count():
		overrides.append(mi.get_surface_override_material(s))
	mi.mesh = keep
	for s in keep_map:
		mi.set_surface_override_material(keep_map[s][0], keep_map[s][1])
	for d in 2:
		var dm: ArrayMesh = door_meshes[d]
		if dm.get_surface_count() == 0:
			continue
		var part := MeshInstance3D.new()
		part.name = mi.name + "_door"
		part.mesh = dm
		part.layers = mi.layers
		part.cast_shadow = mi.cast_shadow
		part.material_override = mi.material_override
		# Same vertices as before: the part sits where the source mesh was, seen from the pivot.
		part.transform = pivots[d].transform.affine_inverse() * xf
		pivots[d].add_child(part)
		for s in door_maps[d]:
			part.set_surface_override_material(door_maps[d][s][0], door_maps[d][s][1])


## Splits a convex polygon by a plane (measured on the body-space point "w"). Returns
## [inside, outside], inside being where w.dot(normal) >= d.
static func _split(poly: Array, normal: Vector3, d: float) -> Array:
	var inside := []
	var outside := []
	var n := poly.size()
	for i in n:
		var a: Dictionary = poly[i]
		var b: Dictionary = poly[(i + 1) % n]
		var da := (a.w as Vector3).dot(normal) - d
		var db := (b.w as Vector3).dot(normal) - d
		if da >= 0.0:
			inside.append(a)
		else:
			outside.append(a)
		if (da >= 0.0) != (db >= 0.0):
			var t := da / (da - db)
			var m := {"p": (a.p as Vector3).lerp(b.p, t), "w": (a.w as Vector3).lerp(b.w, t),
				"n": (a.n as Vector3).lerp(b.n, t).normalized(), "uv": (a.uv as Vector2).lerp(b.uv, t)}
			inside.append(m)
			outside.append(m)
	return [inside, outside]


## Collects polygons (fan-triangulated) into surface arrays.
class _Poly:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var has_n := false
	var has_uv := false

	func _init(n: bool, uv: bool) -> void:
		has_n = n
		has_uv = uv

	func add(poly: Array) -> void:
		for i in range(1, poly.size() - 1):
			for v: Dictionary in [poly[0], poly[i], poly[i + 1]]:
				verts.append(v.p)
				normals.append(v.n)
				uvs.append(v.uv)

	## The same polygon facing the other way (reversed winding, flipped normals).
	func add_back(poly: Array) -> void:
		var flipped := []
		for i in range(poly.size() - 1, -1, -1):
			var v: Dictionary = (poly[i] as Dictionary).duplicate()
			v.n = -(v.n as Vector3)
			flipped.append(v)
		add(flipped)

	func count() -> int:
		return verts.size()

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = verts
		if has_n:
			a[Mesh.ARRAY_NORMAL] = normals
		if has_uv:
			a[Mesh.ARRAY_TEX_UV] = uvs
		return a
