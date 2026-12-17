extends SceneTree
## The Tourist's backpack moves alone, no car in the way (PackMoves; --bag = the Shady's sports bag, BagMoves): both bodies from two sides in one film.
##   & $g --path . --write-movie <x>.avi --fixed-fps 30 --quit-after 330 --script res://tools/render_pack.gd -- [out] [--models=0,6]
## --strap = close up, following the hand into the strap (tools/strap_frames.py makes the page), and prints where each arm
## crosses its strap's loop ([thread]). "out" = getting out (the pack put on) instead of getting in; --close = the upper body; --clash = print what of the pack
## goes through the person (tools/clash.gd; run it headless).

const Clash := preload("res://tools/clash.gd")
const VIEWS := [Vector3(-1.0, 0.25, -1.3), Vector3(1.0, 0.25, 1.0)]   # person space: front left, behind right
var _acts := []
var _t := 0.0
var _out := false
var _clash := false
var _bag := false
var _strap := false
var _lenses := []
var _last := {}   # each body's pack a frame ago: how fast it goes ([speed] m/s; a jump shows as a spike)
var _close := false   # --close: the upper body only


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var models := [0, 6]
	for a in OS.get_cmdline_user_args():
		_out = _out or a == "out"
		_close = _close or a == "--close"
		_clash = _clash or a == "--clash"
		_strap = _strap or a == "--strap"
		if a == "--bag":
			_bag = true
			models = [1, 6]
		if a.begins_with("--models="):
			models = Array(a.get_slice("=", 1).split(",")).map(func(x: String) -> int: return x.to_int())
	var size := root.size
	for m in models.size():
		var world := World3D.new()
		for v in VIEWS.size():
			var c := SubViewportContainer.new()
			c.position = Vector2(size.x * v / 2.0, size.y * m / float(models.size()))
			root.add_child(c)
			var vp := SubViewport.new()
			vp.size = Vector2i(size.x / 2, size.y / models.size())
			vp.world_3d = world
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			c.add_child(vp)
			var lens := Camera3D.new()
			lens.fov = 30.0
			vp.add_child(lens)
			_lenses.append([lens, m, v])
			var mid := Vector3(0, 1.15, 0) if _close else Vector3(0, 0.95, 0)
			lens.look_at_from_position((VIEWS[v] as Vector3).normalized() * (1.9 if _close else 3.6) + mid, mid)
			if v == 0:
				_stage(vp, models[m])
	process_frame.connect(_step)


func _stage(vp: SubViewport, model: int) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.47, 0.52)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	vp.add_child(env)
	for r in [Vector3(-45, -35, 0), Vector3(30, 150, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = r
		sun.light_energy = 0.9
		vp.add_child(sun)
	var p := Models.person(Models.make_look(model, 2, 0, 5, Models.STYLE_HOOD) if _bag else Models.make_look(model, 2, 0))
	p.scale = Vector3.ONE * Models.size_of(p)
	vp.add_child(p)
	var pack: Node3D = PaxProps.make("bag") if _bag else Tourist.worn_pack(p)
	vp.add_child(pack)
	if not _bag and not _strap:   # (the camera would hide the hand)
		p.add_child(Tourist.Sling.new(p))
	var b: LoadMoves = BagMoves.new(p, "R", pack) if _bag else PackMoves.new(p, "R", pack)
	b.to_taxi = Vector3.FORWARD
	b.to_front = Vector3.RIGHT
	b.origin = func(_at: float) -> Vector3: return Vector3.ZERO
	var door := func() -> Array: return [Vector3(0.45, 1.0, -0.2), Vector3.FORWARD, Vector3.RIGHT, "fist"]
	b.grips.merge({"rail": door, "handle": door, "edge": door, "camera": func() -> Vector3: return p.global_transform * Vector3(-0.12, 1.15, -0.28)})
	if _out:
		b.fetch(1.0, 1.0 + b.close_time, 6.7, 135.0)
		b.ready(1.0)
	else:
		b.stow(1.0, 135.0)
		b.ready(1.0)
	_acts.append(b)


## How far along the arm (0 shoulder, 1 elbow, 2 wrist, 3 fingertips) it goes through the loop of strap `i` (the strap closed by
## the panel between its ends); + = out towards its own side. Empty = not through it.
func _threads(b: LoadMoves, w: String, i: int) -> Array:
	var pts: Array = b.pack._at[i]
	if pts.is_empty():
		return []
	var out := b.pack.global_basis.x * (-1.0 if i == 0 else 1.0)
	var h := b.side_of(w)
	var arm := []
	for bone: String in ["UpperArm.", "LowerArm.", "Wrist.", "Middle4."]:
		arm.append(((b.person.find_child("ThreadProbe" + bone[0] + h, true, false)) as Node3D).global_position)
	var hits := []
	for k in 3:
		for j in (pts.size() - 1) * 2:   # (the sheet between the strap and the panel's line from one end to the other)
			var c := j / 2
			var a0: Vector3 = (pts[0] as Vector3).lerp(pts[-1], c / float(pts.size() - 1))
			var a1: Vector3 = (pts[0] as Vector3).lerp(pts[-1], (c + 1) / float(pts.size() - 1))
			var hit: Variant = Geometry3D.segment_intersects_triangle(arm[k], arm[k + 1], a0, pts[c], pts[c + 1]) if j % 2 == 0 \
				else Geometry3D.segment_intersects_triangle(arm[k], arm[k + 1], a0, pts[c + 1], a1)
			if hit != null:
				var way := 1 if ((arm[k + 1] as Vector3) - (arm[k] as Vector3)).dot(out) > 0.0 else -1
				hits.append(snappedf(k + (arm[k] as Vector3).distance_to(hit) / (arm[k] as Vector3).distance_to(arm[k + 1]), 0.01) * way)
	return hits


func _probe(p: Node3D) -> void:   # (bone attachments: after the arm's modifiers)
	var sk := Models._skeleton(p)
	for h: String in ["L", "R"]:
		for bone: String in ["UpperArm.", "LowerArm.", "Wrist.", "Middle4."]:
			var at := BoneAttachment3D.new()
			at.name = "ThreadProbe" + bone[0] + h
			sk.add_child(at)
			at.bone_name = bone + h


func _follow() -> void:
	for l: Array in _lenses:
		var b: LoadMoves = _acts[l[1]]
		var late := _t - 1.0 - b.close_time > 1.9   # (then the other arm's turn)
		var at: Vector3 = b.person.global_transform * Vector3((-1.0 if late else 1.0) * b.n * 0.1, 1.12, 0.0 if late else -0.14)
		var from := [Vector3(-0.75, 0.5, -1.1), Vector3(-0.35, 0.95, 0.9)]
		if late:
			from = [Vector3(-1.2, 0.25, 0.35), Vector3(-0.9, 0.3, -0.9)]
		(l[0] as Camera3D).look_at_from_position(at + b.person.global_basis.orthonormalized() * ((from[l[2]] as Vector3).normalized() * 1.45), at)


func _step() -> void:
	_t += 1.0 / 30.0
	for b: LoadMoves in _acts:
		b.frame(_t)
		if _strap and b.pack is Tourist.Pack:
			var mid := b.pack.global_transform * Vector3(0, 0.23, 0)
			print("[speed] %d %.2f %.1f" % [b.person.get_meta("model"), _t - 1.0 - b.close_time, (mid - (_last.get(b, mid) as Vector3)).length() * 30.0])
			_last[b] = mid
			if not b.person.find_child("ThreadProbeUR", true, false):
				_probe(b.person)
			else:
				print("[thread] %d %.2f N %s F %s" % [b.person.get_meta("model"), _t - 1.0 - b.close_time, _threads(b, "N", b._index("N")), _threads(b, "F", b._index("F"))])
		if not _out:
			b.fly(_t - 1.0 - b.throw_at, Transform3D(Basis(Vector3.RIGHT, 0.14).scaled(Vector3.ONE * 0.72), Vector3(0.3, 0.25, -1.2)))
		if _clash and roundi(_t * 30.0) % 3 == 0:
			var who: Array = Clash.person(b.person)
			print("[clash] %d %+.2f %s" % [b.person.get_meta("model"), _t - 1.0,
				Clash.text(Clash.crossings(Clash.thing(b.pack, [b.pack.get("_mesh")]), Clash.solid(who[0]), PackedStringArray(), who[1]))])
	if _strap:
		_follow()
