extends SceneTree
## Renders a photo of every prop candidate (export/prop_candidates/<id>.glb, loaded at run time, never
## imported into the project) into export/prop_candidates/png/<id>.png, and writes their triangle counts
## and sizes to export/prop_candidates/stats.json, for the prop picker page (tools/make_prop_picker.py).
## Needs a window (not --headless):
##   & $g --path . --script res://tools/render_props.gd

const DIR := "res://export/prop_candidates"
const SIZE := Vector2i(420, 420)

var _vp: SubViewport
var _holder: Node3D
var _cam: Camera3D
var _todo: Array[String] = []
var _stats := {}


func _initialize() -> void:
	var dir := ProjectSettings.globalize_path(DIR)
	DirAccess.make_dir_recursive_absolute(dir + "/png")
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".glb"):
			_todo.append(f.get_basename())
	_todo.sort()
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.57, 0.62)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.3
	_vp.add_child(sun)
	var back := DirectionalLight3D.new()
	back.rotation_degrees = Vector3(-20, 150, 0)
	back.light_energy = 0.5
	_vp.add_child(back)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_holder = Node3D.new()
	_vp.add_child(_holder)
	_next.call_deferred()


func _next() -> void:
	for c in _holder.get_children():
		c.queue_free()
	if _todo.is_empty():
		var f := FileAccess.open(ProjectSettings.globalize_path(DIR + "/stats.json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(_stats, "\t"))
		f.close()
		print("[props] done")
		quit()
		return
	var id: String = _todo.pop_front()
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path("%s/%s.glb" % [DIR, id]), st) != OK:
		print("[props] can't read ", id)
		_next.call_deferred()
		return
	var scene := doc.generate_scene(st) as Node3D
	_holder.add_child(scene)
	var box := AABB()
	var first := true
	var tris := 0
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh:
			continue
		var b := mi.global_transform * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			tris += (idx.size() if idx.size() > 0 else verts.size()) / 3
	var c := box.get_center()
	var r := maxf(box.size.length() * 0.5, 0.001)
	var dir := Vector3(1.0, 0.7, 1.3).normalized()
	_cam.position = c + dir * r / sin(deg_to_rad(_cam.fov * 0.5)) * 1.05
	_cam.look_at(c)
	_cam.near = r * 0.02
	_cam.far = r * 20.0
	_stats[id] = {"tris": tris, "size": [snappedf(box.size.x, 0.001), snappedf(box.size.y, 0.001), snappedf(box.size.z, 0.001)]}
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/png/%s.png" % [DIR, id]))
	print("[props] ", id, " ", tris, " tris")
	_next.call_deferred()
