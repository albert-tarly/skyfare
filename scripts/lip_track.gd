class_name LipTrack
extends RefCounted
## The mouth's movements for every voice take, worked out beforehand by tools/make_lipsync.py (assets/audio/voice/mouth.txt).

const FILE := "res://assets/audio/voice/mouth.txt"
const FPS := 30.0                        # as in the tool
const SHAPES := ["open", "ee", "oo", "teeth", "up"]   # "up" = the brows of an excited speaker
const GAP := 0.5                         # s without a sound = a gap long enough to bare the teeth in
const SHAKE := 0.0009                    # m, the lips of the furious
const SHOUT := 0.35                      # so much wider at full fury
const YAWN := 1.5
static var _takes := {}                  # "en/pax_exec_board_1_m" -> digits


## The same for a furious speaker: brows down all through, words shouted wider, lips shaking, and teeth bared in the
## longer gaps between the phrases (never in the short ones: that flickered, owner 2026-12-25).
static func at_furious(take: String, t: float, fury: float) -> Dictionary:
	var out := at(take, t)
	var since := GAP
	var till := GAP
	for k in int(GAP * FPS):
		if since == GAP and _busy(take, t - k / FPS):
			since = k / FPS
		if till == GAP and _busy(take, t + k / FPS):
			till = k / FPS
	var bare := fury * smoothstep(0.0, 0.2, minf(since, till)) if since + till >= GAP else 0.0
	out["angry"] = bare
	out["open"] = float(out.get("open", 0.0)) * (1.0 + SHOUT * fury)
	out["brows"] = fury
	out["up"] = 0.0
	var much := fury * clampf(bare + 0.7 * float(out["open"]), 0.0, 1.0)
	out["shake"] = Vector2(sin(t * 67.0) + 0.6 * sin(t * 103.0 + 1.0), sin(t * 83.0 + 2.0) + 0.6 * sin(t * 59.0)) * SHAKE * much
	return out


static func _busy(take: String, t: float) -> bool:
	var w := at(take, t)
	return float(w.get("open", 0.0)) + float(w.get("ee", 0.0)) + float(w.get("oo", 0.0)) + float(w.get("teeth", 0.0)) > 0.12


## The mouth `t` seconds into a take: weights for Mouth.set_shape ({} = no such take, or it is over).
static func at(take: String, t: float) -> Dictionary:
	if _takes.is_empty():
		var f := FileAccess.open(FILE, FileAccess.READ)
		while f and not f.eof_reached():
			var part := f.get_line().split("\t")
			if part.size() == 2:
				_takes[part[0]] = part[1].to_ascii_buffer()
		_takes[""] = PackedByteArray()
	var digits: PackedByteArray = _takes.get(take, PackedByteArray())
	var n := digits.size() / SHAPES.size()
	var x := t * FPS
	var i := int(x)
	if t < 0.0 or i >= n:
		return {}
	var j := mini(i + 1, n - 1)
	var out := {}
	var m := SHAPES.size()
	for k in m:
		out[SHAPES[k]] = lerpf(digits[i * m + k] - 48, digits[j * m + k] - 48, x - i) / 9.0
	if take.contains("yawn"):
		out["open"] = float(out["open"]) * YAWN
	return out
