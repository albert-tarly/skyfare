class_name PadMoves
extends SitMoves
## The driver at a station (StationAct): out of the taxi by the driver's door, as the passengers get out (SitMoves), then
## on foot over the pad and at what they came for: the pump, the capsule, the table.
## Places: car space as in SitMoves (x out from the middle, z towards the tail), but z measured so that the driver's door
## is where the rear one is for the passengers: z + SHIFT. Everything here takes plain car space and adds it.

const SHIFT := 1.24          # m from the front door's hinge line to the rear one's
const DOOR_LONGER := 0.09    # m, than the rear door
const PACE := 0.85           # getting out, how much slower than the passengers (they do this every day)
const APART := 0.2           # m between the ankles, at least, x their size
# On foot over the pad they walk by the models' own "Walk" animation, as everybody does on the way to the stairs (owner 2026-12-26:
# that one looks real, steps made up here looked robotic, then drunk). It is laid over the feet's real places, so nobody slides.
const WALK := 1.3            # m/s
const PACES := 1.8           # steps a second, at most
const STEP := 0.76           # m from one foot to the other, about: the way is cut into whole ones
const STEP_CLIP := 0.975     # ... and in the animation
const OVER := 0.25           # share of the animation at which the left foot is under the body, flat
const DOOR_WIDE := 0.8       # how far the door opens: its edge stays in reach of somebody standing by it, so it waits for the hand (owner 2026-12-26)
const STANCE := 0.12         # m from the middle to each ankle, at least, x their size (the women's own 0.1: their boots touched)
const PERCH := Vector2(0.62, 1.06)   # sitting on the seat's edge, the legs hanging out
const FIT := {"gap_x": 1.28, "gap_z": 1.0, "sit_x": 0.56, "sit_z": 1.08, "in_x": 0.47, "in_z": 1.12,
	"feet_x": 0.5, "feet_z": 0.62, "floor_dy": 0.53, "lean": 0.55}

var sounds := []             # [[s, sound, dB, pitch], ...] of these moves
var marks := {}              # name -> s: what StationAct does then
var _walks := []             # {ways, t0, t1, step, n, first, from, to, way, last}, the strolls
var _clip: Animation
var _clip_foot: Array[Vector3] = []   # the left foot all through the animation, from one time under the body to the next: x = how
									  # far to its next place (0..1), y = m over the floor, z = rad the toes point down
var _clip_bones := []        # [[bone, its rotation track], ...] of the back, the arms and the head


func _init(p: Node3D, hand: String) -> void:
	super(p, hand)
	# The ankles as far apart as these people stand (TipsyBody's stance has them 11 cm apart: the feet looked glued together
	# getting out, standing and lying down. owner 2026-12-26).
	Models.pose(p, 0.0)
	var bones: Array = p.get_meta("bones")
	for h: String in ["L", "R"]:
		var a := (bones[sk.find_bone("Foot." + h)] as Transform3D).origin
		_ankle[h] = Vector3(signf(a.x) * maxf(absf(a.x), STANCE), a.y, a.z)
	_read_clip()


## The animation's feet, and which of its tracks turn the upper body.
func _read_clip() -> void:
	const N := 48
	var ap := person.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_clip = ap.get_animation("Walk")
	var tracks := {}
	for i in _clip.get_track_count():
		var b := sk.find_bone(str(_clip.track_get_path(i).get_concatenated_subnames()))
		if b < 0:
			continue
		if _clip.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			tracks[Vector2i(b, 1)] = i
			var up := b
			while up >= 0 and sk.get_bone_name(up) != "Hips":
				up = sk.get_bone_parent(up)
			if up >= 0:
				_clip_bones.append([b, i])
		elif _clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
			tracks[Vector2i(b, 0)] = i
	var to_person := Models._local_xform(sk, person)
	var foot := sk.find_bone("Foot.L")
	var rest := (_rest[foot] as Transform3D).basis.orthonormalized()
	var raw: Array[Vector3] = []
	for j in N + 1:
		var at := fposmod(OVER + float(j) / N, 1.0) * _clip.length
		var g := Transform3D.IDENTITY
		var b := foot
		while b >= 0:
			var x := _neutral[b]
			if tracks.has(Vector2i(b, 1)):
				x.basis = Basis(_clip.rotation_track_interpolate(tracks[Vector2i(b, 1)], at)).scaled_local(x.basis.get_scale())
			if tracks.has(Vector2i(b, 0)):
				x.origin = _clip.position_track_interpolate(tracks[Vector2i(b, 0)], at)
			g = x * g
			b = sk.get_bone_parent(b)
		var toes := g.basis.orthonormalized() * rest.inverse() * Vector3.BACK
		var here := to_person * g.origin
		raw.append(Vector3(-here.z + 2.0 * STEP_CLIP * j / N, here.y, atan2(-toes.y, toes.z)))
	for v in raw:
		_clip_foot.append(Vector3((v.x - raw[0].x) / (raw[N].x - raw[0].x), maxf(v.y - raw[0].y, 0.0), v.z - raw[0].z))


## Out of the car, the door shut; the next moves go on from the returned moment (then afoot_till()).
func get_out() -> float:
	sit_out(0.0, Vector2.ZERO, 180.0, {"then": "stay", "till": 60.0, "wide": DOOR_WIDE, "catch": DOOR_WIDE, "hop": _hop_out})
	marks["shut"] = leaving
	_tempo(0.0, [])          # (from here on in plain seconds)
	return leaving


## The length of a thigh, a shin and the ankle's height, at size 1.
func leg_sizes() -> Vector3:
	var bones: Array = person.get_meta("bones")
	var p: Array[Vector3] = []
	for b: String in ["UpperLeg.L", "LowerLeg.L", "Foot.L"]:
		p.append((bones[sk.find_bone(b)] as Transform3D).origin)
	return Vector3(p[0].distance_to(p[1]), p[1].distance_to(p[2]), p[2].y)


## A hand flat on what they sit on (car space x, m over the pad, z), the fingers towards `way`.
func palm_on(p: Vector3, way: Vector3) -> Array:
	var out := -to_taxi
	var world: Vector3 = (origin.call(0.0) as Vector3) + out * p.x - to_front * (p.z + SHIFT) + Vector3.UP * (p.y + 0.025)
	return [world, out * way.x - to_front * way.z + Vector3.UP * way.y, Vector3.DOWN, "flat"]


## Out of the seat (owner 2026-12-26): round on its edge, the legs over the sill one by one and hanging, knees bent, the left
## hand on the edge beside them; a push off it and down onto the pad. From `o`; returns when they stand.
func _hop_out(o: float, size1: float, size_mid: float) -> float:
	var leg := leg_sizes()
	var up := _sit_y(size1)
	var hang := up + (hip_h - leg.y * 0.97 - leg.z) * size1        # the soles over the pad ...
	var ahead := leg.x * 0.97 * size1                              # ... and that far out from the hips
	var gap := Vector2(float(fit.gap_x), float(fit.gap_z))
	grips["edge_seat"] = func() -> Array:
		return palm_on(Vector3(PERCH.x + 0.02, up + (hip_h - 0.07) * size1, PERCH.y - SHIFT + 0.27 * size1), Vector3(1.0, -0.25, 0.1))
	key(o + 0.6, at(PERCH.x - 0.1, PERCH.y, {"th": 140.0, "f": 0.12, "hy": 0.2, "size": size_mid, "sy": _sit_y(size_mid)}))
	step(o + 0.85, "N", 0.6, at(PERCH.x + ahead, PERCH.y, {"dy": hang, "th": 175.0}))
	key(o + 1.15, at(PERCH.x, PERCH.y, {"th": 180.0, "f": 0.12, "size": size1, "sy": up}))
	step(o + 1.45, "F", 0.6, at(PERCH.x + ahead, PERCH.y, {"dy": hang, "th": 180.0}))
	grab("N", o + 0.95, "edge_seat", 1.0, 0.5)
	grab("F", o + 1.0, "lapF", 1.0, 0.5)
	key(o + 1.5, {"held": 0.0, "ahead": ahead, "lift": hang, "tip": 0.0})
	key(o + 1.7, {"held": 1.0, "tip": 0.3, "split": 0.0})
	# The push: a lean over the knees, up off the hand, down with the knees giving.
	var s := o + 1.75
	down = _real(s)
	key(s, at(PERCH.x, PERCH.y, {"th": 180.0, "f": 0.12, "hy": 0.25, "seat": 1.0, "sy": up, "ahead": ahead, "lift": hang}))
	key(s + 0.28, at(PERCH.x + 0.12, PERCH.y, {"f": 0.42, "sy": up + 0.03, "ahead": ahead * 0.85, "lift": hang, "split": 0.05}))
	grab("F", s + 0.2, "lapF", 0.0, 0.35)
	grab("N", s + 0.4, "edge_seat", 0.0, 0.35)
	key(s + 0.6, at(gap.x, gap.y, {"f": 0.25, "ahead": 0.03, "lift": 0.0, "tip": 0.0, "split": 0.12}))
	for w: String in ["N", "F"]:
		step(s + 0.6, w, 0.2, at(gap.x + (0.09 if w == "N" else -0.03), gap.y, {"dy": 0.0, "th": 180.0}))
	key(s + 0.68, {"held": 1.0, "split": 0.12, "sy": -0.15 * size1})
	key(s + 0.72, {"held": 0.0, "f": 0.32})
	marks["landed"] = _real(s + 0.58)
	key(s + 0.75, {"seat": 1.0})
	key(s + 1.1, at(gap.x, gap.y, {"seat": 0.0, "sy": 0.0, "f": 0.04, "hy": 0.0, "th": 182.0}))
	key(s + 1.15, at(gap.x, gap.y, {"th": 190.0}))
	return s + 1.15


## On the pad there's room all round: anywhere clear of the open door's swing with its edge in reach.
func _shut_spot(to: Vector3) -> Array:
	var from: Vector3 = _shoulder()[0]
	var level := _level(to)
	var best := []
	var least := INF
	for i in 18:
		for j in 18:
			var p := Vector2(1.4 + 0.05 * i, 1.0 + 0.05 * j)
			var clear_by := p.distance_to(HINGE) - SWING - door_room
			if clear_by < 0.0:
				continue
			for k in 8:
				var th := 50.0 + 10.0 * k
				var off := Vector2(to.x, to.z) - (p + _way(th) * from.x + _way(th + 90.0) * from.z)
				var short := maxf(off.length() - level, 0.0)
				var cost := short * 10.0 + absf(_way(th).angle_to(off)) * 0.25 + clear_by * 0.4
				if cost < least:
					least = cost
					best = [p.x, p.y, th, short]
	return best


func _here() -> Vector2:
	return Vector2(-value_at_end("a"), -value_at_end("b") - SHIFT)


## Walks straight from where they stand to `to` (car space) and turns to `th` there, the nearer way round. Returns when they
## stand. One movement: a foot opens towards the way, they set off while still turning, whole even steps, the last turn begins in
## the last step (more than ABOUT: a turn on the spot after it).
func stroll(t: float, to: Vector2, th: float) -> float:
	const DT := 0.02
	const OPEN := 35.0       # deg: less than this they turn in the first step itself
	const TWO := 110.0       # ... and from here on it takes both feet
	const ABOUT := 100.0
	afoot_till(t)
	var from := _here()
	var long := from.distance_to(to)
	var now := value_at_end("th")
	var way := now + wrapf(rad_to_deg(atan2(from.y - to.y, from.x - to.x)) - now, -180.0, 180.0)
	var turn := way - now
	var end := way + wrapf(th - way, -180.0, 180.0)
	var about := absf(end - way) > ABOUT
	# The feet: N is the left one (the driver's door); turning to the left it opens first.
	var opens := "N" if turn > 0.0 else "F"
	var first := opens if absf(turn) > TWO else ("F" if opens == "N" else "N")
	var n := maxi(roundi(long / (STEP * _size)), 2)
	if absf(end - way) > OPEN:   # (into the last turn the foot on that side comes last: the other way round the legs cross)
		var last := "F" if end > way else "N"
		if (first if n % 2 == 1 else ("F" if first == "N" else "N")) != last:
			n += 1 if n == 2 or long / n > STEP * _size else -1
	var pace_len := long / n
	# The turn towards the way; off as soon as they half face it.
	var spin := clampf(absf(turn) / 170.0, 0.35, 0.95)
	var off := t
	key(t, spot(from, {"th": now}))
	if absf(turn) > OPEN:
		off = t + spin * (1.0 - 0.42 * clampf(60.0 / absf(turn), 0.0, 1.0))
	key(t + spin, {"th": way})
	# The way there: speed up, go on, slow down.
	var most := minf(WALK, PACES * pace_len)
	var ways: Array[Vector2] = [Vector2(off, 0.0)]     # [s, m]
	var d := 0.0
	var v := 0.0
	var at_t := off
	while d < long - 0.004 and ways.size() < 1000:
		v = move_toward(v, minf(most, sqrt((long - d) * 2.0 * 2.0) + 0.03), 2.6 * DT)
		d = minf(d + v * DT, long)
		at_t += DT
		ways.append(Vector2(at_t, d))
	ways[-1] = Vector2(ways[-1].x, long)
	for i in range(0, ways.size() - 1, 4):
		key(ways[i].x, spot(from.lerp(to, ways[i].y / long), {}))
	key(at_t, spot(to, {}))
	var walk := {"ways": ways, "step": pace_len, "n": n, "from": from, "to": to, "way": way, "first": first}
	var openers := []
	if absf(turn) > OPEN:
		openers.append([t + 0.06, 0.4, opens, now + turn * (0.6 if absf(turn) > TWO else 1.0)])
	if absf(turn) > TWO:
		openers.append([t + 0.42, 0.42, "F" if opens == "N" else "N", way])
	walk.last = way if about else end
	var close := at_t + 0.14       # the other foot comes up beside the last one
	var done := close
	if not about and absf(end - way) > 4.0:
		var begin := _when(walk, float(n) - 0.75)
		key(begin, {"th": way})
		done = maxf(begin + clampf(absf(end - way) / 130.0, 0.35, 0.9), close)
		key(done, {"th": end})
	walk.t0 = off
	walk.t1 = at_t
	_walks.append(walk)
	_afoot.append([t, done, _stroll_steps.bind(walk, t, openers, close)])
	if about:                    # three steps on the spot, the feet ending up side by side
		var out := "N" if end > way else "F"
		walk.round = [[close + 0.02, 0.4, out, lerpf(way, end, 0.55)], [close + 0.44, 0.4, "F" if out == "N" else "N", end], [close + 0.84, 0.3, out, end]]
		key(close - 0.12, {"th": way})
		key(close + 0.95, {"th": end})
		done = close + 1.05
		(_afoot[-1] as Array)[1] = done
	return done


## When they are `s` steps along the way.
func _when(walk: Dictionary, s: float) -> float:
	var ways: Array[Vector2] = walk.ways
	for w in ways:
		if w.y >= s * float(walk.step):
			return w.x
	return ways[-1].x


## ... and how many steps along they are at `t`.
func _paces(walk: Dictionary, t: float) -> float:
	var ways: Array[Vector2] = walk.ways
	var i := clampi(floori((t - ways[0].x) / 0.02), 0, ways.size() - 2)
	return lerpf(ways[i].y, ways[i + 1].y, clampf((t - ways[i].x) / 0.02, 0.0, 1.0)) / float(walk.step)


## The feet's places along a stroll, from wherever they are when it begins (called by ready()).
func _stroll_steps(walk: Dictionary, t: float, openers: Array, close: float) -> void:
	_steps = _steps.filter(func(s: Dictionary) -> bool: return not s.has("arc") or float(s.t) - float(s.dur) < t - 0.05)
	var put := func(at_s: float, dur: float, side: String, p: Vector2, th: float) -> void:
		var free := at_s - dur       # (not off again before it is down from its last step)
		for done: Dictionary in _steps:
			if done.side == side:
				free = maxf(free, float(done.t) + 0.02)
		at_s = maxf(at_s, free + 0.2)
		_steps.append({"t": at_s, "side": side, "dur": at_s - free, "at": spot(p, {"dy": 0.0, "th": th, "way": 0.0})})
	var from: Vector2 = walk.from
	var to: Vector2 = walk.to
	var n: int = walk.n
	for o: Array in openers:
		put.call(float(o[0]) + float(o[1]), o[1], o[2], from, o[3])
	var side: String = walk.first
	for i in range(1, n + 1):
		var lands := _when(walk, i - 0.42)
		var leaves := maxf(_when(walk, i - 1.4), float(walk.t0) - 0.05)
		put.call(lands, lands - leaves, side, from.lerp(to, float(i) / n), lerpf(walk.way, walk.last, 0.5) if i == n else float(walk.way))
		side = "F" if side == "N" else "N"
	put.call(close, close - _when(walk, n - 0.4), side, to, walk.last)
	if absf(float(walk.last) - float(walk.way)) > 40.0:   # (the foot they turned on, last)
		put.call(close + 0.4, 0.34, "F" if side == "N" else "N", to, walk.last)
	for o: Array in walk.get("round", []):
		put.call(float(o[0]) + float(o[1]), o[1], o[2], to, o[3])
	_steps.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.t) < float(y.t))


## [the stroll at `t`, how many steps along, how much of the animation there is], or [].
func _strolling(t: float) -> Array:
	for w: Dictionary in _walks:
		if t > float(w.t0) and t < float(w.t1):
			var s := _paces(w, t)
			var k := smoothstep(0.0, 0.5, s) * (1.0 - smoothstep(float(w.n) - 0.55, float(w.n) - 0.05, s))
			return [w, s, k] if k > 0.0 else []
	return []


func _walk_over(feet: Dictionary, o: Vector3, t: float) -> float:
	var on := _strolling(t)
	for w: String in _hands:   # (the arms swing as in the animation, unless a hand is on something)
		own_arm[w] = 1.0 if on.is_empty() else maxf(1.0 - float(on[2]), smoothstep(0.0, 0.3, float(_grip(w, t).weight)))
	if on.is_empty():
		return 0.0
	var walk: Dictionary = on[0]
	var s: float = on[1]
	var k: float = on[2]
	var small := minf(float(walk.step) / (STEP_CLIP * _size), 1.0)
	for w: String in ["N", "F"]:
		var odd := w == str(walk.first)       # (its places are 1, 3, 5 ... steps along; the other's 0, 2, 4 ...)
		var u := (s + (1.0 if odd else 0.0)) * 0.5
		var i := floorf(u)
		var foot := _in_clip(u - i)
		var along := (2.0 * (i + foot.x) - (1.0 if odd else 0.0)) / float(walk.n)
		var place := _spot(o, spot((walk.from as Vector2).lerp(walk.to, along), {"dy": 0.0, "way": 0.0}))
		place.y += foot.y * lerpf(0.4, 1.0, small) * _size
		var was: Array = feet[side_of(w)]
		feet[side_of(w)] = [(was[0] as Vector3).lerp(place, k), was[1], lerpf(was[2], foot.z * small, k)]
	return k


func _in_clip(u: float) -> Vector3:
	var x := clampf(u, 0.0, 1.0) * (_clip_foot.size() - 1)
	var i := mini(int(x), _clip_foot.size() - 2)
	return _clip_foot[i].lerp(_clip_foot[i + 1], x - i)


func _carry_on(t: float, k: float) -> void:
	var on := _strolling(t)
	if on.is_empty():
		return
	var walk: Dictionary = on[0]
	var left_first := side_of(walk.first) == "L"
	var at := fposmod(OVER + (float(on[1]) + (1.0 if left_first else 0.0)) * 0.5, 1.0) * _clip.length
	for b: Array in _clip_bones:
		sk.set_bone_pose_rotation(b[0], sk.get_bone_pose_rotation(b[0]).slerp(_clip.rotation_track_interpolate(b[1], at), k))


## A place in car space, for key() and step().
static func spot(p: Vector2, more := {}) -> Dictionary:
	return at(p.x, p.y + SHIFT, more)


## The origin's height above the pad, sitting on something `h` m high.
func on_top(h: float) -> float:
	return h + 0.07 * _size - hip_h * _size


## On foot from the car until `t` (once everything on foot is written).
func afoot_till(t: float) -> void:
	(_afoot[-1] as Array)[1] = _real(t)
