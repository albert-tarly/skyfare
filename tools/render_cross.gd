extends Node3D
## Folded arms alone, close up, one body after another, without the taxi: photos from five sides and what sinks into what.
##   & $g --path . --disable-vsync --fixed-fps 60 res://tools/render_cross.tscn -- [--models=0,1,4,6,7,9] [--seat=1|-1] [--turn=-0.35]
##      [--measure] [--frames] [--fov=12] [--at=hand|tuck] [--fit]    -> export/acting/cross/<model>_<view>.png (--frames: <model>_<view>_<nnn>.png, arms folding and
##      opening again at 15 fps); then one sheet with ffmpeg. Run the scene, not the script (the Sfx autoload).
## Lines: "[cross] <model> hand.L in arm.R 0.008 off 0.000" = metres (the person's own size) the deepest point is inside the
## other part, and the gap when nothing touches. Read after the arm IK and HandAim, from the real skinned meshes.
@warning_ignore("unused_signal")
signal crashed(strength: float)   # (PaxActing connects to the car's)

const OUT := "res://export/acting/cross"
const SIZE := Vector2i(480, 480)
const VIEWS := {"front": Vector3(0, 0.1, -1), "right": Vector3(0.85, 0.15, -0.6), "left": Vector3(-0.85, 0.15, -0.6),
	"above": Vector3(0, 0.9, -0.65), "back": Vector3(0.9, 0.1, 0.45), "grip": Vector3(-1.0, 0.25, -0.15)}
const PAIRS := [["hand.L", "arm.R"], ["hand.L", "trunk"], ["hand.R", "arm.L"], ["hand.R", "trunk"], ["forearm.L", "forearm.R"], ["forearm.L", "trunk"],
	["forearm.R", "trunk"], ["forearm.R", "arm.L"], ["forearm.L", "arm.R"], ["hand.R", "forearm.L"], ["hand.L", "forearm.R"]]
var person: Node3D
var act: PaxActing
var views := {}
var _tris: Array = []        # the skinned person after the IK: [points, part per triangle], chest space
var _grab := false
var _joints := {}            # the right hand's finger joints after the IK, person space


func passenger_part(_i: int) -> Node3D:
	return null


func bench() -> Node3D:
	return null


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + key + "="):
			return a.get_slice("=", 1)
	return fallback


func _ready() -> void:
	get_viewport().disable_3d = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.47, 0.52)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.66)
	add_child(env)
	for r in [Vector3(-45, -35, 0), Vector3(20, 150, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = r
		sun.light_energy = 0.8
		sun.shadow_enabled = r.x < 0.0
		add_child(sun)
	for v: String in VIEWS:
		var vp := SubViewport.new()
		vp.size = SIZE
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
		var lens := Camera3D.new()
		lens.fov = _arg("fov", "24").to_float()   # (12 = the hands only)
		vp.add_child(lens)
		views[v] = [vp, lens]
	_run.call_deferred()


func _physics_process(delta: float) -> void:
	if act:
		act.pose(Vector2.ZERO, delta)


func _run() -> void:
	var seat := _arg("seat", "1").to_float()
	for m in _arg("models", "0,1,4,6,7,9").split(","):
		if person:
			person.queue_free()
			act = null
			await get_tree().process_frame
		person = Models.person(Models.make_look(m.to_int(), 2, 0), "Idle")
		person.scale = Vector3.ONE * 0.72 * Models.size_of(person)
		add_child(person)
		var a := PaxActing.new(person, "COUPLE", seat, self, "pax" if seat > 0.0 else "pax2")
		person.add_child(a)
		act = a
		Models.pose(person, 1.0, 0.0, 0.3, "Idle_Neutral", 0.4)
		Models._skeleton(person).skeleton_updated.connect(_read)
		var folded := {"L": "cross", "R": "cross", "look": "window", "turn": _arg("turn", "-0.35").to_float()}
		if "--frames" in OS.get_cmdline_user_args():
			act.pinned = {}
			act.force_idle("still", 999.0)
			await _wait(60)
			_aim_lenses()
			for i in 60:   # 4 s at 15 fps: folded from 0.3 s, opened again from 2.4 s
				act.pinned = folded.duplicate() if i >= 4 and i < 36 else {}
				await _wait(4)
				await _shoot("%s_%%s_%03d" % [m, i])
			continue
		act.pinned = folded
		act.force_idle("still", 999.0)
		if "--fit" in OS.get_cmdline_user_args():
			act.cross_try = {"Index": [0.0, 0.0, 0.0], "Middle": [0.0, 0.0, 0.0], "Ring": [0.0, 0.0, 0.0], "Pinky": [0.0, 0.0, 0.0]}
			await _wait(120)
			_grab = true
			await _wait(2)
			act.cross_try = _fit(m)
		await _wait(120)
		_aim_lenses()
		await _shoot(m + "_%s")
		_grab = true
		await _wait(2)
		_report(m)
	get_tree().quit()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _aim_lenses() -> void:
	var at := person.global_transform * (act._bone_at("Chest") + Vector3(0.0, 0.03, -0.1))
	if _arg("at", "") == "tuck":   # the hand in the armpit
		at = person.global_transform * (act._bone_at("Chest") + Vector3(0.1, 0.0, -0.12))
	if _arg("at", "") == "hand":   # the hand that holds the other arm
		at = person.global_transform * (act._bone_at("Chest") + Vector3(-0.1, -0.03, -0.15))
	for v: String in views:
		(views[v][1] as Camera3D).look_at_from_position(at + (VIEWS[v] as Vector3).normalized() * 1.45, at)


func _shoot(file: String) -> void:
	for v: String in views:
		(views[v][0] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	for v: String in views:
		(views[v][0] as SubViewport).get_texture().get_image().save_png("%s/%s.png" % [OUT, file % v])


## Right after the modifiers: the only moment the posed arms can be read.
func _read() -> void:
	if not _grab:
		return
	_grab = false
	_tris = (load("res://tools/clash.gd") as GDScript).call("person", person)
	var inv: Transform3D = (person.global_transform * act._bone_xf("Chest")).affine_inverse()
	var up: Transform3D = Transform3D(act.cross_axes(), Vector3.ZERO) * inv   # chest joint at 0, person axes as at the measuring
	for i in (_tris[0] as PackedVector3Array).size():
		_tris[0][i] = up * _tris[0][i]
	var sk := Models._skeleton(person)
	for f: String in LIMITS:
		_joints[f] = [2, 3, 4].map(func(i: int) -> Transform3D:
			return (up * sk.global_transform * sk.get_bone_global_pose(sk.find_bone("%s%d.R" % [f, i]))).orthonormalized())
	var line := PackedStringArray()
	for bn: String in ["UpperArm.R", "LowerArm.R", "Wrist.R", "Middle1.R", "Middle4.R", "UpperArm.L", "LowerArm.L", "Wrist.L", "Middle1.L", "Middle4.L"]:
		line.append("%s %s" % [bn, (up * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bn)).origin)).snapped(Vector3.ONE * 0.001)])
	print("[bones] ", "  ".join(line))
	for h: String in ["L", "R"]:   # how far each wrist is bent, hand against forearm (people: ~80 back, ~80 in, ~30 sideways)
		var at := func(bn: String) -> Vector3: return up * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bn + "." + h)).origin)
		var arm: Vector3 = (at.call("Wrist") - at.call("LowerArm")).normalized()
		var hand: Vector3 = (at.call("Middle2") - at.call("Wrist")).normalized()
		print("[bend] %s wrist %.0f deg" % [h, rad_to_deg(arm.angle_to(hand))])


## Closes the open fingers of the right hand round the left arm: all joints together, each one until its piece of the finger
## touches (then it and the joints before it stay), never past LIMITS. Returns {finger: [rad, rad, rad]}.
const LIMITS := {"Index": [1.05, 1.45, 1.0], "Middle": [1.05, 1.45, 1.0], "Ring": [1.05, 1.45, 1.0], "Pinky": [1.05, 1.45, 1.0]}
const SKIN := 0.005   # half a finger's thickness, pressed on a little

func _fit(m: String) -> Dictionary:
	var wall := _part("arm.L")
	wall.append_array(_part("forearm.L"))
	var out := {}
	for f: String in LIMITS:
		var j: Array = _joints[f]
		var rel: Array = [j[0], (j[0] as Transform3D).affine_inverse() * (j[1] as Transform3D), (j[1] as Transform3D).affine_inverse() * (j[2] as Transform3D)]
		var tip := (rel[2] as Transform3D).origin * 0.9   # (the last piece: no bone at its end)
		var near := PackedVector3Array()
		for i in range(0, wall.size(), 3):
			if ((wall[i] + wall[i + 1] + wall[i + 2]) / 3.0).distance_to((j[0] as Transform3D).origin) < 0.16:
				near.append_array([wall[i], wall[i + 1], wall[i + 2]])
		var c := [0.0, 0.0, 0.0]
		var from := 0
		while from < 3:
			var moved := false
			for k in range(from, 3):
				if c[k] < LIMITS[f][k]:
					c[k] += 0.03 * [0.7, 1.0, 0.75][k]
					moved = true
			if not moved:
				break
			var at := Transform3D()
			for k in 3:
				at = at * (rel[k] as Transform3D) * Transform3D(Basis(Vector3.RIGHT, -c[k]), Vector3.ZERO)
				var end: Vector3 = at * ((rel[k + 1] as Transform3D).origin if k < 2 else tip)
				var hit := false
				for s: float in [0.5, 0.8, 1.0]:
					hit = hit or _inside(at.origin.lerp(end, s), near) < SKIN
				if hit and k >= from:
					from = k + 1
		out[f] = c
	var order: Array = LIMITS.keys()
	for i in range(1, 4):   # a finger that missed the arm (closed all the way) lies like the one beside it
		if out[order[i]][0] >= LIMITS[order[i]][0]:
			out[order[i]] = (out[order[i - 1]] as Array).map(func(x: float) -> float: return x * 1.06)
	var raw := out.duplicate(true)
	var row: Array = LIMITS.keys()
	for i in 4:   # fingers bend with their neighbours
		for k in 3:
			var by := (float(raw[row[maxi(i - 1, 0)]][k]) + float(raw[row[mini(i + 1, 3)]][k])) * 0.5
			out[row[i]][k] = snappedf(lerpf(raw[row[i]][k], by, 0.6), 0.01)
	print("[fit] \t%s: %s," % [m, JSON.stringify(out)])
	return out


## Distance to the skin, negative inside.
static func _inside(p: Vector3, tris: PackedVector3Array) -> float:
	var best := INF
	var side := 1.0
	for i in range(0, tris.size(), 3):
		var q := _nearest(p, tris[i], tris[i + 1], tris[i + 2])
		var d := q.distance_to(p)
		if d < best:
			best = d
			side = 1.0 if (p - q).dot((tris[i + 2] - tris[i]).cross(tris[i + 1] - tris[i])) >= 0.0 else -1.0
	return best * side


func _part(tag: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in (_tris[1] as PackedStringArray).size():
		if _tris[1][i] == tag:
			for j in 3:
				out.append(_tris[0][i * 3 + j])
	return out


func _report(m: String) -> void:
	if "--measure" in OS.get_cmdline_user_args():
		_profile(m)
	var parts := {}
	for p: Array in PAIRS:
		for t: String in p:
			if not parts.has(t):
				parts[t] = _part(t)
	for p: Array in PAIRS:
		var d := _depth(parts[p[0]], parts[p[1]])
		print("[cross] %s %s in %s %.3f off %.3f at %s" % [m, p[0], p[1], d[0], d[1], (d[2] as Vector3).snapped(Vector3.ONE * 0.01)])


## [deepest point of `a` inside `b`, nearest gap if none is, where]: by the nearest triangle's outward side.
static func _depth(a: PackedVector3Array, b: PackedVector3Array) -> Array:
	var seen := {}
	for v in a:
		seen[v.snapped(Vector3.ONE * 0.002)] = true
	var deep := 0.0
	var off := INF
	var at := Vector3.ZERO
	for v: Vector3 in seen:
		var best := INF
		var out := true
		for i in range(0, b.size(), 3):
			var c := (b[i] + b[i + 1] + b[i + 2]) / 3.0
			if c.distance_squared_to(v) > (sqrt(best) + 0.09) ** 2:
				continue
			var q := _nearest(v, b[i], b[i + 1], b[i + 2])
			var d := q.distance_squared_to(v)
			if d < best:
				best = d
				var n := (b[i + 2] - b[i]).cross(b[i + 1] - b[i]).normalized()   # (clockwise front faces)
				out = (v - q).dot(n) >= -0.6 * sqrt(d)   # (off an open edge of the part: not inside)
		best = sqrt(best)
		if not out and best > deep and best < 0.08:
			deep = best
			at = v
		if out and best < off:
			off = best
	return [deep, off if deep == 0.0 else 0.0, at]


static func _nearest(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var n := (b - a).cross(c - a)
	if n.length_squared() > 1e-14:
		var q := p - n * ((p - a).dot(n) / n.length_squared())
		if (b - a).cross(q - a).dot(n) >= 0.0 and (c - b).cross(q - b).dot(n) >= 0.0 and (a - c).cross(q - c).dot(n) >= 0.0:
			return q
	var best := Geometry3D.get_closest_point_to_segment(p, a, b)
	for e: Array in [[b, c], [c, a]]:
		var q := Geometry3D.get_closest_point_to_segment(p, e[0], e[1])
		if q.distance_squared_to(p) < best.distance_squared_to(p):
			best = q
	return best


## The trunk's outline by height: how far forward at x 0 / 0.08 / 0.14, and how wide.
func _profile(m: String) -> void:
	var t := _part("trunk")
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(t)
	for yi in range(8, -26, -3):
		var y := yi * 0.01
		var line := PackedStringArray()
		for x: float in [-0.14, -0.08, 0.0, 0.08, 0.14]:
			var hit := mesh.intersect_ray(Vector3(x, y, -1.0), Vector3(0, 0, 1))
			line.append("%.3f" % (hit.position as Vector3).z if not hit.is_empty() else "-")
		for s: float in [-1.0, 1.0]:
			var hit := mesh.intersect_ray(Vector3(s, y, -0.02), Vector3(-s, 0, 0))
			line.append("side %.3f" % (hit.position as Vector3).x if not hit.is_empty() else "-")
		print("[trunk] %s y %.2f front %s" % [m, y, " ".join(line)])
