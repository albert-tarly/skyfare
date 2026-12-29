extends SceneTree
## Photos of the three stations on their pads, day and night, without the city:
##   & $g --path . --resolution 1280x720 --script res://tools/station_shots.gd -- --out=<folder> [--at=fuel,food,pod]
## <out>/<type>_<day|night>_<front|close|side>.jpg; prints how many meshes each station is made of.

const EYES := {"front": [Vector3(-9, 6.5, -20), Vector3(0, 3, 3)], "close": [Vector3(0.5, 2.4, -3.8), Vector3(-1.5, 1.7, 5)],
	"side": [Vector3(9.5, 3.2, -8.5), Vector3(1, 2.2, 5)]}
var _args := {"out": ".", "at": "fuel,food,pod"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			_args[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.85
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 2.6, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 65.0
	world.add_child(cam)
	cam.make_current()
	var stations: GDScript = load("res://scripts/stations.gd")
	var services: Node3D = load("res://scripts/services.gd").new()
	world.add_child(services)
	for at: String in String(_args.at).split(","):
		var type: int = stations.Type[at.to_upper()]
		var st := {"type": type, "pos": Vector3.ZERO, "yaw": 0.0, "kind": "wall", "ix": 3, "iz": 3, "name": "FUEL", "name_data": {}}
		(services._build(st) as Node3D).free()   # (the first one also makes the materials)
		var t := Time.get_ticks_usec()
		var node: Node3D = services._build(st)
		print("[station] %s: %d meshes, built in %.1f ms" % [at, node.find_children("*", "MeshInstance3D", true, false).size(), (Time.get_ticks_usec() - t) / 1000.0])
		services.add_child(node)
		for hour: String in ["day", "night"]:
			var day := hour == "day"
			env.background_color = Color(0.5, 0.58, 0.72) if day else Color(0.07, 0.03, 0.13)
			env.ambient_light_color = Color(0.8, 0.82, 0.95) if day else Color(0.5, 0.35, 0.75)
			env.ambient_light_energy = 0.6 if day else 0.45
			sun.light_energy = 0.9 if day else 0.05
			for view: String in EYES:
				cam.look_at_from_position(EYES[view][0], EYES[view][1])
				for i in 6:
					await process_frame
				root.get_texture().get_image().save_jpg("%s/%s_%s_%s.jpg" % [_args.out, at, hour, view], 0.9)
		node.free()
	quit()
