extends RefCounted
## The driver breathing it off (hold V, owner 2026-12-25): they settle back into the mirror's picture, eyes on the road; in: the
## chest fills, shoulders and head rise, lips parted; out: everything sinks, the head dips, the air blown out through round lips.
## `calm` 0..1 = how settled (eased in and out by Needs), `air` 0..1 = how full the chest is, `t` = s into the breath (-1 = none).

const SETTLE_IN := 0.4     # s
const SETTLE_OUT := 0.7
const IN_VIEW := 0.85      # how far the face comes into the picture (1 = as far as at the punch)
const BACK := 4.0          # deg they lean back while calming down
const CHEST_UP := 5.0      # deg more at a full chest
const HEAD_UP := 9.0       # deg: the chin up on the way in ...
const HEAD_DOWN := 8.0     # ... and down when it's all out
const SHRUG := 0.14        # rad the shoulders rise (on top of Models.BREATH_SHRUG)
const PART := 0.4          # the lips on the way in ("open") ...
const BLOW := 1.0          # ... and out ("oo")


## The turns for Models.pose's `extra`.
static func turns(calm: float, air: float) -> Dictionary:
	var back := deg_to_rad(BACK) * calm
	var chest := deg_to_rad(CHEST_UP) * calm * air
	var nod := deg_to_rad(lerpf(HEAD_DOWN, -HEAD_UP, air)) * calm
	return {"Hips": Basis(Vector3.RIGHT, -back * 0.6), "Abdomen": Basis(Vector3.RIGHT, -back * 0.4), "Chest": Basis(Vector3.RIGHT, -chest),
		"Shoulder.L": Basis(Vector3.BACK, SHRUG * calm * air), "Shoulder.R": Basis(Vector3.BACK, -SHRUG * calm * air),
		"Neck": Basis(Vector3.RIGHT, nod * 0.4), "Head": Basis(Vector3.RIGHT, nod * 0.6)}


## The mouth's shapes (Mouth.set_shape) `t` s into a breath of `half` s in and `half` s out.
static func mouth(t: float, half: float) -> Dictionary:
	if t < 0.0:
		return {}
	if t < half:
		var x := t / half
		return {"open": PART * smoothstep(0.0, 0.2, x) * (1.0 - smoothstep(0.75, 1.0, x)), "up": 0.35 * smoothstep(0.1, 0.8, x)}
	var y := t / half - 1.0
	return {"oo": BLOW * smoothstep(0.0, 0.15, y) * (1.0 - smoothstep(0.75, 1.0, y)), "up": 0.35 * (1.0 - smoothstep(0.0, 0.5, y))}
