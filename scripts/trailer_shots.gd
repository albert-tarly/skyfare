extends Node
## The 0.7.2 trailer, shot by shot (screenplay: tools/make_screenplay_page.py; render and edit: tools/render_trailer.py).
## Each run films one shot of the real game in a test slot: `-- --shot=<name> --new-game --auto-traits ...`. It isn't wired
## into main.gd: tools/render_trailer.py loads it as an autoload through a temporary override.cfg.
## Prints, with frame numbers counted from the movie's first frame, for the edit:
##   [seg] <name> in|out <frame>     a stretch worth using        [take] <frame> <voice take>     a line starts
## The picture has no HUD, bars or subtitles: the edit adds its own. 3D is off until the first segment, so that the
## loading and the set-up render fast.

const LANES := World.SMOG_TOP + 90.0
const STREET := -35.0
const FILM_TOWERS := 14     # cells each way built for the film (the game: 9) ...
const FILM_DETAILS := 5     # ... and their obstacles, signs and small things (the game: 3)

var shot := ""
var tall := false
var _aimed: Node3D
var _aim := 0.0
var _follow := Vector3.INF
var _cam: Camera3D
var _drive := false
var _dir := Vector3.RIGHT
var _line := Vector3.ZERO
var _alt := LANES
var _throttle := 0.5
var _boost := false
var _held := {}
var _ram := 0.0
var _calm := true                 # no police
var _keep: Array = []             # canvas layers that may show
var _mirror_full := false
var _mirror_game := false       # the game's own mirror and flight panel, larger
var _cover: Callable              # each frame: the camera for whoever speaks
var _takes := {}
var _own: CanvasLayer
var _quiet_room := false
var _frame0 := 0
var _hold_line := true
var _city: Node
var _pads: Node


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.get_slice("=", 1)
		elif a.begins_with("--look="):   # only the menu tells the taxi, voices and stations who drives: before the scene is built
			Career.look = a.get_slice("=", 1).to_int()
	if shot == "":
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100              # after the game has hidden / shown its layers and moved its cameras
	process_physics_priority = -100
	_frame0 = Engine.get_process_frames()
	get_viewport().disable_3d = true
	_own = CanvasLayer.new()
	_own.layer = 60
	add_child(_own)
	_run()


func _run() -> void:
	while _n("Car") == null or _n("Cutscenes") == null or _n("RideTalk") == null or _n("Home") == null:
		await get_tree().process_frame
	var want := Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height"))
	if DisplayServer.window_get_size() != want:
		DisplayServer.window_set_size(want)
	tall = want.y > want.x
	_cam = Camera3D.new()
	_cam.near = 0.05
	_cam.far = 4000.0
	add_child(_cam)
	_n("SelfTalk").process_mode = Node.PROCESS_MODE_DISABLED
	for c: Dictionary in _n("SelfTalk").get_incoming_connections():   # nor lines on the game's own events
		(c.signal as Signal).disconnect(c.callable)
	_fares().set("offers_enabled", false)
	_fares().get("offers").clear()
	await _s(0.5)
	print("[shot] ", shot, " tall " if tall else " wide ", want)
	await call("_shot_" + shot)
	print("[shot] done")
	await _s(0.3)
	get_tree().quit()


# ---------------------------------------------------------------- helpers

func _n(path: String) -> Node:
	var s := get_tree().current_scene
	return s.get_node_or_null(path) if s else null


func _car() -> CharacterBody3D:
	return _n("Car") as CharacterBody3D


func _fares() -> Node:
	return _n("Fares")


func _cuts() -> Node:
	return _n("Cutscenes")


func _talk() -> RideTalk:
	return _n("RideTalk") as RideTalk


func _busy() -> bool:
	return bool(_cuts().get("busy"))


func _mirror() -> CanvasLayer:
	return (_cuts().get("overlays") as Array)[1]


## Waits `t` seconds of film.
func _s(t: float) -> void:
	while t > 0.0:
		await get_tree().process_frame
		t -= get_process_delta_time() / maxf(Engine.time_scale, 0.01)


func _until(what: Callable, most := 30.0) -> void:
	while most > 0.0 and not bool(what.call()):
		await get_tree().process_frame
		most -= get_process_delta_time()
	if most <= 0.0:
		print("[shot] TIMED OUT waiting")


func _frame() -> int:
	return Engine.get_process_frames() - _frame0


func _in(seg: String) -> void:
	get_viewport().disable_3d = false
	var who: Array = _car().get("_passenger_parts")
	if not who.is_empty():
		print("[who] skin %s, look %s" % [(who[0] as Node).get_meta("skin", -1), Models.look_parts(Models.pick_for((_fares().get("fare") as Dictionary).get("shirt", Color.WHITE)))])
	print("[seg] %s in %d" % [seg, _frame() + 2])   # (the first frame drawn again is still the old picture)


func _out(seg: String) -> void:
	print("[seg] %s out %d" % [seg, _frame()])


func _hour(h: float) -> void:
	_n("GameState").set("total_minutes", fposmod(h - Economy.DAY_START_HOUR, 24.0) * 60.0 + (1440.0 if h < Economy.DAY_START_HOUR else 0.0))


func _press(action: String, strength: float) -> void:
	strength = clampf(strength, 0.0, 1.0)
	if strength > 0.01:
		Input.action_press(action, strength)
		_held[action] = true
	elif _held.has(action):
		Input.action_release(action)
		_held.erase(action)


func _tap(action: String) -> void:
	Input.action_press(action)
	await _s(0.1)
	Input.action_release(action)


## The city round the taxi, whole before the frame is drawn (owner, 2026-12-29: houses appeared after each jump): towers,
## obstacles and stations, further out than in the game, so that nothing swaps in close by either.
func _fill() -> void:
	if _city == null:
		for c in get_tree().current_scene.get_children():   # (they have no names of their own)
			if c.has_method("build_all_now"):
				_city = c
			elif c.get_script() and str(c.get_script().resource_path).ends_with("/services.gd"):
				_pads = c
	var city := _city
	if city == null or city.get("target") == null:
		return
	if int(city.get("load_radius")) != FILM_TOWERS:
		city.set("load_radius", FILM_TOWERS)
		city.set("detail_radius", FILM_DETAILS)
		city.set("max_jobs", 16)
		city.set("max_instances_per_frame", 64)
		city.call("_refresh", city.call("_centre_cell"))
	var centre: Vector2i = city.call("_centre_cell")
	if centre != (city.get("_centre") as Vector2i):
		city.call("_refresh", centre)
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 60000:
		city.call("_collect_jobs")
		city.call("_start_jobs")
		if (city.get("_jobs") as Array).is_empty():
			break
		OS.delay_msec(1)
	if _pads:
		_pads.set("radius", 4)
		_pads.call("_process", 0.0)
		while not (_pads.get("_queue") as Array).is_empty():
			_pads.call("_process", 0.0)
	if Time.get_ticks_msec() - from > 1500:
		print("[fill] frame %d: %d ms" % [_frame(), Time.get_ticks_msec() - from])


## The taxi at `at` flying along `dir`; the city round it gets time to be built.
func _place(at: Vector3, dir: Vector3, speed: float, settle := 2.5) -> void:
	var car := _car()
	car.call("place", Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), at))
	car.velocity = dir * speed
	_dir = dir
	_line = at
	_alt = at.y
	_drive = true
	_hold_line = true
	_n("ChaseCamera").call("snap")
	if settle > 0.0:
		var t := _throttle
		_throttle = 0.0
		for i in 30:   # (_fill has built everything by the first of them; traffic and the camera settle)
			await get_tree().process_frame
		_throttle = t
		car.call("place", Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), at))
		car.velocity = dir * speed
		_n("ChaseCamera").call("snap")


## `t` s, or as long as the line takes (other languages run longer) and a breath.
func _spoken(t: float) -> void:
	await _s(t)
	if _talk().busy():
		await _until(func() -> bool: return not _talk().busy(), 8.0)
		await _s(0.5)


## The driver's own line, seen on their mouth too (Talker reads the voice pool).
func _driver(key: String) -> void:
	_talk().play([Passengers.line(key, true, true)], "self", true)


func _say(keys: Array) -> void:
	var fare: Dictionary = _fares().get("fare")
	_talk().play(Passengers.lines(keys, bool(fare.female), true, str(_fares().call("_couple")), false), "talk", true)


## A ride of `type` offered and taken. `skin` / `hair` recolour whoever comes (Models.SKINS / HAIRS), [skin, hair] of the
## second in `two`; `model` >= 0 = that body.
func _ride(type: String, sex: String, skin: int, hair: int, two := [], model := -1, wall_drop := false) -> void:
	var fares := _fares()
	fares.set("_only_type", type)
	fares.set("_only_sex", sex)
	fares.set("_only_couple", sex if type == "COUPLE" else "")
	var o: Dictionary = {}
	for i in 200:   # a wall stop up in the Lanes: the stairs read best there
		fares.call("_make_offers")
		for c: Dictionary in fares.get("offers"):
			var info: Dictionary = c.pickup_info
			if str(info.kind) == "wall" and not info.has("house") and (c.pickup as Vector3).y > World.SMOG_TOP + 40.0 \
					and (not wall_drop or (str(c.dropoff_info.kind) == "wall" and not (c.dropoff_info as Dictionary).has("house") and (c.dropoff as Vector3).y > World.SMOG_TOP + 40.0)):
				o = c
				break
		if not o.is_empty():
			break
	if o.is_empty():
		push_error("trailer: no stop found")
		return
	var key := (o.shirt as Color).to_html()
	Models.shirt_looks[key] = _recolour(int(Models.shirt_looks[key]), skin, hair, model)
	if not two.is_empty():
		o.look2 = _recolour(int(o.look2), two[0], two[1], int(two[2]) if two.size() > 2 else -1)
	o.reroute = false
	o.tail = ""
	fares.call("accept", (fares.get("offers") as Array).find(o))   # (the list is typed: it can't be set to just this one)
	assert(is_same(fares.get("fare"), o))
	var p := Models.look_parts(int(Models.shirt_looks[key]))
	print("[shot] ride ", type, " ", p, " two ", Models.look_parts(int(o.look2)) if int(o.look2) >= 0 else {})


func _recolour(look: int, skin: int, hair: int, model: int) -> int:
	var p := Models.look_parts(look)
	return Models.make_look(int(p.model) if model < 0 else model, skin, hair, int(p.outfit), int(p.style))


## Straight onto the back seat, no stairs; the shot plays the lines itself.
func _aboard() -> void:
	var fares := _fares()
	fares.set("auto_talk", false)
	fares.get("fare").talked = true
	fares.get("fare").greeted = true
	fares.call("_board")


# ---------------------------------------------------------------- cameras

func _use(fov: float, wide_keep := false) -> void:
	_cam.fov = fov
	_cam.keep_aspect = Camera3D.KEEP_WIDTH if wide_keep else Camera3D.KEEP_HEIGHT
	_cam.make_current()


## In the cab, looking back at the bench. `two`: the whole bench.
func _cab(from := Vector3(-0.1, 0.4, 0.0), look := Vector3(0.28, 0.13, 0.95), fov := 52.0) -> void:
	_mirror_full = false
	_cam.cull_mask = 0xFFFFF & ~CarFx.LAYERS_OUTSIDE & ~CarFx.LAYER_DRIVER
	_use(fov, false)
	var body: Node3D = _car().call("body")
	if tall and _car().call("passenger_part", 1) == null:   # (types sit at different spots: a tall picture has no room to spare)
		look.x = _aim_x(body, from, look)
	_cam.global_transform = body.global_transform * Transform3D(Basis.looking_at(look - from), from)


## Where to look so that the lone passenger's head is in the middle (follows them slowly).
func _aim_x(body: Node3D, from: Vector3, look: Vector3) -> float:
	var who: Node3D = _car().call("passenger")
	var sk: Skeleton3D = Models._skeleton(who) if who else null
	if sk == null:
		return look.x
	var head := body.to_local((sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).origin)
	var x := from.x + (head.x - from.x) * (look.z - from.z) / maxf(head.z - from.z, 0.2)
	if who != _aimed:
		_aimed = who
		_aim = x
	_aim = lerpf(_aim, x, 0.03)
	return _aim


## Tall pictures: the stairs from the game's own camera, but on whoever walks there.
func _stairs_cam() -> void:
	var cuts := _cuts()
	var own: Camera3D = cuts.get("_cam")
	var who: Node3D = cuts.get("_person")
	if not tall or who == null or not is_instance_valid(who) or not _busy():
		return
	var at := who.global_position + Vector3.UP * 0.9
	if _follow == Vector3.INF:
		_follow = at
	_follow = _follow.lerp(at, 0.15)
	var eye := own.global_position
	_outside(_follow + (eye - _follow).normalized() * minf(eye.distance_to(_follow), 6.5), _follow, 44.0)


func _outside(eye: Vector3, look: Vector3, fov := 55.0) -> void:
	_mirror_full = false
	_cam.cull_mask = 0xFFFFF & ~CarFx.LAYER_DRIVER
	_use(fov if not tall else minf(fov * 1.25, 90.0))
	_cam.global_position = eye
	if eye.distance_to(look) > 0.05:
		_cam.look_at(look, Vector3.UP)


## Whoever speaks: passengers in the close-up, the driver in the mirror. The cut comes with the line.
func _by_speaker(two := false) -> Callable:
	return func() -> void:
		var who := str(RideTalk.now.get("who", ""))
		if who == "driver":
			_mirror_full = true
		elif who != "":
			_mirror_full = false
		if two and tall:   # (a tall picture holds one of them)
			var x := 0.36 if who != "pax2" else -0.36
			_cab(Vector3(-0.3 * x, 0.38, -0.1), Vector3(x, 0.12, 0.95), 58.0)
			_mirror_full = who == "driver"
		elif not _mirror_full:
			if two:
				_cab(Vector3(0.0, 0.4, -0.12), Vector3(0.02, 0.06, 0.92), 58.0)
			else:
				_cab()


# ---------------------------------------------------------------- every frame

func _process(_delta: float) -> void:
	if shot == "" or _n("Car") == null or _cam == null:
		return
	if _calm and _n("Police"):
		_n("Police").set("_grace", 99.0)
		_n("Police").set("_damage_grace", 99.0)
	_car().set("sonar_health", 100.0)
	_fares().set("patience", 100.0)
	_n("Needs").set("_chatter_t", 999.0)
	if _quiet_room:
		_n("Home").set("_silence", -999.0)
	if _n("Home"):   # the room's own coming-home and 06:00 lines wait for their moment by themselves: never in the trailer
		_n("Home").set("_enter_due", -1)
		_n("Home").set("_dawn", false)
	if _cover.is_valid():
		_cover.call()
	var nav: Node = (_cuts().get("overlays") as Array)[3]   # no route line, arrows or beam
	nav.set("visible", false)
	_fill()
	if _way_clear:
		_clear_way()
	_show_layers()
	_show_mirror()
	if not _cam.current and _busy() and tall:   # the game's own cut-in cameras: keep the width in a tall picture
		var c := get_viewport().get_camera_3d()
		if c and c.keep_aspect != Camera3D.KEEP_WIDTH:
			c.keep_aspect = Camera3D.KEEP_WIDTH
			c.fov = minf(c.fov * 0.85, 60.0)
	for p: AudioStreamPlayer in Sfx.get("_voice_pool"):
		var take := str(p.get_meta("take", "")) if p.playing else ""
		if take != "" and str(_takes.get(p, "")) != take:
			print("[take] %d %s" % [_frame(), take])
		_takes[p] = take


func _show_layers() -> void:
	for l: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if l == _own or l in _keep or l == _mirror():
			continue
		if l == _cuts().get("_ui"):   # its fade stays (sleep, the garage), the bars and texts go
			for b: Control in _cuts().get("_bars"):
				b.visible = false
			(_cuts().get("_prompt_box") as Control).visible = false
			continue
		(l as CanvasLayer).visible = false


## The mirror's own picture over the whole screen (the driver's half face, the passenger behind).
func _show_mirror() -> void:
	var m := _mirror()
	m.visible = _mirror_full or _mirror_game
	if _mirror_game:
		_gameplay_screen()
	if not _mirror_full:
		return
	m.layer = 5
	m.set("mode", 1)
	var vs := get_viewport().get_visible_rect().size
	(m.get("_viewport") as SubViewport).size = Vector2i(vs)
	(m.get("_viewport") as SubViewport).msaa_3d = Viewport.MSAA_4X
	(m.get("_viewport") as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for k in ["_view", "_crack"]:
		var c: Control = m.get(k)
		c.visible = true
		c.position = Vector2.ZERO
		c.size = vs
	(m.get("_frame") as Control).visible = false


func _physics_process(_delta: float) -> void:
	var car := _car() if shot != "" else null
	if car == null or not _drive or bool(car.get("scripted")):
		for a: String in _held.keys():
			Input.action_release(a)
		_held.clear()
		return
	var p := car.global_position
	var right := car.global_transform.basis.x
	_press("throttle", _throttle)
	_press("boost", 1.0 if _boost else 0.0)
	_press("brake", 1.0 if _throttle == 0.0 and car.velocity.dot(_dir) > 1.0 else 0.0)
	var lat := 0.0
	if _ram != 0.0:
		lat = _ram * 0.6
	elif _hold_line:
		var side := Vector3(-_dir.z, 0.0, _dir.x)
		var e := (_line - p).dot(side) * signf(side.dot(right) + 0.0001)
		lat = clampf(e * 1.2 - car.velocity.dot(right) * 0.6, -36.0, 36.0) / float(car.get("strafe_speed"))
	_press("strafe_right", lat)
	_press("strafe_left", -lat)
	var top: float = car.get("climb_speed")
	var lift := clampf((_alt - p.y) * 1.2, -top, top) / top
	_press("climb", lift)
	_press("descend", -lift)


# ---------------------------------------------------------------- the bank's message on the phone

func _phone_card() -> void:
	Sfx.play("fs/phone_offer", -4.0, 0.8)
	var screen := get_viewport().get_visible_rect().size
	var k := 2.0 * screen.y / 1080.0 if not tall else 2.6 * screen.x / 1080.0   # (same share of the picture in drafts)
	var box := HudKit.panel(Color(0.04, 0.05, 0.08, 0.94), Color(1, 1, 1, 0.16), 2, 18.0)
	var v := HudKit.vbox(6, box)
	HudKit.label(int(17 * k), Color(0.7, 0.76, 0.86), v).text = "SMOGBANK  ·  06:00"
	HudKit.label(int(24 * k), HudKit.INFO, v).text = tr("LEASE_NAME")
	HudKit.label(int(38 * k), HudKit.DANGER, v).text = "-$600"
	_own.add_child(box)
	box.reset_size()
	var vs := get_viewport().get_visible_rect().size
	var to := Vector2(vs.x * 0.04, vs.y * 0.16) if not tall else Vector2((vs.x - box.size.x) / 2.0, vs.y * 0.14)
	box.position = to + Vector2(0, -60)
	box.modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(box, "position", to, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(box, "modulate:a", 1.0, 0.2)
	for i in 5:   # buzzing
		await _s(0.07)
		box.rotation = 0.012 * (1 if i % 2 == 0 else -1)
	box.rotation = 0.0
	await _s(4.2)
	create_tween().tween_property(box, "modulate:a", 0.0, 0.4)


# ---------------------------------------------------------------- the shots

## In the room, by the window at 06:00 (the first picture and, the same again, the last).
func _room(hour := 6.05) -> Node:
	var home := _n("Home")
	_quiet_room = true
	home.call("enter")
	home.set("_enter_due", -1)   # (no coming-home line over the trailer's own)
	await _s(0.4)
	await _until(func() -> bool: return not _busy())
	_hour(hour)
	for k in ["_sub", "_caption"]:   # (timers show these after our own _process has hidden the layers)
		(home.get(k) as Control).modulate.a = 0.0
	Sfx.hush_voices()   # the coming-home line
	return home


func _at_window(home: Node) -> void:
	var spot := Vector3(-7.7, 0.0, 12.3)
	home.call("_show_me", spot, PI + 0.5)
	home.call("_play_anim", "Idle")
	var t := [0.0]
	_cover = func() -> void:
		t[0] += get_process_delta_time()
		var k := smoothstep(0.0, 9.0, t[0])
		var h := home as Node3D
		_outside(h.to_global(Vector3(-5.5, 1.5, 11.3).lerp(Vector3(-5.9, 1.48, 11.45), k)), h.to_global(Vector3(-7.8, 1.25, 12.4)), 46.0)


func _shot_room() -> void:
	var home := await _room()
	_at_window(home)
	await _s(0.3)
	_in("room")
	await _s(0.7)
	_phone_card()
	await _s(3.0)
	_driver("SELF_DAWN_1")
	await _spoken(5.8)
	_out("room")


func _shot_again() -> void:
	var home := await _room()
	_at_window(home)
	await _s(0.3)
	_in("again")
	await _s(0.7)
	_phone_card()
	await _s(2.6)
	_driver("SELF_DAWN_2")
	await _spoken(3.3)
	_out("again")
	_cover = Callable()
	for c in _own.get_children():
		c.queue_free()
	home.call("_leave")
	_in("door")
	await _s(2.2)
	_out("door")


func _shot_garage() -> void:
	_hour(6.4)
	await _s(1.5)
	_cuts().call("play_leave_garage", World.garage_xf(World.HOME_PAD_Y, 1.0, false), World.garage_xf(World.HOME_PAD_Y, 1.0, true), true)
	_in("garage")
	await _until(func() -> bool: return not _busy())
	_out("garage")


## Flying down an avenue, the camera falling back until the taxi is a dot between the towers.
func _shot_city() -> void:
	_hour(7.0)
	_car().collision_mask = 0
	_throttle = 0.45
	await _place(Vector3(World.street_centre(-1050.0), LANES + 60.0, World.street_centre(STREET)), Vector3.RIGHT, 40.0, 5.0)
	var t := [0.0]
	_cover = func() -> void:
		t[0] += get_process_delta_time()
		var p := _car().global_position
		var k := smoothstep(0.0, 6.5, t[0])
		var back := lerpf(9.0, 105.0, k * k)
		_outside(p - Vector3.RIGHT * back + Vector3.UP * lerpf(2.5, 34.0, k * k) + Vector3.BACK * 3.0, p + Vector3.UP * lerpf(0.5, 4.0, k), 58.0)
	await _s(0.2)
	_in("city")
	await _s(7.0)
	_out("city")


## Pickup with the stairs, then the hello in the cab (which hello: --hello=<n>).
func _boarding(seg: String) -> void:
	await _s(0.5)
	_fares().call("_park_at", _fares().get("fare").pickup)
	await _s(2.5)
	_fares().call("_park_at", _fares().get("fare").pickup)
	await _until(_busy)
	_cover = _stairs_cam
	_in(seg + "_stairs")
	await _until(func() -> bool: return bool(_fares().call("in_cab_scene")), 60.0)
	_out(seg + "_stairs")
	var t := [0.0]
	_cover = func() -> void:   # closer than the game's own shot, a slow push in
		t[0] += get_process_delta_time()
		_cab(Vector3(-0.1, 0.4, 0.0).lerp(Vector3(-0.05, 0.37, 0.1), smoothstep(0.0, 9.0, t[0])), Vector3(0.3, 0.14, 0.95), 50.0)
	_in(seg + "_cab")
	await _until(func() -> bool: return not _busy())
	_out(seg + "_cab")
	_cover = Callable()


func _shot_exec() -> void:
	_hour(8.2)
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride("EXEC", "m", 2, 1)
	await _boarding("exec")


func _shot_tourist() -> void:
	_hour(9.7)
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride("TOURIST", "f", 1, 5)
	await _boarding("tourist")
	# Down into the smog.
	_car().collision_mask = 0
	_throttle = 0.5
	await _place(Vector3(World.street_centre(-1050.0), World.SMOG_TOP + 45.0, World.street_centre(STREET)), Vector3.RIGHT, 38.0, 4.0)
	_alt = World.SMOG_TOP - 170.0
	var side := Vector3(-13.0, 4.0, 3.5)
	_cover = func() -> void:   # behind it, down into the smog with it
		var p := _car().global_position
		_outside(p + side, p + Vector3(6.0, -1.0, 0.0), 62.0)
	_in("dive")
	await _s(1.0)
	_driver("SELF_SMOG_IN_2")
	await _s(2.2)
	_tap("sonar")
	await _s(3.6)
	_out("dive")


func _shot_vip() -> void:
	_hour(11.7)
	_car().collision_mask = 0
	_throttle = 0.35
	await _place(Vector3(World.street_centre(-1050.0), World.SMOG_TOP - 45.0, World.street_centre(STREET)), Vector3.RIGHT, 30.0, 4.0)
	_alt = World.SMOG_TOP + 140.0
	var eye := _car().global_position + Vector3(62.0, 40.0, 9.0)
	_cover = func() -> void: _outside(eye, _car().global_position, 34.0)
	_in("burst")
	await _s(4.0)
	_out("burst")
	_cover = Callable()
	_drive = false
	await _place(Vector3(World.street_centre(-1050.0), 2000.0, World.street_centre(STREET)), Vector3.RIGHT, 0.0, 4.0)
	_ride("VIP", "f", 6, 1)
	_aboard()
	await _flying_talk("vip", ["PAX_VIP_TALK2_1", "PAX_VIP_TALK2_2_D", "PAX_VIP_TALK2_3"], 2000.0)


## On the way with whoever is aboard: `keys` said, the camera on whoever speaks.
func _flying_talk(seg: String, keys: Array, y := LANES + 50.0, two := false, tail := 0.8) -> void:
	_car().collision_mask = 0
	_throttle = 0.4
	await _place(Vector3(World.street_centre(-1050.0), y, World.street_centre(STREET)), Vector3.RIGHT, 32.0, 3.0)
	_cover = _by_speaker(two)
	if two and not tall:
		_cab(Vector3(0.0, 0.4, -0.12), Vector3(0.02, 0.06, 0.92), 58.0)
	else:
		_cab()
	await _s(1.2)
	_in(seg)
	await _s(0.5)
	_say(keys)
	await _s(0.2)
	await _until(func() -> bool: return not _talk().busy())
	await _s(tail)
	_out(seg)
	_cover = Callable()
	_mirror_full = false


func _shot_elder() -> void:
	_hour(13.3)
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride("ELDER", "m", 5, 3, [], -1, true)
	_aboard()
	await _flying_talk("elder_cab", ["PAX_ELDER_GOOD_1"])
	_drive = false
	_fares().call("_park_at", _fares().get("fare").dropoff)
	await _s(2.5)
	_fares().call("_park_at", _fares().get("fare").dropoff)
	await _until(_busy)
	_cover = _stairs_cam
	_in("elder")
	await _until(func() -> bool: return not _busy(), 60.0)
	_out("elder")
	_cover = Callable()


func _shot_couple() -> void:
	_hour(16.5)
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride("COUPLE", "ff", 1, 4, [4, 1, 7], 6)
	_aboard()
	await _flying_talk("couple", ["PAX_COUPLE_TALK1_1_P2", "PAX_COUPLE_TALK1_2", "PAX_COUPLE_TALK1_4_D"], LANES + 50.0, true)


func _shot_android() -> void:
	_hour(19.6)
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride("ANDROID", "f", 2, 11)
	_aboard()
	await _flying_talk("android", ["PAX_ANDROID_TALK2_1", "PAX_ANDROID_TALK2_2_D", "PAX_ANDROID_TALK2_3", "PAX_ANDROID_TALK2_4_D"])


func _shot_shady() -> void:
	_hour(21.7)
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride("SHADY", "m", 3, 1)
	_aboard()
	await _flying_talk("shady", ["PAX_SHADY_TALK2_1_D", "PAX_SHADY_TALK2_2"])


func _shot_partier() -> void:
	_hour(21.2)
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride("PARTIER", "m", 1, 1, [], 4)
	await _boarding("partier")


## The same seat, the same bump: the Streamer thrilled, the worker not.
func _shot_streamer() -> void:
	_hour(18.0)
	await _rough("STREAMER", "m", 2, 4, "streamer")


func _shot_worker() -> void:
	_hour(18.4)
	await _rough("WORKER", "f", 4, 0, "worker")


func _rough(type: String, sex: String, skin: int, hair: int, seg: String) -> void:
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride(type, sex, skin, hair)
	_aboard()
	_car().collision_mask = 0
	_throttle = 0.5
	await _place(Vector3(World.street_centre(-1050.0), LANES + 50.0, World.street_centre(STREET)), Vector3.RIGHT, 40.0, 3.0)
	_cover = func() -> void: _cab()
	await _s(1.0)
	_in(seg)
	await _s(0.7)
	_car().set("_lean_vel", Vector2(-3.5, 2.0))
	Sfx.play("fs/impact_hard", -4.0)
	await _s(0.35)
	_say(["PAX_%s_ROUGH_1" % type])
	await _s(0.2)
	await _until(func() -> bool: return not _talk().busy())
	await _s(0.6)
	_out(seg)
	_cover = Callable()


## Outside: into a wall and along it, sparks.
func _shot_scrape() -> void:
	_hour(18.2)
	_throttle = 0.35
	var y := World.SMOG_TOP + 70.0
	var street := World.street_centre(STREET)
	await _place(Vector3(-1015.0, y, street), Vector3.RIGHT, 0.0, 4.0)
	# The longest flat stretch of wall on the right, measured with rays: start along it, 1.5 m off.
	var best := [0.0, 0.0, 0.0]   # length, x, wall z
	var from := Time.get_ticks_msec()
	while float(best[0]) < 24.0 and Time.get_ticks_msec() - from < 40000:   # (the towers are still being built)
		await get_tree().physics_frame
		var space := _car().get_world_3d().direct_space_state
		best = [0.0, 0.0, 0.0]
		var run_x := 0.0
		var last_z := 0.0
		for i in 260:
			var x := -1145.0 + i
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, y, street), Vector3(x, y, street + 35.0))
			q.exclude = [_car().get_rid()]
			var hit := space.intersect_ray(q)
			var z := (hit.position as Vector3).z if not hit.is_empty() else 0.0
			if hit.is_empty() or absf(z - last_z) > 0.3:
				run_x = x
				last_z = z
			if not hit.is_empty() and x - run_x > float(best[0]):
				best = [x - run_x, run_x, z]
	await _s(1.0)
	print("[shot] wall ", best)
	await _place(Vector3(float(best[1]) + 4.0, y, float(best[2]) - 2.6), Vector3.RIGHT, 14.0, 0.5)
	_ram = 1.0
	_cover = func() -> void:   # behind it, on the street's side
		var p := _car().global_position
		_outside(p + Vector3(-7.0, 1.4, -3.4), p + Vector3(2.0, 0.2, 0.8), 60.0)
	_in("scrape")
	await _s(3.2)
	_out("scrape")


func _station(type: int, seg: String, line: Callable, line_at: float) -> void:
	var needs := _n("Needs")
	needs.set("fuel", 25.0)
	needs.set("hunger", 80.0)
	needs.set("fatigue", 75.0)
	var st := Stations.nearest(type, _car().global_position)
	var to := Stations.takeoff_xf(st)
	_drive = false
	await _place(to.origin - to.basis.z * 2.0, -to.basis.z, 0.0, 4.0)
	_drive = false
	needs.call("_dock", needs.call("_station_near", _car().global_position))
	_in(seg)
	await _s(3.2)
	_cuts().call("dock_choose", true)
	await _s(line_at)
	line.call()
	await _until(func() -> bool: return not _busy(), 60.0)
	_out(seg)


func _shot_noodles() -> void:
	_hour(13.8)
	await _station(Stations.Type.FOOD, "noodles", func() -> void: _driver("SELF_TIP_GOOD_3"), 13.0)


func _shot_fuel() -> void:
	_hour(19.2)
	await _station(Stations.Type.FUEL, "fuel", func() -> void: _n("Needs").call("yawn"), 12.8)


## The mirror over the whole picture: the line, the fist, the silence, a breath.
func _shot_rage() -> void:
	_hour(20.3)
	var needs := _n("Needs")
	_car().collision_mask = 0
	_throttle = 0.35
	needs.set("rage", 88.0)
	await _place(Vector3(World.street_centre(-1050.0), LANES + 40.0, World.street_centre(STREET)), Vector3.RIGHT, 30.0, 4.0)
	_mirror_full = true
	await _s(1.0)
	needs.set("rage", 88.0)
	needs.set("_since_punch", 0.0)
	_in("rage")
	await _s(0.3)
	var take := "driver_rage_10_f"
	Sfx.voice(take, -2.0)
	await _s(Sfx.voice_stream(take).get_length() + 0.1)
	needs.set("_punch_t", 0.51)
	await _s(2.2)
	_press("breathe", 1.0)
	Input.action_press("breathe")
	await _s(4.2)
	Input.action_release("breathe")
	_out("rage")


## Lights behind, his line, the choice, the chase, a cruiser lost in the smog.
func _shot_police() -> void:
	_hour(21.8)
	var pol := _n("Police")
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride("SHADY", "m", 3, 1)
	_aboard()
	_car().collision_mask = 0
	_throttle = 0.4
	await _place(Vector3(World.street_centre(-1400.0), LANES, World.street_centre(35.0)), Vector3.RIGHT, 40.0, 4.0)
	_calm = false
	pol.set("_grace", 0.0)
	pol.call("_offend", "POLICE_SPEEDING", Economy.FINE_SPEEDING, 1)
	await _s(0.3)
	_cover = func() -> void:
		var p := _car().global_position
		_outside(p + Vector3(7.5, 1.6, 3.4), p - Vector3(20.0, -1.0, 1.0), 55.0)
	_line_up(pol, 14.0)
	_in("lights")
	await _s(7.2)
	_out("lights")
	_cover = func() -> void: _cab()
	_in("cops_cab")
	await _s(0.3)
	_say(["PAX_SHADY_POLICE_2"])
	await _spoken(4.6)
	_out("cops_cab")
	_cover = func() -> void:
		var p := _car().global_position
		_outside(p + Vector3(-9.0, 3.0, 4.0), p + Vector3(6.0, 0.5, 0.0), 60.0)
	_throttle = 0.0
	if not bool(pol.get("_stopped")):
		pol.call("_open_stop")
	_keep = [pol.get("_panel_layer")]
	(pol.get("_panel_layer") as CanvasLayer).visible = true   # (hidden with the rest of the HUD until now)
	await get_tree().process_frame
	await get_tree().process_frame
	var layer := pol.get("_panel_layer") as CanvasLayer   # the game's card is sized for a player's desk: bigger here
	var card := pol.get("_panel") as Control
	var screen := get_viewport().get_visible_rect().size
	var big := minf(2.0 * screen.y / 1080.0, 0.92 * screen.x / maxf(card.size.x, 1.0))
	layer.scale = Vector2(big, big)
	layer.offset = screen / 2.0 * (1.0 - big)
	print("[shot] card ", card.size, " x", big)
	_in("choice")
	await _s(2.6)
	_out("choice")
	_keep = []
	layer.scale = Vector2.ONE
	layer.offset = Vector2.ZERO
	pol.call("_choose", 2)
	_throttle = 0.84
	_boost = true
	await _place(Vector3(World.street_centre(-1400.0), LANES, World.street_centre(35.0)), Vector3.RIGHT, 62.0, 2.0)
	pol.call("_offend", "POLICE_EVADING", Economy.FINE_EVADING, 3)
	pol.set("_head_start", 0.0)   # (the game lets you get away from a stop first: here they stay on the tail)
	_line_up(pol, 1.3)
	_cover = func() -> void:
		var p := _car().global_position
		_outside(p + Vector3(7.0, 2.2, 3.2), p - Vector3(22.0, 0.0, 1.0), 62.0)
	_in("chase")
	for i in 150:
		pol.set("_bust", 0.0)
		await get_tree().process_frame
	_out("chase")
	# From behind, then down into the smog.
	_cover = Callable()
	_n("ChaseCamera").call("snap")
	(_n("ChaseCamera") as Camera3D).make_current()
	_in("behind")
	for i in 60:
		pol.set("_bust", 0.0)
		await get_tree().process_frame
	_alt = World.SMOG_TOP - 60.0
	_throttle = 0.7
	_boost = false
	for i in 105:
		pol.set("_bust", 0.0)
		await get_tree().process_frame
	_out("behind")
	await _until(func() -> bool:
		pol.set("_bust", 0.0)
		var near: Dictionary = pol.call("_nearest_chaser", _car().global_position)
		return not near.is_empty() and World.in_smog((near.node as Node3D).global_position), 6.0)
	var c: Dictionary = pol.call("_nearest_chaser", _car().global_position)
	if not c.is_empty():
		var node := c.node as Node3D
		node.global_position = _car().global_position + Vector3(-11.0, 0.5, 3.5)
		pol.call("_cruiser_crash", c, node.global_position + Vector3(2.4, 0, 0))
		var eye := node.global_position + Vector3(7.0, 2.0, -5.0)
		_cover = func() -> void: _outside(eye, node.global_position, 60.0)
		_in("wreck")
		await _s(2.4)
		_out("wreck")


## The chasers into their box behind the taxi (else they start 300 m back).
func _line_up(pol: Node, far: float) -> void:
	var car := _car()
	var i := 0
	for c: Dictionary in pol.get("_cruisers"):
		if str(c.mode) != "chase":
			continue
		var slot: Vector3 = pol.call("formation_slot", c)
		pol.call("_show", c, car.global_position + (slot * far if far < 5.0 else Vector3(-far - 6.0 * i, 1.5, -2.0)), _dir)
		c.vel = _dir * car.velocity.length()
		i += 1


func _shot_lost() -> void:
	_hour(21.85)
	var pol := _n("Police")
	_car().collision_mask = 0
	_throttle = 0.3
	await _place(Vector3(35.0, 900.0, 105.0), Vector3.RIGHT, 20.0, 4.0)
	_calm = false
	pol.set("_grace", 0.0)
	pol.call("_offend", "POLICE_HIT", Economy.FINE_HIT_COP, 2)
	await _s(0.5)
	pol.call("_lose", true)
	await _until(_busy, 3.0)
	_in("lost")
	await _until(func() -> bool: return not _busy())
	_out("lost")
	_calm = true
	_throttle = 0.0
	_mirror_full = true
	await _place(Vector3(World.street_centre(-1050.0), 900.0, World.street_centre(STREET)), Vector3.RIGHT, 0.0, 1.0)   # (a sign hung in the rear window where the scene ends)
	await _s(0.6)
	_in("lost_driver")
	await _s(0.4)
	_driver("SELF_LOST_COPS_1")
	await _spoken(3.4)
	_out("lost_driver")


func _shot_arrive() -> void:
	_hour(22.0)
	await _place(World.garage_xf(World.HOME_PAD_Y, 1.0, true).origin, Vector3.RIGHT, 0.0, 3.0)
	_drive = false
	_quiet_room = true
	_cuts().call("play_arrive_home", World.garage_xf(World.HOME_PAD_Y, 1.0, false))
	_in("arrive")
	await _until(func() -> bool: return not _busy())
	_out("arrive")


## The global random seed with which the room picks line 1 of `count` next (after `draws` floats).
func _seed_for(count: int, draws := 0) -> void:
	for k in 500:
		seed(k)
		for i in draws:
			randf()
		if randi_range(1, count) == 1:
			seed(k)
			return


func _shot_fridge() -> void:
	var home := await _room(22.1)
	_quiet_room = false
	home.set("_silence", 9.0)
	await _s(0.2)
	_seed_for(5)
	home.call("_play_fridge")
	_in("fridge")
	await _until(func() -> bool: return not _busy())
	_out("fridge")


func _shot_tea() -> void:
	var home := await _room(22.2)
	home.call("_play_tea")
	_in("tea")
	await _until(func() -> bool: return not _busy())
	_out("tea")


func _shot_tv() -> void:
	var home := await _room(22.4)
	_quiet_room = false
	home.set("_silence", 9.0)
	await _s(0.2)
	_seed_for(5, 1)
	home.call("_play_tv")
	_in("tv")
	await _until(func() -> bool: return not _busy())
	_out("tv")


func _shot_bed() -> void:
	var home := await _room(22.6)
	_quiet_room = false
	home.set("_silence", 9.0)
	await _s(0.2)
	_seed_for(3)
	home.call("_play_sleep")
	_in("bed")
	await _spoken(5.2)
	_out("bed")


func _shot_logo() -> void:
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_own.add_child(bg)
	var vs := get_viewport().get_visible_rect().size
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/skyfare_logo.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.size = Vector2(vs.x * (0.62 if not tall else 0.9), vs.y * (0.5 if not tall else 0.3))
	logo.position = Vector2((vs.x - logo.size.x) / 2.0, vs.y * (0.17 if not tall else 0.3))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/neon_flicker.gdshader")
	mat.set_shader_parameter("dim", 1.0)
	logo.material = mat
	_own.add_child(logo)
	var l := Label.new()
	l.text = {"uk": "ОНОВЛЕННЯ", "ru": "ОБНОВЛЕНИЕ"}.get(TranslationServer.get_locale().left(2), "UPDATE") + " " + str(ProjectSettings.get_setting("application/config/version"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(vs.x, 80.0)
	l.position = Vector2(0.0, logo.position.y + logo.size.y + 20.0)
	l.add_theme_font_size_override("font_size", 56)
	l.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	l.modulate.a = 0.0
	_own.add_child(l)
	await _s(0.4)
	_in("logo")
	get_viewport().disable_3d = true
	await _s(0.4)
	Sfx.play("el/neon_buzz", 0.0, 1.0, "Interface")
	for d in [0.1, 0.9, 0.0, 0.7, 0.0]:
		mat.set_shader_parameter("dim", d)
		await _s(0.11)
	await _s(0.7)
	create_tween().tween_property(l, "modulate:a", 1.0, 0.5)
	await _s(4.4)
	_out("logo")


# ---------------------------------------------------------------- the radio trailer (0.8.0; cut: tools/make_radio_trailer.py)
# The station's music, news and adverts are laid on in the cut: here the Music bus is mute and the announcers wait.

func _radio_quiet() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
	var r := _n("Radio")
	r.get("host").set("_next", 999.0)
	r.set("_cop_next", 999.0)
	_way_clear = true


## The taxi's collisions are off in these shots, so nothing stops a car from flying right through it (owner, 2026-12-30: a bike went
## through the cab): whoever is about to is lifted or lowered out of the way, long before it's near.
var _way_clear := false
const CLEAR_ROOM := 7.0    # m between the taxi and the side of a car
const CLEAR_TIME := 4.0    # s ahead

func _clear_way() -> void:
	var me := _car().global_position
	var traffic: Node = null
	for c in get_tree().current_scene.get_children():
		if c.get_script() and str(c.get_script().resource_path).ends_with("/traffic.gd"):
			traffic = c
	if traffic == null:
		return
	var nearest := 1000.0
	for car: Dictionary in traffic.get("_cars"):
		var node: Node3D = car.node
		if not node.visible:
			continue
		var off := node.global_position - me
		var way: Vector3 = (car.fall if car.wreck else (car.dir as Vector3) * float(car.speed)) - _car().velocity
		var half := (car.type.size as Vector3).length() * 0.5
		var t := clampf(-off.dot(way) / maxf(way.length_squared(), 0.01), 0.0, CLEAR_TIME)
		if (off + way * t).length() < half + CLEAR_ROOM:
			node.global_position.y += (half + CLEAR_ROOM + 1.0 - absf(off.y)) * (1.0 if off.y >= 0.0 else -1.0)
			car.climb = 0.0
			car.hop = 0.0
		nearest = minf(nearest, (node.global_position - me).length() - half)
	if nearest < 3.0:
		print("[near] %d %.1f m" % [_frame(), nearest])


## The phone, big, with its Radio app open, bottom left as in the game.
func _radio_phone(big: float) -> void:
	var vs := get_viewport().get_visible_rect().size
	big *= vs.y / 1080.0   # (the same share of the picture in drafts)
	if tall:
		big = 2.1 * vs.x / 1080.0   # (the whole width, over the taxi)
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if c.get_script() and str(c.get_script().resource_path).ends_with("/phone.gd"):
			_keep = [c]
			c.set("_app", "radio")
			c.set("_open", true)
			c.visible = true
			c.scale = Vector2(big, big)
			c.offset = Vector2(0.0, vs.y * (1.0 - big)) if not tall else Vector2(0.0, vs.y * 0.53 - (vs.y - 18.0) * big)


func _behind() -> void:
	_cover = Callable()
	_n("ChaseCamera").call("snap")
	(_n("ChaseCamera") as Camera3D).make_current()


## The needle: a far-off voice, on through the static, Diamond Station.
func _shot_r_dial() -> void:
	_hour(19.6)
	_radio_quiet()
	_car().collision_mask = 0
	_throttle = 0.35
	await _place(Vector3(World.street_centre(-1050.0), LANES + 120.0, World.street_centre(STREET)), Vector3.RIGHT, 30.0)
	_behind()
	var r := _n("Radio")
	r.set("_dial", 87.5)
	r.call("scan", 1)
	_radio_phone(1.7)
	await _s(0.4)
	_in("dial")
	await _s(3.0)
	r.set("_dial", 104.4)
	r.call("scan", 1)
	await _s(4.5)
	_out("dial")


func _shot_r_city() -> void:
	_hour(17.6)
	_radio_quiet()
	_car().collision_mask = 0
	_throttle = 0.5
	await _place(Vector3(World.street_centre(-1050.0), LANES + 160.0, World.street_centre(35.0)), Vector3.RIGHT, 45.0)
	var t := [0.0]
	_cover = func() -> void:
		t[0] += get_process_delta_time()
		var p := _car().global_position
		var a := lerpf(-0.9, 0.7, smoothstep(0.0, 6.5, t[0]))
		_outside(p + Vector3(-9.5 * cos(a), 2.6, 9.5 * sin(a)), p + Vector3(3.0 if not tall else 1.5, 0.4, 0.0), 58.0)
	_in("city")
	await _s(6.5)
	_out("city")
	# The traffic report: the taxi comes at us through the traffic.
	_hour(16.6)
	await _place(Vector3(World.street_centre(-1050.0), LANES + 110.0, World.street_centre(STREET)), Vector3.RIGHT, 40.0)
	_cover = func() -> void:
		var p := _car().global_position
		_outside(p + Vector3(13.0, 2.6, 5.0), p - Vector3(24.0, -2.0, 2.0 if not tall else 3.0), 60.0)   # (tall: nearer the middle, the jam still in the picture)
	_jam()
	await _s(0.3)
	_in("traffic")
	await _s(8.5)
	_out("traffic")
	# Clean air is bad for you: just over the smog.
	_hour(7.2)
	await _place(Vector3(World.street_centre(-1050.0), World.SMOG_TOP + 14.0, World.street_centre(STREET)), Vector3.RIGHT, 40.0)
	_cover = func() -> void:
		var p := _car().global_position
		_outside(p + Vector3(-10.0, 5.5, -4.5), p + Vector3(12.0, -1.0, 1.0 if not tall else 2.0), 60.0)
	await _s(0.3)
	_in("smog")
	await _s(11.5)
	_out("smog")


## Traffic all round the taxi: the game's own cars, called over to its avenue.
func _jam() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var p := _car().global_position
	for c in get_tree().current_scene.get_children():
		if not (c.get_script() and str(c.get_script().resource_path).ends_with("/traffic.gd")):
			continue
		var all: Array = c.get("_cars")
		for i in mini(60, all.size()):
			var car: Dictionary = all[i]
			if car.wreck:
				continue
			var way := 1.0 if i % 2 == 0 else -1.0        # half come along with the taxi, half stream past the camera
			var node: Node3D = car.node
			var side := rng.randf_range(4.5, 13.0) * way  # (keep right)
			node.global_position = Vector3(p.x + (rng.randf_range(-150.0, 2.0) if way > 0.0 else rng.randf_range(-60.0, 520.0)),
				p.y + rng.randf_range(-13.0, 15.0), World.street_centre(p.z) + side)
			node.look_at(node.global_position + Vector3.RIGHT * way, Vector3.UP)
			node.visible = true
			car.parked = false
			car.dir = Vector3.RIGHT * way
			car.speed = _car().velocity.length() + rng.randf_range(-3.0, 3.0) if way > 0.0 else rng.randf_range(24.0, 34.0)
			car.want = car.speed
			car.cruise = car.speed
			car.climb = 0.0
			car.careless = false


## The advert, and the face that listens to it.
func _shot_r_driver() -> void:
	_hour(20.2)
	_radio_quiet()
	_car().collision_mask = 0
	_throttle = 0.4
	await _place(Vector3(World.street_centre(-1050.0), LANES + 60.0, World.street_centre(STREET)), Vector3.RIGHT, 32.0)
	_n("Needs").set("rage", 60.0)
	_mirror_full = true
	await _s(1.2)
	_in("driver")
	await _s(9.0)
	_out("driver")


func _radio_talk(seg: String, type: String, sex: String, skin: int, hair: int, key: String, at: Vector3, model := -1) -> void:
	_radio_quiet()
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride(type, sex, skin, hair, [], model)
	_aboard()
	_car().collision_mask = 0
	_throttle = 0.4
	await _place(at, Vector3.RIGHT, 32.0, 3.0)
	_cab()
	_cover = func() -> void: _cab()
	await _s(1.2)
	_in(seg)
	await _s(0.7)
	_say([key])
	await _s(0.2)
	await _until(func() -> bool: return not _talk().busy())
	await _s(1.2)
	_out(seg)


func _shot_r_exec() -> void:
	_hour(18.6)
	await _radio_talk("exec", "EXEC", "f", 2, 1, "PAX_EXEC_RADIO_CROWN_1", Vector3(World.street_centre(-1050.0), LANES + 60.0, World.street_centre(STREET)))


func _shot_r_shady() -> void:
	_hour(22.2)
	await _radio_talk("shady", "SHADY", "m", 3, 1, "PAX_SHADY_RADIO_SCANNER_1", Vector3(World.street_centre(-1050.0), LANES + 40.0, World.street_centre(STREET)))


func _shot_r_partier() -> void:
	_hour(21.4)
	await _radio_talk("partier", "PARTIER", "m", 1, 1, "PAX_PARTIER_RADIO_MP3_1", Vector3(World.street_centre(-1050.0), LANES + 70.0, World.street_centre(STREET)), 4)


const COAST := World.BEACH_Z - 60.0

func _shot_r_vip() -> void:
	_hour(11.0)
	await _radio_talk("vip", "VIP", "f", 1, 2, "PAX_VIP_RADIO_PALACE_1", Vector3(World.street_centre(-700.0), 45.0, COAST))


func _shot_r_coast() -> void:
	_hour(11.0)
	_radio_quiet()
	_car().collision_mask = 0
	_throttle = 0.45
	await _place(Vector3(World.street_centre(-700.0), 38.0, COAST), Vector3.RIGHT, 38.0)
	_cover = func() -> void:
		var p := _car().global_position
		_outside(p + Vector3(-9.0, 3.4, -5.5), p + Vector3(9.0, -1.0, 5.0), 60.0)
	await _s(0.3)
	_in("coast")
	await _s(5.2)
	_out("coast")
	await _place(Vector3(World.street_centre(-700.0), 30.0, World.SUBURB_Z + 10.0 * World.BLOCK + 35.0), Vector3.RIGHT, 38.0)
	_cover = func() -> void:
		var p := _car().global_position
		_outside(p + Vector3(9.0, 3.8, 6.5), p - Vector3(8.0, 2.0, 3.0), 60.0)
	await _s(0.3)
	_in("villas")
	await _s(5.2)
	_out("villas")


## The patrol that lost somebody in the smog.
func _shot_r_patrol() -> void:
	_hour(21.85)
	_radio_quiet()
	var pol := _n("Police")
	_car().collision_mask = 0
	_throttle = 0.3
	await _place(Vector3(35.0, 900.0, 105.0), Vector3.RIGHT, 20.0, 4.0)
	_calm = false
	pol.set("_grace", 0.0)
	pol.call("_offend", "POLICE_HIT", Economy.FINE_HIT_COP, 2)
	await _s(0.5)
	pol.call("_lose", true)
	await _until(_busy, 3.0)
	_in("patrol")
	await _until(func() -> bool: return not _busy())
	_out("patrol")


## The company's thank-you: the MP3 page.
func _shot_r_award() -> void:
	_hour(6.7)
	_radio_quiet()
	_car().collision_mask = 0
	_throttle = 0.45
	await _place(Vector3(World.street_centre(-1050.0), LANES + 200.0, World.street_centre(35.0)), Vector3.RIGHT, 40.0)
	var r := _n("Radio")
	_n("GameState").get("radio").songs = ["rusty_workhorse_taxi", "thanks_to_the_skyline", "iron_signal"]
	r.call("tune", "mp3")
	_behind()
	_radio_phone(1.7)
	await _s(0.4)
	_in("award")
	await _s(5.5)
	_out("award")


# ---------------------------------------------------------------- the bounce teaser (0.8.0; cut: tools/make_bounce_teaser.py)

## Straight lines across the plots near the taxi with nothing hard in the way: [score, start, direction, towards the street].
## `want` = "lawn" or "green" (hedges, bushes): the line with the most of it under the taxi.
func _soft_lines(want: String) -> Array:
	var space := _car().get_world_3d().direct_space_state
	var c := Vector2i(roundi(_car().global_position.x / World.BLOCK), roundi(_car().global_position.z / World.BLOCK))
	var box := PhysicsShapeQueryParameters3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = Vector3(3.2, 2.6, 3.2)
	box.exclude = [_car().get_rid()]
	var out: Array = []
	for cx in range(c.x - 5, c.x + 6):
		for cz in range(c.y - 4, c.y + 5):
			for p: Dictionary in SuburbGen.plots(Vector2i(cx, cz)):
				var hr: float = p.hr
				if hr < 20.0:
					continue
				for off in range(1, 18):
					var from: Vector3 = (p.centre as Vector3) + (p.front as Vector3) * (float(p.hf) - off) - (p.right as Vector3) * (hr - 2.0)
					from.y = 0.0
					var good := 0
					var hard := 0
					var x := 0.0
					while x < hr * 2.0 - 4.0 and hard == 0:
						var at := from + (p.right as Vector3) * x
						box.transform = Transform3D(Basis((p.right as Vector3), Vector3.UP, (p.front as Vector3)), at + Vector3.UP * 2.1)
						for h in space.intersect_shape(box, 8):
							if not (h.collider as Node).is_in_group("soft"):
								hard += 1
						var ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 6.0, at, 0xFFFFFFFF, [_car().get_rid()]))
						if not ray.is_empty() and (ray.collider as Node).is_in_group("soft"):
							good += int((ray.collider as Node).is_in_group("lawn") == (want == "lawn"))
						x += 1.5
					if hard == 0:
						out.append([good, from, p.right, p.front, hr * 2.0 - 4.0])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return out


var _hop := -1.0          # height of the hops over what it bounced off, m; < 0 = no hopping
var _up_for := 0.0
var _rise := 0.42         # s it climbs after each bounce
var _hops := 0

## Down until it springs off something soft, then up for a moment, again and again; never down onto a road or a driveway.
func _hopping() -> void:
	if _hop < 0.0:
		return
	_up_for -= get_process_delta_time()
	var p := _car().global_position
	var ahead := false
	for k in [0.0, 2.5, 5.0, 7.5]:
		ahead = ahead or SuburbGen.paved(p + _dir * k)
	_alt = 1.0 + _hop if _up_for > 0.0 or ahead else -6.0


func _bounce_ready(hour := 10.5) -> void:
	_hour(hour)
	_radio_quiet()
	_way_clear = false
	_throttle = 0.0
	await _place(Vector3(World.street_centre(-700.0), 40.0, World.BEACH_Z - 4.0 * World.BLOCK), Vector3.RIGHT, 0.0)
	_car().connect("brushed", func(_st: float, green: bool) -> void:
		_up_for = _rise
		_hops += 1
		print("[hop] %d %s" % [_frame(), "green" if green else "lawn"]))
	_car().connect("crashed", func(_st: float) -> void: print("trailer: CRASHED at %d" % _frame()))
	_car().connect("splashed", func(_st: float) -> void:
		_wet = true
		_up_for = _rise
		print("[splash] %d" % _frame()))


func _bounce_line(seg: String, want: String, nth: int, hop: float, secs: float) -> void:
	var lines := _soft_lines(want)
	print("[lines] %s: %d, best %s" % [want, lines.size(), lines.slice(0, 3)])
	if lines.size() <= nth:
		print("trailer: no clear line")
		return
	var l: Array = lines[nth]
	_hop = hop
	_throttle = 0.22
	await _place((l[1] as Vector3) + Vector3.UP * 5.0, l[2], 15.0)
	var street: Vector3 = l[3]
	_cover = func() -> void:
		_hopping()
		var p := _car().global_position
		p.y = 1.5 + p.y * 0.25   # (the camera stays: it's the taxi that jumps)
		_outside(p + _dir * 8.0 + street * 6.0 + Vector3.UP * 3.2, p + Vector3.UP * 0.5, 48.0)
	_in(seg)
	await _s(secs)
	_out(seg)
	_hop = -1.0


func _shot_b_lawn() -> void:
	await _bounce_ready()
	await _bounce_line("lawn", "lawn", 0, 4.0, 4.0)


## What lies on the ground near the taxi, a ray each metre: {Vector2i: top of the hedge or bush there, m}.
func _green_map() -> Dictionary:
	var space := _car().get_world_3d().direct_space_state
	var c := _car().global_position
	var out := {}
	for x in range(int(c.x) - 210, int(c.x) + 211):
		for z in range(int(c.z) - 210, int(c.z) + 211):
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 7.0, z), Vector3(x, 0.0, z), 0xFFFFFFFF, [_car().get_rid()]))
			if not h.is_empty() and (h.collider as Node).is_in_group("soft") and not (h.collider as Node).is_in_group("lawn") and (h.position as Vector3).y > 0.9:
				out[Vector2i(x, z)] = (h.position as Vector3).y
	return out


## Whether the taxi has room from `a` along `dir` for `far` m (only soft things in the way).
func _room_along(a: Vector3, dir: Vector3, far: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = BoxShape3D.new()
	(q.shape as BoxShape3D).size = Vector3(4.5, 5.0, 4.5)
	q.exclude = [_car().get_rid()]
	var x := 0.0
	while x <= far:
		q.transform = Transform3D(Basis(), a + dir * x + Vector3.UP * 3.9)
		for h in _car().get_world_3d().direct_space_state.intersect_shape(q, 8):
			if not (h.collider as Node).is_in_group("soft"):
				return false
		x += 2.0
	return true


## The game's mirror over the whole width and its flight panel, bottom right: both readable on a phone.
func _gameplay_screen() -> void:
	var vs := get_viewport().get_visible_rect().size
	var m := _mirror()
	m.set("mode", 1)
	var k := vs.x / 580.0
	m.scale = Vector2(k, k)
	m.offset = Vector2(-(vs.x - 580.0) * k, 0.0)
	(m.get("_viewport") as SubViewport).size = Vector2i(Vector2(540.0, 180.0) * k)
	var hud: CanvasLayer = (_cuts().get("overlays") as Array)[0]
	hud.visible = true
	var big := 1.7 * vs.x / 1080.0
	hud.scale = Vector2(big, big)
	var keep: Control = hud.get("_cluster")
	hud.offset = Vector2(vs.x * (1.0 - big), vs.y * 0.96 - (keep.position.y + keep.size.y) * big)
	for c in hud.find_children("*", "Control", true, false):
		if c.get_parent() == keep.get_parent() and c != keep:
			c.visible = false


## From the game's own camera, the split mirror on: a steep dive onto a lawn and on, head first, into a round bush.
func _shot_b_game() -> void:
	await _bounce_vip()
	var green := _green_map()
	var found: Array = []
	for k: Vector2i in green:
		if not (green.has(k + Vector2i(1, 0)) and green.has(k + Vector2i(0, 1)) and green.has(k + Vector2i(1, 1))) or green[k] < 1.5:
			continue
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var dir := Vector3(d.x, 0, d.y)
			var at := Vector3(k.x + 0.5, 0.0, k.y + 0.5)
			var ok := true
			for x in range(4, 38):   # nothing but lawn before it
				for w in [-2, 0, 2]:
					var g := k - d * x + Vector2i(d.y, d.x) * int(w)
					ok = ok and not green.has(g) and not SuburbGen.paved(Vector3(g.x, 0, g.y)) and SuburbGen.pool_at(Vector3(g.x, 0, g.y), -1.0) == 0.0
			if ok and _room_along(at - dir * 36.0, dir, 48.0):
				var land := at - dir * LAND_BEFORE
				for h in range(6, 46, 4):   # the way down
					ok = ok and _room_along(land - dir * (h * DIVE_SLOPE) + Vector3.UP * (h - 3.0), dir, 1.0)
				if ok:
					found.append([green[k], at, dir])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("[lines] dives %d %s" % [found.size(), found.slice(0, 3)])
	if found.is_empty():
		print("trailer: no place to dive")
		return
	var at: Vector3 = found[0][1]
	var dir: Vector3 = found[0][2]
	_keep = [(_cuts().get("overlays") as Array)[0]]
	_mirror_game = true
	_throttle = 0.42
	await _place(at - dir * (LAND_BEFORE + 40.0 * DIVE_SLOPE) + Vector3.UP * 42.0, dir, 23.0)
	_behind()
	_alt = 42.0
	_hops = 0
	_rise = 0.0
	_in("game")
	await _s(0.35)
	_alt = -60.0
	await _until(func() -> bool: return _hops > 0, 4.0)
	_throttle = 0.0     # the landing throws it up: ease off, settle, then full speed at the bush
	_alt = -4.0
	await _s(0.45)
	_throttle = 1.0
	await _until(func() -> bool: return (at - _car().global_position).dot(dir) < 12.0, 4.0)
	await _until(func() -> bool: return _car().velocity.dot(dir) < 6.0, 2.0)   # into it
	_alt = 1.0
	_throttle = 0.35
	print("[bush] %d at %.1f m, %.1f high" % [_frame(), (at - _car().global_position).dot(dir), _car().global_position.y])
	await _s(0.55)
	_alt = 9.0     # over it
	await _s(1.1)
	_out("game")


var _wet := false     # it has been in the water

func _bounce_vip() -> void:
	_hour(10.5)
	await _place(Vector3(World.street_centre(-1050.0), LANES, World.street_centre(STREET)), Vector3.RIGHT, 0.0)
	_drive = false
	_ride("VIP", "f", 1, 2)
	_aboard()
	await _bounce_ready()


func _as_played() -> void:
	_keep = [(_cuts().get("overlays") as Array)[0]]
	_mirror_game = true
	_behind()


## The hedge again, from behind.
func _shot_g_hedge() -> void:
	await _bounce_vip()
	var green := _green_map()
	var found: Array = []
	for k: Vector2i in green:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var n := 0
			while not green.has(k - d) and green.has(k + d * n):
				n += 1
			if n >= 40 and _room_along(Vector3(k.x, 0, k.y) - Vector3(d.x, 0, d.y) * 10.0, Vector3(d.x, 0, d.y), n + 8):
				found.append([n, Vector3(k.x, green[k], k.y), Vector3(d.x, 0, d.y)])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("[lines] hedges %d %s" % [found.size(), found.slice(0, 3)])
	var dir: Vector3 = found[0][2]
	_throttle = 0.25
	_rise = 0.36
	await _place((found[0][1] as Vector3) + dir * 1.0 + Vector3.UP * 4.0, dir, 15.0)
	_as_played()
	_cover = func() -> void:
		_up_for -= get_process_delta_time()
		_alt = 6.0 if _up_for > 0.0 else -6.0
	_in("hedge")
	await _s(3.0)
	_out("hedge")


## A dive into a pool from behind, and hopping in it.
func _shot_g_pool() -> void:
	await _bounce_vip()
	var c := Vector2i(roundi(_car().global_position.x / World.BLOCK), roundi(_car().global_position.z / World.BLOCK))
	var found: Array = []
	for cx in range(c.x - 5, c.x + 6):
		for cz in range(c.y - 4, c.y + 4):
			for p: Dictionary in SuburbGen.plots(Vector2i(cx, cz)):
				var to: Vector3 = (p.house.pos as Vector3) - (p.centre as Vector3)
				var r := SuburbGen._pool(p, to.dot(p.right), to.dot(p.front), p.house.size.x, p.house.size.z)
				if minf(r.size.x, r.size.y) < 7.0:
					continue
				var m := r.get_center()
				var at: Vector3 = (p.centre as Vector3) + (p.right as Vector3) * m.x + (p.front as Vector3) * m.y
				at.y = 0.0
				for d: Vector3 in [p.right, -(p.right as Vector3), p.front, -(p.front as Vector3)]:
					var long := r.size.x if absf(d.dot(p.right)) > 0.5 else r.size.y
					var into := at - d * (long * 0.5 - 3.0)
					var ok := _room_along(into, d, long - 6.0)
					for h in range(4, 34, 2):
						ok = ok and _room_along(into - d * (h * POOL_SLOPE) + Vector3.UP * (h - 2.0), d, 1.0)
					# The camera's place behind the taxi while it hops must be free too.
					ok = ok and _room_along(at - d * 9.0 + Vector3.UP * 1.5, d, 6.0)
					if ok:
						found.append([long * minf(r.size.x, r.size.y), into, d, at, long])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("[lines] pools %d %s" % [found.size(), found.slice(0, 3)])
	if found.is_empty():
		print("trailer: no pool to dive into")
		return
	var into: Vector3 = found[0][1]
	var dir: Vector3 = found[0][2]
	var at: Vector3 = found[0][3]
	_throttle = 0.33
	await _place(into - dir * 24.0 * POOL_SLOPE + Vector3.UP * 25.0, dir, 18.0)
	_as_played()
	_alt = 25.0
	_hops = 0
	_rise = 0.45
	_up_for = 0.0
	_in("pool")
	await _s(0.1)
	_alt = -60.0
	await _until(func() -> bool: return float(_car().global_position.y) < 2.0, 4.0)
	_cover = func() -> void:   # hop on the spot, gently on towards the pool's middle
		_up_for -= get_process_delta_time()
		_alt = 5.5 if _up_for > 0.0 else -6.0
		_throttle = clampf((at - _car().global_position).dot(dir) * 0.02, 0.0, 0.12)
	# The driver's own remark, as in the game (self_talk.gd _on_splashed): 0.7 s after the splash, with the lips.
	await _until(func() -> bool: return _wet, 2.0)
	await _s(0.7)
	_talk().play([Passengers.line("SELF_WATER_1", true, true)], "self", true)
	print("[say] %d" % _frame())
	await _s(0.2)
	await _until(func() -> bool: return not _talk().busy(), 8.0)
	print("[said] %d" % _frame())
	_cover = Callable()   # and away over the house
	_throttle = 0.0
	_alt = 60.0
	await _s(0.35)
	_throttle = 0.8
	await _s(1.0)
	_out("pool")


const POOL_SLOPE := 0.42
const LAND_BEFORE := 32.0    # m before the bush
const DIVE_SLOPE := 0.55     # m forward for each m down

## Down onto a round bush, and off it.
func _shot_b_bush() -> void:
	await _bounce_ready()
	var green := _green_map()
	var found: Array = []
	for k: Vector2i in green:
		var wide := 0
		for d: Vector2i in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]:
			wide += int(green.has(k + d))
		if wide > 0 or not (green.has(k + Vector2i(1, 0)) and green.has(k + Vector2i(0, 1))):
			continue
		for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT]:
			if _room_along(Vector3(k.x, 0, k.y) - d * 14.0, d, 30.0):
				found.append([green[k], Vector3(k.x + 0.5, green[k], k.y + 0.5), d])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("[lines] bushes %d %s" % [found.size(), found.slice(0, 3)])
	var at: Vector3 = found[0][1]
	var dir: Vector3 = found[0][2]
	var side := Vector3.BACK
	_throttle = 0.22
	await _place(at - dir * 13.0 + Vector3.UP * 6.0, dir, 15.0)
	_cover = func() -> void:
		_up_for -= get_process_delta_time()
		var p := _car().global_position
		var left := (at - p).dot(dir)
		_alt = 6.5 if _up_for > 0.0 else (6.0 if left > 6.5 and _hops == 0 else -6.0)
		var c := p.lerp(at, 0.35)
		c.y = 1.2 + p.y * 0.25
		_outside(c + dir * 8.5 + side * 6.5 + Vector3.UP * 2.8, c + Vector3.UP * 0.5, 48.0)
	_rise = 0.5
	_hops = 0
	_in("bush")
	await _until(func() -> bool: return _hops > 0, 2.0)
	Engine.time_scale = 0.5
	await _s(0.9)
	Engine.time_scale = 1.0
	await _s(1.1)
	_out("bush")


## Hop after hop along the top of a hedge.
func _shot_b_hedge() -> void:
	await _bounce_ready()
	var green := _green_map()
	var found: Array = []
	for k: Vector2i in green:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			if green.has(k - d):
				continue
			var n := 0
			while green.has(k + d * n):
				n += 1
			if n >= 24 and _room_along(Vector3(k.x, 0, k.y), Vector3(d.x, 0, d.y), n):
				for to: Vector3 in [Vector3(-d.y, 0, d.x), Vector3(d.y, 0, -d.x)]:   # the camera's side: no trees or lamps in between
					if _room_along(Vector3(k.x, 0, k.y) + to * 3.5, Vector3(d.x, 0, d.y), n + 8) and _room_along(Vector3(k.x, 0, k.y) + to * 6.5, Vector3(d.x, 0, d.y), n + 8):
						found.append([n, Vector3(k.x, green[k], k.y), Vector3(d.x, 0, d.y), to])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("[lines] hedges %d %s" % [found.size(), found.slice(0, 3)])
	var at: Vector3 = found[0][1]
	var dir: Vector3 = found[0][2]
	var side: Vector3 = found[0][3]
	_throttle = 0.22
	await _place(at + dir * 1.0 + Vector3.UP * 4.0, dir, 15.0)
	_rise = 0.36
	_cover = func() -> void:
		_up_for -= get_process_delta_time()
		_alt = 6.0 if _up_for > 0.0 else -6.0
		var c := _car().global_position
		c.y = 1.6 + c.y * 0.25
		_outside(c + dir * 8.0 + side * 6.0 + Vector3.UP * 3.0, c + Vector3.UP * 0.5, 48.0)
	_in("hedge")
	await _s(3.2)
	_out("hedge")


## Into the biggest pool near by, in slow motion, out and in once more.
func _shot_b_pool() -> void:
	await _bounce_ready()
	var c := Vector2i(roundi(_car().global_position.x / World.BLOCK), roundi(_car().global_position.z / World.BLOCK))
	var best := 0.0
	var at := Vector3.ZERO
	var plot := {}
	for cx in range(c.x - 5, c.x + 6):
		for cz in range(c.y - 4, c.y + 4):
			for p: Dictionary in SuburbGen.plots(Vector2i(cx, cz)):
				var to: Vector3 = (p.house.pos as Vector3) - (p.centre as Vector3)
				var r := SuburbGen._pool(p, to.dot(p.right), to.dot(p.front), p.house.size.x, p.house.size.z)
				if minf(r.size.x, r.size.y) > best:
					best = minf(r.size.x, r.size.y)
					var m := r.get_center()
					plot = p
					at = (p.centre as Vector3) + (p.right as Vector3) * m.x + (p.front as Vector3) * m.y
	at.y = 0.0
	print("[pool] %.1f m wide at %s" % [best, at])
	var dir: Vector3 = plot.right
	var away: Vector3 = -(plot.front as Vector3)   # behind the house
	_throttle = 0.0
	await _place(at - dir * 9.0 + Vector3.UP * 9.0, dir, 11.0, 2.5)
	_throttle = 0.16
	_hop = 4.0
	_rise = 0.45
	_cover = func() -> void:
		_hopping()
		var m := at.lerp(_car().global_position, 0.6)
		_outside(at + dir * 8.5 + away * 5.0 + Vector3.UP * 3.0, Vector3(m.x, 1.0 + _car().global_position.y * 0.45, m.z), 46.0)
	_in("pool")
	await _until(func() -> bool: return _car().global_position.y < 2.2, 4.0)
	_throttle = 0.0
	Engine.time_scale = 0.45
	await _s(2.2)
	Engine.time_scale = 1.0
	await _s(3.6)
	_out("pool")
