class_name LoadMoves
extends TipsyBody
## Somebody with a big bag at the car door (Cutscenes): sober, on TipsyBody's planted feet and worked-out arms. What the
## Tourist's backpack (PackMoves) and the Shady's sports bag (BagMoves) share: the bag's flight or slide from the hands
## through the doorway onto the seat and back out. It must never go through the taxi, its open door or the person:
## tools/clash.gd measures that (`--acting-clash`).
## Person space: facing -Z, +X = their right; "n" = +1 if the hand "N" (TipsyBody) is the right one.

const WIDE_OPEN := 1.3       # the car door goes this far past its usual opening for a bag (TaxiDoors.open)
const TYPES := ["TOURIST", "SHADY"]
const LAND := 0.32           # m, how much longer the landing at the top of the stairs is for them: level room to step back
							 # (owner 2026-12-17: not down a tread and up again). The moves' origin is its inner end.
const BACK_A := -0.3         # ... its outer end, where they come up, take their time with the bag, and go down from
const BACK_B := 0.13
const APPROACH := 1.6        # s: off the stairs and up to the car door first, on their feet (owner 2026-12-22: they stood where the stairs
							 # end and tipped the whole body over to the handle). The rest of the score runs from there.
var come_from := Vector2(-LAND, 0.0)   # where the stairs let them off, from the moves' origin (a, b; Cutscenes) ...
var come_th := 0.0           # ... and the way they face there, degrees
var door_th := 30.0          # ... facing this way
var door_at := Vector2(0.18, -0.05)   # ... where they open it from: the handle within their own arm's reach (Cutscenes, _reach_spot), upright

const OUT_TH := 150.0        # getting out: the heading they shut the door from, nearly down the stairs already
var seat_at := Vector2(0.25, 0.57)   # ... where they sit down from, in the opening (Cutscenes)

var pack: Node3D
var n := 1.0
var fly_time := 0.5          # s from the hands to the seat
var settle := 0.35           # s rocking back
var board_time := 4.7        # s from the hand on the car door's handle to sitting down
var throw_at := 3.2          # ... the bag leaves the hands
var close_time := 3.1        # getting out: the door shut, over to the stairs' top and turned down them
var leave := Vector2(-LAND, 0.0)   # ... where that top is from the spot at the car door (a, b along the stairs: Cutscenes)
var _gone := false           # ... out of the hands
var top := Vector3.ZERO      # the loop or handle it is dragged by (the bag's space)
var _time := 0.0
var _left := Transform3D()   # where it left the hands
var _from := 0.0             # t of getting out, standing
var _dragged := Transform3D()


func _init(p: Node3D, hand: String, the_pack: Node3D) -> void:
	super(p, hand)
	pack = the_pack
	n = 1.0 if hand == "R" else -1.0
	unsteady = 0.12


func _own(at: Vector3, fingers: Vector3, palm: Vector3, curl: String) -> Array:
	var b := person.global_basis.orthonormalized()
	return [person.global_transform * at, b * fingers, b * palm, curl]


## Where the bag is now, held (world).
func pack_xf() -> Transform3D:
	return person.global_transform


func stow(_o: float, _out_th: float) -> void:
	pass


## From the stairs' end to the car door (`o` = s they start), facing it 3/4, the hand going out to the handle.
## Returns when the hand goes to the handle: what follows in stow() is counted from there.
func approach(o: float) -> float:
	# (from where the stairs really end: they started half a metre along the car from there, a jump in one frame. owner 2026-12-23)
	key(o - 1.0, {"on": 0.0})
	key(o, {"a": come_from.x, "b": come_from.y, "th": come_th, "f": 0.0, "s": 0.0, "sag": 0.0, "hx": 0.0, "hy": 0.0})
	grab("N", o - 1.0, "rail", 1.0, 0.1)
	grab("N", o + 0.1, "rail", 0.0, 0.35)
	var d := o + APPROACH
	# (round to the way they go first, then there walking forwards, not sideways: owner 2026-12-24)
	var go := rad_to_deg((door_at - come_from).angle())
	key(o + 0.45, {"a": lerpf(come_from.x, door_at.x, 0.08), "b": lerpf(come_from.y, door_at.y, 0.08), "th": go})
	key(d - 0.3, {"a": lerpf(come_from.x, door_at.x, 0.88), "b": lerpf(come_from.y, door_at.y, 0.88), "th": go})
	key(d, {"a": door_at.x, "b": door_at.y, "th": door_th, "f": 0.0})
	grab("N", d - 0.1, "handle", 1.0, 0.4)
	key(d + 0.55, {"a": door_at.x, "b": door_at.y, "th": door_th})
	key(d + 0.4, {"door": 0.0, "f": 0.0, "hx": 0.0})
	grab("N", d + 1.0, "handle", 0.0, 0.3)
	meet("N", "handle", _tracks.door[-1])   # (pulled open by it, as far as the arm goes)
	key(d + 0.75, {"door": 0.2})
	key(d + 1.35, {"door": WIDE_OPEN})
	return d


## Getting out, `c` = standing by the open door: the F hand shuts it, as far as that arm really reaches it (both kinds of bag).
func shut_door(c: float) -> void:
	key(c + 0.2, {"door": WIDE_OPEN})
	grab("F", c + 0.66, "edge", 1.0, 0.36)
	key(c + 1.04, {"door": 0.9})
	var met: Array = _tracks.door[-1]
	key(c + 1.75, {"door": 0.0})
	grab("F", c + 1.7, "edge", 0.0, 0.35)
	meet("F", "edge", met)
	key(c + 1.2, {"on": 0.0})   # (from here places are along the stairs)
	key(c + 1.7, {"on": 1.0})


## Heading `th` (0 = facing the taxi), for keys once "on" is 1: those count from the stairs' own way.
func _on_stairs(th: float) -> float:
	return th - rad_to_deg(stairs * _hand_of())


## The heading from (`a`, 0) by the car door over to the stairs' top, "on" = 1.
func _to_top(a: float) -> float:
	return fposmod(rad_to_deg((leave - Vector2(a, 0.0)).angle()), 360.0)


func fetch(_c: float, _ride: float, _off: float, _facing: float) -> void:
	pass


## On them, whatever the body does.
func wear() -> void:
	pass


func frame(t: float) -> void:
	_time = t
	super(t)
	if _gone:
		return
	pack.global_transform = pack_xf()
	_dressed()


## The bag's loose parts, after it has moved.
func _dressed() -> void:
	pass


## While the ordinary poses move the body (getting out of the car, walking off): the arms only.
func arms(t: float, own := 1.0) -> void:
	_time = t
	_plant(false)
	for w: String in _hands:
		_move_arm(w, _grip(w, t), own, person.get_process_delta_time())


## The bag out of the hands at `from` (kept here), by way of `by` (inside the doorway) onto the seat (`seat`, world),
## rocking back against the backrest; `s` = s since it left. True once it lies still.
func fly(s: float, seat: Transform3D, by := Vector3.INF) -> bool:
	if s <= 0.0:
		_left = pack.global_transform
		return false
	_gone = true
	var u := clampf(s / fly_time, 0.0, 1.0)
	var go := lerpf(u, 1.0 - (1.0 - u) * (1.0 - u), 0.6)   # (slowing)
	var q := _left.basis.get_rotation_quaternion().slerp(seat.basis.get_rotation_quaternion(), smoothstep(0.15, 1.0, go))
	var size := lerpf(_left.basis.get_scale().x, seat.basis.get_scale().x, smoothstep(0.0, 0.5, go))
	if by == Vector3.INF:
		by = _left.origin.lerp(seat.origin, 0.5) + Vector3.UP * 0.1
	var at := _left.origin.lerp(by, go).lerp(by.lerp(seat.origin, go), go)
	pack.global_transform = Transform3D((Basis(q) * _rock(u, (s - fly_time) / settle)).scaled(Vector3.ONE * size), at)
	_dressed()
	return s >= fly_time + settle


## Lands leaning forward a bit, falls back.
func _rock(u: float, v: float) -> Basis:
	var tip := -0.22 * smoothstep(0.5, 1.0, u)
	if v > 0.0:
		tip = -0.22 * cos(minf(v * 1.5, 1.0) * PI * 0.5)
		if v > 0.67:
			tip = -0.04 * sin(minf((v - 0.67) / 0.33, 1.0) * PI)
	return Basis(Vector3.RIGHT, tip)


## Getting out, sliding across and standing up: the bag from the seat (`seat`, world) by way of `by` (inside, at the
## doorway) to where the standing part has it, `u` 0..1.
func drag(u: float, seat: Transform3D, by: Vector3) -> void:
	_time = _from
	var to := pack_xf()
	var k := smoothstep(0.0, 1.0, u)
	var q := seat.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), smoothstep(0.1, 0.7, u))
	var size := lerpf(seat.basis.get_scale().x, to.basis.get_scale().x, smoothstep(0.5, 1.0, k))
	_dragged = Transform3D(Basis(q).scaled(Vector3.ONE * size), seat.origin.lerp(by, k).lerp(by.lerp(to.origin, k), k) + Vector3.UP * 0.08 * sin(PI * k))
	pack.global_transform = _dragged
	_dressed()


## The loop on top of the bag as it is being dragged: where the wrist goes (world).
func loop_now() -> Vector3:
	return _dragged * (top + Vector3.UP * 0.07)
