class_name PackMoves
extends LoadMoves
## The Tourist's backpack at the car door (Cutscenes; owner 2026-12-17: it used to jump off their shoulders). Getting in:
## the door swung wide, a step back on the long landing to have room, an arm out of one strap, the pack round the outer side (away from
## the taxi, clear of the arm it hangs on) to the front, both hands on it, swung in through the doorway bent forward, up
## again, round to the seat. Getting out: dragged across the seat by its loop, passed to the other hand, the door shut
## with the free one, put on riding down: the straps hang by their own weight (Tourist.Pack.swing) and the hand goes
## through the loop where it really hangs.

const RIDE := 1.0            # m/s: a slower ride down (they're busy)
const WIDE := 0.21           # m from the pack's middle to a hand on its side
const FRONT := Vector3(0.0, 0.84, -0.35)     # the pack's bottom edge held in front
const CARRIED := Vector3(0.36, 0.31, 0.0)    # ... hanging from a hand beside the leg (x = out to that side)
const ROUND := 0.24          # m further out than the body it swings round, at the side (the arm is in between)

var _fit: Dictionary
const HOLE := Vector3(0.0, 0.0, 0.06)        # the arm in a strap: this far off the panel, at the strap's middle
var _by := 1.0               # the side it goes round: n = the N hand's
var _arm_from := -1.0        # ... on the N arm ("ride"): where on it the strap was when it took the pack (_along())


func _init(p: Node3D, hand: String, the_pack: Tourist.Pack) -> void:
	super(p, hand, the_pack)
	_by = n
	_fit = Tourist._fit(p)
	top = Vector3(0.0, Tourist.PACK_UP - 0.02, 0.03)
	grips.merge({
		"loop": func() -> Array:
			var x := pack_xf()
			return [x * top, Vector3.DOWN, x.basis.z, "fist"],
		"sideN": _side.bind(1.0), "sideF": _side.bind(-1.0),
		"strapN": _strap.bind(1.0), "strapF": _strap.bind(-1.0),
		"backN": _elbow_back.bind(1.0), "backF": _elbow_back.bind(-1.0),
		"throughN": _through.bind(1.0), "throughF": _through.bind(-1.0),
		"topF": func() -> Array:   # by its loop, the arm across in front of them
			var x := pack_xf()
			var b := person.global_basis.orthonormalized()
			return [x * top, b * Vector3(n * 0.9, -0.35, -0.1), b * Vector3(0.0, -0.3, 1.0), "fist"],
		"openN": _in_loop.bind(-0.24), "intoN": _in_loop.bind(0.2),
		"outN": func() -> Array:   # the elbow out, the pack riding up that arm
			return _own(Vector3(n * 0.42, 1.06, -0.12), Vector3(n * 0.2, -0.5, -0.8), Vector3(-n, -0.2, 0.0), "loose"),
		"meetF": _behind.bind(-0.16), "intoF": _behind.bind(0.24),
		"outF": func() -> Array:
			return _own(Vector3(-n * 0.46, 0.98, -0.02), Vector3(-n * 0.35, -0.8, -0.4), Vector3(n, -0.2, 0.0), "loose"),
	})


## Which of the pack's straps (0 = their right) goes over hand `w`'s shoulder.
func _index(w: String) -> int:
	return 0 if (w == "N") == (n > 0.0) else 1


## The arm on its way out of (or into) a strap: the hand back beside the hip.
func _elbow_back(w: float) -> Array:
	return _own(Vector3(w * n * 0.36, 0.98, 0.14), Vector3(0.0, -1.0, 0.1), Vector3(-w * n, 0.0, 0.0), "loose")


## ... forward, the pack swinging round outside it.
func _through(w: float) -> Array:
	return _own(Vector3(w * n * 0.3, 1.02, -0.3), Vector3(0.0, -0.4, -1.0), Vector3(-w * n, -0.3, 0.0), "loose")


## The middle of strap `i`'s loop (the pack's space).
func _hole(i: int) -> Vector3:
	return HOLE + Vector3(-Tourist.STRAP_AT if i == 0 else Tourist.STRAP_AT, Tourist.PACK_UP - 0.17, 0.0)


## The N hand at the N strap's loop, the wrist `deep` m through it (an arm goes through a strap towards its own side of the pack).
func _in_loop(deep: float) -> Array:
	var x := pack_xf()
	var b := x.basis.orthonormalized()
	var out := b * Vector3(-n, -0.12, 0.1).normalized()
	return [x * _hole(_index("N")) + out * deep, out, b * Vector3(0.0, -1.0, -0.4), "flat"]


## The F hand reaching back, the pack swung out on the other shoulder: in between it and their back, down and out through the
## strap hanging there.
func _behind(deep: float) -> Array:
	var x := pack_xf()
	var b := x.basis.orthonormalized()
	var out := b * Vector3(n * 0.8, -0.6, 0.12).normalized()
	return [x * (_hole(_index("F")) + Vector3(0.0, -0.06, 0.02)) + out * deep, out, b * Vector3(n, 0.0, 0.2), "flat"]


func _joint(bone: String, h: String) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone + h)).origin


## A spot on hand `w`'s arm (world): 0 = the shoulder, 1 the elbow, 2 the wrist, 3 the fingertips.
func _on_arm(w: String, u: float) -> Vector3:
	var h := side_of(w)
	var all := [_joint("UpperArm.", h), _joint("LowerArm.", h), _joint("Wrist.", h), _joint("Middle4.", h)]
	var i := clampi(floori(u), 0, 2)
	return (all[i] as Vector3).lerp(all[i + 1], clampf(u - i, 0.0, 1.0))


## Which spot of that arm is nearest to `at` (world).
func _along(w: String, at: Vector3) -> float:
	var best := 3.0
	var far := INF
	for k in 61:
		var d := _on_arm(w, k / 20.0).distance_to(at)
		if d < far:
			far = d
			best = k / 20.0
	return best


## A hand flat on the pack's side (`w` 1 = the N hand), the fingers round its front pocket.
func _side(w: float) -> Array:
	var x := pack_xf()
	var b := x.basis.orthonormalized()
	return [x * Vector3(w * n * WIDE, 0.16, -0.1), b * Vector3(0.0, 0.25, -1.0), b * Vector3(-w * n, 0.0, -0.1), "claw"]


## A hand on the strap in front of its shoulder.
func _strap(w: float) -> Array:
	var x := _chest_now()
	var s := -w * n   # (the rig's left is +X)
	var at: Vector3 = _fit.straps[0 if s < 0.0 else 1][7]
	var b := x.basis.orthonormalized()
	return [x * (at + Vector3(s * 0.005, 0.0, 0.03)), b * Vector3(-s * 0.75, 0.65, 0.1), b * Vector3(-s * 0.15, 0.1, -1.0), "fist"]


func _chest_now() -> Transform3D:
	return Tourist.chest_xf(person, sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Chest")))


## Where the pack is (world): on the back ("pk" 0), round the `_by` side to the front (1), held there at px py pz (from
## FRONT), turned by "pr" and tipped by "pt" (rad). "ride" 1 = hanging on the N arm by that strap instead, "up" 0..1 = from
## where the arm came through it to the shoulder, so the arm stays in the strap whatever they both do.
func pack_xf() -> Transform3D:
	var back := person.global_transform.affine_inverse() * _chest_now() * Transform3D(Basis.IDENTITY, _fit.place)
	back = back.orthonormalized()
	var k := value("pk", _time)
	var held := Basis(Vector3.UP, value("pr", _time)) * Basis(Vector3.RIGHT, value("pt", _time))
	var front := Transform3D(held, FRONT + Vector3(value("px", _time), value("py", _time), value("pz", _time)))
	var round_by := Basis(Vector3.UP, _by * PI * k)
	var at := round_by * back.origin
	var bulge := sin(PI * k)
	at += (at * Vector3(1, 0, 1)).normalized() * ROUND * bulge - Vector3.UP * 0.08 * bulge
	var on := smoothstep(0.35, 1.0, k)
	var turn := (round_by * back.basis).get_rotation_quaternion().slerp(front.basis.get_rotation_quaternion(), on)
	var xf := Transform3D(Basis(turn), at.lerp(front.origin, on))
	var arm := value("ride", _time)
	if arm > 0.001:
		var i := _index("N")
		if _arm_from < 0.0:
			_arm_from = _along("N", person.global_transform * (xf * _hole(i)))
		var spot := person.global_transform.affine_inverse() * _on_arm("N", lerpf(_arm_from, 0.1, value("up", _time)))
		var hung := Transform3D(held, spot - held * _hole(i))
		xf = Transform3D(Basis(turn.slerp(held.get_rotation_quaternion(), arm)), xf.origin.lerp(hung.origin, arm))
	return person.global_transform * xf


func _dressed() -> void:
	_draw_straps()


## The straps where they are: round a shoulder ("w."), sliding along an arm ("k.", at "a." = 0 its shoulder, 1 the elbow,
## 2 the wrist), or hanging loose.
func _draw_straps() -> void:
	var chest := _chest_now()
	var worn := [null, null]
	var on := [0.0, 0.0]
	var at := [Vector3.ZERO, Vector3.ZERO]
	var hooked := [0.0, 0.0]
	for w: String in ["N", "F"]:
		var i := _index(w)
		var mine: Array[Vector3] = []
		for p: Vector3 in _fit.straps[i]:
			mine.append(chest * p)
		worn[i] = mine
		on[i] = clampf(value("w" + w, _time), 0.0, 1.0)
		hooked[i] = clampf(value("k" + w, _time), 0.0, 1.0)
		var along := value("a" + w, _time)
		if along < 0.0:   # (wherever the arm goes through it)
			along = _along(w, pack.global_transform * _hole(i))
		at[i] = _on_arm(w, along) + (Vector3.UP * 0.5 + pack.global_basis.z.normalized() * 0.8).normalized() * 0.05
	(pack as Tourist.Pack).swing(worn, on, at, hooked, person.get_process_delta_time(), chest * Transform3D(Basis.IDENTITY, _fit.neck))


## On the back, whatever the body does.
func wear() -> void:
	pack.global_transform = _chest_now() * Transform3D(Basis.IDENTITY, _fit.place)
	(pack as Tourist.Pack).worn(Tourist.worn_straps(person))


# ---------------------------------------------------------------- the score

## `o` = the hand goes to the handle; `out_th` = the heading they sit down from.
func stow(o: float, out_th: float) -> void:
	_by = -n
	key(o - 1.0, {"on": 1.0, "door": 0.0, "pk": 0.0, "wN": 1.0, "wF": 1.0, "kN": 0.0, "kF": 0.0, "aN": 0.1, "aF": 0.2,
		"px": 0.0, "py": 0.0, "pz": 0.0, "pt": 0.0, "pr": 0.0})
	key(o, {"on": 1.0, "a": -LAND, "b": 0.0, "th": 0.0, "f": 0.0, "s": 0.0, "sag": 0.0, "hx": 0.0, "hy": 0.0})
	key(o + 0.45, {"on": 0.0, "b": BACK_B * 0.7})
	grab("N", o - 1.0, "rail", 1.0, 0.1)
	grab("N", o + 0.02, "handle", 1.0, 0.36)
	grab("F", o - 1.0, "camera", 1.0, 0.1)
	# The door swung wide, let go as it passes; a step back out of its way.
	key(o + 0.36, {"door": 0.0, "a": -0.28, "f": 0.12, "th": 0.0})
	key(o + 1.2, {"door": WIDE_OPEN})
	step(o + 0.68, "F", 0.3, {"a": BACK_A, "b": -0.1, "dy": 0.0, "th": -8.0})
	key(o + 0.62, {"a": -0.29})
	step(o + 0.98, "N", 0.3, {"a": BACK_A, "b": 0.08, "dy": 0.0, "th": 0.0})
	key(o + 1.05, {"a": -0.29, "b": -0.02, "f": 0.0, "th": -10.0, "hy": 0.1})
	grab("N", o + 0.5, "strapN", 1.0, 0.42)
	grab("F", o + 0.6, "strapF", 1.0, 0.4)
	# The N arm out of its strap, that shoulder dropped.
	key(o + 1.1, {"s": 0.0, "wN": 1.0, "kN": 0.0, "aN": 0.1, "hx": 0.0})
	grab("N", o + 1.12, "backN", 1.0, 0.4)
	key(o + 1.45, {"s": -0.14, "wN": 0.0, "kN": 1.0, "aN": 0.8, "hx": -0.3, "hy": 0.15, "pk": 0.0})
	key(o + 1.6, {"kN": 1.0, "aN": 2.0})
	key(o + 1.68, {"kN": 0.0})
	key(o + 1.62, {"pk": 0.0})
	# Round the outer side on the other arm, caught in front with both hands.
	grab("F", o + 1.45, "throughF", 1.0, 0.38)
	key(o + 1.5, {"wF": 1.0, "kF": 0.0, "aF": 0.3, "th": -24.0})
	key(o + 1.85, {"wF": 0.0, "kF": 1.0, "aF": 1.0, "s": -0.08})
	key(o + 2.2, {"kF": 1.0, "aF": 1.9, "th": -32.0, "s": 0.0, "hx": 0.0})
	key(o + 2.4, {"kF": 0.0})
	key(o + 2.28, {"pk": 1.0, "f": 0.08, "hy": 0.3, "px": 0.0, "py": 0.0, "pz": 0.0, "pt": 0.0, "pr": 0.0, "a": -0.3, "b": -0.03})
	grab("N", o + 1.9, "sideN", 1.0, 0.38)
	grab("F", o + 2.2, "sideF", 1.0, 0.24)
	step(o + 1.95, "F", 0.26, {"a": BACK_A - 0.02, "b": -0.14, "dy": 0.0, "th": -35.0})
	step(o + 2.25, "N", 0.26, {"a": BACK_A, "b": 0.08, "dy": 0.0, "th": -10.0})
	# A swing back, then in with it through the doorway: a foot up on the landing, bent from the hips, both arms after it.
	key(o + 2.62, {"th": -38.0, "a": -0.33, "b": -0.04, "f": 0.12, "sag": 0.05, "px": -n * 0.05, "py": -0.04, "pz": 0.02, "pr": -n * 0.15, "hy": 0.2, "hx": 0.35})
	key(o + 2.92, {"th": 14.0, "a": -0.4, "b": 0.08, "f": 0.16, "px": 0.0, "py": 0.05, "pz": 0.0, "pr": 0.0})
	step(o + 3.02, "N", 0.34, {"a": -0.04, "b": 0.16, "dy": 0.0, "th": 35.0})
	step(o + 2.72, "F", 0.24, {"a": BACK_A - 0.02, "b": 0.0, "dy": 0.0, "th": 0.0})
	key(o + throw_at, {"th": 22.0, "a": -0.28, "b": 0.18, "f": 0.58, "sag": 0.06, "px": n * 0.07, "py": -0.02, "pz": -0.4, "pt": 0.0, "pr": 0.0, "hy": 0.05, "hx": 0.0})
	grab("F", o + throw_at + 0.04, "sideF", 0.0, 0.45)
	grab("N", o + throw_at + 0.02, "sideN", 0.0, 0.45)
	key(o + 3.42, {"f": 0.54, "a": -0.28, "b": 0.16, "sag": 0.05, "hy": -0.1, "th": 26.0})
	# Up, and round with the back to the seat.
	key(o + 3.9, {"f": 0.05, "a": -0.24, "b": 0.1, "sag": 0.02, "th": 54.0, "hy": 0.0})
	step(o + 4.02, "F", 0.32, {"a": -0.12, "b": -0.04, "dy": 0.0, "th": 70.0})
	key(o + 4.25, {"a": -0.12, "b": 0.04})
	step(o + 4.28, "N", 0.28, {"a": -0.04, "b": 0.02, "dy": 0.0, "th": 112.0})
	step(o + 4.5, "F", 0.26, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": out_th})
	step(o + board_time - 0.02, "N", 0.2, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": out_th})
	key(o + board_time, {"a": 0.0, "b": 0.0, "th": out_th, "f": 0.0, "sag": 0.0, "hx": 0.0, "hy": 0.0, "door": WIDE_OPEN})


## Getting out. `c` = standing on the top step, the pack in the F hand in the doorway behind it; `ride` the stairs start,
## `off` they end. The pack goes past the front into the N hand, so the F hand (the door's side) can shut the door.
func fetch(c: float, ride: float, off: float, facing: float) -> void:
	_from = c
	_by = n
	key(c - 3.0, {"pk": 1.0, "wN": 0.0, "wF": 0.0, "kN": 0.0, "kF": 0.0, "aN": 2.0, "aF": 2.0, "door": WIDE_OPEN, "on": 0.0})
	var held := CARRIED * Vector3(n, 1.0, 1.0) - FRONT   # ... in the N hand
	var ahead := {"px": -n * 0.42, "py": 0.35 - FRONT.y, "pz": -0.2 - FRONT.z, "pr": n * PI * 0.25, "pt": 0.0}
	key(c - 3.0, ahead)
	key(c, ahead)
	key(c, {"a": 0.0, "b": 0.0, "th": facing, "f": 0.0, "s": 0.0, "sag": 0.0, "hx": 0.0, "hy": 0.0})
	grab("N", c - 1.0, "edge", 1.0, 0.1)
	grab("F", c - 3.0, "loop", 1.0, 0.1)
	key(c + 0.42, {"px": 0.0, "py": held.y + 0.06, "pz": 0.0, "pr": 0.0, "th": 150.0, "hy": 0.3, "a": -0.1, "b": -0.04})
	key(c + 0.8, {"px": held.x, "py": held.y, "pz": held.z, "pr": -n * PI * 0.5, "th": 140.0, "hy": 0.1, "s": 0.04})
	step(c + 0.3, "N", 0.26, {"a": -0.1, "b": -0.04, "dy": 0.0, "th": 160.0})
	step(c + 0.58, "F", 0.26, {"a": -0.1, "b": -0.04, "dy": 0.0, "th": 135.0})
	grab("N", c + 0.12, "loop", 1.0, 0.3)
	grab("F", c + 0.46, "edge", 1.0, 0.34)
	key(c + 0.82, {"door": WIDE_OPEN})
	key(c + 1.3, {"door": 0.0, "th": 118.0, "s": -0.03, "a": -0.12, "b": 0.0})
	grab("F", c + 1.14, "edge", 0.0, 0.35)
	step(c + 1.5, "N", 0.26, {"a": -LAND, "b": 0.0, "dy": 0.0, "th": 165.0})
	step(c + 1.76, "F", 0.26, {"a": -LAND, "b": 0.0, "dy": 0.0, "th": 180.0})
	step(c + close_time, "N", 0.18, {"a": -LAND, "b": 0.0, "dy": 0.0, "th": 180.0})
	key(c + close_time - 0.05, {"th": 180.0, "s": 0.04, "a": -LAND, "b": 0.0, "hy": 0.0})
	var r := ride
	key(c + 0.9, {"on": 0.0})   # (from here places are along the stairs)
	key(c + 1.4, {"on": 1.0})
	key(r - 0.1, {"px": held.x, "py": held.y, "pz": held.z, "pr": -n * PI * 0.5})
	# Up beside them, the F hand over to its loop; the N hand lets go, draws back, and goes forward through the strap that
	# hangs open there.
	var by_side := {"px": n * 0.2, "py": 0.08, "pz": 0.21, "pr": -n * PI * 0.42, "pt": 0.0}
	key(r + 0.5, by_side)
	key(r + 0.5, {"hy": 0.35, "hx": -0.35, "s": 0.04, "f": 0.04})
	grab("F", r + 0.2, "topF", 1.0, 0.4)
	grab("N", r + 0.62, "openN", 1.0, 0.36)
	grab("N", r + 1.02, "intoN", 1.0, 0.36)
	key(r + 1.4, by_side)
	key(r + 1.04, {"kN": 0.0, "aN": -1.0, "pk": 1.0, "wN": 0.0})
	key(r + 1.2, {"kN": 1.0, "hx": -0.35, "hy": 0.35})
	# The pack up that arm to the shoulder and round onto the back.
	key(r + 1.3, {"ride": 0.0, "up": 0.0})
	key(r + 1.56, {"ride": 1.0, "up": 0.12, "pk": 1.0})
	key(r + 1.6, {"pk": 0.0})
	grab("N", r + 1.4, "outN", 1.0, 0.4)
	key(r + 1.7, {"pr": -n * PI * 0.62, "up": 0.6, "hx": -0.2, "s": 0.1})
	grab("F", r + 1.56, "backF", 1.0, 0.4)
	key(r + 2.0, {"pr": -n * PI * 0.8, "up": 1.0, "ride": 1.0, "kN": 1.0, "wN": 0.0, "hy": 0.15})
	key(r + 2.2, {"s": 0.08, "f": 0.1, "aF": 2.95, "kF": 0.0, "wF": 0.0})
	grab("N", r + 2.06, "strapN", 1.0, 0.38)
	# The other side of it still swung out behind: the F hand back into the gap, down and out through the strap hanging there.
	grab("F", r + 2.1, "meetF", 1.0, 0.44)
	key(r + 2.2, {"hx": 0.6, "hy": 0.3})
	grab("F", r + 2.46, "intoF", 1.0, 0.32)
	key(r + 2.24, {"kF": 0.0, "aF": -1.0})
	key(r + 2.4, {"kF": 1.0, "aF": -1.0, "pr": -n * PI * 0.76})
	key(r + 2.6, {"hx": 0.6, "hy": 0.3})
	# That arm out, the pack swings in against the back, the strap up to the shoulder.
	grab("F", r + 2.74, "outF", 1.0, 0.3)
	key(r + 2.66, {"pr": -n * PI * 0.78, "ride": 1.0, "kN": 1.0, "wN": 0.0, "aF": 1.7})
	key(r + 3.0, {"pr": -n * PI, "ride": 0.0, "kN": 0.0, "wN": 1.0, "kF": 1.0, "aF": 0.4, "wF": 0.0, "s": -0.06})
	key(r + 3.14, {"kF": 0.0, "aF": 0.1, "wF": 1.0})
	grab("F", r + 2.94, "strapF", 1.0, 0.36)
	# A hitch to settle it.
	key(r + 3.3, {"sag": 0.06, "f": 0.12, "hx": 0.0, "hy": 0.05})
	key(r + 3.46, {"sag": 0.0, "f": -0.02, "s": 0.0})
	key(maxf(off, r + 3.64), {"sag": 0.0, "f": 0.0, "hy": 0.0, "on": 1.0})
