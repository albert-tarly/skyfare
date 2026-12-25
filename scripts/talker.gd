class_name Talker
extends Node
## Moves a person's mouth (Mouth) with whatever voice take is playing for them (LipTrack). A child of the Models.person();
## `role`: "driver" (the talk, rage, yawns, lines at home), "pax" / "pax2" (the passengers' lines in RideTalk), "cop".
## DriverPunch writes meta "fury" on its person for the bared teeth of the blow,
## Needs meta "breath" (mouth shapes) for the calming breath.

const RAGE_FURY := 0.8          # of a driver's raging line (owner-approved clips)
const BROWS_IN := 7.0           # 1/s: how fast brows come and go (a line may begin or be cut at any moment)
const CLOSE := 14.0             # 1/s: the mouth shuts after a cut line
const OWN := {"driver": ["driver_", "home_", "self_"], "cop": ["cop_"]}
var role: String
var person: Node3D
var _was := {}
var _still := false


func _init(p: Node3D, who: String) -> void:
	person = p
	role = who
	name = "Talker"
	process_mode = Node.PROCESS_MODE_ALWAYS   # (cut-ins pause the game; a paused voice stands still, and the mouth with it)
	p.set_meta("talker", true)


func _process(delta: float) -> void:
	if not person.is_visible_in_tree():
		return
	var fury := float(person.get_meta("fury", 0.0))
	var said := _speaking()
	var air: Dictionary = person.get_meta("breath", {})
	if said.is_empty() and fury <= 0.0 and air.is_empty() and _still:
		return
	var w := {}
	if not said.is_empty():
		var take := str(said[0])
		w = LipTrack.at_furious(take, said[1], RAGE_FURY) if take.contains("/driver_rage") else LipTrack.at(take, said[1])
	else:
		w = air.duplicate()
	if fury > 0.0:
		w["angry"] = maxf(float(w.get("angry", 0.0)), fury)
		w["brows"] = maxf(float(w.get("brows", 0.0)), fury)
	var most := 0.0
	for s: String in ["open", "ee", "oo", "teeth", "angry", "brows", "up"]:
		var to := float(w.get(s, 0.0))
		var from := float(_was.get(s, 0.0))
		if s in ["brows", "up"]:
			to = maxf(move_toward(from, to, BROWS_IN * delta), fury if s == "brows" else 0.0)
		elif to < from and said.is_empty():
			to = maxf(to, from - CLOSE * delta)
		w[s] = to
		most = maxf(most, to)
	_was = w
	_still = said.is_empty() and most <= 0.0
	Mouth.set_shape(person, w)


## [take ("en/pax_..."), seconds into it] of the voice this person is speaking with now, [] = silent.
func _speaking() -> Array:
	var line: Dictionary = RideTalk.now
	var mine := str(line.get("voice", "")) if str(line.get("who", "")) == role else ""
	for p: AudioStreamPlayer in Sfx._voice_pool:
		if not p.playing:
			continue
		var take := str(p.get_meta("take", ""))
		var id := take.get_slice("/", 1)
		var yes := mine != "" and id == mine
		for start: String in OWN.get(role, []):
			yes = yes or (id.begins_with(start) and not id.begins_with("home_tv_news"))
		if yes:
			return [take, p.get_playback_position()]
	return []
