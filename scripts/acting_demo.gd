class_name ActingDemo
extends Node
## `-- --new-game --auto-traits --test-fare --pax-acting=<TYPE>` (tools/render_acting.ps1): one passenger
## type's acting for review (docs/passenger_acting_plan.md section 5). The test ride picks them up (the
## boarding cut-in), then the taxi waits at the stop while a camera in the cab looks at the back bench
## (the rear-view mirror inset still shows what the player sees) and the demo plays every one of their
## lines in turn, the idle actions, a bump; then the drop-off cut-in. Prints [acting] lines.

const CAB_CAM := Vector3(-0.32, 0.36, -0.42)     # car body space: by the driver's headrest, through the partition
const CAB_LOOK := Vector3(0.22, -0.02, 0.92)     # the passenger's middle
const BEAT := 2.2                                # seconds of silence after each line

var refs := {}
var type := "WORKER"
var _steps: Array = []                           # [what, arg] still to do
var _wait := 0.0
var _started := false
var _ending := false
## `--acting-still=<idle>` (doze_back, neck, window...): no lines; skips the pickup cut-in, holds that
## idle and takes a few camera shots of it (render with --write-movie), then quits.
var _still := ""
var _still_t := 0.0
var _frames := ""        # --acting-frames=<idle>: one camera (--acting-shots), the idle played once in real time
var _frames_len := 7.0   # (--acting-frames-len=<s>), frames for tools/acting_frames.ps1 (frame-by-frame review)
var _labels := false     # --acting-cam: print what is on screen when it changes ([frames] label <frame> <what>)
var _last_label := ""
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
	[Vector3(0.05, 0.55, 1.35), Vector3(0.37, 0.3, 0.9)]]                            # 13 from behind (rear window), over the head
var _cam: Camera3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pax-acting="):
			type = a.get_slice("=", 1).to_upper()
		if a.begins_with("--acting-still="):
			_still = a.get_slice("=", 1)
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
		if a.begins_with("--acting-shots="):
			_first_shot = a.get_slice("=", 1).to_int()
	_rng.seed = 7
	# BAD/GOOD play at the drop-off, in the alighting cut-in (no mirror view there): left out of the review
	# by default (owner), still there with --acting-parts=BAD,GOOD for a mirror view of the drop-off later.
	var parts := ["BOARD", "IDLE", "TALK1", "TALK2", "BUMP", "ROUGH"]
	if type == "WORKER":   # "wake me if we crash" puts them to sleep (PaxActing.asleep): show it last,
		# then a bump wakes them, they grumble and drop off again, then the goodbye
		parts = ["BOARD", "IDLE", "TALK1", "TALK2", "SLEEP", "BUMP", "ROUGH", "NAP"]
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
			"IDLE":
				for it: Array in PaxActing.IDLES.get(type, PaxActing.IDLES[""]):
					var span: Vector2 = it[1]
					_steps.append(["idle", [str(it[0]), minf(span.y, 8.0)]])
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
			elif _frames != "":   # sitting looking ahead until the idle starts
				_acting().force_idle("ahead", 999.0)
			elif _still != "":
				_acting().force_idle(_still, 999.0)
				for arg in OS.get_cmdline_user_args():
					if arg.begins_with("--acting-at="):   # hold the idle at that share of its length
						_acting().idle_at = float(arg.get_slice("=", 1))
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
			var sh: Array = STILL_SHOTS[int(e[2])]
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
			var sh: Array = STILL_SHOTS[int(e[6])]
			_cam.transform = Transform3D(Basis.looking_at(sh[1] - sh[0]), sh[0])
			if fmod(_still_t - 3.0, 1.0) > 0.85 and fmod(_still_t - 3.0 - delta, 1.0) <= 0.85:
				print("[sweep] frame ", Engine.get_frames_drawn(), " ", e[0], " ", e[1])
		return
	if _frames != "":   # 2 s resting, the idle once, 1.5 s after it
		_still_t += delta
		var sh: Array = STILL_SHOTS[_first_shot]
		_cam.transform = Transform3D(Basis.looking_at(sh[1] - sh[0]), sh[0])
		if _still_t >= 2.0 and _still_t - delta < 2.0:
			_acting().force_idle(_frames, _frames_len)
			print("[frames] start ", Engine.get_frames_drawn())
		if _still_t >= 3.5 + _frames_len:
			print("[frames] end ", Engine.get_frames_drawn())
			get_tree().quit()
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
			var sh: Array = STILL_SHOTS[shot]
			_cam.transform = Transform3D(Basis.looking_at(sh[1] - sh[0]), sh[0])
		return
	if _steps.is_empty():
		if _ending and int(fares.get("stage")) == 0 and not bool(cutscenes.get("busy")):
			print("[acting] done")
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
			talk.play(Passengers.lines(keys, bool(fare.get("female", false)), Models.is_female(Career.look), "mf",
				bool(fare.get("partner_same", false))), "talk", true)
			_wait = BEAT + (14.0 if keys == Passengers.beats(type, "BOARD")[0] and type == "WORKER" else 0.0)
		"wait":
			print("[acting] wait ", step[1])
			_wait = float(step[1])
		"idle":
			var act := _acting()
			print("[acting] idle ", step[1][0])
			if act:
				act.force_idle(str(step[1][0]), float(step[1][1]))
			_wait = float(step[1][1]) + 1.0
		"bump":
			print("[acting] bump")
			var car: Node3D = refs.car
			car.set("_lean_vel", Vector2(-3.5, 2.0))
			car.emit_signal("crashed", float(step[1]))   # (the rough lines come next)
			_wait = 0.4
		"end":
			print("[acting] drop-off")
			if _labels:
				print("[frames] end ", Engine.get_frames_drawn())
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
		_cam.cull_mask = 0xFFFFF & ~2 & ~CarFx.LAYER_DRIVER   # not the taxi's outer shell, not the driver
		var body: Node3D = car.call("body")
		body.add_child(_cam)
		_cam.transform = Transform3D(Basis.looking_at(CAB_LOOK - CAB_CAM), CAB_CAM)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--acting-cam="):   # one of STILL_SHOTS instead (tools/acting_frames.ps1 -Parts)
				var sh: Array = STILL_SHOTS[a.get_slice("=", 1).to_int()]
				_cam.transform = Transform3D(Basis.looking_at(sh[1] - sh[0]), sh[0])
		_cam.make_current()
	elif _cam:
		(refs.cam as Camera3D).make_current()
		_cam.queue_free()
		_cam = null
