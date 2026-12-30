class_name Playtester
extends Node
## A test player that plays the real game like a person (owner, 2026-12-27): `--playtest=<careful|average|careless>`.
## It only presses the player's keys (InputSetup actions) and only knows what a player can see: the route line, the
## phone, the gauges, the street ahead as far as the air lets them (in the smog: a few metres, or what the sonar
## lit up). Its hands follow its eyes `react` seconds late, it misjudges corners and distances a little, overlooks
## things now and then, needs time to read the phone, and goes for fuel, food, sleep and repairs like a driver would.
## Nothing here changes the game's rules. Prints `[play]` lines and writes a report (JSON) at the end.
## Many runs + a summary: python tools/playtest.py
## Flags: --playtest-days=<n> (default 3), --playtest-seed=<n>, --playtest-out=<file>, --playtest-log (every decision).

## react = s from seeing to pressing; aim = how far off a corner is taken (s); judge = error of their feeling for
## speed (share); miss = chance to overlook a thing in the way at first; cruise / corner / smog = m/s they dare;
## trust = how far they think they see in the smog (1 = the truth); boost = m/s on long straights above the smog (0 = never); browse = s to read the phone; repair = damage % that
## sends them home; buy = $ they keep when they buy the Smog Permit early (1e9 = they wait till it's free); bribe = how often they try it; greedy = 0: money per minute .. 1: the biggest number.
const DRIVERS := {
	"careful": {"trust": 1.0, "react": 0.22, "aim": 0.03, "judge": 0.04, "miss": 0.003, "cruise": 52.0, "corner": 34.0, "smog": 34.0,
		"boost": 0.0, "browse": 6.0, "repair": 30.0, "bribe": 0.0, "greedy": 0.0, "buy": 1e9},
	"average": {"trust": 1.0, "react": 0.25, "aim": 0.04, "judge": 0.06, "miss": 0.007, "cruise": 55.0, "corner": 38.0, "smog": 38.0,
		"boost": 0.0, "browse": 5.0, "repair": 45.0, "bribe": 0.3, "greedy": 0.3, "buy": 3500.0},
	"careless": {"trust": 1.25, "react": 0.29, "aim": 0.07, "judge": 0.11, "miss": 0.018, "cruise": 55.0, "corner": 46.0, "smog": 45.0,
		"boost": 90.0, "browse": 3.5, "repair": 65.0, "bribe": 0.5, "greedy": 0.8, "buy": 700.0},
}
const LOOK_EVERY := 0.1          # s between two looks at the road
const SIGHT := 170.0             # m: clear air
const SIGHT_SMOG := 24.0         # m: the smog
const SIGHT_SONAR := 110.0       # m: just after a ping
const SONAR_LASTS := 2.6         # s the picture stays in their head
const FLYING: Array[String] = ["throttle", "brake", "strafe_left", "strafe_right", "climb", "descend", "boost"]
const PICTURE := 0.7             # s of a move they picture, before letting go of everything
const FUEL_LOW := 28.0
const TIRED := 72.0
const HUNGRY := 68.0
const PERMIT_KEEP := 1500.0      # $ they keep when they buy the Crown Permit or the auto-sonar
const LEFT_OVER := 700.0         # $ they keep for the morning lease when they pay for a full repair

var refs := {}                   # main.gd: car, state, fares, needs, police, phone, navigator, cutscenes, home, sonar
var car: CharacterBody3D
var state: GameState
var who := "average"
var me := {}

var _rng := RandomNumberGenerator.new()
var _days := 3
var _seed := 1
var _out := ""
var _log := false
var _t := 0.0                    # s played (cut-ins included)
var _look_t := 0.0
var _keys: Array = []            # [when, action, down] on their way from the eyes to the fingers
var _held := {}                  # what the fingers were last told, per action
var _yaw_due := 0                # turn taps on their way
var _yaw_aim := 0.0
var _turned := 0.0
var _wait := 0.0                 # busy reading / pressing menu keys
var _bought: Array = []          # permits: {id, day, rides, money}
var _goal := {}                  # a station or home they're going to: {what, pos, approach, ns, kind}
var _legs: Array = []             # the route in their head: straight legs [{to, dir}] ...
var _leg := 0
var _legs_to := Vector3.INF      # ... and the stop it leads to
var _corner_err := 0.0
var _judge := 1.0
var _kept := {}                  # the move that gets them round something, kept till ...
var _keep_until := 0.0
var _note := ""
var _why := ""
var _others: Array = []          # the traffic they see: [where, speed, half size]
var _seen := {}
var _view: Label                 # with a window: what it's thinking (tools/playtest.py --watch)
var _want := 0.0
var _was_vel := Vector3.ZERO
var _panic := false
var _busy := {}                  # per direction: when they look again after a short press
var _hazard_seen := -10.0
var _blind_until := -10.0
var _ping_at := -10.0
var _calming := false
var _read := false               # looked through the offers on the phone
var _best := INF                 # closest so far to the goal, and when: stuck?
var _best_t := 0.0
var _stuck_until := 0.0
var _stuck_dir := 1.0
var _stuck_y := 0.0
var _stuck_n := 0
var _scene_kind := ""
var _scene_t := 0.0
var _trace_t := 0.0

# The report
var _doing := "phone"
var _day := {}
var _report: Array = []
var _rides: Array = []
var _ride := {}
var _was_stage := 0
var _hits: Array = []
var _fines: Array = []           # every payment to the police: {day, paid, how, why, y}
var _wrecks: Array = []          # every totalled car: {day, doing, smog, layer}
var _reasons: Array = []         # what the police wanted them for last
var _hurt := 0.0                 # the car's damage a moment ago ...
var _plate := ""                 # ... and its plate: a new one = the old car is gone
var _done := false


static func wanted() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--playtest="):
			return a.get_slice("=", 1)
	return ""


## The panel for whoever watches: what it's up to, what it sees, the keys it holds, what came of the day so far.
func _build_view() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_view = Label.new()
	_view.position = Vector2(24, 330)
	_view.add_theme_font_size_override("font_size", 17)
	_view.add_theme_color_override("font_color", Color(0.75, 1.0, 0.8))
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.0, 0.05, 0.03, 0.72)
	back.set_content_margin_all(10.0)
	_view.add_theme_stylebox_override("normal", back)
	layer.add_child(_view)


func _show_thoughts() -> void:
	var keys: Array[String] = []
	for a: String in ["throttle", "brake", "strafe_left", "strafe_right", "yaw_left", "yaw_right", "climb", "descend", "boost", "breathe"]:
		if Input.is_action_pressed(a):
			keys.append({"throttle": "W", "brake": "S", "strafe_left": "Q", "strafe_right": "E", "yaw_left": "A", "yaw_right": "D",
				"climb": "Space", "descend": "Ctrl", "boost": "Shift", "breathe": "V"}[a])
	var sees := "clear"
	if _panic:
		sees = "BRAKING HARD"
	elif _note != "":
		sees = "going round it"
	elif _t < _blind_until:
		sees = "NOT LOOKING"
	elif _t - _hazard_seen < 0.3:
		sees = "something ahead, slowing"
	var net := 0.0
	for k: String in _day.money:
		net += float(_day.money[k])
	_view.text = "TEST PLAYER: %s\nDoing: %s\nRoad: %s\nWants: %d km/h\nKeys: %s\nToday: %d rides, %d hits, net %s" % [who, _doing,
		sees, roundi(_want * 3.6), " ".join(keys) if not keys.is_empty() else "-", _day.rides, _day.hits, Economy.money(net)]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000   # presses before anyone reads the keys
	who = wanted() if DRIVERS.has(wanted()) else "average"
	me = DRIVERS[who]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--playtest-days="):
			_days = a.get_slice("=", 1).to_int()
		elif a.begins_with("--playtest-seed="):
			_seed = a.get_slice("=", 1).to_int()
		elif a.begins_with("--playtest-out="):
			_out = a.get_slice("=", 1)
		elif a == "--playtest-log":
			_log = true
	_rng.seed = _seed * 7919 + hash(who)
	seed(_seed * 104729)
	car = refs.car
	car.set("looks", DisplayServer.get_name() != "headless")   # (nobody sees the people move: twice as fast)
	state = refs.state
	(refs.fares.get("_rng") as RandomNumberGenerator).seed = _seed * 31 + 7
	# Someone different every time: a strength and a flaw of their own.
	var script: Script = refs.needs.get_script()
	var traits := script.get_script_constant_map()
	refs.needs.set("strength", traits.STRENGTHS[_rng.randi() % traits.STRENGTHS.size()])
	refs.needs.set("flaw", traits.FLAWS[_rng.randi() % traits.FLAWS.size()])
	state.moved.connect(_on_money)
	state.morning.connect(_new_day)
	state.game_over.connect(func(title: String, text: String) -> void: _finish("%s: %s" % [title, text]))
	(refs.fares as Node).connect("ride_done", _on_ride_done)
	car.connect("crashed", _on_crash)
	if DisplayServer.get_name() != "headless":
		_build_view()
	_day = _blank_day()
	_day.money["BANK_LEASE"] = -float(Economy.LEASE) if state.rule("lease") else 0.0   # (day 1's was taken before we came)
	print("[play] %s driver (%s, %s), seed %d, %d days, %s" % [who, refs.needs.get("strength"), refs.needs.get("flaw"), _seed,
		_days, Economy.money(state.money)])


# ---------------------------------------------------------------- the report

func _blank_day() -> Dictionary:
	return {"day": state.day(), "start": state.money, "money": {}, "time": {}, "rides": 0, "hits": 0, "damage": 0.0,
		"km": 0.0, "stuck": 0}


func _new_day() -> void:
	_close_day()
	if state.day() > _days:
		_finish("%d days played" % _days)


func _close_day() -> void:
	_day["end"] = state.money
	_day["debt"] = state.debt
	_day["rating"] = snappedf(state.rating(), 0.01)
	_report.append(_day)
	var got := 0.0
	for k: String in _day.money:
		got += float(_day.money[k])
	print("[play] day %d: %d rides, net %s, bank %s, debt %s, rating %.2f, %d hits" % [_day.day, _day.rides, Economy.money(got),
		Economy.money(state.money), Economy.money(state.debt), state.rating(), _day.hits])
	_write("still playing")
	print("[play]   money %s" % JSON.stringify(_rounded(_day.money)))
	print("[play]   seconds %s" % JSON.stringify(_rounded(_day.time)))
	_day = _blank_day()


static func _rounded(d: Dictionary) -> Dictionary:
	var out := {}
	for k: String in d:
		out[k] = roundi(float(d[k]))
	return out


func _finish(why: String) -> void:
	if _done:
		return
	_done = true
	for a: String in _held:
		Input.action_release(a)
	if float(_day.time.values().reduce(func(a: float, b: float) -> float: return a + b, 0.0)) > 60.0:
		_close_day()   # (a career that ended in the middle of a day)
	print("[play] END %s | %s" % [who, why])
	_write(why)
	get_tree().quit()


## The report so far (after every day: a long run that gets stopped still counts).
func _write(why: String) -> void:
	if _out == "":
		return
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var f := FileAccess.open(_out, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"repair_price": Economy.REPAIR_PER_PERCENT, "driver": who, "seed": _seed, "why": why, "days": _report, "rides": _rides,
			"hits": _hits, "fines": _fines, "wrecks": _wrecks, "permits": _bought}, " "))
		f.close()


## What the police want, and a car that's gone.
func _watch_trouble() -> void:
	var now: Array = refs.police.get("reasons")
	if not now.is_empty():
		_reasons = now.duplicate()
	var plate := str(car.get("plate"))
	if plate != _plate:
		if _plate != "":
			var h: Dictionary = _hits.back() if not _hits.is_empty() else {}
			_wrecks.append({"day": state.day(), "doing": h.get("doing", ""), "smog": h.get("smog", false), "layer": h.get("layer", "")})
		_plate = plate
	_hurt = float(car.get("damage"))


func _on_money(amount: float, what: String) -> void:
	_day.money[what] = float(_day.money.get(what, 0.0)) + amount
	if what in ["BANK_FINES", "BANK_BRIBE"]:
		_fines.append({"day": state.day(), "paid": -amount, "how": what, "why": _reasons.duplicate(), "layer": World.layer_at(car.global_position)})


func _on_crash(strength: float) -> void:
	_day.hits += 1
	var p := car.global_position
	var into := ""
	for i in car.get_slide_collision_count():
		var c := car.get_slide_collision(i).get_collider()
		into = "traffic" if c is AnimatableBody3D else str((c as Node).name) if c is Node else ""
	var hurt := maxf(float(car.get("damage")) - _hurt, 0.0)
	_hurt = float(car.get("damage"))
	_day.damage += hurt
	if not _ride.is_empty():
		_ride["damage"] = snappedf(float(_ride.get("damage", 0.0)) + hurt, 0.1)
	_hits.append({"t": roundi(_t), "s": snappedf(strength, 0.01), "y": roundi(p.y), "smog": World.in_smog(p), "into": into,
		"doing": _doing, "day": state.day(), "damage": snappedf(hurt, 0.1), "layer": World.layer_at(p)})
	if strength > 0.2 or _log:
		print("[play] hit %.2f into %s at %s, %s, damage %d | seen %.1f s ago, blind %s, plan '%s', panic %s, want %.0f, before %s" % [strength,
			into, p.round(), _doing, car.get("damage"), _t - _hazard_seen, _t < _blind_until + 0.3, _note, _panic, _want, _was_vel.round()])


func _on_ride_done(stars: int, tip: float, paid: bool) -> void:
	_day.rides += 1
	_ride.merge({"stars": stars, "tip": tip, "paid": paid, "day": state.day()}, true)
	_rides.append(_ride)
	if _log:
		print("[play] ride %s" % JSON.stringify(_ride))
	_ride = {}


func _watch_ride(delta: float) -> void:
	var stage: int = refs.fares.get("stage")
	var fare: Dictionary = refs.fares.get("fare")
	if stage == 1 and _was_stage != 1:
		_ride = {"type": fare.type, "price": fare.price, "trip": roundi(fare.trip), "est": roundi(fare.est), "pickup_s": 0.0,
			"ride_s": 0.0, "from": World.layer_at(fare.pickup), "to": World.layer_at(fare.dropoff),
			"stop": fare.dropoff_info.kind}
	elif stage == 0 and _was_stage != 0 and not _ride.is_empty() and not _ride.has("stars"):
		_ride["lost"] = "on board" if _was_stage == 2 else "pickup"   # cancelled, called off or aborted
		_ride["day"] = state.day()
		_rides.append(_ride)
		_ride = {}
	if not _ride.is_empty() and not state.paused:
		if stage == 1:
			_ride.pickup_s = snappedf(float(_ride.pickup_s) + delta, 0.001)
		elif stage == 2:
			_ride.ride_s = snappedf(float(_ride.ride_s) + delta, 0.001)
			_ride["bumps"] = fare.bumps
			_ride["patience"] = roundi(refs.fares.get("patience"))
	_was_stage = stage


# ---------------------------------------------------------------- fingers

## What the eyes decide now, the fingers do `react` s later.
func _hold(action: String, down: bool) -> void:
	if bool(_held.get(action, false)) == down:
		return
	_held[action] = down
	_keys.append([_t + float(me.react) * _rng.randf_range(0.85, 1.2), action, down])


func _turn_tap(left: bool, after: float) -> void:
	var a := "yaw_left" if left else "yaw_right"
	var at := _t + float(me.react) + after
	_keys.append([at, a, true])
	_keys.append([at + 0.06, a, false])
	_yaw_due += 1
	_yaw_aim = wrapf(_yaw_aim + (PI / 4.0 if left else -PI / 4.0), -PI, PI)


## A menu key: pressed now, then `pause` s before the next one.
func _tap(action: String, pause := 0.45) -> void:
	_keys.append([_t, action, true])
	_keys.append([_t + 0.06, action, false])
	_wait = pause * _rng.randf_range(0.8, 1.3)


## One direction (sideways, up/down, creeping along): `e` m still to go at `v` m/s. Far off: the key held until it's
## time to let go. Near: a short press for as long as they feel it takes, then a look at where that got them.
func _nudge(what: String, plus: String, minus: String, e: float, v: float, acc: float, dec: float, top: float, slack: float) -> void:
	if _t < float(_busy.get(what, 0.0)):
		return
	var react: float = me.react
	var held := plus if bool(_held.get(plus, false)) else (minus if bool(_held.get(minus, false)) else "")
	if held != "":
		var s := 1.0 if held == plus else -1.0
		var left := e * s - v * s * react * _judge - (v * v / (2.0 * dec) if v * s > 0.0 else 0.0)
		if left <= 0.0:
			_hold(held, false)
			_busy[what] = _t + react + minf(absf(v), top) / dec * 0.8
		return
	var rest := e - v * absf(v) / (2.0 * dec)   # where it ends up if they leave it alone
	if absf(rest) < slack:
		return
	var key := plus if rest > 0.0 else minus
	if absf(rest) > top * top * 0.5 * (1.0 / acc + 1.0 / dec) + top * 0.25:
		_hold(key, true)
		return
	var press := clampf(sqrt(2.0 * absf(rest) / (acc * (1.0 + acc / dec))) * _judge, 0.05, 1.2)
	var from := _t + react * _rng.randf_range(0.85, 1.2)
	_keys.append([from, key, true])
	_keys.append([from + press, key, false])
	_busy[what] = from + press + 0.08


## Hands off, whatever was on its way (a cut-in took over).
func _drop_all() -> void:
	_keys.clear()
	_busy.clear()
	_yaw_due = 0
	for a: String in ["throttle", "brake", "strafe_left", "strafe_right", "climb", "descend", "boost", "breathe", "yaw_left", "yaw_right"]:
		_held[a] = false
		if Input.is_action_pressed(a):
			Input.action_release(a)


func _let_go() -> void:
	for a: String in ["throttle", "brake", "strafe_left", "strafe_right", "climb", "descend", "boost", "breathe"]:
		_hold(a, false)


func _press_due() -> void:
	var rest: Array = []
	for k: Array in _keys:
		if float(k[0]) > _t:
			rest.append(k)
			continue
		var a: String = k[1]
		if k[2]:
			Input.action_press(a)
			if a.begins_with("yaw_"):
				_yaw_due = maxi(0, _yaw_due - 1)
				_turned = _t
		else:
			Input.action_release(a)
	_keys = rest


# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	if _done or state.over:
		return
	_t += delta
	_was_vel = car.velocity
	if _view:
		_show_thoughts()
	_press_due()
	_watch_ride(delta)
	_watch_trouble()
	if not state.paused:
		_day.time[_doing] = float(_day.time.get(_doing, 0.0)) + delta
		_day.km = float(_day.km) + car.velocity.length() * delta / 1000.0
	_wait -= delta
	if get_tree().paused:   # a menu of the game's own in the way
		return
	if bool(refs.cutscenes.get("busy")):
		_in_scene(delta)
		return
	if _scene_t > 0.0 and _log:
		print("[play] scene over (%s) after %.1f s at %s" % [_scene_kind, _scene_t, car.global_position.round()])
	_scene_t = 0.0
	if refs.police.get("_receipt") != null and is_instance_valid(refs.police.get("_receipt")):
		if _wait <= 0.0:
			_tap("use", 1.5)
		return
	if bool(refs.home.get("inside")):
		_at_home()
		return
	if bool(refs.police.get("_stopped")):
		_let_go()
		if _wait <= 0.0:
			_tap("pick_2" if _rng.randf() < float(me.bribe) else "pick_1", 2.0)
		return
	if bool(refs.depot.get("is_open")):
		_at_counter()
		return
	if state.paused or bool(car.get("scripted")):
		_let_go()
		_wait = maxf(_wait, 1.2)   # (then they read what came up)
		return
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = LOOK_EVERY
		_drive()


## A cut-in: watched for a second, then skipped with Enter. On a station's pad: yes if they came for it.
func _in_scene(delta: float) -> void:
	if _scene_t == 0.0:
		_drop_all()
	_legs_to = Vector3.INF
	_kept = {}
	_scene_t += delta
	_scene_kind = str(refs.cutscenes.get("_kind"))
	_best = INF
	_best_t = _t
	if _scene_t < 1.0 or _wait > 0.0:
		return
	var cut: Node = refs.cutscenes
	if str(cut.get("_kind")) == "dock" and int(cut.get("_dock_choice")) < 0 and float(cut.get("_t")) >= float(cut.get("_dock_in")) \
			and _goal.get("what", "") not in ["fuel", "food", "pod"]:
		_tap("throttle", 0.8)   # landed by accident: fly on
	else:
		_tap("confirm", 0.7)


# ---------------------------------------------------------------- upstairs

func _at_home() -> void:
	_let_go()
	_goal = {}
	if _wait > 0.0:
		return
	var needs: Node = refs.needs
	if float(needs.get("fatigue")) > 35.0:
		_tap("pick_1", 1.5)
		return
	if float(needs.get("hunger")) > 60.0 and state.money > 50.0:
		pass   # the snack does little: they eat at a stall
	var home: Node = refs.home
	var sel: int = home.get("_sel")
	if sel != 4:   # the door
		_tap("yaw_left" if sel > 4 or sel < 2 else "yaw_right", 0.35)
		return
	var ways: Array = home.call("_door_options")
	var want := "door"
	var dmg: float = car.get("damage")
	var full := Economy.repair_cost(dmg, car.get("sonar_health"))
	if (dmg >= 12.0 or float(car.get("sonar_health")) < 65.0) and state.money - full > LEFT_OVER:
		want = "repair_go"
	elif dmg > Economy.CRITICAL_LEFT + 5.0 and state.money > Economy.repair_cost(dmg, 100.0, true):
		want = "patch_go"
	if ways.is_empty() or str(ways[int(home.get("_door_pick"))][0]) == want:
		_tap("use", 2.0)
	else:
		_tap("brake", 0.4)


# ---------------------------------------------------------------- at the wheel: what to do

func _drive() -> void:
	var needs: Node = refs.needs
	var stage: int = refs.fares.get("stage")
	if _yaw_due == 0 and _t > _turned + 0.15:   # (the car turns a moment after the press)
		_yaw_aim = car.call("heading")
	if int(refs.police.get("heat")) > 0:   # a siren: pull over and wait
		_doing = "police"
		_stop_here()
		return
	if float(needs.get("fuel")) <= 0.0:
		_let_go()
		if _wait <= 0.0:
			_goal = {}
			_tap("tow", 2.0)
		return
	var rage: float = needs.get("rage")
	_calming = rage > (30.0 if _calming else (62.0 if stage == 0 else 82.0))
	_hold("breathe", _calming)
	if stage != 0:
		_goal = {}
		_doing = "to pickup" if stage == 1 else "with passenger"
		_fly(refs.fares.call("target_info"))
		return
	if not _goal.is_empty():
		_doing = str(_goal.what)
		_fly(_goal)
		_goal_over()
		return
	_stop_here()
	if _calming:
		_doing = "calming down"
		return
	var errand := _errand()
	if errand != "":
		_doing = errand
		_navi(errand)
		return
	_doing = "phone"
	_choose()


## What has to be done before the next ride: "home", "fuel", "food", "pod" or "".
func _errand() -> String:
	var needs: Node = refs.needs
	var p := car.global_position
	var home_far := Vector2(p.x, p.z).length() + absf(p.y - World.HOME_PAD_Y) * 0.5
	if float(needs.get("fuel")) < FUEL_LOW:
		return "home" if home_far < 500.0 or not _near(Stations.Type.FUEL) else "fuel"
	var dmg: float = car.get("damage")
	if dmg >= float(me.repair):
		var need := Economy.repair_cost(dmg, 100.0, dmg > Economy.CRITICAL_LEFT + 5.0)
		if state.money > need + 50.0 and home_far < 3500.0:
			return "home"
	if float(needs.get("fatigue")) > TIRED:
		return "home" if home_far < 1300.0 or state.money < Economy.POD_PRICE or not _near(Stations.Type.POD) else "pod"
	if float(needs.get("hunger")) > HUNGRY and state.money > 70.0 and _near(Stations.Type.FOOD):   # (none in the suburbs)
		return "food"
	if _wish() != "" and Vector2(p.x, p.z).length() < 2500.0:
		return "depot"
	return ""


func _near(type: int) -> bool:
	return not Stations.nearby(type, car.global_position, 1).is_empty()


## What they want from the depot now: a permit's id or "".
func _wish() -> String:
	for id: String in Permits.IDS:
		if state.has(id) or Permits.locked(id, state.gear, state.completed) != "":
			continue
		var cost := Permits.price(id, state.completed)
		if cost == 0 or state.money - cost > (float(me.buy) if id == "smog" else PERMIT_KEEP):
			return id
	return ""


func _at_counter() -> void:
	_let_go()
	if _wait > 0.0:
		return
	var id := _wish()
	if id == "":
		_goal = {}
		_tap("use", 1.0)
		return
	_bought.append({"id": id, "day": state.day(), "rides": state.completed, "money": roundi(state.money)})
	print("[play] day %d, ride %d: %s for $%d" % [state.day(), state.completed, id, Permits.price(id, state.completed)])
	_tap("pick_%d" % (Permits.IDS.find(id) + 1), 1.5)


## Sets the route on the phone's Navi (H for home), key by key.
func _navi(what: String) -> void:
	if _wait > 0.0:
		return
	var nav: Node = refs.navigator
	if what == "home":
		if not bool(nav.get("home")):
			_tap("home", 0.6)
			return
		_goal = nav.call("_home_info")
		_goal["what"] = "home"
		return
	var phone: Node = refs.phone
	if (nav.get("service") as Dictionary).is_empty():
		if not (bool(phone.get("_open")) and str(phone.get("_app")) == "navi"):
			_tap("app_next" if bool(phone.get("_open")) else "phone", 0.5)
		else:
			_tap("navi_depot" if what == "depot" else "pick_%d" % (["fuel", "food", "pod"].find(what) + 1), 0.6)
		return
	_goal = nav.call("_service_info", nav.get("service"))
	_goal["what"] = what
	_goal["st"] = nav.get("service")


## Is the errand over (or no use any more)?
func _goal_over() -> void:
	var needs: Node = refs.needs
	match str(_goal.what):
		"fuel":
			if float(needs.get("fuel")) > 60.0:
				_goal = {}
		"food":
			if float(needs.get("hunger")) < 20.0:
				_goal = {}
		"pod":
			if float(needs.get("fatigue")) < 30.0:
				_goal = {}
		"depot":
			if _wish() == "":
				_goal = {}
			elif bool(refs.depot.call("here")) and _wait <= 0.0:
				_tap("use", 1.0)
	if _goal.is_empty() and bool(refs.navigator.call("navi_on")):
		_tap("route_cancel")


## Reads the offers and takes the one that looks best to them.
func _choose() -> void:
	var offers: Array = refs.fares.get("offers")
	var phone: Node = refs.phone
	if _wait > 0.0:
		return
	if bool(refs.navigator.call("navi_on")):
		_tap("route_cancel")
		return
	if not (bool(phone.get("_open")) and str(phone.get("_app")) == "farewell"):
		_tap("app_next" if bool(phone.get("_open")) else "phone", 0.5)
		return
	if offers.is_empty():
		return
	if not _read:
		_read = true
		_wait = float(me.browse) * _rng.randf_range(0.6, 1.5)
		return
	_read = false
	var best := -1
	var best_v := -INF
	for i in offers.size():
		var o: Dictionary = offers[i]
		var far: float = refs.fares.call("_grid_distance", car.global_position, o.pickup)
		var per_s: float = float(o.price) / (float(o.est) + far / 32.0 + 12.0)
		var v: float = lerpf(per_s, float(o.price) / 60.0, float(me.greedy)) * _rng.randf_range(0.85, 1.15)
		if v > best_v:
			best_v = v
			best = i
	if _log:
		print("[play] offers %s -> %d" % [offers.map(func(o: Dictionary) -> String: return "$%d/%ds" % [o.price, o.est]), best + 1])
	_tap("fare_%d" % (best + 1), 0.8)


# ---------------------------------------------------------------- at the wheel: flying

func _stop_here() -> void:
	for a: String in ["throttle", "strafe_left", "strafe_right", "climb", "descend", "boost"]:
		_hold(a, false)
	_hold("brake", car.velocity.dot(-car.global_transform.basis.z) > 8.0)


## The way in their head: the route line read once, as straight legs [{to, dir}] along the streets.
func _read_route(info: Dictionary) -> void:
	_legs.clear()
	_leg = 0
	_legs_to = info.pos
	var pts: Array = refs.navigator.call("_plan", car.global_position, info)
	var from := car.global_position
	var count := pts.size() - (2 if info.kind == "roof" else 1)   # (the last bit, in to the stop, by eye ...)
	if info.kind != "roof" and pts.size() > 1 and Vector2(pts[-1].x - pts[-2].x, pts[-1].z - pts[-2].z).length() > 24.0:
		count += 1   # (... unless it's a street of its own: a stop in mid-air)
	for i in range(1, maxi(count, 1)):
		var d := Vector3(pts[i].x - from.x, 0, pts[i].z - from.z)
		if d.length() < 9.0:
			continue
		var dir := _axis(d)
		if not _legs.is_empty() and (_legs[-1].dir as Vector3).dot(dir) > 0.9:
			_legs[-1].to = pts[i]
		else:
			_legs.append({"to": pts[i], "dir": dir})
		from = pts[i]


## Where to next: {to (the next corner or the stop), dir (the street's), then (dir after it or ZERO), last (it's the
## stop), y (the height they aim for)}.
func _way(info: Dictionary) -> Dictionary:
	var p := car.global_position
	var t: Vector3 = info.pos
	var ap: Vector3 = info.approach
	var out_p := p.z > World.CITY_EDGE_Z
	var out_t := t.z > World.CITY_EDGE_Z
	if info.kind == "roof":
		var c: Vector3 = info.get("centre", t)
		if absf(p.x - c.x) < 42.0 and absf(p.z - c.z) < 42.0:
			var flat := Vector2(p.x - t.x, p.z - t.z).length()
			if p.y < t.y + (4.0 if flat > 14.0 else -4.0):   # up beside the tower first
				var mid := Vector3(World.street_centre(p.x), 0, World.street_centre(p.z))
				var spot := Vector3(mid.x, p.y, p.z) if absf(mid.x - p.x) < absf(mid.z - p.z) else Vector3(p.x, p.y, mid.z)
				return {"to": spot, "dir": Vector3.ZERO, "then": Vector3.ZERO, "last": true, "y": t.y + 14.0, "hold": true}
			return {"to": t, "dir": _eighth(t - p), "then": Vector3.ZERO, "last": true, "y": t.y + (12.0 if flat > 5.0 else 2.5)}
	if _legs_to.distance_to(t) > 1.0:
		_read_route(info)
	var final: bool = _leg >= _legs.size() - 1 and info.kind != "roof"
	if _leg < _legs.size():   # strayed off the way: look at the line again
		var l: Dictionary = _legs[_leg]
		var off := (l.to as Vector3) - p
		if absf(off.dot(Vector3(-l.dir.z, 0, l.dir.x))) > 26.0 or (off.dot(l.dir) < -14.0 and not final):
			_read_route(info)
			final = _leg >= _legs.size() - 1 and info.kind != "roof"
	var y := t.y + (15.0 if info.kind == "roof" else 0.0)
	# Down into the smog only near the stop: it's quicker and safer above it (the careless one just dives).
	if t.y < World.SMOG_TOP and p.y > World.SMOG_TOP + 15.0 and not out_t and float(me.smog) < 50.0:
		var left := 0.0
		var from := p
		for i in range(_leg, _legs.size()):
			left += absf(_legs[i].to.x - from.x) + absf(_legs[i].to.z - from.z)
			from = _legs[i].to
		if left > (p.y - t.y) / 45.0 * float(me.smog) * 0.8:
			y = maxf(minf(p.y, World.SMOG_TOP + 160.0), World.SMOG_TOP + 60.0)
	var cruise: float = maxf(World.SMOG_TOP + 90.0, t.y)
	if out_t != out_p:   # city <-> suburbs: over the smog, up in the Lanes
		y = cruise
		final = false
	if out_t and out_p and info.kind != "roof" and Vector2(p.x - t.x, p.z - t.z).length() > (7.0 if p.y > t.y + 6.0 else 14.0):
		y = t.y + 15.0   # over the hedges and the lamps, then down onto the drive
	if final:
		var far := Vector2(p.x - ap.x, p.z - ap.z).length()
		var at := t if far < 26.0 and absf(p.y - t.y) < (20.0 if out_t else 14.0) else ap
		var way: Vector3 = _legs[_leg].dir if _leg < _legs.size() else _axis(Vector3(at.x - p.x, 0, at.z - p.z))
		return {"to": at, "dir": way, "then": Vector3.ZERO, "last": true, "y": y}
	if _leg >= _legs.size():
		_legs_to = Vector3.INF
		return {}
	var leg: Dictionary = _legs[_leg]
	return {"to": leg.to, "dir": leg.dir, "then": _legs[_leg + 1].dir if _leg + 1 < _legs.size() else Vector3.ZERO,
		"last": false, "y": y}


func _fly(info: Dictionary) -> void:
	var w := _way(info)
	if w.is_empty():
		_stop_here()
		return
	var p := car.global_position
	var vel := car.velocity
	_stuck_check(info)
	# They steer for where the taxi will be by the time the key is down, as well as they can judge it.
	var ahead := p + vel * float(me.react) * _judge
	var to: Vector3 = w.to
	var flat := Vector3(to.x - p.x, 0, to.z - p.z)
	var dir: Vector3 = w.dir
	var then: Vector3 = w.then
	var smog := World.in_smog(p)
	var fwd := Vector3(-sin(_yaw_aim), 0, -cos(_yaw_aim))   # the nose once the taps so far are through
	if dir == Vector3.ZERO:
		dir = fwd
	var near_stop: bool = w.last and flat.length() < 26.0
	# A corner coming up: turn just before the crossing's middle.
	if then != Vector3.ZERO:
		var left := (to - ahead).dot(dir)
		if left < maxf(vel.dot(dir), 4.0) * (0.21 + _corner_err):
			_leg += 1
			_busy.clear()
			_corner_err = _rng.randfn(0.0, float(me.aim))
			_judge = clampf(1.0 + _rng.randfn(0.0, float(me.judge)), 0.5, 1.5)
			dir = then
			to = _legs[_leg].to
			then = _legs[_leg + 1].dir if _leg + 1 < _legs.size() else Vector3.ZERO
	# The nose: eighth turns, a tap each.
	if not near_stop and fwd.dot(dir) < 0.92 and _yaw_due == 0:
		var diff := wrapf(atan2(-dir.x, -dir.z) - _yaw_aim, -PI, PI)
		var gap := 0.0
		for n in absi(roundi(diff / (PI / 4.0))):
			_turn_tap(diff > 0.0, gap)
			gap += 0.13 * _rng.randf_range(0.85, 1.4)
		fwd = Vector3(-sin(_yaw_aim), 0, -cos(_yaw_aim))
	var turning := absf(wrapf(_yaw_aim - car.rotation.y, -PI, PI)) > 0.35
	var right := Vector3(-fwd.z, 0, fwd.x)

	# How fast: what they dare here, slower for corners and stops.
	var dare: float = me.smog if smog else me.cruise
	var rem := (to - ahead).dot(fwd)
	var long_way: bool = rem > 160.0 and not smog and not w.last and absf(float(w.y) - p.y) < 40.0
	if smog:
		dare = minf(dare, maxf(sqrt(2.0 * 40.0 * 0.8 * maxf(_sight(p) * float(me.trust) - 40.0 * float(me.react) - 4.0, 3.0)), 14.0))
	if float(me.boost) > 0.0 and long_way:
		dare = me.boost
	var want := dare
	var round_corner := INF   # up or down no faster than this
	if then != Vector3.ZERO and absf(then.dot(dir)) < 0.7:
		var at := float(me.corner)
		if rem < 60.0 and _t > _blind_until:   # a look down the next street, at the height they'll have there
			var mid := Vector3(to.x, p.y + vel.y * clampf(rem / maxf(vel.dot(dir), 10.0), 0.0, 1.0), to.z)
			for step: float in [0.0, vel.y * 0.5]:
				if _free(mid + Vector3.UP * step, then * minf(_sight(p), 50.0), then) < 1.0:
					at = minf(at, 14.0)
					round_corner = 18.0
		want = minf(want, sqrt(at * at + 2.0 * 40.0 * 0.7 * maxf(rem, 0.0)))
	if p.y > World.CROWN_BOTTOM - 80.0 and float(me.smog) < 48.0:   # the limit on the speedometer
		want = minf(want, 27.0)
		round_corner = minf(round_corner, 20.0)
	if w.last:
		var room := absf(rem) - 1.5
		want = minf(want, sqrt(2.0 * 40.0 * 0.55 * maxf(room, 0.0))) if room > 0.0 else 0.0
		if near_stop:
			want = minf(want, 11.0)
		if rem < 0.0:
			want = -minf(want, 10.0)
		if w.get("hold", false):
			want = 0.0

	# Up and down, Shift for the long way.
	var y: float = _stuck_y if _t < _stuck_until else float(w.y)
	if y < p.y + 5.0 and flat.length() > 12.0 and _free(p, Vector3.DOWN * 7.0, fwd) < 1.0:   # off a roof: lift first
		y = p.y + 5.0
	var into_smog: bool = y < World.SMOG_TOP and p.y + vel.y * 1.6 < World.SMOG_TOP + 20.0 and y < p.y
	var corner_near: bool = turning or (then != Vector3.ZERO and (to - p).dot(dir) < maxf(vel.dot(dir), 10.0) * 1.1)
	if y < p.y and float(me.smog) < 40.0:
		corner_near = true   # (the careful one never dives at full boost)
	var lift_boost := absf(y - p.y) > 90.0 and (float(me.smog) > 50.0 or not (smog or into_smog or corner_near))

	# Something in the way?
	if smog and not near_stop:   # climbing or diving too: not both at full speed
		want = minf(want, sqrt(maxf(pow(float(me.smog), 2) * 1.5 - vel.y * vel.y, 150.0)))
	# The sonar in the smog, about every two seconds.
	if (smog or (p.y < World.SMOG_TOP + 120.0 and y < World.SMOG_TOP)) and _t - _ping_at > 1.9 and float(car.get("sonar_health")) > 0.0 \
			and state.has("smog"):
		_ping_at = _t
		_keys.append([_t, "sonar", true])
		_keys.append([_t + 0.06, "sonar", false])
	var top := minf(81.0 if lift_boost else 45.0, round_corner)
	if not lift_boost:   # easing in to the height they want
		top = minf(top, maxf(sqrt(70.0 * absf(y - p.y)), 9.0))
		if y < 8.0 and p.y < 30.0:   # onto a driveway: gently
			top = minf(top, 14.0)
	var plan := _plan_move(p, to, right, y, top, want, w.last)
	_note = plan.note
	want = plan.want
	_want = want
	lift_boost = lift_boost and float(plan.cap) > 45.0
	to += right * float(plan.lat)
	if _note == "stop":   # everything off, also what the fingers were about to press
		_keys = _keys.filter(func(k: Array) -> bool: return not k[2] or not FLYING.has(k[1]))
		for a: String in FLYING:
			_held[a] = true if Input.is_action_pressed(a) else bool(_held.get(a, false))
			_hold(a, false)
		_busy.clear()
		return

	var v_f := vel.dot(fwd)
	var creep := near_stop or bool(w.get("hold", false))
	if creep and _note == "" and absf(v_f) < 13.0:   # the last few metres: short presses
		_nudge("along", "throttle", "brake", (to - p).dot(fwd), v_f, 22.0, 40.0, 11.0, 2.0)
	else:
		_hold("throttle", want > 0.5 and v_f < want - 1.0)
		_hold("brake", want < -0.5 and v_f > want or v_f > want + 12.0)

	# Sideways: the street's middle, the stop, or round what's in the way.
	if not turning:
		_slide(to, p, right, vel, fwd, 1.8 if creep else 2.6)

	var cap: float = plan.cap
	if absf(vel.y) > cap + 4.0 or (cap < 40.0 and absf(vel.y) > cap - 4.0):   # fast enough
		_hold("climb", false)
		_hold("descend", false)
	else:
		_nudge("lift", "climb", "descend", float(plan.y) - p.y, vel.y, 70.0, 70.0, cap, 1.8 if creep else 3.0)
	_hold("boost", lift_boost or want > 58.0)
	if _log and _t > _trace_t:
		_trace_t = _t + 0.5
		print("[play] %.1f s (wall %.0f, proc %.1f phys %.1f ms) %s p %s v %s to %s%s y %.0f want %.0f plan '%s' nose %s" % [_t, Time.get_ticks_msec() / 1000.0,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			_doing, p.round(), vel.round(), to.round(),
			" LAST" if w.last else "", w.y, want, _note, fwd.round()])


## Sideways to `to`, as far as there's room.
func _slide(to: Vector3, p: Vector3, right: Vector3, vel: Vector3, fwd: Vector3, slack: float) -> void:
	var e := (to - p).dot(right)
	if absf(e) > slack:
		var room := _free(p, right * (e + signf(e) * 1.5), fwd)
		if room < 1.0:
			e = signf(e) * maxf(absf(e) * room - 1.0, 0.0)
	_nudge("side", "strafe_right", "strafe_left", e, vel.dot(right), 94.0, 94.0, 42.0, slack)


## Pictures the next second or two for each move they could make and takes the first that stays clear, the most
## wanted first. {lat (sideways off the way, m), y, cap (m/s up or down), want (m/s ahead), note}
func _plan_move(p: Vector3, to: Vector3, right: Vector3, y: float, top: float, want: float, last: bool) -> Dictionary:
	_panic = false
	var easy := {"lat": 0.0, "y": y, "cap": top, "want": want, "note": ""}
	if _t < _blind_until:
		return easy
	_see_traffic(p)
	var sight := _sight(p)
	if World.in_smog(p):   # no faster up or down than they can see (`trust` = how far they think they do)
		top = minf(top, maxf(sqrt(2.0 * 60.0 * maxf(sight * float(me.trust) - 45.0 * float(me.react) - 4.0, 4.0)), 14.0))
		easy.cap = top
	var hit := _picture(easy, to, right, last, sight)
	if hit == INF:
		if _t > _keep_until:
			_kept = {}
			return easy
	elif _t - _hazard_seen > 0.8 and _rng.randf() < float(me.miss):
		_blind_until = _t + _rng.randf_range(0.3, 0.9)   # looked at the phone, the mirror, the passenger...
		_hazard_seen = _t
		return easy
	if hit < INF:
		_hazard_seen = _t
	if not _kept.is_empty() and _t < _keep_until and _picture(_kept, to, right, last, sight) == INF:   # still good: no dithering
		return _kept
	var flip := 1.0 if _rng.randf() < 0.5 else -1.0
	var lats := [[0.0, 0.0], [5.0 * flip, 0.3], [-5.0 * flip, 0.32], [10.0 * flip, 0.5], [-10.0 * flip, 0.52],
		[14.0 * flip, 0.8], [-14.0 * flip, 0.82]]
	var off := (to - p).dot(right)
	if absf(off) > 4.0:   # stay on the line they're on, or a bit either side of it
		lats.append_array([[-off, 0.4], [-off + 6.0 * flip, 0.6], [-off - 6.0 * flip, 0.62]])
	var lifts := [[y, top, 0.0], [y, 18.0, 0.35], [p.y, 45.0, 0.45], [p.y + 6.0, 45.0, 0.4], [p.y - 6.0, 45.0, 0.42],
		[p.y + 13.0, 45.0, 0.6], [p.y - 13.0, 45.0, 0.62]]
	var goes := [[want, 0.0], [minf(want, maxf(want * 0.55, 12.0)), 0.45], [minf(want, 8.0), 0.9], [0.0, 1.2]]
	if want < 12.0:
		goes = [[want, 0.0], [14.0, 0.7], [-9.0, 0.8], [0.0, 0.9]]
	var all: Array = []
	for l: Array in lats:
		for u: Array in lifts:
			for g: Array in goes:
				all.append([float(l[1]) + float(u[2]) + float(g[1]), l[0], u[0], u[1], g[0]])
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best := easy
	var best_hit := hit
	for i in mini(all.size(), 80):
		var a: Array = all[i]
		var m := {"lat": a[1], "y": a[2], "cap": a[3], "want": a[4], "note": "round it"}
		var h := _picture(m, to, right, last, sight)
		if h > best_hit:
			best = m
			best_hit = h
		if h == INF:
			break
	if _log and best_hit < INF:
		print("[plan] %.1f s easy %.1f best %.1f by %s | at %s yaw %.2f aim %.2f due %d to %s y %.0f want %.0f v %s keys %s" % [_t, hit, best_hit, _why, p, car.rotation.y,
			_yaw_aim, _yaw_due, to.round(), y, want, car.velocity.round(), _held.keys().filter(func(k: String) -> bool: return _held[k])])
	if best_hit < INF:   # nothing is clear: brakes, and whatever buys the most time
		_panic = true
		if best_hit <= hit + 0.05:
			best = {"lat": -off, "y": p.y, "cap": 45.0, "want": 0.0, "note": "stop"}
		else:
			best = best.duplicate()
			best.want = minf(float(best.want), 0.0)
	_kept = best
	_keep_until = _t + 0.7
	return best


## How far they see from here (m).
func _sight(p: Vector3) -> float:
	if not World.in_smog(p):
		return SIGHT
	var worn := clampf(float(car.get("sonar_health")) / 70.0, 0.0, 1.0)
	return maxf(SIGHT_SMOG, SIGHT_SONAR * worn * (1.0 if _t - _ping_at < SONAR_LASTS else 0.0))


## Where that move takes the taxi (then all keys let go, till it stands): s until it hits something they can see, INF = clear.
func _picture(m: Dictionary, to: Vector3, right: Vector3, last: bool, sight: float) -> float:
	var step := 0.1
	var react: float = me.react
	var h := car.rotation.y
	var pos := car.global_position
	var start := pos
	var fwd := Vector3(-sin(h), 0, -cos(h))
	var side := Vector3(-fwd.z, 0, fwd.x)
	var v := car.velocity
	var f := v.dot(fwd)
	var l := v.dot(side)
	var u := v.y
	var down := {}   # the keys, and the presses already on their way to the fingers
	for a: String in FLYING:
		down[a] = Input.is_action_pressed(a)
	var due := _keys.filter(func(k: Array) -> bool: return down.has(k[1]))
	due.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var next := 0
	var way := Vector3(right.z, 0, -right.x)   # the nose once the turns are through
	var from := pos
	var t := 0.0
	var n := 0
	while t < 3.2:
		t += step
		n += 1
		if _yaw_due == 0 or t > react:
			h += wrapf(_yaw_aim - h, -PI, PI) * 0.59
		fwd = Vector3(-sin(h), 0, -cos(h))
		side = Vector3(-fwd.z, 0, fwd.x)
		while next < due.size() and float(due[next][0]) <= _t + t - step * 0.5:
			down[due[next][1]] = due[next][2]
			next += 1
		var more := 1.8 if down.boost else 1.0
		var go := Vector3((float(down.throttle) - float(down.brake)) * 55.0 * more, (float(down.strafe_right) - float(down.strafe_left)) * 42.0,
			(float(down.climb) - float(down.descend)) * 45.0 * more)
		if t > react + PICTURE:
			go = Vector3.ZERO
		elif t > react:
			var e := (to - pos).dot(right) + float(m.lat)
			var dy := float(m.y) - pos.y
			go.x = float(m.want)
			if last and float(m.want) > 0.0:
				go.x = minf(go.x, sqrt(44.0 * maxf((to - pos).dot(way), 0.0)))
			go.y = signf(e) * minf(42.0, sqrt(110.0 * absf(e)))
			go.z = signf(dy) * minf(float(m.cap), sqrt(84.0 * absf(dy)))
		f = move_toward(f, go.x, (22.0 if absf(go.x) > absf(f) else 40.0) * step)
		l = move_toward(l, go.y, 94.0 * step)
		u = move_toward(u, go.z, 70.0 * step)
		pos += (fwd * f + side * l + Vector3.UP * u) * step * _judge
		if pos.y < 1.6:   # the ground
			if u < -6.0:
				return t
			pos.y = 1.6
		for c: Array in _others:   # the traffic, where it will be by then
			var d: Vector3 = (c[0] as Vector3) + (c[1] as Vector3) * t * _judge - pos
			var half: Vector3 = c[2]
			if absf(d.y) < half.y + 1.6 and absf(d.x) < half.x + 2.4 and absf(d.z) < half.z + 2.4:
				_why = "traffic %s %s" % [c[1], half]
				return t
		if n % 3 == 0:
			if from.distance_to(start) > sight:
				return INF
			if pos.distance_to(from) > 0.05 and _free(from, pos - from, fwd) < 1.0:
				_why = "wall %s -> %s" % [from, pos]
				return t
			from = pos
			if t > react + PICTURE and absf(f) + absf(l) + absf(u) < 2.0:
				return INF
	return INF


## The cars around, and which way they're going (seen, so it takes two looks).
func _see_traffic(p: Vector3) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 30.0 if World.in_smog(p) else 95.0
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.collision_mask = World.LAYER_TRAFFIC
	q.exclude = [car.get_rid()]
	var seen := {}
	_others.clear()
	for r: Dictionary in car.get_world_3d().direct_space_state.intersect_shape(q, 32):
		var o: Node3D = r.collider
		var id := o.get_instance_id()
		if seen.has(id):
			continue
		var at := o.global_position
		var vel := Vector3.ZERO
		if _seen.has(id) and _t - float(_seen[id][1]) > 0.01:
			vel = (at - (_seen[id][0] as Vector3)) / (_t - float(_seen[id][1]))
			if vel.length() > 130.0:
				vel = Vector3.ZERO
		seen[id] = [at, _t]
		var half := Vector3(1.3, 1.0, 2.8)
		for c in o.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
				half = ((c as CollisionShape3D).shape as BoxShape3D).size / 2.0
				break
		var b := o.global_transform.basis.orthonormalized()
		half = (b.x * half.x).abs() + (b.y * half.y).abs() + (b.z * half.z).abs()
		_others.append([at, vel, half])
	_seen = seen


var _box: BoxShape3D
var _slim: BoxShape3D

## Share of `motion` the taxi can fly from `from` before it hits something.
func _free(from: Vector3, motion: Vector3, fwd: Vector3) -> float:
	if _box == null:
		_box = BoxShape3D.new()
		_box.size = Vector3(3.2, 2.6, 5.6)
		_slim = BoxShape3D.new()
		_slim.size = Vector3(2.0, 1.5, 4.9)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _box
	q.transform = Transform3D(Basis.looking_at(fwd), from + fwd * 0.43 + Vector3.DOWN * 0.13)   # (Car.TAXI_BOX_AT)
	q.motion = motion
	q.collision_mask = World.LAYER_WORLD
	q.exclude = [car.get_rid()]
	var share := car.get_world_3d().direct_space_state.cast_motion(q)[0]
	if share <= 0.0:   # already touching something: a slimmer look, or every way seems shut
		q.shape = _slim
		share = car.get_world_3d().direct_space_state.cast_motion(q)[0]
	return share


## No nearer the goal for a while: back out and try higher or lower, like anyone would.
func _stuck_check(info: Dictionary) -> void:
	var t: Vector3 = info.pos
	var p := car.global_position
	var far := absf(t.x - p.x) + absf(t.y - p.y) + absf(t.z - p.z)
	if far < _best - 4.0 or far > _best + 150.0:
		_best = far
		_best_t = _t
		_stuck_n = 0
	elif _t - _best_t > 9.0:
		_best_t = _t
		_best = far
		_stuck_n += 1
		_day.stuck += 1
		_stuck_dir = 1.0 if _rng.randf() < 0.6 else -1.0
		var by := 18.0 + 14.0 * _stuck_n   # further each time, and on along the street at that height
		_stuck_y = clampf(p.y + by * _stuck_dir, 25.0, World.CEILING - 10.0)
		_stuck_until = _t + 4.0 + _stuck_n
		_legs_to = Vector3.INF
		print("[play] stuck %d: %s at %s, %.0f m from %s (%s)" % [_stuck_n, _doing, p.round(), far, t.round(), info.kind])
		if _stuck_n >= 8:
			_stuck_n = 0
			_tap("reset_car", 1.0)   # Backspace: back to the garage


static func _axis(v: Vector3) -> Vector3:
	if absf(v.x) > absf(v.z):
		return Vector3(signf(v.x), 0, 0)
	return Vector3(0, 0, signf(v.z)) if v.z != 0.0 else Vector3.FORWARD


static func _eighth(v: Vector3) -> Vector3:
	if v.length() < 0.1:
		return Vector3.FORWARD
	var a := snappedf(atan2(v.x, v.z), PI / 4.0)
	return Vector3(sin(a), 0, cos(a))
