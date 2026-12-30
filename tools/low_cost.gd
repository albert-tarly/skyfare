extends SceneTree
## Whole frames of the real game (taxi, mirror, traffic, HUD) at one spot, one thing changed at a time: graphics and processor ms.
##   & $g --path . --resolution 1920x1080 --script res://tools/low_cost.gd -- --new-game --quality=low --spawn-y=1500 --test-slot=23 [--only=glow,msaa] [--spot=x,y,z] [--shot=<png>]
## [low] <thing changed>  frame, graphics, processor ms (saved). Nothing else running. gfx_cost.gd = the picture alone, at High.

const ALL := ["-", "msaa", "glow", "res50", "mirror", "mirrorfar", "sonar", "traffic", "far", "words", "sky", "hud"]
var _only: PackedStringArray = ALL
var _spot := Vector3.INF
var _shot := ""
var _main: Node
var _city: Node
var _kept := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = ("-," + a.get_slice("=", 1)).split(",")
		elif a.begins_with("--spot="):
			var v := a.get_slice("=", 1).split_floats(",")
			_spot = Vector3(v[0], v[1], v[2])
		elif a.begins_with("--shot="):
			_shot = a.get_slice("=", 1)
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _wait(10)
	var car: Node3D = _main.get("_car")
	if _spot != Vector3.INF:
		car.global_position = _spot
	for c in _main.get_children():
		if c.has_method("build_all_now"):
			_city = c
	_city.call("build_all_now")
	while not load("res://scripts/warm_up.gd").finished:
		await process_frame
	await _wait(60)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var f: Node = root.get_node("FpsCounter")
	f.visible = true
	f.set_process(false)   # (no reading of its own; its frames are counted here)
	var got := {}
	for what in _only:
		got[what] = {"frame": [], "gpu": [], "cpu": []}
	var hold := car.global_position
	for turn in 5:
		for what: String in _only:
			car.global_position = hold
			_change(what, true)
			await _wait(8)
			f.call("restart")
			var t := Time.get_ticks_usec()
			await _wait(30)
			f.set("_time", (Time.get_ticks_usec() - t) / 1e6)
			var s: Dictionary = f.call("sum_up")
			for k in ["frame", "gpu", "cpu"]:
				got[what][k].append(s[k])
			_change(what, false)
			await _wait(2)
	var m := {}
	for what in _only:
		m[what] = {}
		for k in ["frame", "gpu", "cpu"]:
			var a: Array = got[what][k]
			a.sort()
			m[what][k] = a[a.size() / 2]
	print("[low] at %s, %d draw calls, %.2f M triangles" % [hold, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
	for what in _only:
		print("[low] %-10s frame %5.1f  graphics %5.2f (%+.2f)  processor %5.2f (%+.2f)" % [what, m[what].frame,
				m[what].gpu, m[what].gpu - m["-"].gpu, m[what].cpu, m[what].cpu - m["-"].cpu])
	if _shot:   # a picture of each
		f.set_process(true)
		for what in _only:
			_change(what, true)
			await _wait(12)
			root.get_texture().get_image().save_png(_shot.replace(".png", "_%s.png" % what.replace("-", "now")))
			_change(what, false)
	quit()


func _find(file: String) -> Node:
	for c in _main.get_children():
		if c.get_script() and (c.get_script() as Script).resource_path.ends_with(file):
			return c
	return null


func _change(what: String, on: bool) -> void:
	match what:
		"msaa":
			_flip(root, "msaa_3d", Viewport.MSAA_DISABLED, on)
		"glow":
			_flip(root.world_3d.environment, "glow_enabled", false, on)
		"fxaa":
			_flip(root, "screen_space_aa", Viewport.SCREEN_SPACE_AA_FXAA, on)
		"fsr":
			_flip(root, "scaling_3d_mode", Viewport.SCALING_3D_MODE_FSR, on)
		"both", "both60":
			_flip(root, "screen_space_aa", Viewport.SCREEN_SPACE_AA_FXAA, on)
			_flip(root, "scaling_3d_mode", Viewport.SCALING_3D_MODE_FSR, on)
			_flip(root, "scaling_3d_scale", 0.6 if what == "both60" else 0.5, on)
		"plain":   # (the setting that comes with Low for players; --quality=low alone leaves the walls)
			for i in 5:
				(_city.call("material", i) as ShaderMaterial).set_shader_parameter("force_style", -2 if on else -1)
		"res50":
			_flip(root, "scaling_3d_scale", 0.5, on)
		"mirror":
			_flip(_find("rear_view.gd").get("_viewport"), "render_target_update_mode", SubViewport.UPDATE_DISABLED, on)
		"mirrorfar":
			_flip(_find("rear_view.gd").get("_cam"), "far", 400.0, on)
		"far":
			_find("city_streamer.gd").get("_far").set_process(not on)
			_flip(_find("city_streamer.gd").get("_far"), "visible", false, on)
		"traffic":
			_flip(_find("traffic.gd"), "visible", false, on)
			_find("traffic.gd").set_physics_process(not on)
		"words":
			for l in get_nodes_in_group("neon_sign"):
				(l as Node3D).visible = not on
		"sky":
			_find("atmosphere.gd").set_process(not on)
		"hud":
			for n in ["hud.gd", "phone.gd"]:
				_flip(_find(n), "visible", false, on)
		"sonar":
			var mats: Array = (_city.get("_materials") as Dictionary).values()
			for i in 5:
				mats.append(_city.call("material", i))
			for m: Material in mats:
				if m:
					_flip(m, "next_pass", null, on)


func _flip(o: Object, prop: String, value: Variant, on: bool) -> void:
	var key := [o.get_instance_id(), prop]
	if on:
		_kept[key] = o.get(prop)
		o.set(prop, value)
	else:
		o.set(prop, _kept[key])
