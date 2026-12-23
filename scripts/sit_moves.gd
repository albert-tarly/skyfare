class_name SitMoves
extends TipsyBody
## Getting into and out of the back of the taxi from the landing, the way people do from the kerb (owner 2026-12-22,
## with a video of a lady in red getting into a limousine), for every passenger type. Sober, on TipsyBody's planted feet
## (no walk cycle): the feet stay where they land, the hips and the back follow keys.
## In: off the stairs' top, along the landing until the handle is within the arm's reach (upright: nobody ever leans to
## the door, owner; the spot is worked out from their own arm, _reach_spot), the door opened by it, into the gap with
## the back to the seat, down on the cushion's edge leaning out, the legs in one at a time while swinging round to face
## forward, the door shut by its inner handle, back into the seat.
## Out (owner: "swinging their body to face outside, then get up, then walk and turn around when they're ready to close
## the door"): the door pushed open, round on the seat's edge, the legs out one at a time, up, walking clear of the
## door's swing, turning back to it, shutting it, off to the stairs.
## Places: car body space, x out from the middle (either side), z towards the tail; heading `th` in degrees, 0 = facing
## the car, 90 = the nose, 180 = out. `fit` = Cutscenes.board_fit (tools/stairs_studio.gd moves its numbers live).

const HINGE := Vector2(0.95, 0.07)      # the rear door's hinge (car x, z) ...
const SWING := 1.26                     # ... nobody stands nearer to it than this while it swings (it is 1.11 long)
const CLEAR := 1.42                     # ... and this far from it the door goes past without touching body, knees or bag
const WIDE := 1.3                       # how far it opens (TaxiDoors.open): its window leans back over the opening, at 1.0 shoulders and
										# things carried went through it (owner 2026-12-23)
const TH_OPEN := 20.0                   # heading they open the door from

var fit := {}
var cushion_y := -0.1        # the seat's top at its outer end
var seat := Vector3.ZERO     # where the seated passenger's origin ends up (Car.PASSENGER_SEAT, car space, + side; x < 0 = the far seat)
var seat_size := 0.72        # their size there (Car.PASSENGER_SCALE x Models.size_of)
var hip_h := 0.93            # the hip joints above the soles, standing, at size 1
var length := 7.0            # s, the whole of it
var in_gap := 0.0            # s (scene time) in: standing in the opening, about to sit
var down := 0.0              # ... in: sitting down; out: about to stand up
var clear := 0.0             # ... out: walked clear of the door
var shutting := 0.0          # ... out: the hand goes to the door
var leaving := 0.0           # ... out: the door is shut, off to the stairs
var taken := 0.0             # ... out: the thing on the bench is in the hand
var stow := ""               # the hand ("N"/"F") with something to put on the bench first / to take off it, "" = none
var pace := 1.0              # how much slower than written (the Old-Timer)
var to_car := Callable()     # world -> car space (x out)
var door_at := Callable()    # (amount, Callable) -> what the Callable gives with the door that far open
var ik: SkeletonModifier3D   # the stairs scene's arm IK of this person, off meanwhile
var from := 0.0              # scene time these moves have them ...
var till := 0.0
var done := false            # ... and let them go
var stoop := 0.0             # rad their back is bent anyway (the Old-Timer): that much less leaning out of the opening
var tries := 1               # getting up: 2 = back down once (the Partier)


func _init(p: Node3D, hand: String) -> void:
	super(p, hand)
	unsteady = 0.08
	var bones: Array = p.get_meta("bones")
	hip_h = (bones[sk.find_bone("UpperLeg.L")] as Transform3D).origin.y   # (person space at size 1, as TipsyBody's ankles)


## Gone for good (the stairs studio writes the moves again): its hand modifier off the skeleton.
func drop() -> void:
	if is_instance_valid(_curl):
		_curl.queue_free()


## Car space (x out, z back) -> TipsyBody's place, from `origin` = (0, land_y, 0) in car space.
static func at(x: float, z: float, more := {}) -> Dictionary:
	var d := {"a": -x, "b": -z}
	d.merge(more)
	return d


func _f(k: String) -> float:
	return float(fit[k])


## The origin height (above the landing) of someone sitting on the cushion's edge at size `k`.
func _sit_y(k: float) -> float:
	return cushion_y - land_y + 0.07 * k - hip_h * k


## A hand resting on its own thigh, `along` of the way from the hip to the knee (world, as TipsyBody.grips).
func on_thigh(w: String, along: float) -> Array:
	var h := side_of(w)
	var hip := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("UpperLeg." + h)).origin
	var knee := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LowerLeg." + h)).origin
	var way := (knee - hip).normalized()
	return [hip.lerp(knee, along) + (Vector3.UP * THIGH + way * 0.05) * _size, way + Vector3.DOWN * 0.1, Vector3.DOWN, "flat"]


const THIGH := 0.135         # m from the thigh's bone to the knuckles of a hand lying on it


## Carrying something in front of them out of the car: over the knees.
func lifted(w: String) -> Array:
	var m := 1.0 if side_of(w) == "R" else -1.0
	var b := person.global_basis.orthonormalized()
	return [person.global_transform * Vector3(m * 0.12, hip_h + 0.08 + 0.26 * value("seat", _last), -0.32), b * Vector3(-m * 0.2, -0.5, -1.0), b * Vector3(-m, 0.0, 0.0), "fist"]


## The thing in the hand held back, away from the taxi's side, while the other hand has the door.
func aside(w: String) -> Array:
	var m := 1.0 if side_of(w) == "R" else -1.0
	var b := person.global_basis.orthonormalized()
	return [person.global_transform * Vector3(m * 0.34, hip_h - 0.2, 0.2), b * Vector3(m * 0.1, -1.0, 0.1), b * Vector3(-m, 0.0, 0.0), "fist"]


# ---------------------------------------------------------------- within reach

## From `p` straight away from the hinge until the swinging door misses them, on the landing (car x, z).
func _back_off(p: Vector2) -> Vector2:
	var far := CLEAR + stoop * 0.6   # (a bent back puts the head ahead of the feet)
	var to := HINGE + (p - HINGE).normalized() * maxf(far, p.distance_to(HINGE))
	if to.x > 1.7:
		to = Vector2(1.7, HINGE.y + sqrt(far * far - (1.7 - HINGE.x) * (1.7 - HINGE.x)))
	return to



## Clear of the door's swing, with the open door's edge `to` in reach: [x, z, th, m short of it].
func _shut_spot(to: Vector3) -> Array:
	var from: Vector3 = _shoulder()[0]
	var level := _level(to)
	var best := []
	var least := INF
	for i in 14:
		for j in 16:
			var p := Vector2(1.25 + 0.035 * i, 0.9 + 0.04 * j)   # (on the landing: its outer edge is at 1.85)
			if p.distance_to(HINGE) < SWING:
				continue
			for k in 8:
				var th := 40.0 + 10.0 * k
				var off := Vector2(to.x, to.z) - (p + _way(th) * from.x + _way(th + 90.0) * from.z)
				var short := maxf(off.length() - level, 0.0)
				var cost := short * 10.0 + absf(_way(th).angle_to(off)) * 0.25 + p.distance_to(HINGE) * 0.2
				if cost < least:
					least = cost
					best = [p.x, p.y, th, short]
	return best


# ---------------------------------------------------------------- in

## `o` = the moment they stand at `from` (car space x, z) facing `th`. `how`:
## door: "handle" (they open it), "power" (it opens by itself), "open" (it is open already, `door_now` far);
## shut: "hand" = they pull it shut once inside, "power", "leave"; at_door: they stand by the open door already (somebody else's moves brought them there).
func sit_in(o: float, from: Vector2, th: float, how := {}) -> void:
	var door := str(how.get("door", "handle"))
	var wide := float(how.get("door_now", 1.0)) if door == "open" else WIDE
	var size0 := _size
	var lean := _f("lean") - stoop
	var gap := Vector2(_f("gap_x"), _f("gap_z"))         # standing in the opening, back to the seat
	var sit := Vector2(_f("sit_x"), _f("sit_z"))         # sitting on the cushion's edge, facing out
	var swung := Vector2(_f("in_x"), _f("in_z"))         # turned to face forward, still on the edge
	var feet_in := Vector2(_f("feet_x"), _f("feet_z"))   # where the feet go on the cab floor
	var floor_dy := _f("floor_dy")
	var t_walk := _f("t_walk")
	var t_door := _f("t_door")
	var t_gap := _f("t_gap")
	var t_sit := _f("t_sit")
	var t_leg1 := _f("t_leg1")
	var t_leg2 := _f("t_leg2")
	var t_swing := _f("t_swing")
	var t_shut := _f("t_shut")
	var t_settle := _f("t_settle")
	var first := "F" if _f("nose_leg_first") > 0.5 else "N"   # facing out, F (the hand off the car's front) is on the nose side
	var second := "N" if first == "F" else "F"
	_tempo(o, [[0.0, pace]] if pace != 1.0 else [])
	key(o, at(from.x, from.y, {"th": th, "f": 0.0, "s": 0.0, "sag": 0.0, "wide": 0.0, "hx": 0.0, "hy": 0.2 if door == "handle" else 0.0,
		"size": size0, "seat": 0.0, "sy": 0.0, "door": wide if door == "open" else 0.0}))
	var g := o
	var here := from
	if door != "open":
		# Off the stairs' top and along the landing until the handle is in reach, facing the car.
		var stop := Vector2(1.45, 1.25)
		if door == "handle":
			stop = _reach_spot(to_car.call((grips["handle"] as Callable).call()[0]), TH_OPEN)
			stop.x = clampf(stop.x, 1.22, 1.6)
		t_walk = maxf(t_walk * from.distance_to(stop) / 0.7, 0.8)
		key(o + t_walk * 0.4, at(lerpf(from.x, stop.x, 0.45), lerpf(from.y, stop.y, 0.4), {"th": 35.0, "hy": 0.1}))
		key(o + t_walk, at(stop.x, stop.y, {"th": TH_OPEN, "hy": 0.05}))
		walk(o, [t_walk * 0.25, t_walk * 0.5, t_walk * 0.75], "N")
		step(o + t_walk, "F", 0.3, at(stop.x, stop.y, {"dy": 0.0, "th": TH_OPEN}))   # (both feet under them before the hand goes out)
		step(o + t_walk + 0.24, "N", 0.26, at(stop.x, stop.y, {"dy": 0.0, "th": TH_OPEN + 5.0}))
		var d := o + t_walk + 0.1
		var pull := d + (0.68 if door == "handle" else 0.02)   # the door starts once the hand has closed on it
		if door == "handle":
			grab("N", d, "handle", 1.0, 0.4)
			key(pull, at(stop.x, stop.y, {"door": 0.0, "th": TH_OPEN}))
			grab("N", pull + t_door * 0.4, "handle", 0.0, 0.35)
		else:
			key(pull, {"door": 0.0})
		key(pull + t_door * 0.4, {"door": 0.2})
		key(pull + t_door * 1.15, {"door": wide})
		# (half a step back and round as it comes; it swings on by itself)
		here = _back_off(stop)
		key(pull + t_door * 0.32, at(here.x, here.y, {"th": 40.0, "hy": 0.05}))
		key(pull + t_door * 0.8, at(here.x, here.y, {"th": 50.0}))
		step(pull + t_door * 0.02, "F", 0.28, at(here.x, here.y, {"dy": 0.0, "th": 35.0}))
		step(pull + t_door * 0.3, "N", 0.26, at(here.x, here.y, {"dy": 0.0, "th": 55.0}))
		if stow != "":
			grab(stow, o + 0.05, "aside" + stow, 1.0, 0.5)
			grab(stow, pull + t_door * 0.9, "aside" + stow, 0.0, 0.4)
		g = pull + t_door * 0.9
	elif not bool(how.get("at_door", false)):   # (walking up to the open door)
		here = Vector2(1.5, 1.2)
		key(o + 0.8, at(here.x, here.y, {"th": 60.0}))
		walk(o, [0.25, 0.52, 0.8], "N")
		g = o + 0.8
	# Something to put inside first (owner, as the Shady and the Tourist do): into the opening facing the car, a bend in
	# through it, the thing set down on the bench ("put" 0 -> 1 = from the hand to the bench), up again.
	if stow != "":
		var t_stow := _f("t_stow")
		var near_spot := Vector2(_f("stow_x"), gap.y + 0.08)   # (in the opening: the bench ~1 m in from where they stand to sit)
		key(g + 0.55, at(near_spot.x, near_spot.y, {"th": 15.0, "f": 0.1, "hy": 0.1, "put": 0.0}))
		walk(g, [0.3, 0.55], "F")
		grab(stow, g + 0.45, "bench", 1.0, t_stow * 0.45)
		key(g + 0.55 + t_stow * 0.5, at(near_spot.x - 0.05, near_spot.y, {"f": _f("stow_bend"), "hy": -0.15, "s": 0.03}))
		key(g + 0.55 + t_stow * 0.5, {"put": 0.0})   # (from the landing: the arm swings it into the doorway, lets go, it lands on the bench)
		key(g + 0.55 + t_stow * 0.68, {"put": 1.0})
		grab(stow, g + 0.55 + t_stow * 0.5, "bench", 0.0, t_stow * 0.3)
		key(g + 0.55 + t_stow, at(near_spot.x, near_spot.y, {"th": 25.0, "f": 0.05, "hy": 0.1, "s": 0.0}))
		g += 0.55 + t_stow - 0.1
		here = near_spot
	# Into the gap, turning the back to the seat.
	key(g + t_gap * 0.5, at(lerpf(here.x, gap.x, 0.6), lerpf(here.y, gap.y, 0.6), {"th": 130.0}))
	key(g + t_gap, at(gap.x, gap.y, {"th": 180.0, "f": 0.0, "hy": 0.15}))
	walk(g, [t_gap * 0.35, t_gap * 0.7], "F")
	step(g + t_gap, "N", 0.3, at(gap.x - 0.02, gap.y - 0.05, {"dy": 0.0, "th": 175.0}))
	step(g + t_gap + 0.25, "F", 0.3, at(gap.x - 0.02, gap.y + 0.05, {"dy": 0.0, "th": 185.0}))
	# Down onto the cushion's edge, the bottom first, the head bowed out of the opening.
	var s0 := g + t_gap + 0.3
	in_gap = _real(s0 - 0.3)
	down = _real(s0)
	key(s0, {"seat": 0.0, "sy": _sit_y(size0), "f": 0.0})
	key(s0 + t_sit * 0.6, at(lerpf(gap.x, sit.x, 0.8), lerpf(gap.y, sit.y, 0.8), {"seat": 0.85, "f": lean, "hy": 0.25}))
	key(s0 + t_sit, at(sit.x, sit.y, {"th": 180.0, "seat": 1.0, "f": lean * 0.9}))
	# The legs in, one at a time, swinging round to face forward and shrinking to the cab's size (the head kept low).
	var l := s0 + t_sit + 0.1
	var mid := sit.lerp(swung, 0.5)
	key(l + t_leg1 * 0.5, at(mid.x, mid.y, {"th": 150.0, "f": lean, "size": lerpf(size0, seat_size, 0.45)}))
	step(l + t_leg1, first, t_leg1, at(lerpf(gap.x, feet_in.x, 0.6), lerpf(gap.y, feet_in.y, 0.6), {"dy": floor_dy, "th": 130.0}))
	key(l + t_swing, at(swung.x, swung.y, {"th": 92.0, "f": lean * 0.2 - stoop, "hy": 0.1, "size": lerpf(size0, seat_size, 0.7),
		"sy": lerpf(_sit_y(size0), _sit_y(seat_size), 0.7)}))
	step(l + t_leg1 + t_leg2, second, t_leg2, at(feet_in.x, feet_in.y, {"dy": floor_dy, "th": 92.0}))
	step(l + t_swing + 0.15, first, 0.35, at(feet_in.x, feet_in.y, {"dy": floor_dy, "th": 90.0}))
	var e := l + t_swing + 0.1
	var shut := str(how.get("shut", "hand"))
	if shut == "power":
		key(e - 0.1, {"door": wide})
		key(e + 0.8, {"door": 0.0})
	elif shut == "hand":   # the door by its inner handle (N, on the door side now)
		var c := l + t_swing - 0.2
		if wide > 1.0:   # (swung wide for a bag: it falls back to where the hand gets it)
			key(c - 0.7, {"door": wide})
			wide = 1.0
		grab("N", c, "inner", 1.0, 0.35)
		key(c + 0.35, {"door": wide})
		key(c + 0.35 + t_shut, {"door": 0.0})
		grab("N", c + 0.35 + t_shut * 0.55, "inner", 0.0, 0.3)   # (it falls shut by itself: a hand still on it showed through the window)
		e = c + 0.35 + t_shut
	key(e, at(swung.x - 0.08, swung.y, {"th": 90.0, "f": lean * 0.1 - stoop}))   # (in from the door as it shuts, or the elbow is in its lining)
	if seat.x < 0.0:   # on across the bench, the feet after them
		key(e + 0.6, at(0.0, swung.y, {"f": lean * 0.45, "size": seat_size, "sy": _sit_y(seat_size), "hy": 0.05}))
		step(e + 0.35, "F", 0.32, at(0.12, feet_in.y, {"dy": floor_dy, "th": 90.0}))
		step(e + 0.65, "N", 0.32, at(0.12, feet_in.y, {"dy": floor_dy, "th": 90.0}))
		step(e + 0.95, "F", 0.32, at(seat.x, feet_in.y, {"dy": floor_dy, "th": 90.0}))
		step(e + 1.25, "N", 0.32, at(seat.x, feet_in.y, {"dy": floor_dy, "th": 90.0}))
		e += 0.65
	# Back into the seat, settling against the backrest, the hands on the thighs.
	grab("F", s0 + t_sit * 0.8, "lapF", 1.0, 0.5)   # (the hand off the door is there already)
	grab("N", e + 0.1, "lapN", 1.0, 0.5)
	key(e + t_settle, at(seat.x, seat.z, {"th": 90.0, "f": -0.25, "hy": 0.0, "hx": 0.0, "size": seat_size,
		"sy": seat.y - land_y, "seat": 1.0}))
	length = _real(e + t_settle) - o


# ---------------------------------------------------------------- out

## `o` = the moment they start, seated; `top` = the stairs' top (car space x, z), `th_top` = the heading down the stairs.
## `how`: door: "push" (they open it, `wide` far), "power", "open" (somebody holds it); lead: s sitting there first;
## then: "shut" = they shut the door and go to the stairs; "past" = straight to the stairs, somebody else has the door;
##   "hand" = clear of the door, turned to `th`: somebody else's moves go on from there;
## at: where "hand" leaves them (else clear of the door with its edge in reach); look: s on the stairs' top looking round;
## busy: hands with something to do of their own (own_arm).
func sit_out(o: float, top: Vector2, th_top: float, how := {}) -> void:
	var door := str(how.get("door", "push"))
	var then := str(how.get("then", "shut"))
	var wide := float(how.get("wide", WIDE))
	var size0 := _size
	var lean := _f("lean") - stoop
	var gap := Vector2(_f("gap_x"), _f("gap_z"))
	var sit := Vector2(_f("sit_x"), _f("sit_z"))
	var swung := Vector2(_f("in_x"), _f("in_z"))
	var feet_in := Vector2(_f("feet_x"), _f("feet_z"))
	var floor_dy := _f("floor_dy")
	var half := minf(wide, 0.75)   # (they catch it there, coming back by itself: further open it is out of reach)
	var spot := _shut_spot(door_at.call(half, func() -> Vector3: return to_car.call((grips["edge"] as Callable).call()[0])))
	var free: Array[String] = []   # hands with nothing else to do
	for w: String in ["N", "F"]:
		if w != stow and not w in (how.get("busy", []) as Array):
			free.append(w)
	_tempo(o, [[0.0, pace]] if pace != 1.0 else [])
	# Seated, as the ride left them.
	var seated := at(seat.x, seat.z, {"th": 90.0, "f": -0.25, "s": 0.0, "sag": 0.0, "wide": 0.0, "hx": 0.0, "hy": 0.0,
		"size": seat_size, "sy": seat.y - land_y, "seat": 1.0, "door": wide if door == "open" else 0.0})
	key(o - 1.0, seated)
	key(o, seated)
	for w: String in ["N", "F"]:
		step(o - 5.0, w, 0.1, at(minf(seat.x, feet_in.x), feet_in.y, {"dy": floor_dy, "th": 90.0}))
		grab(w, o - 2.0, "lap" + w, 1.0, 0.1)
	var p := o + float(how.get("lead", 0.0))
	if p > o:
		key(p, at(seat.x, seat.z, {"f": -0.25}))
	if stow != "":   # the bag beside them first, up in front of them
		grab(stow, p + 0.05, "box", 1.0, 0.4)
		taken = _real(p + 0.45)
		grab(stow, p + 0.5, "lift" + stow, 1.0, 0.45)
		p += 0.55
	for w in free:
		grab(w, p + 0.15, "lap" + w, 0.0, 0.4)
	if seat.x < 0.0:   # along the bench to the door first
		key(p + 0.45, at(seat.x * 0.55, swung.y, {"f": lean * 0.45, "sy": _sit_y(seat_size), "hy": 0.05}))
		key(p + 1.05, at(swung.x * 0.8, swung.y, {"f": lean * 0.45, "sy": _sit_y(seat_size)}))
		step(p + 0.3, "N", 0.3, at(0.1, feet_in.y, {"dy": floor_dy, "th": 90.0}))
		step(p + 0.6, "F", 0.3, at(0.1, feet_in.y, {"dy": floor_dy, "th": 90.0}))
		step(p + 0.9, "N", 0.3, at(feet_in.x, feet_in.y, {"dy": floor_dy, "th": 90.0}))
		step(p + 1.2, "F", 0.3, at(feet_in.x, feet_in.y, {"dy": floor_dy, "th": 90.0}))
		p += 0.85
	# Up off the backrest to the seat's edge, the door pushed open.
	key(p + 0.55, at(swung.x, swung.y, {"th": 90.0, "f": lean * 0.1 - stoop, "sy": _sit_y(seat_size), "hy": 0.05}))
	if door == "push":
		if "N" in free:
			grab("N", p + 0.16, "inner", 1.0, 0.4)
			grab("N", p + 1.15, "inner", 0.0, 0.35)
		key(p + 0.6, {"door": 0.0})
		key(p + 1.4, {"door": wide})
	elif door == "power":
		key(p + 0.1, {"door": 0.0})
		key(p + 1.0, {"door": wide})
	# Round to face outside on the edge, the legs over the sill one at a time (the door side's first), the head bowed
	# under the roof.
	var w0 := p + (1.05 if door == "push" else 0.7)
	var k1 := lerpf(seat_size, size0, 0.15)
	var k2 := lerpf(seat_size, size0, 0.6)
	var mid := swung.lerp(sit, 0.5)
	key(w0, at(swung.x, swung.y, {"th": 92.0, "f": lean * 0.2 - stoop, "hy": 0.1, "size": k1, "sy": _sit_y(k1)}))
	key(w0 + 0.55, at(mid.x, mid.y, {"th": 135.0, "f": lean, "hy": 0.2, "size": k2, "sy": _sit_y(k2)}))
	step(w0 + 0.75, "N", 0.6, at(gap.x - 0.04, gap.y + 0.02, {"dy": 0.0, "th": 160.0}))
	key(w0 + 1.1, at(sit.x, sit.y, {"th": 180.0, "f": lean * 0.95, "size": size0, "sy": _sit_y(size0)}))
	step(w0 + 1.4, "F", 0.6, at(gap.x - 0.04, gap.y - 0.02, {"dy": 0.0, "th": 182.0}))
	# Up: a moment with both feet down, the weight forward over them, the hands pushing off the thighs, then straight.
	var s := w0 + 1.6
	key(s, at(sit.x, sit.y, {"seat": 1.0, "f": lean * 0.9, "hy": 0.05}))
	for w in free:
		grab(w, s - 0.4, "knee" + w, 1.0, 0.4)
	if tries > 1:   # half up, down again
		key(s + 0.5, at(lerpf(sit.x, gap.x, 0.2), sit.y, {"seat": 0.68, "f": lean * 1.3}))
		key(s + 1.0, at(sit.x, sit.y, {"seat": 1.0, "f": lean * 0.6, "hy": 0.3}))
		s += 1.4
		key(s, at(sit.x, sit.y, {"seat": 1.0, "f": lean * 0.9}))
	down = _real(s)
	key(s + 0.4, at(lerpf(sit.x, gap.x, 0.45), lerpf(sit.y, gap.y, 0.5), {"seat": 0.72, "f": lean * 1.15, "hy": -0.15}))
	key(s + 1.0, at(gap.x, gap.y, {"seat": 0.0, "f": 0.04, "hy": 0.0, "th": 182.0}))
	for w: String in ["N", "F"]:
		if w in free:
			grab(w, s + 0.4, "knee" + w, 0.0, 0.45)
		elif w != stow:
			grab(w, s + 0.05, "lap" + w, 0.0, 0.4)
	if stow != "":
		grab(stow, s + 0.55, "lift" + stow, 0.0, 0.5)
		if then == "shut":   # (back from the taxi's side while the other hand has the door)
			grab(stow, s + 2.0, "aside" + stow, 1.0, 0.5)
	var g := s + 1.05
	key(g, at(gap.x, gap.y, {"th": 185.0}))
	if then == "past":   # past the one who has the door, onto the stairs
		key(g + 0.55, at(1.55, 1.3, {"th": 215.0}))
		key(g + 1.1, at(top.x, top.y, {"th": 200.0}))
		key(g + 1.4, at(top.x, top.y, {"th": th_top, "f": 0.0, "hx": 0.0, "hy": 0.0}))
		walk(g, [0.3, 0.6, 0.85], "N")
		step(g + 1.12, "F", 0.3, at(top.x, top.y, {"dy": 0.0, "th": th_top}))
		step(g + 1.4, "N", 0.26, at(top.x, top.y, {"dy": 0.0, "th": th_top}))
		clear = _real(g + 0.8)
		leaving = _real(g)
		length = _real(g + 1.45) - o
		return
	# Clear of the door's swing, walking towards the tail, and round.
	var c: Vector2 = how.get("at", Vector2(spot[0], spot[1]))
	var th_c := float(spot[2])
	if then == "hand":
		var th: float = how.th
		key(g + 0.45, at(lerpf(gap.x, c.x, 0.6), lerpf(gap.y, c.y, 0.6), {"th": 215.0}))
		key(g + 0.95, at(c.x, c.y, {"th": 195.0}))
		key(g + 1.4, at(c.x, c.y, {"th": th, "f": 0.0}))
		walk(g, [0.3, 0.6], "N")
		step(g + 0.95, "N", 0.3, at(c.x, c.y, {"dy": 0.0, "th": lerpf(195.0, th, 0.4)}))
		step(g + 1.3, "F", 0.3, at(c.x, c.y, {"dy": 0.0, "th": th}))
		clear = _real(g + 0.9)
		length = _real(g + 1.45) - o
		return
	key(g + 0.45, at(lerpf(gap.x, c.x, 0.55), lerpf(gap.y, c.y, 0.7), {"th": 222.0}))
	key(g + 0.95, at(c.x, c.y, {"th": 190.0}))
	key(g + 1.5, at(c.x, c.y, {"th": th_c}))
	walk(g, [0.3, 0.6], "N")
	step(g + 0.92, "N", 0.3, at(c.x, c.y, {"dy": 0.0, "th": 185.0}))
	step(g + 1.2, "F", 0.28, at(c.x, c.y, {"dy": 0.0, "th": lerpf(185.0, th_c, 0.6)}))
	step(g + 1.5, "N", 0.28, at(c.x, c.y, {"dy": 0.0, "th": th_c}))
	clear = _real(g + 0.9)
	g += 1.45
	# The door shut: by its edge towards them, on past them, the body turning after it.
	shutting = _real(g)
	var by_hand := door != "power"
	if by_hand:
		grab("N", g, "edge", 1.0, 0.4)
		grab("N", g + 1.1, "edge", 0.0, 0.35)
	# (a step back from it as it comes)
	var c2 := _back_off(c)
	key(g - 0.6, {"door": wide})
	key(g + (0.4 if by_hand else 0.55), {"door": half})
	key(g + (1.35 if by_hand else 1.45), {"door": 0.0})
	key(g + 0.4, at(c.x, c.y, {"th": th_c}))
	key(g + 0.8, at(c2.x, c2.y, {"th": lerpf(th_c, 25.0, 0.5)}))
	key(g + 1.2, at(c2.x, c2.y, {"th": 25.0}))
	step(g + 0.7, "N", 0.26, at(c2.x, c2.y, {"dy": 0.0, "th": 45.0}))
	step(g + 0.98, "F", 0.26, at(c2.x, c2.y, {"dy": 0.0, "th": 30.0}))
	step(g + 1.3, "N", 0.24, at(c2.x, c2.y, {"dy": 0.0, "th": 25.0}))
	var e := g + 1.4
	leaving = _real(e)
	if stow != "":
		grab(stow, e + 0.1, "aside" + stow, 0.0, 0.5)
	# To the stairs, round by way of the car.
	var end := th_top - 360.0
	key(e, at(c2.x, c2.y, {"th": 25.0}))
	key(e + 0.55, at(lerpf(c2.x, top.x, 0.3), lerpf(c2.y, top.y, 0.35), {"th": -65.0}))
	key(e + 1.25, at(top.x, top.y, {"th": lerpf(-65.0, end, 0.75)}))
	key(e + 1.6, at(top.x, top.y, {"th": end, "f": 0.0, "hx": 0.0, "hy": 0.0}))
	walk(e, [0.25, 0.5, 0.75], "F")
	step(e + 1.05, "N", 0.3, at(top.x, top.y, {"dy": 0.0, "th": lerpf(-65.0, end, 0.7)}))
	step(e + 1.35, "F", 0.3, at(top.x, top.y, {"dy": 0.0, "th": end}))
	step(e + 1.62, "N", 0.25, at(top.x, top.y, {"dy": 0.0, "th": end}))
	e += 1.65
	if how.has("look"):   # (the Streamer: the view, for the chat)
		var t := float(how.look)
		key(e, {"th": end})
		key(e + t * 0.45, {"th": end - 60.0})
		key(e + t * 0.95, {"th": end})
		step(e + t * 0.35, "N", 0.28, at(top.x, top.y, {"dy": 0.0, "th": end - 50.0}))
		step(e + t * 0.55, "F", 0.28, at(top.x, top.y, {"dy": 0.0, "th": end - 55.0}))
		step(e + t * 0.8, "F", 0.28, at(top.x, top.y, {"dy": 0.0, "th": end}))
		step(e + t, "N", 0.28, at(top.x, top.y, {"dy": 0.0, "th": end}))
		e += t
	length = _real(e) - o
