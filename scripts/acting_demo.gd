class_name ActingDemo
extends Node
## `-- --new-game --auto-traits --test-fare --pax-acting=<TYPE>` (tools/render_acting.ps1): one passenger
## type's acting for review (docs/passenger_acting_plan.md section 5). The test ride picks them up (the
## boarding cut-in), then the taxi waits at the stop while a camera in the cab looks at the back bench
## (the rear-view mirror inset still shows what the player sees) and the demo plays every one of their
## lines in turn, the idle actions, a bump; then the drop-off cut-in. Prints [acting] lines.

const CAB_CAM := Vector3(-0.32, 0.36, -0.42)     # car body space: by the driver's headrest, through the partition
const CAB_LOOK := Vector3(0.22, -0.02, 0.92)     # the passenger's middle (before SEAT_MOVE)
## The bench moved since the shots were framed (TaxiInterior): every cab camera and its aim move with it.
const SEAT_MOVE := Vector3(0.0, -TaxiInterior.BENCH_DROP, TaxiInterior.BENCH_BACK)
const BEAT := 2.2                                # seconds of silence after each line

var refs := {}
var type := "WORKER"
var _steps: Array = []                           # [what, arg] still to do
var _wait := 0.0
var _started := false
var _ending := false
var _getting_out := false
## `--acting-still=<idle>` (doze_back, neck, window...): no lines; skips the pickup cut-in, holds that
## idle and takes a few camera shots of it (render with --write-movie), then quits.
var _still := ""
var _still_t := 0.0
var _frames := ""        # --acting-frames=<idle>: one camera (--acting-shots), the idle played once in real time
var _frames_len := 7.0   # (--acting-frames-len=<s>), frames for tools/acting_frames.ps1 (frame-by-frame review)
var _tour: Array = []    # --acting-tour (tools/acting_tour.py): every gesture of the type's lines and idles held
var _tour_t := 0.0       # in turn and photographed from TOUR_SHOTS: [name, "pose" | "idle", stance | idle name]
static var TOUR_HOLD := 1.7 if "--hand-check-tour" in OS.get_cmdline_user_args() else 2.4   # s per pose: settling, then the photos
static var TOUR_SHOTS := [14, 15] if "--acting-cam=14" in OS.get_cmdline_user_args() else [12, 1]   # (14, 15: as the frame pages)
const HAND_SHOTS := [Vector3(-0.08, 0.12, -0.3), Vector3(0.02, 0.32, -0.04), Vector3(-0.3, 0.08, 0.04), Vector3(0.28, 0.1, -0.08)]   # from
	# the hand in --acting-tour-hand=L|R: front, above, from the car's middle, from the window (grips)
var _tour_hand := ""
var _labels := false     # --acting-cam: print what is on screen when it changes ([frames] label <frame> <what>)
var _last_label := ""
var _beat := BEAT        # --acting-beat=<s>: longer silences between the lines
var _first_shot := 0                             # --acting-shots=<first>: skip the earlier shots
## `--acting-sweep`: both resting palms turned through SWEEP degrees, each pose shot from the knee camera
## and the toolbox camera for a second each (tools: export/hand_roll pages for the owner to pick).
var _sweep := false
var _tune: Array = []   # --acting-tune: [name, cm, shot] per photo (arm_back, knee_up), on top of the current values
## The rows: knee turn, knee tip-up, lid turn, lid wrist bend; each row holds the others at the
## current values (KNEE_ROLL/TIP, LID_TURN/BEND, as in PaxActing's knee/lid hands).
const KNEE_TIP := 40
const LID_TURN := -70
const LID_BEND := 25
var _sweep_list: Array = []
const STILL_SHOTS := [[Vector3(-0.32, 0.36, -0.42), Vector3(0.22, -0.02, 0.92)],   # the demo camera
	[Vector3(-0.5, 0.3, 0.8), Vector3(0.37, 0.22, 1.0)],                             # across the bench: profile
	[Vector3(-0.05, 0.44, 0.5), Vector3(0.36, 0.33, 1.05)],                          # head and headrest
	[Vector3(0.45, 0.4, 0.4), Vector3(-0.42, -0.05, 0.92)],                          # the empty half: armrests
	[Vector3(-0.15, 0.3, 0.38), Vector3(0.42, -0.06, 0.66)],                         # right hand on the knee
	[Vector3(0.22, 0.2, 0.33), Vector3(0.46, -0.05, 0.62)],
	[Vector3(-0.22, 0.3, 0.55), Vector3(0.13, -0.08, 0.92)],
	[Vector3(0.12, 0.28, 0.42), Vector3(0.12, 0.05, 0.74)],                           # the lid hand from the front
	[Vector3(0.42, 0.5, 0.7), Vector3(0.11, 0.05, 0.74)],                            # ... from above, his side
	[Vector3(0.3, 0.38, 0.25), Vector3(0.36, 0.28, 1.0)],                            # 9 upper body from the front
	[Vector3(0.78, 0.42, 0.4), Vector3(0.36, 0.28, 1.0)],                            # 10 his right, three-quarter
	[Vector3(0.88, 0.35, 0.95), Vector3(0.3, 0.3, 1.0)],                             # 11 his right side, profile
	[Vector3(0.37, 0.36, 0.3), Vector3(0.37, 0.33, 1.0)],                            # 12 straight on, from the front
	[Vector3(0.05, 0.55, 1.35), Vector3(0.37, 0.3, 0.9)],                            # 13 from behind (rear window), over the head
	[Vector3(-0.2, 0.5, 0.0), Vector3(0.24, 0.0, 0.8)],                            # 14 face, hands and the Elder's stick down to the knees
	[Vector3(0.27, 0.62, 0.0), Vector3(0.27, 0.0, 0.8)]]                           # 15 ... straight from the front: both arms
var _cam: Camera3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--acting-clash":   # what goes through what at the car door (tools/clash_watch.gd)
			var watch: Node = (load("res://tools/clash_watch.gd") as GDScript).new()
			watch.set("refs", refs)
			add_child(watch)
		if a == "--door-lean":   # how upright they open the car door (tools/door_lean.gd)
			var lean: Node = (load("res://tools/door_lean.gd") as GDScript).new()
			lean.set("refs", refs)
			add_child(lean)
		if a == "--body-glide":   # how the body travels on the stairs and to the door (tools/body_glide.gd)
			var glide: Node = (load("res://tools/body_glide.gd") as GDScript).new()
			glide.set("refs", refs)
			add_child(glide)
		if a == "--rail-check":   # the hand on top of the handrail (tools/rail_check.gd)
			var rail: Node = (load("res://tools/rail_check.gd") as GDScript).new()
			rail.set("refs", refs)
			add_child(rail)
		if a == "--hand-check":   # how deep hands and arms are inside legs, seat, bags (tools/hand_check.gd)
			var hands: Node = (load("res://tools/hand_check.gd") as GDScript).new()
			hands.set("refs", refs)
			add_child(hands)
		if a == "--door-poke":   # hands, props, heads through the car door or its body (tools/door_poke.gd)
			var poke: Node = (load("res://tools/door_poke.gd") as GDScript).new()
			poke.set("refs", refs)
			add_child(poke)
		if a.begins_with("--pax-acting="):
			type = a.get_slice("=", 1).to_upper()
		if a.begins_with("--acting-still="):
			_still = a.get_slice("=", 1)
		if a.begins_with("--acting-tour-hand="):
			_tour_hand = a.get_slice("=", 1)
		elif a.begins_with("--acting-tour"):   # ("--acting-tour=BOARD_1,nod": only these)
			_still = "still"
			var only := a.get_slice("=", 1).split(",", false) if a.contains("=") else PackedStringArray()
			for key: String in PaxActing.ACTS.get(type, {}):
				for kv: Array in (PaxActing.ACTS[type][key] as Dictionary).at:
					_tour.append(["%s at %d%%" % [key, roundi(float(kv[0]) * 100.0)], "pose", kv[1]])
				for kv: Array in (PaxActing.ACTS[type][key] as Dictionary).get("then", []):
					_tour.append(["%s after, to %.1f s" % [key, float(kv[0])], "pose", kv[1]])
			for it: Array in PaxActing.IDLES.get(type, PaxActing.IDLES[""]):
				_tour.append(["idle %s" % it[0], "idle", it[0]])
			if not only.is_empty():
				_tour = _tour.filter(func(e: Array) -> bool:
					for o in only:
						if str(e[0]).contains(o):
							return true
					return false)
		if a.begins_with("--acting-tour-part="):   # "2/3": only every third pose (three runs side by side)
			var part := int(a.get_slice("=", 1).get_slice("/", 0)) - 1
			var of := int(a.get_slice("/", 1))
			var some: Array = []
			for i in _tour.size():
				if i % of == part:
					some.append(_tour[i])
			_tour = some
		if a == "--acting-tune":
			_still = "window"
			for shot in [6, 1]:   # both arms from the front; the profile across the bench (back/forward shows)
				for v in range(-1, 6):
					_tune.append(["arm_back", v, shot])
		if a == "--acting-neck":   # the neck rub end poses (PaxActing.NECK_STYLES) from three cameras
			_still = "window"
			_tune.append(["neck", 1, 9])   # warm-up: the hand is still on its way from the knee (shot again below)
			for shot in [0, 9, 10]:
				for v in PaxActing.NECK_STYLES:
					_tune.append(["neck", v, shot])
		if a == "--acting-sweep":
			_sweep = true
			_still = "window"
			for v in range(-50, 51, 10):
				_sweep_list.append(["knee_turn", v, v, KNEE_TIP, LID_TURN, LID_BEND, 5])
			for v in range(0, 51, 10):
				_sweep_list.append(["knee_tip", v, 0, v, LID_TURN, LID_BEND, 5])
			for v in range(-180, 180, 20):
				_sweep_list.append(["lid_turn", v, 0, KNEE_TIP, v, LID_BEND, 7])
			for v in range(0, 41, 10):
				_sweep_list.append(["lid_bend", v, 0, KNEE_TIP, LID_TURN, v, 7])
		if a.begins_with("--acting-frames="):
			_frames = a.get_slice("=", 1)
			_still = "window"   # (skips the pickup cut-in like the stills)
		if a.begins_with("--acting-frames-len="):
			_frames_len = a.get_slice("=", 1).to_float()
		if a.begins_with("--acting-cam="):
			_labels = true
		if a.begins_with("--acting-beat="):
			_beat = a.get_slice("=", 1).to_float()
		if a.begins_with("--acting-shots="):
			_first_shot = a.get_slice("=", 1).to_int()
	_rng.seed = 7
	# BAD/GOOD play at the drop-off, in the alighting cut-in (no mirror view there): left out of the review
	# by default (owner), still there with --acting-parts=BAD,GOOD for a mirror view of the drop-off later.
	var parts := ["BOARD", "IDLE", "TALK1", "TALK2", "BUMP", "ROUGH"]
	if type == "WORKER":   # "wake me if we crash" puts them to sleep (PaxActing.asleep): show it last,
		# then a bump wakes them, they grumble and drop off again, then the goodbye
		parts = ["BOARD", "IDLE", "TALK1", "TALK2", "SLEEP", "BUMP", "ROUGH", "NAP"]
	if type == "PARTIER":
		parts = ["BOARD", "IDLE", "TALK1", "THERE", "TALK2", "BUMP", "ROUGH", "SICK"]
	if type == "STREAMER":   # (the dare and its cheer are events; the goodbyes: the selfie with the driver)
		parts = ["BOARD", "IDLE", "TALK1", "TALK2", "DARE", "DARED", "BUMP", "ROUGH", "GOOD", "BAD"]
	if type == "COUPLE":   # (their goodbyes are worth a look: head on the shoulder)
		parts = ["BOARD", "IDLE", "TALK1", "TALK2", "BUMP", "ROUGH", "GOOD", "BAD"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--acting-parts="):   # only these parts (quick checks), e.g. IDLE or none
			var only := a.get_slice("=", 1).to_upper().split(",", false)
			parts = parts.filter(func(x: String) -> bool: return x in only)
	for part in parts:
		match part:
			"SLEEP":
				_steps.append(["say", ["BOARD", 0]])
			"NAP":
				_steps.append(["wait", 9.0])
			"IDLE" when type == "COUPLE":   # [idle, s, whose: 0 both, 1 him, 2 her]
				for it: Array in [["sulk", 6.5, 0], ["glance", 2.8, 1], ["peek", 3.6, 2], ["sigh", 3.0, 1], ["glance", 2.8, 2], ["peek", 3.6, 1]]:
					_steps.append(["idle", it])
			"IDLE":
				for it: Array in PaxActing.IDLES.get(type, PaxActing.IDLES[""]):
					var span: Vector2 = it[1]
					_steps.append(["idle", [str(it[0]), minf(span.y, 8.0)]])
			"SICK", "THERE", "DARE", "DARED":
				_steps.append(["event", str(part).to_lower()])
			"BUMP":
				_steps.append(["bump", 0.45])
			_:
				var order: Array = range(Passengers.beats(type, part).size())
				if part == "BOARD" and type == "WORKER":   # (BOARD_1 comes later, as SLEEP)
					order.pop_front()
				for i: int in order:
					_steps.append(["say", [part, i]])
	_steps.append(["end", null])


func _physics_process(delta: float) -> void:
	var fares: Node = refs.fares
	var talk: RideTalk = refs.talk
	var cutscenes: Node = refs.cutscenes
	if _labels:   # for the frame review page (tools/acting_frames.ps1 -Parts)
		var lab := "cut-in" if bool(cutscenes.get("busy")) else str(RideTalk.now.get("key", ""))
		if lab != _last_label:
			print("[frames] label ", Engine.get_frames_drawn(), " ", lab)
			_last_label = lab
	if not _started:
		if _still != "" and bool(cutscenes.get("busy")) and str(cutscenes.get("_kind")) == "stairs":
			cutscenes.set("_t", float((cutscenes.get("_times") as Dictionary).end))   # skip it
		if int(fares.get("stage")) == 2 and not bool(cutscenes.get("busy")):   # Stage.ON_BOARD, seated
			_started = true
			_cab_camera(true)
			_wait = 1.5
			print("[acting] on board: ", type)
			if _still == "talk":
				_acting().pinned = {"speaking": true, "look": "driver"}
			elif _still == "thumb":
				_acting().pinned = {"R": "thumb", "look": "driver"}
			elif _still.begins_with("hands:"):   # both hands: --acting-still=hands:lap (knees: leaning forward, as on the line)
				var both := _still.trim_prefix("hands:")
				_acting().pinned = {"L": both, "R": both, "look": "driver"}
				if both == "knees":
					_acting().pinned.merge({"fwd": 0.42, "slump": -0.1})
			elif _still.begins_with("hand:"):   # one hand pose held: --acting-still=hand:mask
				_acting().pinned = {"R": _still.trim_prefix("hand:"), "look": "driver"}
			elif _frames != "":   # sitting looking ahead until the idle starts
				_acting().force_idle("ahead", 999.0)
			elif _still != "":
				_acting().force_idle(_still, 999.0)
				for arg in OS.get_cmdline_user_args():
					if arg.begins_with("--acting-at="):   # hold the idle at that share of its length
						_acting().idle_at = float(arg.get_slice("=", 1))
		return
	if not _tour.is_empty():
		var k := int(_tour_t / TOUR_HOLD)
		var first := fmod(_tour_t, TOUR_HOLD) < delta
		_tour_t += delta
		if k >= _tour.size():
			get_tree().quit()
			return
		var left := TOUR_HOLD - fmod(_tour_t - delta, TOUR_HOLD)
		var e: Array = _tour[k]
		var act := _acting()
		Engine.set_meta("tour_settled", left < 0.36)   # (tools/hand_check.gd --hand-check-tour)
		if first:
			print("[tour] pose ", e[0])
			act.pinned = (e[2] as Dictionary).duplicate() if e[1] == "pose" else {}
			act.idle_at = -1.0 if e[1] == "pose" else 0.5
			act.force_idle("still" if e[1] == "pose" else str(e[2]), 999.0 if e[1] == "pose" else 6.0)
		var shots := TOUR_SHOTS.size() if _tour_hand == "" else HAND_SHOTS.size()
		for i in shots:
			var at := 0.2 * (shots - i)   # the last photo 0.2 s before the next pose
			if left > at - 0.2 and left <= at or (i == 0 and left > at):
				if _tour_hand != "":
					var w: Node3D = (_acting()._arm_at[_tour_hand] as Array)[2]
					var to := (_cam.get_parent() as Node3D).global_transform.affine_inverse() * w.global_position
					_cam.near = 0.02
					_cam.transform = Transform3D(Basis.looking_at(-HAND_SHOTS[i], Vector3.FORWARD if i == 1 else Vector3.UP), to + HAND_SHOTS[i])
				else:
					var ts: Array = _shot(TOUR_SHOTS[i])
					_cam.transform = Transform3D(Basis.looking_at(ts[1] - ts[0]), ts[0])
			if left <= at - 0.1 and left + delta > at - 0.1:
				print("[tour] ", Engine.get_frames_drawn(), " ", TOUR_SHOTS[i] if _tour_hand == "" else i, " ", e[0])
		return
	if not _tune.is_empty():
		_still_t += delta
		var i := int((_still_t - 3.0) / 1.0)
		if i >= _tune.size():
			get_tree().quit()
		elif i >= 0:
			var e: Array = _tune[i]   # [name, cm]
			var act := _acting()
			act.tune_lid = Vector3(0.0, 0.0, e[1] / 100.0) if e[0] == "arm_back" else Vector3.ZERO
			act.tune_knee = Vector3(0.0, e[1] / 100.0, 0.0) if e[0] == "knee_up" else Vector3.ZERO
			act.pinned = {"look": Vector2(0.0, 0.18)}
			if e[0] == "neck":
				act.neck_style = int(e[1])
				act.pinned = {"R": "neck", "look": Vector2(0.1, 0.35)}
			var sh: Array = _shot(int(e[2]))
			_cam.transform = Transform3D(Basis.looking_at(sh[1] - sh[0]), sh[0])
			if fmod(_still_t - 3.0, 1.0) > 0.85 and fmod(_still_t - 3.0 - delta, 1.0) <= 0.85:
				print("[tune] frame ", Engine.get_frames_drawn(), " ", e[0], " ", e[1], " ", e[2])
				if e[0] == "neck":   # where the joints are (person space) to see which way the elbow points
					var p: Node3D = (refs.car as Node3D).call("passenger")
					var sk := Models._skeleton(p)
					var rel := p.global_transform.affine_inverse()
					print("[neck] target ", (_acting()._target["R"] as Node3D).position.snapped(Vector3.ONE * 0.01),
						" pole ", (_acting()._pole["R"] as Node3D).position.snapped(Vector3.ONE * 0.01),
						" shoulder ", _acting()._bone_at("UpperArm.R").snapped(Vector3.ONE * 0.01),
						" head ", _acting()._bone_at("Head").snapped(Vector3.ONE * 0.01))
					for bn in []:
						print("[neck] ", bn, " ", (rel * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bn))).origin).snapped(Vector3.ONE * 0.01))
		return
	if _sweep:
		_still_t += delta
		var i := int((_still_t - 3.0) / 1.0)
		if i >= _sweep_list.size():
			get_tree().quit()
		elif i >= 0:
			var e: Array = _sweep_list[i]   # [name, value, knee roll, knee tip, lid turn, lid bend, shot]
			var act := _acting()
			act.raw_aim = true
			act.roll = {"R": deg_to_rad(e[2]), "L": deg_to_rad(e[4])}
			act.pitch = {"R": deg_to_rad(e[3]), "L": deg_to_rad(e[5])}
			act.pinned = {"look": Vector2(0.0, 0.18)}
			var sh: Array = _shot(int(e[6]))
			_cam.transform = Transform3D(Basis.looking_at(sh[1] - sh[0]), sh[0])
			if fmod(_still_t - 3.0, 1.0) > 0.85 and fmod(_still_t - 3.0 - delta, 1.0) <= 0.85:
				print("[sweep] frame ", Engine.get_frames_drawn(), " ", e[0], " ", e[1])
		return
	if _frames != "":   # 2 s resting, the idle once, 1.5 s after it
		_still_t += delta
		var sh: Array = _shot(_first_shot)
		_cam.transform = Transform3D(Basis.looking_at(sh[1] - sh[0]), sh[0])
		if _still_t >= 2.0 and _still_t - delta < 2.0:
			_acting().force_idle(_frames, _frames_len)
			print("[frames] start ", Engine.get_frames_drawn())
		if _still_t >= 3.5 + _frames_len:
			print("[frames] end ", Engine.get_frames_drawn())
			get_tree().quit()
		return
	if _joints:   # the slider window stays open
		if _jt == null:
			_joints_ui()
		_joints_tick()
		return
	if _still != "":
		_still_t += delta
		var shot := int((_still_t - 3.0) / 1.0) + _first_shot
		if shot >= STILL_SHOTS.size():
			get_tree().quit()
		elif shot >= 0:
			if "--acting-debug" in OS.get_cmdline_user_args():
				var p: Node3D = (refs.car as Node3D).call("passenger")
				var sk := Models._skeleton(p)
				var bench: Node3D = (refs.car as Node3D).call("bench")
				if bench:
					var rel := p.global_transform.affine_inverse()
					print("[acting] bench +x in person space ", (rel.basis * bench.global_transform.basis.x).normalized().snapped(Vector3.ONE * 0.01),
						" bench at ", (rel * bench.global_position).snapped(Vector3.ONE * 0.01),
						" lid normal in skeleton ", _acting()._bench_dir(PaxActing._lid_normal()).snapped(Vector3.ONE * 0.01))
				for h in ["L", "R"]:
					var w := sk.find_bone("Wrist." + h)
					var tgt: Node3D = _acting()._target[h]
					print("[acting] wrist ", h, " misses its target by ",
						snappedf(((sk.global_transform * sk.get_bone_global_pose(w)).origin - tgt.global_position).length(), 0.001), " m")
			var sh: Array = _shot(shot)
			_cam.transform = Transform3D(Basis.looking_at(sh[1] - sh[0]), sh[0])
		return
	if _steps.is_empty():
		if _ending and bool(cutscenes.get("busy")):
			_getting_out = true
		elif _getting_out:   # (not by the stage: the test ride may already have the next offer)
			print("[acting] done")
			if _labels:   # (after the getting out: the pages show that too)
				print("[frames] end ", Engine.get_frames_drawn())
			get_tree().quit()   # (the test ride would take the next offer)
		return
	if talk.busy() or bool(cutscenes.get("busy")):
		return
	_wait -= delta
	if _wait > 0.0:
		return
	var step: Array = _steps.pop_front()
	match str(step[0]):
		"say":
			var part: String = step[1][0]
			var keys: Array = Passengers.beats(type, part)[int(step[1][1])]
			var fare: Dictionary = fares.get("fare")
			print("[acting] ", part, " ", keys)
			talk.play(Passengers.lines(keys, bool(fare.get("female", false)), Models.is_female(Career.look), str(fares.call("_couple")),
				bool(fare.get("partner_same", false))), "talk", true)
			_wait = _beat + (14.0 if keys == Passengers.beats(type, "BOARD")[0] and type == "WORKER" else 0.0) + PaxActing.after_line(type, str(keys[-1]))
		"wait":
			print("[acting] wait ", step[1])
			_wait = float(step[1])
		"idle":
			var act := _acting()
			print("[acting] idle ", step[1])
			var whose := int(step[1][2]) if step[1].size() > 2 else 1
			if act and whose != 2:
				act.force_idle(str(step[1][0]), float(step[1][1]))
			if act and whose != 1:
				act._partner().force_idle(str(step[1][0]), float(step[1][1]))
			_wait = float(step[1][1]) + 1.0
		"event":
			print("[acting] event ", step[1])
			var pax := _acting()
			if pax:
				pax.event(str(step[1]))
			_wait = float(PaxActing.EVENTS[step[1]]) + 1.0
		"bump":
			print("[acting] bump")
			var car: Node3D = refs.car
			car.set("_lean_vel", Vector2(-3.5, 2.0))
			car.emit_signal("crashed", float(step[1]))   # (the rough lines come next)
			_wait = 0.4
		"end":
			print("[acting] drop-off")
			_cab_camera(false)
			_ending = true
			fares.set("_test_ride", 0.0)   # the test ride now parks at the drop-off: the cut-in


func _acting() -> PaxActing:
	var car: Node3D = refs.car
	var p: Node3D = car.call("passenger")
	return p.get_node_or_null("Acting") as PaxActing if p else null


## The camera in the cab looking back at the bench (main view), or back to the chase camera.
func _cab_camera(on: bool) -> void:
	var car: Node3D = refs.car
	if on:
		_cam = Camera3D.new()
		_cam.fov = 62.0
		_cam.cull_mask = 0xFFFFF & ~CarFx.LAYERS_OUTSIDE & ~CarFx.LAYER_DRIVER   # not the taxi's outer shell, not the driver
		var body: Node3D = car.call("body")
		body.add_child(_cam)
		_cam.transform = Transform3D(Basis.looking_at(CAB_LOOK + SEAT_MOVE - CAB_CAM), CAB_CAM)
		if type == "COUPLE":
			_cam.fov = 66.0
			_cam.transform = Transform3D(Basis.looking_at(Vector3(0.02, 0.06, 0.92) - Vector3(0.0, 0.4, -0.12)), Vector3(0.0, 0.4, -0.12))   # (Fares.CAB_CAM_TWO)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--acting-cam="):   # one of STILL_SHOTS instead (tools/acting_frames.ps1 -Parts)
				var sh: Array = _shot(a.get_slice("=", 1).to_int())
				_cam.transform = Transform3D(Basis.looking_at(sh[1] - sh[0]), sh[0])
		_cam.make_current()
		_clear_view(type == "COUPLE" or _labels)   # (frame pages, --acting-cam: the whole picture, no HUD over it)
	elif _cam:
		_clear_view(false)
		(refs.cam as Camera3D).make_current()
		_cam.queue_free()
		_cam = null


## The couple fill the whole bench: the HUD's job card would hide her face. The HUD off, the subtitles at the bottom.
func _clear_view(on: bool) -> void:
	var hud: CanvasLayer = get_tree().current_scene.get("_hud")
	(refs.talk as RideTalk).in_bar = on
	if hud:
		hud.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
		hud.visible = not on
		var mirror: CanvasLayer = hud.get("mirror")
		if mirror and _labels:   # (frame pages: the mirror inset sat over the passenger's head)
			mirror.visible = not on


# --- Joint sliders (--acting-joints with --acting-still=<idle>) -------------------------------------------
## A window on the seated pose: a slider per arm/hand joint turn (JointTurns, on top of the game's pose),
## the moment of the idle, camera presets + orbit. Copy -> lines the owner pastes back.
## powershell -NoProfile -File tools/acting_joints.ps1 -Type VIP -Idle glove

var _joints := "--acting-joints" in OS.get_cmdline_user_args()
var _jt: JointTurns
var _jvals := {}        # "L UpperArm raise" -> degrees
var _cam_v := {"yaw": 180.0, "pitch": 3.0, "dist": 0.7, "height": 0.33}
const JOINTS := ["Shoulder", "UpperArm", "LowerArm", "Wrist"]
const JOINT_NAMES := {"Shoulder": "shoulder blade", "UpperArm": "upper arm (at the shoulder)", "LowerArm": "forearm (at the elbow)", "Wrist": "hand (at the wrist)"}
const TURN_NAMES := ["raise / lower", "swing forward / back", "turn in / out", "twist along"]


func _joints_ui() -> void:
	var p: Node3D = (refs.car as Node3D).call("passenger")
	var sk := Models._skeleton(p)
	_jt = JointTurns.new()
	sk.add_child(_jt)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -430.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.1, 0.92)
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 1)
	scroll.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var copy := Button.new()
	copy.text = "Copy values"
	top.add_child(copy)
	var reset := Button.new()
	reset.text = "Reset all"
	top.add_child(reset)
	var sliders: Array = []
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_joints_text())
		print("[joints] " + _joints_text().replace("\n", " | "))
		copy.text = "Copied!")
	reset.pressed.connect(func() -> void:
		for e: Array in sliders:
			(e[0] as HSlider).value = float(e[1])
		copy.text = "Copy values")
	var head := func(t: String) -> void:
		var l := Label.new()
		l.text = t
		l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
		box.add_child(l)
	var add := func(label: String, lo: float, hi: float, start: float, step: float, on_change: Callable) -> void:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 13)
		box.add_child(l)
		var sl := HSlider.new()
		sl.min_value = lo
		sl.max_value = hi
		sl.step = step
		sl.value = start
		sl.custom_minimum_size = Vector2(390, 16)
		box.add_child(sl)
		var show := func(x: float) -> void:
			l.text = "%s: %s" % [label, ("%.2f" % x) if step < 1.0 else ("%d" % int(x))]
		show.call(start)
		sl.value_changed.connect(func(x: float) -> void:
			show.call(x)
			on_change.call(x)
			copy.text = "Copy values")
		sliders.append([sl, start])
	head.call("Moment in the idle")
	var act := _acting()
	add.call("share of the idle (0.18-0.86 = index to pinky)", 0.0, 1.0, act.idle_at if act.idle_at >= 0.0 else 0.5, 0.01,
		func(x: float) -> void: _acting().idle_at = x)
	if _still == "hand:mask":
		head.call("Mask fingers")
		add.call("spread: index one way, the rest the other (degrees; + or -)", -40.0, 40.0, _acting().mask_spread, 1.0,
			func(x: float) -> void:
				_acting().mask_spread = x
				_jvals["mask spread"] = x)
	for side in ["L", "R"]:
		head.call("Her %s arm (degrees, on top of the game's pose)" % ("LEFT" if side == "L" else "RIGHT"))
		for j: String in JOINTS:
			if sk.find_bone("%s.%s" % [j, side]) < 0:
				continue
			for k in 4:
				var key := "%s %s %s" % [side, j, ["raise", "swing", "turn", "twist"][k]]
				_jvals[key] = 0.0
				add.call("%s: %s" % [JOINT_NAMES[j], TURN_NAMES[k]], -120.0, 120.0, 0.0, 1.0,
					func(x: float) -> void: _jvals[key] = x)
				_jsliders[key] = (sliders.back() as Array)[0]
	head.call("Camera")
	var presets := HBoxContainer.new()
	box.add_child(presets)
	for pr: Array in [["front", 180.0, 3.0, 0.7], ["her right", 235.0, 8.0, 0.75], ["her left", 125.0, 8.0, 0.75], ["above", 180.0, 40.0, 0.7], ["side", 270.0, 5.0, 0.8]]:
		var b := Button.new()
		b.text = pr[0]
		presets.add_child(b)
		b.pressed.connect(func() -> void:
			_set_cam_slider("yaw", pr[1])
			_set_cam_slider("pitch", pr[2])
			_set_cam_slider("dist", pr[3]))
	for c: Array in [["yaw", "around", 0.0, 360.0, 1.0], ["pitch", "up / down", -60.0, 80.0, 1.0], ["dist", "distance", 0.25, 1.6, 0.01], ["height", "look-at height", 0.0, 0.6, 0.01]]:
		var key: String = c[0]
		add.call("Camera: " + str(c[1]), c[2], c[3], _cam_v[key], c[4], func(x: float) -> void: _cam_v[key] = x)
		_cam_sliders[key] = (sliders.back() as Array)[0]
	_joints_preset()


var _cam_sliders := {}
var _jsliders := {}   # "L UpperArm raise" -> its slider


## `--joints=L UpperArm raise=40;R Wrist twist=-20`: start with these values (reopen a pasted set)
func _joints_preset() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--joints="):
			for part in a.trim_prefix("--joints=").split(";"):
				var kv := part.split("=")
				if kv.size() == 2 and _jsliders.has(kv[0].strip_edges()):
					(_jsliders[kv[0].strip_edges()] as HSlider).value = kv[1].to_float()


func _set_cam_slider(key: String, v: float) -> void:
	(_cam_sliders[key] as HSlider).value = v


func _joints_tick() -> void:
	if _jt == null:
		return
	var nd: Node = refs.get("needs")
	if nd:   # the driver stays fresh while the owner poses (tiredness blinked the screen, then a blackout)
		nd.set("fatigue", 0.0)
		nd.set("hunger", 0.0)
		nd.set("rage", 0.0)
	if not _still.begins_with("hand:") and _acting()._idle != _still:   # the forced idle runs out: keep it on
		var at := _acting().idle_at
		_acting().force_idle(_still, 999.0)
		_acting().idle_at = at
	var sk := _jt.get_skeleton()
	if sk and _jt.get_index() != sk.get_child_count() - 1:
		sk.move_child(_jt, -1)   # after every other modifier (IK, HandAim)
	var t := {}
	for key: String in _jvals:
		var parts := key.split(" ")
		if parts.size() != 3:   # (not a joint: "mask spread")
			continue
		var bn := "%s.%s" % [parts[1], parts[0]]
		var v: Vector4 = t.get(bn, Vector4.ZERO)
		var i := ["raise", "swing", "turn", "twist"].find(parts[2])
		v[i] = float(_jvals[key])
		t[bn] = v
	_jt.turns = t
	var look := Vector3(0.37, float(_cam_v.height), 1.0)   # the passenger's chest (car body space)
	var yaw := deg_to_rad(float(_cam_v.yaw))
	var pitch := deg_to_rad(float(_cam_v.pitch))
	var pos := look + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * float(_cam_v.dist)
	_cam.transform = Transform3D(Basis.looking_at(look - pos), pos)


func _joints_text() -> String:
	var lines := ["joints %s %s at %.2f" % [type, _still, _acting().idle_at]]
	for key: String in _jvals:
		if absf(float(_jvals[key])) > 0.5:
			lines.append("%s = %d" % [key, int(_jvals[key])])
	return "\n".join(lines)


## STILL_SHOTS[i], moved with the bench (SEAT_MOVE).
static func _shot(i: int) -> Array:
	var sh: Array = STILL_SHOTS[i]
	var eye: Vector3 = sh[0]
	# (a camera in the back cab moves with the bench; one in front of the partition stays, only its aim moves)
	return [eye + SEAT_MOVE if eye.z > 0.35 else eye, (sh[1] as Vector3) + SEAT_MOVE]
