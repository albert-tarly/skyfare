class_name SoundDemo
extends Node
## `-- --sound-demo=<case>`: a short scripted scene that plays one group of sounds, with a caption
## saying what you should be hearing. Rendered to video (with sound) for review:
##   godot --path . --write-movie review/01_engine.avi --fixed-fps 30 --resolution 960x540 -- --new-game --sound-demo=engine
## Cases: engine, thrusters, impacts, scrape, alarm, fuel, crash, sonar, smog, lanes, crown, phone,
## doors, garage, ui. The scene quits the game when it ends. Pass --spawn-y for the layer
## (smog/sonar 700, crown 2000, garage none = the home garage pad, the rest 1300); tools/render_sound_review.ps1 does it all.

var which := ""
var refs := {}

var _t := 0.0
var _steps: Array = []      # [time, caption, Callable or null]
var _end := 10.0
var _caption: Label
var _held: Array[String] = []
var _every := {}            # name -> [interval, next time, Callable] repeating actions


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keeps running in the pause menu (ui case)
	process_priority = -100                   # presses land before the game reads just_pressed
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	# Caption bar along the bottom, clear of the HUD and the mirror.
	var bar := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.72)
	style.set_content_margin_all(12)
	bar.add_theme_stylebox_override("panel", style)
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -110.0
	layer.add_child(bar)
	_caption = Label.new()
	_caption.add_theme_font_size_override("font_size", 30)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_caption)
	if which != "phone":   # the phone panel would cover the view
		_at(0.05, "", _tap("phone_close"))
	call("_case_" + which)


func _process(delta: float) -> void:
	_t += delta
	while not _steps.is_empty() and _t >= float(_steps[0][0]):
		var s: Array = _steps.pop_front()
		if str(s[1]) != "":
			_caption.text = "%s\n%s" % [which.to_upper(), s[1]]
		if s[2] is Callable:
			(s[2] as Callable).call()
	for k: String in _every:
		var e: Array = _every[k]
		if _t >= float(e[1]):
			e[1] = float(e[1]) + float(e[0])
			(e[2] as Callable).call()
	if _t >= _end:
		for a in _held:
			Input.action_release(a)
		get_tree().quit()


func _at(t: float, caption: String, f: Variant = null) -> void:
	_steps.append([t, caption, f])
	_steps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _hold(action: String, strength := 1.0) -> Callable:
	return func() -> void:
		Input.action_press(action, strength)
		_held.append(action)


func _let(action: String) -> Callable:
	return func() -> void: Input.action_release(action)


## A key press held for ~0.1 s (game actions read is_action_just_pressed).
func _tap(action: String) -> Callable:
	return func() -> void:
		Input.action_press(action)
		get_tree().create_timer(0.1, true).timeout.connect(Input.action_release.bind(action))


## A key press as an input event (menu focus navigation needs real events).
func _key_event(action: String) -> Callable:
	return func() -> void:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = true
		Input.parse_input_event(e)
		get_tree().create_timer(0.1, true).timeout.connect(func() -> void:
			var up := InputEventAction.new()
			up.action = action
			up.pressed = false
			Input.parse_input_event(up))


func _car() -> CharacterBody3D:
	return refs.car


func _assign(node_key: String, prop: String, value: Variant) -> Callable:
	return func() -> void: (refs[node_key] as Object).set(prop, value)


func _hit(strength: float) -> Callable:
	return func() -> void:
		var car := _car()
		var front := -car.global_transform.basis.z
		car.set("damage", minf(99.0, float(car.get("damage")) + strength * 20.0))
		(car.get("fx") as CarFx).contact(car.global_position + front * 2.4, -front, front * 30.0, strength, true)
		car.emit_signal("crashed", strength)


# ---------------------------------------------------------------- cases

func _case_engine() -> void:
	_at(0.0, "Idle hover: engine hum")
	_at(1.5, "Throttle up: turbine rises, wind grows", _hold("throttle"))
	_at(6.0, "Boost (Shift): whoosh + higher whine", _hold("boost"))
	_at(8.5, "Let go", func() -> void: Input.action_release("boost"); Input.action_release("throttle"))
	_at(9.5, "Brake (S): air-brake hiss", _hold("brake"))
	_at(11.0, "Stopped", _let("brake"))
	_end = 13.0


func _case_thrusters() -> void:
	_at(0.0, "Hovering")
	# Short, gentle moves: the street is only ~30 m wide.
	_at(1.0, "Strafe right (E): thruster hiss", _hold("strafe_right", 0.6))
	_at(1.6, "", _let("strafe_right"))
	_at(2.4, "Strafe left (Q)", _hold("strafe_left", 0.6))
	_at(3.3, "", _let("strafe_left"))
	_at(4.4, "Strafe right (E)", _hold("strafe_right", 0.6))
	_at(5.0, "", _let("strafe_right"))
	_at(5.8, "Climb (Space)", _hold("climb"))
	_at(7.0, "", _let("climb"))
	_at(7.7, "Descend (Ctrl)", _hold("descend"))
	_at(8.9, "Hovering again", _let("descend"))
	_at(9.8, "Turn left (A)", _tap("yaw_left"))
	_at(11.3, "Turn right (D)", _tap("yaw_right"))
	_end = 13.0


func _case_impacts() -> void:
	_at(0.0, "Three crash strengths")
	_at(1.0, "1) Light bump", _hit(0.2))
	_at(3.5, "2) Medium crash", _hit(0.5))
	_at(6.0, "3) Hard crash (glass breaks)", _hit(0.9))
	_end = 9.0


func _case_scrape() -> void:
	_at(0.0, "Sliding along a wall: metal scrape loop + knocks")
	_every["scrape"] = [0.07, 1.0, func() -> void:
		if _t > 1.0 and _t < 4.5:
			var car := _car()
			var side := car.global_transform.basis.x
			(car.get("fx") as CarFx).contact(car.global_position + side * 1.2, -side, -car.global_transform.basis.z * 20.0, 0.3, false)
			car.emit_signal("scraped", randf_range(0.1, 0.35))]
	_at(4.6, "Clear of the wall")
	_end = 6.5


func _case_alarm() -> void:
	_at(0.0, "Damage warning")
	_at(1.0, "Damage 75 %: alarm", _assign("car", "damage", 75.0))
	_at(5.5, "Damage 92 %: alarm, louder", _assign("car", "damage", 92.0))
	_end = 9.5


func _case_fuel() -> void:
	_at(0.0, "Cruising", _hold("throttle", 0.6))
	_at(1.0, "Fuel under 25 %: beep (repeats every 20 s)", _assign("needs", "fuel", 20.0))
	_at(5.0, "Tank empty: engine dies, weak and sinking", _assign("needs", "fuel", 0.0))
	_end = 11.0


func _case_crash() -> void:
	_at(0.0, "Flying...", _hold("throttle", 0.5))
	_at(1.5, "Totalled: explosion, then the wreck burns", _assign("car", "damage", 100.0))
	_end = 15.0


func _case_sonar() -> void:
	_at(0.0, "In the smog")
	_at(1.0, "Sonar ping (R), healthy", func() -> void: (refs.sonar as Node).call("ping"))
	_at(4.5, "Sonar at 50 %: lower ping + crackles", func() -> void:
		_car().set("sonar_health", 50.0)
		(refs.sonar as Node).call("ping"))
	_at(8.0, "Sonar at 20 %: misfire (sputter, no ping)", func() -> void:
		Sfx.play("k/computerNoise_000", -12.0, 0.8, "Effects", 0.0, 0.5))
	_at(10.5, "Sonar broken: dead click", func() -> void:
		_car().set("sonar_health", 0.0)
		Sfx.play("k/error_004", -10.0, 0.7))
	_end = 12.5


func _case_smog() -> void:
	_at(0.0, "Smog ambience: industrial drone, everything muffled", _hold("throttle", 0.3))
	for t in [2.5, 7.0, 11.5]:
		_at(t, "Smog ambience: a distant event (siren / falling metal / groan)",
			func() -> void: (refs.ambience as Node).call("_event", _car().global_position, 1.0, 0.0))
	_end = 16.0


func _case_lanes() -> void:
	_at(0.0, "Lanes ambience: city hum, traffic passing by", _hold("throttle", 0.35))
	for t in [3.0, 8.0]:
		_at(t, "Lanes ambience: distant horns",
			func() -> void: (refs.ambience as Node).call("_event", _car().global_position, 0.0, 1.0))
	_end = 14.0


func _case_crown() -> void:
	_at(0.0, "Crown: high-altitude wind")
	_at(2.0, "Full speed: wind rushes", _hold("throttle"))
	_at(6.0, "Boost", _hold("boost"))
	_end = 10.0


func _case_phone() -> void:
	var fares: Node = refs.fares
	_at(0.0, "Phone")
	_at(1.0, "New ride offers: chime", func() -> void: fares.call("_make_offers"))
	_at(3.0, "Ride accepted", func() -> void: fares.call("accept", 0))
	_at(4.5, "Passenger about to give up: countdown ticks", func() -> void: fares.set("wait_left", 7.0))
	_at(11.6, "Passenger gave up: bad-result sting")
	_at(14.0, "On board, patience drops below 50 % / 25 %: nudges", func() -> void:
		Sfx.play("k/question_001", -8.0, 1.0))
	_at(15.5, "", func() -> void: Sfx.play("k/question_001", -8.0, 0.9))
	_at(17.5, "Ride paid: cash register, then coins for the tip", func() -> void:
		Sfx.play("fs/cash", -6.0)
		var tw := create_tween()
		tw.tween_interval(0.9)
		tw.tween_callback(Sfx.play.bind("fs/coins", -8.0)))
	_at(21.0, "Missed lease (a strike)", func() -> void: Sfx.play("k/error_003", -2.0, 0.7))
	_at(22.5, "A message toast pops up", func() -> void: (refs.state as GameState).say("Toast message"))
	_end = 24.5


func _case_doors() -> void:
	var cut: Node = refs.cutscenes
	var doors: Array = _car().get("doors")
	_at(0.0, "Rear door")
	_every["door"] = [1.0 / 30.0, 0.0, func() -> void:
		if doors.is_empty():
			return
		cut.set("_door", doors[0])
		var k := 0.0
		if _t > 1.0 and _t < 2.0:
			k = _t - 1.0
		elif _t >= 2.0 and _t < 3.5:
			k = 1.0
		elif _t >= 3.5 and _t < 4.0:
			k = 1.0 - (_t - 3.5) * 2.0
		cut.call("_car_door", maxf(k, 0.0))]
	_at(1.0, "Door opens")
	_at(3.5, "Door shuts")
	_end = 6.0


func _case_garage() -> void:
	# Just in front of the home garage mouth (World.at_home_garage), facing east.
	_car().call("place", Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(6.0, World.HOME_PAD_Y + 1.5, 21.0)))
	_at(0.0, "At the home garage pad, tank 40 %: fuel pump runs while refuelling",
		_assign("needs", "fuel", 40.0))
	_at(6.5, "Damaged car: G repairs it (impact wrench)", _assign("car", "damage", 30.0))
	_at(7.0, "", _tap("use"))
	_end = 11.0


func _case_ui() -> void:
	var menu: Node = refs.menu
	_at(0.0, "Interface")
	_at(1.0, "Pause menu opens", func() -> void: menu.call("_open_pause"))
	for t in [2.0, 2.6, 3.2]:
		_at(t, "Moving between buttons: hover ticks", _key_event("ui_down"))
	_at(4.0, "Pressing a button: click (opens Settings)", func() -> void:
		for b in menu.find_children("*", "Button", true, false):
			if (b as Button).text == tr("MENU_SETTINGS"):
				(b as Button).pressed.emit()
				break)
	_at(5.5, "Volume slider: tick per step", func() -> void:
		for s in menu.find_children("*", "HSlider", true, false):
			(s as HSlider).value -= 0.05
			break)
	_at(6.2, "", func() -> void:
		for s in menu.find_children("*", "HSlider", true, false):
			(s as HSlider).value += 0.05
			break)
	_at(7.5, "Resume: menu closes", func() -> void: menu.call("_resume"))
	_end = 9.5
