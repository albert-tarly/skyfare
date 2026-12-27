class_name HandAim
extends SkeletonModifier3D
## Hands resting on something (owner, 2026-12-12: palm down, fingers forward): after the arm IK this
## turns each listed wrist to a set direction in skeleton space, blended by its weight. The fingers keep
## their own curl (they hang off the wrist).

var aims := {}   # bone index -> [Basis (skeleton space, unscaled), weight 0..1]
var curls := {}  # finger bone index -> radians of extra curl (+ closes the hand), or [its pose rotation, weight]
var pulls := {}  # bone index -> its place in its parent's space moves by this (a fist's palm is shorter than an open hand's)
var rolls := {}  # wrist bone index -> [share 0..1 of the hand's turn about the forearm that the forearm takes, the wrist's neutral pose in it]
var bends := {}  # wrist bone index -> the most (rad) its hand may point away from the forearm
var debug := "--acting-debug" in OS.get_cmdline_user_args()
var targets := {}   # bone index -> the arm's IK target (debug: how far the wrist misses it)

func _process_modification() -> void:
	var sk := get_skeleton()
	if not sk:
		return
	for b: int in pulls:
		sk.set_bone_pose_position(b, sk.get_bone_rest(b).origin + (pulls[b] as Vector3))
	for b: int in curls:
		var q := sk.get_bone_pose_rotation(b)
		if curls[b] is Array:   # (whatever the animation does with the fingers)
			sk.set_bone_pose_rotation(b, q.slerp(curls[b][0], float(curls[b][1])))
		else:
			sk.set_bone_pose_rotation(b, q * Quaternion(Vector3.RIGHT, -float(curls[b])))
	for b: int in aims:
		var a: Array = aims[b]
		var w := float(a[1])
		if w <= 0.001:
			continue
		var g := sk.get_bone_global_pose(b)
		if rolls.has(b) and float(rolls[b][0]) > 0.001:
			_roll_forearm(sk, b, a[0], w)
			g = sk.get_bone_global_pose(b)
		var want := Basis((a[0] as Basis).get_rotation_quaternion()).scaled(g.basis.get_scale())
		if bends.has(b):   # (the arm swings faster than the hand turns: for a moment the wrist folded right over)
			var along := sk.get_bone_global_pose(sk.get_bone_parent(b)).basis.y.normalized()
			var fingers := want.y.normalized()
			var over := fingers.angle_to(along) - float(bends[b])
			if over > 0.0 and fingers.cross(along).length() > 0.001:
				want = Basis(fingers.cross(along).normalized(), over) * want
		var q := g.basis.get_rotation_quaternion().slerp(want.get_rotation_quaternion(), w)
		sk.set_bone_global_pose(b, Transform3D(Basis(q).scaled(g.basis.get_scale()), g.origin))
		if debug and Engine.get_physics_frames() % 30 == 0:
			var after := sk.get_bone_global_pose(b)
			if targets.has(b):
				print("[aim] ", sk.get_bone_name(b), " misses its target by ", snappedf(((sk.global_transform * g).origin
					- (targets[b] as Node3D).global_position).length(), 0.001), " m")
			print("[aim] ", sk.get_bone_name(b), " scale before ", g.basis.get_scale().snapped(Vector3.ONE * 0.001),
				" after ", sk.get_bone_global_pose(b).basis.get_scale().snapped(Vector3.ONE * 0.001),
				" arm ", sk.get_bone_global_pose(sk.get_bone_parent(b)).basis.get_scale().snapped(Vector3.ONE * 0.001))
			print("[aim] ", sk.get_bone_name(b), " before y ", g.basis.y.normalized().snapped(Vector3.ONE * 0.01),
				" want y ", want.y.normalized().snapped(Vector3.ONE * 0.01), " after y ", after.basis.y.normalized().snapped(Vector3.ONE * 0.01),
				" fingers ", (sk.get_bone_global_pose(sk.find_bone("Middle1." + sk.get_bone_name(b).get_slice(".", 1))).origin - after.origin).normalized().snapped(Vector3.ONE * 0.01))


## A real hand turns over with the whole forearm. The arm IK leaves the forearm as it is, so all of the turn sat in the
## wrist and the cuff looked wrung (owner, 2026-12-27): the forearm rolls about its own length, the wrist stays in place.
func _roll_forearm(sk: Skeleton3D, wrist: int, aim: Basis, w: float) -> void:
	var arm := sk.get_bone_parent(wrist)
	var turn := hand_twist(sk, wrist, aim, rolls[wrist][1])
	if debug and Engine.get_physics_frames() % 30 == 0:
		print("[twist] ", sk.get_bone_name(wrist), " ", roundi(rad_to_deg(turn)), " deg, the wrist keeps ", roundi(rad_to_deg(turn * (1.0 - float(rolls[wrist][0]) * w))))
	sk.set_bone_pose_rotation(arm, sk.get_bone_pose_rotation(arm) * Quaternion(Vector3.UP, turn * float(rolls[wrist][0]) * w))


## How far (rad) the hand aimed at `aim` is turned about the forearm, from its neutral place `rest` in it.
static func hand_twist(sk: Skeleton3D, wrist: int, aim: Basis, rest: Quaternion) -> float:
	var fore := sk.get_bone_global_pose(sk.get_bone_parent(wrist)).basis.get_rotation_quaternion()
	var d := fore.inverse() * aim.get_rotation_quaternion() * rest.inverse()
	return wrapf(2.0 * atan2(d.y, d.w), -PI, PI)


## The wrist basis (skeleton space) that points the fingers along `f` with the palm facing `palm`. `n` = the
## wrist's neutral basis (meta "neutral_globals").
static func hand_basis(p: Node3D, n: Basis, h: String, f: Vector3, palm: Vector3) -> Basis:
	# The palm is the side the fingers curl towards (_shape_hand turns them about their local x by -curl,
	# which swings the tips to the finger bone's -z), read from this model's own middle finger in the
	# neutral pose. (An older rule guessed it from the wrist's axes: the body models differ, and on some
	# the hands ended up palm up, fingers in the air.)
	n = n.orthonormalized()
	var neutral: Array = p.get_meta("neutral_globals", [])
	var sk := Models._skeleton(p)
	var mid := sk.find_bone("Middle1." + h) if sk else -1
	var palm_g := -(neutral[mid] as Transform3D).basis.z.normalized() if mid >= 0 and mid < neutral.size() else -n.x
	var y_l := Vector3.UP                                  # the wrist bone runs along the hand
	var p_l := n.inverse() * palm_g
	p_l = (p_l - y_l * y_l.dot(p_l)).normalized()
	var from := Basis(y_l.cross(p_l), y_l, p_l)            # columns: side, along, palm (wrist's own axes)
	f = f.normalized()
	var to_p := (palm - f * f.dot(palm)).normalized()
	var to := Basis(f.cross(to_p), f, to_p)
	return to * from.inverse()
