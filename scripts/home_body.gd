class_name HomeBody
extends RefCounted
## The driver on their feet in the room's scenes (home.gd): a relaxed stand whose feet stay where they are
## planted (real steps, the knees give), a bend from the hips that is worked out so the hand gets to its thing,
## and grips worked out from this body's own fingers. Positions and directions are the room's; yaw 0 faces its -Z,
## + turns to the left.

const HAND := 0.77                    # Models.HAND_SCALE
const FIST := [0.25, 1.35, 1.2]       # rad per finger joint: round a thin bar
const WRAP := [0.2, 0.55, 0.5]        # round a jar or a carton
const OPEN := [0.05, 0.2, 0.15]       # a flat, easy hand
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]

var me: Node3D
var root: Node3D
var sk: Skeleton3D
var hand: HandAim
var ik := {}                          # "L"/"R" -> the arm's IK
var target := {}                      # ... its wrist target, elbow pole (Node3Ds in the room)
var pole := {}
var drawn := {}                       # ... the wrist after the IK
var _neutral: Array[Transform3D]
var _rest: Array                      # bone globals of the neutral frame (skeleton space)
var _to_me: Transform3D               # skeleton -> person
var _k := 1.0
var _lap := {}                        # "L"/"R" -> the hand on the thigh, sitting (_thigh_spot)
var _tired := {}                      # chin on the hand, sitting (_tired_fit)
var yaw := 0.0                        # which way they face (stand / walk)
## Called right after the arms are drawn (after the IK): the place for a thing in the hand, or it trails a frame.
var carry := Callable()
var _skin := {}                       # bone -> its part of the body's mesh, in the bone's space (_parts)


func _init(person: Node3D, holder: Node3D, room: Node3D) -> void:
	me = person
	root = holder
	sk = Models._skeleton(person)
	_neutral = Models.neutral(me)
	if not me.has_meta("neutral_globals"):
		me.set_meta("neutral_globals", Models._globals(sk, _neutral, {}))
	_rest = me.get_meta("neutral_globals")
	_to_me = me.transform * Models._local_xform(sk, me)
	_k = _to_me.basis.get_scale().y
	for h: String in ["R", "L"]:
		target[h] = Node3D.new()
		pole[h] = Node3D.new()
		room.add_child(target[h])
		room.add_child(pole[h])
		ik[h] = Models.arm_ik(me, h, target[h], pole[h])
	hand = HandAim.new()   # (after the arm IK)
	sk.add_child(hand)
	for h: String in ["R", "L"]:
		drawn[h] = BoneAttachment3D.new()
		drawn[h].bone_name = "Wrist." + h
		sk.add_child(drawn[h])
	sk.skeleton_updated.connect(func() -> void:
		if carry.is_valid():
			carry.call())


func reset() -> void:
	carry = Callable()
	for h: String in ik:
		(ik[h] as SkeletonModifier3D).influence = 0.0
	hand.aims.clear()
	hand.curls.clear()


static func _spine(bend: float, look: Vector2) -> Dictionary:
	var x := Vector3.RIGHT
	return {
		"Hips": Basis(x, 0.5 * bend),
		"Abdomen": Basis(x, 0.2 * bend),
		"Chest": Basis(x, 0.3 * bend),
		"Head": Basis(Vector3.UP, look.x) * Basis(x, look.y - 0.45 * bend),
		# The arms hang, whatever the back does; the elbows a little bent.
		"UpperArm.L": Basis(x, -0.8 * bend - 0.02) * Basis(Vector3.BACK, -0.05),
		"LowerArm.L": Basis(x, -0.16),
		"UpperArm.R": Basis(x, -0.8 * bend - 0.02) * Basis(Vector3.BACK, 0.05),
		"LowerArm.R": Basis(x, -0.1),
	}


## Where the hips go for a spot and a bend: back a little over the heels, down as the knees give.
static func _hips(pos: Vector3, bend: float, facing: float) -> Vector3:
	return pos + Basis(Vector3.UP, facing) * Vector3(0, -0.06 * bend, 0.1 * bend)


## How high the hips are with the feet there: the lowest of the bend and what each leg reaches down from, eased
## from one to the other (a hard limit dropped the whole body in one frame as a leg went straight).
func _height(at: Vector3, facing: float, feet: Dictionary) -> float:
	const SOFT := 0.012
	var low := at.y
	var tops: Array[float] = [at.y]
	for h: String in feet:
		var hip: Vector3 = (_rest[sk.find_bone("UpperLeg." + h)] as Transform3D).origin
		var knee: Vector3 = (_rest[sk.find_bone("LowerLeg." + h)] as Transform3D).origin
		var foot: Vector3 = (_rest[sk.find_bone("Foot." + h)] as Transform3D).origin
		var reach := (hip.distance_to(knee) + knee.distance_to(foot)) * 0.99 * _k
		var ankle := _foot_at(feet[h], foot)
		var top := at + Basis(Vector3.UP, facing) * (_to_me * hip)
		var side := Vector2(ankle.x - top.x, ankle.z - top.z).length()
		tops.append(ankle.y + sqrt(maxf(reach * reach - side * side, 0.01)) - (_to_me * hip).y)
		low = minf(low, tops[-1])
	var sum := 0.0
	for y in tops:
		sum += exp((low - y) / SOFT)
	return low - SOFT * log(sum)


## Stand with the hips over `pos`, turned to `facing`, each foot where it would be for someone standing at
## `right` / `left` ([spot (y = lifted), yaw]: a planted foot doesn't turn with the body), bent forwards by
## `bend` rad. `look`: the head's turn (x to their left, y down).
func stand(pos: Vector3, facing: float, right: Array, left: Array, bend := 0.0, breath := 0.0, look := Vector2.ZERO) -> void:
	yaw = facing
	var feet := {"R": right, "L": left}
	var turn := Basis(Vector3.UP, yaw)
	var at := _hips(pos, bend, yaw)
	var legs := {}
	for h: String in feet:
		var hip: Vector3 = (_rest[sk.find_bone("UpperLeg." + h)] as Transform3D).origin
		var knee: Vector3 = (_rest[sk.find_bone("LowerLeg." + h)] as Transform3D).origin
		var foot: Vector3 = (_rest[sk.find_bone("Foot." + h)] as Transform3D).origin
		legs[h] = [hip, knee, foot]
	at.y = _height(at, yaw, feet)
	root.position = at
	root.rotation = Vector3(0, yaw, 0)
	var turns := _spine(bend, look)
	var back := _to_me.affine_inverse()
	for h: String in feet:
		var hip: Vector3 = legs[h][0]
		var thigh: Vector3 = legs[h][1] - legs[h][0]
		var shin: Vector3 = legs[h][2] - legs[h][1]
		var to := back * (turn.inverse() * (_foot_at(feet[h], legs[h][2]) - at)) - hip
		var l1 := thigh.length()
		var l2 := shin.length()
		var d := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.0001)
		var along := to.normalized()
		var fwd := Vector3(0.12 if h == "L" else -0.12, 0, 1)   # the knees go forwards, a touch out
		fwd = (fwd - along * along.dot(fwd)).normalized()
		var c := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
		var bent := along * (c * l1) + fwd * (sqrt(1.0 - c * c) * l1)
		var q1 := Quaternion(thigh.normalized(), bent.normalized())
		var q2 := Quaternion(shin.normalized(), (along * d - bent).normalized())
		turns["UpperLeg." + h] = Basis(q1)
		turns["LowerLeg." + h] = Basis(q2 * q1.inverse())
	Models.pose(me, 0.0, 0.0, 0.0, "Idle_Neutral", 0.0, Vector2.ZERO, breath, turns)
	for h: String in feet:   # (the foot bones follow the shins: keep the soles level)
		var b := sk.find_bone("Foot." + h)
		var up := (_rest[sk.get_bone_parent(b)] as Transform3D).basis.orthonormalized().inverse() * Vector3.UP
		sk.set_bone_pose_rotation(b, Quaternion(up.normalized(), float(feet[h][1]) - yaw) * _neutral[b].basis.get_rotation_quaternion())


## The ankle of a foot planted for someone standing at [spot, yaw] (feet a little closer than the rig's).
func _foot_at(spot: Array, foot: Vector3) -> Vector3:
	var o := _to_me * foot
	return (spot[0] as Vector3) + Basis(Vector3.UP, float(spot[1])) * Vector3(o.x * 0.8, o.y, o.z * 0.7)


## From whatever pose they are in to the Walk animation (the caller moves `root` from now on).
func walk(blend := 0.3) -> void:
	var ap := me.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not ap or not ap.has_animation("Walk"):
		return
	# The pose as a still animation, so the player can blend out of it.
	var still := Animation.new()
	var step := ap.get_animation("Walk")
	for i in step.get_track_count():
		var b := sk.find_bone(str(step.track_get_path(i).get_concatenated_subnames()))
		if b < 0:
			continue
		var kind := step.track_get_type(i)
		if not kind in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			continue
		var n := still.add_track(kind)
		still.track_set_path(n, step.track_get_path(i))
		match kind:
			Animation.TYPE_POSITION_3D: still.position_track_insert_key(n, 0.0, sk.get_bone_pose_position(b))
			Animation.TYPE_ROTATION_3D: still.rotation_track_insert_key(n, 0.0, sk.get_bone_pose_rotation(b))
			Animation.TYPE_SCALE_3D: still.scale_track_insert_key(n, 0.0, sk.get_bone_pose_scale(b))
	if not ap.has_animation_library("home"):
		ap.add_animation_library("home", AnimationLibrary.new())
	var lib := ap.get_animation_library("home")
	if lib.has_animation("still"):
		lib.remove_animation("still")
	lib.add_animation("still", still)
	ap.play("home/still", 0.0)
	ap.advance(0.0)
	step.loop_mode = Animation.LOOP_LINEAR
	ap.play("Walk", blend)


## Where a bone is for someone standing like that (room), before any arm IK.
func spot_of(bone: String, pos: Vector3, facing: float, bend: float) -> Vector3:
	var g: Transform3D = Models._globals(sk, _neutral, _spine(bend, Vector2.ZERO))[sk.find_bone(bone)]
	var at := _hips(pos, bend, facing)
	at.y = _height(at, facing, {"R": [pos, facing], "L": [pos, facing]})
	return at + Basis(Vector3.UP, facing) * (_to_me * g.origin)


## The head's turn (stand's `look`) that puts `at` in front of the eyes.
func look_to(at: Vector3, pos: Vector3, facing: float, bend: float) -> Vector2:
	var to := Basis(Vector3.UP, -facing) * (at - spot_of("Head", pos, facing, bend) - Vector3(0, 0.08 * _k, 0))
	var down := atan2(-to.y, Vector2(to.x, to.z).length())
	return Vector2(clampf(atan2(-to.x, -to.z), -0.9, 0.9), clampf(down - 0.55 * bend, -0.4, 0.6))


## The least bend (from `least` up) with which the `h` wrist gets to `wrist`, standing at `pos`.
func bend_for(pos: Vector3, facing: float, wrist: Vector3, least := 0.0, h := "R") -> float:
	var arm := sk.find_bone("UpperArm." + h)
	var a: Vector3 = (_rest[arm] as Transform3D).origin
	var b: Vector3 = (_rest[sk.find_bone("LowerArm." + h)] as Transform3D).origin
	var c: Vector3 = (_rest[sk.find_bone("Wrist." + h)] as Transform3D).origin
	var reach := (a.distance_to(b) + b.distance_to(c)) * _k * 0.94
	var best := least
	var miss := INF
	var bend := least
	while bend < 1.0:
		var m := spot_of("UpperArm." + h, pos, facing, bend).distance_to(wrist) - reach
		if m <= 0.0:
			return bend
		if m < miss:
			miss = m
			best = bend
		bend += 0.02
	print("[home] the hand stays ", snappedf(miss, 0.001), " m short")
	return best


## Turns a hand: `fingers` / `palm` = where they point / face, `w` 0..1 blends it in, `curl` = rad per joint,
## or a fitted grip (fit()).
func aim(h: String, fingers: Vector3, palm: Vector3, w: float, curl: Variant, closed := 1.0) -> void:
	var b := sk.find_bone("Wrist." + h)
	var back := (Basis(Vector3.UP, yaw) * _to_me.basis.orthonormalized()).inverse()
	hand.aims[b] = [HandAim.hand_basis(me, (_rest[b] as Transform3D).basis, h, back * fingers, back * palm), w]
	if curl is Dictionary:
		for j: int in curl:
			var root_joint := sk.get_bone_name(j).begins_with("Thumb1")   # (the thumb is out of the way from the start)
			var turn := Quaternion.IDENTITY.slerp(curl[j], 1.0 if root_joint else closed)
			hand.curls[j] = [_neutral[j].basis.get_rotation_quaternion() * turn, w]
		return
	for f: String in FINGERS:
		for i in 3:
			hand.curls[sk.find_bone("%s%d.%s" % [f, i + 1, h])] = lerpf(float(OPEN[i]), float(curl[i]), closed) * w
	for i in [2, 3]:
		hand.curls[sk.find_bone("Thumb%d.%s" % [i, h])] = 0.45 * float(curl[1]) * closed * w


## What the hand holds, from the wrist: (metres along the fingers, metres out of the palm). `bar` = inside the
## curled fingers; else the middle of the palm.
func grip(h: String, curl: Array, bar: bool) -> Vector2:
	var n := (_rest[sk.find_bone("Wrist." + h)] as Transform3D).basis.orthonormalized()
	var palm := n.inverse() * -(_rest[sk.find_bone("Middle1." + h)] as Transform3D).basis.z.normalized()
	palm = (palm - Vector3.UP * palm.y).normalized()
	var x := Transform3D()
	var at: Array[Vector3] = []
	for i in 4:
		var b := sk.find_bone("Middle%d.%s" % [i + 1, h])
		x = x * _neutral[b]
		if i < 3:
			x.basis = x.basis * Basis(Vector3.RIGHT, -float(curl[i]))
		at.append(x.origin)
	var p := (at[1] + at[2] + at[3] * 2.0) / 4.0 if bar else at[0].lerp(at[1], 0.75)
	return Vector2(p.y, p.dot(palm)) * HAND * _k


## The hand's own axes (side, along the fingers, out of the palm) in the wrist bone's space.
func _axes(h: String) -> Basis:
	var n := (_rest[sk.find_bone("Wrist." + h)] as Transform3D).basis.orthonormalized()
	var palm := n.inverse() * -(_rest[sk.find_bone("Middle1." + h)] as Transform3D).basis.z.normalized()
	palm = (palm - Vector3.UP * palm.y).normalized()
	return Basis(Vector3.UP.cross(palm), Vector3.UP, palm)


## The hand as a frame (side, fingers, palm) from the directions aim() takes.
static func frame(fingers: Vector3, palm: Vector3) -> Basis:
	var f := fingers.normalized()
	var p := (palm - f * f.dot(palm)).normalized()
	return Basis(f.cross(p), f, p)


## ... as it is drawn now, wrist and all, in the room (from `carry`).
func frame_now(h: String, room: Node3D) -> Transform3D:
	var x := room.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Wrist." + h))
	return Transform3D(x.basis.orthonormalized() * _axes(h), x.origin)


## The hand's part of the mesh by bone.
func _hand_mesh(h: String) -> Dictionary:
	var out := {}
	for b: int in _parts():
		var bone := sk.get_bone_name(b)
		if bone.ends_with("." + h) and (bone.begins_with("Wrist") or bone.begins_with("Thumb")
				or bone.substr(0, bone.length() - 3) in FINGERS):
			out[b] = _skin[b]
	return out


## The body's mesh by bone: each point goes with the bone that moves it most.
func _parts() -> Dictionary:
	if not _skin.is_empty():
		return _skin
	var parts := {}
	for mi: MeshInstance3D in me.find_children("*", "MeshInstance3D", true, false):
		if not mi.skin or not mi.mesh:
			continue
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			if a[Mesh.ARRAY_BONES] == null or v.is_empty():
				continue
			var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per: int = int(float(weights.size()) / v.size())
			for i in v.size():
				var best := 0
				for j in per:
					if weights[i * per + j] > weights[i * per + best]:
						best = j
				var bind: int = a[Mesh.ARRAY_BONES][i * per + best]
				var b := mi.skin.get_bind_bone(bind)
				if mi.skin.get_bind_name(bind) != &"":
					b = sk.find_bone(mi.skin.get_bind_name(bind))
				if not parts.has(b):
					parts[b] = {}
				parts[b][mi.skin.get_bind_pose(bind) * v[i]] = true   # (each point once)
	for b: int in parts:
		parts[b] = PackedVector3Array(parts[b].keys())
	_skin = parts
	return parts


## Sitting (after Models.pose): each hand flat on its thigh, the fingertips towards the knee.
func hands_on_thighs(facing: float, room: Node3D) -> void:
	yaw = facing
	var bones: Array = me.get_meta("bones")           # (person space)
	var out := room.global_transform.affine_inverse() * me.global_transform
	if _lap.is_empty():
		for h: String in ["R", "L"]:
			_lap[h] = _thigh_spot(h, bones, out.basis.get_scale().y)
	for h: String in ["R", "L"]:
		var at: Array = _lap[h]
		target[h].position = out * (at[0] as Vector3)
		pole[h].position = out * ((at[0] as Vector3) + Vector3(0.12 if h == "R" else -0.12, -0.6, 0.45))   # (elbows down by the sides)
		(ik[h] as SkeletonModifier3D).influence = 1.0
		aim(h, out.basis * (at[1] as Vector3), Vector3.DOWN, 1.0, [0.12, 0.25, 0.2])


## Where the wrist goes for that: [spot, the fingers' way] (person space).
func _thigh_spot(h: String, bones: Array, size: float) -> Array:
	var hip: Vector3 = (bones[sk.find_bone("UpperLeg." + h)] as Transform3D).origin
	var knee: Vector3 = (bones[sk.find_bone("LowerLeg." + h)] as Transform3D).origin
	var way := (knee - hip).normalized()
	var arm: Vector3 = (bones[sk.find_bone("UpperArm." + h)] as Transform3D).origin
	var fore: Vector3 = (bones[sk.find_bone("LowerArm." + h)] as Transform3D).origin
	var reach := (arm.distance_to(fore) + fore.distance_to((bones[sk.find_bone("Wrist." + h)] as Transform3D).origin)) * 0.95
	# How thick the hand is under the wrist's line.
	var axes := _axes(h)
	var thick := 0.0
	for b: int in _hand_mesh(h):
		var name := sk.get_bone_name(b)
		if name.begins_with("Wrist") or (name.contains("1.") and not name.begins_with("Thumb")):
			var x := Transform3D() if name.begins_with("Wrist") else _neutral[b]
			for v: Vector3 in _skin[b]:
				thick = maxf(thick, (axes.inverse() * (x * v)).z * HAND * _k / size)
	var t := 0.72
	while true:
		var spot := hip.lerp(knee, t)
		var palm := spot + way * 0.08
		var top := spot.y
		for b: int in _parts():   # the leg, the trousers or the skirt under the hand
			var name := sk.get_bone_name(b)
			if name.contains("Arm") or name.contains("Wrist") or name.contains("Thumb") or name.substr(0, maxi(name.length() - 3, 0)) in FINGERS:
				continue
			for v: Vector3 in _skin[b]:
				var p: Vector3 = (bones[b] as Transform3D) * v
				if Vector2(p.x - palm.x, p.z - palm.z).length() < 0.09 and p.y < spot.y + 0.16:
					top = maxf(top, p.y - (p - spot).dot(way) * way.y)
		spot.y = top + thick
		if spot.distance_to(arm) < reach or t < 0.2:
			return [spot, way]
		t -= 0.03
	return []


## Sitting on the bed, tired (owner): bent forwards, the right elbow on the knee and the chin on that hand, the left
## hand on the mattress (its top at `bed`, room). `_tired_fit` works out the bend with which elbow and chin meet.
const CHIN_FIST := [0.85, 1.2, 0.9]
func tired(facing: float, room: Node3D, bed: float) -> void:
	yaw = facing
	var out := room.global_transform.affine_inverse() * me.global_transform
	if _tired.is_empty():
		_tired = _tired_fit(out.basis.get_scale().y)
	Models.pose(me, 1.0, 0.0, 0.3, "Idle_Neutral", 0.0, Vector2.ZERO, 0.0, _slump(_tired.bend, _tired.nod))
	var bones: Array = me.get_meta("bones")
	var chin := (bones[sk.find_bone("Head")] as Transform3D) * (_tired.chin as Vector3)
	var elbow: Vector3 = _tired.elbow
	var hold := _chin_hand(chin, elbow)
	target["R"].position = out * (chin - hold * (_tired.top as Vector3))
	pole["R"].position = out * elbow
	aim("R", out.basis * hold.y, out.basis * hold.z, 1.0, CHIN_FIST)
	var hip: Vector3 = (bones[sk.find_bone("UpperLeg.L")] as Transform3D).origin
	var at := out * (hip + Vector3(-0.15, 0.0, -0.02))
	at.y = bed + float(_tired.thick) * out.basis.get_scale().y
	target["L"].position = at
	pole["L"].position = at + out.basis * Vector3(-0.25, 0.3, 0.6)
	aim("L", out.basis * Vector3(-0.45, 0.0, -1.0), Vector3.DOWN, 1.0, [0.02, 0.1, 0.1])
	for h: String in ["R", "L"]:
		(ik[h] as SkeletonModifier3D).influence = 1.0


## The back's turns for it: `bend` straight forwards on top of the sitting pose; the face ahead, down by `nod`.
static func _slump(bend: float, nod: float) -> Dictionary:
	var x := Vector3.RIGHT
	return {
		"Hips": Basis(x, 0.4 * bend),
		"Abdomen": Basis(x, 0.3 * bend),
		"Chest": Basis(x, 0.3 * bend),
		"Head": Basis(x, nod - bend - 0.4),
	}


## The right hand's frame under the chin: up along the forearm, the palm to the throat.
static func _chin_hand(chin: Vector3, elbow: Vector3) -> Basis:
	return frame(chin - elbow, Vector3(-0.5, 0.0, 0.85))


func _tired_fit(size: float) -> Dictionary:
	var k := HAND * _k / size
	# The top of the fist, where the chin rests, and how thick the flat hand is (hand frame, person metres).
	var axes := _axes("R")
	var knuckles: Array[Vector3] = []
	var mesh := _hand_mesh("R")
	var thick := 0.0
	for f: String in FINGERS:
		var x := Transform3D()
		for i in 4:
			var b := sk.find_bone("%s%d.R" % [f, i + 1])
			if b < 0:
				continue
			x = x * _neutral[b]
			for v: Vector3 in mesh.get(b, []):
				if i == 0 and v.length() * k < 0.05:
					thick = maxf(thick, (axes.inverse() * (x * v)).z * k)
			if i < 3:
				x.basis = x.basis * Basis(Vector3.RIGHT, -float(CHIN_FIST[i]))
			for v: Vector3 in mesh.get(b, []):
				if v.length() * k > 0.05:
					continue   # (a bit of a cuff)
				knuckles.append(axes.inverse() * (x * v) * k)
	var high := -INF
	for v in knuckles:
		high = maxf(high, v.y)
	var top := Vector3.ZERO
	var count := 0
	for v in knuckles:
		if v.y > high - 0.012:
			top += v
			count += 1
	top /= maxf(count, 1.0)
	# The chin: the lowest of the face's front, in the head bone's space.
	var head := sk.find_bone("Head")
	var rest := _rest[head] as Transform3D
	var front := -INF
	for v: Vector3 in _parts()[head]:
		var p := rest * v
		if absf(p.x) < 0.03:
			front = maxf(front, p.z)
	var chin := Vector3(0, INF, 0)
	for v: Vector3 in _parts()[head]:
		var p := rest * v
		if absf(p.x) < 0.035 and p.z > front - 0.075 and p.y < chin.y:
			chin = p
	chin.x = 0.0
	chin = rest.affine_inverse() * chin
	# How far the elbow's skin is under its joint, the arm upright.
	var under := 0.0
	for v: Vector3 in _parts()[sk.find_bone("LowerArm.R")]:
		if absf(v.y) < 0.03:
			under = maxf(under, Vector2(v.x, v.z).length())
	var best := {}
	var least := INF
	var rests: Array[Vector3] = []
	for step in 60:
		var bend := 0.05 * (step % 20 + 1)
		var nod := 0.12 * floorf(step / 20.0)
		Models.pose(me, 1.0, 0.0, 0.3, "Idle_Neutral", 0.0, Vector2.ZERO, 0.0, _slump(bend, nod))
		var bones: Array = me.get_meta("bones")
		var spot := func(n: String) -> Vector3: return (bones[sk.find_bone(n)] as Transform3D).origin
		if rests.is_empty():   # along the thigh to the knee: the elbow on the trousers or the skin
			for i in 11:
				var e := (spot.call("UpperLeg.R") as Vector3).lerp(spot.call("LowerLeg.R"), 0.5 + 0.045 * i)
				var on := e.y
				for n: String in ["UpperLeg.R", "LowerLeg.R"]:
					var leg := sk.find_bone(n)
					for v: Vector3 in _parts()[leg]:
						var p: Vector3 = (bones[leg] as Transform3D) * v
						if Vector2(p.x - e.x, p.z - e.z).length() < 0.05:
							on = maxf(on, p.y)
				rests.append(Vector3(e.x, on + under * 0.1, e.z))   # (it presses in)
		var arm: Vector3 = spot.call("UpperArm.R")
		var upper := arm.distance_to(spot.call("LowerArm.R"))
		var fore := (spot.call("LowerArm.R") as Vector3).distance_to(spot.call("Wrist.R"))
		var c := (bones[head] as Transform3D) * chin
		for elbow in rests:
			var wrist := c - _chin_hand(c, elbow) * top
			var off := Vector2(arm.distance_to(elbow) - upper, wrist.distance_to(elbow) - fore).length() + 0.01 * nod
			if off < least:
				least = off
				best = {"bend": bend, "nod": nod, "elbow": elbow, "chin": chin, "top": top, "thick": thick, "off": off}
	if OS.get_cmdline_user_args().has("--test-home"):
		print("[home] chin on the hand: ", best)
	return best


## How deep the hand's points on bone `b` are in the thing (m, < 0 = clear). `x` = the bone in the wrist's space,
## `into` = the hand's frame (m) -> the thing.
func _deep(h: String, b: int, x: Transform3D, axes: Basis, into: Transform3D, food: FoodShape) -> float:
	var most := -INF
	var m := into * Transform3D(axes.inverse().scaled(Vector3.ONE * HAND * _k), Vector3.ZERO) * x
	for v: Vector3 in _hand_mesh(h).get(b, PackedVector3Array()):
		most = maxf(most, food.depth(m * v))
	return most


## Fits the hand round a thing: `turn` = the hand's frame() as it takes it, `thing` = the thing's basis then,
## `at` = the spot of it (its own space) that goes to the middle of the grip. Returns [the thing in the hand's
## frame, a grip for aim()]: the palm against it, every finger closed joint by joint until it touches.
func fit(h: String, turn: Basis, thing: Basis, at: Vector3, food: FoodShape) -> Array:
	var axes := _axes(h)
	var along := grip(h, WRAP, false).x
	var wrist := sk.find_bone("Wrist." + h)
	var rel := turn.inverse() * thing
	# The palm just clear of it (the fingers' first bones are inside the palm on this rig).
	var palm := {wrist: Transform3D()}
	for f: String in FINGERS:
		var b := sk.find_bone("%s1.%s" % [f, h])
		palm[b] = _neutral[b]
	var out := 0.0
	var held := Transform3D()
	while out < 0.12:
		held = Transform3D(rel, Vector3(0, along, out) - rel * at)
		var most := -INF
		for b: int in palm:
			most = maxf(most, _deep(h, b, palm[b], axes, held.affine_inverse(), food))
		if most < -0.001:
			break
		out += 0.002
	var into := held.affine_inverse()
	var curl := {}
	for f: String in FINGERS:
		curl[sk.find_bone("%s1.%s" % [f, h])] = Quaternion.IDENTITY
		_close(h, f, Quaternion.IDENTITY, axes, into, food, curl)
	# The thumb: turned at its root whichever way lets its tip lie on the thing.
	var best := INF
	for i in range(-4, 5):
		for j in range(-4, 5):
			var root_turn := Quaternion(Vector3.RIGHT, i * 0.2) * Quaternion(Vector3.BACK, j * 0.2)
			var c := {}
			var gap := _close(h, "Thumb", root_turn, axes, into, food, c)
			var score := gap * 12.0 + root_turn.get_angle() * 0.12
			if not c.is_empty() and score < best:
				best = score
				curl.merge(c, true)
	return [held, curl]


## Closes one finger on the thing, root first; returns how far from it it ends up (and no curl if it is in it).
func _close(h: String, f: String, root_turn: Quaternion, axes: Basis, into: Transform3D, food: FoodShape, curl: Dictionary) -> float:
	var bones: Array[int] = []
	var q: Array[Quaternion] = []
	var thumb := f == "Thumb"
	for i in 3:
		bones.append(sk.find_bone("%s%d.%s" % [f, i + (1 if thumb else 2), h]))
		q.append(root_turn if i == 0 else Quaternion.IDENTITY)
	var from := Transform3D() if thumb else _neutral[sk.find_bone("%s1.%s" % [f, h])]
	var touch := func() -> float:
		var x := from
		var most := -INF
		for i in 3:
			x = x * _neutral[bones[i]]
			x.basis = x.basis * Basis(q[i])
			most = maxf(most, _deep(h, bones[i], x, axes, into, food))
		return most
	if not thumb:   # in its way even when straight: bent back
		var a := 0.0
		while float(touch.call()) > -0.0005 and a < 0.5:
			a += 0.04
			q[0] = Quaternion(Vector3.RIGHT, a)
	elif float(touch.call()) > -0.0005:
		return 1.0
	for i in range(1 if thumb else 0, 3):
		var was := q[i]
		var a := 0.0
		while a < (0.7 if thumb else 1.35):
			a += 0.04
			q[i] = was * Quaternion(Vector3.RIGHT, -a)
			if float(touch.call()) > -0.0005:
				q[i] = was * Quaternion(Vector3.RIGHT, -(a - 0.04))
				break
	for i in 3:
		curl[bones[i]] = q[i]
	return absf(float(touch.call()))


## The deepest any point of the hand, as drawn, is in the thing (m; tests).
func poke(h: String, thing: Node3D, food: FoodShape) -> float:
	var most := -INF
	var parts := _hand_mesh(h)
	for b: int in parts:
		var m := thing.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_pose(b)
		for v: Vector3 in parts[b]:
			most = maxf(most, food.depth(m * v))
	return most


## The wrist that puts `thing` in the hand's grip (grip()), `out` metres further out of the palm.
func wrist_for(thing: Vector3, fingers: Vector3, palm: Vector3, g: Vector2, out := 0.0) -> Vector3:
	var f := fingers.normalized()
	var p := (palm - f * f.dot(palm)).normalized()
	return thing - f * g.x - p * (g.y + out)


## The wrist as it is drawn (after the IK), in the room.
func wrist_now(h: String, room: Node3D) -> Vector3:
	return room.to_local((drawn[h] as Node3D).global_position)
