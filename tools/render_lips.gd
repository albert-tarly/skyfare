extends SceneTree
## Photos of the lips (scripts/mouth.gd), no car:  & $g --path . --script res://tools/render_lips.gd -- [--only=faces|skins|types|shapes]
##   -> export/acting/lips/<name>.jpg (front + three quarters); then python tools/make_lips_page.py -> export/acting/lips.html

const OUT := "res://export/acting/lips"
const S := 420
var _vp: SubViewport
var _cam: Camera3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
	_vp = SubViewport.new()
	_vp.size = Vector2i(S, S)
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.47, 0.52)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.66)
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 150, 0)
	_vp.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 20.0
	_vp.add_child(_cam)
	if only in ["", "faces"]:
		for i in Models.PEOPLE.size():
			await _shot("face_%02d" % i, i)
	if only in ["", "skins"]:
		for k in range(1, Models.SKINS.size()):
			await _shot("skin_m_%d" % k, Models.make_look(0, k, 1))
			await _shot("skin_f_%d" % k, Models.make_look(7, k, 1))
		for i in Models.PEOPLE.size():   # every face in a dark tone: nose and lips beside its moustache, goatee, ring
			await _shot("dark_%02d" % i, Models.make_look(i, 5 + i % 2, 1))
	if only in ["", "types"]:
		for t: Array in [["elder_m", 0, 1, 3, Models.STYLE_ELDER], ["elder_f", 6, 2, 3, Models.STYLE_ELDER], ["elder_m2", 0, 5, 3, Models.STYLE_ELDER],
				["elder_f2", 6, 5, 3, Models.STYLE_ELDER], ["shady_m", 1, 3, 0, Models.STYLE_HOOD], ["shady_f", 6, 0, 0, Models.STYLE_HOOD],
				["android_m", 4, 2, 0, Models.STYLE_ANDROID], ["android_f", 9, 4, 0, Models.STYLE_ANDROID], ["vip_f", 7, 1, 0, Models.STYLE_VIP]]:
			await _shot("type_" + str(t[0]), Models.make_look(int(t[1]), int(t[2]), int(t[3]), 3, int(t[4])))
		var n := 0
		for hex: String in Mouth.LIPSTICKS:
			await _shot("stick_%d" % n, Models.make_look(8 if n % 2 else 7, [1, 5, 3, 2][n], 1), {}, Color(hex))
			n += 1
	if only == "brows":   # raised brows on every face (not on the page)
		for i in Models.PEOPLE.size():
			await _shot("brows_%02d" % i, i, {"up": 1.0})
		await _shot("brows_11", Models.make_look(0, 1, 3, 3, Models.STYLE_ELDER), {"up": 1.0})
	if only in ["", "shapes"]:
		for who: Array in [["m", 0], ["f", 7], ["w", 5], ["dm", Models.make_look(0, 5, 1)], ["df", Models.make_look(7, 6, 1)], ["dw", Models.make_look(5, 5, 1)]]:
			await _shot("shape_%s_rest" % who[0], int(who[1]))
			for s: String in Mouth.SHAPES:
				await _shot("shape_%s_%s" % [who[0], s], int(who[1]), {s: 1.0})
	print("[lips] done")
	quit()


func _shot(name: String, look: int, shape := {}, paint := Color(0, 0, 0, 0)) -> void:
	var p := Models.person(look, "Idle")
	p.scale = Vector3.ONE
	_vp.add_child(p)
	Models.pose(p, 0.0)
	Mouth.wear(p, paint)
	Mouth.set_shape(p, shape)
	for k in 3:
		await process_frame
	var head := p.global_transform * (p.get_meta("head") as Transform3D)
	var at := (p.get_meta("mouth") as Node3D).global_transform * Vector3(0.0, Mouth.AT.y + 0.03, 0.1) if p.get_meta("mouth") else head.origin
	var sheet := Image.create(S * 2, S, false, Image.FORMAT_RGB8)
	for i in 2:
		_cam.look_at_from_position(at + [Vector3(0, 0, -0.85), Vector3(0.55, 0.0, -0.65)][i], at)
		for k in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var im := _vp.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(im, Rect2i(0, 0, S, S), Vector2i(S * i, 0))
	sheet.save_jpg("%s/%s.jpg" % [OUT, name], 0.92)
	p.queue_free()
	await process_frame
