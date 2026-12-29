class_name TipsyBody
extends RefCounted
## The Partier getting in and out of the taxi on their own two unsteady feet (Cutscenes; owner 2026-12-17: more
## dramatic, the turn at the car door clumsy). No walk animation: the hips, the lean and the arms follow keys
## over time, every foot is planted where it lands and stays there until its next step (leg IK), the knees give
## when the hips go further than the legs reach.
## Places are metres from `origin` (the foot or the top of the stairs, moving with the treads while they ride):
## `a` towards the taxi, `b` towards its front (on the stairs, which run a little towards its tail: along them and
## across, track "on" = 1). Headings are degrees from facing the taxi, + by way of its front.
## "N" = the hand on the taxi's front side (the handrail and the car door when facing the taxi), "F" = the other.

const DIM := {"a": 0.0, "b": 0.0, "th": 0.0, "f": 0.0, "s": 0.0, "sag": 0.0, "hx": 0.0, "hy": 0.0,
	"wide": 0.0, "flail": 0.0, "wave": 0.0, "door": 0.0, "on": 0.0,
	"oa": 0.0, "ob": 0.0}   # (oa, ob: added to a and b, the car door's place from the stairs' top)
const AIRTIME := 0.44        # s a foot is off the floor, at most
const LIFT := 0.09           # m it goes up
const TREAD := 0.31          # m, half of it either way = as far as a foot may stand off the middle of the landing

var person: Node3D
var near := "R"              # the hand that is "N"
var origin := Callable()     # t -> world
var grips := {}              # name -> Callable () -> world spot of the wrist, or [where the knuckles go, the fingers' way, the palm's way, CURLS name]
var to_taxi := Vector3.FORWARD
var to_front := Vector3.RIGHT
var stairs := 0.0            # rad, how far the stairs' way is turned from straight at the taxi
var sk: Skeleton3D

var _tracks := {}            # name -> [[t, value], ...]
var _afoot := []             # [from, to], s: the steps there come from Gait
var tread := 1.0             # how much slower their feet are than others'
var _steps := []             # {t, side, dur, at: {a, b, dy, th}}, by time
var _hands := {"N": [], "F": []}   # [t, grip name, weight, seconds to get there]
var _curl: HandAim
var _rest: Array             # bone globals of the neutral frame (skeleton space)
var _neutral: Array[Transform3D]
var _ankle := {}             # "L"/"R" -> person space, standing
var _size := 1.0
var _hand_len := {}          # "L"/"R" -> m, wrist to knuckles as drawn
var _last := -1.0            # t of the last frame()
var _planted := false
var aboard := INF            # s: from then on the treads carry them (`origin` moves); a foot that landed before stays on the landing
var apart := Gait.APART      # m between their ankles, at least
var unsteady := 1.0          # how much they sway (PackMoves: hardly)
var land_y := -0.72          # the landing (car space)
var waist := 0.9            # m over the floor they stand on: where a hand takes a door (each their own, owner 2026-12-23)
var own_arm := {"N": 1.0, "F": 1.0}   # how much of each arm is worked out here (0 = it has something of its own: a bag, a stick, a phone)


func _init(p: Node3D, hand: String) -> void:
	person = p
	near = hand
	sk = Models._skeleton(p)
	_size = p.scale.x
	_neutral = Models.neutral(p)
	Models.pose(p, 0.0, 0.0, 1.0)
	_rest = p.get_meta("neutral_globals")
	var bones: Array = p.get_meta("bones")
	waist = (bones[sk.find_bone("Abdomen")] as Transform3D).origin.y * _size - 0.06 - (ElderBody.KNEES * _size if p.has_meta("elder") else 0.0)
	for h: String in ["L", "R"]:
		_ankle[h] = (bones[sk.find_bone("Foot." + h)] as Transform3D).origin
		_hand_len[h] = (_rest[sk.find_bone("Wrist." + h)] as Transform3D).origin.distance_to((_rest[sk.find_bone("Middle2." + h)] as Transform3D).origin) \
			* Models.HAND_SCALE * sk.global_basis.get_scale().x
	_curl = HandAim.new()
	sk.add_child(_curl)


## The way they face at heading `th` (car x, z).
static func _way(th: float) -> Vector2:
	return Vector2(-cos(deg_to_rad(th)), -sin(deg_to_rad(th)))


## [the N shoulder from their origin, standing (x ahead, y up, z to the N side), how far that hand's knuckles reach].
func _shoulder() -> Array:
	var bones: Array = person.get_meta("bones")
	var h := side_of("N")
	var o := func(b: String) -> Vector3: return (bones[sk.find_bone(b + h)] as Transform3D).origin * _size
	var s: Vector3 = o.call("UpperArm.")
	var e: Vector3 = o.call("LowerArm.")
	var w: Vector3 = o.call("Wrist.")
	return [Vector3(-s.z, s.y, absf(s.x)), (s.distance_to(e) + e.distance_to(w)) * 0.93 + float(_hand_len[h]) * 0.7]


## How far (level) the N hand gets from its shoulder, at the height of `to` (car space), standing on the landing.
func _level(to: Vector3) -> float:
	var s := _shoulder()
	var up := land_y + (s[0] as Vector3).y - to.y
	return maxf(sqrt(maxf(float(s[1]) * float(s[1]) - up * up, 0.0)), 0.12)


const REACH_OUT := 0.5   # rad: ... that far out to the N side (straight ahead, the arm hanging down to a low handle went through the belly)


const NEAR_CAR := 1.16       # m from the car's middle: no nearer to the taxi's side than this (their knees, the landing's edge)


## Where they stand to open the door by `to` (car space), and the heading (`th`, or as much more square to the taxi as a
## short or low arm needs): [x, z, th].
func _handle_spot(to: Vector3, th: float) -> Array:
	var far := _level(to)
	var from: Vector3 = _shoulder()[0]
	while th > -20.0 and NEAR_CAR + (_way(th) * from.x + _way(th + 90.0) * from.z).x - to.x > far * 0.95:
		th -= 5.0
	var p := _reach_spot(to, th, NEAR_CAR)
	return [p.x, p.y, th]


## Where they stand (car x, z), facing `th`, to have `to` (car space) at the end of a comfortable arm ahead of the N shoulder
## and out to its side, the back upright.
## `min_x`: no nearer to the taxi than that (their knees): along it instead, until the arm gets there.
func _reach_spot(to: Vector3, th: float, min_x := 0.0) -> Vector2:
	var from: Vector3 = _shoulder()[0]
	var far := _level(to)
	var arm := _way(th) * from.x + _way(th + 90.0) * from.z   # (from their middle to the shoulder)
	var p := Vector2(to.x, to.z) - _way(th) * far * cos(REACH_OUT) - _way(th + 90.0) * far * sin(REACH_OUT) - arm
	if p.x < min_x:
		var across := min_x + arm.x - to.x
		p = Vector2(min_x, to.z + sqrt(maxf(far * far - across * across, 0.0)) - arm.y)
	return p


## Nothing of it left on the skeleton (somebody else moves them now).
func mute() -> void:
	_plant(false)
	_curl.aims.clear()
	_curl.curls.clear()
	_now.clear()
	_last = -1.0


func side_of(w: String) -> String:
	return near if w == "N" else ("L" if near == "R" else "R")


# ---------------------------------------------------------------- the score

## How much slower than written the score is played (owner: heavier, not rushing): [[from, factor], ...], seconds
## after a base time. Turns and knocks drag the most.
const WALK_PACE := [[0.0, 1.25]]
const RIDE_PACE := [[0.0, 1.25]]
const DOOR_PACE := [[0.0, 1.25], [1.25, 1.45], [2.5, 1.75], [3.15, 1.4]]
const HANG_PACE := [[0.0, 1.45], [1.0, 1.5], [2.0, 1.3]]
const KNOCK := 4.15            # their head hits the doorway's post, s of the walk (as written)
const FLOOR_PACE := [[0.0, 1.25], [1.35, 1.35], [2.65, 1.65], [3.7, 1.3], [4.15, 1.1], [4.6, 1.35]]
var _base := 0.0
var _pace: Array = []


func _tempo(base: float, pace: Array) -> void:
	_base = base
	_pace = pace


static func stretch(d: float, pace: Array) -> float:
	if d <= 0.0 or pace.is_empty():
		return d
	var sum := 0.0
	for i in pace.size():
		var to := float(pace[i + 1][0]) if i + 1 < pace.size() else INF
		sum += maxf(0.0, minf(d, to) - float(pace[i][0])) * float(pace[i][1])
	return sum


func _real(t: float) -> float:
	return _base + stretch(t - _base, _pace) if not _pace.is_empty() else t


func let_go() -> void:   # (the functions in here hold this object: it would never be freed)
	grips.clear()
	origin = Callable()
	with_door = Callable()


func key(at: float, values: Dictionary) -> void:
	var t := _real(at)
	for n: String in values:
		if not _tracks.has(n):
			_tracks[n] = []
		(_tracks[n] as Array).append([t, float(values[n])])


## A knock: they arrive here faster and faster, and stop dead (key() eases into its place instead).
func hit(at: float, values: Dictionary) -> void:
	key(at, values)
	for n: String in values:
		(_tracks[n][-1] as Array).append(true)


## The hand goes to grips[what], there `move` s after `t`, held by `weight` (0 = lets go).
func grab(w: String, t: float, what: String, weight: float, move: float) -> void:
	(_hands[w] as Array).append([_real(t), what, weight, _real(t + move) - _real(t)])


## Feet landing at these times after `from`, taking turns, starting with `side`; each one where the body will be
## halfway through its stand there. `on_stairs`: not over the landing's edges. `last`: the place they end up at.
func walk(from: float, times: Array, side: String) -> void:
	for i in times.size():
		var t := _real(from + float(times[i]))
		var other := _real(from + float(times[i - 1])) if i > 0 else t - AIRTIME
		_steps.append({"t": t, "side": side, "dur": clampf(t - other + 0.08, 0.2, AIRTIME), "at": {}})
		side = "F" if side == "N" else "N"


## One foot to a given place.
func step(t: float, side: String, dur: float, at: Dictionary) -> void:
	_steps.append({"t": _real(t), "side": side, "dur": _real(t) - _real(t - dur), "at": at})


## On their feet from `t0` to `t1`: the steps are worked out from the body's way (Gait), none are written.
func on_feet(t0: float, t1: float) -> void:
	_afoot.append([_real(t0), _real(t1)])


## Where the body is at `t` and which way it faces (a, b; rad), the stairs' own way turned in.
func _way_at(t: float) -> Array:
	var p := _place(t)
	var turned := value("on", t) * stairs * _hand_of()
	return [Vector2(float(p.a), float(p.b)).rotated(turned), deg_to_rad(float(p.th)) + turned]


## +1 if turning from the taxi to its front goes round Vector3.UP the positive way.
func _hand_of() -> float:
	return signf(to_taxi.cross(to_front).y)


## An ankle from the middle of its foot's place: (to the + side, ahead), m.
func _ankle_off(side: String) -> Vector2:
	var a: Vector3 = _ankle[side_of(side)]
	return Vector2(a.x * (1.0 if near == "R" else -1.0), -a.z) * _size


func _walk_it(t0: float, t1: float) -> void:
	var feet := {}
	for side: String in ["N", "F"]:
		var at := {}
		for s: Dictionary in _steps:
			if s.side == side and float(s.t) <= t0 + 0.001:
				at = s.at
		var turned := float(at.way) * _hand_of()
		var h := deg_to_rad(float(at.th)) + turned
		var off := _ankle_off(side)
		feet[side] = [Vector2(float(at.a), float(at.b)).rotated(turned) + Gait.side_way(h) * off.x + Vector2.from_angle(h) * off.y, h]
	var n := _ankle_off("N")
	var f := _ankle_off("F")
	var legs := _size * (ElderBody.LEGS if person.has_meta("elder") else 1.0)
	for s: Dictionary in Gait.plan(_way_at, feet, t0, t1, (n.x - f.x) * 0.5, (n.y + f.y) * 0.5, tread, legs, apart):
		var h := float(s.th)
		var off := _ankle_off(s.side)
		var c: Vector2 = (s.ankle as Vector2) - Gait.side_way(h) * off.x - Vector2.from_angle(h) * off.y
		_steps.append({"t": s.t, "side": s.side, "dur": s.dur, "arc": s.arc, "at": {"a": c.x, "b": c.y, "dy": 0.0, "th": rad_to_deg(h), "way": 0.0}})
	_steps.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.t) < float(y.t))


## How much the feet swivel at `t` (Gait.swivel): only while they are on them.
func _swivels(t: float) -> float:
	var k := 0.0
	for a: Array in _afoot:
		k = maxf(k, smoothstep(float(a[0]) - 0.01, float(a[0]) + 0.2, t) * (1.0 - smoothstep(float(a[1]) + Gait.LATE - 0.2, float(a[1]) + Gait.LATE, t)))
	return k


## [the place, the yaw] of a foot as it is now: swivelled round its ankle after the body.
func _swivelled(o: Vector3, at: Dictionary, side: String, h: float, k: float) -> Array:
	var spot := _spot(o, at)
	var way := _yaw(at)
	if k <= 0.0:
		return [spot, way]
	var th := deg_to_rad(float(at.th)) + float(at.way) * _hand_of()
	var turn := (Gait.swivel(th, h) - th) * _hand_of() * k
	var ankle := Basis(Vector3.UP, way) * ((_ankle[side_of(side)] as Vector3) * Vector3(1, 0, 1) * _size)
	return [spot + ankle - ankle.rotated(Vector3.UP, turn), way + turn]


## Works out where the feet land, once everything is written.
func ready(start: float) -> void:
	for n: String in _tracks:
		(_tracks[n] as Array).sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for w: String in _hands:
		(_hands[w] as Array).sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	_steps.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.t) < float(y.t))
	for i in _steps.size():
		var s: Dictionary = _steps[i]
		if not (s.at as Dictionary).is_empty():
			s.at = (s.at as Dictionary).duplicate()
			s.at.a = float(s.at.a) + value("oa", float(s.t))
			s.at.b = float(s.at.b) + value("ob", float(s.t))
			continue
		var till := float(s.t) + 0.5
		for j in range(i + 1, _steps.size()):
			if _steps[j].side == s.side:
				till = minf(float(_steps[j].t) - float(_steps[j].dur), till)
				break
		s.at = _place((float(s.t) + till) * 0.5)
	var first := _place(start)
	for w: String in ["N", "F"]:
		_steps.push_front({"t": start - 10.0, "side": w, "dur": 0.1, "at": first})
	for s: Dictionary in _steps:   # (which way its place is measured: as it lands)
		s.at = (s.at as Dictionary).duplicate()
		s.at.way = value("on", float(s.t)) * stairs
		if float(s.at.get("out", 0.0)) > 0.0:   # a wide stance
			var n := deg_to_rad(float(s.at.th) + (90.0 if s.side == "N" else -90.0))
			s.at.a += cos(n) * float(s.at.out)
			s.at.b += sin(n) * float(s.at.out)
	for a: Array in _afoot:
		if a.size() > 2:   # (PadMoves.stroll: its own steps, from where the feet are by then)
			(a[2] as Callable).call()
		else:
			_walk_it(a[0], a[1])
	_meet_door()


# ---------------------------------------------------------------- a hand on the car door

const TOUCH := 0.015         # m off its grip a hand still counts as on it
var with_door := Callable()  # (amount, Callable) -> what the Callable gives with the door that far open
var _meets := []             # {w, name, at: the door's key as the hand gets there, off: the grab() that lets go}


## Hand `w` has the door by grips[`name`] from the door key `at` until its last grab() so far: once the score is written,
## how far the door is open when it meets the hand, and when the hand lets go, come from what this arm really reaches
## (owner 2026-12-24: hands hung in the air beside the door).
func meet(w: String, name: String, at: Array) -> void:
	_meets.append({"w": w, "name": name, "at": at, "off": _hands[w][-1]})


## How far (m) hand `w` stays from the grip, the body as it is posed now and the door as far open as `amount`.
func _short(w: String, name: String, amount: float) -> float:
	return with_door.call(amount, func() -> float:
		var arm := _arm(w)
		var to := _taken(w, name)
		var spot: Vector3 = (grips[name] as Callable).call()[0]
		var wrist := ((to[0] as Vector3) - (arm[0] as Vector3)).limit_length((float(arm[1]) + float(arm[2])) * ARM_OUT)
		return ((arm[0] as Vector3) + wrist + Basis(to[1] as Quaternion).x * float(_hand_len[side_of(w)])).distance_to(spot))


func _meet_door() -> void:
	if _meets.is_empty() or not with_door.is_valid():
		return
	var was := person.global_transform
	var size := _size
	var pose: Array[Transform3D] = []
	for b in sk.get_bone_count():
		pose.append(sk.get_bone_pose(b))
	for m: Dictionary in _meets:
		var at: Array = m.at
		var off: Array = m.off
		_body(float(at[0]))
		if float(at[1]) > 0.12:   # (open already: it comes to the hand by itself that far)
			var d := float(at[1])
			var least := INF
			while d > 0.12:
				var gap := _short(m.w, m.name, d)
				if gap < least:
					least = gap
					at[1] = d
				if gap < TOUCH:
					break
				d -= 0.03
		var most := _short(m.w, m.name, float(at[1])) + TOUCH
		var t := float(at[0]) + 0.05
		while t < float(off[0]):
			_body(t)
			if _short(m.w, m.name, value("door", t)) > most:
				off[0] = t - 0.03
				break
			t += 0.033
	mute()
	_size = size
	for b in pose.size():
		sk.set_bone_pose(b, pose[b])
	person.global_transform = was


func _place(t: float) -> Dictionary:
	return {"a": value("a", t) + value("oa", t), "b": value("b", t) + value("ob", t), "dy": 0.0, "th": value("th", t), "out": 0.09 * value("wide", t)}


## A track at `t`: through every key, easing at the turning points, never past them.
func value(n: String, t: float) -> float:
	var k: Array = _tracks.get(n, [])
	if k.is_empty():
		return float(DIM.get(n, 0.0))
	if t <= float(k[0][0]):
		return k[0][1]
	for i in k.size() - 1:
		if t < float(k[i + 1][0]):
			var h := float(k[i + 1][0]) - float(k[i][0])
			var u := (t - float(k[i][0])) / h
			var m0 := _slope(k, i) * h
			var m1 := _slope(k, i + 1) * h
			if (k[i] as Array).size() > 2:
				m0 = 0.0
			if (k[i + 1] as Array).size() > 2:
				m1 = 2.0 * (float(k[i + 1][1]) - float(k[i][1]))
			var u2 := u * u
			var u3 := u2 * u
			return (2.0 * u3 - 3.0 * u2 + 1.0) * float(k[i][1]) + (u3 - 2.0 * u2 + u) * m0 \
				+ (3.0 * u2 - 2.0 * u3) * float(k[i + 1][1]) + (u3 - u2) * m1
	return k[-1][1]


static func _slope(k: Array, i: int) -> float:
	if i <= 0 or i >= k.size() - 1:
		return 0.0
	var d0 := (float(k[i][1]) - float(k[i - 1][1])) / maxf(float(k[i][0]) - float(k[i - 1][0]), 0.001)
	var d1 := (float(k[i + 1][1]) - float(k[i][1])) / maxf(float(k[i + 1][0]) - float(k[i][0]), 0.001)
	return 0.0 if d0 * d1 <= 0.0 else 2.0 * d0 * d1 / (d0 + d1)


# ---------------------------------------------------------------- what they do (times: s; places: class header)

## Getting in: out of the doorway (its back wall at `a_in`; 0 = no doorway, they wait on a pad) in two big
## curves, carried along by their own body; the first step of the stairs tips them backwards, both arms round
## the rail the rest of the way; at the top the first grab for the handle closes on air; the opening door
## swings them round, past where they were going, until the roof and the door stop them.
const AT_DOOR := 3.4        # (as written: at_door())
const ALONG := 1.1          # s: from the stairs' top along the landing to the car door first
var grip_th := 2.0          # the heading they have the handle from
var door := Vector2.ZERO    # where that is from the stairs' top (a, b): the handle within the arm's reach (Cutscenes)
static func at_door() -> float:
	return ALONG + stretch(AT_DOOR, DOOR_PACE)


static func board_walk(a_in: float) -> float:
	return stretch(4.4, WALK_PACE) - (0.0 if a_in < 0.0 else stretch(0.9, WALK_PACE))


## `out_th`: the heading they sit down from.
func board(start: float, ride: float, top: float, a_in: float, out_th: float) -> void:
	var w := start - (0.0 if a_in < 0.0 else stretch(0.9, WALK_PACE))
	_tempo(w, WALK_PACE)
	if a_in < 0.0:
		key(w, {"a": a_in, "b": 0.0, "th": 0.0, "f": 0.05, "s": 0.0, "sag": 0.02, "wide": 0.1, "hy": 0.15})
		key(w + 0.8, {"a": a_in + 0.95, "b": -0.06, "th": 5.0, "s": 0.08})
		key(w + 1.4, {"a": a_in + 1.55, "b": 0.2, "th": 40.0, "f": 0.14, "s": 0.14, "wide": 0.2})
		walk(w, [0.45, 0.9, 1.3, 1.65, 1.95, 2.2, 2.5, 2.95, 3.25, 3.5, 3.75, 4.0, 4.22, 4.42], "N")
	else:
		key(w + 0.9, {"a": -0.7, "b": 0.0, "th": 0.0, "f": 0.0, "s": 0.0, "sag": 0.02, "wide": 0.1, "hy": 0.15})
		walk(w, [1.3, 1.6, 1.9, 2.15, 2.5, 2.95, 3.25, 3.5, 3.75, 4.0, 4.22, 4.42], "N")
	key(w + 1.9, {"a": -0.9, "b": 0.7, "th": 65.0, "f": 0.32, "s": 0.3, "wide": 0.7, "sag": 0.03})
	key(w + 2.3, {"a": -0.75, "b": 0.98, "th": 60.0, "f": 0.42, "s": 0.3, "wide": 0.95, "sag": 0.12})
	key(w + 2.7, {"a": -0.72, "b": 1.02, "th": 40.0, "f": -0.16, "s": -0.24, "wide": 0.6, "sag": 0.03, "hy": 0.0})
	key(w + 3.1, {"a": -0.6, "b": 0.7, "th": -30.0, "f": 0.24, "s": -0.26})
	key(w + 3.6, {"a": -0.5, "b": -0.25, "th": -75.0, "f": 0.4, "s": -0.16, "wide": 0.7})
	key(w + 3.95, {"a": -0.42, "b": -0.5, "th": -55.0, "f": 0.2, "s": 0.3, "wide": 0.95, "sag": 0.11})
	key(w + 4.2, {"a": -0.17, "b": -0.2, "th": 10.0, "f": 0.3, "s": 0.12, "sag": 0.03, "hy": 0.2})
	key(w + 4.45, {"a": 0.0, "b": 0.0, "th": 0.0, "f": 0.16, "s": 0.0, "wide": 0.3, "flail": 0.0})
	# The step moves.
	var r := ride
	_tempo(0.0, [])
	key(r - 0.6, {"on": 0.0})
	key(r, {"on": 1.0})
	key(top, {"on": 1.0})
	key(top + 0.45, {"on": 0.0})
	key(top - 0.35, {"a": 0.0, "b": 0.12, "th": 32.0, "f": 0.42, "s": 0.2, "sag": 0.12, "hy": 0.3})
	grab("F", top - 0.25, "rail_up2", 0.0, 0.35)
	_tempo(r, RIDE_PACE)
	key(r + 0.2, {"a": 0.0, "f": 0.02, "flail": 0.15, "sag": 0.02, "th": 0.0, "hy": 0.0})
	key(r + 0.7, {"a": -0.27, "b": 0.0, "f": -0.55, "flail": 1.0, "sag": 0.1, "wide": 0.6})
	step(r + 0.85, "F", 0.3, {"a": -0.289, "b": -0.02, "dy": -0.209, "th": -8.0})
	key(r + 1.15, {"a": -0.17, "f": 0.05, "flail": 0.7, "b": 0.02, "th": 5.0, "s": 0.0, "sag": 0.12})
	key(r + 1.5, {"a": -0.03, "b": 0.11, "th": 32.0, "f": 0.42, "s": 0.2, "flail": 0.0, "wide": 0.0, "hy": 0.3})
	step(r + 1.6, "F", 0.36, {"a": 0.0, "b": -0.02, "dy": 0.0, "th": 22.0})
	key(r + 2.1, {"a": -0.02, "b": 0.14, "th": 36.0, "f": 0.5, "s": 0.24, "sag": 0.16, "hy": 0.4})
	grab("N", r + 0.95, "rail_up", 1.0, 0.3)
	grab("F", r + 1.25, "rail_up2", 1.0, 0.35)
	# The handle: past it, then on it.
	key(top, {"oa": 0.0, "ob": 0.0})
	key(top + ALONG, {"oa": door.x, "ob": door.y, "f": 0.12, "s": 0.0, "sag": 0.03, "a": 0.0, "b": 0.02})   # (no heading: one here fell among the handle's, 32 deg off for a frame. owner 2026-12-24)
	key(top + ALONG * 0.5, {"th": 48.0, "f": 0.22, "s": -0.12})
	grab("N", top + 0.05, "rail_up", 0.0, 0.35)
	walk(top, [0.3, 0.58, 0.86], "N")
	var o := top + ALONG
	_tempo(o, DOOR_PACE)
	key(o + 0.1, {"a": 0.0, "b": 0.03, "th": 8.0, "f": 0.12, "s": 0.0, "sag": 0.03, "hy": 0.1, "hx": 0.0})
	step(o + 0.15, "N", 0.25, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": 4.0})
	step(o + 0.42, "F", 0.25, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": 0.0})
	grab("N", o + 0.05, "miss", 1.0, 0.35)
	grab("N", o + 0.44, "miss_low", 1.0, 0.22)
	key(o + 0.4, {"a": 0.02, "f": 0.08, "hx": 0.35, "b": 0.07})
	key(o + 0.7, {"a": 0.0, "b": 0.05, "f": 0.12, "sag": 0.05, "hy": 0.35, "hx": 0.45})
	grab("N", o + 0.85, "handle", 1.0, 0.35)
	key(o + 1.0, {"a": 0.0, "b": 0.0, "th": grip_th, "f": 0.08, "sag": 0.03, "hx": 0.3})
	# The door comes, they go with it and round, past the mark; caught by the roof and the door.
	key(o + 1.25, {"a": 0.0, "b": 0.0, "th": grip_th, "f": 0.05})
	key(o + 1.55, {"a": -0.24})   # (back as it comes: it sweeps past the shins)
	key(o + 1.22, {"door": 0.0})
	var pulled: Array = _tracks.door[-1]
	key(o + 1.5, {"wide": 0.0})
	key(o + 1.8, {"door": 0.25})
	key(o + 1.72, {"a": -0.38, "b": 0.0, "th": 12.0, "f": -0.12, "s": 0.0, "hx": 0.0, "hy": 0.0, "wide": 0.3})
	key(o + 1.95, {"a": -0.36, "th": 50.0, "f": -0.2, "sag": 0.05, "wide": 0.8, "flail": 0.0, "door": 1.0})
	grab("N", o + 1.85, "handle", 0.0, 0.25)
	meet("N", "handle", pulled)
	key(o + 2.15, {"a": -0.2, "th": 105.0, "f": -0.12, "s": 0.26, "flail": 0.5, "hx": -0.5})
	grab("F", o + 2.2, "roof", 1.0, 0.3)
	hit(o + 2.5, {"th": 146.0, "s": 0.42})
	key(o + 2.5, {"a": 0.02, "b": 0.0, "f": 0.05, "sag": 0.15, "flail": 0.2, "hy": 0.1, "hx": 0.0})
	key(o + 2.64, {"b": 0.02, "th": 151.0, "f": 0.17, "s": 0.4, "sag": 0.24, "hy": 0.4, "hx": 0.3})
	grab("N", o + 2.14, "chest", 1.0, 0.26)   # (in to the chest first, or it goes through the window)
	grab("F", o + 2.8, "roof", 0.0, 0.35)   # (let go before they sit down: the body sprang back)
	grab("N", o + 3.0, "chest", 0.0, 0.26)
	key(o + 2.8, {"a": 0.1, "b": 0.0, "th": maxf(148.0, out_th + 3.0), "f": 0.2, "s": 0.3, "sag": 0.22, "flail": 0.0, "wide": 0.0, "hy": 0.4, "hx": 0.1})
	key(o + 3.15, {"a": 0.03, "th": out_th + 1.0, "f": 0.14, "s": 0.04, "sag": 0.06, "hy": 0.2})
	key(o + 3.0, {"door": 1.0})
	key(o + AT_DOOR, {"door": SitMoves.WIDE})   # (all the way, out of the way of the shoulders)
	key(o + AT_DOOR, {"a": 0.0, "b": 0.0, "th": out_th, "f": 0.0, "s": 0.0, "sag": 0.0, "hy": 0.0})
	walk(o, [1.2, 1.42, 1.65, 1.95, 2.17, 2.4, 2.62], "F")
	step(o + 3.05, "N", 0.28, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": out_th})
	step(o + 3.32, "F", 0.25, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": out_th})


## Getting out, from standing on the top step (`facing`, degrees): hanging on the door with both hands, falling
## shut with it, waving the taxi goodbye riding down backwards until the stairs end under them; then off the wrong
## way, and once more with a better aim, a shoulder against the doorway's frame (its back wall at `a_in`).
const HANG := 3.7
static func hang() -> float:
	return stretch(HANG, HANG_PACE)


static func alight_walk(a_in: float) -> float:
	return stretch(7.6 if a_in < 0.0 else 4.2, FLOOR_PACE)


func alight(start: float, ride: float, off: float, facing: float, a_in: float) -> void:
	var c := start
	_tempo(c, HANG_PACE)
	key(c, {"a": 0.0, "b": 0.0, "th": facing, "f": 0.0, "s": 0.0, "sag": 0.0, "hy": 0.0, "hx": 0.0, "wide": 0.0, "door": SitMoves.WIDE, "wave": 0.0, "flail": 0.0})
	key(c + 0.4, {"door": 1.0})
	key(c, {"oa": door.x, "ob": door.y})
	grab("N", c + 0.02, "door_top", 1.0, 0.4)
	grab("F", c, "over2", 1.0, 0.3)   # (over the top of the door, not through its window)
	grab("F", c + 0.28, "door_top2", 1.0, 0.25)
	step(c + 0.28, "N", 0.26, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": 120.0})
	step(c + 0.5, "F", 0.26, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": 85.0})
	step(c + 0.74, "N", 0.26, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": 78.0})
	key(c + 0.6, {"th": 78.0})
	key(c + 0.35, {"b": 0.06, "f": 0.28, "sag": 0.12, "hy": 0.3})
	key(c + 0.65, {"b": 0.08, "f": 0.38, "sag": 0.26, "hy": 0.45, "s": 0.16})
	key(c + 1.0, {"a": 0.0, "b": 0.08, "th": 78.0, "f": 0.26, "sag": 0.06, "door": 1.0, "s": 0.0})
	grab("F", c + 0.85, "over2", 1.0, 0.25)
	grab("N", c + 0.85, "edge", 1.0, 0.4)
	key(c + 1.18, {"door": 0.9})
	grab("N", c + 1.66, "edge", 0.0, 0.35)
	meet("N", "edge", _tracks.door[-1])
	key(c + 1.68, {"door": 0.0})
	step(c + 1.12, "F", 0.28, {"a": -0.4, "b": 0.04, "dy": 0.0, "th": 45.0})
	key(c + 1.18, {"a": -0.4})   # (back from it as it comes)
	key(c + 1.5, {"a": -0.36, "b": 0.08, "th": 45.0, "f": 0.34, "wide": 0.0})
	grab("F", c + 1.2, "over2", 0.0, 0.35)
	step(c + 1.0, "N", 0.24, {"a": -0.4, "b": 0.04, "dy": 0.0, "th": 25.0})
	step(c + 1.66, "N", 0.24, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": 5.0})
	key(c + 1.84, {"a": 0.07, "b": 0.02, "th": 12.0, "f": 0.3, "sag": 0.12, "hy": 0.4})
	step(c + 1.86, "F", 0.24, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": 0.0})
	key(c + 2.08, {"a": 0.05, "b": 0.0, "th": 0.0, "f": 0.28, "hy": 0.2})
	# Along the landing to the stairs, backwards.
	key(c + 2.3, {"oa": door.x, "ob": door.y, "s": 0.12, "f": 0.1})
	key(c + 2.8, {"s": -0.14, "f": -0.12, "wide": 0.5})
	key(c + 3.45, {"oa": 0.0, "ob": 0.0, "a": 0.0, "b": 0.0, "th": 0.0, "f": 0.05, "s": 0.0, "wide": 0.0, "hy": 0.0})
	walk(c, [2.55, 2.82, 3.08, 3.34, 3.58], "F")
	grab("N", c + 3.1, "rail_down", 1.0, 0.45)
	# Down backwards, waving.
	var r := ride
	_tempo(0.0, [])
	key(r - 0.7, {"on": 0.0})
	key(r, {"on": 1.0})
	key(off + 0.3, {"on": 1.0})
	key(off + 1.3, {"on": 0.0})
	key(r, {"a": 0.0, "b": 0.0, "th": 0.0, "f": 0.05, "sag": 0.02, "hy": -0.1, "wave": 0.0})
	key(r + 0.5, {"wave": 1.0, "s": 0.1, "f": -0.02, "b": 0.03})
	key(r + 1.2, {"s": -0.14, "b": -0.03, "f": 0.04})
	key(r + 2.0, {"s": 0.12, "b": 0.04, "f": -0.05, "hx": 0.0})
	key(off - 0.45, {"wave": 1.0, "s": -0.04, "b": 0.0})
	grab("N", off - 0.4, "rail_down", 0.0, 0.3)
	# The floor: the feet stop, the rest doesn't.
	var e := off
	_tempo(e, FLOOR_PACE)
	key(e, {"a": 0.0, "b": 0.0, "th": 0.0, "f": -0.08, "s": 0.0, "wave": 0.6, "flail": 0.1, "sag": 0.02, "hy": 0.0, "wide": 0.3})
	key(e + 0.25, {"a": -0.22, "f": -0.42, "flail": 1.0, "sag": 0.1, "wave": 0.0})
	key(e + 0.6, {"a": -0.58, "b": -0.04, "f": -0.2, "flail": 0.8, "s": -0.1})
	key(e + 0.95, {"a": -0.8, "f": 0.42, "flail": 0.1, "sag": 0.13, "wide": 0.9, "s": 0.1, "hy": 0.2})
	key(e + 1.35, {"a": -0.82, "b": -0.04, "th": 0.0, "f": 0.06, "flail": 0.0, "sag": 0.03, "wide": 0.25, "s": 0.0})
	walk(e, [0.22, 0.42, 0.63, 0.86, 1.1, 1.6, 1.95, 2.25, 2.55, 2.8], "F")
	key(e + 1.8, {"b": 0.15, "th": 50.0, "s": 0.1})
	key(e + 2.3, {"a": -0.78, "b": 0.82, "th": 95.0, "f": 0.16, "s": -0.12, "hx": 0.0})
	key(e + 2.65, {"a": -0.74, "b": 1.12, "th": 93.0, "f": 0.05, "s": 0.04, "hx": 0.0, "hy": 0.0})
	if a_in >= 0.0:   # (a pad: no doorway to miss)
		key(e + 3.0, {"a": -0.8, "b": 1.1, "th": 120.0, "hx": 0.5})
		key(e + 3.5, {"a": -1.0, "b": 0.85, "th": 190.0, "f": 0.2, "hx": 0.0, "s": 0.12})
		key(e + 4.2, {"a": -1.5, "b": 0.3, "th": 190.0, "f": 0.05, "s": 0.0, "wide": 0.1})
		walk(e, [3.1, 3.4, 3.65, 3.9, 4.15], "F")
		return
	key(e + 2.95, {"a": -0.74, "b": 1.13, "th": 95.0, "hx": -0.6, "f": -0.06, "s": -0.1})
	key(e + 3.35, {"a": -0.76, "b": 1.08, "th": 160.0, "hx": 0.5, "f": 0.12, "wide": 0.5, "s": 0.2})
	key(e + 3.65, {"a": -0.9, "b": 1.0, "th": 222.0, "hx": 0.0, "f": 0.12, "s": 0.06, "sag": 0.03, "hy": 0.0, "wide": 0.4})
	var front := a_in + 1.32   # (the frame's outer face; its post is at b 0.69..0.86)
	# Head first into the post, faster and faster. It throws them straight back: the head first, then the rest, a
	# step backwards. Ow: a hand to the head, bent over it. A look at the post, a look at the doorway beside it; then
	# carefully, the hand still up, a step to the side and in.
	hit(e + KNOCK, {"a": front + 0.33, "b": 0.72, "th": 184.0, "f": 0.34, "s": -0.06})
	key(e + 4.15, {"sag": 0.03, "hx": 0.0, "hy": 0.1, "wide": 0.2})
	key(e + 4.27, {"hy": -0.5, "sag": 0.02})
	key(e + 4.34, {"a": front + 0.44, "f": 0.02})
	key(e + 4.6, {"a": front + 0.64, "b": 0.68, "f": -0.26, "s": 0.06, "wide": 0.2, "hy": -0.35, "sag": 0.07})
	grab("F", e + 4.38, "chest2", 1.0, 0.36)   # (up in front of them, not out to the side)
	grab("F", e + 4.62, "brow", 1.0, 0.5)
	key(e + 5.05, {"a": front + 0.66, "b": 0.66, "th": 186.0, "f": 0.24, "s": 0.0, "sag": 0.1, "hy": 0.35, "wide": 0.1})
	key(e + 5.5, {"a": front + 0.64, "f": 0.2, "sag": 0.07, "hy": 0.3, "hx": 0.0, "s": 0.05})
	key(e + 5.75, {"hy": -0.12, "hx": -0.12, "f": 0.06, "sag": 0.03, "s": 0.0})
	key(e + 6.0, {"b": 0.64, "hy": -0.12, "hx": -0.12, "th": 186.0, "a": front + 0.64})
	key(e + 6.25, {"hx": 0.55, "hy": 0.05, "f": 0.05})
	key(e + 6.7, {"a": front + 0.5, "b": 0.12, "th": 196.0, "hx": 0.1, "f": 0.1, "s": 0.06, "wide": 0.1})
	grab("F", e + 6.55, "brow", 0.0, 0.5)
	key(e + 7.05, {"a": front + 0.1, "b": 0.0, "th": 180.0, "f": 0.14, "s": -0.04, "hx": 0.0})
	key(e + 7.6, {"a": a_in, "b": 0.0, "th": 180.0, "f": 0.12, "s": 0.0})
	walk(e, [3.1, 3.35, 3.62, 3.9, 4.12, 4.4, 4.66, 4.95, 6.22, 6.45, 6.7, 6.92, 7.14, 7.36, 7.56], "F")


## The same loose back and arms on top of another pose (Models.pose's `extra`), `k` 0..1 of them.
func loose(t: float, k: float) -> Dictionary:
	var turns := {}
	var f := value("f", t) + 0.035 * sin(t * 1.7 + 1.0)
	var s := value("s", t) + 0.04 * sin(t * 2.2) + 0.015 * sin(t * 3.9)
	_back(turns, t, f, s)
	_arms(turns, t, f, s)
	for n: String in turns:
		turns[n] = Basis(Quaternion.IDENTITY.slerp((turns[n] as Basis).get_rotation_quaternion(), k))
	return turns


# ---------------------------------------------------------------- each frame

func frame(t: float) -> void:
	_body(t)
	var dt := t - _last if _last >= 0.0 else 0.0
	_last = t
	for w: String in _hands:
		_move_arm(w, _grip(w, t), float(own_arm[w]), dt)


## What a foot that landed with `st` stands on at `t`: the treads, or still the landing.
func _floor_of(st: Dictionary, o: Vector3, t: float) -> Vector3:
	return origin.call(aboard) if t > aboard and float(st.t) < aboard - 0.01 else o


## After ready(): the moment they step onto the stairs, their first foot down within `near_top` m of where the way ends; after it the
## other foot only comes up beside it, once (owner 2026-12-26: the couple's many little steps before they rode down).
func step_on(near_top: float) -> float:
	var last := _way_at(float(_afoot[-1][1]) + 1.0)
	var top: Vector2 = last[0]
	for i in _steps.size():
		var s: Dictionary = _steps[i]
		if not s.has("arc") or Vector2(float(s.at.a), float(s.at.b)).distance_to(top) > near_top:
			continue
		var joined := false
		var keep := _steps.slice(0, i + 1)
		for later: Dictionary in _steps.slice(i + 1):
			if not joined and later.side != s.side:
				joined = true
				keep.append(later)
		if not joined:
			keep.append({"t": float(s.t) + 0.5, "side": "F" if s.side == "N" else "N", "dur": 0.44, "at": {"a": top.x, "b": top.y, "dy": 0.0, "th": rad_to_deg(float(last[1])), "way": 0.0}})
		_steps = keep
		return float(s.t)
	push_warning("step_on: no foot came down near the stairs' top")
	return float(_steps[-1].t)


## Everything `by` s later (after ready()).
func shift(by: float) -> void:
	for n: String in _tracks:
		for k: Array in _tracks[n]:
			k[0] = float(k[0]) + by
	for w: String in _hands:
		for k: Array in _hands[w]:
			k[0] = float(k[0]) + by
	for s: Dictionary in _steps:
		s.t = float(s.t) + by
	for a: Array in _afoot:
		a[0] = float(a[0]) + by
		a[1] = float(a[1]) + by


## The feet, the legs, the back.
func _body(t: float) -> void:
	_plant(true)
	if _tracks.has("size"):   # (SitMoves: shrinking to the cab's size on the way in)
		_size = value("size", t)
	var o: Vector3 = origin.call(t)
	var wob := (1.0 - 0.6 * value("flail", t)) * unsteady
	var f := value("f", t) + 0.035 * sin(t * 1.7 + 1.0) * wob
	var s := value("s", t) + (0.04 * sin(t * 2.2) + 0.015 * sin(t * 3.9)) * wob
	var way := value("on", t) * stairs
	var yaw := _yaw({"th": value("th", t), "way": way})
	var turn := Basis(Vector3.UP, yaw)

	# The feet: where each is now, and how much of the weight it has.
	var feet := {}
	var heading: float = _way_at(t)[1]
	var swivels := _swivels(t)
	var mid := Vector3.ZERO
	var weight := 0.0
	for w: String in ["N", "F"]:
		var was: Dictionary = {}
		var now: Dictionary = {}
		var u := 1.0
		for st: Dictionary in _steps:
			if st.side != w:
				continue
			if float(st.t) - float(st.dur) > t:
				break
			was = now if not now.is_empty() else st
			now = st
			u = clampf((t - (float(st.t) - float(st.dur))) / float(st.dur), 0.0, 1.0)
		var up := sin(PI * u)
		var go := smoothstep(0.05, 0.95, u)
		var foot0 := _swivelled(_floor_of(was, o, t), was.at, w, heading, swivels)
		var foot1 := _swivelled(_floor_of(now, o, t), now.at, w, heading, swivels)
		var p0: Vector3 = foot0[0]
		var p1: Vector3 = foot1[0]
		var spot := p0.lerp(p1, go)
		var far := clampf(p0.distance_to(p1) / 0.4, 0.4, 1.0)   # (a shuffle hardly leaves the floor)
		if now.has("arc"):
			var arc: Vector2 = now.arc
			spot += (to_taxi * arc.x + to_front * arc.y) * up
		var high := maxf(p0.y, p1.y) - lerpf(p0.y, p1.y, go)
		spot.y += (LIFT * far + high) * up if u < 1.0 else 0.0
		var pitch := 0.5 * far * sin(TAU * minf(u, 0.5)) if u < 1.0 else 0.0
		feet[side_of(w)] = [spot, lerp_angle(foot0[1], foot1[1], go), pitch]
		var bears := 1.0 - 0.85 * up
		mid += spot * bears
		weight += bears
	mid /= weight
	var walked := _walk_over(feet, o, t)
	# Legs that go with the hips ("held" 0..1), not planted: hanging off a seat, straight out along a bed, turning on a stool.
	# "ahead" m in front of the hips, "lift" m over the floor, "tip" rad the toes point down, "split" m the N foot is ahead of the other.
	var held := value("held", t) if _tracks.has("held") else 0.0
	if held > 0.0:
		var under := _spot(o, {"a": value("a", t) + value("oa", t), "b": value("b", t) + value("ob", t), "dy": value("lift", t), "way": way}) \
			- turn.z * value("ahead", t)
		var split := turn.z * value("split", t) * 0.5
		for h: String in feet:
			var foot: Array = feet[h]
			feet[h] = [(foot[0] as Vector3).lerp(under - split if h == side_of("N") else under + split, held), lerp_angle(foot[1], yaw, held), lerpf(foot[2], value("tip", t), held)]

	# The hips: on their way, drawn a little over the foot that carries them.
	var body := _spot(o, {"a": value("a", t) + value("oa", t), "b": value("b", t) + value("ob", t), "dy": 0.0, "way": way})
	var shift := (mid - body) * Vector3(1, 0, 1)
	shift -= turn.z * shift.dot(turn.z) * walked   # (only from side to side: forth and back made the walk jerk)
	body += shift * 0.22 * (1.0 - held)
	var to_person := Models._local_xform(sk, person)
	var seat := value("seat", t) if _tracks.has("seat") else 0.0
	var free := body
	for i in 4:   # (again if an arm holding on is too short: it pulls them along)
		var at := Vector3(body.x, o.y, body.z)
		at.y = _height(at, turn, to_person, feet, lerpf(0.012, 0.03, walked)) - value("sag", t) - (ElderBody.KNEES * _size if person.has_meta("elder") else 0.0)
		if seat > 0.0:   # (SitMoves: sitting down, the origin at "sy" above `origin`, whatever the legs reach)
			at.y = lerpf(at.y, o.y + value("sy", t), seat)
		person.global_transform = Transform3D(turn.scaled(Vector3.ONE * _size), at)
		var turns := _legs(at, turn, to_person, feet, held)
		_back(turns, t, f, s)
		_arms(turns, t, f, s)
		Models.pose(person, 0.0, 0.0, 0.0, "Idle_Neutral", 0.0, Vector2.ZERO, 0.0, turns)
		var pull := _pull(t)
		if pull.length() < 0.002:
			break
		body = free + (body + pull - free).limit_length(_most)
	for h: String in feet:   # (the foot bones follow the shins: level, turned their own way, the heel up first)
		var b := sk.find_bone("Foot." + h)
		var want := Basis(Vector3.UP, float(feet[h][1]) - yaw) * Basis(Vector3.RIGHT, float(feet[h][2])) * (_rest[b] as Transform3D).basis.orthonormalized()
		var parent: Basis = (person.get_meta("bones") as Array)[sk.get_bone_parent(b)].basis
		parent = (to_person.basis.orthonormalized().inverse() * parent).orthonormalized()
		sk.set_bone_pose_rotation(b, (parent.inverse() * want).get_rotation_quaternion())
	if walked > 0.0:
		_carry_on(t, walked)


## A walk of another kind laid over `feet` ({"L"/"R": [spot, yaw, toes down]}) at `t`: how much of it, 0..1 (PadMoves) ...
func _walk_over(_feet: Dictionary, _o: Vector3, _t: float) -> float:
	return 0.0


## ... and what the back and the arms do in it, over the pose just set.
func _carry_on(_t: float, _k: float) -> void:
	pass


## Over to the ordinary poses (the sill, the seat), once this frame's is set: the arms let go by `k` 0..1.
func release(k: float) -> void:
	_plant(false)
	for w: String in _hands:
		var g := _grip(w, _last)
		g.weight *= 1.0 - k
		g.locked *= 1.0 - k
		g.aim *= 1.0 - k
		_move_arm(w, g, 1.0 - k, person.get_process_delta_time())


## One hand's wrist on a spot, over whatever pose was just set (getting out of the car); `k` 0..1 of the way on to
## the grip `name`.
func hold(w: String, spot: Vector3, weight: float, name := "", k := 0.0, own := 0.0) -> void:
	var g := {"spot": spot, "weight": weight, "holds": 0.0, "locked": smoothstep(0.0, 0.5, weight), "hand": Quaternion(), "aim": 0.0,
		"curl": (CURLS.loose as Vector3).lerp(CURLS.fist, weight)}
	if name != "":
		var to := _taken(w, name)
		g.spot = spot.lerp(to[0], k)
		g.hand = to[1]
		g.aim = smoothstep(0.3, 1.0, k) * weight
		g.curl = (g.curl as Vector3).lerp(to[2], k)
	_move_arm(w, g, 1.0 if weight > 0.0 else own, person.get_process_delta_time())


## Soles.keep measures from the person's own origin, which goes down here as the knees give.
func _plant(on: bool) -> void:
	if on == _planted:
		return
	_planted = on
	if person.has_meta("elder"):   # (the legs are worked out here, the bent knees too)
		person.set_meta("own_legs", on)
		person.set_meta("sway", Vector3.UP * ElderBody.KNEES if on else Vector3.ZERO)
		person.set_meta("walk_lean", 0.0)
	var soles := person.get_node_or_null("Soles")
	if soles:
		soles.set_process(not on)
	if on:
		(person.get_child(0) as Node3D).position.y = 0.0


func _yaw(at: Dictionary) -> float:
	var d := to_taxi * cos(deg_to_rad(at.th)) + to_front * sin(deg_to_rad(at.th))
	return atan2(-d.x, -d.z) + float(at.way)


## World: the floor under someone standing there.
func _spot(o: Vector3, at: Dictionary) -> Vector3:
	return o + (to_taxi * float(at.a) + to_front * float(at.b)).rotated(Vector3.UP, float(at.way)) + Vector3.UP * float(at.dy)


## World: the ankle of foot `h` in `feet`.
func _ankle_at(h: String, foot: Array) -> Vector3:
	return (foot[0] as Vector3) + Basis(Vector3.UP, float(foot[1])) * ((_ankle[h] as Vector3) * _size) + Vector3.UP * 0.008


func _leg(h: String) -> Array:
	return [(_rest[sk.find_bone("UpperLeg." + h)] as Transform3D).origin, (_rest[sk.find_bone("LowerLeg." + h)] as Transform3D).origin,
		(_rest[sk.find_bone("Foot." + h)] as Transform3D).origin]


## How high the person's origin can be with the feet there (as HomeBody._height: a soft lowest).
func _height(at: Vector3, turn: Basis, to_person: Transform3D, feet: Dictionary, soft := 0.012) -> float:
	var tops: Array[float] = []
	var low := INF
	for h: String in feet:
		var leg := _leg(h)
		var hip := to_person * (leg[0] as Vector3) * _size
		var reach := ((to_person * (leg[0] as Vector3)).distance_to(to_person * (leg[1] as Vector3))
			+ (to_person * (leg[1] as Vector3)).distance_to(to_person * (leg[2] as Vector3))) * 0.992 * _size
		var ankle := _ankle_at(h, feet[h])
		var top := at + turn * hip
		var side := Vector2(ankle.x - top.x, ankle.z - top.z).length()
		tops.append(ankle.y + sqrt(maxf(reach * reach - side * side, 0.04)) - hip.y)
		low = minf(low, tops[-1])
	var sum := 0.0
	for y in tops:
		sum += exp((low - y) / soft)
	return low - soft * log(sum)


func _legs(at: Vector3, turn: Basis, to_person: Transform3D, feet: Dictionary, held := 0.0) -> Dictionary:
	var turns := {}
	var back := to_person.affine_inverse()
	for h: String in feet:
		var leg := _leg(h)
		var thigh: Vector3 = leg[1] - leg[0]
		var shin: Vector3 = leg[2] - leg[1]
		var to := back * (turn.inverse() * (_ankle_at(h, feet[h]) - at) / _size) - (leg[0] as Vector3)
		var l1 := thigh.length()
		var l2 := shin.length()
		var d := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.0001)
		var along := to.normalized()
		var fwd := Vector3(0.15 if h == "L" else -0.15, 0, 1)   # the knees go forwards, a touch out, half with a foot left behind in a turn
		var behind := angle_difference(atan2(turn.z.x, turn.z.z), float(feet[h][1]))
		fwd = fwd.rotated(Vector3.UP, clampf(0.5 * behind, -0.6, 0.6))
		fwd.y += held * smoothstep(0.5, 0.9, along.z)   # (a leg lying straight ahead bends upwards: "forwards" is along it, only the "out" was left)
		fwd = (fwd - along * along.dot(fwd)).normalized()
		var c := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
		var bent := along * (c * l1) + fwd * (sqrt(1.0 - c * c) * l1)
		var q1 := Quaternion(thigh.normalized(), bent.normalized())
		var q2 := Quaternion(shin.normalized(), (along * d - bent).normalized())
		turns["UpperLeg." + h] = Basis(q1)
		turns["LowerLeg." + h] = Basis(q2 * q1.inverse())
	return turns


## The back leans (the hips first, then the spine), the head hangs after it. Rig space: faces +Z, left = +X.
func _back(turns: Dictionary, t: float, f: float, s: float) -> void:
	var x := Vector3.RIGHT
	var z := Vector3.BACK
	var sg := 1.0 if near == "L" else -1.0
	var lean := func(k: float) -> Basis: return Basis(z, -sg * s * k) * Basis(x, f * k)
	turns["Hips"] = lean.call(0.5)
	turns["Abdomen"] = lean.call(0.3)
	turns["Chest"] = lean.call(0.2)
	turns["Head"] = Basis(Vector3.UP, sg * (value("hx", t) + 0.12 * sin(t * 1.3) * unsteady)) \
		* Basis(z, sg * (0.35 * s + 0.08 * sin(t * 1.9 + 0.7) * unsteady)) * Basis(x, value("hy", t) - 0.45 * f + 0.06 * sin(t * 1.1) * unsteady)


## Loose arms: hanging and swinging, out for balance ("wide"), windmilling ("flail"), the F hand waving ("wave").
func _arms(turns: Dictionary, t: float, f: float, s: float) -> void:
	var wide := value("wide", t)
	var flail := value("flail", t)
	var wave := value("wave", t)
	var sg := 1.0 if near == "L" else -1.0
	var lag := Basis(Vector3.BACK, sg * s * 0.6) * Basis(Vector3.RIGHT, -f * 0.75)   # they hang, whatever the back does
	for w: String in ["N", "F"]:
		var h := side_of(w)
		var m := 1.0 if h == "L" else -1.0
		var ph := 0.0 if w == "N" else 2.4
		var arm := Vector4(0.12, 0.06 + 0.16 * unsteady * sin(t * 4.3 + ph * 1.3), 0.3 + 0.1 * unsteady * sin(t * 3.1 + ph), 0.0)   # out, forward, elbow, twist
		arm = arm.lerp(Vector4(1.0 + 0.18 * sin(t * 3.8 + ph), 0.25 + 0.2 * sin(t * 3.1 + ph), 0.55, 0.5), wide)
		arm = arm.lerp(Vector4(1.3 + 0.5 * sin(t * 6.0 + ph), 0.25 + 0.75 * cos(t * 6.0 + ph), 0.5, 0.3), flail)
		if w == "F":
			arm = arm.lerp(Vector4(2.45 + 0.3 * sin(t * 6.0), 0.25, 0.35 + 0.2 * sin(t * 6.0 + 0.8), 1.5), wave)
		var u := Basis(Vector3.BACK, m * arm.x) * Basis(Vector3.RIGHT, -arm.y) * Basis(Vector3.UP, m * arm.w)
		turns["UpperArm." + h] = u * lag
		turns["LowerArm." + h] = u * Basis(Vector3.RIGHT, -arm.z) * u.inverse()


# ---------------------------------------------------------------- the arms
# Every arm is worked out the same way, hanging or holding: where the wrist is (on its way from one place to the
# next), then the one elbow a human arm has for it. (Mixing a swinging pose with an arm IK, as before, left the elbow to
# flip and the wrist to fold back: limbs like a rag doll's, owner.)

const HOLDS := ["roof", "door_top"]   # grips that carry their weight (not the handle: nobody leans to it, owner 2026-12-22)
const TO_RAIL := 0.045       # m nearer to the handrail, at most
const DRAG := 0.16           # m a hand holding on may draw the body off its feet's way, at most (owner 2026-12-23: they leaned far out and glided back)
const ARM_OUT := 0.965       # how straight an arm gets, at most
const ARM_IN := 0.36         # ... and how folded
const BEND := 0.85           # rad, how far a hand bends off its forearm, at most
const FOLLOW := 13.0         # 1/s, how closely a free hand follows its way (a spring that never swings past)
const CURLS := {             # the three finger joints, rad
	"loose": Vector3(0.12, 0.3, 0.2),
	"fist": Vector3(0.75, 0.9, 0.5),
	"hook": Vector3(1.25, 0.75, 0.35),   # over an edge
	"claw": Vector3(0.1, 0.45, 0.4),     # fingertips pressed on
	"flat": Vector3(0.1, 0.15, 0.1),
}
var _most := 0.0             # m it may drag the body, now
var _now := {}               # "N"/"F" -> {p, v: the wrist from the shoulder, goal, own: 0..1 of the arm is worked out here}


## World, level: how far the arms that hold on drag the body along.
func _pull(t: float) -> Vector3:
	var sum := Vector3.ZERO
	_most = 0.0
	for w: String in _hands:
		var g := _grip(w, t)
		if float(g.holds) + float(g.rail) < 0.01:
			continue
		var arm := _arm(w)
		var to := (g.spot as Vector3) - (arm[0] as Vector3)
		var most := (float(arm[1]) + float(arm[2])) * ARM_OUT
		if float(g.rail) > 0.01:   # (riding down, the rail is a little too far below: they stand that much nearer to it)
			var beside := person.global_basis.x.normalized()
			sum += beside * signf(beside.dot(to)) * minf(maxf(to.length() - most, 0.0) * 2.0, TO_RAIL) * float(g.rail)
			_most = maxf(_most, TO_RAIL * float(g.rail))
			continue
		_most = DRAG
		if to.length() > most:
			var flat := Vector3(to.x, 0, to.z)
			# (level: as far as it takes to bring the shoulder within reach)
			sum += flat.normalized() * maxf(flat.length() - sqrt(maxf(most * most - to.y * to.y, 0.0)), 0.0) * float(g.holds)
	return sum


## World, in the pose as it is set: [the shoulder, upper arm's length, forearm's, the wrist].
func _arm(w: String) -> Array:
	var h := side_of(w)
	var at := func(bone: String) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone + h)).origin
	var shoulder: Vector3 = at.call("UpperArm.")
	var elbow: Vector3 = at.call("LowerArm.")
	var wrist: Vector3 = at.call("Wrist.")
	return [shoulder, shoulder.distance_to(elbow), elbow.distance_to(wrist), wrist]


## The elbow's side of an arm pointing `along` (seen from the chest, rig space): down and a little out with the arm in
## front, back when it hangs, forwards when it's up. One answer for every direction, changing smoothly everywhere but
## behind the other shoulder blade, where no arm goes.
static func elbow_side(h: String, along: Vector3) -> Vector3:
	var m := 1.0 if h == "L" else -1.0
	var c := Vector3(0.35 * m, -0.55, 0.75).normalized()
	var like := Vector3(0.5 * m, -0.7, -0.3)
	return Quaternion(c, along.normalized()) * (like - c * c.dot(like)).normalized()


## The F hand on the forehead that hit the post.
func brow() -> Array:
	var m := 1.0 if side_of("F") == "L" else -1.0
	var b := sk.find_bone("Head")
	var head := sk.global_transform * sk.get_bone_global_pose(b)
	var turn := head.basis.orthonormalized() * (_rest[b] as Transform3D).basis.orthonormalized().inverse()
	var k := _size
	return [head.origin + turn * Vector3(0.05 * m, 0.19, 0.13) * k, turn * Vector3(-0.75 * m, 0.6, 0.05), turn * Vector3(0.0, 0.0, -1.0), "flat"]


## World -> as the chest sees it, rig space.
func _chest() -> Basis:
	var b := sk.find_bone("Chest")
	return sk.global_basis.orthonormalized() * sk.get_bone_global_pose(b).basis.orthonormalized() * (_rest[b] as Transform3D).basis.orthonormalized().inverse()


## From the shoulder, world: [the elbow, its side] for a wrist at `p`.
func _elbow(h: String, p: Vector3, l1: float, l2: float) -> Array:
	var along := p.normalized()
	var d := p.length()
	var chest := _chest()
	var out := chest * elbow_side(h, chest.inverse() * along)
	var c := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	return [along * (c * l1) + out * (sqrt(1.0 - c * c) * l1), out]


const DOOR_GRIPS := ["edge", "handle"]   # taken at the waist, whatever the distance


## `to`, or if that's too far for the arm the nearest to it at the SAME height (an arm just pointed at a far door came up
## to the chest).
func _level_with(arm: Array, to: Vector3, hand: float) -> Vector3:
	var far := (float(arm[1]) + float(arm[2])) * ARM_OUT + hand * 0.7
	var d := to - (arm[0] as Vector3)
	if d.length() <= far:
		return to
	var y := clampf(d.y, -far * 0.95, far * 0.95)
	var flat := Vector3(d.x, 0.0, d.z).limit_length(sqrt(far * far - y * y))
	return (arm[0] as Vector3) + flat + Vector3.UP * y


## A grip for hand `w`: [the wrist's spot, the hand (x = fingers, z = palm) or null, the fingers' curl].
func _taken(w: String, name: String) -> Array:
	var r: Variant = (grips[name] as Callable).call()
	if r is Vector3:
		return [r, null, CURLS.fist]
	var h := side_of(w)
	var arm := _arm(w)
	if name in DOOR_GRIPS:
		r = [_level_with(arm, r[0], float(_hand_len[h])), r[1], r[2], r[3]]
	var dir := (r[1] as Vector3).normalized()
	var bent := dir
	for i in 3:   # (no further off the forearm than a wrist bends; the forearm moves with it)
		var wrist := (r[0] as Vector3) - bent * float(_hand_len[h]) - (arm[0] as Vector3)
		wrist = wrist.limit_length((float(arm[1]) + float(arm[2])) * ARM_OUT)
		var fore := (wrist - (_elbow(h, wrist, arm[1], arm[2])[0] as Vector3)).normalized()
		var off := fore.angle_to(dir)
		bent = dir if off <= BEND else fore.slerp(dir, BEND / off)
	var to_knuckles := knuckles(h, bent, r[2]) if (r as Array).size() > 4 else bent * float(_hand_len[h])
	return [(r[0] as Vector3) - to_knuckles, _hand(bent, r[2]), CURLS[r[3]]]


## From the wrist to the knuckles as drawn, world, with the hand turned that way. (They aren't quite on the line the fingers
## point along: with `_hand_len` alone a big hand floated 3 cm over the handrail. A grip with a fifth entry gets this.)
func knuckles(h: String, fingers: Vector3, palm: Vector3) -> Vector3:
	var wrist: Transform3D = _rest[sk.find_bone("Wrist." + h)]
	var back := sk.global_basis.orthonormalized()
	var turned := back * HandAim.hand_basis(person, wrist.basis, h, back.inverse() * fingers, back.inverse() * palm)
	var at := Vector3.ZERO
	for f: String in ["Index2.", "Middle2.", "Ring2."]:
		at += ((_rest[sk.find_bone(f + h)] as Transform3D).origin - wrist.origin) / 3.0
	return turned * (wrist.basis.orthonormalized().inverse() * at) * Models.HAND_SCALE * sk.global_basis.get_scale().x


## From `a` to `b`, seen from the shoulder: a swing round it (in a straight line the hand came so close past the shoulder
## that the arm whipped round).
static func _round(a: Vector3, b: Vector3, k: float) -> Vector3:
	if k <= 0.0 or a.length() < 0.01:
		return a if k <= 0.0 else b
	if k >= 1.0 or b.length() < 0.01 or a.angle_to(b) > 3.0:
		return a.lerp(b, k)
	return a.normalized().slerp(b.normalized(), k) * lerpf(a.length(), b.length(), k)


static func _hand(dir: Vector3, palm: Vector3) -> Quaternion:
	return _frame(dir, palm).get_rotation_quaternion()


## x = `a`, z = `b` as far as it's square to it.
static func _frame(a: Vector3, b: Vector3) -> Basis:
	a = a.normalized()
	b = (b - a * a.dot(b)).normalized()
	return Basis(a, b.cross(a), b)


## Where a hand should be at `t`: spot and weight (0 = hanging loose), `holds` = how much of it carries them, `locked` =
## how firmly it's there, the hand's own turn and how much of it, the fingers.
func _grip(w: String, t: float) -> Dictionary:
	var shoulder: Vector3 = _arm(w)[0]
	var o := {"spot": Vector3.ZERO, "weight": 0.0, "holds": 0.0, "rail": 0.0, "locked": 0.0, "hand": Quaternion(), "aim": 0.0, "curl": CURLS.loose}
	for g: Array in _hands[w]:
		if t < float(g[0]):
			break
		var u := clampf((t - float(g[0])) / maxf(float(g[3]), 0.01), 0.0, 1.0)
		var k := smoothstep(0.0, 1.0, u)
		var to := _taken(w, g[1])
		var on := float(g[2])
		o.spot = to[0] if float(o.weight) < 0.02 else shoulder + _round(o.spot - shoulder, to[0] - shoulder, k)
		if to[1] != null:
			o.hand = to[1] if float(o.aim) < 0.02 else (o.hand as Quaternion).slerp(to[1], k)
		o.aim = lerpf(o.aim, on if to[1] != null else 0.0, k)
		o.weight = lerpf(o.weight, on, k)
		o.holds = lerpf(o.holds, on if g[1] in HOLDS else 0.0, k)
		o.rail = lerpf(o.rail, on if str(g[1]).begins_with("rail") else 0.0, k)
		o.locked = lerpf(o.locked, on, smoothstep(0.0, 0.5, u)) if on > 0.0 else lerpf(o.locked, 0.0, smoothstep(0.0, 0.4, u))
		o.curl = (o.curl as Vector3).lerp(to[2] if on > 0.0 else CURLS.loose, k)
	return o


## Puts an arm where `g` (_grip) wants it, on top of the pose that was just set. `own`: 0 = back to that pose's arm.
func _move_arm(w: String, g: Dictionary, own: float, dt: float) -> void:
	var h := side_of(w)
	var arm := _arm(w)
	var l1 := float(arm[1])
	var l2 := float(arm[2])
	var shoulder: Vector3 = arm[0]
	var level := sk.global_basis.orthonormalized()   # (the way they face)
	var goal := _round((arm[3] as Vector3) - shoulder, (g.spot as Vector3) - shoulder, g.weight)
	var way := level.inverse() * goal.normalized()
	if _now.has(w):   # (a spot right at the shoulder has no way of its own: the hand flicked 24 cm for a frame, the Tourist's strap)
		way = ((_now[w].p as Vector3).normalized().lerp(way, smoothstep(0.0, 0.08, goal.length()))).normalized()
	goal = way * clampf(goal.length(), (l1 + l2) * ARM_IN, (l1 + l2) * ARM_OUT)
	if not _now.has(w):
		_now[w] = {"p": goal, "v": Vector3.ZERO, "goal": goal, "own": own}
	var s: Dictionary = _now[w]
	if dt > 0.004:   # (a sliver of a step, as when the stairs studio seeks, made the speed below blow up: arms flung out)
		var off: Vector3 = (s.p as Vector3) - goal
		var j: Vector3 = ((s.v as Vector3) + off * FOLLOW) * dt
		var fade := exp(-FOLLOW * dt)
		var v: Vector3 = ((s.v as Vector3) - j * FOLLOW) * fade
		s.p = (goal + (off + j) * fade).lerp(goal, g.locked)
		s.v = v.lerp((goal - (s.goal as Vector3)) / dt, g.locked).limit_length(4.0)
		s.own = move_toward(s.own, own, 3.5 * dt)
	s.goal = goal
	var p: Vector3 = level * (s.p as Vector3)
	p = p.normalized() * clampf(p.length(), (l1 + l2) * ARM_IN, (l1 + l2) * ARM_OUT)
	var e := _elbow(h, p, l1, l2)
	var back := level.inverse()
	var hinge: Vector3 = back * p.cross(e[1])
	# (both bones turned from the neutral pose with the elbow's plane, so the skin never twists up)
	var at := func(bone: String) -> Vector3: return (_rest[sk.find_bone(bone + h)] as Transform3D).origin
	var whole: Vector3 = at.call("Wrist.") - at.call("UpperArm.")
	var hinge0 := whole.cross(elbow_side(h, whole))
	for part: Array in [["UpperArm.", "LowerArm.", e[0]], ["LowerArm.", "Wrist.", p - (e[0] as Vector3)]]:
		var b := sk.find_bone(part[0] + h)
		var want := _frame(back * (part[2] as Vector3), hinge) * _frame(at.call(part[1]) - at.call(part[0]), hinge0).inverse() \
			* (_rest[b] as Transform3D).basis.orthonormalized()
		var parent := sk.get_bone_global_pose(sk.get_bone_parent(b)).basis.orthonormalized()
		var q := (parent.inverse() * want).get_rotation_quaternion()
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(q, _ease(s.own)))
	var hand := Basis(g.hand as Quaternion)
	var wb := sk.find_bone("Wrist." + h)
	_curl.aims[wb] = [HandAim.hand_basis(person, (_rest[wb] as Transform3D).basis, h, back * hand.x, back * hand.z), float(g.aim) * _ease(s.own)]
	for finger: String in ["Index", "Middle", "Ring", "Pinky"]:
		for i in 3:
			_curl.curls[sk.find_bone("%s%d.%s" % [finger, i + 2, h])] = (g.curl as Vector3)[i] * _ease(s.own)


static func _ease(u: float) -> float:
	return smoothstep(0.0, 1.0, u)
