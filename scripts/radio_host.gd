class_name RadioHost
extends Node
## The announcers on the taxi's radio (child of radio.gd; docs/plan_0.8.0.md): now and then, over the dipped music, a jingle, a piece
## of news and (Diamond Station) an advert. Rows NEWS_ / AD_ / JINGLE_ + CROWN_ / PALACE_ + <n> in i18n/strings.csv; the take =
## the key in lower case, assets/audio/voice/<lang>/. Only pieces with a take in the game's language go on the air. Takes the owner
## hasn't passed yet play from export/radio_takes/<lang>/ (never in a build).
## News = a bulletin (owner, 2026-12-30): OPEN_ ("The main news of this hour!"), two pieces and CLOSE_ ("That was the news") over the station's own news music
## (bed_crown / bed_palace, found like the radio's tracks), the song silent meanwhile (`bulletin()`).
## They wait for the cab: a piece starts only when nobody speaks, and calm talk waits for its end (RideTalk.quiet, `on_air`). A piece
## somebody talked over isn't counted as heard. `state.radio.said` = heard ones, saved: nothing repeats until everything has been on.

const TRIALS := "res://export/radio_takes/"
const FIRST := 20.0                  # s of clear listening before the first break ...
const EVERY := Vector2(70.0, 100.0)  # ... and between two (from the end of the last one)
const SILENCE := 1.5                 # s nobody has spoken before a piece starts
const GAP := 0.7                     # s between two pieces
const LEVEL := 1.0                   # dB
const UNDER := -9.0                  # ... while somebody in the cab talks over it
const BREAKS := {"crown": [["OPEN", "NEWS", "NEWS", "CLOSE", "AD"], ["JINGLE", "AD"], ["OPEN", "NEWS", "NEWS", "CLOSE"], ["AD", "JINGLE"]],
	"palace": [["OPEN", "NEWS", "NEWS", "CLOSE"], ["JINGLE"], ["JINGLE", "OPEN", "NEWS", "NEWS", "CLOSE"]]}
# "And now the traffic / the weather": only as the last piece of a bulletin (owner, 2027-01-01). A new row that begins like that belongs here
# (case `bulletins` in save_test.gd finds the forgotten ones).
const LAST := ["NEWS_CROWN_11", "NEWS_PALACE_8"]
# The news music swells between the pieces, as on a real radio, but softly (owner, 2026-12-30: a quick jump was "too crispy", one flat level less real).
const BED := -8.0                    # dB, the news music alone ...
const BED_UNDER := -13.0             # ... and under the announcer
const BED_EASE := 0.45               # s from one to the other, eased at both ends
const BED_GAP := 2.6                 # s between two pieces of a bulletin (room for the swell)
const CLOSE_GAP := 1.4               # s before the closing line ("That was the news")
const BED_BACK := {"crown": 27.097, "palace": 26.667}   # s (whole bars) the music jumps back if a bulletin runs longer than it
const BED_FADE := 14.0               # dB a second at the end, while the song comes back
const BED_IN := 1.9                  # s of it before the opening line
const BED_OUT := 1.3                 # s after the last piece before it fades
const BED_WAIT := 6.0                # s of somebody in the cab talking between two pieces: the bulletin ends there
const COLOR := Color(1.0, 0.45, 0.68)   # the subtitle: the Radio app's pink

var state: GameState
var talk: RideTalk
var _last := ""           # the piece before, so one talked over isn't read twice in a row
var on_air := ""          # the key being read, "" = music
var _player: AudioStreamPlayer
var _bed: AudioStreamPlayer
var _bed_on := false
var _lift := 1.0          # 1 = the news music alone, 0 = under the announcer
var _bed_left := 0.0      # s until the bed fades, once the last piece is over
var _held := 0.0          # s the next piece of a bulletin has been waiting
var _queue: Array = []    # kinds still to come in this break
var _station := ""
var _next := FIRST
var _silent := 0.0
var _under := 0.0
var _out := 0.0           # dB, a scene outside the car
var _spoiled := false


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.bus = "Music"
	add_child(_player)
	Sfx.stop_on_exit(_player)
	_bed = AudioStreamPlayer.new()
	_bed.bus = "Music"
	_bed.volume_db = -60.0
	add_child(_bed)
	Sfx.stop_on_exit(_bed)


## From radio.gd every frame: the channel that is heard ("" = none), how clearly 0..1, somebody in the cab speaks;
## `halted` = the game is paused and the announcer with it (not while somebody gets in or out: a break that has begun goes on there, a new
## one doesn't start), `out` = dB, quieter seen from outside the car.
func run(delta: float, station: String, clear: float, speaking: bool, halted := false, out := 0.0) -> void:
	_out = move_toward(_out, out, delta * 14.0)
	_steer_bed(delta, clear if station == _station else 0.0, speaking, halted)
	if station != _station or clear < Radio.HEARD:
		_station = station
		_queue.clear()
		_bed_on = false
		_end(false)
		_next = maxf(_next, 6.0)   # (just tuned in: some music first)
		return
	_player.stream_paused = halted
	_silent = 0.0 if speaking else _silent + delta
	if halted:
		_caption("")
		return
	if on_air != "":
		_spoiled = _spoiled or speaking
		_under = move_toward(_under, 1.0 if speaking else 0.0, delta * 4.0)
		_player.volume_db = float(_player.get_meta("db", 0.0)) + UNDER * _under + _out + linear_to_db(clear)
		_caption("" if speaking else tr(on_air))
		if not _player.playing:
			_end(not _spoiled)
			_next = (BED_GAP if _bed_on else GAP) if not _queue.is_empty() else randf_range(EVERY.x, EVERY.y)
			if _bed_on and _queue.size() > 0 and _queue[0] == "CLOSE":
				_next = CLOSE_GAP
			if _bed_on and not _more_news():
				_bed_left = BED_OUT
				_next = maxf(_next, BED_OUT + 1.0)
		return
	if state.paused and _queue.is_empty():
		return
	_next -= delta
	_held = 0.0 if not _bed_on or _next > 0.0 else _held if state.paused else _held + delta   # (the hello after the stairs doesn't end it)
	if _held > BED_WAIT:   # (they went on talking: the rest of the news is dropped)
		_queue = _queue.filter(func(k: String) -> bool: return not k in ["NEWS", "CLOSE"])
		_bed_left = 0.01
		_held = 0.0
		if _queue.is_empty():
			_next = randf_range(EVERY.x, EVERY.y)
	if _next > 0.0 or _silent < (0.4 if _bed_on else SILENCE) or talk == null or talk.busy() or Career.tutorial:
		return
	if _queue.is_empty():
		_queue = (BREAKS.get(station, [[]]) as Array).pick_random().duplicate()
	while not _queue.is_empty():
		var key := _next_key(station)
		if key.begins_with("OPEN") and not _bed_on and _start_bed():   # the music first, then the voice
			_queue.push_front("OPEN")
			_next = BED_IN
			return
		if key != "":
			_begin(key)
			return
	_next = EVERY.x


## The next piece of the break, taken off the queue ("" = nothing to read for it).
func _next_key(station: String) -> String:
	var kind := str(_queue.pop_front())
	return _pick("%s_%s_" % [kind, station.to_upper()], LAST if kind == "NEWS" and "NEWS" in _queue else [])


func _more_news() -> bool:
	return "NEWS" in _queue or "CLOSE" in _queue


## The news music is on: the song keeps quiet.
func bulletin() -> bool:
	return _bed_on


## A break is under way: the song stays dipped between its pieces.
func in_break() -> bool:
	return on_air != "" or (not _queue.is_empty() and _next <= BED_GAP)


func _start_bed() -> bool:
	var s := Radio._stream("bed_" + _station)
	if s == null:
		return false
	_bed.stream = s
	_bed.volume_db = BED
	_bed.play()
	_bed_on = true
	_lift = 1.0
	_bed_left = 0.0
	return true


func _steer_bed(delta: float, clear: float, speaking: bool, halted: bool) -> void:
	if not _bed.playing:
		_bed_on = false
		return
	_bed.stream_paused = halted
	if halted:
		return
	if _bed_on and _bed.get_playback_position() > _bed.stream.get_length() - 2.0:
		_bed.seek(_bed.get_playback_position() - float(BED_BACK.get(_station, 20.0)))
	if _bed_left > 0.0:
		_bed_left -= delta
		if _bed_left <= 0.0:
			_bed_on = false
	var low := on_air != "" or speaking or (_next < BED_EASE and _bed_left <= 0.0)
	_lift = move_toward(_lift, 0.0 if low else 1.0, delta / BED_EASE)
	if _bed_on:
		var far := linear_to_db(maxf(clear, 0.0001))   # (the edge of the station's zone)
		_bed.volume_db = lerpf(BED_UNDER, BED, smoothstep(0.0, 1.0, _lift)) + _out + far
	else:
		_bed.volume_db -= BED_FADE * delta
	if not _bed_on and _bed.volume_db < -50.0:
		_bed.stop()


func _begin(key: String) -> void:
	_player.stream = _take(key)
	var gain := float(Sfx._loudness().get(TranslationServer.get_locale().left(2) + "/" + key.to_lower(), 0.0))
	_player.set_meta("db", LEVEL + gain)
	_player.volume_db = LEVEL + gain + _out
	_player.play()
	on_air = key
	_last = key
	_under = 0.0
	_spoiled = false
	print("[radio] ", key)


func _end(heard: bool) -> void:
	if on_air == "":
		return
	_player.stop()
	if heard:
		var said: Array = state.radio.get("said", [])
		said.append(on_air)
		state.radio.said = said
	on_air = ""
	_caption("")


func _caption(text: String) -> void:
	if talk:
		talk.aired = text


## A piece of this kind that hasn't been heard yet; all heard = from the start, only not the last one again. "" = no takes.
## `but` = pieces that don't fit here (they stay unheard, for later).
func _pick(kind: String, but: Array = []) -> String:
	var all: Array = []
	var n := 1
	while tr(kind + str(n)) != kind + str(n):
		if _path(kind + str(n)) != "" and kind + str(n) != _last and not kind + str(n) in but:
			all.append(kind + str(n))
		n += 1
	if all.is_empty():
		return ""
	var said: Array = state.radio.get("said", [])
	var fresh := all.filter(func(k: String) -> bool: return not k in said)
	if fresh.is_empty():
		var last: Array = said.filter(func(k: String) -> bool: return k in all)
		state.radio.said = said.filter(func(k: String) -> bool: return not k in all)
		fresh = all.filter(func(k: String) -> bool: return k != last[-1] or all.size() == 1)
	return fresh.pick_random()


static func _path(key: String) -> String:
	var lang := TranslationServer.get_locale().left(2)
	var passed := "res://assets/audio/voice/%s/%s.mp3" % [lang, key.to_lower()]
	if ResourceLoader.exists(passed):
		return passed
	var trial := TRIALS + "%s/%s.mp3" % [lang, key.to_lower()]
	return trial if FileAccess.file_exists(trial) else ""


static func _take(key: String) -> AudioStream:
	var path := _path(key)
	return AudioStreamMP3.load_from_file(path) if path.begins_with(TRIALS) else load(path) as AudioStream
