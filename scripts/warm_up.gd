class_name WarmUp extends Node
## Gets everybody's bodies ready in the first seconds after the launch (title screen), one small job a frame.
## The first time a body model is used its meshes are reshaped and things are fitted to it (Models, ElderBody, Hoodie,
## PartyGlow, HeadRing, Tourist, Soles; kept in their static caches), 60-250 ms each: done at a stop, that was a hitch
## right before the stairs cut-in. Also loads the props. One node under the root, outlives scene reloads.
##
## On the main thread on purpose: people share meshes, and making or freeing one on another thread touches the same
## mesh's connections as the game does (tried 2026-12-20: hangs, and a crash that may have been it).

static var _started := false
static var share := 0.0      # 0..1 done (the studio splash shows it)
static var finished := false   # all done, or never started
static var budget_us := 8000   # time per frame for jobs (more while the studio splash hides the screen)
static var _kept: Array[Material] = []   # a shader is dropped with its last material, and rebuilt (25 ms) for the next
var _files: Array[String] = []
var _jobs: Array[Callable] = []
var _from := 0
var _total := 1
var _worst := 0


static func start(tree: SceneTree) -> void:
	if _started or not Models.ENABLED or "--no-warm-up" in OS.get_cmdline_user_args():   # (the flag: to compare without it)
		if not _started:
			finished = true
		return
	_started = true
	var w := WarmUp.new()
	w.name = "WarmUp"
	tree.root.add_child.call_deferred(w)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_from = Time.get_ticks_msec()
	_files.assign(Models.PEOPLE + PaxProps.FILES + [Tourist.CAMERA, Tourist.BACKPACK])
	for path in _files:
		ResourceLoader.load_threaded_request(path)   # (the engine's own loader)
	for m in Models.PEOPLE.size():
		_jobs.append(_body.bind(m, 0, ""))
		for skin: int in [3, 4, 5]:   # (lips and nose by skin: Mouth.FEATURES; the rest share one)
			_jobs.append(_face.bind(m, skin))
	_jobs.append(LipTrack.at.bind("", 0.0))   # (reads the mouths' file)
	_jobs.append(_camera)
	for id: String in Radio.TRACKS.crown + Radio.TRACKS.palace + Radio.AWARDS + ["noise_fm"]:   # (else the Radio app's first opening waits for them)
		_jobs.append(Radio._stream.bind(id))
	for type: String in Passengers.TYPES:
		var row: Dictionary = Passengers.TYPES[type]
		var style := int(row.get("style", 0))
		if style == 0 and type != "TOURIST":
			continue
		for m: int in (row.m as Array) + (row.f as Array):
			if type == "ELDER":   # every haircut (picked by the outfit's seed)
				for i in 16:
					for skin: int in ([5] if i % 2 == 1 else [0, 3, 4]):
						_jobs.append(_elder.bind(m, skin, i / 2))
			_jobs.append(_body.bind(m, style, type))
	_total = _files.size() + _jobs.size()


func _process(_delta: float) -> void:
	for path: String in _files.duplicate():
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var ps := ResourceLoader.load_threaded_get(path)   # (held: _scene() finds it in the cache)
			if ps:
				Models._scene(path)
			_files.erase(path)
	if not _files.is_empty():
		share = 1.0 - float(_files.size() + _jobs.size()) / _total
		return
	var t := Time.get_ticks_usec()
	while not _jobs.is_empty() and Time.get_ticks_usec() - t < budget_us:
		(_jobs.pop_front() as Callable).call()
	_worst = maxi(_worst, Time.get_ticks_usec() - t)
	share = 1.0 - float(_files.size() + _jobs.size()) / _total
	if _jobs.is_empty():
		if "--perf" in OS.get_cmdline_user_args():
			print("[perf] bodies ready after %d ms, longest job %d ms" % [Time.get_ticks_msec() - _from, _worst / 1000])
		finished = true
		queue_free()


## Closed while still loading: a file asked for on the loader's thread and never picked up leaks.
func _exit_tree() -> void:
	for path in _files:
		ResourceLoader.load_threaded_get(path)
	_files.clear()
	_jobs.clear()


func _body(m: int, style: int, type: String) -> void:
	var p := Models.person(Models.make_look(m, 0, 0, 0, style), "")
	Soles.measure(p)
	if m in Passengers.TYPES.COUPLE.f:
		SwingBag.warm(p)   # (her legs, for the bag lying on them)
	if type == "TOURIST":
		Tourist._fit(p)
	if style > 0:
		_keep(p)
	p.free()


func _face(m: int, skin: int) -> void:
	Models.person(Models.make_look(m, skin, 0, 0, 0), "").free()


func _elder(m: int, skin: int, outfit: int) -> void:
	var model := Models._scene(Models.PEOPLE[m]).instantiate() as Node3D
	Models._long_arms(model)
	ElderBody.wear(model, m >= 6, skin in ElderBody.CURLY_SKINS, outfit)
	var holder := Node3D.new()
	holder.set_meta("model", m)
	holder.set_meta("skin", skin)
	holder.add_child(model)
	Mouth.wear(holder)
	holder.free()


func _camera() -> void:
	var cam := Tourist.Cam.new()
	_keep(cam)
	cam.free()


func _keep(node: Node) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var all: Array = [mi.material_override]
		for s in (mi.mesh.get_surface_count() if mi.mesh else 0):
			all.append(mi.get_active_material(s))
		for m: Material in all:
			if m and not m in _kept:
				_kept.append(m)
