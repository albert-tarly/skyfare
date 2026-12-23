class_name ArmRoom
extends RefCounted
## Keeps a seated person's hands and forearms outside their own legs, belly, head and the bag beside them (owner
## 2026-12-23: a list of 40 places where they sank in). The spots in PaxActing are measured from bones, but every body has
## its own girth: here it is measured off the mesh once per body, as they sit, and the wrist and the elbow are moved out by
## as much as they would sink in. Person space (facing -Z, their right +X). Contact is fine: SLACK.

const SLACK := 0.012         # m a hand may press into cloth
const BINS := 5
const ROUNDS := 6
const FACE := 0.125          # m round the middle of the head
const RATE := 9.0            # 1/s: how fast the correction follows (a jump in it would twitch)
## The hand is fitted to a thing it holds: only the elbow gives way.
const HOLDING := ["snap", "camr", "stick", "ear", "glove", "show", "tip",
	"sip", "ring", "grab"]
const FREE := ["around", "hisarm"]   # shaped by hand
static var _sizes := {}      # body -> what was measured

var acting: Node             # PaxActing
var body := {}
var bench_box := AABB()      # the bag beside them, in its own space (no size: none)
var _push := Vector3.ZERO    # the camera moved out for the other hand (push())
var _off := {}               # "L"/"R" -> [wrist, pole] moved by


func _init(a: Node) -> void:
	acting = a


## Points of the mesh by the bone that carries them, in that bone's space.
static func _points(sk: Skeleton3D) -> Dictionary:
	var by := {}
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh or not mi.skin or not mi.visible:
			continue
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null or arr[Mesh.ARRAY_BONES] == null:
				continue
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bi := PackedInt32Array(arr[Mesh.ARRAY_BONES])
			var ws := PackedFloat32Array(arr[Mesh.ARRAY_WEIGHTS])
			if vs.is_empty():
				continue
			var per := floori(float(bi.size()) / vs.size())
			for i in vs.size():
				var top := i * per
				for k in per:
					if ws[i * per + k] > ws[top]:
						top = i * per + k
				var bind := bi[top]
				var nm := str(mi.skin.get_bind_name(bind))
				var b := sk.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(bind)
				if b >= 0:
					(by.get_or_add(sk.get_bone_name(b), []) as Array).append(mi.skin.get_bind_pose(bind) * vs[i])
	return by


## Half widths in slices along a -> b: [towards `up`, sideways, away from `up`] per slice.
static func _girth(pts: Array, a: Vector3, b: Vector3, up: Vector3) -> Array:
	var along := (b - a).normalized()
	up = (up - along * up.dot(along)).normalized()
	var side := along.cross(up)
	var out: Array = []
	var wide: Array = [0.0, 0.0, 0.0, 0.0, 0.0]
	var lists: Array = []
	for i in BINS:
		lists.append([[], [], []])
	for p: Vector3 in pts:
		var t := (p - a).dot(along) / a.distance_to(b)
		if t < -0.1 or t > 1.1:
			continue
		var l: Array = lists[clampi(int(t * BINS), 0, BINS - 1)]
		var u := (p - a).dot(up)
		(l[0 if u > 0.0 else 2] as Array).append(absf(u))
		(l[1] as Array).append(absf((p - a).dot(side)))
	for i in BINS:
		var row := Vector3.ZERO
		for k in 3:
			var v: Array = lists[i][k]
			v.sort()
			row[k] = v[int((v.size() - 1) * 0.92)] if not v.is_empty() else -1.0
		out.append(row)
	for i in BINS:   # (few points on these bodies: a slice's side can have none)
		for j in [maxi(i - 1, 0), mini(i + 1, BINS - 1)]:
			wide[i] = maxf(wide[i], (out[j] as Vector3).y * 0.92)
	for i in BINS:
		var row: Vector3 = out[i]
		row.y = maxf(row.y, wide[i])
		out[i] = row
	for k in 3:   # (an empty slice: as its neighbour)
		var last := 0.06
		for i in BINS:
			if (out[i] as Vector3)[k] >= 0.0:
				last = (out[i] as Vector3)[k]
				break
		for i in BINS:
			var row: Vector3 = out[i]
			if row[k] < 0.0:
				row[k] = last
				out[i] = row
			last = row[k]
	return out


func _measure() -> void:
	var person: Node3D = acting.get("person")
	var key := "%s %s" % [person.get_meta("model", -1), acting.get("type")]
	if _sizes.has(key):
		body = _sizes[key]
		return
	var sk := Models._skeleton(person)
	var by := _points(sk)
	var bones: Array = person.get_meta("bones", [])
	var at := func(names: Array) -> Array:
		var out: Array = []
		for n: String in names:
			if sk.find_bone(n) < 0:
				continue
			var x: Transform3D = bones[sk.find_bone(n)]
			for p: Vector3 in by.get(n, []):
				out.append(x * p)
		return out
	var o := func(n: String) -> Vector3: return acting.call("_bone_at", n)
	for h: String in ["L", "R"]:
		body["thigh" + h] = _girth(at.call(["UpperLeg." + h]), o.call("UpperLeg." + h), o.call("LowerLeg." + h), Vector3.UP)
		var fore := _girth(at.call(["LowerArm." + h]), o.call("LowerArm." + h), o.call("Wrist." + h), Vector3.UP)
		body["fore" + h] = [minf((fore[1] as Vector3).y, 0.06), minf((fore[BINS - 1] as Vector3).y, 0.045)]
	body["trunk"] = _girth(at.call(["Hips", "Abdomen", "Torso", "Chest"]), o.call("Hips"), o.call("Neck"), Vector3.FORWARD)
	_sizes[key] = body
	if " ".join(OS.get_cmdline_user_args()).contains("--hand-check"):
		print("[room] ", key, " thigh ", body.thighL, " trunk ", body.trunk, " forearm ", body.foreL)


static func _row(g: Array, t: float) -> Vector3:
	var x := clampf(t * BINS - 0.5, 0.0, BINS - 1.0)
	var i := mini(int(x), BINS - 2)
	return (g[i] as Vector3).lerp(g[i + 1], x - i)


## How far `p` (thickness `r`) has to go to be out of the limb a -> b, as a vector; prefers the `up` side.
static func _out_of(p: Vector3, r: float, a: Vector3, b: Vector3, up: Vector3, g: Array, round_end := false) -> Vector3:
	var long := a.distance_to(b)
	var along := (b - a) / maxf(long, 0.001)
	var t := (p - a).dot(along) / maxf(long, 0.001)
	if t < 0.0 or t > (1.12 if round_end else 1.0):
		return Vector3.ZERO
	up = (up - along * up.dot(along)).normalized()
	var side := along.cross(up)
	var row := _row(g, t)
	if t > 1.0:
		row *= sqrt(maxf(0.0, 1.0 - pow((t - 1.0) / 0.12, 2.0)))
	var d := p - a - along * t * long
	var u := d.dot(up)
	var s := d.dot(side)
	var ru := (row.x if u > 0.0 else row.z) + r - SLACK
	var rs := row.y + r - SLACK
	if ru <= 0.001 or rs <= 0.001:
		return Vector3.ZERO
	var k := Vector2(s / rs, u / ru)
	if k.length() >= 1.0:
		return Vector3.ZERO
	# (deep in, the way out is up onto it, never down through it)
	var dir := Vector2(k.x, maxf(k.y, 0.0) + 0.35).normalized()
	var kd := k.dot(dir)
	var root := -kd + sqrt(maxf(kd * kd + 1.0 - k.length_squared(), 0.0))
	return side * dir.x * root * rs + up * dir.y * root * ru


static func _elbow(shoulder: Vector3, wrist: Vector3, pole: Vector3, l1: float, l2: float) -> Vector3:
	var d := wrist - shoulder
	var far := clampf(d.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var along := d.normalized()
	var c := clampf((l1 * l1 + far * far - l2 * l2) / (2.0 * l1 * far), -1.0, 1.0)
	var out := pole - shoulder
	out = (out - along * out.dot(along)).normalized()
	return shoulder + along * c * l1 + out * sqrt(1.0 - c * c) * l1


## [wrist, pole] for hand `h` doing `what`, moved out of the body. `fingers` = the way they point (person space).
func clear(h: String, what: String, wrist: Vector3, pole: Vector3, fingers: Vector3, delta: float) -> Array:
	if body.is_empty():
		_measure()
	var w := wrist
	var p := pole
	if what.begins_with("cam") and what != "camr":
		w += _push
		wrist = w
	if not what in FREE and not "--no-arm-room" in OS.get_cmdline_user_args():
		var fixed := _solve(h, what, what in HOLDING or what.begins_with("sf") and what != "sflap", wrist, pole, fingers)
		w = fixed[0]
		p = fixed[1]
		if what == "cross":   # (folded arms move out together, their shape kept)
			var out: Vector3 = w - wrist
			w = wrist + (out if h == "R" else moved("R"))
			p = pole + (out if h == "R" else moved("R"))
	if not _off.has(h):
		_off[h] = [w - wrist, p - pole]
	var k := 1.0 - exp(-delta * RATE)
	_off[h] = [(_off[h][0] as Vector3).lerp(w - wrist, k), (_off[h][1] as Vector3).lerp(p - pole, k)]
	return [wrist + _off[h][0], pole + _off[h][1]]


## The right hand on the camera in the left one: what it needs to stay out of the body moves the camera.
func push(wrist: Vector3, pole: Vector3, fingers: Vector3, delta: float) -> void:
	if body.is_empty():
		return
	var more: Vector3 = _solve("R", "camr", false, wrist, pole, fingers)[0] - wrist
	_push = (_push + more * minf(1.0, delta * 6.0)).lerp(Vector3.ZERO, minf(1.0, delta * 0.4)).limit_length(0.15)


func _solve(h: String, what: String, holds: bool, w: Vector3, p: Vector3, fingers: Vector3) -> Array:
	var at := func(n: String) -> Vector3: return acting.call("_bone_at", n)
	var shoulder: Vector3 = at.call("UpperArm." + h)
	var low: Vector3 = at.call("LowerArm." + h)
	var l1 := shoulder.distance_to(low)
	var l2 := low.distance_to(at.call("Wrist." + h))
	var hips: Vector3 = at.call("Hips")
	var neck: Vector3 = at.call("Neck")
	var head: Vector3 = at.call("Head") + (acting.call("_spine") as Vector3) * 0.07
	var legs: Array = []
	for g: String in ["L", "R"]:
		legs.append([at.call("UpperLeg." + g), at.call("LowerLeg." + g), body["thigh" + g]])
	var cushion := Vector3(0.0, (legs[0][0] as Vector3).y - (body.thighL[0] as Vector3).z, (legs[0][1] as Vector3).z + 0.1)
	var fore: Array = body["fore" + h]
	var give := 0.0 if holds else 0.8
	for i in ROUNDS:
		var e := _elbow(shoulder, w, p, l1, l2)
		var mw := Vector3.ZERO
		var mp := Vector3.ZERO
		for u: float in [0.12, 0.35, 0.6, 0.85, 1.0, 1.25, 1.45]:   # elbow 0, wrist 1, then on along the hand
			var q := e.lerp(w, minf(u, 1.0))
			var r := lerpf(fore[0], fore[1], minf(u, 1.0))
			if u > 1.0:
				q = w + fingers * (u - 1.0) * l2
				r = 0.024
			var out := Vector3.ZERO if what == "pocket" else _out_of(q, r, hips, neck, Vector3.FORWARD, body.trunk)
			for leg: Array in legs:
				var o := _out_of(q, r, leg[0], leg[1], Vector3.UP, leg[2], true)
				if o.length() > out.length():
					out = o
			if u >= 1.0 and q.distance_to(head) < FACE + r:   # (a little less than the whole head: the face is flat)
				var o := (q - head).normalized() * (FACE + r - q.distance_to(head))
				if o.length() > out.length():
					out = o
			if q.z > cushion.z and q.y - r < cushion.y - SLACK:   # the seat under them
				var o := Vector3.UP * (cushion.y - SLACK - q.y + r)
				if o.length() > out.length():
					out = o
			var b := _out_of_bench(q, r)
			if b.length() > out.length():
				out = b
			if out == Vector3.ZERO:
				continue
			var far := minf(u, 1.0)
			if not holds and out.length() * far > mw.length():
				mw = out * far
			if out.length() * (1.0 - far * give) > mp.length():
				mp = out * (1.0 - far * give)
		if mw.length() < 0.001 and mp.length() < 0.001:
			break
		w += mw
		p += mp * 2.5
		var reach := (l1 + l2) * 0.985
		if w.distance_to(shoulder) > reach:
			w = shoulder + (w - shoulder).normalized() * reach
	return [w, p]


## How far hand `h` is moved now.
func moved(h: String) -> Vector3:
	return (_off[h][0] if _off.has(h) else Vector3.ZERO) + (_push if h == "L" else Vector3.ZERO)


## Up off the bag beside them.
func _out_of_bench(q: Vector3, r: float) -> Vector3:
	if bench_box.size == Vector3.ZERO:
		return Vector3.ZERO
	var x: Transform3D = acting.call("bench_xf")
	if x == Transform3D.IDENTITY:
		return Vector3.ZERO
	var l := x.affine_inverse() * q
	var c := bench_box.get_center()
	var half := bench_box.size * 0.5
	if absf(l.x - c.x) > half.x or absf(l.z - c.z) > half.z or l.y < bench_box.position.y:
		return Vector3.ZERO
	var top := bench_box.end.y
	if acting.get("type") == "SHADY":   # (round on top)
		top = PaxProps.bag_top(l.z)
	elif absf(l.x) > PaxProps.TOOLBOX_RIDGE.x:   # (the lid's slopes)
		top = lerpf(PaxProps.TOOLBOX_RIDGE.y, PaxProps.TOOLBOX_EAVE.y, inverse_lerp(PaxProps.TOOLBOX_RIDGE.x, PaxProps.TOOLBOX_EAVE.x, absf(l.x)))
	return Vector3.UP * maxf(0.0, (top - l.y) * x.basis.get_scale().y + r - SLACK)
