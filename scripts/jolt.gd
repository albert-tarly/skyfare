class_name Jolt
extends RefCounted
## The shake an impact gives everyone in the cab (owner 2026-12-13: the driver and the passenger shake
## together). One per car (Car.jolt), started by Car.crashed: the driver (DriverActing) and each seated
## passenger (PaxActing) add `turns()` to their pose, so they all move on the same frames.

const FREQ := 26.0    # rad/s of the wobble
const DECAY := 5.5    # how fast it dies away (1/s)
const LENGTH := 0.9   # seconds until it is over

var _t := 99.0
var _amp := 0.0
var _dir := 1.0


## An impact of `strength` (Car.crashed: 0..1): the shake starts now.
func hit(strength: float) -> void:
	_t = 0.0
	_amp = clampf(0.35 + strength, 0.35, 1.2)
	_dir = -_dir   # alternate the first swing


func step(delta: float) -> void:
	_t += delta


## Turns to compose onto a body's pose (Models.pose extra): the chest takes the hit, the neck and head
## whip after it a moment later. `scale` per person (the driver braces on the wheel).
func turns(scale := 1.0) -> Dictionary:
	if _t >= LENGTH:
		return {}
	var k := _amp * scale * exp(-_t * DECAY)
	var a := sin(_t * FREQ) * k * _dir
	var b := sin(_t * FREQ - 0.9) * k * _dir   # lags behind the chest
	return {
		"Chest": Basis(Vector3.FORWARD, a * 0.05) * Basis(Vector3.RIGHT, a * 0.04),
		"Neck": Basis(Vector3.FORWARD, b * 0.07) * Basis(Vector3.RIGHT, -b * 0.05),
		"Head": Basis(Vector3.FORWARD, b * 0.09) * Basis(Vector3.RIGHT, -b * 0.08),
	}


## Adds the shake onto a set of extra turns (keys missing in `extra` are added).
static func compose(extra: Dictionary, shake: Dictionary) -> Dictionary:
	for bone: String in shake:
		extra[bone] = (shake[bone] as Basis) * (extra.get(bone, Basis()) as Basis)
	return extra
