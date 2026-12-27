class_name StationAct
extends Node3D
## What the driver does at a station, in the taxi's cut-in on the pad (Cutscenes._dock_frame; owner, 2026-12-24): gets out and
## refuels with the hose, gets out and climbs into a sleep capsule, or (the taxi parked sideways) gets out and eats at a table.
## This node stands where the taxi stands (car space); the station's own moving parts come from Services.parts().
## frame(t) poses everything `t` s after the choice; view() is where the camera is; stop() puts everything back.

const LAND_Y := -Stations.LAND_H                     # the pad in car space
## Where the driver stands and what they use, car space (x out on the driver's side, z back). The pad's side of it:
## Services and Stations.landing_xf.
const FILLER := Vector3(0.905, -0.18, 1.45)          # the fuel cap on the taxi's flank (measured)
const AT_PUMP := Vector2(2.4, 1.62)
const AT_FILLER := Vector2(1.43, 1.24)
const STOOL := Vector2(3.4, 0.75)
const TABLE := Vector2(3.4, 1.47)
const STOOL_H := 0.5
const TABLE_H := 0.78
const CAPSULE := Vector2(2.9, 3.6)                   # the opening's middle, its front face
const CAPSULE_H := 0.74                              # its mattress above the pad
const PILLOW := 0.98                                 # m from the opening's middle to where the neck lies
const BITES := 3
const BITE := 1.7                                    # s each
const STICK_REACH := 0.155                           # m from the knuckles to the chopsticks' tips

var length := 6.0
var kind := 0                   # Stations.Type
var fades := false              # out to black at the end (the night)
var me: Node3D
var _car: Node3D
var _parts: Dictionary          # the station's own moving parts (Services.parts)
var _m: PadMoves
var _door: Node3D
var _pump_time := 2.0
var _heard := 0
var _door_open := false
var _door_was := 0.0
var _pumping: AudioStreamPlayer
var _light: OmniLight3D
var _nozzle: Node3D
var _nozzle_home: Transform3D
var _hose: MeshInstance3D
var _in_hand := Transform3D()   # the nozzle from the wrist
var _held := false
var _sticks: Node3D
var _bite: Node3D
var _bowl := Vector3.ZERO       # world
var _views := []                # [[from s, eye, look, eye at the end], ...] car space
var _count: Label3D
var _bill: Array                # units, money
var _t := 0.0
var _stopped := false


func _init(car: Node3D, land: Transform3D, station: int, parts: Dictionary, look: int, pump_time := 2.0, bill := [0.0, 0.0]) -> void:
	_car = car
	kind = station
	_parts = parts
	_pump_time = pump_time
	_bill = bill
	transform = land
	me = Models.person(look, "Idle")
	me.scale = Vector3.ONE * Models.size_of(me)


func _ready() -> void:
	add_child(me)
	me.add_child(Talker.new(me, "driver"))
	_car.set("driver_away", true)
	var doors: Array = _car.get("front_doors")
	_door = doors[1] if doors.size() == 2 else null
	_light = OmniLight3D.new()
	_light.omni_range = 7.0
	_light.light_energy = 1.6
	add_child(_light)
	_m = PadMoves.new(me, "L")
	_m.fit = PadMoves.FIT
	_m.door_room = PadMoves.DOOR_LONGER
	_m.pace = PadMoves.PACE
	_m.apart = PadMoves.APART * Models.size_of(me)
	_m.to_taxi = global_basis * Vector3.RIGHT
	_m.to_front = global_basis * Vector3.FORWARD
	_m.land_y = LAND_Y
	_m.cushion_y = -0.1 - TaxiInterior.BENCH_DROP
	var consts: Dictionary = _car.get_script().get_script_constant_map()
	var sit: Vector3 = consts.DRIVER_SEAT
	_m.seat = Vector3(-sit.x, sit.y, sit.z + PadMoves.SHIFT)
	_m.seat_size = float(consts.PASSENGER_SCALE) * Models.size_of(me)
	var base := global_transform * Vector3(0.0, LAND_Y, -PadMoves.SHIFT)
	_m.origin = func(_tt: float) -> Vector3: return base
	_m.to_car = func(w: Vector3) -> Vector3:
		return (global_transform.affine_inverse() * w) * Vector3(-1, 1, 1) + Vector3(0, 0, PadMoves.SHIFT)
	_m.with_door = func(amount: float, what: Callable) -> Variant:
		if not _door:
			return what.call()
		var was := _door.transform
		TaxiDoors.open(_door, amount)
		var r: Variant = what.call()
		_door.transform = was
		return r
	_m.grips = {"inner": _inner, "edge": _edge}
	for w: String in ["N", "F"]:
		_m.grips["lap" + w] = _m.on_thigh.bind(w, 0.6)
		_m.grips["knee" + w] = _m.on_thigh.bind(w, 0.86)
	var t := _m.get_out()
	match kind:
		Stations.Type.FUEL:
			_refuel(t)
		Stations.Type.POD:
			_to_bed(t)
		_:
			_eat(t)
	_m.sounds.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	_m.ready(0.0)
	_m.sk.skeleton_updated.connect(_carry)
	frame(0.0)


## Car space (x out on the driver's side) -> world.
func _w(p: Vector3) -> Vector3:
	return global_transform * (p * Vector3(-1, 1, 1))


## ... for a direction.
func _d(v: Vector3) -> Vector3:
	return global_basis * (v * Vector3(-1, 1, 1))


func _inner() -> Array:
	if not _door:
		return [_w(Vector3(0.8, 0, -0.2)), _m.to_front, -_m.to_taxi, "fist"]
	return [TaxiDoors.grip(_door, 0.0, -0.195, 0.55), _m.to_front, -_m.to_taxi, "fist"]


func _edge() -> Array:
	if not _door:
		return [_w(Vector3(1.0, 0, 0)), _m.to_front, _m.to_taxi, "flat"]
	var y := LAND_Y + _m.waist
	var skin := 0.02 if y < -0.07 else -0.11 - 0.17 * y
	var o := TaxiDoors.grip(_door, y, 0.0, 0.0)
	return [TaxiDoors.grip(_door, y, skin + 0.025, 0.05), TaxiDoors.grip(_door, y, 0.0, 1.0) - o,
		o - TaxiDoors.grip(_door, y, 1.0, 0.0), "flat"]


# ---------------------------------------------------------------- the pump

func _refuel(t: float) -> void:
	_nozzle = _parts.get("nozzle")
	_hose = _parts.get("hose")
	_count = _parts.get("count")
	if _nozzle:
		_nozzle_home = _nozzle.global_transform
	_m.grips["holster"] = func() -> Array: return _on_nozzle(_nozzle_home)
	_m.grips["filler"] = func() -> Array: return _on_nozzle(_filled())
	_m.grips["before"] = func() -> Array: return _on_nozzle(_filled(0.2))
	# To the pump, the nozzle off its hook; round to the car, into the filler; it runs; out again.
	var a := _m.stroll(t, AT_PUMP, 180.0)
	_m.grab("F", a - 0.35, "holster", 1.0, 0.6)
	_m.marks["take"] = a + 0.3
	_m.key(a + 0.35, {"th": _m.value_at_end("th"), "hx": 0.0, "hy": 0.12})
	_m.grab("F", a + 0.5, "before", 1.0, 1.35)
	var b := _m.stroll(a + 0.45, AT_FILLER, 0.0)
	_m.grab("F", b - 0.05, "filler", 1.0, 0.4)
	_m.key(b + 0.3, {"hy": 0.22})
	_m.marks["in"] = b + 0.35
	_m.key(b + 0.9, {"hx": 0.0, "hy": 0.2})
	_m.key(b + 1.5, {"hx": -0.55, "hy": 0.0})   # (an eye on the numbers)
	var e := b + 0.45 + maxf(_pump_time, 1.2)
	_m.marks["full"] = e
	_m.key(e, {"hx": -0.3, "hy": 0.1})
	_m.grab("F", e + 0.1, "before", 1.0, 0.5)
	_m.key(e + 0.4, {"hx": 0.0, "hy": 0.15})
	_m.afoot_till(e)
	length = e + 0.75
	_m.sounds = [[_m.marks["in"] + 0.1, "fs/fuel_pump", -4.0, 1.0, 7.0, e - b - 0.45], [_m.marks.take, "k/impactMetal_light_001", -14.0, 1.2], [_m.marks["in"], "k/impactMetal_light_002", -12.0, 0.9],
		[_m.marks.full, "k/impactMetal_light_000", -14.0, 1.1]]
	_light.position = Vector3(-2.2, 2.0, 0.4)
	_views = [[0.0, Vector3(2.55, 0.75, 4.3), Vector3(1.25, -0.2, 0.0), Vector3(2.5, 0.7, 4.0)],
		[a + 0.4, Vector3(2.3, 0.6, 3.7), Vector3(1.65, -0.12, 1.2), Vector3(2.05, 0.45, 3.2)]]


## The nozzle in the taxi's filler, `out` m short of it.
func _filled(out := 0.0) -> Transform3D:
	var way := _d(Vector3(-1.0, -0.4, 0.0)).normalized()
	return Transform3D(Basis.looking_at(way, Vector3.UP), _w(FILLER) - way * (0.13 + out))


## A right hand round the nozzle's grip (its spout points along -Z).
static func _on_nozzle(n: Transform3D) -> Array:
	var b := n.basis.orthonormalized()
	return [n * Vector3(0.03, -0.075, 0.09), b * Vector3(0.0, -0.25, -1.0), b * Vector3.LEFT, "fist"]


# ---------------------------------------------------------------- the capsule

func _to_bed(t: float) -> void:
	fades = true
	var front := Vector2(CAPSULE.x + 0.2, CAPSULE.y - 0.36)
	var a := _m.stroll(t, front, 90.0)
	_m.marks["hatch"] = maxf(t + 0.6, a - 2.0)
	_m.afoot_till(a)
	# Back to the opening: down on its edge, the legs up and in one by one, round to lie along it, back onto the pillow.
	var h := CAPSULE_H
	var up := _m.on_top(h)
	var th := _m.value_at_end("th")
	_m.key(a - 0.05, {"held": 0.0, "split": 0.0})
	_m.key(a + 0.1, {"held": 1.0})
	_m.key(a + 0.1, PadMoves.spot(front, {"seat": 0.0, "sy": up, "f": 0.0, "th": th, "ahead": 0.0, "lift": 0.0, "split": 0.0}))   # (the feet stay where they are)
	# (owner 2026-12-26) Down on the edge, the hands behind them, two pulls deeper in while the legs come up straight, then
	# round on the spot with them straight, and back onto the pillow.
	var leg := _m.leg_sizes()
	var size := Models.size_of(me)
	var bones: Array = me.get_meta("bones")
	# (lying, the head comes onto the pillow, however long the back is)
	var back := ((bones[_m.sk.find_bone("Head")] as Transform3D).origin.y - _m.hip_h) * size
	var bed := Vector2(CAPSULE.x + PILLOW - back, CAPSULE.y + 0.62)
	var edge := Vector2(CAPSULE.x + 0.2, CAPSULE.y + 0.12)
	var mid := Vector2(lerpf(edge.x, bed.x, 0.5), CAPSULE.y + 0.36)
	var straight := (leg.x + leg.y) * 0.97 * size
	var heel := h + (0.05 - leg.z) * size                 # where the soles would be with the heel on the mattress
	for x: Array in [["1", mid], ["2", bed]]:
		var p: Vector2 = x[1]
		for w: String in ["N", "F"]:
			var side := (0.25 if w == "N" else -0.25) * size
			_m.grips["bed" + w + x[0]] = _m.palm_on.bind(Vector3(p.x + side, h, p.y + 0.1), Vector3(signf(side) * 0.6, 0.0, 0.8))
	_m.key(a + 0.65, PadMoves.spot(front.lerp(edge, 0.75), {"seat": 0.85, "f": 0.4, "ahead": 0.75 * front.distance_to(edge)}))
	_m.key(a + 1.05, PadMoves.spot(edge, {"seat": 1.0, "f": 0.1, "th": th, "hy": 0.1, "tip": 0.0, "ahead": front.distance_to(edge)}))
	for w: String in ["N", "F"]:
		_m.grab(w, a + 0.95, "bed" + w + "1", 1.0, 0.45)
	_m.key(a + 1.4, PadMoves.spot(edge, {"f": -0.12, "ahead": front.distance_to(edge), "lift": 0.0}))
	_m.key(a + 2.0, PadMoves.spot(mid, {"f": 0.05, "ahead": straight * 0.9, "lift": heel - 0.12, "tip": -0.5}))
	_m.grab("N", a + 2.05, "bedN2", 1.0, 0.35)
	_m.grab("F", a + 2.15, "bedF2", 1.0, 0.35)
	_m.key(a + 2.45, PadMoves.spot(mid, {"f": -0.15, "ahead": straight * 0.93, "lift": heel - 0.02}))
	_m.key(a + 3.05, PadMoves.spot(bed, {"f": 0.08, "ahead": straight, "lift": heel + 0.05, "tip": -1.1, "hy": 0.1}))
	_m.grab("N", a + 3.1, "lapN", 1.0, 0.45)
	_m.grab("F", a + 3.25, "lapF", 1.0, 0.45)
	_m.key(a + 3.15, {"th": th})
	_m.key(a + 4.0, PadMoves.spot(bed, {"th": th - 90.0, "f": 0.1, "hy": 0.1, "lift": heel + 0.04}))
	_m.key(a + 4.15, {"f": 0.05, "lift": heel})
	_m.key(a + 5.15, PadMoves.spot(bed, {"f": -1.38, "hy": 0.0}))
	_m.marks["close"] = a + 4.9
	_m.sounds = [[_m.marks.hatch, "k/impactMetal_light_003", -16.0, 0.6], [_m.marks.close + 0.9, "k/impactMetal_light_004", -12.0, 0.6]]
	length = a + 6.4
	_light.position = Vector3(-2.7, 1.2, 1.6)
	_views = [[0.0, Vector3(4.6, 0.7, 2.4), Vector3(1.2, -0.2, -0.1), Vector3(4.4, 0.65, 2.2)],
		[t + 1.75, Vector3(4.7, 0.75, 0.3), Vector3(2.6, -0.1, 2.9), Vector3(3.6, 0.6, 0.9)]]


# ---------------------------------------------------------------- the table

func _eat(t: float) -> void:
	_bowl = _w(Vector3(TABLE.x, LAND_Y + TABLE_H, TABLE.y - 0.2))
	_make_sticks()
	var over := _bowl + Vector3.UP * 0.05
	_m.grips["dip"] = func() -> Array: return _stick_hand(over, Vector3(0.3, 1.0, -0.35))
	_m.grips["mouth"] = func() -> Array: return _stick_hand(_lips(), Vector3(0.55, -0.35, 0.75))
	_m.grips["rim"] = func() -> Array:
		var left := -me.global_basis.x.normalized()
		return [_bowl + left * 0.1 + Vector3.UP * 0.045, -me.global_basis.z.normalized() - left * 0.35, -left, "claw"]
	# Beside the stool, back to it, down, round on it to the table.
	var by := Vector2(STOOL.x - 0.42, STOOL.y)
	var a := _m.stroll(t, by, 0.0)
	_m.afoot_till(a)
	var th := _m.value_at_end("th")
	var up := _m.on_top(STOOL_H)
	_m.key(a - 0.05, {"held": 0.0, "split": 0.0})
	_m.key(a + 0.1, {"held": 1.0})
	_m.key(a + 0.1, PadMoves.spot(by, {"seat": 0.0, "sy": up, "f": 0.0, "th": th, "ahead": 0.0, "lift": 0.0, "split": 0.0}))
	# (owner 2026-12-26: down first, the feet staying where they are; then round on the seat, the legs going with them)
	var ahead := by.distance_to(STOOL)
	_m.key(a + 0.55, PadMoves.spot(by.lerp(STOOL, 0.55), {"seat": 0.45, "f": 0.5, "hy": 0.05, "ahead": 0.55 * ahead}))
	_m.key(a + 1.05, PadMoves.spot(STOOL, {"seat": 1.0, "f": 0.3, "th": th, "ahead": ahead}))
	_m.key(a + 1.4, PadMoves.spot(STOOL, {"f": 0.08, "th": th, "ahead": ahead, "lift": 0.0}))
	_m.key(a + 1.55, {"th": th, "lift": 0.03})
	_m.key(a + 2.35, {"th": th - 90.0, "f": 0.12, "hy": 0.1, "ahead": ahead * 0.9, "lift": 0.03})
	_m.key(a + 2.5, {"lift": 0.0})
	var e := a + 2.35
	_m.grab("N", e, "rim", 1.0, 0.5)
	_m.grab("F", e, "dip", 1.0, 0.5)
	_m.marks["sticks"] = e + 0.35
	e += 0.5
	for i in BITES:
		var s := e + BITE * i
		_m.key(s, {"f": 0.16, "hy": 0.22})
		_m.marks["bite%d" % i] = s + 0.3
		_m.grab("F", s + 0.3, "mouth", 1.0, 0.5)
		_m.key(s + 0.8, {"f": 0.3, "hy": 0.12})
		_m.key(s + 1.05, {"f": 0.3, "hy": 0.12})
		_m.grab("F", s + 1.15, "dip", 1.0, 0.45)
	e += BITE * BITES
	_m.key(e, {"f": 0.16, "hy": 0.1})
	length = e + 0.2
	_light.position = Vector3(-2.2, 1.6, 1.8)
	_light.light_color = Color(1.0, 0.85, 0.65)
	_views = [[0.0, Vector3(4.6, 0.7, 2.4), Vector3(1.2, -0.2, -0.1), Vector3(4.4, 0.65, 2.2)],
		[t + 0.2, Vector3(1.3, 0.75, 3.3), Vector3(3.0, -0.15, 0.8), Vector3(2.15, 0.35, 2.6)]]


func _make_sticks() -> void:
	_sticks = Node3D.new()
	add_child(_sticks)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.75, 0.5, 0.28)
	for x in [-0.006, 0.006]:
		var c := CylinderMesh.new()
		c.top_radius = 0.004
		c.bottom_radius = 0.0025
		c.height = 0.24
		c.material = wood
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.position = Vector3(x, -0.075, 0)      # (the hand holds the upper third)
		mi.rotation.z = signf(x) * -0.02
		_sticks.add_child(mi)
	_bite = Node3D.new()
	_sticks.add_child(_bite)
	var pasta := StandardMaterial3D.new()
	pasta.albedo_color = Color(0.95, 0.8, 0.45)
	for i in 5:
		var c := CapsuleMesh.new()
		c.radius = 0.004
		c.height = 0.07 + 0.012 * (i % 3)
		c.material = pasta
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.position = Vector3(0.007 * (i - 2), -c.height * 0.4, 0.004 * (i % 2))
		_bite.add_child(mi)


## A right hand with the chopsticks' tips at `tip`; `up` = from the tips to the hand (x = their right, y up, z = ahead).
func _stick_hand(tip: Vector3, up: Vector3) -> Array:
	var b := me.global_basis.orthonormalized()
	var back := (b * Vector3(up.x, up.y, -up.z)).normalized()
	var right := b * Vector3.RIGHT
	return [tip + back * STICK_REACH + right * 0.015, (-back + b * Vector3.FORWARD * 0.6).normalized(),
		(-right - Vector3.UP * 0.35).normalized(), "claw"]


func _lips() -> Vector3:
	var b := _m.sk.find_bone("Head")
	var head := _m.sk.global_transform * _m.sk.get_bone_global_pose(b)
	var turn := head.basis.orthonormalized() * (_m._rest[b] as Transform3D).basis.orthonormalized().inverse()
	return head.origin + turn * Vector3(0.0, 0.045, 0.15) * Models.size_of(me)


# ---------------------------------------------------------------- each frame

func frame(t: float) -> void:
	if _stopped:
		return
	_t = t
	if _door:
		var wide := _m.value("door", t)
		TaxiDoors.open(_door, wide)   # (first: a hand on it goes where it is now)
		if not _door_open and wide > 0.03 and wide > _door_was:      # (as on the stairs: Cutscenes._door_open)
			_door_open = true
			Sfx.play("fs/door_open", 5.0)
		elif _door_open and wide < 0.12 and wide < _door_was:
			_door_open = false
			Sfx.play("fs/door_close", -5.0, 1.0, "Effects", 0.2)
		_door_was = wide
	_m.frame(t)
	while _heard < _m.sounds.size() and t >= float(_m.sounds[_heard][0]):
		var s: Array = _m.sounds[_heard]
		if s.size() > 5:
			_pumping = Sfx.play(str(s[1]), float(s[2]), float(s[3]), "Effects", float(s[4]), float(s[5]))
		else:
			Sfx.play(str(s[1]), float(s[2]), float(s[3]))
		_heard += 1
	if kind == Stations.Type.FUEL and _count:
		var k := clampf((t - float(_m.marks["in"])) / (float(_m.marks.full) - float(_m.marks["in"])), 0.0, 1.0)
		_count.text = "%.1f\n%s" % [float(_bill[0]) * k, Economy.money(float(_bill[1]) * k)]
	elif kind == Stations.Type.POD and _parts.has("hatch"):
		var open := smoothstep(0.0, 0.9, t - float(_m.marks.hatch)) * (1.0 - smoothstep(0.0, 1.0, t - float(_m.marks.close)))
		(_parts.hatch as Node3D).scale.y = maxf(1.0 - open, 0.03)
		_hum_along(absf(open - _hatch_was) > 0.0005)
		_hatch_was = open


## The capsule's front folding away or back: the stairs' motor, as when they slide out (owner, 2026-12-27).
var _hum: AudioStreamPlayer
var _hatch_was := 0.0
func _hum_along(moving: bool) -> void:
	if not _hum:
		if not moving:
			return
		_hum = Sfx.loop("fs/engine_turbine", self)
		_hum.pitch_scale = 0.8
	var k := 1.0 - exp(-get_process_delta_time() * 10.0)
	_hum.pitch_scale = lerpf(_hum.pitch_scale, 1.15 if moving else 0.5, k)
	_hum.volume_db = lerpf(_hum.volume_db, -12.0 if moving else -80.0, k)


## Where the camera is: [eye, look], world.
func view() -> Array:
	var v: Array = _views[0]
	var till := length
	for i in _views.size():
		if _t >= float(_views[i][0]):
			v = _views[i]
			till = float(_views[i + 1][0]) if i + 1 < _views.size() else length
	var k := smoothstep(0.0, 1.0, clampf((_t - float(v[0])) / maxf(till - float(v[0]), 0.1), 0.0, 1.0))
	return [_w((v[1] as Vector3).lerp(v[3], k)), _w(v[2])]


## Things in the hand, right after the arms are drawn (or they trail a frame).
func _carry() -> void:
	if _stopped:
		return
	var wrist := _m.sk.global_transform * _m.sk.get_bone_global_pose(_m.sk.find_bone("Wrist.R"))
	wrist.basis = wrist.basis.orthonormalized()
	if _nozzle:
		if _t >= float(_m.marks.take) and not _held:
			_held = true
			_in_hand = wrist.affine_inverse() * _nozzle_home
		if _held:
			var on := smoothstep(float(_m.marks["in"]) - 0.35, float(_m.marks["in"]), _t) \
				* (1.0 - smoothstep(float(_m.marks.full) + 0.1, float(_m.marks.full) + 0.4, _t))
			_nozzle.global_transform = (wrist * _in_hand).interpolate_with(_filled(), on)
		_draw_hose()
	if _sticks:
		_sticks.visible = _t > float(_m.marks.sticks)
		var up := 0.0
		var eaten := false                       # (the noodles go at the mouth)
		for i in BITES:
			var s := float(_m.marks["bite%d" % i])
			up = maxf(up, smoothstep(s, s + 0.5, _t) * (1.0 - smoothstep(s + 0.85, s + 1.3, _t)))
			eaten = eaten or (_t > s + 0.75 and _t < s + 1.4)
		_bite.visible = up > 0.03 and not eaten
		var tip := (_bowl + Vector3.UP * 0.04).lerp(_lips(), up)
		var mid := _m.sk.global_transform * _m.sk.get_bone_global_pose(_m.sk.find_bone("Index2.R")).origin
		var way := (tip - mid).normalized()
		_sticks.global_transform = Transform3D(Basis(Quaternion(Vector3.DOWN, way)), tip - way * 0.195)
		_bite.global_transform = Transform3D(Basis.IDENTITY, tip)


func _draw_hose() -> void:
	draw_hose(_hose, _parts.get("hose_from", Vector3.ZERO), _nozzle.global_transform * Vector3(0, -0.13, 0.12))


## A hose hanging from `a` to `b` (world), as a tube.
static func draw_hose(mi: MeshInstance3D, a: Vector3, b: Vector3, long := 2.7) -> void:
	if not mi:
		return
	var sag := sqrt(maxf(long * long - a.distance_squared_to(b), 0.0)) * 0.43
	var pts: Array[Vector3] = []
	var inv := (mi.global_transform if mi.is_inside_tree() else mi.transform).affine_inverse()   # (being built: the pad's own space)
	for i in 21:
		var u := i / 20.0
		pts.append(inv * (a.lerp(b, u) + Vector3.DOWN * sag * 4.0 * u * (1.0 - u) * (1.0 - 0.25 * u)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size():
		var way := (pts[mini(i + 1, 20)] - pts[maxi(i - 1, 0)]).normalized()
		var x := way.cross(Vector3(0.31, 0.2, 0.93)).normalized()
		var y := way.cross(x)
		for j in 8:
			var n := x * cos(TAU * j / 8.0) + y * sin(TAU * j / 8.0)
			st.set_normal(n)
			st.add_vertex(pts[i] + n * 0.022)
	for i in 20:
		for j in 8:
			var p := i * 8 + j
			var q := i * 8 + (j + 1) % 8
			for k: int in [p, q, p + 8, q, q + 8, p + 8]:
				st.add_index(k)
	mi.mesh = st.commit()


## Back in the taxi, the station as it was.
func stop() -> void:
	if _stopped:
		return
	_stopped = true
	if _pumping and _pumping.playing and _t < float(_m.marks.full):   # (skipped)
		_pumping.stop()
	if _hum:
		_hum.stop()
	_m.let_go()
	if _door:
		TaxiDoors.open(_door, 0.0)
	if _nozzle:
		_nozzle.global_transform = _nozzle_home
		_draw_hose()
	if _count:
		_count.text = "0.0\n$0"
	if _parts.has("hatch"):
		(_parts.hatch as Node3D).scale.y = 1.0
	_car.set("driver_away", false)
	queue_free()
