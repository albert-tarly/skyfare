extends Node3D
## The arguing couple alone on a bench in a plain room, without the taxi: every stance of their lines from several
## sides, both bodies at once (seconds instead of the minutes of a run in the game).
##   & $g --path . res://tools/render_couple.tscn -- [--poses=cross,TALK2] [--models=0,6] -> export/acting/couple/<pose>_<view>.png
@warning_ignore("unused_signal")
signal crashed(strength: float)   # (PaxActing connects to the car's)

const OUT := "res://export/acting/couple"
const SIZE := Vector2i(560, 420)
const VIEWS := [["front", Vector3(0, 0.25, -1), 0.0], ["him", Vector3(0.9, 0.2, -0.6), 0.37], ["her", Vector3(-0.9, 0.2, -0.6), -0.37],
	["above", Vector3(0, 1, -0.35), 0.0], ["cab", Vector3(0.12, 0.6, -1), -0.37]]   # (cab = about the mirror's view)
var people: Array[Node3D] = []
var views: Array = []
var only: Array = []


func passenger_part(i: int) -> Node3D:
	return people[i] if i < people.size() else null


func bench() -> Node3D:
	return null


func _ready() -> void:
	get_viewport().disable_3d = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var models := [0, 6]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--poses="):
			only = Array(a.get_slice("=", 1).split(",", false))
		if a.begins_with("--models="):
			models = [a.get_slice("=", 1).get_slice(",", 0).to_int(), a.get_slice("=", 1).get_slice(",", 1).to_int()]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.47, 0.52)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	add_child(env)
	for r in [Vector3(-45, -35, 0), Vector3(30, 150, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = r
		sun.light_energy = 0.9
		add_child(sun)
	for i in 2:
		var p := Models.person(Models.make_look(models[i], 2, 0, 3), "Idle")
		p.scale = Vector3.ONE * 0.72 * Models.size_of(p)
		p.position = Vector3(0.37 if i == 0 else -0.37, -0.75, 0.92)
		p.set_meta("knees", Vector2(0.45, 0.45))   # (car.gd SEAT_KNEES: the taxi's low seats)
		add_child(p)
		people.append(p)
		p.add_child(PaxActing.new(p, "COUPLE", 1.0 if i == 0 else -1.0, self, "pax" if i == 0 else "pax2"))
		Models.pose(p, 1.0, 0.0, 0.3, "Idle_Neutral", 0.4)
	var seat := MeshInstance3D.new()   # (yellow: any of it seen through the clothes is a hole)
	seat.mesh = BoxMesh.new()
	(seat.mesh as BoxMesh).size = Vector3(1.4, 0.02, 0.5)
	seat.position = Vector3(0.0, -0.09, 0.75)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.8, 0.8, 0.1)
	seat.material_override = paint
	add_child(seat)
	for v: Array in VIEWS:
		var vp := SubViewport.new()
		vp.size = SIZE
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED   # (drawn only for the photo)
		add_child(vp)
		var lens := Camera3D.new()
		lens.fov = 26.0
		vp.add_child(lens)
		var at := Vector3(v[2], 0.12, 0.8)
		lens.look_at_from_position(at + (v[1] as Vector3).normalized() * (2.9 if v[2] == 0.0 else 1.9), at)
		views.append([v[0], vp])
	_run.call_deferred()


func _physics_process(delta: float) -> void:
	for p in people:
		var act := p.get_node_or_null("Acting") as PaxActing
		if act:
			act.pose(Vector2.ZERO, delta)


func _run() -> void:
	for e: Array in stances():
		if not only.is_empty() and not only.any(func(o: String) -> bool: return str(e[0]).begins_with(o)):
			continue
		for i in 2:
			var act := people[i].get_node("Acting") as PaxActing
			act.pinned = (e[i + 1] as Dictionary).duplicate()
			act.force_idle("still", 999.0)
		for i in 110:
			await get_tree().physics_frame
		for v: Array in views:
			(v[1] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		for v: Array in views:
			(v[1] as SubViewport).get_texture().get_image().save_png("%s/%s_%s.png" % [OUT, e[0], v[0]])
		for i in 2:
			var act := people[i].get_node("Acting") as PaxActing
			var at := PackedStringArray()
			for h: String in ["L", "R"]:
				at.append("%s shoulder %s wrist %s reach %.2f dist %.2f" % [h, act._bone_at("UpperArm." + h).snapped(Vector3.ONE * 0.01),
					(act._hand[h] as Vector3).snapped(Vector3.ONE * 0.01), act._reach(h), act._bone_at("UpperArm." + h).distance_to(act._hand[h])])
			print("[couple] ", e[0], " ", i + 1, " chest ", act._bone_at("Chest").snapped(Vector3.ONE * 0.01), " ", " | ".join(at))
	get_tree().quit()


## [name, P1's stance, P2's stance]: at rest, arms folded, then every moment of every line at which either changes.
static func stances() -> Array:
	var acts: Dictionary = PaxActing.ACTS.COUPLE
	var list: Array = [["rest", {}, {}], ["cross", {"L": "cross", "R": "cross", "look": "window", "turn": -0.35}, {"L": "cross", "R": "cross", "look": "window", "turn": -0.35}]]
	for key: String in acts:
		if not key.ends_with("/1"):
			continue
		var base := key.trim_suffix("/1")
		var times := {}
		for k: String in [key, base + "/2"]:
			for kv: Array in acts[k].at:
				times[float(kv[0])] = true
		var sorted := times.keys()
		sorted.sort()
		for t: float in sorted:
			var e: Array = ["%s_%02d" % [base, roundi(t * 100)]]
			for k: String in [key, base + "/2"]:
				var s := {}
				for kv: Array in acts[k].at:
					if float(kv[0]) <= t:
						s = kv[1]
				e.append(s)
			list.append(e)
	return list
