extends RefCounted
## What goes through what: the edges of one thing's triangles against the surface of another (real meshes, posed as they
## are now, so not bones and boxes). Used by tools/render_pack.gd (--clash) and ActingDemo (--acting-clash). Read after
## the pose is set; arms placed by modifiers (TwoBoneIK3D) are not seen, TipsyBody's are.

const PARTS := {"Head": "head", "Neck": "head", "Shoulder": "arm", "UpperArm": "arm", "LowerArm": "forearm", "Wrist": "hand",
	"Index": "hand", "Middle": "hand", "Ring": "hand", "Pinky": "hand", "Thumb": "hand", "UpperLeg": "leg", "LowerLeg": "leg", "Foot": "leg", "Toe": "leg"}


## World triangles of a person: [points, a name per triangle ("hand.L", "head", "trunk"...)].
static func person(p: Node3D) -> Array:
	var sk: Skeleton3D = Models._skeleton(p)
	var pts := PackedVector3Array()
	var names := PackedStringArray()
	for c in sk.get_children():
		if not (c is MeshInstance3D and c.mesh and c.skin and c.is_visible_in_tree()):
			continue
		var binds: Array[Transform3D] = []
		var tags := PackedStringArray()
		for i in c.skin.get_bind_count():
			var b: int = c.skin.get_bind_bone(i)
			if b < 0 or str(c.skin.get_bind_name(i)) != "":
				b = sk.find_bone(c.skin.get_bind_name(i))
			binds.append(sk.global_transform * sk.get_bone_global_pose(b) * c.skin.get_bind_pose(i) if b >= 0 else Transform3D())
			var bone := sk.get_bone_name(b) if b >= 0 else ""
			var tag := "trunk"
			for k: String in PARTS:
				if bone.begins_with(k):
					tag = PARTS[k] + (bone.right(2) if bone.right(2) in [".L", ".R"] else "")
			tags.append(tag)
		for s in c.mesh.get_surface_count():
			var arr: Array = c.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / vs.size()
			var at := PackedVector3Array()
			var main := PackedInt32Array()
			for i in vs.size():
				var q := Vector3.ZERO
				var top := 0
				for k in per:
					q += binds[bones[i * per + k]] * vs[i] * ws[i * per + k]
					if ws[i * per + k] > ws[i * per + top]:
						top = k
				at.append(q)
				main.append(bones[i * per + top])
			var idx := PackedInt32Array(range(vs.size()))
			if arr[Mesh.ARRAY_INDEX] != null and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
				idx = arr[Mesh.ARRAY_INDEX]
			for i in range(0, idx.size(), 3):
				for j in 3:
					pts.append(at[idx[i + j]])
				names.append(tags[main[idx[i]]])
	return [pts, names]


## World triangles of everything drawn under `n` (not under `but`).
static func thing(n: Node, but: Array = []) -> PackedVector3Array:
	var pts := PackedVector3Array()
	if n in but:
		return pts
	if n is MeshInstance3D and n.mesh and n.is_visible_in_tree():
		for v: Vector3 in n.mesh.get_faces():
			pts.append(n.global_transform * v)
	for c in n.get_children():
		pts.append_array(thing(c, but))
	return pts


static func solid(pts: PackedVector3Array) -> TriangleMesh:
	var t := TriangleMesh.new()
	t.create_from_faces(pts)
	return t


## The edges of `pts` that cross `wall`: {name: [how many, the middle of the crossings, the longest way past it in m]}.
## Names: `names` per triangle of pts, or `wall_names` per triangle of the wall.
static func crossings(pts: PackedVector3Array, wall: TriangleMesh, names := PackedStringArray(), wall_names := PackedStringArray()) -> Dictionary:
	var out := {}
	for i in range(0, pts.size(), 3):
		for j in 3:
			var a := pts[i + j]
			var b := pts[i + (j + 1) % 3]
			var hit := wall.intersect_segment(a, b)
			if hit.is_empty():
				continue
			var name := names[i / 3] if not names.is_empty() else wall_names[int(hit.face_index)] if not wall_names.is_empty() else "it"
			var e: Array = out.get_or_add(name, [0, Vector3.ZERO, 0.0])
			e[0] += 1
			e[1] += hit.position
			e[2] = maxf(e[2], minf((hit.position as Vector3).distance_to(a), (hit.position as Vector3).distance_to(b)))
	for k: String in out:
		out[k][1] /= float(out[k][0])
	return out


static func text(d: Dictionary, inv := Transform3D()) -> String:
	var t := ""
	for k: String in d:
		var at: Vector3 = inv * (d[k][1] as Vector3)
		t += "%s x%d (%.2f %.2f %.2f) %.0fcm  " % [k, d[k][0], at.x, at.y, at.z, d[k][2] * 100.0]
	return t
