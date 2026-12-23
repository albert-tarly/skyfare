extends Node
## `--door-lean` with `--pax-acting=<TYPE> --acting-parts=NONE`: how upright they are opening the car door (owner 2026-12-22:
## nobody leans to the handle, they walk until it is within the arm's reach). From the stairs' end to the open door:
## "[lean] <s since the stairs' end> p<0|1> door <0..1> back <deg off upright> body <deg, feet to neck> hand <cm from the
## palm to the handle> hips <x z> feet <x z> (car space)". Then it quits.

var refs := {}
var _poses := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().process_frame.connect(_check)


func _keep(sk: Skeleton3D) -> void:
	var t: Array[Transform3D] = []
	for b in sk.get_bone_count():
		t.append(sk.get_bone_global_pose(b))
	_poses[sk.get_instance_id()] = t


func _check() -> void:
	var cut: Node = refs.cutscenes
	var times: Dictionary = cut.get("_times")
	if not bool(cut.get("busy")) or str(cut.get("_kind")) != "stairs" or not bool(cut.get("_boarding")) or not times.has("open"):
		return
	var at := float(cut.get("_t")) - float(times.open)
	var door: Node3D = cut.get("_door")
	if at < -0.4 or not door:
		if at >= -0.6:
			_hook(cut)
		return
	var body: Node3D = (refs.car as Node3D).call("body")
	var inv := body.global_transform.affine_inverse()
	var handle := TaxiDoors.grip(door, 0.12, 0.03, 0.1)
	for i in 2:
		var p: Variant = cut.get("_person" if i == 0 else "_person2")
		if not is_instance_valid(p) or not (p as Node3D).is_visible_in_tree():
			continue
		var sk: Skeleton3D = Models._skeleton(p)
		var pose: Array = _poses.get(sk.get_instance_id(), [])
		if pose.is_empty():
			_hook(cut)
			continue
		var b := func(n: String) -> Vector3: return sk.global_transform * (pose[sk.find_bone(n)] as Transform3D).origin
		var hips: Vector3 = (b.call("UpperLeg.L") + b.call("UpperLeg.R")) * 0.5
		var neck: Vector3 = b.call("Neck")
		var feet: Vector3 = (b.call("Foot.L") + b.call("Foot.R")) * 0.5
		var hand := INF
		for h: String in ["L", "R"]:
			hand = minf(hand, (b.call("Middle1." + h) as Vector3).distance_to(handle))
		var hc := inv * hips
		var fc := inv * feet
		print("[lean] %+.2f p%d door %.2f back %.0f body %.0f hand %.0f hips %.2f %.2f feet %.2f %.2f" % [at, i, float(door.get_meta("amount", -1.0)) if door.has_meta("amount") else door.rotation.y,
			rad_to_deg((neck - hips).angle_to(Vector3.UP)), rad_to_deg((neck - feet).angle_to(Vector3.UP)), hand * 100.0, absf(hc.x), hc.z, absf(fc.x), fc.z])
	if at > float(times.sit) - float(times.open):
		var hc := inv * handle
		print("[lean] handle ", hc, " shoulder/arm see log")
		get_tree().quit()


func _hook(cut: Node) -> void:
	for n in ["_person", "_person2"]:
		var p: Variant = cut.get(n)
		if is_instance_valid(p):
			var sk: Skeleton3D = Models._skeleton(p)
			if not _poses.has(sk.get_instance_id()):
				_poses[sk.get_instance_id()] = []
				sk.skeleton_updated.connect(_keep.bind(sk))
