extends Node3D
## Wires together the car, game state, endless city, traffic, smog/sky, fares, phone, camera and HUD.
## The player starts in their room behind the garage on floor 203, inside the smog (home.gd).
## Test flags: --autopilot, --perf, --spawn-y=<m>, plus GameState / Fares flags.

const CarScript := preload("res://scripts/car.gd")
const ChaseCameraScript := preload("res://scripts/chase_camera.gd")
const HudScript := preload("res://scripts/hud.gd")
const CityStreamerScript := preload("res://scripts/city_streamer.gd")
const TrafficScript := preload("res://scripts/traffic.gd")
const AtmosphereScript := preload("res://scripts/atmosphere.gd")
const SonarScript := preload("res://scripts/sonar.gd")
const RearViewScript := preload("res://scripts/rear_view.gd")
const SaveTest := preload("res://scripts/save_test.gd")
const FaresScript := preload("res://scripts/fares.gd")
const NavigatorScript := preload("res://scripts/navigator.gd")
const PhoneScript := preload("res://scripts/phone.gd")
const NeedsScript := preload("res://scripts/needs.gd")
const ServicesScript := preload("res://scripts/services.gd")
const CutscenesScript := preload("res://scripts/cutscenes.gd")
const CoastScript := preload("res://scripts/coast.gd")
const FarLandScript := preload("res://scripts/far_land.gd")
const SmogVolumeScript := preload("res://scripts/smog_volume.gd")
const GameMenuScript := preload("res://scripts/menu.gd")
const HomeScript := preload("res://scripts/home.gd")
const AmbienceScript := preload("res://scripts/ambience.gd")
const PoliceScript := preload("res://scripts/police.gd")
const TutorialScript := preload("res://scripts/tutorial.gd")

var _car: CharacterBody3D
var _state: GameState
var _hud: CanvasLayer

var _autopilot := false
var _autopilot_time := 0.0
var _autopilot_turned := false
var _autopilot_second := 0           # frames until the second eighth turn
var _perf := false
var _perf_time := 0.0
var _perf_worst := 0.0
var _perf_frames := 0
var _needs: Node
var _cutscenes: Node
var _intro := false                  # the game starts in the driver's room (home.gd)
var _home: Node3D
var _menu: CanvasLayer               # pause menu in the game
var _menu_rig: Node3D                # menu mode: the drifting backdrop camera
var _menu_time := 0.0

const MENU_Y := 1260.0               # menu backdrop: a street in the Lanes ...
const MENU_SPEED := 13.0             # ... drifting east at this speed (m/s) ...
const MENU_HOUR := 19.2              # ... at dusk, windows and neon coming on


func _ready() -> void:
	InputSetup.register()
	Career.apply_window()   # full screen (Settings, Alt+Enter)
	Career.apply_quality(get_tree())
	Career.check_args()   # test flags skip the menu (and play in a hidden test slot)
	if Career.reel and not Reel.started:   # `-- --reel`: scripted gameplay reel (reel.gd), outlives scene reloads
		Reel.started = true
		var update := "--reel-update" in OS.get_cmdline_user_args()   # the 0.7.1 promo (update_reel.gd)
		get_tree().root.add_child.call_deferred(preload("res://scripts/update_reel.gd").new() if update else Reel.new())
	WarmUp.start(get_tree())
	FpsCounter.start(get_tree())   # F3
	Screenshot.start(get_tree())   # F11
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test-save") and not SaveTest.started:   # leaving in the middle of everything (save_test.gd)
			SaveTest.started = true
			get_tree().root.add_child.call_deferred(SaveTest.new())
	if Career.menu:
		_build_menu_mode()
		QualityPick.start(self)   # first launch: High, Medium or Low?
		return
	var args := OS.get_cmdline_user_args()
	_autopilot = "--autopilot" in args
	if "--reel-chase" in args:   # the police chase reel (chase_reel.gd; tools/render_reel.ps1 -Chase)
		add_child.call_deferred(preload("res://scripts/chase_reel.gd").new())
	if "--reel-voices" in args:   # the voiced ride reel (voices_reel.gd; tools/render_reel.ps1 -Voices)
		add_child.call_deferred(preload("res://scripts/voices_reel.gd").new())
	_perf = "--perf" in args
	var spawn_y := World.HOME_PAD_Y + 1.5
	for a in args:
		if a.begins_with("--spawn-y="):
			spawn_y = a.get_slice("=", 1).to_float()

	_build_ground()

	var car: CharacterBody3D = CarScript.new()
	car.name = "Car"
	car.position = Vector3(0, spawn_y, World.HOME_PAD_Z)
	car.rotation.y = -PI / 2.0   # facing east, straight along the street
	add_child(car)
	_car = car

	_state = GameState.new()
	_state.name = "GameState"
	_state.car = car
	car.connect("hurt", _state.on_hurt)
	add_child(_state)
	# Test runs move the car themselves; a normal game starts in the driver's room, or where the
	# car was left out in the city when the career was saved.
	var test_flags := ["--test-fare", "--test-suburb", "--test-needs", "--autopilot", "--perf", "--auto-traits", "--test-police"]
	var testing := false
	for a in args:
		if a in test_flags or a.begins_with("--spawn-y=") or a.begins_with("--sound-demo="):
			testing = true
	var spot: Variant = null if testing else _state.saved_car_spot()
	if spot != null:
		car.call("place", spot)
		car.velocity = _state.saved_velocity()
	_intro = not testing and spot == null

	var atmosphere: Node3D = AtmosphereScript.new()
	atmosphere.set("target", car)
	atmosphere.set("state", _state)
	add_child(atmosphere)

	var coast: Node3D = CoastScript.new()
	coast.name = "Coast"
	coast.set("car", car)
	coast.set("state", _state)
	coast.set("atmosphere", atmosphere)
	add_child(coast)

	var far_land: MeshInstance3D = FarLandScript.new()
	far_land.set("target", car)
	add_child(far_land)

	var smog_volume: MeshInstance3D = SmogVolumeScript.new()
	smog_volume.set("target", car)
	add_child(smog_volume)

	var city: Node3D = CityStreamerScript.new()
	city.set("target", car)
	# Keep the garage and the first 250 m of street east of it free of obstacles.
	# Same for the leasing depot on the north side, in the Lanes.
	var runway: Array[AABB] = [AABB(Vector3(-40, World.HOME_PAD_Y - 15.0, World.TOWER_FACE), Vector3(290, 45, World.HOME_PAD_Z + 12.0 - World.TOWER_FACE)),
		AABB(Vector3(-40, World.LEASE_PAD_Y - 15.0, World.LEASE_PAD_Z - 12.0), Vector3(290, 45, 24)),
		AABB(Vector3(World.TOWER_FACE, World.LEASE_PAD_Y - 10.0, World.LEASE_PAD_Z), Vector3(World.DEPOT_EXIT_X - 24.0 - World.TOWER_FACE, 30, -World.LEASE_PAD_Z + World.TOWER_FACE))]
	runway.append_array(FaresScript.saved_zones(_state.loaded.get("ride", {})))   # a saved ride's stops stay clear too
	city.set("keep_clear", runway)
	add_child(city)
	city.call("build_all_now")
	_build_home(city)

	var traffic: Node3D = TrafficScript.new()
	traffic.set("target", car)
	traffic.set("state", _state)
	add_child(traffic)

	var cam: Camera3D = ChaseCameraScript.new()
	cam.name = "ChaseCamera"
	cam.set("target", car)
	add_child(cam)
	cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP   # passing traffic
	cam.make_current()
	_state.message.connect(_message_sound)

	var sonar: Node = SonarScript.new()
	sonar.name = "Sonar"
	sonar.set("car", car)
	sonar.set("state", _state)
	add_child(sonar)

	var fares: Node3D = FaresScript.new()
	fares.name = "Fares"
	fares.set("car", car)
	fares.set("state", _state)
	fares.set("city", city)
	add_child(fares)
	_state.fares = fares

	var needs: Node = NeedsScript.new()
	needs.name = "Needs"
	needs.set("car", car)
	needs.set("state", _state)
	needs.set("fares", fares)
	add_child(needs)
	fares.set("needs", needs)
	_state.needs = needs

	var services: Node3D = ServicesScript.new()
	services.set("target", car)
	add_child(services)

	var navigator: Node3D = NavigatorScript.new()
	navigator.set("car", car)
	navigator.set("fares", fares)
	add_child(navigator)

	_hud = HudScript.new()
	_hud.set("car", car)
	_hud.set("state", _state)
	_hud.set("fares", fares)
	_hud.set("navigator", navigator)
	_hud.set("needs", needs)
	add_child(_hud)

	var mirror: CanvasLayer = RearViewScript.new()
	mirror.set("car", car)
	add_child(mirror)
	needs.connect("punching", Callable(mirror, "punch"))
	_hud.set("mirror", mirror)

	var radio := Radio.new()
	radio.name = "Radio"
	radio.car = car
	radio.state = _state
	radio.needs = needs
	add_child(radio)
	fares.radio = radio

	var phone: CanvasLayer = PhoneScript.new()
	phone.set("radio", radio)
	phone.set("fares", fares)
	phone.set("car", car)
	phone.set("mirror", mirror)
	phone.set("navigator", navigator)
	phone.set("needs", needs)
	add_child(phone)

	var cutscenes: Node3D = CutscenesScript.new()
	cutscenes.name = "Cutscenes"
	cutscenes.set("car", car)
	cutscenes.set("state", _state)
	cutscenes.set("chase_cam", cam)
	cutscenes.set("overlays", [_hud, mirror, phone, navigator])
	add_child(cutscenes)
	fares.set("cutscenes", cutscenes)
	needs.set("cutscenes", cutscenes)
	needs.set("services", services)
	_needs = needs
	_cutscenes = cutscenes
	_state.cutscenes = cutscenes

	# Esc: pause menu (rules, controls, settings, save & exit); the end-of-career screen too.
	_menu = GameMenuScript.new()
	_menu.set("state", _state)
	_menu.set("cutscenes", cutscenes)
	add_child(_menu)
	_state.game_over.connect(func(title: String, text: String) -> void: _menu.call("show_game_over", title, text))
	cutscenes.connect("ask_skip", Callable(_menu, "ask_skip"))

	# The driver's room behind the garage: where the game starts and where flying home leads.
	_home = HomeScript.new()
	_home.name = "Home"
	_home.set("car", car)
	_home.set("state", _state)
	_home.set("needs", needs)
	_home.set("fares", fares)
	_home.set("cutscenes", cutscenes)
	_home.set("atmosphere", atmosphere)
	_home.set("overlays", [mirror, phone, navigator])
	_home.set("navigator", navigator)
	add_child(_home)
	_state.home = _home

	# Sky Patrol: heat, stops, chases (police.gd).
	var police: Node3D = PoliceScript.new()
	police.name = "Police"
	police.set("car", car)
	police.set("state", _state)
	police.set("fares", fares)
	police.set("needs", needs)
	police.set("cutscenes", cutscenes)
	police.set("home", _home)
	police.set("traffic", traffic)
	add_child(police)
	_state.police = police
	fares.set("police", police)
	needs.set("police", police)
	_hud.set("police", police)

	# The leasing depot's counter: permits and the auto-sonar (depot.gd).
	var depot := Depot.new()
	depot.name = "Depot"
	depot.car = car
	depot.state = _state
	depot.fares = fares
	depot.needs = needs
	depot.police = police
	depot.cutscenes = cutscenes
	depot.home = _home
	add_child(depot)
	_hud.set("depot", depot)

	# Spoken lines in the cab with subtitles: passengers (fares.gd) and the driver's self-talk.
	var talk := RideTalk.new()
	talk.name = "RideTalk"
	talk.mirror = mirror
	talk.cutscenes = cutscenes
	add_child(talk)
	fares.set("talk", talk)
	_hud.set("talk", talk)
	needs.set("talk", talk)
	radio.talk = talk
	radio.police = police
	if not Career.tutorial:   # the tutorial card does the talking there
		var self_talk := SelfTalk.new()
		self_talk.name = "SelfTalk"
		self_talk.car = car
		self_talk.state = _state
		self_talk.fares = fares
		self_talk.needs = needs
		self_talk.police = police
		self_talk.cutscenes = cutscenes
		self_talk.home = _home
		self_talk.talk = talk
		add_child(self_talk)
		self_talk.watch_traffic(traffic)

	var ambience: Node = AmbienceScript.new()
	ambience.name = "Ambience"
	ambience.set("target", car)
	ambience.set("home", _home)
	add_child(ambience)
	World.south_limit = World.TUTORIAL_Z if Career.tutorial else INF
	if Career.tutorial:   # the tutorial: starts in the air in the Lanes, not in the room
		if _state.loaded.is_empty():   # a new tutorial (a saved one may have been left at home: the room)
			_intro = false
		var tutorial: CanvasLayer = TutorialScript.new()
		tutorial.name = "Tutorial"
		var refs := {"car": car, "state": _state, "fares": fares, "needs": needs, "police": police, "phone": phone,
			"sonar": sonar, "navigator": navigator, "cutscenes": cutscenes, "home": _home}
		for k: String in refs:
			tutorial.set(k, refs[k])
		add_child(tutorial)
		_menu.set("tutorial", tutorial)

	for a in args:   # `-- --pax-acting=<TYPE>`: one passenger type's acting for review (acting_demo.gd)
		if a.begins_with("--pax-acting="):
			_state.rules["police"] = false   # (a patrol spotting the Shady stopped the car and covered the cab)
			var acting := ActingDemo.new()
			acting.refs = {"car": car, "fares": fares, "talk": talk, "cutscenes": cutscenes, "cam": cam, "needs": needs}
			add_child(acting)

	if spot != null:   # saved on the way out of the leasing depot (a new car, the impound receipt): it flies out again
		var hall := World.garage_xf(World.LEASE_PAD_Y, -1.0, false)
		if (spot as Transform3D).origin.distance_to(hall.origin) < 3.0:
			cutscenes.call("play_leave_garage", hall, World.garage_xf(World.LEASE_PAD_Y, -1.0, true), true, Callable(), "wreck")

	var car_audio: CarAudio = car.get("audio")
	car_audio.needs = needs
	car_audio.home = _home
	radio.home = _home
	car.set("home", _home)

	if Playtester.wanted() != "":   # `-- --playtest=<driver>`: a test player at the keys (playtester.gd)
		var tester := Playtester.new()
		tester.refs = {"depot": depot, "car": car, "state": _state, "fares": fares, "needs": needs, "police": police, "phone": phone,
			"navigator": navigator, "cutscenes": cutscenes, "home": _home}
		add_child(tester)

	for a in args:   # `-- --sound-demo=<case>`: a scripted scene for one sound case (see sound_demo.gd)
		if a.begins_with("--sound-demo="):
			var demo := SoundDemo.new()
			demo.which = a.get_slice("=", 1)
			demo.refs = {"car": car, "state": _state, "needs": needs, "fares": fares, "sonar": sonar,
				"ambience": ambience, "cutscenes": cutscenes, "menu": _menu}
			add_child(demo)


func _physics_process(delta: float) -> void:
	# Test helper: `godot -- --autopilot` flies along the street and turns once, for automated screenshots.
	if not _autopilot:
		return
	_autopilot_time += delta
	Input.action_press("throttle", 0.7)
	Input.action_release("yaw_left")
	# Turn left once, at the first intersection after 3 s.
	var car := get_node("Car") as Node3D
	var x := car.global_position.x
	if not _autopilot_turned and _autopilot_time > 3.0 and absf(x - World.street_centre(x)) < 1.5:
		Input.action_press("yaw_left")   # an eighth turn ...
		_autopilot_turned = true
		_autopilot_second = 2
	elif _autopilot_second > 0:
		_autopilot_second -= 1
		if _autopilot_second == 0:
			Input.action_press("yaw_left")   # ... and the second one two frames on: into the cross street
	# Sonar ping every 2 s.
	if fmod(_autopilot_time, 2.0) < delta:
		(get_node("Sonar") as Node).call("ping")


func _process(delta: float) -> void:
	if _menu_rig:
		_fly_menu_camera(delta)
		return
	if _intro and not _cutscenes.get("busy"):
		_intro = false
		_home.call("enter")
	_garage(delta)
	_perf_log(delta)


## A sound per message level (the HUD shows them: feed lines and banners).
## Alt+Enter: full screen <-> window (saved, the same switch as in Settings). F11 takes a screenshot (screenshot.gd; owner, 2026-12-30).
func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_ENTER and k.alt_pressed:
		Career.set_fullscreen(not Career.fullscreen())
		get_viewport().set_input_as_handled()


func _message_sound(_text: String, level: String, _id: String, _app: String) -> void:
	match level:
		"feed":
			Sfx.play("k/tick_002", -20.0)
		"good":
			Sfx.play("k/pluck_002", -14.0, 1.25)
		"warn":
			Sfx.play("k/pluck_002", -12.0, 0.8)
		"danger":
			Sfx.play("k/glitch_002", -16.0)


## At the garage pad: G repairs the car (body and sonar) for money, 4 only the critical damage.
func _garage(_delta: float) -> void:
	var at_garage: bool = World.at_home_garage(_car.global_position) and float(_car.call("speed_kmh")) < 15.0 \
		and not _home.get("inside")
	var prompts: Array[Dictionary] = []
	if at_garage:
		for critical: bool in [false, true]:
			var cost := Economy.repair_cost(_car.get("damage"), _car.get("sonar_health"), critical)
			if cost <= 0.0:
				continue
			var can := _state.money >= cost
			prompts.append({"key": "4" if critical else "G", "enabled": can, "note": "" if can else tr("MSG_NO_MONEY"), "prio": 1,
				"text": tr("HUD_REPAIR_CRITICAL") % [int(Economy.CRITICAL_LEFT), Economy.money(cost)] if critical else tr("HUD_REPAIR") % Economy.money(cost)})
			if Input.is_action_just_pressed("patch_up" if critical else "use") and not (critical and (get_node("Radio") as Radio).app_open) and _state.spend(cost, "BANK_REPAIR"):
				var was: float = _car.get("damage")
				_car.call("patch_up" if critical else "repair")
				CareerStats.count(_state.stats, "repaired", was - float(_car.get("damage")))
				Sfx.play("fs/repair_wrench", -6.0, 1.0, "Effects", 0.2, 3.0)
				_state.say(tr("MSG_PATCHED" if critical else "MSG_REPAIRED") % Economy.money(cost))
				_state.save_game()
				break
	_hud.set("garage_prompts", prompts)


## Test helper: `-- --perf` prints the worst and average frame time every 2 seconds.
func _perf_log(delta: float) -> void:
	if not _perf:
		return
	_perf_time += delta
	_perf_frames += 1
	_perf_worst = maxf(_perf_worst, delta)
	if _perf_time >= 2.0:
		var p := (get_node("Car") as Node3D).global_position
		print("perf: worst %.1f ms, avg %.1f ms, fps %d, car at (%d, %d, %d), damage %d%%" % [
			_perf_worst * 1000.0, _perf_time / _perf_frames * 1000.0, _perf_frames / _perf_time, p.x, p.y, p.z,
			(get_node("Car") as Node).get("damage")])
		_perf_time = 0.0
		_perf_worst = 0.0
		_perf_frames = 0


## The menu screen: the real city as a backdrop (no taxi, no gameplay), a camera drifting east
## along a street in the Lanes at dusk, and the main menu on top.
func _build_menu_mode() -> void:
	TranslationServer.set_locale(Career.locale())
	_build_ground()
	_menu_rig = Node3D.new()
	_menu_rig.name = "MenuRig"
	add_child(_menu_rig)
	_menu_rig.global_position = Vector3(-200.0, MENU_Y, World.BLOCK / 2.0)

	var atmosphere: Node3D = AtmosphereScript.new()
	atmosphere.set("target", _menu_rig)
	atmosphere.set("menu_hour", MENU_HOUR)
	add_child(atmosphere)

	var city: Node3D = CityStreamerScript.new()
	city.set("target", _menu_rig)
	add_child(city)
	city.call("build_all_now")
	_build_home(city)

	var traffic: Node3D = TrafficScript.new()
	traffic.set("target", _menu_rig)
	add_child(traffic)
	var services: Node3D = ServicesScript.new()
	services.set("target", _menu_rig)
	add_child(services)

	var cam := Camera3D.new()
	cam.far = 4000.0
	cam.fov = 68.0
	_menu_rig.add_child(cam)
	cam.make_current()

	var ambience: Node = AmbienceScript.new()
	ambience.set("target", _menu_rig)
	add_child(ambience)

	_menu = GameMenuScript.new()
	add_child(_menu)


func _fly_menu_camera(delta: float) -> void:
	_menu_time += delta
	var p := _menu_rig.global_position
	p.x += MENU_SPEED * delta
	p.y = MENU_Y + sin(_menu_time * 0.13) * 40.0
	_menu_rig.global_position = p
	# Looking east down the street, swaying a little side to side and up and down.
	_menu_rig.rotation = Vector3(-0.08 + sin(_menu_time * 0.09) * 0.06, -PI / 2.0 + sin(_menu_time * 0.05) * 0.35, 0.0)


func _build_ground() -> void:
	# The city's dark ground stops at the south edge; FarLand carries the land on from there.
	var plane := PlaneMesh.new()
	plane.size = Vector2(8000, World.CITY_EDGE_Z + 4000.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.11)
	Sonar.apply(mat)
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position.z = (World.CITY_EDGE_Z - 4000.0) / 2.0
	add_child(mi)

	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	body.add_child(col)
	body.add_to_group("ground")   # the taxi ignores it over the sea (car.gd: dips into the water)
	add_child(body)


## Home tower at cell (0,0) with the garage pad sticking out into the street on floor 203.
func _build_home(city: Node3D) -> void:
	var tower_h := World.CROWN_BOTTOM - 200.0
	var wall: Material = city.call("material", 1)
	# The tower stands in two parts: the leasing depot's two floors are open between them.
	var width := World.TOWER_FACE * 2.0
	var depot_top := World.LEASE_PAD_Y + World.DEPOT_HEIGHT
	_add_box(Vector3(0, World.LEASE_PAD_Y / 2.0, 0), Vector3(width, World.LEASE_PAD_Y, width), wall)
	_add_box(Vector3(0, (depot_top + tower_h) / 2.0, 0), Vector3(width, tower_h - depot_top, width), wall)

	_build_home_garage(city, wall)
	# The leasing company's depot, where a replacement car waits after a total loss.
	_build_depot(city)


func _plain_mat(color: Color, roughness := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	Sonar.apply(m)
	return m


## Neon material for a garage mouth: glows through the smog.
func _garage_neon(city: Node3D, index: int) -> StandardMaterial3D:
	var edge: StandardMaterial3D = (city.call("neon", index) as StandardMaterial3D).duplicate()
	edge.disable_fog = true
	return edge


## A sign from a translation key (Label3D re-translates it on a language switch), facing +Z turned by `yaw`.
func _garage_sign(key: String, pos: Vector3, yaw: float, color: Color, px: float) -> void:
	var sign_label := Label3D.new()
	sign_label.text = key
	sign_label.font_size = 96
	sign_label.pixel_size = px
	sign_label.modulate = color
	sign_label.outline_size = 0
	sign_label.position = pos
	sign_label.rotation.y = yaw
	sign_label.double_sided = false
	add_child(sign_label)


func _lamp(pos: Vector3, color: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = pos
	lamp.omni_range = reach
	lamp.light_energy = energy
	lamp.light_color = color
	add_child(lamp)


## Home: a one-car box on the tower's south face, open to the east. The tower face around it is a
## blank concrete band (no lit windows next to or inside the garage); the sign sits on the band.
func _build_home_garage(city: Node3D, tower_wall: Material) -> void:
	var y := World.HOME_PAD_Y
	var h := World.HOME_GARAGE_HEIGHT
	var depth := World.HOME_GARAGE_DEPTH
	var hl := World.HOME_GARAGE_HALF_LEN
	var zi := World.TOWER_FACE
	var zc := zi + depth / 2.0
	var zo := zi + depth
	var tower_col := Color(0.32, 0.31, 0.34)
	if tower_wall is ShaderMaterial:
		tower_col = (tower_wall as ShaderMaterial).get_shader_parameter("wall_color")
	var band_mat := _plain_mat(tower_col)
	var floor_mat := _plain_mat(Color(0.2, 0.2, 0.22))
	var wall_mat := _plain_mat(Color(0.32, 0.31, 0.3))

	# Windowless band round the tower: two floors below the garage to two above it.
	var band_lo := y - 2.0 * World.FLOOR_HEIGHT
	var band_hi := y + h + 2.0 * World.FLOOR_HEIGHT
	var band_size := zi * 2.0 + 0.3
	_add_box(Vector3(0, (band_lo + band_hi) / 2.0, 0), Vector3(band_size, band_hi - band_lo, band_size), band_mat, false)

	_add_box(Vector3(0, y - 0.3, zc), Vector3(hl * 2.0, 0.6, depth), floor_mat)                 # floor
	_add_box(Vector3(0, y + h + 0.25, zc), Vector3(hl * 2.0, 0.5, depth), wall_mat)             # roof
	_add_box(Vector3(0, y + h / 2.0, zo - 0.15), Vector3(hl * 2.0, h, 0.3), wall_mat)           # outer wall
	_add_box(Vector3(-hl + 0.15, y + h / 2.0, zc), Vector3(0.3, h, depth), wall_mat)            # back wall

	# Neon round the opening, one tube on the ceiling, a warm lamp inside.
	var edge := _garage_neon(city, 2)
	_add_box(Vector3(hl, y + 0.05, zc), Vector3(0.2, 0.1, depth), edge, false)
	_add_box(Vector3(hl, y + h - 0.05, zc), Vector3(0.2, 0.1, depth), edge, false)
	_add_box(Vector3(hl, y + h / 2.0, zo - 0.35), Vector3(0.2, h, 0.15), edge, false)
	_add_box(Vector3(0, y + h - 0.04, zc), Vector3(hl * 1.4, 0.08, 0.2), edge, false)
	_garage_sign("SIGN_HOME_GARAGE", Vector3(0, y + h + 1.6, zi + 0.17), 0.0, edge.emission, 0.008)
	_lamp(Vector3(0, y + h - 0.8, zc), Color(1.0, 0.75, 0.4), 2.2, 9.0)


## The leasing company's depot: floors 400 and 401 of the tower, one high parking hall. The east face is its open
## mouth, the north and south faces are glass, the west one is wall. Marked bays along both glass walls, a few cars on
## lease waiting, an office booth at the back. The replacement car waits in the lane between the rows (World.garage_xf).
func _build_depot(city: Node3D) -> void:
	var y := World.LEASE_PAD_Y
	var h := World.DEPOT_HEIGHT
	var half := World.TOWER_FACE
	var tower_wall := city.call("material", 1) as ShaderMaterial
	var band_mat := _plain_mat(tower_wall.get_shader_parameter("wall_color"))
	var floor_mat := _plain_mat(Color(0.2, 0.2, 0.22))
	var wall_mat := _plain_mat(Color(0.32, 0.31, 0.3))
	_add_box(Vector3(0, y + 0.02, 0), Vector3(half * 2.0, 0.04, half * 2.0), floor_mat)
	_add_box(Vector3(0, y + h - 0.1, 0), Vector3(half * 2.0, 0.2, half * 2.0), wall_mat)
	_add_box(Vector3(-half + 0.25, y + h / 2.0, 0), Vector3(0.5, h, half * 2.0), band_mat)   # west wall
	# Windowless bands round the tower below and above the hall: the upper one carries the signs.
	var ring := half * 2.0 + 0.3
	_add_box(Vector3(0, y - 0.6, 0), Vector3(ring, 1.2, ring), band_mat, false)
	_add_box(Vector3(0, y + h + 1.5, 0), Vector3(ring, 3.0, ring), band_mat, false)

	# The glass faces: a sill, a beam between the two floors, posts between the bays, corner columns.
	var pane := StandardMaterial3D.new()
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.albedo_color = Color(0.55, 0.75, 0.9, 0.16)
	pane.roughness = 0.1
	for side: float in [-1.0, 1.0]:
		var z := side * (half - 0.2)
		_add_box(Vector3(0, y + h / 2.0, z), Vector3(half * 2.0, h, 0.1), pane)
		_add_box(Vector3(0, y + 0.45, z), Vector3(half * 2.0, 0.9, 0.4), band_mat, false)
		_add_box(Vector3(0, y + World.FLOOR_HEIGHT, z), Vector3(half * 2.0, 0.35, 0.4), band_mat, false)
		for i in range(1, 8):
			_add_box(Vector3(-half + 0.6 + i * 3.0, y + h / 2.0, z), Vector3(0.16, h, 0.4), band_mat, false)
		_add_box(Vector3(half - 0.5, y + h / 2.0, side * (half - 0.5)), Vector3(1.0, h, 1.0), band_mat)

	# Neon round the mouth.
	var edge := _garage_neon(city, 4)
	var mouth := half * 2.0 - 2.0
	_add_box(Vector3(half + 0.05, y + 0.1, 0), Vector3(0.3, 0.2, mouth), edge, false)
	_add_box(Vector3(half + 0.05, y + h - 0.1, 0), Vector3(0.3, 0.2, mouth), edge, false)
	for side: float in [-1.0, 1.0]:
		_add_box(Vector3(half + 0.05, y + h / 2.0, side * (mouth / 2.0 - 0.1)), Vector3(0.3, h, 0.2), edge, false)
	for turn: float in [PI / 2.0, PI]:   # over the mouth and on the street (north) face
		var neon := DepotSign.new()
		neon.rotation.y = turn
		neon.position = Vector3(0, y + h + 0.5 + DepotSign.SIZE.y / 2.0, 0) + neon.basis.z * (half + 0.75)
		add_child(neon)
		_lamp(neon.position + neon.basis.z * 3.0, Color(1.0, 0.35, 0.75), 1.6, 12.0)

	# Parking bays: a row along the north glass and one along the south glass, numbered A1-A8 / B1-B8.
	var white := _plain_mat(Color(0.82, 0.82, 0.76), 0.7)
	var yellow := _plain_mat(Color(0.9, 0.72, 0.15), 0.7)
	var curb := _plain_mat(Color(0.55, 0.5, 0.2))
	var stain := _plain_mat(Color(0.07, 0.07, 0.08), 0.3)
	const BAY_W := 3.0
	const BAY_L := 5.2
	const BAYS := 8
	var x0 := -half + 0.6
	var back := half - 0.6      # |z| of the edge the bays back onto
	var strip := StandardMaterial3D.new()   # ceiling light tubes
	strip.albedo_color = Color(0.85, 0.92, 1.0)
	strip.emission_enabled = true
	strip.emission = Color(0.85, 0.92, 1.0)
	strip.emission_energy_multiplier = 2.5
	for row in 2:
		var s := -1.0 if row == 0 else 1.0   # north / south
		var mid_abs := back - BAY_L / 2.0
		var front_abs := back - BAY_L
		var y_paint := y + 0.05
		for i in BAYS + 1:   # separators
			_add_box(Vector3(x0 + i * BAY_W, y_paint, s * mid_abs), Vector3(0.1, 0.02, BAY_L), white, false)
		_add_box(Vector3(x0 + BAYS * BAY_W / 2.0, y_paint, s * front_abs), Vector3(BAYS * BAY_W + 0.1, 0.02, 0.14), yellow, false)
		_add_box(Vector3(x0 + BAYS * BAY_W / 2.0, y + h - 0.24, s * mid_abs), Vector3(BAYS * BAY_W, 0.08, 0.25), strip, false)
		for i in BAYS:
			var bx := x0 + (i + 0.5) * BAY_W
			_add_box(Vector3(bx, y + 0.08, s * (back - 0.5)), Vector3(1.8, 0.16, 0.25), curb)   # bumper block
			var num := Label3D.new()
			num.text = "%s%d" % ["AB"[row], i + 1]
			num.font_size = 96
			num.pixel_size = 0.009
			num.modulate = Color(0.85, 0.85, 0.8, 0.85)
			num.outline_size = 0
			num.position = Vector3(bx, y + 0.07, s * (front_abs + 0.7))
			# Lying flat, readable from the lane (its top towards the wall).
			num.rotation = Vector3(-PI / 2.0, 0.0 if s < 0.0 else PI, 0.0)
			add_child(num)
		_lamp(Vector3(x0 + BAYS * BAY_W / 2.0, y + h - 1.2, s * mid_abs), Color(0.85, 0.92, 1.0), 2.0, 14.0)

	# Cars on lease, some nosed in, some backed in: [row, bay, model, paint (null = its own), backed in].
	var parked := [
		[1, 0, "taxi", null, false], [1, 2, "taxi", null, false], [1, 3, "taxi", null, true],
		[1, 6, "car1", Color(0.35, 0.33, 0.3), false], [0, 1, "taxi", null, false],
		[0, 4, "suv", Color(0.2, 0.25, 0.3), true],
	]
	for p: Array in parked:
		var row: int = p[0]
		var s := -1.0 if row == 0 else 1.0
		var pos := Vector3(x0 + (int(p[1]) + 0.5) * BAY_W, y + 0.95, s * (back - BAY_L / 2.0))
		var nose_z := s   # world z direction from the lane towards the wall
		if p[4]:
			nose_z = -nose_z
		_parked_car(pos, nose_z, p[2], p[3])
	for b: Array in [[1, 1], [0, 6], [1, 5]]:   # oil stains in empty bays
		var s := -1.0 if b[0] == 0 else 1.0
		_add_box(Vector3(x0 + (int(b[1]) + 0.4) * BAY_W, y + 0.052, s * (back - BAY_L * 0.55)),
			Vector3(1.1, 0.01, 1.6), stain, false)

	# Office booth at the back of the lane: a lit window facing the opening.
	var booth_z := 0.0
	var bx0 := -half + 0.6
	_add_box(Vector3(bx0 + 1.75, y + 1.4, booth_z), Vector3(3.5, 2.8, 6.0), wall_mat)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.5, 0.75, 1.0)
	glass.emission_enabled = true
	glass.emission = Color(0.5, 0.75, 1.0)
	glass.emission_energy_multiplier = 1.2
	_add_box(Vector3(bx0 + 3.52, y + 1.7, booth_z), Vector3(0.05, 1.1, 4.4), glass, false)
	_add_box(Vector3(bx0 + 3.6, y + 1.0, booth_z), Vector3(0.25, 0.06, 4.6), wall_mat, false)   # counter
	_add_box(Vector3(bx0 + 1.75, y + 2.95, booth_z), Vector3(3.7, 0.3, 6.2), edge, false)       # neon trim

	_lamp(Vector3(0, y + h - 1.5, 0), Color(0.6, 0.8, 1.0), 3.0, 28.0)


## A powered-down car in a bay (hover pads glowing, sitting low), solid. `nose_z`: +1 or -1.
func _parked_car(pos: Vector3, nose_z: float, kind: String, paint: Variant) -> void:
	var size := Vector3(2.4, 1.4, 4.8)
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = 0.0 if nose_z < 0.0 else PI   # models face -Z
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	if Models.ENABLED:
		body.add_child(Models.car(kind, size, Models.paint(paint) if paint is Color else null))
	else:
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = _plain_mat(paint if paint is Color else Color(1.0, 0.8, 0.1), 0.4)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		body.add_child(mi)
	add_child(body)


func _add_box(pos: Vector3, size: Vector3, mat: Material, solid := true) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if not solid:
		mi.position = pos
		add_child(mi)
		return
	var body := StaticBody3D.new()
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.add_child(mi)
	add_child(body)
