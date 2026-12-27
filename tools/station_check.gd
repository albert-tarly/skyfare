extends "res://tools/render_station.gd"
## The driver at a station, measured instead of filmed (no pictures, a few seconds each):
##   & $g --headless --path . --script res://tools/station_check.gd -- --at=fuel|food|pod [--model=<PEOPLE index>]
## -> how far apart the ankles and knees are (cm, across the way they face), how far a standing foot slides, how high the hips go
## on foot, and jumps: a foot, knee, hand or head that is suddenly much faster than just before and just after.

const FPS := 60.0
const PARTS := ["Foot.L", "Foot.R", "LowerLeg.L", "LowerLeg.R", "Wrist.L", "Wrist.R", "Head", "Hips"]
var _was := []


func _step() -> void:
	process_frame.disconnect(_step)
	var m: RefCounted = _act._m
	var t := 0.0
	var rows := []           # [t, places, ankles apart, knees apart, turn]
	while t <= float(_act.length):
		_act.frame(t)
		var sk: Skeleton3D = m.sk
		var back: Vector3 = _act.me.global_basis.z.normalized()
		var right := Vector3.UP.cross(back)
		var at := []
		for b: String in PARTS:
			at.append(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)).origin)
		rows.append([t, at, (at[1] - at[0]).dot(right) * 100.0, (at[3] - at[2]).dot(right) * 100.0])
		t += 1.0 / FPS
	var walks: Array = m._walks
	var parts := [["getting out", 1.2, m.marks.landed], ["to the door, shut", m.marks.landed, walks[0].ways[0].x]]
	for i in walks.size():
		parts.append(["walk %d" % (i + 1), walks[i].t0, walks[i].t1])
	parts.append(["after", walks[-1].t1, _act.length])
	for p: Array in parts:
		var in_it := rows.filter(func(r: Array) -> bool: return r[0] >= float(p[1]) and r[0] <= float(p[2]))
		var feet := in_it.map(func(r: Array) -> float: return r[2])
		var knees := in_it.map(func(r: Array) -> float: return r[3])
		var hips := in_it.map(func(r: Array) -> float: return (r[1][7] as Vector3).y * 100.0)
		print("[walk] %s %s %-18s %5.2f-%5.2f s  ankles %3.0f..%3.0f  knees %3.0f..%3.0f  hips move %2.0f cm" % [_args.at, _args.model, p[0], p[1], p[2],
			feet.min(), feet.max(), knees.min(), knees.max(), hips.max() - hips.min()])
	# Sliding: a foot low on the floor that still moves.
	var floor_y: float = (rows[-1] as Array)[1][0].y
	for r: Array in rows:
		if r[0] > float(m.marks.landed) + 0.3:
			floor_y = minf(floor_y, minf(r[1][0].y, r[1][1].y))
	for n in 2:
		var worst := 0.0
		var when := 0.0
		for i in range(6, rows.size()):
			var a: Vector3 = rows[i - 6][1][n]
			var b: Vector3 = rows[i][1][n]
			var low := true
			for j in 7:
				low = low and float(rows[i - j][1][n].y) < floor_y + 0.012
			if low and rows[i][0] > float(m.marks.landed) + 0.3 and a.distance_to(b) > worst:
				worst = a.distance_to(b)
				when = rows[i][0]
		print("[slide] %s %s %s %.1f cm in 0.1 s at %.2f" % [_args.at, _args.model, PARTS[n], worst * 100.0, when])
	for n in PARTS.size():
		for i in range(4, rows.size() - 4):
			var v := func(k: int) -> Vector3: return (rows[k][1][n] as Vector3) - (rows[k - 1][1][n] as Vector3)
			var near: Vector3 = (v.call(i - 2) + v.call(i + 2)) * 0.5
			var off := (v.call(i) as Vector3).distance_to(near)
			if off > 0.045:
				print("[jump] %s %s %s %.0f cm at %.2f" % [_args.at, _args.model, PARTS[n], off * 100.0, rows[i][0]])
	quit()
