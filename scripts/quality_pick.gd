class_name QualityPick
extends Node
## First launch on a computer: how long does its graphics card take for the city behind the title, at full quality?
## From that the game picks High, Medium or Low by itself (Career.QUALITIES; Settings changes it). A saved level is never touched.
## `--pick-quality` = measure and print only. Owner's GTX 1050 Ti at 1080p: 11-12.5 ms here, 17.5 in flight: Medium.

const HIGH_TO := 9.0      # ms a frame at full quality: up to here it stays High (in flight it takes ~1.4 x the title, 60 a second = 16.7)
const MEDIUM_TO := 18.0    # Medium takes ~0.6 of High
const SETTLE := 45         # frames after the warm-up before counting (the city fills in)
const COUNT := 60

var _dry := false
var _frames := 0
var _took: Array[float] = []


static func start(parent: Node) -> void:
	var dry := "--pick-quality" in OS.get_cmdline_user_args()
	if dry or Career.quality() == "":
		var n := QualityPick.new()
		n._dry = dry
		parent.add_child(n)


func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _exit_tree() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)


func _process(_delta: float) -> void:
	if not WarmUp.finished or not DisplayServer.window_is_focused():
		return
	_frames += 1
	if _frames <= SETTLE:
		return
	_took.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	if _took.size() < COUNT:
		return
	set_process(false)
	_took.sort()
	var ms := _took[COUNT / 2]
	var q := level(ms, RenderingServer.get_video_adapter_type())
	print("[quality] %s, %s: %.1f ms -> %s" % [RenderingServer.get_video_adapter_name(), get_viewport().get_visible_rect().size, ms, q])
	if not _dry and Career.quality() == "":   # (unless they chose one meanwhile)
		Career.set_quality(q)
		Career.apply_quality(get_tree())
	queue_free()


static func level(ms: float, adapter: RenderingDevice.DeviceType) -> String:
	if ms <= 0.0:   # (this driver can't tell)
		return "low" if adapter == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else "medium"
	return "high" if ms <= HIGH_TO else ("medium" if ms <= MEDIUM_TO else "low")
