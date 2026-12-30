extends Node
## `-- --reel-update --lang=en`: a vertical ~1 minute promo of update 0.7.1 (render: tools/render_reel.ps1 -Update).
## Plays the real game in the hidden slot 0, cut together under quick fades:
##   1. the new neon logo over the title city, blinking with its buzz,
##   2. the Driver screen: "Random character" a few times, then dyed hair,
##   3. the Navi app: the phone's third tab, route to the nearest fuel (teal line + beam),
##   4. grid turns: one tap = 45 degrees, two taps = into the cross street,
##   5. a dive into the sea: splash, the driver's line, back out,
##   6. a same-sex couple picked up on the stairs, their hello,
##   7. the end card.
## Lives under the tree root (main.gd) so it survives the scene reload from the menu into the game.

const MenuScript := preload("res://scripts/menu.gd")
const LANES_Y := World.SMOG_TOP + 70.0
const COUPLE := "mm"                 # which couple the reel shows (Fares._only_couple)
const STAIRS_FAST := 1.8             # time scale for the stairs walk before anyone speaks
const END_HOLD := 5.0

var _t := 0.0
var _phase := ""
var _pt := 0.0
var _layer: CanvasLayer
var _fade: ColorRect
var _caption: Label
var _sub: Label
var _held: Dictionary = {}
var _drive := false
var _dir := Vector3.RIGHT
var _line := Vector3.ZERO
var _alt := LANES_Y
var _throttle := 0.0
var _hold_line := true
var _end_t := 0.0
var _splashed := false
var _mask := 1
var _master_db := 0.0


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
	_caption = _make_label(380.0, 64, Color(1.0, 0.86, 0.35))
	_sub = _make_label(520.0, 44, Color(0.85, 0.92, 1.0))
	_go("menu")


func _make_label(top: float, size: int, colour: Color) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = top
	l.offset_bottom = top + 140.0
	l.offset_left = 50.0
	l.offset_right = -50.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08))
	l.add_theme_constant_override("outline_size", 16)
	l.modulate.a = 0.0
	_layer.add_child(l)
	return l


func _go(p: String) -> void:
	_phase = p
	_pt = 0.0
	print("[reel] %5.1f s  %s" % [_t, p])


# ---------------------------------------------------------------- helpers

func _n(path: String) -> Node:
	var s := get_tree().current_scene
	return s.get_node_or_null(path) if s else null


func _car() -> CharacterBody3D:
	return _n("Car") as CharacterBody3D


func _menu() -> Node:
	var s := get_tree().current_scene
	if s == null:
		return null
	for c in s.get_children():
		if c.has_method("_start_wizard"):
			return c
	return null


## Cutscenes.overlays = [hud, mirror, phone, navigator] (main.gd).
func _overlay(i: int) -> Node:
	var cuts := _n("Cutscenes")
	return (cuts.get("overlays") as Array)[i] if cuts else null


func _busy() -> bool:
	var cuts := _n("Cutscenes")
	return cuts != null and bool(cuts.get("busy"))


func _talk() -> RideTalk:
	return _n("RideTalk") as RideTalk


## A big yellow headline and an optional smaller line under it.
func _say(text: String, sub := "", hold := 2.4, top := 380.0) -> void:
	for pair: Array in [[_caption, text, top], [_sub, sub, top + 140.0]]:
		var l: Label = pair[0]
		l.text = pair[1]
		l.offset_top = pair[2]
		l.offset_bottom = l.offset_top + 140.0
		l.modulate.a = 0.0
		if l.text == "":
			continue
		var tw := create_tween()
		tw.tween_interval(0.0 if l == _caption else 0.25)
		tw.tween_property(l, "modulate:a", 1.0, 0.25)
		tw.tween_interval(hold)
		tw.tween_property(l, "modulate:a", 0.0, 0.35)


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


func _place(at: Vector3, dir: Vector3, speed: float) -> void:
	var car := _car()
	car.call("place", Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), at))
	car.velocity = dir * speed
	_dir = dir
	_line = at
	_alt = at.y
	_drive = true
	_hold_line = true
	(_n("ChaseCamera") as Node).call("snap")


func _self_line(key: String) -> void:
	var driver_f := Models.is_female(Career.look)
	_talk().play([Passengers.line(key, driver_f, driver_f)], "self", true)


func _blink(logo: TextureRect) -> void:
	Sfx.play("el/neon_buzz", MenuScript.BUZZ_DB + 3.0, 1.0, "Interface")
	var mat := logo.material as ShaderMaterial
	var tw := logo.create_tween()
	for step: Vector2 in MenuScript.STUTTER:
		tw.tween_callback(mat.set_shader_parameter.bind("dim", step.x))
		tw.tween_interval(step.y)
	tw.tween_callback(mat.set_shader_parameter.bind("dim", 0.0))


func _on_splashed(_strength: float) -> void:
	if _phase == "sea" and not _splashed:
		_splashed = true
		_self_line("SELF_WATER_1")


func _on_seated() -> void:
	Engine.time_scale = 1.0   # the hello plays at normal speed


# ---------------------------------------------------------------- timeline

func _process(delta: float) -> void:
	_t += delta / maxf(Engine.time_scale, 0.01)
	var before := _pt
	_pt += delta
	var at := func(time: float) -> bool: return _pt >= time and before < time
	if _car() != null:
		_tidy()
	match _phase:
		"menu":
			var m := _menu()
			if m == null:
				return
			if at.call(0.1):
				_logo_card(m)
				(m.get("_root") as Control).modulate.a = 0.0   # only the big logo first
			if at.call(0.3):
				_fade_to(0.0, 0.6)
			if at.call(1.7) or at.call(3.3):
				_blink(_layer.get_node("Intro/Box/Logo") as TextureRect)
			if at.call(4.4):
				var card := _layer.get_node("Intro") as Control
				create_tween().tween_property(card, "modulate:a", 0.0, 0.4)
				create_tween().tween_property(m.get("_root") as Control, "modulate:a", 1.0, 0.4)
				m.call("_start_wizard", 0)
				m.call("_show", Callable(m, "_wiz_driver"))
			if at.call(5.0):
				_say("Be anyone", "any face, skin, hair and outfit", 3.6, 1250.0)   # under the menu panel
			if at.call(5.4) or at.call(6.2) or at.call(7.0) or at.call(7.8):
				m.call("_random_character")
			if at.call(8.6) or at.call(9.1) or at.call(9.6):
				m.call("_look_step", "hair", 1)
			if at.call(10.1):
				m.call("_look_step", "outfit", 1)
			if at.call(10.8):
				_fade_to(1.0, 0.35)
			if at.call(11.2):
				m.call("_show", Callable(m, "_wiz_contract"))
				_go("reload")
				m.call("_sign")
		"reload":
			if _car() != null and _n("Cutscenes") != null:
				_go("setup")
		"setup":
			# Under black, sped up: the room's fade-in, then out of the door and the garage.
			var home := _n("Home")
			if at.call(0.1):
				Engine.time_scale = 8.0
				_master_db = AudioServer.get_bus_volume_db(0)
				AudioServer.set_bus_mute(0, true)   # the room and garage play no part in the reel: silent
				_setup_game()
			if _pt < 40.0 and not _busy() and home and bool(home.get("inside")):
				home.call("_leave")
				_pt = 40.0
			if _pt >= 40.0 and _pt < 50.0 and not _busy() and not bool(home.get("inside")):
				Engine.time_scale = 1.0
				_place(Vector3(World.street_centre(-1050.0), LANES_Y, World.street_centre(-245.0)), Vector3.RIGHT, 0.0)
				_throttle = 0.0
				_overlay(2).set("_open", false)   # the phone starts closed: Tab, then B twice = Navi
				for v: AudioStreamPlayer in Sfx.get("_voice_pool"):   # no room line runs on into the next shot
					v.stop()
				var room_sub := home.get("_sub_layer") as CanvasLayer   # nor its subtitle
				if room_sub:
					room_sub.visible = false
				_pt = 50.0
			if at.call(51.6):   # after the street's own sounds settle (ambience change, garage leftovers)
				_fade_to(0.0, 0.4)
				AudioServer.set_bus_volume_db(0, -40.0)
				AudioServer.set_bus_mute(0, false)
				var tw := create_tween()
				tw.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(0, v), -40.0, _master_db, 0.6)
				_go("navi")
		"navi":
			if at.call(0.3):
				_say("NEW: Navi app", "fuel, food, sleep pods, home", 3.4)
			if at.call(0.9):
				_tap("phone")
			if at.call(1.5) or at.call(2.0) or at.call(2.5):
				_tap("app_next")   # Farewell -> Messages -> SMOGBANK -> Navi
			if at.call(3.4):
				_tap("pick_1")   # the nearest fuel: teal route + beam
			if at.call(5.4):
				_tap("pick_1")   # again: the next nearest
			if at.call(7.2):
				_tap("phone")   # close it
				_tap("route_cancel")
			if at.call(7.6):
				_fade_to(1.0, 0.3)
			if at.call(8.0):
				_place(Vector3(World.street_centre(-1050.0) - 2.6 * World.BLOCK, LANES_Y,
					World.street_centre(-245.0)), Vector3.RIGHT, 30.0)
				_throttle = 0.55
				_fade_to(0.0, 0.3)
				_go("turns")
		"turns":
			# The next intersection ahead: tap once (45 degrees), then again (into the cross street).
			var car := _car()
			var cross := World.street_centre(car.global_position.x + 4.0)
			if at.call(0.4):
				_say("One tap: 45°", "two taps: into the next street", 3.2)
			if _pt > 1.0 and _hold_line and absf(cross - car.global_position.x) < 9.0 \
					and car.global_position.x < cross:
				_hold_line = false
				_tap("yaw_left")
				get_tree().create_timer(0.45, true, true).timeout.connect(_tap.bind("yaw_left"))
				get_tree().create_timer(1.0, true, true).timeout.connect(_new_street.bind(cross))
			if at.call(5.4):
				_fade_to(1.0, 0.3)
			if at.call(5.8):
				_place(Vector3(World.street_centre(300.0), 34.0, World.SEA_Z + 60.0), Vector3.BACK, 34.0)
				_alt = -6.0
				_throttle = 0.55
				_mask = _car().collision_mask
				_car().collision_mask = 0
				_fade_to(0.0, 0.3)
				_go("sea")
		"sea":
			if at.call(0.4):
				_say("Splash down", "the sea brakes you and throws you back", 3.0)
			if _splashed and _alt < 0.0:
				_alt = 22.0
			if at.call(7.0):
				_fade_to(1.0, 0.3)
			if at.call(7.4):
				_drive = false
				_release_all()
				_car().collision_mask = _mask
				var fares := _n("Fares")
				_place(Vector3(World.street_centre(-1050.0), LANES_Y, World.street_centre(-245.0)), Vector3.RIGHT, 0.0)
				_throttle = 0.0
				fares.set("offers_enabled", true)
				for i in 30:   # a wall stop: the stairs shot reads best there
					fares.call("_make_offers")
					var offers: Array = fares.get("offers")
					if not offers.is_empty() and str(offers[0].pickup_info.kind) == "wall" \
							and not (offers[0].pickup_info as Dictionary).has("house") \
							and (offers[0].pickup as Vector3).y > World.SMOG_TOP + 25.0:
						break
				_go("offer")
		"offer":
			if at.call(0.2):
				_fade_to(0.0, 0.3)
			if at.call(0.6):
				_overlay(2).set("_app", "farewell")
				_tap("phone")
			if at.call(1.6):
				_tap("fare_1")
			if at.call(2.4):
				_fade_to(1.0, 0.3)
			if at.call(2.8):
				_drive = false
				_release_all()
				var fares := _n("Fares")
				if int(fares.get("stage")) == 0:
					push_error("reel: the offer was not taken")
				Engine.time_scale = STAIRS_FAST
				fares.call("_park_at", fares.get("fare").pickup)
				_go("pickup")
		"pickup":
			if at.call(0.4):
				_fade_to(0.0, 0.3)
			if at.call(0.8):
				_say("Couples of every kind", "voiced in English, Ukrainian and Russian", 3.6)
			if _pt > 2.0 and not _busy():   # the hello may run on into the ride
				Engine.time_scale = 1.0
				_fade_to(1.0, 0.35)
				_go("ride")
		"ride":
			# On the way: the split-screen mirror shows both of them on the back bench.
			if at.call(0.4):
				# Well away from the drop-off, so its beam isn't in the shot.
				var drop: Vector3 = (_n("Fares").get("fare") as Dictionary).dropoff
				_place(Vector3(World.street_centre(drop.x - 900.0), LANES_Y, World.street_centre(drop.z + 7.0 * World.BLOCK)),
					Vector3.RIGHT, 40.0)
				_throttle = 0.5
				_mirror(1)
			if at.call(0.7):
				_fade_to(0.0, 0.35)
			if at.call(1.0):
				_say("Partners, husbands, wives", "", 3.0)
			if at.call(5.4):
				_fade_to(1.0, 0.4)
			if at.call(5.8):
				_mirror(0)
				_go("end")
				_end_t = _t + 0.1
		"end":
			if _end_t > 0.0 and _t >= _end_t:
				_end_t = -(_t + END_HOLD)
				_release_all()
				_drive = false
				_end_card()
				_fade_to(0.0, 0.4)
			if _end_t < 0.0 and _t >= -_end_t:
				get_tree().quit()


## The rear-view mirror: 0 corner inset, 1 split screen (big: the driver's face, the passengers).
func _mirror(mode: int) -> void:
	var mirror := _overlay(1)
	mirror.set("mode", mode)
	mirror.call("_apply_mode")


## Under the first fade in the game: leave the room for good, police off, the reel picks every line.
func _setup_game() -> void:
	var gs := _n("GameState")
	gs.set("total_minutes", 12.0 * 60.0 + 45.0)   # 18:45: low sun, the first windows lit
	var fares := _n("Fares")
	fares.set("_only_type", "COUPLE")
	fares.set("_only_couple", COUPLE)
	fares.set("offers_enabled", false)
	fares.get("offers").clear()
	var st := _n("SelfTalk")
	if st:
		st.process_mode = Node.PROCESS_MODE_DISABLED
	_car().connect("splashed", _on_splashed)
	_n("Cutscenes").connect("seated", _on_seated)


## After the double tap: hold the cross street's centre line, heading north (yaw_left from east).
func _new_street(cross: float) -> void:
	var car := _car()
	_dir = Vector3.FORWARD
	_line = Vector3(cross, car.global_position.y, car.global_position.z)
	_hold_line = true


## Police off, no skip hint; cut-in cameras hold the width in portrait.
func _tidy() -> void:
	var police := _n("Police")
	if police:
		police.set("_grace", 99.0)
		police.set("_damage_grace", 99.0)
	_car().set("sonar_health", 100.0)
	var cuts := _n("Cutscenes")
	if cuts == null:
		return
	for l in cuts.find_children("*", "Label", true, false):
		if (l as Label).text == tr("CUT_SKIP"):
			(l as Label).visible = false
	var cam := get_viewport().get_camera_3d()
	if cam and _busy() and cam.keep_aspect != Camera3D.KEEP_WIDTH:
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		cam.fov = 70.0


func _physics_process(_delta: float) -> void:
	var car := _car()
	if not _drive or car == null or car.get("scripted"):
		if not _held.is_empty():
			_release_all()
		return
	var p := car.global_position
	var right := car.global_transform.basis.x
	_press("throttle", _throttle)
	if _hold_line:
		# Hold the line across the travel direction (works whichever way the car faces).
		var side := Vector3(-_dir.z, 0.0, _dir.x)   # the travel direction's right
		var e := (_line - p).dot(side) * signf(side.dot(right) + 0.0001)
		var lat := clampf(e * 1.2 - car.velocity.dot(right) * 0.6, -36.0, 36.0) / float(car.get("strafe_speed"))
		_press("strafe_right", lat)
		_press("strafe_left", -lat)
	else:
		_press("strafe_right", 0.0)
		_press("strafe_left", 0.0)
	var climb_speed: float = car.get("climb_speed")
	var lift := clampf((_alt - p.y) * 1.2, -climb_speed, climb_speed) / climb_speed
	_press("climb", lift)
	_press("descend", -lift)
	if _throttle == 0.0:   # hovering: brake to a stop
		_press("brake", 1.0 if car.velocity.length() > 1.0 else 0.0)


# ---------------------------------------------------------------- cards

## The opening card: the new neon logo big over the title city, "Update 0.7.1" under it.
func _logo_card(m: Node) -> void:
	var card := Control.new()
	card.name = "Intro"
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(card)
	_layer.move_child(card, 0)   # under the fade
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.06, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(bg)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 50)
	card.add_child(box)
	box.add_child(_logo(m, "Logo"))
	_card_lines(box, [["Update 0.7.1", 72, Color(1.0, 0.86, 0.35)]])


func _logo(m: Node, node_name: String) -> TextureRect:
	var height := 360.0
	var logo := TextureRect.new()
	logo.name = node_name
	logo.texture = m.call("_crisp_logo", height) if m else MenuScript.LOGO
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(980, height)
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/neon_flicker.gdshader")
	logo.material = mat
	return logo


func _card_lines(box: Control, lines: Array) -> void:
	for line: Array in lines:
		var l := Label.new()
		l.text = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", line[1])
		l.add_theme_color_override("font_color", line[2])
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08))
		l.add_theme_constant_override("outline_size", 10)
		box.add_child(l)


func _end_card() -> void:
	var card := Control.new()
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(card)
	_layer.move_child(card, 0)   # under the fade
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.06, 0.92)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 34)
	card.add_child(box)
	var logo := _logo(null, "Logo")
	box.add_child(logo)
	var gold := Color(1.0, 0.86, 0.35)
	var pale := Color(0.85, 0.92, 1.0)
	_card_lines(box, [["Update 0.7.1", 72, gold], ["", 10, pale],
		["Navi app  ·  45° turns", 46, pale], ["Drivers & couples of every kind", 46, pale],
		["Sea dives  ·  Fullscreen", 46, pale], ["Now on Windows & Linux", 46, pale],
		["", 10, pale], ["In development", 40, Color(0.75, 0.8, 0.95)]])
	get_tree().create_timer(1.2, true, true).timeout.connect(_blink.bind(logo))
