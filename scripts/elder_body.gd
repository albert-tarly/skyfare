class_name ElderBody
extends RefCounted
## The Old-Timer's body (style Models.STYLE_ELDER), made from the plain young models (owner, 2026-12-15: they
## looked young): reshaped meshes (no waist, a belly, a lower chest, loose long clothes), an old posture that
## Models.pose puts on every pose (bent spine, low shoulders, bent knees) and a walk led by the stick
## (stick, then one foot, then the other). Photos: tools/render_elder.gd.
## Mesh space = the rig's T-pose: +Y up, faces +Z, their left +X, ~1.8 m tall.

# --- Shape ---------------------------------------------------------------------------------------------
const CLOTH := 0.014          # m the shirt stands off the body
const SLEEVE := 0.021         # ... the long sleeves at the shoulder,
const CUFF := 0.026           # ... and at the wrist
const SLEEVE_TO := 0.9        # share of the forearm they cover
const LEG_TOP := 0.012        # ... the trousers at the hip
const LEG_R := [0.083, 0.069, 0.074]   # m, a trouser leg's radius at the thigh, knee and hem: thin legs in loose, straight
                              # cloth, none of the young calf and knee showing (owner: too muscular)
const HEM_DROP := 0.07        # m the shirt's hem hangs lower
const BELLY := Vector3(0.042, 1.1, 0.12)      # bulge forward, its height, its spread
const BUST_F := Vector3(0.115, 1.2, 0.078)  # the woman's: forward, height, spread (each at x = BUST_X): hanging low,
const BUST_X := 0.078                        # a long slope above it, a short fold under it
const HUMP := Vector3(0.036, 1.37, 0.17)     # the upper back's: backward, height, spread (owner: a rounded back, not
                                             # a bag or a ball on it: low and wide)
const NECKLINE := 0.05        # m the collar sags at the front

const LEGS := 0.85            # leg length against the young models' (owner: shorter people, through the legs)

static var _made := {}   # source mesh -> reshaped mesh
static var _short := {}  # source skin -> the one with short legs


## Reshapes every mesh of a freshly made person (before the tint: the new surfaces take the clothes' colours).
static func wear(model: Node3D, female: bool, curly := false, outfit := 0) -> void:
	var cut := HAIR_FULL
	# (by the outfit's seed: the same person always has the same head)
	if female:
		var pick := posmod(hash(outfit), 2 if curly else 3)
		cut = HAIR_FULL if pick == 0 else HAIR_SHORT
		curly = curly or pick == 2   # (a perm)
	else:
		cut = posmod(hash(outfit), 2) + 1 if curly else posmod(hash(outfit), 3)
	var sk := Models._skeleton(model)
	if not sk:
		return
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh or not mi.skin:
			continue
		if mi.name.contains("Head"):
			var key := [mi.mesh, curly, cut]
			if not _made.has(key):
				var head := _bun(mi.mesh as ArrayMesh, mi.skin, sk, female, curly, cut)
				head = _wattle(_nape(head))
				if cut == HAIR_FRINGE:
					head = _fringe(head, mi.skin, sk, _hair_of(mi.mesh as ArrayMesh))
				if female:
					head = _temples(head, mi.skin, sk)
				if not female:
					head = _beard(head, mi.skin, sk, _hair_of(mi.mesh as ArrayMesh))
				_made[key] = _curls(head, mi.skin, sk) if curly else head
			mi.mesh = _made[key]
			continue
		if not _made.has(mi.mesh):
			_made[mi.mesh] = _reshape(mi.mesh as ArrayMesh, mi.skin, sk, female)
		mi.mesh = _made[mi.mesh]
		if not _short.has(mi.skin):
			_short[mi.skin] = _short_legs(mi.skin, sk)
		mi.skin = _short[mi.skin]


## Short legs, the flesh: everything on a thigh or shin bone shrinks along that bone (not in thickness), joint to
## joint, so the knees and ankles meet the bones `shorten` has moved.
static func _short_legs(skin: Skin, sk: Skeleton3D) -> Skin:
	var at := {}   # bone name -> bind index
	for i in skin.get_bind_count():
		at[str(skin.get_bind_name(i)) if skin.get_bind_name(i) != &"" else str(sk.get_bone_name(skin.get_bind_bone(i)))] = i
	var out := skin.duplicate() as Skin
	for h: String in ["L", "R"]:
		for pair: Array in [["UpperLeg.", "LowerLeg."], ["LowerLeg.", "Foot."]]:
			if not at.has(pair[0] + h) or not at.has(pair[1] + h):
				continue
			var i: int = at[pair[0] + h]
			var bind := skin.get_bind_pose(i)
			var axis := (bind * skin.get_bind_pose(at[pair[1] + h]).affine_inverse().origin).normalized()
			var less := axis * (LEGS - 1.0)   # v + axis * (v . axis) * (LEGS - 1)
			var squeeze := Basis(Vector3.RIGHT + less * axis.x, Vector3.UP + less * axis.y, Vector3.BACK + less * axis.z)
			out.set_bind_pose(i, Transform3D(squeeze, Vector3.ZERO) * bind)
	return out


## Short legs, the bones: changes the neutral pose `base` (Models.neutral): the hips come down, the feet stay on the
## floor at their own size. Leaves meta "leg_cut" [m the hips stand lower, m the shins are shorter].
static func shorten(person: Node3D, sk: Skeleton3D, base: Array[Transform3D]) -> void:
	var g := Models._globals(sk, base, {})
	var body := sk.find_bone("Body")
	var drop := 0.0
	var shin := 0.0
	for h: String in ["L", "R"]:
		var ul := sk.find_bone("UpperLeg." + h)
		var ll := sk.find_bone("LowerLeg." + h)
		var ft := sk.find_bone("Foot." + h)
		drop = (g[ul].origin.y - g[ft].origin.y) * (1.0 - LEGS)
		shin = g[ll].origin.distance_to(g[ft].origin) * (1.0 - LEGS)
		var ank := g[ul].origin + Vector3.DOWN * drop + (g[ft].origin - g[ul].origin) * LEGS
		base[ll].origin *= LEGS
		base[ft].origin = g[sk.get_bone_parent(ft)].affine_inverse() * ank
	base[body].origin += g[sk.get_bone_parent(body)].basis.inverse() * Vector3.DOWN * drop
	person.set_meta("leg_cut", [drop, shin])


static func _reshape(mesh: ArrayMesh, skin: Skin, sk: Skeleton3D, female: bool) -> ArrayMesh:
	var kind := {}       # bind index -> "arm.L" / "fore.R" / "hand.L" / "leg.L" / "body"
	var fore := {}       # side -> [elbow, wrist] (mesh space)
	for i in skin.get_bind_count():
		var b := sk.find_bone(skin.get_bind_name(i)) if skin.get_bind_name(i) != "" else skin.get_bind_bone(i)
		var nm := sk.get_bone_name(b) if b >= 0 else ""
		var h := nm.get_slice(".", 1) if nm.contains(".") else ""
		var what := "body"
		if nm.begins_with("UpperArm"):
			what = "arm." + h
		elif nm.begins_with("LowerArm"):
			what = "fore." + h
			fore[h] = [skin.get_bind_pose(i).affine_inverse().origin, Vector3.ZERO]
		elif nm.begins_with("Wrist") or nm.contains("Index") or nm.contains("Middle") or nm.contains("Ring") or nm.contains("Pinky") or nm.contains("Thumb"):
			what = "hand." + h
		elif nm.begins_with("UpperLeg") or nm.begins_with("LowerLeg"):
			what = "leg." + h
		elif nm.begins_with("Foot"):
			what = "foot." + h
		kind[i] = what
	for i in skin.get_bind_count():
		var b := sk.find_bone(skin.get_bind_name(i)) if skin.get_bind_name(i) != "" else skin.get_bind_bone(i)
		for h: String in fore:
			if b == sk.find_bone("Wrist." + h):
				(fore[h] as Array)[1] = skin.get_bind_pose(i).affine_inverse().origin
	# smooth normals over the split (flat shaded) vertices of all surfaces
	var smooth := {}
	for si in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in v.size():
			var key := v[i].snapped(Vector3.ONE * 0.001)
			smooth[key] = (smooth.get(key, Vector3.ZERO) as Vector3) + n[i]
	# the shirt's outline: half width and depth per height slice, without the sleeves
	var out := ArrayMesh.new()
	for si in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(si)
		var fmt := mesh.surface_get_format(si)
		var mat := mesh.surface_get_material(si)
		var is_skin := mat != null and mat.resource_name.begins_with("Skin")
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(v.size(), 1)
		var share := func(i: int, part: String) -> float:
			var w := 0.0
			for k in per:
				if str(kind.get(bones[i * per + k], "")).begins_with(part):
					w += weights[i * per + k]
			return w
		var top := -INF
		var low := INF
		for p in v:
			top = maxf(top, p.y)
			low = minf(low, p.y)
		var legs := low < 0.3 and top < 1.25 and top > 0.8
		var shirt := not is_skin and low > 0.9 and top > 1.4
		if is_skin and top < 1.56 and top > 1.5:   # her bare neck base: goes down with the collar, not at the head
			for i in v.size():
				v[i] += _sag(v[i]) * (1.0 - smoothstep(1.522, 1.538, v[i].y)) + _full_nape(v[i])
			arrays[Mesh.ARRAY_VERTEX] = v
			_flat_normals(arrays)
		if is_skin and not fore.is_empty():   # no arm under the sleeves: it showed through at the seams
			var hid := PackedByteArray()
			hid.resize(v.size())
			for i in v.size():
				var h := "L" if v[i].x > 0.0 else "R"
				if not fore.has(h) or float(share.call(i, "arm")) + float(share.call(i, "fore")) < 0.5:
					continue
				var ax := (fore[h][1] as Vector3) - (fore[h][0] as Vector3)
				var t := (v[i] - (fore[h][0] as Vector3)).dot(ax) / ax.length_squared()
				hid[i] = int(t < SLEEVE_TO - 0.25)
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			var keep := PackedInt32Array()
			for f in range(0, idx.size(), 3):
				if not (hid[idx[f]] and hid[idx[f + 1]] and hid[idx[f + 2]]):
					keep.append_array([idx[f], idx[f + 1], idx[f + 2]])
			arrays[Mesh.ARRAY_INDEX] = keep
		if legs or shirt:
			var width := {}   # slice -> widest |x| of the body part there
			var lines := {"L": _leg_line(v, 1.0, top), "R": _leg_line(v, -1.0, top)} if legs else {}
			if shirt:
				for i in v.size():
					if float(share.call(i, "arm")) + float(share.call(i, "fore")) < 0.1:
						var s := roundi(v[i].y * 25.0)
						width[s] = maxf(float(width.get(s, 0.0)), absf(v[i].x))
			for i in v.size():
				var p := v[i]
				var n := (smooth[p.snapped(Vector3.ONE * 0.001)] as Vector3).normalized()
				if legs:
					v[i] = _leg(p, n, top, lines["L" if p.x > 0.0 else "R"])
				else:
					var arm := clampf(float(share.call(i, "arm")) + float(share.call(i, "fore")), 0.0, 1.0)
					v[i] = _shirt(p, n, arm, _slice(width, p.y), low, female)
			arrays[Mesh.ARRAY_VERTEX] = v
			_flat_normals(arrays)
		var flags := fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(si), arrays, [], {}, flags)
		out.surface_set_material(out.get_surface_count() - 1, mat)
		out.surface_set_name(out.get_surface_count() - 1, mesh.surface_get_name(si))
	_add_sleeves(mesh, out, kind, fore, smooth)
	return out


## The hair pulled back into a round bun (owner): hers was a bob that cut into the stooped neck and back, his a
## tail. Hers is drawn up to the hairline all round; his tail comes off.
const HAIR_Y := 1.71          # m, hair below this is drawn up
const HAIR_KEPT := [0.5, 0.42, 0.12]     # share of its length left at the back, by the ears, at the face
const BUN := [Vector3(0.0, 1.715, -0.108), Vector3(0.0, 1.71, -0.118)]   # middle: his, hers
const BUN_R := [0.038, 0.05]
const BUN_RINGS := 6
const BUN_SIDES := 9
const TAIL_Z := -0.072        # m, his hair behind this and below TAIL_Y is the tail
const TAIL_Y := 1.665
static func _bun(mesh: ArrayMesh, skin: Skin, sk: Skeleton3D, female: bool, curly := false, cut := HAIR_FULL) -> ArrayMesh:
	var out := ArrayMesh.new()
	var hair: Material = null
	for si in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(si)
		var m := mesh.surface_get_material(si)
		if m and m.resource_name == ("Hair_Blond" if female else "Hair"):
			hair = m
			if cut in [HAIR_FRINGE, HAIR_NONE]:
				continue
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			if female:
				for i in v.size():
					var p := v[i]
					var ang := absf(rad_to_deg(atan2(p.x, -(p.z - 0.04))))   # 0 = the back of the head
					var kept := lerpf(float(HAIR_KEPT[0]), float(HAIR_KEPT[1]), smoothstep(30.0, 90.0, ang))
					kept = lerpf(kept, float(HAIR_KEPT[2]), smoothstep(95.0, 130.0, ang))
					if p.y < HAIR_Y:
						var low := smoothstep(HAIR_Y, 1.56, p.y)
						p.y = HAIR_Y - (HAIR_Y - p.y) * kept
						p.x *= 1.0 - 0.1 * low
						p.z = lerpf(p.z, 0.04 + (p.z - 0.04) * 0.9, low)
					if curly:   # (her own hair is as thick as a hat: owner)
						p = _on_skull(p, 0.1)
					else:
						p = _on_skull(p, SHORT if cut == HAIR_SHORT else SLIM, 3.2)
					v[i] = p
				a[Mesh.ARRAY_VERTEX] = v
				if curly:
					var all: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
					var left := PackedInt32Array()
					for f in range(0, all.size(), 3):
						var c := (v[all[f]] + v[all[f + 1]] + v[all[f + 2]]) / 3.0
						if c.y > lerpf(1.668, HAIRLINE, smoothstep(0.05, 0.12, c.z)):
							left.append_array([all[f], all[f + 1], all[f + 2]])
					a[Mesh.ARRAY_INDEX] = left
				_flat_normals(a)
			else:
				var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
				var keep := PackedInt32Array()
				for f in range(0, idx.size(), 3):
					var c := (v[idx[f]] + v[idx[f + 1]] + v[idx[f + 2]]) / 3.0
					if c.z > TAIL_Z or c.y > TAIL_Y:
						keep.append_array([idx[f], idx[f + 1], idx[f + 2]])
				a[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(si), a, [], {}, mesh.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(out.get_surface_count() - 1, m)
		out.surface_set_name(out.get_surface_count() - 1, mesh.surface_get_name(si))
	if not hair:
		return mesh
	if cut != HAIR_FULL:
		return out   # no bun
	# a faceted ball, a bit flat towards the head, with a furrow where the hair winds round
	var mid: Vector3 = BUN[int(female)]
	var rad: float = BUN_R[int(female)]
	if curly:
		mid = CURL_BUN
		rad *= 0.72
	elif female:
		mid = Vector3(0.0, 1.73, -0.098)
		rad *= 0.85
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bone := _head_bind(skin, sk)
	var at := func(ring: int, side: int) -> Vector3:
		var up := PI * ring / BUN_RINGS
		var turn := TAU * (side + 0.5 * (ring % 2)) / BUN_SIDES
		var size := rad * (0.9 if ring == 3 else 1.0)
		return mid + Vector3(sin(up) * cos(turn) * size, sin(up) * sin(turn) * size, -cos(up) * rad * 0.85)
	for ring in BUN_RINGS:
		for side in BUN_SIDES:
			var q: Array = [at.call(ring, side), at.call(ring, side + 1), at.call(ring + 1, side), at.call(ring + 1, side + 1)]
			var tris: Array = [[0, 1, 2], [1, 3, 2]] if ring % 2 == 0 else [[0, 1, 3], [0, 3, 2]]
			for t: Array in tris:
				var p0: Vector3 = q[t[0]]
				var p1: Vector3 = q[t[1]]
				var p2: Vector3 = q[t[2]]
				var n := (p2 - p0).cross(p1 - p0)
				if n.length_squared() < 1e-12:
					continue
				if n.dot((p0 + p1 + p2) / 3.0 - mid) < 0.0:   # (clockwise front faces)
					var w := p1
					p1 = p2
					p2 = w
					n = -n
				for p: Vector3 in [p0, p1, p2]:
					st.set_bones(PackedInt32Array([bone, 0, 0, 0]))
					st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
					st.set_normal(n.normalized())
					st.add_vertex(p)
	out = st.commit(out)
	out.surface_set_material(out.get_surface_count() - 1, hair)
	return out


## The back of the neck filled out: from the hump to the hair without a dip (both meshes meet there: same shift).
const NAPE := 0.03            # m
static func _full_nape(p: Vector3) -> Vector3:
	var at := (p.y - 1.565) / 0.04
	return Vector3(0.0, 0.0, -NAPE * exp(-at * at) * (1.0 - smoothstep(-0.005, 0.05, p.z)) * (1.0 - smoothstep(0.04, 0.07, absf(p.x))))


static func _nape(mesh: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for si in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(si)
		var m := mesh.surface_get_material(si)
		if m and m.resource_name.begins_with("Skin"):
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for i in v.size():
				v[i] += _full_nape(v[i])
			a[Mesh.ARRAY_VERTEX] = v
			_flat_normals(a)
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(si), a, [], {}, mesh.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(si, m)
		out.surface_set_name(si, mesh.surface_get_name(si))
	return out


## Loose skin hanging under the chin down to the collar (owner's drawing): a fold along the middle of the throat with
## a wavy edge. Each point moves as the neck's own skin beside it does.
const FOLD := [Vector2(1.578, 0.138), Vector2(1.562, 0.126), Vector2(1.55, 0.108), Vector2(1.536, 0.12), Vector2(1.522, 0.103), Vector2(1.508, 0.11), Vector2(1.49, 0.09)]   # height, forward
const FOLD_HALF := 0.034      # m to each side where it joins the neck
static func _wattle(mesh: ArrayMesh) -> ArrayMesh:
	var from := -1
	for si in mesh.get_surface_count():
		var m := mesh.surface_get_material(si)
		if m and m.resource_name == "Skin":
			from = si
	if from < 0:
		return mesh
	var a := mesh.surface_get_arrays(from)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / v.size()
	var near := []   # per row: the neck vertex it moves with
	for f: Vector2 in FOLD:
		var best := 0
		for i in v.size():
			if v[i].distance_squared_to(Vector3(0.01, f.x, 0.085)) < v[best].distance_squared_to(Vector3(0.01, f.x, 0.085)):
				best = i
		near.append(best)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if per == 8:
		st.set_skin_weight_count(SurfaceTool.SKIN_8_WEIGHTS)
	for side: float in [-1.0, 1.0]:
		for k in FOLD.size() - 1:
			var pts := []
			for row in [k, k + 1]:
				var f: Vector2 = FOLD[row]
				pts.append([Vector3(0.003 * side, f.x, f.y), row])
				pts.append([Vector3(FOLD_HALF * side, f.x + 0.004, 0.07), row])
			for t: Array in [[0, 1, 2], [1, 3, 2]]:
				var tri := [pts[t[0]], pts[t[1]], pts[t[2]]]
				var n := ((tri[2][0] as Vector3) - (tri[0][0] as Vector3)).cross((tri[1][0] as Vector3) - (tri[0][0] as Vector3)).normalized()
				if n.dot(Vector3(side, 0.0, 0.5)) < 0.0:   # (clockwise front faces)
					tri = [tri[0], tri[2], tri[1]]
					n = -n
				for q: Array in tri:
					var i: int = near[q[1]]
					st.set_bones(bones.slice(i * per, i * per + per))
					st.set_weights(weights.slice(i * per, i * per + per))
					st.set_normal(n)
					st.add_vertex(q[0])
	var out := st.commit(mesh)
	out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(from))
	return out


static func _head_bind(skin: Skin, sk: Skeleton3D) -> int:
	for i in skin.get_bind_count():
		if (sk.find_bone(skin.get_bind_name(i)) if skin.get_bind_name(i) != "" else skin.get_bind_bone(i)) == sk.find_bone("Head"):
			return i
	return 0


## A hair point drawn in to the skull; `keep` = share of what stood off it that stays.
const SLIM := 0.35            # straight, with the bun (owner: the thick one looked like a helmet)
const SHORT := 0.5            # straight and short: a little fuller
## `square` 2 = round, more = fuller corners (her temples).
static func _on_skull(p: Vector3, keep: float, square := 2.0) -> Vector3:
	var d := (p - SKULL) / SKULL_R
	var far := pow(pow(absf(d.x), square) + pow(absf(d.y), square) + pow(absf(d.z), square), 1.0 / square)
	return SKULL + d / maxf(far, 0.001) * (1.0 + keep * (far - 1.0)) * SKULL_R if far > 1.0 else p


## Tight curls for Black Old-Timers (owner): every hair surface (cap, bun, beard) is covered in small soft,
## uneven tufts; finer ones on the face.
const CURLY_SKINS: Array[int] = [5, 6]   # Models.SKINS
const CURL_GAP := 0.0155      # m between tufts
const CURL_SIZE := 0.0125     # m, a tuft's radius
const SKULL := Vector3(0.0, 1.712, 0.052)        # her head's middle and half sizes (the model has none under the hair):
const SKULL_R := Vector3(0.097, 0.107, 0.118)    # the curls lie on it
const HAIRLINE := 1.788       # m, at the forehead
const CURL_BUN := Vector3(0.0, 1.742, -0.085)
const CURL_BEARD := 0.83      # both on the beard
const _ICO := [Vector3(0, 1, 1.618), Vector3(0, -1, 1.618), Vector3(0, 1, -1.618), Vector3(0, -1, -1.618), Vector3(1, 1.618, 0), Vector3(-1, 1.618, 0),
	Vector3(1, -1.618, 0), Vector3(-1, -1.618, 0), Vector3(1.618, 0, 1), Vector3(1.618, 0, -1), Vector3(-1.618, 0, 1), Vector3(-1.618, 0, -1)]
const _ICO_TRIS := [[0, 1, 8], [0, 1, 10], [0, 4, 5], [0, 4, 8], [0, 5, 10], [1, 6, 7], [1, 6, 8], [1, 7, 10], [2, 3, 9], [2, 3, 11],
	[2, 4, 5], [2, 4, 9], [2, 5, 11], [3, 6, 7], [3, 6, 9], [3, 7, 11], [4, 8, 9], [5, 10, 11], [6, 8, 9], [7, 10, 11]]
static func _curls(mesh: ArrayMesh, skin: Skin, sk: Skeleton3D) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var head := _head_bind(skin, sk)
	var unit := PackedVector3Array()
	for q: Vector3 in _ICO:
		unit.append(q.normalized())
	var ball := PackedInt32Array()
	for t: Array in _ICO_TRIS:
		var q0 := unit[t[0]]
		var out_ := (unit[t[2]] - q0).cross(unit[t[1]] - q0).dot(q0) > 0.0   # (clockwise front faces)
		ball.append_array([t[0], t[1], t[2]] if out_ else [t[0], t[2], t[1]])
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var faces := PackedInt32Array()
	var hair: Material = null
	var taken := {}   # grid cell -> tuft middles
	for si in mesh.get_surface_count():
		var m := mesh.surface_get_material(si)
		if not m or not m.resource_name in ["Hair", "Hair_Blond"]:   # (her eyebrows are "Hair_..." too)
			continue
		hair = m
		var a := mesh.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx := PackedInt32Array(range(v.size()))
		if a[Mesh.ARRAY_INDEX] != null and not (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			idx = a[Mesh.ARRAY_INDEX]
		for f in range(0, idx.size(), 3):
			var p0 := v[idx[f]]
			var p1 := v[idx[f + 1]]
			var p2 := v[idx[f + 2]]
			var n := (p2 - p0).cross(p1 - p0)   # (clockwise front faces)
			var area := n.length() * 0.5
			if area < 1e-9:
				continue
			n = n.normalized()
			var mid := (p0 + p1 + p2) / 3.0
			var face := mid.y < 1.652 and mid.z > 0.07   # the beard
			if n.dot(mid - (Vector3(0.0, 1.57, 0.1) if face else Vector3(0.0, 1.72, 0.02))) < 0.0:
				continue   # the inside
			var k := CURL_BEARD if face else 1.0
			var gap := CURL_GAP * k
			for tries in ceili(area / (gap * gap) * 4.0):
				var u := rng.randf()
				var w := rng.randf()
				if u + w > 1.0:
					u = 1.0 - u
					w = 1.0 - w
				var p := p0 + (p1 - p0) * u + (p2 - p0) * w
				var cell := Vector3i((p / CURL_GAP).floor())
				var free := true
				for x in range(-1, 2):
					for y in range(-1, 2):
						for z in range(-1, 2):
							for o: Vector3 in taken.get(cell + Vector3i(x, y, z), []):
								free = free and o.distance_to(p) >= gap
				if not free:
					continue
				if not taken.has(cell):
					taken[cell] = []
				(taken[cell] as Array).append(p)
				var size := CURL_SIZE * k * rng.randf_range(0.85, 1.15)
				var turn := Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
				var at := p
				var base := verts.size()
				for q in unit:
					var d := turn * q
					verts.append(at + d * size * rng.randf_range(0.85, 1.15))
					normals.append(d)
				for b in ball:
					faces.append(base + b)
	if not hair:
		return mesh
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(verts.size() * 4)
	weights.resize(verts.size() * 4)
	for i in verts.size():
		bones[i * 4] = head
		weights[i * 4] = 1.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = faces
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var out := mesh.duplicate() as ArrayMesh
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(out.get_surface_count() - 1, hair)
	return out


## His beard and moustache, in the hair's material, solid from every side (owner: it was a flat sheet): the jaw
## (the model has it as a surface of its own, "Skin_Darker") stood off the face with closed edges, a full beard
## of rings round the chin, and a moustache with an underside.
const BEARD := 0.012          # m thick on the cheeks
## The rings, top to bottom: height, half width, front, back (m, mesh space); then the tip.
const BEARD_RINGS := [[1.619, 0.046, 0.158, 0.08], [1.604, 0.063, 0.174, 0.072], [1.582, 0.069, 0.185, 0.07], [1.556, 0.064, 0.187, 0.078],
	[1.53, 0.052, 0.181, 0.09], [1.508, 0.036, 0.171, 0.108]]
const BEARD_TIP := Vector3(0.0, 1.487, 0.15)
const BEARD_SIDES := 16
static func _beard(mesh: ArrayMesh, skin: Skin, sk: Skeleton3D, hair: Material) -> ArrayMesh:
	var jaw := -1
	for si in mesh.get_surface_count():
		var m := mesh.surface_get_material(si)
		if m and m.resource_name == "Skin_Darker":
			jaw = si
	if jaw < 0 or not hair:
		return mesh
	var head := _head_bind(skin, sk)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shell(st, head, mesh.surface_get_arrays(jaw), BEARD, func(_c: Vector3) -> bool: return true)
	# the beard: rings, every other corner pulled in for locks (deeper towards the tip)
	var rings: Array[PackedVector3Array] = []
	for r in BEARD_RINGS.size():
		var d: Array = BEARD_RINGS[r]
		var ring := PackedVector3Array()
		for k in BEARD_SIDES:
			var t := TAU * k / BEARD_SIDES
			var lock := 1.0 - (0.04 + 0.025 * r) * (k % 2)
			var z := cos(t)
			ring.append(Vector3(sin(t) * float(d[1]) * lock, float(d[0]) - 0.006 * (k % 2) * minf(r, 2.0),
				lerpf(float(d[3]), float(d[2]), 0.5 + 0.5 * z * lock)))
		rings.append(ring)
	for r in rings.size():
		var ring := rings[r]
		var c := Vector3(0.0, float(BEARD_RINGS[r][0]), (float(BEARD_RINGS[r][2]) + float(BEARD_RINGS[r][3])) * 0.5)
		for k in BEARD_SIDES:
			var l := (k + 1) % BEARD_SIDES
			if r == 0:
				_hair_tri(st, head, ring[k], ring[l], c + Vector3.UP * 0.002, c - Vector3.UP * 0.05)
			if r + 1 < rings.size():
				var under := rings[r + 1]
				_hair_tri(st, head, ring[k], ring[l], under[k], c)
				_hair_tri(st, head, ring[l], under[l], under[k], c)
			else:
				_hair_tri(st, head, ring[k], ring[l], BEARD_TIP, c)
	# the moustache: from under the nose down onto the top lip (Mouth.AT less BEARD_DOWN: the lips meet at 1.608) and just
	# past the mouth's corners, a ridge along it, closed below (owner, 2026-12-27: it arched 1 cm above the lips)
	for s: float in [-1.0, 1.0]:
		var pts := [Vector3(0.0, 1.646, 0.157), Vector3(0.026, 1.641, 0.152), Vector3(0.044, 1.597, 0.156), Vector3(0.025, 1.624, 0.179),
			Vector3(0.0, 1.630, 0.184), Vector3(0.0, 1.6135, 0.18), Vector3(0.022, 1.609, 0.174), Vector3(0.0, 1.612, 0.15),
			Vector3(0.022, 1.607, 0.145)]
		for t: Array in [[0, 3, 1], [1, 3, 2], [0, 4, 3], [4, 5, 3], [3, 5, 6], [3, 6, 2], [5, 7, 6], [6, 7, 8], [6, 8, 2]]:
			var q: Array = []
			for k: int in t:
				q.append((pts[k] as Vector3) * Vector3(s, 1.0, 1.0))
			_hair_tri(st, head, q[0], q[1], q[2], Vector3(s * 0.018, 1.63, 0.145))
	var out := st.commit(mesh.duplicate() as ArrayMesh)
	out.surface_set_material(out.get_surface_count() - 1, hair)
	return out


## Her temples: the model has no skin under the hair, and an old lady's thin hair showed the hole (owner, 2026-12-25).
## The face's open edge at the temples and the forehead goes on back round the skull, under the hair.
const TEMPLE_BACK := 0.045    # m a step, two steps
const TEMPLE_IN := 0.93       # of the skull the curls lie on
static func _temples(mesh: ArrayMesh, skin: Skin, sk: Skeleton3D) -> ArrayMesh:
	for si in mesh.get_surface_count():
		var m := mesh.surface_get_material(si)
		if not m or m.resource_name != "Skin":
			continue
		var a := mesh.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var order := PackedInt32Array(range(v.size()))
		if a[Mesh.ARRAY_INDEX] != null and not (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			order = a[Mesh.ARRAY_INDEX]
		var edges := {}   # [corner, corner] -> the exact corners, empty = two triangles share it
		for f in range(0, order.size(), 3):
			for k in 3:
				var e := [v[order[f + k]].snapped(Vector3.ONE * 0.0005), v[order[f + (k + 1) % 3]].snapped(Vector3.ONE * 0.0005)]
				e.sort()
				edges[e] = [] if edges.has(e) else [v[order[f + k]], v[order[f + (k + 1) % 3]]]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var head := _head_bind(skin, sk)
		var back := func(p: Vector3) -> Vector3:
			var d := (p - Vector3(0.0, 0.0, TEMPLE_BACK) - SKULL) / SKULL_R
			return SKULL + d / maxf(d.length(), 0.001) * TEMPLE_IN * SKULL_R
		for e: Array in edges:
			if (edges[e] as Array).is_empty():
				continue
			var p0: Vector3 = edges[e][0]
			var p1: Vector3 = edges[e][1]
			if minf(p0.y, p1.y) < 1.645 or minf(p0.z, p1.z) < 0.03:
				continue
			for k in 2:
				var q0: Vector3 = back.call(p0)
				var q1: Vector3 = back.call(p1)
				_hair_tri(st, head, p0, p1, q0, SKULL)
				_hair_tri(st, head, p1, q1, q0, SKULL)
				p0 = q0
				p1 = q1
		var out := st.commit(mesh.duplicate() as ArrayMesh)
		out.surface_set_material(out.get_surface_count() - 1, m)
		return out
	return mesh


## The part of a skin surface `wanted` (by a triangle's middle) as a layer of hair `thick` m off it, with a wall
## down to the skin along its open edges.
static func _shell(st: SurfaceTool, head: int, a: Array, thick: float, wanted: Callable) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var order := PackedInt32Array()
	if a[Mesh.ARRAY_INDEX] != null:
		order = a[Mesh.ARRAY_INDEX]
	if order.is_empty():
		order = PackedInt32Array(range(v.size()))
	var smooth := {}
	for i in v.size():
		var key := v[i].snapped(Vector3.ONE * 0.001)
		smooth[key] = (smooth.get(key, Vector3.ZERO) as Vector3) + n[i]
	var off := func(p: Vector3) -> Vector3:
		return p + (smooth[p.snapped(Vector3.ONE * 0.001)] as Vector3).normalized() * thick
	var edges := {}   # open edges: [from, to, the middle of their triangle]
	for i in range(0, order.size(), 3):
		var t := [v[order[i]], v[order[i + 1]], v[order[i + 2]]]
		var mid := ((t[0] as Vector3) + (t[1] as Vector3) + (t[2] as Vector3)) / 3.0
		if not bool(wanted.call(mid)):
			continue
		_hair_tri(st, head, off.call(t[0]), off.call(t[1]), off.call(t[2]), mid)
		for k in 3:
			var e := [(t[k] as Vector3).snapped(Vector3.ONE * 0.001), (t[(k + 1) % 3] as Vector3).snapped(Vector3.ONE * 0.001)]
			e.sort()
			edges[e] = [] if edges.has(e) else [t[k], t[(k + 1) % 3], mid]
	for e: Array in edges:
		var w: Array = edges[e]
		if not w.is_empty():
			_hair_tri(st, head, w[0], w[1], off.call(w[0]), w[2])
			_hair_tri(st, head, w[1], off.call(w[1]), off.call(w[0]), w[2])


## Men's hair (owner: grandpas bald or half bald too): all of it, a ring from ear to ear round the back with the
## top bare, or none.
const HAIR_FULL := 0
const HAIR_FRINGE := 1
const HAIR_NONE := 2
const HAIR_SHORT := 3         # hers: short, no bun (else HAIR_FULL = drawn back into a bun)
const FRINGE := 0.013         # m thick
static func _fringe(mesh: ArrayMesh, skin: Skin, sk: Skeleton3D, hair: Material) -> ArrayMesh:
	for si in mesh.get_surface_count():
		var m := mesh.surface_get_material(si)
		if m and m.resource_name == "Skin":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_shell(st, _head_bind(skin, sk), mesh.surface_get_arrays(si), FRINGE, func(c: Vector3) -> bool:
				return c.y > 1.655 and c.y < 1.757 and absf(c.x) < 0.097 and (c.z < 0.052 or (c.y > 1.722 and c.z < 0.088)))
			var out := st.commit(mesh.duplicate() as ArrayMesh)
			out.surface_set_material(out.get_surface_count() - 1, hair)
			return out
	return mesh


static func _hair_of(mesh: ArrayMesh) -> Material:
	for si in mesh.get_surface_count():
		var m := mesh.surface_get_material(si)
		if m and m.resource_name in ["Hair", "Hair_Blond"]:
			return m
	return null


## One flat facet of hair on the head bone, facing away from `inside`.
static func _hair_tri(st: SurfaceTool, head: int, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()   # (clockwise front faces)
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	for p: Vector3 in [a, b, c]:
		st.set_bones(PackedInt32Array([head, 0, 0, 0]))
		st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		st.set_normal(n)
		st.add_vertex(p)


static func _slice(width: Dictionary, y: float) -> float:
	var s := roundi(y * 25.0)
	for d in 4:
		for k: int in [s - d, s + d]:
			if width.has(k):
				return float(width[k])
	return 0.15


## A shirt vertex: the waist filled out to a straight, loose barrel, a belly, the hem lower and wider; hers
## also the bust flattened and set lower.
static func _shirt(p: Vector3, n: Vector3, arm: float, half: float, low: float, female: bool) -> Vector3:
	var body := 1.0 - arm
	var y := p.y
	var sag := _sag(p)
	var to := lerpf(0.19 if female else 0.182, 0.168 if female else 0.178, smoothstep(1.05, 1.42, y))   # half width wanted
	if y < 1.42:
		p.x *= lerpf(1.0, maxf(1.0, to / maxf(half, 0.05)), body * (1.0 - smoothstep(1.36, 1.42, y)))
	if female and p.z > 0.06 and y < 1.46:   # the chest flat first
		var flat := lerpf(0.115, 0.125, smoothstep(1.1, 1.42, y))
		p.z = lerpf(p.z, minf(p.z, flat), body)
		for s: float in [-1.0, 1.0]:
			var d := Vector2(p.x - s * BUST_X, (y - BUST_F.y) * (0.7 if y > BUST_F.y else 1.5)).length() / BUST_F.z
			p.z += BUST_F.x * exp(-d * d) * body
	if p.z > 0.04:
		var d := Vector2(p.x * 0.75, y - BELLY.y).length() / BELLY.z
		p.z += (BELLY.x * (0.35 if female else 1.0)) * exp(-d * d) * body * smoothstep(0.04, 0.1, p.z)
	if p.z < 0.09:   # the hump
		var d := Vector2(p.x * 0.7, (y - HUMP.y) * (1.1 if y > HUMP.y else 0.8)).length() / HUMP.z
		p.z -= HUMP.x * exp(-d * d) * body * smoothstep(0.09, 0.03, p.z)
	p += n * CLOTH * (1.0 - 0.7 * smoothstep(1.46, 1.54, y))
	var hem := 1.0 - smoothstep(low, low + 0.14, y)
	var back := 1.0 - smoothstep(0.0, 0.08, p.z)
	p.z -= (0.035 if female else 0.008) * back * (1.0 - smoothstep(low + 0.08, low + 0.22, y))   # over the seat of the trousers
	p.y -= (HEM_DROP + 0.05 * (1.0 - smoothstep(-0.03, 0.08, p.z))) * hem   # (longer behind: the stoop lifts it there)
	p += Vector3(n.x, 0.0, n.z).normalized() * (0.026 if female else 0.012) * hem
	p.z += (0.02 if female else 0.0) * hem * smoothstep(0.02, 0.08, p.z)
	# soft folds
	p += Vector3(n.x, 0.0, n.z) * 0.005 * sin(y * 47.0 + p.x * 31.0) * body
	return p + sag


## The worn-out collar: how far a spot near the neck opening (shirt, or the skin joined to it) hangs down.
static func _sag(p: Vector3) -> Vector3:
	var near := smoothstep(1.43, 1.51, p.y) * (1.0 - smoothstep(0.09, 0.17, absf(p.x)))
	var front := smoothstep(0.0, 0.09, p.z)
	return Vector3(p.x * 0.18 * near, -NECKLINE * near * (0.15 + 0.85 * front), 0.012 * near * front)


## The straight line down the middle of a trouser leg: [x at y 0, x per y, z at y 0, z per y].
static func _leg_line(v: PackedVector3Array, side: float, top: float) -> Array:
	var rings := {}   # height slice -> bounds (the vertices crowd at the front and the knee: no plain average)
	for p in v:
		if p.x * side > 0.0 and p.y < top - 0.3:
			var k := roundi(p.y * 20.0)
			rings[k] = (rings[k] as AABB).expand(p) if rings.has(k) else AABB(p, Vector3.ZERO)
	var n := 0.0
	var m := Vector3.ZERO
	var yy := 0.0
	var xy := 0.0
	var zy := 0.0
	for k: int in rings:
		var c := (rings[k] as AABB).get_center()
		if (rings[k] as AABB).size.x < 0.05:
			continue
		n += 1.0
		m += c
		yy += c.y * c.y
		xy += c.x * c.y
		zy += c.z * c.y
	if n < 2.0:
		return [0.1 * side, 0.0, 0.0, 0.0]
	m /= n
	var d := maxf(yy / n - m.y * m.y, 0.0001)
	var sx := (xy / n - m.x * m.y) / d
	var sz := (zy / n - m.z * m.y) / d
	return [m.x - sx * m.y, sx, m.z - sz * m.y, sz]


## A trouser vertex: a loose straight tube round the leg's line, a few folds over the shoe; as it was at the hips.
static func _leg(p: Vector3, n: Vector3, top: float, line: Array) -> Vector3:
	var hip := p + Vector3(n.x, 0.0, n.z) * LEG_TOP * (0.35 if p.x * n.x < 0.0 else 1.0)
	var mid := Vector3(float(line[0]) + float(line[1]) * p.y, p.y, float(line[2]) + float(line[3]) * p.y)
	var out := Vector3(p.x - mid.x, 0.0, p.z - mid.z)
	var knee := top * 0.5
	var r := lerpf(float(LEG_R[1]), float(LEG_R[0]), smoothstep(knee, top - 0.25, p.y)) if p.y > knee \
			else lerpf(float(LEG_R[2]), float(LEG_R[1]), smoothstep(0.15, knee, p.y))
	r += 0.004 * sin(p.y * 60.0) * (1.0 - smoothstep(0.2, 0.45, p.y))
	var tube := mid + out.normalized() * lerpf(r, out.length(), 0.12)
	return tube.lerp(hip, smoothstep(top - 0.36, top - 0.18, p.y))


## Long loose sleeves: the arm's own skin triangles from the shoulder to near the wrist, copied, stood off the
## arm and given the shirt's material.
static func _add_sleeves(mesh: ArrayMesh, out: ArrayMesh, kind: Dictionary, fore: Dictionary, smooth: Dictionary) -> void:
	var cloth: Material = null
	for si in mesh.get_surface_count():
		var m := mesh.surface_get_material(si)
		if m and not m.resource_name.begins_with("Skin") and mesh.get_surface_count() > 1:
			cloth = m
	if not cloth or fore.is_empty():
		return
	for si in mesh.get_surface_count():
		var m := mesh.surface_get_material(si)
		if not m or not m.resource_name.begins_with("Skin"):
			continue
		var a := mesh.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		var per := bones.size() / maxi(v.size(), 1)
		var on := PackedByteArray()   # this vertex is under the sleeve
		on.resize(v.size())
		var moved := v.duplicate()
		var start := {"L": INF, "R": INF}   # where the bare arm begins (it's cut off under the short sleeve)
		for i in v.size():
			var h := "L" if v[i].x > 0.0 else "R"
			if fore.has(h):
				var e: Vector3 = fore[h][0]
				var w: Vector3 = fore[h][1]
				start[h] = minf(float(start[h]), (v[i] - e).dot(w - e) / (w - e).length_squared())
		for i in v.size():
			var arm := 0.0
			for k in per:
				var what := str(kind.get(bones[i * per + k], ""))
				if what.begins_with("arm") or what.begins_with("fore"):
					arm += weights[i * per + k]
			var h := "L" if v[i].x > 0.0 else "R"
			if arm < 0.3 or not fore.has(h):
				continue
			var e: Vector3 = fore[h][0]
			var w: Vector3 = fore[h][1]
			var t := (v[i] - e).dot(w - e) / (w - e).length_squared()   # 0 elbow .. 1 wrist (below 0: the upper arm)
			if t > SLEEVE_TO:
				continue
			on[i] = 1
			var n := (smooth[v[i].snapped(Vector3.ONE * 0.001)] as Vector3).normalized()
			if t < float(start[h]) + 0.12:   # its first ring goes on up inside the short sleeve: no bare gap
				moved[i] = v[i] + n * 0.008 - (w - e).normalized() * 0.06
				continue
			moved[i] = v[i] + n * (lerpf(SLEEVE, CUFF, smoothstep(-0.8, SLEEVE_TO, t)) + 0.004 * sin(v[i].x * 60.0))
		var pick := PackedInt32Array()
		for f in range(0, idx.size(), 3):
			if on[idx[f]] and on[idx[f + 1]] and on[idx[f + 2]]:
				pick.append_array([idx[f], idx[f + 1], idx[f + 2]])
		if pick.is_empty():
			continue
		a[Mesh.ARRAY_VERTEX] = moved
		a[Mesh.ARRAY_INDEX] = pick
		_flat_normals(a)
		# At the elbow the sleeve is folded over in the T-pose and only opens once posed: there the normals
		# point into the arm (a dark band). All of a sleeve faces away from the arm.
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in pick:
			var h := "L" if v[i].x > 0.0 else "R"
			var ax := ((fore[h][1] as Vector3) - (fore[h][0] as Vector3)).normalized()
			var r := moved[i] - (fore[h][0] as Vector3)
			r = (r - ax * r.dot(ax)).normalized()
			if nn[i].dot(r) < 0.3:
				nn[i] = (nn[i] - ax * nn[i].dot(ax) * 0.8 + r * (0.5 - nn[i].dot(r))).normalized()
		a[Mesh.ARRAY_NORMAL] = nn
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, mesh.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(out.get_surface_count() - 1, cloth)


## Each triangle's own normal on its vertices (the models are flat shaded, their vertices split).
static func _flat_normals(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var sum := PackedVector3Array()
	sum.resize(v.size())
	for f in range(0, idx.size(), 3):
		var c := (v[idx[f + 2]] - v[idx[f]]).cross(v[idx[f + 1]] - v[idx[f]])   # (clockwise front faces)
		for k in 3:
			sum[idx[f + k]] += c
	for i in v.size():
		if sum[i].length_squared() > 1e-14:
			n[i] = sum[i].normalized()
	a[Mesh.ARRAY_NORMAL] = n


# --- Posture (Models.pose) -----------------------------------------------------------------------------
const STOOP := {"Hips": 0.0, "Abdomen": 0.1, "Torso": 0.2, "Chest": 0.32, "Neck": 0.6, "Head": -1.02}   # rad forward,
                              # each bone on top of its parents': the waist straight, the bend up in the rib cage
                              # (owner: a hump and a stoop, not bent at the waist), the neck forward, the face up again
const HEAD_AT := Vector3(0.0, -0.06, 0.012)   # m the head sits lower and further forward than the neck's turn gives:
                                             # a short neck (owner)
const WALK_LEAN := {"Hips": 0.08, "Abdomen": 0.12, "Torso": 0.1, "Head": -0.22}   # rad more while walking: the weight on the stick
const SLUMP := 0.5            # rad the shoulders come round forward
const ARMS := 0.55             # rad
const DROOP := 0.3            # rad the shoulders hang
const KNEES := 0.055          # m the hips stand lower: bent knees


## The old posture's turns on top of `extra` (see Models.pose); seated it's gentler.
static func posture(extra: Dictionary, sit: float, walk := 0.0) -> Dictionary:
	var out := extra.duplicate()
	var k := 1.0 - 0.45 * sit
	var add := {"Shoulder.L": Basis(Vector3.UP, -SLUMP) * Basis(Vector3.BACK, -DROOP), "Shoulder.R": Basis(Vector3.UP, SLUMP) * Basis(Vector3.BACK, DROOP),
		"UpperArm.L": Basis(Vector3.RIGHT, -ARMS * k - 0.3 * walk) * Basis(Vector3.BACK, DROOP * 0.1),
		"UpperArm.R": Basis(Vector3.RIGHT, -ARMS * k - 0.3 * walk) * Basis(Vector3.BACK, -DROOP * 0.1)}   # (hanging straight down again)
	for b: String in STOOP:
		add[b] = Basis(Vector3.RIGHT, float(STOOP[b]) * (k if not b in ["Neck", "Head"] else 1.0 - (0.1 if b == "Neck" else 0.2) * sit) + float(WALK_LEAN.get(b, 0.0)) * walk)
	for b: String in add:
		out[b] = (out.get(b, Basis()) as Basis) * (add[b] as Basis)
	return out


## Shifts the head (and all on it) down and forward; returns its bone, its own position changes.
static func hang_head(sk: Skeleton3D, globals: Array[Transform3D]) -> int:
	var head := sk.find_bone("Head")
	var on := {head: true}
	for b in sk.get_bone_count():
		if on.has(b) or on.has(sk.get_bone_parent(b)):
			on[b] = true
			globals[b].origin += HEAD_AT
	return head


## Bends the legs (`globals`, skeleton space) so each ankle stands where meta "feet" says ({"L": [Vector3 offset
## from its neutral place, toe-down pitch]}; none = where it stands). Blends out as they sit.
static func legs(person: Node3D, sk: Skeleton3D, globals: Array[Transform3D], sit: float) -> void:
	var rest: Array = person.get_meta("neutral_globals", [])
	if rest.is_empty() or sit >= 1.0 or bool(person.get_meta("own_legs", false)):   # (TipsyBody has the legs)
		return
	var feet: Dictionary = person.get_meta("feet", {})
	for h: String in ["L", "R"]:
		var ul := sk.find_bone("UpperLeg." + h)
		var ll := sk.find_bone("LowerLeg." + h)
		var ft := sk.find_bone("Foot." + h)
		if ul < 0 or ll < 0 or ft < 0:
			continue
		var step: Array = feet.get(h, [Vector3.ZERO, 0.0])
		var r_hip := (rest[ul] as Transform3D).origin
		var r_knee := (rest[ll] as Transform3D).origin
		var r_ank := (rest[ft] as Transform3D).origin
		var hip := globals[ul].origin
		var ank := r_ank + (step[0] as Vector3)
		var a := r_hip.distance_to(r_knee)
		var b := r_knee.distance_to(r_ank)
		var d := ank - hip
		var len := clampf(d.length(), absf(a - b) + 0.01, (a + b) * 0.999)
		var dir := d.normalized()
		var along := (a * a - b * b + len * len) / (2.0 * len)
		var out := sqrt(maxf(a * a - along * along, 0.0))
		var fwd := (Vector3(0.12 if h == "L" else -0.12, 0.0, 1.0))
		fwd = (fwd - dir * fwd.dot(dir)).normalized()
		var knee := hip + dir * along + fwd * out
		var q1 := Quaternion((r_knee - r_hip).normalized(), (knee - hip).normalized())
		var q2 := Quaternion((r_ank - r_knee).normalized(), (hip + dir * len - knee).normalized())
		var thigh := Transform3D(Basis(q1) * (rest[ul] as Transform3D).basis, hip)
		var shin := Transform3D(Basis(q2) * (rest[ll] as Transform3D).basis, knee)
		var foot := Transform3D(Basis(Vector3.RIGHT, float(step[1])) * (rest[ft] as Transform3D).basis, hip + dir * len)
		globals[ul] = thigh.interpolate_with(globals[ul], sit)
		globals[ll] = shin.interpolate_with(globals[ll], sit)
		globals[ft] = foot.interpolate_with(globals[ft], sit)

# --- The stick and the walk ----------------------------------------------------------------------------
const STRIDE := 0.4           # m per cycle: the stick forward, then one foot to it, then the other
const SPEED := 0.5            # m/s
const STICK_T := Vector2(0.0, 0.3)      # when in the cycle each moves (the rest of it: planted)
const FOOT_T := [Vector2(0.3, 0.65), Vector2(0.65, 1.0)]   # the foot across from the stick first
const STICK_AHEAD := 0.5      # m the stick is put down ahead of them
const STICK_REST := 0.22      # ... standing
const STICK_SIDE := 0.25      # m out to the side
const FOOT_LIFT := 0.035
const STICK_LIFT := 0.05
const HANDLE := 0.05          # m from the shaft back to the middle of the crook, where the hand holds it
const GRIP := Vector3(0.0, 0.092, 0.0)   # the handle's middle in the hand: along the fingers (y), m from the wrist
const GRIP_PALM := 0.027       # ... and out of the palm
const CURL := {"Index": [0.1, 1.15, 1.3, 0.9], "Middle": [0.12, 1.25, 1.35, 0.9], "Ring": [0.15, 1.3, 1.35, 0.9], "Pinky": [0.2, 1.3, 1.35, 0.9]}
# (each finger's joints 1..4; joint 1 is the bone inside the palm: bending it folds the hand itself)
const THUMB := [0.0, 0.35, 0.5]


## Child of an Old-Timer who stands waiting for the taxi: leaning on the stick, breathing, nodding now and then.
class Waiting extends Node3D:
	var _stick: Stick
	var _t := randf() * 5.0

	func _process(delta: float) -> void:
		var person := get_parent() as Node3D
		if not _stick:
			var prop := PaxProps.walking_stick()
			add_child(prop)
			_stick = Stick.new(person, "R", prop)
		_t += delta
		_stick.step(delta)
		var nod := 0.12 * maxf(0.0, sin(_t * 5.0)) * smoothstep(0.75, 0.85, sin(_t * 0.9))
		Models.pose(person, 0.0, 0.0, 0.0, "Idle_Neutral", 0.0, Vector2.ZERO, 0.5 + 0.5 * sin(_t * 1.6),
			{"Head": Basis(Vector3.RIGHT, nod)})


## An Old-Timer standing or walking with the stick in hand `hand`. Each frame after the person has been moved:
## step(dt, carried) (`carried` = how far what they stand on moved them: the escalator), then Models.pose.
class Stick extends RefCounted:
	var person: Node3D
	var hand := "R"
	var stick: Node3D
	var hold := 1.0             # 0: the hand lets go (sitting down)
	var tip := Vector3.INF      # world
	var handle := Vector3.ZERO  # world: the crook's middle
	var _feet := {}             # side -> world
	var _from := {}             # what is being moved ("stick", "L", "R") -> from where
	var _since := {}            # ... standing still: s into it
	var _dist := 0.0
	var _last := Vector3.INF
	var own_feet := true        # false: the stick only, somebody else moves the feet (SitMoves)
	var upright := 0.0          # 0..1: straightening up a bit (beside the car door)
	var _lean := 0.0            # 0 standing .. 1 walking (WALK_LEAN)
	var _ik: SkeletonModifier3D
	var _target: Node3D
	var _pole: Node3D
	var _aim: HandAim
	var _wrist := -1

	func _init(p: Node3D, h: String, the_stick: Node3D) -> void:
		person = p
		hand = h
		stick = the_stick
		Models.pose(p, 0.0)   # (records the neutral pose)
		var sk := Models._skeleton(p)
		Models.hold(p, "grip", {})
		var tw := sk.get_node("BoneTweak") as BoneTweak
		var bones := {}
		var base := Models.neutral(p)
		for f: String in CURL:
			for i in 4:
				var b := sk.find_bone("%s%d.%s" % [f, i + 1, h])
				if b >= 0:
					bones[b] = base[b].basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, -float(CURL[f][i]))
		for i in 3:
			var b := sk.find_bone("Thumb%d.%s" % [i + 1, h])
			if b >= 0:
				bones[b] = base[b].basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, -float(THUMB[i]))
		tw.groups["grip"] = {"bones": bones, "w": 1.0}
		_target = Node3D.new()
		_pole = Node3D.new()
		p.add_child(_target)
		p.add_child(_pole)
		_ik = Models.arm_ik(p, h, _target, _pole)
		_wrist = sk.find_bone("Wrist." + h)
		_aim = HandAim.new()
		sk.add_child(_aim)

	## The hand on the crook [fingers, palm], skeleton space: the palm on top and from outside, the fingers
	## down round it, the knuckles along it.
	func dirs() -> Array:
		var out := 1.0 if hand == "L" else -1.0
		return [Vector3(out * 0.62, -0.75, 0.12).normalized(), Vector3(-out * 0.7, -0.7, -0.1).normalized()]

	## Start over from where they stand now.
	func forget() -> void:
		_last = Vector3.INF
		_from.clear()
		_since.clear()

	func step(dt: float, carried := Vector3.ZERO) -> void:
		var sc := person.scale.x
		var at := person.global_position
		var fwd := Vector3.FORWARD.rotated(Vector3.UP, person.global_rotation.y)
		var out := fwd.cross(Vector3.UP) * (1.0 if hand == "R" else -1.0)
		var rest: Array = person.get_meta("neutral_globals")
		var sk := Models._skeleton(person)
		var first := "L" if hand == "R" else "R"
		var home := {"stick": at + (out * STICK_SIDE + fwd * STICK_REST) * sc}
		for h: String in ["L", "R"]:
			var a := (rest[sk.find_bone("Foot." + h)] as Transform3D).origin
			home[h] = at + person.global_basis * Vector3(-a.x, 0.0, -a.z)
		if _last == Vector3.INF:
			_last = at
			tip = home.stick
			_feet = {"L": home.L, "R": home.R}
		var moved := at - _last - carried
		_last = at
		tip += carried
		for h: String in _feet:
			_feet[h] += carried
		for k: String in _from:
			_from[k] += carried
		var flat := Vector2(moved.x, moved.z).length()
		var walking := dt > 0.0 and flat > 0.1 * dt and moved.dot(fwd) > -0.3 * flat and upright <= 0.0   # (a step back: the feet just catch up)
		var lift := {"stick": 0.0, "L": 0.0, "R": 0.0}
		var pitch := {"L": 0.0, "R": 0.0}
		if walking:
			_since.clear()
			_dist += flat / sc
		_lean = move_toward(_lean, float(walking), dt * 1.4)
		person.set_meta("walk_lean", (smoothstep(0.0, 1.0, _lean) - 0.7 * upright) * lerpf(1.0, hold, float(upright <= 0.0)))
		var u := fposmod(_dist / STRIDE, 1.0)
		for k: String in (["stick", first, hand] if own_feet else ["stick"]):
			var span := STICK_T if k == "stick" else (FOOT_T[0] if k == first else FOOT_T[1]) as Vector2
			var now: Vector3 = tip if k == "stick" else _feet[k]
			var to: Vector3 = home[k]
			var s := -1.0
			if walking:
				if u >= span.x and u < span.y:
					if not _from.has(k):
						_from[k] = now
					s = (u - span.x) / (span.y - span.x)
					var ahead := STICK_AHEAD - STICK_REST if k == "stick" else STRIDE * (1.0 - (span.y - span.x)) * 0.5
					to += fwd * (ahead + STRIDE * (span.y - u)) * sc   # (where they'll be as it lands)
				elif _from.has(k):   # landed
					_from.erase(k)
			else:   # standing: anything left behind is brought up, the stick first
				if not _since.has(k) and _since.is_empty() and Vector2(now.x - to.x, now.z - to.z).length() > 0.03 * sc:
					_since[k] = 0.0
					_from[k] = now
				if _since.has(k):
					_since[k] += dt / 0.35
					s = minf(float(_since[k]), 1.0)
					if s >= 1.0:
						_since.erase(k)
			if s >= 0.0 and _from.has(k):
				var e := smoothstep(0.0, 1.0, s)
				now = (_from[k] as Vector3).lerp(to, e)
				lift[k] = sin(PI * s)
				if k != "stick":
					pitch[k] = 0.35 * sin(PI * s) * (1.0 - s)
				if s >= 1.0:
					_from.erase(k)
			now.y = at.y
			if k == "stick":
				tip = now
			else:
				_feet[k] = now
		var inv := person.global_transform.affine_inverse()
		var feet := {}
		for h: String in ["L", "R"]:
			var a := (rest[sk.find_bone("Foot." + h)] as Transform3D).origin
			var q := inv * (_feet[h] as Vector3)
			feet[h] = [Vector3(-q.x - a.x, FOOT_LIFT * float(lift[h]), -q.z - a.z), pitch[h]]
		if own_feet:
			person.set_meta("feet", feet)
		else:
			person.set_meta("walk_lean", 0.0)
		# the weight goes over the foot that stands and onto the stick; the body waits while the stick moves
		var over := 0.022 * (float(lift[first]) - float(lift[hand])) * (1.0 if first == "R" else -1.0)
		var hang := -0.02 * float(lift.stick)
		if own_feet:
			person.set_meta("sway", Vector3(over, -0.012 * (float(lift.L) + float(lift.R)), hang))
		# The stick: its handle goes along with its tip, a bit more than half as far; the arm follows it.
		var rel := (tip - at).dot(fwd) / sc
		var top := at + (out * (STICK_SIDE - 0.01) + fwd * (0.17 + 0.07 * _lean + 0.5 * (rel - STICK_REST))) * sc
		var foot := tip + Vector3.UP * STICK_LIFT * float(lift.stick) * sc
		var span_h := Vector2(top.x - foot.x, top.z - foot.z).length()
		var long := PaxProps.STICK_LONG * sc
		top.y = foot.y + sqrt(maxf(long * long - span_h * span_h, 0.01))
		var up := (top - foot).normalized()
		var bz := fwd - up * fwd.dot(up)   # the crook's end points back, under the heel of the hand
		var bx := up.cross(bz).normalized()
		var held := Transform3D(Basis(bx, up, bx.cross(up)).scaled(Vector3.ONE * sc), foot)
		handle = held * Vector3(0.0, PaxProps.STICK_LONG - 0.012, -HANDLE)
		stick.global_transform = held
		var d := dirs()
		var to_p := func(v: Vector3) -> Vector3: return person.global_basis.orthonormalized() * Vector3(-v.x, v.y, -v.z)
		var f: Vector3 = to_p.call(d[0])
		var palm: Vector3 = to_p.call(d[1])
		_target.global_position = handle - (f * GRIP.y + palm * GRIP_PALM) * sc
		var s_out := 1.0 if hand == "R" else -1.0
		_pole.position = Vector3(s_out * 0.55, 0.75, 0.7)
		_ik.influence = hold
		var n: Basis = (rest[_wrist] as Transform3D).basis
		_aim.aims[_wrist] = [HandAim.hand_basis(person, n, hand, d[0], d[1]), hold]
		Models.hold_weight(person, "grip", hold)
