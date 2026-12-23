class_name BagMoves
extends LoadMoves
## The Shady's sports bag at the car door (Cutscenes; owner 2026-12-17: it used to glide from the hand onto the seat).
## Getting in: the door swung wide, the bag swung round to the front, the free hand under its far end, in through the
## doorway end first, bent forward, a shove along the seat. Getting out: dragged to the doorway by its handles, passed
## to the other hand, the door shut with the free one, down the stairs with it, glancing about.
## The bag's long side is its local X; it hangs from its handles at `top`.

const CARRY := Vector3(0.37, 0.76, 0.0)   # the handles in a hand beside the leg (x = out to that side)
const SIDE := 0.2                        # m from the bag's middle to a hand on its side

var _off := Vector3.ZERO     # where they really had it when this began, from CARRY (fades away)
var _off_from := INF


func _init(p: Node3D, hand: String, the_pack: Node3D) -> void:
	super(p, hand, the_pack)
	board_time = APPROACH + 4.24
	throw_at = APPROACH + 2.55
	fly_time = 0.6
	settle = 0.01
	top = Vector3(0.0, PaxProps.carry_top("bag") - 0.02, 0.0)
	grips.merge({
		"topN": _on_top.bind(1.0), "topF": _on_top.bind(-1.0), "loop": _on_top.bind(-1.0),
		"behindF": func() -> Array:   # low on the near end, pushing
			var x := pack_xf()
			var b := x.basis.orthonormalized()
			return [x * Vector3(-PaxProps.BAG_SIZE.x * 0.5 - 0.02, 0.16, -n * 0.06), b * Vector3(0.1, 0.5, n * 0.85), b.x, "flat"],
		"underN": func() -> Array:
			var x := pack_xf()
			var b := x.basis.orthonormalized()
			return [x * Vector3(0.1, 0.1, n * SIDE), b * Vector3(1.0, 0.1, 0.0), b * Vector3(0.0, 0.25, -n), "claw"],
	})


## A hand round the handles.
func _on_top(w: float) -> Array:
	var x := pack_xf()
	return [x * top, x.basis * Vector3(0.0, -1.0, 0.0), x.basis * Vector3(0.0, 0.0, -w * n), "fist"]


## The bag as the stairs scene had it (world), at `t`.
func taken_over(t: float, held: Transform3D) -> void:
	var was := person.global_transform.affine_inverse() * (held * top)
	_off = was - CARRY * Vector3(-n, 1.0, 1.0)
	_off_from = t


## Where the bag is (world): its handles at CARRY + "px" "py" "pz" (from the F hand's side), turned by "pr" from pointing
## the way they face, its far end up by "pt", "sz" of its size.
func pack_xf() -> Transform3D:
	var fade := 1.0 - smoothstep(0.0, 0.5, _time - _off_from) if _off_from < INF else 0.0
	var at := CARRY * Vector3(-n, 1.0, 1.0) + Vector3(value("px", _time), value("py", _time), value("pz", _time)) + _off * fade
	# (never further than the arm that holds it reaches, or it hangs in the air beside the hand: owner 2026-12-23)
	for w: String in ["F", "N"]:
		var k := value("in" + w, _time)
		if k > 0.0:
			var arm := _arm(w)
			var near := _lifted(arm, person.global_transform * at, float(_hand_len[side_of(w)]))
			at = at.lerp(person.global_transform.affine_inverse() * near, k)
	var turn := Basis(Vector3.UP, PI * 0.5 + value("pr", _time)) * Basis(Vector3.BACK, value("pt", _time))
	turn = turn.scaled(Vector3.ONE * maxf(value("sz", _time), 0.1))
	return person.global_transform * Transform3D(turn, at - turn * top)


## `to` lifted (not pulled in: the bag would be in the leg) till an arm reaches it.
func _lifted(arm: Array, to: Vector3, hand: float) -> Vector3:
	var far := (float(arm[1]) + float(arm[2])) * ARM_OUT + hand * 0.6
	var d := to - (arm[0] as Vector3)
	if d.length() <= far:
		return to
	var flat := Vector3(d.x, 0.0, d.z).limit_length(far * 0.6)
	return (arm[0] as Vector3) + flat - Vector3.UP * sqrt(far * far - flat.length_squared())


## It slides: no rocking.
func _rock(_u: float, _v: float) -> Basis:
	return Basis.IDENTITY


## In the hand, whatever the body does.
func wear() -> void:
	pack.global_transform = pack_xf()


# ---------------------------------------------------------------- the score

## `o` = the hand goes to the handle; `out_th` = the heading they sit down from.
func stow(o: float, out_th: float) -> void:
	key(o - 1.0, {"door": 0.0, "px": 0.0, "py": 0.0, "pz": 0.0, "pr": 0.0, "pt": 0.0, "sz": 1.0, "inF": 1.0, "inN": 0.0})
	grab("F", o - 1.0, "topF", 1.0, 0.1)
	# The door swung wide; a step back on the long landing to have room, a look over the shoulder.
	o = approach(o)
	step(o + 0.98, "F", 0.22, {"a": BACK_A, "b": -0.06, "dy": 0.0, "th": 5.0})
	step(o + 0.75, "N", 0.24, {"a": BACK_A, "b": 0.14, "dy": 0.0, "th": 25.0})
	key(o + 1.05, {"a": -0.33, "b": 0.04, "th": 14.0, "f": 0.0, "s": -0.05, "hx": -0.7, "hy": 0.0})
	grab("N", o + 0.5, "topN", 0.0, 0.4)
	key(o - 0.8, {"px": 0.0, "py": 0.0, "pz": 0.0})
	key(o - 0.45, {"px": -n * 0.06, "py": 0.1, "pz": 0.3})   # (at the door: held back, or its front end is in the taxi's side)
	key(o + 0.6, {"px": -n * 0.04, "py": 0.1, "pz": 0.3, "pr": 0.0})
	key(o + 1.1, {"px": -n * 0.04, "py": 0.04, "pz": 0.12, "pr": 0.0, "pt": 0.0})
	# The bag up and round to the front by its handles, the N hand under its far end, the other one behind it.
	key(o + 1.36, {"hx": -0.1, "sag": 0.06, "f": 0.14, "hy": 0.25, "th": 30.0, "px": n * 0.2, "py": 0.2, "pz": -0.27, "pr": -n * 1.35})   # crosswise, against the body: no room for it end first yet
	key(o + 1.22, {"px": -n * 0.02, "py": 0.08, "pz": -0.2, "pr": -n * 0.7})
	key(o + 1.54, {"px": n * 0.34, "py": 0.34, "pz": -0.33, "pr": -n * 1.0, "b": 0.1, "a": -0.42})
	grab("N", o + 1.2, "underN", 1.0, 0.45)
	step(o + 1.42, "F", 0.26, {"a": BACK_A - 0.02, "b": 0.02, "dy": 0.0, "th": 25.0})
	key(o + 1.75, {"px": n * (CARRY.x + 0.04), "py": 0.31, "pz": -0.51, "pr": 0.0, "pt": 0.05, "th": 28.0, "a": -0.4, "b": 0.11, "f": -0.02, "sag": 0.0, "s": 0.0, "hy": 0.2, "hx": 0.0, "sz": 1.0})
	grab("F", o + 1.62, "behindF", 1.0, 0.3)
	# A foot up on the landing and in with it, end first, bent from the hips; the last bit is a shove.
	key(o + 1.4, {"inF": 1.0})
	key(o + 1.7, {"inF": 0.0})
	key(o + 1.95, {"pz": -0.54, "py": 0.4, "a": -0.38})
	step(o + 2.2, "N", 0.34, {"a": -0.04, "b": 0.2, "dy": 0.0, "th": 35.0})
	key(o + throw_at - APPROACH, {"px": n * (CARRY.x + 0.08), "py": 0.35, "pz": -0.96, "pt": 0.0, "pr": 0.08, "th": 16.0, "a": -0.28, "b": 0.12, "f": 0.52, "sag": 0.05, "hy": 0.0, "sz": 0.82})
	grab("F", o + throw_at - APPROACH + 0.12, "behindF", 0.0, 0.45)
	grab("N", o + throw_at - APPROACH - 0.12, "underN", 0.0, 0.45)
	key(o + 2.82, {"f": 0.54, "a": -0.28, "b": 0.16, "sag": 0.05, "hy": -0.15, "th": 20.0})
	# Up, and round with the back to the seat.
	key(o + 3.35, {"f": 0.04, "a": -0.22, "b": 0.1, "sag": 0.02, "th": 54.0, "hy": 0.0, "hx": 0.0})
	step(o + 3.48, "F", 0.32, {"a": -0.12, "b": -0.04, "dy": 0.0, "th": 70.0})
	key(o + 3.72, {"a": -0.12, "b": 0.04, "hx": 0.45})
	step(o + 3.76, "N", 0.28, {"a": -0.04, "b": 0.02, "dy": 0.0, "th": 112.0})
	step(o + 4.02, "F", 0.26, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": out_th})
	step(o + board_time - APPROACH - 0.02, "N", 0.2, {"a": 0.0, "b": 0.0, "dy": 0.0, "th": out_th})
	key(o + board_time - APPROACH, {"a": 0.0, "b": 0.0, "th": out_th, "f": 0.0, "sag": 0.0, "hx": 0.0, "hy": 0.0, "door": WIDE_OPEN})


## Getting out. `c` = standing on the top step, the bag in the F hand in the doorway behind it; `ride` the stairs start,
## `off` they end. The bag goes past the front into the N hand, so the F hand (the door's side) can shut the door.
func fetch(c: float, ride: float, off: float, facing: float) -> void:
	_from = c
	var over := n * 2.0 * CARRY.x   # ... in the N hand
	var ahead := {"px": n * 0.12, "py": 0.2, "pz": -0.2, "pr": -n * 0.8, "pt": 0.0, "sz": 1.0}
	key(c - 3.0, {"door": WIDE_OPEN, "on": 0.0})
	key(c - 3.0, ahead)
	key(c, ahead)
	key(c, {"a": 0.0, "b": 0.0, "th": facing, "f": 0.0, "s": 0.0, "sag": 0.0, "hx": 0.0, "hy": 0.0})
	grab("F", c - 3.0, "topF", 1.0, 0.1)
	key(c + 0.42, {"px": n * 0.37, "py": 0.2, "pz": -0.43, "pr": -n * 1.45, "th": 158.0, "hy": 0.3, "a": -0.22, "b": 0.0, "f": 0.06})
	key(c + 0.85, {"px": over + n * 0.04, "py": 0.02, "pz": -0.2, "pr": 0.0, "th": 155.0, "hy": 0.0, "s": 0.04, "f": 0.0})
	step(c + 0.3, "N", 0.26, {"a": -0.22, "b": 0.0, "dy": 0.0, "th": 160.0})
	step(c + 0.58, "F", 0.26, {"a": -0.22, "b": 0.0, "dy": 0.0, "th": 135.0})
	grab("N", c + 0.12, "topN", 1.0, 0.3)
	grab("F", c + 0.66, "edge", 1.0, 0.34)   # (once it comes into reach)
	key(c + 0.4, {"inF": 0.0, "inN": 0.0})
	key(c + 0.75, {"inN": 1.0})   # (its own from here)
	key(c + 0.82, {"door": WIDE_OPEN})
	key(c + 1.3, {"door": 0.0, "th": 145.0, "s": 0.04, "a": -0.24, "b": 0.0})
	grab("F", c + 1.14, "edge", 0.0, 0.35)
	step(c + 1.55, "N", 0.28, {"a": lerpf(-0.12, leave.x, 0.55), "b": leave.y * 0.55, "dy": 0.0, "th": 160.0})
	step(c + 1.88, "F", 0.28, {"a": leave.x, "b": leave.y, "dy": 0.0, "th": 180.0})
	step(c + close_time, "N", 0.26, {"a": leave.x, "b": leave.y, "dy": 0.0, "th": 180.0})
	key(c + close_time - 0.05, {"th": 180.0, "a": leave.x, "b": leave.y, "hx": 0.0})
	# Riding down: the free hand on the rail, a look one way, a look the other.
	grab("F", ride - 0.15, "rail_downF", 1.0, 0.45)
	grab("F", maxf(off - 0.3, ride + 0.6), "rail_downF", 0.0, 0.3)
	key(c + 0.9, {"on": 0.0})   # (from here places are along the stairs)
	key(c + 1.4, {"on": 1.0, "hx": 0.0})
	key(ride + 0.5, {"pz": -0.1})
	key(ride + 1.2, {"pz": 0.0})
	key(ride + 0.6, {"hx": 0.65})
	key(ride + 1.0, {"hx": 0.6})
	key(ride + 1.5, {"hx": -0.65})
	key(maxf(off - 0.3, ride + 1.7), {"hx": -0.55, "s": 0.04})
	key(maxf(off, ride + 2.0), {"on": 1.0, "hx": 0.0})
