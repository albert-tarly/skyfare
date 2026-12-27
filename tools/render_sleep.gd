extends SceneTree
## Photos of the driver asleep (Sleeper) on a plain bed, a man and a woman, from the room's camera, the side and above:
##   & $g --path . --script res://tools/render_sleep.gd [-- --models=3,9] -> export/acting/sleep.png

const TOP := 0.51
const VIEWS := [[Vector3(-8.95, 1.15, 11.35), Vector3(-10.1, 0.6, 10.5), 50.0], [Vector3(-7.2, 0.75, 10.7), Vector3(-10.1, 0.62, 10.7), 38.0],
	[Vector3(-10.0, 3.2, 10.75), Vector3(-10.1, 0.5, 10.7), 42.0]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var models := [3, 9]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--models="):
			models = Array(a.get_slice("=", 1).split(",")).map(func(s: String) -> int: return s.to_int())
	var sheet := Image.create(720 * VIEWS.size(), 405 * models.size(), false, Image.FORMAT_RGB8)
	for m in models.size():
		var vp := SubViewport.new()
		vp.size = Vector2i(720, 405)
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var room := Node3D.new()
		vp.add_child(room)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.25, 0.25, 0.28)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
		room.add_child(env)
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(-9.6, 2.2, 9.6)
		lamp.light_energy = 2.5
		lamp.shadow_enabled = true
		room.add_child(lamp)
		var grey := StandardMaterial3D.new()
		grey.albedo_color = Color(0.22, 0.26, 0.31)
		var bed := HomeProps.rounded(Vector3(0.79, 0.45, 2.14), 0.035, grey)
		bed.position = Vector3(-10.1, TOP - 0.225, 10.675)
		room.add_child(bed)
		var linen := StandardMaterial3D.new()
		linen.albedo_color = Color(0.58, 0.55, 0.47)
		var pillow := HomeProps.cushion(Vector3(0.64, 0.13, 0.42), linen, 0.009, Vector2.ZERO, Vector4(0.0, 0.0, 0.16, 0.045), 3)
		pillow.position = Vector3(-10.1, TOP - 0.004, 9.85)
		room.add_child(pillow)
		var holder := Node3D.new()
		room.add_child(holder)
		var p := Models.person(Models.make_look(models[m], 3, 4), "Idle")
		p.scale = Vector3.ONE * Models.size_of(p)
		holder.add_child(p)
		var red := StandardMaterial3D.new()
		red.albedo_color = Color(0.45, 0.17, 0.14)
		red.roughness = 0.95
		red.cull_mode = BaseMaterial3D.CULL_DISABLED
		Sleeper.lay(p, holder, TOP)
		Sleeper.shut_eyes(p, true)
		room.add_child(Sleeper.duvet(p, room, Rect2(-10.49, 9.62, 0.78, 2.12), TOP, Sleeper.waist(p, room), red))
		var cam := Camera3D.new()
		vp.add_child(cam)
		for v in VIEWS.size():
			cam.fov = VIEWS[v][2]
			cam.look_at_from_position(VIEWS[v][0], VIEWS[v][1], Vector3.UP if v < 2 else Vector3.LEFT)
			for i in 4:
				await process_frame
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(0, 0, 720, 405), Vector2i(720 * v, 405 * m))
		vp.queue_free()
	sheet.save_png("res://export/acting/sleep.png")
	quit()
