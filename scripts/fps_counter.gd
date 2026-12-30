class_name FpsCounter
extends CanvasLayer
## F3: frames a second, a frame's time and the quality level, just left of the mirror (owner, 2026-12-30), in the menu too.
## Under them what a frame costs the graphics card and the processor: the bigger one is what holds this computer back.
## One node under the root, outlives scene reloads. `sum_up()` = the same numbers for tools/low_cost.gd.

const EVERY := 0.5          # s between two readings
const MIRROR_SIDE := 577.0   # px from the right edge: rear_view.gd's inset + its frame + a gap

static var _started := false

var _lines: Array[Label] = []
var _time := 0.0
var _frames := 0
var _gpu := 0.0
var _cpu := 0.0
var _began := 0             # us: this frame's first physics step, or its process step
var _watched: Array[Viewport] = []


static func start(tree: SceneTree) -> void:
	if _started or DisplayServer.get_name() == "headless":
		return
	_started = true
	tree.root.add_child.call_deferred(FpsCounter.new())


func _ready() -> void:
	name = "FpsCounter"
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 110
	visible = false
	var box := HudKit.vbox(1, self)
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.offset_right = -MIRROR_SIDE
	box.offset_left = -MIRROR_SIDE
	box.offset_top = 10.0
	for size: int in [22, 16, 16, 15, 15, 14, 14]:
		var l := HudKit.label(size, HudKit.INFO if size > 15 else Color(0.8, 0.84, 0.92, 0.85), box)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_lines.append(l)
	get_tree().physics_frame.connect(_frame_began)
	get_tree().process_frame.connect(_frame_began)
	RenderingServer.frame_pre_draw.connect(_before_draw)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("fps_counter"):
		visible = not visible
		restart()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _time < EVERY or _frames == 0:
		return
	var s := sum_up()
	var level := Career.quality()
	_lines[0].text = "%d FPS" % roundi(s.fps)
	_lines[0].add_theme_color_override("font_color", HudKit.GOOD if s.fps >= 50.0 else (HudKit.WARN if s.fps >= 28.0 else HudKit.DANGER))
	_lines[1].text = tr("FPS_MS") % s.frame
	_lines[2].text = tr("SET_QUALITY_" + (level if level else "high").to_upper())
	_lines[3].text = tr("FPS_GPU") % s.gpu
	_lines[4].text = tr("FPS_CPU") % s.cpu
	_lines[5].text = RenderingServer.get_video_adapter_name().replace("NVIDIA ", "").replace("GeForce ", "")
	_lines[6].text = "%d x %d" % [get_window().size.x, get_window().size.y]
	restart()


## Averages since restart(), in ms.
func sum_up() -> Dictionary:
	var n := maxf(_frames, 1.0)
	return {"fps": n / maxf(_time, 0.001), "frame": _time / n * 1000.0, "gpu": _gpu / n, "cpu": _cpu / n}


func restart() -> void:
	_time = 0.0
	_frames = 0
	_gpu = 0.0
	_cpu = 0.0
	# (the mirror, the window in the driver's room ... are pictures of their own)
	_watched = _watched.filter(func(v: Variant) -> bool: return is_instance_valid(v))
	var now: Array[Viewport] = []
	if visible:
		now.append(get_tree().root)
		now.append_array(get_tree().root.find_children("*", "SubViewport", true, false))
	for v in _watched:
		if not v in now:
			RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), false)
	for v in now:
		if not v in _watched:
			RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), true)
	_watched = now


func _frame_began() -> void:
	if _began == 0:
		_began = Time.get_ticks_usec()


func _before_draw() -> void:
	var scripts := (Time.get_ticks_usec() - _began) / 1000.0 if _began else 0.0
	_began = 0
	if not visible:
		return
	_frames += 1
	_cpu += scripts + RenderingServer.get_frame_setup_time_cpu()
	for v in _watched:
		if not is_instance_valid(v) or (v is SubViewport and (v as SubViewport).render_target_update_mode == SubViewport.UPDATE_DISABLED):
			continue
		var rid := v.get_viewport_rid()
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		_cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
