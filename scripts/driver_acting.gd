class_name DriverActing
extends RefCounted
## The driver in the mirror (owner 2026-12-13: he didn't react to the passenger at all). His eyes are
## on the road; he glances up into the mirror when the passenger starts talking (and now and then while
## they go on), when he answers them, and every so often on a quiet ride. While he speaks his head
## moves with the words (the rig has no jaw: the head is one piece, so no mouth). Car._update_sway
## passes extra() to Models.pose every physics step. Head turns are the rig's (faces +Z, their left +X).

const ROAD := Vector2(0.32, 0.14)     # head turn from the mirror pose to the road: left (+) and down (+)
const GLANCE := Vector2(1.4, 2.4)     # seconds in the mirror when someone starts a line
const REGLANCE := Vector2(3.5, 6.0)   # ...and again after this while a long line goes on
const QUIET_GLANCE := Vector2(9.0, 16.0)   # a look at the passenger on a quiet ride, every...

var _mirror := 0.0      # 0 = road, 1 = in the mirror (smoothed)
var _hold := 0.0        # seconds left looking into the mirror
var _next := 6.0        # seconds until the next look
var _key := ""
var _t := 0.0
var _talk := 0.0        # 0..1 his own line playing (smoothed)
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


## The head/neck turns for this step. `pax`: someone sits in the back.
func extra(delta: float, pax: bool) -> Dictionary:
	_t += delta
	var line: Dictionary = RideTalk.now
	var who := str(line.get("who", ""))
	var self_talk := str(line.get("key", "")).begins_with("SELF_")
	if not line.is_empty() and str(line.key) != _key:   # a new line
		_key = str(line.key)
		if pax and not self_talk:
			_hold = _rng.randf_range(GLANCE.x, GLANCE.y) * (0.6 if who == "driver" else 1.0)
			_next = _rng.randf_range(REGLANCE.x, REGLANCE.y)
	elif line.is_empty():
		_key = ""
	_hold -= delta
	_next -= delta
	if _hold <= 0.0 and _next <= 0.0 and pax:
		var listening := not line.is_empty() and who != "driver" and not self_talk
		_hold = _rng.randf_range(1.0, 1.8) if listening else _rng.randf_range(0.7, 1.1)
		_next = _rng.randf_range(REGLANCE.x, REGLANCE.y) if listening else _rng.randf_range(QUIET_GLANCE.x, QUIET_GLANCE.y)
	_mirror = lerpf(_mirror, 1.0 if _hold > 0.0 and pax else 0.0, 1.0 - exp(-delta * 7.0))
	_talk = lerpf(_talk, 1.0 if who == "driver" else 0.0, 1.0 - exp(-delta * 8.0))
	# Talking: small nods and turns with the words.
	var beat := absf(sin(_t * 8.5)) * (0.5 + 0.5 * sin(_t * 2.9))
	var nod := _talk * (0.06 * beat - 0.02)
	var sway := _talk * 0.03 * sin(_t * 3.7)
	var turn := ROAD * (1.0 - _mirror)
	return {
		"Neck": Basis(Vector3.UP, turn.x * 0.4) * Basis(Vector3.RIGHT, turn.y * 0.4),
		"Head": Basis(Vector3.UP, turn.x * 0.6 + sway) * Basis(Vector3.RIGHT, turn.y * 0.6 + nod),
	}
