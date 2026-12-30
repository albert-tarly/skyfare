class_name RideTalk
extends CanvasLayer
## Spoken lines in the cab (passengers and the driver's self-talk) with a subtitle strip: under the
## rear-view mirror when its corner inset is up, else low in the middle of the screen (split mirror,
## mirror off, cut-ins). Coloured by speaker: passenger blue, second passenger violet, driver yellow.
## One line at a time from a queue; a line with no recorded take shows its caption for a reading time.

const GAP := 0.35                    # seconds between lines
const AFTER_BREATH := 0.3            # silence between a calming breath and a line that waited for it
const HOLD := 0.4                    # caption stays this long after the take ends
const COLORS := {"pax": Color(0.55, 0.8, 1.0), "pax2": Color(0.8, 0.62, 1.0), "driver": HudKit.JOB}
const VOLUME_DB := -1.0
const STRIP_W := 540.0               # = hud.gd TOP_W (the mirror's width)

var mirror: CanvasLayer              # rear_view.gd (mode 0 = corner inset)
var cutscenes: Node

var kind := ""                       # what is playing: "board", "talk", "rough", "bye", "self" ("" = nothing)
var _queue: Array[Dictionary] = []
var _line: Dictionary = {}
var _t := 0.0
var _len := 0.0
var _wait := 0.0
var _quiet := 0.0                    # seconds of silence left after the last line (Economy.TALK_QUIET)
var _hold := 0.0                     # a crash burst: no conversation line starts for this long (hold())
var _hush := 0.0                     # the driver is breathing it off: nobody starts a line (hush())
var _player: AudioStreamPlayer
## The line being said right now ({key, voice, text, who}, empty in a pause or when quiet), how long it has
## been playing and how long it is: PaxActing acts on it.
static var now: Dictionary = {}
static var now_t := 0.0
static var now_len := 0.0
var in_bar := false                     # the cab close-up: subtitles in the lower black bar, off the passenger
var on_break := false                  # a radio break is under way, the pauses between its pieces too: calm talk waits for its end
var aired := ""                         # what the radio's announcer is saying (radio_host.gd): shown while nobody in the cab talks; calm talk waits
var _panel: PanelContainer
var _text: Label


func _ready() -> void:
	layer = 7   # over the cut-in's black bars and fade (cutscenes.gd _ui = 6); home's own subtitles are 8
	_panel = HudKit.panel(Color(0.02, 0.03, 0.05, 0.82), Color(1, 1, 1, 0.12), 1, 10.0)
	_panel.custom_minimum_size.x = STRIP_W
	add_child(_panel)
	var v := HudKit.vbox(2, _panel)
	_text = HudKit.label(19, HudKit.INFO, v)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = STRIP_W - 24.0   # its colour says who speaks
	_panel.visible = false


const BAR_PAD := 26.0   # px at least between a subtitle in a cut-in and the screen's bottom (owner, 2026-12-21)


## Plays `lines` ({key, voice, text, who}, Passengers.lines()) as `what`. `interrupt`: cuts what is playing.
## `after` >= 0: lets what is playing finish, then waits `after` seconds and plays these (the goodbye).
## `lead` = seconds of silence before the first line (a crash reaction waits for the bang and any line it cut).
func play(lines: Array[Dictionary], what: String, interrupt := false, after := -1.0, lead := 0.0) -> void:
	if lines.is_empty():
		return
	if _hush > 0.0:
		lead = maxf(lead, AFTER_BREATH)
	if lead > 0.0:
		lines = lines.duplicate()
		lines.push_front({"pause": lead, "kind": what})
	if after >= 0.0 and busy() and not interrupt:
		_queue.append({"pause": after, "kind": what})
		_queue.append_array(lines)
		return
	if interrupt:
		stop()
	elif busy():
		return
	kind = what
	_queue = lines.duplicate()
	_wait = 0.0
	_next()


## A reaction to something that just happened (a crash): `lead` s of silence, then `lines`, without talking over
## anybody (owner, 2026-12-21: a run of crashes still landed on the driver's lines). A driver's line that is
## playing is let finish (the rest of its exchange is dropped), any other voice playing outside the talk (the
## driver's rage outbursts) is waited out, then the silence. Another `react` of the same kind while still
## waiting starts the silence over (a run of bangs gets one reaction, after the last); once it speaks, no-op.
func react(lines: Array[Dictionary], what: String, lead: float) -> void:
	if lines.is_empty():
		return
	var wait := lead + _others_left()
	if kind == what:
		if _line.has("pause"):   # still silent before it: wait again from this bang
			_len = maxf(_len - _t, wait)
			_t = 0.0
		return
	var queue: Array[Dictionary] = [{"pause": wait, "kind": what}]
	queue.append_array(lines)
	if not now.is_empty() and str(now.get("who", "")) == "driver":
		_queue = queue   # the driver finishes the line, then the silence, then the reaction
		return
	stop()
	kind = what
	_queue = queue
	_wait = 0.0
	_next()


## Drops a reaction (`what`) that hasn't begun to speak: the drop-off came first (owner, 2026-12-24). One already
## speaking finishes. True if there was one.
func drop_reaction(what: String) -> bool:
	if kind == what and _line.has("pause"):
		stop()
		return true
	for i in _queue.size():   # (still behind the driver's line)
		if _queue[i].has("pause") and str(_queue[i].get("kind", "")) == what:
			_queue.resize(i)
			return true
	return false


## Seconds left of any voice playing that isn't this talk's own (Needs' rage outbursts play straight through Sfx).
func _others_left() -> float:
	var left := 0.0
	for p: AudioStreamPlayer in Sfx._voice_pool:
		if p.playing and p != _player and p.stream:
			left = maxf(left, p.stream.get_length() - p.get_playback_position())
	return left


## The pause after take `voice` in the game's language: assets/audio/voice/gaps.txt ("<lang> <take> <s>",
## set on export/dialogue_review.html, tools/make_dialogue_review.py), else GAP. Negative = the next line
## comes in before this take's tail ends.
static var _gaps := {}
static var _gaps_read := false
static func _gap_after(voice: String) -> float:
	if not _gaps_read:
		_gaps_read = true
		var f := FileAccess.open("res://assets/audio/voice/gaps.txt", FileAccess.READ)
		while f and not f.eof_reached():
			var l := f.get_line().get_slice("#", 0).strip_edges()
			var p := l.split(" ", false)
			if p.size() == 4 and p[0] == "GAP":   # pasted as the review page prints it
				p = p.slice(1)
			if p.size() == 3:
				_gaps["%s/%s" % [p[0], p[1]]] = p[2].to_float()
	var lang := TranslationServer.get_locale().left(2)
	return float(_gaps.get("%s/%s" % [lang, voice], GAP))


## How long `lines` take to play: each recorded take (else the caption's reading time) and the pause after it.
static func duration(lines: Array[Dictionary]) -> float:
	var total := 0.0
	for line: Dictionary in lines:
		if line.has("pause"):
			total += float(line.pause)
			continue
		var take := Sfx.voice_stream(str(line.get("voice", "")))
		total += take.get_length() if take else 1.2 + str(line.get("text", "")).length() * 0.055
		total += maxf(_gap_after(str(line.get("voice", ""))), 0.0)
	return total


func busy() -> bool:
	return kind != ""


## The quiet spell after any line or exchange ends (owner, 2026-12-10: lines came straight after one
## another): calm lines (the conversation, the driver musing) wait it out; reactions (a crash, a scrape,
## the goodbye) don't.
func quiet() -> bool:
	return _quiet > 0.0 or _hold > 0.0 or _hush > 0.0 or on_break


## A bang: the conversation (and calm self-talk) starts no new line until `seconds` after the last bang of a
## burst (owner, 2026-12-21: dialog lines went on through repeated crashes). Reactions aren't held.
func hold(seconds: float) -> void:
	_hold = maxf(_hold, seconds)


func stop() -> void:
	if _player and _player.playing and _line.has("voice"):
		_player.stop()
	_player = null
	_queue.clear()
	_line = {}
	now = {}
	kind = ""
	_panel.visible = false


## Cut short by something louder (the police loudspeaker), then the usual quiet spell.
func cut() -> void:
	if busy():
		stop()
	_quiet = Economy.TALK_QUIET


## The driver breathes it off (Needs, every frame of it): cuts the line being said, whoever's it is, and the rest
## of its exchange; a reaction or goodbye still waiting its turn stays, and starts once the breath is over. The
## police loudspeaker outside goes on.
func hush() -> void:
	_hush = 0.15
	if Sfx.hush_voices():
		_quiet = Economy.TALK_QUIET
	if not busy() or _line.has("pause"):
		return
	_player = null   # (fading out)
	while not _queue.is_empty() and not _queue[0].has("pause"):
		_queue.pop_front()
	print("[talk] cut by a breath: %s" % _line.get("key", ""))
	_next()


## Height of the strip while it shows under the mirror (hud.gd moves the job card down by it), else 0.
func strip_height() -> float:
	return _panel.size.y + 8.0 if _panel.visible and _under_mirror() else 0.0


func _under_mirror() -> bool:
	return mirror != null and int(mirror.get("mode")) == 0 and mirror.visible and not _in_scene()


func _in_scene() -> bool:
	return cutscenes != null and bool(cutscenes.get("busy"))


func _next() -> void:
	if _queue.is_empty():
		stop()
		_quiet = Economy.TALK_QUIET
		return
	_line = _queue.pop_front()
	if _line.has("pause"):   # a beat of silence, then the next part (`kind`) begins
		kind = str(_line.get("kind", kind))
		_len = float(_line.pause)
		_t = 0.0
		now = {}
		_panel.visible = false
		return
	if _line.has("fits") and not (_line.fits as Callable).call():   # no longer makes sense: the exchange ends here
		print("[talk] left out from: %s" % _line.key)
		while not _queue.is_empty() and not _queue[0].has("pause"):   # (a goodbye waiting behind it stays)
			_queue.pop_front()
		_next()
		return
	var take := Sfx.voice_stream(str(_line.voice))
	_player = Sfx.voice(str(_line.voice), VOLUME_DB) if take else null
	_len = take.get_length() if take else 1.2 + str(_line.text).length() * 0.055
	_t = 0.0
	now = _line
	now_t = 0.0
	now_len = _len
	print("[talk] %s: %s" % [_line.key, _line.text])
	_text.text = str(_line.text)
	_text.add_theme_color_override("font_color", COLORS.get(_line.who, HudKit.INFO))
	_panel.visible = true


func _process(delta: float) -> void:
	_quiet = maxf(0.0, _quiet - delta)
	_hold = maxf(0.0, _hold - delta)
	_hush = maxf(0.0, _hush - delta)
	if _line.is_empty():
		_panel.visible = aired != ""
		if aired != "":
			_text.text = aired
			_text.add_theme_color_override("font_color", RadioHost.COLOR)
			_place()
		return
	_t += delta
	now_t = _t
	if now == _line and _t >= _len:
		now = {}   # the take has ended (the gap after it is silence)
	var gap := 0.0 if _line.has("pause") else _gap_after(str(_line.get("voice", "")))
	if _t >= _len + minf(HOLD, maxf(gap, 0.0) + 0.05):
		_panel.visible = false
	if _t >= _len + gap and _hush <= 0.0 and not (_hold > 0.0 and kind in ["talk", "board", "self"]):
		_next()
	if _panel.visible:
		_place()


func _place() -> void:
	var vs := get_viewport().get_visible_rect().size
	_panel.reset_size()
	if _under_mirror() and not in_bar:
		_panel.position = Vector2(vs.x - 20.0 - STRIP_W, 205.0 + 9.0)   # hud.gd MIRROR_INSET_BOTTOM + 9
	else:
		var bottom := vs.y * 0.7 - 20.0 if mirror and int(mirror.get("mode")) == 1 and not _in_scene() else vs.y - 150.0
		if cutscenes and cutscenes.has_method("subtitle_floor"):
			bottom = minf(bottom, float(cutscenes.call("subtitle_floor")))
		if in_bar:
			bottom = vs.y - maxf(BAR_PAD, (vs.y * 0.1 - _panel.size.y) / 2.0)   # (may rise above the bar)
		_panel.position = Vector2((vs.x - _panel.size.x) / 2.0, bottom - _panel.size.y)
