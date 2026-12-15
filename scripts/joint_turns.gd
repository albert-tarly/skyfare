class_name JointTurns
extends SkeletonModifier3D
## Extra turns on top of a finished pose (after the arm IK and HandAim): per bone, degrees about the body's
## own axes (raise = about the forward axis, swing = about the side axis, turn = about the vertical) and a
## twist along the bone itself. Parents first, so an arm turned at the shoulder carries its hand along.
## Used by the joint slider window (ActingDemo `--acting-joints`) and for poses tuned there.

const ORDER := ["Shoulder.L", "UpperArm.L", "LowerArm.L", "Wrist.L", "Shoulder.R", "UpperArm.R", "LowerArm.R", "Wrist.R"]
var turns := {}   # bone name -> Vector4(raise, swing, turn, twist) in degrees
var pose := {}    # bone name -> local rotation (Quaternion) this arm moves to, joint by joint, before the turns
var pose_w := 0.0   # 0 = the arm as the IK left it, 1 = `pose`
var w := 1.0


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if not sk:
		return
	if pose_w > 0.0:
		for bn: String in pose:
			var b := sk.find_bone(bn)
			if b >= 0:
				var from := sk.get_bone_pose_rotation(b)
				sk.set_bone_pose_rotation(b, _roll_to(from, pose[bn], pose_w) if bn.begins_with("Wrist")
					else from.slerp(pose[bn], pose_w))
	if w > 0.001:
		_apply(sk, turns)


## A wrist on its way to `to`: the bend takes the short way, the roll about the forearm always goes the same
## way round (palm down -> palm to the face, thumb up and out). The short way is nearly half a turn, so a
## plain slerp picked the other side: the palm turned outwards and flipped over (owner, 2026-12-15).
func _roll_to(from: Quaternion, to: Quaternion, u: float) -> Quaternion:
	var a := 2.0 * atan2(from.y, from.w)
	var roll := fposmod(2.0 * atan2(to.y, to.w) - a, TAU)
	var bend_from := from * Quaternion(Vector3.UP, -a)
	var bend_to := to * Quaternion(Vector3.UP, -2.0 * atan2(to.y, to.w))
	return (bend_from.slerp(bend_to, u) * Quaternion(Vector3.UP, a + roll * u)).normalized()


func _apply(sk: Skeleton3D, set_: Dictionary) -> void:
	for bn: String in ORDER:
		if not set_.has(bn):
			continue
		var t: Vector4 = set_[bn] * w
		if t == Vector4.ZERO:
			continue
		var b := sk.find_bone(bn)
		if b < 0:
			continue
		# skeleton space: +Z forward, +X her left, +Y up
		var r := Quaternion(Vector3.BACK, deg_to_rad(t.x)) * Quaternion(Vector3.RIGHT, deg_to_rad(t.y)) \
			* Quaternion(Vector3.UP, deg_to_rad(t.z))
		var g := sk.get_bone_global_pose(b).basis.get_rotation_quaternion()
		var pb := sk.get_bone_parent(b)
		var pq := sk.get_bone_global_pose(pb).basis.get_rotation_quaternion() if pb >= 0 else Quaternion.IDENTITY
		var ng := r * g * Quaternion(Vector3.UP, deg_to_rad(t.w))
		sk.set_bone_pose_rotation(b, (pq.inverse() * ng).normalized())
