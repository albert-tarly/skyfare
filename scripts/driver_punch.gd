extends RefCounted
## The driver's punch at the top panel (owner 2026-12-24): the elbow comes up, bent, the fist above the shoulder, a little in
## front of the head and never behind it (a flick back past the head looked wrong), the arm nearly level; from there the fist shoots up and the elbow straightens. No stop on
## the way: one sweep that gains speed right up to the panel (owner). One motion for the mirror's
## driver and the studio (tools/render_punch.gd). Works from the shoulder in the person's own space (faces -Z, their right +X).

const HIT := 0.5           # s: the knuckles land, at top speed
const SPEED_UP := 2.0      # the way covered grows as time to this power: 2 = the speed grows evenly from nothing
const DOWN := 0.85         # the arm starts back
const LEN := 1.35
## Meanwhile they throw themselves back, furious (owner 2026-12-25: 20-30 deg; upright, the face right at the mirror dwarfed the
## fist). The panel stays where it is, so the fist comes forward to it.
const LEAN := 10.0         # deg at the hips and up the back
const LOOK_UP := 18.0      # deg the head goes up on top of that, to the panel (owner: not turned to the mirror)
const LEAN_IN := 0.42      # s
## From the shoulder, in arm lengths (shoulder to wrist, stretched): the wrist, and the side the elbow points to.
const WRIST_COCK := Vector3(0.24, 0.36, -0.3)
const WRIST_HIT := Vector3(0.1, 0.95, -0.24)
const ELBOW_COCK := Vector3(1.0, -0.3, -0.15)     # (picked so the elbow climbs steadily: others stalled or whipped round here)
const ELBOW_HIT := Vector3(1.0, -0.3, -0.4)
const PRONATE := 0.6       # rad the palm turns from facing the head towards the front

var cock_at := WRIST_COCK      # (the mirror brings both lower: its panel is nearer than a stretched arm)
var hit_at := WRIST_HIT
var spot := Vector3.INF        # the wrist at the hit (person space), fixed by aim() before the lean
var person: Node3D
var sk: Skeleton3D
var ik: SkeletonModifier3D
var aim: HandAim
var target := Node3D.new()
var pole := Node3D.new()
var stretch := 0.0             # the last pose: how straight the arm is (1 = all of it)
var _elbow := Vector3.ZERO
const FIST := [1.6, 1.45, 0.4]   # rad: the fingers' three joints
const PALM_IN := 0.14             # the knuckles this share of the palm nearer the wrist
const THUMB_OVER := 0.018         # m: the thumb's bone in front of the fingers' bones
const THUMB_BALL := 0.6

var _fist := {}                   # bone index -> its rotation in the fist
var _short := {}                  # knuckle bone -> how far it's drawn in
var _neutral: Basis
var _u: float              # upper arm, forearm: lengths in the person's space
var _f: float


func _init(p: Node3D) -> void:
	person = p
	sk = Models._skeleton(p)
	p.add_child(target)
	p.add_child(pole)
	ik = Models.arm_ik(p, "R", target, pole)
	aim = HandAim.new()    # (after the arm IK)
	sk.add_child(aim)
	var neutral: Array = p.get_meta("neutral_globals", [])
	if neutral.is_empty():
		neutral = Models._globals(sk, Models.neutral(p), {})
		p.set_meta("neutral_globals", neutral)
	_neutral = (neutral[sk.find_bone("Wrist.R")] as Transform3D).basis
	_u = _at("UpperArm.R").distance_to(_at("LowerArm.R"))
	_f = _at("LowerArm.R").distance_to(_at("Wrist.R"))


func _at(bone: String) -> Vector3:
	return person.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin)


## The arm's length, shoulder to wrist (person space).
func reach() -> float:
	return _u + _f


## Where the wrist is at the hit (person space): the panel goes a hand above it.
func hit_spot() -> Vector3:
	return _at("UpperArm.R") + hit_at * (_u + _f)


## Fixes that spot: call it upright, before the first pose().
func aim_now() -> void:
	spot = hit_spot()


## 0..1: how far back (and how furious) at t.
static func lean(t: float) -> float:
	return smoothstep(0.0, LEAN_IN, t) * (1.0 - smoothstep(DOWN, LEN, t)) if t > 0.0 else 0.0


## The turns for Models.pose's `extra`: back at the hips, the face up to the panel they hit.
static func turns(w: float) -> Dictionary:
	var a := deg_to_rad(LEAN) * w
	return {"Hips": Basis(Vector3.RIGHT, -a * 0.6), "Abdomen": Basis(Vector3.RIGHT, -a * 0.2), "Chest": Basis(Vector3.RIGHT, -a * 0.2),
		"Neck": Basis(Vector3.RIGHT, -deg_to_rad(LOOK_UP) * 0.4 * w), "Head": Basis(Vector3.RIGHT, -deg_to_rad(LOOK_UP) * 0.6 * w)}


func elbow() -> Vector3:
	return _elbow


## The furious face of the blow. In the game Talker mixes it with what they are saying.
func _fury(w: float) -> void:
	person.set_meta("fury", w)
	if not person.has_meta("talker"):
		Mouth.set_shape(person, {"angry": w, "brows": w})


## Call every frame, after Models.pose(); t = s since the start. False once it's over.
func pose(t: float) -> bool:
	if t < 0.0 or t >= LEN:
		ik.influence = 0.0
		_fury(0.0)
		_hand(Vector3.UP, Vector3.FORWARD, 0.0)
		return false
	var arm := _u + _f
	var from := _at("UpperArm.R")
	var rest := _at("Wrist.R") - from
	var cock := cock_at * arm
	var hit := spot - from if spot.is_finite() else hit_at * arm
	_fury(lean(t))
	# One curve from the lap past the raised fist to the panel, by the share of the way covered.
	var first := (cock - rest).length()
	var k := first / (first + (hit - cock).length())
	var s := pow(clampf(t / HIT, 0.0, 1.0), SPEED_UP)
	var v0 := (cock - rest) / k
	var v2 := (hit - cock) / (1.0 - k)
	var v1 := v0 * (1.0 - k) + v2 * k
	var w := _curve(rest, v0, cock, v1, s / k, k) if s < k else _curve(cock, v1, hit, v2, (s - k) / (1.0 - k), 1.0 - k)
	var up := smoothstep(0.0, k, s)
	var go := smoothstep(k, 1.0, s)
	if t > HIT:
		w += Vector3(0.0, -0.07, 0.0) * arm * sin(clampf((t - HIT) / 0.14, 0.0, 1.0) * PI)
	var back := smoothstep(DOWN, LEN, t)
	w = w.lerp(rest, back) + Vector3(0.1, 0.0, -0.1) * arm * sin(back * PI)
	var side := ELBOW_COCK.lerp(ELBOW_HIT, go).lerp(Vector3(0.5, -0.8, 0.1), maxf(1.0 - up, back)).normalized()
	# The elbow's place, for the forearm's direction.
	var d := clampf(w.length(), 0.05, arm * 0.995)
	w = w.normalized() * d
	var n := w / d
	var a := (_u * _u - _f * _f + d * d) / (2.0 * d)
	var out := (side - n * n.dot(side)).normalized()
	var elbow := n * a + out * sqrt(maxf(_u * _u - a * a, 0.0))
	_elbow = from + elbow
	stretch = d / arm
	target.position = from + w
	pole.position = from + elbow + out * arm
	var on := smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(LEN - 0.12, LEN, t))
	ik.influence = on
	var fore := (w - elbow).normalized()
	var inward := fore.cross(elbow).normalized()       # across the bend, to the head's side
	if inward.x > 0.0:
		inward = -inward
	_hand(fore.lerp(Vector3.UP, 0.7 * go * (1.0 - back)).normalized(), inward.rotated(fore, -PRONATE), on)
	return true


## From a to b, leaving at speed va and arriving at vb (per whole way; the piece is `span` of it), x = 0..1.
func _curve(a: Vector3, va: Vector3, b: Vector3, vb: Vector3, x: float, span: float) -> Vector3:
	var x2 := x * x
	var x3 := x2 * x
	return a * (2.0 * x3 - 3.0 * x2 + 1.0) + va * span * (x3 - 2.0 * x2 + x) + b * (3.0 * x2 - 2.0 * x3) + vb * span * (x3 - x2)


func _hand(fingers: Vector3, palm: Vector3, w: float) -> void:
	if _fist.is_empty():
		_make_fist()
	for b: int in _fist:
		aim.curls[b] = [_fist[b], w]
	for b: int in _short:
		aim.pulls[b] = (_short[b] as Vector3) * w
	var to_sk := sk.global_basis.orthonormalized().inverse() * person.global_basis.orthonormalized()
	aim.aims[sk.find_bone("Wrist.R")] = [HandAim.hand_basis(person, _neutral, "R", to_sk * fingers, to_sk * palm), w]


## A tight fist for this body's hand (owner 2026-12-25: it looked like an open hand with curled fingers): the fingers rolled into
## the palm, the knuckles drawn in towards the wrist (this rig's palm is long), the thumb folded across the fingers.
func _make_fist() -> void:
	var at := {}   # bone name -> where it is, in the wrist's space
	for f: String in PaxActing.FINGERS:
		var g := Transform3D.IDENTITY
		for i: int in [1, 2, 3, 4]:
			var b := sk.find_bone("%s%d.R" % [f, i])
			var rest := sk.get_bone_rest(b)
			if i == 2:
				_short[b] = -rest.origin * PALM_IN
			if i > 1:
				_fist[b] = rest.basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, -float(FIST[i - 2]))
			g = g * Transform3D(Basis(_fist.get(b, rest.basis.get_rotation_quaternion())), rest.origin + (_short.get(b, Vector3.ZERO) as Vector3))
			at["%s%d" % [f, i]] = g
	var palm := -(at["Middle1"] as Transform3D).basis.z.normalized()
	# The thumb's three pieces, each turned to its spot in front of the fingers.
	var over := func(a: String, b: String, share: float) -> Vector3:
		return (at[a] as Transform3D).origin.lerp((at[b] as Transform3D).origin, share) + palm * THUMB_OVER
	var goals: Array[Vector3] = [over.call("Index4", "Index1", 0.35), over.call("Index3", "Index4", 0.8), over.call("Ring3", "Ring4", 0.6)]
	var t := Transform3D.IDENTITY
	for i in 3:
		var b := sk.find_bone("Thumb%d.R" % (i + 1))
		var rest := sk.get_bone_rest(b)
		var here := t * Transform3D(Basis(rest.basis.get_rotation_quaternion()), rest.origin)
		var turn := Quaternion(here.basis.y.normalized(), (goals[i] - here.origin).normalized())
		if i == 0:   # (the ball of the thumb only leans in)
			turn = Quaternion.IDENTITY.slerp(turn, THUMB_BALL)
		here.basis = Basis(turn) * here.basis
		_fist[b] = (t.basis.inverse() * here.basis).get_rotation_quaternion()
		t = here
