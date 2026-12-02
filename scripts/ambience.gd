extends Node
## City ambience by layer, following `target` (the taxi, or the menu's drifting camera):
## - Smog: an abandoned-industrial drone + a deep ominous bed; now and then a distant siren,
##   falling glass/metal or a groaning structure somewhere around you (3D, muffled by the smog);
## - Lanes: city hum + soft traffic noise; distant horns now and then;
## - Crown: wind. Suburbs: the city fades into wind.
## Beds crossfade over ~60 m at the layer borders. Inside the smog the World bus is muffled (Sfx).
## Upstairs at home: only the smog, faint, through the window.

var target: Node3D
var home: Node                         # optional (the driver's room)

const BORDER := 60.0                   # m: crossfade half-width at the smog top / Crown bottom

var _smog: Array[Bed] = []
var _lanes: Array[Bed] = []
var _crown: Array[Bed] = []
var _next_event := 6.0
var _muffle := 0.0


func _ready() -> void:
	_smog = [_bed("fs/amb_smog", -9.0), _bed("fs/amb_smog_deep", -15.0)]
	_lanes = [_bed("fs/amb_lanes", -13.0), _bed("fs/amb_lanes_soft", -12.0)]
	_crown = [_bed("fs/amb_wind_gentle", -4.0)]


func _bed(sound: String, db: float) -> Bed:
	var b := Bed.new()
	b.sound = sound
	b.base_db = db
	add_child(b)
	return b


func _process(delta: float) -> void:
	if not target:
		return
	var p := target.global_position
	var city := World.smog_amount(p.z)     # 1 in the city, 0 out over the suburbs
	var smog := (1.0 - smoothstep(World.SMOG_TOP - BORDER, World.SMOG_TOP + BORDER, p.y)) * city
	var crown := smoothstep(World.CROWN_BOTTOM - BORDER, World.CROWN_BOTTOM + BORDER, p.y)
	var lanes := clampf(1.0 - smog - crown, 0.0, 1.0) * city
	crown = maxf(crown, 1.0 - city)        # past the edge: open-air wind
	var indoors: bool = home != null and bool(home.get("inside"))
	if indoors:
		smog = 0.18
		lanes = 0.0
		crown = 0.0
	var k := 1.0 - exp(-2.0 * delta)
	for b in _smog:
		b.gain = lerpf(b.gain, smog, k)
	for b in _lanes:
		b.gain = lerpf(b.gain, lanes, k)
	for b in _crown:
		b.gain = lerpf(b.gain, crown, k)
	_muffle = lerpf(_muffle, 1.0 if indoors else (1.0 if World.in_smog(p) else 0.0), k)
	Sfx.set_muffle(_muffle)

	_next_event -= delta
	if _next_event <= 0.0 and not indoors:
		_event(p, smog, lanes)


## A distant one-shot somewhere around: sirens and groaning metal in the smog, horns in the Lanes.
func _event(p: Vector3, smog: float, lanes: float) -> void:
	var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	var at := p + dir * randf_range(70.0, 180.0) + Vector3.UP * randf_range(-40.0, 40.0)
	if smog > 0.5:
		_next_event = randf_range(7.0, 18.0)
		match randi() % 4:
			0:
				Sfx.play_at("fs/amb_siren", at, -2.0, randf_range(0.9, 1.05), "World", 600.0, 9.0)
			1:
				Sfx.play_at("fs/amb_falling_metal", at, 0.0, randf_range(0.8, 1.0), "World", 400.0, 7.0)
			_:
				var g := Sfx.play_at("fs/amb_groan", at, 2.0, randf_range(0.55, 0.75), "World", 400.0, 7.0)
				g.seek(randf_range(0.0, 85.0))
	elif lanes > 0.5:
		_next_event = randf_range(5.0, 14.0)
		if randf() < 0.5:
			Sfx.play_at("fs/amb_horn1", at, -2.0, randf_range(0.9, 1.15), "World", 500.0, 3.0)
		else:
			var h := Sfx.play_at("fs/amb_horns", at, -4.0, randf_range(0.9, 1.1), "World", 500.0, 4.0)
			h.seek(randf_range(0.0, 10.0))
	else:
		_next_event = 8.0


## A long ambience file played over and over with a crossfade at the seam (any file loops cleanly).
## `gain` 0..1 is the layer's share; `base_db` its level at full share.
class Bed extends Node:
	var sound := ""
	var base_db := 0.0
	var gain := 0.0
	const FADE := 3.0
	var _p: Array[AudioStreamPlayer] = []
	var _cur := 0

	func _ready() -> void:
		for i in 2:
			var p := AudioStreamPlayer.new()
			p.stream = Sfx.stream(sound)
			p.bus = "Ambience"
			p.volume_db = -80.0
			add_child(p)
			Sfx.stop_on_exit(p)
			_p.append(p)
		_p[0].play(randf() * _p[0].stream.get_length() * 0.7)

	func _process(_delta: float) -> void:
		var a := _p[_cur]
		var b := _p[1 - _cur]
		var left := a.stream.get_length() - a.get_playback_position()
		if not a.playing:
			left = 0.0
		if left < FADE and not b.playing:
			b.play()
		if left <= 0.02:
			a.stop()
			_cur = 1 - _cur
			return
		var x := clampf(left / FADE, 0.0, 1.0)   # 1 = all a
		a.volume_db = base_db + linear_to_db(maxf(gain * sqrt(x), 0.0001))
		if b.playing:
			b.volume_db = base_db + linear_to_db(maxf(gain * sqrt(1.0 - x), 0.0001))
