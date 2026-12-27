extends "res://tools/door_lean.gd"
## `--rail-check` with `--pax-acting=<TYPE> --acting-parts=NONE`: does the hand on the handrail lie on top of it (owner 2026-12-26)?
## Every frame somebody rides the stairs: "[rail] <in|out> <s> p<0|1> <L|R> up <cm> out <cm> tips <cm> <cm> palm <deg>":
## the knuckles above the rail's middle and across from it, the fingertips the same way (below 0 = wrapped round the far side),
## the palm's angle off straight down on the rail. (Hands further than 12 cm from it aren't on it: not listed.)
## With `--rail-photos=<folder>` in a window: photos of the hand on the way (add `--cut-cam-rail`, `--cut-cam-second`).
## All types and bodies: tools/rail_check.py.

const AT := [0.4, 0.62]      # shares of the ride the photos are taken at
var _folder := ""
var _shot := {}
var _outs := 0


func _ready() -> void:
	super()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rail-photos="):
			_folder = a.get_slice("=", 1)


func _check() -> void:
	var cut: Node = refs.cutscenes
	if not bool(cut.get("busy")) or str(cut.get("_kind")) != "stairs":
		if _outs > 5:
			get_tree().quit()
		return
	var boarding := bool(cut.get("_boarding"))
	_outs += 0 if boarding else 1
	_hook(cut)
	var times: Dictionary = cut.get("_times")
	var t := float(cut.get("_t"))
	var top: Vector3 = cut.get("_top")
	var foot: Vector3 = cut.get("_foot")
	var going := (top - foot) if boarding else (foot - top)
	var fwd := (going * Vector3(1, 0, 1)).normalized()
	var dir := "in" if boarding else "out"
	for i in 2:
		var p: Variant = cut.get("_person" if i == 0 else "_person2")
		var from := "ride" if i == 0 else "ride2"
		if not is_instance_valid(p) or not (p as Node3D).is_visible_in_tree() or not times.has(from) or t < float(times[from]):
			continue
		var sk: Skeleton3D = Models._skeleton(p)
		var pose: Array = _poses.get(sk.get_instance_id(), [])
		var share := Vector2(((p as Node3D).global_position - (foot if boarding else top)).x, ((p as Node3D).global_position - (foot if boarding else top)).z).length() / Vector2(going.x, going.z).length()
		if pose.is_empty() or share > 1.0:
			continue
		var near := INF
		var hand := ""
		for h: String in ["L", "R"]:
			var k := Vector2.INF
			var out := Vector3.ZERO
			var up := Vector3.ZERO
			var start := Vector3.ZERO
			var off: Callable
			for s: float in [1.0, -1.0]:   # (the nearer rail: the Partier rides down backwards)
				var was := [out, up, start]
				out = fwd.cross(Vector3.UP) * s
				up = going.normalized().cross(out).normalized()
				up *= signf(up.y)
				start = top + Vector3.UP * float(cut.get("RAIL_H")) + out * float(cut.get("RAIL_SIDE"))
				off = func(bone: String) -> Vector2:
					var v := sk.global_transform * (pose[sk.find_bone(bone + "." + h)] as Transform3D).origin - start
					return Vector2(v.dot(up), v.dot(out)) * 100.0
				var there: Vector2 = (off.call("Middle2") + off.call("Index2") + off.call("Ring2")) / 3.0
				if there.length() < k.length():
					k = there
				else:
					out = was[0]
					up = was[1]
					start = was[2]
			off = func(bone: String) -> Vector2:
				var v := sk.global_transform * (pose[sk.find_bone(bone + "." + h)] as Transform3D).origin - start
				return Vector2(v.dot(up), v.dot(out)) * 100.0
			if k.length() > 12.0:
				continue
			var tip: Vector2 = (off.call("Middle4") + off.call("Index4") + off.call("Ring4")) / 3.0
			var palm := -(sk.global_basis * (pose[sk.find_bone("Middle1." + h)] as Transform3D).basis.z).normalized()
			if palm.angle_to(-up) < near:   # (a bag's hand hangs close by too)
				near = palm.angle_to(-up)
				hand = h
			print("[rail] %s %.2f p%d %s up %.1f out %.1f tips %.1f %.1f palm %.0f share %.2f" % [dir, t, i, h, k.x, k.y, tip.x, tip.y, rad_to_deg(palm.angle_to(-up)), share])
		if _folder != "" and hand != "" and (i == 1) == ("--cut-cam-second" in OS.get_cmdline_user_args()):
			for n in AT.size():
				var key := "%s%d" % [dir, n]
				if share >= float(AT[n]) and not _shot.has(key):
					_shot[key] = true
					_photo(key, sk.global_transform * (pose[sk.find_bone("Middle2." + hand)] as Transform3D).origin)


func _photo(key: String, at: Vector3) -> void:
	var c := get_viewport().get_camera_3d().unproject_position(at) / get_viewport().get_visible_rect().size
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var s := int(img.get_height() * 0.42)
	img = img.get_region(Rect2i(clampi(int(c.x * img.get_width()) - s / 2, 0, img.get_width() - s), clampi(int(c.y * img.get_height()) - s / 2, 0, img.get_height() - s), s, s))
	img.resize(420, 420, Image.INTERPOLATE_LANCZOS)
	img.save_jpg("%s/%s.jpg" % [_folder, key], 0.9)
