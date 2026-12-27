extends Node3D
## One seated passenger alone on a plain bench, acting one of their lines, from four sides at once: for hands on the knees and
## thighs (owner 2026-12-26: the Old-Timer's "these old knees").
##   & $g --path . res://tools/render_lap.tscn -- [--type=ELDER] [--line=BOARD_1] [--model=0] [--len=5.5] [--fps=10] [--shots=1.8,2.4] --out=<folder>
## -> <folder>/<type>_<line>_<model>_<cs>.jpg (2 x 2: the front, above, their left, their right), all of it or the --shots; and "[lap] <s> <L|R>
## wrist <cm> knuckles <cm> tips <cm> | knee <cm> | elbow out <cm> wrist bend <deg>": how far over the cloth each is (below 0: in it),
## how far short of the kneecap the fingertips are, how far the elbow stands off the line shoulder - wrist sideways. Page: tools/make_lap_page.py
@warning_ignore("unused_signal")
signal crashed(strength: float)   # (PaxActing connects to the car's)

const VIEWS := [Vector3(0.05, 0.4, -1), Vector3(0, 1, -0.28), Vector3(-1, 0.3, -0.45), Vector3(1, 0.3, -0.45)]
var person: Node3D
var act: PaxActing
var type := "ELDER"
var line := "BOARD_1"
var model := 0
var length := 5.5
var fps := 10
var shots: Array = []
var out := ""
var views: Array[SubViewport] = []
var pose_now: Array[Transform3D] = []


func passenger_part(_i: int) -> Node3D:
	return person


func bench() -> Node3D:
	return null


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		match a.get_slice("=", 0):
			"--type": type = v
			"--line": line = v
			"--model": model = v.to_int()
			"--len": length = v.to_float()
			"--fps": fps = v.to_int()
			"--out": out = v
			"--shots": shots = Array(v.split(",", false)).map(func(s: String) -> float: return s.to_float())
	Engine.max_fps = 0
	get_viewport().disable_3d = true
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.65, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.76)
	add_child(env)
	for r in [Vector3(-55, -35, 0), Vector3(-10, 150, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = r
		sun.light_energy = 0.8
		sun.shadow_enabled = r.y < 0.0
		add_child(sun)
	var car: GDScript = load("res://scripts/car.gd")
	var style: int = Passengers.TYPES[type].get("style", 0)
	var look := Models.make_look(model, 1 if model < 6 else 2, 3 if type == "ELDER" else 0, 3 if model < 6 else 5, style)
	person = Models.person(look, "Idle")
	person.scale = Vector3.ONE * float(car.PASSENGER_SCALE) * Models.size_of(person)
	person.set_meta("knees", car.SEAT_KNEES)
	person.position = car.seat_for(type)
	add_child(person)
	act = PaxActing.new(person, type, 1.0, self)
	person.add_child(act)
	Models.pose(person, 1.0, 0.0, 0.3, "Idle_Neutral", car.PASSENGER_RECLINE)
	var sk := Models._skeleton(person)
	sk.skeleton_updated.connect(func() -> void:
		pose_now.clear()
		for b in sk.get_bone_count():
			pose_now.append(sk.get_bone_global_pose(b)))
	var at := person.position + Vector3(0.0, 0.62, -0.18)
	for d: Vector3 in VIEWS:
		var vp := SubViewport.new()
		vp.size = Vector2i(480, 400)
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
		var lens := Camera3D.new()
		lens.fov = 26.0
		vp.add_child(lens)
		lens.look_at_from_position(at + d.normalized() * 2.1, at)
		views.append(vp)
	_run.call_deferred()


func _run() -> void:
	RideTalk.now = {}
	for i in 90:   # (settled as the ride left them)
		await _step(1.0 / 60.0)
	RideTalk.now = {"who": "pax", "key": "PAX_%s_%s_TO_M" % [type, line]}
	RideTalk.now_len = length
	var t := 0.0
	var n := 0
	while t < length + 1.6:
		RideTalk.now_t = t
		if t >= length and not RideTalk.now.is_empty():
			RideTalk.now = {}
		await _step(1.0 / 60.0)
		t += 1.0 / 60.0
		var due := t * fps >= n if shots.is_empty() else not shots.is_empty() and n < shots.size() and t >= float(shots[n])
		if due:
			n += 1
			_measure(t)
			await _photo(t)
	get_tree().quit()


## Time goes on by `dt`, whatever the frame took.
func _step(dt: float) -> void:
	act.pose(Vector2.ZERO, dt)
	await get_tree().process_frame


func _photo(t: float) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	for vp in views:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var s := views[0].size
	var all := Image.create(s.x * 2, s.y * 2, false, Image.FORMAT_RGB8)
	for i in 4:
		var img := views[i].get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		all.blit_rect(img, Rect2i(Vector2i.ZERO, s), Vector2i((i % 2) * s.x, floori(i / 2.0) * s.y))
	all.save_jpg("%s/%s_%s_%d_%04d.jpg" % [out, type, line, model, roundi(t * 100.0)], 0.85)


func _measure(t: float) -> void:
	var sk := Models._skeleton(person)
	if pose_now.is_empty():
		return
	var at := func(bone: String) -> Vector3: return sk.global_transform * pose_now[sk.find_bone(bone)].origin
	var tris := _legs(sk)
	for h: String in ["L", "R"]:
		var leg: Vector3 = ((at.call("LowerLeg." + h) as Vector3) - (at.call("UpperLeg." + h) as Vector3)).normalized()
		var up := (Vector3.UP - leg * leg.y).normalized()
		var over := func(p: Vector3) -> float:   # cm above the cloth, square to the thigh
			var top := -INF
			for i in range(0, tris.size(), 3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(p + up * 0.3, -up, tris[i], tris[i + 1], tris[i + 2])
				if hit != null:
					top = maxf(top, ((hit as Vector3) - p).dot(up))
			return -top * 100.0 if top > -INF else NAN
		var tip := Vector3.ZERO
		var knuckles := Vector3.ZERO
		for f: String in ["Index", "Middle", "Ring"]:
			knuckles += at.call(f + "2." + h) / 3.0
			tip += (at.call(f + "4." + h) as Vector3) * (1.0 / 3.0)
		var wrist: Vector3 = at.call("Wrist." + h)
		var elbow: Vector3 = at.call("LowerArm." + h)
		var shoulder: Vector3 = at.call("UpperArm." + h)
		var s := -1.0 if h == "L" else 1.0
		print("[lap] %.2f %s wrist %.1f knuckles %.1f tips %.1f | knee %.1f | elbow out %.1f wrist bend %.0f" % [t, h, over.call(wrist), over.call(knuckles), over.call(tip),
			(tip.z - (at.call("LowerLeg." + h) as Vector3).z) * 100.0, (elbow.x - (shoulder.x + wrist.x) * 0.5) * s * 100.0,
			rad_to_deg((wrist - elbow).angle_to(knuckles - wrist))])


## The legs' triangles as they are drawn now (world).
func _legs(sk: Skeleton3D) -> PackedVector3Array:
	var found := PackedVector3Array()
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if not mi.skin or not mi.mesh or not mi.visible:
			continue
		var binds: Array[Transform3D] = []
		var leg: Array[bool] = []
		for i in mi.skin.get_bind_count():
			var nm := str(mi.skin.get_bind_name(i))
			var b := sk.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(i)
			binds.append(sk.global_transform * pose_now[b] * mi.skin.get_bind_pose(i))
			leg.append(sk.get_bone_name(b).begins_with("UpperLeg") or sk.get_bone_name(b).begins_with("LowerLeg"))
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			if arr.is_empty() or arr[Mesh.ARRAY_BONES] == null:
				continue
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bi := PackedInt32Array(arr[Mesh.ARRAY_BONES])
			var ws := PackedFloat32Array(arr[Mesh.ARRAY_WEIGHTS])
			var per := floori(float(bi.size()) / maxi(vs.size(), 1))
			var moved := PackedVector3Array()
			var is_leg: Array[bool] = []
			for i in vs.size():
				var p := Vector3.ZERO
				var share := 0.0
				for k in per:
					var w := ws[i * per + k]
					if w > 0.0:
						p += binds[bi[i * per + k]] * vs[i] * w
						share += w if leg[bi[i * per + k]] else 0.0
				moved.append(p)
				is_leg.append(share > 0.5)
			var idx := PackedInt32Array(arr[Mesh.ARRAY_INDEX]) if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
			for i in range(0, idx.size(), 3):
				if is_leg[idx[i]] and is_leg[idx[i + 1]] and is_leg[idx[i + 2]]:
					for k in 3:
						found.append(moved[idx[i + k]])
	return found
