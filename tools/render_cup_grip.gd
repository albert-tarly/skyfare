extends SceneTree
## The Exec's coffee cup in the hand as held on the stairs (Cutscenes._cup_hold + _give_cup), every Exec body,
## close up from several sides, side by side.
##   & $g --path . --script res://tools/render_cup_grip.gd   -> export/acting/cup/<sex>_<model>_<view>.png + cup_grips.png

const OUT := "res://export/acting/cup"
const SIZE := 420
const VIEWS := [["front", Vector3(0.15, 0.15, -1)], ["outer side", Vector3(1, 0.15, -0.1)],
	["inner side", Vector3(-1, 0.2, -0.25)], ["back", Vector3(0.35, 0.3, 1)], ["above", Vector3(0.1, 1, -0.45)]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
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
		sun.light_energy = 0.8
		vp.add_child(sun)
	var lens := Camera3D.new()
	lens.fov = 24.0
	lens.near = 0.05
	vp.add_child(lens)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var looks := {}   # model -> [sex, look]
	for i in 60:
		for f in [false, true]:
			var look := Passengers.look(rng, "EXEC", f)
			looks[int(Models.look_parts(look).model)] = ["f" if f else "m", look]
	var models := looks.keys()
	models.sort_custom(func(a: int, b: int) -> bool: return str(looks[a][0]) + str(a) > str(looks[b][0]) + str(b))
	var sheet := Image.create(SIZE * VIEWS.size(), SIZE * models.size(), false, Image.FORMAT_RGB8)
	var cs: Node3D = load("res://scripts/cutscenes.gd").new()   # (never in the tree: only its cup code)
	for row in models.size():
		var sex: String = looks[models[row]][0]
		var p := Models.person(int(looks[models[row]][1]), "Idle")
		p.scale = Vector3.ONE * Models.size_of(p)
		vp.add_child(p)
		cs.set("_person", p)
		Models.hold_local(p, "phone", cs.call("_cup_hold", sex == "f"))
		for i in 5:
			await process_frame
		Models.pose(p, 0.0, 0.0, 1.0)
		cs.call("_give_cup", p, "R")
		var cup: Node3D = cs.get("_cup")
		cs.remove_child(cup)
		vp.add_child(cup)
		for i in 5:
			await process_frame
		cs.call("_carry_frame")
		var mid := cup.global_position + Vector3.UP * PaxProps.CUP_H * 0.45
		print("[cup] row %d: %s model %d, size %.2f, cup at %s" % [row, sex, models[row], p.scale.x, mid])
		for v in VIEWS.size():
			var dir := (VIEWS[v][1] as Vector3).normalized()
			lens.look_at_from_position(mid + dir * 0.85, mid, Vector3.UP)
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.save_png("%s/%s_%d_%s.png" % [OUT, sex, models[row], str(VIEWS[v][0]).replace(" ", "_")])
			sheet.blit_rect(img, Rect2i(0, 0, SIZE, SIZE), Vector2i(v * SIZE, row * SIZE))
		p.queue_free()
		cup.queue_free()
		cs.set("_cup", null)
	sheet.save_png(OUT + "/cup_grips.png")
	cs.free()
	quit()
