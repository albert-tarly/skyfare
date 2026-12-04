extends Node
## `-- --new-game --auto-traits --reel-chase`: a 1-minute vertical reel in two halves (render:
## tools/render_reel.ps1 -Chase). Plays the real game in the hidden slot 0.
## A bad shift: out of the leasing depot (garage cut-in), a fare in the back, scraping the walls in the
## Lanes up to 60 % damage, the driver boils over (two DRIVER_RAGE outbursts, subtitled, the mirror in
## split mode so his face and the passenger show big), then holds V and breathes it off.
## The Sky Patrol (no rage here):
##   1. a manhunt down a Lanes street, the cruisers in their box (tracking shot from ahead),
##   2. dive into the smog: a chaser hits something and falls burning (a fixed shot by the wreck),
##   3. they lose you: the smog "lost them" cut-in (searchlight, the knock on the monitor, his line),
##   4. a run over the beach toward the sea ends in a bust: the arrest cut-in with the winch.
## Cut-ins with a slow build-up are played faster (Engine.time_scale) up to their best moment.

const PoliceScript := preload("res://scripts/police.gd")
const END_AT := 60.0
const LANES_Y := World.SMOG_TOP + 38.0
const SMOG_Y := World.SMOG_TOP - 45.0
const COAST_Y := 28.0
const SMOG_FAST := 3.0               # time scale for the smog cut-in's creeping part ...
const ARREST_FAST := 3.0             # ... and the arrest's approach (until the rights)
const RIGHTS_SHOWN := 2.4            # s of the rights before the end card
const DAMAGE_STEPS := [22.0, 41.0, 60.0]   # first half: damage after each wall hit ...
const RAGE_STEPS := [45.0, 66.0, 86.0]     # ... and rage
const BREATHE_FOR := 4.1             # s holding V: two breaths

var _t := 0.0
var _phase := ""
var _pt := 0.0                       # time in the phase (scaled by time_scale: cut-in time)
var _layer: CanvasLayer
var _fade: ColorRect
var _caption: Label
var _sub: Label
var _cam: Camera3D
var _cam_mode := "ahead"
var _held: Dictionary = {}
var _drive := false
var _dir := Vector3.RIGHT            # the street the taxi flies along
var _line := Vector3.ZERO            # a point on its centre line
var _alt := LANES_Y
var _throttle := 1.0
var _boost := false
var _crashed := false
var _crash_pt := 0.0
var _wreck: Node3D               # the crashed cruiser the wreck shot watches
var _wreck_eye := Vector3.ZERO
var _rage_set := -1.0                # >= 0: rage held here every frame
var _ram := 0.0                      # first half: steer into the wall on this side (+1 / -1); 2 = waiting for a wall close by
var _hits := 0
var _next_line := 0.0                # rage phase: when the next outburst may start
var _lines_left: Array[int] = [1, 8]   # the two shortest takes
var _end_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100
	process_physics_priority = -100   # inputs land before the car reads them
	TranslationServer.set_locale("en")
	var want := Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	if DisplayServer.window_get_size() != want:
		DisplayServer.window_set_size(want)
	_layer = CanvasLayer.new()
	_layer.layer = 60
	add_child(_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_fade)
	_caption = _label(470.0, 64, Color(1.0, 0.86, 0.35))
	_sub = _label(-820.0, 50, Color(1.0, 0.55, 0.5))   # above the split-screen mirror
	_sub.set_anchors_preset(Control.PRESET_BOTTOM_WIDE, true)
	_sub.offset_top = -820.0
	_sub.offset_bottom = -620.0
	_cam = Camera3D.new()
	_cam.keep_aspect = Camera3D.KEEP_WIDTH
	_cam.fov = 74.0
	_cam.far = 4000.0
	add_child(_cam)
	_go("lease")


func _label(top: float, size: int, color: Color) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = top
	l.offset_bottom = top + 200.0
	l.offset_left = 60.0
	l.offset_right = -60.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08))
	l.add_theme_constant_override("outline_size", 16)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 6)
	l.modulate.a = 0.0
	_layer.add_child(l)
	return l


func _go(p: String) -> void:
	_phase = p
	_pt = 0.0
	print("[reel] %5.1f s  %s" % [_t, p])


# ---------------------------------------------------------------- helpers

func _n(path: String) -> Node:
	return get_parent().get_node_or_null(path)


func _car() -> CharacterBody3D:
	return _n("Car") as CharacterBody3D


func _police() -> Node:
	return _n("Police")


func _show_text(l: Label, text: String, hold: float) -> void:
	l.text = text
	var tw := create_tween()
	l.modulate.a = 0.0
	tw.tween_property(l, "modulate:a", 1.0, 0.25)
	tw.tween_interval(hold)
	tw.tween_property(l, "modulate:a", 0.0, 0.35)


func _say(text: String, hold := 2.0) -> void:
	_show_text(_caption, text, hold)


## One of the driver's rage outbursts (the game's own takes), subtitled.
func _rage(n: int) -> float:
	var female := str(Models.PEOPLE[posmod(Career.look, Models.PEOPLE.size())]).get_file().begins_with("F_")
	var line := "driver_rage_%d_%s" % [n, "f" if female else "m"]
	var take := Sfx.voice_stream(line)
	Sfx.voice(line, -2.0)
	var length := take.get_length() if take else 2.5
	_show_text(_sub, tr("DRIVER_RAGE_%d" % n), length - 0.3)
	return length


func _fade_to(a: float, time: float) -> void:
	create_tween().tween_property(_fade, "color:a", a, time)


func _tap(action: String) -> void:
	Input.action_press(action)
	get_tree().create_timer(0.1, true, true).timeout.connect(Input.action_release.bind(action))


func _press(action: String, strength: float) -> void:
	strength = clampf(strength, 0.0, 1.0)
	if strength > 0.01:
		Input.action_press(action, strength)
		_held[action] = true
	elif _held.has(action):
		Input.action_release(action)
		_held.erase(action)


func _release_all() -> void:
	for a: String in _held:
		Input.action_release(a)
	_held.clear()


func _busy() -> bool:
	return _n("Cutscenes").get("busy") as bool


## The taxi at `at`, flying along `dir`, already at speed; its street's centre line through `at`.
func _place(at: Vector3, dir: Vector3, speed: float) -> void:
	var car := _car()
	car.call("place", Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), at))
	car.velocity = dir * speed
	_dir = dir
	_line = at
	_alt = at.y
	_drive = true


## A chase on: heat `level`, and the chasers lined up just behind the taxi instead of 300 m back.
func _chase(level: int) -> void:
	var pol := _police()
	pol.set("_grace", 0.0)
	pol.call("_offend", "POLICE_SPEEDING", Economy.FINE_SPEEDING, level)
	var car := _car()
	var p := car.global_position
	for c: Dictionary in pol.get("_cruisers"):   # straight into their box behind the taxi
		if str(c.mode) != "chase":
			continue
		var at: Vector3 = p + pol.call("formation_slot", c) * 1.3
		pol.call("_show", c, at, _dir)
		c.vel = _dir * car.velocity.length()


## The rear-view mirror: 0 corner inset, 1 split screen (big: the driver's face, the passenger).
func _mirror(mode: int) -> void:
	for c in get_parent().get_children():
		if c is CanvasLayer and c.get_script() and (c.get_script() as Script).resource_path.ends_with("rear_view.gd"):
			c.set("mode", mode)
			c.call("_apply_mode")


## First half: a wall hit while ramming counts as the next damage / rage step.
func _on_crashed(_strength: float) -> void:
	if _ram == 0.0 or _hits >= DAMAGE_STEPS.size():
		return
	_car().set("damage", DAMAGE_STEPS[_hits])
	_rage_set = RAGE_STEPS[_hits]
	_hits += 1
	_ram = 0.0
	print("[reel] wall hit %d at %.1f s, damage %d %%" % [_hits, _t, int(_car().get("damage"))])


func _nearest_chaser() -> Dictionary:
	return _police().call("_nearest_chaser", _car().global_position)


# ---------------------------------------------------------------- timeline

func _process(delta: float) -> void:
	_t += delta / maxf(Engine.time_scale, 0.01)
	var before := _pt   # (not _pt - delta: rounding can skip a step that falls right on a frame)
	_pt += delta
	var at := func(time: float) -> bool: return _pt >= time and before < time
	if _car() == null:
		return
	_tidy_screen()
	var needs := _n("Needs")
	if _rage_set >= 0.0:
		needs.set("rage", _rage_set)   # (never 100: that punches the dashboard)
	needs.set("_chatter_t", 999.0)   # the reel picks the outbursts
	if _phase in ["lease", "cut", "ride", "rage", "breathe"]:
		_police().set("_grace", 99.0)          # no police in the first half
		_police().set("_damage_grace", 99.0)
		_car().set("sonar_health", 100.0)   # hard hits wear the sonar: no "sonar down" toasts here
	if _phase in ["intro", "lanes", "dive"]:
		_police().set("_bust", 0.0)   # no bust before the coast
	match _phase:
		"lease":
			if at.call(0.05):
				_n("GameState").set("total_minutes", 13.0 * 60.0 + 10.0)   # 19:10: dusk
				_car().connect("crashed", _on_crashed)
				var inside := World.garage_xf(World.LEASE_PAD_Y, -1.0, false)
				_car().call("place", inside)
				_n("Cutscenes").call("play_leave_garage", inside, World.garage_xf(World.LEASE_PAD_Y, -1.0, true), true)
				_fade_to(0.0, 0.3)
			if at.call(0.7):
				_say("Fly-By-Night Leasing.\n%s a day." % Economy.money(Economy.LEASE), 2.4)
			if _pt > 1.0 and not _busy():
				_fade_to(1.0, 0.25)
				_go("cut")
		"cut":   # down to the low Lanes, where the towers stand close on both sides
			if at.call(0.3):
				_place(Vector3(World.street_centre(-2100.0), World.SMOG_TOP + 70.0, World.street_centre(-35.0)), Vector3.RIGHT, 40.0)
				_throttle = 0.75
				_boost = false
				_car().call("set_passenger", true, Color(0.95, 0.3, 0.55))
				(_n("ChaseCamera") as Node).call("snap")
			if at.call(0.6):
				_fade_to(0.0, 0.3)
				_go("ride")
		"ride":
			if at.call(0.3):
				_say("A fare in the back.\nTraffic everywhere.", 2.0)
			for k in 3:   # three swerves into a wall, 2.2 s apart (each waits for a wall within reach)
				if at.call(1.6 + 2.2 * k):
					_ram = 2.0
			if at.call(4.4):
				_say("Every scrape is on your bill.", 2.0)
			if (_hits >= 3 and _pt > 7.6) or _pt > 11.0:
				_throttle = 0.0
				_ram = 0.0
				_mirror(1)
				_rage_set = 88.0
				_next_line = 0.6
				_say("%d %% damage.\nThe driver's had enough." % int(_car().get("damage")), 2.0)
				_go("rage")
		"rage":
			if _pt >= _next_line:
				if _lines_left.is_empty():
					_say("Hold V:\nbreathe.", 2.4)
					_rage_set = -1.0
					_press("breathe", 1.0)
					_go("breathe")
				else:
					var take := _rage(_lines_left.pop_front())
					_next_line = _pt + take + 0.3
		"breathe":
			if at.call(BREATHE_FOR):
				_press("breathe", 0.0)
			if at.call(BREATHE_FOR + 0.8):
				_fade_to(1.0, 0.4)
			if at.call(BREATHE_FOR + 1.3):
				_go("intro")
		"intro":
			if at.call(0.05):
				var car := _car()
				car.call("set_passenger", false)
				car.call("repair")
				_police().call("_clear")
				_mirror(0)
				_rage_set = 0.0
				_n("GameState").set("total_minutes", 13.0 * 60.0 + 20.0)
				_place(Vector3(World.street_centre(-1400.0) + 0.0, LANES_Y, World.street_centre(35.0)), Vector3.RIGHT, 60.0)
				_throttle = 0.84   # ~300 km/h: red on the speedometer, a manhunt cruiser is a little faster
				_boost = true
				_car().collision_mask = 0   # the reel's flight never bumps into anything
				(_n("ChaseCamera") as Node).call("snap")
			if at.call(0.3):
				_say("Then one night:\nTHE SKY PATROL.", 1.5)
			if at.call(1.4):
				_chase(3)
			if at.call(2.0):
				_fade_to(0.0, 0.4)
				_go("lanes")
		"lanes":
			if at.call(6.5):
				_say("Way out #1:\ndive into the smog", 2.0)
				_alt = SMOG_Y
				_throttle = 0.68
				_boost = false
				_go("dive")
		"dive":
			if not _crashed and _pt > 3.2:
				var c := _nearest_chaser()
				if not c.is_empty() and World.in_smog((c.node as Node3D).global_position):
					_crashed = true
					_crash_pt = _pt
					var node := c.node as Node3D
					var p := _car().global_position
					node.global_position = p - _dir * 11.0 + Vector3(-_dir.z, 0.0, _dir.x) * 3.5 + Vector3.UP * 0.5
					_police().call("_cruiser_crash", c, node.global_position + _dir * 2.4)
					_wreck = node   # a fixed shot by the crash: the wreck falls away burning, the taxi flies on
					_wreck_eye = node.global_position + _dir * 7.0 - Vector3(-_dir.z, 0.0, _dir.x) * 5.0 + Vector3.UP * 2.0
					_cam_mode = "wreck"
			if (_crashed and _pt > _crash_pt + 1.9) or _pt > 8.0:
				_drive = false
				_release_all()
				_police().call("_lose", true)
				Engine.time_scale = SMOG_FAST
				_say("Way out #2:\nthey lose you", 1.6)
				_go("smog")
		"smog":
			if _pt > PoliceScript.CAB_FROM - 0.4:
				Engine.time_scale = 1.0
			if at.call(10.0):
				_fade_to(1.0, 0.3)
			if at.call(10.35):
				_tap("confirm")
			if _pt > 10.5 and not _busy():
				_go("coast_in")
		"coast_in":
			if at.call(0.05):
				_place(Vector3(World.street_centre(35.0), COAST_Y, World.BEACH_Z - 2.0 * World.BLOCK), Vector3.BACK, 68.0)
				_throttle = 0.7    # a heat-2 cruiser (74 m/s) keeps up
				_boost = true
				_cam_mode = "side"
				(_n("ChaseCamera") as Node).call("snap")
			if at.call(0.5):
				_chase(2)
			if at.call(0.9):
				_fade_to(0.0, 0.35)
				_say("Way out #3:\nrun for the sea...", 1.7)
				_go("coast")
		"coast":
			if at.call(3.6):
				_say("...or get busted.", 1.8)
				_drive = false
				_release_all()
				_police().call("_busted")
				Engine.time_scale = ARREST_FAST
				_go("arrest")
		"arrest":
			if _pt > PoliceScript.RIGHTS_FROM - 0.3:
				Engine.time_scale = 1.0
			if at.call(PoliceScript.RIGHTS_FROM + RIGHTS_SHOWN):
				_end_card()
				_end_t = maxf(END_AT, _t + 2.5)
				_go("end")
		"end":
			if _t >= _end_t:
				_release_all()
				Engine.time_scale = 1.0
				get_tree().quit()
	_camera(delta)


## No skip hint, no phone; cut-in cameras hold the width in portrait.
func _tidy_screen() -> void:
	for c in get_parent().get_children():
		if c is CanvasLayer and c.get_script() and (c.get_script() as Script).resource_path.ends_with("phone.gd"):
			(c as CanvasLayer).visible = false
	var cuts := _n("Cutscenes")
	for l in cuts.find_children("*", "Label", true, false):
		if (l as Label).text == tr("CUT_SKIP"):
			(l as Label).visible = false
	var cam := get_viewport().get_camera_3d()
	if cam and cam != _cam and _busy() and cam.keep_aspect != Camera3D.KEEP_WIDTH:
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		cam.fov = 70.0


## The reel's own camera while flying: ahead of the taxi looking back at it and the cruisers
## ("ahead"), behind and above it watching the wreck ("back"), or alongside over the suburbs ("side").
func _camera(_delta: float) -> void:
	if _busy() or not _phase in ["intro", "lanes", "dive", "coast_in", "coast"]:
		return
	var car := _car()
	var p := car.global_position
	var fwd := _dir
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var eye: Vector3
	var look: Vector3
	match _cam_mode:
		"ahead":
			eye = p + fwd * 7.0 + side * 3.2 + Vector3.UP * 2.2
			look = p - fwd * 22.0 - side * 1.0
		"back":
			eye = p + fwd * 5.0 - side * 2.0 + Vector3.UP * 2.5
			look = p - fwd * 13.0 + side * 1.0 + Vector3.DOWN * 1.0
		"wreck":
			eye = _wreck_eye
			look = _wreck.global_position if is_instance_valid(_wreck) and _wreck.visible else p
		"side":
			eye = p + fwd * 7.0 + side * 8.5 + Vector3.UP * 2.0
			look = p - fwd * 9.0 + Vector3.DOWN * 1.0
	_cam.global_position = eye
	_cam.look_at(look, Vector3.UP)
	_cam.make_current()


func _physics_process(_delta: float) -> void:
	var car := _car()
	if not _drive or car == null or car.get("scripted"):
		if not _held.is_empty():
			_release_all()
		return
	var p := car.global_position
	var right := car.global_transform.basis.x
	_press("throttle", 0.3 if _ram != 0.0 else _throttle)   # swerving: slow, or the wall is gone by
	_press("boost", 1.0 if _boost else 0.0)
	var e := (_line - p).dot(right)
	if _ram != 0.0:   # swerve into the nearer wall within 35 m, through its face
		var best := INF
		for sgn: float in ([_ram] if _ram != 2.0 else [1.0, -1.0]):
			var side := Vector3(-_dir.z, 0.0, _dir.x) * sgn
			var q := PhysicsRayQueryParameters3D.create(p, p + side * 35.0, World.LAYER_WORLD, [car.get_rid()])
			var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty() and p.distance_to(hit.position) < best:
				best = p.distance_to(hit.position)
				_ram = sgn
				e = ((hit.position as Vector3) + side * 6.0 - p).dot(right)
		if best == INF and _ram != 2.0:   # gone past it: wait for the next wall
			_ram = 2.0
	var lat := clampf(e * 1.2 - car.velocity.dot(right) * 0.6, -36.0, 36.0) / float(car.get("strafe_speed"))
	if absf(_ram) == 1.0:   # a real hit: no easing off before the wall
		lat = signf(e) * 0.6
	_press("strafe_right", lat)
	_press("strafe_left", -lat)
	var climb_speed: float = car.get("climb_speed")
	var lift := clampf((_alt - p.y) * 1.2, -climb_speed, climb_speed) / climb_speed
	_press("climb", lift)
	_press("descend", -lift)


func _end_card() -> void:
	var card := Control.new()
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.modulate.a = 0.0
	_layer.add_child(card)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.06, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(bg)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(centre)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 40)
	centre.add_child(box)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/skyfare_logo.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(940, 400)
	box.add_child(logo)
	for line: Array in [["Outfly the Sky Patrol.", 64, Color(1.0, 0.86, 0.35)],
			["In development", 44, Color(0.75, 0.8, 0.95)]]:
		var l := Label.new()
		l.text = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", line[1])
		l.add_theme_color_override("font_color", line[2])
		box.add_child(l)
	create_tween().tween_property(card, "modulate:a", 1.0, 0.6)
