class_name Radio
extends Node
## The taxi's radio (0.8.0, docs/plan_0.8.0.md section 4), tuned in the phone's RADIO app (phone.gd). Stations play on by
## themselves whether you listen or not: `_clock` says what is on the air. At the edge of its zone a station sinks into white
## noise; the scanner works everywhere: left / right held = the dial sweeps the FM band that way like a car receiver's until it catches something, a tap
## = one step by hand (owner, 2026-12-30). Besides the two channels it finds far-off mumbling stations (REMOTE, tools/make_mumbles.py). `state.radio` = {on: station id or "", t: the clock, f / way: the scanner's needle} is saved with the career.
## Music dips under any voice, static doesn't. `taste(fare)` = how this passenger likes what is on (Economy.RADIO_*).
## Tracks: assets/audio/music/<id>.mp3; the ones the owner hasn't passed yet play from export/radio_cuts (tools/make_radio_cuts.py;
## only when run from the project folder, never in a build).

const STATIONS := ["crown", "palace", "scanner"]   # what can be on
const CHANNELS := ["crown", "palace"]              # the assigned ones: keys 1, 2
const TRACKS := {"crown": ["synthwave", "breakbeat"], "palace": ["secrets_in_the_smog", "noir_jazz", "orchestral"], "scanner": []}
const TITLES := {"synthwave": "Dark Synthwave", "breakbeat": "Gritty Breakbeat", "secrets_in_the_smog": "Secrets in the Smog",
	"noir_jazz": "Noir Jazz", "orchestral": "Orchestral"}
const DIRS := ["res://assets/audio/music/", "res://export/radio_cuts/"]
const LEVEL := -3.2          # dB: the music (all tracks at -16 LUFS; owner, 2026-12-30: half as loud again, was -9)
const NOISE := -21.0
const CLEAN := 0.85          # a channel this strong has no static at all: right on its frequency it is clean (owner, 2026-12-30)
const FM := Vector2(87.5, 108.0)     # MHz: the band
const FREQ := {"palace": 90.4, "crown": 106.6}
const REMOTE := [88.6, 92.9, 95.3, 97.1, 99.8, 101.7, 103.9, 107.7]   # mumble_1..8
const SCAN_SPEED := 1.1              # MHz a second
const VOLUME_STEP := 0.05            # = the slider in Settings (menu.gd)
const VOLUME_REPEAT := Vector2(0.35, 0.09)   # s: a held key goes on after x, then every y
const STEP := 0.1                    # ... a tap by hand
const SCAN_WIDTH := 0.3              # MHz either side where a station is heard while sweeping past
const REMOTE_DB := -9.8              # the far-off ones, under the music's level
const SCANNER := -17.0
const DIP := -11.0           # ... while anybody speaks
const OUTSIDE := -7.0        # ... in a cut-in, seen from outside the car
const TUNING := 0.45         # s of white noise when switching
const HEARD := 0.45          # a station weaker than this counts as noise: nobody has an opinion about it
## Who likes what: 1 patience drains slower and the tip grows, -1 the opposite. Nobody named = no opinion.
const TASTE := {
	"crown": {"COUPLE": -1, "ELDER": 1, "EXEC": -1, "TOURIST": -1, "VIP": -1, "PARTIER": -1, "STREAMER": -1},
	"palace": {"ELDER": 1, "EXEC": 1, "TOURIST": 1, "VIP": 1},
	"scanner": {"COUPLE": -1, "EXEC": -1, "TOURIST": -1, "VIP": -1, "PARTIER": 1, "STREAMER": 1, "SHADY": -1},
}
const NO_MUSIC := "PAX_COUPLE_BOARD_3"   # the couple whose hello asks for no music: anything on is wrong

var car: Node3D
var state: GameState
var needs: Node
var home: Node

static var _streams := {}

var _clock := 0.0
var _music: AudioStreamPlayer
var talk: RideTalk             # set by main.gd
var host: RadioHost            # the announcers
var _song := 1.0               # the song's share: away during the news, slowly back after it
var _hiss: AudioStreamPlayer
var _track := ""
var _tuning := 0.0
var _dip := 0.0
var _dial := FM.x                    # where the scanner is, MHz
var app_open := false                # phone.gd: its RADIO app is on the screen
var _louder_t := 0.0                 # s till a held volume key goes on
var _way := 0                        # the auto scan: -1 down, 1 up, 0 = the needle stays


func _ready() -> void:
	if not on() in STATIONS:   # (off, or a station of a newer version)
		state.radio.on = ""
	for a in OS.get_cmdline_user_args():   # (tests: `--radio=crown|palace|scanner`)
		if a.begins_with("--radio="):
			state.radio.on = a.get_slice("=", 1)
	_clock = float(state.radio.t)
	_music = _player()
	_hiss = _player()
	_dial = clampf(float(state.radio.get("f", 97.0)), FM.x, FM.y)
	_way = signi(int(state.radio.get("way", 0)))
	host = RadioHost.new()
	host.state = state
	host.talk = talk
	add_child(host)


func _player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.volume_db = -80.0
	add_child(p)
	Sfx.stop_on_exit(p)
	return p


func on() -> String:
	return str(state.radio.on)


## Tunes to a station; the one that is on already, or "" = off.
func tune(id: String) -> void:
	if on() != "":
		state.radio.last = on()
	state.radio.on = "" if id == on() else id
	_tuning = TUNING


## Key 3: off, or on again with what was on last (owner, 2026-12-30); never on yet = the channel that is heard here.
func switch() -> void:
	if on() != "":
		tune("")
		return
	var last := str(state.radio.get("last", ""))
	if not last in STATIONS:
		last = "palace" if signal_now("palace") > signal_now("crown") else "crown"
	tune(last)


## 0 = only noise .. 1 = clear, where the taxi is.
static func strength(id: String, p: Vector3) -> float:
	match id:
		"scanner":
			return 1.0
		"crown":   # the Lanes and the Crown
			return smoothstep(World.SMOG_TOP, World.SMOG_TOP + 90.0, p.y) * World.smog_amount(p.z)
		"palace":   # the suburbs, to the waterline
			return (1.0 - World.smog_amount(p.z)) * (1.0 - smoothstep(World.BEACH_Z, World.SEA_Z + 60.0, p.z))
	return 0.0


func signal_now(id: String) -> float:
	return strength(id, car.global_position)


## What a station has on the air now: {id, at} (seconds into it), or {} (the scanner, nothing to play).
func program(id: String) -> Dictionary:
	var whole := 0.0
	for t: String in TRACKS[id]:
		whole += _length(t)
	if whole <= 0.0:
		return {}
	var at := fmod(_clock, whole)
	for t: String in TRACKS[id]:
		if at < _length(t):
			return {"id": t, "at": at}
		at -= _length(t)
	return {}


## The needle, MHz; 0 = off.
func frequency() -> float:
	return 0.0 if on() == "" else _dial if on() == "scanner" else float(FREQ[on()])


## The auto scan, down (-1) or up (1) the band from where the needle is.
func scan(way: int) -> void:
	_leave()
	_way = way


## By hand, one step; during the auto scan the first tap only stops it, where it is.
func nudge(way: int) -> void:
	var scanning := on() == "scanner" and _way != 0
	_leave()
	_way = 0
	var steps := roundi((FM.y - FM.x) / STEP) + 1
	_dial = FM.x + posmod(roundi((_dial - FM.x) / STEP) + (0 if scanning else way), steps) * STEP
	_dial = snappedf(_dial, STEP)


func _leave() -> void:   # (off the channel it was on, from its own place)
	if on() != "scanner":
		if on() != "":
			_dial = frequency()
		state.radio.on = "scanner"


func moving() -> bool:
	return on() == "scanner" and _way != 0


## Whose programme it is: the station that is on, the one the needle was left at by hand, or "scanner" / "".
func heard() -> String:
	var id := on()
	if id == "scanner" and not moving():
		for f: String in FREQ:
			if absf(_dial - float(FREQ[f])) < 0.15 and signal_now(f) >= HEARD:
				return f
	return id


## The needle stands at somebody far away.
func listening() -> bool:
	return on() == "scanner" and not moving() and REMOTE.any(func(f: float) -> bool: return absf(_dial - f) < 0.15)


## Until it catches anything but noise: a far-off station, or a channel that reaches here. It stays there (owner, 2026-12-30).
func _scan(delta: float) -> void:
	if _way == 0:
		return
	var before := _dial
	_dial += _way * SCAN_SPEED * delta
	var stops: Array = REMOTE.duplicate()
	for id: String in FREQ:
		if signal_now(id) >= HEARD:
			stops.append(FREQ[id])
	for f: float in stops:
		if before < f and _dial >= f or before > f and _dial <= f:
			_dial = f
			_way = 0
			return
	if _dial > FM.y or _dial < FM.x:   # round to the other end
		_dial = FM.x if _way > 0 else FM.y


## What the scanner picks up at the needle: {id, at, share 0..1, db, (far-off ones) near 0..1}, or {}.
func _picked_up() -> Dictionary:
	for i in REMOTE.size():
		var near := 1.0 - absf(_dial - float(REMOTE[i])) / SCAN_WIDTH
		if near > 0.0:
			var id := "mumble_%d" % (i + 1)
			var length := _length(id)
			if length <= 0.0:
				return {}
			var drift := 0.75 + 0.25 * sin(_clock * 0.9 + i * 2.0)   # comes and goes
			return {"id": id, "at": fmod(_clock, length), "share": near * drift, "near": near, "db": REMOTE_DB}
	for id: String in FREQ:
		var near := (1.0 - absf(_dial - float(FREQ[id])) / SCAN_WIDTH) * signal_now(id)
		if near > 0.0:
			var now := program(id)
			if not now.is_empty():
				return now.merged({"share": near, "db": 0.0})
	return {}


## How the passenger likes what they hear: -1, 0, 1.
func taste(fare: Dictionary) -> int:
	var id := heard()
	if id == "" or signal_now(id) < HEARD:
		return 0
	if str(fare.get("hello", "")).contains(NO_MUSIC):
		return -1
	return int((TASTE[id] as Dictionary).get(str(fare.type), 0))


const QUIET_RADIO := 0.101   # the slider this low (10 %): the cab talks over the announcers (owner, 2026-12-30)


func _process(delta: float) -> void:
	if state == null or car == null:
		return
	_clock += delta
	state.radio.t = _clock
	state.radio.f = _dial
	state.radio.way = _way
	var id := on()
	var silent := id == "" or state.over or (home != null and bool(home.get("inside")))
	var s := 0.0 if silent else signal_now(id)
	if (not silent or app_open) and not state.paused and not state.over:
		_volume_keys(delta)
	_tuning = maxf(0.0, _tuning - delta)
	var clear := 0.0 if _tuning > 0.0 else s
	var scanner := id == "scanner" and _tuning <= 0.0 and not silent
	var source := {}
	if scanner:
		_scan(delta)
		source = _picked_up()
		clear = float(source.get("share", 0.0))
	elif not silent and id != "scanner" and clear > 0.001:
		source = program(id)
	_play(source, silent, scanner)
	var speaking := false
	for p: AudioStreamPlayer in Sfx._voice_pool:
		speaking = speaking or p.playing
	host.talk = talk
	var level := float(Sfx.levels.get("music", 1.0))
	var mute := level <= 0.001 or float(Sfx.levels.get("master", 1.0)) <= 0.001   # (no announcers, no subtitles)
	host.run(delta, heard() if not silent and not mute and heard() in CHANNELS and _tuning <= 0.0 else "", clear, speaking)
	if talk:
		talk.on_break = not state.paused and level > QUIET_RADIO and (host.in_break() or host.bulletin())
	speaking = speaking or (host.in_break() and not state.paused)
	_dip = move_toward(_dip, 1.0 if speaking else 0.0, delta * (5.0 if speaking else 1.2))
	_song = move_toward(_song, 0.0 if host.bulletin() else 1.0, delta / (0.8 if host.bulletin() else 2.5))
	var outside := OUTSIDE if state.paused else 0.0
	_steer(_music, LEVEL + DIP * _dip + outside + float(source.get("db", 0.0)), clear * _song, delta)
	# Static: none on a channel that comes in well, always some behind the far-off ones; there it goes by the needle's
	# place alone, so it doesn't rise and fall with their voices, nor
	# dip while anybody speaks (owner, 2026-12-30: one loudness in one place).
	var static_ := 1.0 - float(source.near) * 0.75 if source.has("near") else 1.0 - minf(clear / CLEAN, 1.0)
	_steer(_hiss, (SCANNER if scanner else NOISE) + outside, 0.0 if silent else static_, delta)
	# The static slides up and down while the needle moves.
	_hiss.pitch_scale = 1.0 if not scanner or not moving() else 1.0 + 0.22 * sin(_dial * 7.0)
	if not silent and heard() == "palace" and clear > HEARD and not state.paused and needs:
		needs.set("rage", maxf(0.0, float(needs.get("rage")) - Economy.RADIO_CALM * delta))


## - / +: the same volume as the Radio slider in Settings, saved like it.
func _volume_keys(delta: float) -> void:
	var by := int(Input.is_action_pressed("radio_louder")) - int(Input.is_action_pressed("radio_quieter"))
	if by == 0:
		return
	if Input.is_action_just_pressed("radio_louder") or Input.is_action_just_pressed("radio_quieter"):
		_louder_t = VOLUME_REPEAT.x
	else:
		_louder_t -= delta
		if _louder_t > 0.0:
			return
		_louder_t = VOLUME_REPEAT.y
	var was := Career.volume("music")
	var v := clampf(snappedf(was + by * VOLUME_STEP, VOLUME_STEP), 0.0, 1.0)
	if not is_equal_approx(v, was):
		Career.set_volume("music", v)
		Sfx.apply_volume("music", v)
	if not app_open:   # (the app shows it itself)
		state.say(tr("RADIO_VOLUME") % roundi(v * 100.0), "feed", "radio_volume")


func _play(now: Dictionary, silent: bool, scanner: bool) -> void:
	var hiss := "" if silent else "noise_fm"
	if hiss != "" and str(_hiss.get_meta("id", "")) != hiss:
		_hiss.stream = _stream(hiss)
		_hiss.set_meta("id", hiss)
	if hiss != "" and _hiss.stream and not _hiss.playing:
		_hiss.play(randf() * _hiss.stream.get_length() * 0.9)
	if now.is_empty():
		return
	if _track != now.id or not _music.playing:
		_track = now.id
		_music.stream = _stream(_track)
		_music.play(minf(now.at, maxf(0.0, _length(_track) - 0.1)))


## Towards `db` at `share` 0..1 of its loudness; stops once it can't be heard.
func _steer(p: AudioStreamPlayer, db: float, share: float, delta: float) -> void:
	var to := db + linear_to_db(maxf(share, 0.0001))
	p.volume_db = lerpf(p.volume_db, maxf(to, -80.0), 1.0 - exp(-9.0 * delta))
	if share <= 0.001 and p.volume_db < -55.0 and p.playing:
		p.stop()


static func _length(id: String) -> float:
	var s := _stream(id)
	return s.get_length() if s else 0.0


static func _stream(id: String) -> AudioStream:
	if not _streams.has(id):
		var s: AudioStream = null
		for ext in ["mp3", "ogg"]:
			if s == null and ResourceLoader.exists(DIRS[0] + id + "." + ext):
				s = load(DIRS[0] + id + "." + ext)
			elif s == null and FileAccess.file_exists(DIRS[1] + id + "." + ext):
				s = AudioStreamMP3.load_from_file(DIRS[1] + id + ".mp3") if ext == "mp3" else AudioStreamOggVorbis.load_from_file(DIRS[1] + id + ".ogg")
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		_streams[id] = s
	return _streams[id]


func _exit_tree() -> void:
	for p in [_music, _hiss]:
		p.stop()
		p.stream = null
	_streams.clear()
