extends SceneTree
## Door marking studio: the game's taxi body (assets/models/cars/skyfare_taxi.glb, placed as car.gd places it) on its
## right side (the passengers' door side); click on the body to mark where a door's outline should run.
##   & $g --path . --script res://tools/door_marker.gd
## Left click = a point on the body (snapped to its surface), into the group picked on the panel (rear door / front
## door). Right-drag = turn round, wheel = closer / further, middle-drag = pan. The game's rear door cut today
## (car.gd TAXI_DOOR) shows as a yellow outline. Copy -> the points in car body space (x out, y up, z to the
## back, metres) for chat. Points are kept in OUT between runs.
## Check the tool: -- --marker-shot  -> export/door_marker.png, then quits.

const OUT := "user://door_marks.json"
const GLB := "res://assets/models/cars/skyfare_taxi.glb"
const TAXI_AT := Vector3(0.0, -0.88, -0.30)   # car.gd
## car.gd TAXI_DOOR (the rear door cut today).
const DOOR := {"z_front": 0.51, "z_back": 1.65, "y_bottom": -0.426, "y_top": 0.64, "slope": [0.70, 0.66, 1.62, 0.08]}
const GROUPS := [["rear", "Rear door (passengers)", Color(0.2, 0.9, 1.0)], ["front", "Front door (driver)", Color(1.0, 0.35, 0.8)]]

var _body: Node3D
var _cam: Camera3D
var _orbit := Vector3(80.0, 10.0, 6.5)   # around ° (0 = from the front... see _place_cam), up °, distance
var _aim := Vector3(0.0, 0.0, 0.0)
var _group := "rear"
var _marks := {"rear": [], "front": []}  # group -> Array of Vector3 (body space)
var _dots := Node3D.new()
var _outline: Node3D
var _note: Label
var _list: Label
var _drag := 0                           # 0 none, 2 turning, 3 panning
var _shot := false
var _frames := 0


func _initialize() -> void:
	_shot = "--marker-shot" in OS.get_cmdline_user_args()
	_load()
	var world := Node3D.new()
	root.add_child(world)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#3a3550")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b0a8c8")
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 60, 0)
	world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -120, 0)
	fill.light_energy = 0.5
	world.add_child(fill)
	_body = Node3D.new()
	world.add_child(_body)
	var model: Node3D = (load(GLB) as PackedScene).instantiate()
	model.rotation.y = PI
	model.position = TAXI_AT
	_body.add_child(model)
	# every mesh gets a collider, so a click finds the surface it lands on
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = mi.mesh.create_trimesh_shape()
		sb.add_child(cs)
		mi.add_child(sb)
	_body.add_child(_dots)
	_cam = Camera3D.new()
	_cam.fov = 35
	world.add_child(_cam)
	_ui()
	_redraw()


func _process(_d: float) -> bool:
	_frames += 1
	_place_cam()
	if _frames == 3:
		_draw_outline()   # (after the colliders are in the physics world)
	if _shot and _frames == 25:
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://export/door_marker.png"))
		return true
	return false


func _place_cam() -> void:
	var a := deg_to_rad(_orbit.x)
	var h := deg_to_rad(_orbit.y)
	var dir := Vector3(sin(a) * cos(h), sin(h), cos(a) * cos(h))
	_cam.position = _aim + dir * _orbit.z
	_cam.look_at(_aim, Vector3.UP)


## The body's surface under a screen point (body space), or null.
func _hit(screen: Vector2) -> Variant:
	var from := _cam.project_ray_origin(screen)
	var to := from + _cam.project_ray_normal(screen) * 50.0
	var hit := _cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	if hit.is_empty():
		return null
	return _body.global_transform.affine_inverse() * (hit.position as Vector3)


## The body's surface on the right side (+x) at (y, z), found from outside, or null.
func _side_at(y: float, z: float) -> Variant:
	var from := _body.global_transform * Vector3(3.0, y, z)
	var to := _body.global_transform * Vector3(0.0, y, z)
	var hit := _cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	if hit.is_empty():
		return null
	return _body.global_transform.affine_inverse() * (hit.position as Vector3)


func _input_event(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var p = _hit(mb.position)
			if p != null:
				(_marks[_group] as Array).append(p)
				_redraw()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = 2 if mb.pressed else 0
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_drag = 3 if mb.pressed else 0
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_orbit.z = maxf(0.8, _orbit.z * 0.9)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_orbit.z = minf(20.0, _orbit.z * 1.1)
	elif ev is InputEventMouseMotion and _drag != 0:
		var mm := ev as InputEventMouseMotion
		if _drag == 2:
			_orbit.x -= mm.relative.x * 0.3
			_orbit.y = clampf(_orbit.y + mm.relative.y * 0.3, -85.0, 85.0)
		else:
			var right := _cam.global_basis.x
			var up := _cam.global_basis.y
			_aim += (-right * mm.relative.x + up * mm.relative.y) * _orbit.z * 0.0015


func _redraw() -> void:
	for c in _dots.get_children():
		c.free()
	for g in GROUPS:
		var pts: Array = _marks[g[0]]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = g[2]
		mat.emission_enabled = true
		mat.emission = g[2]
		mat.emission_energy_multiplier = 1.5
		mat.no_depth_test = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for i in pts.size():
			var s := SphereMesh.new()
			s.radius = 0.018
			s.height = 0.036
			var mi := MeshInstance3D.new()
			mi.mesh = s
			mi.material_override = mat
			mi.position = pts[i]
			_dots.add_child(mi)
			var l := Label3D.new()
			l.text = str(i + 1)
			l.font_size = 40
			l.pixel_size = 0.0012
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.modulate = g[2]
			l.outline_size = 8
			l.position = (pts[i] as Vector3) + Vector3(0.02, 0.035, 0)
			_dots.add_child(l)
		if pts.size() >= 2:   # joined in order, closing the loop
			var im := ImmediateMesh.new()
			im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, mat)
			for p: Vector3 in pts:
				im.surface_add_vertex(p)
			if pts.size() >= 3:
				im.surface_add_vertex(pts[0])
			im.surface_end()
			var lm := MeshInstance3D.new()
			lm.mesh = im
			_dots.add_child(lm)
	if _list:
		_list.text = _text()
	_save()


## The game's rear door cut, traced on the body's side.
func _draw_outline() -> void:
	if _outline:
		_outline.free()
	_outline = Node3D.new()
	_body.add_child(_outline)
	var zf: float = DOOR.z_front
	var zb: float = DOOR.z_back
	var yb: float = DOOR.y_bottom
	var sl: Array = DOOR.slope
	var top := func(z: float) -> float:
		return minf(float(DOOR.y_top), float(sl[1]) + (float(sl[3]) - float(sl[1])) / (float(sl[2]) - float(sl[0])) * (z - float(sl[0])))
	var loop: Array[Vector2] = []   # (z, y)
	for i in 21:
		loop.append(Vector2(lerpf(zf, zb, i / 20.0), yb))
	for i in 11:
		loop.append(Vector2(zb, lerpf(yb, top.call(zb), i / 10.0)))
	for i in 21:
		var z := lerpf(zb, zf, i / 20.0)
		loop.append(Vector2(z, top.call(z)))
	for i in 11:
		loop.append(Vector2(zf, lerpf(top.call(zf), yb, i / 10.0)))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, mat)
	var any := false
	for q in loop:
		var p = _side_at(q.y, q.x)
		if p != null:
			im.surface_add_vertex((p as Vector3) + Vector3(0.005, 0, 0))
			any = true
	if any:
		im.surface_end()
		var mi := MeshInstance3D.new()
		mi.mesh = im
		_outline.add_child(mi)


func _text() -> String:
	var out := "door marks (car body space: x out to the right, y up, z towards the back; m)"
	for g in GROUPS:
		var pts: Array = _marks[g[0]]
		var parts := []
		for p: Vector3 in pts:
			parts.append("(%.2f, %.2f, %.2f)" % [p.x, p.y, p.z])
		out += "\n%s: %s" % [g[0], " ".join(parts) if not parts.is_empty() else "-"]
	return out


func _ui() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var catcher := Control.new()   # the 3D view's mouse
	catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.gui_input.connect(_input_event)
	layer.add_child(catcher)
	var panel := PanelContainer.new()
	panel.position = Vector2(10, 10)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 380
	panel.add_child(box)
	var title := Label.new()
	title.text = "Door marking\nLeft click: mark a point   Right-drag: turn   Wheel: zoom   Middle-drag: pan\nYellow = the rear door cut in the game today"
	box.add_child(title)
	var group_row := HBoxContainer.new()
	var bg := ButtonGroup.new()
	for g in GROUPS:
		var b := CheckBox.new()
		b.text = g[1]
		b.button_group = bg
		b.button_pressed = g[0] == _group
		b.add_theme_color_override("font_color", g[2])
		var key: String = g[0]
		b.toggled.connect(func(on: bool) -> void:
			if on:
				_group = key)
		group_row.add_child(b)
	box.add_child(group_row)
	var row := HBoxContainer.new()
	for b in [["Undo last point", func() -> void:
				if not (_marks[_group] as Array).is_empty():
					(_marks[_group] as Array).pop_back()
					_redraw()],
			["Clear this door", func() -> void:
				_marks[_group] = []
				_redraw()],
			["Hide / show yellow", func() -> void:
				if _outline:
					_outline.visible = not _outline.visible]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		row.add_child(btn)
	box.add_child(row)
	var views := HBoxContainer.new()
	for v in [["Side", 90.0, 5.0, 6.5], ["Front 3/4", 40.0, 15.0, 6.0], ["Back 3/4", 140.0, 15.0, 6.0], ["Above", 90.0, 70.0, 7.0]]:
		var b := Button.new()
		b.text = v[0]
		var o := Vector3(v[1], v[2], v[3])
		b.pressed.connect(func() -> void:
			_orbit = o
			_aim = Vector3.ZERO)
		views.add_child(b)
	box.add_child(views)
	var copy := Button.new()
	copy.text = "Copy points"
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_text())
		_note.text = "Copied.")
	box.add_child(copy)
	_list = Label.new()
	_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.custom_minimum_size.x = 370
	_list.text = _text()
	box.add_child(_list)
	_note = Label.new()
	box.add_child(_note)


func _save() -> void:
	var data := {}
	for k in _marks:
		var a := []
		for p: Vector3 in _marks[k]:
			a.append([p.x, p.y, p.z])
		data[k] = a
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func _load() -> void:
	if not FileAccess.file_exists(OUT):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(OUT))
	if d is Dictionary:
		for k in d:
			if _marks.has(k):
				var a := []
				for p in d[k]:
					a.append(Vector3(p[0], p[1], p[2]))
				_marks[k] = a
