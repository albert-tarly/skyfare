extends Node3D
## The driver's room, inside the home tower right behind the garage (floor 203): a tiny room with a
## bench bed, a futuristic teapot, a fridge with snacks, a TV, a lamp that never goes off and a
## panoramic window full of flowing smog (shaders/home_smog.gdshader).
##
## The game starts here, and flying up to the home garage (no passenger) plays a cut-in of the
## car backing in, then fades into the room. In the room the clock runs (hunger and fatigue at half
## speed, no offers, no police); the cut-in scenes add their own time instead. A/D picks a thing
## (the camera turns to it), G (or Enter) uses it, each with a short cut-in scene:
## window = breathe (V too), bed = sleep 8 h, teapot = tea, fridge = a snack, TV = calms the rage, door = back to the car
## (the leave-the-garage scene). At the door with a damaged car, W/S picks between repairing it first (the car
## fixed in the garage below), fixing only the critical damage, and going down as it is.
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
const BED_TOP := Rect2(-10.49, 9.62, 0.78, 2.12)   # the mattress from above (x, z)
const POT := Vector3(-8.7, 0.94, 9.26)  # the teapot's base on the counter, and the cup it fills
const CUP := Vector3(-8.96, 0.94, 9.22)
const POT_YAW := -0.5                   # the handle turned towards the driver
const POT_TIP := Vector3(-0.165, 0.175, 0.0)   # the spout's mouth and the handle's grip, from the pot's base
const FRIDGE_HANDLE := Vector3(0.68, 1.1, 0.1)   # the bar, from the door's hinge
const FRIDGE_OPEN := 1.06
const FRIDGE_RIGHT := -6.84            # its inner right wall
const SNACK_YAW := 0.3                  # as the hand comes to them: a flat side to the palm
const POT_GRIP := Vector3(0.165, 0.12, 0.0)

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
var _scene_over := 0.0            # s since the last scene here ended
var _door_pick := 0                     # at the door with a damaged car: which of _door_options()
const NeedsScript := preload("res://scripts/needs.gd")
const DriverBreath := preload("res://scripts/driver_breath.gd")
var _cam: Camera3D
var _cam_look := Vector3.ZERO
var _ui: CanvasLayer
var _title: Label
var _text: RichTextLabel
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
var _enter_due := -1                    # the coming-home line (0 = any) waiting for the one begun in the car to end, -1 = none
var _silence := 10.0                    # s since anybody last spoke, but for the lines said up here
const ENTER_AFTER := 2.0                # s of silence between the two (owner 2026-12-25)
var _dawn := false                      # 06:00 struck upstairs: the lease line at the next quiet moment
var _dawn_last := 0
var left_quietly := false               # nothing was said at the door: the garage line may play (self_talk.gd)
const QUIET_LEAVE := 0.34               # how often that is

var _me: Node3D                         # the driver in the scenes (a Models.person)
var _me_root: Node3D
var _duvet: MeshInstance3D          # over the sleeper; else it lies in a heap at the foot:
var _duvet_heap: Array[Node3D] = []
var _duvet_mat: StandardMaterial3D
var _body: HomeBody                      # ... on their feet: stand, step, bend, hold things
var _lamp: OmniLight3D
var _tea_glow: StandardMaterial3D
var _tea_steam: CPUParticles3D
var _pot: Node3D                        # the teapot without its base
var _tea_stream: Node3D
var _cup_tea: Node3D
var _fridge_door: Node3D
var _fridge_inner: StandardMaterial3D
var _fridge_light: OmniLight3D
var _snacks: Array = []                 # per fridge line: [thing, its place, its radius (0 = taken from above), grip height]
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
	state.morning.connect(func() -> void: _dawn = inside)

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
		1.0, func() -> void: _enter_due = _first_enter_line())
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
	# One line on the way to work: here at the door, or (said nothing here) out of the garage.
	left_quietly = _sub_layer.visible or _silence <= 0.0 or randf() < QUIET_LEAVE
	if not left_quietly:
		_say("door")
	var from := Vector3(-6.7, 0.0, 10.9)
	var to := Vector3(-4.95, 0.0, 9.75)
	_show_me(from, _yaw_towards(to - from))
	_play_anim("Walk")
	Sfx.play("el/home_steps", -4.0)
	get_tree().create_timer(0.25, false).timeout.connect(func() -> void: Sfx.play("el/home_door_open", -3.0))
	cutscenes.call("play_custom", 2.2, _cam, func(t: float) -> void:
		_cam_at(Vector3(-7.6, 1.6, 11.7), Vector3(-4.8, 1.05, 9.9))
		_me_root.position = from.lerp(to, clampf(t / 1.6, 0.0, 1.0))
		_door.position.z = -(DOOR_Z1 - DOOR_Z0) * _ease(clampf((t - 0.3) / 0.6, 0.0, 1.0))
		cutscenes.call("set_fade", clampf((t - 1.4) / 0.7, 0.0, 1.0)),
		_out_of_room, "home")
	# Straight on (from the black): the car leaves the garage. Back in control after that.
	cutscenes.call("play_leave_garage", World.garage_xf(World.HOME_PAD_Y, 1.0, false),
		World.garage_xf(World.HOME_PAD_Y, 1.0, true), true, _restore_overlays)


func _out_of_room() -> void:
	inside = false
	_enter_due = -1
	visible = false
	_dawn = false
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
	_silence = 0.0 if _car_line() else _silence + delta
	if _test:
		_run_test(delta)
	if not inside:
		_watch_arrival()
		_ui.visible = false
		return
	var busy: bool = cutscenes.get("busy")
	_ui.visible = not busy and not get_tree().paused
	if busy:
		_scene_over = 0.0
		return
	_scene_over += delta
	# Upstairs: the city waits (no offers, no police), the car sits in the garage, but time goes by.
	state.paused = true
	state.advance_minutes(delta * state.time_scale * Economy.GAME_MINUTES_PER_SECOND)
	if state.over:
		return
	needs.call("home_tick", delta)
	if _enter_due >= 0 and _silence >= ENTER_AFTER:
		_say("enter", _enter_due)
	if _dawn and _enter_due < 0 and _silence >= ENTER_AFTER and not _sub_layer.visible:
		_dawn = false
		_say_dawn()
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
		_door_pick = _door_default()
	if Input.is_action_just_pressed("yaw_right"):
		_sel = posmod(_sel + 1, count)
		_door_pick = _door_default()
	var doors := _door_options() if str((ITEMS[_sel] as Array)[0]) == "door" else []
	if not doors.is_empty():
		_door_pick = posmod(_door_pick + int(Input.is_action_just_pressed("brake")) - int(Input.is_action_just_pressed("throttle")), doors.size())
	var quick := {"pick_1": "bed", "pick_2": "tea", "pick_3": "fridge", "pick_4": "tv", "sleep": "bed", "breathe": "window"}
	for action: String in quick:
		if Input.is_action_just_pressed(action):
			_sel = _index_of(quick[action])
			_use(quick[action])
			return
	var go := Input.is_action_just_pressed("use") or (Input.is_action_just_pressed("confirm")
		and not Input.is_action_just_pressed("pause") and _scene_over > 0.15)   # (the Enter that skipped a scene isn't a choice)
	if go:
		_use(str((ITEMS[_sel] as Array)[0]) if doors.is_empty() else str(doors[_door_pick][0]))


func _index_of(id: String) -> int:
	for i in ITEMS.size():
		if (ITEMS[i] as Array)[0] == id:
			return i
	return 0


func _use(id: String) -> void:
	match id:
		"window":
			_play_breathe()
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
		"repair", "repair_go", "patch_go":   # ..._go: from the door, and then straight down to the car
			var critical := id == "patch_go"
			var cost := _repair_cost(critical)
			if state.money < cost:
				state.say(tr("HOME_REPAIR_NO_MONEY") % Economy.money(cost))
			else:
				_play_repair(cost, _leave if id != "repair" else Callable(), critical)


## Body and sonar repair at the garage below (same prices as before), 0 when nothing to fix.
func _repair_cost(critical := false) -> float:
	return Economy.repair_cost(car.get("damage"), car.get("sonar_health"), critical)


## The ways out with a damaged car: [what _use() does, text, enough money]. [] = nothing to repair.
func _door_options() -> Array:
	var out := []
	for critical: bool in [false, true]:
		var cost := _repair_cost(critical)
		if cost > 0.0:
			var can := state.money >= cost
			var price := Economy.money(cost)
			var text := tr("HOME_DOOR_CRITICAL") % [int(Economy.CRITICAL_LEFT), price] if critical else tr("HOME_DOOR_REPAIR") % price
			out.append(["patch_go" if critical else "repair_go", text + ("" if can else " · " + tr("MSG_NO_MONEY")), can])
	if not out.is_empty():
		out.append(["door", tr("HOME_DOOR_GO"), true])
	return out


## The first one there is money for (the full repair if they can).
func _door_default() -> int:
	var list := _door_options()
	for i in list.size():
		if list[i][2]:
			return i
	return 0


func _update_ui() -> void:
	var item: Array = ITEMS[_sel]
	var line := ""
	match str(item[0]):
		"window":
			line = tr("HOME_WINDOW_TEXT") + "\n" + tr("HOME_BREATHE_TEXT") % [int(NeedsScript.home_breathe_rage()), Economy.HOME_BREATHE_MINUTES]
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
	var opts := _door_options() if str(item[0]) == "door" else []
	if not opts.is_empty():
		var rows: Array[String] = []
		for i in opts.size():
			rows.append("[color=#%s]▶ %s[/color]" % [HudKit.JOB.to_html(false), opts[i][1]] if i == _door_pick else "    " + str(opts[i][1]))
		line = "\n".join(rows)
		controls = tr("HOME_CONTROLS_DOOR")
	_title.text = "◀  " + tr(str(item[1])) + "  ▶"
	_text.text = "[center]" + line + "\n" + controls + "[/center]"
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
	cutscenes.call("play_custom", length, _cam, run, done, "home")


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
	if group != "tv_news":
		_enter_due = -1   # (they are on to something else already)
		if _silence <= 0.0:   # (still finishing the line from the car: not over it)
			return
	if n == 0:
		n = _pick(group)
	if group == "tv_news":
		var key := "HOME_TV_NEWS_%d" % n
		_tv_voice = Sfx.voice("home_tv_news_%d" % n, 0.0, "Tv")
		_subtitle(tr(key), Color(0.7, 0.88, 1.0), _take_length("home_tv_news_%d" % n, tr(key)))
		return
	var line := "home_%s_%d_%s" % [group, n, needs.call("voice_tag")]
	var text := tr("HOME_SAY_%s_%d" % [group.to_upper(), n])
	Sfx.hush_voices()   # (a new line cuts their last one short, never talks over it; the TV goes on)
	print("[home] says ", line)
	Sfx.voice(line, -2.0)
	_subtitle(text, Color(1.0, 0.9, 0.72), _take_length(line, text))


## Whether a line begun in the car is still being said.
func _car_line() -> bool:
	if not RideTalk.now.is_empty() and Sfx.voice_stream(str(RideTalk.now.get("voice", ""))) == null:   # (a caption alone)
		return true
	for p: AudioStreamPlayer in Sfx._voice_pool:
		if p.playing and not str(p.get_meta("take", "")).get_slice("/", 1).begins_with("home_") and not str(p.get_meta("take", "")).contains("/self_dawn"):
			return true
	return false


## The morning line, when 06:00 finds the driver at home (the same takes as out in the car).
func _say_dawn() -> void:
	_dawn_last = SelfTalk.dawn_line(state, _dawn_last)
	var f := Models.is_female(Career.look)
	var l := Passengers.line("SELF_DAWN_%d" % _dawn_last, f, f)
	print("[home] says ", l.voice)
	Sfx.voice(str(l.voice), -2.0)
	_subtitle(str(l.text), Color(1.0, 0.9, 0.72), _take_length(str(l.voice), str(l.text)))


## A line `delay` seconds into the scene about to start (call it right before _scene); dropped if
## the scene was skipped by then.
func _say_later(delay: float, group: String, n := 0) -> void:
	var id := _scene_id + 1
	get_tree().create_timer(delay, false).timeout.connect(func() -> void:
		if _in_scene and _scene_id == id:
			_say(group, n))


func _subtitle(text: String, color: Color, length: float) -> void:
	_sub_token += 1
	var token := _sub_token
	_sub.text = text
	_sub.add_theme_color_override("font_color", color)
	_sub_layer.visible = true
	get_tree().create_timer(length + 0.5, false).timeout.connect(func() -> void:
		if _sub_token == token:
			_sub_layer.visible = false)


## Sleep: lying on the bench bed under the lamp (it stays on), black, "8 hours later", sitting up.
func _play_sleep() -> void:
	_say("bed")
	_show_me(Vector3(-10.1, MATTRESS_TOP + 0.05, 11.62), PI)
	_scene(5.4, func(t: float) -> void:
		if t < 3.9:
			_lie_me(t)
			var k := _ease(clampf(t / 3.0, 0.0, 1.0))
			_cam_at(Vector3(-8.3, 1.5, 11.9).lerp(Vector3(-8.95, 1.15, 11.35), k), Vector3(-10.1, 0.6, 10.5))
			cutscenes.call("set_fade", clampf((t - 2.3) / 0.7, 0.0, 1.0))
		else:
			_wake_me()
			_sit_me(Vector3(-9.95, 0.0, 10.9), -PI / 2.0)
			_cam_at(Vector3(-7.2, 1.35, 12.1), Vector3(-9.8, 0.85, 10.9))
			cutscenes.call("set_fade", 1.0 - clampf((t - 3.9) / 0.7, 0.0, 1.0))
		_caption_layer.visible = t > 2.9 and t < 4.2
		_caption.text = tr("HOME_SLEEP_CAPTION") % Plural.n(Economy.SLEEP_HOURS, "WORD_HOURS"),
		3.0, func() -> void: needs.call("sleep_full"))


## Breathing it off at the window (owner, 2026-12-26): the same breaths as in the car, the smog going by.
func _play_breathe() -> void:
	Sfx.hush_voices()   # (a breath cuts whatever is being said)
	_sub_layer.visible = false
	var spot := Vector3(-7.7, 0.0, 12.35)
	_show_me(spot, PI)
	var half := NeedsScript.BREATH_HALF
	var from := 0.7
	var suffix := "_f" if Models.is_female(Career.look) else ""
	var blown := [0]   # half breaths heard so far
	_scene(from + 2.0 * half * Economy.HOME_BREATHS + 0.7, func(t: float) -> void:
		var x := (t - from) / half
		var i := int(floorf(x))
		var on := x >= 0.0 and i < 2 * Economy.HOME_BREATHS
		if on and blown[0] <= i:
			blown[0] = i + 1
			Sfx.play("el/breath_in" + suffix if i % 2 == 0 else "el/breath_out" + suffix, NeedsScript.BREATH_DB)
		var u := smoothstep(0.0, 1.0, x - i)
		var air := 0.0 if not on else (u if i % 2 == 0 else 1.0 - u)
		if _body:
			var settled := smoothstep(0.0, from, t) * (1.0 - smoothstep(0.0, 0.7, t - from - 2.0 * half * Economy.HOME_BREATHS))
			_body.stand(spot, PI, [spot, PI], [spot, PI], 0.0, air, Vector2(0.0, lerpf(0.14, -0.16, air) * settled))
			_me.set_meta("breath", DriverBreath.mouth((x - (i - i % 2)) * half, half) if on else {})
		var k := _ease(clampf(t / 6.0, 0.0, 1.0))
		_cam_at(Vector3(-5.55, 1.5, 11.75).lerp(Vector3(-5.95, 1.48, 11.85), k), Vector3(-7.75, 1.28, 12.45)),
		from + 2.0 * half * Economy.HOME_BREATHS, func() -> void: needs.call("home_breathe"))


## Tea: the pot's ring warms from blue to orange, it steams; then the driver takes it by the handle, lifts it
## off its base, pours the cup full and puts it back.
func _play_tea() -> void:
	var n := _pick("tea")
	_say_later(2.0, "tea", n)
	var near := (1.0 - Models.size_of(_me)) if _me else 0.0   # (shorter arms: closer)
	var spot := Vector3(-8.84, 0.0, 9.88 - near)
	_show_me(spot, 0.0)
	# The fist round the handle, in the pot's own space: fingers through it, the palm towards the pot.
	var fist := _body.grip("R", HomeBody.FIST, true) if _body else Vector2.ZERO
	var wrist := _body.wrist_for(POT_GRIP, Vector3.FORWARD, Vector3.LEFT, fist) if _body else Vector3.ZERO
	var bend := 0.0
	if _body:
		for tip_at: Vector3 in [POT + Basis(Vector3.UP, POT_YAW) * POT_TIP, CUP + Vector3(0.008, 0.2, 0.0)]:
			bend = maxf(bend, _body.bend_for(spot, 0.0, tip_at + Basis(Vector3.UP, POT_YAW) * (wrist - POT_TIP), 0.08))
	_scene(maxf(7.4, 2.0 + _line_length("tea", n) + 0.5), func(t: float) -> void:
		var k := _ease(clampf((t - 4.9) / 1.7, 0.0, 1.0))   # past the arm while it pours, then round to the full cup
		_cam_at(Vector3(-7.5, 1.5, 10.2).lerp(Vector3(-8.0, 1.62, 10.15), k), Vector3(-8.8, 1.04, 9.3))
		var heat := clampf((t - 0.3) / 1.9, 0.0, 1.0)
		_tea_glow.emission = Color(0.2, 0.8, 1.0).lerp(Color(1.0, 0.45, 0.1), heat)
		_tea_glow.emission_energy_multiplier = 2.0 + 2.0 * heat
		_tea_steam.emitting = t > 1.4 and t < 3.2
		# Hand to the handle 2.2-2.9, over to the cup 3.0-3.7, tilt 3.6-4.1, pour 4.0-5.2, back 5.5-6.2, let go 6.2-6.8.
		var over := _ease(clampf((t - 3.0) / 0.7, 0.0, 1.0)) * (1.0 - _ease(clampf((t - 5.5) / 0.7, 0.0, 1.0)))
		var tilt := 0.8 * _ease(clampf((t - 3.6) / 0.5, 0.0, 1.0)) * (1.0 - _ease(clampf((t - 5.15) / 0.4, 0.0, 1.0)))
		var turn := Basis(Vector3.UP, POT_YAW) * Basis(Vector3.BACK, tilt)
		var tip := (POT + Basis(Vector3.UP, POT_YAW) * POT_TIP).lerp(CUP + Vector3(0.008, 0.2, 0.0), over) + Vector3(0, 0.05 * sin(over * PI), 0)
		_pot.transform = Transform3D(turn, tip - turn * POT_TIP)
		var fill := clampf((t - 4.0) / 1.2, 0.0, 1.0)
		_cup_tea.scale.y = maxf(0.02, fill)
		_tea_stream.visible = t > 3.95 and t < 5.25
		var level := CUP.y + 0.006 + 0.07 * fill
		_tea_stream.position = Vector3(tip.x - 0.004, (tip.y + level) / 2.0, tip.z)
		_tea_stream.scale.y = maxf(tip.y - level, 0.01)
		if not _body:
			return
		var lean := _part(t, 1.8, 2.8) * (1.0 - _part(t, 6.2, 7.1))
		_body.stand(spot, 0.0, [spot, 0.0], [spot, 0.0], bend * lean, 0.5 + 0.5 * sin(t * 1.7), Vector2(0.12 * over, 0.12 + 0.2 * lean))
		var hold := _part(t, 2.1, 2.9) * (1.0 - _part(t, 6.25, 7.0))
		var closed := smoothstep(2.75, 3.0, t) * (1.0 - smoothstep(6.15, 6.35, t))
		var away := Vector3(0.1, 0.0, 0.12) * (1.0 - smoothstep(0.5, 1.0, hold))   # it comes in from the side, not through the pot
		_body.target["R"].position = _pot.transform * wrist + away
		_body.pole["R"].position = Vector3(-8.4, 0.7, 10.3).lerp(Vector3(-8.1, 1.0, 10.2), over)   # the elbow lifts to pour
		_body.ik["R"].influence = hold
		_body.aim("R", turn * Vector3.FORWARD, turn * Vector3.LEFT, hold, HomeBody.FIST, closed),
		5.2, func() -> void: needs.call("home_tea"))


## Fridge (staged by the owner): the driver stands to its right, the left hand pulls the door open and keeps hold
## of the handle; a quarter turn to the left, leaning in, the right hand takes what the line is about (_snacks, by
## the line's number) and holds it up to look at; then out, the left hand shuts the door, and off to the bed with it.
## Three cameras: from the side, from inside the fridge, from the window.
func _play_fridge() -> void:
	var n := _pick("fridge")
	if _test:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--fridge-line="):
				n = int(a.get_slice("=", 1))
	var say_at := 3.9
	_say_later(say_at, "fridge", n)
	var snack: Array = _snacks[n - 1]
	var thing: Node3D = snack[0]
	var home: Vector3 = snack[1]
	var low: bool = snack[2] <= 0.0        # a low thing: taken slantwise from above; else round its side
	var mark := home + Vector3(0, float(snack[3]), 0)   # where the hand takes it
	var near := (1.0 - Models.size_of(_me)) if _me else 0.0   # (shorter arms: closer)
	# Where they stand: by the handle; leaning in; shutting the door. [spot, yaw]
	var by := [Vector3(-6.5, 0.0, 10.2 - 0.5 * near), 0.2]
	var lean_in := [Vector3(-6.9, 0.0, 10.17 - near), 0.44]
	var off := [Vector3(-6.56, 0.0, 10.21 - 0.5 * near), 0.3]
	var leave := say_at + clampf(_line_length("fridge", n) * 0.75, 1.3, 2.8)   # seen enough: out with it
	var walk_at := leave + 2.5
	_show_me(by[0], by[1])
	# The camera in the fridge, where nothing else stands before the face: pickles, milk, bun, noodles, vegetable.
	var inner: Vector3 = [Vector3(-7.3, 1.47, 9.09), Vector3(-7.42, 1.02, 9.09), Vector3(-7.2, 1.03, 9.09),
		Vector3(-7.1, 1.04, 9.09), Vector3(-7.02, 1.46, 9.09)][n - 1]
	var fist := Vector2.ZERO
	var grip := {}                         # the fingers on this very thing (HomeBody.fit)
	var held := Transform3D()              # it in the hand
	var take := Vector3.ZERO               # the right wrist at the thing on its shelf
	var show := Vector3.ZERO               # ... holding it up to look at
	var lean_bar := 0.0
	var lean_take := 0.0
	var ahead := Basis(Vector3.UP, 0.3)    # the right hand goes in a little less turned than the body
	# Which way the palm faces: 0 down, PI / 2 to the left (what stands upright stays upright).
	var roll_take := 0.85 if low else PI / 2.0
	var roll_show := (1.75 if n == 3 else 2.5) if low else PI / 2.0
	var food := FoodShape.new(thing)
	var seen := Vector3.ZERO               # where the thing is looked at
	if _body:
		fist = _body.grip("L", HomeBody.FIST, true)
		var turn := ahead * _palm(roll_take)
		var fitted := _body.fit("R", turn, thing.basis, thing.basis.inverse() * (mark - home), food)
		held = fitted[0]
		grip = fitted[1]
		take = home - turn * held.origin
		lean_bar = _body.bend_for(by[0], by[1], _left_on_bar(0.0, fist), 0.04, "L")
		lean_take = _body.bend_for(lean_in[0], lean_in[1], take, 0.16 if home.y > 1.2 else 0.42)
		seen = _body.spot_of("Head", lean_in[0], lean_in[1], lean_take) + Basis(Vector3.UP, lean_in[1]) * ([Vector3(0.1, -0.2, -0.26), Vector3(0.04, -0.31, -0.3), Vector3(0.02, -0.22, -0.3),
			Vector3(0.02, -0.24, -0.3), Vector3(0.1, -0.2, -0.32)][n - 1] as Vector3)
		if home.y > 1.2:
			seen.y = maxf(seen.y, 1.43)     # over the shelf's edge, where the camera sees it
		seen.x = minf(seen.x, FRIDGE_RIGHT - 0.1)   # clear of the side wall, with the hand round it
		show = seen - Basis(Vector3.UP, 0.75) * _palm(roll_show) * held.origin
		if _test:
			_body.bend_for(lean_in[0], lean_in[1], _left_on_bar(FRIDGE_OPEN, fist), lean_take, "L")   # (prints if the left hand can't hold on)
	var slip := [null]                     # how the thing lay in the hand when taken: eased to `held`, never a jump
	var now := [0.0]
	if _body:
		_body.carry = func() -> void:
			var t: float = now[0]
			if t < 3.3:
				return
			var hand := _body.frame_now("R", self)
			if slip[0] == null:
				slip[0] = hand.affine_inverse() * thing.transform
				if _test:
					print("[home] fridge %d: the hand was %.3f m off the thing" % [n, (slip[0] as Transform3D).origin.distance_to(held.origin)])
			thing.transform = hand * (slip[0] as Transform3D).interpolate_with(held, _part(t, 3.3, 4.0))
	var walking := [false]
	var stood := [0.0]
	_scene(walk_at + 2.2, func(t: float) -> void:
		now[0] = t
		var angle := FRIDGE_OPEN * _part(t, 1.05, 2.4) * (1.0 - _part(t, leave + 0.6, leave + 1.8))
		_fridge_door.rotation.y = -angle
		var within := t >= 2.4 and t < leave + 0.35   # the camera in the fridge: its light would burn everything out
		_fridge_light.light_energy = (0.17 if within else 0.42) * clampf(angle / 0.5, 0.0, 1.0)
		_fridge_inner.emission_energy_multiplier = (0.1 if within else 0.18) * clampf(angle / 0.5, 0.0, 1.0)
		if t < 2.4:
			_cam_at(Vector3(-8.0, 1.45, 11.75).lerp(Vector3(-7.85, 1.42, 11.5), t / 2.4), Vector3(-6.9, 1.08, 9.85))
		elif within:   # from the back of the shelf it is on, up at the face
			_cam_at(inner, Vector3(-6.98, inner.y + (0.24 if home.y < 1.2 else 0.04), 9.75))
		else:
			_cam_at(Vector3(-6.5, 1.5, 12.35), Vector3(-7.0, 1.05, 9.8))
		if not _body:
			return

		# The body: by the handle; over to the shelves as the door comes round (left foot first, 1.5-2.5);
		# back out of the door's way (right foot first); then round to the left and away.
		var go_in := _part(t, 1.5, 2.5)
		var go_out := _part(t, leave + 0.35, leave + 1.5)
		var pos := (by[0] as Vector3).lerp(lean_in[0], go_in).lerp(off[0], go_out)
		var round := _part(t, walk_at - 0.55, walk_at)
		var yaw := lerpf(lerpf(lerpf(by[1], lean_in[1], _part(t, 1.6, 2.6)), off[1], go_out), 1.15, round)
		var left := _foot(_foot(by, lean_in, _part(t, 1.5, 1.95)), off, _part(t, leave + 0.95, leave + 1.45))
		left = _foot(left, [(off[0] as Vector3) + Vector3(-0.05, 0, 0.1), 1.35], _part(t, walk_at - 0.5, walk_at - 0.1))
		var right := _foot(_foot(by, lean_in, _part(t, 2.05, 2.5)), off, _part(t, leave + 0.35, leave + 0.85))
		var bend := lerpf(lean_bar * _part(t, 0.3, 1.0), lean_take, _part(t, 1.9, 3.15))
		bend = lerpf(bend, lean_bar, _part(t, leave, leave + 1.5)) * (1.0 - _part(t, leave + 1.95, leave + 2.5))
		var chest := Vector3(0.15, 1.1, -0.33)   # the thing carried at the waist (body space)
		if t < walk_at:
			var eyes := _body.look_to(mark.lerp(seen, _part(t, 3.3, 4.0)), pos, yaw, bend)
			var look := Vector2(0.1, 0.12).lerp(eyes, _part(t, 1.7, 2.7) * (1.0 - _part(t, leave, leave + 0.6)))
			_body.stand(pos, yaw, right, left, bend, 0.1 + 0.1 * sin(t * 1.7), look + Vector2(0.35 * round, 0))
		else:
			if not walking[0]:
				walking[0] = true
				stood[0] = _me_root.position.y   # (standing, the knees give a little: up from there)
				_body.walk(0.6)
			# Round to the left in a short bow, then straight for the bed.
			var since := t - walk_at
			var go := clampf(since / 0.6, 0.0, 1.0)   # (getting up to speed)
			var gone := (0.6 * (pow(go, 3.0) - pow(go, 4.0) / 2.0) + maxf(since - 0.6, 0.0)) * 1.15
			var way := PackedVector3Array()
			for i in 2:
				way.append(_bow(off[0], clampf((gone + 0.02 * i) / 2.75, 0.0, 1.0)))
			pos = way[0]
			yaw = lerp_angle(1.15, _yaw_towards(way[1] - way[0]), _part(t, walk_at, walk_at + 0.5))
			_body.yaw = yaw
			_me_root.position = pos + Vector3(0, stood[0] * (1.0 - _part(t, walk_at, walk_at + 0.6)), 0)
			_me_root.rotation = Vector3(0, yaw, 0)
		var body := Transform3D(Basis(Vector3.UP, yaw), pos)

		# The left hand: to the handle (0.35-0.95) and on it until the door is shut again.
		var on := _part(t, 0.35, 0.95) * (1.0 - _part(t, leave + 1.75, leave + 2.2))
		var bar := _left_on_bar(angle, fist)
		_body.target["L"].position = bar + Vector3(0.06, -0.08, 0.14) * (1.0 - _part(t, 0.4, 0.95))
		_body.pole["L"].position = body * Vector3(-0.45, 0.75, 0.45)
		_body.ik["L"].influence = on
		var face := _left_turn(angle)
		_body.aim("L", face * Vector3.FORWARD, face * Vector3.RIGHT, on, HomeBody.FIST,
			smoothstep(0.85, 1.05, t) * (1.0 - smoothstep(leave + 1.7, leave + 1.85, t)))

		# The right hand: in (2.3-3.15), the fingers close, up before the eyes (3.35-4.0), out with it at the waist.
		var reach := _part(t, 2.3, 3.15)
		var up := _part(t, 3.35, 4.0)
		var away := _part(t, leave, leave + 0.95)
		var start := body * Vector3(0.24, 0.98, -0.22)
		# Yaw and roll of the hand, one swing each: on the shelf, before the eyes, at the waist.
		var turn := Basis(Vector3.UP, lerpf(lerpf(0.3, 0.75, up), yaw + 0.3, away)) * _palm(lerpf(roll_take, roll_show, up))
		var before := take - turn.y * 0.16 - turn.z * 0.05   # in along the fingers, the palm beside the thing
		var wrist := start.lerp(before, reach).lerp(before.lerp(take, reach), reach)
		var lift := take + Vector3(0, 0.05, 0.08)
		wrist = wrist.lerp(lift, up).lerp(lift.lerp(show, up), up)
		wrist = wrist.lerp(body * chest, away)
		_body.target["R"].position = wrist
		# (the elbow down by the side while in there, clear of the fridge's wall)
		_body.pole["R"].position = body * Vector3(0.45, 0.7, 0.3).lerp(Vector3(0.05, 0.35, 0.25), reach * (1.0 - away))
		var w := _part(t, 1.9, 2.7)
		_body.ik["R"].influence = w
		_body.aim("R", turn.y, turn.z, w, grip, smoothstep(3.0, 3.3, t)),
		leave, func() -> void: needs.call("home_snack"))


## The right hand's frame (HomeBody.frame), fingers ahead, the palm rolled from down (0) to the left (PI / 2).
static func _palm(roll: float) -> Basis:
	return HomeBody.frame(Vector3.FORWARD, Vector3(-sin(roll), -cos(roll), 0.0))


## The left hand on the fridge's handle with the door open by `angle`: the hand keeps its place in the room while
## the bar turns in the fist. Its turn; the wrist.
static func _left_turn(angle: float) -> Basis:
	return Basis(Vector3.UP, lerpf(0.6, 0.3, clampf(angle / FRIDGE_OPEN, 0.0, 1.0)))


func _left_on_bar(angle: float, fist: Vector2) -> Vector3:
	var bar := _fridge_door.position + Basis(Vector3.UP, -angle) * FRIDGE_HANDLE
	var face := _left_turn(angle)
	return _body.wrist_for(bar, face * Vector3.FORWARD, face * Vector3.RIGHT, fist)


## From the fridge to the bed, 0..1.
static func _bow(from: Vector3, u: float) -> Vector3:
	var a := from + Vector3(-0.5, 0, 0.25)
	var to := Vector3(-9.3, 0.0, 10.85)
	return from.lerp(a, u).lerp(a.lerp(to, u), u)


## A foot ([spot, yaw]) on its way from `a` to `b`, lifted.
static func _foot(a: Array, b: Array, u: float) -> Array:
	return [_step(a[0], b[0], u), lerpf(a[1], b[1], u)]


## A foot's way from `a` to `b` at `u` 0..1: lifted on the way.
static func _step(a: Vector3, b: Vector3, u: float) -> Vector3:
	return a.lerp(b, u) + Vector3(0, 0.06 * sin(PI * clampf(u, 0.0, 1.0)), 0)


## 0..1, eased, between two moments.
static func _part(t: float, from: float, to: float) -> float:
	return _ease(clampf((t - from) / (to - from), 0.0, 1.0))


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
		_sit_me(Vector3(-9.95, 0.0, 11.1), -PI / 2.0, true)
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
func _play_repair(cost: float, then := Callable(), critical := false) -> void:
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
				var was: float = car.get("damage")
				car.call("patch_up" if critical else "repair")
				CareerStats.count(state.stats, "repaired", was - float(car.get("damage")))
				state.say(tr("MSG_PATCHED" if critical else "MSG_REPAIRED") % Economy.money(cost)), then)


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


## Asleep in bed, the duvet over the legs (Sleeper). _wake_me() = up again, the duvet kicked down to the foot.
func _lie_me(t: float) -> void:
	if not _me:
		return
	Sleeper.lay(_me, _me_root, MATTRESS_TOP, 0.5 - 0.5 * cos(t * 1.7))
	Sleeper.shut_eyes(_me, true)
	if not _duvet:
		_duvet = Sleeper.duvet(_me, self, BED_TOP, MATTRESS_TOP, Sleeper.waist(_me, self), _duvet_mat)
		add_child(_duvet)
		for n: Node3D in _duvet_heap:
			n.visible = false


func _wake_me() -> void:
	if _duvet:
		_duvet.queue_free()
		_duvet = null
	for n: Node3D in _duvet_heap:
		n.visible = true
	if _me:
		Sleeper.shut_eyes(_me, false)


## On the bed's edge, the hands on the thighs, the head down; `tired` = chin on the hand (TV only, owner).
func _sit_me(pos: Vector3, yaw: float, tired := false) -> void:
	if not _me:
		return
	_me_root.position = pos + Vector3(0, -0.4, 0)   # hips down onto the mattress
	_me_root.rotation = Vector3(0, yaw, 0)
	_me.rotation = Vector3.ZERO
	Models.pose(_me, 1.0, 0.15, 0.3)
	if _body and tired:
		_body.tired(yaw, self, MATTRESS_TOP)
	elif _body:
		_body.hands_on_thighs(yaw, self)


static func _yaw_towards(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)   # people face -Z


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


## Everything back to how the room looks between scenes.
func _reset_props() -> void:
	_wake_me()
	if _me_root:
		_me_root.visible = false
	if _me:
		_me.set_meta("breath", {})
	if _body:
		_body.reset()
	_tea_glow.emission = Color(0.2, 0.8, 1.0)
	_tea_glow.emission_energy_multiplier = 2.0
	_tea_steam.emitting = false
	_cup_tea.scale.y = 0.02
	_fridge_door.rotation.y = 0.0
	_fridge_light.light_energy = 0.0
	_fridge_inner.emission_energy_multiplier = 0.0
	for snack: Array in _snacks:
		(snack[0] as Node3D).transform = Transform3D(Basis(Vector3.UP, SNACK_YAW), snack[1])
	_pot.transform = Transform3D(Basis(Vector3.UP, POT_YAW), POT)
	_tea_stream.visible = false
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
	var steps := ["window", "tea", "fridge", "tv", "bed", "repair", "patch_go"]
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
		if id == "repair" or id == "patch_go":
			car.set("damage", 30.0 if id == "repair" else 70.0)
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


func _put(thing: Node3D, pos: Vector3, parent: Node3D = self) -> Node3D:
	thing.position = pos
	parent.add_child(thing)
	return thing


func _build_furniture() -> void:
	# Bench bed along the west wall: a metal bench with a thin mattress, cyan glow underneath.
	var metal := _mat(Color(0.2, 0.21, 0.23), 0.4, 0.6)
	_span(Vector3(-10.5, 0.05, 9.6), Vector3(-9.7, 0.38, 11.75), metal)
	_span(Vector3(-10.48, 0.02, 9.62), Vector3(-9.72, 0.05, 11.73), _glow(Color(0.2, 0.85, 1.0), 1.5))
	_put(HomeProps.rounded(Vector3(0.79, MATTRESS_TOP - 0.375, 2.14), 0.035, _mat(Color(0.22, 0.26, 0.31), 0.95)),
		Vector3(-10.1, (MATTRESS_TOP + 0.375) / 2.0, 10.675))
	# The pillow (a hollow where the head goes) and the duvet kicked down to the foot.
	_put(HomeProps.cushion(Vector3(0.64, 0.13, 0.42), _mat(Color(0.58, 0.55, 0.47), 0.95), 0.009, Vector2.ZERO, Vector4(0.0, 0.0, 0.16, 0.045), 3),
		Vector3(-10.1, MATTRESS_TOP - 0.004, 9.85))
	var red := _mat(Color(0.45, 0.17, 0.14), 0.95)
	_duvet_mat = red.duplicate()
	_duvet_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_duvet_heap = [
		_put(HomeProps.cushion(Vector3(0.74, 0.06, 0.62), red, 0.014, Vector2(4, 3), Vector4.ZERO, 5, 0.25), Vector3(-10.11, MATTRESS_TOP - 0.002, 11.39)),
		_put(HomeProps.cushion(Vector3(0.68, 0.06, 0.5), red, 0.018, Vector2(4, 3), Vector4.ZERO, 9, 0.25), Vector3(-10.13, MATTRESS_TOP + 0.036, 11.45))]
	_duvet_heap[0].rotation.y = 0.07
	_duvet_heap[1].rotation.y = -0.16
	# A shelf above it with a few things.
	_span(Vector3(-10.6, 1.5, 10.1), Vector3(-10.38, 1.53, 11.1), metal)
	_span(Vector3(-10.55, 1.53, 10.2), Vector3(-10.42, 1.75, 10.35), _mat(Color(0.5, 0.2, 0.25)))
	_span(Vector3(-10.55, 1.53, 10.38), Vector3(-10.42, 1.7, 10.5), _mat(Color(0.25, 0.35, 0.5)))
	_put(HomeProps.cup(Color(0.7, 0.68, 0.6), 1.35), Vector3(-10.48, 1.53, 10.85)).rotation.y = 0.9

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
	_build_teapot(POT)
	_put(HomeProps.cup(Color(0.9, 0.9, 0.88)), CUP).rotation.y = -0.7
	_cup_tea = Node3D.new()
	_cup_tea.position = CUP + Vector3(0, 0.005, 0)
	add_child(_cup_tea)
	var tea := _mat(Color(0.45, 0.22, 0.08), 0.1)
	_cyl(0.029, 0.027, 0.07, Vector3(0, 0.035, 0), tea, _cup_tea)
	_tea_stream = _cyl(0.0045, 0.003, 1.0, CUP, tea)   # a metre long, scaled to the drop
	_tea_stream.visible = false
	for i in 3:
		_put(HomeProps.noodles(Color(0.85, 0.3 + i * 0.15, 0.2)), Vector3(-9.2 + i * 0.004, 0.94 + i * 0.0995, 9.1))

	_build_fridge()
	HomeMess.build(self)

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
	_pot = Node3D.new()   # lifted off the base when pouring; the spout towards the cup, the handle to the right hand
	_pot.position = at
	_pot.rotation.y = POT_YAW
	add_child(_pot)
	var white := _mat(Color(0.92, 0.92, 0.9), 0.15)
	var body_mesh := SphereMesh.new()
	body_mesh.radius = 0.1
	body_mesh.height = 0.17
	body_mesh.material = white
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.position = Vector3(0, 0.115, 0)
	_pot.add_child(body)
	_tea_glow = _glow(Color(0.2, 0.8, 1.0), 2.0)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.097
	ring.outer_radius = 0.106
	ring.material = _tea_glow
	var ring_mi := MeshInstance3D.new()
	ring_mi.mesh = ring
	ring_mi.position = Vector3(0, 0.1, 0)
	_pot.add_child(ring_mi)
	_cyl(0.015, 0.02, 0.03, Vector3(0, 0.205, 0), base, _pot)   # lid knob
	var spout := _cyl(0.01, 0.016, 0.12, Vector3(-0.11, 0.13, 0), white, _pot)
	spout.rotation.z = 0.9
	var handle := TorusMesh.new()
	handle.inner_radius = 0.043
	handle.outer_radius = 0.056
	handle.material = base
	var handle_mi := MeshInstance3D.new()
	handle_mi.mesh = handle
	handle_mi.position = Vector3(0.116, 0.12, 0)
	handle_mi.rotation.x = PI / 2.0
	_pot.add_child(handle_mi)
	# Steam from the spout.
	_tea_steam = CPUParticles3D.new()
	_tea_steam.amount = 24
	_tea_steam.lifetime = 1.6
	_tea_steam.direction = Vector3(-0.4, 1, 0)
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
	puff.billboard_keep_scale = true   # (else puffs not let out yet show as a black blob at the spout)
	puff.albedo_texture = _soft_dot()
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	q.material = puff
	_tea_steam.mesh = q
	_tea_steam.position = POT_TIP
	_tea_steam.emitting = false
	_pot.add_child(_tea_steam)


## Fridge on the north wall: hollow, so the open door shows lit shelves with snacks.
func _build_fridge() -> void:
	var xa := -7.55
	var xb := -6.8
	var zb := 9.0
	var zf := 9.62
	var fh := 1.75
	var mid := (xa + xb) / 2.0
	var w := xb - xa
	var foot := 0.05
	var shell := _mat(Color(0.78, 0.78, 0.74), 0.3)
	var chrome := _mat(Color(0.7, 0.7, 0.72), 0.2, 1.0)
	_fridge_inner = _glow(Color(0.85, 0.92, 1.0), 0.0)
	_put(HomeProps.frame(Vector3(w, fh - foot, zf - zb), 0.06, 0.04, shell), Vector3(mid, (fh + foot) / 2.0, zb))
	_span(Vector3(xa + 0.02, foot + 0.02, zb + 0.005), Vector3(xb - 0.02, fh - 0.02, zb + 0.04), _fridge_inner)   # back
	_span(Vector3(xa + 0.03, foot + 0.03, zb + 0.03), Vector3(xb - 0.03, 0.1, zf - 0.04), shell)                  # floor
	for x: float in [xa + 0.08, xb - 0.08]:
		for z: float in [zb + 0.1, zf - 0.08]:
			_cyl(0.022, 0.018, 0.06, Vector3(x, 0.03, z), _mat(Color(0.1, 0.1, 0.11), 0.6))
	var shelf := _mat(Color(0.8, 0.9, 0.95, 0.5), 0.1)
	shelf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var front := zf - 0.14   # (the door's racks reach in this far)
	for y: float in [0.5, 0.95, 1.35]:
		_span(Vector3(xa + 0.04, y, zb + 0.04), Vector3(xb - 0.04, y + 0.012, front), shelf)
		_put(HomeProps.rounded(Vector3(w - 0.08, 0.02, 0.012), 0.005, chrome), Vector3(mid, y + 0.006, front))
	# Hardly anything in it (HOME_SAY_FRIDGE_1: "One noodle cup and a lonely pickle").
	_put(HomeProps.bottle(Color(0.5, 0.28, 0.1), Color(0.95, 0.75, 0.25), 0.26), Vector3(-7.42, 1.362, 9.16))
	# One for each line the driver says (HOME_SAY_FRIDGE_n): what it is about is what the hand takes.
	_snacks = [
		[HomeProps.jar(Color(0.45, 0.6, 0.2), Color(0.85, 0.7, 0.2)), Vector3(-7.1, 1.362, 9.43), 0.043, 0.06],       # the lonely pickle
		[HomeProps.carton(Color(0.25, 0.5, 0.85)), Vector3(-7.24, 0.962, 9.43), 0.038, 0.09],                        # best before last Tuesday
		[HomeProps.bun(), Vector3(-6.98, 0.988, 9.42), 0.0, 0.0],                                                    # next to nothing
		[HomeProps.noodles(Color(0.85, 0.45, 0.2)), Vector3(-7.1, 0.962, 9.4), 0.046, 0.05],                       # dinner of champions
		[HomeProps.green_thing(), Vector3(-6.97, 1.392, 9.42), 0.0, 0.0],                                            # a vegetable, probably
	]
	for snack: Array in _snacks:
		_put(snack[0], snack[1])
		(snack[0] as Node3D).rotation.y = SNACK_YAW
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
	_put(HomeProps.slab(Vector3(w, fh - foot, 0.055), 0.06, 0.02, shell, 0.012), Vector3(w / 2.0, (fh + foot) / 2.0, 0.004), _fridge_door)
	# Handle: a chrome bar on two posts; the display; racks with bottles on the inside.
	_put(HomeProps.rounded(Vector3(0.022, 0.6, 0.02), 0.0095, chrome), Vector3(w - 0.07, 1.1, 0.1), _fridge_door)
	for y: float in [0.86, 1.34]:
		_put(HomeProps.rounded(Vector3(0.016, 0.02, 0.05), 0.006, chrome), Vector3(w - 0.07, y, 0.077), _fridge_door)
	_put(HomeProps.slab(Vector3(0.18, 0.08, 0.018), 0.02, 0.004, _glow(Color(0.3, 1.0, 0.5), 2.0)), Vector3(0.21, 1.46, 0.066), _fridge_door)
	for y: float in [0.45, 0.95]:
		_put(HomeProps.rounded(Vector3(w - 0.16, 0.014, 0.1), 0.006, shell), Vector3(w / 2.0, y, -0.048), _fridge_door)
		_put(HomeProps.rounded(Vector3(w - 0.16, 0.07, 0.01), 0.0045, shelf), Vector3(w / 2.0, y + 0.04, -0.095), _fridge_door)
	_put(HomeProps.bottle(Color(0.75, 0.15, 0.1), Color(0.95, 0.9, 0.7), 0.22), Vector3(0.32, 0.457, -0.048), _fridge_door)   # ketchup
	# Fingermarks round the handle, grime on the rest.
	HomeMess._sheet(_fridge_door, Vector2(w - 0.1, fh - foot - 0.1), Vector3(w / 2.0, (fh + foot) / 2.0, 0.073), Vector3.ZERO,
		{"amount": 0.1, "rim": 0.25, "rim_width": 0.25, "stains": 0.3, "stretch": Vector2(1.0, 0.5), "stain": Color(0.2, 0.15, 0.1)})
	HomeMess._sheet(self, Vector2(w - 0.1, 0.5), Vector3(mid, 0.1025, 9.3), Vector3(-PI / 2.0, 0, 0),
		{"amount": 0.15, "rim": 0.4, "rim_width": 0.1, "stains": 0.7, "stain": Color(0.3, 0.16, 0.05)})


func _build_driver() -> void:
	if not Models.ENABLED:
		return
	_me_root = Node3D.new()
	_me_root.visible = false
	add_child(_me_root)
	_me = Models.person(state.look if state else Career.look, "Idle")
	_me_root.add_child(_me)
	_me.add_child(Talker.new(_me, "driver"))
	_body = HomeBody.new(_me, _me_root, self)


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 2
	_ui.visible = false
	add_child(_ui)
	_title = _label(30)
	_title.add_theme_color_override("font_color", HudKit.JOB)   # (what is picked is yellow: owner 2026-12-26)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("normal_font_size", 18)
	_text.add_theme_constant_override("outline_size", 5)
	_text.add_theme_color_override("font_outline_color", Color.BLACK)
	_ui.add_child(_text)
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
