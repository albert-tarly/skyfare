class_name InputSetup
extends RefCounted
## Registers all input actions in code so key bindings live in one readable place.
## Keyboard + gamepad from day one.

const KEYS := {
	"throttle": [KEY_W, KEY_UP],
	"brake": [KEY_S, KEY_DOWN],
	"yaw_left": [KEY_A, KEY_LEFT],
	"yaw_right": [KEY_D, KEY_RIGHT],
	"strafe_left": [KEY_Q],
	"strafe_right": [KEY_E],
	"climb": [KEY_SPACE],
	"descend": [KEY_CTRL, KEY_C],
	"boost": [KEY_SHIFT],
	"reset_car": [KEY_BACKSPACE],
	"sonar": [KEY_R],
	"mirror_view": [KEY_M],
	"front_view": [KEY_F],    # held; on the pad: X held (chase_camera.gd), a tap of it is the mirror
	"phone": [KEY_TAB],       # opens and closes it (the pad: "phone_pad", phone.gd `_phone_keys`)
	"app_prev": [KEY_X],      # the open phone: the app before / after
	"app_next": [KEY_B],
	"fare_1": [KEY_1],
	"fare_2": [KEY_2],
	"fare_3": [KEY_3],
	"use": [KEY_G],
	"sleep": [KEY_Z],
	"breathe": [KEY_V],
	"tow": [KEY_T],
	"home": [KEY_H],
	"pick_1": [KEY_1],
	"pick_2": [KEY_2],
	"pick_3": [KEY_3],
	"pick_4": [KEY_4],
	"patch_up": [KEY_4],       # at the garage pad: only the critical damage (1-3 are the phone's rides)
	"bank_older": [KEY_PAGEDOWN],   # the phone's bank statement (the mouse wheel too: phone.gd)
	"bank_newer": [KEY_PAGEUP],
	"radio_1": [KEY_1],        # the phone's Radio app: the assigned channels, off, the scanner (held / a tap)
	"radio_2": [KEY_2],
	"radio_off": [KEY_3],
	"radio_mp3": [KEY_4],
	"radio_down": [KEY_COMMA],
	"radio_up": [KEY_PERIOD],
	"radio_quieter": [KEY_MINUS, KEY_KP_SUBTRACT],   # while the radio is on, phone open or not (radio.gd)
	"radio_louder": [KEY_EQUAL, KEY_KP_ADD],
	"navi_depot": [KEY_4],     # the phone's Navi app (pad: L3; D-pad up is the phone itself)
	"route_cancel": [KEY_0],   # any route of our own off (Navi, H home), phone open or not
	"confirm": [KEY_ENTER, KEY_KP_ENTER],
	"pause": [KEY_ESCAPE],
	"fps_counter": [KEY_F3],
	"screenshot": [KEY_F11],
}

# action -> [axis, direction]
const PAD_AXES := {
	"throttle": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	"brake": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	"yaw_left": [JOY_AXIS_LEFT_X, -1.0],
	"yaw_right": [JOY_AXIS_LEFT_X, 1.0],
	"strafe_left": [JOY_AXIS_RIGHT_X, -1.0],
	"strafe_right": [JOY_AXIS_RIGHT_X, 1.0],
	"climb": [JOY_AXIS_RIGHT_Y, -1.0],
	"descend": [JOY_AXIS_RIGHT_Y, 1.0],
}

const PAD_BUTTONS := {
	"boost": JOY_BUTTON_A,
	"reset_car": JOY_BUTTON_BACK,
	"sonar": JOY_BUTTON_Y,
	"mirror_view": JOY_BUTTON_X,
	"phone_pad": JOY_BUTTON_DPAD_UP,   # held, with left / right: the phone's apps
	"fare_1": JOY_BUTTON_DPAD_LEFT,
	"fare_2": JOY_BUTTON_DPAD_DOWN,
	"fare_3": JOY_BUTTON_DPAD_RIGHT,
	"use": JOY_BUTTON_B,
	"sleep": JOY_BUTTON_RIGHT_SHOULDER,
	"breathe": JOY_BUTTON_LEFT_SHOULDER,
	"tow": JOY_BUTTON_LEFT_STICK,
	"home": JOY_BUTTON_RIGHT_STICK,
	"radio_down": JOY_BUTTON_DPAD_LEFT,
	"radio_up": JOY_BUTTON_DPAD_RIGHT,
	"radio_next": JOY_BUTTON_DPAD_DOWN,   # channel 1, 2, off
	"navi_depot": JOY_BUTTON_LEFT_STICK,
	"pick_1": JOY_BUTTON_DPAD_LEFT,
	"pick_2": JOY_BUTTON_DPAD_DOWN,
	"pick_3": JOY_BUTTON_DPAD_RIGHT,
	"pick_4": JOY_BUTTON_DPAD_UP,
	"confirm": JOY_BUTTON_B,      # skips a cut-in (like Enter)
	"pause": JOY_BUTTON_START,
}


static func register() -> void:
	if InputMap.has_action("throttle"):
		return   # already registered (e.g. after "new game" reloads the scene)
	for action in KEYS:
		_ensure(action)
		for key in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	for action in PAD_AXES:
		_ensure(action)
		var ev := InputEventJoypadMotion.new()
		ev.axis = PAD_AXES[action][0]
		ev.axis_value = PAD_AXES[action][1]
		InputMap.action_add_event(action, ev)
	for action in PAD_BUTTONS:
		_ensure(action)
		var ev := InputEventJoypadButton.new()
		ev.button_index = PAD_BUTTONS[action]
		InputMap.action_add_event(action, ev)


static func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.15)
