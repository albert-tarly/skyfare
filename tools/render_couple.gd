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
var deep := {}
var pose_now: Array = []       # her bones after the arm IK
var pierce := false            # --pierce: no photos, count where the lap bag's handle or body goes through her legs (headless)


func passenger_part(i: int) -> Node3D:
	return people[i] if i < people.size() else null


func bench() -> Node3D:
	return null


func _ready() -> void:
	get_viewport().disable_3d = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var models := [0, 6]
	for a in OS.get_cmdline_user_args():
		pierce = pierce or a == "--pierce"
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
	var sk := Models._skeleton(people[1])
	sk.skeleton_updated.connect(func() -> void:
		pose_now.clear()
		for b in sk.get_bone_count():
			pose_now.append(sk.get_bone_global_pose(b)))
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
		var most := [0, 0]
		deep = {"L": 0.0, "R": 0.0}
		var trail := ""   # (her hands in the bag, mm, left / right, as the pose goes on)
		for i in 110:
			await get_tree().physics_frame
			if pierce and i > 20 and i % 15 == 0:
				deep["gapL"] = INF   # (as it is now)
				deep["gapR"] = INF
				var was := [deep.L, deep.R]
				deep.L = 0.0
				deep.R = 0.0
				_hand_depth()
				trail += " %.1fs %.0f/%.0f" % [i / 60.0, deep.L * 1000.0, deep.R * 1000.0]
				deep.L = maxf(deep.L, was[0])
				deep.R = maxf(deep.R, was[1])
				var hit := _crossings()
				most = [maxi(most[0], hit[0]), maxi(most[1], hit[1])]
		if pierce:
			var b := people[1].find_child("Handbag", true, false) as SwingBag
			print("[pierce] %s handle %d bag %d, laying %d usec, slope %.2f lift %.3f, hands in it L %.0f mm %s R %.0f mm %s, above it L %.0f R %.0f mm;%s" % [e[0], most[0], most[1], b.cost, b._slope, b._lift, deep.L * 1000.0, deep.get("Lat", ""), deep.R * 1000.0, deep.get("Rat", ""), deep.gapL * 1000.0, deep.gapR * 1000.0, trail])
			continue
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


## How deep her hands and forearms are in the bag on her lap (`deep`, m).
func _hand_depth() -> void:
	var her := people[1]
	var bag := her.find_child("Handbag", true, false) as SwingBag
	if not bag or pose_now.is_empty():
		return
	var sk := Models._skeleton(her)
	var to_bag := bag.global_transform.affine_inverse() * sk.global_transform
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh or not mi.skin or not mi.visible:
			continue
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bi := PackedInt32Array(arr[Mesh.ARRAY_BONES])
			var ws := PackedFloat32Array(arr[Mesh.ARRAY_WEIGHTS])
			var per := floori(float(bi.size()) / vs.size())
			for i in vs.size():
				if absf(vs[i].x) < 0.45:   # (arms spread out as made)
					continue
				var q := Vector3.ZERO
				for j in range(i * per, i * per + per):
					if ws[j] > 0.0:
						var nm := str(mi.skin.get_bind_name(bi[j]))
						var b := sk.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(bi[j])
						q += (pose_now[b] as Transform3D) * mi.skin.get_bind_pose(bi[j]) * vs[i] * ws[j]
				var h := "L" if vs[i].x > 0.0 else "R"
				deep["gap" + h] = minf(deep.get("gap" + h, INF), bag.gap(to_bag * q))
				var d := bag.depth(to_bag * q)
				if d > deep[h]:
					deep[h] = d
					deep[h + "at"] = str(mi.skin.get_bind_name(bi[i * per])) + str((to_bag * q).snapped(Vector3.ONE * 0.01))


## [edges of the handle, edges of the bag] that cross the surface of her legs now.
func _crossings() -> Array:
	var her := people[1]
	var bag := her.find_child("Handbag", true, false) as SwingBag
	if not bag:
		return [-1, -1]
	var sk := Models._skeleton(her)
	var bones: Array = her.get_meta("bones")
	var tris := PackedVector3Array()
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh or not mi.skin or not mi.visible:
			continue
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if mi.mesh.get_blend_shape_count() > 0 and mi.mesh.get_blend_shape_name(0) == &"seated":
				vs = mi.mesh.surface_get_blend_shape_arrays(s)[0][Mesh.ARRAY_VERTEX]
			var per := floori(float((arr[Mesh.ARRAY_BONES] as PackedInt32Array).size()) / vs.size())
			var at := PackedVector3Array()
			var leg := PackedByteArray()
			for i in vs.size():
				var q := Vector3.ZERO
				var share := 0.0
				for j in range(i * per, i * per + per):
					var w: float = arr[Mesh.ARRAY_WEIGHTS][j]
					var bi: int = arr[Mesh.ARRAY_BONES][j]
					var nm := str(mi.skin.get_bind_name(bi))
					var b := sk.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(bi)
					q += (bones[b] as Transform3D) * mi.skin.get_bind_pose(bi) * vs[i] * w
					share += w if sk.get_bone_name(b).contains("Leg") else 0.0
				at.append(q)
				leg.append(1 if share > 0.5 else 0)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for f in range(0, idx.size(), 3):
				if leg[idx[f]] + leg[idx[f + 1]] + leg[idx[f + 2]] > 0:
					tris.append_array([at[idx[f]], at[idx[f + 1]], at[idx[f + 2]]])
	var out := [0, 0]
	for mi: MeshInstance3D in bag.find_children("*", "MeshInstance3D", true, false):
		var xf := her.global_transform.affine_inverse() * mi.global_transform
		var which := 0 if mi.get_parent() == bag.hinge else 1
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx := PackedInt32Array(arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else range(vs.size()))
			for f in range(0, idx.size(), 3):
				for e in 3:
					var a := xf * vs[idx[f + e]]
					var b := xf * vs[idx[f + (e + 1) % 3]]
					if a < b:   # (each edge once, near enough)
						for t in range(0, tris.size(), 3):
							if absf(tris[t].z - a.z) < 0.2 and Geometry3D.segment_intersects_triangle(a, b, tris[t], tris[t + 1], tris[t + 2]) != null:
								out[which] += 1
								break
	return out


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
