extends SceneTree
## What each part of the city's picture costs on this graphics card: one thing switched off at a time, in turns, the middle value.
##   & $g --path . --resolution 1920x1080 --script res://tools/gfx_cost.gd -- --new-game --spawn-y=1500 --test-slot=23 [--only=walls,sonar] [--view=lanes|roofs|near]
##   `--only=res85,res77,fsr77,fsr67` = the city drawn at 85 / 77 / 67 % and scaled up (fsr = AMD's sharper way); `--photos=<folder>` = a picture of each
## [cost] <thing off>  graphics ms, saved ms. Run it with nothing else going (no game, no video encoding).

const VIEWS := {"lanes": [Vector3(385, 1500, 35), Vector3(1385, 1490, 35)], "roofs": [Vector3(385, 1905, 35), Vector3(560, 1770, 120)],
		"near": [Vector3(385, 1500, 35), Vector3(440, 1500, 0)]}
const ALL := ["-", "walls", "sonar", "words", "far", "shadow", "msaa", "glow", "traffic", "split2", "near250", "msaa2"]

var _view := "lanes"
var _photos := ""
var _only: PackedStringArray = ALL
var _city: Node
var _main: Node


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = ("-," + a.get_slice("=", 1)).split(",")
		elif a.begins_with("--view="):
			_view = a.get_slice("=", 1)
		elif a.begins_with("--photos="):
			_photos = a.get_slice("=", 1)
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _wait(5)
	var car: Node3D = _main.get("_car")
	car.set("scripted", true)
	car.visible = false
	for c in _main.get_children():
		if c.has_method("build_all_now"):
			_city = c
	var cam := Camera3D.new()
	cam.far = 4000.0
	cam.fov = 68.0
	root.add_child(cam)
	car.global_position = VIEWS[_view][0]
	_city.call("build_all_now")
	cam.look_at_from_position(VIEWS[_view][0], VIEWS[_view][1])
	cam.make_current()
	await _wait(60)
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var got := {}
	for what in _only:
		got[what] = [[], []]
	for turn in 5:
		for what: String in _only:
			_off(what, true)
			await _wait(5)
			for i in 14:
				await process_frame
				cam.make_current()
				if turn > 0:
					got[what][0].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
					got[what][1].append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
			if turn == 0 and _photos:
				root.get_texture().get_image().save_png("%s/%s_%s.png" % [_photos, _view, what.replace("-", "full")])
			_off(what, false)
	var full := _mid(got["-"][0])
	print("[cost] %s: %d draw calls, %.2f M triangles" % [_view, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
	for what: String in _only:
		var g := _mid(got[what][0])
		print("[cost] %-6s %-9s graphics %.2f ms (saves %.2f)  sending it %.2f ms" % [_view, what, g, full - g, _mid(got[what][1])])
	quit()


func _mid(a: Array) -> float:
	a.sort()
	return a[a.size() / 2]


var _kept := {}

func _off(what: String, off: bool) -> void:
	var mats: Array = (_city.get("_materials") as Dictionary).values() if _city.get("_materials") is Dictionary else []
	for i in 5:
		mats.append(_city.call("material", i))
	if what.begins_with("res") or what.begins_with("fsr"):
		root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if off and what.begins_with("fsr") else Viewport.SCALING_3D_MODE_BILINEAR
		root.scaling_3d_scale = what.substr(3).to_float() / 100.0 if off else 1.0
		return
	match what:
		"walls":
			for i in 5:
				(_city.call("material", i) as ShaderMaterial).set_shader_parameter("force_style", -2 if off else -1)
		"sonar":
			for m: Material in mats:
				if off:
					_kept[m] = m.next_pass if m.next_pass else _kept.get(m)
					m.next_pass = null
				else:
					m.next_pass = _kept.get(m)
		"words":
			for l in get_nodes_in_group("neon_sign"):
				(l as Node3D).visible = not off
		"far":
			(_city.get("_far") as Node3D).visible = not off
		"shadow":
			for l in root.find_children("*", "DirectionalLight3D", true, false):
				(l as DirectionalLight3D).shadow_enabled = not off
		"split2":   # two shadow pictures instead of four
			for l in root.find_children("*", "DirectionalLight3D", true, false):
				(l as DirectionalLight3D).directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if off else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		"near250":   # shadows half as far
			for l in root.find_children("*", "DirectionalLight3D", true, false):
				(l as DirectionalLight3D).directional_shadow_max_distance = 250.0 if off else 500.0
		"msaa2":
			root.msaa_3d = Viewport.MSAA_2X if off else Viewport.MSAA_4X
		"msaa":
			root.msaa_3d = Viewport.MSAA_DISABLED if off else Viewport.MSAA_4X
		"glow":
			root.world_3d.environment.glow_enabled = not off
		"traffic":
			for c in _main.get_children():
				if c.get_script() and (c.get_script() as Script).resource_path.ends_with("traffic.gd"):
					c.set("visible", not off)
