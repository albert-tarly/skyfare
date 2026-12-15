extends SceneTree
## The VIP's picking hand alone: the left hand of a passenger body posed into the "glove" pinch with
## several index bends / thumb curls, photographed close up from four sides, plus the thumb-index tip gap.
## Output: export/acting/pinch/<variant>_<view>.png and export/acting/pinch.html (one row per variant).
## Needs a window (not --headless):
##   & $g --path . --script res://tools/render_pinch.gd [-- --pinch-model=7]
## Sliders to try the bends by hand (live view, gap + thumb angle, Copy puts the values on the clipboard):
##   & $g --path . --script res://tools/render_pinch.gd -- --pinch-tune

const OUT := "res://export/acting/pinch"
const SIZE := Vector2i(360, 360)
const CURL := 0.45   # PaxActing HAND_SHAPES "glove"
const SHARE := {"Index": 1.15, "Middle": 0.7, "Ring": 0.6, "Pinky": 0.5}   # PaxActing FINGER_CURL "glove"
const TIP_SEG := 0.9   # PaxActing GLOVE_TIP_SEG
## [name, finger bend sign (-1 = the other way round on this hand), extra index bend per joint (rad),
## thumb curl factor (x CURL on Thumb2/3)]
const VARIANTS := [
	["now", 1.0, 0.0, 1.3],
	["reversed", -1.0, 0.0, 1.3],
	["reversed index+0.3", -1.0, 0.3, 1.3], ["reversed index+0.6", -1.0, 0.6, 1.3], ["reversed index+0.9", -1.0, 0.9, 1.3],
	["reversed thumb 0.5", -1.0, 0.3, 0.5], ["reversed thumb -1.3", -1.0, 0.3, -1.3],
]
const VIEWS := ["back", "palm", "thumb side", "pinky side", "close: from the fingertips", "close: thumb side 3/4"]

var _vp: SubViewport
var _cam: Camera3D
var _person: Node3D
var _sk: Skeleton3D
var _rows := []
var _lift := -1
var _lift_bone := -1
var _lift_q := Quaternion.IDENTITY


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.57, 0.62)
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.2
	_vp.add_child(sun)
	var back := DirectionalLight3D.new()
	back.rotation_degrees = Vector3(-20, 150, 0)
	back.light_energy = 0.6
	_vp.add_child(back)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.near = 0.01
	_vp.add_child(_cam)
	var model := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pinch-model="):
			model = int(a.get_slice("=", 1))
	_person = Models.person(Models.make_look(model, 2, 0))
	_vp.add_child(_person)
	var ap := _person.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		ap.stop()
	_sk = Models._skeleton(_person)
	# the drawn pose = the bone pose here: Models' modifiers (the 0.77 hand scale) run after the pose and
	# get_bone_global_pose doesn't see them, which put every measured tip a quarter of a hand too far out.
	# The scale is even, so shapes and angles stay the same (gaps x 0.77 in the game).
	for m in _sk.get_children():
		if m is SkeletonModifier3D:
			(m as SkeletonModifier3D).active = false
	_run.call_deferred()


func _at(bn: String) -> Vector3:
	var b := _sk.find_bone(bn)
	return _sk.global_transform * _sk.get_bone_global_pose(b).origin


func _tip(base: String) -> Vector3:   # "Index" -> past the last joint, as PaxActing measures it
	var p4 := _at(base + "4.L")
	return p4 + (p4 - _at(base + "3.L")) * TIP_SEG


func _pose(sgn: float, index_extra: float, thumb: float, t1 := Vector3.ZERO, knuckle := 0.0, roll := 0.0, others := 0.0, thumb_tip := INF) -> void:
	_sk.reset_bone_poses()
	if _lift >= 0:   # the arm raised out of the dress, into clear space
		_sk.set_bone_pose_rotation(_lift_bone, _sk.get_bone_rest(_lift_bone).basis.get_rotation_quaternion() * _lift_q)
	for f: String in SHARE:
		for i in [1, 2, 3]:
			var b := _sk.find_bone("%s%d.L" % [f, i])
			if b < 0:
				continue
			var c := CURL * (0.8 if i == 1 else 1.0) * float(SHARE[f]) + ((index_extra + (knuckle if i == 1 else 0.0)) if f == "Index" else others)
			_sk.set_bone_pose_rotation(b, _sk.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, c * sgn))
	var b1 := _sk.find_bone("Thumb1.L")
	if t1 != Vector3.ZERO or roll != 0.0:   # roll = about the thumb's own length (the bone's y), after the turn
		var q1 := Quaternion(t1.normalized(), t1.length()) if t1 != Vector3.ZERO else Quaternion.IDENTITY
		_sk.set_bone_pose_rotation(b1, _sk.get_bone_rest(b1).basis.get_rotation_quaternion() * q1 * Quaternion(Vector3.UP, roll))
	for i in [2, 3]:
		var b := _sk.find_bone("Thumb%d.L" % i)
		if b >= 0:
			var tc := thumb if i == 2 or thumb_tip == INF else thumb_tip
			_sk.set_bone_pose_rotation(b, _sk.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, CURL * tc))
	_sk.force_update_all_bone_transforms()


const THUMB_MAX := 40.0   # degrees between the thumb (base -> tip) and the hand (wrist -> knuckles)


func _thumb_angle() -> float:
	var t3 := _at("Thumb3.L")
	var tip := t3 + (t3 - _at("Thumb2.L")) * 0.8
	var along := (_at("Middle1.L") - _at("Wrist.L")).normalized()
	return rad_to_deg((tip - _at("Thumb1.L")).normalized().angle_to(along))


## Red "nails" on the last segment of the thumb and the index: the bone's local +z side (the fingers curl
## towards -z on this hand), so the owner can see which way each nail faces.
var _nails := {}
var _nail_axes := {}   # "Thumb"/"Index" -> nail side in the last bone's local frame


## Red nails painted on the skin: the triangles of the drawn body that hang on the last bone of the thumb /
## index (weight >= NAIL_W) and face the nail side (rest normal . nail axis >= NAIL_FACE), copied, pushed out
## half a millimetre and skinned to the same bones, so they bend and roll with the finger.
const NAIL_W := 0.5
const NAIL_FACE := 0.35


func _paint_skin_nails() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.05, 0.08)
	mat.roughness = 0.3
	for mi: MeshInstance3D in _person.find_children("*", "MeshInstance3D", true, false):
		if not mi.skin or not mi.mesh:
			continue
		var want := {}   # bind index -> nail axis in rest (mesh) space
		for bi in mi.skin.get_bind_count():
			var nm := str(mi.skin.get_bind_name(bi))
			if nm == "" and mi.skin.get_bind_bone(bi) >= 0:
				nm = _sk.get_bone_name(mi.skin.get_bind_bone(bi))
			for f in ["Thumb", "Index"]:
				if nm == ("Thumb3.L" if f == "Thumb" else "Index3.L") or (f == "Index" and nm == "Index4.L"):
					var rest := mi.skin.get_bind_pose(bi).affine_inverse()   # the bone's rest frame in mesh space
					want[bi] = (rest.basis * (_nail_axes[f] as Vector3)).normalized()
		if want.is_empty():
			continue
		var out := ArrayMesh.new()
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			if bo.is_empty() or nrm.is_empty():
				continue
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if idx.is_empty():
				idx.resize(v.size())
				for i in v.size():
					idx[i] = i
			var per := bo.size() / v.size()
			var ok := PackedByteArray()
			ok.resize(v.size())
			for i in v.size():
				for j in per:
					var b := bo[i * per + j]
					if want.has(b) and we[i * per + j] >= NAIL_W and nrm[i].dot(want[b]) >= NAIL_FACE:
						ok[i] = 1
			var nv := PackedVector3Array()
			var nn := PackedVector3Array()
			var nb := PackedInt32Array()
			var nw := PackedFloat32Array()
			var ni := PackedInt32Array()
			var remap := {}
			for t in range(0, idx.size(), 3):
				if not (ok[idx[t]] and ok[idx[t + 1]] and ok[idx[t + 2]]):
					continue
				for k in 3:
					var i := idx[t + k]
					if not remap.has(i):
						remap[i] = nv.size()
						nv.append(v[i] + nrm[i] * 0.0005)
						nn.append(nrm[i])
						for j in per:
							nb.append(bo[i * per + j])
							nw.append(we[i * per + j])
					ni.append(remap[i])
			if ni.is_empty():
				continue
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = nv
			a[Mesh.ARRAY_NORMAL] = nn
			a[Mesh.ARRAY_BONES] = nb
			a[Mesh.ARRAY_WEIGHTS] = nw
			a[Mesh.ARRAY_INDEX] = ni
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
		if out.get_surface_count() == 0:
			continue
		var n := MeshInstance3D.new()
		n.mesh = out
		n.skin = mi.skin
		n.material_override = mat
		n.transform = mi.transform
		mi.get_parent().add_child(n)
		n.skeleton = n.get_path_to(mi.get_node(mi.skeleton))
		print("[pinch] painted nails on %s: %d triangles" % [mi.name, out.surface_get_array_index_len(0) / 3])


## From the resting hand: flex the finger (inwards, the way the pinch curls it) and see which way its tip
## moves = the pad side; the nail is the other side. Stored in the last bone's frame.
func _find_nail_axes() -> void:
	for f in ["Thumb", "Index"]:
		var last := "Thumb3.L" if f == "Thumb" else "Index3.L"
		_pose(-1.0, 0.0, 0.0)
		var t0 := _at(last)
		var tip0 := _at("Index4.L") if f == "Index" else t0 + (t0 - _at("Thumb2.L")) * 0.8
		var b := _sk.find_bone(last)
		var basis0 := (_sk.global_transform * _sk.get_bone_global_pose(b)).basis
		if f == "Index":
			_pose(-1.0, 0.4, 0.0)
		else:
			_pose(-1.0, 0.0, -1.3)   # (-1.3 tucked the thumb under the palm: flexion)
		var t1 := _at(last)
		var tip1 := _at("Index4.L") if f == "Index" else t1 + (t1 - _at("Thumb2.L")) * 0.8
		var pad := (tip1 - tip0) - (t1 - t0)   # the tip's own move
		_nail_axes[f] = (basis0.inverse() * -pad).normalized()
		print("[pinch] nail axis %s %s" % [f, _nail_axes[f]])
const NAIL_LIFT := 0.012   # m off the bone to the nail-side skin (full-size hand)


func _paint_nails() -> void:
	for f in ["Thumb", "Index"]:
		if not _nails.has(f):
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.014, 0.02, 0.003)
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.85, 0.05, 0.08)
			m.roughness = 0.3
			bm.material = m
			mi.mesh = bm
			_vp.add_child(mi)
			_nails[f] = mi
		var last := "Thumb3.L" if f == "Thumb" else "Index3.L"
		var b := _sk.find_bone(last)
		var g := _sk.global_transform * _sk.get_bone_global_pose(b)
		var a := g.origin
		var tip := _at("Index4.L") if f == "Index" else a + (a - _at("Thumb2.L")) * 0.8
		if not _nails.has(f + "dot"):   # where the tool takes the tip to be
			var d := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.004
			sm.height = 0.008
			var dm := StandardMaterial3D.new()
			dm.albedo_color = Color(0.1, 0.5, 1.0)
			dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dm.no_depth_test = true
			sm.material = dm
			d.mesh = sm
			_vp.add_child(d)
			_nails[f + "dot"] = d
		(_nails[f + "dot"] as MeshInstance3D).global_position = _tip("Index") if f == "Index" else tip
		var y := (tip - a).normalized()
		# the nail side, fixed in the bone's own frame (found once from the resting hand: _nail_axes)
		var z: Vector3 = g.basis * (_nail_axes.get(f, Vector3.BACK) as Vector3)
		z = (z - y * z.dot(y)).normalized()
		var x := y.cross(z).normalized()
		(_nails[f] as MeshInstance3D).global_transform = Transform3D(Basis(x, y, z), a.lerp(tip, 0.62) + z * NAIL_LIFT)


func _gap() -> float:
	var t3 := _at("Thumb3.L")
	return _tip("Index").distance_to(t3 + (t3 - _at("Thumb2.L")) * 0.8)


func _run() -> void:
	await process_frame
	# find the upper-arm turn that lifts the hand highest (out of the dress)
	_lift_bone = _sk.find_bone("UpperArm.L")
	var best := -INF
	for ax in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
		_sk.reset_bone_poses()
		var q := Quaternion(ax, 1.2)
		_sk.set_bone_pose_rotation(_lift_bone, _sk.get_bone_rest(_lift_bone).basis.get_rotation_quaternion() * q)
		_sk.force_update_all_bone_transforms()
		var y := _at("Wrist.L").y
		if y > best:
			best = y
			_lift_q = q
	_lift = 1
	# Row 2 of the forward-thumb search (owner's pick: most relaxed), the thumb rolled about its length
	# (owner: its nail faced down; wanted 3/4 in; then "rotated the wrong way": the other way round). Per roll the
	# thumb's curl and base turn are re-tuned near row 2 for the smallest gap, thumb still forward (<= 45 deg).
	var list: Array = []
	_find_nail_axes()
	_paint_skin_nails()
	if "--pinch-tune" in OS.get_cmdline_user_args():
		_tune_ui()
		return
	for roll in [0.0, -0.3, -0.6, -0.9, -1.2, -1.5]:
		var top := [INF]
		for tf in [-2.2, -1.6, -1.0, -0.4, 0.2]:
			for dx in [-0.4, 0.0, 0.4]:
				for dy in [-0.4, 0.0, 0.4]:
					for dz in [-0.4, 0.0, 0.4]:
						var t1 := Vector3(0.4 + dx, -0.8 + dy, 0.4 + dz)
						_pose(-1.0, 0.3, tf, t1, -0.4, roll)
						if _thumb_angle() > 45.0:
							continue
						var g := _gap()
						if g < float(top[0]):
							top = [g, tf, t1]
		if top.size() > 1:
			list.append(["thumb roll %+.1f (thumb %.1f base %s)" % [roll, top[1], top[2]], -1.0, 0.3, top[1], top[2], -0.4, roll])
	for v: Array in list:
		_pose(float(v[1]), float(v[2]), float(v[3]), v[4] if v.size() > 4 else Vector3.ZERO, float(v[5]) if v.size() > 5 else 0.0, float(v[6]) if v.size() > 6 else 0.0)
		await process_frame
		var w := _at("Wrist.L")
		var along := (_at("Middle1.L") - w).normalized()
		var across := (_at("Index1.L") - _at("Pinky1.L")).normalized()   # towards the thumb side
		var normal := along.cross(across).normalized()
		var it := _tip("Index")
		var t3 := _at("Thumb3.L")
		var tt := t3 + (t3 - _at("Thumb2.L")) * 0.8
		var gap := it.distance_to(tt) / _person.global_basis.get_scale().x
		var centre := w.lerp((it + tt) * 0.5, 0.6)   # between the wrist and the pinch
		var files := []
		var pinch := (it + tt) * 0.5
		for k in VIEWS.size():
			var dir: Vector3 = [normal, -normal, across, -across, along, (across + normal * 0.6).normalized()][k]
			var c := centre if k < 4 else pinch
			_cam.global_position = c + (dir * 0.95 + along * 0.15).normalized() * (0.55 if k < 4 else 0.2)
			_cam.look_at(c, along if absf(dir.dot(Vector3.UP)) > 0.9 else Vector3.UP)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var name := "%s_%d.png" % [str(v[0]).replace(" ", "_").replace("+", "p"), k]
			_vp.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "/" + name))
			files.append(name)
		print("[pinch] %s gap %.3f" % [v[0], gap])
		_rows.append([v[0], gap, files])
	_page()
	quit()


func _page() -> void:
	var h := "<!DOCTYPE html><html><head><meta charset='utf-8'><title>Pinch</title><style>body{background:#1b1c22;color:#ddd;font:14px sans-serif}"
	h += "td{padding:4px;text-align:center}img{width:240px;border-radius:6px}</style></head><body><h2>VIP picking hand: thumb and index</h2><table><tr><th></th>"
	for v in VIEWS:
		h += "<th>%s</th>" % v
	h += "</tr>"
	for r: Array in _rows:
		h += "<tr><td><b>%s</b><br>tip gap %.1f cm</td>" % [r[0], float(r[1]) * 100.0]
		for f in r[2]:
			h += "<td><img src='pinch/%s'></td>" % f
		h += "</tr>"
	h += "</table></body></html>"
	var f := FileAccess.open(ProjectSettings.globalize_path("res://export/acting/pinch.html"), FileAccess.WRITE)
	f.store_string(h)
	f.close()


# --- Sliders (--pinch-tune) -------------------------------------------------------------------------------

## [key, label, min, max, start]: the start = row 2 of the forward-thumb search (owner's pick)
const TUNE := [
	["index_knuckle", "Index: knuckle bend (extra)", -1.5, 1.5, -0.4],
	["index_joints", "Index: bend of all its joints (extra)", -1.0, 1.5, 0.3],
	["others", "Middle / ring / pinky: bend (extra)", -1.0, 1.5, 0.0],
	["thumb_mid", "Thumb: middle joint bend", -3.0, 2.0, -1.6],
	["thumb_tip", "Thumb: tip joint bend", -3.0, 2.0, -1.6],
	["thumb_x", "Thumb base: turn 1", -1.6, 1.6, 0.4],
	["thumb_y", "Thumb base: turn 2", -1.6, 1.6, -0.8],
	["thumb_z", "Thumb base: turn 3", -1.6, 1.6, 0.4],
	["thumb_roll", "Thumb: roll about its length", -2.0, 2.0, 0.0],
	["cam_yaw", "Camera: around", -180.0, 180.0, 60.0],
	["cam_pitch", "Camera: up / down", -80.0, 80.0, 10.0],
	["cam_dist", "Camera: distance", 0.15, 1.0, 0.5],
]
var _val := {}
var _readout: Label
var _sliders := {}


func _tune_ui() -> void:
	root.size = Vector2i(1420, 860)
	root.title = "Pinch tuner (VIP picking hand)"
	_vp.size = Vector2i(840, 840)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(row)
	var box := SubViewportContainer.new()
	box.custom_minimum_size = Vector2(840, 840)
	row.add_child(box)
	_vp.get_parent().remove_child(_vp)
	box.add_child(_vp)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(560, 0)
	side.add_theme_constant_override("separation", 4)
	row.add_child(side)
	for t: Array in TUNE:
		_val[t[0]] = float(t[4])
		var lab := Label.new()
		side.add_child(lab)
		var sl := HSlider.new()
		sl.min_value = float(t[2])
		sl.max_value = float(t[3])
		sl.step = 1.0 if str(t[0]).begins_with("cam_") and t[0] != "cam_dist" else 0.01
		sl.value = float(t[4])
		sl.custom_minimum_size = Vector2(460, 18)
		side.add_child(sl)
		_sliders[t[0]] = [sl, lab, t[1]]
		sl.value_changed.connect(func(x: float) -> void:
			_val[t[0]] = x
			_tune_update())
	_readout = Label.new()
	_readout.add_theme_font_size_override("font_size", 18)
	side.add_child(_readout)
	var buttons := HBoxContainer.new()
	side.add_child(buttons)
	var copy := Button.new()
	copy.text = "Copy values"
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_values_text())
		print("[pinch] " + _values_text())
		copy.text = "Copied!")
	buttons.add_child(copy)
	var reset := Button.new()
	reset.text = "Reset"
	reset.pressed.connect(func() -> void:
		for t: Array in TUNE:
			(_sliders[t[0]][0] as HSlider).value = float(t[4])
		copy.text = "Copy values")
	buttons.add_child(reset)
	_tune_update()
	if "--pinch-shot" in OS.get_cmdline_user_args():   # a screenshot of the window, then quit (for checking the tool)
		for i in 6:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://export/acting/pinch_tuner.png"))
		quit()


func _values_text() -> String:
	var parts := []
	for t: Array in TUNE:
		if not str(t[0]).begins_with("cam_"):
			parts.append("%s=%.2f" % [t[0], float(_val[t[0]])])
	return "pinch " + " ".join(parts)


func _tune_update() -> void:
	var v := _val
	_pose(-1.0, float(v.index_joints), float(v.thumb_mid), Vector3(float(v.thumb_x), float(v.thumb_y), float(v.thumb_z)),
		float(v.index_knuckle), float(v.thumb_roll), float(v.others), float(v.thumb_tip))
	for k in _sliders:
		var e: Array = _sliders[k]
		(e[1] as Label).text = "%s: %s" % [e[2], ("%.0f" % float(v[k])) if str(k).begins_with("cam_") and k != "cam_dist" else ("%.2f" % float(v[k]))]
	var it := _tip("Index")
	var t3 := _at("Thumb3.L")
	var tt := t3 + (t3 - _at("Thumb2.L")) * 0.8
	var c := (it + tt) * 0.5
	var yaw := deg_to_rad(float(v.cam_yaw))
	var pitch := deg_to_rad(float(v.cam_pitch))
	var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	_cam.global_position = c + dir * float(v.cam_dist)
	_cam.look_at(c, Vector3.UP)
	var gap := it.distance_to(tt)
	_readout.text = "Thumb-index tip gap: %.1f cm (in the cab, hands at 77%%: %.1f cm)\nThumb off the hand's line: %.0f deg (relaxed hand at rest: 38)" % [
		gap * 100.0, gap * 77.0, _thumb_angle()]
