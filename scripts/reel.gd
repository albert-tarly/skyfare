class_name Reel
extends Node
## `-- --reel`: a ~1 minute scripted gameplay reel for trailers / socials. Plays the real game:
## title menu -> new career (name, look, traits, contract) -> the driver's room -> out of the garage
## into the smog -> up into the Lanes -> a Farewell offer -> fly to the pickup (an input autopilot:
## throttle, strafe, climb and grid turns like a player) -> boarding -> fly to the drop-off ->
## alighting -> paid -> end card. Plays in the hidden test slot 0.
## Lives under the tree root so it survives the scene reload between the menu and the game.
## Render (vertical): tools/render_reel.ps1

static var started := false

const END_AT := 60.0
const CRUISE := 1.0          # throttle share of max speed on straights

var _t := 0.0                # reel time
var _phase := ""
var _pt := 0.0               # time in the current phase
var _layer: CanvasLayer
var _fade: ColorRect
var _caption: Label
var _card: Control
var _held: Dictionary = {}   # action -> strength pressed this frame

# Autopilot
var _legs: Array = []        # [{to: Vector3, dir: Vector3, final: bool}]
var _leg := 0
var _flying := false
var _offer: Dictionary = {}
var _route2: Dictionary = {}
var _money := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100
	process_physics_priority = -100   # inputs land before the car reads them
	TranslationServer.set_locale("en")
	# A portrait window taller than the screen gets squeezed by Windows unless it's borderless
	# (tools/render_reel.ps1 sets both in a temporary override.cfg).
	var want := Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	if DisplayServer.window_get_size() != want:
		DisplayServer.window_set_size(want)
	_layer = CanvasLayer.new()
	_layer.layer = 60
	add_child(_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_fade)
	_caption = Label.new()
	_caption.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_caption.offset_top = 470.0
	_caption.offset_bottom = 620.0
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 64)
	_caption.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	_caption.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08))
	_caption.add_theme_constant_override("outline_size", 16)
	_caption.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_caption.add_theme_constant_override("shadow_offset_y", 6)
	_caption.modulate.a = 0.0
	_layer.add_child(_caption)
	_go("menu")


func _go(p: String) -> void:
	_phase = p
	_pt = 0.0
	print("[reel] %5.1f s  %s" % [_t, p])


# ---------------------------------------------------------------- helpers

func _scene() -> Node:
	return get_tree().current_scene


func _n(path: String) -> Node:
	var s := _scene()
	return s.get_node_or_null(path) if s else null


func _car() -> CharacterBody3D:
	return _n("Car") as CharacterBody3D


func _menu() -> Node:
	var s := _scene()
	if s == null:
		return null
	for c in s.get_children():
		if c.has_method("_start_wizard"):
			return c
	return null


func _say(text: String, hold := 2.2) -> void:
	_caption.text = text
	var tw := create_tween()
	_caption.modulate.a = 0.0
	_caption.scale = Vector2.ONE
	tw.tween_property(_caption, "modulate:a", 1.0, 0.25)
	tw.tween_interval(hold)
	tw.tween_property(_caption, "modulate:a", 0.0, 0.35)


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


func _button(text: String) -> Button:
	var m := _menu()
	for b in m.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			return b
	return null


# ---------------------------------------------------------------- timeline

func _process(delta: float) -> void:
	_t += delta
	# The cut-in camera keeps its vertical FOV, too narrow in portrait: hold the width instead.
	var cuts := _n("Cutscenes")
	if cuts:   # no "Enter: skip" hint in the reel
		for l in cuts.find_children("*", "Label", true, false):
			if (l as Label).text == tr("CUT_SKIP"):
				(l as Label).visible = false
	if _phase in ["board", "alight"]:
		var cam := get_viewport().get_camera_3d()
		if cam and cam.keep_aspect != Camera3D.KEEP_WIDTH:
			cam.keep_aspect = Camera3D.KEEP_WIDTH
			cam.fov = 68.0
	_pt += delta
	var at := func(time: float) -> bool: return _pt >= time and _pt - delta < time
	match _phase:
		"menu":
			var m := _menu()
			if m == null:
				return
			if at.call(0.3):
				_say("600 floors of smog.\nOne flying taxi.", 1.6)
			if at.call(2.4):
				m.call("_start_wizard", 0)
				m.call("_show", Callable(m, "_wiz_driver"))
			if at.call(3.2) or at.call(3.9) or at.call(4.6):
				var b := _button(tr("NEW_RANDOM"))   # "Random character"
				if b:
					b.pressed.emit()
			if at.call(5.3) or at.call(5.9):
				m.call("_look_step", "outfit", 1)
			if at.call(6.6):
				m.call("_show", Callable(m, "_wiz_traits"))
			if at.call(7.2):
				var toggles: Array = []
				for b in m.find_children("*", "Button", true, false):
					if (b as Button).toggle_mode:
						toggles.append(b)
				if toggles.size() > 2:
					(toggles[1] as Button).button_pressed = true
					(toggles[1] as Button).pressed.emit()
			if at.call(8.0):
				m.call("_show", Callable(m, "_wiz_contract"))
				_say("Sign the lease.", 1.4)
			if at.call(10.0):
				_go("reload")
				m.call("_sign")
		"reload":
			if _car() != null:
				_go("room")
		"room":
			if at.call(0.8):
				_say("Home: a box on floor 203.", 1.6)
			if at.call(3.0):
				(_n("Home") as Node).call("_leave")
	if _phase == "room" and _pt > 3.2 and not (_n("Cutscenes").get("busy") as bool):
		_go("smog")
		_say("Into the smog.", 1.4)
		(_n("Sonar") as Node).call("ping")
	if _phase == "smog" and at.call(1.8):
		_fade_to(1.0, 0.35)
	if _phase == "smog" and at.call(2.2):
		_to_lanes()
	if _phase == "lanes":
		if at.call(0.1):
			_fade_to(0.0, 0.35)
		if at.call(1.3):
			_say("Up into the Lanes.", 1.3)
		if at.call(2.4):
			var fares := _n("Fares")
			var list: Array[Dictionary] = [_offer]
			for o: Dictionary in fares.get("offers"):
				if list.size() < 3:
					list.append(o)
			fares.set("offers", list)
			fares.set("offer_timer", 999.0)
			fares.emit_signal("offers_changed")
			_say("A fare pings in.", 1.3)
		if at.call(3.8):
			_tap("fare_1")
		if _n("Cutscenes").get("busy") as bool:
			_flying = false
			_release_all()
			_go("board")
			_say("Pick up.", 1.4)
	if _phase == "board":
		if at.call(5.6):
			_fade_to(1.0, 0.3)
		if at.call(6.0):
			_tap("confirm")   # skip the rest of the boarding scene
		if at.call(6.2):
			_fade_to(0.0, 0.3)
		if _pt > 6.3 and not (_n("Cutscenes").get("busy") as bool):
			_go("depart")
			_say("Next stop:\n" + StopNames.display_name(_route2.stop), 1.8)
			_cruise_off()
	if _phase == "depart":
		if at.call(2.0):
			_fade_to(1.0, 0.35)
		if at.call(2.4):
			_start_route(_route2, 0.0)
			_go("dropoff")
	if _phase == "dropoff":
		if at.call(0.1):
			_fade_to(0.0, 0.35)
		if _n("Cutscenes").get("busy") as bool:
			_flying = false
			_release_all()
			_money = float(_n("GameState").get("money"))
			_go("alight")
			_say("Drop off.", 1.3)
	if _phase == "alight":
		if at.call(5.0):
			_fade_to(1.0, 0.3)
		if at.call(5.4):
			_tap("confirm")
		if at.call(5.6):
			_fade_to(0.0, 0.3)
		if _pt > 5.7 and not (_n("Cutscenes").get("busy") as bool):
			_go("paid")
			var earned := float(_n("GameState").get("money")) - _money
			_say("+" + Economy.money(earned), 1.2)
			_cruise_off()
	if _phase == "paid" and at.call(1.8):
		_say("Pay the lease.\nDon't crash.", 2.0)
	if _phase == "paid" and (at.call(4.4) or _t > END_AT - 4.0):
		_end_card()
		_go("end")
	if _phase == "end" and _t >= END_AT:
		_release_all()
		get_tree().quit()


## Pulls away from the stop along the street (after boarding / drop-off).
func _cruise_off() -> void:
	var car := _car()
	var fwd := -car.global_transform.basis.z
	fwd = Vector3(roundf(fwd.x), 0, roundf(fwd.z))
	var p := car.global_position
	var line := Vector3(World.street_centre(p.x) if absf(fwd.z) > 0.5 else p.x, p.y,
		World.street_centre(p.z) if absf(fwd.x) > 0.5 else p.z)
	_legs = [{"to": line + fwd * 600.0, "dir": fwd, "final": false, "cruise": 0.7}]
	_leg = 0
	_flying = true


func _end_card() -> void:
	_card = Control.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.modulate.a = 0.0
	_layer.add_child(_card)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.06, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.add_child(bg)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.add_child(centre)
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
	for line: Array in [["Rent's due at midnight.", 64, Color(1.0, 0.86, 0.35)],
			["In development", 44, Color(0.75, 0.8, 0.95)]]:
		var l := Label.new()
		l.text = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", line[1])
		l.add_theme_color_override("font_color", line[2])
		box.add_child(l)
	create_tween().tween_property(_card, "modulate:a", 1.0, 0.6)


# ---------------------------------------------------------------- the ride

## Picks a wall pickup in the low Lanes near home and a wall drop-off a few blocks on, then jumps
## the taxi (under the fade) into the smog just below the pickup's route, climbing out.
func _to_lanes() -> void:
	var fares := _n("Fares")
	var car := _car()
	var origin := Vector3(0, 1200, 0)
	var pick := {}
	var drop := {}
	for i in 400:
		var p: Dictionary = fares.call("_find_stop", origin, 2, 4)
		if p.is_empty() or p.kind != "wall" or p.has("house") or p.pos.y < 1110.0 or p.pos.y > 1230.0:
			continue
		var d: Dictionary = fares.call("_find_stop", p.pos, 3, 6)
		if d.is_empty() or d.kind != "wall" or d.pos.y < 1100.0 or d.pos.y > 1500.0:
			continue
		pick = p
		drop = d
		break
	if pick.is_empty():
		push_error("reel: no stops found")
		get_tree().quit()
		return
	fares.call("_reserve", pick)
	fares.call("_reserve", drop)
	var a: Vector3 = pick.pos
	var b: Vector3 = drop.pos
	var trip: float = fares.call("_grid_distance", a, b)
	var mult: float = maxf(fares.call("_layer_multiplier", a), fares.call("_layer_multiplier", b))
	_offer = {"pickup": a, "dropoff": b, "pickup_info": pick, "dropoff_info": drop,
		"price": roundf((Economy.FARE_BASE + trip * Economy.FARE_PER_METRE) * mult), "trip": trip,
		"patience_rate": 100.0 / ((absf(a.x - b.x) + absf(a.z - b.z)) / 32.0 + absf(a.y - b.y) / 40.0 + 40.0),
		"passenger_rating": 4.7, "shirt": Color(0.95, 0.3, 0.55), "skin": Color(0.85, 0.65, 0.5)}
	_route2 = _plan(drop)
	_start_route(_plan(pick), 1000.0)
	_go("lanes")


## Route to a wall stop: start mid-block on a cross street, one grid turn at an intersection,
## then along the stop's street to the pad.
func _plan(stop: Dictionary) -> Dictionary:
	var n: Vector3 = stop.normal
	var along := Vector3(0, 0, 1) if absf(n.x) > 0.5 else Vector3(1, 0, 0)   # the stop's street
	var cross := Vector3(1, 0, 0) if absf(n.x) > 0.5 else Vector3(0, 0, 1)
	var s := 1.0 if randf() < 0.5 else -1.0
	var w := 1.0 if randf() < 0.5 else -1.0
	var ap: Vector3 = stop.approach
	var a := ap.dot(along)
	var turn_at := World.street_centre(a - s * 1.6 * World.BLOCK)
	var corner := ap + along * (turn_at - a)
	var start := corner - cross * w * 2.6 * World.BLOCK
	return {"stop": stop, "start": start, "legs": [
		{"to": corner, "dir": cross * w, "final": false},
		{"to": stop.pos, "dir": along * s, "final": true, "line": ap}]}


func _start_route(route: Dictionary, y: float) -> void:
	var car := _car()
	var start: Vector3 = route.start
	var legs: Array = route.legs
	var dir: Vector3 = legs[0].dir
	if y > 0.0:
		start.y = y
	car.call("place", Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), start))
	car.velocity = dir * 40.0
	(_n("ChaseCamera") as Node).call("snap")
	_legs = legs.duplicate(true)
	_leg = 0
	_flying = true


func _physics_process(delta: float) -> void:
	if not _flying or _car() == null or _leg >= _legs.size():
		return
	var car := _car()
	if car.get("scripted"):
		_release_all()
		return
	var leg: Dictionary = _legs[_leg]
	var to: Vector3 = leg.to
	var dir: Vector3 = leg.dir
	var p := car.global_position
	var fwd := -car.global_transform.basis.z
	var right := car.global_transform.basis.x
	var max_speed: float = car.get("max_speed")
	var braking: float = car.get("braking")

	# Face the leg's direction (grid turns: one tap = 45°, it taps again until it faces it).
	var want := atan2(-dir.x, -dir.z)
	var diff := wrapf(want - float(car.get("_target_yaw")), -PI, PI)
	if absf(diff) > 0.5 and not Input.is_action_pressed("yaw_left") and not Input.is_action_pressed("yaw_right"):
		_tap("yaw_left" if diff > 0.0 else "yaw_right")

	# Forward: cruise, brake for the corner / the stop.
	var rem := (to - p).dot(dir)
	var end_speed := 0.0 if leg.final else 26.0
	var v := sqrt(end_speed * end_speed + 2.0 * braking * 0.55 * maxf(rem - (1.5 if leg.final else 0.0), 0.0))
	v = minf(v, max_speed * float(leg.get("cruise", CRUISE)))
	if leg.final and rem < 1.5:
		v = 0.0
	var climb_left := to.y - p.y
	var boost := climb_left > 60.0
	_press("boost", 1.0 if boost else 0.0)
	var mult: float = float(car.get("boost_multiplier")) if boost else 1.0
	var thr := v / (max_speed * mult)
	if fwd.dot(dir) < 0.9:
		thr *= 0.6
	var cur := car.velocity.dot(fwd)
	_press("throttle", thr)
	_press("brake", 1.0 if (leg.final and rem < 1.5 and cur > 1.0) else 0.0)

	# Sideways: hold the street's centre line, then slide over to the pad.
	var line: Vector3 = leg.get("line", to)
	var aim := to if (leg.final and rem < 70.0) else line
	var e := (aim - p).dot(right)
	var lat := clampf(e * 1.6, -36.0, 36.0) / float(car.get("strafe_speed"))
	_press("strafe_right", lat)
	_press("strafe_left", -lat)
	# Up / down.
	var climb_speed: float = car.get("climb_speed")
	var lift := clampf(climb_left * 1.8, -climb_speed * mult, climb_speed * mult) / (climb_speed * mult)
	_press("climb", lift)
	_press("descend", -lift)

	if not leg.final and rem < 4.0:
		_leg += 1
