extends SceneTree
## A hand and the Tourist's camera alone: fits the fingers of each body to the camera (HomeBody.fit on CamShape) and
## photographs it from several sides. Writes the fitted grips to scripts/cam_grips.gd.
##   & $g --path . --script res://tools/render_grip.gd      -> export/acting/grip/<model>_<hand>.png

const OUT := "res://export/acting/grip"
const VIEWS := [["front", Vector3(0.25, 0.1, -1)], ["left", Vector3(-1, 0.1, -0.15)], ["right", Vector3(1, 0.15, -0.2)],
	["behind", Vector3(-0.2, 0.35, 1)], ["below", Vector3(-0.35, -1, -0.5)], ["above", Vector3(-0.3, 1, -0.4)]]
## hand -> [the fingers' way, the palm's way (camera space: lens -Z), the spot of the camera (its space) in the palm]
const TRY := {
	"L": [Vector3(0.9, 0.1, -0.42), Vector3(0.0, 1.0, 0.1), Vector3(-0.022, -0.047, -0.034)],
	"R": [Vector3(-0.2, 0.3, -1.0), Vector3(-1.0, 0.0, 0.2), Vector3(0.07, -0.005, 0.028)],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var vp := SubViewport.new()
	vp.size = Vector2i(420, 420)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.47, 0.52)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	vp.add_child(env)
	for r in [Vector3(-45, -35, 0), Vector3(30, 150, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = r
		sun.light_energy = 0.9
		vp.add_child(sun)
	var lens := Camera3D.new()
	lens.fov = 24.0
	lens.near = 0.5
	vp.add_child(lens)
	var shape := CamShape.new()
	var code := "class_name CamGrips\n## Written by tools/render_grip.gd: each body's hands round the Tourist's camera. Model -> hand -> [the camera in the\n## hand's frame (HomeBody.frame: side, fingers, palm; person units), each finger bone's turn from neutral].\nconst GRIPS := {\n"
	for model: int in [0, 3, 6]:
		code += "\t%d: {\n" % model
		for h: String in ["L", "R"]:
			var room := Node3D.new()
			vp.add_child(room)
			var p := Models.person(Models.make_look(model, 2, 0))
			room.add_child(p)
			p.position = Vector3(0, -1.0, 0)
			var body := HomeBody.new(p, room, room)
			var t: Array = TRY[h]
			var turn := HomeBody.frame(t[0], t[1])
			var g := body.fit(h, turn, Basis(), t[2], shape)
			var held: Transform3D = g[0]
			var curl: Dictionary = g[1]
			var line := {}
			for b: int in curl:
				line[body.sk.get_bone_name(b).get_slice(".", 0)] = curl[b]
			var v := func(x: Vector3) -> String: return "Vector3(%.4f, %.4f, %.4f)" % [x.x, x.y, x.z]
			code += "\t\t\"%s\": [Transform3D(%s, %s, %s, %s), {\n" % [h, v.call(held.basis.x), v.call(held.basis.y), v.call(held.basis.z), v.call(held.origin)]
			for n: String in line:
				var q: Quaternion = line[n]
				code += "\t\t\t\"%s\": Quaternion(%.4f, %.4f, %.4f, %.4f),\n" % [n, q.x, q.y, q.z, q.w]
			code += "\t\t}],\n"
			# The arm out in front, the camera as it is in the hand.
			Models.pose(p, 0.0, 0.0, 0.0, "Idle_Neutral", 0.0, Vector2.ZERO, 0.0, {})
			var s := 1.0 if h == "R" else -1.0
			body.target[h].position = Vector3(s * 0.12, 0.2, -0.42)
			body.pole[h].position = Vector3(s * 0.45, -0.3, 0.0)
			(body.ik[h] as SkeletonModifier3D).influence = 1.0
			body.yaw = 0.0
			body.aim(h, t[0], t[1], 1.0, curl)
			var cam := Tourist.Cam.new()
			room.add_child(cam)
			var deep := [0.0]
			body.carry = func() -> void:
				cam.transform = body.frame_now(h, room) * held
				deep[0] = body.poke(h, cam, shape)
			for i in 6:
				await process_frame
			print("   deepest point ", snappedf(float(deep[0]) * 1000.0, 0.1), " mm")
			var sheet := Image.create(420 * 3, 420 * 2, false, Image.FORMAT_RGB8)
			for i in VIEWS.size():
				lens.look_at_from_position(cam.position + cam.basis * (VIEWS[i][1] as Vector3).normalized() * 0.72, cam.position)
				for k in 3:
					await process_frame
				var im := vp.get_texture().get_image()
				im.convert(Image.FORMAT_RGB8)
				sheet.blit_rect(im, Rect2i(0, 0, 420, 420), Vector2i(420 * (i % 3), 420 * int(i / 3.0)))
			sheet.save_png("%s/%d_%s.png" % [OUT, model, h])
			room.queue_free()
			await process_frame
		code += "\t},\n"
	var f := FileAccess.open("res://scripts/cam_grips.gd", FileAccess.WRITE)
	f.store_string(code + "}\n")
	f.close()
	quit()
