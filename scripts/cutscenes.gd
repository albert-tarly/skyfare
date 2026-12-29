extends Node3D
## Cut-in scenes: short close-ups the player doesn't control.
## - Stairs: the taxi lines up beside the stop, electric stairs slide out of its side, the passenger
##   rides them on board (or off board) and the stairs slide back in.
## - Crash: the totalled taxi loses its lift and sinks slowly, burning, past a still camera; the scene
##   fades out and fades back in on the replacement car leaving the leasing depot garage.
## - Station landing: G near a fuel / food / pod station glides the taxi onto the pad, serves it, takes off.
## - Leaving a garage: the car floats out of the garage and stops in front of it (game start, new car).
## - Coming home: the car turns in front of the home garage, backs in, and the screen fades out.
## - Custom: scenes someone else animates frame by frame with their own camera (the driver's room).
## Scenes can follow straight on from each other (see _pending).
## While a scene plays the game is paused (state.paused), the car is scripted and the HUD, mirror and
## phone are hidden. Enter (gamepad Start) skips.

## Car body space, right side (x flips for the left). The stairs reach the car just behind the rear
## door's back edge (TaxiDoors.Z_BACK), so the door swings open towards the nose without hitting
## the passenger, a step below the door sill (a kerb-to-car step up); they sit down on the sill in
## the back of the door opening (SILL, feet still on the top tread), clear of the open door's lining.
## The Skyfare taxi's rear door sits further back than the old car's: it stops TAXI_FORWARD m further
## forward at the stairs, so the stairs' top and the sill are that much further back in the car (owner: people
## sitting on the sill poked through the open door).
const TAXI_FORWARD := 0.0   # (the doors moved 0.44 m forward on 2026-12-22, over the bench: the 0.5 shift that made room for the old door is no longer needed)
const DOOR := Vector3(1.15, -0.72, 1.0 + TAXI_FORWARD)   # (-0.62: knees too high on the Skyfare sill, owner) (old stairs' top, before the landing)
## The landing (owner 2026-12-22: people walk in from behind, towards the nose, like getting into a limo from the kerb):
## a plate that slides out of the car's side under the rear door, from LAND_FRONT (the door's front) back past its
## tail end; the stairs come up square to it at its outer edge, at LAND_STAIRS along the car. LAND_Y = its top in car
## space, as high as a kerb to a real car: the door's handle 84 cm above it (at -0.57 it was 69, below everybody's hand, so
## they had to bend down to it: owner 2026-12-22, nobody leans to the door), the sill 29 cm, the cushion 52. LAND_IN = its inner
## edge, just outside the rear hover pad (out to x 1.07, top -0.7), level with it.
const LAND_Y := -0.72
const LAND_OUT := 1.85      # outer edge, where the stairs' top is (car x)
const LAND_IN := 1.08
const LAND_FRONT := 0.0     # z of its front end
const LAND_STAIRS := 1.75   # z of the stairs' middle (its back end = this + STAIR_WIDTH / 2 = the tail, 2.17)
const LAND_SHARE := 0.4     # share of EXTEND the plate takes to slide out (then the stairs reach down)
const LAND_AT_DOOR := Vector3(1.35, 0.0, 1.35)
const BAG_OUT := 0.15        # m: the Shady and the Tourist put the bag in from this much further out on the landing (owner 2026-12-22)   # interim: where they stand behind the door to open it (until the new moves)
const SILL := Vector3(0.65, 0.0, 0.6 + TAXI_FORWARD)   # (0.75: the legs poked through the shut door; owner: 10 cm deeper)
## How the taxi meets the stairs, adjustable (tools/stairs_studio.gd moves them live; the game keeps these):
## forward = TAXI_FORWARD, yaw = degrees the car is turned round the stairs' top (0 = square to them),
## top_x / top_y = DOOR.x / .y (the stairs' top in car space, before the forward shift), sill_x / sill_z = SILL.
## top_x = the landing's outer edge (LAND_OUT), top_y = its height (LAND_Y), top_z = the stairs' middle along it
## (LAND_STAIRS), land_in / land_front = LAND_IN / LAND_FRONT.
static var fit := {"forward": TAXI_FORWARD, "yaw": 0.0, "top_x": LAND_OUT, "top_y": LAND_Y, "top_z": LAND_STAIRS,
	"land_in": LAND_IN, "land_front": LAND_FRONT, "sill_x": SILL.x, "sill_z": SILL.z - TAXI_FORWARD}
const STRIP := 0.03                       # width of the light strips on the treads and the landing
const RAIL_H := 0.83                      # handrail height above the treads (owner: lower for everyone, to suit the short Old-Timers)
const STAIR_RUN := 3.1                    # horizontal length of the stairs (as long as when they ran slantwise, 2.6 across)
const AHEAD := LAND_STAIRS                # the taxi stops this far on, so the stairs run square to it (owner 2026-12-24: they slanted 34 deg)
const STAIR_STEPS := 9
const STAIR_WIDTH := 0.85
const RAIL_SIDE := STAIR_WIDTH / 2.0      # m from the middle to each handrail (every hand used to aim 4 cm inside it, owner 2026-12-26: not seen to hold it)
const NOTCH_GAP := 0.045                  # the notch in the landing the top tread lies in: wider than the stairs by this each side (the beams)
const NOTCH_DEEP := 0.015                 # ... how far below the plate's top the treads lie in it
const UNDER_DEEP := 0.025                 # ... and how much lower the one before it is by then, under the plate
const NOTCH_RIM := 0.1                    # ... and the plate goes on this far past it at the tail end
const CAR_ABOVE := 2.5                    # car centre above the passenger's feet (= Fares.HOVER)
const FOOT_LIFT := 0.04                   # the lowest tread stands this far proud of the floor (level with it, they flickered)
const FOOT_GAP := 0.7                     # from the waiting spot to the foot of the stairs
const GLIDE := 0.9                        # the taxi lines up with the stop
const EXTEND := 1.3                       # (the landing slides out first, LAND_SHARE)
const RETRACT := 1.1
const WALK_SPEED := 1.4
const TURN_TIME := 0.45                   # 3/4 turn at the door: from facing the car to facing out-and-forward
const SIT_TIME := 0.8                     # stepping along to the opening and sitting on the sill
const OPEN_TIME := 0.9                    # reaching for the car door handle and swinging it open
const CLOSE_TIME := 0.9                   # getting out: pushing it shut by its edge
const SLIDE_TIME := 1.0                   # ducking and sliding along the seat (pulling the door shut)
## Getting in from the landing (SitMoves, owner 2026-12-22), adjustable (tools/stairs_studio.gd changes them live):
## car space x out / z back: gap = standing in the opening with the back
## to the seat, sit = on the cushion's edge facing out, in = turned to face forward, still on the edge, feet = the cab
## floor spot the feet go to (floor_dy above the landing); lean = rad the back bows out sitting down; times in s;
## nose_leg_first: 1 = the leg on the nose side comes in first.
static var board_fit := {"gap_x": 1.25, "gap_z": 0.78, "sit_x": 0.52, "sit_z": 0.82,
	"in_x": 0.45, "in_z": 0.78, "feet_x": 0.55, "feet_z": 0.3, "floor_dy": 0.27, "lean": 0.55,
	"t_walk": 1.3, "t_door": 0.9, "t_gap": 0.9, "t_sit": 0.9, "t_leg1": 0.55, "t_leg2": 0.55, "t_swing": 1.2,
	"t_shut": 0.6, "t_settle": 0.8, "nose_leg_first": 1.0,
	"t_stow": 1.6, "stow_bend": 0.7, "stow_x": 1.4}
const DOOR_TIME := 0.6                    # building door sliding open or shut
const RIDE_SPEED := 1.5
const BELT_START := 0.6                    # the escalator: still until someone steps on, then up to speed ...
const COAST := 2                           # ... and coasting to a stop over this many treads once the last one is off (owner)
## Feet stand exactly on a tread's top (owner): everyone steps on as a tread comes level with them, the ride is
## a whole number of treads and the belt always stops a whole number of treads on (`_pitch` = metres per tread).
var _pitch := 0.36
var _belt_stop := 0.95                     # s, from full speed over COAST treads
const FOLLOW := 0.4                       # the couple: he walks and rides this many seconds behind her (a foot or so)
const STEP_BACK := 3                      # ... this many treads below her
const WAIT_AT := Vector2(1.45, 1.8)        # ... and waits on the landing while she gets in (car x out, z back: its tail end, out of the door's swing). Two steps down the stairs before the landing had the room (owner 2026-12-24)
const TURN2 := 0.3                        # getting out he turns to the stairs quickly, she's already on them
const DRIFT_SINK := 5.0                   # m/s: the burning wreck sinks slowly
const DRIFT_SIDE := 2.0                   # m/s of forward drift it keeps
const CRASH_FADE_AT := 4.2
const CRASH_SWAP_AT := 5.0
const CRASH_END := 5.8
const LEAVE_WAIT := 0.5                   # leaving a garage: pause, float out, settle
const LEAVE_TIME := 3.2
const LEAVE_END := 4.2
const ARRIVE_LINE_UP := 1.8               # coming home: line up in front of the garage mouth ...
const ARRIVE_BACK_IN := 3.6               # ... back in ...
const ARRIVE_END := 4.4                   # ... fade out
const ARRIVE_FRONT_X := 13.0              # where it lines up, east of the garage mouth

var car: CharacterBody3D
var state: GameState
var chase_cam: Camera3D
var overlays: Array = []                  # HUD, mirror, phone, route arrows: hidden during scenes

var busy := false

signal ask_skip(type: String)   # a scene of this type was skipped by hand: skip them every time? (menu.gd)
signal stepped_on   # boarding: the (first) passenger steps onto the stairs (lines said outside, Fares)
signal seated   # boarding: the (first) passenger has just sat down in the cab (Fares plays the hello)

var _kind := ""
var _t := 0.0
var _done: Callable
var _cam: Camera3D
var _ui: CanvasLayer
var _bars: Array[ColorRect] = []
var _fade: ColorRect
var _hidden_overlays: Array = []
var _pending: Callable                    # a scene to play straight after this one
var _chaining := false
var _leave_fade := false
var _look := Vector3.ZERO
var _length := 0.0                        # custom scenes: how long
var _frame: Callable                      # custom scenes: frame.call(t) animates everything
var _custom_cam: Camera3D

# Stairs scene
var _boarding := true
## Getting off: while this returns true the passenger stays seated (the taxi parked, the stairs out):
## Fares holds them until the talk and the goodbye are over. At most STAY_MAX; Enter skips it.
var stay_aboard := Callable()
var _held := 0.0
const STAY_MAX := 25.0
var _shirt := Color.WHITE
var _skin := Color.WHITE
var _from: Transform3D
var _to: Transform3D
var _spot: Vector3
var _foot: Vector3
var _top: Vector3                         # where the stairs end
var _stand: Vector3                       # where they stand at the car door (= _top, but for the long landing: LoadMoves.LAND)
var _sgn := 1.0                           # +1: right door, -1: left door
var _door: Node3D                         # the taxi's rear door pivot on that side (TaxiDoors)
var _drunk: TipsyBody                      # the Partier: no walk animation, every step and grab written out (_tipsy_board)
var _ride_speed := RIDE_SPEED
var _android := false                     # arms still at the sides, no handrail; only the door gets a hand
var _hand := "L"                          # the hand on the door's side: handrail and door (IK); the other holds the phone
var _ik: SkeletonModifier3D
var _ik_target: Node3D
var _ik_pole: Node3D
var _away: Vector3
var _path := PackedVector3Array()        # where the passenger walks (doorway <-> stairs)
var _alert: Label                         # red line in the upper black bar (police.gd)
var skipped := false                      # Enter cut the custom scene short (read it in its `done`)
var _gate: Dictionary = {}
var _door_shut := Vector3.ZERO
var _stairs: Node3D
var _stairs_hum: AudioStreamPlayer        # the stairs' motor (the old engine turbine sound)
var _stairs_e := 0.0
var _steps: Array[Node3D] = []
var _landing: Node3D                      # the fixed plate at the car door
var _step_at: Array[float] = []           # each step's place along the stairs (0 = door, 1 = foot)
var _scroll := 0.0                        # escalator run of the treads (0..1 of the stairs length)
var _belt_seen := false                  # stepped_on sent
var _noses: Array[StandardMaterial3D] = []
var _rails: Node3D
var _person: Node3D
var _anim := ""
var _passenger_done := false
var _times := {}
var _cam_a: Vector3
var _cam_b: Vector3
var _glide := GLIDE                       # lining up takes longer from further out
# The arguing couple (car.passenger2_look >= 0): two people use the stairs. Getting in they come out of
# the doorway side by side, she goes first and he follows a step behind (FOLLOW), waits a step down
# while she gets in, then gets in and shuts the door. Getting out she goes first and leaves it open, he
# follows a step behind and the door swings shut by itself. The helpers work on _person: _as_second() runs them on the other one.
var _couple := false
var _person2: Node3D
var _anim2 := ""
var _sign1 := 1.0
var _sign2 := -1.0
var _part2 := 1                           # the car's seated part (Car.passenger_part) that is the second one
var _ik2: SkeletonModifier3D              # the second one's door-side arm (swapped in by _as_second)
var _ik_target2: Node3D
var _ik_pole2: Node3D
var _path2 := PackedVector3Array()       # the couple's second one's walk: beside her at the doorway end
var _carry: Node3D                         # what a single passenger carries instead of the phone (PaxActing.BENCH)
## The Exec (plan: "brisk, balanced"): the case in the left hand, the coffee cup in the right, no
## handrail; the car door is powered (pops open by itself); the case hand puts the case on the seat
## and pulls the door shut. Getting out: the door opens by itself, swings shut by itself.
var _brisk := false
var _cup: Node3D
var _cup_hand: BoneAttachment3D
var _cup_mid: BoneAttachment3D
var _carry_hand: BoneAttachment3D          # ... hanging from this wrist
var _carry_kind := ""
var _carry_from := Transform3D()           # where it was when it started moving (hand <-> bench)
var _carry_moving := false
var _tourist_look := Vector2.ZERO
var _snapped := false
var _tourist: Tourist.Carry                # the Tourist's camera arm
var _selfie: SelfieHold.Carry               # the Streamer's selfie stick (in the hand away from the car door)
var _selfie_talk := 0.0                     # 0..1 talking to the camera (head beats, the free hand gesturing)
const SELFIE_RIDE := 1.2                    # m/s down: the Streamer turns right round once on the way, to show the chat the view (owner 2026-12-25: on the
										# stairs, not on the landing first: it saves 5 s); a little slower, for the turn
const POWER_LEAD := 1.7                     # the Exec's door starts opening that many s before they step off the stairs ...
const POWER_OPEN := 1.1                     # ... and takes that long
const PANO_TURN := 1.6                      # rad the body swings out from the car and back
var _bench_at := Transform3D.IDENTITY
var _sitter: SitMoves                      # getting in and out from the landing on their own feet (SitMoves), every type
var _sitter2: SitMoves                     # ... the couple's second one
var _sit_from := 0.0                       # scene time these moves take over (_sitter), _sit_from2 the second one's
var _sit_from2 := 0.0
var _packer: LoadMoves                     # the Tourist with the backpack, the Shady with the sports bag at the car door
const CARRY_MOVE := 0.45                   # seconds: into the car onto the bench / off it into the hand
## The VIP (plan: "the women's handbag in the arm's crook, the men's slim clutch"): no phone on the stairs;
## her handbag (SwingBag) hangs over the forearm and swings, his clutch is in the hand; it goes onto the
## lap as they sit down (and off it as they stand up), the arm coming down with it.
var _carry_elbow: BoneAttachment3D         # her bag arm's elbow (the bag hangs just past it)
var _carry_t := -1.0                       # the last frame's time (the bag's swinging)
var _clutch_frames := 0                    # frames his clutch has been in the hand (glued from the 3rd)
var _clutch_local := Transform3D()         # its place in the wrist's frame once glued
var _walk_speed := WALK_SPEED               # (the Elder: ElderBody.SPEED)
var _stick: ElderBody.Stick                 # the Elder with their stick
var _stick_at := Vector3.INF               # the person's place last frame
var _vip_hold := 1.0                       # how much of the carrying arm's hold shows (0 = resting on the lap)
## Review renders (`--cut-cam-close`): the stairs camera follows the passenger close up on the carrying side.
## `--cut-cam-door`: from in front of the open car door, outside it (does anybody poke through?).
static var DOOR_CAM := OS.get_cmdline_user_args().has("--cut-cam-door")
## `--cut-cam-tail`: into the open doorway from the taxi's tail (getting in and out of the seat, the open door out of the way).
static var TAIL_CAM := OS.get_cmdline_user_args().has("--cut-cam-tail")
static var CLOSE_CAM := OS.get_cmdline_user_args().has("--cut-cam-close")
## `--cut-cam-rail`: the hand on the handrail close up (`--cut-cam-second`: the couple's second).
static var RAIL_CAM := OS.get_cmdline_user_args().has("--cut-cam-rail")
## `--cut-cam-follow`: from where the usual camera is, but close to the passenger.
static var FOLLOW_CAM := OS.get_cmdline_user_args().has("--cut-cam-follow")
const CROOK_ALONG := 0.3                   # share of the forearm from the elbow where her bag's handle hangs
const CLUTCH_GRIP := 0.05                   # m below the wrist where his clutch's top edge is held

# Station landing (dock) scene
var _dock_in := 2.0                       # gliding down onto the pad
var _dock_end := 0.0
var _dock_off: Transform3D                 # where it hovers after taking off
var _dock_c1: Vector3                      # Bezier handles of the glide in
var _dock_c2: Vector3
var _serve: Callable                       # the station's service, if the player picks it
var _served := false                       # touched down
var _dock_can := true                      # the service is on offer (money, tank not full, ...)
var _dock_choice := -1                     # -1 waiting on the pad, 0 flying on, 1 served
var _prompt: Label                         # subtitles in the bottom bar (custom scenes: the police)
var _prompt_box: PanelContainer            # ... in the cab scenes' compact strip (RideTalk's look)
var _dock_card: Control                    # the choice on the pad (HudKit.choice_card)
var _stay := DOCK_STAY                     # seconds on the pad after the choice (dock_hold)
var _act: StationAct                       # what the driver does there, out of the taxi (dock_act)
var _dock_fade := false                    # fade to black and back while on the pad (the pod hotel)
var _at_black: Callable                    # ... run once the screen is black (the night passes)

# Crash scene
var _vel := Vector3.ZERO
var _spin_axis := Vector3.RIGHT
var _drift := Vector3.ZERO
var _landed := false
var _swapped := false
var _burning: Array[Node] = []
var _gate_heard := 0.0                    # the building door's and the head knock's sounds: done up to this moment
var _door_open := false                   # door sounds: open when it starts to swing, shut when it closes
var _door_prev := 0.0
var _door_now := 0.0
var _fire_sound: AudioStreamPlayer
var _fire_light: OmniLight3D

static var _soft: Texture2D


const CUT_HINT_PAD := 28.0   # px of the skip hint from the screen's right and bottom edges


var _side := Vector3.ZERO   # the stop's side (from the stop towards the car)
var _yaw0 := 0.0             # the car's yaw square to the stairs


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.fov = 50.0
	_cam.near = 0.1
	_cam.far = 4000.0
	_cam.cull_mask = 0xFFFFF & ~CarFx.LAYER_DRIVER
	add_child(_cam)
	_ui = CanvasLayer.new()
	_ui.layer = 6
	_ui.visible = false
	add_child(_ui)
	for i in 2:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(bar)
		_bars.append(bar)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_fade)
	var skip := Label.new()
	skip.text = "CUT_SKIP"
	skip.add_theme_font_size_override("font_size", 16)
	skip.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	# Right-aligned and growing to the left, so a longer text (or another font) never runs off the edge;
	# CUT_HINT_PAD from the right and bottom (owner, 2026-12-21: it was cut off and sat too low).
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip.anchor_left = 1.0
	skip.anchor_right = 1.0
	skip.anchor_top = 1.0
	skip.anchor_bottom = 1.0
	skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	skip.offset_right = -CUT_HINT_PAD
	skip.offset_bottom = -CUT_HINT_PAD
	_bars[1].add_child(skip)
	# The same compact strip as the passengers' subtitles in the cab close-ups (owner, 2026-12-21: the police
	# captions were a different, wider style), placed like them in the lower bar (RideTalk BAR_PAD).
	_prompt_box = HudKit.panel(Color(0.02, 0.03, 0.05, 0.82), Color(1, 1, 1, 0.12), 1, 10.0)
	_prompt_box.custom_minimum_size.x = RideTalk.STRIP_W
	_prompt_box.visible = false
	_ui.add_child(_prompt_box)
	_prompt = HudKit.label(19, HudKit.INFO, HudKit.vbox(2, _prompt_box))
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.custom_minimum_size.x = RideTalk.STRIP_W - 24.0
	_alert = Label.new()
	_alert.add_theme_font_size_override("font_size", 24)
	_alert.add_theme_color_override("font_color", HudKit.DANGER)
	_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_alert.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bars[0].add_child(_alert)
	var over := CanvasLayer.new()
	over.layer = 7
	add_child(over)
	_veil = ColorRect.new()
	_veil.color = Color(0, 0, 0, 0)
	_veil.visible = false
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.add_child(_veil)


# ---------------------------------------------------------------- stairs

## Boarding (`boarding` true) or alighting at a stop. `spot`: where the passenger stands (feet, world).
## `side`: horizontal direction from the spot towards where the taxi should hover.
## `gate` (building stops): {door, slide, inside} from Fares; the passenger uses that doorway.
func play_stairs(boarding: bool, spot: Vector3, side: Vector3, shirt: Color, skin: Color, done: Callable,
		gate := {}) -> void:
	_begin("stairs", done, "board")
	_boarding = boarding
	_held = 0.0
	if boarding:
		stay_aboard = Callable()
	_door_open = false   # a skipped scene can leave these mid-swing
	_gate_heard = 0.0
	_door_prev = 0.0
	_door_now = 0.0
	_passenger_done = false
	_belt_seen = false
	_shirt = shirt
	_skin = skin
	side = Vector3(side.x, 0, side.z).normalized()
	_spot = spot
	_foot = spot + side * FOOT_GAP + Vector3.UP * FOOT_LIFT
	_away = spot - side * 0.8
	_side = side
	# The door facing the stop: right door (car's right = -side) or left door, whichever needs less turning.
	var yaw_right := atan2(side.z, -side.x)
	var yaw_left := atan2(-side.z, side.x)
	var cur := car.rotation.y
	var use_right := absf(wrapf(yaw_right - cur, -PI, PI)) <= absf(wrapf(yaw_left - cur, -PI, PI))
	if Models.ENABLED and int(car.get("passenger2_look")) >= 0:
		# The couple: she sits on the left and goes first, in and out (owner). So they get in by the right door (she
		# slides on across) and out by the left one (she is next to it): nobody climbs over the other.
		use_right = boarding
	for arg in OS.get_cmdline_user_args():   # (tests: `--cut-side=r|l`, the taxi's side they use, whichever way it came)
		if arg.begins_with("--cut-side="):
			use_right = arg.ends_with("r")
	_from = car.global_transform
	_yaw0 = yaw_right if use_right else yaw_left
	_sgn = 1.0 if use_right else -1.0
	_place_taxi()
	var centre := _to.origin
	var doors: Array = car.get("doors")
	_door = doors[0 if use_right else 1] if doors.size() == 2 else null
	_times = {}
	_free_moves()
	var tipsy := Models.ENABLED and str(car.get("passenger_type")) == "PARTIER"
	_ride_speed = TIPSY_RIDE if tipsy else PackMoves.RIDE if not boarding and str(car.get("passenger_type")) == "TOURIST" \
		else SELFIE_RIDE if not boarding and str(car.get("passenger_type")) == "STREAMER" else RIDE_SPEED
	_build_stairs()

	# The couple: the man (the fare's look) sits on the right, the woman (passenger2_look) on the left.
	var look1 := Models.pick_for(shirt)
	var look2 := int(car.get("passenger2_look"))
	_couple = Models.ENABLED and look2 >= 0
	_sign1 = 1.0
	_sign2 = -1.0
	_part2 = 1
	if _couple:
		# Ladies first, in and out (owner): she goes first, he follows a step behind.
		var man_first := false
		if not man_first:
			var l := look1
			look1 = look2
			look2 = l
			_sign1 = -1.0
			_sign2 = 1.0
			_part2 = 0
		_person2 = Models.person(look2, "Idle")
		add_child(_person2)
		Soles.keep(_person2)
		_anim2 = "Idle"
		_person2.visible = boarding
	if Models.ENABLED:
		_person = Models.person(look1, "Idle")
		_person.add_child(Talker.new(_person, "pax"))   # (the VIP says one on the stairs)
	else:
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.3
		capsule.height = 1.7
		var mi := MeshInstance3D.new()
		mi.mesh = capsule
		mi.position.y = 0.85
		_person = Node3D.new()
		_person.add_child(mi)
	add_child(_person)
	Soles.keep(_person)
	_anim = "Idle"
	_ik = null
	_ik2 = null
	if Models.ENABLED:
		# Phone glowing in one palm (eyes on it while walking and riding); the hand on the car door's
		# side is free for the handrail and the door, placed there by arm IK (Models.arm_ik).
		_hand = "R" if _sgn > 0.0 else "L"
		_brisk = not _couple and str(car.get("passenger_type")) == "EXEC"
		_android = not _couple and str(car.get("passenger_type")) == "ANDROID"
		if _brisk:
			_hand = "L"   # the case hand (the seated pose too: case left, cup right)
		if tipsy:   # (empty-handed: both are needed)
			_make_drunk()
		var kit := _equip(_person) if not tipsy else {"ik": null, "target": null, "pole": null}
		_ik = kit.ik
		_ik_target = kit.target
		_ik_pole = kit.pole
		_anim = "pose"   # hold() froze the neutral frame; the next _play() starts the animation
		if _couple:
			kit = _equip(_person2)
			_ik2 = kit.ik
			_ik_target2 = kit.target
			_ik_pole2 = kit.pole
			_give_shoulder_bag()
			_anim2 = "pose"
	# Walks: out of the building's doorway (if any) to the stairs, or from the stairs back in.
	_gate = gate
	if not gate.is_empty():
		_door_shut = (gate.door as Node3D).global_position
		var inside: Vector3 = gate.inside
		_path = PackedVector3Array([inside, _spot, _foot]) if boarding else PackedVector3Array([_foot, _spot, inside])
	else:
		_path = PackedVector3Array([_spot, _foot]) if boarding else PackedVector3Array([_foot, _away])
	_path2 = _path.duplicate()
	if _couple:   # standing side by side at the doorway end, single file on the way to the stairs
		var lat := (gate.slide as Vector3).normalized() if not gate.is_empty() \
			else Vector3.UP.cross(_foot - _spot).normalized()
		var mid := 0.23 if not gate.is_empty() else 0.0   # (in a doorway, 1.4 m wide, the pair is centred)
		_path[0 if boarding else _path.size() - 1] -= lat * mid
		_path2[0 if boarding else _path2.size() - 1] += lat * (0.5 - mid)
	if boarding:
		_person.global_position = _path[0]
		_face(_path[1] - _path[0])
		if _couple:
			_person2.global_position = _path2[0]
			_person2.rotation.y = _person.rotation.y
	else:
		_person.visible = false

	_walk_speed = ElderBody.SPEED if not _couple and str(car.get("passenger_type")) == "ELDER" else WALK_SPEED
	var walk := maxf(_path_length() / _walk_speed, 0.4)
	# On the stairs people move with the treads (_belt): the first one's ride includes the start-up, and the
	# couple's boarding the slowing down too (it stops as she reaches the door, with him still on it).
	var ride := _top.distance_to(_foot) / _ride_speed + BELT_START / 2.0
	var up_to_speed := func(treads: int) -> float: return treads * _pitch / _ride_speed + BELT_START / 2.0   # s
	_glide = clampf(car.global_position.distance_to(centre) / 7.0, GLIDE, 2.4)   # from further out: a longer glide
	var t := _glide + EXTEND
	# Getting in: walk out looking at the phone, ride up with a hand on the handrail, open the car
	# door by its handle, turn 3/4 round (back to the seat, facing out and forward), step up and sit
	# on the sill, duck and slide in sideways while swinging round to face forward, pulling the door
	# shut by its edge on the way.
	# Getting out: push the door open while sliding out, stand up with a hand on the door's edge, push
	# it shut, turn to the stairs, ride down (hand on the rail) and walk away.
	if boarding:
		_times = {"walk": t, "ride": t + walk}
		_times.open = _times.ride + ride
		# (the couple: on until it has carried him up too, STEP_BACK treads later)
		_times.belt_stop = float(_times.open) + (STEP_BACK * _pitch / _ride_speed - _belt_stop / 2.0 if _couple else 0.0)
		_times.turn = _times.open + OPEN_TIME
		_times.sit = _times.turn + 0.15   # (the turn happens while the door swings open: owner)
		_times.slide = _times.sit + SIT_TIME
		_times.inside = _times.slide + SLIDE_TIME
		_times.retract = _times.inside + 0.1
		_times.end = _times.retract + RETRACT + 0.2
		_times.door_open = t - DOOR_TIME           # open by the time they start walking
		_times.door_close = t + 1.4 * WALK_SPEED / _walk_speed + (FOLLOW + 0.9 if _couple else 0.0)   # shut behind them
		if _walk_speed < WALK_SPEED:   # (the Elder takes longer to clear the doorway, and the stoop trails behind the feet)
			_times.door_close += 0.3
		if _couple:   # he walks and rides a step behind her, waits on the landing while she gets in (she
			# leaves the door open), gets in as she slides across and pulls the door shut.
			var len2 := 0.0
			for i in _path2.size() - 1:
				len2 += _path2[i].distance_to(_path2[i + 1])
			_times.walk2_len = maxf(len2 / WALK_SPEED, 0.4)
			# (steps on when the treads have carried her STEP_BACK up)
			_times.ride2 = _times.ride + up_to_speed.call(STEP_BACK)
			_times.walk2 = float(_times.ride2) - float(_times.walk2_len)
			_times.turn2 = _times.slide
			_times.sit2 = _times.turn2 + TURN_TIME
			_times.slide2 = _times.sit2 + SIT_TIME
			_times.inside2 = _times.slide2 + SLIDE_TIME
			_times.retract = _times.inside2 + 0.1
			_times.end = _times.retract + RETRACT + 0.2
	else:
		_times = {"slide": t}
		_times.stand = _times.slide + SLIDE_TIME
		_times.close = _times.stand + SIT_TIME
		_times.turn = _times.close + (0.0 if _couple else CLOSE_TIME)   # she leaves it open for him
		_times.ride = _times.turn + TURN_TIME
		_times.walk = _times.ride + ride
		_times.belt_stop = _times.walk
		_times.retract = _times.walk + _belt_stop + 0.1
		_times.end = maxf(_times.walk + walk, _times.retract + RETRACT) + 0.3
		_times.door_open = _times.walk                  # opens as they head for it
		_times.door_close = _times.walk + walk + 0.1    # shuts once they're in
		if _couple:   # he slides across right behind her, stands up as she turns to the stairs, follows
			# a step behind all the way, and the door swings shut by itself once he's off.
			var len2 := 0.0
			for i in _path2.size() - 1:
				len2 += _path2[i].distance_to(_path2[i + 1])
			var walk2 := 0.0
			_times.slide2 = _times.stand + SIT_TIME * 0.6   # waits until she's up off the sill (owner, 2026-12-20)
			_times.stand2 = _times.slide2 + SLIDE_TIME
			_times.turn2 = _times.stand2 + SIT_TIME
			# ... onto the next tread that comes out at the top.
			var gone := ceilf((_times.turn2 + TURN2 - _times.ride - BELT_START / 2.0) * _ride_speed / _pitch)
			_times.ride2 = _times.ride + up_to_speed.call(maxi(int(gone), COAST))
			_times.walk2 = _times.ride2 + ride - BELT_START / 2.0   # (the treads are up to speed by then)
			_times.belt_stop = _times.walk2
			# Arrives FOLLOW after her, but never faster than a brisk walk.
			_times.walk2_len = maxf(_times.walk + walk + FOLLOW - _times.walk2, len2 / (WALK_SPEED * 1.6))
			walk2 = float(_times.walk2_len)
			_times.retract = _times.walk2 + _belt_stop + 0.1
			_times.end = maxf(_times.walk2 + walk2, _times.retract + RETRACT) + 0.3
			_times.door_close = _times.walk2 + walk2 + 0.1
		if not gate.is_empty():
			_times.end = maxf(_times.end, _times.door_close + DOOR_TIME + 0.2)
	_parked(func() -> void:
		if _drunk:
			_tipsy_times(t, ride)
		elif _tourist or _carry_kind == "bag":
			_pack_times()
		elif _couple:
			_couple_times(ride, walk)
		elif Models.ENABLED:
			_sit_times())

	# Camera off the taxi's nose or tail (whichever has a clear view), a little out from the stop;
	# it keeps the taxi door, the stairs and the building's doorway in view.
	# (from the middle of the landing, between the stairs' top and the car door)
	_look = _top.lerp(_stand, 0.5).lerp(_spot if gate.is_empty() else _spot.lerp(gate.inside as Vector3, 0.5), 0.4) + Vector3.UP * 1.1
	var fwd := -_to.basis.z
	# (ahead of the nose by preference, between the car and the stop, looking back along the car's side: the landing runs back from the door, so from behind the tail hid it;
	# owner 2026-12-22: they walk in towards the nose, as in the reference, seen from the side ahead)
	var a := _free(_look, _look + fwd * 5.5 - side * 0.2 + Vector3.UP * 1.6)
	var b := _free(_look, _look - fwd * 5.5 - side * 0.2 + Vector3.UP * 1.6)
	_cam_a = a if a.distance_to(_look) >= 0.8 * b.distance_to(_look) else b
	_cam_b = _look + (_cam_a - _look) * 0.82
	_place_cam(_cam_a)


func _stairs_frame() -> void:
	var g := _ease(clampf(_t / _glide, 0.0, 1.0))
	car.global_transform = _from.interpolate_with(_to, g)
	var body: Node3D = car.call("body")
	body.transform = body.transform.interpolate_with(Transform3D.IDENTITY, g)
	var e := clampf((_t - _glide) / EXTEND, 0.0, 1.0) - clampf((_t - float(_times.retract)) / RETRACT, 0.0, 1.0)
	_extend_stairs(_ease(clampf(e, 0.0, 1.0)))
	_update_door()
	if _drunk:
		if _boarding:
			_tipsy_board()
		else:
			_tipsy_alight()
	elif _packer and _t >= float(_times.open if _boarding else _times.slide):
		_pack_frame()
	elif _couple:
		_couple_frame()
	elif _boarding:
		if _sitter and _t >= _sit_from and not _passenger_done:
			_sit_step(_sitter, _t >= float(_times.inside))
		else:
			_board_person()
	elif _sitter and _t < (_sitter.till if _selfie else float(_times.ride)):   # (the Streamer: turning round all the way down)
		_sit_out_step()
	else:
		if _sitter:
			_sit_done(_sitter)
		_alight_person()
	if _tourist:
		_tourist_frame(get_process_delta_time())
	if _selfie:
		_selfie_frame(get_process_delta_time())
	if not _couple:
		_carry_frame()
	elif _shoulder:
		_shoulder_frame()
	_place_cam(_cam_a.lerp(_cam_b, smoothstep(0.0, float(_times.end), _t)))
	if _t >= float(_times.end):
		_end_scene()


func _board_person() -> void:
	if _t >= float(_times.open):
		pass   # (in: _sit_step)
	elif _t >= float(_times.ride):
		# Electric stairs: they stand still, feet together, hand on the moving handrail.
		_hold_pose(0.0, 0.0, 1.0)
		if not _belt_seen:
			_belt_seen = true
			stepped_on.emit()
		var u := _ridden("ride")
		_person.global_position = _foot.lerp(_top, u)
		_face(_top - _foot)
		var grip := _rail_grip()
		_person.set_meta("rail_top", _rail_hold())   # (per person: the couple's second may ride while the first opens)
		if _brisk:   # the Exec's door opens for them on their way up: they walk straight in (owner 2026-12-24)
			_car_door(SitMoves.WIDE * _ease(clampf((_t - float(_times.open) + POWER_LEAD) / POWER_OPEN, 0.0, 1.0)))
		_arms(1.0, 0.0 if _brisk or _android else _ease(clampf(u / 0.15, 0.0, 1.0)) * (1.0 - _ease(clampf((u - 0.84) / 0.16, 0.0, 1.0))), grip)   # (off the rail before the top: still on it, the arm jumped to the moves' in one frame)
	elif _t >= float(_times.walk):
		_play("Walk")
		_anim_speed(_walk_speed / WALK_SPEED)
		_walk(_phase("walk", float(_times.ride) - float(_times.walk)))
		_arms(1.0)
	else:
		_arms(1.0)


## Runs `f` with the couple's second person as _person (and their own animation and seat).
func _as_second(f: Callable) -> void:
	var p := _person
	var a := _anim
	var kit := [_ik, _ik_target, _ik_pole]
	var path := _path
	_path = _path2
	_person = _person2
	_anim = _anim2
	_ik = _ik2
	_ik_target = _ik_target2
	_ik_pole = _ik_pole2
	f.call()
	_anim2 = _anim
	_person = p
	_anim = a
	_ik = kit[0]
	_ik_target = kit[1]
	_ik_pole = kit[2]
	_path = path


## The walk cycle's playback speed (so the feet keep up with how fast they move).
func _anim_speed(k: float) -> void:
	var ap := _person.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		ap.speed_scale = k


## The couple's second one getting in (run through _as_second): a step behind her out of the doorway and
## up the stairs, waits on the landing while she gets in (_second_in), then gets in and pulls the door shut.
func _board_second() -> void:
	if _t >= _sit_from2:
		pass   # (_second_in)
	elif _t >= float(_times.ride2):
		_hold_pose(0.0, 0.0, 1.0)
		var u := _ridden("ride2")   # (the treads stop as he gets to the top)
		_person.global_position = _foot.lerp(_top, u)
		_face(_top - _foot)
		_arms(1.0, _ease(clampf(u / 0.15, 0.0, 1.0)) * (1.0 - _ease(clampf((u - 0.9) / 0.1, 0.0, 1.0))), _rail_grip())
	elif _t >= float(_times.walk2):
		_play("Walk")
		_walk(_phase("walk2", float(_times.walk2_len)))
		_arms(1.0)
	else:
		_arms(1.0)


## The couple's second one getting out (run through _as_second): slides across right behind her, stands
## up as she turns to the stairs, shuts the door while she rides down, and follows her.
func _alight_second() -> void:
	if _t < float(_times.ride2):
		pass   # (_sitter2)
	elif _t < float(_times.walk2):
		_hold_pose(0.0, 0.0, 1.0)
		var u := _ridden("ride2")
		_person.global_position = _top.lerp(_foot, u)
		_face(_foot - _top)
		_arms(1.0, _ease(clampf(u / 0.15, 0.0, 1.0)) * (1.0 - _ease(clampf((u - 0.9) / 0.1, 0.0, 1.0))), _rail_grip())
	else:
		var u := _phase("walk2", float(_times.walk2_len))
		_play("Walk" if u < 1.0 else "Idle")
		_anim_speed(clampf(_path_length() / float(_times.walk2_len) / WALK_SPEED, 1.0, 1.6) if u < 1.0 else 1.0)
		_walk(u)
		_arms(1.0)
		if not _gate.is_empty() and u >= 1.0:
			_person.visible = false   # gone into the light in the doorway


func _alight_person() -> void:
	if _t < float(_times.ride):
		pass   # (out of the car: _sit_out_step)
	elif _t < float(_times.walk):
		_hold_pose(0.0, 0.0, 1.0)
		var u := _ridden("ride")
		_person.global_position = _top.lerp(_foot, u)
		_face(_foot - _top)
		_arms(1.0, 0.0 if _brisk or _android else _ease(clampf(u / 0.15, 0.0, 1.0)) * (1.0 - _ease(clampf((u - 0.9) / 0.1, 0.0, 1.0))), _rail_grip())
	else:
		var u := _phase("walk", maxf(_path_length() / _walk_speed, 0.4))
		_play("Walk" if u < 1.0 else "Idle")
		_anim_speed(_walk_speed / WALK_SPEED)
		_walk(u)
		_arms(1.0)
		if not _gate.is_empty() and u >= 1.0:
			_person.visible = false   # gone into the light in the doorway


## The Partier (TipsyBody has what they do): getting in, up to the turn at the open door, on their own feet; then
## the same way onto the seat as everybody, dropping onto the sill.
const TIPSY_RIDE := 1.0      # m/s: gentler stairs (they need the time)
const TIPSY_WAIT := 1.0      # getting out: nothing happens
const DOOR_TH := 120.0       # the Partier and the ones with a bag: the heading (_heading) they go on to sit down from, and stand
							 # in getting out before they see to the door
## Getting in and out on their own feet (SitMoves): one frame of it. `over` = they're in: the seated passenger takes over.
func _sit_step(m: SitMoves, over := false) -> void:
	if over:
		_sit_done(m)
		_car_door(0.0)
		_person.visible = false
		_seat_passenger()
		return
	_sit_arms(m)
	_car_door(m.value("door", _t))   # (first: a hand on it goes where it is now, not where it was a frame ago)
	m.frame(_t)


func _sit_out_step() -> void:
	if _t < float(_times.slide):
		return
	if not _passenger_done:
		_seat_passenger()
		_person.visible = true
	_sit_step(_sitter)


## The moves are done with this person: their arms and legs go back to the ordinary poses.
func _sit_done(m: SitMoves) -> void:
	if m.done:
		return
	m.done = true
	m.mute()
	m.person.scale = Vector3.ONE * Models.size_of(m.person)
	if m.person == _person and _stick:
		_stick.own_feet = true
		_stick.forget()
	if m.ik:
		m.ik.active = true
	_anim = "pose"


## Which arm belongs to what they carry, and how much of the carrying poses (Models.hold) is left on them.
func _sit_arms(m: SitMoves) -> void:
	var fade := 1.0 - _ease(clampf((_t - m.from) / 0.4, 0.0, 1.0)) if _boarding else _ease(clampf((_t - m.till + 0.5) / 0.5, 0.0, 1.0))
	if _boarding and _shoulder and m.person == _shoulder_of and fade > 0.0:   # (off her bag's strap over a moment: it jumped)
		m.ik.influence = fade
		_ik_target.global_position = _strap_grip()
	elif m.ik and m.ik.active:   # (the rail arm's IK is off once the moves have the arms; its influence at 0 left it on in the studio)
		m.ik.influence = 0.0
		m.ik.active = false
	Models.hold_weight(m.person, "look", 0.0 if not _boarding else fade)
	if _couple:   # (a phone in the hand away from the door; her other hand leaves the bag's strap)
		m.own_arm.F = 0.0
		Models.hold_weight(m.person, "phone", 1.0)
		if _shoulder and m.person == _shoulder_of:
			_strap_hand(fade if _boarding else _ease(clampf((_t - m.aboard - RAIL_AFTER) / RAIL_TAKE, 0.0, 1.0)))
		return
	match _carry_kind:
		"handbag", "clutch":
			_vip_hold = 1.0 - _lap_u()
			m.own_arm.F = 1.0 - _vip_hold
			Models.hold_weight(m.person, "phone", _vip_hold)
		"stick":
			m.own_arm.F = _lap_u()
		"selfie":
			m.own_arm.F = 0.0
		"briefcase":
			m.own_arm[_case_side(true)] = 0.0   # (the cup)
			Models.hold_weight(m.person, "phone", 1.0)
			Models.hold_weight(m.person, "carry", fade)
		"backpack", "bag":
			m.own_arm.F = 1.0 if _boarding else 0.0
			Models.hold_weight(m.person, "phone", 0.0)
		_:
			Models.hold_weight(m.person, "phone", fade)


## The Exec's hands: "N" or "F" of the case hand (`cup`: of the other).
func _case_side(cup := false) -> String:
	var n := "R" if _sgn > 0.0 else "L"
	return "N" if (n == _hand) != cup else "F"


## 0..1: what lies on their lap (or stands between the knees) seated is there.
func _lap_u() -> float:
	if _sitter.done:
		return 0.0
	if _boarding:
		return _ease(clampf((_t - _sitter.down - 0.8) / 0.6, 0.0, 1.0))
	return 1.0 - _ease(clampf((_t - _sitter.down - 0.1) / 0.6, 0.0, 1.0))


## The last scene's moves go. Their grips are functions that hold the moves themselves, so without let_go() every ride
## left its set in memory (owner 2026-12-24: "31 ObjectDB instances were leaked at exit").
func _free_moves() -> void:
	for m: TipsyBody in [_drunk, _sitter, _sitter2, _packer]:
		if m:
			m.let_go()
	_drunk = null
	_sitter = null
	_sitter2 = null
	_packer = null


func _exit_tree() -> void:
	_free_moves()


## The stairs studio changed board_fit: the moves are written again (same person, same start).
func rescore() -> void:
	if not _sitter or _couple or _packer or _drunk:
		return
	_sitter.drop()
	_parked(_sit_times)


## The moves for person `p`, whose seat is on side `seat_sign` of the car (+1 = its right).
func _make_sitter(p: Node3D, seat_sign: float, ik: SkeletonModifier3D) -> SitMoves:
	var m := SitMoves.new(p, "R" if _sgn > 0.0 else "L")
	m.ik = ik
	m.fit = board_fit
	if _low() > 0.0:
		m.fit = board_fit.duplicate()
		m.fit.floor_dy = float(board_fit.floor_dy) - _low()   # (the cab floor is that much nearer the landing)
	m.to_taxi = _to.basis * Vector3(-_sgn, 0.0, 0.0)
	m.to_front = _forward()
	m.stairs = 0.0
	var base := _to * Vector3(0.0, _land_y(), 0.0)
	m.origin = func(_tt: float) -> Vector3: return base
	m.land_y = _land_y()
	m.cushion_y = -0.1 - TaxiInterior.BENCH_DROP
	var consts: Dictionary = car.get_script().get_script_constant_map()
	var spot: Vector3 = consts.PASSENGER_SEAT if _couple else car.seat_for(str(car.get("passenger_type")))
	m.seat = Vector3(spot.x * seat_sign * _sgn, spot.y, spot.z)
	m.seat_size = float(consts.PASSENGER_SCALE) * Models.size_of(p)
	if p.has_meta("leg_cut"):   # (shorter legs: seated the hips are where everybody's are, Models.pose)
		m.seat.y += float((p.get_meta("leg_cut") as Array)[0]) * m.seat_size
	if str(car.get("passenger_type")) == "ELDER":
		m.pace = ELDER_PACE
		m.tread = ELDER_PACE
		m.stoop = 0.25
	elif _brisk:
		m.pace = 0.9
	m.to_car = func(w: Vector3) -> Vector3: return (_to.affine_inverse() * w) * Vector3(_sgn, 1.0, 1.0)
	m.with_door = func(amount: float, what: Callable) -> Variant:
		if not _door:
			return what.call()
		var was := _door.transform
		TaxiDoors.open(_door, amount)
		var r: Variant = what.call()
		_door.transform = was
		return r
	var on_car := func(v: Vector3) -> Vector3: return _to * (v * Vector3(_sgn, 1.0, 1.0))
	m.grips = {
		"handle": func() -> Array: return _handle_grip(m),
		"inner": func() -> Array: return [_inner_grip(), m.to_front, -m.to_taxi, "fist"],
		"edge": _door_edge.bind(m),
		"bench": func() -> Array: return [on_car.call(Vector3(0.98, 0.05, 0.62)), m.to_taxi + Vector3.DOWN * 0.3, m.to_front, "fist"],   # (into the doorway, then a toss onto the bench)
		"box": func() -> Array: return [_bench_spot() + Vector3.UP * PaxProps.carry_top(_carry_kind) * m.seat_size, m.to_front + Vector3.DOWN * 0.6, Vector3.DOWN, "fist"],
	}
	for w: String in ["N", "F"]:
		m.grips["lap" + w] = m.on_thigh.bind(w, 0.6)
		m.grips["knee" + w] = m.on_thigh.bind(w, 0.86)
		m.grips["lift" + w] = m.lifted.bind(w)
		m.grips["aside" + w] = m.aside.bind(w)
	return m


const ELDER_PACE := 1.25     # the Old-Timers take their time
func _handle_grip(m: TipsyBody) -> Array:
	var y := m.land_y + m.waist
	if not _door:
		return [_top, m.to_taxi, m.to_front, "fist"]
	var at := TaxiDoors.grip(_door, y, 0.0, 0.0)   # (its own ways: the hand turns with the door)
	return [TaxiDoors.grip(_door, y, _door_skin(y) + ON_SKIN, 0.05), TaxiDoors.grip(_door, y, -1.0, 0.0) - at, TaxiDoors.grip(_door, y, 0.0, 1.0) - at, "fist"]


const ON_SKIN := 0.025       # m from the knuckles' middle to what the hand is on

## How far out the Skyfare taxi's rear door is at height `y`, from its hinge line, measured on the model (owner 2026-12-24: the hand
## was in the air, 20 cm off: this was still the old car's): upright up to the belt line, the window above stands 11 cm further in and leans.
func _door_skin(y: float) -> float:
	return 0.02 if y < -0.07 else -0.11 - 0.17 * y


func _car_spot(w: Vector3) -> Vector2:
	var p := (_to.affine_inverse() * w) * Vector3(_sgn, 1.0, 1.0)
	return Vector2(p.x, p.z)


## The heading (TipsyBody's degrees: 0 = at the car, + by way of its front) of a horizontal direction.
func _heading(d: Vector3) -> float:
	return rad_to_deg(atan2(d.dot(_forward()), d.dot(_to.basis * Vector3(-_sgn, 0.0, 0.0))))


## Everybody but the couple, the Partier, the Tourist and the Shady: the whole of it at the car door is SitMoves'.
func _sit_times() -> void:
	_sitter = _make_sitter(_person, 1.0, _ik)
	if _carry_kind == "toolbox" and _carry_hand:
		_sitter.stow = "F" if _sitter.side_of("F") == _carry_hand.bone_name.get_extension() else "N"
	elif _carry_kind == "briefcase":
		_sitter.stow = _case_side()
	var busy: Array = []
	if _carry_kind in ["handbag", "clutch", "stick", "selfie"]:
		busy = ["F"]
	elif _carry_kind == "briefcase":
		busy = [_case_side(true)]
	if _boarding:
		_sit_from = float(_times.open)
		_sitter.sit_in(_sit_from, _car_spot(_top), _heading(_top - _foot),
			{"door": "open", "door_now": SitMoves.WIDE, "shut": "power"} if _brisk else {})
		_sitter.till = _sit_from + _sitter.length
		_sitter.from = _sit_from
		_sitter.ready(_sit_from)
		_times.turn = _sitter.in_gap
		_times.sit = _sitter.down
		_times.slide = _sitter.down + 1.0
		_times.inside = _sitter.till
		_times.retract = _times.inside + 0.1
		_times.end = _times.retract + RETRACT + 0.2
		return
	_sit_from = float(_times.slide)
	var how := {"door": "power" if _brisk else "push", "busy": busy}
	if _brisk:   # (walks off, the door shuts behind them)
		how.then = "past"
	if _selfie:
		how.look = float(_times.walk) - float(_times.ride)
		var base: Vector3 = _sitter.origin.call(0.0)
		_sitter.origin = func(t: float) -> Vector3: return base + (_foot - _top) \
			* clampf((_belt(t) - _belt(float(_times.ride))) / maxf(_top.distance_to(_foot), 0.1), 0.0, 1.0)
	_sitter.sit_out(_sit_from, _car_spot(_top), fposmod(_heading(_foot - _top), 360.0), how)
	_sitter.from = _sit_from
	_sitter.till = _sit_from + _sitter.length
	_times.stand = _sitter.down
	_times.close = _sitter.taken if _sitter.stow != "" else _sitter.shutting
	_times.turn = _sitter.leaving
	if _selfie:
		_times.pano = _sitter.till - float(how.look)
		_times.turn = _sitter.till
	_shift_ride(float(_times.get("pano", _sitter.till)))
	_sitter.ready(_sit_from)   # (after the stairs' times: where the treads are comes from them)


## Getting out: the stairs start at `to`; everything after goes with them.
func _shift_ride(to: float) -> void:
	var later := to - float(_times.ride)
	for k: String in ["ride", "walk", "belt_stop", "retract", "end", "door_open", "door_close"]:
		_times[k] = float(_times[k]) + later


const STEP_ON := 0.24        # m from the middle of the top tread: a foot there is on it
const RAIL_AFTER := 0.25     # s after that a hand goes to the rail (hers to her bag's strap) ...
const RAIL_TAKE := 0.45      # ... in this long


## Carried by the treads from _times[`from`] on.
func _carried(m: SitMoves, from: String) -> void:
	var base: Vector3 = m.origin.call(0.0)
	m.origin = func(t: float) -> Vector3:
		if t <= float(_times[from]):
			return base
		return base + (_foot - _top) * clampf((_belt(t) - _belt(float(_times[from]))) / maxf(_top.distance_to(_foot), 0.1), 0.0, 1.0)


## The couple's hands on the ride down (their moves go on to the bottom, so nothing changes over halfway).
func _hold_on(m: SitMoves, off: float) -> void:
	m.till = off
	var what := "strap" if _shoulder and m.person == _shoulder_of else "rail"
	m.grips["strap"] = _strap_grip
	m.grips["rail"] = _rail_hold
	m._hands.N.append([m.aboard + RAIL_AFTER, what, 1.0, RAIL_TAKE])
	if what == "rail":
		m._hands.N.append([off - 0.35, what, 0.0, 0.35])


## The couple. In: she opens the door, sits down and slides on across, leaving it open; he waits on the landing (WAIT_AT), comes as
## her legs go in, sits down after her and pulls it shut. Out: she pushes it open, gets out and goes
## straight down the stairs; he comes out after her, shuts the door and follows.
func _couple_times(ride: float, walk: float) -> void:
	_sitter = _make_sitter(_person, _sign1, _ik)
	_sitter2 = _make_sitter(_person2, _sign2, _ik2)
	if _boarding:
		_sit_from = float(_times.open)
		_sitter.sit_in(_sit_from, _car_spot(_top), _heading(_top - _foot), {"shut": "leave"})
		_times.turn = _sitter.in_gap
		_times.sit = _sitter.down
		_times.slide = _sitter.down + 1.3
		_times.inside = _sit_from + _sitter.length
		_sit_from2 = float(_times.belt_stop) + _belt_stop   # (off the stairs; the door is hers until turn2)
		_times.turn2 = maxf(float(_times.slide) + 0.8, _sit_from2 + 1.8)
		_sitter2.sit_in(_sit_from2, _car_spot(_top), _heading(_top - _foot), {"door": "open", "door_now": SitMoves.WIDE,
			"wait": WAIT_AT, "till": float(_times.turn2)})
		_times.sit2 = _sitter2.down
		_times.slide2 = _sitter2.down + 1.0
		_times.inside2 = _sit_from2 + _sitter2.length
		_times.retract = _times.inside2 + 0.1
		_times.end = _times.retract + RETRACT + 0.2
	else:
		var down := fposmod(_heading(_foot - _top), 360.0)
		_sit_from = float(_times.slide)
		# Each of them goes straight onto the stairs and finishes turning on the way down (owner 2026-12-26); no waiting at the top.
		_times.ride2 = 1e9
		_carried(_sitter, "ride")
		_carried(_sitter2, "ride2")
		_sitter.sit_out(_sit_from, _car_spot(_top), down, {"then": "past", "busy": ["F"]})
		_sit_from2 = _sitter.clear - 0.9   # (sliding across as she walks clear)
		_sitter2.sit_out(_sit_from2, _car_spot(_top), down, {"door": "open", "then": "ride"})   # (the last one out shuts the door, owner 2026-12-25)
		_times.stand = _sitter.down
		_times.close = _sitter.leaving
		_times.turn = _sitter.leaving
		_shift_ride(1e6)   # (standing still while the feet are worked out)
		_sitter.ready(_sit_from)
		_sitter2.ready(_sit_from2)
		_sitter.aboard = _sitter.step_on(STEP_ON)
		_shift_ride(_sitter.aboard)
		_times.slide2 = _sit_from2
		_times.stand2 = _sitter2.down
		_times.turn2 = _sitter2.leaving
		# He goes onto the next tread that comes out at the top.
		var steps_on := _sitter2.step_on(STEP_ON)
		var gone := maxi(int(ceilf((steps_on - float(_times.ride) - BELT_START / 2.0) * _ride_speed / _pitch)), COAST)
		_times.ride2 = float(_times.ride) + gone * _pitch / _ride_speed + BELT_START / 2.0
		var later := float(_times.ride2) - steps_on   # (so that the foot comes down on it)
		_sitter2.shift(later)
		for k: String in ["slide2", "stand2", "turn2"]:
			_times[k] = float(_times[k]) + later
		_sit_from2 += later
		_sitter2.aboard = float(_times.ride2)
		_times.walk2 = float(_times.ride2) + ride - BELT_START / 2.0   # (the treads are up to speed by then)
		_times.belt_stop = _times.walk2
		var len2 := 0.0
		for i in _path2.size() - 1:
			len2 += _path2[i].distance_to(_path2[i + 1])
		_times.walk2_len = maxf(float(_times.walk) + walk + FOLLOW - float(_times.walk2), len2 / (WALK_SPEED * 1.6))
		_times.retract = float(_times.walk2) + _belt_stop + 0.1
		_times.end = maxf(float(_times.walk2) + float(_times.walk2_len), float(_times.retract) + RETRACT) + 0.3
		_times.door_close = float(_times.walk2) + float(_times.walk2_len) + 0.1
		if not _gate.is_empty():
			_times.end = maxf(float(_times.end), float(_times.door_close) + DOOR_TIME + 0.2)
	for m: Array in [[_sitter, _sit_from], [_sitter2, _sit_from2]]:
		m[0].from = m[1]
		m[0].till = m[1] + m[0].length
		if _boarding:
			m[0].ready(m[1])
		else:
			_hold_on(m[0], float(_times.walk if m[0] == _sitter else _times.walk2))


func _couple_frame() -> void:
	if _boarding:
		if _t < _sit_from:
			_board_person()
		elif not _passenger_done:
			_sit_step(_sitter, _t >= float(_times.inside))
		if _t < _sit_from2:
			_car_door(_sitter.value("door", _t))
			_as_second(_board_second)
		elif _person2.visible:
			_as_second(_second_in)
			if _t < float(_times.turn2):
				_car_door(_sitter.value("door", _t))
		return
	if _t < _sitter.till:
		_sit_out_step()
	else:
		_sit_done(_sitter)
		_alight_person()
	if not _passenger_done:
		return
	if _t < _sitter2.till:
		_person2.visible = true
		_as_second(func() -> void: _sit_step(_sitter2))
		if _t < _sit_from2:   # (hers till he slides across; then his: he shuts it)
			_car_door(_sitter.value("door", _t))
	else:
		_as_second(func() -> void:
			_sit_done(_sitter2)
			_alight_second())


func _second_in() -> void:
	if _t < float(_times.inside2):
		_sit_step(_sitter2)
		return
	_sit_done(_sitter2)
	_person.visible = false
	var seated_part: Node3D = car.call("passenger_part", _part2)
	if seated_part:
		seated_part.visible = true
	_car_door(0.0)


func _tipsy_board() -> void:
	if _t < _sit_from:
		_car_door(_drunk.value("door", _t))
		_drunk.frame(_t)
		if _t >= float(_times.ride) and not _belt_seen:
			_belt_seen = true
			stepped_on.emit()
	elif not _passenger_done:
		_drunk.mute()
		_sit_step(_sitter, _t >= float(_times.inside))


func _tipsy_alight() -> void:
	if _t < float(_times.close):
		_sit_out_step()
		return
	_sit_done(_sitter)
	if _t < float(_times.ride):
		_car_door(_drunk.value("door", _t))
	_drunk.frame(_t)
	if not _gate.is_empty() and _t >= float(_times.gone):
		_person.visible = false   # gone into the light in the doorway


## The Partier's hands and feet, and what they can get hold of.
func _make_drunk() -> void:
	_drunk = TipsyBody.new(_person, _hand)
	var a := (_top - _foot) * Vector3(1, 0, 1)
	var along := a.normalized()
	_drunk.to_taxi = (_foot - _spot).normalized()
	_drunk.to_front = _forward()
	_drunk.stairs = _drunk.to_taxi.signed_angle_to(along, Vector3.UP)
	var across := _drunk.to_front.rotated(Vector3.UP, _drunk.stairs)
	_drunk.origin = func(t: float) -> Vector3:
		var u := clampf((_belt(t) - _belt(float(_times.ride))) / maxf(_top.distance_to(_foot), 0.1), 0.0, 1.0)
		return _foot.lerp(_top, u) if _boarding else _top.lerp(_foot, u)
	var rail := func(ahead: float, lift: float) -> Vector3:
		var o: Vector3 = _drunk.origin.call(_t)
		return _rail_clamp(o + along * ahead + Vector3.UP * (RAIL_H + ahead * (_top.y - _foot.y) / a.length() + lift)
			+ across * (RAIL_SIDE + OVER_RAIL))
	var on_car := func(p: Vector3) -> Vector3: return _to * (p * Vector3(_sgn, 1.0, 1.0))
	_drunk.grips = {
		# [where the knuckles go, the fingers' way, the palm's way, the fingers]
		"rail_up": func() -> Array: return [rail.call(0.3, ON_RAIL)] + _rail_dirs(along, across) + ["fist", "exact"],
		"rail_up2": func() -> Array: return [rail.call(0.44, ON_RAIL)] + _rail_dirs(along, across) + ["fist", "exact"],
		"rail_down": func() -> Array: return [rail.call(0.16, ON_RAIL)] + _rail_dirs(along, across) + ["fist", "exact"],
		"roof": func() -> Array: return [on_car.call(Vector3(0.63, 0.645, 0.79)), _drunk.to_taxi + Vector3.UP * 0.1, Vector3.DOWN, "claw"],
		"handle": func() -> Array: return _handle_grip(_drunk),
		"miss": func() -> Vector3: return on_car.call(Vector3(1.05, 0.72, 0.32)),
		"miss_low": func() -> Vector3: return on_car.call(Vector3(1.12, 0.12, 0.44)),
		"door_top": func() -> Array: return _over_door(0.12),
		"door_top2": func() -> Array: return _over_door(0.46),
		"brow": _drunk.brow,
		"chest": func() -> Vector3: return _person.global_transform * Vector3(0.24 if _hand == "R" else -0.24, 0.98, -0.36),
		"over2": func() -> Vector3: return _person.global_transform * Vector3(-0.24 if _hand == "R" else 0.24, 1.42, -0.42),
		"chest2": func() -> Vector3: return _person.global_transform * Vector3(-0.2 if _hand == "R" else 0.2, 1.12, -0.4),
		"edge": _door_edge.bind(_drunk),
	}


## A hand over the top of the open car door, from the inside: the fingers hooked over the frame (it's 0.60 high there,
## from 0.26 to 0.33 inside the hinge line), `inset` from the free edge.
func _over_door(inset: float) -> Array:
	if not _door:
		return [_top, Vector3.FORWARD, Vector3.DOWN, "hook"]
	var out := (TaxiDoors.grip(_door, 0.6, 1.0, inset) - TaxiDoors.grip(_door, 0.6, 0.0, inset)).normalized()
	return [TaxiDoors.grip(_door, 0.625, -0.28, inset), out, Vector3.DOWN, "hook"]


## A hand round the car door's free edge, the palm on its outside (pulling it shut).
func _door_edge(m: TipsyBody) -> Array:
	if not _door:
		return [_top, Vector3.FORWARD, Vector3.DOWN, "fist"]
	var y := m.land_y + m.waist
	var at := TaxiDoors.grip(_door, y, 0.0, 0.0)
	return [TaxiDoors.grip(_door, y, _door_skin(y) + ON_SKIN, 0.05), TaxiDoors.grip(_door, y, 0.0, 1.0) - at, at - TaxiDoors.grip(_door, y, 1.0, 0.0), "flat"]   # (flat on the outside: curled fingers went through the window)


## Runs `f` with the taxi where it will stand for the stairs. Everybody's moves are written before it has glided in: the
## handle, measured on the taxi where it still was, sent them walking metres past the door, dragging their feet (owner
## 2026-12-24: "like a spider"), at some stops and not at others.
func _parked(f: Callable) -> void:
	var body: Node3D = car.call("body")
	var was := [car.global_transform, body.transform]
	car.global_transform = _to
	body.transform = Transform3D.IDENTITY
	f.call()
	car.global_transform = was[0]
	body.transform = was[1]


## Their scene is longer; the phases TipsyBody doesn't have are only markers.
func _tipsy_times(t: float, ride: float) -> void:
	var a_in := 0.0 if _gate.is_empty() else ((_gate.inside as Vector3) - _foot).dot((_foot - _spot).normalized())
	var out_th := DOOR_TH
	_sitter = _make_sitter(_person, 1.0, null)
	_drunk.with_door = _sitter.with_door
	_sitter.unsteady = 0.6
	_sitter.pace = 1.15
	var top := _car_spot(_top)
	var stand := Vector2(LAND_AT_DOOR.x, LAND_AT_DOOR.z)
	if _boarding:
		var there := _sitter._handle_spot(_sitter.to_car.call(_handle_grip(_drunk)[0]), 5.0)
		stand = Vector2(there[0], there[1])
		_drunk.grip_th = minf(float(there[2]), 2.0)
	_drunk.door = Vector2(top.x - stand.x, top.y - stand.y)
	if _boarding:
		_times.walk = t
		_times.ride = t + TipsyBody.board_walk(a_in)
		_times.open = _times.ride + ride
		_times.belt_stop = _times.open
		_times.sit = _times.open + TipsyBody.at_door()
		_sit_from = float(_times.sit)
		_sitter.sit_in(_sit_from, stand, out_th, {"door": "open", "at_door": true, "door_now": SitMoves.WIDE})
		_sitter.from = _sit_from
		_sitter.till = _sit_from + _sitter.length
		_sitter.ready(_sit_from)
		_times.turn = _sitter.in_gap
		_times.slide = _sitter.down
		_times.inside = _sitter.till
		_times.retract = _times.inside + 0.1
		_times.end = _times.retract + RETRACT + 0.2
		_times.door_open = t - DOOR_TIME
		_times.door_close = t + 2.4
		_drunk.board(t, float(_times.ride), float(_times.open), a_in, out_th)
		_drunk.ready(t)
	else:
		_times.slide = t
		_sit_from = t
		_sitter.tries = 2
		_sitter.sit_out(t, top, 180.0, {"lead": TIPSY_WAIT, "then": "hand", "at": stand, "th": out_th})
		_sitter.from = t
		_sitter.till = t + _sitter.length
		_sitter.ready(t)
		_times.stand = _sitter.down
		_times.close = _sitter.till
		_times.turn = _times.close
		_times.ride = _times.close + TipsyBody.hang()
		_times.walk = _times.ride + ride
		_times.belt_stop = _times.walk
		_times.retract = _times.walk + _belt_stop + 0.1
		_times.gone = _times.walk + TipsyBody.alight_walk(a_in)
		_times.door_open = _times.walk + TipsyBody.stretch(2.0, TipsyBody.FLOOR_PACE)
		_times.door_close = _times.gone + 0.1
		_times.end = maxf(float(_times.gone), float(_times.retract) + RETRACT) + 0.3
		if not _gate.is_empty():
			_times.end = maxf(float(_times.end), float(_times.door_close) + DOOR_TIME + 0.2)
		_drunk.alight(float(_times.close), float(_times.ride), float(_times.walk), out_th, a_in)
		_drunk.ready(float(_times.close))


## The phone stays in one hand throughout (`look` 0..1: eyes down on it); the other hand reaches
## `target` (world, where its wrist goes) by arm IK, blended in by `reach` 0..1.
func _arms(look: float, reach := 0.0, target := Vector3.ZERO) -> void:
	if not Models.ENABLED:
		return
	Models.hold_weight(_person, "phone", _vip_hold if not _couple else 1.0)
	Models.hold_weight(_person, "look", clampf(look, 0.0, 1.0))
	if not _ik:
		return
	if _shoulder and _person == _shoulder_of:   # (her free hand stays on the strap)
		_strap_hand(1.0 - clampf(reach, 0.0, 1.0) if target.distance_to(_strap_grip()) > 0.02 else 1.0)
		target = _strap_grip().lerp(target, clampf(reach, 0.0, 1.0)) if reach > 0.0 else _strap_grip()
		reach = 1.0
	else:
		_rail_hand(clampf(reach, 0.0, 1.0))
	_ik.influence = clampf(reach, 0.0, 1.0)
	if reach > 0.0:
		_ik_target.global_position = target
		# Elbow out to that side, down and back (person space: faces -Z, their right is +X).
		_ik_pole.position = Vector3(0.7 if _hand == "R" else -0.7, 0.7, 0.5)


## The couple's woman's bag (PaxActing has it on her lap once seated) hanging from the shoulder on the car door's side,
## swinging; she holds its strap with that hand.
var _shoulder: SwingBag
var _shoulder_of: Node3D
var _shoulder_at: BoneAttachment3D
var _shoulder_t := -1.0
var _shoulder_aim: HandAim
const SHOULDER_OUT := 0.26     # rad: it hangs out from the body by its own thickness
func _give_shoulder_bag() -> void:
	if _shoulder:
		_shoulder.queue_free()
		_shoulder = null
	if int(_person.get_meta("model", 0)) < 6:
		return
	_shoulder = SwingBag.new(PaxProps.SHOULDER_BAG, PaxProps.shoulder_color(_person))
	_shoulder_of = _person
	_shoulder_t = -1.0
	add_child(_shoulder)
	_shoulder_at = BoneAttachment3D.new()
	_shoulder_at.bone_name = "UpperArm." + _hand
	Models._skeleton(_person).add_child(_shoulder_at)
	_shoulder_aim = HandAim.new()   # (after the arm IK)
	var sk := Models._skeleton(_person)
	sk.add_child(_shoulder_aim)
	if not _person.has_meta("neutral_globals"):   # (the hand's turn needs it from the first step)
		_person.set_meta("neutral_globals", Models._globals(sk, Models.neutral(_person), {}))
	_strap_local = Vector3.INF


## The strap's top on her shoulder (world).
func _strap_top() -> Vector3:
	var sc := _shoulder_of.scale.x
	var out := Vector3.RIGHT.rotated(Vector3.UP, _shoulder_of.rotation.y) * (1.0 if _hand == "R" else -1.0)
	return _shoulder_at.global_position + (Vector3.UP * 0.07 - out * 0.035) * sc


## Her wrist (world) with the strap's front side in the fist; `_strap_local` = that spot on the strap, in her own space
## (so the hand doesn't trail a frame behind on the moving stairs).
var _strap_local := Vector3.INF
const STRAP_AT := Vector3(0.96, 6.4, 2.65)     # model units (SwingBag): where the hand holds it
const STRAP_HAND := Vector3(0.085, -0.03, -0.035)  # m, out / up / ahead: from the strap to the wrist
func _strap_grip() -> Vector3:
	if _strap_local == Vector3.INF:
		_shoulder_frame()
	var out := 1.0 if _hand == "R" else -1.0
	return _shoulder_of.global_transform * (_strap_local + Vector3(STRAP_HAND.x * out, STRAP_HAND.y, STRAP_HAND.z))


## Her hand closed round the strap (`w` 0 = off it): the fingers across it, the palm to the chest.
func _strap_hand(w: float) -> void:
	var neutral: Array = _shoulder_of.get_meta("neutral_globals", [])
	var sk := Models._skeleton(_shoulder_of)
	var b := sk.find_bone("Wrist." + _hand)
	if b >= neutral.size():
		return
	var inward := 1.0 if _hand == "R" else -1.0   # (rig space: forward +Z, their left +X)
	_shoulder_aim.aims[b] = [HandAim.hand_basis(_shoulder_of, (neutral[b] as Transform3D).basis, _hand,
		Vector3(inward, 0.45, 0.0), Vector3(inward * 0.15, 0.0, -1.0)), w]
	for f: String in PaxActing.FINGERS:
		for i in [2, 3]:
			_shoulder_aim.curls[sk.find_bone("%s%d.%s" % [f, i, _hand])] = 1.05 * w


func _shoulder_frame() -> void:
	var dt := _t - _shoulder_t if _shoulder_t >= 0.0 else 0.0
	_shoulder_t = _t
	_shoulder.visible = _shoulder_of.visible
	var sc := _shoulder_of.scale.x
	var fwd := Vector3.FORWARD.rotated(Vector3.UP, _shoulder_of.rotation.y)
	var top := _strap_top()
	_shoulder.swing(top, dt, sc)
	var out := fwd.cross(Vector3.UP) * (1.0 if _hand == "R" else -1.0)
	var hang := _shoulder.hang_xf(top, out, sc)   # (the shoulder goes through the strap: its long side front to back)
	var turn := Basis(fwd, SHOULDER_OUT * (-1.0 if _hand == "R" else 1.0))
	_shoulder.model.global_transform = Transform3D(turn * hang.basis, top + turn * (hang.origin - top))
	_shoulder.step(dt, true)
	var a := _shoulder_of.to_local(_shoulder.model.to_global(STRAP_AT))
	var b := _shoulder_of.to_local(_shoulder.model.to_global(STRAP_AT * Vector3(1, 1, -1)))
	_strap_local = a if a.z < b.z else b   # (the side in front of her)


## Where the free hand's wrist goes on the handrail beside the person on the stairs, the palm on top of it (_rail_hold); 0.07
## above it left the hand under the rail once the arms were long enough.
func _rail_grip() -> Vector3:
	if _shoulder and _person == _shoulder_of:   # (no handrail: the strap)
		return _strap_grip()
	var g := _rail_hold()
	return (g[0] as Vector3) - _to_knuckles(g[1], g[2])


## From the wrist to the knuckles of the free hand, as drawn, with the hand turned that way (they aren't quite on the line the
## fingers point along: a big hand floated 3 cm over the rail).
func _to_knuckles(fingers: Vector3, palm: Vector3) -> Vector3:
	var sk := Models._skeleton(_person)
	var n: Array = _person.get_meta("neutral_globals", [])
	var wrist: Transform3D = n[sk.find_bone("Wrist." + _hand)]
	var back := sk.global_basis.orthonormalized()
	var turned := back * HandAim.hand_basis(_person, wrist.basis, _hand, back.inverse() * fingers, back.inverse() * palm)
	var at := Vector3.ZERO
	for f: String in ["Index2.", "Middle2.", "Ring2."]:
		at += ((n[sk.find_bone(f + _hand)] as Transform3D).origin - wrist.origin) / 3.0
	return turned * (wrist.basis.orthonormalized().inverse() * at) * Models.HAND_SCALE * sk.global_basis.get_scale().x


const ON_RAIL := 0.035       # m the knuckles are above the rail's middle
const OVER_RAIL := 0.018     # m they are past it, away from the body: the palm covers it
const RAIL_ACROSS := 1.4     # how much the fingers point over the rail (1 = as much as along it): they close round its far side ...
const RAIL_DROOP := 0.75     # ... and down it, the wrist a little higher: with the hand flat a man's arm is 3 cm short of the rail
const DOWN_DROOP := 1.2      # ... riding down, where the rail is further below the shoulder


## How a hand takes the rail (owner 2026-12-26: everybody's from on top, or in the dark it doesn't look like holding it):
## [the fingers' way, the palm's], `going` = the way they ride, `out` = level, from them to that rail.
func _rail_dirs(going: Vector3, out: Vector3) -> Array:
	var r := (_top - _foot).normalized()
	if r.dot(going) < 0.0:
		r = -r
	var up := r.cross(out).normalized()
	up *= signf(up.y)
	var f := (r + out.normalized() * RAIL_ACROSS - up * (RAIL_DROOP if _boarding else DOWN_DROOP)).normalized()
	return [f, (-up - f * f.dot(-up)).normalized()]


## The free hand on its rail: [where the knuckles go, the fingers' way, the palm's way, the fingers] (as TipsyBody's grips).
func _rail_hold() -> Array:
	var going := ((_top - _foot) if _boarding else (_foot - _top))
	var run := Vector2(going.x, going.z).length()
	var fwd := (going * Vector3(1, 0, 1)).normalized()
	var out := fwd.cross(Vector3.UP) * (1.0 if _hand == "R" else -1.0)
	var dirs := _rail_dirs(going, out)
	var hl := _to_knuckles(dirs[0], dirs[1])
	var sk := Models._skeleton(_person)
	var at := func(bone: String) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone + _hand)).origin
	var shoulder: Vector3 = at.call("UpperArm.")
	var elbow: Vector3 = at.call("LowerArm.")
	var arm := shoulder.distance_to(elbow) + elbow.distance_to(at.call("Wrist."))
	var from := _foot if _boarding else _top   # (between the rails and at their height, wherever and however they stand)
	var mid := from + going * ((_person.global_position - from).dot(fwd) / maxf(run, 0.01))
	var on_it := func(ahead: float) -> Vector3:
		return _rail_clamp(mid + fwd * ahead + Vector3.UP * (RAIL_H + going.y / maxf(run, 0.01) * ahead)
			+ out * (RAIL_SIDE + OVER_RAIL)) + Vector3.UP * ON_RAIL
	var wrist := _rail_reach(func(ahead: float) -> Vector3: return on_it.call(ahead) - hl, shoulder, arm * 0.97)
	return [wrist + hl, dirs[0], dirs[1], "fist", "exact"]


## The free hand laid on the rail, `w` 0..1 (after the arm's IK).
func _rail_hand(w: float) -> void:
	var aim: HandAim = _person.get_meta("rail_aim", null)
	if not aim or (w <= 0.0 and aim.aims.is_empty()):
		return
	if w <= 0.0:
		aim.aims.clear()
		aim.curls.clear()
		return
	var sk := Models._skeleton(_person)
	var g := _rail_hold()
	var back := sk.global_basis.orthonormalized().inverse()
	var b := sk.find_bone("Wrist." + _hand)
	aim.aims[b] = [HandAim.hand_basis(_person, ((_person.get_meta("neutral_globals") as Array)[b] as Transform3D).basis, _hand,
		back * (g[1] as Vector3), back * (g[2] as Vector3)), w]
	for f: String in PaxActing.FINGERS:
		for i in 3:
			aim.curls[sk.find_bone("%s%d.%s" % [f, i + 2, _hand])] = (TipsyBody.CURLS.fist as Vector3)[i] * w


## The furthest ahead on the rail (`spot`: m ahead -> place) that an arm reaches. Riding down, ahead is also lower: at a
## fixed 0.2 m ahead the hand stayed 14 cm short of the rail, beside the thigh (owner 2026-12-23).
static func _rail_reach(spot: Callable, shoulder: Vector3, reach: float) -> Vector3:
	var best: Vector3 = spot.call(0.18)
	var ahead := 0.18
	while ahead > -0.2 and best.distance_to(shoulder) > reach:
		ahead -= 0.01
		var p: Vector3 = spot.call(ahead)
		if p.distance_to(shoulder) < best.distance_to(shoulder):   # (at the rail's end the first few are one and the same spot: go on)
			best = p
	return best


## Keeps a point on the handrail between its ends (owner: riding up, the hand ran on past the top of
## the rail into the air; it stops at the end and waits there).
func _rail_clamp(p: Vector3) -> Vector3:
	if not _rails:
		return p
	var d := _foot - _top
	var length := d.length()
	var slope := asin(clampf(-d.y / maxf(length, 0.01), -1.0, 1.0))
	var xf := Transform3D(Basis.looking_at(d, Vector3.UP), _top)   # the rails' frame, unscaled
	var l := xf.affine_inverse() * p
	var top_z := RAIL_H * sin(slope) - 0.06   # (a palm's width short of the end)
	l.z = clampf(l.z, top_z - length + 0.12, top_z)
	return xf * l


## Inside of the car door (pulling it shut / pushing it open): on the ledge under its window (measured: it stands 0.17 in from the
## hinge line at this height), half way along: as far from the hinge as an arm reaches with the door well open.
func _inner_grip() -> Vector3:
	return TaxiDoors.grip(_door, 0.0, -0.17 - ON_SKIN, 0.55) if _door else _top


## Top of the car door's rear edge (a hand resting on it getting out, then pushing it shut). A raked door (the
## Skyfare taxi's top slopes down to the back) is held EDGE_IN m in from its rear edge, on the slope, not in the air
## above it (owner: the hand was off the door).
const EDGE_IN := 0.3
func _edge_grip() -> Vector3:
	if not _door:
		return _top
	if _door.has_meta("slope") or _door.has_meta("top_line"):
		return TaxiDoors.grip(_door, TaxiDoors.top_at(_door, EDGE_IN) - 0.03, -0.04, EDGE_IN)
	return TaxiDoors.grip(_door, 0.42, -0.04, 0.02)


## 0 -> 1 -> 0 over u in 0..1, easing in and out over `edge` at each end.
static func _bump(u: float, edge := 0.25) -> float:
	return _ease(clampf(u / edge, 0.0, 1.0)) * _ease(clampf((1.0 - u) / edge, 0.0, 1.0))


## Gives a person on the stairs the phone (in the hand away from the car door) and the door-side arm IK
## (Models.arm_ik): {ik, target, pole}.
func _equip(p: Node3D) -> Dictionary:
	var holds := _holds()
	_snapped = false
	_tourist_look = Vector2.ZERO
	_carry_kind = "" if _couple else str(PaxActing.BENCH.get(str(car.get("passenger_type")), ""))
	if not _couple and str(car.get("passenger_type")) == "VIP":
		_carry_kind = "handbag" if int(p.get_meta("model", 0)) >= 6 else "clutch"
	if not _couple and str(car.get("passenger_type")) == "ELDER":
		_carry_kind = "stick"
	_vip_hold = 1.0
	_tourist = null
	_selfie = null
	if not _couple and str(car.get("passenger_type")) == "STREAMER":
		_carry_kind = "selfie"
	if _carry_kind in ["backpack", "selfie"]:   # both hands: the camera (the stick), the rail (gestures)
		holds.phone = {}
		holds.look = {}
	elif _carry_kind != "":   # no phone: the prop hangs from that hand, eyes ahead
		holds.phone = _crook_hold() if _carry_kind == "handbag" else {} if _carry_kind == "stick" else holds.carry
		holds.look = {"Head": Basis(Vector3.RIGHT, 0.12)}
		if _carry_kind == "bag":   # wide: further out and back, clear of the leg and of the taxi
			holds.phone = {"UpperArm.R": Basis(Vector3.BACK, -0.27) * Basis(Vector3.RIGHT, 0.16), "LowerArm.R": Basis(Vector3.RIGHT, -0.12)}
	holds.erase("carry")
	if _hand == "R":
		for group: String in holds:
			holds[group] = Models.mirrored(holds[group])
	if _brisk:   # the case hangs from the case (IK) hand, the cup in the other held like the phone
		holds.carry = Models.mirrored(_holds().carry) if _hand == "L" else _holds().carry
		holds.phone = _cup_hold(_female_body(p))   # (the right hand: _hand is "L" for the Exec; Models.hold_local below)
		_give_carry(p, _hand)
		_give_cup(p, "R" if _hand == "L" else "L")
	elif _android:   # no phone, eyes ahead, both arms held straight down (the walk would swing them)
		holds.phone = _sides_hold()
		holds.look = {}
	elif _carry_kind == "":
		Models.give_phone(p, holds.phone, "L" if _hand == "R" else "R")
	elif _carry_kind == "selfie":
		_selfie = SelfieHold.Carry.new(p, "L" if _hand == "R" else "R")
		for mi: MeshInstance3D in _selfie.stick.find_children("*", "MeshInstance3D", true, false):
			mi.layers = 1 | CarFx.LAYER_PASSENGER
		p.add_child(_selfie)
	elif _carry_kind == "backpack":
		if _carry:
			_carry.queue_free()
		_carry = Tourist.worn_pack(p)
		add_child(_carry)
		_carry_moving = false
		_tourist = Tourist.Carry.new(p, "L" if _hand == "R" else "R")
		p.add_child(_tourist)
	else:
		_give_carry(p, "L" if _hand == "R" else "R")
	if p.has_meta("elder"):   # the holds set the head as it sits on a straight back: theirs would hang face down
		holds.look = {}
	for group: String in holds:
		if group == "phone" and _brisk:
			Models.hold_local(p, group, holds[group], 0.0)
		else:
			Models.hold(p, group, holds[group], 1.0 if group == "carry" else 0.0)
	var target := Node3D.new()
	var pole := Node3D.new()
	p.add_child(target)
	p.add_child(pole)
	var ik := Models.arm_ik(p, _hand, target, pole)
	if ik:
		var aim := HandAim.new()   # (after the IK)
		Models._skeleton(p).add_child(aim)
		p.set_meta("rail_aim", aim)
	return {"ik": ik, "target": target, "pole": pole}


## Phone and head holds (model space of the rig: faces +Z, left is +X; see Models.pose), for the
## phone in the right hand (Models.mirrored() for the left).
static func _holds() -> Dictionary:
	var x := Vector3.RIGHT
	var z := Vector3.BACK
	return {
		# Right forearm up and forwards, palm up, phone in front of the chest.
		"phone": {"UpperArm.R": Basis(x, -0.35) * Basis(z, 0.12), "LowerArm.R": Basis(x, -1.5),
			"Wrist.R": Basis(z, 1.4)},
		"look": {"Head": Basis(x, 0.5)},
		# Right arm hanging a little out from the side, elbow soft: carrying something by its handle.
		"carry": {"UpperArm.R": Basis(z, -0.13), "LowerArm.R": Basis(x, -0.12)},
	}


## Both arms straight down by the sides, a little out (the Android; rig space like _holds).
static func _sides_hold() -> Dictionary:
	var z := Vector3.BACK
	var x := Vector3.RIGHT
	var up := Vector3.UP   # the palms turned in to the thighs, half at the elbow, half at the wrist
	return {"UpperArm.R": Basis(z, -0.06), "LowerArm.R": Basis(x, -0.05) * Basis(up, 0.6), "Wrist.R": Basis(up, 0.6),
		"UpperArm.L": Basis(z, 0.06), "LowerArm.L": Basis(x, -0.05) * Basis(up, -0.6), "Wrist.L": Basis(up, -0.6)}


## Her handbag arm (right arm, rig space like _holds): the elbow at the side, the forearm forward and a
## little up, the hand hanging loose from the wrist; the bag hangs over the forearm by the elbow.
static func _crook_hold() -> Dictionary:
	var x := Vector3.RIGHT
	return {"UpperArm.R": Basis(x, -0.15) * Basis(Vector3.BACK, 0.1), "LowerArm.R": Basis(x, -1.45),
		"Wrist.R": Basis(x, 0.4)}


## The carried prop (`_carry_kind`) in hand `hand` of `p`.
func _give_carry(p: Node3D, hand: String) -> void:
	if _carry:
		_carry.queue_free()
	_carry = PaxProps.make(_carry_kind, PaxProps.bag_color(p))
	if not _carry:
		return
	add_child(_carry)
	var sk := Models._skeleton(p)
	_carry_hand = BoneAttachment3D.new()
	_carry_hand.bone_name = "Wrist." + hand
	sk.add_child(_carry_hand)
	_carry_moving = false
	_carry_t = -1.0
	_clutch_frames = 0
	if _carry_kind == "stick":
		_stick = ElderBody.Stick.new(p, hand, _carry)
		_stick_at = Vector3.INF
	if _carry is SwingBag:
		_carry_elbow = BoneAttachment3D.new()
		_carry_elbow.bone_name = "LowerArm." + hand
		sk.add_child(_carry_elbow)


## The Exec's cup grip on the stairs, right arm, per body (owner, tools/tune_cup_grip.gd 2026-12-22): degrees
## [bend to the palm, sideways, twist] from the relaxed pose (local -X, Z, Y, euler XYZ); "cup" = out from the palm,
## along the fingers, to the thumb side, up (cm), lean, roll, turn (degrees).
const CUP_GRIP := {
	"m": {
		"Thumb1": [34.3, 45.4, -44.3], "Thumb2": [15.0, 0.0, 0.0], "Thumb3": [15.0, 0.0, 0.0], "Index1": [25.2, 0.0, 8.1],
		"Index2": [32.3, 0.0, 0.0], "Index3": [28.0, 0.0, 0.0], "Middle1": [23.2, 0.0, 0.0], "Middle2": [44.0, 0.0, 7.1],
		"Middle3": [28.0, 0.0, 0.0], "Ring1": [24.2, 0.0, 6.0], "Ring2": [37.3, 0.0, 0.0], "Ring3": [28.0, 0.0, 0.0],
		"Pinky1": [27.2, -2.0, -6.1], "Pinky2": [15.2, 0.0, 0.0], "Pinky3": [28.0, 0.0, 0.0], "Wrist": [-40.3, 10.1, -8.1],
		"LowerArm": [2.6, 65.4, -6.5], "UpperArm": [13.9, 11.2, 2.6], "cup": [7.6, 5.9, -0.7, 0.0, 0.0, 0.0, 0.0]},
	"f": {
		"Thumb1": [75.6, -35.0, -6.0], "Thumb2": [15.0, 0.0, 0.0], "Thumb3": [15.0, 0.0, 0.0], "Index1": [25.2, -4.0, 19.1],
		"Index2": [32.3, 0.0, 0.0], "Index3": [28.0, 0.0, 0.0], "Middle1": [23.2, 0.0, 0.0], "Middle2": [44.0, 0.0, 7.1],
		"Middle3": [28.0, 0.0, 0.0], "Ring1": [24.2, 0.0, 6.0], "Ring2": [37.3, 0.0, 0.0], "Ring3": [28.0, 0.0, 0.0],
		"Pinky1": [27.2, -2.0, -15.1], "Pinky2": [15.2, 0.0, 0.0], "Pinky3": [28.0, 0.0, 0.0], "Wrist": [-40.3, 8.0, 5.0],
		"LowerArm": [0.4, 65.9, 2.5], "UpperArm": [13.3, 11.5, 4.5], "cup": [7.8, 4.8, -0.7, 0.0, 0.0, 0.0, 0.0]},
}


## That grip as turns from the relaxed pose (Models.hold_local), the cup hand's bones.
static func _cup_hold(female: bool) -> Dictionary:
	var g: Dictionary = CUP_GRIP["f" if female else "m"]
	var d := {}
	for bone: String in g:
		if bone != "cup":
			var v: Array = g[bone]
			d[bone + ".R"] = Basis.from_euler(Vector3(-deg_to_rad(v[0]), deg_to_rad(v[2]), deg_to_rad(v[1])), EULER_ORDER_XYZ)
	return d


static func _female_body(p: Node3D) -> bool:
	return str(Models.PEOPLE[int(p.get_meta("model", 0))]).get_file().begins_with("F_")


## The Exec's coffee cup in hand `hand` of `p` (placed each frame in _carry_frame: upright in the palm).
func _give_cup(p: Node3D, hand: String) -> void:
	if _cup:
		_cup.queue_free()
	_cup = PaxProps.coffee_cup()
	add_child(_cup)
	var sk := Models._skeleton(p)
	_cup_hand = BoneAttachment3D.new()
	_cup_hand.bone_name = "Wrist." + hand
	sk.add_child(_cup_hand)
	_cup_mid = BoneAttachment3D.new()
	_cup_mid.bone_name = "Middle1." + hand
	sk.add_child(_cup_mid)


## The cup hand's palm direction in the wrist bone's space (from the neutral pose, as PaxActing._palm_local).
func _cup_palm() -> Vector3:
	var neutral: Array = _person.get_meta("neutral_globals", [])
	var sk := Models._skeleton(_person)
	var w := sk.find_bone(_cup_hand.bone_name)
	var m := sk.find_bone(_cup_mid.bone_name)
	if w < 0 or m < 0 or w >= neutral.size() or m >= neutral.size():
		return Vector3.ZERO
	var n: Basis = (neutral[w] as Transform3D).basis.orthonormalized()
	var p_l := n.inverse() * -(neutral[m] as Transform3D).basis.z.normalized()
	return (p_l - Vector3.UP * p_l.dot(Vector3.UP)).normalized()


## The Tourist on foot: the head turns to everything, and half way along the stairs a photo of the city.
func _tourist_frame(delta: float) -> void:
	var look := Vector2.ZERO   # (as PaxActing's: + = to their left, + = down)
	var out := 1.0 if _forward().dot(_person.global_basis.x) < 0.0 else -1.0   # the side the taxi's nose (and the camera) is on
	var walk0 := float(_times.walk)
	var on := _t > walk0 if _boarding else _t > float(_times.turn)
	if on and (not _boarding or _t < float(_times.open)):
		look = Vector2(0.5 * sin((_t - walk0) * 1.5) , -0.16 + 0.1 * sin((_t - walk0) * 1.1))
	var ride := float(_times.ride)
	var u := (_t - ride) / ((float(_times.open) if _boarding else walk0) - ride)
	var up := smoothstep(0.12, 0.36, u) * (1.0 - smoothstep(0.66, 0.88, u))
	if _boarding and u > 0.0 and u < 1.0:
		look = look.lerp(Vector2(0.75 * out, -0.1), smoothstep(0.05, 0.3, u) * (1.0 - smoothstep(0.7, 0.95, u)))
		_tourist.raise = up
		if u > 0.5 and not _snapped:
			_snapped = true
			_tourist.cam.flash()
	else:
		_tourist.raise = 0.0
	_tourist.free = smoothstep(float(_times.open) + 0.2, float(_times.open) + 0.5, _t) if _boarding else 1.0
	_tourist_look = _tourist_look.lerp(look, 1.0 - exp(-delta * 4.0))
	var l := _tourist_look
	if on or l.length() > 0.02:
		Models.hold(_person, "gaze", {"Neck": Basis(Vector3.UP, l.x * 0.4) * Basis(Vector3.RIGHT, l.y * 0.4),
			"Head": Basis(Vector3.UP, l.x * 0.6) * Basis(Vector3.RIGHT, l.y * 0.6)}, 1.0 if on and (not _boarding or _t < float(_times.turn)) else 0.0)
	_tourist.step(delta)


## The Streamer on the stairs (owner, 2026-12-18): streaming all the way. The stick held up in the hand away from the
## car door, talking to it (head beats) while the free hand gestures to the camera, until it takes the car door; held
## close and low getting in or out of the seat; getting out they turn right round once riding down, to show the chat the view.
func _selfie_frame(delta: float) -> void:
	var walk0 := float(_times.walk)
	var talking := false
	var gesture := false
	if _boarding:
		_selfie.mode = "tuck" if _t >= float(_times.turn) - 0.3 else "self"
		talking = _t >= walk0 and _t < float(_times.open)
		gesture = talking and _t >= walk0 + 0.4 and _t < float(_times.ride) + 0.45   # (then that hand is on the rail)
	else:
		_selfie.mode = "tuck" if _t < float(_times.close) + 0.4 else "self"
		talking = _t >= float(_times.close) + 0.4
		gesture = _t >= float(_times.walk)   # (on the stairs that hand is on the rail, owner 2026-12-23)
		_selfie.turn = 0.0
		var pano := float(_times.get("pano", -1.0))
		if pano >= 0.0 and _t >= pano and _t < float(_times.turn):   # out round, away from the car, and back
			var u := (_t - pano) / (float(_times.turn) - pano)
			var f := _alight_facing()
			var away := (_top - car.global_position) * Vector3(1, 0, 1)
			var d := wrapf(atan2(-away.x, -away.z) - atan2(-f.x, -f.z), -PI, PI)
			_selfie.turn = signf(d) * 0.35 * sin(PI * u)
	_selfie_talk = lerpf(_selfie_talk, 1.0 if talking else 0.0, 1.0 - exp(-delta * 4.0))
	var s := 1.0 if _selfie.hand == "R" else -1.0
	var tt := _t * 1.0
	Models.hold(_person, "gaze", {"Neck": Basis(Vector3.UP, -s * 0.12),
		"Head": Basis(Vector3.UP, -s * 0.15 + 0.08 * sin(tt * 1.3)) * Basis(Vector3.RIGHT, 0.1 + 0.1 * maxf(0.0, sin(tt * 4.2)))},
		_selfie_talk)
	_selfie.step(delta)
	if gesture and _ik:   # the free hand: open in front of the chest, beating with the words, now and then a wave
		var f := -s
		var beat := 0.5 + 0.5 * sin(tt * 6.3) * sin(tt * 2.3 + 1.0)
		var wave := smoothstep(0.55, 0.75, sin(tt * 0.9))
		var spot := Vector3(f * 0.2, 1.12 + 0.04 * beat + 0.2 * wave, -0.3) + Vector3(f * 0.06 * sin(tt * 8.0) * wave, 0.0, 0.0)
		var at := _person.global_transform * spot
		var w := smoothstep(0.0, 0.4, _t - walk0)
		if _boarding and _t >= float(_times.ride):   # (stepping on: over to the rail)
			at = at.lerp(_rail_grip(), smoothstep(0.0, 0.45, _t - float(_times.ride)))
		_ik.influence = maxf(_ik.influence, w)
		_ik_target.global_position = at
		_ik_pole.position = Vector3(f * 0.6, -0.2, 0.4)


## Their scene at the car door is longer (PackMoves has the moves).
func _pack_times() -> void:
	if _tourist:
		_packer = PackMoves.new(_person, _hand, _carry)
	else:
		_packer = BagMoves.new(_person, _hand, _carry)
	var along := ((_top - _foot) * Vector3(1, 0, 1)).normalized()
	_packer.to_taxi = _to.basis * Vector3(-_sgn, 0.0, 0.0)   # (straight in at the car: the step back goes out onto the landing, owner)
	_packer.to_front = _forward()
	_packer.stairs = _packer.to_taxi.signed_angle_to(along, Vector3.UP)
	var back := -_packer.to_taxi * BAG_OUT
	_packer.origin = func(t: float) -> Vector3:
		if _boarding:   # (further out on the landing while the bag goes in, owner; back to the door to sit down)
			return _stand + back
		return _stand + (_foot - _top) * (clampf((_belt(t) - _belt(float(_times.ride))) / maxf(_top.distance_to(_foot), 0.1), 0.0, 1.0))
	# (riding down: a hand on the rail on its own side, a little ahead; owner 2026-12-23)
	var across := _packer.to_front.rotated(Vector3.UP, _packer.stairs)
	var down_rail := func(w: String) -> Array:
		var side := signf((-along).cross(Vector3.UP).dot(across)) * (1.0 if _packer.side_of(w) == "R" else -1.0)
		var rise := (_top.y - _foot.y) / maxf(((_top - _foot) * Vector3(1, 0, 1)).length(), 0.01)
		var u := clampf((_belt(_t) - _belt(float(_times.ride))) / maxf(_top.distance_to(_foot), 0.1), 0.0, 1.0)
		var here := _top.lerp(_foot, u) + across * side * (RAIL_SIDE + OVER_RAIL)
		var arm: Array = _packer._arm(w)
		var dirs := _rail_dirs(-along, across * side)
		var hl: Vector3 = _packer.knuckles(_packer.side_of(w), dirs[0], dirs[1])
		var wrist := _rail_reach(func(ahead: float) -> Vector3:
			return _rail_clamp(here - along * ahead + Vector3.UP * (RAIL_H - ahead * rise + ON_RAIL)) - hl,
			arm[0], (float(arm[1]) + float(arm[2])) * TipsyBody.ARM_OUT)
		return [wrist + hl] + dirs + ["fist", "exact"]
	_packer.grips.merge({
		"rail_downF": down_rail.bind("F"),
		"rail_downN": down_rail.bind("N"),
		"rail": func() -> Variant: return _person.get_meta("rail_top", _top),
		"camera": func() -> Vector3: return (_tourist._target as Node3D).global_position if _tourist else _top,
		"handle": func() -> Array: return _handle_grip(_packer),
		"edge": _door_edge.bind(_packer),
	})
	var out_th := DOOR_TH
	_sitter = _make_sitter(_person, 1.0, _ik)
	_packer.with_door = _sitter.with_door
	var stand := Vector2(LAND_AT_DOOR.x, LAND_AT_DOOR.z)
	if _boarding:
		stand = Vector2(float(board_fit.gap_x), float(board_fit.gap_z))   # (straight on to the opening once the bag is in: they went back to the door first, round in a circle. owner 2026-12-24)
		var spot := _sitter._handle_spot(_sitter.to_car.call(_handle_grip(_packer)[0]), 30.0)
		_packer.door_at = Vector2(LAND_AT_DOOR.x + BAG_OUT - float(spot[0]), LAND_AT_DOOR.z - float(spot[1]))
		_packer.door_th = spot[2]
		_packer.seat_at = Vector2(LAND_AT_DOOR.x + BAG_OUT - stand.x, LAND_AT_DOOR.z - stand.y)
		var off := _top - (_stand + back)
		_packer.come_from = Vector2(off.dot(_packer.to_taxi), off.dot(_packer.to_front))
		_packer.come_th = rad_to_deg(atan2(along.dot(_packer.to_front), along.dot(_packer.to_taxi)))
		_times.sit = float(_times.open) + _packer.board_time
		_sit_from = float(_times.sit)
		_sitter.sit_in(_sit_from, stand, 180.0, {"door": "open", "at_door": true, "door_now": LoadMoves.WIDE_OPEN})
		_sitter.from = _sit_from
		_sitter.till = _sit_from + _sitter.length
		_sitter.ready(_sit_from)
		_times.turn = _sitter.in_gap
		_times.slide = _sitter.down
		_times.inside = _sitter.till
		_times.retract = _times.inside + 0.1
		_times.end = _times.retract + RETRACT + 0.2
		_packer.stow(float(_times.open), 180.0)
		_packer.ready(float(_times.open))
	else:
		_sit_from = float(_times.slide)
		_sitter.sit_out(_sit_from, _car_spot(_top), 180.0, {"wide": LoadMoves.WIDE_OPEN, "then": "hand", "at": stand, "th": LoadMoves.OUT_TH, "busy": ["F"]})
		_sitter.from = _sit_from
		_sitter.till = _sit_from + _sitter.length
		_sitter.ready(_sit_from)
		_times.stand = _sitter.down
		_times.close = _sitter.till
		_shift_ride(_sitter.till + _packer.close_time)
		var over := _top - _stand   # (off the car door's spot to the stairs' middle: they rode down beside the rail, owner 2026-12-23)
		_packer.leave = Vector2(over.dot(along), over.dot(_packer.to_front.rotated(Vector3.UP, _packer.stairs)))
		_packer.fetch(float(_times.close), float(_times.ride), float(_times.walk), LoadMoves.OUT_TH)
		_packer.ready(float(_times.close))


func _pack_frame() -> void:
	if not _tourist:   # (the arms are the moves' own)
		if _boarding and not _carry_moving:
			_carry_moving = true
			(_packer as BagMoves).taken_over(_t, _carry.global_transform)
		Models.hold_weight(_person, "phone", 0.0)
		Models.hold_weight(_person, "look", 0.0)
	if _boarding:
		_pack_board()
	else:
		_pack_alight()


func _pack_board() -> void:
	if _ik:
		_ik.influence = 0.0
	var gone := _t - float(_times.open) - _packer.throw_at
	if _t < float(_times.sit):
		_car_door(_packer.value("door", _t))
		_packer.frame(_t)
	elif not _passenger_done:
		_packer.mute()
		_sit_step(_sitter, _t >= float(_times.inside))
	if gone <= 0.0:
		_packer.fly(0.0, Transform3D())
		return
	var bench: Node3D = car.call("bench")
	if not bench:
		bench = car.call("bench_prop", _carry_kind)
	var lies := _packer.fly(gone, bench.global_transform, _in_doorway(0.3, 0.04, 0.58))
	bench.visible = lies
	_carry.visible = not lies


## World: a spot in the car near the open door (car body space, `x` towards that side).
func _in_doorway(x: float, y: float, z: float) -> Vector3:
	return (_door.get_parent() as Node3D).to_global(Vector3(signf(_door.position.x) * x, y, z)) if _door else _top


func _pack_alight() -> void:
	if not _passenger_done:
		_seat_passenger()
		_person.visible = true
	if _ik:
		_ik.influence = 0.0
	if _t < float(_times.close):
		var bench: Node3D = car.call("bench")
		if bench:
			_bench_at = bench.global_transform
			car.call("bench_prop", "")
		_sit_step(_sitter)
		var from := _sitter.down - 0.9   # (off the bench as they get up, after them out of the doorway)
		_packer.drag(clampf((_t - from) / (float(_times.close) - 0.2 - from), 0.0, 1.0), _bench_at, _in_doorway(0.75, 0.0, 0.62))
		_carry.visible = true
		_packer.hold("F", _packer.loop_now(), _ease(clampf((_t - from + 0.5) / 0.5, 0.0, 1.0)))
	elif _t < float(_times.walk):
		_sit_done(_sitter)
		if _ik:
			_ik.active = false
		if _t < float(_times.ride):
			_car_door(_packer.value("door", _t))
		_packer.frame(_t)
	else:   # off, the thumbs under the straps
		if _ik:
			_ik.active = true
		_alight_person()
		var ap := _person.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			ap.advance(get_process_delta_time())
		_arms(0.0)
		_packer.arms(_t)
		_packer.wear()
	_carry.visible = _person.visible


## Each frame of the stairs scene: the carried prop hangs from the hand (upright, long side along the way
## they face); boarding, it goes onto the bench as they turn at the door; getting out it comes off the
## bench into the hand as they stand on the top step.
func _carry_frame() -> void:
	if _cup and is_instance_valid(_cup):   # upright inside the curled fingers, in front of the palm (as PaxActing._place_cup)
		var csc := _person.scale.x
		var c: Array = CUP_GRIP["f" if _female_body(_person) else "m"].cup
		var palm := (_cup_hand.global_basis.orthonormalized() * _cup_palm()).normalized()
		var along := (_cup_mid.global_position - _cup_hand.global_position).normalized()
		var across := along.cross(palm).normalized()
		var sk := Models._skeleton(_person)
		var thumb := _person.global_transform * sk.get_bone_global_pose(sk.find_bone("Thumb1." + _cup_hand.bone_name.get_extension())).origin
		if across.dot(thumb - _cup_hand.global_position) < 0.0:
			across = -across
		var mid := _cup_hand.global_position.lerp(_cup_mid.global_position, 0.6) \
			+ (palm * float(c[0]) + along * float(c[1]) + across * float(c[2]) + Vector3.UP * float(c[3])) * csc / 100.0
		var turn := Basis(Vector3.UP, _person.rotation.y) * Basis(Vector3.RIGHT, -deg_to_rad(c[4])) \
			* Basis(Vector3.BACK, deg_to_rad(c[5])) * Basis(Vector3.UP, deg_to_rad(c[6]))
		_cup.global_transform = Transform3D(turn.scaled(Vector3.ONE * csc), mid - turn.y * PaxProps.CUP_H * 0.45 * csc)
		_cup.visible = _person.visible
	if not _carry or not is_instance_valid(_carry):
		return
	if _carry_kind == "handbag" or _carry_kind == "clutch":
		_vip_carry_frame()
		return
	if _carry_kind == "stick":
		_stick_frame()
		return
	if _packer and (_tourist or not _boarding or _t >= float(_times.open)):
		if _boarding and _t < float(_times.open):
			_packer.wear()
			_carry.visible = _person.visible
		elif not _boarding and _t < float(_times.slide):
			_carry.visible = false
		return
	var sc := _person.scale.x
	var grip := _carry_hand.global_position + Vector3.DOWN * 0.07 * sc
	# (the sports bag hangs lengthwise, its long side front to back (owner); its long side is local x)
	var held := Transform3D(Basis(Vector3.UP, _person.rotation.y + (PI * 0.5 if _carry_kind == "bag" else 0.0)).scaled(Vector3.ONE * sc),
		grip + Vector3.DOWN * PaxProps.carry_top(_carry_kind) * sc)
	_bench_move(held)


## Where a carried prop sits on the bench (world), without making it there.
func _bench_spot() -> Vector3:
	var consts: Dictionary = car.get_script().get_script_constant_map()
	var body: Node3D = car.get("_body")
	return body.global_transform * (consts.PASSENGER_SEAT + consts.BENCH_SPOT * float(consts.PASSENGER_SCALE))


## The carried prop at `held` (world) on foot; onto the bench or off it at the open door.
func _bench_move(held: Transform3D) -> void:
	var bench: Node3D = car.call("bench")
	if _sitter and _boarding and _sitter.stow != "":   # (getting in the new way: put down as the moves' "put" track says)
		var k := _sitter.value("put", _t)
		if k <= 0.0:
			_carry.global_transform = held
			_carry.visible = _person.visible
			return
		if not bench:   # (let go: it flies on from where it left the hand, in a low arc)
			bench = car.call("bench_prop", _carry_kind)
			_carry_from = _carry.global_transform
		bench.visible = k >= 1.0
		_carry.visible = k < 1.0 and _person.visible
		var xf := _carry_from.interpolate_with(bench.global_transform, k)
		xf.origin += Vector3.UP * 0.12 * sin(PI * k)
		_carry.global_transform = xf
		return
	if _boarding:   # (the Shady's bag, up to the car door: BagMoves has it from there)
		if not bench:
			_carry.global_transform = held
			_carry.visible = _person.visible
		return
	var swap := float(_times.close)
	if _t < swap:   # still on the bench
		_carry.visible = false
		if not bench:
			car.call("bench_prop", _carry_kind)
		return
	var u := _ease(clampf((_t - swap) / CARRY_MOVE, 0.0, 1.0))
	if bench:
		_carry_from = bench.global_transform
		car.call("bench_prop", "")
	_carry.global_transform = _carry_from.interpolate_with(held, u)
	_carry.visible = _person.visible


## The VIP's bag each frame: carried (her handbag swinging under the forearm, his clutch upright in the hand
## against the thigh), onto the lap as they sit down (boarding) and off it as they stand up (getting out).
func _vip_carry_frame() -> void:
	var dt := _t - _carry_t if _carry_t >= 0.0 else 0.0
	_carry_t = _t
	var sc := _person.scale.x
	var lap := _person.global_transform * PaxActing.lap_spot(_person)
	var u := _lap_u()   # on the lap: 1
	_vip_hold = 1.0 - u
	_carry.visible = _person.visible
	if _carry is SwingBag:
		var bag := _carry as SwingBag
		var w := _carry_hand.global_position
		var e := _carry_elbow.global_position
		var point := e.lerp(w, CROOK_ALONG) + Vector3.UP * 0.03 * sc
		bag.swing(point, dt, sc)
		var hang := bag.hang_xf(point, w - e, sc)
		bag.global_transform = lap
		bag.model.global_transform = hang.interpolate_with(lap * bag.lap_local(), u) if u > 0.0 else hang
		bag.step(dt, u < 0.35)
		return
	# Held by its top edge (owner): the long side level, front to back; the flap's clasp edge on top, in the
	# fingers, a little below the wrist.
	var c := PaxProps.CLUTCH_SIZE
	var side := Vector3.RIGHT.rotated(Vector3.UP, _person.rotation.y)
	var fwd := Vector3.FORWARD.rotated(Vector3.UP, _person.rotation.y)
	var held := Transform3D(Basis(fwd, side, fwd.cross(side)).scaled(Vector3.ONE * sc),
		_carry_hand.global_position + (Vector3.DOWN * (CLUTCH_GRIP + c.z * 0.5) - side * c.y * 0.5) * sc)
	# Glued to the hand (owner: no shaking): once the arm is fully in its carrying pose (a few frames in, so
	# the wrist attachment has caught up), the clutch keeps that spot in the wrist's own frame.
	var wrist := _carry_hand.global_transform
	if u <= 0.0:
		_clutch_frames += 1
		if _clutch_frames == 3:
			_clutch_local = wrist.affine_inverse() * held
	if _clutch_frames >= 3:
		held = wrist * _clutch_local
	_carry.global_transform = held.interpolate_with(lap, u)


## The Elder each frame (ElderBody.Stick: the stick, the feet one by one, the arm with the stick); sitting
## down the stick goes between the knees (as PaxActing has it).
func _stick_frame() -> void:
	var dt := maxf(_t - _carry_t, 0.0) if _carry_t >= 0.0 else 0.0
	_carry_t = _t
	_carry.visible = _person.visible
	var u := _lap_u()   # between the knees: 1
	_vip_hold = 1.0 - u
	if not _stick:
		return
	var at := _person.global_position
	var riding := _t >= float(_times.ride) and _t < float(_times.open if _boarding else _times.walk)
	var carried := at - _stick_at if riding and _stick_at != Vector3.INF else Vector3.ZERO
	_stick_at = at
	if u > 0.0:   # (standing up again it starts beside them)
		_stick.forget()
	_stick.hold = 1.0 - u
	var by_moves := _sitter != null and not _sitter.done and (_t >= _sit_from)
	_stick.own_feet = not by_moves
	_stick.step(dt, carried)
	if not by_moves:
		Models.pose(_person, 0.0)
	elif u > 0.0:
		_carry.global_transform = _carry.global_transform.interpolate_with(_person.global_transform * PaxActing.stick_spot(_person), u)


## Swings the taxi's rear door on the stop side (0 shut .. 1 open).
func _car_door(amount: float) -> void:
	if _door:
		TaxiDoors.open(_door, amount)
		_door_now = amount


## The door's sounds, once a frame by where it ended up (owner 2026-12-25: the couple's two scores each set the door
## every frame, and every change between them opened and slammed it).
func _door_sound() -> void:
	if not _door:
		return
	var amount := _door_now
	# Opening = swinging outwards past a few centimetres. (It used to be any amount above zero, so
	# the last few frames of a closing swing set off open + slam over and over: the stuttering slam.)
	if not _door_open and amount > 0.03 and amount > _door_prev:
		_door_open = true
		Sfx.play("fs/door_open", 5.0, randf_range(0.95, 1.05))
	elif _door_open and amount < 0.12 and amount < _door_prev:
		# The swing eases in slowly at the very end: the slam goes off as it reaches the frame.
		_door_open = false
		Sfx.play("fs/door_close", -5.0, randf_range(0.95, 1.05), "Effects", 0.2)   # the file starts with ~0.23 s of quiet
	_door_prev = amount


## Along the walking path (_path) by distance, facing where they're going; round a corner they turn
## gradually over CORNER metres either side of it instead of snapping.
const CORNER := 0.45
func _walk(u: float) -> void:
	var d := u * _path_length()
	for i in _path.size() - 1:
		var seg := _path[i].distance_to(_path[i + 1])
		if d <= seg or i == _path.size() - 2:
			_person.global_position = _path[i].lerp(_path[i + 1], clampf(d / maxf(seg, 0.001), 0.0, 1.0))
			var here := _path[i + 1] - _path[i]
			if i < _path.size() - 2 and d > seg - CORNER:     # coming up to the next corner
				var k := 0.5 * smoothstep(seg - CORNER, seg, d)
				_turn(here, _path[i + 2] - _path[i + 1], k)
			elif i > 0 and d < CORNER:                        # just round the last one
				_turn(_path[i] - _path[i - 1], here, 0.5 + 0.5 * smoothstep(0.0, CORNER, d))
			else:
				_face(here)
			return
		d -= seg


## The point at `u` (0..1) along the walking path.
func _path_at(u: float) -> Vector3:
	var d := u * _path_length()
	for i in _path.size() - 1:
		var seg := _path[i].distance_to(_path[i + 1])
		if d <= seg or i == _path.size() - 2:
			return _path[i].lerp(_path[i + 1], clampf(d / maxf(seg, 0.001), 0.0, 1.0))
		d -= seg
	return _path[_path.size() - 1]


func _path_length() -> float:
	var total := 0.0
	for i in _path.size() - 1:
		total += _path[i].distance_to(_path[i + 1])
	return total


## The building door's sounds and the drunk's head on its post (owner's picks, 2026-12-29). Each file's clunk falls where the
## door stops: it comes 0.45 s into the opening one, 0.6 s into the closing one.
const GATE_CLUNK := 0.12
func _gate_sounds() -> void:
	var was := _gate_heard
	_gate_heard = _t
	if _t - was > 0.25:   # (skipped: nothing of what was jumped over)
		return
	var now := func(at: float) -> bool: return was < at and _t >= at
	if now.call(float(_times.get("door_open", INF)) + GATE_CLUNK):
		Sfx.play("el/stop_door_open", -9.0, randf_range(0.97, 1.03))
	if now.call(float(_times.get("door_close", INF))):
		Sfx.play("el/stop_door_close", -7.0, randf_range(0.97, 1.03))
	if _drunk and not _boarding and now.call(float(_times.walk) + TipsyBody.stretch(TipsyBody.KNOCK, TipsyBody.FLOOR_PACE)):
		Sfx.play("el/head_knock", -3.0)


## The building's sliding door: open between door_open and door_close (DOOR_TIME to slide).
func _update_door() -> void:
	if _gate.is_empty() or not is_instance_valid(_gate.door):
		return
	var o := _ease(_phase("door_open", DOOR_TIME)) * (1.0 - _ease(_phase("door_close", DOOR_TIME)))
	(_gate.door as Node3D).global_position = _door_shut + (_gate.slide as Vector3) * o
	_gate_sounds()
	if _gate.has("glow"):   # the light through the doorway: shaped and cut by the door
		(_gate.glow as ShaderMaterial).set_shader_parameter("open", o)
		(_gate.light as OmniLight3D).light_energy = 1.8 * o


func _seat_passenger() -> void:
	_passenger_done = true
	if _boarding:
		car.call("set_passenger", true, _shirt, _skin)
		seated.emit()
		if _couple:   # the other one is still outside
			var seated: Node3D = car.call("passenger_part", _part2)
			if seated:
				seated.visible = false
	else:
		car.call("set_passenger", false)


## How much lower the taxi hovers at the stairs for the short Old-Timers (owner 2026-12-23), so the seat and the door are
## nearer the landing.
const ELDER_LOW := 0.1
func _low() -> float:
	return ELDER_LOW if not _couple and str(car.get("passenger_type")) == "ELDER" and not "--no-elder-low" in OS.get_cmdline_user_args() else 0.0


## The landing's top in car space.
func _land_y() -> float:
	return float(fit.top_y) + _low()


## Where the taxi stops for the stairs (_to), the stairs' top (_stand, _top), from `fit`.
func _place_taxi() -> void:
	var door := Vector3(float(fit.top_x), _land_y(), float(fit.top_z) + float(fit.forward))
	var centre := _foot + _side * (STAIR_RUN + float(fit.top_x)) + Vector3.UP * (CAR_ABOVE - _low())
	_to = Transform3D(Basis(Vector3.UP, _yaw0), centre)
	_to.origin -= _to.basis.z * (float(fit.forward) + AHEAD)   # (the stairs stay where they are)
	var stand := _to * (door * Vector3(_sgn, 1.0, 1.0))
	if float(fit.yaw) != 0.0:   # turned round the stairs' top
		var r := Transform3D(Basis(Vector3.UP, deg_to_rad(float(fit.yaw))), Vector3.ZERO)
		_to = Transform3D(Basis.IDENTITY, stand) * r * Transform3D(Basis.IDENTITY, -stand) * _to
	_top = _to * (door * Vector3(_sgn, 1.0, 1.0))
	# (interim, until the new moves: they walk along the landing to just behind the door and stand there)
	_stand = _to * (Vector3(LAND_AT_DOOR.x, _land_y(), LAND_AT_DOOR.z) * Vector3(_sgn, 1.0, 1.0))


## The studio changed `fit` mid-scene: the taxi and the stairs move, the scene's timing stays.
func refit() -> void:
	_place_taxi()
	if _stairs:
		_stairs.free()
	_build_stairs()


func _build_stairs() -> void:
	_stairs = Node3D.new()
	add_child(_stairs)
	_steps.clear()
	_step_at.clear()
	_scroll = 0.0
	_noses.clear()
	var metal := Deck.material(Deck.Kind.SIDE, Color(0.32, 0.33, 0.36))
	var d := _foot - _top
	var hdir := Vector3(d.x, 0, d.z).normalized()          # door -> foot, flat
	var across := Vector3.UP.cross(hdir)
	var tread_basis := Basis(across, Vector3.UP, hdir)
	var depth := STAIR_RUN / STAIR_STEPS * 1.08
	_pitch = d.length() / STAIR_STEPS
	_belt_stop = 2.0 * COAST * _pitch / _ride_speed
	var ribs := Deck.material(Deck.Kind.RIBS, Color(0.3, 0.31, 0.34), Vector3(STAIR_WIDTH, 0.05, depth - STRIP))
	_build_landing(metal, depth)
	for i in STAIR_STEPS + 2:
		var step := Node3D.new()
		step.basis = tread_basis
		_stairs.add_child(step)
		# (the strip has its edge to itself: sharing a face with the metal, the two flickered)
		_box(step, Vector3(STAIR_WIDTH, 0.05, depth - STRIP), Vector3(0, -0.025, -STRIP / 2.0), ribs)
		_box(step, Vector3(STAIR_WIDTH - 0.01, 0.032, STRIP), Vector3(0, -0.034, depth / 2.0 - STRIP / 2.0 - 0.005), metal)
		var nose := StandardMaterial3D.new()
		nose.albedo_color = Color(0.3, 0.95, 1.0)
		nose.emission_enabled = true
		nose.emission = Color(0.3, 0.95, 1.0)
		_box(step, Vector3(STAIR_WIDTH, 0.02, STRIP), Vector3(0, -0.01, depth / 2.0 - STRIP / 2.0), nose)   # (flush with the tread)
		_noses.append(nose)
		_steps.append(step)
		_step_at.append(float(i) / STAIR_STEPS)
	# Side beams and glowing handrails, scaled along the stairs as they slide out.
	_rails = Node3D.new()
	_stairs.add_child(_rails)
	_rails.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), _top)
	var length := d.length()
	var slope := asin(clampf(-d.y / maxf(length, 0.01), -1.0, 1.0))
	# RAIL_H straight above the treads, in the rails' frame (-Z down the stairs, Y square to them).
	var rail_at := Vector3(0, RAIL_H * cos(slope), -length / 2.0 + RAIL_H * sin(slope))
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.3, 0.7)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.3, 0.7)
	glow.emission_energy_multiplier = 2.5
	for x in [-RAIL_SIDE, RAIL_SIDE]:
		_box(_rails, Vector3(0.06, 0.14, length), Vector3(x, -0.08, -length / 2.0), metal)
		_box(_rails, Vector3(0.035, 0.035, length), rail_at + Vector3(x, 0, 0), glow)   # at hand height
	_stairs_hum = Sfx.loop("fs/engine_turbine", _stairs)
	_stairs_e = 0.0
	_extend_stairs(0.0)


## The landing along the car's side (LAND_*): a plate sliding out from under the sill (_landing scales from its inner
## edge). The top tread lies level in a notch in its outer edge, the treads run in under it from there (_extend_stairs);
## cyan strips along the outer edge and both ends.
func _build_landing(metal: Material, depth: float) -> void:
	var y := _land_y()
	var x0 := float(fit.land_in)
	var x1 := float(fit.top_x) + depth / 2.0 + 0.006   # (just past the top tread's edge: in one plane they flickered)
	var z0 := float(fit.land_front)
	var z1 := float(fit.top_z) + float(fit.forward) + STAIR_WIDTH / 2.0 + NOTCH_GAP + NOTCH_RIM
	_landing = Node3D.new()
	_stairs.add_child(_landing)
	_landing.global_transform = _to * Transform3D(Basis.IDENTITY, Vector3(x0 * _sgn, y, 0.0))
	var w := x1 - x0
	var plate := Node3D.new()   # (+x = out, either side)
	plate.scale.x = _sgn
	_landing.add_child(plate)
	# The notch for the top tread (owner 2026-12-24: they stepped onto the plate's edge and it turned into a moving stair).
	var mid := float(fit.top_z) + float(fit.forward)
	var half := STAIR_WIDTH / 2.0 + NOTCH_GAP
	var n0 := mid - half
	var n1 := mid + half
	var wn := float(fit.top_x) - depth / 2.0 - 0.006 - x0
	var g := STRIP
	# (each box: x from, to, z from, to. The strips have the edges to themselves; the metal under them stands back 5 mm)
	var slab := func(xa: float, xb: float, za: float, zb: float, y_mid: float, h: float, mat: Material) -> void:
		_box(plate, Vector3(xb - xa, h, zb - za), Vector3((xa + xb) / 2.0, y_mid, (za + zb) / 2.0), mat)
	for m: Array in [[0.0, wn, z0 + g, z1 - g], [wn, w - g, z0 + g, n0], [wn, w, n1, z1 - g]]:
		slab.call(m[0], m[1], m[2], m[3], -0.022, 0.05, metal)
	for m: Array in [[0.0, wn - 0.005, z0 + 0.005, z1 - 0.005], [wn - 0.005, w - 0.005, z0 + 0.005, n0 - 0.005],
			[wn - 0.005, w - 0.005, n1 + 0.005, z1 - 0.005]]:
		slab.call(m[0], m[1], m[2], m[3], -0.032, 0.028, metal)
	# (the tread plate on top, a shade darker; one pattern over its two boxes)
	var dark := Deck.material(Deck.Kind.TREAD_PLATE, Color(0.24, 0.25, 0.28), Vector3.ZERO, 0.0, Deck.Stripes.FRONT, true)
	slab.call(0.06, wn - 0.05, z0 + 0.06, z1 - 0.06, 0.004, 0.006, dark)
	slab.call(wn - 0.05, w - 0.06, z0 + 0.06, n0 - 0.05, 0.004, 0.006, dark)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.3, 0.95, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.3, 0.95, 1.0)
	glow.emission_energy_multiplier = 1.5
	Sonar.apply(glow)
	# (the outer edge up to the notch and both ends; none round the notch: too many lines, owner 2026-12-24)
	for m: Array in [[w - g, w, z0, n0], [0.0, w - g, z0, z0 + g], [0.0, w, z1 - g, z1]]:
		slab.call(m[0], m[1], m[2], m[3], -0.007, 0.02, glow)


## How far (m) the treads have run at scene time `t`: still until the first one steps on (_times.ride), up
## to speed in BELT_START, coasting to a stop from _times.belt_stop.
func _belt(t: float) -> float:
	var on := t - float(_times.ride)
	if on <= 0.0:
		return 0.0
	var off := float(_times.belt_stop) - float(_times.ride)
	var a := minf(on, BELT_START)
	var slow := clampf(on - off, 0.0, _belt_stop)
	return _ride_speed * (a * a / (2.0 * BELT_START) + maxf(0.0, minf(on, off) - BELT_START)
		+ slow - slow * slow / (2.0 * _belt_stop))


## The treads' loop in stair lengths: one more than fits on the stairs, and one under the landing.
func _loop() -> float:
	return (STAIR_STEPS + 2.0) / STAIR_STEPS


## How fast they run now, 0..1 of _ride_speed.
func _belt_speed() -> float:
	return clampf((_t - float(_times.ride)) / BELT_START, 0.0, 1.0) \
		* (1.0 - clampf((_t - float(_times.belt_stop)) / _belt_stop, 0.0, 1.0))


## 0..1 along the stairs for someone who stepped on at _times[from]: carried by the treads.
func _ridden(from: String) -> float:
	return clampf((_belt(_t) - _belt(float(_times[from]))) / maxf(_top.distance_to(_foot), 0.1), 0.0, 1.0)


## 0 = tucked inside the taxi, 1 = reaching the ground: the landing slides out first (LAND_SHARE), then the stairs.
func _extend_stairs(e_all: float) -> void:
	_stairs.visible = e_all > 0.01
	_landing.scale.x = maxf(_ease(clampf(e_all / LAND_SHARE, 0.0, 1.0)), 0.001)
	var e := clampf((e_all - LAND_SHARE * 0.75) / (1.0 - LAND_SHARE * 0.75), 0.0, 1.0)
	_rails.visible = e > 0.01
	# The treads run like an escalator under the people on them (_belt): up into the taxi when boarding,
	# down out of it when alighting. A tread leaving one end comes back at the other (under the landing
	# at the top, from the floor at the bottom).
	var speed := 0.0
	if _times.has("belt_stop"):   # (not while play_stairs() is still building them)
		_scroll = fposmod((-1.0 if _boarding else 1.0) * _belt(_t) / maxf(_top.distance_to(_foot), 0.1), _loop())
		speed = _belt_speed()
	for i in _steps.size():
		var under := 1.0 / STAIR_STEPS + 0.0001
		var at := fposmod(_step_at[i] + _scroll + under, _loop()) - under   # (0 = level in the landing's notch, 1 = the floor; below 0: on in under the landing)
		_steps[i].visible = e > 0.01 and at <= 1.0 + 0.5 / STAIR_STEPS   # (on down into the floor, then back to the top)
		if at >= 0.0:
			_steps[i].global_position = _top.lerp(_foot, at * e)
		else:
			_steps[i].global_position = _top + (_foot - _top) * Vector3(1, 0, 1) * at * e
		# (a bit lower as they get to the landing: in under it just below its top, the two flickered)
		_steps[i].global_position.y -= NOTCH_DEEP * clampf(1.0 - at * STAIR_STEPS, 0.0, 1.0)
		# (and the one under the landing lower still: at rest its lit edge lay level in the top tread's back edge and flickered)
		_steps[i].global_position.y -= UNDER_DEEP * clampf(-at * STAIR_STEPS, 0.0, 1.0)
		_noses[i].emission_energy_multiplier = 1.0 + 0.5 * speed   # (steady, a touch brighter while they run: no blinking, owner)
	_rails.scale = Vector3(1.0, 1.0, maxf(e, 0.001))
	# Motor: a higher whine while the stairs slide out / in; while out it spins up and down with the treads,
	# nearly silent when they stand.
	var sliding := absf(e - _stairs_e) > 0.0005
	_stairs_e = e
	if _stairs_hum:
		var k := 1.0 - exp(-get_process_delta_time() * 10.0)
		_stairs_hum.pitch_scale = lerpf(_stairs_hum.pitch_scale, 1.15 if sliding else lerpf(0.45, 0.85, speed), k)
		var db := (-12.0 if sliding else lerpf(-45.0, -16.0, sqrt(speed))) if e > 0.01 else -80.0
		_stairs_hum.volume_db = lerpf(_stairs_hum.volume_db, db, k)


func _face(dir: Vector3) -> void:
	if Vector2(dir.x, dir.z).length() > 0.01:
		_person.rotation.y = atan2(-dir.x, -dir.z)


func _play(anim: String) -> void:
	if _person.has_meta("elder"):   # (their walk: _stick_frame)
		_anim = "pose"
		return
	if anim != _anim:
		_anim = anim
		Models.play(_person, anim)


## Still pose (see Models.pose); the next _play() lets the animation run again.
func _hold_pose(sit: float, duck: float, together: float) -> void:
	if _anim == "Walk":
		_stride_from(_person)
	_anim = "pose"
	Models.pose(_person, sit, duck, together)
	_stride_out(_person)


const STRIDE_OUT := 0.32   # s from the last stride of a walk to standing still (owner 2026-12-24: feet together in one frame)


## Remembers the walk's pose as it is now ...
func _stride_from(p: Node3D) -> void:
	var sk := Models._skeleton(p)
	if not sk:
		return
	var was: Array[Transform3D] = []
	for b in sk.get_bone_count():
		was.append(sk.get_bone_pose(b))
	p.set_meta("stride", [_t, was])


## ... and goes on from it into the pose just set.
func _stride_out(p: Node3D) -> void:
	if not p.has_meta("stride"):
		return
	var from: Array = p.get_meta("stride")
	var u := (_t - float(from[0])) / STRIDE_OUT
	if u >= 1.0 or u < 0.0:
		p.remove_meta("stride")
		return
	var sk := Models._skeleton(p)
	var k := smoothstep(0.0, 1.0, u)
	for b in sk.get_bone_count():
		var a: Transform3D = from[1][b]
		sk.set_bone_pose_position(b, a.origin.lerp(sk.get_bone_pose_position(b), k))
		sk.set_bone_pose_rotation(b, a.basis.get_rotation_quaternion().slerp(sk.get_bone_pose_rotation(b), k))


## Getting out they face the way the car points, turned 15 degrees in towards the driver, so the hand
## pushing the door shut swings in front of the body (owner 2026-12-13; a 3/4 turn out had it behind).
const ALIGHT_IN := 15.0
func _alight_facing() -> Vector3:
	var out := _foot - _top
	var o := Vector3(out.x, 0, out.z).normalized()
	return (_forward() * cos(deg_to_rad(ALIGHT_IN)) - o * sin(deg_to_rad(ALIGHT_IN))).normalized()


## Horizontal direction the stopped taxi points in.
func _forward() -> Vector3:
	var fwd := -_to.basis.z
	return Vector3(fwd.x, 0, fwd.z).normalized()


## 0..1 through the phase that starts at _times[name] and lasts `length` seconds.
func _phase(phase_name: String, length: float) -> float:
	return clampf((_t - float(_times[phase_name])) / maxf(length, 0.01), 0.0, 1.0)


## Turns from facing `from` to facing `to` (horizontal directions).
func _turn(from: Vector3, to: Vector3, k: float) -> void:
	_person.rotation.y = lerp_angle(atan2(-from.x, -from.z), atan2(-to.x, -to.z), k)


# ---------------------------------------------------------------- station landing

const DOCK_STAY := 1.6                    # on the pad: the pump runs, the meal is handed over, ...
                                          # (the service may hold it longer: dock_hold)
const DOCK_OUT := 1.4                     # lifting off and backing out in front of the pad
const DOCK_FADE := 0.3                    # share of the pod stay spent fading out (and again in)

## The taxi glides down onto a station's pad (`land`) and waits there for the player: G / Enter
## runs `serve` (only if `can_serve`), W flies on without it. Then it lifts off to hover in front
## of the pad (`off`). `pad`: centre of the pad's top (camera aim). `card`: the choice
## {title, lines, options} (HudKit.choice_card), shown above the bottom bar once it's down.
func play_dock(land: Transform3D, off: Transform3D, pad: Vector3, card: Dictionary, can_serve: bool,
		serve: Callable) -> void:
	_begin("dock", Callable(), "service")
	_from = car.global_transform
	_from.basis = _from.basis.orthonormalized()
	_to = land
	_dock_off = off
	_serve = serve
	_served = false
	_dock_can = can_serve
	_dock_choice = -1
	_stay = DOCK_STAY
	_dock_fade = false
	_at_black = Callable()
	if _dock_card:
		_dock_card.queue_free()
	_dock_card = HudKit.choice_card(str(card.get("title", "")), card.get("lines", []), card.get("options", []))
	_dock_card.visible = false
	_ui.add_child(_dock_card)
	var a := _from.origin
	var d := land.origin
	var out := -off.basis.z                   # the pad's open side
	var fwd := -_from.basis.z
	var dist := a.distance_to(d)
	_dock_in = clampf(dist / 14.0, 1.6, 3.6)
	_dock_end = _dock_in + DOCK_STAY + DOCK_OUT
	# Carry on the way it was flying for a bit, then come in over the open front and settle from above.
	_dock_c1 = a + Vector3(fwd.x, 0, fwd.z).normalized() * minf(dist * 0.3, 14.0)
	_dock_c2 = d + out * 9.0 + Vector3.UP * 2.5   # (low enough to come in under the filling station's roof)
	# A camera out to the side of the open front, a little above the pad.
	var side := out.cross(Vector3.UP)
	_look = pad + Vector3.UP * 1.5
	_dock_cam = _free(pad + Vector3.UP * 3.0, pad + (out * 16.0 + side * 3.5 + Vector3.UP * 3.8 if card.get("roof", false) \
		else out * 13.0 + side * 11.0 + Vector3.UP * 6.0))   # (the filling station: in under its roof, between the posts)
	_place_cam(_dock_cam)
	_act_out = false


func _dock_frame() -> void:
	var xf: Transform3D
	if _t < _dock_in:
		var u := _ease(clampf(_t / _dock_in, 0.0, 1.0))
		var w := 1.0 - u
		var pos := _from.origin * (w * w * w) + _dock_c1 * (3.0 * w * w * u) + _dock_c2 * (3.0 * w * u * u) \
			+ _to.origin * (u * u * u)
		xf = Transform3D(_from.basis.slerp(_to.basis, _ease(clampf(_t / (_dock_in * 0.8), 0.0, 1.0))), pos)
	elif _dock_choice < 0:
		# Down on the pad: wait for the player's choice (time stands still here).
		if not _served:
			_served = true
			Sfx.play(Sfx.variant("k/impactMetal_heavy_", 5), -16.0, 1.3)   # touchdown
		_t = _dock_in
		_show_dock_card(true)
		xf = _idle_on_pad()
		if _key_wait > 0.0:
			pass
		elif _dock_can and (Input.is_action_just_pressed("use") or Input.is_action_just_pressed("confirm")):
			_dock_choice = 1
			_show_dock_card(false)
			if _serve.is_valid():
				_serve.call()
		elif Input.is_action_just_pressed("throttle") or (not _dock_can and Input.is_action_just_pressed("confirm")):
			_dock_choice = 0
			_show_dock_card(false)
			_t = _dock_in + _stay   # straight off again
	elif _t < _dock_in + _stay:
		xf = _to if _act else _idle_on_pad()   # the pump runs / the meal is handed over / lights out in the pod
		if _act:
			_act.frame(_t - _dock_in)
			if _act.fades:
				_fade.color.a = clampf((_t - _dock_in - _stay) / ACT_FADE + 1.0, 0.0, 1.0)
		if _dock_fade:   # the pod: out to black, the night passes, back in
			var k := (_t - _dock_in) / _stay
			_fade.color.a = clampf(minf(k, 1.0 - k) / DOCK_FADE, 0.0, 1.0)
			if k >= 0.5:
				_run_at_black()
	else:
		var after := _t - _dock_in - _stay
		if _act:   # back at the wheel (the night has passed, if they slept)
			_act_out = _act.fades
			_stop_act()
			_run_at_black()
			_look = _to.origin
			_place_cam(_dock_cam)
		if _act_out:
			_fade.color.a = 1.0 - clampf((after - 0.1) / ACT_FADE, 0.0, 1.0)
			after = maxf(after - ACT_FADE, 0.0)
		elif _dock_fade:
			_fade.color.a = 0.0
		var u := _ease(clampf(after / DOCK_OUT, 0.0, 1.0))
		xf = _to.interpolate_with(_dock_off, u)
		xf.origin.y += sin(PI * u) * 1.5                    # a little hop off the pad
	car.global_transform = xf
	var body: Node3D = car.call("body")
	body.transform = body.transform.interpolate_with(Transform3D.IDENTITY, 0.1)
	if _act:
		var v := _act.view()
		_look = v[1]
		_place_cam(v[0])
	else:
		_look = _look.lerp(car.global_position, 0.06)
		_place_cam(_cam.global_position)
	if _t >= _dock_end:
		car.call("place", _dock_off)
		_end_scene()


## The station's choice card, centred just above the bottom bar.
func _show_dock_card(on: bool) -> void:
	if not _dock_card:
		return
	_dock_card.visible = on
	(_bars[1].get_child(0) as Label).visible = not on   # "Enter: skip": with the card up Enter means yes, after it it skips again
	if on:
		var vs := get_viewport().get_visible_rect().size
		_dock_card.reset_size()
		_dock_card.position = Vector2((vs.x - _dock_card.size.x) / 2.0, _bars[1].position.y - _dock_card.size.y - 24.0)


## RideTalk's subtitle strip (drawn over the cut-in) keeps its bottom edge above this y: the top of the
## station's choice card while it is up, else no limit.
func subtitle_floor() -> float:
	if _dock_card and _dock_card.visible and _ui.visible:
		return _dock_card.position.y - 12.0
	return INF


## Called by the station's service (inside `serve`): stay on the pad `seconds` (the pump runs as long
## as the tank takes). `fade`: out to black and back in (the pod hotel), `at_black` runs when it's black.
func dock_hold(seconds: float, fade := false, at_black := Callable()) -> void:
	if _kind != "dock":
		if at_black.is_valid():
			at_black.call()
		return
	_stay = seconds
	_dock_fade = fade
	_at_black = at_black
	_dock_end = _dock_in + _stay + DOCK_OUT


const ACT_FADE := 0.6
var _dock_cam := Vector3.ZERO              # where the landing is seen from
var _act_out := false                      # lifting off after a night in the capsule: out of the black


## Called by the station's service: the driver gets out and does it themselves (StationAct). `effect` runs once they are
## back in the taxi, or as the scene is skipped.
func dock_act(act: StationAct, effect := Callable()) -> void:
	if _kind != "dock":
		act.free()
		if effect.is_valid():
			effect.call()
		return
	_act = act
	car.global_transform = _to
	(car.call("body") as Node3D).transform = Transform3D.IDENTITY
	add_child(act)
	_at_black = effect
	_stay = act.length
	_dock_end = _dock_in + _stay + DOCK_OUT + (ACT_FADE if act.fades else 0.0)


func _stop_act() -> void:
	if _act:
		_act.stop()
		_act = null


func _run_at_black() -> void:
	if _at_black.is_valid():
		var c := _at_black
		_at_black = Callable()
		c.call()


## Answers the station's choice from code (tests): true = use it, false = fly on.
func dock_choose(use_it: bool) -> void:
	if _kind != "dock" or _dock_choice >= 0 or _t < _dock_in:
		return
	_show_dock_card(false)
	if use_it and _dock_can:
		_dock_choice = 1
		if _serve.is_valid():
			_serve.call()
	else:
		_dock_choice = 0
		_t = _dock_in + _stay


func _idle_on_pad() -> Transform3D:
	var xf := _to
	xf.origin.y += sin(Time.get_ticks_msec() / 1000.0 * 3.0) * 0.04
	return xf


# ---------------------------------------------------------------- crash

## The totalled taxi sinks slowly in flames. `done` runs under the black screen (the car is swapped there).
func play_crash(done: Callable) -> void:
	_begin("crash", done, "wreck")
	_landed = false
	_swapped = false
	var p := car.global_position
	var b := car.global_transform.basis
	_vel = car.velocity * 0.3
	var flat := Vector3(car.velocity.x, 0, car.velocity.z)
	_drift = flat.normalized() * DRIFT_SIDE if flat.length() > 1.0 else Vector3.ZERO
	_spin_axis = (b.x * randf_range(0.4, 1.0) + b.z * randf_range(-1.0, 1.0)).normalized()
	# A fixed witness camera that doesn't turn: the wreck starts near the top of the frame and
	# sinks down through it. Closer in the smog, where you can't see far.
	var k := 0.6 if p.y < World.SMOG_TOP else 1.0
	_look = p + Vector3.DOWN * 7.0 * k
	_place_cam(_free(p, p + (b.z * 16.0 + b.x * 9.0 + Vector3.UP * 1.0) * k))
	var fx: CarFx = car.get("fx")
	fx.sparks(p, Vector3.UP, 70)
	Sfx.play("k/lowFrequency_explosion_000", -4.0, 0.9)
	Sfx.play(Sfx.variant("k/explosionCrunch_", 3), -7.0, 0.75)
	_fire_sound = Sfx.loop("fs/fire_loop", self)
	car.set_meta("burning", true)   # CarAudio: the engine is dead
	_fire_sound.volume_db = -5.0
	_burning.clear()
	# Fireball, then flames and smoke trailing behind the falling car.
	_burning.append(_particles(true, 40, 0.7, 2.2, 4.0, 11.0, 180.0, Vector3.ZERO,
		[Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.5, 0.1, 0.9), Color(0.4, 0.05, 0.0, 0.0)], 1.0, 2.5))
	_burning.append(_particles(true, 70, 0.8, 1.0, 1.5, 4.0, 25.0, Vector3(0, 5, 0),
		[Color(1.0, 0.9, 0.5, 1.0), Color(1.0, 0.45, 0.05, 0.9), Color(0.5, 0.05, 0.0, 0.0)], 0.5, 1.2))
	# Smoke: thin per puff so overlapping puffs build a soft cloud instead of a dark disc.
	_burning.append(_particles(false, 30, 3.0, 2.6, 3.0, 6.0, 55.0, Vector3(0, 1.5, 0),
		[Color(0.1, 0.09, 0.08, 0.0), Color(0.08, 0.075, 0.07, 0.3), Color(0.22, 0.21, 0.2, 0.0)], 0.8, 4.5))
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.5, 0.15)
	_fire_light.omni_range = 16.0
	_fire_light.light_energy = 12.0
	_fire_light.position = Vector3(0, 1.0, 0)
	car.add_child(_fire_light)
	_burning.append(_fire_light)


func _crash_physics(delta: float) -> void:
	if _landed or _swapped:
		return
	# Lift gone: it settles into a slow, wobbling sink with a little forward drift.
	_vel = _vel.move_toward(_drift + Vector3.DOWN * DRIFT_SINK, 6.0 * delta)
	var hit := car.move_and_collide(_vel * delta)
	var body: Node3D = car.call("body")
	body.rotate(_spin_axis, 0.35 * sin(_t * 1.3) * delta)
	body.rotate_y(0.35 * delta)
	if not hit:
		return
	var n := hit.get_normal()
	if n.y > 0.7:
		# Came down on a roof, ledge or the ground: it stops there and burns.
		_landed = true
		var fx: CarFx = car.get("fx")
		fx.sparks(hit.get_position(), n, 80)
		Sfx.play(Sfx.variant("k/impactMetal_heavy_", 5), -2.0, 0.7)
		_fire_light.light_energy = 14.0
	else:
		# Against a wall (usually what totalled it): scrape down along it instead of sticking.
		_vel = _vel.slide(n) + n * 0.5
		_drift = _drift.slide(n)
		car.move_and_collide(hit.get_remainder().slide(n))


func _crash_frame(delta: float) -> void:
	if _fire_light and not _swapped:
		_fire_light.light_energy = move_toward(_fire_light.light_energy, randf_range(2.5, 4.5), delta * 20.0)
	if _t < CRASH_SWAP_AT:
		_fade.color.a = clampf((_t - CRASH_FADE_AT) / (CRASH_SWAP_AT - CRASH_FADE_AT), 0.0, 1.0)
		if _fire_sound:   # the fire fades with the picture
			_fire_sound.volume_db = -5.0 + linear_to_db(maxf(1.0 - _fade.color.a, 0.001))
	else:
		if not _swapped:
			_swap_car()
		_fade.color.a = 1.0 - clampf((_t - CRASH_SWAP_AT) / (CRASH_END - CRASH_SWAP_AT), 0.0, 1.0)
	if _t >= CRASH_END:
		_end_scene()


## Under the black screen: the wreck goes, the replacement car waits at the leasing depot.
func _swap_car() -> void:
	_swapped = true
	for n in _burning:
		if is_instance_valid(n):
			n.queue_free()
	_burning.clear()
	_fire_light = null
	if _fire_sound:
		_fire_sound.queue_free()
		_fire_sound = null
	car.set_meta("burning", false)
	var d := _done
	_done = Callable()
	if d.is_valid():
		d.call()
	if _pending.is_valid():
		_end_scene()   # the next scene (leaving the depot garage) fades in from this black
		return
	chase_cam.make_current()
	chase_cam.call("snap")


# ---------------------------------------------------------------- leaving a garage

## The car floats out of a garage (`inside` -> `outside`) while a camera out in the street watches.
## Called during another scene, it plays right after it. `fade_in`: starts from a black screen.
func play_leave_garage(inside: Transform3D, outside: Transform3D, fade_in: bool, done := Callable(), type := "home") -> void:
	if busy:
		_pending = func() -> void: play_leave_garage(inside, outside, fade_in, done, type)
		return
	_begin("leave", done, type)
	_from = inside
	_to = outside
	car.call("place", inside)
	_leave_fade = fade_in
	_fade.color.a = 1.0 if fade_in else 0.0
	var out := (outside.origin - inside.origin)
	out = Vector3(out.x, 0, out.z).normalized()
	var away := Vector3(0, 0, signf(outside.origin.z))   # away from the home tower, across the street
	_look = inside.origin.lerp(outside.origin, 0.6)
	# Between the garage and where the car stops, a little off to the side: close enough to see the
	# garage through the smog.
	var cam := outside.origin - out * 6.0 + away * 9.5 + Vector3.UP * 2.0
	if absf(outside.origin.z - inside.origin.z) > 1.0:
		# A small garage against the tower: watch its mouth from along the tower face, then the
		# car comes out and veers away to the street centre.
		cam = Vector3(28.0, inside.origin.y + 3.0, inside.origin.z - away.z * 2.0)
		_look = inside.origin + Vector3(6.0, 0, 0)
		if away.z < 0.0:   # the leasing depot: its mouth is the tower's whole east face, further out
			cam = Vector3(38.0, inside.origin.y + 3.5, 5.0)
	_place_cam(_free(outside.origin, cam))


func _leave_frame() -> void:
	var r := clampf((_t - LEAVE_WAIT) / LEAVE_TIME, 0.0, 1.0)
	# One smooth S: out of the garage mouth, banking into a turn towards the street centre, then
	# banking back the other way onto the street line (a cubic Bezier whose handles point straight
	# out of the mouth and straight along the street). If the two are in line, it's just straight.
	var u := _ease(r)
	var a := _from.origin
	var d := _to.origin
	var fwd := -_from.basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var reach := maxf(absf((d - a).dot(fwd)) * 0.45, 1.0)
	var b := a + fwd * reach
	var c := d - fwd * reach
	var w := 1.0 - u
	var pos := a * (w * w * w) + b * (3.0 * w * w * u) + c * (3.0 * w * u * u) + d * (u * u * u)
	var tangent := (b - a) * (3.0 * w * w) + (c - b) * (6.0 * w * u) + (d - c) * (3.0 * u * u)
	var bend := (c - b * 2.0 + a) * (6.0 * w) + (d - c * 2.0 + b) * (6.0 * u)
	var rot := _from.basis
	if tangent.length() > 0.01:
		rot = Basis.looking_at(Vector3(tangent.x, 0.0, tangent.z), Vector3.UP)
	# Bank into each turn (right side down turning right), none while parked or arriving.
	var side := bend.dot(rot.x) / maxf((d - a).length(), 1.0)
	var bank := clampf(-side * 0.09, -0.4, 0.4) * smoothstep(0.0, 0.2, u) * smoothstep(1.0, 0.8, u)
	rot = rot * Basis(Vector3.BACK, bank)
	var xf := Transform3D(rot, pos)
	xf.origin.y += sin(_t * 2.4) * 0.12 * r   # hovering
	car.global_transform = xf
	_look = _look.lerp(car.global_position, 0.08)
	_place_cam(_cam.global_position)
	if _leave_fade:
		_fade.color.a = 1.0 - clampf(_t / 0.8, 0.0, 1.0)
	if _t >= LEAVE_END:
		car.call("place", _to)
		_end_scene()


# ---------------------------------------------------------------- coming home

## The car glides to the front of the home garage, turns to face the street and backs in
## (`inside` = where it parks); the screen fades to black at the end. `done` runs under the black.
func play_arrive_home(inside: Transform3D, done := Callable()) -> void:
	if busy:
		_pending = func() -> void: play_arrive_home(inside, done)
		return
	_begin("arrive", done, "home")
	_from = car.global_transform
	_from.basis = _from.basis.orthonormalized()
	_to = inside
	# The same street-side camera that watches the car leave, along the tower face.
	_look = _from.origin.lerp(inside.origin, 0.5)
	_place_cam(_free(inside.origin + Vector3(6.0, 0, 2.0), Vector3(28.0, inside.origin.y + 3.0, inside.origin.z - 2.0)))


func _arrive_frame() -> void:
	var front := Transform3D(_to.basis, Vector3(ARRIVE_FRONT_X, _to.origin.y, _to.origin.z))
	var xf: Transform3D
	if _t < ARRIVE_LINE_UP:
		xf = _from.interpolate_with(front, _ease(_t / ARRIVE_LINE_UP))
	else:
		xf = front.interpolate_with(_to, _ease(clampf((_t - ARRIVE_LINE_UP) / (ARRIVE_BACK_IN - ARRIVE_LINE_UP), 0.0, 1.0)))
	xf.origin.y += sin(_t * 2.4) * 0.1
	car.global_transform = xf
	_look = _look.lerp(car.global_position, 0.08)
	_place_cam(_cam.global_position)
	_fade.color.a = clampf((_t - ARRIVE_BACK_IN + 0.3) / (ARRIVE_END - ARRIVE_BACK_IN), 0.0, 1.0)
	if _t >= ARRIVE_END:
		car.call("place", _to)
		_fade.color.a = 1.0
		_end_scene()


# ---------------------------------------------------------------- custom scenes

## A scene animated by someone else: `frame.call(t)` each frame (t in seconds from 0 to `length`;
## it also runs once at 0 and once at `length`, even when skipped), seen through `cam`.
## set_fade() darkens the screen. Called during another scene, it plays right after it.
func play_custom(length: float, cam: Camera3D, frame: Callable, done := Callable(), type := "") -> void:
	if busy:
		_pending = func() -> void: play_custom(length, cam, frame, done, type)
		return
	_begin("custom", done, type)
	_length = length
	_frame = frame
	_custom_cam = cam
	cam.make_current()
	frame.call(0.0)


## Saving in the middle of a scene (GameState): where the car stands once it's over, or null (where it is now).
func leaves_car_at() -> Variant:
	return _to if busy and _kind in ["stairs", "leave"] else null


## The car is backing into the home garage: that saves as being home.
func going_home() -> bool:
	return busy and _kind == "arrive"


## Another scene follows this one (asked from its `done`).
func has_next() -> bool:
	return _pending.is_valid()


## Ends the custom scene playing now.
func finish_custom() -> void:
	_length = minf(_length, _t)


## A red line in the upper black bar ("" = none), cleared when a scene starts.
func set_alert(text: String) -> void:
	_alert.text = text


## No scene after this one; a custom scene ends now (the stairs play out).
func cut_to_end() -> void:
	_pending = Callable()
	if _kind == "custom":
		finish_custom()


## Screen fade for custom scenes: 0 clear, 1 black.
func set_fade(a: float) -> void:
	_fade.color.a = a


## A subtitle in the lower black bar ("" hides it). Custom scenes only; cleared when a scene starts.
func set_caption(text: String) -> void:
	_prompt.text = text
	_prompt_box.visible = text != ""
	_place_caption.call_deferred()


func _place_caption() -> void:
	_prompt_box.reset_size()
	var vs := get_viewport().get_visible_rect().size
	var bottom := vs.y - maxf(RideTalk.BAR_PAD, (vs.y * 0.1 - _prompt_box.size.y) / 2.0)
	_prompt_box.position = Vector2((vs.x - _prompt_box.size.x) / 2.0, bottom - _prompt_box.size.y)


func _custom_frame() -> void:
	_custom_cam.make_current()
	var f := _frame
	f.call(minf(_t, _length))
	if _t >= _length:
		_frame = Callable()
		_end_scene()


## Fire or smoke on the car (not on the spinning body, so it always rises), trailing in the world.
func _particles(additive: bool, amount: int, life: float, size: float, v_min: float, v_max: float,
		spread: float, gravity: Vector3, colors: Array, s_from: float, s_to: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = spread >= 180.0
	p.explosiveness = 0.95 if p.one_shot else 0.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.7
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.gravity = gravity
	p.damping_min = 0.5
	p.damping_max = 1.5
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.max_value = maxf(s_from, s_to)
	curve.add_point(Vector2(0, s_from))
	curve.add_point(Vector2(1, s_to))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, colors[0])
	ramp.set_color(1, colors[2])
	ramp.add_point(0.3, colors[1])
	p.color_ramp = ramp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_texture()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.disable_fog = true   # flames glow through the smog
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	p.mesh = quad
	car.add_child(p)
	p.emitting = true
	return p


static func _soft_texture() -> Texture2D:
	if not _soft:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.3, 0.6, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.15), Color(1, 1, 1, 0)])   # soft edge
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_soft = tex
	return _soft


# ---------------------------------------------------------------- shared

const KEY_WAIT := 0.25
var _key_wait := 0.0                    # no skipping for this long

## Skipping by itself (Settings, Career.SCENES): the scene still runs, in a frame or two behind a black veil, so
## everything it does gets done. The dock's choice card is not a scene: it always waits.
const VEIL_FADE := 0.35
var _type := ""                         # Career.SCENES, "" = never skipped by itself
var _auto := false
var _veil: ColorRect
var _ask := ""                          # skipped by hand: ask once it's all over


func _veil_step(delta: float) -> void:
	if busy and _auto and not (_dock_card and _dock_card.visible):
		_veil.color.a = 1.0
	elif _veil.color.a > 0.0:
		_veil.color.a = maxf(0.0, _veil.color.a - minf(delta, 0.05) / VEIL_FADE)
	_veil.visible = _veil.color.a > 0.0


## The question comes when the player is back in control, or in the room (never over a receipt or an end screen).
func _ask_when_free() -> void:
	if _ask == "" or (state.paused and not (state.home and bool(state.home.get("inside")))):
		return
	var type := _ask
	_ask = ""
	if not state.over and Career.slot >= 1 and Career.slot <= Career.SLOTS and not Career.skips(type) and not Career.let_be.has(type):
		ask_skip.emit(type)


func _begin(kind: String, done: Callable, type := "") -> void:
	busy = true
	_kind = kind
	_type = type
	_auto = type != "" and Career.skips(type)
	if _auto:
		_veil.color.a = 1.0
		_veil.visible = true
	_prompt_box.visible = false
	_t = 0.0
	_alert.text = ""
	skipped = false
	_done = done
	state.paused = true
	car.set("scripted", true)
	car.velocity = Vector3.ZERO if kind == "stairs" or kind == "dock" else car.velocity
	if not _chaining:   # a scene following straight on keeps the overlays it already hid
		_hidden_overlays.clear()
		for o: Node in overlays:
			if o.get("visible"):
				o.set("visible", false)
				_hidden_overlays.append(o)
	_chaining = false
	_cam.make_current()
	_ui.visible = true
	_fade.color.a = 0.0
	(_bars[1].get_child(0) as Label).text = tr("CUT_SKIP")
	(_bars[1].get_child(0) as Label).visible = true


func _end_scene() -> void:
	_prompt_box.visible = false
	_show_dock_card(false)
	_stop_act()
	_run_at_black()   # a skipped pod scene still sleeps
	if _kind == "leave":
		chase_cam.call("snap")   # it starts right behind the car out in the street
	if _kind == "stairs":
		stay_aboard = Callable()
		if not _passenger_done:
			_seat_passenger()
		car.call("place", _to)
		_stairs.queue_free()
		_person.queue_free()
		if _cup:
			_cup.queue_free()
			_cup = null
		if _carry:
			_carry.queue_free()
			_carry = null
			if _boarding and _carry_kind in PaxActing.BENCH.values() and not car.call("bench"):   # skipped: it's on the bench
				car.call("bench_prop", _carry_kind)
			elif _boarding and car.call("bench"):
				(car.call("bench") as Node3D).visible = true
		if _couple:   # (a skipped scene: both seated, the door shut)
			_person2.queue_free()
			_person2 = null
			if _shoulder:
				_shoulder.queue_free()
				_shoulder = null
			var seated: Node3D = car.call("passenger_part", _part2)
			if seated and _boarding:
				seated.visible = true
			_car_door(0.0)
			_couple = false
	if _pending.is_valid():
		# Straight on into the next scene: no control, no HUD in between.
		var d0 := _done
		_done = Callable()
		if d0.is_valid():
			d0.call()
		var next := _pending
		_pending = Callable()
		busy = false
		if not state.over:   # the career ended in the callback: no next scene
			_chaining = true
			next.call()
			return
		_kind = ""
		_ui.visible = false
		chase_cam.make_current()
		return
	busy = false
	_kind = ""
	state.paused = false
	car.set("scripted", false)
	if not state.over:   # a finished career: the HUD stays away under the end screen
		for o: Node in _hidden_overlays:
			o.set("visible", true)
	_ui.visible = false
	chase_cam.make_current()
	var d := _done
	_done = Callable()
	if d.is_valid():
		d.call()


## Back from the pause menu: the press that closed it (Enter, the pad's B) must not skip the scene too.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_key_wait = KEY_WAIT


func _process(delta: float) -> void:
	_veil_step(delta)
	if not busy:
		_ask_when_free()
		return
	_t += delta
	_key_wait = maxf(0.0, _key_wait - delta)
	if _kind == "stairs" and not _boarding and stay_aboard.is_valid() and _t > float(_times.slide):
		# Still talking (or saying goodbye) in the back: they get out once they're done.
		_held += delta
		if _held < STAY_MAX and bool(stay_aboard.call()):
			_t = float(_times.slide)
		else:
			stay_aboard = Callable()
	var by_hand := _t > 0.4 and _key_wait <= 0.0 and Input.is_action_just_pressed("confirm")
	if by_hand or _auto:
		if by_hand and not _auto and _type != "" and not (_kind == "dock" and _dock_card and _dock_card.visible):
			_ask = _type
		if _kind == "stairs":
			stay_aboard = Callable()
			if not _auto:
				_pending = Callable()   # (no cab close-up after a skipped boarding: the line plays on the way)
			_t = float(_times.end)
		elif _kind == "leave":
			_t = LEAVE_END
		elif _kind == "arrive":
			_t = ARRIVE_END
		elif _kind == "custom":
			skipped = true
			_t = _length
		elif _kind == "dock":
			# Gliding in: straight down onto the pad (the choice waits for the next press).
			# On the pad, Enter is the choice itself (_dock_frame). Afterwards: off at once.
			if _t < _dock_in:
				_t = _dock_in - 0.001
			elif _dock_choice >= 0:
				_t = _dock_end
		elif _t < CRASH_SWAP_AT:
			_t = CRASH_SWAP_AT
		else:
			_t = CRASH_END
	var vs := get_viewport().get_visible_rect().size
	var bar_h := vs.y * 0.1 * clampf(_t / 0.3, 0.0, 1.0)
	_bars[0].position = Vector2.ZERO
	_bars[0].size = Vector2(vs.x, bar_h)
	_bars[1].position = Vector2(0, vs.y - bar_h)
	_bars[1].size = Vector2(vs.x, bar_h)
	match _kind:
		"stairs":
			_stairs_frame()
			_door_sound()
		"dock":
			_dock_frame()
		"crash":
			_crash_frame(delta)
		"leave":
			_leave_frame()
		"arrive":
			_arrive_frame()
		"custom":
			_custom_frame()


func _physics_process(delta: float) -> void:
	if busy and _kind == "crash":
		_crash_physics(delta)


## `to`, pulled in front of anything solid between `from` and it.
func _free(from: Vector3, to: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD, [car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return to
	var hp: Vector3 = hit.position
	return hp + (from - hp).normalized() * 0.6


func _place_cam(pos: Vector3) -> void:
	if TAIL_CAM and _kind == "stairs" and _t >= float(_times.open if _boarding else 0.0) - 0.8 and _t < float(_times.inside if _boarding else _times.ride) + 0.8:
		var mid := _to * (Vector3(1.15, 0.1, 0.95) * Vector3(_sgn, 1.0, 1.0))
		_cam.global_position = _to * (Vector3(3.0, 0.95, 3.1) * Vector3(_sgn, 1.0, 1.0))
		_cam.look_at(mid, Vector3.UP)
		return
	if DOOR_CAM and _kind == "stairs" and _t >= float(_times.open if _boarding else 0.0) - 0.5:
		var side := ((_foot - _top) * Vector3(1, 0, 1)).normalized()
		_cam.global_position = _top + _forward() * 2.1 + side * 1.5 + Vector3.UP * 1.9
		_cam.look_at(_top + Vector3.UP * 0.9 + _forward() * 0.2, Vector3.UP)
		return
	if CLOSE_CAM and _kind == "stairs" and _couple and _person2:   # (... the couple: him from the side)
		if _shoulder and "--cut-cam-her" in OS.get_cmdline_user_args():   # (... her, on the bag's side, a little from the front)
			var f := Vector3.FORWARD.rotated(Vector3.UP, _person.rotation.y)
			var at := _person.global_position
			_cam.global_position = at + Vector3.UP * 1.35 + f.cross(Vector3.UP) * (1.5 if _hand == "R" else -1.5) + f * 1.5
			_cam.look_at(at + Vector3.UP * 1.05, Vector3.UP)
			return
		var ahead := Vector3.FORWARD.rotated(Vector3.UP, _person2.rotation.y)
		if _boarding:
			ahead = (_top - _foot) * Vector3(1, 0, 1)
		var off := ahead.normalized().cross(Vector3.UP)
		if off.dot(_to.basis.z) < 0.0:   # from the taxi's tail: the open door (hinged at its front) doesn't hide him
			off = -off
		_cam.global_position = _person2.global_position + Vector3.UP * 0.7 + off * 1.9 - ahead.normalized() * (1.3 if _boarding else -1.3)
		_cam.look_at(_person2.global_position + Vector3.UP * 0.6, Vector3.UP)
		return
	if CLOSE_CAM and _kind == "stairs" and _person and not _couple:   # (review renders: beside the carrying arm)
		var fwd := Vector3.FORWARD.rotated(Vector3.UP, _person.rotation.y)
		var at := _person.global_position
		var out := fwd.cross(Vector3.UP)   # towards the carrying hand (as the bag really hangs)
		if _carry_hand and is_instance_valid(_carry_hand):
			var d := _carry_hand.global_position - at
			out *= signf(out.dot(d)) if absf(out.dot(d)) > 0.01 else 1.0
		_cam.global_position = at + Vector3.UP * 1.5 + out * 2.0 + fwd * 1.4
		_cam.look_at(at + Vector3.UP * 0.95, Vector3.UP)
		return
	if RAIL_CAM and _kind == "stairs" and _person:
		var who := _person2 if _couple and "--cut-cam-second" in OS.get_cmdline_user_args() else _person
		var sk := Models._skeleton(who)
		var going := ((_top - _foot) if _boarding else (_foot - _top)) * Vector3(1, 0, 1)
		var right := going.normalized().cross(Vector3.UP)
		var hand: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("UpperArm." + _hand)).origin
		hand.y = who.global_position.y + RAIL_H
		_cam.global_position = hand + right * (0.95 if _hand == "R" else -0.95) + going.normalized() * 0.75 + Vector3.UP * 0.55
		_cam.look_at(hand + going.normalized() * 0.15, Vector3.UP)
		return
	if FOLLOW_CAM and _kind == "stairs" and _person:
		var mid := _person.global_position + Vector3.UP * 0.85
		_cam.global_position = mid + (pos - mid).normalized() * 3.6
		_cam.look_at(mid, Vector3.UP)
		return
	_cam.global_position = pos
	if pos.distance_to(_look) > 0.1:
		_cam.look_at(_look, Vector3.UP)


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)
