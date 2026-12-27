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
## z_front, z_back (hinge at z_front), y_bottom, y_top, x_min, hinge_x, open_angle, "top_line" = [[z, y], ...]:
## a curved top edge (the door stays below it; the curve must fall away towards both ends), and "slope" =
## [z0, y0, z1, y1]: the door also stays below the line through those points (a raked pillar), and
## "glass": true = the model's window glass ignores that slope (the whole side window goes with the
## door) and the door's glass gets an inside face. "lean" = [y, x_top]: above height y the inner cut
## leans in, from x_min at y to x_top at y_top (a window that leans in towards the roof: all of it, and
## its frame, go with the door; the cruiser, #35 follow-up). "sliver" = a strip that thin along the front or
## back edge stays on the body. "inner" = [depth, material]: the door gets a body: an inner panel that
## follows its own skin `depth` metres in, and walls along its cut edges joining the two (the open door
## was one thin skin). "lining" = [name, layers]: a mesh of that name is the cab's own inner skin; its panel and walls go
## on those render layers only (they lie exactly in the window frame's and flickered through it: owner 2026-12-26).
static func build_outline(body: Node3D, roots: Array, o: Dictionary) -> Array[Node3D]:
	var cut := _outline(o)
	var pivots := hinges(body, o)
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


static func _outline(o: Dictionary) -> Dictionary:
	var cut := {"z_front": Z_FRONT, "z_back": Z_BACK, "y_bottom": Y_BOTTOM, "y_top": Y_TOP,
		"x_min": X_MIN, "hinge_x": HINGE_X, "open_angle": OPEN_ANGLE}
	cut.merge(o, true)
	return cut


## The two empty door pivots of build_outline, at their hinges.
static func hinges(body: Node3D, o: Dictionary) -> Array[Node3D]:
	var cut := _outline(o)
	var pivots: Array[Node3D] = []
	for side in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.name = "DoorR" if side > 0.0 else "DoorL"
		pivot.position = Vector3(side * float(cut.hinge_x), 0.0, float(cut.z_front))
		pivot.set_meta("side", side)
		pivot.set_meta("open_angle", float(cut.open_angle))
		pivot.set_meta("length", float(cut.z_back) - float(cut.z_front))
		pivot.set_meta("y_top", float(cut.y_top))
		if cut.has("slope"):   # the door's top edge: [z0, y0, z1, y1], z in the door's own frame (0 = hinge)
			var sl: Array = cut.slope
			pivot.set_meta("slope", [float(sl[0]) - float(cut.z_front), float(sl[1]), float(sl[2]) - float(cut.z_front), float(sl[3])])
		if cut.has("top_line"):   # [[z, y], ...] front to back, z in the door's own frame (0 = hinge)
			var tl := []
			for q: Array in cut.top_line:
				tl.append([float(q[0]) - float(cut.z_front), float(q[1])])
			pivot.set_meta("top_line", tl)
		body.add_child(pivot)
		pivots.append(pivot)
	return pivots


## 0 = shut, 1 = fully open, up to 1.3 = swung wide (108 degrees, for somebody loading a big bag: LoadMoves).
## The inside of a cut door (`o` = its build_outline options, with "inner"): a window sill cap along the
## belt line, an armrest on a fillet, a pull handle, a map pocket and a speaker, on the inner panel. Call it
## with the door shut. Each piece sits against the inner panel where it is: the skin is measured by a ray at
## the piece's top (car sides narrow towards the window: one flat plane put the upper ones through the paint).
## `trim` = the panel colour, `accent` = handle and grille. `o.fittings` (optional) = which pieces, by name
## (sill, armrest, fillet, handle, pocket, speaker): a short door has no room for all of them.
static func furnish(body: Node3D, pivot: Node3D, o: Dictionary, trim: Material, accent: Material) -> void:
	var side := float(pivot.get_meta("side", 1.0))
	var depth := float((o.inner as Array)[0])
	var z_front := float(o.z_front)
	var length := float(o.z_back) - z_front
	var belt := float((o.lean as Array)[0]) if o.has("lean") else (float(o.y_top) + float(o.y_bottom)) / 2.0
	var low := float(o.y_bottom)
	var tris := PackedVector3Array()
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.mesh is PrimitiveMesh:
			continue
		var xf := Models._local_xform(mi, body)
		for p: Vector3 in mi.mesh.get_faces():
			tris.append(xf * p)
	var skin_at := func(z: float, y: float) -> float:   # the paint's |x| there (outermost hit from outside)
		var best := 0.0
		for k in range(0, tris.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(Vector3(side * 3.0, y, z), Vector3(-side, 0.0, 0.0),
				tris[k], tris[k + 1], tris[k + 2])
			if hit != null:
				best = maxf(best, side * (hit as Vector3).x)   # (the ray crosses the far side too)
		return best
	var wanted: Array = o.get("fittings", ["sill", "armrest", "fillet", "handle", "pocket", "speaker"])
	# [size (x = out of the panel), height, along the door (share), material, name]
	for part: Array in [
			[Vector3(0.05, 0.025, length * 0.9), belt - 0.0125, 0.5, trim, "sill"],       # sill cap under the glass
			[Vector3(0.08, 0.045, length * 0.42), belt - 0.2, 0.58, trim, "armrest"],     # armrest
			[Vector3(0.045, 0.08, length * 0.3), belt - 0.26, 0.58, trim, "fillet"],      # its fillet down to the panel
			[Vector3(0.03, 0.028, 0.15), belt - 0.12, 0.3, accent, "handle"],             # pull handle
			[Vector3(0.045, 0.1, length * 0.52), low + 0.17, 0.55, trim, "pocket"],       # map pocket
			[Vector3(0.012, 0.14, 0.14), low + 0.2, 0.13, accent, "speaker"]]:            # speaker grille
		if not str(part[4]) in wanted:
			continue
		var size: Vector3 = part[0]
		var y := float(part[1])
		var z := z_front + length * float(part[2])
		var top := y + size.y / 2.0
		var panel := minf(skin_at.call(z - size.z * 0.4, top), skin_at.call(z + size.z * 0.4, top)) - depth
		var bm := BoxMesh.new()
		bm.size = size
		var mi := MeshInstance3D.new()
		mi.name = "DoorTrim"
		mi.mesh = bm
		mi.material_override = part[3]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# body space (door shut) -> the pivot's space
		mi.position = pivot.transform.affine_inverse() * Vector3(side * (panel - size.x / 2.0 + 0.004), y, z)
		pivot.add_child(mi)


static func open(pivot: Node3D, amount: float) -> void:
	pivot.rotation.y = float(pivot.get_meta("side", 1.0)) * float(pivot.get_meta("open_angle", OPEN_ANGLE)) \
		* clampf(amount, 0.0, 1.3)


## World point near the rear (free) edge of a door, following it as it swings: `y` height in car
## body space, `out` metres outside the hinge line (negative = on the inside lining), `inset` in
## from the edge.
## The height of the door's top edge `inset` m in from its rear edge (body space; a raked door slopes down to the back).
static func top_at(pivot: Node3D, inset: float) -> float:
	var top := float(pivot.get_meta("y_top", Y_TOP))
	if pivot.has_meta("slope"):
		var sl: Array = pivot.get_meta("slope")
		var z := float(pivot.get_meta("length", Z_BACK - Z_FRONT)) - inset
		top = minf(top, float(sl[1]) + (float(sl[3]) - float(sl[1])) / (float(sl[2]) - float(sl[0])) * (z - float(sl[0])))
	if pivot.has_meta("top_line"):
		var tl: Array = pivot.get_meta("top_line")
		var z := float(pivot.get_meta("length", Z_BACK - Z_FRONT)) - inset
		for i in tl.size() - 1:
			if z <= float(tl[i + 1][0]) or i == tl.size() - 2:
				var t := (z - float(tl[i][0])) / (float(tl[i + 1][0]) - float(tl[i][0]))
				top = minf(top, lerpf(float(tl[i][1]), float(tl[i + 1][1]), clampf(t, 0.0, 1.0)))
				break
	return top


static func grip(pivot: Node3D, y: float, out: float, inset: float) -> Vector3:
	var side := float(pivot.get_meta("side", 1.0))
	return pivot.global_transform * Vector3(side * out, y, float(pivot.get_meta("length", Z_BACK - Z_FRONT)) - inset)


static func _cut(mi: MeshInstance3D, body: Node3D, pivots: Array[Node3D], o: Dictionary) -> void:
	# Each plane: [normal, d]; the door side is where w.dot(normal) >= d.
	var planes_for := func(sgn: float) -> Array:
		var p := [[Vector3(sgn, 0, 0), float(o.x_min) * sgn * sgn], [Vector3(0, 0, 1), float(o.z_front)],
			[Vector3(0, 0, -1), -float(o.z_back)], [Vector3(0, 1, 0), float(o.y_bottom)], [Vector3(0, -1, 0), -float(o.y_top)]]
		if o.has("slope"):
			var sl: Array = o.slope
			var m := (float(sl[3]) - float(sl[1])) / (float(sl[2]) - float(sl[0]))   # y = y0 + m (z - z0); keep below
			p.append([Vector3(0, -1, m), -float(sl[1]) + m * float(sl[0])])
		if o.has("top_line"):   # a curved top edge: below every segment's line (the curve falls away to both ends)
			var tl: Array = o.top_line
			for i in tl.size() - 1:
				var a: Array = tl[i]
				var b: Array = tl[i + 1]
				var m := (float(b[1]) - float(a[1])) / (float(b[0]) - float(a[0]))
				p.append([Vector3(0, -1, m), -float(a[1]) + m * float(a[0])])
		return p
	var plane_sets := [planes_for.call(1.0), planes_for.call(-1.0)]
	var glass_sets := plane_sets
	var glass_mode: bool = o.get("glass", false)
	if glass_mode and (o.has("slope") or o.has("top_line")):
		glass_sets = [plane_sets[0].slice(0, 5), plane_sets[1].slice(0, 5)]   # the 5 box planes only
	# "lean": above lean[0] the first plane (the inner cut) tilts in to lean[1] at y_top.
	var lean_y := INF
	var lean_k := 0.0
	if o.has("lean"):
		lean_y = float(o.lean[0])
		lean_k = (float(o.x_min) - float(o.lean[1])) / (float(o.y_top) - lean_y)
	var leaned := func(sets: Array) -> Array:
		var out := []
		for d in 2:
			var sgn := 1.0 if d == 0 else -1.0
			var ps: Array = (sets[d] as Array).duplicate()
			ps[0] = [Vector3(sgn, lean_k, 0.0), float(o.x_min) + lean_k * lean_y]
			out.append(ps)
		return out
	var lean_planes: Array = leaned.call(plane_sets) if o.has("lean") else plane_sets
	var lean_glass: Array = leaned.call(glass_sets) if o.has("lean") else glass_sets
	var xf := Models._local_xform(mi, body)
	var src := mi.mesh
	var keep := ArrayMesh.new()
	var door_meshes := [ArrayMesh.new(), ArrayMesh.new()]
	var keep_map := {}          # original surface -> new surface index (for override materials)
	var door_maps := [{}, {}]
	var touched := false
	var inner: Array = o.get("inner", [])
	var inner_poly := [_Poly.new(true, true), _Poly.new(true, true)]
	var edges := [{}, {}]   # "a|b" (rounded body-space ends) -> [a, b, count]: walls go on edges used once
	var inv := xf.affine_inverse()
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
		var src_mat := src.surface_get_material(s)
		var is_glass := glass_mode and src_mat != null and src_mat.resource_name == "Windows"
		var sets: Array = glass_sets if is_glass else plane_sets
		var sets_up: Array = lean_glass if is_glass else lean_planes
		var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
		var cols: Variant = arrays[Mesh.ARRAY_COLOR]   # kept on both parts (the logo taxi marks its inside in them)
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		var order := PackedInt32Array()
		if idx != null and (idx as PackedInt32Array).size() > 0:
			order = idx
		else:
			order.resize(verts.size())
			for i in verts.size():
				order[i] = i
		var out_keep := _Poly.new(normals != null, uvs != null, cols != null)
		var out_door := [_Poly.new(normals != null, uvs != null, cols != null), _Poly.new(normals != null, uvs != null, cols != null)]
		for t in range(0, order.size() - 2, 3):
			var poly := []
			for k in 3:
				var vi := order[t + k]
				poly.append({"p": verts[vi], "w": xf * verts[vi],
					"n": (normals as PackedVector3Array)[vi] if normals != null else Vector3.ZERO,
					"uv": (uvs as PackedVector2Array)[vi] if uvs != null else Vector2.ZERO,
					"c": (cols as PackedColorArray)[vi] if cols != null else Color.WHITE})
			var c: Vector3 = (poly[0].w + poly[1].w + poly[2].w) / 3.0
			var d := -1
			if c.x > SIDE_MIN:
				d = 0
			elif c.x < -SIDE_MIN:
				d = 1
			if d < 0:
				out_keep.add(poly)
				continue
			# Peel off the parts outside each edge of the door outline; what's left is the door. With "lean"
			# the part above lean_y is peeled with the leaning inner cut.
			var pieces := [[poly, sets[d]]]
			if lean_y < INF:
				var by_y := _split(poly, Vector3.UP, lean_y)
				pieces = [[by_y[0], sets_up[d]], [by_y[1], sets[d]]]
			for piece: Array in pieces:
				var rest: Array = piece[0]
				if rest.size() < 3:
					continue
				for plane: Array in piece[1]:
					var split := _split(rest, plane[0], float(plane[1]))
					if split[1].size() >= 3:
						out_keep.add(split[1])
					rest = split[0]
					if rest.size() < 3:
						break
				# `sliver`: a strip that thin along the door's front or back edge stays on the body (#35: the
				# cruiser's dark trim left a thin curved "whisker" on the door that swung out with it).
				if rest.size() >= 3 and o.has("sliver"):
					var z0 := INF
					var z1 := -INF
					for v: Dictionary in rest:
						z0 = minf(z0, (v.w as Vector3).z)
						z1 = maxf(z1, (v.w as Vector3).z)
					if z1 < float(o.z_front) + float(o.sliver) or z0 > float(o.z_back) - float(o.sliver):
						out_keep.add(rest)
						rest = []
				if rest.size() >= 3:
					out_door[d].add(rest)
					if is_glass:
						out_door[d].add_back(rest)   # seen from the cab too
					elif not inner.is_empty():
						var shift := Vector3(-float(inner[0]) * (1.0 if d == 0 else -1.0), 0.0, 0.0)
						var copy := []
						for v: Dictionary in rest:
							var c2 := v.duplicate()
							c2.w = (v.w as Vector3) + shift
							c2.p = inv * (c2.w as Vector3)
							copy.append(c2)
						inner_poly[d].add_back(copy)
						for i in rest.size():
							var a: Dictionary = rest[i]
							var b: Dictionary = rest[(i + 1) % rest.size()]
							var cut_edge := false   # along the cut itself: always a wall (rounded, tiny ones cancelled out: cracks)
							for plane: Array in piece[1]:
								if absf((a.w as Vector3).dot(plane[0]) - float(plane[1])) < 0.0006 and absf((b.w as Vector3).dot(plane[0]) - float(plane[1])) < 0.0006:
									cut_edge = true
									break
							if cut_edge:
								edges[d]["cut%d" % edges[d].size()] = [a, b, 1, shift]
								continue
							var ka := str((a.w as Vector3).snappedf(0.002))
							var kb := str((b.w as Vector3).snappedf(0.002))
							var key := ka + "|" + kb if ka < kb else kb + "|" + ka
							var e: Array = edges[d].get(key, [a, b, 0, shift])
							e[2] = int(e[2]) + 1
							edges[d][key] = e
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
	for d in 2:   # the walls: every edge used by one door polygon only (the cut outline, mostly)
		if inner.is_empty():
			break
		for e: Array in edges[d].values():
			if int(e[2]) != 1:
				continue
			var a: Dictionary = e[0]
			var b: Dictionary = e[1]
			var sh: Vector3 = e[3]
			var quad := []
			for w: Vector3 in [a.w, b.w, (b.w as Vector3) + sh, (a.w as Vector3) + sh]:
				quad.append({"p": inv * w, "w": w, "n": Vector3.ZERO, "uv": Vector2.ZERO, "c": Color.WHITE})
			var n := ((b.w as Vector3) - (a.w as Vector3)).cross(sh).normalized()
			for v: Dictionary in quad:
				v.n = n
			inner_poly[d].add(quad)
			inner_poly[d].add_back(quad)   # (either way round: both faces)
		var ip: _Poly = inner_poly[d]
		var lining: Array = o.get("lining", [])
		if ip.count() > 0 and not lining.is_empty() and str(mi.name).begins_with(str(lining[0])):
			var own := ArrayMesh.new()
			own.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ip.arrays())
			own.surface_set_material(0, inner[1])
			var panel := MeshInstance3D.new()
			panel.name = mi.name + "_panel"
			panel.mesh = own
			panel.layers = int(lining[1])
			panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			panel.transform = pivots[d].transform.affine_inverse() * xf
			pivots[d].add_child(panel)
		elif ip.count() > 0:
			var dm: ArrayMesh = door_meshes[d]
			dm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ip.arrays())
			dm.surface_set_material(dm.get_surface_count() - 1, inner[1])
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
		# Same vertices as before: the part sits where the source mesh was, seen from the pivot.
		part.transform = pivots[d].transform.affine_inverse() * xf
		pivots[d].add_child(part)
		for s in door_maps[d]:
			part.set_surface_override_material(door_maps[d][s][0], door_maps[d][s][1])
		if inner.is_empty():
			part.material_override = mi.material_override
		elif mi.material_override:   # (an override would paint the inner panel too: per surface instead)
			for s in door_maps[d]:
				part.set_surface_override_material(door_maps[d][s][0], mi.material_override)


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
				"n": (a.n as Vector3).lerp(b.n, t).normalized(), "uv": (a.uv as Vector2).lerp(b.uv, t),
				"c": (a.get("c", Color.WHITE) as Color).lerp(b.get("c", Color.WHITE), t)}
			inside.append(m)
			outside.append(m)
	return [inside, outside]


## Collects polygons (fan-triangulated) into surface arrays.
class _Poly:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var has_n := false
	var has_uv := false
	var has_c := false

	func _init(n: bool, uv: bool, c := false) -> void:
		has_n = n
		has_uv = uv
		has_c = c

	func add(poly: Array) -> void:
		for i in range(1, poly.size() - 1):
			for v: Dictionary in [poly[0], poly[i], poly[i + 1]]:
				verts.append(v.p)
				normals.append(v.n)
				uvs.append(v.uv)
				colors.append(v.get("c", Color.WHITE))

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
		if has_c:
			a[Mesh.ARRAY_COLOR] = colors
		return a
