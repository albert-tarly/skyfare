extends Node
## `--hand-check` with `--pax-acting=<TYPE>`: every frame, how deep each hand, forearm and upper arm is inside the legs,
## the body, the other arm, the seat, the bag and the props (real skinned meshes after the arm IK), and where an arm crosses
## the taxi. Prints "[hand] <frame> <cab|in|out> <person> <limb> <what> <cm deep> <% inside> <spot, car body space>".

const Clash := preload("res://tools/clash.gd")
const DIRS := 14
const LEAST := 0.008   # m: less than this is only touching
var refs := {}
var _poses := {}       # skeleton id -> its bones after the modifiers
var _meshes := {}      # person id -> the skinned meshes' data
var _dirs: Array[Vector3] = []
var _seat := PackedVector3Array()
var _shell := PackedVector3Array()
var _seat_solid: Array = []
var _shell_mesh: TriangleMesh
var _label := "-"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in DIRS:   # evenly spread
		var y := 1.0 - 2.0 * (i + 0.5) / DIRS
		var a := i * 2.39996
		_dirs.append(Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y)))
	get_tree().process_frame.connect(_check)   # (the last frame, all settled; headless draws nothing)


func _keep(sk: Skeleton3D) -> void:
	var t: Array[Transform3D] = []
	for b in sk.get_bone_count():
		t.append(sk.get_bone_global_pose(b))
	_poses[sk.get_instance_id()] = t


func _check() -> void:
	var lab := "cut-in" if bool(refs.cutscenes.get("busy")) else str(RideTalk.now.get("key", ""))
	if lab != _label:
		_label = lab
		print("[hand] label ", Engine.get_process_frames(), " ", lab)
	var cut: Node = refs.cutscenes
	var car: Node3D = refs.car
	var body: Node3D = car.call("body")
	var inv := body.global_transform.affine_inverse()
	var who: Array = []
	var when := "cab"
	var things := {}
	var p: Variant = cut.get("_person")
	if bool(cut.get("busy")) and is_instance_valid(p) and (p as Node3D).is_visible_in_tree():
		when = "in" if bool(cut.get("_boarding")) else "out"
		who = [p]
		var p2: Variant = cut.get("_person2")
		if is_instance_valid(p2) and (p2 as Node3D).is_visible_in_tree():
			who.append(p2)
		var carry: Variant = cut.get("_carry")
		if is_instance_valid(carry) and (carry as Node3D).is_visible_in_tree():
			things["carried"] = carry
	else:
		for i in 2:
			var q: Variant = car.call("passenger_part", i)
			if is_instance_valid(q) and (q as Node3D).is_visible_in_tree():
				who.append(q)
	if who.is_empty():
		return
	if (when == "cab" or "--hand-check-half" in OS.get_cmdline_user_args()) and Engine.get_process_frames() % 2 or when != "cab" and "--hand-check-cab" in OS.get_cmdline_user_args():
		return   # (seated they move slowly: every other frame)
	if "--hand-check-tour" in OS.get_cmdline_user_args() and not bool(Engine.get_meta("tour_settled", false)):
		return   # (--acting-tour: each pose once it has settled)
	var bag: Variant = car.call("bench")
	if is_instance_valid(bag) and (bag as Node3D).is_visible_in_tree():
		things["seat-bag"] = bag
	if _seat.is_empty():
		var seat := body.find_child("Bench", true, false)
		_seat = inv * Clash.thing(seat)
		_seat_solid = [Clash.solid(_seat), _seat, PackedStringArray()]
		var but: Array = [seat, car.get("driver"), bag] + (car.get("doors") as Array)
		for i in 2:
			but.append(car.call("passenger_part", i))
		_shell = inv * Clash.thing(body, but)
		_shell_mesh = Clash.solid(_shell)
		print("[hand] seat ", _seat.size() / 3, " shell ", _shell.size() / 3)
	var solids := {"seat": _seat_solid}
	for k: String in things:
		_solid(solids, k, inv * Clash.thing(things[k]))
	for d: Node in car.get("doors"):
		_solid(solids, "door", inv * Clash.thing(d))
	var bodies: Array = []
	for q: Node3D in who:
		var sk: Skeleton3D = Models._skeleton(q)
		if not _poses.has(sk.get_instance_id()):
			sk.skeleton_updated.connect(_keep.bind(sk))
			_keep(sk)
			return
		bodies.append(_skin(q, inv * sk.global_transform))
	var frame := Engine.get_process_frames()
	for i in who.size():
		var b: Dictionary = bodies[i]
		var sk: Skeleton3D = Models._skeleton(who[i])
		var walls := solids.duplicate()
		_solid(walls, "body", b.rest, b.rest_names)
		_solid(walls, "arm.L", b.L)
		_solid(walls, "arm.R", b.R)
		for c in (who[i] as Node3D).get_children():   # props of theirs (not what hangs on bones: that is worn)
			if c is Node3D and c != sk and not c.is_ancestor_of(sk):
				_solid(walls, "prop:" + _prop_name(who[i], c), inv * Clash.thing(c))
		if bodies.size() > 1:
			var o: Dictionary = bodies[1 - i]
			_solid(walls, "other", o.rest, o.rest_names)
			_solid(walls, "other-arm.L", o.L)
			_solid(walls, "other-arm.R", o.R)
		for limb: String in b.limbs:
			for w: String in walls:
				if w != "arm." + limb.right(1):   # (not their own arm)
					_report(frame, when, i, limb, w, b.limbs[limb], walls[w])
			if "--hand-check-tour" in OS.get_cmdline_user_args():   # (the slow part, and the taxi is checked on the rides)
				continue
			var hit := Clash.crossings(b.tris[limb], _shell_mesh)
			if hit.has("it"):
				var e: Array = hit.it
				print("[hand] %d %s %d %s shell %.1f %d %.2f %.2f %.2f" % [frame, when, i, limb, e[2] * 100.0, e[0], e[1].x, e[1].y, e[1].z])


func _prop_name(q: Node3D, c: Node) -> String:
	var act := q.get_node_or_null("Acting")
	if act:
		for k: String in ["_cup", "_watch", "_lap", "_phone", "_selfie", "_stick"]:
			if act.get(k) == c:
				return k.substr(1)
	return "worn"


func _solid(into: Dictionary, k: String, pts: PackedVector3Array, names := PackedStringArray()) -> void:
	if pts.is_empty():
		return
	if into.has(k):
		pts = (into[k][1] as PackedVector3Array) + pts
	into[k] = [Clash.solid(pts), pts, names]


## Inside = most ways out meet the back of a face first; the depth = the shortest way out.
func _report(frame: int, when: String, i: int, limb: String, w: String, pts: PackedVector3Array, wall: Array) -> void:
	var mesh: TriangleMesh = wall[0]
	var tris: PackedVector3Array = wall[1]
	var names: PackedStringArray = wall[2]
	var box: AABB = mesh.get_meta("box") if mesh.has_meta("box") else AABB(tris[0], Vector3.ZERO)
	if not mesh.has_meta("box"):
		for v in tris:
			box = box.expand(v)
		mesh.set_meta("box", box)
	var deep := {}
	for v in pts:
		if not box.has_point(v):
			continue
		var out := 0
		var best := INF
		var face := -1
		for k in DIRS:
			if (k + 1 - out) * 3 > DIRS + 3:   # (too many ways already say outside)
				break
			var d := _dirs[k]
			var hit := mesh.intersect_ray(v, d)
			if hit.is_empty():
				continue
			var f: int = hit.face_index
			var n := (tris[f * 3 + 2] - tris[f * 3]).cross(tris[f * 3 + 1] - tris[f * 3])   # (clockwise fronts)
			if n.dot(d) > 0.0:
				out += 1
				var l := v.distance_to(hit.position)
				if l < best:
					best = l
					face = f
		if out * 3 < DIRS * 2 or best < LEAST:
			continue
		var nm := w if names.is_empty() else ("other-" if w == "other" else "") + names[face]
		var e: Array = deep.get_or_add(nm, [0.0, 0, v])
		e[1] += 1
		if best > e[0]:
			e[0] = best
			e[2] = v
	for nm: String in deep:
		var e: Array = deep[nm]
		var at: Vector3 = e[2]
		print("[hand] %d %s %d %s %s %.1f %d %.2f %.2f %.2f" % [frame, when, i, limb, nm, e[0] * 100.0, roundi(100.0 * e[1] / pts.size()), at.x, at.y, at.z])


## The person's skin now, in car body space: {rest, rest_names, L, R (arm triangles), limbs {"hand.L": points}, tris {limb: ...}}.
func _skin(q: Node3D, x: Transform3D) -> Dictionary:
	var pose: Array[Transform3D] = _poses[Models._skeleton(q).get_instance_id()]
	if not _meshes.has(q.get_instance_id()):
		_meshes[q.get_instance_id()] = _read(Models._skeleton(q))
	var rest := PackedVector3Array()
	var rest_names := PackedStringArray()
	var arms := {"L": PackedVector3Array(), "R": PackedVector3Array()}
	var limbs := {}
	var limb_tris := {}
	for m: Dictionary in _meshes[q.get_instance_id()]:
		if not (m.node as MeshInstance3D).is_visible_in_tree():
			continue
		var binds: Array[Transform3D] = []
		for i in m.bones.size():
			binds.append(x * pose[m.bones[i]] * (m.binds[i] as Transform3D) if m.bones[i] >= 0 else Transform3D())
		var vs: PackedVector3Array = m.v
		var bi: PackedInt32Array = m.b
		var ws: PackedFloat32Array = m.w
		var per: int = bi.size() / vs.size()
		var at := PackedVector3Array()
		at.resize(vs.size())
		for i in vs.size():
			var s := Vector3.ZERO
			for k in per:
				var g := ws[i * per + k]
				if g > 0.0:
					s += (binds[bi[i * per + k]] * vs[i]) * g
			at[i] = s
		for limb: String in m.limb_v:
			var into: PackedVector3Array = limbs.get(limb, PackedVector3Array())
			for i: int in m.limb_v[limb]:
				into.append(at[i])
			limbs[limb] = into
		var by := {}   # tag -> triangles
		var idx: PackedInt32Array = m.i
		for tag: String in m.tris:
			var pts := PackedVector3Array()
			for t: int in m.tris[tag]:
				for j in 3:
					pts.append(at[idx[t * 3 + j]])
			by[tag] = pts
		for tag: String in by:
			var pts: PackedVector3Array = by[tag]
			if tag.begins_with("arm") or tag.begins_with("forearm") or tag.begins_with("hand"):
				arms[tag.right(1)] = (arms[tag.right(1)] as PackedVector3Array) + pts
				limb_tris[tag] = (limb_tris.get(tag, PackedVector3Array()) as PackedVector3Array) + pts
			else:
				rest.append_array(pts)
				for t in pts.size() / 3:
					rest_names.append(tag)
	return {"rest": rest, "rest_names": rest_names, "L": arms.L, "R": arms.R, "limbs": limbs, "tris": limb_tris}


func _read(sk: Skeleton3D) -> Array:
	var all: Array = []
	for c in sk.get_children():
		if not (c is MeshInstance3D and c.mesh and c.skin):
			continue
		var bones: Array[int] = []
		var binds: Array[Transform3D] = []
		var tags := PackedStringArray()
		for i in c.skin.get_bind_count():
			var b: int = c.skin.get_bind_bone(i)
			if b < 0 or str(c.skin.get_bind_name(i)) != "":
				b = sk.find_bone(c.skin.get_bind_name(i))
			bones.append(b)
			binds.append(c.skin.get_bind_pose(i))
			var bone := sk.get_bone_name(b) if b >= 0 else ""
			var tag := "trunk"
			for k: String in Clash.PARTS:
				if bone.begins_with(k):
					tag = Clash.PARTS[k] + (bone.right(2) if bone.right(2) in [".L", ".R"] else "")
			if bone.begins_with("Shoulder"):
				tag = "trunk"
			tags.append(tag)
		for s in c.mesh.get_surface_count():
			var arr: Array = c.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bi := PackedInt32Array(arr[Mesh.ARRAY_BONES])
			var ws := PackedFloat32Array(arr[Mesh.ARRAY_WEIGHTS])
			var per := bi.size() / vs.size()
			var idx := PackedInt32Array(range(vs.size()))
			if arr[Mesh.ARRAY_INDEX] != null and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
				idx = arr[Mesh.ARRAY_INDEX]
			var main := PackedStringArray()
			var limb_v := {}
			var seen := {}
			for i in vs.size():
				var top := 0
				for k in per:
					if ws[i * per + k] > ws[i * per + top]:
						top = k
				var tag := tags[bi[i * per + top]]
				main.append(tag)
				var spot := vs[i].snapped(Vector3.ONE * 0.0005)
				if (tag.begins_with("arm") or tag.begins_with("forearm") or tag.begins_with("hand")) and not seen.has(spot):
					seen[spot] = true
					(limb_v.get_or_add(tag, []) as Array).append(i)
			var tris := {}
			for t in idx.size() / 3:
				(tris.get_or_add(main[idx[t * 3]], []) as Array).append(t)
			all.append({"node": c, "bones": bones, "binds": binds, "v": vs, "b": bi, "w": ws, "i": idx, "tris": tris, "limb_v": limb_v})
	return all
