extends Node3D
## The driver's room, inside the home tower right behind the garage (floor 203): a tiny room with a
## bench bed, a futuristic teapot, a fridge with snacks, a TV, a lamp that never goes off and a
## panoramic window full of flowing smog (shaders/home_smog.gdshader).
##
## The game starts here, and flying up to the home garage (no passenger) plays a cut-in of the
## car backing in, then fades into the room. In the room the clock stands still: A/D picks a thing
## (the camera turns to it), G (or Enter) uses it, each with a short cut-in scene:
## bed = sleep 8 h, teapot = tea, fridge = a snack, TV = calms the rage, door = back to the car
## (the leave-the-garage scene). At the door with a damaged car, W/S picks between going down as it
## is and repairing it first (the car fixed in the garage below).
## Coordinates: this node sits at the garage floor height, so x/z are world x/z and y is height above
## that floor.

const SmogShader := preload("res://shaders/home_smog.gdshader")
const TvShader := preload("res://shaders/home_tv.gdshader")

# The room (x/z world, y from the floor).
const X0 := -10.6
const X1 := -4.7
const Z0 := 9.0
const Z1 := 12.9
const H := 2.7
const WIN_X0 := -10.25                  # the panoramic window in the south wall
const WIN_X1 := -5.15
const WIN_Y0 := 0.35
const WIN_Y1 := 2.45
const DOOR_Z0 := 9.3                    # the door to the garage stairs, in the east wall
const DOOR_Z1 := 10.2
const DOOR_H := 2.05
const MATTRESS_TOP := 0.51

## The things you can pick: [id, name key, camera position, camera looks at].
const ITEMS := [
	["window", "HOME_ITEM_WINDOW", Vector3(-5.2, 2.0, 9.45), Vector3(-8.4, 1.0, 12.9)],
	["bed", "HOME_ITEM_BED", Vector3(-7.5, 1.6, 11.9), Vector3(-10.1, 0.5, 10.5)],
	["tea", "HOME_ITEM_TEA", Vector3(-8.2, 1.55, 11.2), Vector3(-8.75, 0.95, 9.25)],
	["fridge", "HOME_ITEM_FRIDGE", Vector3(-6.5, 1.5, 11.6), Vector3(-7.2, 0.95, 9.3)],
	["door", "HOME_ITEM_DOOR", Vector3(-7.4, 1.6, 11.8), Vector3(-4.75, 1.05, 9.75)],
	["tv", "HOME_ITEM_TV", Vector3(-8.6, 1.35, 11.7), Vector3(-4.75, 1.3, 11.2)],
]
## How many lines each group has (HOME_SAY_<GROUP>_n in the CSV; voice home_<group>_n_<m|f>,
## tools/make_voices.ps1); "tv_news" = HOME_TV_NEWS_n, answered by the "tv" line of the same n.
const SAY_LINES := {"enter": 5, "tea": 4, "fridge": 5, "bed": 3, "door": 3, "tv": 5, "tv_news": 5}

var car: CharacterBody3D
var state: GameState
var needs: Node
var fares: Node
var cutscenes: Node
var atmosphere: Node
var overlays: Array = []                # mirror, phone, route arrows: hidden while at home
var navigator: Node                     # its route home ends when the taxi backs into the garage

var inside := false                     # saved: the career resumes here

var _sel := 0
var _door_pick := 0                     # at the door with a damaged car: 0 repair, then go down (default), 1 go as it is
var _cam: Camera3D
var _cam_look := Vector3.ZERO
var _ui: CanvasLayer
var _title: Label
var _text: Label
var _caption_layer: CanvasLayer
var _caption: Label
var _saved_vis := {}
var _armed := false                     # flying into the garage zone (not starting in it) brings you home
var _first := true
var _busy_said := false
var _say_last := {}                     # group -> the line said last (never twice running)
var _sub_layer: CanvasLayer             # subtitles of what the driver and the TV say
var _sub: Label
var _sub_token := 0
var _scene_id := 0                      # delayed lines are dropped if their scene was skipped
var _in_scene := false
var _tv_voice: AudioStreamPlayer

var _me: Node3D                         # the driver in the scenes (a Models.person)
var _me_root: Node3D
var _ik: SkeletonModifier3D
var _ik_target: Node3D
var _ik_pole: Node3D
var _lamp: OmniLight3D
var _tea_glow: StandardMaterial3D
var _tea_steam: CPUParticles3D
var _cup_tea: Node3D
var _fridge_door: Node3D
var _fridge_inner: StandardMaterial3D
var _fridge_light: OmniLight3D
var _snack: Node3D
var _snack_home := Vector3.ZERO
var _tv_mat: ShaderMaterial
var _tv_light: OmniLight3D
var _door: Node3D
var _weld: OmniLight3D
var _spark_clock := 0.0
var _test := false
var _test_wait := 0.0
var _test_step := 0


func _ready() -> void:
	position = Vector3(0, World.HOME_PAD_Y, 0)
	visible = false
	_build_room()
	_build_window()
	_build_furniture()
	_build_driver()
	_cam = Camera3D.new()
	_cam.fov = 58.0
	_cam.near = 0.05
	_cam.far = 300.0
	_cam.cull_mask = 0xFFFFF & ~CarFx.LAYER_DRIVER
	add_child(_cam)
	_build_ui()
	_test = "--test-home" in OS.get_cmdline_user_args()

# ---------------------------------------------------------------- coming and going

## Into the room (game start, loading a career saved at home, after the arrive cut-in):
## the car parks in the garage below, the screen fades in from black on the room.
func enter() -> void:
	inside = true
	visible = true
	atmosphere.set("indoor", true)
	needs.set("at_home", true)
	car.call("place", World.garage_xf(World.HOME_PAD_Y, 1.0, false))
	_hide_overlays()
	needs.call("refuel_full")   # the garage pump fills the car up while you're upstairs
	_sel = 0
	_door_pick = 0
	var item: Array = ITEMS[0]
	_cam.position = item[2]
	_cam_look = item[3]
	_cam.look_at(to_global(_cam_look), Vector3.UP)
	_reset_props()
	Sfx.play("el/home_door_close", -6.0)   # shut behind you as the room fades in
	_scene(1.6, func(t: float) -> void:
		cutscenes.call("set_fade", 1.0 - clampf(t / 1.1, 0.0, 1.0))
		_door.position.z = -(DOOR_Z1 - DOOR_Z0) * (1.0 - _ease(clampf((t - 0.2) / 0.8, 0.0, 1.0))),
		1.0, _say.bind("enter", _first_enter_line()))
	state.save_game()


## The very first time in the room on a new career it's always "Home sweet home" (owner); else random.
func _first_enter_line() -> int:
	if state.get("new_career"):
		state.set("new_career", false)
		_say_last["enter"] = 1
		return 1
	return 0


## The door: the driver walks out, the screen goes black, then the car floats out of the garage.
func _leave() -> void:
	_ui.visible = false
	_say("door")
	var from := Vector3(-6.7, 0.0, 10.9)
	var to := Vector3(-4.95, 0.0, 9.75)
	_show_me(from, _yaw_towards(to - from))
	_play_anim("Walk")
	Sfx.play("el/home_steps", -4.0)
	get_tree().create_timer(0.25).timeout.connect(func() -> void: Sfx.play("el/home_door_open", -3.0))
	cutscenes.call("play_custom", 2.2, _cam, func(t: float) -> void:
		_cam_at(Vector3(-7.6, 1.6, 11.7), Vector3(-4.8, 1.05, 9.9))
		_me_root.position = from.lerp(to, clampf(t / 1.6, 0.0, 1.0))
		_door.position.z = -(DOOR_Z1 - DOOR_Z0) * _ease(clampf((t - 0.3) / 0.6, 0.0, 1.0))
		cutscenes.call("set_fade", clampf((t - 1.4) / 0.7, 0.0, 1.0)),
		_out_of_room)
	# Straight on (from the black): the car leaves the garage. Back in control after that.
	cutscenes.call("play_leave_garage", World.garage_xf(World.HOME_PAD_Y, 1.0, false),
		World.garage_xf(World.HOME_PAD_Y, 1.0, true), true, _restore_overlays)


func _out_of_room() -> void:
	inside = false
	visible = false
	_armed = false
	atmosphere.set("indoor", false)
	needs.set("at_home", false)
	_reset_props()


func _hide_overlays() -> void:
	_saved_vis.clear()
	for o: Node in overlays:
		_saved_vis[o] = o.get("visible")
		o.set("visible", false)


func _restore_overlays() -> void:
	for o: Node in _saved_vis:
		if is_instance_valid(o):
			o.set("visible", _saved_vis[o])
	_saved_vis.clear()
	state.save_game()


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if not car or state.over:
		return
	if _test:
		_run_test(delta)
	if not inside:
		_watch_arrival()
		_ui.visible = false
		return
	var busy: bool = cutscenes.get("busy")
	_ui.visible = not busy and not get_tree().paused
	if busy:
		return
	# Upstairs: the world waits (no clock, no offers), the car sits in the garage.
	state.paused = true
	car.set("scripted", true)
	for o: Node in overlays:
		o.set("visible", false)
	_lamp.light_energy = 1.9 + 0.04 * sin(Time.get_ticks_msec() * 0.011)   # hums, never goes off
	_pick_input()
	if not inside or cutscenes.get("busy"):
		return
	var item: Array = ITEMS[_sel]
	var k := 1.0 - exp(-delta * 5.0)
	_cam.position = _cam.position.lerp(item[2], k)
	_cam_look = _cam_look.lerp(item[3], k)
	_cam.look_at(to_global(_cam_look), Vector3.UP)
	_cam.make_current()
	_update_ui()


## Out in the city: flying into the home garage zone (no passenger) takes you home.
func _watch_arrival() -> void:
	if cutscenes.get("busy") or state.paused:
		return
	var here := World.at_home_garage(car.global_position)
	if _first:   # loaded or teleported into the zone: only a fresh arrival counts
		_first = false
		_armed = not here
		return
	if not here:
		_armed = true
		_busy_said = false
		return
	if not _armed or car.velocity.length() < 0.5 or bool(car.get("scripted")):
		return
	if int(fares.get("stage")) != 0:
		if not _busy_said:
			_busy_said = true
			state.say(tr("HOME_ROUTE_BUSY"))
		return
	_armed = false
	if navigator:
		navigator.call("arrived")
	cutscenes.call("play_arrive_home", World.garage_xf(World.HOME_PAD_Y, 1.0, false), enter)


func _pick_input() -> void:
	var count := ITEMS.size()
	if Input.is_action_just_pressed("yaw_left"):
		_sel = posmod(_sel - 1, count)
		_door_pick = 0
	if Input.is_action_just_pressed("yaw_right"):
		_sel = posmod(_sel + 1, count)
		_door_pick = 0
	var at_door := str((ITEMS[_sel] as Array)[0]) == "door" and _repair_cost() > 0.0
	if at_door and (Input.is_action_just_pressed("throttle") or Input.is_action_just_pressed("brake")):
		_door_pick = 1 - _door_pick
	var quick := {"pick_1": "bed", "pick_2": "tea", "pick_3": "fridge", "pick_4": "tv", "sleep": "bed"}
	for action: String in quick:
		if Input.is_action_just_pressed(action):
			_sel = _index_of(quick[action])
			_use(quick[action])
			return
	var go := Input.is_action_just_pressed("use") or (Input.is_action_just_pressed("confirm")
		and not Input.is_action_just_pressed("pause"))
	if go:
		_use("repair_go" if at_door and _door_pick == 0 else str((ITEMS[_sel] as Array)[0]))


func _index_of(id: String) -> int:
	for i in ITEMS.size():
		if (ITEMS[i] as Array)[0] == id:
			return i
	return 0


func _use(id: String) -> void:
	match id:
		"bed":
			_play_sleep()
		"tea":
			_play_tea()
		"fridge":
			if state.money < Economy.HOME_SNACK_PRICE:
				state.say(tr("MSG_NO_MONEY"))
			else:
				_play_fridge()
		"tv":
			_play_tv()
		"door":
			_leave()
		"repair", "repair_go":   # repair_go: the door's default, repaired and then straight down to the car
			var cost := _repair_cost()
			if state.money < cost:
				state.say(tr("HOME_REPAIR_NO_MONEY") % Economy.money(cost))
			else:
				_play_repair(cost, _leave if id == "repair_go" else Callable())


## Body and sonar repair at the garage below (same prices as before), 0 when nothing to fix.
func _repair_cost() -> float:
	var dmg: float = car.get("damage")
	var sonar_loss := 100.0 - float(car.get("sonar_health"))
	if dmg < 1.0 and sonar_loss < 1.0:
		return 0.0
	return ceilf(dmg) * Economy.REPAIR_PER_PERCENT + ceilf(sonar_loss) * Economy.SONAR_REPAIR_PER_PERCENT


func _update_ui() -> void:
	var item: Array = ITEMS[_sel]
	var line := ""
	match str(item[0]):
		"window":
			line = tr("HOME_WINDOW_TEXT")
		"bed":
			line = tr("HOME_BED_TEXT") % Economy.SLEEP_HOURS
		"tea":
			line = tr("HOME_TEA_TEXT") % [int(Economy.HOME_TEA_FATIGUE), int(Economy.HOME_TEA_RAGE), Economy.HOME_TEA_MINUTES]
		"fridge":
			line = tr("HOME_FRIDGE_TEXT") % [Economy.money(Economy.HOME_SNACK_PRICE), int(Economy.HOME_SNACK_HUNGER)]
		"tv":
			line = tr("HOME_TV_TEXT") % [int(Economy.HOME_TV_RAGE), Economy.HOME_TV_MINUTES]
		"door":
			line = tr("HOME_DOOR_TEXT")
	var controls := tr("HOME_CONTROLS")
	var cost := _repair_cost()
	if str(item[0]) == "door" and cost > 0.0:
		# Two ways out: as it is, or repaired first.
		var opts := [tr("HOME_DOOR_REPAIR") % Economy.money(cost), tr("HOME_DOOR_GO")]
		if state.money < cost:
			opts[0] = tr("HOME_REPAIR_NO_MONEY") % Economy.money(cost)
		line = ""
		for i in 2:
			line += ("▶ " if i == _door_pick else "    ") + str(opts[i]) + ("\n" if i == 0 else "")
		controls = tr("HOME_CONTROLS_DOOR")
	_title.text = "◀  " + tr(str(item[1])) + "  ▶"
	_text.text = line + "\n" + controls
	var vs := get_viewport().get_visible_rect().size
	_title.reset_size()
	_text.reset_size()
	_text.position = Vector2((vs.x - _text.size.x) / 2.0, vs.y - _text.size.y - 36.0)
	_title.position = Vector2((vs.x - _title.size.x) / 2.0, _text.position.y - _title.size.y - 4.0)


# ---------------------------------------------------------------- the scenes

## Plays a room scene: `frame.call(t)` animates it; `effect` (what it does to the driver) runs once
## at `effect_at` seconds, or at the end if the scene was skipped before that.
func _scene(length: float, frame: Callable, effect_at := -1.0, effect := Callable(), then := Callable()) -> void:
	_ui.visible = false
	_scene_id += 1
	_in_scene = true
	var applied := [false]
	var run := func(t: float) -> void:
		frame.call(t)
		if effect.is_valid() and not applied[0] and effect_at >= 0.0 and t >= effect_at:
			applied[0] = true
			effect.call()
	var done := func() -> void:
		if effect.is_valid() and not applied[0]:
			applied[0] = true
			effect.call()
		_after_scene()
		if then.is_valid():
			then.call()
	cutscenes.call("play_custom", length, _cam, run, done)


func _after_scene() -> void:
	_in_scene = false
	if _tv_voice and _tv_voice.playing:   # skipped mid-news: the set goes off
		_tv_voice.stop()
		_tv_voice = null
	if not inside:
		return
	_reset_props()
	_caption_layer.visible = false
	state.paused = true
	car.set("scripted", true)
	_cam.make_current()
	state.save_game()


# ---------------------------------------------------------------- what the driver (and the TV) says

## A random line of a group (SAY_LINES), never the one said last time.
func _pick(group: String) -> int:
	var count: int = SAY_LINES[group]
	var n := randi_range(1, count)
	if n == int(_say_last.get(group, 0)) and count > 1:
		n = n % count + 1
	_say_last[group] = n
	return n


## Seconds a take lasts (a guess from the subtitle when it isn't recorded).
func _take_length(line: String, text: String) -> float:
	var take := Sfx.voice_stream(line)
	return take.get_length() if take else 1.0 + 0.06 * text.length()


## Seconds the driver's take of line n of `group` lasts.
func _line_length(group: String, n: int) -> float:
	return _take_length("home_%s_%d_%s" % [group, n, needs.call("voice_tag")], tr("HOME_SAY_%s_%d" % [group.to_upper(), n]))


## The driver says a line of `group` (male/female take by the look), with a subtitle; "tv_news" =
## the anchor on the set instead. n = 0: a random one.
func _say(group: String, n := 0) -> void:
	if n == 0:
		n = _pick(group)
	if group == "tv_news":
		var key := "HOME_TV_NEWS_%d" % n
		_tv_voice = Sfx.voice("home_tv_news_%d" % n, 0.0, "Tv")
		_subtitle(tr(key), Color(0.7, 0.88, 1.0), _take_length("home_tv_news_%d" % n, tr(key)))
		return
	var line := "home_%s_%d_%s" % [group, n, needs.call("voice_tag")]
	var text := tr("HOME_SAY_%s_%d" % [group.to_upper(), n])
	print("[home] says ", line)
	Sfx.voice(line, -2.0)
	_subtitle(text, Color(1.0, 0.9, 0.72), _take_length(line, text))


## A line `delay` seconds into the scene about to start (call it right before _scene); dropped if
## the scene was skipped by then.
func _say_later(delay: float, group: String, n := 0) -> void:
	var id := _scene_id + 1
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if _in_scene and _scene_id == id:
			_say(group, n))


func _subtitle(text: String, color: Color, length: float) -> void:
	_sub_token += 1
	var token := _sub_token
	_sub.text = text
	_sub.add_theme_color_override("font_color", color)
	_sub_layer.visible = true
	get_tree().create_timer(length + 0.5).timeout.connect(func() -> void:
		if _sub_token == token:
			_sub_layer.visible = false)


## Sleep: lying on the bench bed under the lamp (it stays on), black, "8 hours later", sitting up.
func _play_sleep() -> void:
	_say("bed")
	_show_me(Vector3(-10.1, MATTRESS_TOP + 0.05, 11.62), PI)
	_scene(5.4, func(t: float) -> void:
		if t < 3.9:
			_lie_me(Vector3(-10.1, MATTRESS_TOP + 0.05, 11.62))
			var k := _ease(clampf(t / 3.0, 0.0, 1.0))
			_cam_at(Vector3(-8.3, 1.5, 11.9).lerp(Vector3(-8.95, 1.15, 11.35), k), Vector3(-10.1, 0.6, 10.5))
			cutscenes.call("set_fade", clampf((t - 2.3) / 0.7, 0.0, 1.0))
		else:
			_sit_me(Vector3(-9.95, 0.0, 10.9), -PI / 2.0)
			_cam_at(Vector3(-7.2, 1.35, 12.1), Vector3(-9.8, 0.85, 10.9))
			cutscenes.call("set_fade", 1.0 - clampf((t - 3.9) / 0.7, 0.0, 1.0))
		_caption_layer.visible = t > 2.9 and t < 4.2
		_caption.text = tr("HOME_SLEEP_CAPTION") % Plural.n(Economy.SLEEP_HOURS, "WORD_HOURS"),
		3.0, func() -> void: needs.call("sleep_full"))


## Tea: the teapot's ring warms from blue to orange, it steams, the cup fills.
func _play_tea() -> void:
	var n := _pick("tea")
	_say_later(2.0, "tea", n)
	_show_me(Vector3(-9.15, 0.0, 9.95), 0.2)
	_play_anim("Idle")
	_scene(maxf(5.0, 2.0 + _line_length("tea", n) + 0.5), func(t: float) -> void:
		var k := _ease(clampf(t / 5.0, 0.0, 1.0))
		_cam_at(Vector3(-7.75, 1.6, 10.45).lerp(Vector3(-8.0, 1.45, 10.1), k), Vector3(-8.75, 1.0, 9.25))
		var heat := clampf((t - 0.3) / 1.9, 0.0, 1.0)
		_tea_glow.emission = Color(0.2, 0.8, 1.0).lerp(Color(1.0, 0.45, 0.1), heat)
		_tea_glow.emission_energy_multiplier = 2.0 + 2.0 * heat
		_tea_steam.emitting = t > 1.6 and t < 4.6
		_cup_tea.scale.y = maxf(0.02, clampf((t - 2.8) / 1.0, 0.0, 1.0)),
		4.0, func() -> void: needs.call("home_tea"))


## Fridge: the door swings open, cold light, the driver reaches in for a snack, shuts it.
func _play_fridge() -> void:
	var stand := Vector3(-7.15, 0.0, 10.3)
	_show_me(stand, 0.0)
	_play_anim("Idle")
	_ik_pole.position = Vector3(-6.7, 0.8, 10.5)
	var n := _pick("fridge")
	_say_later(2.4, "fridge", n)
	_scene(maxf(4.8, 2.4 + _line_length("fridge", n) + 0.5), func(t: float) -> void:
		_cam_at(Vector3(-6.1, 1.5, 11.0), Vector3(-7.15, 1.0, 9.45))
		var open := _ease(clampf((t - 0.3) / 0.8, 0.0, 1.0)) * (1.0 - _ease(clampf((t - 3.1) / 0.7, 0.0, 1.0)))
		_fridge_door.rotation.y = -1.75 * open
		_fridge_light.light_energy = 0.9 * open
		_fridge_inner.emission_energy_multiplier = 0.35 * open
		# Reach in (1.1-1.8), grab it, bring it out to the chest (2.0-2.8), arm down (3.2-3.8).
		var chest := Vector3(-6.95, 1.15, 10.0)
		var reach := _ease(clampf((t - 1.1) / 0.7, 0.0, 1.0))
		var back := _ease(clampf((t - 2.0) / 0.8, 0.0, 1.0))
		_ik_target.position = Vector3(-6.85, 0.95, 10.1).lerp(_snack_home + Vector3(0, 0.02, 0.05), reach).lerp(chest, back)
		if _ik:
			_ik.influence = reach * (1.0 - _ease(clampf((t - 3.2) / 0.6, 0.0, 1.0)))
		_snack.position = _snack_home if t < 1.85 else _ik_target.position - Vector3(0, 0.02, 0.05)
		_snack.visible = t < 3.3,
		3.0, func() -> void: needs.call("home_snack"))


## TV: sitting on the edge of the bed, the screen's light flickering on the face.
func _play_tv() -> void:
	_show_me(Vector3(-9.95, 0.0, 11.1), -PI / 2.0)
	_tv_mat.set_shader_parameter("channel_seed", randf() * 10.0)
	# A news item on the set (HOME_TV_NEWS_n), then the driver's answer to it (HOME_SAY_TV_n): the
	# scene lasts as long as both takes.
	var n := _pick("tv")
	var news := _take_length("home_tv_news_%d" % n, tr("HOME_TV_NEWS_%d" % n))
	var reply_at := 0.5 + news + 0.4
	var reply := _take_length("home_tv_%d_%s" % [n, needs.call("voice_tag")], tr("HOME_SAY_TV_%d" % n))
	var length := maxf(5.5, reply_at + reply + 0.6)
	_say_later(0.5, "tv_news", n)
	_say_later(reply_at, "tv", n)
	_scene(length, func(t: float) -> void:
		_sit_me(Vector3(-9.95, 0.0, 11.1), -PI / 2.0)
		var on := clampf(t / 0.3, 0.0, 1.0)
		_tv_mat.set_shader_parameter("on", on)
		if fmod(t, 0.12) < 0.02:
			_tv_light.light_color = Color(randf_range(0.4, 1.0), randf_range(0.4, 1.0), randf_range(0.5, 1.0))
		_tv_light.light_energy = on * randf_range(1.0, 1.6)
		if t < 2.7:
			_cam_at(Vector3(-6.6, 1.2, 10.5).lerp(Vector3(-7.3, 1.12, 10.75), t / 2.7), Vector3(-9.9, 1.0, 11.1))
		elif t < reply_at:
			_cam_at(Vector3(-10.4, 1.8, 12.4), Vector3(-4.75, 1.25, 11.2))
		else:   # back on the face for the answer
			_cam_at(Vector3(-7.3, 1.12, 10.75), Vector3(-9.9, 1.0, 11.1)),
		minf(4.5, length - 0.5), func() -> void: needs.call("home_tv"))


## Repair: the camera goes down to the garage, welding sparks fly over the parked car.
## `then`: what follows the scene (the door's "repair and go" walks down to the car).
func _play_repair(cost: float, then := Callable()) -> void:
	var c := to_local(car.global_position)
	Sfx.play("fs/repair_wrench", -6.0, 1.0, "Effects", 0.2, 3.0)
	_scene(3.4, func(t: float) -> void:
		_cam_at(c + Vector3(4.6, 0.7, -1.3), c + Vector3(-0.8, -0.2, 0.2))
		_weld.position = c + Vector3(randf_range(-1.8, 1.8), randf_range(-0.2, 0.4), -1.25)
		_weld.light_energy = randf_range(1.0, 4.0) if t > 0.4 and t < 2.9 else 0.0
		_spark_clock -= get_process_delta_time()
		if t > 0.4 and t < 2.9 and _spark_clock <= 0.0:
			_spark_clock = 0.18
			var fx: Node = car.get("fx")
			if fx:
				fx.call("sparks", to_global(_weld.position), Vector3(0, 0.3, -1).normalized(), 18),
		2.9, func() -> void:
			if state.spend(cost, "BANK_REPAIR"):
				car.call("repair")
				state.say(tr("MSG_REPAIRED") % Economy.money(cost)), then)


# ---------------------------------------------------------------- scene helpers

func _cam_at(pos: Vector3, look: Vector3) -> void:
	_cam.position = pos
	_cam_look = look
	_cam.look_at(to_global(look), Vector3.UP)


func _show_me(pos: Vector3, yaw: float) -> void:
	if not _me:
		return
	_me_root.visible = true
	_me_root.position = pos
	_me_root.rotation = Vector3(0, yaw, 0)
	_me.rotation = Vector3.ZERO
	_me.position = Vector3.ZERO


func _play_anim(anim: String) -> void:
	if _me:
		Models.play(_me, anim)


func _lie_me(pos: Vector3) -> void:
	if not _me:
		return
	_me_root.position = pos
	_me_root.rotation = Vector3(0, PI, 0)   # head to the north end (the pillow)
	_me.rotation = Vector3(PI / 2.0, 0, 0)  # on the back, face up
	Models.pose(_me, 0.12, 0.0, 0.6)


func _sit_me(pos: Vector3, yaw: float) -> void:
	if not _me:
		return
	_me_root.position = pos + Vector3(0, -0.4, 0)   # hips down onto the mattress
	_me_root.rotation = Vector3(0, yaw, 0)
	_me.rotation = Vector3.ZERO
	Models.pose(_me, 1.0, 0.15, 0.3)


static func _yaw_towards(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)   # people face -Z


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


## Everything back to how the room looks between scenes.
func _reset_props() -> void:
	if _me_root:
		_me_root.visible = false
	if _ik:
		_ik.influence = 0.0
	_tea_glow.emission = Color(0.2, 0.8, 1.0)
	_tea_glow.emission_energy_multiplier = 2.0
	_tea_steam.emitting = false
	_cup_tea.scale.y = 0.02
	_fridge_door.rotation.y = 0.0
	_fridge_light.light_energy = 0.0
	_fridge_inner.emission_energy_multiplier = 0.0
	_snack.position = _snack_home
	_snack.visible = true
	_tv_mat.set_shader_parameter("on", 0.0)
	_tv_light.light_energy = 0.0
	_door.position.z = 0.0
	_weld.light_energy = 0.0


# ---------------------------------------------------------------- test helper

## `--test-home` (slot 0). With `--new-game`: starts in the room, uses everything in it (tea,
## fridge, TV, bed, repair, door), flies out, parks out in the street and saves. Without it: loads
## that save (the car should be out in the street), then flies into the garage and comes home.
func _run_test(delta: float) -> void:
	if cutscenes.get("busy") or _test_step < 0:
		_test_wait = 0.0
		return
	_test_wait += delta
	if _test_wait < 0.6:
		return
	_test_wait = 0.0
	var steps := ["tea", "fridge", "tv", "bed", "repair", "repair_go"]
	if _test_step == 0 and not inside:
		_test_log("loaded out in the city")
		var y := World.HOME_PAD_Y + 1.5
		car.call("place", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(20.0, y, 20.0)))
		_test_step = 100
		return
	if _test_step == 100:
		car.global_position = Vector3(14.0, World.HOME_PAD_Y + 1.5, 20.0)
		car.velocity = Vector3(-6.0, 0, 0)
		navigator.set("home", true)
		_test_step = 101
		return
	if _test_step == 101:
		_test_log("after flying into the garage (inside: %s, route home: %s)" % [inside, navigator.get("home")])
		print("[test] home test done")
		_test_step = -1
		return
	if _test_step < steps.size():
		var id: String = steps[_test_step]
		if id == "repair" or id == "repair_go":
			car.set("damage", 30.0)
		_test_log("before " + id)
		_sel = _index_of(id)
		_use(id)
		_test_step += 1
		return
	if _test_step == steps.size():
		_test_log("after leaving (inside: %s)" % inside)
		car.call("place", Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(60.0, World.HOME_PAD_Y + 1.5, 35.0)))
		state.save_game()
		_test_log("parked in the street and saved")
		print("[test] home test done")
		_test_step = -1


func _test_log(what: String) -> void:
	var p := car.global_position
	print("[test] %s: car (%d, %d, %d), money %s, damage %d, fuel %.0f, fatigue %.0f, hunger %.0f, rage %.0f, day %d %s" % [
		what, p.x, p.y, p.z, Economy.money(state.money), car.get("damage"), needs.get("fuel"), needs.get("fatigue"),
		needs.get("hunger"), needs.get("rage"), state.day(), state.clock_text()])


# ---------------------------------------------------------------- building the room

func _mat(color: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	m.disable_fog = true
	return m


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(color, 0.5)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi


## A box from two corners.
func _span(a: Vector3, b: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	return _box((b - a).abs(), (a + b) / 2.0, mat, parent)


func _cyl(top: float, bottom: float, height: float, pos: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 24
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_room() -> void:
	var wall := _mat(Color(0.34, 0.33, 0.32))
	var panel := _mat(Color(0.2, 0.21, 0.22), 0.7)
	var t := 0.1
	_span(Vector3(X0 - t, -0.1, Z0 - t), Vector3(X1 + t, 0.0, Z1 + t), _mat(Color(0.15, 0.14, 0.14), 0.55))   # floor
	_span(Vector3(X0 - t, H, Z0 - t), Vector3(X1 + t, H + 0.1, Z1 + t), _mat(Color(0.28, 0.28, 0.29)))         # ceiling
	_span(Vector3(X0, 0, Z0 - t), Vector3(X1, H, Z0), wall)                    # north wall
	_span(Vector3(X0 - t, 0, Z0), Vector3(X0, H, Z1), wall)                    # west wall
	# East wall with the door opening.
	_span(Vector3(X1, 0, Z0), Vector3(X1 + t, H, DOOR_Z0), wall)
	_span(Vector3(X1, 0, DOOR_Z1), Vector3(X1 + t, H, Z1), wall)
	_span(Vector3(X1, DOOR_H, DOOR_Z0), Vector3(X1 + t, H, DOOR_Z1), wall)
	# South wall round the window.
	_span(Vector3(X0, 0, Z1), Vector3(X1, WIN_Y0, Z1 + t), panel)
	_span(Vector3(X0, WIN_Y1, Z1), Vector3(X1, H, Z1 + t), wall)
	_span(Vector3(X0, WIN_Y0, Z1), Vector3(WIN_X0, WIN_Y1, Z1 + t), wall)
	_span(Vector3(WIN_X1, WIN_Y0, Z1), Vector3(X1, WIN_Y1, Z1 + t), wall)
	# A darker dado band along the walls and a skirting line.
	_span(Vector3(X0, 0, Z0), Vector3(X1, 0.9, Z0 + 0.02), panel)
	_span(Vector3(X0, 0, Z0), Vector3(X0 + 0.02, 0.9, Z1), panel)
	# Behind the door: a dim stairwell down to the garage, a red exit strip.
	var dark := _mat(Color(0.08, 0.08, 0.09))
	_span(Vector3(X1 + t, 0, DOOR_Z0 - 0.1), Vector3(X1 + 1.6, 0.0 + 0.02, DOOR_Z1 + 0.1), dark)
	_span(Vector3(X1 + 1.5, 0, DOOR_Z0 - 0.1), Vector3(X1 + 1.6, DOOR_H + 0.2, DOOR_Z1 + 0.1), dark)
	_span(Vector3(X1 + t, 0, DOOR_Z0 - 0.15), Vector3(X1 + 1.6, DOOR_H + 0.2, DOOR_Z0 - 0.1), dark)
	_span(Vector3(X1 + t, 0, DOOR_Z1 + 0.1), Vector3(X1 + 1.6, DOOR_H + 0.2, DOOR_Z1 + 0.15), dark)
	_span(Vector3(X1 + t, DOOR_H + 0.15, DOOR_Z0 - 0.1), Vector3(X1 + 1.6, DOOR_H + 0.2, DOOR_Z1 + 0.1), dark)
	_span(Vector3(X1 + 1.45, 0.1, DOOR_Z0), Vector3(X1 + 1.5, 0.14, DOOR_Z1), _glow(Color(1.0, 0.2, 0.15), 3.0))
	# The door: a panel that slides north into the wall, neon round its frame like the garage.
	_door = Node3D.new()
	add_child(_door)
	_span(Vector3(X1 - 0.03, 0, DOOR_Z0), Vector3(X1 + 0.02, DOOR_H, DOOR_Z1), _mat(Color(0.42, 0.4, 0.36), 0.5, 0.4), _door)
	_span(Vector3(X1 - 0.05, 0.95, DOOR_Z1 - 0.12), Vector3(X1 - 0.03, 1.15, DOOR_Z1 - 0.08), _mat(Color(0.7, 0.7, 0.7), 0.3, 1.0), _door)
	var neon := _glow(Color(1.0, 0.55, 0.15), 3.0)
	_span(Vector3(X1 - 0.03, DOOR_H, DOOR_Z0 - 0.05), Vector3(X1, DOOR_H + 0.04, DOOR_Z1 + 0.05), neon)
	_span(Vector3(X1 - 0.03, 0, DOOR_Z0 - 0.05), Vector3(X1, DOOR_H, DOOR_Z0 - 0.01), neon)
	_span(Vector3(X1 - 0.03, 0, DOOR_Z1 + 0.01), Vector3(X1, DOOR_H, DOOR_Z1 + 0.05), neon)
	var sign_label := Label3D.new()
	sign_label.text = "HOME_DOOR_SIGN"
	sign_label.font_size = 64
	sign_label.pixel_size = 0.003
	sign_label.modulate = Color(1.0, 0.6, 0.25)
	sign_label.outline_size = 0
	sign_label.position = Vector3(X1 - 0.02, DOOR_H + 0.2, (DOOR_Z0 + DOOR_Z1) / 2.0)
	sign_label.rotation.y = -PI / 2.0
	sign_label.double_sided = false
	add_child(sign_label)
	# Ceiling vent.
	_span(Vector3(-8.2, H - 0.04, 10.2), Vector3(-7.4, H, 10.8), _mat(Color(0.18, 0.18, 0.19), 0.5, 0.6))

	# Light: the lamp (see the furniture), a cold grey fill from the window.
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.6, 0.62, 0.66)
	fill.light_energy = 0.45
	fill.omni_range = 5.5
	fill.position = Vector3(-7.7, 1.5, 12.4)
	add_child(fill)


## The panoramic window: a frame, mullions, faint glass, and the flowing smog behind it.
func _build_window() -> void:
	var smog := ShaderMaterial.new()
	smog.shader = SmogShader
	var quad := QuadMesh.new()
	quad.size = Vector2(WIN_X1 - WIN_X0 + 0.4, WIN_Y1 - WIN_Y0 + 0.4)
	quad.material = smog
	var view := MeshInstance3D.new()
	view.mesh = quad
	view.position = Vector3((WIN_X0 + WIN_X1) / 2.0, (WIN_Y0 + WIN_Y1) / 2.0, Z1 + 0.14)
	view.rotation.y = PI   # facing into the room
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.6, 0.65, 0.7, 0.07)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.04
	glass.metallic_specular = 1.0
	glass.disable_fog = true
	var pane := QuadMesh.new()
	pane.size = Vector2(WIN_X1 - WIN_X0, WIN_Y1 - WIN_Y0)
	pane.material = glass
	var glass_mi := MeshInstance3D.new()
	glass_mi.mesh = pane
	glass_mi.position = Vector3((WIN_X0 + WIN_X1) / 2.0, (WIN_Y0 + WIN_Y1) / 2.0, Z1 + 0.04)
	glass_mi.rotation.y = PI
	glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass_mi)

	var frame := _mat(Color(0.12, 0.12, 0.13), 0.4, 0.7)
	var f := 0.05
	_span(Vector3(WIN_X0, WIN_Y0 - f, Z1 - 0.02), Vector3(WIN_X1, WIN_Y0, Z1 + 0.06), frame)
	_span(Vector3(WIN_X0, WIN_Y1, Z1 - 0.02), Vector3(WIN_X1, WIN_Y1 + f, Z1 + 0.06), frame)
	_span(Vector3(WIN_X0 - f, WIN_Y0 - f, Z1 - 0.02), Vector3(WIN_X0, WIN_Y1 + f, Z1 + 0.06), frame)
	_span(Vector3(WIN_X1, WIN_Y0 - f, Z1 - 0.02), Vector3(WIN_X1 + f, WIN_Y1 + f, Z1 + 0.06), frame)
	for i in [1, 2]:
		var x := lerpf(WIN_X0, WIN_X1, i / 3.0)
		_span(Vector3(x - 0.02, WIN_Y0, Z1 - 0.01), Vector3(x + 0.02, WIN_Y1, Z1 + 0.05), frame)
	_span(Vector3(WIN_X0 - 0.1, WIN_Y0 - 0.05, Z1 - 0.2), Vector3(WIN_X1 + 0.1, WIN_Y0, Z1), _mat(Color(0.3, 0.3, 0.31), 0.5))   # sill


func _build_furniture() -> void:
	# Bench bed along the west wall: a metal bench with a thin mattress, cyan glow underneath.
	var metal := _mat(Color(0.2, 0.21, 0.23), 0.4, 0.6)
	_span(Vector3(-10.5, 0.05, 9.6), Vector3(-9.7, 0.38, 11.75), metal)
	_span(Vector3(-10.48, 0.02, 9.62), Vector3(-9.72, 0.05, 11.73), _glow(Color(0.2, 0.85, 1.0), 1.5))
	_span(Vector3(-10.49, 0.38, 9.61), Vector3(-9.71, MATTRESS_TOP, 11.74), _mat(Color(0.22, 0.26, 0.31), 0.95))
	_span(Vector3(-10.4, MATTRESS_TOP, 9.66), Vector3(-9.8, MATTRESS_TOP + 0.1, 10.0), _mat(Color(0.62, 0.62, 0.6), 0.95))   # pillow
	_span(Vector3(-10.47, MATTRESS_TOP, 11.15), Vector3(-9.73, MATTRESS_TOP + 0.07, 11.7), _mat(Color(0.45, 0.17, 0.14), 0.95))   # blanket
	# A shelf above it with a few things.
	_span(Vector3(-10.6, 1.5, 10.1), Vector3(-10.38, 1.53, 11.1), metal)
	_span(Vector3(-10.55, 1.53, 10.2), Vector3(-10.42, 1.75, 10.35), _mat(Color(0.5, 0.2, 0.25)))
	_span(Vector3(-10.55, 1.53, 10.38), Vector3(-10.42, 1.7, 10.5), _mat(Color(0.25, 0.35, 0.5)))
	_cyl(0.05, 0.05, 0.12, Vector3(-10.48, 1.59, 10.85), _mat(Color(0.7, 0.68, 0.6), 0.4))

	# The lamp that never goes off, at the head of the bed.
	var lamp_metal := _mat(Color(0.15, 0.15, 0.16), 0.35, 0.8)
	_cyl(0.16, 0.17, 0.03, Vector3(-10.3, 0.015, 9.3), lamp_metal)
	_cyl(0.015, 0.015, 1.5, Vector3(-10.3, 0.78, 9.3), lamp_metal)
	var shade := _cyl(0.12, 0.2, 0.26, Vector3(-10.3, 1.6, 9.3), _glow(Color(1.0, 0.72, 0.42), 2.2))
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.74, 0.46)
	_lamp.light_energy = 1.9
	_lamp.omni_range = 7.5
	_lamp.shadow_enabled = true
	_lamp.position = Vector3(-10.3, 1.45, 9.3)
	add_child(_lamp)

	# Kitchen counter on the north wall with the teapot, a cup, noodle cups.
	_span(Vector3(-9.3, 0, 9.0), Vector3(-8.1, 0.9, 9.5), _mat(Color(0.24, 0.24, 0.26), 0.6))
	_span(Vector3(-9.32, 0.9, 9.0), Vector3(-8.08, 0.94, 9.54), _mat(Color(0.55, 0.55, 0.57), 0.25))
	_build_teapot(Vector3(-8.85, 0.94, 9.25))
	var cup := _mat(Color(0.9, 0.9, 0.88), 0.2)
	_cyl(0.035, 0.03, 0.08, Vector3(-8.55, 0.98, 9.32), cup)
	_cup_tea = Node3D.new()
	_cup_tea.position = Vector3(-8.55, 0.945, 9.32)
	add_child(_cup_tea)
	_cyl(0.029, 0.027, 0.07, Vector3(0, 0.035, 0), _mat(Color(0.45, 0.22, 0.08), 0.1), _cup_tea)
	for i in 3:
		_cyl(0.05, 0.04, 0.1, Vector3(-9.15, 0.99 + i * 0.1, 9.2), _mat(Color(0.85, 0.3 + i * 0.15, 0.2), 0.6))

	_build_fridge()

	# TV on the east wall, on a low console.
	_span(Vector3(-5.05, 0, 10.7), Vector3(-4.7, 0.35, 11.7), _mat(Color(0.18, 0.17, 0.17), 0.6))
	_span(Vector3(-4.76, 1.0, 10.6), Vector3(-4.7, 1.7, 11.8), _mat(Color(0.03, 0.03, 0.035), 0.2, 0.5))
	_tv_mat = ShaderMaterial.new()
	_tv_mat.shader = TvShader
	var screen := QuadMesh.new()
	screen.size = Vector2(1.12, 0.62)
	screen.material = _tv_mat
	var screen_mi := MeshInstance3D.new()
	screen_mi.mesh = screen
	screen_mi.position = Vector3(-4.765, 1.35, 11.2)
	screen_mi.rotation.y = -PI / 2.0   # facing west, into the room
	add_child(screen_mi)
	_tv_light = OmniLight3D.new()
	_tv_light.omni_range = 5.5
	_tv_light.light_energy = 0.0
	_tv_light.position = Vector3(-5.2, 1.35, 11.2)
	add_child(_tv_light)

	# A rug, a stool by the window, a dead plant.
	_span(Vector3(-8.5, 0, 10.6), Vector3(-6.7, 0.01, 11.9), _mat(Color(0.17, 0.27, 0.29), 1.0))
	_cyl(0.18, 0.16, 0.45, Vector3(-5.95, 0.225, 12.35), _mat(Color(0.5, 0.18, 0.12), 0.5))
	_cyl(0.13, 0.1, 0.28, Vector3(-5.35, 0.14, 12.55), _mat(Color(0.3, 0.22, 0.18), 0.8))
	var stick := _mat(Color(0.28, 0.24, 0.16), 0.9)
	for i in 3:
		var s := _cyl(0.008, 0.01, 0.6, Vector3(-5.35 + (i - 1) * 0.04, 0.55, 12.55), stick)
		s.rotation.z = (i - 1) * 0.25

	# Welding light for the repair scene (in the garage below).
	_weld = OmniLight3D.new()
	_weld.light_color = Color(0.6, 0.8, 1.0)
	_weld.omni_range = 6.0
	_weld.light_energy = 0.0
	add_child(_weld)


## A squat white egg on a dark base with a glowing ring round its waist (blue idle, orange boiling).
func _build_teapot(at: Vector3) -> void:
	var base := _mat(Color(0.08, 0.08, 0.09), 0.3, 0.6)
	_cyl(0.1, 0.11, 0.03, at + Vector3(0, 0.015, 0), base)
	var white := _mat(Color(0.92, 0.92, 0.9), 0.15)
	var body_mesh := SphereMesh.new()
	body_mesh.radius = 0.1
	body_mesh.height = 0.17
	body_mesh.material = white
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.position = at + Vector3(0, 0.115, 0)
	add_child(body)
	_tea_glow = _glow(Color(0.2, 0.8, 1.0), 2.0)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.097
	ring.outer_radius = 0.106
	ring.material = _tea_glow
	var ring_mi := MeshInstance3D.new()
	ring_mi.mesh = ring
	ring_mi.position = at + Vector3(0, 0.1, 0)
	add_child(ring_mi)
	_cyl(0.015, 0.02, 0.03, at + Vector3(0, 0.205, 0), base)   # lid knob
	var spout := _cyl(0.01, 0.016, 0.12, at + Vector3(0.11, 0.13, 0), white)
	spout.rotation.z = -0.9
	var handle := TorusMesh.new()
	handle.inner_radius = 0.035
	handle.outer_radius = 0.05
	handle.material = base
	var handle_mi := MeshInstance3D.new()
	handle_mi.mesh = handle
	handle_mi.position = at + Vector3(-0.11, 0.12, 0)
	handle_mi.rotation.x = PI / 2.0
	add_child(handle_mi)
	# Steam from the spout.
	_tea_steam = CPUParticles3D.new()
	_tea_steam.amount = 24
	_tea_steam.lifetime = 1.6
	_tea_steam.direction = Vector3(0.4, 1, 0)
	_tea_steam.spread = 12.0
	_tea_steam.initial_velocity_min = 0.12
	_tea_steam.initial_velocity_max = 0.22
	_tea_steam.gravity = Vector3(0, 0.08, 0)
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(1, 1.0))
	_tea_steam.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.35))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	_tea_steam.color_ramp = ramp
	var puff := StandardMaterial3D.new()
	puff.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.vertex_color_use_as_albedo = true
	puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff.albedo_texture = _soft_dot()
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	q.material = puff
	_tea_steam.mesh = q
	_tea_steam.position = at + Vector3(0.165, 0.175, 0)
	_tea_steam.emitting = false
	add_child(_tea_steam)


## Fridge on the north wall: hollow, so the open door shows lit shelves with snacks.
func _build_fridge() -> void:
	var xa := -7.55
	var xb := -6.8
	var zb := 9.0
	var zf := 9.62
	var fh := 1.75
	var shell := _mat(Color(0.78, 0.78, 0.74), 0.35)
	_fridge_inner = _glow(Color(0.85, 0.92, 1.0), 0.0)
	_span(Vector3(xa, 0, zb), Vector3(xb, fh, zb + 0.04), _fridge_inner)          # back
	_span(Vector3(xa, 0, zb), Vector3(xa + 0.04, fh, zf), shell)                 # sides
	_span(Vector3(xb - 0.04, 0, zb), Vector3(xb, fh, zf), shell)
	_span(Vector3(xa, fh - 0.04, zb), Vector3(xb, fh, zf), shell)                # top
	_span(Vector3(xa, 0, zb), Vector3(xb, 0.08, zf), shell)                      # bottom
	var shelf := _mat(Color(0.8, 0.9, 0.95, 0.5), 0.1)
	shelf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for y: float in [0.5, 0.95, 1.35]:
		_span(Vector3(xa + 0.04, y, zb + 0.04), Vector3(xb - 0.04, y + 0.015, zf - 0.03), shelf)
	# Snacks and bottles.
	var colors := [Color(0.9, 0.3, 0.2), Color(0.2, 0.6, 0.9), Color(0.95, 0.8, 0.2), Color(0.4, 0.8, 0.3)]
	for i in 4:
		_span(Vector3(xa + 0.08 + i * 0.15, 0.515, 9.15), Vector3(xa + 0.2 + i * 0.15, 0.6, 9.4), _mat(colors[i], 0.6))
	for i in 3:
		_cyl(0.035, 0.035, 0.28, Vector3(xa + 0.15 + i * 0.12, 1.505, 9.25), _mat(Color(0.3, 0.7, 0.5, 1.0), 0.15))
	_snack = _box(Vector3(0.13, 0.05, 0.08), Vector3.ZERO, _mat(Color(1.0, 0.55, 0.1), 0.5))
	_snack_home = Vector3(-7.0, 0.99, 9.4)
	_snack.position = _snack_home
	_fridge_light = OmniLight3D.new()
	_fridge_light.light_color = Color(0.85, 0.95, 1.0)
	_fridge_light.omni_range = 2.6
	_fridge_light.light_energy = 0.0
	_fridge_light.position = Vector3(-7.175, 1.2, 9.5)
	add_child(_fridge_light)
	# The door, hinged on the west edge: swings out towards the west.
	_fridge_door = Node3D.new()
	_fridge_door.position = Vector3(xa, 0, zf)
	add_child(_fridge_door)
	_span(Vector3(0, 0.0, 0.0), Vector3(xb - xa, fh, 0.05), shell, _fridge_door)
	_span(Vector3(xb - xa - 0.08, 0.8, 0.05), Vector3(xb - xa - 0.05, 1.4, 0.08), _mat(Color(0.6, 0.6, 0.62), 0.25, 1.0), _fridge_door)
	_span(Vector3(0.12, 1.42, 0.05), Vector3(0.3, 1.5, 0.055), _glow(Color(0.3, 1.0, 0.5), 2.0), _fridge_door)


func _build_driver() -> void:
	if not Models.ENABLED:
		return
	_me_root = Node3D.new()
	_me_root.visible = false
	add_child(_me_root)
	_me = Models.person(state.look if state else Career.look, "Idle")
	_me_root.add_child(_me)
	_ik_target = Node3D.new()
	add_child(_ik_target)
	_ik_pole = Node3D.new()
	add_child(_ik_pole)
	_ik = Models.arm_ik(_me, "R", _ik_target, _ik_pole)


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 2
	_ui.visible = false
	add_child(_ui)
	_title = _label(30)
	_text = _label(18)
	_caption_layer = CanvasLayer.new()
	_caption_layer.layer = 7   # over the cut-in fade
	_caption_layer.visible = false
	add_child(_caption_layer)
	_caption = Label.new()
	_caption.add_theme_font_size_override("font_size", 34)
	_caption.add_theme_color_override("font_color", Color(1.0, 0.85, 0.6))
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caption_layer.add_child(_caption)
	# Subtitles: low on the screen, above the room's own pick/controls text.
	_sub_layer = CanvasLayer.new()
	_sub_layer.layer = 8
	_sub_layer.visible = false
	add_child(_sub_layer)
	_sub = Label.new()
	_sub.add_theme_font_size_override("font_size", 26)
	_sub.add_theme_constant_override("outline_size", 8)
	_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_sub.offset_left = 220.0
	_sub.offset_right = -220.0
	_sub.offset_top = -230.0
	_sub.offset_bottom = -150.0
	_sub.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_sub_layer.add_child(_sub)


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui.add_child(l)
	return l


static func _soft_dot() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex
