class_name PartyGlow
## The Partier's glow sticks (docs/passenger_acting_plan.md, "necklace: code"): a glowing tube round the neck,
## lying on the shoulders and the chest, and glow bracelets on both wrists. Fitted to each body model's own
## mesh (collars, hoods, sleeves), so nothing is set by hand; the fit is made once per model and reused.

const TUBE := 0.0065         # m, half the tube's thickness
const OFF := 0.004           # m it lies clear of the cloth
const NECK_SIDE := 0.118     # m from the neck's middle: to the sides,
const NECK_FRONT := 0.135    # ... the front
const NECK_BACK := 0.085     # ... and the back
const DROP_BACK := 0.05      # m the back may
const DROP := 0.1            # m the front may hang below the highest spot on the shoulders
const N := 40                # spots round the neck
const WRIST_UP := [0.045, 0.067]   # m up the forearm from the wrist: the bracelets' places
## [necklace, bracelet, second bracelet]
const COLORS := [[Color(1.0, 0.12, 0.55), Color(0.1, 0.85, 1.0), Color(0.45, 1.0, 0.15)],
	[Color(0.35, 1.0, 0.15), Color(1.0, 0.15, 0.6), Color(1.0, 0.75, 0.1)],
	[Color(0.1, 0.8, 1.0), Color(1.0, 0.45, 0.08), Color(1.0, 0.15, 0.6)],
	[Color(1.0, 0.5, 0.08), Color(0.6, 0.25, 1.0), Color(0.1, 0.85, 1.0)]]
static var _fits := {}       # body model -> {"neck": [points], "R0"/"R1"/"L0": [centre, axis, radius]} (bone space)


static func wear(person: Node3D, seed_at: int) -> void:
	var sk := Models._skeleton(person)
	if not sk:
		return
	var model := int(person.get_meta("model", -1))
	if not _fits.has(model):
		_fits[model] = _fit(person, sk)
	var fit: Dictionary = _fits[model]
	var head := PaxProps.head_mesh(sk)
	var on := head.layers if head else 1
	var cols: Array = COLORS[posmod(seed_at, COLORS.size())]
	if fit.has("neck"):
		_put(sk, "Chest", _tube(fit.neck, TUBE), cols[0], on)
	for e: Array in [["R0", cols[1]], ["R1", cols[2]], ["L0", cols[0]]]:
		if not fit.has(e[0]):
			continue
		var ring: Array = fit[e[0]]
		var pts: Array[Vector3] = []
		var ax: Vector3 = ring[1]
		var u := ax.cross(Vector3.RIGHT if absf(ax.x) < 0.7 else Vector3.UP).normalized()
		var v := ax.cross(u)
		for i in 20:
			var a := TAU * i / 20.0
			pts.append((ring[0] as Vector3) + (u * cos(a) + v * sin(a)) * float(ring[2]))
		_put(sk, "LowerArm." + str(e[0])[0], _tube(pts, TUBE * 0.8), e[1], on)


static func _put(sk: Skeleton3D, bone: String, mesh: ArrayMesh, c: Color, on: int) -> void:
	var at := BoneAttachment3D.new()
	at.name = "Glow" + bone.replace(".", "")
	at.bone_name = bone
	sk.add_child(at)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c * 0.5
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 2.2
	mi.material_override = mat
	mi.layers = on
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(mi)


## A closed round tube through `pts`.
static func _tube(pts: Array, r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROUND := 8
	var n := pts.size()
	var mid := Vector3.ZERO
	for p: Vector3 in pts:
		mid += p / n
	for i in n:
		var p: Vector3 = pts[i]
		var along := ((pts[(i + 1) % n] as Vector3) - (pts[(i + n - 1) % n] as Vector3)).normalized()
		var out := p - mid
		out = (out - along * out.dot(along)).normalized()
		var side := along.cross(out)
		for j in ROUND:
			var w := TAU * j / ROUND
			var d := out * cos(w) + side * sin(w)
			st.set_normal(d)
			st.add_vertex(p + d * r)
	for i in n:
		for j in ROUND:
			var a := i * ROUND + j
			var b := i * ROUND + (j + 1) % ROUND
			var c := (i + 1) % n * ROUND + j
			var e := (i + 1) % n * ROUND + (j + 1) % ROUND
			for k: int in [a, c, e, a, e, b]:
				st.add_index(k)
	return st.commit()


## Measured on the body standing in the "Idle_Neutral" frame (arms down), read straight from the animation.
static func _fit(person: Node3D, sk: Skeleton3D) -> Dictionary:
	var out := {}
	var globals := _standing(person, sk)
	var tris := PackedVector3Array()
	var arms := {"L": PackedVector3Array(), "R": PackedVector3Array()}   # only the forearms' own cloth and skin
	for c in sk.get_children():
		if c is MeshInstance3D and c.mesh and c.skin and c != PaxProps.head_mesh(sk):
			tris.append_array(_skinned(c, sk, globals))
			for h: String in arms:
				arms[h] = (arms[h] as PackedVector3Array) + (_skinned(c, sk, globals, [sk.find_bone("LowerArm." + h), sk.find_bone("Wrist." + h)]))
	var neck: Vector3 = globals[sk.find_bone("Neck")].origin
	# The tube's line seen from above, dropped onto the cloth.
	var ys: Array[float] = []
	var flat: Array[Vector2] = []
	for i in N:
		var a := TAU * i / N
		var c := cos(a)   # 1 = the front (+Z)
		var p := Vector2(neck.x + sin(a) * NECK_SIDE, neck.z + c * (NECK_FRONT if c > 0.0 else NECK_BACK))
		flat.append(p)
		ys.append(_top_at(tris, p, neck.y + 0.1))
	var high := -INF
	for y in ys:
		high = maxf(high, y)
	for i in N:
		ys[i] = maxf(ys[i], high - lerpf(DROP_BACK, DROP, smoothstep(-0.3, 0.5, cos(TAU * i / N))))
	for pass_n in 14:   # smooth, but never into the cloth
		var was := ys.duplicate()
		for i in N:
			ys[i] = maxf(was[i], (was[(i + N - 1) % N] + was[i] + was[(i + 1) % N]) / 3.0)
	var chest := globals[sk.find_bone("Chest")].affine_inverse()
	var pts: Array[Vector3] = []
	for i in N:
		pts.append(chest * Vector3(flat[i].x, ys[i] + TUBE + OFF, flat[i].y))
	out.neck = pts
	for h: String in ["L", "R"]:
		var fore := globals[sk.find_bone("LowerArm." + h)]
		var w: Vector3 = globals[sk.find_bone("Wrist." + h)].origin
		var ax := (fore.origin - w).normalized()
		for k in (2 if h == "R" else 1):
			var at := w + ax * float(WRIST_UP[k])
			var cut: Array[Vector3] = []
			var arm: PackedVector3Array = arms[h]
			for i in range(0, arm.size(), 3):
				for j in 3:
					var p := arm[i + j]
					var q := arm[i + (j + 1) % 3]
					var dp := (p - at).dot(ax)
					var dq := (q - at).dot(ax)
					if dp * dq < 0.0:
						var x := p.lerp(q, dp / (dp - dq))
						if x.distance_to(at) < 0.08:
							cut.append(x)
			if cut.is_empty():
				continue
			var mid := Vector3.ZERO
			for x in cut:
				mid += x / cut.size()
			var r := 0.0
			for x in cut:
				r = maxf(r, x.distance_to(mid))
			var inv := fore.affine_inverse()
			out["%s%d" % [h, k]] = [inv * mid, (inv.basis * ax).normalized(), r + 0.004]
	return out


## The highest cloth under a spot (x, z) seen from above, below `lid`.
static func _top_at(tris: PackedVector3Array, p: Vector2, lid: float) -> float:
	var best := -INF
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1e-9:
			continue
		var u := ((b.z - c.z) * (p.x - c.x) + (c.x - b.x) * (p.y - c.z)) / d
		var v := ((c.z - a.z) * (p.x - c.x) + (a.x - c.x) * (p.y - c.z)) / d
		if u < 0.0 or v < 0.0 or u + v > 1.0:
			continue
		var y := u * a.y + v * b.y + (1.0 - u - v) * c.y
		if y < lid:
			best = maxf(best, y)
	return best


## Every bone (skeleton space) in the first frame of "Idle_Neutral", without playing it.
static func _standing(person: Node3D, sk: Skeleton3D) -> Array[Transform3D]:
	var local: Array[Transform3D] = []
	for b in sk.get_bone_count():
		local.append(sk.get_bone_rest(b))
	var ap := person.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap and ap.has_animation("Idle_Neutral"):
		var an := ap.get_animation("Idle_Neutral")
		for t in an.get_track_count():
			var b := sk.find_bone(str(an.track_get_path(t).get_concatenated_subnames()))
			if b < 0:
				continue
			if an.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				local[b].basis = Basis(an.rotation_track_interpolate(t, 0.5)).scaled_local(local[b].basis.get_scale())
			elif an.track_get_type(t) == Animation.TYPE_POSITION_3D:
				local[b].origin = an.position_track_interpolate(t, 0.5)
	var out: Array[Transform3D] = []
	for b in local.size():
		var parent := sk.get_bone_parent(b)
		out.append(local[b] if parent < 0 else out[parent] * local[b])
	return out


## A skinned mesh's triangles as drawn with the bones at `globals` (skeleton space); `only` = just those held
## mostly by these bones.
static func _skinned(mi: MeshInstance3D, sk: Skeleton3D, globals: Array[Transform3D], only: Array = []) -> PackedVector3Array:
	var binds: Array[Transform3D] = []
	var mine: Array[bool] = []
	for i in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(i)
		if b < 0 or str(mi.skin.get_bind_name(i)) != "":
			b = sk.find_bone(mi.skin.get_bind_name(i))
		mine.append(b in only)
		binds.append(globals[b] * mi.skin.get_bind_pose(i) if b >= 0 else Transform3D.IDENTITY)
	var out := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:   # (a headless run sometimes gets no mesh data)
			continue
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / vs.size()
		var at := PackedVector3Array()
		var held := PackedFloat32Array()
		for i in vs.size():
			var p := Vector3.ZERO
			var share := 0.0
			for k in per:
				var w := ws[i * per + k]
				if w > 0.0:
					p += binds[bones[i * per + k]] * vs[i] * w
					share += w if mine[bones[i * per + k]] else 0.0
			at.append(p)
			held.append(share)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in range(0, idx.size(), 3):
			if not only.is_empty() and held[idx[i]] + held[idx[i + 1]] + held[idx[i + 2]] < 1.5:
				continue
			for j in 3:
				out.append(at[idx[i + j]])
	return out
