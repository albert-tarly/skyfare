extends "res://tools/door_lean.gd"
## `--body-glide` with `--pax-acting=<TYPE> --acting-parts=NONE`: how each person moves through both stairs scenes, every
## frame: "[glide] <in|out> <s> p<0|1> hips <x y z> feet <x z> tilt <cm, hips off the feet's middle> body <deg>
## speed <m/s, hips, level>" (x = out from the car, z = along it, car space; on the moving stairs too). Sum up: tools/body_glide.py.

var _last := {}
var _outs := 0


func _check() -> void:
	var cut: Node = refs.cutscenes
	if not bool(cut.get("busy")) or str(cut.get("_kind")) != "stairs":
		if _outs > 5:
			get_tree().quit()
		return
	var boarding := bool(cut.get("_boarding"))
	if not boarding:
		_outs += 1
	_hook(cut)
	var t := float(cut.get("_t"))
	_hands_and_steps(cut, "in" if boarding else "out", t)
	var inv: Transform3D = ((refs.car as Node3D).call("body") as Node3D).global_transform.affine_inverse()
	for i in 2:
		var p: Variant = cut.get("_person" if i == 0 else "_person2")
		if not is_instance_valid(p) or not (p as Node3D).is_visible_in_tree():
			continue
		var sk: Skeleton3D = Models._skeleton(p)
		var pose: Array = _poses.get(sk.get_instance_id(), [])
		if pose.is_empty():
			continue
		var b := func(n: String) -> Vector3: return inv * (sk.global_transform * (pose[sk.find_bone(n)] as Transform3D).origin)
		var hips: Vector3 = (b.call("UpperLeg.L") + b.call("UpperLeg.R")) * 0.5
		var neck: Vector3 = b.call("Neck")
		var feet: Vector3 = (b.call("Foot.L") + b.call("Foot.R")) * 0.5
		var was: Array = _last.get(i, [t, hips])
		var dt := maxf(t - float(was[0]), 0.0001)
		var v := (hips - (was[1] as Vector3)) * Vector3(1, 0, 1)
		_last[i] = [t, hips]
		var off := (hips - feet) * Vector3(1, 0, 1)
		var fwd := (inv.basis * -(p as Node3D).global_basis.z * Vector3(1, 0, 1)).normalized()
		var right := fwd.cross(Vector3.UP)
		var fl: Vector3 = b.call("Foot.L")
		var fr: Vector3 = b.call("Foot.R")
		_glitch("in" if boarding else "out", t, i, p, b)
		var k := (p as Node3D).scale.x
		var knee := minf((b.call("LowerLeg.L") as Vector3).y - fl.y, (b.call("LowerLeg.R") as Vector3).y - fr.y) / k
		print("[legs] %s %.3f p%d hip %.0f knee %.0f apart %.0f stride %.0f side %d z %.2f x %.2f n%d" % ["in" if boarding else "out", t, i, (hips.y - minf(fl.y, fr.y)) / k * 100.0, knee * 100.0,
			(fr - fl).dot(right) / k * 100.0, absf((fr - fl).dot(fwd)) / k * 100.0, signf(hips.x), hips.z, absf(hips.x), Engine.get_process_frames()])
		print("[glide] %s %.3f p%d hips %.3f %.3f %.3f feet %.3f %.3f tilt %.0f body %.0f speed %.2f" % ["in" if boarding else "out", t, i,
			absf(hips.x), hips.y, hips.z, absf(feet.x), feet.z, off.length() * 100.0, rad_to_deg((neck - feet).angle_to(Vector3.UP)), v.length() / dt])


const FLICK := 0.17          # s: out and back within this is a glitch, not a move
const PARTS := ["UpperLeg.L", "UpperLeg.R", "UpperArm.L", "UpperArm.R", "Wrist.L", "Wrist.R", "Foot.L", "Foot.R", "Head"]
var _recent := {}            # person -> [[t, heading (deg), [the parts' places]], ...], the last frames


## "[glitch] <in|out> <s> p<0|1> <part> <cm>" = a part of the body that jumps away and is back within FLICK s; "turn <deg>" = the
## whole person whipping round and back (owner 2026-12-24: the Tourist and the Shady, one frame before sitting down).
func _glitch(dir: String, t: float, i: int, p: Node3D, b: Callable) -> void:
	var f := -p.global_basis.z
	var places := PARTS.map(func(n: String) -> Vector3: return b.call(n))
	var list: Array = _recent.get_or_add(i, [])
	if not list.is_empty() and (t < float(list[-1][0]) or t - float(list[-1][0]) > FLICK):
		list.clear()
	list.append([t, rad_to_deg(atan2(f.x, f.z)), places])
	while list.size() > 3 and t - float(list[0][0]) > FLICK:
		list.pop_front()
	if list.size() < 3:
		return
	var a: Array = list[0]
	var z: Array = list[-1]
	for m in range(1, list.size() - 1):
		var u := (float(list[m][0]) - float(a[0])) / maxf(float(z[0]) - float(a[0]), 0.001)
		var whole := wrapf(float(z[1]) - float(a[1]), -180.0, 180.0)
		var off := absf(wrapf(float(list[m][1]) - float(a[1]) - whole * u, -180.0, 180.0))
		if off > 15.0 and off > absf(whole):
			print("[glitch] %s %.2f p%d turn %.0f" % [dir, list[m][0], i, off])
		for n in PARTS.size():
			var p0: Vector3 = a[2][n]
			var p1: Vector3 = z[2][n]
			var d := (list[m][2][n] as Vector3).distance_to(p0.lerp(p1, u))
			if d > 0.05 and d > p0.distance_to(p1):
				print("[glitch] %s %.2f p%d %s %.0f" % [dir, list[m][0], i, PARTS[n], d * 100.0])


var _seen := {}   # moves already summed up


## "[hold] <in|out> <s> <grip> <weight> gap <cm from the knuckles to where the grip is> door <amount>" for hands on the car door, and
## once per person's moves "[steps] <in|out> <n> steps, <mean cm>, <mean s>: <all lengths>".
func _hands_and_steps(cut: Node, dir: String, t: float) -> void:
	for n in ["_sitter", "_sitter2", "_packer", "_drunk"]:
		var m := cut.get(n) as TipsyBody
		if not m:
			continue
		if not _seen.has(m) and not m._afoot.is_empty():
			_seen[m] = true
			var last := {}
			var list := []
			for s: Dictionary in m._steps:
				var at := Vector2(float(s.at.a), float(s.at.b)).rotated(float(s.at.way) * m._hand_of())
				if s.has("arc") and last.has(s.side):
					list.append("%.2f:%s%.0f/%.0f" % [float(s.t), s.side, at.distance_to(last[s.side][0]) * 100.0, absf(float(s.at.th) - float(last[s.side][1]))])
				last[s.side] = [at, float(s.at.th)]
			print("[steps] %s %s %d: %s" % [dir, n, list.size(), " ".join(list)])
			for on: Array in m._afoot:   # the way itself: how far they turn and go backwards
				var turned := 0.0
				var back := 0.0
				var far := 0.0
				var side := 0.0   # m moved sideways to the way they face
				var when := []
				var way := []
				var u := float(on[0])
				var was: Array = m._way_at(u)
				while u < float(on[1]):
					if way.size() * 0.3 <= u - float(on[0]):
						way.append("%.1f:%.2f,%.2f,%.0f" % [u - float(on[0]), (was[0] as Vector2).x, (was[0] as Vector2).y, rad_to_deg(was[1])])
					u += 0.02
					var now: Array = m._way_at(u)
					var go: Vector2 = (now[0] as Vector2) - (was[0] as Vector2)
					far += go.length()
					back += maxf(-go.dot(Vector2.from_angle(now[1])), 0.0)
					var off_way := absf(rad_to_deg(Vector2.from_angle(now[1]).angle_to(go))) if go.length() > 0.001 else 0.0
					if off_way > 50.0 and off_way < 130.0:
						side += go.length()
						if when.is_empty() or u - float(on[0]) - float(when[-1][1]) > 0.1:
							when.append([u - float(on[0]), 0.0, 0.0])
						when[-1][1] = u - float(on[0])
						when[-1][2] += go.length()
					turned += absf(rad_to_deg(float(now[1]) - float(was[1])))
					was = now
				print("[path] %s %s way %.2f back %.2f side %.2f (%s) turned %.0f: %s" % [dir, n, far, back, side, " ".join(when.map(func(q: Array) -> String: return "%.1f-%.1f %.0fcm" % [q[0], q[1], float(q[2]) * 100.0])), turned, " ".join(way)])
		if absf(m._last - t) > 0.02:
			continue
		var pose: Array = _poses.get(m.sk.get_instance_id(), [])
		if pose.is_empty():
			continue
		for w: String in ["N", "F"]:
			var g := {}
			for h: Array in m._hands[w]:
				if t >= float(h[0]):
					g = {"name": h[1], "on": float(h[2]) > 0.5, "u": (t - float(h[0])) / maxf(float(h[3]), 0.01)}
			if g.is_empty() or not str(g.name) in ["handle", "inner", "edge", "door_top"] or not g.on or float(g.u) < 1.0:
				continue
			var spot: Vector3 = (m.grips[g.name] as Callable).call()[0]
			var h := m.side_of(w)
			var knuckle := m.sk.global_transform * (pose[m.sk.find_bone("Middle2." + h)] as Transform3D).origin
			var palm := m.sk.global_transform * (pose[m.sk.find_bone("Wrist." + h)] as Transform3D).origin
			print("[hold] %s %.2f %s %s gap %.0f wrist %.0f door %.2f" % [dir, t, n, g.name, knuckle.distance_to(spot) * 100.0, palm.distance_to(spot) * 100.0, m.value("door", t)])
