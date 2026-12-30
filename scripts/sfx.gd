extends Node
## Sound manager (autoload "Sfx"): audio buses, volume settings, one-shots, loops, crossfading beds,
## and the click/hover sounds of every button in the game (hooked up automatically).
##
## Buses: Master <- Effects (the taxi, phone, cut-ins) <- World (traffic and things out in the city;
## muffled inside the smog) Megaphone (police loudspeaker) and Radio (police radio chatter), Master <- Ambience (layer beds), Master <- Interface (menus, buttons).
## Volumes (0..1) live in settings.json (Career.volume / set_volume): master, effects, ambience, interface.
## Sounds are named "fs/<file>" (assets/audio/fs, Freesound CC0), "k/<file>" (assets/audio/kenney, CC0)
## or "own/<file>" (assets/audio/effects, recorded by the owner, mp3)
## or "el/<file>" (assets/audio/el, mp3 from ElevenLabs via tools/make_sfx.ps1).
##
## Game sounds stop while the game is paused (Esc); menu sounds keep playing.

const BUSES := {"Effects": "Master", "World": "Effects", "Megaphone": "Effects", "Radio": "Effects", "Tv": "Effects", "Ambience": "Master", "Interface": "Master",
	"Music": "Master"}   # Music = the taxi's radio (radio.gd); "Radio" is the police one
const VOLUMES := {"master": "Master", "effects": "Effects", "ambience": "Ambience", "music": "Music", "interface": "Interface"}
var levels := {}            # the volumes as set now, 0..1 (Career.volume reads the file: not for every frame)
const MUSIC_NORMAL := 0.7    # the radio's slider: here the music is as mixed (it starts at 0.5, Career.volume; owner, 2026-12-30) ...
const MUSIC_BOOST := 5.2     # ... and this many dB louder at 100 % (owner, 2026-12-30: the old 100 % was too quiet)
const MUFFLE_HZ := Vector2(20000.0, 700.0)   # World low-pass cutoff: clear .. deep in the smog
const POOL := 16
## Per-take loudness trims ("<lang>/<line>": dB), set by ear after listening.
const VOICE_GAIN := {
	"ru/cop_smog": 2.0,   # owner: 15 % louder
}

var _cache := {}
var _game: Node            # pausable holder for game sounds
var _ui: Node              # always-on holder for interface sounds
var _pool: Array[AudioStreamPlayer] = []
var _ui_pool: Array[AudioStreamPlayer] = []
var _voice_pool: Array[AudioStreamPlayer] = []   # spoken lines: own players, so a burst of effects never cuts one off
var _lowpass: AudioEffectLowPassFilter
var _hover_quiet_until := 0
var _last_hover := 0


func _ready() -> void:
	KeyCaps.dress_all()   # not a sound, but this is the one thing that runs before any text is shown
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	_game = Node.new()
	_game.name = "Game"
	_game.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_game)
	_ui = Node.new()
	_ui.name = "Ui"
	add_child(_ui)
	for i in POOL:
		_pool.append(_player(_game, "Effects"))
	for i in 6:
		_ui_pool.append(_player(_ui, "Interface"))
	for i in 4:
		_voice_pool.append(_player(_game, "Effects"))
	for key: String in VOLUMES:
		apply_volume(key, Career.volume(key))
	get_tree().node_added.connect(_on_node_added)


## Quitting: stop everything so no playback outlives the audio server (they leak otherwise).
func _exit_tree() -> void:
	for p in _pool + _ui_pool + _voice_pool:
		p.stop()
		p.stream = null
	_cache.clear()


func _make_buses() -> void:
	for bus: String in BUSES:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	for bus: String in BUSES:
		AudioServer.set_bus_send(AudioServer.get_bus_index(bus), BUSES[bus])
	_lowpass = AudioEffectLowPassFilter.new()
	_lowpass.cutoff_hz = MUFFLE_HZ.x
	AudioServer.add_bus_effect(AudioServer.get_bus_index("World"), _lowpass)
	# Police loudspeaker: a narrow tinny band, a cheap horn's crunch, a slap-back off the towers.
	var mega := AudioServer.get_bus_index("Megaphone")
	var hp := AudioEffectHighPassFilter.new()
	hp.cutoff_hz = 600.0
	hp.resonance = 0.7
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 3400.0
	lp.resonance = 0.8
	var crunch := AudioEffectDistortion.new()
	crunch.mode = AudioEffectDistortion.MODE_OVERDRIVE
	crunch.pre_gain = 8.0
	crunch.drive = 0.45
	crunch.post_gain = -4.0
	var echo := AudioEffectDelay.new()
	echo.dry = 1.0
	echo.tap1_active = true
	echo.tap1_delay_ms = 140.0
	echo.tap1_level_db = -11.0
	echo.tap2_active = true
	echo.tap2_delay_ms = 310.0
	echo.tap2_level_db = -18.0
	echo.feedback_active = false
	var loud := AudioEffectAmplify.new()
	loud.volume_db = -3.0
	for fx: AudioEffect in [hp, lp, crunch, echo, loud]:
		AudioServer.add_bus_effect(mega, fx)
	# Police radio: narrower still, crushed and gritty, dry (no street around it).
	var radio := AudioServer.get_bus_index("Radio")
	var r_hp := AudioEffectHighPassFilter.new()
	r_hp.cutoff_hz = 450.0
	r_hp.resonance = 0.9
	var r_lp := AudioEffectLowPassFilter.new()
	r_lp.cutoff_hz = 2600.0
	r_lp.resonance = 0.9
	var grit := AudioEffectDistortion.new()
	grit.mode = AudioEffectDistortion.MODE_LOFI
	grit.pre_gain = 6.0
	grit.drive = 0.55
	grit.post_gain = -2.0
	var r_loud := AudioEffectAmplify.new()
	r_loud.volume_db = -6.0
	for fx: AudioEffect in [r_hp, r_lp, grit, r_loud]:
		AudioServer.add_bus_effect(radio, fx)
	# The TV in the driver's room: a small set's speaker, a touch of the room around it.
	var tv := AudioServer.get_bus_index("Tv")
	var t_hp := AudioEffectHighPassFilter.new()
	t_hp.cutoff_hz = 220.0
	var t_lp := AudioEffectLowPassFilter.new()
	t_lp.cutoff_hz = 5200.0
	var t_room := AudioEffectReverb.new()
	t_room.room_size = 0.15
	t_room.damping = 0.7
	t_room.wet = 0.12
	t_room.dry = 1.0
	var t_loud := AudioEffectAmplify.new()
	t_loud.volume_db = -4.0
	for fx: AudioEffect in [t_hp, t_lp, t_room, t_loud]:
		AudioServer.add_bus_effect(tv, fx)


func _player(parent: Node, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	parent.add_child(p)
	stop_on_exit(p)
	return p


## A player freed while still playing leaks its playback at quit: stop it as it leaves the tree.
static func stop_on_exit(p: Node) -> void:
	p.tree_exiting.connect(p.stop)


# ---------------------------------------------------------------- settings

## Sets a volume (0..1) on its bus; 0 mutes it.
func apply_volume(key: String, v: float) -> void:
	levels[key] = v
	var idx := AudioServer.get_bus_index(VOLUMES[key])
	var db := linear_to_db(maxf(v, 0.0001))
	if key == "music":
		db = linear_to_db(maxf(v / MUSIC_NORMAL, 0.0001)) if v <= MUSIC_NORMAL else MUSIC_BOOST * (v - MUSIC_NORMAL) / (1.0 - MUSIC_NORMAL)
	AudioServer.set_bus_volume_db(idx, db)
	AudioServer.set_bus_mute(idx, v <= 0.001)


## 0 = clear, 1 = deep in the smog: muffles traffic and the city's one-shots.
func set_muffle(amount: float) -> void:
	var k := clampf(amount, 0.0, 1.0)
	_lowpass.cutoff_hz = exp(lerpf(log(MUFFLE_HZ.x), log(MUFFLE_HZ.y), k))


# ---------------------------------------------------------------- streams

## "fs/cash" -> res://assets/audio/fs/cash.ogg (cached).
func stream(sound: String) -> AudioStream:
	if not _cache.has(sound):
		var parts := sound.split("/")
		if parts[0] == "el":   # ElevenLabs effects (tools/make_sfx.ps1), mp3
			_cache[sound] = load("res://assets/audio/el/%s.mp3" % parts[1])
		elif parts[0] == "own":   # the owner's own recordings
			_cache[sound] = load("res://assets/audio/effects/%s.mp3" % parts[1])
		else:
			var dir := "fs" if parts[0] == "fs" else "kenney"
			_cache[sound] = load("res://assets/audio/%s/%s.ogg" % [dir, parts[1]])
	return _cache[sound]


## A random one of `<prefix>0..n-1` (Kenney numbering: impactMetal_heavy_000..004).
static func variant(prefix: String, n: int) -> String:
	return "%s%03d" % [prefix, randi() % n]


## The stream set to loop. Loop sounds (engines, hiss, wind, fire, pump) are only ever used as
## loops, so the shared stream is switched (a duplicate leaked its packets at exit).
func looped(sound: String) -> AudioStream:
	var s := stream(sound)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	return s


# ---------------------------------------------------------------- playing

## A one-shot (2D). `length` > 0 fades it out over its last 0.3 s and stops it there (long files).
func play(sound: String, db := 0.0, pitch := 1.0, bus := "Effects", from := 0.0, length := -1.0) -> AudioStreamPlayer:
	var pool := _ui_pool if bus == "Interface" else _pool
	var p := _free_player(pool)
	p.bus = bus
	p.stream = stream(sound)
	p.volume_db = db
	p.pitch_scale = pitch
	p.play(from)
	if length > 0.0:
		var tw := p.create_tween()
		tw.tween_interval(maxf(0.0, length - 0.3))
		tw.tween_property(p, "volume_db", -60.0, 0.3)
		tw.tween_callback(p.stop)
		p.set_meta("tw", tw)
	return p


## Per-take gain (dB) that evens out the voice takes' loudness: assets/audio/voice/gain.txt, written by
## tools/voice_loudness.py (`lang/id <tab> dB`), loaded on first use.
static var _gains := {}
static var _gains_read := false
static func _loudness() -> Dictionary:
	if not _gains_read:
		_gains_read = true
		var f := FileAccess.open("res://assets/audio/voice/gain.txt", FileAccess.READ)
		while f and not f.eof_reached():
			var parts := f.get_line().split("	")
			if parts.size() == 2:
				_gains[parts[0]] = parts[1].to_float()
	return _gains


## A spoken line, if it has been recorded: res://assets/audio/voice/<en|uk|ru>/<line>.ogg or .mp3
## (tools/make_voices.ps1; English when the current language has no take). Returns the player, or null
## (the caption alone carries the line). `fx` = "" plain, "Megaphone" (police loudspeaker) or "Radio"
## (police radio, with a squelch click before and after).
func voice(line: String, db := 0.0, fx := "") -> AudioStreamPlayer:
	var path := _voice_path(line)
	if path == "":
		return null
	var stream: AudioStream = load(path)
	var key := path.get_base_dir().get_file() + "/" + line
	db += float(_loudness().get(key, 0.0)) + float(VOICE_GAIN.get(key, 0.0))
	if fx == "Radio":
		_squelch(db)   # before taking a player: the squelch picks free players too
		get_tree().create_timer(stream.get_length() + 0.05, false).timeout.connect(_squelch.bind(db))
	var p := _free_player(_voice_pool)
	p.bus = fx if fx != "" else "Effects"
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = 1.0
	p.set_meta("take", key)   # (Talker: whose mouth moves)
	p.play()
	return p


## The key-up / key-down burst of a radio transmission.
func _squelch(db: float) -> void:
	play("k/click2", db - 4.0, 1.3, "Radio")
	play("k/glitch_%03d" % (1 + randi() % 3), db - 8.0, 1.0, "Radio", 0.0, 0.18)


## Fades out every voice in the cab (the driver's calming breath: RideTalk.hush); loudspeaker, radio and TV go on.
## True if there was one.
func hush_voices() -> bool:
	var any := false
	for p in _voice_pool:
		if p.playing and p.bus == "Effects" and not p.has_meta("tw"):
			any = true
			p.set_meta("take", "")   # (Talker: the mouth is free for the breath)
			var tw := p.create_tween()
			tw.tween_property(p, "volume_db", -60.0, 0.12)
			tw.tween_callback(p.stop)
			p.set_meta("tw", tw)
	return any


## The recorded take of a line in the current language (else English), or null.
func voice_stream(line: String) -> AudioStream:
	var path := _voice_path(line)
	return load(path) if path != "" else null


func _voice_path(line: String) -> String:
	var lang := TranslationServer.get_locale().left(2)
	for l in [lang, "en"]:
		for ext in ["ogg", "mp3"]:
			var path := "res://assets/audio/voice/%s/%s.%s" % [l, line, ext]
			if ResourceLoader.exists(path):
				return path
	return ""


## Interface sound (keeps playing in the pause menu).
func ui(sound: String, db := 0.0, pitch := 1.0) -> void:
	play(sound, db, pitch, "Interface")


func _free_player(pool: Array[AudioStreamPlayer]) -> AudioStreamPlayer:
	var oldest := pool[0]
	for p in pool:
		if not p.playing:
			_kill_tweens(p)
			return p
		if p.get_playback_position() > oldest.get_playback_position():
			oldest = p
	_kill_tweens(oldest)
	return oldest


## A fade-out tween from the player's previous sound must not cut the new one.
func _kill_tweens(p: Node) -> void:
	if p.has_meta("tw"):
		var tw: Tween = p.get_meta("tw")
		if tw and tw.is_valid():
			tw.kill()
		p.remove_meta("tw")


## A one-shot in the world (3D, heard from the camera). Frees itself when done.
func play_at(sound: String, pos: Vector3, db := 0.0, pitch := 1.0, bus := "World", reach := 300.0,
		length := -1.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(sound)
	p.bus = bus
	p.volume_db = db
	p.pitch_scale = pitch
	p.max_distance = reach
	p.unit_size = reach / 12.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_game.add_child(p)
	stop_on_exit(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
	if length > 0.0:
		var tw := p.create_tween()
		tw.tween_interval(maxf(0.0, length - 0.4))
		tw.tween_property(p, "volume_db", -60.0, 0.4)
		tw.tween_callback(p.queue_free)
	return p


## A looping player under `parent`, started silent (set volume_db / pitch_scale every frame).
func loop(sound: String, parent: Node, bus := "Effects", from_random := true) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = looped(sound)
	p.bus = bus
	p.volume_db = -80.0
	parent.add_child(p)
	stop_on_exit(p)
	p.play(randf() * p.stream.get_length() * 0.9 if from_random else 0.0)
	return p


## Moves a loop's volume towards `db` (fast enough to follow the controls, no clicks).
static func steer(p: AudioStreamPlayer, db: float, delta: float, speed := 60.0) -> void:
	p.volume_db = move_toward(p.volume_db, db, speed * delta)


# ---------------------------------------------------------------- buttons

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var b := node as BaseButton
		b.pressed.connect(_on_button_pressed.bind(b))
		b.mouse_entered.connect(_on_button_hover.bind(b))
		b.focus_entered.connect(_on_button_hover.bind(b))
		# A new screen focuses its first button on its own: no hover sound for that.
		_hover_quiet_until = Time.get_ticks_msec() + 150


func _on_button_pressed(b: BaseButton) -> void:
	ui("k/click%d" % (1 + randi() % 3), -4.0 if b.toggle_mode else -2.0)
	_hover_quiet_until = Time.get_ticks_msec() + 150


func _on_button_hover(b: BaseButton) -> void:
	var now := Time.get_ticks_msec()
	if b.disabled or now < _hover_quiet_until or now - _last_hover < 40:
		return
	_last_hover = now
	ui("k/rollover2", -12.0)   # one sound for hover and keyboard focus
