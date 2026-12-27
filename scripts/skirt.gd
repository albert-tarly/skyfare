class_name Skirt
extends RefCounted
## F_Formal's dress seated (owner, 2026-12-27: the skirt kept its standing bell and stood 8 cm off the lap). Its mesh
## gets a second shape, the cloth close round both thighs, mixed in by how far the thighs are bent, in any scene
## (skeleton_updated). The middle of the front also goes with the thighs now: it hung from the hips and sank to the seat.
## Bind space: y up, faces +Z; the skirt's rows are at y 0.66-0.75 (hem), 0.80, 0.92, 1.035; the waist (1.12) stays.

const TOP := 1.08               # above this it is the waist, sewn to the bodice
const MIDDLE := 0.054           # z of the thighs' middle
const LOOSE := Vector2(1.02, 0.76)   # y: from close round the hips to loose at the hem
## The seated outline from the front round to behind: [angle about the thighs' middle (deg), half width and z at the hips, the same
## at the hem]. The thighs: half width 0.168, z -0.012 .. 0.122; the seat is at about z -0.02.
const LAID := [[90.0, Vector2(0.0, 0.132), Vector2(0.0, 0.13)], [57.0, Vector2(0.095, 0.136), Vector2(0.095, 0.139)],
	[40.0, Vector2(0.15, 0.12), Vector2(0.158, 0.124)], [20.0, Vector2(0.178, 0.075), Vector2(0.205, 0.06)],
	[-4.0, Vector2(0.182, 0.03), Vector2(0.262, -0.012)], [-24.0, Vector2(0.155, -0.012), Vector2(0.19, -0.022)],
	[-50.0, Vector2(0.1, -0.03), Vector2(0.105, -0.024)], [-90.0, Vector2(0.0, -0.035), Vector2(0.0, -0.024)]]
const BENT := Vector2(0.5, 1.3) # rad the thighs are bent: from standing cloth to seated cloth

static var _cut := {}           # mesh -> copy with the seated shape


static func wear(model: Node3D) -> void:
	for mi: MeshInstance3D in model.find_children("*Legs*", "MeshInstance3D", true, false):
		if not mi.mesh or not mi.skin:
			continue
		var sk := mi.get_node(mi.skeleton) as Skeleton3D
		if not _cut.has(mi.mesh):
			_cut[mi.mesh] = _tailor(mi, sk)
		mi.mesh = _cut[mi.mesh]
		if mi.mesh.get_blend_shape_count() > 0:
			sk.skeleton_updated.connect(_follow.bind(sk, mi))


## How far the thighs are bent -> how much of the seated shape.
static func _follow(sk: Skeleton3D, mi: MeshInstance3D) -> void:
	var bent := 0.0
	for h: String in ["L", "R"]:
		var b := sk.find_bone("UpperLeg." + h)
		var now := sk.get_bone_global_pose(b).basis.y.normalized()
		bent += now.angle_to(sk.get_bone_global_rest(b).basis.y.normalized()) * 0.5
	var w := smoothstep(BENT.x, BENT.y, bent)
	if absf(mi.get_blend_shape_value(0) - w) > 0.002:
		mi.set_blend_shape_value(0, w)


## A point of the skirt where it lies when seated (still in bind space: the bones carry it): the top on the thighs, the
## sides falling loosely from them and spread out on the seat, more so towards the hem (owner: not glued to the legs).
static func seated(v: Vector3) -> Vector3:
	if v.y > TOP:
		return v
	var a := rad_to_deg(atan2(v.z - MIDDLE, absf(v.x)))   # 90 = the front (the lap), 0 = the side, -90 = behind (the seat)
	var loose := smoothstep(LOOSE.x, LOOSE.y, v.y)
	var q := Vector2.ZERO
	for i in range(1, LAID.size()):
		var hi: Array = LAID[i - 1]
		var lo: Array = LAID[i]
		if a >= float(lo[0]) or i == LAID.size() - 1:
			var f := clampf(inverse_lerp(float(hi[0]), float(lo[0]), a), 0.0, 1.0)
			q = (hi[1] as Vector2).lerp(hi[2], loose).lerp((lo[1] as Vector2).lerp(lo[2], loose), f)
			break
	# A soft wave along the spread edge.
	q.x += 0.012 * sin(v.y * 34.0 + (1.3 if v.x > 0.0 else 0.0)) * loose * smoothstep(30.0, 0.0, absf(a))
	return Vector3(q.x * signf(v.x) if absf(v.x) > 0.001 else 0.0, v.y, q.y)


static func _tailor(mi: MeshInstance3D, sk: Skeleton3D) -> ArrayMesh:
	var src := mi.mesh as ArrayMesh
	var out := ArrayMesh.new()
	out.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	out.add_blend_shape("seated")
	var bind := {}
	for b in mi.skin.get_bind_count():
		var nm := str(mi.skin.get_bind_name(b))
		bind[nm if nm != "" else sk.get_bone_name(mi.skin.get_bind_bone(b))] = b
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null:   # (headless now and then: no data; see Models._stretched_mesh)
			return src
		var m := src.surface_get_material(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var v2 := v.duplicate()
		var n2 := n.duplicate()
		if m and m.resource_name == "LimeGreen":
			var ids: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per := ids.size() / v.size()
			for i in v.size():
				v2[i] = seated(v[i])
				if absf(v[i].x) > 0.02 or v[i].z < 0.12 or v[i].y > TOP:
					continue
				var legs := lerpf(0.88, 0.73, smoothstep(0.92, 1.035, v[i].y)) * 0.5   # (as its neighbours)
				var on := [["UpperLeg.L", legs], ["UpperLeg.R", legs], ["Body", 1.0 - legs * 2.0]]
				for k in per:
					ids[i * per + k] = int(bind[on[k][0]]) if k < 3 else 0
					ws[i * per + k] = float(on[k][1]) if k < 3 else 0.0
			a[Mesh.ARRAY_BONES] = ids
			a[Mesh.ARRAY_WEIGHTS] = ws
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			for f in range(0, idx.size() - 2, 3):   # (flat faces, as the model's own)
				var was := (v[idx[f + 1]] - v[idx[f]]).cross(v[idx[f + 2]] - v[idx[f]])
				var now := (v2[idx[f + 1]] - v2[idx[f]]).cross(v2[idx[f + 2]] - v2[idx[f]])
				if now.length() < 1e-9:
					continue
				now = now.normalized() * (1.0 if was.dot(n[idx[f]]) > 0.0 else -1.0)
				for k in 3:
					n2[idx[f + k]] = now
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = v2
		shape[Mesh.ARRAY_NORMAL] = n2
		shape[Mesh.ARRAY_TANGENT] = a[Mesh.ARRAY_TANGENT]
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), a, [shape], {}, src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(s, m)
		out.surface_set_name(s, src.surface_get_name(s))
	return out
