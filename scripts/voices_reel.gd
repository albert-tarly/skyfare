extends Node
## `-- --new-game --auto-traits --reel-voices --lang=uk`: a vertical reel of the voiced game (render:
## tools/render_reel.ps1 -Voices). Plays the real game in the hidden slot 0:
##   1. the taxi climbs out of the smog into the Lanes,
##   2. hovers with no ride: the driver's idle line (SELF_IDLE),
##   3. a Farewell offer (a rider's name, not the type), accepted: the couple's pickup on the stairs,
##      the hello as she sits down,
##   4. the couple's anniversary squabble on the way (PAX_COUPLE_TALK1, the driver answers),
##   5. the drop-off on the stairs with their goodbye, then the end card.
## Slow walking parts of the stairs cut-ins are played faster (Engine.time_scale), never while someone speaks.

const START_Y := World.SMOG_TOP - 110.0
const LANES_Y := World.SMOG_TOP + 45.0
const IDLE_LINE := "SELF_IDLE_2"     # "six hundred a day, and I'm hanging in the sky like a lamp"
const TYPE := "COUPLE"
const TALK := "TALK1"                # the forgotten anniversary
const STAIRS_FAST := 1.8             # time scale for the stairs walk before anyone speaks

var _t := 0.0
var _phase := ""
var _pt := 0.0
var _layer: CanvasLayer
var _fade: ColorRect
var _caption: Label
var _held: Dictionary = {}
var _drive := false
var _dir := Vector3.RIGHT
var _line := Vector3.ZERO
var _alt := LANES_Y
var _throttle := 0.0
var _boost := false
var _end_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100
	process_physics_priority = -100
	TranslationServer.set_locale("uk")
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
	_caption = Label.new()
	_caption.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_caption.offset_top = 560.0
	_caption.offset_bottom = 760.0
	_caption.offset_left = 60.0
	_caption.offset_right = -60.0
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 64)
	_caption.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	_caption.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08))
	_caption.add_theme_constant_override("outline_size", 16)
	_caption.modulate.a = 0.0
	_layer.add_child(_caption)
	_go("start")


func _go(p: String) -> void:
	_phase = p
	_pt = 0.0
	print("[reel] %5.1f s  %s" % [_t, p])


func _n(path: String) -> Node:
	return get_parent().get_node_or_null(path)


func _car() -> CharacterBody3D:
	return _n("Car") as CharacterBody3D


func _fares() -> Node:
	return _n("Fares")


func _talk() -> RideTalk:
	return _n("RideTalk") as RideTalk


func _busy() -> bool:
	return _n("Cutscenes").get("busy") as bool


func _say(text: String, hold := 2.0) -> void:
	_caption.text = text
	var tw := create_tween()
	_caption.modulate.a = 0.0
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


func _place(at: Vector3, dir: Vector3, speed: float) -> void:
	var car := _car()
	car.call("place", Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), at))
	car.velocity = dir * speed
	_dir = dir
	_line = at
	_alt = at.y
	_drive = true
	(_n("ChaseCamera") as Node).call("snap")


## The driver's own line, now (the self-talk's quiet start and timers skipped).
func _self_line(key: String) -> void:
	var driver_f := Models.is_female(Career.look)
	_talk().play([Passengers.line(key, driver_f, driver_f)], "self", true)


func _on_seated() -> void:
	Engine.time_scale = 1.0   # the hello plays at normal speed


# ---------------------------------------------------------------- timeline

func _process(delta: float) -> void:
	_t += delta / maxf(Engine.time_scale, 0.01)
	var before := _pt
	_pt += delta
	var at := func(time: float) -> bool: return _pt >= time and before < time
	if _car() == null:
		return
	_tidy()
	var fares := _fares()
	match _phase:
		"start":
			if at.call(0.05):
				var gs := _n("GameState")
				gs.set("total_minutes", 11.0 * 60.0 + 30.0)   # 17:30: warm light, before the partiers' night
				fares.set("_only_type", TYPE)
				fares.set("offers_enabled", false)
				_n("SelfTalk").process_mode = Node.PROCESS_MODE_DISABLED   # the reel picks the driver's line
				_car().collision_mask = 0   # the climb never scrapes anything
				_n("Cutscenes").connect("seated", _on_seated)
				_place(Vector3(World.street_centre(-2100.0), START_Y, World.street_centre(-35.0)), Vector3.RIGHT, 25.0)
				_alt = LANES_Y
				_throttle = 0.55
				_boost = true
			if at.call(0.4):
				_fade_to(0.0, 0.5)
			if at.call(0.8):
				_say("Піднімаємося\nзі смогу...", 2.0)
			if _car().global_position.y > LANES_Y - 6.0 and _pt > 3.0:
				_throttle = 0.0
				_boost = false
				_go("hover")
		"hover":
			if at.call(1.6):
				_self_line(IDLE_LINE)
			if _pt > 2.0 and not _talk().busy() and _pt < 99.0:
				_pt = 100.0
			if at.call(100.6):
				fares.set("offers_enabled", true)
				fares.get("offers").clear()
				fares.call("_make_offers")
				Sfx.play("k/question_001", -4.0, 1.2)
			if at.call(102.6):
				_tap("fare_1")
				_say("Нове замовлення", 1.4)
			if at.call(104.2):
				_fade_to(1.0, 0.35)
			if at.call(104.6):
				_drive = false
				_release_all()
				Engine.time_scale = STAIRS_FAST
				fares.call("_park_at", fares.get("fare").pickup)
				_go("pickup")
		"pickup":
			if at.call(0.5):
				_fade_to(0.0, 0.35)
			if _pt > 1.0 and not _busy():
				Engine.time_scale = 1.0
				_fade_to(1.0, 0.3)
				_go("ride_in")
		"ride_in":
			if at.call(0.35):
				_place(Vector3(World.street_centre(-1400.0), LANES_Y, World.street_centre(35.0)), Vector3.RIGHT, 45.0)
				_throttle = 0.6
			if at.call(0.6):
				_fade_to(0.0, 0.35)
			if _pt > 1.4 and not _talk().busy():   # (after the hello)
				var fare: Dictionary = fares.get("fare")
				fare.talked = true
				var keys: Array = Passengers.beats(TYPE, TALK)[0]
				_talk().play(Passengers.lines(keys, bool(fare.female), Models.is_female(Career.look)), "talk", true)
				_go("talk")
		"talk":
			fares.set("patience", 100.0)
			if _pt > 1.0 and not _talk().busy():
				_fade_to(1.0, 0.35)
				_go("dropoff_in")
		"dropoff_in":
			if at.call(0.4):
				_drive = false
				_release_all()
				Engine.time_scale = STAIRS_FAST
				fares.set("patience", 100.0)
				fares.call("_park_at", fares.get("fare").dropoff)
			if at.call(0.8):
				_fade_to(0.0, 0.35)
			if _pt > 1.0 and _talk().busy():
				Engine.time_scale = 1.0   # their goodbye at normal speed
			if _pt > 1.5 and not _busy():
				Engine.time_scale = 1.0
				_end_card()
				_end_t = _t + 3.5
				_go("end")
		"end":
			if _t >= _end_t:
				_release_all()
				get_tree().quit()


## Police off, no skip hint, no stray self-talk; cut-in cameras hold the width in portrait.
func _tidy() -> void:
	_n("Police").set("_grace", 99.0)
	_n("Police").set("_damage_grace", 99.0)
	_car().set("sonar_health", 100.0)
	var cuts := _n("Cutscenes")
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
	_press("boost", 1.0 if _boost else 0.0)
	var e := (_line - p).dot(right)
	var lat := clampf(e * 1.2 - car.velocity.dot(right) * 0.6, -36.0, 36.0) / float(car.get("strafe_speed"))
	_press("strafe_right", lat)
	_press("strafe_left", -lat)
	var climb_speed: float = car.get("climb_speed")
	var lift := clampf((_alt - p.y) * 1.2, -climb_speed, climb_speed) / climb_speed
	_press("climb", lift)
	_press("descend", -lift)
	if _throttle == 0.0:   # hovering: brake to a stop
		_press("brake", 1.0 if car.velocity.length() > 1.0 else 0.0)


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
	for line: Array in [["Тепер пасажири говорять.", 60, Color(1.0, 0.86, 0.35)],
			["У розробці", 44, Color(0.75, 0.8, 0.95)]]:
		var l := Label.new()
		l.text = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", line[1])
		l.add_theme_color_override("font_color", line[2])
		box.add_child(l)
	create_tween().tween_property(card, "modulate:a", 1.0, 0.6)
