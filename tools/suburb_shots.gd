extends SceneTree
## Photos of the suburbs without the city around (seconds instead of a minute):
##   & $g --path . --resolution 1600x900 --script res://tools/suburb_shots.gd -- --out=<folder> [--cell=5,42] [--hours=day,dusk]
## Prints how big a block is and how long it takes to make.

var _args := {"out": ".", "cell": "5,42", "hours": "day,dusk"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			_args[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.85
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.25
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -55, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 68.0
	cam.far = 3000.0
	world.add_child(cam)
	cam.make_current()
	var at: PackedStringArray = _args.cell.split(",")
	var mid := Vector2i(int(at[0]), int(at[1]))
	var city: Node3D = load("res://scripts/city_streamer.gd").new()
	var gen: GDScript = load("res://scripts/city_gen.gd")
	city.target = cam
	city.process_mode = Node.PROCESS_MODE_DISABLED
	world.add_child(city)
	city.get("_far").visible = false
	var none: Array[AABB] = []
	var skip: Array[Vector2i] = []
	for kind in 2:
		var points := 0
		var t := 0
		var t2 := 0
		for x in range(-2, 3):
			for z in range(-2, 3):
				var a := Time.get_ticks_usec()
				var data: RefCounted = gen.generate(mid + Vector2i(x, z), kind, none, skip)
				var b := Time.get_ticks_usec()
				for key: String in data.surfaces:
					points += data.surfaces[key].verts.size()
				city.call("_instantiate", data)
				t += b - a
				t2 += Time.get_ticks_usec() - b
		print("[block] %s: %d points, %.1f ms on a worker, %.1f ms on the main thread, each" % [["houses", "gardens"][kind], points / 25, t / 25000.0, t2 / 25000.0])
	var c := Vector3(mid.x * 70.0, 0, mid.y * 70.0)
	var gen2: GDScript = load("res://scripts/suburb_gen.gd")
	var views := {"air": [c + Vector3(-95, 48, -95), c + Vector3(0, 0, 0)], "road": [c + Vector3(-35, 5, -62), c + Vector3(-20, 3, 20)], "low": [c + Vector3(-35, 16, 38), c + Vector3(20, 0, -30)]}
	var seen := {}
	for x in range(-2, 3):
		for z in range(-2, 3):
			for p: Dictionary in gen2.plots(mid + Vector2i(x, z)):
				var look: int = gen2.villa(p)
				seen[look] = int(seen.get(look, 0)) + 1
				if seen[look] <= 2:
					var d: Vector3 = p.door
					var f: Vector3 = p.front
					var r: Vector3 = p.right
					views["house%d%d" % [look, seen[look]]] = [d + f * 17.0 + r * 9.0 * -float(p.side) + Vector3.UP * 5.5, (p.house.pos as Vector3) + Vector3.UP * 4.0]
	for hour: String in String(_args.hours).split(","):
		var day := hour == "day"
		sky.sky_top_color = Color(0.3, 0.5, 0.85) if day else Color(0.2, 0.12, 0.4)
		sky.sky_horizon_color = Color(0.75, 0.8, 0.9) if day else Color(0.95, 0.45, 0.5)
		sky.ground_horizon_color = sky.sky_horizon_color
		sky.ground_bottom_color = Color(0.4, 0.4, 0.4) if day else Color(0.25, 0.15, 0.25)
		sun.light_energy = 1.0 if day else 0.15
		env.ambient_light_energy = 1.0 if day else 0.5
		RenderingServer.global_shader_parameter_set("city_night", 0.0 if day else 1.0)
		for v: String in views:
			if not day and v in ["low", "house02", "house12", "house22"]:
				continue
			cam.look_at_from_position(views[v][0], views[v][1])
			for i in 6:
				await process_frame
			root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [_args.out, v, hour], 0.9)
	quit()
