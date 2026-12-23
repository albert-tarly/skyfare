extends SceneTree
## Stairs studio: a real ride (--test-fare) whose stairs scenes you can scrub frame by frame, with sliders that move
## the taxi against the stairs (Cutscenes.fit) and swing the door, and a free camera.
##   & $g --path . --script res://tools/stairs_studio.gd -- --new-game --test-fare [--pax=VIP] [--couple=mf] [--pax-seed=3]
## The ride plays by itself; each stairs scene (getting in, later getting out) stops at its start and waits for you.
## "Play on" lets the rest of the ride run until the next stairs scene. Copy -> a `stairs | ...` line for chat.
## Check the tool: add --studio-shot  -> export/stairs_studio.png at the middle of the first scene, then quits.

const FITS := [
	["forward", "Taxi forward along the stairs' top, m", -0.2, 1.2, 0.01],
	["yaw", "Taxi turned round the stairs' top, °", -30.0, 30.0, 0.5],
	["top_x", "Landing: outer edge = stairs' top, out from the car's middle, m", 1.3, 2.4, 0.01],
	["top_y", "Landing: height (car space), m", -0.9, -0.3, 0.01],
	["top_z", "Landing: where the stairs join it, along the car (+ = back), m", 1.0, 2.6, 0.01],
	["land_in", "Landing: inner edge, out from the car's middle, m", 0.8, 1.2, 0.01],
	["land_front", "Landing: front end, along the car, m", -0.6, 1.0, 0.01],
	["sill_x", "Where they sit on the sill: out from the middle, m", 0.3, 1.0, 0.01],
	["sill_z", "Where they sit on the sill: along the car, m", 0.0, 1.4, 0.01],
]
const DOOR_MIN := 20.0
const DOOR_MAX := 90.0

var cs: Node3D            # Cutscenes
var car: Node3D
var _grab := false
var _t := 0.0
var _end := 1.0
var _playing := false
var _speed := 0.5
var _door := 66.0         # the door's open angle, °
var _cam: Camera3D
var _free_cam := not "--studio-game-cam" in OS.get_cmdline_user_args()
var _orbit := _orbit_arg()
var _cam_car := _vec_arg("--studio-cam=")
const GAP_CAM := Vector3(3.3, 0.6, 1.1)   # (car space: out beside the stairs, looking into the open door's gap)
var _aim_door := "--studio-door" in OS.get_cmdline_user_args()   # (aim at the car door's opening, not the stairs' top)
var _game_cam_arg := "--studio-game-cam" in OS.get_cmdline_user_args()   # (photos from the game's camera)   # around ° (0 = from the stairs' foot), height °, distance m
var _aim_up := 0.9
var _time_sl: HSlider
var _time_l: Label
var _note: Label
var _scene_l: Label
var _ui_root: Control
var _shot := false
var _shot_done := false
var _shot_wait := 0
## --studio-shots=open,turn,sit,... : photos at those moments (keys of Cutscenes._times, or seconds) of the getting-in
## AND the getting-out scene -> export/stairs_<in|out>_<n>_<moment>.png, then quits.
var _shots: Array = []
var _let_go := false
var _sit_panel: Control
var _start_seated := false
var _start_visible := true
var _shot_i := 0
var _scene_n := 0


func _initialize() -> void:
	_shot = "--studio-shot" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--studio-shots="):
			_shots = a.trim_prefix("--studio-shots=").split(",")
	root.add_child(load("res://scenes/main.tscn").instantiate())
	_ui()


func _process(delta: float) -> bool:
	if cs == null:
		for n in root.find_children("*", "Node3D", true, false):
			if n.has_method("refit"):
				cs = n
				break
		if cs == null:
			return false
	if car == null:
		car = cs.get("car")
	var clean := "--studio-clean" in OS.get_cmdline_user_args()   # (photos without the panels)
	_ui_root.visible = not clean
	_sit_panel.visible = not clean
	if not _grab:
		var on := bool(cs.get("busy")) and str(cs.get("_kind")) == "stairs"
		if _let_go:   # the scene just let go plays out first: only a later one is taken
			if not on:
				_let_go = false
			return false
		if on:
			_take()
		else:
			return false
	if _playing:
		_t += delta   # (delta is already scaled by Engine.time_scale = the speed)
		if _t >= _end:
			_t = _end
			_set_playing(false)
	_show()
	if not _shots.is_empty():
		return _shots_step()
	if _shot and not _shot_done and _shot_wait == 0:
		_seek(float((cs.get("_times") as Dictionary).get("sit", _end * 0.55)))
		_shot_wait = 1
	elif _shot and not _shot_done and _shot_wait < 6:
		_shot_wait += 1
	elif _shot and not _shot_done:
		_shot_done = true
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://export/stairs_studio.png"))
		return true
	return false


## One step of --studio-shots: seek, let it render a few frames, save; next moment; next scene; quit.
func _shots_step() -> bool:
	if _shot_i >= _shots.size():
		_shot_i = 0
		_scene_n += 1
		if _scene_n >= 2:
			return true
		_release()
		return false
	var key := str(_shots[_shot_i])
	var times: Dictionary = cs.get("_times")
	if _shot_wait == 0:
		var at := float(key) if key.is_valid_float() else float(times.get(key, -1.0))
		if at < 0.0:
			_shot_i += 1
			return false
		_seek(at)
		_shot_wait = 1
	elif _shot_wait < 6:
		_shot_wait += 1
	else:
		_shot_wait = 0
		var name := "res://export/stairs_%s_%d_%s.png" % ["in" if _scene_n == 0 else "out", _shot_i, key]
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(name))
		var pax: Node3D = car.call("passenger")
		if pax:   # (for checks: the seated passenger's head in car body space, against the rear window)
			for sk: Skeleton3D in pax.find_children("*", "Skeleton3D", true, false):
				var hb := sk.find_bone("Head")
				if hb >= 0:
					var body: Node3D = car.get("_body")
					var hp := body.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(hb).origin)
					print("[studio] head at ", hp.snappedf(0.005), " scale ", pax.scale.x)
		_shot_i += 1
	return false


## Undoes the hand-over (passenger seated in the cab / taken out of it) and the stairs person's showing, as at the
## scene's start, before a replay from 0.
func _back_to_start() -> void:
	cs.set("_passenger_done", false)
	var seated_now: bool = car.call("passenger") != null
	if seated_now != _start_seated:
		if _start_seated:
			car.call("set_passenger", true, cs.get("_shirt"), cs.get("_skin"))
		else:
			car.call("set_passenger", false)
	var person: Node3D = cs.get("_person")
	if person:
		person.visible = _start_visible


## A stairs scene began: stop its own clock and drive it from here.
func _take() -> void:
	_grab = true
	cs.set_process(false)
	var times: Dictionary = cs.get("_times")
	_end = float(times.end) - 0.05
	_t = 0.0
	_time_sl.max_value = _end
	_scene_l.text = ("Getting in" if bool(cs.get("_boarding")) else "Getting out") + "  (%s)" % str(car.get("passenger_type"))
	_door_angle(_door)
	_set_playing(false)
	# how things stood when the scene began: scrubbing back puts them so again (the hand-over to the seat
	# happens once, in the scene's own moment: replaying past it left the passenger seated in the cab)
	_start_seated = car.call("passenger") != null
	var person: Node3D = cs.get("_person")
	_start_visible = person != null and person.visible
	cs.set_block_signals(true)   # (no second hello from the replays; given once on Play on)


func _release() -> void:
	if not _grab:
		return
	_grab = false
	_let_go = true
	_set_playing(false)
	Engine.time_scale = 1.0
	cs.set("_t", _t)
	cs.set_block_signals(false)
	if bool(cs.get("_boarding")) and bool(cs.get("_passenger_done")):
		cs.emit_signal("seated")
	cs.set_process(true)
	_scene_l.text = "Playing on: waiting for the next stairs scene..."


func _show() -> void:
	cs.set("_t", _t)
	cs.call("_stairs_frame")
	if _free_cam:
		var top: Vector3 = cs.get("_top")
		var foot: Vector3 = cs.get("_foot")
		var out := ((foot - top) * Vector3(1, 0, 1)).normalized()
		var a := deg_to_rad(_orbit.x)
		var h := deg_to_rad(_orbit.y)
		var dir := (out.rotated(Vector3.UP, a) * cos(h) + Vector3.UP * sin(h)).normalized()
		var aim := top + Vector3.UP * _aim_up
		if _aim_door:   # (the camera turns round the car door's opening instead)
			var to: Transform3D = cs.get("_to")
			aim = to * (Vector3(0.95 * float(cs.get("_sgn")), 0.0, 0.7)) + Vector3.UP * (_aim_up - 0.9)
		_cam.global_position = aim + dir * _orbit.z
		if _cam_car != Vector3.ZERO:   # (--studio-cam=x,y,z: the camera at that spot in car space, the car door's side)
			var to2: Transform3D = cs.get("_to")
			_cam.global_position = to2 * (_cam_car * Vector3(float(cs.get("_sgn")), 1.0, 1.0))
		_cam.look_at(aim, Vector3.UP)
		_cam.current = true
	else:
		_cam.current = false
		var theirs: Camera3D = cs.get("_cam")
		if theirs:
			theirs.current = true
	_time_l.text = "Time: %.2f s of %.2f   (%s)" % [_t, _end, _phase()]
	_time_sl.set_value_no_signal(_t)


## The scene's part at the current time (its _times keys, in order).
func _phase() -> String:
	var times: Dictionary = cs.get("_times")
	var best := "start"
	var at := -1.0
	for k in times:
		var v := float(times[k])
		if v <= _t and v > at:
			at = v
			best = str(k)
	return best


## Jumps to `t` by replaying the scene up to it in small steps (the door, the belt and some holds only move in
## their own moments: a straight jump left the door shut). Back in time = replayed from the start.
const REPLAY_STEP := 1.0 / 30.0
func _seek(t: float, from_start := false) -> void:
	t = clampf(t, 0.0, _end)
	var at := _t
	if from_start or t < _t:
		at = 0.0
		cs.set("_door_open", false)
		cs.set("_door_prev", 0.0)
		_back_to_start()
	while at < t:
		at = minf(at + REPLAY_STEP, t)
		cs.set("_t", at)
		cs.call("_stairs_frame")
	_t = t


func _set_playing(on: bool) -> void:
	_playing = on and _grab
	Engine.time_scale = _speed if _playing else 0.0


func _door_angle(deg: float) -> void:
	_door = deg
	if car:
		for d: Node3D in car.get("doors"):
			d.set_meta("open_angle", deg_to_rad(deg))


## Cutscenes.board_fit sliders (getting in from the landing, SitMoves): [key, label, min, max, step].
const BOARDS := [
	["gap_x", "Standing in the opening, back to the seat: out, m", 0.95, 1.6, 0.01],
	["gap_z", "Standing in the opening: along, m", 0.4, 1.3, 0.01],
	["sit_x", "Sitting on the cushion's edge, facing out: out, m", 0.4, 1.0, 0.01],
	["sit_z", "Sitting on the edge: along, m", 0.5, 1.3, 0.01],
	["lean", "Sitting down: back bowed out, rad", -0.2, 1.0, 0.01],
	["in_x", "Turned to face forward, still on the edge: out, m", 0.3, 0.9, 0.01],
	["in_z", "Turned to face forward: along, m", 0.5, 1.3, 0.01],
	["feet_x", "Feet on the cab floor: out, m", 0.2, 0.9, 0.01],
	["feet_z", "Feet on the cab floor: along, m", 0.1, 1.0, 0.01],
	["floor_dy", "Cab floor above the landing, m", -0.1, 0.3, 0.005],
	["nose_leg_first", "Leg on the nose side first (1) or the other (0)", 0.0, 1.0, 1.0],
	["t_walk", "Walk along the landing, s", 0.5, 3.0, 0.05],
	["t_door", "Door swinging open, s", 0.4, 2.0, 0.05],
	["t_gap", "Into the opening, turning round, s", 0.4, 2.0, 0.05],
	["t_sit", "Sitting down, s", 0.4, 2.0, 0.05],
	["t_leg1", "First leg in, s", 0.2, 1.5, 0.05],
	["t_leg2", "Second leg in, s", 0.2, 1.5, 0.05],
	["t_swing", "Swinging round to face forward, s", 0.5, 2.5, 0.05],
	["t_shut", "Pulling the door shut, s", 0.3, 1.5, 0.05],
	["t_settle", "Settling back into the seat, s", 0.3, 2.0, 0.05],
	["t_stow", "Putting the toolbox in first: bend in and out, s", 0.6, 3.0, 0.05],
	["stow_bend", "Putting the toolbox in: bend forward, rad", 0.2, 1.5, 0.01],
	["stow_x", "Tossing the toolbox in: standing out from the middle, m", 0.9, 1.8, 0.01],
]


func _refit() -> void:
	if _grab:
		cs.call("refit")
		_seek(_t, true)


func line() -> String:
	var f: Dictionary = cs.get_script().get("fit") if cs else {}
	if f.is_empty():
		return ""
	var bf: Dictionary = load("res://scripts/cutscenes.gd").get("board_fit")
	var bparts := []
	for it in BOARDS:
		bparts.append("%s %.3f" % [it[0], float(bf[it[0]])])
	return "board | " + " ".join(bparts) + "\nstairs | forward %.2f | yaw %.1f | landing out %.2f y %.2f stairs_z %.2f in %.2f front %.2f | sill %.2f %.2f | door %.0f" % [
		f.forward, f.yaw, f.top_x, f.top_y, f.top_z, f.land_in, f.land_front, f.sill_x, f.sill_z, _door]


func _ui() -> void:
	_cam = Camera3D.new()
	_cam.cull_mask = 0xFFFFF & ~4   # (CarFx.LAYER_DRIVER: the mirror's own driver, turned to the mirror)
	_cam.fov = 40
	root.add_child(_cam)
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(10, 10)
	layer.add_child(panel)
	_ui_root = panel
	panel.visible = false
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 400
	panel.add_child(box)
	_scene_l = Label.new()
	_scene_l.text = "Waiting for the first stairs scene..."
	box.add_child(_scene_l)
	_time_l = Label.new()
	box.add_child(_time_l)
	_time_sl = HSlider.new()
	_time_sl.step = 0.001
	_time_sl.custom_minimum_size.x = 390
	_time_sl.value_changed.connect(func(x: float) -> void:
		_set_playing(false)
		_seek(x))
	box.add_child(_time_sl)
	var row := HBoxContainer.new()
	for b in [["<< 1 s", -1.0], ["< frame", -1.0 / 30.0], ["frame >", 1.0 / 30.0], ["1 s >>", 1.0]]:
		var btn := Button.new()
		btn.text = b[0]
		var step: float = b[1]
		btn.pressed.connect(func() -> void:
			_set_playing(false)
			_seek(_t + step))
		row.add_child(btn)
	var play := Button.new()
	play.text = "Play / pause"
	play.pressed.connect(func() -> void:
		if _t >= _end:
			_t = 0.0
		_set_playing(not _playing))
	row.add_child(play)
	box.add_child(row)
	_slider(box, "Play speed", 0.05, 1.0, 0.05, _speed, func(x: float) -> void:
		_speed = x
		_set_playing(_playing))
	box.add_child(HSeparator.new())
	var fit: Dictionary = load("res://scripts/cutscenes.gd").get("fit")
	for f in FITS:
		var key: String = f[0]
		_slider(box, f[1], f[2], f[3], f[4], float(fit[key]), func(x: float) -> void:
			fit[key] = x
			_refit())
	_slider(box, "Car door open angle, °", DOOR_MIN, DOOR_MAX, 1.0, _door, func(x: float) -> void: _door_angle(x))
	# sitting in / getting up: a panel of its own on the right
	var sit_panel := PanelContainer.new()
	sit_panel.anchor_left = 1.0   # pinned to the window's right edge, scrolling (two sets of sliders)
	sit_panel.anchor_right = 1.0
	sit_panel.anchor_bottom = 1.0
	sit_panel.offset_left = -470.0
	sit_panel.offset_right = -10.0
	sit_panel.offset_top = 10.0
	sit_panel.offset_bottom = -10.0
	sit_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	layer.add_child(sit_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sit_panel.add_child(scroll)
	var sbox := VBoxContainer.new()
	sbox.custom_minimum_size.x = 425
	scroll.add_child(sbox)
	var bt := Label.new()
	bt.text = "Getting in from the landing (the Worker so far;\nchanging these replays the scene from its start)"
	sbox.add_child(bt)
	var bf: Dictionary = load("res://scripts/cutscenes.gd").get("board_fit")
	for it in BOARDS:
		var key: String = it[0]
		_slider(sbox, it[1], it[2], it[3], it[4], float(bf[key]), func(x: float) -> void:
			bf[key] = x
			if _grab and cs.has_method("rescore"):
				cs.call("rescore")
				_seek(_t, true))
	sit_panel.visible = false
	_sit_panel = sit_panel
	box.add_child(HSeparator.new())
	var cam_row := HBoxContainer.new()
	var free := CheckBox.new()
	free.text = "Studio camera (off = the game's camera)"
	free.button_pressed = _free_cam
	free.toggled.connect(func(on: bool) -> void: _free_cam = on)
	cam_row.add_child(free)
	var gap := CheckBox.new()
	gap.text = "Into the door's gap"
	gap.button_pressed = _cam_car != Vector3.ZERO
	gap.toggled.connect(func(on: bool) -> void:
		_cam_car = GAP_CAM if on else Vector3.ZERO
		_aim_door = on)
	cam_row.add_child(gap)
	box.add_child(cam_row)
	_slider(box, "Camera: around, ° (0 = from the stairs' foot)", -180.0, 180.0, 1.0, _orbit.x, func(x: float) -> void: _orbit.x = x)
	_slider(box, "Camera: up / down, °", -60.0, 85.0, 1.0, _orbit.y, func(x: float) -> void: _orbit.y = x)
	_slider(box, "Camera: distance, m", 0.8, 10.0, 0.05, _orbit.z, func(x: float) -> void: _orbit.z = x)
	_slider(box, "Camera: aim height above the stairs' top, m", -1.0, 2.0, 0.05, _aim_up, func(x: float) -> void: _aim_up = x)
	box.add_child(HSeparator.new())
	var row2 := HBoxContainer.new()
	var on := Button.new()
	on.text = "Play on (to the next stairs)"
	on.pressed.connect(_release)
	row2.add_child(on)
	var copy := Button.new()
	copy.text = "Copy"
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(line())
		_note.text = "Copied: " + line())
	row2.add_child(copy)
	box.add_child(row2)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 390
	box.add_child(_note)


func _slider(box: VBoxContainer, label: String, lo: float, hi: float, step: float, val: float, changed: Callable) -> void:
	var l := Label.new()
	box.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = val
	sl.custom_minimum_size.x = 390
	var show := func(x: float) -> void: l.text = "%s: %s" % [label, str(snappedf(x, step))]
	show.call(val)
	sl.value_changed.connect(func(x: float) -> void:
		show.call(x)
		changed.call(x)
		if _note and cs:
			_note.text = line())
	box.add_child(sl)


## --studio-orbit=<around>,<up>,<distance> (photos from elsewhere; --studio-back = from behind)
static func _orbit_arg() -> Vector3:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--studio-orbit="):
			var v := a.get_slice("=", 1).split(",")
			return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3(35.0, 15.0, 4.0) if not "--studio-back" in OS.get_cmdline_user_args() else Vector3(150.0, 25.0, 4.5)


static func _vec_arg(flag: String) -> Vector3:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(flag):
			var v := a.trim_prefix(flag).split(",")
			return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.ZERO
