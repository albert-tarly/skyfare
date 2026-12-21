extends SceneTree
## A hand and the Streamer's selfie stick alone: the grip the owner shaped on the slider page (export/grip_sliders.html,
## tools/make_grip_page.py; their `GRIP ...` lines in OWNER below) on every Streamer body, photographed from several
## sides and held up for a selfie. The left hand is the right one mirrored. Writes the grips to scripts/stick_grips.gd.
##   & $g --path . --script res://tools/render_stick.gd      -> export/acting/stick/<model>_<hand>.png, <model>_<hand>_up.png

const OUT := "res://export/acting/stick"
const VIEWS := [["front", Vector3(0.25, 0.1, -1)], ["left", Vector3(-1, 0.1, -0.15)], ["right", Vector3(1, 0.15, -0.2)],
	["behind", Vector3(-0.2, 0.35, 1)], ["below", Vector3(-0.35, -1, -0.5)], ["above", Vector3(-0.3, 1, -0.4)]]
## The owner's grips (2026-12-18), right hand, from the slider page: per finger the bends at joints 2, 3, 4 and the
## sideways turn at 2 (deg); the thumb root (about x, z, y), its bends at 2 and 3; the stick in the wrist's own frame
## (mm, turned x then y then z, deg); the handle's radius (mm).
const OWNER := {
	"man": "Index 29,75,54,-4; Middle 59,68,54,3; Ring 90,33,54,-6; Pinky 91,11,41,-4; Thumb -20,-12,-77,2,-14; stick -11,103,-22 mm, 82,-29,85 deg; handle 13 mm",
	"woman": "Index 29,83,54,6; Middle 59,79,54,3; Ring 90,50,54,-6; Pinky 91,30,41,-4; Thumb 6,-7,-77,2,-14; stick -11,103,-22 mm, 82,-29,85 deg; handle 13 mm",
}
## The hand's way (person space) for the photos and the held-up pose, as before: fingers, palm (R; L mirrored).
const AIM := [Vector3(0.0, 0.15, -1.0), Vector3(-1.0, 0.0, 0.0)]
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
## The held-up selfie: the hand at this share of the arm's length from the shoulder (a bent elbow), the hand tipped off
## the forearm's line by at most this (rad).
const BENT := 0.8
var L_THUMB_Z := float(OS.get_environment("STICK_LTZ")) if OS.get_environment("STICK_LTZ") else -1.0
var L_THUMB_Y := float(OS.get_environment("STICK_LTY")) if OS.get_environment("STICK_LTY") else -1.0
var L_SIDE := float(OS.get_environment("STICK_LSIDE")) if OS.get_environment("STICK_LSIDE") else -1.0
const WRIST_MAX := 0.45


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var vp := SubViewport.new()
	vp.size = Vector2i(420, 420)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.47, 0.52)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	vp.add_child(env)
	for r in [Vector3(-45, -35, 0), Vector3(30, 150, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = r
		sun.light_energy = 0.9
		vp.add_child(sun)
	var lens := Camera3D.new()
	lens.fov = 24.0
	lens.near = 0.5
	vp.add_child(lens)
	var shape := StickShape.new()
	var code := "class_name StickGrips\n## Written by tools/render_stick.gd from the owner's slider grips: model -> hand -> [the stick in the wrist's frame\n## (skeleton space, the wrist's scale left out), each finger bone's turn from its neutral pose].\nconst GRIPS := {\n"
	var models: Array = Array(OS.get_environment("STICK_MODELS").split(",")).map(func(x: String) -> int: return x.to_int()) if OS.get_environment("STICK_MODELS") else [1, 3, 6, 7]
	for model: int in models:
		code += "\t%d: {\n" % model
		for h: String in ["L", "R"]:
			var room := Node3D.new()
			vp.add_child(room)
			var p := Models.person(Models.make_look(model, 2, 0))
			room.add_child(p)
			p.position = Vector3(0, -1.0, 0)
			var body := HomeBody.new(p, room, room)
			var g := _grip(body.sk, Models.neutral(p), h, OWNER["woman" if model >= 6 else "man"], body._parts())
			var off: Transform3D = g[0]
			var curl: Dictionary = g[1]
			# The arm out in front, the stick as it is in the hand.
			Models.pose(p, 0.0, 0.0, 0.0, "Idle_Neutral", 0.0, Vector2.ZERO, 0.0, {})
			var s := 1.0 if h == "R" else -1.0
			var aim := [AIM[0], Vector3(AIM[1].x * s, AIM[1].y, AIM[1].z)]
			body.target[h].position = Vector3(s * 0.12, 0.2, -0.42)
			body.pole[h].position = Vector3(s * 0.45, -0.3, 0.0)
			(body.ik[h] as SkeletonModifier3D).influence = 1.0
			body.yaw = 0.0
			body.aim(h, aim[0], aim[1], 1.0, curl)
			var cam := PaxProps.selfie_stick()
			room.add_child(cam)
			var wrist := body.sk.find_bone("Wrist." + h)
			var deep := [0.0]
			var tips := {}
			var arm := {}
			body.carry = func() -> void:
				var w := body.sk.get_bone_global_pose(wrist)
				cam.global_transform = body.sk.global_transform * Transform3D(w.basis.orthonormalized(), w.origin) * off
				deep[0] = body.poke(h, cam, shape)
				for k: String in ["shoulder", "elbow", "wrist"]:
					var bn: String = {"shoulder": "UpperArm.", "elbow": "LowerArm.", "wrist": "Wrist."}[k] + h
					arm[k] = body.sk.global_transform * body.sk.get_bone_global_pose(body.sk.find_bone(bn)).origin
				tips.clear()
				for n in ["Index4", "Pinky4", "Thumb3", "Middle2"]:
					var bp := body.sk.global_transform * body.sk.get_bone_global_pose(body.sk.find_bone(n + "." + h)).origin
					tips[n] = (cam.global_transform.affine_inverse() * bp * 1000.0).snapped(Vector3.ONE * 0.1)
			for i in 6:
				await process_frame
			print("   %d %s deepest point %.1f mm" % [model, h, float(deep[0]) * 1000.0])
			if OS.get_environment("STICK_DEBUG"):
				print("   ", tips)
			var v := func(x: Vector3) -> String: return "Vector3(%.4f, %.4f, %.4f)" % [x.x, x.y, x.z]
			code += "\t\t\"%s\": [Transform3D(%s, %s, %s, %s), {\n" % [h, v.call(off.basis.x), v.call(off.basis.y), v.call(off.basis.z), v.call(off.origin)]
			for b: int in curl:
				var q: Quaternion = curl[b]
				code += "\t\t\t\"%s\": Quaternion(%.4f, %.4f, %.4f, %.4f),\n" % [body.sk.get_bone_name(b).get_slice(".", 0), q.x, q.y, q.z, q.w]
			code += "\t\t}],\n"
			var sheet := Image.create(420 * 3, 420 * 2, false, Image.FORMAT_RGB8)
			for i in VIEWS.size():
				var at := cam.global_position + cam.global_basis.orthonormalized().y * 0.0
				lens.look_at_from_position(at + cam.global_basis.orthonormalized() * (VIEWS[i][1] as Vector3 * Vector3(s, 1, 1)).normalized() * 0.72, at)   # (the left hand: mirrored views)
				for k in 3:
					await process_frame
				var im := vp.get_texture().get_image()
				im.convert(Image.FORMAT_RGB8)
				sheet.blit_rect(im, Rect2i(0, 0, 420, 420), Vector2i(420 * (i % 3), 420 * int(i / 3.0)))
			sheet.save_png("%s/%d_%s.png" % [OUT, model, h])
			# Held up in front of the face: the whole upper body, from the front and the side.
			var size := Models.size_of(p)
			body.target[h].position = Vector3(s * 0.2 * size, 1.12 * size - 1.0, -0.5 * size)
			body.pole[h].position = Vector3(s * 0.6, -0.6, 0.2)
			# Owner (2026-12-18): the stick tips towards the face mostly by the elbow bending; the grip on the handle stays as
			# set and the wrist may bend a little. Worked backwards: the phone's wanted turn (upright, its top a little back,
			# the screen at the eyes) and the grip give the wrist's turn; the elbow (IK pole, round the shoulder-hand line)
			# goes where the forearm lines up with it best; what's left, up to WRIST_MAX, is the wrist's own bend.
			var eyes := p.position + Vector3(0, 1.5 * size, -0.05 * size)
			var shoulder := (arm["shoulder"] as Vector3)
			var far := (body.target[h] as Node3D).global_position
			var arm_len := (arm["elbow"] as Vector3).distance_to(shoulder) + (arm["wrist"] as Vector3).distance_to(arm["elbow"])
			var hand_at := shoulder + (far - shoulder).normalized() * arm_len * BENT
			(body.target[h] as Node3D).global_position = hand_at
			var phone := hand_at + Vector3(0, 0.45 * size, 0.05 * size)
			var sz := (eyes - phone).normalized()
			var sy := Vector3(0, 1, 0.3).normalized()
			sy = (sy - sz * sz.dot(sy)).normalized()
			var skb := body.sk.global_basis.orthonormalized()
			var want := skb.inverse() * Basis(sy.cross(sz), sy, sz) * off.basis.inverse()   # the wrist, skeleton space
			var along := (skb * want.y).normalized()
			var reach := (hand_at - shoulder).normalized()
			var ref := reach.cross(Vector3.UP).normalized()
			var best := [INF, 0.0]
			for a_i in 24:
				body.pole[h].global_position = shoulder + ref.rotated(reach, a_i * TAU / 24.0) * 0.6
				await process_frame
				await process_frame
				var fa: Vector3 = ((arm["wrist"] as Vector3) - (arm["elbow"] as Vector3)).normalized()
				if fa.angle_to(along) < float(best[0]):
					best = [fa.angle_to(along), a_i * TAU / 24.0]
			body.pole[h].global_position = shoulder + ref.rotated(reach, best[1]) * 0.6
			await process_frame
			await process_frame
			var fa: Vector3 = ((arm["wrist"] as Vector3) - (arm["elbow"] as Vector3)).normalized()
			var off_by := fa.angle_to(along)
			if off_by > WRIST_MAX:   # the wrist bends only so far: the rest stays undone (the phone a little off)
				var axis := along.cross(fa).normalized()
				want = skb.inverse() * Basis(axis, off_by - WRIST_MAX) * skb * want
			body.hand.aims[body.sk.find_bone("Wrist." + h)] = [want, 1.0]
			await process_frame
			await process_frame
			var bend := rad_to_deg(((arm["shoulder"] as Vector3) - (arm["elbow"] as Vector3)).angle_to((arm["wrist"] as Vector3) - (arm["elbow"] as Vector3)))
			var sb := cam.global_basis.orthonormalized()
			print("   %d %s held up: elbow at %.0f deg, wrist bent %.0f deg, screen %.0f deg off the eyes" % [model, h, bend,
				rad_to_deg(minf(off_by, WRIST_MAX)), rad_to_deg(sb.z.angle_to((eyes - cam.global_position - sb.y * 0.4 * size).normalized()))])
			var wide := Image.create(420 * 2, 420, false, Image.FORMAT_RGB8)
			var head := p.global_position + Vector3(0, 1.45 * size, 0)
			for i in 2:
				lens.fov = 40.0
				lens.look_at_from_position(head + Vector3(0, -0.15, 0) + [Vector3(0.5 * s, 0.1, -1.6), Vector3(-1.6 * s, 0.1, -0.3)][i], head + Vector3(0, -0.15, 0))
				for k in 4:
					await process_frame
				var im := vp.get_texture().get_image()
				im.convert(Image.FORMAT_RGB8)
				wide.blit_rect(im, Rect2i(0, 0, 420, 420), Vector2i(420 * i, 0))
			lens.fov = 24.0
			wide.save_png("%s/%d_%s_up.png" % [OUT, model, h])
			room.queue_free()
			await process_frame
		code += "\t},\n"
	var f := FileAccess.open("res://scripts/stick_grips.gd", FileAccess.WRITE)
	f.store_string(code + "}\n")
	f.close()
	quit()


## One `GRIP` line -> [the stick in the wrist's frame, bone -> turn from neutral] for hand `h`, the same maths as the
## slider page. The left hand gets the same values (owner, 2026-12-18); its stick is the right one's mirrored across
## the body's middle (skeleton x = 0).
func _grip(sk: Skeleton3D, neutral: Array[Transform3D], h: String, line: String, skin := {}) -> Array:
	var part := {}
	for bit: String in line.split(";"):
		var words := bit.strip_edges().split(" ", false)
		part[words[0]] = Array(words[1].split(",")).map(func(x: String) -> float: return deg_to_rad(x.to_float()))
	var mm := line.get_slice("stick ", 1).get_slice(" mm", 0).split(",")
	var turned := line.get_slice(" mm, ", 1).get_slice(" deg", 0).split(",")
	var r := Array(turned).map(func(x: String) -> float: return deg_to_rad(x.to_float()))
	var off := Transform3D(Basis(Vector3.RIGHT, r[0]) * Basis(Vector3.UP, r[1]) * Basis(Vector3.BACK, r[2]),
		Vector3(mm[0].to_float(), mm[1].to_float(), mm[2].to_float()) * 0.001)
	# The same slider values on both hands (owner): the bends as they are; the sideways turns (about the bone's z and y)
	# with the sign SIDE[h] (L_SIDE, measured: which one gives the right hand's exact mirror).
	var side := 1.0 if h == "R" else L_SIDE
	var turns := {}
	for f: String in FINGERS:
		var v: Array = part[f]
		turns[sk.find_bone("%s1.%s" % [f, h])] = Quaternion.IDENTITY
		for j in [2, 3, 4]:
			var q := Quaternion(Vector3.RIGHT, -float(v[j - 2]))
			if j == 2:
				q = Quaternion(Vector3.BACK, float(v[3]) * side) * q
			turns[sk.find_bone("%s%d.%s" % [f, j, h])] = q
	var t: Array = part["Thumb"]
	turns[sk.find_bone("Thumb1." + h)] = Quaternion(Vector3.RIGHT, t[0]) * Quaternion(Vector3.BACK, float(t[1]) * (side if h == "R" else L_THUMB_Z)) * Quaternion(Vector3.UP, float(t[2]) * (side if h == "R" else L_THUMB_Y))
	turns[sk.find_bone("Thumb2." + h)] = Quaternion(Vector3.RIGHT, -float(t[3]))
	turns[sk.find_bone("Thumb3." + h)] = Quaternion(Vector3.RIGHT, -float(t[4]))
	if h == "R":
		return [off, turns]
	# The thumb: the rig's two thumbs aren't built as mirrors (bone lengths, resting turns), so neither the same values
	# nor a mirrored turn put it in the same place. Searched instead: the left thumb's root turn and bends that put
	# its joints and tip where the right thumb's are, mirrored, relative to the stick.
	var right: Array = _grip(sk, neutral, "R", line)
	var stick_l := _mirror_stick(sk, neutral, off)
	var to_stick_r := (_global(sk, neutral, sk.find_bone("Wrist.R")) * off).affine_inverse()
	var to_stick_l := (_global(sk, neutral, sk.find_bone("Wrist.L")) * stick_l).affine_inverse()
	var goal: Array = _thumb_points(sk, neutral, "R", right[1]).map(func(x: Vector3) -> Vector3:
		var q := to_stick_r * x
		return Vector3(-q.x, q.y, q.z))
	var t1 := sk.find_bone("Thumb1.L")
	var t2 := sk.find_bone("Thumb2.L")
	var t3 := sk.find_bone("Thumb3.L")
	var best := [INF, Vector3.ZERO, Vector2.ZERO]
	var score := func(root: Vector3, bends: Vector2) -> float:
		var with := turns.duplicate()
		with[t1] = Quaternion(Vector3.RIGHT, root.x) * Quaternion(Vector3.BACK, root.z) * Quaternion(Vector3.UP, root.y)
		with[t2] = Quaternion(Vector3.RIGHT, -bends.x)
		with[t3] = Quaternion(Vector3.RIGHT, -bends.y)
		var pts: Array = _thumb_points(sk, neutral, "L", with)
		var e := 0.0
		for k in 3:
			e += (to_stick_l * (pts[k] as Vector3)).distance_to(goal[k])
		return e
	for step: float in [0.4, 0.15, 0.06, 0.025]:
		var c_root: Vector3 = best[1]
		var c_b: Vector2 = best[2]
		var n := 4 if step == 0.4 else 2
		for ax in range(-n, n + 1):
			for az in range(-n, n + 1):
				for ay in range(-n, n + 1):
					for b2 in range(-n, n + 1):
						for b3 in range(-n, n + 1):
							var root := c_root + Vector3(ax, ay, az) * step
							var bends := c_b + Vector2(b2, b3) * step
							var e: float = score.call(root, bends)
							if e < float(best[0]):
								best = [e, root, bends]
	print("   left thumb joints off their mirrored place by %.1f mm (3 points)" % (float(best[0]) * 1000.0))
	# Joints alone leave the thumb's twist free (owner: "thumb is completely off"), and nearest-point matching let it
	# lie in the wrong place. So: every left thumb point paired once with its mirror twin on the right thumb (nearest
	# to its mirror in the neutral pose), then the thumb searched over its whole range to bring each pair together.
	if not skin.is_empty():
		var thumb_pts := func(hand: String) -> Array:   # [bone, point in bone space] for every thumb point
			var out := []
			for n: String in ["Thumb1", "Thumb2", "Thumb3"]:
				var b := sk.find_bone(n + "." + hand)
				for v: Vector3 in (skin.get(b, PackedVector3Array()) as PackedVector3Array):
					out.append([b, v])
			return out
		var l_pts: Array = thumb_pts.call("L")
		var r_pts: Array = thumb_pts.call("R")
		var pairs := []   # [left bone, left point, right bone, right point]
		for lp: Array in l_pts:
			var at := _pose(sk, neutral, lp[0], {}) * (lp[1] as Vector3)
			var mirror := Vector3(-at.x, at.y, at.z)
			var near := []
			var dist := INF
			for rp: Array in r_pts:
				var d := (_pose(sk, neutral, rp[0], {}) * (rp[1] as Vector3)).distance_to(mirror)
				if d < dist:
					dist = d
					near = rp
			pairs.append([lp[0], lp[1], near[0], near[1]])
		var r_pose := {}
		for n: String in ["Thumb1", "Thumb2", "Thumb3"]:
			var b := sk.find_bone(n + ".R")
			r_pose[b] = to_stick_r * _pose(sk, neutral, b, right[1])
		var targets := []
		for pr: Array in pairs:
			var q: Vector3 = (r_pose[pr[2]] as Transform3D) * (pr[3] as Vector3)
			targets.append(Vector3(-q.x, q.y, q.z))
		var pair_score := func(root: Vector3, bends: Vector2) -> float:
			var with := turns.duplicate()
			with[t1] = Quaternion(Vector3.RIGHT, root.x) * Quaternion(Vector3.BACK, root.z) * Quaternion(Vector3.UP, root.y)
			with[t2] = Quaternion(Vector3.RIGHT, -bends.x)
			with[t3] = Quaternion(Vector3.RIGHT, -bends.y)
			var l_pose := {}
			for b: int in [t1, t2, t3]:
				l_pose[b] = to_stick_l * _pose(sk, neutral, b, with)
			var e := 0.0
			for k in pairs.size():
				e += ((l_pose[pairs[k][0]] as Transform3D) * (pairs[k][1] as Vector3)).distance_to(targets[k])
			return e / float(pairs.size())
		best = [INF, Vector3.ZERO, Vector2.ZERO]
		for step: float in [0.35, 0.15, 0.06, 0.025]:
			var c_root: Vector3 = best[1]
			var c_b: Vector2 = best[2]
			var n := 4 if step == 0.35 else 2
			for ax in range(-n, n + 1):
				for az in range(-n, n + 1):
					for ay in range(-n, n + 1):
						for b2 in range(-n, n + 1):
							for b3 in range(-n, n + 1):
								var root := c_root + Vector3(ax, ay, az) * step
								var bends := c_b + Vector2(b2, b3) * step
								var e: float = pair_score.call(root, bends)
								if e < float(best[0]):
									best = [e, root, bends]
		print("   left thumb skin off its mirror by %.1f mm on average (%d points)" % [float(best[0]) * 1000.0, pairs.size()])
	var rt: Vector3 = best[1]
	var bb: Vector2 = best[2]
	turns[t1] = Quaternion(Vector3.RIGHT, rt.x) * Quaternion(Vector3.BACK, rt.z) * Quaternion(Vector3.UP, rt.y)
	turns[t2] = Quaternion(Vector3.RIGHT, -bb.x)
	turns[t3] = Quaternion(Vector3.RIGHT, -bb.y)
	return [stick_l, turns]


## A bone's pose in skeleton space (the hand at Models.HAND_SCALE) with `with` (bone -> turn from neutral) applied.
func _pose(sk: Skeleton3D, neutral: Array[Transform3D], b: int, with: Dictionary) -> Transform3D:
	var chain: Array[int] = []
	var at := b
	while at >= 0:
		chain.push_front(at)
		at = sk.get_bone_parent(at)
	var x := Transform3D()
	for c: int in chain:
		var local := neutral[c]
		if sk.get_bone_name(c).begins_with("Wrist"):
			local = Transform3D(local.basis * Basis.from_scale(Vector3.ONE * Models.HAND_SCALE), local.origin)
		x = x * local
		if with.has(c):
			x.basis = x.basis * Basis(with[c] as Quaternion)
	return x


## The thumb's middle joint, last joint and tip in skeleton space (the hand at Models.HAND_SCALE), with `with` applied.
func _thumb_points(sk: Skeleton3D, neutral: Array[Transform3D], h: String, with: Dictionary) -> Array:
	var pose := func(b: int) -> Transform3D:
		var chain: Array[int] = []
		var at := b
		while at >= 0:
			chain.push_front(at)
			at = sk.get_bone_parent(at)
		var x := Transform3D()
		for c: int in chain:
			var local := neutral[c]
			if sk.get_bone_name(c).begins_with("Wrist"):
				local = Transform3D(local.basis * Basis.from_scale(Vector3.ONE * Models.HAND_SCALE), local.origin)
			x = x * local
			if with.has(c):
				x.basis = x.basis * Basis(with[c] as Quaternion)
		return x
	var p2: Vector3 = (pose.call(sk.find_bone("Thumb2." + h)) as Transform3D).origin
	var p3: Vector3 = (pose.call(sk.find_bone("Thumb3." + h)) as Transform3D).origin
	return [p2, p3, p3 + (p3 - p2) * 0.8]


## A bone's global turn in skeleton space with `with` (bone -> turn from neutral) applied along its chain.
func _glob(sk: Skeleton3D, neutral: Array[Transform3D], b: int, with: Dictionary) -> Basis:
	var chain: Array[int] = []
	var at := b
	while at >= 0:
		chain.push_front(at)
		at = sk.get_bone_parent(at)
	var x := Basis()
	for c: int in chain:
		x = x * neutral[c].basis.orthonormalized()
		if with.has(c):
			x = x * Basis(with[c] as Quaternion)
	return x


## The left stick: the right one's place relative to the right hand's knuckles (wrist, index and little-finger roots,
## neutral pose), mirrored, put on the left hand's knuckles (the two hands of the rig aren't exact mirrors).
func _mirror_stick(sk: Skeleton3D, neutral: Array[Transform3D], off: Transform3D) -> Transform3D:
	var m := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	var knuckles := func(h: String, flip: bool) -> Transform3D:
		var w := _global(sk, neutral, sk.find_bone("Wrist." + h)).origin
		var i := _global(sk, neutral, sk.find_bone("Index2." + h)).origin
		var k := _global(sk, neutral, sk.find_bone("Pinky2." + h)).origin
		if flip:
			w = m * w
			i = m * i
			k = m * k
		var x := (i - k).normalized()
		var y := ((i + k) * 0.5 - w)
		y = (y - x * x.dot(y)).normalized()
		var z := x.cross(y)
		return Transform3D(Basis(x, y, z), w)
	var stick_r := _global(sk, neutral, sk.find_bone("Wrist.R")) * off
	var stick_m := Transform3D(m * stick_r.basis * m, m * stick_r.origin)
	var r_frame: Transform3D = knuckles.call("R", true)
	var stick_l: Transform3D = (knuckles.call("L", false) as Transform3D) * r_frame.affine_inverse() * stick_m
	return _global(sk, neutral, sk.find_bone("Wrist.L")).affine_inverse() * stick_l


## A bone's neutral global pose in skeleton space, its scale left out.
func _global(sk: Skeleton3D, neutral: Array[Transform3D], b: int) -> Transform3D:
	var x := Transform3D()
	var chain: Array[int] = []
	var at := b
	while at >= 0:
		chain.push_front(at)
		at = sk.get_bone_parent(at)
	for c: int in chain:
		x = x * neutral[c]
	return Transform3D(x.basis.orthonormalized(), x.origin)
