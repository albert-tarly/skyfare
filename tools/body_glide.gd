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
		print("[glide] %s %.3f p%d hips %.3f %.3f %.3f feet %.3f %.3f tilt %.0f body %.0f speed %.2f" % ["in" if boarding else "out", t, i,
			absf(hips.x), hips.y, hips.z, absf(feet.x), feet.z, off.length() * 100.0, rad_to_deg((neck - feet).angle_to(Vector3.UP)), v.length() / dt])
