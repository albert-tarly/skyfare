extends SceneTree
## Studio for the driver's punch (scripts/driver_punch.gd): the game's own mirror, and the same motion without the car from
## four sides, every 1/30 s. All of it, and the page: powershell -File tools/punch_studio.ps1
##   -- --new-game --auto-traits --mirror=small|wide --only=m|f  (with --fixed-fps 30) -> export/acting/punch/<m|f>_<small|wide>/NNN.jpg
##      + <m|f>.json: where the hit is for this body, frame by frame (rear_view.gd _punch_spot, in the person's space)
##   -- [--only=m|f]  -> export/acting/punch/<m|f>/NNN.jpg, with the hit from that .json. Frame N is t = N / 30 - 0.1 s everywhere.

const OUT := "res://export/acting/punch"
const S := Vector2i(480, 420)
## The camera from the shoulders (person space).
const VIEWS := [Vector3(0.15, 0.1, -2.4), Vector3(2.4, 0.1, -0.15), Vector3(1.6, -0.1, -1.7), Vector3(0.7, 0.5, 2.3)]
const FPS := 30.0


const BODIES := {"m": 0, "f": 7}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mirror="):
			_mirror.call_deferred(a.get_slice("=", 1))
			return
	_run.call_deferred()


func _arg(key: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.get_slice("=", 1)
	return ""


func _spot(list: Array, f: int) -> Vector3:
	var s: Array = list[clampi(f - 4, 0, list.size() - 1)]
	return Vector3(s[0], s[1], s[2])


func _count() -> int:
	return int((float((load("res://scripts/driver_punch.gd") as GDScript).get_script_constant_map()["LEN"]) + 0.2) * FPS)


## The game itself, only the mirror's picture kept (sharper than on screen).
func _mirror(size: String) -> void:
	var who := _arg("--only")
	var dir := "%s/%s_%s" % [OUT, who, size]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	load("res://scripts/career.gd").set("look", int(BODIES[who]))
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	for i in 90:
		await process_frame
	var m: Node = null
	for n in root.find_children("*", "CanvasLayer", true, false):
		if n.has_method("punch") and n.has_method("_place_driver"):
			m = n
	m.set("mode", 1 if size == "wide" else 0)
	m.call("_apply_mode")
	var vp: SubViewport = m.get("_viewport")
	vp.size = Vector2i(1920, 324) if size == "wide" else Vector2i(1620, 540)
	vp.msaa_3d = Viewport.MSAA_4X
	await process_frame
	var last := _count() - 1
	var spots := []
	for f in last + 1:
		await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image()
		im.flip_x()
		im.convert(Image.FORMAT_RGB8)
		im.save_jpg("%s/%03d.jpg" % [dir, f], 0.9)
		if f in [3, 4, 18, last]:
			print("[punch] ", who, " ", size, " frame ", f, " t ", m.get("_punch_t"))
		if f == 3:   # (t = 0 here, 1/30 in the next picture)
			m.call("punch")
		if f >= 4 and size == "small":
			var sp: Vector3 = (m.get("_punch") as RefCounted).get("spot")
			spots.append([sp.x, sp.y, sp.z, (m.get("car") as Node).get("head_turned")])
		if f == last and size == "small":
			var file := FileAccess.open("%s/%s.json" % [OUT, who], FileAccess.WRITE)
			file.store_string(JSON.stringify(spots))
			file.close()
		await process_frame
	quit()


func _run() -> void:
	var Punch: GDScript = load("res://scripts/driver_punch.gd")
	var world := World3D.new()
	var vps: Array[SubViewport] = []
	var lenses: Array[Camera3D] = []
	for v in VIEWS:
		var vp := SubViewport.new()
		vp.size = S
		vp.world_3d = world
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var lens := Camera3D.new()
		lens.fov = 26.0
		vp.add_child(lens)
		vps.append(vp)
		lenses.append(lens)
	var room := Node3D.new()
	vps[0].add_child(room)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.47, 0.52)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.66)
	room.add_child(env)
	for r in [Vector3(-40, -35, 0), Vector3(20, 140, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = r
		sun.light_energy = 0.9
		room.add_child(sun)
	var only := _arg("--only")
	for who: Array in [["m", BODIES["m"]], ["f", BODIES["f"]]]:
		if only != "" and only != who[0]:
			continue
		var dir := "%s/%s" % [OUT, who[0]]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var p: Node3D = Models.person(int(who[1]), "Idle")
		room.add_child(p)
		var sit := func(back: float, turn := 0.0) -> void: Models.pose(p, 1.0, 0.0, 0.3, "Idle_Neutral", 0.25, Vector2.ZERO, 0.0, Jolt.compose(Punch.turns(back), {"Neck": Basis(Vector3.UP, -turn * 0.45), "Head": Basis(Vector3.UP, -turn * 0.55)}))   # (as Car poses the driver)
		sit.call(0.0)
		await process_frame
		sit.call(0.0)
		var punch: RefCounted = Punch.new(p)
		var aimed: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [OUT, who[0]]))
		if aimed is Array:   # (the wrist's spot at the hit and the head's turn, in every frame from the 5th: in the mirror they also move into the picture)
			punch.set("cock_at", (load("res://scripts/rear_view.gd") as GDScript).get_script_constant_map()["PUNCH_COCK"])
		var mid: Vector3 = p.transform * (punch.call("_at", "UpperArm.R") as Vector3) + Vector3(-0.12, 0.14, -0.1)
		for i in VIEWS.size():
			lenses[i].look_at_from_position(mid + VIEWS[i], mid)
		var panel := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.7, 0.03, 0.5)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.2, 0.2, 0.25)
		box.material = mat
		panel.mesh = box
		room.add_child(panel)
		panel.position = p.transform * ((_spot(aimed, 18) if aimed is Array else punch.call("hit_spot") as Vector3) + Vector3(0.0, 0.115, -0.15))   # (its near edge ahead of the face)
		punch.call("aim_now")
		var frames := _count()
		var was := 0.0
		for f in frames:
			sit.call(Punch.lean(f / FPS - 0.1), float((aimed as Array)[clampi(f - 4, 0, (aimed as Array).size() - 1)][3]) if aimed is Array else 0.0)
			if aimed is Array:
				punch.set("spot", _spot(aimed, f))
			punch.call("pose", f / FPS - 0.1)
			for k in 3:   # (skinning and the modifiers settle)
				await process_frame
			if f in range(3, 23):   # the elbow's and the fist's height (cm), the arm's stretch
				var e: Vector3 = punch.call("elbow")
				print("[e] %s f%d elbow %.1f (%+.1f)  lean %.2f  stretch %.2f" % [who[0], f + 1, e.y * 100.0, (e.y - was) * 100.0, Punch.lean(f / FPS - 0.1), punch.get("stretch")])
				was = e.y
			var sheet := Image.create(S.x * VIEWS.size(), S.y, false, Image.FORMAT_RGB8)
			for i in vps.size():
				var im := vps[i].get_texture().get_image()
				im.convert(Image.FORMAT_RGB8)
				sheet.blit_rect(im, Rect2i(Vector2i.ZERO, S), Vector2i(S.x * i, 0))
			sheet.save_jpg("%s/%03d.jpg" % [dir, f], 0.88)
		print("[punch] ", who[0], " ", frames, " frames")
		p.queue_free()
		panel.queue_free()
		await process_frame
	quit()
