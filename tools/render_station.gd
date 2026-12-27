extends SceneTree
## The driver at a station (scripts/station_act.gd) on the game's own pad, without the city: every moment as a picture.
##   & $g --path . --resolution 640x360 --script res://tools/render_station.gd -- --at=fuel|food|pod [--model=<PEOPLE index>]
##     [--fps=5] [--from=<s>] [--to=<s>] [--eye=x,y,z --look=x,y,z (car space: x out on the driver's side, z back)] --out=<folder>
## `python tools/make_station_page.py` renders all six (three stations, both bodies) and makes the page.

var _args := {"at": "fuel", "model": "2", "fps": "5", "from": "0", "to": "999", "out": "export/acting/station"}
var _act: Node3D
var _cam: Camera3D
var _car: Node3D
var _n := 0
var _t := 0.0
var _shots := 0
var _wait := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			_args[a.get_slice("=", 0).substr(2)] = a.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	load("res://scripts/input_setup.gd").new()
	var world := Node3D.new()
	root.add_child(world)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.36, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.82, 0.9)
	env.ambient_light_energy = 0.6
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	sun.light_energy = 0.7
	world.add_child(sun)
	var type: int = {"fuel": 0, "food": 1, "pod": 2}[_args.at]
	var stations: GDScript = load("res://scripts/stations.gd")
	type = stations.Type[{"fuel": "FUEL", "food": "FOOD", "pod": "POD"}[_args.at]]
	var st := {"type": type, "pos": Vector3.ZERO, "yaw": 0.0, "kind": "roof", "ix": 3, "iz": 3, "name": "FUEL", "name_data": {}}
	var services: Node3D = load("res://scripts/services.gd").new()
	world.add_child(services)
	var node: Node3D = services._build(st)
	services.add_child(node)
	services._nodes[Vector2i(3, 3)] = node
	load("res://scripts/career.gd").look = load("res://scripts/models.gd").make_look(int(_args.model), 2, 1, 3)
	_car = CharacterBody3D.new()
	_car.set_script(load("res://scripts/car.gd"))
	world.add_child(_car)
	_car.set_physics_process(false)
	_car.set_process(false)
	(_car.get("driver") as Node3D).visible = false
	_car.global_transform = stations.landing_xf(st)
	(_car.get("driver_out") as Node3D).visible = false
	_act = load("res://scripts/station_act.gd").new(_car, _car.global_transform, type, services.parts(st), load("res://scripts/career.gd").look, 2.5, [64.0, 77.0])
	world.add_child(_act)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	_cam.cull_mask = 0xFFFFF & ~4
	world.add_child(_cam)
	_cam.make_current()
	DirAccess.make_dir_recursive_absolute(_args.out)
	print("[act] %s model %s: %.1f s %s" % [_args.at, _args.model, _act.length, _act._m.marks])
	process_frame.connect(_step)


func _v(s: String) -> Vector3:
	var p := s.split_floats(",")
	return Vector3(-p[0], p[1], p[2])


func _step() -> void:
	# (the pose now, its picture after it is drawn)
	if _wait > 0:
		_wait -= 1
		if _wait == 0 and _t >= float(_args.from):
			root.get_texture().get_image().save_jpg("%s/%s_%s_%04d.jpg" % [_args.out, _args.at, _args.model, int(round(_t * 100.0))], 0.88)
		if _wait > 0:
			return
		_t += 1.0 / float(_args.fps)
	if _t > minf(_act.length, float(_args.to)):
		quit()
		return
	# (small steps in between: the arms' springs run on time)
	_act.frame(_t)
	var v: Array = _act.view()
	if _args.has("eye"):
		v = [_car.global_transform * _v(_args.eye), _car.global_transform * _v(_args.look)]
	_cam.look_at_from_position(v[0], v[1])
	_wait = 2
