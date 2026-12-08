class_name RideTalk
extends CanvasLayer
## Spoken lines in the cab (passengers and the driver's self-talk) with a subtitle strip: under the
## rear-view mirror when its corner inset is up, else low in the middle of the screen (split mirror,
## mirror off, cut-ins). Coloured by speaker: passenger blue, second passenger violet, driver yellow.
## One line at a time from a queue; a line with no recorded take shows its caption for a reading time.

const GAP := 0.35                    # seconds between lines
const HOLD := 0.4                    # caption stays this long after the take ends
const COLORS := {"pax": Color(0.55, 0.8, 1.0), "pax2": Color(0.8, 0.62, 1.0), "driver": HudKit.JOB}
const VOLUME_DB := -1.0
const STRIP_W := 540.0               # = hud.gd TOP_W (the mirror's width)

var mirror: CanvasLayer              # rear_view.gd (mode 0 = corner inset)
var cutscenes: Node
var home: Node

var kind := ""                       # what is playing: "board", "talk", "rough", "bye", "self" ("" = nothing)
var _queue: Array[Dictionary] = []
var _line: Dictionary = {}
var _t := 0.0
var _len := 0.0
var _wait := 0.0
var _player: AudioStreamPlayer
var _panel: PanelContainer
var _text: Label


func _ready() -> void:
	layer = 3
	_panel = HudKit.panel(Color(0.02, 0.03, 0.05, 0.82), Color(1, 1, 1, 0.12), 1, 10.0)
	_panel.custom_minimum_size.x = STRIP_W
	add_child(_panel)
	var v := HudKit.vbox(2, _panel)
	_text = HudKit.label(19, HudKit.INFO, v)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = STRIP_W - 24.0   # its colour says who speaks
	_panel.visible = false


## Plays `lines` ({key, voice, text, who}, Passengers.lines()) as `what`. `interrupt`: cuts what is playing.
func play(lines: Array[Dictionary], what: String, interrupt := false) -> void:
	if lines.is_empty():
		return
	if interrupt:
		stop()
	elif busy():
		return
	kind = what
	_queue = lines.duplicate()
	_wait = 0.0
	_next()


func busy() -> bool:
	return kind != ""


func stop() -> void:
	if _player and _player.playing and _line.has("voice"):
		_player.stop()
	_player = null
	_queue.clear()
	_line = {}
	kind = ""
	_panel.visible = false


## Height of the strip while it shows under the mirror (hud.gd moves the job card down by it), else 0.
func strip_height() -> float:
	return _panel.size.y + 8.0 if _panel.visible and _under_mirror() else 0.0


func _under_mirror() -> bool:
	var busy_scene := cutscenes != null and bool(cutscenes.get("busy"))
	return mirror != null and int(mirror.get("mode")) == 0 and mirror.visible and not busy_scene


func _next() -> void:
	if _queue.is_empty():
		stop()
		return
	_line = _queue.pop_front()
	var take := Sfx.voice_stream(str(_line.voice))
	_player = Sfx.voice(str(_line.voice), VOLUME_DB) if take else null
	_len = take.get_length() if take else 1.2 + str(_line.text).length() * 0.055
	_t = 0.0
	print("[talk] %s: %s" % [_line.key, _line.text])
	_text.text = str(_line.text)
	_text.add_theme_color_override("font_color", COLORS.get(_line.who, HudKit.INFO))
	_panel.visible = true


func _process(delta: float) -> void:
	if _line.is_empty():
		return
	_t += delta
	if _t >= _len + HOLD:
		_panel.visible = false
	if _t >= _len + GAP:
		_next()
	if not _panel.visible:
		return
	var at_home := home != null and bool(home.get("inside"))
	_panel.visible = not at_home
	var vs := get_viewport().get_visible_rect().size
	_panel.reset_size()
	if _under_mirror():
		_panel.position = Vector2(vs.x - 20.0 - STRIP_W, 205.0 + 9.0)   # hud.gd MIRROR_INSET_BOTTOM + 9
	else:
		var bottom := vs.y * 0.7 - 20.0 if mirror and int(mirror.get("mode")) == 1 else vs.y - 150.0
		_panel.position = Vector2((vs.x - _panel.size.x) / 2.0, bottom - _panel.size.y)
