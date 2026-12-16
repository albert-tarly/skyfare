extends SceneTree
## The Old-Timer's two bodies (ElderBody) in an empty studio, for judging the shape, posture and walk:
##   & $g --path . --script res://tools/render_elder.gd -- [--young] [--walk] [--close]
##   -> export/elder/stand_<m|f>_<front|three|side|back>.png ; --young: the plain model beside it (before / after)
##   --walk: export/elder/walk_<m|f>_<side|front>_<n>.png, one walk cycle in 12 steps and more
##   --heads: head and shoulders, the last three with the hair swinging, export/elder/head_<m|f>_<n>.png
##   --close: the stick hand from four sides, export/elder/hand_<m|f>_<view>.png

const OUT := "res://export/elder"
const VIEWS := {"front": 0.0, "three": 0.7, "side": PI / 2, "back": PI}
var args := OS.get_cmdline_user_args()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _look(model: int, style: int) -> int:
	return Models.make_look(model, 1 if model == 0 else 2, 3, 3 if model == 0 else 5, style)


func _run() -> void:
	for body: Array in [["m", 0], ["f", 6]]:
		if "--walk" in args:
			await _walk(body[0], body[1])
			continue
		if "--heads" in args:
			await _heads(body[0], body[1])
			continue
		if "--close" in args:
			await _close(body[0], body[1])
			continue
		for young: bool in ([true, false] if "--young" in args else [false]):
			var vp := _studio(Vector2i(420, 760))
			var p := Models.person(_look(body[1], 0 if young else Models.STYLE_ELDER), "")
			vp.add_child(p)
			var cam := _camera(vp)
			for v: String in VIEWS:
				var a: float = VIEWS[v]
				cam.position = Vector3(sin(a) * 4.0, 0.95, -cos(a) * 4.0)
				cam.look_at(Vector3(0.0, 0.92, 0.0))
				for i in 4:
					Models.pose(p, 0.0)
					await process_frame
				await RenderingServer.frame_post_draw
				vp.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [OUT, "young" if young else "stand", body[0], v])
			vp.queue_free()
	print("[elder] done")
	quit()


## One walk cycle and a bit, seen from the stick's side: 12 photos.
func _walk(nm: String, model: int) -> void:
	var front := "--front" in args
	var vp := _studio(Vector2i(420, 560))
	var p := Models.person(_look(model, Models.STYLE_ELDER), "")
	vp.add_child(p)
	var cam := _camera(vp)
	cam.fov = 30.0
	var prop := PaxProps.walking_stick()
	vp.add_child(prop)
	var st := ElderBody.Stick.new(p, "R", prop)
	var dt := 1.0 / 30.0
	var per := ElderBody.STRIDE / ElderBody.SPEED
	var shot := 0
	for i in 400:
		var t := i * dt
		p.position.z = -ElderBody.SPEED * t
		st.step(dt)
		Models.pose(p, 0.0)
		cam.position = p.position + (Vector3(0.9, 1.0, -3.6) if front else Vector3(3.8, 1.0, 0.0))
		cam.look_at(p.position + Vector3(0.0, 0.85, 0.0))
		await process_frame
		if t >= per * 2.0 + shot * per / 10.0:
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png("%s/walk_%s_%02d.png" % [OUT, nm, shot])
			shot += 1
			if shot >= 12:
				break
	vp.queue_free()


## Head and shoulders from five sides, then three looks at the hair as they stop short after hurrying sideways.
func _heads(nm: String, model: int) -> void:
	var vp := _studio(Vector2i(480, 480))
	var p := Models.person(_look(model, Models.STYLE_ELDER), "")
	vp.add_child(p)
	var cam := _camera(vp)
	var views := [0.0, 0.7, PI / 2, 2.4, PI, PI, PI, PI]
	for n in views.size():
		for i in 24:
			if n >= 5:
				p.position.x += (2.0 if n < 6 else 0.0) / 30.0
			Models.pose(p, 0.0)
			cam.position = p.position + Vector3(sin(views[n]) * 1.9, 1.6, -cos(views[n]) * 1.9)
			cam.look_at(p.position + Vector3(0.0, 1.38, 0.0))
			await process_frame
			if n == 6 and i == 4:
				break
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s/head_%s_%d.png" % [OUT, nm, n])
	vp.queue_free()


## The hand on the crook, standing.
func _close(nm: String, model: int) -> void:
	var vp := _studio(Vector2i(480, 480))
	var p := Models.person(_look(model, Models.STYLE_ELDER), "")
	vp.add_child(p)
	var cam := _camera(vp)
	var prop := PaxProps.walking_stick()
	vp.add_child(prop)
	var st := ElderBody.Stick.new(p, "R", prop)
	var views := {"out": Vector3(1.0, 0.25, -0.15), "front": Vector3(0.25, 0.2, -1.0), "in": Vector3(-0.35, 0.5, -0.9), "top": Vector3(0.35, 1.0, -0.2)}
	for v: String in views:
		for i in 5:
			st.step(1.0 / 30.0)
			Models.pose(p, 0.0)
			cam.position = st.handle + (views[v] as Vector3).normalized() * 0.95
			cam.look_at(st.handle)
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s/hand_%s_%s.png" % [OUT, nm, v])
	vp.queue_free()


func _studio(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.66, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.55
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 205, 0)
	sun.shadow_enabled = true
	vp.add_child(sun)
	var fill := DirectionalLight3D.new()   # (the back would be all dark)
	fill.rotation_degrees = Vector3(-30, 25, 0)
	fill.light_energy = 0.6
	vp.add_child(fill)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.47, 0.5)
	pm.material = mat
	floor_.mesh = pm
	vp.add_child(floor_)
	return vp


func _camera(vp: SubViewport) -> Camera3D:
	var cam := Camera3D.new()
	cam.fov = 27.0
	vp.add_child(cam)
	cam.make_current()
	return cam
