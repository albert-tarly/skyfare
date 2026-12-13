class_name PaxActing
extends Node
## A seated passenger's acting in the cab (docs/passenger_acting_plan.md): the base pose (hands on the
## thighs, not held out), who they look at, hands that move while they talk, idle actions between lines,
## per-line acting by type, and bumps. A child of the seated person (a Models.person holder; person
## space: faces -Z, their right is +X, feet at the origin). Car._update_sway calls pose() every physics
## step instead of Models.pose. Types without acting of their own get the base, the looks and the hands.

## What a type keeps on the free half of the bench (Car.bench_prop).
const BENCH := {"WORKER": "toolbox"}

## The body at rest, per type (missing keys: REST). L/R = where each hand goes (_anchor), look = head
## turn (x: + towards their left, y: + down), slump = extra lean back, fwd = leaning forward, eyes 0..1 shut.
const REST := {"L": "thigh", "R": "thigh", "look": Vector2(0.0, 0.08), "slump": 0.0, "fwd": 0.0, "eyes": 0.0}
const BASE := {
	"WORKER": {"L": "lid", "R": "knee", "look": Vector2(0.0, 0.18), "slump": 0.12},
}

## Per type and line (the key after PAX_<TYPE>_): [[share of the line's length, stance changes], ...];
## the last entry reached holds until the next line. "after": what they do once the line is over.
const ACTS := {
	"WORKER": {
		"BOARD_1": {"at": [[0.0, {"look": "driver"}], [0.55, DOZE_BACK]],
			"after": "doze", "sleep": true},
		"BOARD_2": {"at": [[0.0, {"R": "raise", "look": "driver"}], [0.35, {"R": "eyes", "eyes": 1.0, "look": Vector2(0.0, 0.25)}],
			[0.85, {}]]},
		"BOARD_3": {"at": [[0.0, {"look": "driver"}], [0.62, {"R": "self", "look": "driver"}]]},
		"BOARD_4": {"at": [[0.0, {"look": "driver"}], [0.25, {"L": "lap", "R": "lap", "look": Vector2(0.0, 0.5)}]]},
		"TALK1_1": {"at": [[0.0, {"look": "driver", "slump": 0.0}]]},
		"TALK1_3": {"at": [[0.0, {"look": "driver"}], [0.25, {"L": "tap"}], [0.8, {}]]},
		"TALK1_5": {"at": [[0.0, {"look": "window"}], [0.55, {"look": "driver"}]]},
		"TALK2_1": {"at": [[0.0, {"look": "driver", "fwd": 0.42, "slump": -0.1, "L": "knees", "R": "knees"}]]},
		"TALK2_5": {"at": [[0.0, {"look": "driver"}], [0.45, {"slump": 0.12, "look": Vector2(0.0, -0.4), "eyes": 1.0, "laugh": 1.0}]],
			"after": "rest"},
		"ROUGH": {"at": [[0.0, {"L": "toolbox", "look": "driver"}], [0.6, {}]]},
		"GOOD": {"at": [[0.0, {"look": "driver"}], [0.2, {"R": "brow"}], [0.42, {"R": "salute"}],
			[0.65, {"R": "knee", "L": "lid"}]], "after": "hold"},
		# "Late. Now the plant docks me an hour. Thanks." - a sarcastic thumbs up on "thanks" (owner).
		"BAD_1": {"at": [[0.0, {"look": "driver"}], [0.6, {"R": "thumb"}]], "after": "hold"},
		"BAD": {"at": [[0.0, {"look": "driver"}], [0.15, {"R": "wave"}], [0.65, {}]]},
	},
}

## Dozing off against the seat (owner 2026-12-12): leaning back only a little, the head tipped back
## over the top of the headrest (TaxiInterior HEADREST_SIDE), face up, eyes shut.
const DOZE_BACK := {"slump": 0.04, "look": Vector2(0.0, -0.95), "eyes": 1.0}

## Idle actions between lines: [name, seconds (min, max), weight].
const IDLES := {
	"WORKER": [["doze", Vector2(10.0, 20.0), 3.0], ["neck", Vector2(4.5, 5.5), 1.0], ["eyes", Vector2(2.2, 3.0), 1.0],
		["roll", Vector2(2.4, 2.8), 1.0], ["yawn", Vector2(3.0, 3.6), 1.0], ["window", Vector2(4.0, 7.0), 1.5]],
	"": [["window", Vector2(4.0, 7.0), 2.0], ["down", Vector2(2.5, 4.0), 1.0], ["shift", Vector2(1.2, 1.6), 1.0]],
}
const IDLE_GAP := Vector2(6.0, 15.0)   # seconds between idle actions

## How much the hands move while they talk (plan: Exec sharp, Partier big, Elder slow, Android none).
const TALK_HANDS := {"WORKER": 0.45, "EXEC": 1.0, "PARTIER": 1.5, "ELDER": 0.5, "ANDROID": 0.0, "VIP": 0.6}
## Who doesn't grab anything on a bump (plan: they don't care / are used to it).
const NO_GRAB := ["ANDROID", "WORKER"]

var person: Node3D
var type := ""
var who := "pax"            # "pax" or "pax2" (the couple's second one): whose lines are theirs
var side := 1.0             # +1 on the car's right (the driver is ahead to their left), -1 on the left
var car: Node3D
var recline := 0.4          # Car.PASSENGER_RECLINE

var _ik := {}               # "L"/"R" -> TwoBoneIK3D
var _target := {}           # "L"/"R" -> Node3D (person space)
var _pole := {}
var _hand := {}             # "L"/"R" -> wrist spot now (person space), smoothed
var _look := Vector2.ZERO
var _slump := 0.0
var _fwd := 0.0
var _eyes := 0.0
var _laugh := 0.0
var _shrug := Vector2.ZERO  # shoulders up (left, right)
var _jerk := 0.0            # 1 -> 0 after a start (bump, waking up)
var _bone := {}             # name -> index
var _local := {}            # anchor -> spot in its bone's space (measured once, at rest)
var _lids: Array = []       # [MeshInstance3D, surface, lid material, the material it had]
var _shut := false
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _idle := ""
var _idle_t := 0.0
var _idle_len := 0.0
var _next_idle := 0.0
var _act: Dictionary = {}   # the line act playing (ACTS entry), its stance so far
var _act_key := ""
var _held: Dictionary = {}  # the stance the last line left them in (until talk ends)
var _talk_idle := 0.0       # seconds since anyone spoke
var _bump := 99.0
var _speaking := 0.0        # 0..1 their own line is playing
var _doze_back := false
var _aim: HandAim
## Asleep for the rest of the ride (a "sleep" line, e.g. the Worker's "wake me if we crash"; owner
## 2026-12-13): Fares starts no conversation, the idle is the doze; a bump wakes them for WAKE_TIME s
## (they may grumble), then they drop off again. Any other line of theirs ends it (the goodbye).
var asleep := false
var _awake_for := 0.0
const WAKE_TIME := 7.0
## A stance held on top of everything (the acting demo's stills: "talk" = as if speaking, "thumb"...).
var pinned := {}
## Knee hand height per body model (Models.PEOPLE index), in metres: the thighs differ in thickness
## (owner, 2026-12-13: on the thigh M_Worker's hand floated 13 cm above the leg, F_Worker's sank 3 cm into it).
## The knee hand per body model, person space metres (-z forward). Owner, 2026-12-13 (longer arms):
## male 3 cm up; female up and forward.
const KNEE_FIX := {5: Vector3(0.0, 0.03, 0.0), 10: Vector3(0.0, 0.12, -0.04)}   # (female then 9 cm higher still)
## The toolbox hand per body model: elbow pole (x = out) and the hand moved, person space metres
## (-z forward). Owner, 2026-12-13: male wrist 3 cm up; female up and forward, her elbow further out.
## (female elbow then 5 cm down and closer to the body)
const LID_POLE := {5: Vector3(0.35, -0.3, 0.15), 10: Vector3(0.42, -0.42, 0.15)}
const LID_FIX := {5: Vector3(0.0, 0.03, 0.0), 10: Vector3(0.0, 0.03, -0.02)}   # (female then 2 cm back: picker)
var _knee_dbg_once := " ".join(OS.get_cmdline_user_args()).contains("--acting-")
var _lid_ok := {}   # "L"/"R" -> the hand reaches the toolbox lid (_anchor "lid")
var _pole_at := {}   # eased elbow pole per hand
## Neck rub end pose (NECK_STYLES; the owner picks one from photos: --acting-neck)
var neck_style := 1
## How far the neck-rub hand is along its way: 0 = in front of the face (the yawn's lift, elbow down),
## 1 = behind the neck (elbow forward); the hand swings round the side of the head in between.
var neck_arc := 1.0
var neck_elbow := 1.0   # the elbow's share of the way (starts with the hand, ends with it)
## [hand spot beside the head (head-rest space, right hand; the left mirrors x), elbow pole from the
## shoulder (person space: -z forward)]
const NECK_STYLES := {
	# (the first tries had the hand 12 cm under the head joint = the top of the back, so the elbow had to
	# go out and back to get behind the shoulder: owner wants it forward, like the real thing)
	# nape, elbow out to the side and a little forward (owner, 2026-12-13: forward-and-up covered the
	# face; keep it where it is half way round)
	# (then from the owner's frame notes: lands 10 cm higher, back of the head / upper neck; the elbow
	# stays in front, where it is as the hand passes the ear, not out and back behind the body)
	# (then: the palm sat behind the head and stuck out past its far side, as if rubbing with the wrist;
	# owner: further to his right and closer in, the palm against the neck: 8 cm right, 4 cm in, picked
	# from photos 2026-12-13 for both bodies)
	1: [Vector3(0.12, 0.06, 0.03), Vector3(0.35, -0.15, -0.4)],
	2: [Vector3(0.04, -0.04, 0.07), Vector3(0.3, 0.05, -0.5)],     # nape, elbow forward, a little out, level
	3: [Vector3(0.07, -0.05, 0.05), Vector3(0.2, -0.1, -0.55)],    # under the ear, elbow forward, a little down
}
## Extra turn of each resting palm about the fingers' line (rad; + = the palm turned outward, the thumb
## side up): the owner picks these from a sweep (acting_demo --acting-sweep, ROLL_PICK).
var roll := {"L": 0.0, "R": 0.0}
## ...and tipped up about the car's side-to-side axis (rad; + = fingers up), also picked from a sweep.
var pitch := {"L": 0.0, "R": 0.0}
var tune_knee := Vector3.ZERO       # the tuning picker (--acting-tune): added to the knee hand spot
var tune_lid := Vector3.ZERO        # ... and to the toolbox hand spot
var raw_aim := false   # the sweep: no built-in turns on the knee/lid hands, only roll/pitch above


## Hands resting on something (owner, 2026-12-12: palm down, fingers forward): after the arm IK this
## turns each listed wrist to a set direction in skeleton space, blended by its weight. The fingers keep
## their own curl (they hang off the wrist).
class HandAim extends SkeletonModifier3D:
	var aims := {}   # bone index -> [Basis (skeleton space, unscaled), weight 0..1]
	var debug := "--acting-debug" in OS.get_cmdline_user_args()
	var targets := {}   # bone index -> the arm's IK target (debug: how far the wrist misses it)

	func _process_modification() -> void:
		var sk := get_skeleton()
		if not sk:
			return
		for b: int in aims:
			var a: Array = aims[b]
			var w := float(a[1])
			if w <= 0.001:
				continue
			var g := sk.get_bone_global_pose(b)
			var want := Basis((a[0] as Basis).get_rotation_quaternion()).scaled(g.basis.get_scale())
			var q := g.basis.get_rotation_quaternion().slerp(want.get_rotation_quaternion(), w)
			sk.set_bone_global_pose(b, Transform3D(Basis(q).scaled(g.basis.get_scale()), g.origin))
			if debug and Engine.get_physics_frames() % 30 == 0:
				var after := sk.get_bone_global_pose(b)
				if targets.has(b):
					print("[aim] ", sk.get_bone_name(b), " misses its target by ", snappedf(((sk.global_transform * g).origin
						- (targets[b] as Node3D).global_position).length(), 0.001), " m")
				print("[aim] ", sk.get_bone_name(b), " scale before ", g.basis.get_scale().snapped(Vector3.ONE * 0.001),
					" after ", sk.get_bone_global_pose(b).basis.get_scale().snapped(Vector3.ONE * 0.001),
					" arm ", sk.get_bone_global_pose(sk.get_bone_parent(b)).basis.get_scale().snapped(Vector3.ONE * 0.001))
				print("[aim] ", sk.get_bone_name(b), " before y ", g.basis.y.normalized().snapped(Vector3.ONE * 0.01),
					" want y ", want.y.normalized().snapped(Vector3.ONE * 0.01), " after y ", after.basis.y.normalized().snapped(Vector3.ONE * 0.01),
					" fingers ", (sk.get_bone_global_pose(sk.find_bone("Middle1." + sk.get_bone_name(b).get_slice(".", 1))).origin - after.origin).normalized().snapped(Vector3.ONE * 0.01))


func _init(p: Node3D, pax_type: String, seat_side: float, the_car: Node3D, whose := "pax") -> void:
	name = "Acting"
	person = p
	type = pax_type
	side = seat_side
	car = the_car
	who = whose
	_rng.randomize()
	_next_idle = _rng.randf_range(4.0, 9.0)


func _ready() -> void:
	var sk := Models._skeleton(person)
	if not sk:
		return
	if " ".join(OS.get_cmdline_user_args()).contains("--acting-"):
		print("[acting] body model ", person.get_meta("model", -1), " ", Models.PEOPLE[int(person.get_meta("model", 0))].get_file())
	for nm in ["Hips", "Chest", "Neck", "Head", "UpperLeg.L", "UpperLeg.R", "LowerLeg.L", "LowerLeg.R",
			"UpperArm.L", "UpperArm.R"]:
		_bone[nm] = sk.find_bone(nm)
	for nm in ["LowerArm.L", "LowerArm.R", "Wrist.L", "Wrist.R"]:
		_bone[nm] = sk.find_bone(nm)
	for h in ["L", "R"]:
		var target := Node3D.new()
		var pole := Node3D.new()
		person.add_child(target)
		person.add_child(pole)
		_target[h] = target
		_pole[h] = pole
		_ik[h] = Models.arm_ik(person, h, target, pole)
	_aim = HandAim.new()   # after the arm IK: it turns the hands the IK has placed
	_aim.name = "HandAim"
	for h in ["L", "R"]:
		_aim.targets[sk.find_bone("Wrist." + h)] = _target[h]
	sk.add_child(_aim)
	_find_lids(sk)
	if car and car.has_signal("crashed"):
		car.connect("crashed", _on_bump)


## One physics step: works out what they are doing, poses the body (Models.pose with `lean`, the car's
## sway) and moves the hands.
func pose(lean: Vector2, delta: float) -> void:
	_t += delta
	var want := _stance(delta)
	var k := 1.0 - exp(-delta * (22.0 if _jerk > 0.5 else 5.0))
	var look: Vector2 = _look_at(want.look)
	_look = _look.lerp(look, k)
	_slump = lerpf(_slump, float(want.slump), k)
	_fwd = lerpf(_fwd, float(want.fwd), 1.0 - exp(-delta * 3.0))
	_eyes = lerpf(_eyes, float(want.eyes), 1.0 - exp(-delta * 14.0))
	_laugh = lerpf(_laugh, float(want.get("laugh", 0.0)), 1.0 - exp(-delta * 6.0))
	_jerk = maxf(0.0, _jerk - delta * 2.5)
	var roll := float(want.get("roll", 0.0))
	var bounce := _laugh * 0.05 * absf(sin(_t * 13.0))
	_shrug = Vector2(roll * 0.18 * (0.5 + 0.5 * sin(_t * 4.4)), roll * 0.18 * (0.5 + 0.5 * sin(_t * 4.4 + 1.6))) \
		+ Vector2.ONE * (bounce + _jerk * 0.12)
	var x := Vector3.RIGHT
	var up := Vector3.UP
	var z := Vector3.BACK
	var extra := {
		"Chest": Basis(up, _look.x * 0.12),
		"Neck": Basis(up, _look.x * 0.35) * Basis(x, _look.y * 0.4),
		# Leaning forward they still look up at whoever they talk to.
		"Head": Basis(up, _look.x * 0.53) * Basis(x, _look.y * 0.6 - _jerk * 0.25 - _fwd * 0.75),
		"Shoulder.L": Basis(z, _shrug.x),
		"Shoulder.R": Basis(z, -_shrug.y),
	}
	var jolt: Jolt = car.get("jolt") if car else null
	if jolt:   # the impact's shake, on the same frames as the driver's
		Jolt.compose(extra, jolt.turns())
	Models.pose(person, 1.0, 0.0, 0.3, "Idle_Neutral", recline + _slump - _fwd, lean, 0.0, extra)
	if _local.is_empty():
		_measure()
	_set_eyes(_eyes > 0.5)
	for h: String in ["L", "R"]:
		_place_hand(h, str(want[h]), delta)
		_shape_hand(h, str(want[h]), delta)


## What the body should do now: the type's rest, the line being said (or the last one's stance while
## the talk goes on), an idle action, a bump. Returns REST's keys filled in.
func _stance(delta: float) -> Dictionary:
	var s: Dictionary = REST.duplicate()
	s.merge(BASE.get(type, {}), true)
	var line: Dictionary = RideTalk.now
	var mine := not line.is_empty() and str(line.get("who", "")) == who
	_speaking = lerpf(_speaking, 1.0 if mine or pinned.has("speaking") else 0.0, 1.0 - exp(-delta * 8.0))
	if not line.is_empty():
		_talk_idle = 0.0
		_idle = ""   # a line wakes them / stops the idle action
		var key := _line_key(str(line.key))
		if mine and key != _act_key:
			_act_key = key
			var acts: Dictionary = ACTS.get(type, {})
			_act = acts.get(key, acts.get(key.get_slice("_", 0), {}))   # "ROUGH_2" -> "ROUGH"
			asleep = bool(_act.get("sleep", false)) or (asleep and key.begins_with("ROUGH"))
			if _act.is_empty():
				_held = {"look": "driver"}   # anyone talking to the driver looks at them
		if mine and not _act.is_empty():
			var share := clampf(RideTalk.now_t / maxf(RideTalk.now_len, 0.1), 0.0, 1.0)
			for kv: Array in _act.at:
				if share >= float(kv[0]):
					_held = (kv[1] as Dictionary).duplicate()
		if not mine:
			_held.look = "driver"   # listening: eyes on whoever speaks (the driver; the partner's later)
			_held.erase("eyes")
	else:
		_talk_idle += delta
		if _talk_idle > 1.5 and not _held.is_empty():
			var after := str(_act.get("after", ""))
			_held = {} if after != "hold" else _held
			_act_key = ""
			if after == "doze":
				_start_idle("doze", 999.0 if asleep else _rng.randf_range(12.0, 18.0))
				_doze_back = true
				_idle_t = 2.0   # already settled: the head is back, eyes shut
			_act = {}
	s.merge(_held, true)
	_idle_step(delta, s)
	for k: String in pinned:
		if k != "speaking":
			s[k] = pinned[k]
	# Talking hands: the resting hand lifts and beats a little while their line plays.
	s.R = str(s.R)
	if _bump < 1.0 and not type in NO_GRAB:
		s.R = "grab"
	return s


## The idle action now (between lines), written into stance `s`.
func _idle_step(delta: float, s: Dictionary) -> void:
	if not RideTalk.now.is_empty() or not _held.is_empty():
		return
	if asleep and _idle != "doze" and _awake_for <= 0.0:   # back to sleep
		_start_idle("doze", 999.0)
		_doze_back = true
	if _idle == "":
		_next_idle -= delta
		if _next_idle <= 0.0:
			var list: Array = IDLES.get(type, IDLES[""])
			var total := 0.0
			for it: Array in list:
				total += float(it[2])
			var r := _rng.randf() * total
			for it: Array in list:
				r -= float(it[2])
				if r <= 0.0:
					var span: Vector2 = it[1]
					_start_idle(str(it[0]), _rng.randf_range(span.x, span.y))
					break
		return
	_idle_t += delta
	var u := _idle_t / _idle_len
	match _idle:
		"doze":   # the head sinks onto the chest, stays, then a jerk awake
			if _idle_t < _idle_len - 0.4:
				if _doze_back:   # dropped off with the head back over the headrest (BOARD_1)
					s.merge(DOZE_BACK, true)
				else:
					s.look = Vector2(0.0, lerpf(0.2, 0.62, smoothstep(0.0, 3.0, _idle_t)))
					s.slump = float(s.slump) + 0.05
				s.eyes = 1.0 if _idle_t > 0.8 else 0.0
			elif _jerk == 0.0:
				_jerk = 1.0
		"neck":   # rubs the back of the neck, head tipped forward: the hand rises to the face first with
			# the elbow up, then goes on round past the jaw to the neck (owner: straight to the neck looked odd)
			# (owner: lift the arm like the yawn, then a wider half circle round the head to behind the neck)
			s.R = "neck"
			# ... and back the same way at the end (owner: it dropped straight from the neck to the knee):
			# round the ear to the front, then hand and elbow down to rest together
			neck_arc = smoothstep(0.1, 0.42, u) * (1.0 - smoothstep(0.7, 0.92, u))
			# the elbow rises all the way in one go with the hand (owner: it stopped at the face, then
			# went on up: two steps)
			neck_elbow = smoothstep(0.0, 0.42, u) * (1.0 - smoothstep(0.7, 1.0, u))
			s.look = Vector2(0.1 * sin(_idle_t * 2.0), lerpf(0.1, 0.35, neck_arc))
		"eyes":   # rubs the eyes
			s.R = "eyes"
			s.eyes = 1.0
			s.look = Vector2(0.0, 0.25)
		"roll":   # rolls the shoulders
			s.roll = 1.0
			s.look = Vector2(0.0, 0.1 + 0.1 * sin(_idle_t * 4.4))
		"yawn":   # head back, hand at the mouth
			s.look = Vector2(0.0, -0.3 * sin(PI * clampf(u, 0.0, 1.0)))
			s.R = "mouth" if u > 0.15 and u < 0.85 else s.R
			s.eyes = 1.0 if u > 0.2 and u < 0.8 else 0.0
			s.slump = float(s.slump) + 0.08
		"window":
			s.look = "window"
		"down":
			s.look = Vector2(0.0, 0.45)
		"shift":
			s.slump = float(s.slump) - 0.08 * sin(PI * clampf(u, 0.0, 1.0))
	if _idle_t >= _idle_len:
		_idle = ""
		_next_idle = _rng.randf_range(IDLE_GAP.x, IDLE_GAP.y)


func _start_idle(what: String, length: float) -> void:
	_doze_back = false
	_idle = what
	_idle_t = 0.0
	_idle_len = length


## Starts an idle action now (the acting demo shows each one).
func force_idle(what: String, length: float) -> void:
	_held = {}
	_act = {}
	_act_key = ""
	_start_idle("doze" if what == "doze_back" else what, length)
	_doze_back = what == "doze_back"


## "PAX_WORKER_BOARD_1" -> "BOARD_1" (also strips the driver/couple/same-sex suffixes' owners' prefix).
func _line_key(key: String) -> String:
	var k := key.trim_prefix("PAX_%s_" % type)
	for suffix in ["_TO_M", "_TO_F", "_SAME", "_FF", "_MM"]:
		k = k.trim_suffix(suffix)
	return k


## A look as a head turn: "driver" (the mirror is ahead and towards the car's middle), "window".
func _look_at(look: Variant) -> Vector2:
	if look is Vector2:
		return look
	match str(look):
		"driver":
			return Vector2(0.62 if side > 0.0 else -0.3, -0.04)
		"window":
			return Vector2(-1.0 * side, 0.05)
	return Vector2.ZERO


## Hand `h` towards anchor `what` (wrist spot, person space), smoothed; elbow out and back.
func _place_hand(h: String, what: String, delta: float) -> void:
	var ik: SkeletonModifier3D = _ik.get(h)
	if not ik:
		return
	var spot := _anchor(h, what)
	var talking := _talk_share(h, what)
	if talking > 0.0:   # talking hands: up off the leg, near the body, elbow bent, beating with the words
		var amp := float(TALK_HANDS.get(type, 0.8))
		var beat := 0.5 + 0.5 * sin(_t * 6.3) * sin(_t * 2.3 + 1.0)
		spot = spot.lerp(_anchor(h, "talk") + Vector3(0.0, 0.035 * beat, -0.02 * beat) * amp, talking)
	if what == "tap":
		spot.y += 0.04 * maxf(0.0, sin(_t * 9.0))
	elif what == "wave":
		spot.x += 0.07 * sin(_t * 7.0)
	# Within this body's reach (models differ: a spot out of reach left the hand hanging in the air short
	# of it): pulled in towards the shoulder.
	var arm_from := _bone_at("UpperArm." + h)
	var reach := _reach(h)
	var off := spot - arm_from
	if reach > 0.1 and off.length() > reach * 0.97:
		spot = arm_from + off.normalized() * reach * 0.97
	if not _hand.has(h):
		_hand[h] = spot
	var rate := 20.0 if what == "grab" else 7.0
	_hand[h] = (_hand[h] as Vector3).lerp(spot, 1.0 - exp(-delta * rate))
	(_target[h] as Node3D).position = _hand[h]
	var s := -1.0 if h == "L" else 1.0
	var shoulder := _bone_at("UpperArm." + h)
	# Up at the face or chest the elbow hangs down in front; anywhere lower it goes out and back. (Picked by
	# what the hand does: by height alone a hand on the raised toolbox handle got the face elbow and flew up.)
	# The neck rub too, like the yawn (owner: a raised, outward elbow twisted the shoulder; the forearm
	# should go up, not back).
	var high := what in ["raise", "self", "eyes", "mouth", "brow", "salute", "wave", "thumb", "neck", "cheek"]
	var pole := Vector3(s * 0.3, -0.5, -0.05) if high else Vector3(s * 0.45, -0.2, 0.35)
	if what == "neck":   # the elbow rises with the hand in one go: from the yawn's (down in front; from
		# its resting spot the forearm swung out level) to out at the side
		# (on the way up the elbow points forward and down, not just down: with the yawn's elbow the hand
		# folded in onto the chest)
		var np: Vector3 = (NECK_STYLES[neck_style] as Array)[1]
		pole = Vector3(s * 0.3, -0.45, -0.3).lerp(Vector3(s * np.x, np.y, np.z), neck_elbow)
	elif what == "lid":
		# elbow out and up enough for the forearm to lie along the lid (owner, after the longer arms):
		# per body model (LID_POLE)
		var lp: Vector3 = LID_POLE.get(int(person.get_meta("model", -1)), LID_POLE[5])
		pole = Vector3(s * lp.x, lp.y, lp.z)
	# Eased like the hand: switching from a low to a high anchor snapped the elbow over for a frame while
	# the hand was still on its way (owner: one odd frame in the yawn).
	var pole_to := shoulder + pole
	if not _pole_at.has(h):
		_pole_at[h] = pole_to
	_pole_at[h] = (_pole_at[h] as Vector3).lerp(pole_to, 1.0 - exp(-delta * rate))
	(_pole[h] as Node3D).position = _pole_at[h]
	ik.influence = 1.0


## The hand's shape per anchor (right hand; the left mirrors the roll): [roll of the wrist about the
## forearm (palm down on a leg), bend at the wrist (+ = fingers down), finger curl]. Bone-local turns.
const HAND_SHAPES := {
	"knee": Vector3(0.0, 0.0, 0.25),   # just slightly curled: resting, relaxed (owner)
	"thigh": Vector3(0.0, 0.0, 0.25),   # (turned by HandAim: _aim_dirs)
	"lid": Vector3(0.0, 0.0, 0.9),       # fingers hanging over the lid's front edge
	"toolbox": Vector3(0.0, 0.0, 0.3),
	"thumb": Vector3(0.0, 0.0, 1.5),     # a fist (the thumb stays straight: THUMB_OUT)
	"lap": Vector3(HAND_ROLL * 0.5, 0.1, 0.5), "knees": Vector3(0.0, 0.2, 0.5),
}
const HAND_ROLL := -1.3
const THUMB_OUT := ["thumb"]
## Anchors where HandAim sets the hand's direction (_aim_dirs); the rest keep the arm's own.
const AIMED := ["knee", "thigh", "toolbox", "lid", "thumb"]
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
## On the toolbox lid the fingers drape unevenly, index straightest (owner: all alike looked like
## they were struggling to hook on)
const LID_FINGERS := {"Index": 0.55, "Middle": 0.8, "Ring": 1.0, "Pinky": 1.2}


## Where the hand points and the palm faces for anchor `what` (skeleton space = the rig's: faces +Z,
## their left +X): [fingers, palm], or [] for the arm's own. Talking blends towards "talk".
func _aim_dirs(h: String, what: String) -> Array:
	var inward := Vector3(1.0 if h == "R" else -1.0, 0.0, 0.0)
	match what:
		"knee":    # palm level, a touch raised, then tipped up 40 degrees about the car's side-to-side
			# axis (owner's pick, 2026-12-13): the heel of the hand on the thigh, fingers over the kneecap
			var tip := 0.0 if raw_aim else -deg_to_rad(20.0)   # (40, then 20 down: owner)
			return [Vector3(0.0, 0.12, 1.0).normalized().rotated(Vector3.RIGHT, tip), Vector3.DOWN.rotated(Vector3.RIGHT, tip)]
		"thigh":
			return [Vector3(0.0, -0.1, 1.0).normalized(), Vector3.DOWN]
		"toolbox":
			return [Vector3(0.0, -0.2, 1.0).normalized(), Vector3.DOWN]
		"lid" when not bool(_lid_ok.get(h, true)):
			return _aim_dirs(h, "thigh")
		"lid":     # on the lid's outer slope, fingers forward: the turn and the wrist bent back (25,
			# like the knee hand's tip-up) are the owner's picks from photo sweeps (2026-12-13)
			var n := _bench_dir(_lid_normal())
			var fw := _bench_dir(Vector3(0.0, 0.0, -1.0))
			if n == Vector3.ZERO:
				return [Vector3.BACK, Vector3.DOWN]
			var d := _rolled(h, [fw, -n], 0.0 if raw_aim else deg_to_rad(-70.0))
			var bend := 0.0 if raw_aim else -deg_to_rad(25.0)
			return [(d[0] as Vector3).rotated(Vector3.RIGHT, bend), (d[1] as Vector3).rotated(Vector3.RIGHT, bend)]
		"talk":    # loose, fingers up and forward, the palm turned in towards the body (owner)
			return [Vector3(inward.x * 0.3, 0.75, 0.55).normalized(), (inward * 0.8 + Vector3(0.0, 0.1, -0.6)).normalized()]
		"thumb":   # fist ahead of the chest, palm in; this rig's thumb lies along the hand, so the hand
			# tips up until the thumb points up
			return [Vector3(0.0, 0.9, 0.42).normalized(), inward]
	return []


## [fingers, palm] with the palm turned by `a` about the fingers' line, + = towards the outside.
func _rolled(h: String, dirs: Array, a: float) -> Array:
	if absf(a) < 0.001:
		return dirs
	var f: Vector3 = (dirs[0] as Vector3).normalized()
	var palm: Vector3 = dirs[1]
	var outward := Vector3(-1.0 if h == "R" else 1.0, 0.0, 0.0)
	var sgn := 1.0 if palm.rotated(f, 0.1).dot(outward) > palm.dot(outward) else -1.0
	return [f, palm.rotated(f, a * sgn)]


## The outward normal of the lid slope facing the passenger (bench space: +x = towards them).
static func _lid_normal() -> Vector3:
	var e := PaxProps.TOOLBOX_EAVE
	var r := PaxProps.TOOLBOX_RIDGE
	return Vector3(r.y - e.y, e.x - r.x, 0.0).normalized()


## A direction on the bench prop (its own space) in skeleton space; ZERO when there is none.
func _bench_dir(local: Vector3) -> Vector3:
	var bench: Node3D = car.call("bench") if car and car.has_method("bench") else null
	var sk := Models._skeleton(person)
	if not bench or not sk or not bench.is_inside_tree():
		return Vector3.ZERO
	return (sk.global_transform.basis.inverse() * (bench.global_transform.basis * local)).normalized()


## A wrist's direction (skeleton space): the bone (fingers) along `f`, the palm facing `palm`. Which of
## the bone's side axes is the palm comes from the neutral frame, where the hand hangs palm to the thigh.
func _aim_basis(n: Basis, h: String, f: Vector3, palm: Vector3) -> Basis:
	# The palm is the side the fingers curl towards (_shape_hand turns them about their local x by -curl,
	# which swings the tips to the finger bone's -z), read from this model's own middle finger in the
	# neutral pose. (An older rule guessed it from the wrist's axes: the body models differ, and on some
	# the hands ended up palm up, fingers in the air.)
	n = n.orthonormalized()
	var neutral: Array = person.get_meta("neutral_globals", [])
	var sk := Models._skeleton(person)
	var mid := sk.find_bone("Middle1." + h) if sk else -1
	var palm_g := -(neutral[mid] as Transform3D).basis.z.normalized() if mid >= 0 and mid < neutral.size() else -n.x
	var y_l := Vector3.UP                                  # the wrist bone runs along the hand
	var p_l := n.inverse() * palm_g
	p_l = (p_l - y_l * y_l.dot(p_l)).normalized()
	var from := Basis(y_l.cross(p_l), y_l, p_l)            # columns: side, along, palm (wrist's own axes)
	f = f.normalized()
	var to_p := (palm - f * f.dot(palm)).normalized()
	var to := Basis(f.cross(to_p), f, to_p)
	return to * from.inverse()


## Turns the wrist and curls the fingers for what the hand is doing (after the pose; IK keeps them).
func _shape_hand(h: String, what: String, delta: float) -> void:
	var sk := Models._skeleton(person)
	if not sk:
		return
	var want: Vector3 = HAND_SHAPES.get(what, Vector3(0.0, 0.0, 0.2))
	var key := "shape_" + h
	var now: Vector3 = _hand.get(key, want)
	now = now.lerp(want, 1.0 - exp(-delta * 8.0))
	_hand[key] = now
	var s := 1.0 if h == "R" else -1.0
	var wrist := sk.find_bone("Wrist." + h)
	var rest := what in AIMED
	var aim_w := float(_hand.get("aim_" + h, 0.0))
	aim_w = lerpf(aim_w, 1.0 if rest else 0.0, 1.0 - exp(-delta * 8.0))
	_hand["aim_" + h] = aim_w
	if wrist >= 0 and _aim:
		var neutral: Array = person.get_meta("neutral_globals", [])
		var dirs := _aim_dirs(h, what)
		if wrist < neutral.size() and not dirs.is_empty():
			dirs = _rolled(h, dirs, float(roll.get(h, 0.0)))
			var up := -float(pitch.get(h, 0.0))   # about the rig's x: + would tip the fingers down
			if up != 0.0:
				dirs = [(dirs[0] as Vector3).rotated(Vector3.RIGHT, up), (dirs[1] as Vector3).rotated(Vector3.RIGHT, up)]
			var n: Basis = (neutral[wrist] as Transform3D).basis
			var b := _aim_basis(n, h, dirs[0], dirs[1])
			var talking := _talk_share(h, what)
			if talking > 0.0:
				var t: Array = _aim_dirs(h, "talk")
				b = Basis(b.get_rotation_quaternion().slerp(_aim_basis(n, h, t[0], t[1]).get_rotation_quaternion(), talking))
			_aim.aims[wrist] = [b, aim_w]
		elif _aim.aims.has(wrist):
			(_aim.aims[wrist] as Array)[1] = aim_w   # fading out, towards the arm's own
		if not rest:
			sk.set_bone_pose_rotation(wrist, sk.get_bone_pose_rotation(wrist)
				* Quaternion(Vector3.UP, now.x * s) * Quaternion(Vector3.RIGHT, now.y))
	# The finger bones don't mirror either: the same local turn curls the left fingers into the palm and
	# the right ones back (renders, 2026-12-12), so the right hand turns the other way.
	# (Owner 2026-12-13: the left fingers curled out of the palm with the old -s; both hands the same way.)
	var curl := -now.z
	curl = lerpf(curl, -0.35, _talk_share(h, what))   # talking: loosely open
	for f: String in FINGERS:
		for i in [1, 2, 3]:
			var b := sk.find_bone("%s%d.%s" % [f, i, h])
			if b >= 0:
				var k := (0.8 if i == 1 else 1.0) * (float(LID_FINGERS[f]) if what == "lid" else 1.0)
				sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * Quaternion(Vector3.RIGHT, curl * k))
	if what in THUMB_OUT:
		return
	for i in [2, 3]:
		var b := sk.find_bone("Thumb%d.%s" % [i, h])
		if b >= 0:
			sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * Quaternion(Vector3.RIGHT, curl * 0.5))


## Shoulder to wrist with the arm straight (person space).
func _reach(h: String) -> float:
	return (_bone_at("LowerArm." + h) - _bone_at("UpperArm." + h)).length() \
		+ (_bone_at("Wrist." + h) - _bone_at("LowerArm." + h)).length()


## 0..1: how far hand `h` is in its talking gesture (their line playing; the right hand off a leg).
func _talk_share(h: String, what: String) -> float:
	return _speaking if h == "R" and what in ["thigh", "knee"] and float(TALK_HANDS.get(type, 0.8)) > 0.0 else 0.0


## Where a wrist goes (person space) for anchor `what` on side `h`.
func _anchor(h: String, what: String) -> Vector3:
	var s := -1.0 if h == "L" else 1.0
	var knee := _bone_at("LowerLeg." + h)
	var hip := _bone_at("UpperLeg." + h)
	match what:
		"knee":
			# Palm on the end of the thigh, fingers over the kneecap (owner: 10 cm lower than the first try,
			# which floated above the leg).
			# (and then 3 cm up again: it sank into the leg). A short arm: slides back along the thigh.
			# (owner's picker, 2026-12-13: 7 cm lower.) Per body: KNEE_FIX. A worker's arm doesn't
			# reach the knee (0.45 m arm, 0.59 m), so the hand ends on the thigh: the lift moves both.
			var lift := 0.0
			var fix: Vector3 = KNEE_FIX.get(int(person.get_meta("model", -1)), Vector3.ZERO)
			var on_knee := knee + Vector3(s * 0.005, -0.1 + lift, 0.17)
			# (the slide goes on up the thigh towards the hip: a hand target out of reach gets pulled up
			# towards the shoulder by _place_hand's clamp and floats above the leg)
			var back := hip.lerp(knee, 0.2) + Vector3(s * 0.02, 0.06 + lift, 0.0)
			for i in 21:
				var spot := on_knee.lerp(back, i / 20.0)
				if spot.distance_to(_bone_at("UpperArm." + h)) <= _reach(h) * 0.95:
					if _knee_dbg_once:
						_knee_dbg_once = false
						print("[acting] knee hand slid back ", i, "/20, reach ", _reach(h), " to knee ", on_knee.distance_to(_bone_at("UpperArm." + h)))
					return spot + fix + tune_knee
			if _knee_dbg_once:
				_knee_dbg_once = false
				print("[acting] knee hand out of reach: arm ", _reach(h), ", to the thigh spot ", back.distance_to(_bone_at("UpperArm." + h)), ", to the knee ", on_knee.distance_to(_bone_at("UpperArm." + h)))
			return back + fix + tune_knee
		"thigh":
			return hip.lerp(knee, 0.55) + Vector3(s * 0.02, 0.08, 0.0)
		"knees":   # forearms on the knees, hands hanging between them
			return Vector3(-s * 0.02, knee.y - 0.02, knee.z - 0.08)
		"lap":
			return Vector3(s * 0.05, hip.y + 0.06, lerpf(hip.z, knee.z, 0.4))
		"toolbox", "tap":
			return _bench_spot(Vector3(0.0, PaxProps.TOOLBOX_LID + 0.045, 0.04), hip + Vector3(s * 0.2, 0.05, -0.1))
		"talk":   # a relaxed talking hand: over the near end of the thigh, a little in, elbow folded
			return Vector3(hip.x - s * 0.05, hip.y + 0.2, lerpf(hip.z, knee.z, 0.3))
		"thumb":  # a thumbs up in front of the chest
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.04, -0.2, 0.08)
		"lid":
			# Palm flat on the near slope of the lid, towards its front end, the fingers reaching over the front
			# edge (any further forward and the arm can't reach: the box stands at the front of the seat).
			# On the lid's outer slope (owner: 10 cm further out than the near one), towards its front. A short
			# arm doesn't reach that far: the hand slides back along the lid, then in over the ridge, then onto
			# the near slope, until it does (else the hand hung in the air beside the box).
			var e := PaxProps.TOOLBOX_EAVE
			var r := PaxProps.TOOLBOX_RIDGE
			var fallback := hip + Vector3(s * 0.2, 0.1, -0.1)
			var shoulder := _bone_at("UpperArm." + h)
			var near_n := _lid_normal()
			var ridge := Vector3(0.0, r.y + 0.02, 0.0)
			var places := [   # [spot across the lid (x, y), clear of it along]
				[Vector3(-(e.x + r.x) * 0.5, (e.y + r.y) * 0.5, 0.0), near_n * Vector3(-1.0, 1.0, 1.0)],
				[ridge, Vector3.UP],
				[Vector3((e.x + r.x) * 0.5, (e.y + r.y) * 0.5, 0.0), near_n]]
			var spot := fallback
			_lid_ok[h] = true
			for place: Array in places:
				var z := -PaxProps.TOOLBOX_LONG * 0.5 + 0.12
				while z < PaxProps.TOOLBOX_LONG * 0.5 - 0.05:
					spot = _bench_spot((place[0] as Vector3) + Vector3(0.0, 0.0, z) + (place[1] as Vector3) * 0.03, fallback)
					if spot.distance_to(shoulder) <= _reach(h) * 0.95:
						# then 2 cm further forward (owner: the curled fingers sank into the lid)
						return _bench_spot((place[0] as Vector3) + Vector3(0.0, 0.0, z - 0.03) + (place[1] as Vector3) * 0.03, fallback) \
							+ (LID_FIX.get(int(person.get_meta("model", -1)), Vector3.ZERO) as Vector3) + tune_lid
					z += 0.02
			_lid_ok[h] = false   # can't reach the box: the hand rests on the thigh beside it
			return _anchor(h, "thigh")
		"grab":   # the back of the seat in front
			return Vector3(s * 0.12, hip.y + 0.38, knee.z - 0.25)
		"raise":   # a small raised hand
			return _from("Chest", "raise_" + h)
		"self":   # thumb at the chest
			return _from("Chest", "self_" + h)
		"eyes", "mouth", "brow", "cheek":
			return _from("Head", what + "_" + h)
		"neck":   # in front of the face -> round past the ear (a wide half circle) -> behind the neck,
			# then rubbing: small strokes up and down
			# (owner's frame notes: no stop at the throat; outside the shoulder, up past the ear, then back
			# and down onto the back of the head: a cubic curve whose middle points are only handles)
			var a := neck_arc
			var b := 1.0 - a
			var nape := _from("Head", "neck_" + h + str(neck_style))
			var at := _from("Head", "neckfront_" + h) * b * b * b + _from("Head", "neckup_" + h) * 3.0 * a * b * b \
				+ _from("Head", "neckside_" + h) * 3.0 * a * a * b + nape * a * a * a
			return at + Vector3(0.0, 0.015 * sin(_t * 8.0), 0.0) * smoothstep(0.85, 1.0, a)
		"salute":
			return _from("Head", "brow_" + h) + Vector3(s * 0.06, 0.03, -0.14)
		"wave":
			return _from("Chest", "raise_" + h) + Vector3(0.0, 0.05, -0.05)
	return hip.lerp(knee, 0.55) + Vector3(0.0, 0.08, 0.0)


## A point on the bench prop (its own space) in person space; `fallback` when there is none.
func _bench_spot(local: Vector3, fallback: Vector3) -> Vector3:
	var bench: Node3D = car.call("bench") if car and car.has_method("bench") else null
	if not bench or not bench.is_inside_tree() or not person.is_inside_tree():
		return fallback
	return person.global_transform.affine_inverse() * (bench.global_transform * local)


## Spots that move with the head or chest: measured once in the bone's space from the rest pose.
func _measure() -> void:
	var head := _bone_at("Head")
	var chest := _bone_at("Chest")
	for h in ["L", "R"]:
		var s := -1.0 if h == "L" else 1.0
		var hx: Transform3D = _bone_xf("Head").affine_inverse()
		var cx: Transform3D = _bone_xf("Chest").affine_inverse()
		_local["eyes_" + h] = hx * (head + Vector3(s * 0.02, 0.0, -0.2))
		_local["mouth_" + h] = hx * (head + Vector3(s * 0.01, -0.06, -0.19))
		_local["brow_" + h] = hx * (head + Vector3(s * 0.05, 0.05, -0.18))
		# The side of the neck under the ear, a little back (owner: deeper behind the head looked wrong).
		for n: int in NECK_STYLES:
			var ns: Vector3 = (NECK_STYLES[n] as Array)[0]
			_local["neck_" + h + str(n)] = hx * (head + Vector3(s * ns.x, ns.y, ns.z))
		# The neck rub's way up, all in front of the body (owner's frame notes: the hand sank into the chest,
		# then the arm swung out wide like a wing): in front of the chest, handles up in front of the face
		# and above the ear (forearm upright), then back and down onto the back of the head.
		# (2nd pass: further out in front, and in front of the shoulder, not the face: it crossed the face)
		_local["neckfront_" + h] = hx * (head + Vector3(s * 0.16, -0.25, -0.34))
		_local["neckup_" + h] = hx * (head + Vector3(s * 0.2, -0.02, -0.3))
		_local["neckside_" + h] = hx * (head + Vector3(s * 0.15, 0.22, -0.05))
		_local["cheek_" + h] = hx * (head + Vector3(s * 0.1, -0.06, -0.08))   # beside the jaw, in front
		_local["raise_" + h] = cx * (chest + Vector3(s * 0.18, 0.0, -0.3))
		_local["self_" + h] = cx * (chest + Vector3(s * 0.04, -0.06, -0.2))


func _from(bone: String, spot: String) -> Vector3:
	return _bone_xf(bone) * (_local.get(spot, Vector3.ZERO) as Vector3)


func _bone_xf(bone: String) -> Transform3D:
	var bones: Array = person.get_meta("bones", [])
	var b := int(_bone.get(bone, -1))
	return bones[b] if b >= 0 and b < bones.size() else Transform3D.IDENTITY


func _bone_at(bone: String) -> Vector3:
	return _bone_xf(bone).origin


## Eyes shut = the eye surfaces of the head take the skin's colour (lids).
func _find_lids(sk: Skeleton3D) -> void:
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if not mi.name.contains("Head") or not mi.mesh:
			continue
		var skin: Material = null
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m and m.resource_name == "Skin":
				skin = mi.get_active_material(s)
		if not skin:
			continue
		var lid := skin.duplicate() as BaseMaterial3D
		if lid:
			lid.albedo_color = lid.albedo_color.darkened(0.18)
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var nm := m.resource_name if m else ""
			var count := (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			if count <= 64 and not nm.contains("brow") and nm != "Moustache":
				_lids.append([mi, s, lid, mi.get_surface_override_material(s)])


func _set_eyes(shut: bool) -> void:
	if shut == _shut:
		return
	_shut = shut
	for l: Array in _lids:
		(l[0] as MeshInstance3D).set_surface_override_material(int(l[1]), l[2] if shut else l[3])


func _on_bump(strength: float) -> void:
	_bump = 0.0
	if strength > 0.15:
		_jerk = 1.0
	_idle = ""   # wakes up with a start (_jerk)
	_next_idle = _rng.randf_range(IDLE_GAP.x, IDLE_GAP.y)
	if asleep:
		_awake_for = WAKE_TIME


func _process(delta: float) -> void:
	_bump += delta
	_awake_for = maxf(0.0, _awake_for - delta)
