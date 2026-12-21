class_name Hoodie
## The Shady Client's hoodie (docs/passenger_acting_plan.md): a raised hood made in code, and the men's
## hoodie top (M_Casual_Hoodie) refitted onto the women's casual model, long enough to cover the hips.
##
## Hoodie.wear(person, color): on a person() of M_Casual_Hoodie or F_Casual; colours the top (`color`,
## alpha 0 = keep), swaps the woman's top for the long hoodie, adds the raised hood in the same colour.
## Everything is built in skeleton (model) space at the rest pose and skinned to the person's own
## skeleton, so it follows pose(), hold() and the lean in the cab.

const HOODIE_FILE := "res://assets/models/people/M_Casual_Hoodie.gltf"
const TOP_MAT := "Purple"                 # the hoodie's cloth material on M_Casual_Hoodie
const HEM_Y := 0.92                       # m (rest pose, model space): the long hoodie's hem on F_Casual, over the hips
const HEM_BAND := 0.045                   # the ribbed waistband at the hem: moved down whole, not stretched
const HEM_STRETCH := 0.16                 # the part of the body above the band that stretches to reach HEM_Y
const HEM_ROOM := 0.02                    # cloth kept off the trousers (just a little baggy)
const HEM_SPAN := 8                       # 2 cm slices looked at above and below a hoodie point (its faces are big)
const HEM_HIPS_UP := 0.08                 # m above the hip joint where the cloth starts following the hips (0.16: leaning back seated, the belly went back with the spine while that cloth stayed upright: a bump, owner)
const HEM_BINS := 24                      # directions round the body the hem is fitted in
const HEM_MAX_PUSH := 1.7                 # the most the hem is ever widened (x)
const HEM_LEG := 0.3                      # how much the front of the hem follows the thighs (sitting; 0.55 dragged the front out over the lap: a "pregnant" belly, owner)
## The men's hoodie stood far off her belly (owner: "as if she was pregnant"): between the hem and under
## the bust its front is pulled in towards her own top's shape (BELLY_ROOM off it, never pushed out).
const BELLY_FROM := 0.06                  # m above HEM_Y where the pull starts (the hem itself stays)
const BELLY_TO := 1.2                     # m (rest pose): where it fades out under the bust
const BELLY_ROOM := 0.03                  # cloth kept off her own top
const BELLY_PULL := 0.85                  # share of the extra room taken away
## Less tailored (owner): the hoodie's sides run straight from the hips to the underarm (_widen_waist), so
## the front doesn't read as a bump.
const WAIST_HIPS := Vector2(0.0, 0.08)    # m above HEM_Y: the slices whose width is the hips'
const WAIST_TOP := 1.23                   # m (rest pose): the underarm's height (the sleeve starts there)
const WAIST_KEEP := 0.0                   # m inside the straight line the sides go (0: straight)
const HOOD_SEGS := 24                     # segments round each ring of the hood
const HOOD_THICK := 0.011                 # cloth thickness at the face opening
const CORD_LEN := 0.15
const HOOD_BRIM := 0.03                  # m the hood's front hangs forward off the forehead (shades it)
const HOOD_LIFT := 0.012                 # m extra room over the crown: the hood sits a little above the hair
const HOOD_GAP := 0.026                  # m between the head/hair and the hood's outside
const HOOD_EDGE := 0.02                  # m the face opening's edge sits behind the nose tip (eye level)
const HOOD_EDGE_LOW := 0.035             # same along the jaw
const FRONT_SQ := 0.45                    # < 1 = the front half of the hood's rings is squarer than an ellipse
const CORD_TOP := 0.008                   # m under the neck joint the cords come out (the hoodie model's collar)
const CORD_TOP_LONG := 0.025             # same on the refitted long hoodie (its collar sits lower)
const CORD_STEPS := 6                    # bits each drawstring is made of (it follows the chest)
const CORD_FRONT := 0.215                # z of the cords' ends: in front of the chest

static var _long_top: Dictionary = {}     # cached {mesh, skin} for F_Casual
static var _hoods: Dictionary = {}        # [head mesh, hoodie mesh] -> {hood, head (hair pressed), skin}
static var _tucked: Dictionary = {}       # hoodie mesh -> the same with its lying-down hood flattened


## Dresses `person` (a Models.person) in the hoodie with the hood up.
static func wear(person: Node3D, color := Color(0, 0, 0, 0), hood_up := true) -> void:
	var sk := _skeleton(person)
	if not sk:
		return
	var body := sk.get_node_or_null("Casual_Body") as MeshInstance3D
	if not body:
		return
	var refit := _surface(body, TOP_MAT) < 0
	if refit:   # not the hoodie model: put the long hoodie on
		var top := _long_hoodie(sk)
		var mi := MeshInstance3D.new()
		mi.name = "Casual_Body"
		mi.mesh = top.mesh
		mi.skin = top.skin
		mi.layers = body.layers
		body.name = "Casual_Body_Old"
		sk.remove_child(body)
		body.free()
		sk.add_child(mi)
		mi.skeleton = NodePath("..")
		body = mi
	var s := _surface(body, TOP_MAT)
	var cloth: Material = body.get_surface_override_material(s)
	if not cloth:
		cloth = body.mesh.surface_get_material(s)
	if color.a > 0.0:
		var c := (cloth as BaseMaterial3D).duplicate() as BaseMaterial3D
		c.albedo_color = color
		c.albedo_texture = null
		body.set_surface_override_material(s, c)
		cloth = c
	if hood_up:
		_tuck_hood_down(body, sk)
		_add_hood(sk, cloth as BaseMaterial3D, body.layers, CORD_TOP_LONG if refit else CORD_TOP)


static func _skeleton(person: Node3D) -> Skeleton3D:
	var all := person.find_children("*", "Skeleton3D", true, false)
	return all[0] as Skeleton3D if not all.is_empty() else null


static func _surface(mi: MeshInstance3D, mat_name: String) -> int:
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		if m and m.resource_name == mat_name:
			return s
	return -1


# --- The long hoodie ----------------------------------------------------------------------------

## The men's hoodie top moved into the skeleton `sk`'s rest space (every vertex skinned once with the
## men's bind poses onto this skeleton's rest pose), its hem lowered to HEM_Y and widened over the hips.
static func _long_hoodie(sk: Skeleton3D) -> Dictionary:
	if not _long_top.is_empty():
		return _long_top
	var src: Node3D = Models._scene(HOODIE_FILE).instantiate()
	var body := src.find_child("Casual_Body", true, false) as MeshInstance3D
	var src_sk := body.get_parent() as Skeleton3D
	var skin_in := body.skin
	var rest := {}   # bone name -> global rest on the target skeleton
	for b in sk.get_bone_count():
		rest[sk.get_bone_name(b)] = sk.get_bone_global_rest(b)
	var names: Array[String] = []
	var mats: Array[Transform3D] = []   # per bind: target rest * source inverse bind
	for i in skin_in.get_bind_count():
		var nm := str(skin_in.get_bind_name(i))
		if nm == "":
			nm = src_sk.get_bone_name(skin_in.get_bind_bone(i))
		names.append(nm)
		mats.append((rest.get(nm, Transform3D.IDENTITY) as Transform3D) * skin_in.get_bind_pose(i))
	var leg_l := names.find("UpperLeg.L")
	var leg_r := names.find("UpperLeg.R")
	var hips := names.find("Hips")
	var hip_y: float = (rest.get("UpperLeg.L", Transform3D.IDENTITY) as Transform3D).origin.y
	var env := _hip_envelope(sk)
	var own := _torso_envelope(sk)
	var out := ArrayMesh.new()
	for s in body.mesh.get_surface_count():
		var arr := body.mesh.surface_get_arrays(s)
		var fmt: int = body.mesh.surface_get_format(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / verts.size()
		for v in verts.size():
			var m := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
			for k in per:
				var w := weights[v * per + k]
				if w <= 0.0:
					continue
				var t := mats[bones[v * per + k]]
				m.basis.x += t.basis.x * w
				m.basis.y += t.basis.y * w
				m.basis.z += t.basis.z * w
				m.origin += t.origin * w
			verts[v] = m * verts[v]
			norms[v] = (m.basis * norms[v]).normalized()
		var is_top := body.mesh.surface_get_material(s) and body.mesh.surface_get_material(s).resource_name == TOP_MAT
		if is_top:
			var torso := PackedByteArray()   # 1 = a body vertex (sleeves and hands stay as they are)
			torso.resize(verts.size())
			for v in verts.size():
				var arm := 0.0
				for k in per:
					if _is_arm(names[bones[v * per + k]]):
						arm += weights[v * per + k]
				torso[v] = 1 if arm < 0.15 else 0
			_lower_hem(verts, env, torso)
			_slim_belly(verts, own, torso)
			_widen_waist(verts, torso)
			# Under the arms the body's cloth follows the chest only: a little arm weight on it dragged it in
			# as the arms hang down from the rest pose (owner: a notch at each side under the arms, seated)
			var chest_b := names.find("Chest")
			if chest_b >= 0:
				var arm_b := []
				for i in names.size():
					if _is_arm(names[i]):
						arm_b.append(i)
				for v in verts.size():
					if torso[v] == 1 and verts[v].y < WAIST_TOP + 0.02:
						_move_weight(bones, weights, v, per, arm_b, chest_b)
			# Round the hips the cloth moves with the hips, as the trousers do (else the spine's bend in
			# the idle and sitting poses pushes the trousers out through it).
			for v in verts.size():
				if torso[v] == 1 and hips >= 0 and verts[v].y < hip_y + HEM_HIPS_UP:
					_add_weight(bones, weights, v, per, hips, clampf((hip_y + HEM_HIPS_UP - verts[v].y) / HEM_HIPS_UP, 0.0, 1.0) * 0.9)
			# The front of the hem rides on the thighs when sitting.
			for v in verts.size():
				var p := verts[v]
				if torso[v] == 0 or p.y > hip_y + 0.1 or leg_l < 0 or leg_r < 0:
					continue
				if p.z < 0.06:   # the back of the hem sits on the seat: off the thighs, onto the hips
					_move_weight(bones, weights, v, per, [leg_l, leg_r], hips)
					continue
				if p.y > hip_y:
					continue
				var amount := clampf((hip_y - p.y) / 0.07, 0.0, 1.0) * HEM_LEG * clampf((p.z - 0.06) / 0.06, 0.0, 1.0)
				_add_weight(bones, weights, v, per, leg_l if p.x > 0.0 else leg_r, amount)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TANGENT] = null
		arr[Mesh.ARRAY_BONES] = bones
		arr[Mesh.ARRAY_WEIGHTS] = weights
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(s, body.mesh.surface_get_material(s))
	var skin := Skin.new()
	for nm in names:
		skin.add_named_bind(nm, (rest.get(nm, Transform3D.IDENTITY) as Transform3D).affine_inverse())
	src.free()
	_long_top = {"mesh": out, "skin": skin}
	return _long_top


## Every vertex of a skinned mesh where it's drawn at the rest pose (sum of weight * rest * bind).
static func _drawn_points(mi: MeshInstance3D, sk: Skeleton3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var skn := mi.skin
	var mats: Array = []
	if skn:
		for i in skn.get_bind_count():
			var nm := skn.get_bind_name(i)
			var bi := sk.find_bone(nm) if nm != "" else skn.get_bind_bone(i)
			mats.append(sk.get_bone_global_rest(bi) * skn.get_bind_pose(i) if bi >= 0 else Transform3D.IDENTITY)
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var per := bones.size() / maxi(verts.size(), 1)
		for v in verts.size():
			if mats.is_empty() or per == 0:
				out.append(verts[v])
				continue
			var p := Vector3.ZERO
			for k in per:
				var w := weights[v * per + k]
				if w > 0.0:
					p += (mats[bones[v * per + k]] as Transform3D) * verts[v] * w
			out.append(p)
	return out


static func _hip_envelope(sk: Skeleton3D) -> Dictionary:
	# "cz" = the trousers' middle (front to back), "top" = their highest slice; per (2 cm slice,
	# direction) the furthest the trousers reach from (0, cz) in that direction.
	var out := {}
	var legs := sk.get_node_or_null("Casual_Legs") as MeshInstance3D
	if not legs:
		return out
	var pts: Array = []
	var span := {}
	for p: Vector3 in _drawn_points(legs, sk):   # where the trousers are drawn, not where they're stored
		if p.y < HEM_Y - 0.08 or p.y > 1.3:
			continue
		var k := int(floor(p.y / 0.02))
		var e: Array = span.get(k, [9.0, -9.0])
		span[k] = [minf(e[0], p.z), maxf(e[1], p.z)]
		pts.append(p)
	# One middle for the whole hip (per-slice middles would push neighbouring points different ways).
	var cz := 0.0
	for k in span:
		cz += (float(span[k][0]) + float(span[k][1])) * 0.5
	cz /= maxf(span.size(), 1)
	out["cz"] = cz
	out["top"] = span.keys().max() if not span.is_empty() else -1
	for p: Vector3 in pts:
		var k := int(floor(p.y / 0.02))
		var key := Vector2i(k, _hem_bin(p, cz))
		out[key] = maxf(float(out.get(key, 0.0)), Vector2(p.x, p.z - cz).length())
	return out


## Moves the hoodie's ribbed hem down to HEM_Y (the cloth above it stretches) and widens each slice
## that would cut into the trousers.
static func _lower_hem(verts: PackedVector3Array, env: Dictionary, torso: PackedByteArray) -> void:
	var low := 9.0
	for v in verts.size():
		if torso[v] == 1:
			low = minf(low, verts[v].y)
	var drop := maxf(low - HEM_Y, 0.0)
	if drop <= 0.0:
		return
	var band_top := low + HEM_BAND
	var top := band_top + HEM_STRETCH
	for v in verts.size():
		var p := verts[v]
		if torso[v] == 0:
			continue
		if p.y < band_top:
			p.y -= drop
		elif p.y < top:
			p.y -= drop * (top - p.y) / (top - band_top)
		verts[v] = p
	# Widen only where the cloth would cut into the trousers: per slice and per direction round the
	# body (HEM_BINS), the cloth there (inside and outside of the band together) moves out just enough
	# for its innermost point to clear the hips by HEM_ROOM; elsewhere it stays as it hangs.
	# Each cloth point of the lower body moves straight out from the middle just until it clears the
	# trousers near it (HEM_SPAN slices up and down: the hoodie's rows are ~16 cm apart at the back, the neighbouring directions; the trousers' mesh has few
	# rows) by HEM_ROOM. Points already clear stay where they hang: a little baggy, no flare.
	for v in verts.size():
		var p := verts[v]
		var k := int(floor(p.y / 0.02))
		if torso[v] == 0 or not env.has("cz") or k > int(env.top) + HEM_SPAN:
			continue
		var cz := float(env.cz)
		var r := Vector2(p.x, p.z - cz).length()
		if r < 0.005:
			continue
		var bin := _hem_bin(p, cz)
		var reach := 0.0
		for dk in range(-HEM_SPAN, HEM_SPAN + 1):
			if float(k + dk) * 0.02 < HEM_Y - 0.02:   # below the hem: the thighs don't push it out
				continue
			for db in [-1, 0, 1]:
				reach = maxf(reach, float(env.get(Vector2i(k + dk, posmod(bin + db, HEM_BINS)), 0.0)))
		if reach <= 0.0 or r >= reach + HEM_ROOM:
			continue
		var f := minf((reach + HEM_ROOM) / r, HEM_MAX_PUSH)
		verts[v] = Vector3(p.x * f, p.y, cz + (p.z - cz) * f)


## Her own top (F_Casual "Casual_Body", before the hoodie replaces it): "cz" its middle front to back, per
## (2 cm slice, direction) the furthest it reaches from (0, cz).
static func _torso_envelope(sk: Skeleton3D) -> Dictionary:
	var out := {}
	var top := sk.get_node_or_null("Casual_Body") as MeshInstance3D
	if not top:
		return out
	var pts := _drawn_points(top, sk)
	var zs := 0.0
	var n := 0
	for p in pts:
		if p.y > HEM_Y and p.y < BELLY_TO + 0.04 and absf(p.x) < 0.2:
			zs += p.z
			n += 1
	if n == 0:
		return out
	var cz := zs / n
	out["cz"] = cz
	for p in pts:
		if p.y < HEM_Y or p.y > BELLY_TO + 0.06:
			continue
		var key := Vector2i(int(floor(p.y / 0.02)), _hem_bin(p, cz))
		out[key] = maxf(float(out.get(key, 0.0)), Vector2(p.x, p.z - cz).length())
	return out


## Pulls the front of the hoodie in towards her own top (_torso_envelope) between the hem and the bust.
static func _slim_belly(verts: PackedVector3Array, own: Dictionary, torso: PackedByteArray) -> void:
	if not own.has("cz"):
		return
	var cz := float(own.cz)
	var lo := HEM_Y + BELLY_FROM
	var dbg := {}
	for v in verts.size():
		var p := verts[v]
		if torso[v] == 0 or p.y < lo - 0.06 or p.y > BELLY_TO or p.z <= cz:
			continue
		var r := Vector2(p.x, p.z - cz).length()
		if r < 0.005:
			continue
		var k := int(floor(p.y / 0.02))
		var bin := _hem_bin(p, cz)
		var reach := 0.0
		for dk in [-1, 0, 1]:
			for db in [-1, 0, 1]:
				reach = maxf(reach, float(own.get(Vector2i(k + dk, posmod(bin + db, HEM_BINS)), 0.0)))
		if reach <= 0.0 or r <= reach + BELLY_ROOM:
			continue
		# fades in above the hem, out under the bust; strongest straight ahead
		var w := smoothstep(lo - 0.06, lo, p.y) * (1.0 - smoothstep(BELLY_TO - 0.08, BELLY_TO, p.y))
		w *= clampf((p.z - cz) / maxf(r, 0.001), 0.0, 1.0)
		var f := lerpf(1.0, (reach + BELLY_ROOM) / r, BELLY_PULL * w)
		verts[v] = Vector3(p.x * f, p.y, cz + (p.z - cz) * f)
		if absf(p.x) < 0.05:
			dbg[k] = "%.3f->%.3f (body %.3f)" % [p.z, verts[v].z, cz + reach]
	if OS.get_cmdline_user_args().has("--belly-debug"):
		for k in dbg:
			print("[belly] y ", k * 0.02, ": ", dbg[k])


## Straightens the hoodie's sides (WAIST_*): between the hips and the armpit the points on its sides go
## onto the straight line from the hips' width to where the sleeve's underarm starts (in or out: widening
## only the waist left a bulge, then a notch up to the armpit: owner's "curvy edges"). Front and back stay
## (the mesh is coarse, a slice can hold just a point or two).
static func _widen_waist(verts: PackedVector3Array, torso: PackedByteArray) -> void:
	var hips := 0.0
	var pit := 9.0
	var zs := 0.0
	var n := 0
	for v in verts.size():
		var p := verts[v]
		if torso[v] == 1 and p.y > HEM_Y and p.y < WAIST_TOP:
			zs += p.z
			n += 1
	if n == 0:
		return
	var cz := zs / n
	var y0 := HEM_Y + WAIST_HIPS.y
	for v in verts.size():
		var p := verts[v]
		if torso[v] == 1 and p.y >= HEM_Y + WAIST_HIPS.x and p.y <= y0:
			hips = maxf(hips, absf(p.x))
		if torso[v] == 0 and absf(p.y - WAIST_TOP) < 0.025 and absf(p.z - cz) < 0.06:
			pit = minf(pit, absf(p.x))   # the underarm: the sleeve's innermost point at the side
	if hips <= 0.0 or pit > 1.0:
		return
	for v in verts.size():
		var p := verts[v]
		if torso[v] == 0 or p.y <= y0 or p.y >= WAIST_TOP:
			continue
		var r := Vector2(p.x, p.z - cz).length()
		if r < 0.01:
			continue
		var side := smoothstep(0.55, 0.9, absf(p.x) / r)   # 1 = straight out to the side
		if side <= 0.0:
			continue
		var want := lerpf(hips, pit, (p.y - y0) / (WAIST_TOP - y0)) - WAIST_KEEP
		verts[v] = Vector3(lerpf(absf(p.x), want, side) * signf(p.x), p.y, p.z)
	if OS.get_cmdline_user_args().has("--belly-debug"):
		var prof := {}
		for v in verts.size():
			if torso[v] == 1 and verts[v].x > 0.0:
				var r2 := Vector2(verts[v].x, verts[v].z - cz).length()
				if verts[v].x / maxf(r2, 0.001) > 0.8:
					var k := int(floor(verts[v].y / 0.02))
					prof[k] = maxf(float(prof.get(k, 0.0)), verts[v].x)
		var ks := prof.keys()
		ks.sort()
		for k in ks:
			print("[side] y %.2f x %.3f" % [k * 0.02, prof[k]])
		print("[waist] hips ", hips, " underarm ", pit)


static func _hem_bin(p: Vector3, cz: float) -> int:
	return posmod(int(floor((atan2(p.x, p.z - cz) + PI) / TAU * HEM_BINS)), HEM_BINS)


## Moves vertex `v`'s weight on bones `from` over to bone `to`.
static func _move_weight(bones: PackedInt32Array, weights: PackedFloat32Array, v: int, per: int, from: Array, to: int) -> void:
	var moved := 0.0
	for k in per:
		if bones[v * per + k] in from:
			moved += weights[v * per + k]
			weights[v * per + k] = 0.0
	if moved > 0.0 and to >= 0:
		_add_weight(bones, weights, v, per, to, moved)


static func _is_arm(bone_name: String) -> bool:
	for part in ["Arm", "Wrist", "Shoulder", "Index", "Middle", "Ring", "Pinky", "Thumb"]:
		if bone_name.contains(part):
			return true
	return false


## Adds `amount` of bone `bone` to vertex `v` (taking it from the others), keeping the weights summing to 1.
static func _add_weight(bones: PackedInt32Array, weights: PackedFloat32Array, v: int, per: int, bone: int, amount: float) -> void:
	if amount <= 0.0:
		return
	var slot := -1
	var smallest := 9.0
	for k in per:
		if bones[v * per + k] == bone:
			slot = k
			break
		if weights[v * per + k] < smallest:
			smallest = weights[v * per + k]
			slot = k
	for k in per:
		weights[v * per + k] *= (1.0 - amount)
	if bones[v * per + slot] != bone:
		bones[v * per + slot] = bone
		weights[v * per + slot] = 0.0
	weights[v * per + slot] += amount
	var total := 0.0
	for k in per:
		total += weights[v * per + k]
	for k in per:
		weights[v * per + k] /= total


# --- The raised hood ----------------------------------------------------------------------------

## A hood up over the head, sized from the person's own head and hair: a dome over the crown, a deep
## oval opening round the face, the sides closing in under the chin into the neckline, folds where it
## drapes onto the shoulders, a seam down the back, real cloth thickness at the edge, two drawstrings.
## The hood is built once per model (head and hoodie meshes) and reused: only its colours are per person.
static func _add_hood(sk: Skeleton3D, cloth: BaseMaterial3D, layers: int, cord_top: float) -> void:
	var head := sk.get_node_or_null("Casual_Head") as MeshInstance3D
	var body := sk.get_node_or_null("Casual_Body") as MeshInstance3D
	if not head or not body:
		return
	var key := [head.mesh, body.mesh]
	if _hoods.has(key):
		var c: Dictionary = _hoods[key]
		var overrides: Array = []
		for s in head.mesh.get_surface_count():
			overrides.append(head.get_surface_override_material(s))
		head.mesh = c.head
		for s in overrides.size():
			head.set_surface_override_material(s, overrides[s])
		var mi := MeshInstance3D.new()
		mi.name = "Hood"
		mi.mesh = c.hood
		mi.skin = c.skin
		mi.layers = layers
		sk.add_child(mi)
		mi.skeleton = NodePath("..")
		_colour_hood(mi, cloth)
		return
	_build_hood(sk, cloth, layers, cord_top)
	var hood := sk.get_node("Hood") as MeshInstance3D
	_hoods[key] = {"hood": hood.mesh, "head": head.mesh, "skin": hood.skin}
	_colour_hood(hood, cloth)


## Surfaces of a hood mesh: 0 outside, 1 lining, 2 the edge round the face, 3 cords, 4 cord tips.
static func _colour_hood(mi: MeshInstance3D, cloth: BaseMaterial3D) -> void:
	var inside := cloth.duplicate() as BaseMaterial3D
	inside.albedo_color = cloth.albedo_color.darkened(0.35)
	mi.set_surface_override_material(0, cloth)
	mi.set_surface_override_material(1, inside)
	mi.set_surface_override_material(2, cloth)


static func _build_hood(sk: Skeleton3D, cloth: BaseMaterial3D, layers: int, cord_top: float) -> void:
	var head := sk.get_node_or_null("Casual_Head") as MeshInstance3D
	var hb := AABB()
	var first := true
	var pts := PackedVector3Array()
	var hx := _head_xf(sk, head)   # the head's mesh is not stored where it's drawn
	for s in head.mesh.get_surface_count():
		# The hood fits the skull: the hair gets pressed flat under it (_press_hair); eyes and brows
		# (small surfaces) don't count either.
		var sv: PackedVector3Array = head.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		if _is_hair(head.mesh.surface_get_material(s)) or sv.size() < 150:
			continue
		for v: Vector3 in sv:
			var p := hx * v
			hb = AABB(p, Vector3.ZERO) if first else hb.expand(p)
			first = false
			pts.append(p)
	var bone := {}
	for nm in ["Head", "Neck", "Chest"]:
		bone[nm] = sk.get_bone_global_rest(sk.find_bone(nm)).origin
	var rings := _hood_rings(hb, bone, pts)
	_press_hair(head, rings, hx)
	var inside := cloth.duplicate() as BaseMaterial3D
	inside.albedo_color = cloth.albedo_color.darkened(0.35)
	var cord_mat := StandardMaterial3D.new()
	cord_mat.albedo_color = Color(0.85, 0.85, 0.82)
	var tip_mat := StandardMaterial3D.new()
	tip_mat.albedo_color = Color(0.7, 0.7, 0.72)
	tip_mat.metallic = 0.8
	tip_mat.roughness = 0.3
	var st_out := _tool(cloth)
	var st_in := _tool(inside)
	var st_edge := _tool(cloth)
	var n := HOOD_SEGS
	var outer: Array = []   # per ring: points round it
	var inner: Array = []
	for r: Dictionary in rings:
		var o: Array = []
		var i_ring: Array = []
		for j in n + 1:
			var th := lerpf(-float(r.th), float(r.th), float(j) / n)
			o.append(_ring_point(r, th, 0.0, j == n / 2))
			i_ring.append(_ring_point(r, th, HOOD_THICK, false))
		outer.append(o)
		inner.append(i_ring)
	for k in rings.size() - 1:
		var wa: Dictionary = rings[k].w
		var wb: Dictionary = rings[k + 1].w
		var ref := Vector3(0.0, (float(rings[k].y) + float(rings[k + 1].y)) * 0.5, (float(rings[k].zc) + float(rings[k + 1].zc)) * 0.5)
		for j in n:
			_quad(st_out, outer[k][j], outer[k][j + 1], outer[k + 1][j + 1], outer[k + 1][j], wa, wa, wb, wb, ref)
			_quad(st_in, inner[k][j + 1], inner[k][j], inner[k + 1][j], inner[k + 1][j + 1], wa, wa, wb, wb, ref, true)
		# The cloth edge round the face: outer to inner, both sides (facing the face opening).
		var front := ref + Vector3(0, 0, -0.3)
		_quad(st_edge, outer[k][0], outer[k + 1][0], inner[k + 1][0], inner[k][0], wa, wb, wb, wa, front)
		_quad(st_edge, outer[k + 1][n], outer[k][n], inner[k][n], inner[k + 1][n], wb, wa, wa, wb, front)
	# The crown: a fan from the first ring to its middle.
	var top: Dictionary = rings[0]
	var cap := Vector3(float(top.xc), float(top.y) + 0.004, float(top.zc))
	for j in n:
		_tri(st_out, cap, outer[0][j + 1], outer[0][j], top.w, top.w, top.w, cap - Vector3(0, 0.1, 0))
	# Soft cloth: smooth normals on both shells (the edge stays crisp).
	st_out.generate_normals()
	st_in.generate_normals()
	var mesh := st_out.commit()
	st_in.commit(mesh)
	st_edge.commit(mesh)
	# Drawstrings: out from under the hood's edge at the collar, lying on the hoodie down the chest
	# (each bit of cord sits on the cloth's own front surface at that point).
	var cords := _tool(cord_mat)
	var tips := _tool(tip_mat)
	var wc := {"Chest": 1.0}
	var neck_y := float(bone.Neck.y)
	var body := sk.get_node_or_null("Casual_Body") as MeshInstance3D
	var front: PackedVector3Array = _drawn_tris(body, sk) if body else PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		var path: Array = []
		var z := -9.0
		for i in CORD_STEPS + 1:
			var u := float(i) / CORD_STEPS
			var x := side * lerpf(0.03, 0.038, u)
			var y := neck_y - cord_top - CORD_LEN * u   # from the collar down
			# Lies on the cloth while it comes forward; past a curve (a bust) it hangs straight down.
			z = maxf(z, _front_z(front, x, y, CORD_FRONT) + 0.0045)
			path.append(Vector3(x, y, z))
		for i in CORD_STEPS:
			_rod(cords, path[i], path[i + 1], 0.0045, wc, wc)
		var end: Vector3 = path[CORD_STEPS]
		var dir: Vector3 = (end - (path[CORD_STEPS - 1] as Vector3)).normalized()
		_rod(tips, end, end + dir * 0.022, 0.006, wc, wc)
	cords.commit(mesh)
	tips.commit(mesh)
	var mi := MeshInstance3D.new()
	mi.name = "Hood"
	mi.mesh = mesh
	mi.layers = layers
	var skin := Skin.new()
	for nm in ["Head", "Neck", "Chest"]:
		skin.add_named_bind(nm, sk.get_bone_global_rest(sk.find_bone(nm)).affine_inverse())
	mi.skin = skin
	sk.add_child(mi)
	mi.skeleton = NodePath("..")


## The hoodie model comes with its hood lying down behind the neck (one piece with the rest). With the
## hood up that would be two hoods, so its folds are pressed flat onto the upper back and the collar,
## where the raised hood covers them.
static func _tuck_hood_down(body: MeshInstance3D, sk: Skeleton3D) -> void:
	var src := body.mesh
	if not _tucked.has(src):
		var neck := sk.get_bone_global_rest(sk.find_bone("Neck")).origin
		var chest := sk.get_bone_global_rest(sk.find_bone("Chest")).origin
		var y0 := chest.y + 0.045             # where the folds start on the back
		var y_top := neck.y + 0.03            # nothing behind the neck above the collar
		var out := ArrayMesh.new()
		for si in src.get_surface_count():
			var arr := src.surface_get_arrays(si)
			var fmt: int = src.surface_get_format(si)
			var mat := src.surface_get_material(si)
			if mat and mat.resource_name == TOP_MAT:
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for v in verts.size():
					var q := verts[v]
					if q.y < y0 or absf(q.x - neck.x) > 0.16 or q.z > neck.z - 0.04:
						continue
					var u := clampf((q.y - y0) / (y_top - y0), 0.0, 1.0)
					var back := lerpf(chest.z - 0.12, neck.z - 0.07, u)   # the back, then the back of the collar
					q.z = maxf(q.z, back)
					q.y = minf(q.y, y_top)
					verts[v] = q
				arr[Mesh.ARRAY_VERTEX] = verts
				arr[Mesh.ARRAY_TANGENT] = null
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			out.surface_set_material(si, mat)
		_tucked[src] = out
	var overrides: Array = []
	for si in src.get_surface_count():
		overrides.append(body.get_surface_override_material(si))
	body.mesh = _tucked[src]
	for si in overrides.size():
		body.set_surface_override_material(si, overrides[si])


## Where the head mesh's points are drawn at the rest pose: its Head bind pose isn't the inverse of
## the Head rest (Quaternius heads sit ~6 cm off and tilted), so rest * bind maps them.
static func _is_hair(mat: Material) -> bool:
	return mat != null and mat.resource_name.begins_with("Hair")


static func _head_xf(sk: Skeleton3D, head: MeshInstance3D) -> Transform3D:
	var skn := head.skin
	if not skn:
		return Transform3D.IDENTITY
	for i in skn.get_bind_count():
		var nm := skn.get_bind_name(i)
		if nm == "" and skn.get_bind_bone(i) >= 0:
			nm = sk.get_bone_name(skn.get_bind_bone(i))
		if nm == "Head":
			return sk.get_bone_global_rest(sk.find_bone("Head")) * skn.get_bind_pose(i)
	return Transform3D.IDENTITY


## Pulls the hair in under the hood: every hair vertex the hood covers that sticks out past the inside
## of the cloth goes in towards the middle of its ring (the hair in the face opening stays as it is).
static func _press_hair(head: MeshInstance3D, rings: Array, hx: Transform3D) -> void:
	var back := hx.affine_inverse()
	var overrides: Array = []
	for s in head.mesh.get_surface_count():
		overrides.append(head.get_surface_override_material(s))
	var out := ArrayMesh.new()
	var room := HOOD_THICK + 0.003
	for s in head.mesh.get_surface_count():
		var arr := head.mesh.surface_get_arrays(s)
		var fmt: int = head.mesh.surface_get_format(s)
		var mat := head.mesh.surface_get_material(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if _is_hair(mat):
			for v in verts.size():
				verts[v] = back * _inside_hood(hx * verts[v], rings, room)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(s, mat)
	head.mesh = out
	for s in overrides.size():
		head.set_surface_override_material(s, overrides[s])


static func _inside_hood(p: Vector3, rings: Array, room: float) -> Vector3:
	var top: Dictionary = rings[0]
	if p.y > float(top.y) - room:
		p.y = float(top.y) - room
	for k in rings.size() - 1:
		var a: Dictionary = rings[k]
		var b: Dictionary = rings[k + 1]
		if p.y > float(a.y) or p.y < float(b.y):
			continue
		var t := (float(a.y) - p.y) / maxf(float(a.y) - float(b.y), 0.0001)
		var rx := maxf(lerpf(float(a.rx), float(b.rx), t) - room, 0.004)
		var rz := maxf(lerpf(float(a.rz), float(b.rz), t) - room, 0.004)
		var zc := lerpf(float(a.zc), float(b.zc), t)
		var xc := lerpf(float(a.xc), float(b.xc), t)
		var ez := lerpf(float(a.ez), float(b.ez), t)
		if p.z > ez - 0.004:   # in the face opening: locks lie along the face inside the hood's edge
			p.z = minf(p.z, ez + 0.006)
			# A lock wider than the hood at its depth goes back in under the hood's edge, not onto the face.
			var ax2 := minf(absf(p.x - xc) / rx, 0.999)
			var e2 := 2.0 / FRONT_SQ
			var nz_max := pow(maxf(1.0 - pow(ax2, e2), 0.0), 1.0 / e2)
			p.z = minf(p.z, zc + nz_max * rz)
			p.x = xc + clampf(p.x - xc, -rx, rx)
			return p
		var m := _ring_norm((p.x - xc) / rx, (p.z - zc) / rz)
		if m > 1.0:
			p.x = xc + (p.x - xc) / m
			p.z = zc + (p.z - zc) / m
		return p
	return p


## How far out a point is on a ring of size 1 (1 = on it): round at the back, squarer at the front
## (FRONT_SQ), so the sides of the hood run forward along the face instead of curling in behind it.
## The skull between heights y0 and y1: {x (half its width), xc (its middle), zmin, zmax}, empty if none.
static func _slice(pts: PackedVector3Array, y0: float, y1: float) -> Dictionary:
	var x0 := 9.0
	var x1 := -9.0
	var zmin := 9.0
	var zmax := -9.0
	var n := 0
	for p in pts:
		if p.y < y0 or p.y > y1:
			continue
		x0 = minf(x0, p.x)
		x1 = maxf(x1, p.x)
		zmin = minf(zmin, p.z)
		zmax = maxf(zmax, p.z)
		n += 1
	if n < 3:
		return {}
	return {"x": (x1 - x0) * 0.5, "xc": (x0 + x1) * 0.5, "zmin": zmin, "zmax": zmax}


static func _ring_norm(nx: float, nz: float) -> float:
	if nz <= 0.0:
		return sqrt(nx * nx + nz * nz)
	var e := 2.0 / FRONT_SQ
	return pow(pow(absf(nx), e) + pow(nz, e), 1.0 / e)


## The angle from the back at which a ring (centre zc, depth rz) reaches z = `edge`.
static func _edge_angle(zc: float, rz: float, edge: float) -> float:
	var q := (edge - zc) / rz
	if q <= 0.0:
		return acos(clampf(-q, -1.0, 1.0))
	return PI - acos(pow(clampf(q, 0.0, 1.0), 1.0 / FRONT_SQ))


## The hood's rings from the crown down to the shoulders: {y, rx, rz, zc, th (half the arc, from the
## back), fold, w (bone weights)}. hb = the head + hair box; bone = rest positions of Head/Neck/Chest.
static func _hood_rings(hb: AABB, bone: Dictionary, pts: PackedVector3Array) -> Array:
	var h1 := hb.end.y                        # top of the skull
	var zf := hb.end.z                        # tip of the nose
	var h0 := h1                              # the chin: lowest point of the face (the neck is behind it)
	for p in pts:
		if p.z > zf - 0.07:
			h0 = minf(h0, p.y)
	var hh := h1 - h0
	var ye := h0 + 0.45 * hh                  # where the dome part ends (about the cheekbones)
	var ay := h1 + HOOD_GAP + HOOD_LIFT - ye
	var out: Array = []
	# The dome follows the skull: each ring is its outline at that height (half width, middle, back,
	# front) plus the gap for the cloth and the pressed hair, smoothed ring to ring and never inside
	# a round dome fitted to the skull (no dents or spikes where the slices are thin).
	var env: Array = []
	for i in 13:
		var t := cos(float(i) / 12.0 * PI * 0.5)   # 1 at the top
		var y := ye + ay * t
		env.append({"y": y, "t": t, "e": _slice(pts, y - 0.02, y + 0.02)})
	var widest := {}
	for v: Dictionary in env:
		var e: Dictionary = v.e
		if not e.is_empty() and (widest.is_empty() or float(e.x) > float(widest.x)):
			widest = e
	var rxm := float(widest.x) + HOOD_GAP
	var xcm := float(widest.xc)
	var bzm := float(widest.zmin) - HOOD_GAP
	var fzm := minf(float(widest.zmax), zf - HOOD_EDGE) + HOOD_GAP
	var zcm := (bzm + fzm) * 0.5
	var dims: Array = []   # per ring [rx, xc, back z, front z]
	for i in env.size():
		var t := float(env[i].t)
		var k := sqrt(maxf(1.0 - t * t, 0.0))      # the round dome's size at this height (0 at the top)
		var rx := rxm * k
		var xc := xcm
		var bz := zcm - (zcm - bzm) * k
		var fz := zcm + (fzm - zcm) * k
		var e: Dictionary = env[i].e
		if not e.is_empty():   # the skull's own outline takes over smoothly below the crown
			var w := smoothstep(0.35, 0.75, k)
			rx = lerpf(rx, maxf(rx, float(e.x) + HOOD_GAP), w)
			xc = lerpf(xc, float(e.xc), w)
			bz = lerpf(bz, minf(bz, float(e.zmin) - HOOD_GAP), w)
			fz = lerpf(fz, maxf(fz, float(e.zmax) + HOOD_GAP), w)
		dims.append([rx, xc, bz, fz])
	for pass_i in 3:   # soft cloth: no steps from one ring to the next
		var sm: Array = dims.duplicate(true)
		for i in range(1, dims.size() - 1):
			for c in 4:
				sm[i][c] = (float(dims[i - 1][c]) + 2.0 * float(dims[i][c]) + float(dims[i + 1][c])) * 0.25
		dims = sm
	for i in env.size():
		var rx := float(dims[i][0])
		var xc := float(dims[i][1])
		var bz := float(dims[i][2])
		var fz := float(dims[i][3])
		var y := float(env[i].y)
		var f := (y - h0) / hh
		if f >= 0.64:   # over the forehead: the cloth stands off it and hangs forward a little, like a brim
			fz = minf(fz, zf - HOOD_EDGE + 0.004)
		var brim := HOOD_BRIM * exp(-pow((f - 0.72) / 0.17, 2.0))
		fz += brim
		y += brim * 0.35
		fz = maxf(fz, bz + 0.01)
		var rz := (fz - bz) * 0.5
		var zc := bz + rz
		# The face opening: closed over the forehead, then the edge runs down just behind the tip of
		# the nose, so from the side only the nose shows.
		# The top of the opening is a round arch over the brow, no corner where it meets the forehead.
		var th := PI
		var ez := fz + 1.0
		var open := smoothstep(0.8, 0.64, f)
		if open > 0.0:
			var edge := zf - lerpf(HOOD_EDGE_LOW, HOOD_EDGE, clampf((f - 0.3) / 0.44, 0.0, 1.0))
			th = lerpf(PI, _edge_angle(zc, rz, edge), open)
			ez = _ring_point({"y": y, "rx": rx, "xc": xc, "rz": rz, "zc": zc, "fold": 0.0}, th, 0.0, false).z
		out.append({"y": y, "rx": maxf(rx, 0.006), "xc": xc, "rz": maxf(rz, 0.006), "zc": zc, "th": th, "ez": ez, "fold": 0.0})
	# The forehead slopes back: going up, a ring's front never comes further forward than the one below.
	for i in range(out.size() - 2, -1, -1):
		var r: Dictionary = out[i]
		var below: Dictionary = out[i + 1]
		var fz2 := minf(float(r.zc) + float(r.rz), float(below.zc) + float(below.rz))
		var bz2 := float(r.zc) - float(r.rz)
		r.rz = (fz2 - bz2) * 0.5
		r.zc = bz2 + float(r.rz)
		if float(r.th) < PI:
			r.th = _edge_angle(float(r.zc), float(r.rz), float(r.ez))
	var last: Dictionary = out[out.size() - 1]
	var ax := float(last.rx)
	var xc := float(last.xc)
	var back := float(last.zc) - float(last.rz)
	# Down past the jaw: the sides fall straight, the back slopes down to the upper back, the front edges
	# close in under the chin and tuck into the neckline; loose folds where it gathers on the shoulders.
	var head: Vector3 = bone.Head
	var neck: Vector3 = bone.Neck
	var chest: Vector3 = bone.Chest
	var nape := neck.z - 0.075               # the back of the neck, under the skull
	var lower := [   # [y, half width, back z, edge z (0 = keep the dome's), arc deg, folds]
		[h0 + 0.28 * hh, ax * 0.97, back + 0.01, zf - HOOD_EDGE_LOW, 0.0, 0.1],
		[h0 + 0.13 * hh, ax * 0.92, lerpf(back, nape, 0.35), zf - HOOD_EDGE_LOW - 0.006, 0.0, 0.2],
		[h0 + 0.01 * hh, ax * 0.86, lerpf(back, nape, 0.75), zf - 0.06, 156.0, 0.35],
		[h0 - 0.03, ax * 0.86, nape, zf - 0.065, 170.0, 0.5],
		[neck.y - 0.03, ax * 1.02, lerpf(nape, chest.z - 0.11, 0.45), zf - 0.07, 166.0, 0.6],
		[neck.y - 0.075, ax * 1.22, chest.z - 0.115, zf - 0.07, 156.0, 0.8],
		[neck.y - 0.11, ax * 1.3, chest.z - 0.128, zf - 0.072, 150.0, 0.9],
		[neck.y - 0.15, ax * 1.24, chest.z - 0.112, zf - 0.08, 146.0, 0.6],   # tucks under the hoodie's surface: no hard rim
	]
	for l: Array in lower:
		var th := deg_to_rad(float(l[4]))
		if float(l[4]) == 0.0:   # the edge along the jaw: same squarer front as the dome
			th = deg_to_rad(150.0)
		var bz := float(l[2])
		var rz: float
		var zc: float
		# Fit the ring through the back and the edge (squarer front: see _ring_norm).
		var c := cos(th)
		var reach := -c if c >= 0.0 else pow(-c, FRONT_SQ)
		rz = (float(l[3]) - bz) / (1.0 + reach)
		zc = bz + rz
		out.append({"y": float(l[0]), "rx": float(l[1]), "xc": xc, "rz": rz, "zc": zc, "th": th, "ez": float(l[3]), "fold": float(l[5])})
	for r: Dictionary in out:   # weights: the head above its joint, then the neck, the chest at the bottom
		var y := float(r.y)
		var w := {}
		if y >= head.y:
			w = {"Head": 1.0}
		elif y >= neck.y:
			var t := (y - neck.y) / (head.y - neck.y)
			w = {"Head": t, "Neck": 1.0 - t}
		else:
			var t2 := clampf((neck.y - y) / 0.08, 0.0, 1.0)
			w = {"Neck": 1.0 - t2, "Chest": t2}
		r.w = w
	return out


## A point on a hood ring at angle `th` from the back (positive = the person's left, +X), pulled in
## by `inset` (the inside of the cloth). Folds ripple the lower rings; `seam` lifts the back seam.
static func _ring_point(r: Dictionary, th: float, inset: float, seam: bool) -> Vector3:
	var fold := 1.0 + 0.03 * float(r.fold) * sin(th * 5.0 + 0.6) * clampf(absf(th) / 1.2, 0.0, 1.0)
	var rx := (float(r.rx) - inset) * fold
	var rz := (float(r.rz) - inset) * fold
	var sx := sin(th)
	var cz := -cos(th)   # > 0 = the front half
	if cz > 0.0:   # squarer front (_ring_norm)
		sx = signf(sx) * pow(absf(sx), FRONT_SQ)
		cz = pow(cz, FRONT_SQ)
	var p := Vector3(float(r.xc) + rx * sx, float(r.y), float(r.zc) + rz * cz)
	if seam and float(r.fold) < 0.5:
		p.z -= 0.005
	return p


static func _tool(mat: Material) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	return st


const _BIND := {"Head": 0, "Neck": 1, "Chest": 2}


static func _vert(st: SurfaceTool, p: Vector3, n: Vector3, w: Dictionary) -> void:
	var bones := PackedInt32Array([0, 0, 0, 0])
	var ws := PackedFloat32Array([0, 0, 0, 0])
	var k := 0
	for nm: String in w:
		bones[k] = int(_BIND[nm])
		ws[k] = float(w[nm])
		k += 1
	st.set_normal(n)
	st.set_bones(bones)
	st.set_weights(ws)
	st.add_vertex(p)


## One flat-shaded triangle facing away from `ref` (or towards it, `inward`), whatever the order given.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, wa: Dictionary, wb: Dictionary, wc: Dictionary,
		ref := Vector3.ZERO, inward := false) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-14:
		return
	n = n.normalized()
	var out := (a + b + c) / 3.0 - ref
	if (n.dot(out) < 0.0) != inward:   # wrong way round: swap (Godot's front faces are clockwise)
		_vert(st, a, -n, wa)
		_vert(st, c, -n, wc)
		_vert(st, b, -n, wb)
		return
	_vert(st, a, n, wa)
	_vert(st, b, n, wb)
	_vert(st, c, n, wc)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		wa: Dictionary, wb: Dictionary, wc: Dictionary, wd: Dictionary, ref := Vector3.ZERO, inward := false) -> void:
	_tri(st, a, b, c, wa, wb, wc, ref, inward)
	_tri(st, a, c, d, wa, wc, wd, ref, inward)


## A thin four-sided rod from `a` to `b` (a drawstring, its metal tip).
## How far forward the hoodie's front is at (x, y): where a ray from the front hits its triangles
## first (tris = corner triplets), `fallback` if it misses.
static func _front_z(tris: PackedVector3Array, x: float, y: float, fallback: float) -> float:
	var best := -9.0
	var q := Vector2(x, y)
	for t in tris.size() / 3:
		var a := tris[t * 3]
		var b := tris[t * 3 + 1]
		var c := tris[t * 3 + 2]
		var v0 := Vector2(b.x - a.x, b.y - a.y)
		var v1 := Vector2(c.x - a.x, c.y - a.y)
		var v2 := q - Vector2(a.x, a.y)
		var den := v0.x * v1.y - v1.x * v0.y
		if absf(den) < 1e-9:
			continue
		var u := (v2.x * v1.y - v1.x * v2.y) / den
		var w := (v0.x * v2.y - v2.x * v0.y) / den
		if u < 0.0 or w < 0.0 or u + w > 1.0:
			continue
		best = maxf(best, a.z + u * (b.z - a.z) + w * (c.z - a.z))
	return best if best > -1.0 else fallback


## The triangles of a skinned mesh where they're drawn at the rest pose (corner triplets).
static func _drawn_tris(mi: MeshInstance3D, sk: Skeleton3D) -> PackedVector3Array:
	var pts := _drawn_points(mi, sk)
	var out := PackedVector3Array()
	var base := 0
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var n: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		for i in idx:
			out.append(pts[base + i])
		base += n
	return out


static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, wa: Dictionary, wb: Dictionary) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.FORWARD).normalized() * r
	var up := axis.cross(side).normalized() * r
	var ring := [side, up, -side, -up]
	var mid := (a + b) * 0.5
	for i in 4:
		var s0: Vector3 = ring[i]
		var s1: Vector3 = ring[(i + 1) % 4]
		_quad(st, a + s0, a + s1, b + s1, b + s0, wa, wa, wb, wb, mid)
	_tri(st, b + ring[0], b + ring[1], b + ring[2], wb, wb, wb, mid)
	_tri(st, b + ring[0], b + ring[2], b + ring[3], wb, wb, wb, mid)
