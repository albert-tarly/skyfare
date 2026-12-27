class_name Gait
extends RefCounted
## Footsteps worked out from the way a body goes (TipsyBody.on_feet; owner 2026-12-24: steps written by hand for one
## distance and one body crossed, lagged behind the hips and pulled them to the floor as soon as anything else changed).
## A score only says where the body is and which way it faces; here every foot gets its landings: ahead of the body as far
## as it moves on during that foot's stand, the foot on the side they go to first, never across the other one, a turn in
## small pieces with the toes opening first; none while they stand, and both feet under them again when they stop.
## PURE: places are Vector2(a, b) and headings rad as in TipsyBody (0 = `a`, + towards `b`); "N" is the foot on the + side.

const SLOW := 0.46           # s a foot is in the air, pottering ...
const FAST := 0.37           # ... and walking briskly (owner 2026-12-24: many short quick steps looked unnatural; now few and long)
const REST := 0.06           # s between one foot landing and the other leaving
const APART := 0.12          # m between the ankles, across, at least, wherever a foot lands
const STRIDE := 0.54         # m from one foot to the other along the way they face, at most
const SPREAD := 0.42         # ... and across it
const TOE_OUT := 0.95        # rad a foot may turn out from the other one ...
const TOE_IN := 0.3          # ... and in
const LATE := 0.8            # s after the end to bring the feet together
const WORTH := 0.17          # m (or rad x 0.16) a foot must be off its place for a step on the way ...
const WORTH_END := 0.07     # ... and once they stand
const PIVOT := 0.5           # rad the body turns over a standing foot before that foot swivels along ...
const PIVOT_MOST := 0.75     # ... and how far it does, at most
const TICK := 1.0 / 60.0


static func side_way(h: float) -> Vector2:
	return Vector2(-sin(h), cos(h))


## The heading of a foot that landed at `th`, with the body turned to `h` over it: it swivels on the spot, as people's do,
## instead of a new little step for every few degrees.
static func swivel(th: float, h: float) -> float:
	var d := wrapf(h - th, -PI, PI)
	var x := maxf(absf(d) - PIVOT, 0.0)
	return th + signf(d) * minf(x * x / (x + 0.12), PIVOT_MOST)


static func _sg(side: String) -> float:
	return 1.0 if side == "N" else -1.0


## `body`: t -> [Vector2 place, heading]. `feet`: {"N": [ankle, heading], "F": ...} at `t0`. `half`: m from the middle
## to an ankle standing, `ahead`: the ankles that far ahead of the body's place, `pace`: how much slower the feet are,
## `size`: leg length, 1 = a man's, `apart`: m between the ankles, at least, `stride`: STRIDE.
## -> [{t: lands, side, dur, ankle, th, arc: how far out it swings round the other foot}, ...]
static func plan(body: Callable, feet: Dictionary, t0: float, t1: float, half: float, ahead: float, pace := 1.0, size := 1.0, apart := APART, stride := STRIDE) -> Array:
	var out := []
	var now := feet.duplicate(true)
	half = maxf(half, apart * 0.5 + 0.005)
	var last := ""
	var t := t0
	while t < t1 + LATE:
		var here: Array = body.call(t)
		var soon: Array = body.call(t + 0.3)
		var v := (here[0] as Vector2).distance_to(soon[0]) / 0.3 + absf(float(soon[1]) - float(here[1])) * 0.12
		var dur := lerpf(SLOW, FAST, clampf((v - 0.25) / 0.7, 0.0, 1.0)) * pace
		var land: Array = body.call(t + dur)
		var later: Array = body.call(t + dur * 2.0)
		var stops := (land[0] as Vector2).distance_to(later[0]) < 0.03 and absf(float(land[1]) - float(later[1])) < 0.08
		var aim: Array = land if stops else body.call(t + dur * 1.8)
		var best := ""
		var most := 0.0
		var feet_now := {}
		for side: String in ["N", "F"]:
			feet_now[side] = [now[side][0], swivel(float(now[side][1]), float(here[1]))]
		var to := {}
		for side: String in ["N", "F"]:
			var by_it: Array = now["F" if side == "N" else "N"]
			var other: Array = [by_it[0], swivel(float(by_it[1]), float(land[1]))]
			to[side] = _landing(side, aim, other, half, ahead, size, apart, stride)
			var gain := _off(feet_now[side], to[side])
			if side == last:   # (one, then the other, unless the other has nowhere to go)
				gain *= 0.45
			if gain > most:
				most = gain
				best = side
		if best == "" or most < (WORTH_END if stops else WORTH):
			if t > t1:
				break
			t += TICK
			continue
		var a: Array = now[best]
		var b: Array = to[best]
		var by: Array = now["F" if best == "N" else "N"]
		out.append({"t": t + dur, "side": best, "dur": dur, "ankle": b[0], "th": b[1], "arc": _round(best, a, b, by, apart)})
		now[best] = b
		last = best
		t += dur + REST * pace
	return out


static func _off(a: Array, b: Array) -> float:
	return (a[0] as Vector2).distance_to(b[0]) + absf(float(a[1]) - float(b[1])) * 0.16


## Where foot `side` lands with the body at `aim`: under its hip, but clear of the other foot and not further from it
## than a stride.
static func _landing(side: String, aim: Array, other: Array, half: float, ahead: float, size: float, apart := APART, stride := STRIDE) -> Array:
	var sg := _sg(side)
	var h := float(aim[1])
	var th := float(other[1]) + clampf((h - float(other[1])) * sg, -TOE_IN, TOE_OUT) * sg
	var at: Vector2 = (aim[0] as Vector2) + Vector2.from_angle(h) * ahead + side_way(h) * half * sg
	# (across the way the two feet face between them)
	var mid := (th + float(other[1])) * 0.5
	var fwd := Vector2.from_angle(mid)
	var across := side_way(mid) * sg
	var d: Vector2 = at - (other[0] as Vector2)
	return [(other[0] as Vector2) + fwd * clampf(d.dot(fwd), -stride * size, stride * size)
		+ across * clampf(d.dot(across), apart, SPREAD * size), th]


## How far aside a foot swings on its way, so it goes round the other ankle and not through it.
static func _round(side: String, a: Array, b: Array, other: Array, apart := APART) -> Vector2:
	var near := Geometry2D.get_closest_point_to_segment(other[0], a[0], b[0])
	var gap := near.distance_to(other[0])
	if gap >= apart:
		return Vector2.ZERO
	return side_way((float(a[1]) + float(b[1])) * 0.5) * _sg(side) * (apart - gap)
