extends SceneTree
## Talking faces for the review page:  & $g --path . --script res://tools/render_talk.gd -- --lang=en [--clip=<name>,<name>]
##   -> export/acting/talk/frames/<lang>_<name>_0000.jpg (front + three quarters, 30 a second); python tools/make_talk_page.py joins them with the sound.

const OUT := "res://export/acting/talk/frames"
const S := 480
const FPS := 30.0
## name, take, look [model, skin, hair, outfit, style], anger, lipstick
const CLIPS := [
	["exec", "pax_exec_board_1_m", [2, 0, 0, 3, Models.STYLE_EXEC], 0.0, ""],
	["vip", "pax_vip_board_1_f", [7, 1, 0, 0, Models.STYLE_VIP], 0.0, "a3182b"],
	["worker", "pax_worker_board_1_m", [5, 0, 0, 0, 0], 0.0, ""],
	["elder_man", "pax_elder_board_2_m", [0, 1, 3, 3, Models.STYLE_ELDER], 0.0, ""],
	["elder_woman", "pax_elder_board_3_f", [6, 5, 3, 3, Models.STYLE_ELDER], 0.0, ""],
	["partier", "pax_partier_talk1_1_to_m_m", [4, 5, 1, 0, 0], 0.0, ""],
	["tourist", "pax_tourist_board_1_f", [6, 6, 1, 0, 0], 0.0, ""],
	["streamer", "pax_streamer_board_1_f", [9, 0, 0, 0, 0], 0.0, "8c1f3f"],
	["driver_calm", "self_smog_in_1_m", [1, 3, 1, 0, 0], 0.0, ""],
	["driver_rage_man", "driver_rage_1_m", [0, 0, 0, 0, 0], 0.8, ""],
	["driver_rage_woman", "driver_rage_7_f", [8, 5, 1, 0, 0], 0.8, ""],
	["driver_yawn", "driver_yawn_m", [3, 2, 2, 0, 0], 0.0, ""],
	["cop", "cop_rights_3", [2, 4, 1, 0, 0], 0.0, ""],
]
var _vps: Array[SubViewport] = []
var _cams: Array[Camera3D] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _run() -> void:
	var lang := "en"
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			lang = a.get_slice("=", 1)
		if a.begins_with("--clip="):
			only = a.get_slice("=", 1).split(",")
	for i in 2:
		var vp := SubViewport.new()
		vp.size = Vector2i(S, S)
		if i == 0:
			vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		if i == 1:
			vp.world_3d = _vps[0].find_world_3d()
		var cam := Camera3D.new()
		cam.fov = 19.0
		vp.add_child(cam)
		_vps.append(vp)
		_cams.append(cam)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.47, 0.52)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.66)
	_vps[0].add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 150, 0)
	_vps[0].add_child(sun)
	for c: Array in CLIPS:
		if only.is_empty() or c[0] in only:
			await _film(lang, c)
	print("[talk] done ", lang)
	quit()


func _film(lang: String, c: Array) -> void:
	var l: Array = c[2]
	var p := Models.person(Models.make_look(l[0], l[1], l[2], l[3], l[4]), "Idle")
	p.scale = Vector3.ONE
	_vps[0].add_child(p)
	Models.pose(p, 0.0)
	Mouth.wear(p, Color(c[4]) if c[4] != "" else Color(0, 0, 0, 0))
	Mouth.set_shape(p, {})
	for k in 3:
		await process_frame
	var at := (p.get_meta("mouth") as Node3D).global_transform * Vector3(0.0, Mouth.AT.y + 0.03, 0.1)
	for i in 2:
		_cams[i].look_at_from_position(at + [Vector3(0, 0, -0.85), Vector3(0.55, 0.0, -0.65)][i], at)
	var take := "%s/%s" % [lang, c[1]]
	var secs: float = (load("res://assets/audio/voice/%s.mp3" % take) as AudioStream).get_length() + 0.2
	for f in ceili(secs * FPS):
		var t := f / FPS
		var w := LipTrack.at_furious(take, t, c[3]) if float(c[3]) > 0.0 else LipTrack.at(take, t)
		Mouth.set_shape(p, w)
		Models.pose(p, 0.0, 0.0, 0.0, "Idle_Neutral", 0.0, Vector2.ZERO, 0.0,
			{"Head": Basis.from_euler(Vector3(0.025 * sin(t * 2.3) + 0.02 * sin(t * 5.1), 0.05 * sin(t * 1.3), 0.02 * sin(t * 1.7)))})
		await process_frame
		await RenderingServer.frame_post_draw
		var sheet := Image.create(S * 2, S, false, Image.FORMAT_RGB8)
		for i in 2:
			var im := _vps[i].get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(im, Rect2i(0, 0, S, S), Vector2i(S * i, 0))
		sheet.save_jpg("%s/%s_%s_%04d.jpg" % [OUT, lang, c[0], f], 0.9)
	p.queue_free()
	await process_frame
