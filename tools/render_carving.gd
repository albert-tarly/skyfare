extends SceneTree
## The taxi's scratched partition glass on many cars (scripts/glass_marks.gd): the mirror's picture and the hello close-up.
##   & $g --path . --script res://tools/render_carving.gd -- --new-game --spawn-y=1435 --quality=low --no-warm-up --test-slot=23
##     [--lang=uk] [--cars=8] [--from=0] [--out=<folder>]     (cars take turns: a man, a woman, a couple; `--faces` prints where faces are on the glass)
##   `--sheet` = every tag in three languages, every drawing and scratch on one picture instead -> sheet.png (720p window)
const PLATES := ["HAIL YES", "SMOG DOG", "CLOUD 9", "OWE 600", "FOG OFF", "SKY HI", "CAB SAV", "UP N UP", "LIFT ME", "TIP ME", "IN DEBT", "NO BRAKES",
	"BRB SMOG", "FLY GUY", "AIR HEAD", "R U LOST", "2 HIGH", "WAS NEW", "KM-4471", "TX-0932", "BD-7715", "VH-2060", "PR-3128", "SZ-9004"]


func _arg(key: String, or_else: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return or_else


func _initialize() -> void:
	var out := _arg("out", ProjectSettings.globalize_path("res://export/carving"))
	DirAccess.make_dir_recursive_absolute(out)
	if "--sheet" in OS.get_cmdline_user_args():
		await _sheet(out)
		quit()
		return
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(3.0).timeout
	var car: Node3D
	var mirror: Node
	for c in main.get_children():
		if c.has_method("set_plate"):
			car = c
		if c.get("_cam") is Camera3D and c.get("_viewport") is SubViewport:
			mirror = c
	var vp: SubViewport = mirror.get("_viewport")
	vp.size = Vector2i(1080, 360)
	var fx: GDScript = load("res://scripts/car_fx.gd")   # (by path: a tool that names it doesn't compile)
	var cam := Camera3D.new()
	cam.near = 0.02
	cam.fov = 68.0
	cam.cull_mask = 0xFFFFF & ~int(fx.LAYERS_OUTSIDE) & ~int(fx.LAYER_DRIVER)
	(car.call("body") as Node3D).add_child(cam)
	var first := int(_arg("from", "0"))
	for i in range(first, first + int(_arg("cars", "8"))):
		car.call("set_plate", PLATES[i % PLATES.size()])
		var who := i % 3
		var two := who == 2
		var looks: Array = [2, 7, 5]
		car.set("passenger_type", "COUPLE" if two else "WORKER")
		car.set("passenger2_look", load("res://scripts/models.gd").call("make_look", 6, 0, 1) if two else -1)
		var shirt := Color(0.3 + 0.02 * i, 0.4, 0.6)
		load("res://scripts/models.gd").get("shirt_looks")[shirt.to_html()] = load("res://scripts/models.gd").call("make_look", looks[who], i % 5, i % 4)
		car.call("set_passenger", true, shirt)
		var from := Vector3(0.0, 0.4, -0.12) if two else Vector3(-0.12, 0.42, 0.0)
		var to := Vector3(0.02, 0.06, 0.92) if two else Vector3(0.28, 0.1, 0.95)
		cam.transform = Transform3D(Basis.looking_at(to - from), from)
		await create_timer(0.7).timeout
		if "--faces" in OS.get_cmdline_user_args():
			_faces(car, mirror.get("_cam"), cam)
		await RenderingServer.frame_post_draw
		var pic := vp.get_texture().get_image()
		pic.flip_x()
		pic.save_png("%s/mirror_%02d.png" % [out, i])
		cam.current = true
		for c in main.get_children():
			if c is CanvasLayer:
				c.visible = false
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/hello_%02d.png" % [out, i])
		cam.current = false
	quit()


## Head and chin of each passenger as seen through the glass, in glass space (GlassMarks.FACES).
func _faces(car: Node3D, mirror_cam: Camera3D, hello: Camera3D) -> void:
	var body: Node3D = car.call("body")
	var glass: Node3D = body.find_children("*", "GlassCarving", true, false)[0]
	for n in 2:
		var p: Node3D = car.call("passenger_part", n)
		if p == null:
			continue
		var sk: Skeleton3D = p.find_children("*", "Skeleton3D", true, false)[0]
		var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin
		for c: Array in [["mirror", mirror_cam], ["hello", hello]]:
			var a := glass.to_local((c[1] as Camera3D).global_position)
			var line := ""
			for up: float in [0.0, 0.17]:
				var b := glass.to_local(head + body.global_basis.y * up)
				var q := a.lerp(b, a.z / (a.z - b.z))
				line += " (%.2f, %.2f)" % [q.x, q.y]
			print("[faces] person %d, %s: neck, crown%s" % [n, c[0], line])


func _sheet(out: String) -> void:
	var marks: GDScript = load("res://scripts/glass_marks.gd")
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.36
	cam.position = Vector3(0, 0, 1)
	root.add_child(cam)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.13, 0.22)
	root.add_child(env)
	var glass: MeshInstance3D = load("res://scripts/glass_carving.gd").new()
	root.add_child(glass)
	await create_timer(0.5).timeout   # (it carves its own first)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in marks.WORDS:
		for l in 3:
			var word := str(TranslationServer.get_translation_object(["en", "uk", "ru"][l]).get_message("CAB_CARVING_%d" % (i + 1)))
			glass.call("_word", st, word, Vector2(-0.95 + l * 0.46, 0.62 - i * 0.082), 0.0, 0.05)
	var n := 0
	for id: String in marks.DRAWINGS:
		var d: Array = marks.DRAWINGS[id]
		for s: Array in d[0]:
			glass.call("_twice", st, s, Transform2D(0.0, Vector2(-float(d[1]) * 0.5, -0.5)), Vector2(0.38 + (n % 5) * 0.17, 0.58 - (n / 5) * 0.16), 0.0, 0.1, 0.6)
		n += 1
	n = 0
	for id: String in marks.SCRATCHES:
		for s: Array in marks.SCRATCHES[id][0]:
			var line := PackedVector2Array()
			for k in range(0, s.size(), 2):
				line.append(Vector2(0.5 + (n % 2) * 0.42, 0.06 - (n / 2) * 0.15) + Vector2(s[k], s[k + 1]) * 0.8)
			glass.call("_stroke", st, line, 0.0009, 0.6)
		n += 1
	glass.mesh = st.commit()
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/sheet.png")
