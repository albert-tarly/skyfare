extends SceneTree
## Seated people from the side with their bones drawn on top (red arm, blue spine/legs), no hand placement:
## proportions and reach. Two lean-backs: 0.12 and 0.52 (the cab: Car.PASSENGER_RECLINE 0.4 + the Worker's slump).
## & $g --path . --resolution 1600x900 --write-movie <dir>\f.png --fixed-fps 30 --script res://tools/render_bones_side.gd
## -> read frame 40; prints "[side]" arm length / shoulder-knee / shoulder-hip per body.

var people: Array[Node3D] = []
var lines: MeshInstance3D
var frame := 0
const CHAIN := [["Hips", "Spine"], ["Spine", "Chest"], ["Chest", "Neck"], ["Neck", "Head"],
	["Chest", "Shoulder.R"], ["Shoulder.R", "UpperArm.R"], ["UpperArm.R", "LowerArm.R"], ["LowerArm.R", "Wrist.R"],
	["Wrist.R", "Middle1.R"], ["Middle1.R", "Middle2.R"],
	["Hips", "UpperLeg.R"], ["UpperLeg.R", "LowerLeg.R"], ["LowerLeg.R", "Foot.R"]]

func _initialize() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.85, 0.87, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 60, 0)
	w.add_child(sun)
	for i in 4:
		var p := Models.person(Models.make_look(5 if i % 2 == 0 else 10, 0, 0, 0))
		p.position = Vector3(-1.7 + 1.05 * i + (0.25 if i >= 2 else 0.0), 0, 0)
		p.set_meta("recline", 0.12 if i < 2 else 0.52)
		p.rotation.y = -PI / 2   # facing +x: we look at their right side from +z... (camera below)
		w.add_child(p)
		people.append(p)
		for mi: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
			mi.transparency = 0.55
	# a seat block under them
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.6
	cam.position = Vector3(0, 0.75, 4.0)
	w.add_child(cam)
	cam.look_at(Vector3(0, 0.75, -0.6) + Vector3(0, 0, 0.0), Vector3.UP)
	cam.position = Vector3(0, 0.75, 4.0)
	# side camera: looking along -z sees both from the side only if they face +-x
	cam.position = Vector3(0.0, 0.75, 3.0)
	cam.rotation = Vector3.ZERO
	cam.size = 3.2
	cam.position = Vector3(0.2, 0.55, 3.0)
	lines = MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = 10
	lines.material_override = mat
	w.add_child(lines)

func _process(_d: float) -> bool:
	frame += 1
	for p in people:
		Models.pose(p, 1.0, 0.0, 0.3, "Idle_Neutral", float(p.get_meta("recline")))
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for p in people:
		var sk := Models._skeleton(p)
		for c in CHAIN:
			var a := sk.find_bone(c[0]); var b := sk.find_bone(c[1])
			if a < 0 or b < 0:
				continue
			var col := Color(0.9, 0.1, 0.1) if c[0].contains("Arm") or c[0].contains("Wrist") or c[1].contains("Arm") else Color(0.1, 0.2, 0.9)
			im.surface_set_color(col)
			im.surface_add_vertex(sk.global_transform * sk.get_bone_global_pose(a).origin)
			im.surface_set_color(col)
			im.surface_add_vertex(sk.global_transform * sk.get_bone_global_pose(b).origin)
	im.surface_end()
	lines.mesh = im
	if frame == 40:
		for p in people:
			var sk := Models._skeleton(p)
			var at := func(b: String) -> Vector3: return p.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)).origin)
			var ua: Vector3 = at.call("UpperArm.R"); var la: Vector3 = at.call("LowerArm.R"); var wr: Vector3 = at.call("Wrist.R")
			var kn: Vector3 = at.call("LowerLeg.R"); var hp: Vector3 = at.call("UpperLeg.R")
			print("[side] recline %s model %s  skeleton scale %s  arm %.3f  shoulder->knee %.3f  shoulder->hip %.3f  wrist->knee %.3f" % [p.get_meta("recline"), p.get_meta("model"), sk.global_transform.basis.get_scale(), (la - ua).length() + (wr - la).length(), ua.distance_to(kn), ua.distance_to(hp), wr.distance_to(kn)])
	return frame > 40
