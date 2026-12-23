extends "res://tools/hand_check.gd"
## `--door-poke` with `--pax-acting=<TYPE> --acting-parts=NONE`: getting in and out, what of the people and of the things
## they carry sticks THROUGH the taxi's doors (or its body: "shell"), a thin shell that --hand-check can't be "inside" of.
## "[poke] <frame> <in|out> <s into the scene> <person> <what> <door|shell> <cm out on the other side> <spot, car body space> door <0..1>".

const NEAR := 0.3   # m round the crossing that count


func _check() -> void:
	var cut: Node = refs.cutscenes
	var car: Node3D = refs.car
	var p: Variant = cut.get("_person")
	if not bool(cut.get("busy")) or not is_instance_valid(p) or not (p as Node3D).is_visible_in_tree():
		return
	var body: Node3D = car.call("body")
	var inv := body.global_transform.affine_inverse()
	if _shell.is_empty():
		var bench := body.find_child("Bench", true, false)
		var seat := (inv * Clash.thing(bench)) as PackedVector3Array
		var box := AABB(seat[0], Vector3.ZERO)
		for v in seat:
			box = box.expand(v)
		print("[poke] bench ", box.position, " .. ", box.end)
		var but: Array = [bench, car.get("driver"), car.call("bench")] + (car.get("doors") as Array)
		for i in 2:
			but.append(car.call("passenger_part", i))
		_shell = inv * Clash.thing(body, but)
		_shell_mesh = Clash.solid(_shell)
	var walls := {"shell": [_shell_mesh, _shell]}
	var i := 0
	for d: Node in car.get("doors"):
		var t: PackedVector3Array = inv * Clash.thing(d)
		walls["door%d" % i] = [Clash.solid(t), t]
		i += 1
	var who: Array = [p]
	var p2: Variant = cut.get("_person2")
	if is_instance_valid(p2) and (p2 as Node3D).is_visible_in_tree():
		who.append(p2)
	var when := "in" if bool(cut.get("_boarding")) else "out"
	var wide := 0.0
	var door: Variant = cut.get("_door")
	if is_instance_valid(door):
		wide = absf((door as Node3D).transform.basis.get_euler().y)
	for k in who.size():
		var q: Node3D = who[k]
		var sk: Skeleton3D = Models._skeleton(q)
		if not _poses.has(sk.get_instance_id()):
			sk.skeleton_updated.connect(_keep.bind(sk))
			_keep(sk)
			continue
		var b := _skin(q, inv * sk.global_transform)
		var parts: Dictionary = (b.tris as Dictionary).duplicate()
		for t in (b.rest_names as PackedStringArray).size():
			var pts: PackedVector3Array = parts.get(b.rest_names[t], PackedVector3Array())
			for j in 3:
				pts.append(b.rest[t * 3 + j])
			parts[b.rest_names[t]] = pts
		var carry: Variant = cut.get("_carry")
		if k == 0 and is_instance_valid(carry) and (carry as Node3D).is_visible_in_tree():
			parts["carried"] = inv * Clash.thing(carry)
		var worn := PackedVector3Array()
		var skins: Array = [carry]
		for m: Dictionary in _meshes[q.get_instance_id()]:
			skins.append(m.node)
		worn = inv * Clash.thing(q, skins)
		if not worn.is_empty():
			parts["worn"] = worn
		for part: String in parts:
			for w: String in walls:
				_poke(when, float(cut.get("_t")), k, part, w, parts[part], walls[w], wide)


func _poke(when: String, t: float, who: int, part: String, wall: String, pts: PackedVector3Array, w: Array, wide: float) -> void:
	var mesh: TriangleMesh = w[0]
	var tris: PackedVector3Array = w[1]
	var worst := 0.0
	var spot := Vector3.ZERO
	var tried := 0
	for i in range(0, pts.size(), 3):
		for j in 3:
			var hit := mesh.intersect_segment(pts[i + j], pts[i + (j + 1) % 3])
			if hit.is_empty():
				continue
			tried += 1
			if tried > 400 or tried % 5 != 1:
				continue
			var f: int = hit.face_index
			var n := (tris[f * 3 + 2] - tris[f * 3]).cross(tris[f * 3 + 1] - tris[f * 3]).normalized()
			var a := 0.0
			var b := 0.0
			for v in pts:
				var o: Vector3 = v - hit.position
				if o.length_squared() < NEAR * NEAR:
					var s := o.dot(n)
					a = maxf(a, s)
					b = maxf(b, -s)
			if minf(a, b) > worst:
				worst = minf(a, b)
				spot = hit.position
	if worst > 0.015:
		print("[poke] %d %s %.2f %d %s %s %.0f %.2f %.2f %.2f door %.2f" % [Engine.get_process_frames(), when, t, who, part, wall, worst * 100.0, spot.x, spot.y, spot.z, wide])
