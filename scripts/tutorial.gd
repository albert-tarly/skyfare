extends CanvasLayer
## The tutorial (menu "Tutorial", or `-- --tutorial`): a game of its own in the hidden slot 0, never
## saved, every rule off at the start (GameState.rules) and switched on lesson by lesson:
##   1 Flying     in a closed training area in the Lanes (no traffic, no police, no bills): rings to fly
##                through (forward, turn, climb, dive, strafe), boost, brake, the HUD
##   2 Smog       dive under the smog top, sonar, back up
##   3 Damage     a scraped hull, why it matters, the way home (H) and repairing it there
##   4 Rides      the Farewell phone, taking an offer, pickup, drop-off, pay and stars
##   5 Phone      messages (a welcome from the leasing company) and the radio: stations, the dial, award songs
##   6 Driver     fuel, hunger, fatigue, rage: each one low, where to fix it (the phone's Navi app routes to
##                the nearest fuel; arrow, distance, floor)
##   7 Police     a patrol pulls you over: pay, bribe or drive off; the smog as the way out
## Then the end screen offers a real career. The card on the left says what to do; info steps go on
## with Enter / G. The pause menu can skip a step.

const RING_INNER := 5.0
const RING_OUTER := 6.8
const RING_PASS := 7.0               # metres from the ring centre that count as through it
const FENCE_CENTRE := Vector2(175.0, -175.0)   # the closed training area (lessons 1-2), x/z ...
const FENCE_RADIUS := 760.0          # ... this far round it
const SOUTH_SOFT := 80.0              # m before World.TUTORIAL_Z where the taxi starts to be held back (every lesson)
const FENCE_TIME := 5.0              # seconds outside it before the taxi is put back
const START_Y := 1240.0              # floor ~354, in the Lanes, in the street south of the home tower

var car: CharacterBody3D
var state: GameState
var fares: Node
var needs: Node
var police: Node
var sonar: Node
var home: Node
var navigator: Node
var cutscenes: Node
var phone: CanvasLayer               # hidden until the ride lesson

var _steps: Array[Dictionary] = []
var _i := -1
var _ring: MeshInstance3D
var _ring_pos := Vector3.ZERO
var _ring_mat: StandardMaterial3D
var _held_south := false               # told that the tutorial goes no further south
var _back_to := Transform3D()        # where the fence puts the taxi back (the last ring passed)
var _outside := 0.0
var _mark := 0                       # a counter a step started from (sonar pings, rides)
var _shown := -1                     # the step the card shows
var _ended := false

var _card: PanelContainer
var _stage: Label
var _title: Label
var _body: Label
var _live: Label
var _foot: Label


func _ready() -> void:
	layer = 2
	_test = "--test-tutorial" in OS.get_cmdline_user_args() or "--test-tutorial-resume" in OS.get_cmdline_user_args()
	_build_card()
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color(0.35, 0.9, 1.0)
	_ring_mat.disable_fog = true
	var torus := TorusMesh.new()
	torus.inner_radius = RING_INNER
	torus.outer_radius = RING_OUTER
	torus.rings = 48
	torus.ring_segments = 10
	torus.material = _ring_mat
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.visible = false
	add_child(_ring)
	state.time_scale = 0.0             # the clock stands still (sleeping still moves it)
	_make_steps()
	var start := Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(0.0, START_Y, World.HOME_PAD_Z))
	_back_to = start
	# A saved tutorial goes on from the start of the lesson it was in (the car where the save left it);
	# a new one, or one saved in the flying lesson, starts at the training area.
	var resume := 0
	if state.tutorial_step > 0 and state.tutorial_step < _steps.size():
		resume = _lesson_start(state.tutorial_step)
	else:
		state.total_minutes = 4.0 * 60.0   # 10:00, a clear morning
	var lesson := str(_steps[resume].stage)
	fares.set("offers_enabled", STAGES.find(lesson) >= STAGES.find("ride"))
	if lesson == "fly" or car.global_position.z > World.TUTORIAL_Z:   # (saved out in the suburbs before 2027)
		car.call("place", start)
	_go(resume)


const STAGES := ["fly", "smog", "damage", "ride", "apps", "needs", "police"]


## The first step of the lesson step `index` is in.
func _lesson_start(index: int) -> int:
	var stage := str(_steps[index].stage)
	for k in _steps.size():
		if _steps[k].stage == stage:
			return k
	return 0


# ---------------------------------------------------------------- the lessons

func _make_steps() -> void:
	var y := START_Y
	var street := World.HOME_PAD_Z
	var north := Vector3(0, 0, -1)
	var east := Vector3(1, 0, 0)
	# 1 Flying
	_add("fly", "WELCOME", {"info": true})
	_add("fly", "FORWARD", {"ring": [Vector3(150.0, y, street), east]})
	_add("fly", "TURN", {"ring": [Vector3(245.0, y, -110.0), north]})
	_add("fly", "CLIMB", {"ring": [Vector3(245.0, y + 45.0, -250.0), north]})
	_add("fly", "DIVE", {"ring": [Vector3(245.0, y - 20.0, -390.0), north]})
	_add("fly", "STRAFE", {"ring": [Vector3(254.0, y - 20.0, -500.0), north]})
	_add("fly", "BOOST", {"done": func() -> bool: return float(car.call("speed_kmh")) > 230.0})
	_add("fly", "BRAKE", {"done": func() -> bool: return float(car.call("speed_kmh")) < 10.0})
	_add("fly", "HUD", {"info": true})
	# 2 Smog and the sonar
	_add("smog", "SMOG", {"done": func() -> bool: return car.global_position.y < World.SMOG_TOP - 50.0})
	_add("smog", "SONAR", {"start": func() -> void: _mark = int(sonar.get("pings")),
		"done": func() -> bool: return int(sonar.get("pings")) > _mark and World.in_smog(car.global_position)})
	_add("smog", "RISE", {"done": func() -> bool: return car.global_position.y > World.SMOG_TOP + 20.0})
	# 3 Damage and repairs
	_add("damage", "DAMAGE", {"info": true, "start": _start_damage})
	_add("damage", "REPAIR", {"start": _route_home, "live": _home_line,
		"done": func() -> bool: return float(car.get("damage")) < 1.0})
	# 4 Rides
	_add("ride", "PHONE", {"start": _start_rides,
		"done": func() -> bool: return int(fares.get("stage")) != 0})
	_add("ride", "PICKUP", {"done": func() -> bool: return int(fares.get("stage")) == 2,
		"back": func() -> bool: return int(fares.get("stage")) == 0})
	# Only a delivered, paid ride counts: a wreck, a tow or a passenger who ran out of patience
	# sends you back to take a new offer.
	_add("ride", "DELIVER", {"start": func() -> void: _mark = int(fares.get("paid_rides")),
		"done": func() -> bool: return int(fares.get("paid_rides")) > _mark,
		"back": func() -> bool: return int(fares.get("stage")) == 0 and int(fares.get("paid_rides")) == _mark})
	_add("ride", "PAID", {"info": true})
	_add("ride", "BANK", {"done": func() -> bool:
		return str(phone.get("_app")) == "bank" and bool(phone.get("_open"))})
	# 5 Messages and the radio (owner, 2027-01-01)
	_add("apps", "MAIL", {"start": func() -> void:
			if not state.inbox.any(func(e: Dictionary) -> bool: return e.k == "WELCOME"):
				state.send("LEASE_NAME", "WELCOME"),
		"done": func() -> bool: return str(phone.get("_app")) == "messages" and bool(phone.get("_open"))})
	_add("apps", "RADIO", {"done": func() -> bool: return str(state.radio.on) != ""})
	_add("apps", "TUNE", {"info": true})
	# 6 The driver's needs
	_add("needs", "NAVI", {"start": _need_low.bind("fuel", 18.0),
		"done": func() -> bool:
			var st: Dictionary = navigator.get("service")
			return (not st.is_empty() and int(st.type) == Stations.Type.FUEL) \
				or float(needs.get("fuel")) > Economy.FUEL_TANK - 5.0})
	_add("needs", "FUEL", {"start": _need_low.bind("fuel", 18.0),
		"live": func() -> String: return tr("TUT_NEAREST") % needs.call("nearest_text", Stations.Type.FUEL),
		"done": func() -> bool: return float(needs.get("fuel")) > Economy.FUEL_TANK - 5.0})
	_add("needs", "FOOD", {"start": _need_low.bind("hunger", 82.0),
		"live": func() -> String: return tr("TUT_NEAREST") % needs.call("nearest_text", Stations.Type.FOOD),
		"done": func() -> bool: return float(needs.get("hunger")) < 5.0})
	_add("needs", "SLEEP", {"start": _need_low.bind("fatigue", 76.0),
		"done": func() -> bool: return float(needs.get("fatigue")) < 45.0})
	_add("needs", "RAGE", {"start": _need_low.bind("rage", 88.0),
		"done": func() -> bool: return float(needs.get("rage")) < 30.0})
	# 7 Police
	_add("police", "LANES", {"done": _in_lanes})
	_add("police", "PATROL", {"info": true, "start": _start_police})
	_add("police", "STOP", {"start": func() -> void: police.call("tutorial_stop"),
		"done": func() -> bool: return police.call("stopped") or int(police.get("heat")) >= 2})
	_add("police", "CHOOSE", {"done": func() -> bool: return not police.call("stopped") and int(police.get("heat")) == 0})
	_add("police", "ESCAPE", {"info": true})


## A step: lesson `stage`, texts TUT_<id>_T / TUT_<id> (CSV); `opts`: info (Enter / G goes on), ring
## [pos, dir] to fly through, start (called once), done (-> bool), back (-> bool: the step before
## again, e.g. the passenger gave up), live (-> String: a line under the text, updated every frame).
func _add(stage: String, id: String, opts: Dictionary) -> void:
	opts.stage = stage
	opts.id = id
	_steps.append(opts)


func _rule(id: String, on: bool) -> void:
	state.rules[id] = on


func _start_damage() -> void:
	_rule("damage", true)
	car.set("damage", 55.0)
	Sfx.play("k/error_003", -6.0, 0.8)


func _start_rides() -> void:
	_rule("patience", true)
	fares.set("offers_enabled", true)
	fares.set("offer_timer", 0.0)


## A need switched on and set to `value` (fuel: low; hunger, fatigue, rage: high).
func _need_low(id: String, value: float) -> void:
	_rule(id, true)
	needs.set(id, value)


func _in_lanes() -> bool:
	return car.global_position.y > World.SMOG_TOP + 30.0 and not home.get("inside") and int(fares.get("stage")) == 0


func _start_police() -> void:
	for id in ["police", "traffic", "tolls"]:
		_rule(id, true)


func _next() -> void:
	_go(_i + 1)


func _go(index: int) -> void:
	_i = index
	_outside = 0.0
	if _i >= _steps.size():
		_finish()
		return
	var s := _steps[_i]
	if s.has("start"):
		(s.start as Callable).call()
	state.tutorial_step = _i
	state.tutorial_lesson = STAGES.find(str(s.stage)) + 1
	state.save_game()
	_ring.visible = s.has("ring")
	if _ring.visible:
		_ring_pos = s.ring[0]
		var dir: Vector3 = s.ring[1]
		var axis := Vector3.UP.cross(dir).normalized()
		_ring.transform = Transform3D(Basis(axis, PI / 2.0), _ring_pos)   # the torus' axis (Y) turned along `dir`
	if _i > 0:
		Sfx.play("k/confirmation_002", -8.0)


## The pause menu's "Skip this step".
func skip() -> void:
	var s := _steps[_i] if _i < _steps.size() else {}
	if str(s.get("id", "")) == "DAMAGE" or str(s.get("id", "")) == "REPAIR":
		car.set("damage", 0.0)
		navigator.set("home", false)
	if str(s.get("id", "")) in ["PHONE", "PICKUP", "DELIVER"]:
		fares.call("abort_ride")
		_go(_index_of("PAID"))
		return
	_next()


func _index_of(id: String) -> int:
	for k in _steps.size():
		if _steps[k].id == id:
			return k
	return _i + 1


func _finish() -> void:
	if _ended:
		return
	_ended = true
	_ring.visible = false
	_card.visible = false
	if _test:
		print("[test] tutorial done")
	state.end_career(tr("TUT_DONE_T"), tr("TUT_DONE"))


# ---------------------------------------------------------------- every frame

var _test := false                   # --test-tutorial: walks through every step by itself
var _test_t := 0.0


## --test-tutorial: rings are flown through by putting the taxi in them, other steps get 1.5 s to
## finish on their own (the police stop does, with the stop panel's test choice), then are skipped.
func _run_test(delta: float) -> void:
	_test_t += delta
	if _i >= _steps.size() or _test_t < 1.5:
		return
	var s := _steps[_i]
	print("[test] tutorial step %d %s: rules off %d, money %s" % [_i, s.id, Rules.count_off(state.rules), Economy.money(state.money)])
	_test_t = 0.0
	if s.has("ring"):
		car.call("place", Transform3D(car.global_transform.basis, _ring_pos))
	elif str(s.id) == "STOP":
		_test_t = -12.0   # the siren lead, then the cruiser pulls up: let it happen for real
		car.velocity = Vector3.ZERO
	else:
		skip()


func _process(delta: float) -> void:
	if _ended or state.over:
		return
	if _test:
		_run_test(delta)
	# The police stop pauses the game too, but that's when its lesson card matters most.
	var stop_open := bool(police.call("stopped"))
	var busy := (state.paused and not stop_open) or bool(cutscenes.get("busy")) or bool(home.get("inside"))
	_card.visible = not busy
	if not busy:
		phone.visible = fares.get("offers_enabled")
	_place_card()
	if busy or _i >= _steps.size():
		return
	var s := _steps[_i]
	_hold_south()
	_fence(delta, str(s.stage))
	if s.has("ring"):
		_ring_mat.albedo_color = Color(0.35, 0.9, 1.0, 1.0).lerp(Color.WHITE, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006))
		if car.global_position.distance_to(_ring_pos) < RING_PASS:
			_back_to = Transform3D(car.global_transform.basis, _ring_pos)
			_next()
			return
	if s.get("info", false):
		if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("use"):
			_next()
		return
	if s.has("back") and (s.back as Callable).call():
		state.say(tr("TUT_RIDE_AGAIN"), "warn", "tut_ride")
		_go(_index_of("PHONE"))
		return
	if s.has("done") and (s.done as Callable).call():
		_next()


## No way to the suburbs in any lesson: the taxi is slowed down softly and held at World.TUTORIAL_Z.
func _hold_south() -> void:
	var left := World.TUTORIAL_Z - car.global_position.z
	if left > SOUTH_SOFT or bool(car.get("scripted")):
		if left > SOUTH_SOFT * 2.0:
			_held_south = false
		return
	var most := maxf(left * 1.2, -12.0)   # m/s southwards still allowed here
	if car.velocity.z > most:
		car.velocity.z = most
	if left < 0.0:
		car.global_position.z = World.TUTORIAL_Z
	if left < SOUTH_SOFT * 0.5 and not _held_south:
		_held_south = true
		state.say(tr("TUT_SOUTH"), "warn", "tut_fence")


## Lessons 1-2 stay in the training area: outside it for a few seconds, the taxi is put back.
func _fence(delta: float, stage: String) -> void:
	if stage != "fly" and stage != "smog":
		return
	var p := car.global_position
	var low := World.SMOG_TOP - 260.0 if stage == "smog" else World.SMOG_TOP + 5.0
	var out := Vector2(p.x, p.z).distance_to(FENCE_CENTRE) > FENCE_RADIUS or p.y < low or p.y > World.CROWN_BOTTOM - 10.0
	if not out:
		_outside = 0.0
		return
	if _outside == 0.0:
		state.say(tr("TUT_FENCE"), "warn", "tut_fence")
	_outside += delta
	if _outside >= FENCE_TIME:
		_outside = 0.0
		car.call("place", _back_to)
		state.say(tr("TUT_FENCE_BACK"), "warn", "tut_fence")


## The repair step turns the navigator's route home on (the GPS line, as if H was pressed).
func _route_home() -> void:
	if not World.at_home_garage(car.global_position):
		navigator.set("home", true)


func _home_line() -> String:
	var to: Vector3 = navigator.call("home_target")
	var d := Vector2(to.x - car.global_position.x, to.z - car.global_position.z).length()
	return tr("TUT_HOME_AT") % ["%s %s" % [needs.call("direction_arrow", to), Economy.distance(d)],
		needs.call("floor_text", to)]


# ---------------------------------------------------------------- the card

func _build_card() -> void:
	_card = HudKit.panel(HudKit.BG, Color(0.35, 0.9, 1.0, 0.6), 2, 14.0)
	_card.custom_minimum_size.x = 440.0
	add_child(_card)
	var v := HudKit.vbox(6, _card)
	_stage = HudKit.label(15, Color(0.35, 0.9, 1.0), v)
	_title = HudKit.label(24, HudKit.INFO, v)
	_body = HudKit.label(18, HudKit.INFO, v)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = 410.0
	_live = HudKit.label(18, HudKit.JOB, v)
	_foot = HudKit.label(15, HudKit.DIM, v)


func _place_card() -> void:
	if _i < 0 or _i >= _steps.size():
		return
	var s := _steps[_i]
	var id := str(s.id)
	var n := STAGES.find(str(s.stage)) + 1
	_stage.text = tr("TUT_LESSON") % [n, STAGES.size(), tr("TUT_STAGE_" + str(s.stage).to_upper())]
	_title.text = tr("TUT_" + id + "_T")
	_body.text = tr("TUT_" + id)
	var live := ""
	if s.has("live"):
		live = (s.live as Callable).call()
	elif s.has("ring"):
		var d := car.global_position.distance_to(_ring_pos)
		live = tr("TUT_RING") % ("%s %s · %s" % [needs.call("direction_arrow", _ring_pos), Economy.distance(d),
			needs.call("floor_text", _ring_pos)])
	_live.text = live
	_live.visible = live != ""
	_foot.text = tr("TUT_NEXT") if s.get("info", false) else tr("TUT_SKIP_HINT")
	var vs := get_viewport().get_visible_rect().size
	_card.reset_size()
	# Left side, under the career box; pushed up above the phone (bottom left) when it's open.
	var bottom := vs.y - 20.0
	if phone.visible:
		for k in ["_panel", "_bank_panel", "_navi_panel", "_radio_panel", "_mail_panel", "_pill", "_bank_pill"]:
			var c: Control = phone.get(k)
			if c and c.is_visible_in_tree():
				bottom = minf(bottom, c.get_global_rect().position.y - 12.0)
	_card.position = Vector2(20.0, maxf(120.0, minf(vs.y * 0.34, bottom - _card.size.y)))
