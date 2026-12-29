extends SceneTree
## Photos of the city from fixed spots, to compare looks:
##   & $g --path . --script res://tools/city_shots.gd -- --new-game --spawn-y=1500 --test-slot=23 --out=<folder> [--views=lanes,crown]
##     [--hours=10,19,1] [--eye=x,y,z,x,y,z] [--no-far] [--facade=<-2..4>]
## --sign=<board,tube> = the signs' brightness (neon_board.gdshader), --sign=old = plain shining plates, as before 0.7.3.
## --views=signs = one sign of each colour near the Lanes spot, close up ("sign0", "sign1"...).
## --measure = no photos: graphics time per frame (ms) at each view without the far city, with it, and with the wall styles
## --measure --shaders=<a.gdshader,b.gdshader> (full paths) = the wall shader files against each other instead (old and new, say).
## --no-far = without the far city; --facade = every tower in that wall style (tower_wall.gdshader `force_style`).

const VIEWS := {   # eye, look at
	"lanes": [Vector3(385, 1500, 35), Vector3(1385, 1490, 35)],
	"near": [Vector3(385, 1500, 35), Vector3(440, 1500, 0)],
	"crown": [Vector3(385, 2060, 35), Vector3(1385, 1900, 500)],
	"top": [Vector3(385, 1130, 35), Vector3(1385, 1200, 35)],
	"home": [Vector3(34, 716, 42), Vector3(0, 711, 14)],
	"depot": [Vector3(44, 1409, 14), Vector3(0, 1402, -2)],
	"depot_corner": [Vector3(36, 1408, -38), Vector3(4, 1403, -4)],
	"depot_north": [Vector3(-6, 1406, -40), Vector3(0, 1403, 0)],
	"depot_in": [Vector3(-7, 1405, 3), Vector3(20, 1401, -6)],
	"roofs": [Vector3(385, 1905, 35), Vector3(560, 1770, 120)],
	"ledge": [Vector3(385, 1500, 35), Vector3(415, 1512, -10)],
	"smog": [Vector3(385, 900, 35), Vector3(410, 900, 15)],
	"suburb": [Vector3(385, 90, 3600), Vector3(385, 900, 1000)],
}

var _views: PackedStringArray = ["lanes", "crown", "top", "suburb"]
var _spots := {}
var _hours: PackedStringArray = ["10", "19", "1"]
var _out := "."
var _facade := -9   # as the game has it
var _far := true
var _measure := false
var _shaders: PackedStringArray = []
var _sign := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--views="):
			_views = v.split(",", false)
		elif a.begins_with("--hours="):
			_hours = v.split(",")
		elif a.begins_with("--out="):
			_out = v
		elif a.begins_with("--eye="):   # x,y,z,x,y,z: any other spot, eye and what it looks at (as a view called "eye0", "eye1"...)
			var n := v.split_floats(",")
			_views.append("eye%d" % _spots.size())
			_spots[_views[-1]] = [Vector3(n[0], n[1], n[2]), Vector3(n[3], n[4], n[5])]
		elif a.begins_with("--facade="):
			_facade = v.to_int()
		elif a.begins_with("--sign="):
			_sign = v
		elif a.begins_with("--shaders="):
			_shaders = v.split(",")
		elif a == "--measure":
			_measure = true
		elif a == "--no-far":
			_far = false
	_run.call_deferred()


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(5)
	var car: CharacterBody3D = main.get("_car")
	var state: Node = main.get("_state")
	var city: Node
	for c in main.get_children():
		if c.has_method("build_all_now"):
			city = c
	var far: Node3D = city.get("_far")
	if not _far:
		far.process_mode = Node.PROCESS_MODE_DISABLED
		far.visible = false
	var mats: Array = [far.get("multimesh").mesh.material]
	for i in 5:
		mats.append(city.call("material", i))
	if _facade > -9:
		_style(mats, _facade)
	if _sign != "":
		var board: ShaderMaterial = city.get("_materials")["sign"]
		if _sign == "old":
			var plain := Shader.new()
			plain.code = "shader_type spatial; render_mode unshaded; void fragment() { ALBEDO = COLOR.rgb * 3.4; }"
			board.shader = plain
		else:
			var light := _sign.split_floats(",")
			board.set_shader_parameter("board_light", light[0])
			board.set_shader_parameter("tube_light", light[1])
	car.set("scripted", true)
	car.visible = false
	var cam := Camera3D.new()
	cam.far = 4000.0
	cam.fov = 68.0
	root.add_child(cam)
	if "signs" in _views:
		_views.remove_at(_views.find("signs"))
		car.global_position = VIEWS["lanes"][0]
		city.call("build_all_now")
		var seen := {}
		for l: Label3D in get_nodes_in_group("neon_sign"):
			var hue := roundi(l.outline_modulate.h * 20.0)
			if seen.has(hue) or l.global_position.y < 1200.0 or l.global_position.y > 1900.0:
				continue
			seen[hue] = true
			var z := l.global_basis.z.normalized()
			var side := l.global_basis.x.normalized()
			_views.append("sign%d" % _spots.size())
			_spots[_views[-1]] = [l.global_position + z * 26.0 + side * 9.0, l.global_position]
	if "roofs" in _views:   # three big roofs in the Lanes from close above, and a taxi stop's hut on the first
		_views.remove_at(_views.find("roofs"))
		var gen: GDScript = load("res://scripts/city_gen.gd")
		for x in range(-5, 6):
			for z in range(-5, 6):
				if _spots.size() >= 4 or absi(x) + absi(z) < 3:
					continue
				var t: Dictionary = gen.tower_spec(Vector2i(x, z))
				var top: Vector3 = (t.centre as Vector3) + Vector3.UP * (float(t.h) + float(t.tier))
				if top.y < 1300.0 or top.y > 1900.0 or (minf(t.w, t.d) < 30.0 or float(t.tier) > 0.0):
					continue
				_views.append("roof%d" % _spots.size())
				_spots[_views[-1]] = [top + Vector3(17, 20, 21), top]
				if _spots.size() == 1:
					_views.append("hut")
					_spots["hut"] = [top + Vector3(6.5, 3.2, 4.5), top + Vector3(0, 1.4, 0)]
					var fares: Node
					for c in main.get_children():
						if c.has_method("_build_gate"):
							fares = c
					var marker := Node3D.new()
					root.add_child(marker)
					fares.set("_marker", marker)
					fares.call("_build_gate", top, Vector3.BACK, Color(1.0, 0.8, 0.1), true)
	if "whole" in _views:   # three roofs with one graffiti over all of it (the same sum as in tower_wall.gdshader)
		_views.remove_at(_views.find("whole"))
		var gen: GDScript = load("res://scripts/city_gen.gd")
		var found := 0
		for x in range(-6, 7):
			for z in range(-6, 7):
				var p := (Vector3(x, z, 41.0) * 0.3183099 + Vector3(0.11, 0.17, 0.13)).posmod(1.0) * 17.0
				var t: Dictionary = gen.tower_spec(Vector2i(x, z))
				if t.is_empty():
					continue
				var top: Vector3 = (t.centre as Vector3) + Vector3.UP * (float(t.h) + float(t.tier))
				if found == 3 or fposmod(p.x * p.y * p.z * (p.x + p.y + p.z), 1.0) > 0.29 or top.y < 1200.0 or top.y > 1900.0 or float(t.tier) > 0.0:
					continue
				_views.append("whole%d" % found)
				_spots[_views[-1]] = [top + Vector3(17, 26, 21), top]
				found += 1
	for view in _views:
		var at: Array = _spots.get(view, VIEWS.get(view))
		car.global_position = at[0]
		city.call("build_all_now")
		cam.look_at_from_position(at[0], at[1])
		cam.make_current()
		if _measure:
			if _shaders:
				await _time_shaders(view, mats)
			else:
				await _time(view, far, mats)
			continue
		for h in _hours:
			state.set("total_minutes", fposmod(h.to_float() - 6.0, 24.0) * 60.0)
			await _wait(25)
			cam.make_current()
			for l in root.find_children("*", "CanvasLayer", true, false):
				(l as CanvasLayer).visible = false
			await _wait(2)
			root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [_out, view, h], 0.92)
			print("[shot] ", view, " ", h)
	quit()


func _style(mats: Array, style: int) -> void:
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("force_style", style)


## The wall shader files in turn, five rounds; the middle value of each one's frames.
func _time_shaders(view: String, mats: Array) -> void:
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var made := {}
	var gpu := {}
	for path in _shaders:
		var sh := Shader.new()
		sh.code = FileAccess.get_file_as_string(path)
		made[path] = sh
		gpu[path] = []
	for turn in 6:
		for path: String in made:
			for m: ShaderMaterial in mats:
				m.shader = made[path]
			await _wait(6)
			for i in 20:
				await process_frame
				if turn > 0:   # (the first round only warms up)
					gpu[path].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	for path: String in gpu:
		var all: Array = gpu[path]
		all.sort()
		print("[time] %-7s %-26s %.2f ms" % [view, path.get_file().get_basename(), all[all.size() / 2]])


## Each setup measured three times in turn, the middle value of its frames printed.
func _time(view: String, far: Node3D, mats: Array) -> void:
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(30)
	var gpu := {"no far city": [], "far city": [], "far city + styles": []}
	for turn in 3:
		for setup: String in gpu:
			far.process_mode = Node.PROCESS_MODE_DISABLED if setup == "no far city" else Node.PROCESS_MODE_INHERIT
			far.visible = setup != "no far city"
			_style(mats, -1 if setup.ends_with("styles") else -2)
			await _wait(8)
			for i in 30:
				await process_frame
				gpu[setup].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	for setup: String in gpu:
		var all: Array = gpu[setup]
		all.sort()
		print("[time] %-7s %-18s %.2f ms" % [view, setup, all[all.size() / 2]])
	var t := Time.get_ticks_usec()
	far.call("move_to", (far.get("_centre") as Vector2i) + Vector2i(1, 0))
	print("[time] a new block entered: %.2f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	far.call("move_to", (far.get("_centre") as Vector2i) - Vector2i(1, 0))


func _wait(n: int) -> void:
	for i in n:
		await process_frame
