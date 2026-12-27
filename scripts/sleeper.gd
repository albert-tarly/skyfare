class_name Sleeper
extends RefCounted
## The driver asleep at home (Home._play_sleep): on the back, the head turned to the room, a hand on the belly, one knee
## fallen to the side, the duvet over the legs (owner, 2026-12-27: lying straight with the knees up was robotic).
## Skeleton space: faces +Z (up, lying down), their left +X (the room's side of the bed), feet at -Y.
## Photos: tools/render_sleep.gd.

const TURN := 0.75                   # rad: the head, towards the room
const HEEL := 0.1                    # rad: the thigh back from straight: the calf and heel down on the mattress
const KNEE_OUT := 0.34               # rad: the right thigh out to the side ...
const KNEE_ROLL := 0.95              # ... rolled outwards, so the knee lies over instead of standing up ...
const KNEE_BEND := 0.8               # ... and the shin coming back in
const BED_X := -10.12
const HEAD_Z := 9.78                 # the top of the head
const TALL := 1.7                    # m, a man
const BACK := 0.05                   # m: the middle of the body off the mattress
const ARM_M := -0.6                  # rad: a man's forearm (longer torso: at a woman's -0.75 the hand hovered)
const COVER := 0.045                 # m: the duvet's thickness over the body
const SLOPE := 0.95                  # how steeply it comes down beside a leg (it spans, it doesn't cling)
const HANG := 0.17                   # m it hangs down over the bed's edge
const CELLS := Vector2i(84, 96)
const GRID := Vector2i(40, 64)       # the body's height under it is measured on this many spots


## Poses `p` (Models.person). `air` 0..1 = a slow breath.
static func pose(p: Node3D, air := 0.0) -> void:
	var x := Vector3.RIGHT
	var y := Vector3.UP
	var z := Vector3.BACK
	var lift := -0.75 if Models.size_of(p) < 1.0 else ARM_M   # the forearm up onto the belly
	Models.pose(p, 0.0, 0.0, 0.0, "Idle_Neutral", 0.0, Vector2.ZERO, air, {
		"Neck": Basis(y, TURN * 0.35),
		"Head": Basis(y, TURN * 0.65) * Basis(z, 0.12) * Basis(x, -0.06),
		"UpperLeg.L": Basis(z, 0.07) * Basis(x, HEEL) * Basis(y, 0.35),
		"LowerLeg.L": Basis(x, 0.02),
		"UpperLeg.R": Basis(z, -KNEE_OUT) * Basis(x, HEEL) * Basis(y, -KNEE_ROLL),
		"LowerLeg.R": Basis(z, KNEE_BEND),
		"UpperArm.L": Basis(z, 0.5) * Basis(x, 0.12),
		"LowerArm.L": Basis(z, -1.6) * Basis(x, lift),   # (up over the ribs: the hand on the belly)
		"Wrist.L": Basis(y, -0.75),
		"UpperArm.R": Basis(z, -0.35) * Basis(x, 0.1),
		"LowerArm.R": Basis(z, 0.35) * Basis(x, -0.12),
	})


## Lays `p` (in its holder `root`, both in the room's space) on the bed whose top is `top` high, asleep.
static func lay(p: Node3D, root: Node3D, top: float, air := 0.0) -> void:
	# The head on the same spot of the pillow whatever their height.
	root.position = Vector3(BED_X, top + BACK * Models.size_of(p), HEAD_Z + TALL * Models.size_of(p))
	root.rotation = Vector3(0.0, PI, 0.0)
	p.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	pose(p, air)


## Where the duvet begins: at their hips.
static func waist(p: Node3D, room: Node3D) -> float:
	var sk := Models._skeleton(p)
	var bones: Array = p.get_meta("bones", [])
	return (room.global_transform.affine_inverse() * p.global_transform * (bones[sk.find_bone("UpperLeg.L")] as Transform3D)).origin.z - 0.14


## The duvet over the legs of `p` as posed now, in `room`'s space. `bed` = the mattress top seen from above (x, z),
## `top` its height, `waist` = the z where the duvet begins (their head is towards -z).
static func duvet(p: Node3D, room: Node3D, bed: Rect2, top: float, waist: float, mat: Material) -> MeshInstance3D:
	var high := _heights(p, room, bed, top, waist)
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 3.2
	noise.fractal_octaves = 3
	var width := bed.size.x + HANG   # (against the wall it stays on the bed, on the room's side it hangs down)
	var length := bed.end.y - waist
	var pts := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in CELLS.y + 1:
		var v := float(j) / CELLS.y
		for i in CELLS.x + 1:
			var u := float(i) / CELLS.x
			var across := u * width
			var over := maxf(across - bed.size.x, 0.0)
			var px := bed.position.x + minf(across, bed.size.x)
			# The top edge isn't cut with a ruler: thrown over, lower on the room's side.
			var pz := waist + v * length + (1.0 - v) * (0.05 * sin(u * 5.0) + 0.09 * u)
			var gx := clampf((px - bed.position.x) / bed.size.x, 0.0, 1.0) * (GRID.x - 1)
			var gz := clampf((pz - waist) / length, 0.0, 1.0) * (GRID.y - 1)
			var x0 := mini(int(gx), GRID.x - 2)
			var z0 := mini(int(gz), GRID.y - 2)
			var h := lerpf(lerpf(high[z0 * GRID.x + x0], high[z0 * GRID.x + x0 + 1], gx - x0),
				lerpf(high[(z0 + 1) * GRID.x + x0], high[(z0 + 1) * GRID.x + x0 + 1], gx - x0), gz - z0) + 0.014
			var on := clampf((h - top) / 0.08, 0.0, 1.0)
			# Long soft folds running down from the knees, and smaller creases.
			h += noise.get_noise_2d(px * 2.6, pz * 0.9) * (0.034 - 0.014 * on) + noise.get_noise_2d(px * 5.0 + 9.0, pz * 4.0) * 0.01
			var rim := smoothstep(0.0, 0.045, minf(v, 1.0 - v) * length)   # the padded edge rolls under
			h -= (1.0 - rim) * COVER * 0.9
			h = maxf(h, top + 0.006)
			var y := h - over * (0.9 + 0.12 * sin(pz * 9.0))
			var out := 0.02 * smoothstep(0.0, 0.04, over) + 0.014 * sin(pz * 21.0 + 1.0) * smoothstep(0.02, 0.12, over)
			pts.append(Vector3(px + out, y, pz))
	var row := CELLS.x + 1
	for j in CELLS.y:
		for i in CELLS.x:
			var a := j * row + i
			idx.append_array(PackedInt32Array([a, a + 1, a + row + 1, a, a + row + 1, a + row]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for q in pts:
		st.add_vertex(q)
	for k in idx:
		st.add_index(k)
	st.generate_normals()
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	return mi


## Points of their body as posed now (skinned by hand: works headless too), in the room's space, that lie under the duvet:
## everything below `waist` but the left arm, whose hand rests on top.
static func _surface(p: Node3D, room: Node3D, waist: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var sk := Models._skeleton(p)
	var bones: Array = p.get_meta("bones", [])
	var into := room.global_transform.affine_inverse() * p.global_transform
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible or not mi.mesh or not mi.skin:
			continue
		var binds: Array[Transform3D] = []
		var left := {}
		for b in mi.skin.get_bind_count():
			var nm := str(mi.skin.get_bind_name(b))
			var bone := sk.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(b)
			binds.append(into * (bones[bone] as Transform3D) * mi.skin.get_bind_pose(b) if bone >= 0 else into)
			var at := sk.get_bone_name(bone) if bone >= 0 else ""
			left[b] = at.ends_with(".L") and not at.contains("Leg") and not at.contains("Foot")
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			if a[Mesh.ARRAY_BONES] == null:
				continue
			var ids: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per := ids.size() / v.size()
			var spots := PackedVector3Array()
			var under := PackedByteArray()
			for i in v.size():
				var q := Vector3.ZERO
				var own := 0.0
				for k in per:
					var w := ws[i * per + k]
					if w > 0.0:
						q += binds[ids[i * per + k]] * v[i] * w
						own += w if left[ids[i * per + k]] else 0.0
				spots.append(q)
				under.append(1 if own < 0.5 and q.z > waist - 0.05 else 0)
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			for f in range(0, idx.size() - 2, 3):   # (big flat triangles: their edges and middle too)
				var x := idx[f]
				var y := idx[f + 1]
				var z := idx[f + 2]
				if under[x] and under[y] and under[z]:
					var c := (spots[x] + spots[y] + spots[z]) / 3.0
					out.append_array([spots[x], spots[y], spots[z], (spots[x] + spots[y]) * 0.5, (spots[y] + spots[z]) * 0.5, (spots[z] + spots[x]) * 0.5, c])
	return out


## How high the duvet lies on a grid over the bed: the body's top, spanning down at SLOPE beside it, softened.
static func _heights(p: Node3D, room: Node3D, bed: Rect2, top: float, waist: float) -> PackedFloat32Array:
	var w := GRID.x
	var h := GRID.y
	var step := Vector2(bed.size.x / (w - 1), (bed.end.y - waist) / (h - 1))
	var out := PackedFloat32Array()
	out.resize(w * h)
	out.fill(top)
	for q in _surface(p, room, waist):
		var i := clampi(roundi((q.x - bed.position.x) / step.x), 0, w - 1)
		var j := clampi(roundi((q.z - waist) / step.y), 0, h - 1)
		out[j * w + i] = maxf(out[j * w + i], q.y + COVER)
	var slant := step.length() * SLOPE
	for back in 2:
		var d := 1 if back == 0 else -1
		for jj in h:
			var j := jj if back == 0 else h - 1 - jj
			for ii in w:
				var i := ii if back == 0 else w - 1 - ii
				var best := out[j * w + i]
				var pi := i - d
				var pj := j - d
				if pi >= 0 and pi < w:
					best = maxf(best, out[j * w + pi] - step.x * SLOPE)
					if pj >= 0 and pj < h:
						best = maxf(best, out[pj * w + pi] - slant)
				if pj >= 0 and pj < h:
					best = maxf(best, out[pj * w + i] - step.y * SLOPE)
					if i + d >= 0 and i + d < w:
						best = maxf(best, out[pj * w + i + d] - slant)
				out[j * w + i] = best
	for n in 3:
		var from := out.duplicate()
		for j in h:
			for i in w:
				var a := from[j * w + maxi(i - 1, 0)] + from[j * w + mini(i + 1, w - 1)] + from[maxi(j - 1, 0) * w + i] + from[mini(j + 1, h - 1) * w + i]
				out[j * w + i] = from[j * w + i] * 0.4 + a * 0.15
	return out


## Eyes shut = the eye surfaces of the head take the skin's colour (lids).
static func lids(sk: Skeleton3D) -> Array:
	var out := []
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if not mi.name.contains("Head") or not mi.mesh:
			continue
		var skin: Material = null
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m and m.resource_name == "Skin":
				skin = mi.get_active_material(s)
		if not skin:
			continue
		var lid := skin.duplicate() as BaseMaterial3D
		if lid:
			lid.albedo_color = lid.albedo_color.darkened(0.18)
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var nm := m.resource_name if m else ""
			var count := (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			if count <= 64 and not nm.contains("brow") and nm != "Moustache":
				out.append([mi, s, lid, mi.get_surface_override_material(s)])
			elif count == 128 and nm == "Brown":   # (one body has eyes and brows in one piece: darker, so the brows still show)
				var both := lid.duplicate() as BaseMaterial3D
				both.albedo_color = lid.albedo_color.darkened(0.25)
				out.append([mi, s, both, mi.get_surface_override_material(s)])
	return out


## Shuts or opens the eyes of `p`.
static func shut_eyes(p: Node3D, shut: bool) -> void:
	if bool(p.get_meta("eyes_shut", false)) == shut:
		return
	p.set_meta("eyes_shut", shut)
	if shut:
		p.set_meta("lids", lids(Models._skeleton(p)))
	for l: Array in p.get_meta("lids", []):
		(l[0] as MeshInstance3D).set_surface_override_material(int(l[1]), l[2] if shut else l[3])
