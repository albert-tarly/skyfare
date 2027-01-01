class_name PaxActing
extends Node
## A seated passenger's acting in the cab (docs/passenger_acting_plan.md): the base pose (hands on the
## thighs, not held out), who they look at, hands that move while they talk, idle actions between lines,
## per-line acting by type, and bumps. A child of the seated person (a Models.person holder; person
## space: faces -Z, their right is +X, feet at the origin). Car._update_sway calls pose() every physics
## step instead of Models.pose. Types without acting of their own get the base, the looks and the hands.

## What a type keeps on the free half of the bench (Car.bench_prop).
const BENCH_BOX := {   # what of it the arms stay out of (ArmRoom), its own space
	"WORKER": AABB(Vector3(-0.093, 0.0, -0.225), Vector3(0.186, 0.236, 0.45)),
	"SHADY": AABB(Vector3(-0.29, 0.0, -0.19), Vector3(0.58, 0.38, 0.38))}
const BENCH := {"WORKER": "toolbox", "EXEC": "briefcase", "SHADY": "bag", "TOURIST": "backpack"}

## The body at rest, per type (missing keys: REST). L/R = where each hand goes (_anchor), look = head
## turn (x: + towards their left, y: + down), slump = extra lean back, fwd = leaning forward, eyes 0..1 shut.
## twist = the whole body turned to their left (radians shared by hips, chest and thighs: the knees swing round).
const REST := {"L": "thigh", "R": "thigh", "look": Vector2(0.0, 0.08), "slump": 0.0, "fwd": 0.0, "eyes": 0.0, "twist": 0.0}
const BASE := {
	"WORKER": {"L": "lid", "R": "knee", "look": Vector2(0.0, 0.18), "slump": 0.12},
	# Upright and brisk: one hand on the briefcase beside them, the coffee in the other, eyes ahead
	# past the driver at the route (plan: Exec).
	"EXEC": {"L": "case", "R": "cup", "look": Vector2(0.12, 0.02), "slump": -0.06},
	# Low and still: one hand on the sports bag beside them, the other in the hoodie's front pocket, head
	# down a little under the hood (plan: Shady).
	"SHADY": {"L": "bag", "R": "pocket", "look": Vector2(0.0, 0.12), "slump": 0.06},
	# Upright, chin up: the handbag (her) or a slim clutch (him) on the lap, hands crossed over it
	# (plan: VIP).
	"VIP": {"L": "purse", "R": "purse", "look": Vector2(0.0, -0.12), "slump": -0.08},
	# Upright, the walking stick standing between the knees, both hands on its crook (plan: Elder).
	"ELDER": {"L": "stick", "R": "stick", "look": Vector2(0.0, 0.1), "slump": -0.04},
	# Perfectly symmetric, the back off the backrest, both hands flat on the knees (plan: Android).
	"ANDROID": {"L": "flat", "R": "flat", "look": Vector2.ZERO, "slump": -0.3},
	# Slumped low, knees apart, the phone forgotten in the left hand on the thigh (plan: Partier). The drunken
	# swaying on top of every pose: _drunk_step.
	"PARTIER": {"L": "phonelap", "R": "lazy", "look": Vector2(0.06, 0.16), "slump": 0.1},
	# Sitting up, the camera ready on the left thigh, eyes everywhere (plan: Tourist).
	"TOURIST": {"L": "cam", "R": "lazy", "look": Vector2(-0.12, 0.0), "slump": -0.06},
	# Each deep in their own phone, half turned away from the other (plan: Couple). (No bag on the lap: "lazy".)
	"COUPLE": {"L": "scroll", "R": "lapbag", "look": DOWN_PHONE, "slump": 0.05, "turn": -0.15},
	# Streaming: the selfie stick in the right hand, the phone held up in front of the face, eyes on it (plan:
	# Streamer). The left hand free for gestures to the camera. ("sf..." = a stick stance: _sf_spot.)
	"STREAMER": {"L": "lazy", "R": "sfself", "look": "phone", "slump": -0.02},
}
const DOWN_PHONE := Vector2(0.05, 0.44)
const THEIR_HAND := "theirhand"   # the other one's side of the bench

## Per type and line (the key after PAX_<TYPE>_): [[share of the line's length, stance changes], ...];
## the last entry reached holds until the next line. "after": what they do once the line is over.
const ACTS := {
	# The arguing couple (plan): each line has an act for both: "/1" = P1 (on the right), "/2" = P2 (behind the driver).
	# "turn" + = the body towards the other one; "cock" + = the head tilted that way.
	"COUPLE": {
		# the police pull the taxi over / chase it: a look out at them first
		"POLICE_1_P2/1": {"at": [[0.0, {"L": "lazy", "look": "window"}], [0.5, {"L": "lazy", "look": "partner", "shrug": 0.6}]]},
		"POLICE_1_P2/2": {"at": [[0.0, {"L": "lazy", "R": "lapbag", "look": "window"}], [0.35, {"L": "cross", "R": "cross", "look": "partner", "turn": 0.2}]]},
		# "Tell the driver where we're going." / "You tell the driver. You always know best."
		"BOARD_1_A/1": {"at": [[0.0, {"L": "scroll", "look": "partner", "turn": 0.15}], [0.4, {"L": "scroll", "R": "offer", "look": "driver", "nod": 0.8}]]},
		"BOARD_1_A/2": {"at": [[0.0, {"L": "scroll", "look": DOWN_PHONE}], [0.75, {"L": "scroll", "look": "partner"}]]},
		"BOARD_1_B_P2/1": {"at": [[0.0, {"L": "scroll", "look": "partner"}], [0.55, {"L": "scroll", "look": Vector2(0.1, -0.32), "shrug": 0.7}]]},
		"BOARD_1_B_P2/2": {"at": [[0.0, {"L": "cross", "R": "cross", "look": "partner", "turn": 0.3}], [0.5, {"L": "cross", "R": "cross", "look": "partner", "turn": 0.3, "nod": 0.8}],
			[0.85, {"L": "cross", "R": "cross", "look": "window", "turn": -0.3}]]},
		# "Hi. | Sorry in advance." / "What do you mean, sorry in advance?"
		"BOARD_2_A_P2/1": {"at": [[0.0, {"L": "scroll", "look": DOWN_PHONE}], [0.7, {"L": "scroll", "look": "partner"}]]},
		"BOARD_2_A_P2/2": {"at": [[0.0, {"L": "scroll", "R": "wave", "look": "driver", "fwd": 0.06}], [0.4, {"L": "scroll", "R": "heart", "look": "driver", "fwd": 0.1, "cock": 0.12}]]},
		"BOARD_2_B/1": {"at": [[0.0, {"L": "scroll", "R": "arms", "look": "partner", "turn": 0.3, "shrug": 0.6}]]},
		"BOARD_2_B/2": {"at": [[0.0, {"L": "scroll", "look": DOWN_PHONE}], [0.4, {"L": "cross", "R": "cross", "look": "window", "turn": -0.3}]]},
		# "Just drive. And no music, please, we're talking." / "We're not talking. We never talk.": both into their phones
		"BOARD_3_A/1": {"at": [[0.0, {"L": "scroll", "look": DOWN_PHONE}], [0.25, {"L": "scroll", "R": "stop", "look": DOWN_PHONE}], [0.62, {"L": "scroll", "look": DOWN_PHONE}]]},
		"BOARD_3_A/2": {"at": [[0.0, {"L": "scroll", "look": DOWN_PHONE}]]},
		"BOARD_3_B_P2/1": {"at": [[0.0, {"L": "scroll", "look": DOWN_PHONE}], [0.8, {"L": "scroll", "look": DOWN_PHONE, "nod": 0.6}]]},
		"BOARD_3_B_P2/2": {"at": [[0.0, {"L": "scroll", "look": DOWN_PHONE, "shake": 0.7}], [0.6, {"L": "scroll", "look": DOWN_PHONE}]]},
		# "You forgot." / "I didn't forget. | I'm celebrating it on the inside."
		"TALK1_1_P2/1": {"at": [[0.0, {"L": "scroll", "look": DOWN_PHONE}], [0.6, {"L": "scroll", "look": "partner", "shrug": 0.4}]]},
		"TALK1_1_P2/2": {"at": [[0.0, {"L": "cross", "R": "cross", "look": "partner", "turn": 0.35}]]},
		"TALK1_2/1": {"at": [[0.0, {"L": "lazy", "R": "lazy", "look": "partner", "turn": 0.25, "shake": 0.7}], [0.36, {"L": "lazy", "R": "heart", "look": "partner", "turn": 0.25, "cock": 0.16}]]},
		"TALK1_2/2": {"at": [[0.0, {"L": "cross", "R": "cross", "look": "partner", "turn": 0.35}], [0.75, {"L": "cross", "R": "cross", "look": Vector2(0.15, -0.3), "shake": 0.5}]]},
		# "Driver, would you forget your anniversary?" / (driver) "I'm going to stay out of this."
		"TALK1_3_P2/1": {"at": [[0.0, {"L": "lazy", "look": "partner"}], [0.4, {"L": "lazy", "look": "driver", "shrug": 0.7}]]},
		"TALK1_3_P2/2": {"at": [[0.0, {"L": "lazy", "R": "arms", "look": "driver", "fwd": 0.22}], [0.4, {"L": "lazy", "R": "thumbat", "look": "driver", "fwd": 0.2}]]},
		"TALK1_4_D/1": {"at": [[0.0, {"L": "lazy", "look": "driver"}], [0.6, {"L": "lazy", "look": "driver", "nod": 0.8}]]},
		"TALK1_4_D/2": {"at": [[0.0, {"L": "lazy", "R": "lapbag", "look": "driver", "fwd": 0.1}], [0.7, {"L": "cross", "R": "cross", "look": "driver"}]]},
		# "See? A professional. | Stays out of it." / "A professional would turn around | and take me to my mother's."
		"TALK1_5/1": {"at": [[0.0, {"L": "lazy", "R": "offer", "look": "driver", "fwd": 0.06}], [0.35, {"L": "lazy", "R": "offer", "look": "partner", "turn": 0.15, "nod": 0.7}],
			[0.75, {"L": "lazy", "R": "lazy", "look": "partner", "turn": 0.15}]]},
		"TALK1_5/2": {"at": [[0.0, {"L": "cross", "R": "cross", "look": "partner"}], [0.5, {"L": "cross", "R": "cross", "look": "window", "shake": 0.6}]]},
		"TALK1_6_P2/1": {"at": [[0.0, {"L": "lazy", "look": "partner"}], [0.7, {"L": "lazy", "look": "window", "slump": 0.1, "turn": -0.2}]]},
		"TALK1_6_P2/2": {"at": [[0.0, {"L": "cross", "R": "cross", "look": "driver"}], [0.45, {"L": "cross", "R": "cross", "look": "window", "turn": -0.45, "shrug": 0.4}]]},
		# "Driver, settle this. | Is the Crown overrated?" / "Don't answer that."
		"TALK2_1/1": {"at": [[0.0, {"L": "arms", "R": "arms", "look": "driver", "fwd": 0.26}]]},
		"TALK2_1/2": {"at": [[0.0, {"L": "scroll", "look": DOWN_PHONE}], [0.4, {"L": "scroll", "look": "partner"}]]},
		"TALK2_2_P2/1": {"at": [[0.0, {"L": "lazy", "R": "lazy", "look": "driver", "fwd": 0.2, "side": -0.3}], [0.4, {"L": "lazy", "R": "lazy", "look": "partner", "fwd": 0.06, "side": -0.4}]]},
		"TALK2_2_P2/2": {"at": [[0.0, {"L": "lazy", "R": "hisarm", "look": "driver", "side": -1.35, "fwd": 0.08}], [0.35, {"L": "finger", "R": "hisarm", "look": "driver", "side": -1.35, "fwd": 0.08}]]},
		# (driver) "Lovely place. To visit. Once." / "I live in the smog. Everything's overrated.": both wait for it
		"TALK2_3_D/1": {"at": [[0.0, {"L": "lazy", "look": "driver", "fwd": 0.14}]]},
		"TALK2_3_D/2": {"at": [[0.0, {"L": "lazy", "R": "lapbag", "look": "driver", "fwd": 0.14}]]},
		"TALK2_4_D/1": {"at": [[0.0, {"L": "lazy", "look": "driver", "fwd": 0.14}]]},
		"TALK2_4_D/2": {"at": [[0.0, {"L": "lazy", "R": "lapbag", "look": "driver", "fwd": 0.14}]]},
		# "Ha! See? | Even the driver agrees with me." / "The driver agreed with nobody."
		"TALK2_5_P2/1": {"at": [[0.0, {"L": "lazy", "look": "partner"}], [0.6, {"L": "lazy", "look": "driver", "shake": 0.6}]]},
		"TALK2_5_P2/2": {"at": [[0.0, {"L": "clap", "R": "clap", "look": "partner", "turn": 0.2}], [0.3, {"L": "lazy", "R": "pointat", "look": "partner", "turn": 0.25}],
			[0.68, {"L": "lazy", "R": "arms", "look": "driver", "nod": 0.6}]]},
		"TALK2_6/1": {"at": [[0.0, {"L": "throw", "R": "throw", "look": "partner", "shrug": 0.7, "slump": -0.06}], [0.55, {"L": "cross", "R": "cross", "look": "window", "slump": 0.14, "turn": -0.3}]]},
		"TALK2_6/2": {"at": [[0.0, {"L": "lazy", "R": "lapbag", "look": "partner"}], [0.55, {"L": "cross", "R": "cross", "look": "window", "turn": -0.2, "nod": 0.5}]]},
		# "Oh great, now we're crashing. Was this part of your plan?" / "Yes. I arranged the crash."
		"ROUGH_1_A_P2/1": {"at": [[0.0, {"L": "lazy", "R": "grab", "look": Vector2(0.0, 0.05)}], [0.5, {"L": "lazy", "R": "lazy", "look": "partner"}]]},
		"ROUGH_1_A_P2/2": {"at": [[0.0, {"L": "grab", "R": "lapbag", "look": "driver", "fwd": 0.1}], [0.5, {"L": "grab", "R": "lapbag", "look": "partner", "fwd": 0.1}]]},
		"ROUGH_1_B/1": {"at": [[0.0, {"L": "arms", "R": "arms", "look": "partner", "turn": 0.15}]]},
		"ROUGH_1_B/2": {"at": [[0.0, {"L": "lazy", "R": "lapbag", "look": "partner"}], [0.6, {"L": "cross", "R": "cross", "look": "window", "turn": -0.3}]]},
		# "Hold my hand." / "Hold your own hand."
		"ROUGH_2_A/1": {"at": [[0.0, {"L": "between", "R": "grab", "look": "partner", "side": -0.4}]]},
		"ROUGH_2_A/2": {"at": [[0.0, {"L": "grab", "R": "lapbag", "look": "driver"}], [0.5, {"L": "lazy", "R": "lapbag", "look": THEIR_HAND}]]},
		"ROUGH_2_B_P2/1": {"at": [[0.0, {"L": "between", "R": "lazy", "look": "partner", "side": -0.4}], [0.6, {"L": "between", "R": "lazy", "look": THEIR_HAND, "side": -0.3}],
			[0.85, {"L": "lazy", "R": "lazy", "look": "window", "slump": 0.1}]]},
		"ROUGH_2_B_P2/2": {"at": [[0.0, {"L": "cross", "R": "cross", "look": "partner", "turn": -0.15}], [0.6, {"L": "cross", "R": "cross", "look": "window", "turn": -0.4}]]},
		# "Thanks for listening." / "That means thanks for not listening."
		"GOOD_1_A/1": {"at": [[0.0, {"L": "lazy", "R": "wave", "look": "driver"}]]},
		"GOOD_1_A/2": {"at": [[0.0, {"L": "lazy", "R": "lapbag", "look": "partner"}], [0.6, {"L": "lazy", "R": "lapbag", "look": Vector2(0.15, -0.32)}]]},
		"GOOD_1_B_P2/1": {"at": [[0.0, {"L": "lazy", "look": "partner"}]]},
		"GOOD_1_B_P2/2": {"at": [[0.0, {"L": "lazy", "R": "arms", "look": "driver", "fwd": 0.1}]]},
		# "We made up! | I think. | Five stars, you saved a marriage.": her head on his shoulder, his arm round her
		"GOOD_2_P2/1": {"at": [[0.0, {"L": "around", "R": "lazy", "look": "driver", "side": -0.3, "cock": 0.2, "scoot": 0.06}]]},
		"GOOD_2_P2/2": {"at": [[0.0, {"L": "lazy", "R": "lapbag", "look": "driver", "side": -1.0, "cock": 0.4, "scoot": 0.24}]]},
		# "Great. Now even the taxi hates us."
		"BAD_1_P2/1": {"at": [[0.0, {"L": "cross", "R": "cross", "look": "window", "turn": -0.4}]]},
		"BAD_1_P2/2": {"at": [[0.0, {"L": "cross", "R": "cross", "look": "partner"}], [0.4, {"L": "cross", "R": "cross", "look": "window", "turn": -0.45}]]},
		# "I'm not tipping. Apparently I only tip to impress people."
		"BAD_2/1": {"at": [[0.0, {"L": "cross", "R": "cross", "look": "driver", "shake": 0.6}], [0.4, {"L": "cross", "R": "cross", "look": Vector2(-0.2, -0.2)}]]},
		"BAD_2/2": {"at": [[0.0, {"L": "lazy", "R": "lapbag", "look": "partner"}], [0.6, {"L": "lazy", "R": "lapbag", "look": "driver", "shake": 0.6}]]},
	},
	# The Partier (plan): big, late, warm; the left hand never lets go of the phone.
	"PARTIER": {
		# "Driverrr! My hero! My... yellow hero! | Take me to... | where was I going?": arms open, then the phone
		"BOARD_1": {"at": [[0.0, {"L": "armsphone", "R": "arms", "look": "driver", "fwd": 0.12}], [0.62, {"look": "driver"}],
			[0.8, {"L": "phone", "look": Vector2(0.14, 0.34)}]]},
		# "Shhh. Shh. | Don't tell anyone I'm in here. | Especially me.": slides down in the seat
		"BOARD_2": {"at": [[0.0, {"R": "shush", "look": "driver", "slump": 0.1}], [0.22, {"R": "shush", "look": "driver", "slump": 0.22}],
			[0.64, {"R": "heart", "look": "driver", "slump": 0.22}]]},
		# "Is this the party? | This is the party! | Why is the party moving?"
		"BOARD_3": {"at": [[0.0, {"look": "window"}], [0.14, {"look": "driver"}], [0.26, {"R": "fist", "look": "driver", "party": 1.0}],
			[0.6, {"R": "arms", "look": Vector2(-0.5, 0.1), "shrug": 0.5}], [0.8, {"R": "arms", "look": "driver", "shrug": 0.5}]]},
		# "You know what, bro? | You're my best friend. | My best, best friend."
		"TALK1_1": {"at": [[0.0, {"R": "pane", "look": "driver", "fwd": 0.4, "slump": 0.0}], [0.62, {"R": "heart", "look": "driver", "fwd": 0.2}]]},
		# "Best forty seconds of my life. | ...Hey. Hey. | Do you have any water?"
		"TALK1_3": {"at": [[0.0, {"R": "heart", "look": "driver"}], [0.36, {"R": "knock", "look": "driver", "fwd": 0.4, "slump": 0.0}],
			[0.64, {"R": "offer", "look": "driver", "fwd": 0.15}]]},
		# (driver) "There's a bag in the seat pocket. Just in case.": a look down at it
		"TALK1_4_D": {"at": [[0.0, {"look": "driver"}], [0.35, {"look": Vector2(0.1, 0.5)}]]},
		"TALK1_5": {"at": [[0.0, {"R": "arms", "look": Vector2(0.1, 0.45), "shrug": 1.0}], [0.4, {"R": "arms", "look": "driver", "shrug": 1.0}]]},
		# "Do you ever think... the smog is just... | clouds that gave up?"
		"TALK2_1": {"at": [[0.0, {"look": "window"}], [0.25, {"R": "outside", "look": "window"}], [0.68, {"look": "driver"}]]},
		# "Whoa. Deep. | You're deep. | Like the smog."
		"TALK2_3": {"at": [[0.0, {"look": "driver"}], [0.14, {"look": "driver", "nod": 0.7}], [0.38, {"R": "atyou", "look": "driver", "nod": 0.5}],
			[0.76, {"look": "window"}]]},
		"TALK2_4_D": {"at": [[0.0, {"look": "driver"}], [0.35, {"R": "cover", "look": Vector2(0.15, 0.3)}]]},
		"TALK2_5": {"at": [[0.0, {"R": "cover", "look": Vector2(0.15, 0.3)}], [0.18, {"look": Vector2(0.2, -0.2), "slump": 0.18, "eyes": 1.0}]]},
		# "Oh no. Oh no no no. | Slower. | Slower is my friend."
		"ROUGH_1": {"at": [[0.0, {"R": "grab", "look": "driver"}], [0.42, {"R": "cover", "fwd": 0.2, "look": Vector2(0.1, 0.4)}],
			[0.72, {"R": "cover", "fwd": 0.2, "look": "driver"}]]},
		# "Wheee... | ugh. | Okay. I'm okay. | The car isn't."
		"ROUGH_2": {"at": [[0.0, {"R": "fist", "look": Vector2(0.1, -0.1)}], [0.2, {"R": "cover", "look": Vector2(0.1, 0.35)}],
			[0.46, {"R": "wipe", "look": "driver"}], [0.62, {"R": "thumb", "look": "driver"}]]},
		"GOOD_1": {"at": [[0.0, {"L": "armsphone", "R": "arms", "look": "driver"}], [0.26, {"R": "heart", "look": "driver"}]]},
		"GOOD_2": {"at": [[0.0, {"R": "offer", "look": "driver"}]]},
		"GOOD_3": {"at": [[0.0, {"R": "shush", "look": "driver"}], [0.5, {"look": "driver"}]]},
		"BAD_1": {"at": [[0.0, {"R": "lapel", "look": Vector2(0.0, 0.4)}], [0.6, {"R": "arms", "look": "driver", "shrug": 1.0}]]},
		"BAD_2": {"at": [[0.0, {"look": Vector2(0.4, 0.3)}], [0.75, {"R": "wave", "look": "driver"}]]},
		# "Ooh, disco lights! | Where's the music?": a fist in the air at the window, then arms open to the driver
		"POLICE": {"at": [[0.0, {"look": "window"}], [0.12, {"R": "fist", "look": "window", "party": 1.0}],
			[0.55, {"R": "arms", "look": "driver", "shrug": 0.8}]]},
	},
	# The Tourist (plan): amazed by everything; the camera lives in the left hand, the right one points, waves and
	# joins it at the eye ("click" = a photo once the camera is there).
	"TOURIST": {
		# "Hi! Is this a real flying taxi? | Can I take a picture of you? | Just you and the meter?"
		"BOARD_1": {"at": [[0.0, {"R": "wave", "look": "driver", "fwd": 0.1}], [0.24, {"look": Vector2(0.2, -0.3)}],
			[0.42, {"L": "camchest", "R": "offer", "look": "driver", "fwd": 0.12}], [0.72, {"L": "camchest", "R": "camr", "look": "driver", "fwd": 0.12}]],
			"then": [[0.35, {"L": "camchest", "R": "camr", "look": "driver", "nod": 0.6}], [2.3, {"L": "snap", "R": "camr", "look": "driver", "click": true}],
			[3.9, {"L": "camview", "R": "camr", "look": Vector2(0.02, 0.42)}], [4.9, {"L": "camchest", "look": "driver", "nod": 0.8}]]},
		# "My guidebook says never fly below floor three hundred. | So, let's fly below floor three hundred!"
		"BOARD_2": {"at": [[0.0, {"R": "wag", "look": "driver"}], [0.5, {"R": "fist", "look": "driver", "fwd": 0.1, "party": 1.0}],
			[0.78, {"R": "jabdown", "look": BELOW}]]},
		# "Take the long way, please. | I'm on holiday | and I want to see everything!"
		"BOARD_3": {"at": [[0.0, {"look": "driver"}], [0.34, {"R": "heart", "look": "driver"}],
			[0.62, {"L": "camout", "R": "arms", "look": "window"}], [0.84, {"L": "camout", "R": "arms", "look": Vector2(0.35, -0.2)}]]},
		# "My wife stayed at the hotel. | Says the smog is 'not on the itinerary'."
		"BOARD_4": {"at": [[0.0, {"R": "wave", "look": Vector2(-0.45, 0.0)}], [0.34, {"L": "camout", "R": "arms", "look": "driver", "shrug": 1.0}],
			[0.6, {"L": "quote", "R": "quote", "look": "driver", "fwd": 0.08}]]},
		# "What's that big shiny tower?" / "And that one?" / "And the dark one with the burning sign?"
		"TALK1_1": {"at": [[0.0, {"R": "tower", "look": Vector2(-0.95, -0.18), "side": 0.5}], [0.75, {"R": "tower", "look": "driver"}]]},
		"TALK1_2_D": {"at": [[0.0, {"look": "driver", "nod": 0.8}]]},
		"TALK1_3": {"at": [[0.0, {"R": "tower", "look": Vector2(-0.65, 0.0), "fwd": 0.12}]]},
		"TALK1_4_D": {"at": [[0.0, {"look": "driver", "nod": 0.8}]]},
		"TALK1_5": {"at": [[0.0, {"L": "camchest", "R": "tower", "look": Vector2(-0.95, 0.2), "side": 0.7}],
			[0.7, {"L": "camchest", "R": "tower", "look": "driver"}]]},
		# (driver) "That one owns the banks.": a photo of it
		"TALK1_6_D": {"at": [[0.0, {"L": "camchest", "look": "driver"}], [0.3, {"L": "snap", "R": "camr", "look": Vector2(-0.8, -0.02), "click": true}]]},
		# "Is it true people live down in the smog?": leans to the window, looking down
		"TALK2_1": {"at": [[0.0, {"look": BELOW, "side": 1.0}], [0.62, {"look": "driver", "fwd": 0.1}]]},
		# "Oh wow! | What's it like?": an eager lean forward, the camera in both hands
		"TALK2_3": {"at": [[0.0, {"R": "arms", "look": "driver", "fwd": 0.05}], [0.36, {"L": "camchest", "R": "camr", "look": "driver", "fwd": 0.34}]]},
		# "That's so authentic. | Can I visit?"
		"TALK2_5": {"at": [[0.0, {"R": "heart", "look": "driver", "fwd": 0.2}], [0.55, {"L": "camchest", "R": "camr", "look": "driver", "fwd": 0.38}]]},
		# (driver) "No.": sinks back
		"TALK2_6_D": {"at": [[0.0, {"look": "driver", "fwd": 0.2}], [0.55, {"look": Vector2(0.15, 0.42), "slump": 0.08, "shrug": 0.7}]]},
		# In the smog: "What's that over there?" / "And over there?" / "And the bit with the light in it?"
		"TALK3_1": {"at": [[0.0, {"R": "tower", "look": Vector2(-0.95, 0.0), "side": 0.5}], [0.75, {"R": "tower", "look": "driver"}]]},
		"TALK3_2_D": {"at": [[0.0, {"look": "driver", "nod": 0.8}]]},
		"TALK3_3": {"at": [[0.0, {"R": "tower", "look": Vector2(-0.65, 0.1), "fwd": 0.12}]]},
		"TALK3_4_D": {"at": [[0.0, {"look": "driver", "nod": 0.8}]]},
		"TALK3_5": {"at": [[0.0, {"L": "camchest", "R": "tower", "look": Vector2(-0.95, 0.15), "side": 0.7}],
			[0.7, {"L": "camchest", "R": "tower", "look": "driver"}]]},
		"TALK3_6_D": {"at": [[0.0, {"L": "camchest", "look": "driver"}], [0.3, {"L": "snap", "R": "camr", "look": Vector2(-0.8, -0.02), "click": true}]]},
		# "My guidebook says there's a famous view from here." / "I can't see anything." / "Do they sell postcards of it?"
		"TALK4_1": {"at": [[0.0, {"R": "wag", "look": "driver"}], [0.55, {"R": "tower", "look": "window", "side": 0.4}]]},
		"TALK4_3": {"at": [[0.0, {"look": BELOW, "side": 0.8}], [0.5, {"R": "arms", "look": "driver", "shrug": 0.9}]]},
		"TALK4_4_D": {"at": [[0.0, {"L": "camchest", "look": "driver"}], [0.35, {"L": "snap", "R": "camr", "look": Vector2(-0.8, -0.02), "click": true}]]},
		"TALK4_5": {"at": [[0.0, {"L": "camchest", "R": "camr", "look": "driver", "fwd": 0.3}]]},
		# The suburbs: "What's that blue thing behind the house?" / "And that one?" / "And the really big one?"
		"TALK5_1": {"at": [[0.0, {"R": "tower", "look": BELOW, "side": 0.8}], [0.75, {"R": "tower", "look": "driver"}]]},
		"TALK5_2_D": {"at": [[0.0, {"look": "driver", "nod": 0.8}]]},
		"TALK5_3": {"at": [[0.0, {"R": "tower", "look": BELOW, "fwd": 0.12}]]},
		"TALK5_4_D": {"at": [[0.0, {"look": "driver", "nod": 0.8}]]},
		"TALK5_5": {"at": [[0.0, {"L": "camout", "R": "arms", "look": "window"}], [0.7, {"L": "camout", "R": "arms", "look": "driver"}]]},
		"TALK5_6_D": {"at": [[0.0, {"L": "camchest", "look": "driver"}], [0.3, {"L": "snap", "R": "camr", "look": Vector2(-0.8, 0.05), "click": true}]]},
		# "It's so clean! | Who lives here?" / "Do you come here often?"
		"TALK6_1": {"at": [[0.0, {"L": "camout", "R": "arms", "look": "window"}], [0.45, {"R": "tower", "look": "driver"}]]},
		"TALK6_3": {"at": [[0.0, {"L": "camchest", "R": "camr", "look": "driver", "fwd": 0.3}]]},
		# "Whee! Again! | Can you do that again?": both arms up as on a rollercoaster
		"ROUGH_1": {"at": [[0.0, {"L": "camup", "R": "whee", "look": Vector2(0.1, -0.2)}], [0.5, {"L": "camchest", "R": "camr", "look": "driver", "fwd": 0.2}]]},
		# "Is the shaking part of the tour? | It's going in my review either way!"
		"ROUGH_2": {"at": [[0.0, {"L": "camchest", "R": "camr", "look": "driver", "laugh": 0.8}], [0.55, {"L": "camchest", "R": "wag", "look": "driver"}]]},
		# "Best ride of my life! | Five stars, | and I'm putting you on my fridge!"
		"GOOD_1": {"at": [[0.0, {"L": "camout", "R": "arms", "look": "driver"}], [0.32, {"R": "thumb", "look": "driver"}],
			[0.55, {"L": "snap", "R": "camr", "look": "driver", "click": true}]]},
		"GOOD_2": {"at": [[0.0, {"R": "offer", "look": "driver"}]]},
		# "That was... a lot of walls.": the camera hugged, a look at them
		"BAD": {"at": [[0.0, {"L": "camchest", "R": "camr", "look": "window"}], [0.5, {"L": "camchest", "R": "camr", "look": "driver"}]]},
		# "Cool, police! | Are they going to chase us?": up to the window with the camera, then an eager lean to the driver
		"POLICE": {"at": [[0.0, {"L": "camchest", "R": "camr", "look": "window", "side": 0.5}],
			[0.4, {"L": "camchest", "R": "camr", "look": "driver", "fwd": 0.3}]]},
	},
	# The Android (plan): nothing moves but the head, in snaps, and the ring of light round it ("lamp" = HeadRing.mode).
	# "cock" = the head tilted to the side, "dip" = down (a stiff nod), both snapped too.
	"ANDROID": {
		# the police pull the taxi over / chase it: a look out at them first
		"POLICE": {"at": [[0.0, {"look": "window", "lamp": "red"}], [0.35, {"look": "driver"}]]},
		"BOARD_1": {"at": [[0.0, {"look": "driver", "lamp": "flash"}], [0.6, {"look": "driver"}]]},
		# "You will not take it. That is acceptable.": a tiny tilt of the head
		"BOARD_2": {"at": [[0.0, {"look": "driver"}], [0.45, {"look": "driver", "cock": 0.16}]]},
		# "My threat level is zero.": both palms shown, held still
		"BOARD_3": {"at": [[0.0, {"L": "stop", "R": "stop", "look": "driver"}], [0.62, {"look": "driver"}]]},
		# "Operator. | Do you enjoy your function?": round to the driver in two steps
		"TALK1_1": {"at": [[0.0, {"look": "halfway"}], [0.35, {"look": "driver"}]]},
		# "I carry a mind from place to place.": a finger to the ring
		"TALK1_3": {"at": [[0.0, {"look": "driver"}], [0.42, {"L": "ring", "look": "driver"}], [0.88, {"look": "driver"}]]},
		"TALK1_5": {"at": [[0.0, {"R": "heart", "look": "driver"}], [0.6, {"look": "driver"}]]},
		# "Your blink rate indicates fatigue.": leans in, scanning the driver's face in the mirror
		"TALK2_1": {"at": [[0.0, {"look": "driver", "fwd": 0.16, "lamp": "amber"}], [0.9, {"look": "driver"}]]},
		"TALK2_3": {"at": [[0.0, {"look": "driver", "cock": 0.16}]]},
		# "... I will keep you on a list.": taps the ring
		"TALK2_5": {"at": [[0.0, {"look": "driver", "cock": 0.16}], [0.68, {"L": "ring", "look": "driver", "lamp": "amber"}]]},
		"ROUGH": {"at": [[0.0, {"look": Vector2.ZERO, "lamp": "red"}], [0.4, {"look": "driver"}]]},
		"GOOD": {"at": [[0.0, {"look": "driver"}], [0.12, {"look": "driver", "dip": 0.3}], [0.24, {"look": "driver"}]]},
		"BAD_2": {"at": [[0.0, {"look": "driver"}], [0.12, {"look": "driver", "dip": 0.3}], [0.24, {"look": "driver"}],
			[0.45, {"look": "driver", "lamp": "send"}]]},
		"BAD": {"at": [[0.0, {"look": "driver"}], [0.12, {"look": "driver", "dip": 0.3}], [0.24, {"look": "driver"}]]},
	},
	"ELDER": {
		# the police pull the taxi over / chase it: a look out at them first
		"POLICE": {"at": [[0.0, {"R": "heart", "look": "window"}], [0.4, {"R": "heart", "look": "driver"}], [0.9, {"look": "driver"}]]},
		# "these old knees": a little lean forward, both hands patting the knees (owner)
		"BOARD_1": {"at": [[0.0, {"look": "driver"}], [0.3, {"L": "kneepat", "R": "kneepat", "fwd": 0.1, "look": Vector2(0.0, 0.3)}],
			[0.62, {"L": "kneepat", "R": "kneepat", "fwd": 0.1, "look": "driver"}], [0.85, {"L": "kneepat", "R": "kneepat", "look": "driver"}]]},
		# "Don't rush, dear.": a hand patting the air down, gently
		"BOARD_2": {"at": [[0.0, {"R": "hush", "look": "driver"}], [0.5, {"look": "driver", "nod": 0.6}]]},
		# "Floor one-twelve. Yes, in the smog. I was born there": down out of the window
		"BOARD_3": {"at": [[0.0, {"look": "driver"}], [0.3, {"look": BELOW}], [0.8, {"look": "driver", "nod": 0.6}]]},
		# "There used to be sky down there. Real sky. I flew kites from the roof.": the hand follows a kite up
		"TALK1_1": {"at": [[0.0, {"look": BELOW}], [0.5, {"R": "kite", "look": "kite"}], [0.94, {"look": "driver"}]]},
		# "Progress happened. Then more progress. Then nobody could see the kites.": a shrug, then down again
		"TALK1_3": {"at": [[0.0, {"look": "driver", "shrug": 1.0}], [0.3, {"look": "driver"}], [0.6, {"look": BELOW}]]},
		# "Then fly slower, dear.": taps the glass behind the driver
		"TALK1_5": {"at": [[0.0, {"L": "headtap", "look": "driver", "fwd": 0.22}], [0.5, {"look": "driver"}]]},
		"TALK2_1": {"at": [[0.0, {"look": "driver", "nod": 1.0}]]},
		"TALK2_3": {"at": [[0.0, {"look": "driver"}]]},
		# "I told him: at least taxi drivers meet people. Cargo never says thank you.": a short wag of the finger
		# on "Cargo" (owner; the word comes at 0.61-0.71 of the line, by language and voice)
		"TALK2_5": {"at": [[0.0, {"look": "driver"}], [0.65, {"R": "wag", "look": "driver"}], [0.9, {"look": "driver"}]]},
		# "Fifty-two years with my wife. Every one of them by taxi. We never could park."
		"TALK2_6": {"at": [[0.0, {"R": "heart", "look": "window"}], [0.6, {"R": "heart", "look": "driver"}], [0.8, {"look": "driver", "nod": 0.6}]]},
		# "Oh! My heart." / "I'm holding on."
		"ROUGH_1": {"at": [[0.0, {"R": "heart", "look": Vector2(0.0, 0.3)}], [0.4, {"R": "heart", "look": "driver"}], [0.9, {"look": "driver"}]]},
		"ROUGH_2": {"at": [[0.0, {"look": Vector2(0.1, -0.14)}], [0.45, {"look": "driver"}]]},
		"GOOD_1": {"at": [[0.0, {"look": "driver"}], [0.1, {"R": "offer", "look": "driver"}]]},
		"GOOD_2": {"at": [[0.0, {"R": "heart", "look": "driver", "nod": 0.6}]]},
		"BAD": {"at": [[0.0, {"look": Vector2(0.3, 0.2), "shake": 1.0}]]},
	},
	"WORKER": {
		# the police pull the taxi over / chase it: a look out at them first
		"POLICE": {"at": [[0.0, {"look": "window"}], [0.3, {"look": "driver"}], [0.55, {"slump": 0.12, "look": Vector2(0.0, -0.4), "eyes": 1.0}]]},
		"BOARD_1": {"at": [[0.0, {"look": "driver"}], [0.55, DOZE_BACK]],
			"after": "doze", "sleep": true},
		"BOARD_2": {"at": [[0.0, {"R": "raise", "look": "driver"}], [0.35, {"R": "eyes", "eyes": 1.0, "look": Vector2(0.0, 0.25)}],
			[0.85, {}]]},
		"BOARD_3": {"at": [[0.0, {"look": "driver"}], [0.62, {"R": "self", "look": "driver"}]]},
		"BOARD_4": {"at": [[0.0, {"look": "driver"}], [0.25, {"L": "lap", "R": "lap", "look": Vector2(0.0, 0.5)}]]},
		"TALK1_1": {"at": [[0.0, {"look": "driver", "slump": 0.0}]]},
		"TALK1_3": {"at": [[0.0, {"look": "driver"}], [0.25, {"L": "tap"}], [0.8, {}]]},
		"TALK1_5": {"at": [[0.0, {"look": "window"}], [0.55, {"look": "driver"}]]},
		"TALK2_1": {"at": [[0.0, {"look": "driver", "fwd": 0.42, "slump": -0.1, "L": "knees", "R": "knees"}]]},
		"TALK2_5": {"at": [[0.0, {"look": "driver"}], [0.45, {"slump": 0.12, "look": Vector2(0.0, -0.4), "eyes": 1.0, "laugh": 1.0}]],
			"after": "rest"},
		"ROUGH": {"at": [[0.0, {"L": "toolbox", "look": "driver"}], [0.6, {}]]},
		"GOOD": {"at": [[0.0, {"look": "driver"}], [0.2, {"R": "brow"}], [0.42, {"R": "salute"}],
			[0.65, {"R": "knee", "L": "lid"}]], "after": "hold"},
		# "Late. Now the plant docks me an hour. Thanks." - a sarcastic thumbs up on "thanks" (owner).
		"BAD_1": {"at": [[0.0, {"look": "driver"}], [0.6, {"R": "thumb"}]], "after": "hold"},
		"BAD": {"at": [[0.0, {"look": "driver"}], [0.15, {"R": "wave"}], [0.65, {}]]},
	},
	# The VIP (plan): the bag on the lap, hands crossed on it; small, slow, disdainful gestures with the right
	# hand, the left stays on the bag
	"VIP": {
		# the police pull the taxi over / chase it: a look out at them first
		"POLICE": {"at": [[0.0, {"look": "window"}], [0.3, {"look": "driver", "shake": 0.6}], [0.75, {"look": "window"}]]},
		# "Gently, please. I've just had my spine aligned.": settles in slowly, a hand to the lower back,
		# eyes shut for a moment
		"BOARD_1": {"at": [[0.0, {"R": "back", "slump": -0.12, "look": Vector2(0.0, 0.1)}],
			[0.55, {"R": "back", "eyes": 1.0, "look": Vector2(0.0, -0.05)}], [0.92, {}]]},
		# "Is it... clean in there?": one finger along the seat beside her, then a look at the fingertip
		"BOARD_2": {"at": [[0.0, {"look": "driver"}], [0.35, {"R": "seat", "look": Vector2(-0.35, 0.55)}],
			[0.7, {"R": "tip", "look": Vector2(-0.05, 0.45)}]]},
		# "You'll know it by the silence": eyes closed, a finger raised
		"BOARD_3": {"at": [[0.0, {"look": "driver"}], [0.5, {"R": "finger", "eyes": 1.0, "look": Vector2(0.0, -0.1)}]]},
		# "Do you ever go down... there?": a small nod down towards the window, not looking at it
		"TALK1_1": {"at": [[0.0, {"look": "driver"}], [0.5, {"look": Vector2(-0.15, 0.3)}], [0.75, {"look": "driver"}]]},
		# "masks with little diamonds": the hand rises to cover the face (a mask)
		"TALK1_3": {"at": [[0.0, {"look": "driver"}], [0.55, {"R": "mask", "look": "driver"}], [0.9, {"look": "driver"}]]},
		# "Ha! You people are so funny.": a polite little laugh, a hand to the chest
		"TALK1_5": {"at": [[0.0, {"R": "self", "laugh": 0.7, "look": "driver"}]]},
		# "He owned eleven thousand of them.": examines the nails
		"TALK2_3": {"at": [[0.0, {"look": "driver"}], [0.3, {"R": "tip", "look": Vector2(-0.05, 0.45)}]]},
		# (driver) "...six hundred a day too?": freezes, then a slow turn of the head to the driver
		"TALK2_4_D": {"at": [[0.0, {"look": "window"}], [0.65, {"look": "driver"}]]},
		# "Driver. Let's enjoy the quiet.": turns away to the window, hands back on the bag
		"TALK2_5": {"at": [[0.0, {"look": "driver"}], [0.4, {"look": "window"}]], "after": "hold"},
		# turbulence: grabs the seat in front, then smooths the clothes
		"ROUGH": {"at": [[0.0, {"R": "grab", "look": "driver"}], [0.55, {"R": "lapel", "look": Vector2(0.0, 0.4)}], [0.9, {}]]},
		# "Here, for your... little family.": a hand held forward (a banknote between two fingers, later)
		"GOOD_1": {"at": [[0.0, {"look": "driver"}], [0.5, {"R": "offer", "look": "driver"}]], "after": "hold"},
		"GOOD": {"at": [[0.0, {"look": "driver"}]]},
		# "I don't want to touch the screen.": both hands up, away from the phone
		"BAD_2": {"at": [[0.0, {"look": "driver"}], [0.4, {"R": "stop", "L": "stop", "look": "driver"}], [0.9, {}]]},
		"BAD": {"at": [[0.0, {"look": "driver"}]]},
	},
	# The Exec (plan): the coffee cup never leaves the right hand, so the left one gestures; the cup hand
	# chops, sips, spreads and jabs with the cup in it.
	"EXEC": {
		# the police pull the taxi over / chase it: a look out at them first
		"POLICE": {"at": [[0.0, {"look": "window"}], [0.4, {"look": "driver", "shake": 0.7}]]},
		# "I have nine minutes. You have eight." taps the watch, then points forward
		"BOARD_1": {"at": [[0.0, {"L": "watchtap", "look": Vector2(-0.2, 0.55)}], [0.55, {"L": "point", "look": Vector2(0.15, 0.0)}],
			[0.92, {}]]},
		# "Don't talk, just fly": a palm up at the driver without looking, eyes out of the window
		"BOARD_2": {"at": [[0.0, {"L": "stop", "look": "window"}], [0.8, {"look": "window"}]]},
		# "Farewell lies a lot": out of the window, a glance at the driver, back
		"BOARD_3": {"at": [[0.0, {"look": "window"}], [0.4, {"look": "driver", "fwd": 0.05}], [0.8, {"look": "window"}]]},
		# on the earpiece: hand at the ear, the cup hand cuts sideways
		"TALK1_1": {"at": [[0.0, {"L": "ear", "look": Vector2(0.2, 0.1)}], [0.15, {"L": "ear", "R": "chop", "look": Vector2(0.2, 0.1)}]]},
		# (driver) "Busy day?": a finger up, "one moment", then a tap on the earpiece ends the call
		"TALK1_2_D": {"at": [[0.0, {"L": "finger", "look": "window"}], [0.65, {"L": "ear", "look": "window"}]]},
		# "Every day is busy...": to the driver
		"TALK1_3": {"at": [[0.0, {"look": "driver"}]]},
		# "Turn left, I can see the tower": leans forward, points left past the driver's head
		"TALK1_3_B": {"at": [[0.0, {"L": "pointleft", "fwd": 0.25, "look": Vector2(0.35, 0.05)}]]},
		# "The navigator doesn't have a meeting": sits back, taps the watch
		"TALK1_5": {"at": [[0.0, {"look": "driver", "slump": 0.04}], [0.3, {"L": "watchtap", "slump": 0.04, "look": Vector2(-0.2, 0.55)}]]},
		# "How much does a cab like this make?": leans in, an open palm towards the driver
		"TALK2_1": {"at": [[0.0, {"L": "offer", "fwd": 0.28, "look": "driver"}]]},
		# "Have you considered passive income?": hands spread, the salesman
		"TALK2_3": {"at": [[0.0, {"look": "driver"}], [0.25, {"L": "spread", "R": "cupout", "look": "driver"}]]},
		# "I'll mention that on my podcast": a finger-gun at the driver, then a sip
		"TALK2_5": {"at": [[0.0, {"L": "gun", "look": "driver", "laugh": 0.6}], [0.55, {"R": "sip", "tilt": 0.6, "look": Vector2(0.05, -0.12)}]]},
		# turbulence: grabs the case, the cup held up and away, then straightens the jacket
		"ROUGH_1": {"at": [[0.0, {"L": "clutch", "R": "cupaway", "look": "driver"}], [0.5, {"L": "lapel", "look": Vector2(0.0, 0.4)}],
			[0.9, {}]]},
		# "If my coffee spills": the cup up and away from the suit, a glare at it, then at the driver
		"ROUGH_2": {"at": [[0.0, {"R": "cupaway", "look": Vector2(-0.45, 0.15)}], [0.5, {"R": "cupaway", "look": "driver"}]]},
		"GOOD": {"at": [[0.0, {"look": "driver"}], [0.45, {"look": Vector2(0.0, 0.25)}], [0.6, {"look": "driver"}]]},
		"BAD": {"at": [[0.0, {"look": "driver"}], [0.2, {"R": "jab", "look": "driver"}], [0.75, {}]]},
	},
	# The Shady Client (plan): sits on the right (the bag on their left), the left arm along the bag,
	# the right hand comes out of the pocket to gesture. Looking back = turned round to the rear window
	# over the left shoulder, the right hand bracing on the bag (like the "rear" idle).
	"SHADY": {
		# the police pull the taxi over / chase it: a look out at them first
		"POLICE": {"at": [[0.0, {"L": "over", "R": "brace", "look": "window"}], [0.3, {"L": "over", "R": "brace", "look": "driver", "twist": 0.4}]], "after": "hold"},
		# "Don't look at me. Look at the road.": straight into the mirror, two fingers from the eyes forward
		"BOARD_1": {"at": [[0.0, {"look": "driver"}], [0.3, {"R": "brow", "look": "driver"}],
			[0.5, {"R": "point", "look": "driver"}], [0.85, {"look": "driver"}]]},
		# "Not fast, not slow. Like a normal person.": a flat palm moving level, "smooth"
		"BOARD_2": {"at": [[0.0, {"look": "driver"}], [0.2, {"R": "smooth", "look": "driver"}], [0.85, {"look": "driver"}]]},
		# "I'm a dentist.": taps the bag, a glance at it, back at the driver
		"BOARD_3": {"at": [[0.0, {"look": "driver"}], [0.45, {"L": "pat", "look": Vector2(0.35, 0.35)}],
			[0.75, {"look": "driver"}]]},
		# "See the grey car, two lanes back?": turns round to the rear window and stays there
		"TALK1_1": {"at": [[0.0, {"look": Vector2(1.2, -0.05), "twist": 0.7, "R": "brace"}]]},
		"TALK1_2_D": {"at": [[0.0, {"look": Vector2(1.2, -0.05), "twist": 0.7, "R": "brace"}]]},
		"TALK1_3": {"at": [[0.0, {"look": Vector2(1.2, -0.05), "twist": 0.7, "R": "brace"}]]},
		"TALK1_4_D": {"at": [[0.0, {"look": Vector2(1.2, -0.05), "twist": 0.7, "R": "brace"}]]},
		# "Lose it. In the smog.": turns to the driver, jabs a finger down ("smog")
		"TALK1_5": {"at": [[0.0, {"look": "driver"}], [0.3, {"R": "jabdown", "look": "driver", "fwd": 0.12}], [0.85, {"look": "driver"}]]},
		# "So it's a big bonus.": leans in to the driver, confidential, then sits back
		"TALK1_7": {"at": [[0.0, {"look": "driver", "fwd": 0.35, "twist": 0.15, "slump": -0.04}],
			[0.9, {"look": "driver", "slump": 0.1}]]},
		# (driver) "What's in the bag?": both hands on the bag, pulls it close
		"TALK2_1_D": {"at": [[0.0, {"L": "over", "R": "brace", "look": Vector2(0.3, 0.3), "twist": 0.45}]]},
		# "Teeth.": a slow turn to the driver, a stare
		"TALK2_2": {"at": [[0.0, {"L": "over", "R": "brace", "look": "driver", "twist": 0.4}]]},
		"TALK2_3_D": {"at": [[0.0, {"L": "over", "look": "driver", "twist": 0.3}]]},
		# "Sure. Let's say dental supplies.": pats the bag
		"TALK2_4": {"at": [[0.0, {"look": "driver"}], [0.35, {"L": "pat", "look": "driver"}], [0.85, {"look": "driver"}]]},
		# rough flying: an arm thrown over the bag, the other on it, a glare at the mirror
		"ROUGH": {"at": [[0.0, {"L": "over", "R": "brace", "look": "driver", "twist": 0.4}], [0.85, {"look": "driver"}]]},
	},
	"STREAMER": {
		# the police pull the taxi over / chase it: a look out at them first
		"POLICE": {"at": [[0.0, {"look": "window"}], [0.2, {"look": "phone", "laugh": 0.6}], [0.65, {"L": "wave", "look": "phone"}]]},
		# "Hiii chat! We're in a REAL flying cab. | Say hi to the driver! | ...Say hi!": a wave to the camera, then the
		# phone swung round to film the driver, shaken on the second "say hi"
		"BOARD_1": {"at": [[0.0, {"L": "wave", "look": "phone"}], [0.45, {"R": "sfshow", "look": "driver"}],
			[0.8, {"R": "sfshow", "look": "driver", "wiggle": 1.0}]]},
		# "Can you, like, fly through something? Something dangerous? | Chat is bored.": back to the face, then a lean
		"BOARD_2": {"at": [[0.0, {"look": "phone", "cock": 0.15}], [0.62, {"look": "driver", "fwd": 0.18}]]},
		# "Don't worry, I'll blur your face. | Unless you're hot. Are you hot?": the phone at the driver, then leaning
		# out to see them in the mirror
		"BOARD_3": {"at": [[0.0, {"R": "sfdriver", "look": "driver"}], [0.5, {"R": "sfshow", "look": "driver", "fwd": 0.22, "side": -0.5}]]},
		# "Chat wants to know / Chat says ...": reads the phone, then turns it to the driver
		"TALK1": {"at": [[0.0, {"R": "sfread", "look": "phone"}], [0.6, {"R": "sfshow", "look": "driver"}]]},
		# "Chat says "ratio". | I don't know what that means either.": stays on the phone, a look up at the driver (owner)
		"TALK1_5": {"at": [[0.0, {"R": "sfread", "look": "phone"}], [0.5, {"R": "sfread", "look": "driver"}]]},
		"TALK1_2_D": {"at": [[0.0, {"R": "sfshow", "look": "driver"}]]},
		"TALK1_4_D": {"at": [[0.0, {"R": "sfshow", "look": "driver"}], [0.5, {"R": "sfread", "look": "phone", "laugh": 0.6}]]},
		"TALK2_1": {"at": [[0.0, {"R": "sfread", "look": "phone"}], [0.55, {"R": "sfshow", "look": "driver"}]]},
		"TALK2_2_D": {"at": [[0.0, {"R": "sfshow", "look": "driver"}]]},
		# "Ha! Chat loves you! | Ten thousand watching! | Wave!"
		"TALK2_3": {"at": [[0.0, {"R": "sfread", "look": "phone", "laugh": 0.8}], [0.3, {"R": "sfshow", "look": "driver"}],
			[0.75, {"R": "sfshow", "L": "wave", "look": "driver"}]]},
		# (driver) "Hi, chat. Tip your driver.": back to the face, laughing
		"TALK2_4_D": {"at": [[0.0, {"R": "sfshow", "look": "driver"}], [0.5, {"look": "phone", "laugh": 1.0}]]},
		# "OH MY GOD, did you see that, chat? | Clip it! Clip it!": the phone shaking in the air, the other hand jabbing at it
		"ROUGH_1": {"at": [[0.0, {"R": "sfrough", "look": "phone", "wiggle": 1.0}], [0.5, {"R": "sfrough", "L": "sftap", "look": "phone", "wiggle": 0.6}]]},
		# "That was SO real. | Do it again but slower, the stream lagged.": taps the screen
		"ROUGH_2": {"at": [[0.0, {"look": "phone", "laugh": 0.6}], [0.4, {"R": "sfread", "L": "sftap", "look": "phone"}]]},
		"ROUGH": {"at": [[0.0, {"R": "sfrough", "look": "phone", "wiggle": 1.0}]]},
		# a selfie with the driver, two fingers up
		"GOOD": {"at": [[0.0, {"R": "sfgroup", "look": "phone"}], [0.3, {"R": "sfgroup", "L": "peace", "look": "phone", "cock": 0.2}]]},
		# reads the verdict, the phone goes down, a look away
		"BAD": {"at": [[0.0, {"R": "sfread", "look": "phone"}], [0.55, {"R": "sflap", "look": "window"}]]},
	},
}

## Dozing off against the seat (owner 2026-12-12): leaning back only a little, the head tipped back
## over the top of the headrest (TaxiInterior HEADREST_SIDE), face up, eyes shut.
const BELOW := "below"   # down out of their window, into the smog
const DOZE_BACK := {"slump": 0.04, "look": Vector2(0.0, -0.95), "eyes": 1.0}

## Idle actions between lines: [name, seconds (min, max), weight].
const IDLES := {
	"WORKER": [["doze", Vector2(10.0, 20.0), 3.0], ["neck", Vector2(4.5, 5.5), 1.0], ["eyes", Vector2(2.2, 3.0), 1.0],
		["roll", Vector2(2.4, 2.8), 1.0], ["yawn", Vector2(3.0, 3.6), 1.0], ["window", Vector2(4.0, 7.0), 1.5]],
	# (plan: a silent call, sips, checks the watch, drums on the case, looks ahead at the route)
	"EXEC": [["call", Vector2(6.0, 9.0), 2.0], ["sip", Vector2(2.8, 3.4), 2.0], ["watch", Vector2(2.2, 2.8), 1.5],
		["drum", Vector2(2.5, 3.5), 1.5], ["ahead", Vector2(3.0, 5.0), 1.0], ["window", Vector2(3.0, 6.0), 1.0]],
	# (plan: checks the rear window over the shoulder, watches the driver in the mirror, pats the bag)
	"SHADY": [["rear", Vector2(3.6, 4.6), 2.0], ["mirror", Vector2(3.0, 5.0), 2.0], ["pat", Vector2(1.4, 1.8), 1.0],
		["window", Vector2(2.5, 4.0), 1.0]],
	# (plan: the window only above the smog, in it eyes ahead, displeased; a fingertip inspected for dust; the
	# ring turned; the phone held up now and then, never put down)
	"VIP": [["gaze", Vector2(4.0, 7.0), 2.0], ["tip", Vector2(3.0, 3.8), 1.0], ["glove", Vector2(6.0, 7.0), 1.0],
		["phone", Vector2(5.0, 8.0), 1.5]],
	# (plan: a slow look down into the smog, a nod to themselves, dozes off and wakes with a start, the collar)
	"ELDER": [["below", Vector2(5.0, 8.0), 2.0], ["nod", Vector2(2.2, 3.0), 1.0], ["doze", Vector2(6.0, 9.0), 1.0],
		["collar", Vector2(2.6, 3.2), 1.0]],
	# (plan: the head snaps to the window or the driver and stays dead still; now and then a scan)
	"ANDROID": [["window", Vector2(2.5, 4.5), 1.5], ["stare", Vector2(2.5, 4.5), 1.5], ["scan", Vector2(3.4, 4.0), 1.0]],
	# (plan: a blurry selfie, hiccups, dancing sitting down, a wave out of the window at nobody, nodding off)
	"PARTIER": [["selfie", Vector2(5.4, 6.2), 1.5], ["hiccup", Vector2(4.4, 5.0), 1.5], ["dance", Vector2(5.0, 8.0), 1.5],
		["wavewin", Vector2(3.6, 4.4), 1.0], ["loll", Vector2(5.0, 7.0), 1.5], ["window", Vector2(3.0, 5.0), 1.0]],
	# (plan: photos out of the window, checks them on the screen, the face at the glass, the rear window)
	"TOURIST": [["photo", Vector2(5.6, 6.4), 3.0], ["check", Vector2(4.0, 5.0), 1.0], ["press", Vector2(4.0, 6.0), 1.5],
		["lookback", Vector2(3.6, 4.6), 1.0]],
	# (plan: arms crossed, each out of their own window; a glance at the other, quickly away; a sigh; a peek at the
	# other one's phone)
	"COUPLE": [["sulk", Vector2(5.0, 8.0), 2.0], ["glance", Vector2(2.4, 3.0), 1.5], ["sigh", Vector2(2.8, 3.2), 1.0], ["peek", Vector2(3.0, 3.8), 1.0]],
	# (plan: talking to the camera, filming out of the window, reading the chat, a peace sign)
	"STREAMER": [["stream", Vector2(5.0, 8.0), 3.0], ["filmout", Vector2(4.0, 6.0), 1.5], ["chat", Vector2(3.5, 5.0), 2.0],
		["vsign", Vector2(2.8, 3.6), 1.0]],
	"": [["window", Vector2(4.0, 7.0), 2.0], ["down", Vector2(2.5, 4.0), 1.0], ["shift", Vector2(1.2, 1.6), 1.0]],
}
const STICK_GRIP := Vector3(0.02, 0.034, 0.09)   # a wrist from the crook's middle: out to its side, up, back
const STICK_TOP_ON := 0.02     # the top hand that much further forward ...
const STICK_TOP_CURL := 0.5    # ... and its fingers curled less: full, they went 1.6 cm into the lower hand (measured)
const STICK_LANDED := 0.02     # m from its place: the palm is on the crook
const STICK_OPEN := 0.12      # of the curl until then
var _gripped := {}
const STICK_OVER := 0.028   # the right hand that much higher: it lies on the left one
var _stick_xf := Transform3D.IDENTITY
const IDLE_GAP := Vector2(6.0, 15.0)   # seconds between idle actions
const IDLE_GAP_ANDROID := Vector2(3.0, 7.0)
const IDLE_GAP_TOURIST := Vector2(2.5, 6.0)   # (never still for long)
const SNAP := 7.0          # rad/s: the Android's head goes at one speed, then stops dead
const LEVEL := -0.34       # the head's pitch that looks straight ahead on that upright back
var _ring: HeadRing        # the Android's light round the head
var _lamp := ""
var _cock := 0.0
var _dip := 0.0
## The Partier: the body follows the car late and too far (a soft spring), circles slowly on its own, the head
## flops after it.
const DRUNK_K := 16.0      # 1/s2: the spring ...
const DRUNK_D := 3.4       # 1/s: ... and its damping (low: it overshoots)
const DRUNK_GAIN := 1.8    # x everyone else's lean (plan: twice)
const DRUNK_MAX := Vector2(0.34, 0.3)   # rad: to the sides (the door is close), forward
const KNEES_TOGETHER := 0.1   # rad each thigh is turned in, in a dress (owner: the seat showed between them)
const KNEES_APART := 0.17  # rad each thigh is turned out (not in the dress: model 7)
const BEAT := 6.6          # rad/s of the dance (a nod every half turn)
const EVENTS := {"sick": 4.8, "there": 3.4, "dare": Economy.PAX_STREAMER_DARE_TIME, "dared": 3.0}   # s (event())
var _drunk := Vector2.ZERO
var _drunk_v := Vector2.ZERO
var _loll := 0.0           # rad the head hangs to their left (idle "loll")
var _dance := 0.0          # 0..1 moving to a beat only they hear
var _blink_in := 2.0       # s to the next slow blink
var _event := ""
var _event_t := 0.0

## How much the hands move while they talk (plan: Exec sharp, Partier big, Elder slow, Android none).
const TALK_HANDS := {"WORKER": 0.45, "EXEC": 1.0, "PARTIER": 1.5, "ELDER": 0.5, "ANDROID": 0.0, "VIP": 0.6, "TOURIST": 1.2, "COUPLE": 0.9}   # (the Elder: never off the stick for this, only for a line's own gesture)
## Who doesn't grab anything on a bump (plan: they don't care / are used to it).
const NO_GRAB := ["ANDROID", "WORKER"]
## Whose gestures run into each other: hands set off softly, wrists and fingers turn over on the way. (The others'
## switch at once: approved that way.)
const EASED := ["PARTIER", "TOURIST", "COUPLE"]
const SIDE_LEAN := 0.3     # rad: "side" 1 = leaning to their window
var _camera: Tourist.Cam   # the Tourist's, always in the left hand
var _cam_eyes: Array = []  # Tourist.eyes()
var _cam_has := true       # in the left hand (else on its strap round the neck)
var _cam_reach := 0.0      # s the hand has been on its way to it
var _cam_want := false     # a photo is wanted ("click")
var _cam_still := 0.0      # s it has been in place for it
var _cam_done := false
var _aim_out := Vector2(-0.9, 0.0)
var _side_lean := 0.0

var person: Node3D
var type := ""
var who := "pax"            # "pax" or "pax2" (the couple's second one): whose lines are theirs
var side := 1.0             # +1 on the car's right (the driver is ahead to their left), -1 on the left
var car: Node3D
var recline := 0.4          # Car.PASSENGER_RECLINE

var _ik := {}               # "L"/"R" -> TwoBoneIK3D
var _target := {}           # "L"/"R" -> Node3D (person space)
var _pole := {}
var _hand := {}             # "L"/"R" -> wrist spot now (person space), smoothed
var _look := Vector2.ZERO
var _slump := 0.0
var _fwd := 0.0
var _eyes := 0.0
var _laugh := 0.0
var _laugh_t := -1.0      # time since the laugh started (-1 = none)
var _laugh_head := 0.0    # the head thrown back by the laugh (0..1)
## A laugh (owner, 2026-12-15): the head thrown back and held there while the shoulders shake up and down,
## then the head comes forward again.
const LAUGH_BACK := 0.3      # s to throw the head back
const LAUGH_HOLD := 1.5      # s held back, the shoulders shaking
const LAUGH_FWD := 0.6       # s to bring the head forward again
const LAUGH_STEPS_TIME := LAUGH_HOLD + LAUGH_FWD
const LAUGH_TILT := 0.45     # rad the head goes back at most (with the neck's share on top)
const LAUGH_SHAKE := 0.09    # shoulders up and down while held back


var cross_try := {}   # (tools/render_cross.gd fitting) used instead of CROSS_FINGERS
var _tucked := 0.0   # s left for the folded right hand to wait for the left one (_unfold_order)
var _hug := 0.0  # folded arms: both shoulders rolled forward (CROSS_ROLL)
var _up := 0.0   # a shrug (both shoulders)


func _laugh_curve(t: float) -> float:
	if t < 0.0:
		return 0.0
	if t < LAUGH_BACK:
		return smoothstep(0.0, LAUGH_BACK, t)
	if t < LAUGH_BACK + LAUGH_HOLD:
		return 1.0
	return 1.0 - smoothstep(0.0, LAUGH_FWD, t - LAUGH_BACK - LAUGH_HOLD)


## Wrist to the middle fingertip of the call hand as drawn, along its fingers (x) and palm (y), person
## units: measured after the IK (_place_cup) whatever the hand's place, so no correction loop.
var _ear_reach := Vector2(0.14, 0.0)
var _ear_lift := 0.0   # the left shoulder up with the arm on the call
var _selfie: Node3D         # the Streamer's selfie stick, always in SELFIE_HAND (SelfieHold)
const SELFIE_HAND := "L"    # inboard (they sit on the right): away from the car door, as on the stairs. ACTS write the
                            # stick hand as "R" and the free one as "L"; pose() swaps them.
var _sf := {}               # its stance worked out (_sf_spot): phone, screen_n, q_/p_/wb_/pole_/curls_ per hand
var _sf_wiggle := 0.0       # 0..1 the phone shaken
var _stick: Node3D          # the Elder's walking stick, its tip on the floor between the feet
var _stick_lean := 0.0      # 0 upright .. 1 let go of: fallen against the left knee
var _stick_v := 0.0         # how fast it falls
var _stick_from := 0.0      # picked up: the lean it was raised from ...
var _stick_raise := 0.0     # ... and how far along that is (0..1)
var _stick_pick := ""       # the hand that picks it up
var _stick_skip := ""       # the line whose hand gesture is left out
var _stick_off := {}        # "L"/"R" -> what that hand did last off the stick
var _grip_t := {}           # "L"/"R" -> s since the palm landed on it
var _nod := 0.0             # nods / shakes of the head (how strong now)
var _shake := 0.0
var _shrug := Vector2.ZERO  # shoulders up (left, right)
var _jerk := 0.0            # 1 -> 0 after a start (bump, waking up)
var _bone := {}             # name -> index
var _local := {}            # anchor -> spot in its bone's space (measured once, at rest)
var _lids: Array = []       # [MeshInstance3D, surface, lid material, the material it had]
var _shut := false
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _idle := ""
var _idle_t := 0.0
var _idle_len := 0.0
var _next_idle := 0.0
var _act: Dictionary = {}   # the line act playing (ACTS entry), its stance so far
var _act_key := ""
var _held: Dictionary = {}  # the stance the last line left them in (until talk ends)
const QUOTE_TIME := 1.4     # s of air quotes: one go, however long the line is (owner: again and again was too much)
var _quote_t := 0.0
var _talk_idle := 0.0       # seconds since anyone spoke
var _bump := 99.0
var _speaking := 0.0        # 0..1 their own line is playing
var _doze_back := false
var _aim: HandAim
## Asleep for the rest of the ride (a "sleep" line, e.g. the Worker's "wake me if we crash"; owner
## 2026-12-13): Fares starts no conversation, the idle is the doze; a bump wakes them for WAKE_TIME s
## (they may grumble), then they drop off again. Any other line of theirs ends it (the goodbye).
var asleep := false
var _awake_for := 0.0
const WAKE_TIME := 7.0
## A stance held on top of everything (the acting demo's stills: "talk" = as if speaking, "thumb"...).
var pinned := {}
var _room: ArmRoom
var _cup_turns := {}        # the cup hand's finger turns (_cup_fingers)
## Knee hand height per body model (Models.PEOPLE index), in metres: the thighs differ in thickness
## (owner, 2026-12-13: on the thigh M_Worker's hand floated 13 cm above the leg, F_Worker's sank 3 cm into it).
## The knee hand per body model, person space metres (-z forward). Owner, 2026-12-13 (longer arms):
## male 3 cm up; female up and forward.
const KNEE_FIX := {5: Vector3(0.02, 0.1, -0.02), 10: Vector3(0.0, 0.12, -0.04)}   # (female then 9 cm higher still)
## The toolbox hand per body model: elbow pole (x = out) and the hand moved, person space metres
## (-z forward). Owner, 2026-12-13: male wrist 3 cm up; female up and forward, her elbow further out.
## (female elbow then 5 cm down and closer to the body)
const LID_POLE := {5: Vector3(0.35, -0.3, 0.15), 10: Vector3(0.42, -0.42, 0.15)}
const LID_FIX := {5: Vector3(0.0, 0.03, 0.0), 10: Vector3(0.0, 0.03, -0.02)}   # (female then 2 cm back: picker)
## The Exec's cup hand per body model (M_Suit 2, F_Suit 8): up so the cup's bottom rests on the thigh
## (owner 2026-12-13: male 6-8 cm, female 15 cm higher).
const CUP_FIX := {2: Vector3(0.0, 0.07, 0.0), 8: Vector3(0.0, 0.15, 0.0)}
## The case hand: heel up, fingertips down on the case (owner: 15 degrees, lets them drum).
const EAR_REACH_TIME := 1.3   # s, the earpiece reach on a line (the call idle: 0.24 of its length)
const EAR_BULGE := 0.8   # the call's half circle: 1 = round, less = flatter (its depth forward)
const CASE_TIP := -10.0   # (15 down sank the hand into the case: then 25 up, owner)
var _knee_dbg_once := " ".join(OS.get_cmdline_user_args()).contains("--acting-")
var _lid_ok := {}   # "L"/"R" -> the hand reaches the toolbox lid (_anchor "lid")
var _pole_at := {}   # eased elbow pole per hand
var _bag_elbow := {}
var _twist := 0.0     # the body turned (stance "twist"), smoothed  # the Shady's elbow on the bag (_bag_arm), for its pole
## Neck rub end pose (NECK_STYLES; the owner picks one from photos: --acting-neck)
var neck_style := 1
## How far the neck-rub hand is along its way: 0 = in front of the face (the yawn's lift, elbow down),
## 1 = behind the neck (elbow forward); the hand swings round the side of the head in between.
var neck_arc := 1.0
var neck_elbow := 1.0
## The call's reach (owner's frame review: the hand ran straight up to the ear "on a lace", the arm
## twisting after it; then: no stop at the chest, no elbow up and down again): the hand goes from the
## case to the earpiece on a half circle in a near-vertical plane, out through the front; the elbow swings
## once to its place, there by 2/3 of the way, and stays; the wrist turns from its resting angle to the
## final one smoothly all the way. 0 = resting on the case, 1 = on the earpiece.
var ear_arc := 1.0
var _ear_lin := 0.0   # outside the call idle: ear_arc's clock (0..1 linear, EAR_REACH_TIME each way)   # the elbow's share of the way (starts with the hand, ends with it)
## [hand spot beside the head (head-rest space, right hand; the left mirrors x), elbow pole from the
## shoulder (person space: -z forward)]
const NECK_STYLES := {
	# (the first tries had the hand 12 cm under the head joint = the top of the back, so the elbow had to
	# go out and back to get behind the shoulder: owner wants it forward, like the real thing)
	# nape, elbow out to the side and a little forward (owner, 2026-12-13: forward-and-up covered the
	# face; keep it where it is half way round)
	# (then from the owner's frame notes: lands 10 cm higher, back of the head / upper neck; the elbow
	# stays in front, where it is as the hand passes the ear, not out and back behind the body)
	# (then: the palm sat behind the head and stuck out past its far side, as if rubbing with the wrist;
	# owner: further to his right and closer in, the palm against the neck: 8 cm right, 4 cm in, picked
	# from photos 2026-12-13 for both bodies)
	1: [Vector3(0.12, 0.06, 0.03), Vector3(0.35, -0.15, -0.4)],
	2: [Vector3(0.04, -0.04, 0.07), Vector3(0.3, 0.05, -0.5)],     # nape, elbow forward, a little out, level
	3: [Vector3(0.07, -0.05, 0.05), Vector3(0.2, -0.1, -0.55)],    # under the ear, elbow forward, a little down
}
## Extra turn of each resting palm about the fingers' line (rad; + = the palm turned outward, the thumb
## side up): the owner picks these from a sweep (acting_demo --acting-sweep, ROLL_PICK).
var roll := {"L": 0.0, "R": 0.0}
## ...and tipped up about the car's side-to-side axis (rad; + = fingers up), also picked from a sweep.
var pitch := {"L": 0.0, "R": 0.0}
var tune_knee := Vector3.ZERO       # the tuning picker (--acting-tune): added to the knee hand spot
var tune_lid := Vector3.ZERO        # ... and to the toolbox hand spot
var raw_aim := false   # the sweep: no built-in turns on the knee/lid hands, only roll/pitch above
var idle_at := -1.0    # stills: the idle held at this share of its length (--acting-at=0.5)
## The Exec's takeaway cup in the right hand (follows the hand after the arm IK, stays upright) and the
## earpiece light (blinks blue now and then; steady on a call).
var _cup: Node3D
var _cup_palm := Vector3.ZERO   # the palm's direction in the wrist bone's own space
var _ear: StandardMaterial3D
var _watch: Node3D
var _arm_at := {}            # "L"/"R" -> [wrist, lower arm, middle finger] BoneAttachment3Ds (cup, watch)
var _palm_l := {}            # "L"/"R" -> the palm's direction in the wrist bone's own space
var _tuck := {}              # hair over the ear (PaxProps.hair_tuck): mesh, surfaces, ear spot...
var _ear_t := 0.0
var _stance_l := ""
var _watch_read := 0.0
var _sip_steer := 0.0        # m sideways added to the sip target so the cup centres on the mouth
var _cup_mid := Vector3.ZERO # the cup's middle now (person space)            # seconds the hand has been going to the ear
var cup_tilt := 0.0          # rad, the cup's top tipped back towards the face (sipping)
var _cup_tilt_to := 0.0
var _blink := 2.0
var on_call := false
var _silent := {}   # act_silently()
var _stance_r := ""
var _lap: Node3D              # the VIP's handbag / clutch on the lap (placed on the thighs in pose())
var _lap_xf := Transform3D()  # its place in person space
var _lap_top := 0.0           # m from its bottom to where the hands rest on it
var _phone: Node3D   # the VIP's phone: in the left hand while held up (idle "phone"), else in the bag
## The phone on the left palm (owner, Dec 2026): flat on it, turned, a little to her right of the hand.
const PHONE_TURN := 30.0   # degrees the phone turns in the palm, counter-clockwise seen from above (owner)
const PHONE_RIGHT := 0.05   # m: the phone this far to her right of the hand (person space, kept in the palm's plane)
const PHONE_RIGHT_PARTY := 0.02
const PHONE_OFF := 0.017   # m from the hand's bones to the phone's middle: palm surface + half the phone
## The glove idle (owner's script): the top hand held up, the other picks each glove fingertip in turn.
var _glove_u := 0.0   # the "glove" idle: 0..1 through the four fingertips
var _tips_r := {}            # the top hand's fingertips as drawn (person space, measured after the IK)
var _pinch_off := Vector3.ZERO   # the picking hand's pinch point from its wrist (measured after the IK)
const GLOVE_SPAN := Vector2(0.18, 0.86)   # share of the idle spent on the fingertips
## Fallback fingertip spots before the first measurement: [along the show hand's fingers, across] from its wrist
const GLOVE_TIPS := {"Index": Vector2(0.135, 0.026), "Middle": Vector2(0.145, 0.006), "Ring": Vector2(0.138, -0.013), "Pinky": Vector2(0.118, -0.03)}
const GLOVE_TIP_SEG := 0.9   # a fingertip = the last joint + this share of the segment before it
const GLOVE_TIP_UP := 50.0   # degrees the picking hand is tipped up from hanging (owner)
const GLOVE_MALE_LEFT := 0.06   # male bodies: the picking hand this far further to his left (owner; female fine)
const GLOVE_PINCH := 0.075   # the pinching hand's wrist this far back from the fingertip it holds



## The couple's phones: the left hand takes it out of the pocket (her bag) and puts it back before it does anything
## else, so it never appears or vanishes in mid-air.
const SCOOT_SPEED := 0.3   # m/s
var _scoot := 0.0
var _phone_out := true    # (they got in with it in the hand)
func _phone_step(want: Dictionary) -> void:
	var wants := str(want.L) == "scroll"
	if wants == _phone_out:
		return
	if _hand.has("L") and str(_stance_l) == "stash" and (_hand.L as Vector3).distance_to(_anchor("L", "stash")) < 0.06:
		_phone_out = wants
	else:
		want.L = "stash"


## The other one of the couple, or null.
func _partner() -> PaxActing:
	var p: Node3D = car.call("passenger_part", 0 if who == "pax2" else 1) if car else null
	return p.get_node_or_null("Acting") as PaxActing if p else null


## A spot of the other one's (bone + offset in their person space) in this one's space.
func _theirs(bone: String, off: Vector3, fallback: Vector3) -> Vector3:
	var o := _partner()
	if not o or o._bone_at(bone) == Vector3.ZERO:
		return fallback
	return person.global_transform.affine_inverse() * (o.person.global_transform * (o._bone_at(bone) + off))


## The VIP's phone lying on the left palm, screen facing the way the palm does, long side along the fingers.
func _place_phone() -> void:
	_phone.visible = _stance_l == "phone" or type == "PARTIER" or (type == "COUPLE" and _phone_out)   # (the Partier never puts it away)
	if not _phone.visible:
		return
	var pl := _palm_local("L")
	if pl == Vector3.ZERO:
		return
	var ps := person.global_basis.get_scale().x
	var l: Array = _arm_at.L
	var w := (l[0] as BoneAttachment3D).global_position
	var m := (l[2] as BoneAttachment3D).global_position
	var palm := ((l[0] as BoneAttachment3D).global_basis * pl).normalized()
	var along := (m - w).normalized()
	along = (along - palm * along.dot(palm)).normalized()
	along = along.rotated(palm, deg_to_rad(PHONE_TURN))   # (owner: long side front to back, not across)
	var b := Basis(along.cross(palm), along, palm).scaled(Vector3.ONE * ps)
	# The bottom edge on the web between the thumb and the fingers (the knuckle line), the fingers straight along its
	# back (owner): the phone lies on the palm side of the fingers.
	# Its back flat on the palm's surface (owner): half the hand's thickness plus half the phone's off the bones.
	# (A try with the hand 10 cm to their left of the phone: rejected.)
	var over := person.global_basis * Vector3(PHONE_RIGHT if type == "VIP" else PHONE_RIGHT_PARTY, 0.0, 0.0)   # (owner: 10 cm to her right, in the palm's plane)
	over -= palm * over.dot(palm)
	_phone.global_transform = Transform3D(b, m + (along * 0.075 + palm * PHONE_OFF) * ps + over)


func _init(p: Node3D, pax_type: String, seat_side: float, the_car: Node3D, whose := "pax") -> void:
	name = "Acting"
	person = p
	type = pax_type
	side = seat_side
	car = the_car
	who = whose
	_rng.randomize()
	_next_idle = _rng.randf_range(4.0, 9.0)


func _ready() -> void:
	var sk := Models._skeleton(person)
	if not sk:
		return
	if " ".join(OS.get_cmdline_user_args()).contains("--acting-"):
		print("[acting] body model ", person.get_meta("model", -1), " ", Models.PEOPLE[int(person.get_meta("model", 0))].get_file())
	for nm in ["Hips", "Chest", "Neck", "Head", "UpperLeg.L", "UpperLeg.R", "LowerLeg.L", "LowerLeg.R",
			"UpperArm.L", "UpperArm.R"]:
		_bone[nm] = sk.find_bone(nm)
	for nm in ["LowerArm.L", "LowerArm.R", "Wrist.L", "Wrist.R"]:
		_bone[nm] = sk.find_bone(nm)
	for h in ["L", "R"]:
		var target := Node3D.new()
		var pole := Node3D.new()
		person.add_child(target)
		person.add_child(pole)
		_target[h] = target
		_pole[h] = pole
		_ik[h] = Models.arm_ik(person, h, target, pole)
	_aim = HandAim.new()   # after the arm IK: it turns the hands the IK has placed
	_aim.name = "HandAim"
	for h in ["L", "R"]:
		_aim.targets[sk.find_bone("Wrist." + h)] = _target[h]
	sk.add_child(_aim)
	_lids = Sleeper.lids(sk)
	if type == "EXEC":
		_ear = PaxProps.wear_earpiece(person)
		_give_cup(sk)
		_tuck = PaxProps.hair_tuck(person)
		_watch = PaxProps.wristwatch(int(person.get_meta("model", -1)))
		person.add_child(_watch)
		for mi: MeshInstance3D in _watch.find_children("*", "MeshInstance3D", true, false):
			mi.layers = 1 | CarFx.LAYER_PASSENGER
	if type == "VIP":
		if int(person.get_meta("model", 0)) >= 6:
			var bag := SwingBag.new(PaxProps.HANDBAG_LONG, PaxProps.bag_color(person))
			_lap = bag
			_lap_top = bag.lap_top()
		else:
			_lap = PaxProps.lap_clutch(PaxProps.bag_color(person))
			_lap_top = PaxProps.CLUTCH_SIZE.y
		for mi: MeshInstance3D in _lap.find_children("*", "MeshInstance3D", true, false):
			mi.layers = 1 | CarFx.LAYER_PASSENGER
		person.add_child(_lap)
		_give_arms(sk)
		_phone = PaxProps.phone()
		_phone.visible = false
		for mi: MeshInstance3D in _phone.find_children("*", "MeshInstance3D", true, false):
			mi.layers = 1 | CarFx.LAYER_PASSENGER
		person.add_child(_phone)
	if type == "COUPLE" and who == "pax2" and int(person.get_meta("model", 0)) >= 6:   # (her shoulder bag, now on the lap)
		var bag := SwingBag.new(PaxProps.SHOULDER_BAG, PaxProps.shoulder_color(person), true)
		_lap = bag
		_lap_top = bag.lap_top()
		for mi: MeshInstance3D in _lap.find_children("*", "MeshInstance3D", true, false):
			mi.layers = 1 | CarFx.LAYER_PASSENGER
		person.add_child(_lap)
	if type in ["PARTIER", "COUPLE"]:
		_give_arms(sk)
		_phone = PaxProps.phone()
		for mi: MeshInstance3D in _phone.find_children("*", "MeshInstance3D", true, false):
			mi.layers = 1 | CarFx.LAYER_PASSENGER
		person.add_child(_phone)
	if type == "TOURIST":
		_give_arms(sk)
		_cam_eyes = Tourist.eyes(person)
		var sling := Tourist.Sling.new(person)
		_camera = sling.cam
		for mi: MeshInstance3D in sling.find_children("*", "MeshInstance3D", true, false):
			mi.layers = 1 | CarFx.LAYER_PASSENGER
		sling.hold = _cam_in_hand
		person.add_child(sling)
	if type == "STREAMER":
		_give_arms(sk)
		_selfie = PaxProps.selfie_stick()
		for mi: MeshInstance3D in _selfie.find_children("*", "MeshInstance3D", true, false):
			mi.layers = 1 | CarFx.LAYER_PASSENGER
		person.add_child(_selfie)
	if type == "ANDROID":
		_ring = person.get_meta("ring") if person.has_meta("ring") else null
	if type == "ELDER":
		_stick = PaxProps.walking_stick()
		for mi: MeshInstance3D in _stick.find_children("*", "MeshInstance3D", true, false):
			mi.layers = 1 | CarFx.LAYER_PASSENGER
		person.add_child(_stick)
	if car and car.has_signal("crashed"):
		car.connect("crashed", _on_bump)


## Folded arms open top arm first: the right hand keeps its hold until the left one is out of the armpit
## (leaving together they slid through each other).
func _unfold_order(want: Dictionary, delta: float) -> void:
	if str(want.R) == "cross":
		_tucked = 0.4
	elif _tucked > 0.0:
		_tucked -= delta
		if str(want.L) == "cross" or not _hand.has("L") or (_hand.L as Vector3).distance_to(_anchor("L", "cross")) > 0.16:
			_tucked = 0.0
		else:
			want.R = "cross"


## One physics step: works out what they are doing, poses the body (Models.pose with `lean`, the car's
## sway) and moves the hands.
func pose(lean: Vector2, delta: float) -> void:
	_sway = lean.x
	_t += delta
	var want := _stance(delta)
	if type == "STREAMER" and SELFIE_HAND == "L":
		var r: Variant = want.R
		want.R = want.L
		want.L = r
	_unfold_order(want, delta)
	var k := 1.0 - exp(-delta * (22.0 if _jerk > 0.5 else 5.0))
	var look: Vector2 = _look_at(want.look)
	_nod = lerpf(_nod, float(want.get("nod", 0.0)), 1.0 - exp(-delta * 4.0))
	_shake = lerpf(_shake, float(want.get("shake", 0.0)), 1.0 - exp(-delta * 4.0))
	look += Vector2(0.14 * _shake * sin(_t * 4.0), 0.13 * _nod * maxf(0.0, sin(_t * 4.2)))
	_sf_wiggle = lerpf(_sf_wiggle, float(want.get("wiggle", 0.0)), 1.0 - exp(-delta * 6.0))
	_lamp = str(want.get("lamp", ""))
	if _ring:
		_ring.mode = _lamp
		_ring.held = str(want.L) == "ring"
	if type == "ANDROID":
		# Snaps with dead stops; the body stays upright in the world whatever the car does, like a gyroscope: it
		# takes the car's bank and pitch back in full, and no inertia or shake (plan: the creepiest part).
		_look = _look.move_toward(look + Vector2(0.0, LEVEL), SNAP * delta)
		_cock = move_toward(_cock, float(want.get("cock", 0.0)), SNAP * 0.4 * delta)
		_dip = move_toward(_dip, float(want.get("dip", 0.0)), SNAP * 0.5 * delta)
		var hull: Node3D = car.call("body") if car and car.has_method("body") else null
		# (forwards/back only the spine bends: twice the angle keeps the torso upright, measured)
		lean = Vector2(hull.rotation.z, clampf(-hull.rotation.x * 2.0, -0.4, 0.3)) if hull else Vector2.ZERO
	elif type == "PARTIER":
		lean = _drunk_step(want, lean, delta)
		look += Vector2(0.07 * sin(_t * 0.83), 0.05 * sin(_t * 1.21) + 0.12 * _dance * absf(sin(_t * BEAT)))
		_look = _look.lerp(look, 1.0 - exp(-delta * 3.2))
	else:
		_look = _look.lerp(look, k)
		if type == "COUPLE":   # (unhurried heads; "cock" towards the other one)
			_cock = lerpf(_cock, -side * float(want.get("cock", 0.0)), 1.0 - exp(-delta * 3.5))
			_phone_step(want)
			var along := SCOOT_SPEED * delta   # along the bench towards the other one ("scoot", metres in the cab)
			var before := _scoot
			_scoot = move_toward(_scoot, float(want.get("scoot", 0.0)), along)
			person.position.x -= side * (_scoot - before)
		elif type == "STREAMER":   # (the head tilted to the camera)
			_cock = lerpf(_cock, float(want.get("cock", 0.0)), 1.0 - exp(-delta * 3.5))
	_slump = lerpf(_slump, float(want.slump), k)
	_fwd = lerpf(_fwd, float(want.fwd), 1.0 - exp(-delta * 3.0))
	_twist = lerpf(_twist, float(want.get("twist", 0.0)), 1.0 - exp(-delta * 3.5))
	_side_lean = lerpf(_side_lean, float(want.get("side", 0.0)) * SIDE_LEAN * side, 1.0 - exp(-delta * 3.0))
	_cam_want = bool(want.get("click", false))
	_eyes = lerpf(_eyes, float(want.eyes), 1.0 - exp(-delta * 14.0))
	_laugh = lerpf(_laugh, float(want.get("laugh", 0.0)), 1.0 - exp(-delta * 6.0))
	var laughing := float(want.get("laugh", 0.0)) > 0.3
	if laughing and _laugh_t < 0.0:
		_laugh_t = 0.0
	if _laugh_t >= 0.0:
		_laugh_t += delta
		if not laughing and _laugh_t > LAUGH_BACK + LAUGH_STEPS_TIME:
			_laugh_t = -1.0
	_laugh_head = _laugh_curve(_laugh_t) * float(want.get("laugh", _laugh))
	_jerk = maxf(0.0, _jerk - delta * 2.5)
	cup_tilt = lerpf(cup_tilt, _cup_tilt_to, 1.0 - exp(-delta * 5.0))
	_glove_turns(delta)
	if not _tuck.is_empty():   # the fingertips sweep the hair back as they slide to the earpiece; it falls
		# back slowly once the hand has gone
		# (owner: only the strands the fingertips are against move, pushed back by them)
		var at_ear := str(_stance_l) == "ear"
		_ear_t = _ear_t + delta if at_ear else 0.0
		PaxProps.comb(_tuck, _fingertip_rest("L"), at_ear and ear_arc > 0.6, delta)
	var lift_to := 0.1 * smoothstep(0.0, 0.5, ear_arc) if str(want.L) == "ear" else 0.0
	_ear_lift = lerpf(_ear_lift, lift_to, 1.0 - exp(-delta * 6.0))
	var roll := float(want.get("roll", 0.0))
	_hug = lerpf(_hug, 1.0 if str(want.get("R", "")) == "cross" else 0.0, 1.0 - exp(-delta * 5.0))
	_up = lerpf(_up, 0.2 * float(want.get("shrug", 0.0)), 1.0 - exp(-delta * 7.0))
	var held := 1.0 if _laugh_t >= LAUGH_BACK * 0.5 and _laugh_t < LAUGH_BACK + LAUGH_HOLD else 0.0
	var bounce := _laugh * 0.05 * absf(sin(_t * 13.0)) + _laugh_head * held * LAUGH_SHAKE * absf(sin(_laugh_t * 11.0))
	_shrug = Vector2(roll * 0.18 * (0.5 + 0.5 * sin(_t * 4.4)), roll * 0.18 * (0.5 + 0.5 * sin(_t * 4.4 + 1.6))) \
		+ Vector2.ONE * (bounce + _jerk * 0.12 + _up) + Vector2(_ear_lift, 0.0)
	var x := Vector3.RIGHT
	var up := Vector3.UP
	var z := Vector3.BACK
	var extra := {
		# (a body turn, + = to their left (measured): the pelvis ("Body") and the thighs ~15 degrees at a full
		# turn back, the hips and chest further; the feet stay planted where they were (owner): each shin
		# leans and turns back so its foot ends within ~2 cm of its resting spot (measured, SHIN_LEAN). The
		# hips you see are skinned to the thighs: swinging the thighs away from the turn made the hips look
		# turned the wrong way (owner, twice); turning the shins about the vertical swung the toes outwards.)
		"Body": Basis(up, _twist * PELVIS_TURN),
		"Hips": Basis(up, _twist * (0.5 - PELVIS_TURN)),
		"UpperLeg.L": Basis(up, _twist * PELVIS_TURN),
		"UpperLeg.R": Basis(up, _twist * PELVIS_TURN),
		"LowerLeg.L": Basis(z, -SHIN_LEAN * _twist * PELVIS_TURN) * Basis(up, -_twist * PELVIS_TURN),
		"LowerLeg.R": Basis(z, -SHIN_LEAN * _twist * PELVIS_TURN) * Basis(up, -_twist * PELVIS_TURN),
		"Chest": Basis(up, _look.x * 0.12 + _twist * 0.5),
		"Neck": Basis(up, _look.x * 0.35) * Basis(x, _look.y * 0.4 - _laugh_head * LAUGH_TILT * 0.4),
		# Leaning forward they still look up at whoever they talk to.
		"Head": Basis(up, _look.x * 0.53) * Basis(x, _look.y * 0.6 - _jerk * 0.25 - _fwd * 0.75 - _laugh_head * LAUGH_TILT + _dip) * Basis(z, _cock),
		"Shoulder.L": Basis(z, _shrug.x) * Basis(Vector3.UP, -CROSS_ROLL * _hug),
		"Shoulder.R": Basis(z, -_shrug.y) * Basis(Vector3.UP, CROSS_ROLL * _hug),
	}
	if absf(_side_lean) > 0.001:   # (about the rig's +Z: + = over to their right)
		extra["Hips"] = Basis(z, _side_lean * 0.5) * (extra["Hips"] as Basis)
		extra["Chest"] = Basis(z, _side_lean * 0.5) * (extra["Chest"] as Basis)
		extra["Head"] = Basis(z, -_side_lean * 0.4) * (extra["Head"] as Basis)
	if type != "PARTIER" and int(person.get_meta("model", -1)) == 7:   # in the dress: the knees together
		extra["UpperLeg.L"] = (extra["UpperLeg.L"] as Basis) * Basis(up, -KNEES_TOGETHER)
		extra["UpperLeg.R"] = (extra["UpperLeg.R"] as Basis) * Basis(up, KNEES_TOGETHER)
	if type == "PARTIER":
		var out := 0.03 if int(person.get_meta("model", -1)) == 7 else KNEES_APART
		extra["UpperLeg.L"] = Basis(up, out)
		extra["UpperLeg.R"] = Basis(up, -out)
	var jolt: Jolt = car.get("jolt") if car else null
	if jolt and type != "ANDROID":   # the impact's shake, on the same frames as the driver's
		Jolt.compose(extra, jolt.turns())
	Models.pose(person, 1.0, 0.0, 0.3, "Idle_Neutral", recline + _slump - _fwd, lean, 0.0, extra)
	if _lap:
		_place_lap()
		if _lap is SwingBag:   # its handle flops over the knees and jumps with the car
			if (_lap as SwingBag).flat:
				(_lap as SwingBag).over_knees(person, _lap_xf, delta)
			(_lap as SwingBag).step(delta)
	if _local.is_empty():
		_measure()
	if _stick:
		_stick_step(want, delta)
		_stick_xf = stick_spot(person, _stick_lean)
		_stick.transform = _stick_xf
	_set_eyes(_eyes > 0.5)
	if _idle != "sip":
		_cup_tilt_to = float(want.get("tilt", 0.0)) if str(want.R) == "sip" else 0.0
	if _idle != "call":   # the same half circle on a line (the call idle drives ear_arc by its own clock)
		if str(want.L) == "ear":
			_ear_lin = minf(1.0, _ear_lin + delta / EAR_REACH_TIME)
		elif _ear_lin > 0.0 and _stance_l == "ear" and str(want.L) == str(BASE.get(type, {}).get("L", "")):
			want.L = "ear"   # back down the same way, to the case
			_ear_lin = maxf(0.0, _ear_lin - delta / EAR_REACH_TIME)
		ear_arc = smoothstep(0.0, 1.0, _ear_lin)
	else:
		_ear_lin = ear_arc
	_stance_l = str(want.L)
	_stance_r = str(want.R)
	if str(want.R) == "sip" and not _local.is_empty():   # centre the cup on the mouth (see _anchor "sip")
		var mouth := _from("Head", "mouth_R") - Vector3(0.01, 0.0, 0.0)   # (mouth_R sits 1 cm to the right)
		if (_hand.get("R", Vector3.ZERO) as Vector3).distance_to(_anchor("R", "sip")) < 0.03:
			_sip_steer = clampf(_sip_steer + (mouth.x - _cup_mid.x) * minf(1.0, delta * 3.0), -0.12, 0.12)
	for h: String in ["L", "R"]:
		var what := str(want[h])
		var arm := str((BASE.get(type, {}) as Dictionary).get(h, "thigh")) if what == "mask" else what   # (the mask: see MASK_POSE_F)
		_place_hand(h, arm, delta)
		_shape_hand(h, arm, delta, what)
	if _camera:
		_cam_hands(delta)
	if _cup and _aim:
		_cup_fingers()
		_cup_rest(delta)


## The stick stands upright while a hand is on it. With both off it falls sideways against the left knee; then one
## hand goes down to it, takes hold and stands it up again, and the other joins it there (owner, 2026-12-16).
const STICK_RAISE := 0.75     # s to stand it up
const STICK_CLOSE := 0.2      # s for the fingers to close round it first
func _stick_step(want: Dictionary, delta: float) -> void:
	# A line that began in the middle of a pickup goes without its hand gesture: played straight from the knee it
	# looked like tapping the air for no reason (owner).
	if _act_key == "" or _act_key != _stick_skip:
		_stick_skip = ""
	else:
		for h: String in ["L", "R"]:
			want[h] = "stick"
	var wants := {"L": str(want.L) == "stick", "R": str(want.R) == "stick"}
	var held := ""
	for h: String in ["L", "R"]:
		if not wants[h] and _stick_pick == "":   # (while it is being picked up: where the hand waits)
			_stick_off[h] = str(want[h])
		elif bool(_gripped.get(h, false)):
			_grip_t[h] = float(_grip_t.get(h, 0.0)) + delta
			held = h if held == "" else held
		if not wants[h] or not bool(_gripped.get(h, false)):
			_grip_t[h] = 0.0
	if held == "":   # falling, faster and faster, with a small bounce off the leg
		_stick_raise = 0.0
		_stick_v += (4.0 + 20.0 * _stick_lean) * delta
		_stick_lean += _stick_v * delta
		if _stick_lean >= 1.0:
			_stick_lean = 1.0
			_stick_v = -0.22 * _stick_v if _stick_v > 1.0 else 0.0
		_stick_from = _stick_lean
	else:
		_stick_v = 0.0
		if float(_grip_t[held]) > STICK_CLOSE or _stick_from < 0.1:
			_stick_raise = minf(1.0, _stick_raise + delta / STICK_RAISE)
		_stick_lean = _stick_from * (1.0 - smoothstep(0.0, 1.0, _stick_raise))
	if _stick_lean < 0.2 or not (wants.L or wants.R):   # (nobody reaching for it yet: no choice yet either)
		_stick_pick = ""
		return
	if _stick_pick == "" or not wants[_stick_pick]:   # (the left one: its place is under the right one)
		_stick_pick = "L" if wants.L else "R"
	var other := "R" if _stick_pick == "L" else "L"
	# The other one waits where it was till the stick is nearly up, also when a new line wants it for a gesture
	# (owner: it patted the air in the middle of the pickup).
	if not wants[other]:
		_stick_skip = _act_key
	want[other] = _stick_off.get(other, "thigh")


## What the body should do now: the type's rest, the line being said (or the last one's stance while
## the talk goes on), an idle action, a bump. Returns REST's keys filled in.
func _stance(delta: float) -> Dictionary:
	var s: Dictionary = REST.duplicate()
	s.merge(BASE.get(type, {}), true)
	var line: Dictionary = RideTalk.now
	var at := RideTalk.now_t
	var length := RideTalk.now_len
	if not _silent.is_empty():
		_silent.t = float(_silent.t) + delta
		line = _silent
		at = float(_silent.t)
		length = float(_silent.len)
		if at >= length:
			_silent = {}
	var mine := not line.is_empty() and str(line.get("who", "")) == who
	_speaking = lerpf(_speaking, 1.0 if mine or pinned.has("speaking") else 0.0, 1.0 - exp(-delta * 8.0))
	if not line.is_empty():
		_talk_idle = 0.0
		_idle = ""   # a line wakes them / stops the idle action
		var key := _line_key(str(line.key))
		if type == "COUPLE":   # both act on every line
			key += "/2" if who == "pax2" else "/1"
		var acts: Dictionary = ACTS.get(type, {})
		var theirs := mine or ((key.ends_with("_D") or type == "COUPLE") and acts.has(key))   # a reaction to the driver's line
		if theirs and key != _act_key:
			_act_key = key
			_act = acts.get(key, acts.get(key.get_slice("_", 0), {}))   # "ROUGH_2" -> "ROUGH"
			asleep = bool(_act.get("sleep", false)) or (asleep and key.begins_with("ROUGH"))
			if _act.is_empty():
				_held = {"look": "driver"}   # anyone talking to the driver looks at them
		if theirs and not _act.is_empty():
			var share := clampf(at / maxf(length, 0.1), 0.0, 1.0)
			for kv: Array in _act.at:
				if share >= float(kv[0]):
					_held = (kv[1] as Dictionary).duplicate()
		if not mine and not (theirs and _held.has("look")):   # (a reaction with its own look keeps it: the
			# Shady stays turned to the rear window while the driver answers)
			_held.look = "driver"   # listening: eyes on whoever speaks (the driver; the partner's later)
			_held.erase("eyes")
	else:
		_talk_idle += delta
		var then: Array = _act.get("then", [])   # (what they do once it's said)
		for kv: Array in then:
			if _talk_idle >= then_from(then, kv) and not _held.is_empty():
				_held = (kv[1] as Dictionary).duplicate()
		if _talk_idle > maxf(1.5, then_time(then)) and not _held.is_empty():
			var after := str(_act.get("after", ""))
			_held = {} if after != "hold" else _held
			_act_key = ""
			if after == "doze":
				_start_idle("doze", 999.0 if asleep else _rng.randf_range(12.0, 18.0))
				_doze_back = true
				_idle_t = 2.0   # already settled: the head is back, eyes shut
			_act = {}
	s.merge(_held, true)
	if _event != "":
		_event_step(delta, s)
	else:
		_idle_step(delta, s)
	for k: String in pinned:
		if k != "speaking":
			s[k] = pinned[k]
	_quote_t = _quote_t + delta if str(s.R) == "quote" else 0.0
	if _quote_t > QUOTE_TIME:
		for h: String in ["L", "R"]:
			s[h] = str((BASE.get(type, {}) as Dictionary).get(h, "thigh"))
	if type == "COUPLE":
		s.twist = float(s.twist) + float(s.get("turn", 0.0)) * side
		if not _lap and str(s.R) == "lapbag":
			s.R = "lazy"
		if _flat_bag():   # (it lies over the knee: the hand rests on it instead)
			for g: String in ["L", "R"]:
				if str(s[g]) == "lazy":
					s[g] = "lapbag"
	# Talking hands: the resting hand lifts and beats a little while their line plays.
	s.R = str(s.R)
	if s.R == "brace":   # reaching across for the bag: a quick lean forward and a turn towards it (owner: the
		# arm went through the body)
		s.fwd = maxf(float(s.fwd), 0.18)
		s.twist = float(s.twist) + 0.2 * side
	if _bump < 1.0 and type == "EXEC":   # the case, and the cup up and away from the suit
		s.L = "clutch"
		s.R = "cupaway"
	elif _bump < 1.0 and type == "SHADY":   # an arm thrown over the bag
		s.L = "over"
	elif _bump < 1.0 and type == "ELDER":   # both hands back on the stick
		s.L = "stick"
		s.R = "stick" if str(s.R) != "heart" else "heart"
	elif _bump < 1.3 and type == "ANDROID":   # the light red, the head back to the centre, nothing else
		s.look = Vector2.ZERO
		s.lamp = "red"
		s.cock = 0.0
		s.dip = 0.0
	elif _bump < 0.8 and type == "PARTIER":
		if _event == "" and not _act_key.begins_with("ROUGH"):   # (those lines have their own)
			s.R = "grab"
	elif _bump < 1.0 and type == "TOURIST":   # the camera saved first
		if not _act_key.begins_with("ROUGH"):
			s.L = "camchest"
			s.R = "grab"
			s.click = false
	elif type == "COUPLE":
		if _bump < 1.0 and not _act_key.begins_with("ROUGH"):
			s.R = "lapbag" if _lap else "grab"   # (she holds on to her bag)
	elif _bump < 1.0 and not type in NO_GRAB and type != "PARTIER":
		s.R = "grab"
	return s


## Something that happens to them on the ride (Fares): "sick" (a hand over the mouth, bent forward, the back
## heaving, then up again, the mouth wiped) and "there" (they change their mind: up with a start, pointing out
## of their window). Over any line.
func event(what: String) -> void:
	_event = what
	_event_t = 0.0
	_idle = ""
	_jerk = 0.45


func _event_step(delta: float, s: Dictionary) -> void:
	_event_t += delta
	var t := _event_t
	s.eyes = 0.0
	match _event:
		"sick":
			if t < 3.5:
				var heave := maxf(0.0, sin((t - 1.0) / 0.8 * PI)) if t > 1.0 and t < 3.4 else 0.0
				s.R = "cover"
				s.fwd = 0.1 if t < 0.35 else 0.5 + 0.22 * heave
				s.look = Vector2(0.05, 0.1 if t < 0.35 else 0.75)
				s.slump = 0.0
				s.shrug = 1.2 * heave
				s.eyes = 1.0 if heave > 0.4 else 0.0
			else:   # up again, slowly
				s.R = "wipe" if t < 4.5 else "lazy"
				s.look = Vector2(0.1, 0.12)
		"there":
			s.R = "outside" if t < 2.9 else "lazy"
			s.slump = -0.05
			s.fwd = 0.12
			s.look = "window" if t < 1.5 else "driver"
		"dare":   # the Streamer: filming out of the windscreen past the driver, bouncing in the seat
			s.R = "sfwind"
			s.look = "phone"
			s.fwd = 0.22
			s.wiggle = 0.25
			s.laugh = 0.5
		"dared":   # done: the free arm up, cheering (the stick stays at mid height: up high it went through the roof)
			s.R = "sfrough"
			s.L = "whee"
			s.look = "phone"
			s.laugh = 1.0
	if _event_t >= float(EVENTS[_event]):
		_event = ""


## The Partier's body on top of any pose: the car's lean taken late and too far, a slow circling, the head
## flopping after the body, slow blinks. Returns the lean to pose with.
func _drunk_step(want: Dictionary, lean: Vector2, delta: float) -> Vector2:
	_dance = lerpf(_dance, float(want.get("party", 0.0)), 1.0 - exp(-delta * 3.0))
	_loll = lerpf(_loll, float(want.get("loll", 0.0)), 1.0 - exp(-delta * 2.2))
	var to := lean * DRUNK_GAIN
	to += Vector2(0.055 * sin(_t * 0.9) + 0.02 * sin(_t * 2.3), -0.03 + 0.03 * cos(_t * 0.9))
	to += Vector2(0.1 * sin(_t * BEAT * 0.5), 0.0) * _dance
	to.x -= _loll * 0.2
	_drunk_v += ((to - _drunk) * DRUNK_K * (1.0 + 2.0 * _dance) - _drunk_v * DRUNK_D) * delta
	_drunk += _drunk_v * delta
	var kept := Vector2(clampf(_drunk.x, -DRUNK_MAX.x, DRUNK_MAX.x), clampf(_drunk.y, -DRUNK_MAX.y, 0.04))
	if kept != _drunk:   # (the backrest, the door)
		_drunk_v *= 0.5
		_drunk = kept
	var tilt := _drunk.x * 0.7 + 0.09 * sin(_t * 0.67 + 1.0) - _loll 		+ 0.1 * _dance * sin(_t * BEAT * 0.5) + float(want.get("cock", 0.0))
	_cock = lerpf(_cock, tilt, 1.0 - exp(-delta * 4.0))
	_blink_in -= delta
	if _blink_in < 0.0:
		want.eyes = 1.0
		if _blink_in < -0.28:
			_blink_in = _rng.randf_range(1.8, 4.5)
	return _drunk


## The idle action now (between lines), written into stance `s`.
func _idle_step(delta: float, s: Dictionary) -> void:
	if not RideTalk.now.is_empty() or not _held.is_empty():
		return
	if asleep and _idle != "doze" and _awake_for <= 0.0:   # back to sleep
		_start_idle("doze", 999.0)
		_doze_back = true
	if _idle == "":
		_next_idle -= delta
		if _next_idle <= 0.0:
			var list: Array = IDLES.get(type, IDLES[""])
			var total := 0.0
			for it: Array in list:
				total += float(it[2])
			var r := _rng.randf() * total
			for it: Array in list:
				r -= float(it[2])
				if r <= 0.0:
					var span: Vector2 = it[1]
					_start_idle(str(it[0]), _rng.randf_range(span.x, span.y))
					break
		return
	_idle_t += delta
	var u := _idle_t / _idle_len if idle_at < 0.0 else idle_at
	match _idle:
		"doze":   # the head sinks onto the chest, stays, then a jerk awake
			if _idle_t < _idle_len - 0.4:
				if _doze_back:   # dropped off with the head back over the headrest (BOARD_1)
					s.merge(DOZE_BACK, true)
				else:
					s.look = Vector2(0.0, lerpf(0.2, 0.62, smoothstep(0.0, 3.0, _idle_t)))
					s.slump = float(s.slump) + 0.05
				s.eyes = 1.0 if _idle_t > 0.8 else 0.0
			elif _jerk == 0.0:
				_jerk = 1.0
		"neck":   # rubs the back of the neck, head tipped forward: the hand rises to the face first with
			# the elbow up, then goes on round past the jaw to the neck (owner: straight to the neck looked odd)
			# (owner: lift the arm like the yawn, then a wider half circle round the head to behind the neck)
			s.R = "neck"
			# ... and back the same way at the end (owner: it dropped straight from the neck to the knee):
			# round the ear to the front, then hand and elbow down to rest together
			neck_arc = smoothstep(0.1, 0.42, u) * (1.0 - smoothstep(0.7, 0.92, u))
			# the elbow rises all the way in one go with the hand (owner: it stopped at the face, then
			# went on up: two steps)
			neck_elbow = smoothstep(0.0, 0.42, u) * (1.0 - smoothstep(0.7, 1.0, u))
			s.look = Vector2(0.1 * sin(_idle_t * 2.0), lerpf(0.1, 0.35, neck_arc))
		"eyes":   # rubs the eyes
			s.R = "eyes"
			s.eyes = 1.0
			s.look = Vector2(0.0, 0.25)
		"roll":   # rolls the shoulders
			s.roll = 1.0
			s.look = Vector2(0.0, 0.1 + 0.1 * sin(_idle_t * 4.4))
		"yawn":   # head back, hand at the mouth
			s.look = Vector2(0.0, -0.3 * sin(PI * clampf(u, 0.0, 1.0)))
			s.R = "mouth" if u > 0.15 and u < 0.85 else s.R
			s.eyes = 1.0 if u > 0.2 and u < 0.8 else 0.0
			s.slump = float(s.slump) + 0.08
		"call":   # a silent call: the hand on the earpiece, the light steady, nods; the cup hand
			# chops the air now and then
			on_call = u > 0.06 and u < 0.94
			s.L = "ear" if u < 0.95 else s.L
			ear_arc = smoothstep(0.02, 0.26, u) * (1.0 - smoothstep(0.76, 0.94, u))
			s.look = Vector2(0.2, 0.1 + 0.12 * maxf(0.0, sin(_idle_t * 5.0)) * float(fmod(_idle_t, 3.0) < 1.4))
			if fmod(_idle_t, 2.6) > 1.6 and u > 0.15 and u < 0.85:
				s.R = "chop"
		"sip":
			s.R = "sip" if u > 0.06 and u < 0.78 else s.R
			_cup_tilt_to = 0.6 if u > 0.32 and u < 0.66 else 0.0
			s.look = Vector2(0.05, -0.12 if u > 0.32 and u < 0.66 else 0.15)
		"watch":   # the left wrist turned up in front of the chest, a glance down at it
			s.L = "watch" if u > 0.05 and u < 0.85 else s.L
			s.look = Vector2(-0.2, 0.55) if u > 0.2 and u < 0.85 else s.look
		"drum":    # fingers drumming on the briefcase
			s.L = "drum"
		"rear":    # turns round to look back through the rear window (owner: over the shoulder on the car's middle
			# side, the body, shoulders and knees turning too; the neck alone looked like an owl's)
			var k := smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.7, 1.0, u))
			s.look = Vector2(1.2 * k * side, 0.12 - 0.17 * k)   # (side +1: the middle is to their left)
			s.twist = 0.7 * k * side
			# (owner: the other hand comes over onto the bag to keep the balance)
			if u > 0.12 and u < 0.82:
				s.R = "brace"
		"mirror":  # eyes on the driver in the mirror, a little forward
			s.look = "driver"
			s.fwd = 0.05
		"pat":     # two pats on the bag, a glance down at it
			s.L = "pat" if u > 0.1 and u < 0.9 else s.L
			s.look = Vector2(0.35, 0.35)
		"ahead":   # forward past the driver at the route
			s.look = Vector2(0.32, 0.02)
			s.fwd = 0.08
		"gaze":   # the VIP: out of the window above the smog; in it, chin up, eyes ahead, a small shake
			if car and World.in_smog(car.global_position):
				s.look = Vector2(0.06 * sin(_idle_t * 2.2) * float(u > 0.3 and u < 0.7), -0.16)
				s.slump = float(s.slump) - 0.03
			else:
				s.look = "window"
		"tip":    # the top hand up in front of the chest, palm up: a fingertip looked at (dust), a rub of the thumb
			s.R = "tip" if u > 0.08 and u < 0.85 else s.R
			s.look = Vector2(-0.12, 0.42) if u > 0.18 and u < 0.85 else s.look
		"glove":  # (owner's script) the top hand comes up, palm towards her; the lower hand's thumb and index
			# pinch each glove fingertip in turn, index to pinky, and give it a little tug; a look down at it
			_glove_u = clampf((u - GLOVE_SPAN.x) / (GLOVE_SPAN.y - GLOVE_SPAN.x), 0.0, 0.999)
			s.R = "show" if u > 0.06 and u < 0.94 else s.R
			s.L = "glove" if u > GLOVE_SPAN.x - 0.06 and u < GLOVE_SPAN.y + 0.03 else s.L
			s.look = Vector2(-0.05, 0.45) if u > 0.1 and u < 0.92 else s.look
		"phone":  # the lower hand comes off the bag with the phone, held up below the chin, a look down at it
			s.L = "phone" if u > 0.06 and u < 0.92 else s.L
			s.look = Vector2(0.06, 0.38) if u > 0.15 and u < 0.9 else s.look
		"below":   # the Elder: a slow look down out of the window, a small nod at the end
			s.look = BELOW
			s.nod = 0.6 if u > 0.7 else 0.0
		"nod":     # a nod to themselves at some memory
			s.look = Vector2(0.12, 0.12)
			s.nod = 1.0 if u > 0.15 and u < 0.85 else 0.0
		"collar":  # straightens the collar with two fingers, chin up
			s.R = "collar" if u > 0.08 and u < 0.82 else s.R
			s.look = Vector2(0.08 * sin(_idle_t * 4.0), -0.12) if u > 0.2 and u < 0.8 else s.look
		"selfie":  # the Partier: the phone held out, the head tilted to it, two fingers up; then it sinks back
			# into the lap and is forgotten
			s.L = "selfie" if u > 0.04 and u < 0.7 else s.L
			s.R = "peace" if u > 0.16 and u < 0.66 else s.R
			s.look = Vector2(0.3, -0.08) if u < 0.68 else Vector2(0.28, 0.42) if u < 0.86 else s.look
			s.cock = 0.2 if u > 0.16 and u < 0.68 else 0.0
		"hiccup":  # on each hiccup of the take (_hiccup_take), the last with a hand on the chest
			for at_s: float in _hiccups:
				if _idle_t >= at_s and _idle_t - delta < at_s:
					_jerk = 0.5
			var last: float = _hiccups[-1]
			s.R = "heart" if _idle_t > last - 0.7 and u < 0.9 else s.R
			s.look = "driver" if _idle_t > last + 0.4 else Vector2(0.06, 0.2)
		"stream":  # talking silently to the camera: head beats, the free hand open towards it
			s.look = "phone"
			s.nod = 0.6 if sin(_idle_t * 1.7) > 0.2 else 0.0
			s.cock = 0.12 * sin(_idle_t * 0.9)
			s.L = "spread" if u > 0.15 and u < 0.8 else s.L
		"filmout": # the phone turned round to film out of the window, eyes on the screen
			s.R = "sfwindow" if u > 0.05 and u < 0.85 else s.R
			s.look = "phone"
		"chat":    # the phone brought close to read the chat, a laugh
			s.R = "sfread" if u > 0.05 and u < 0.88 else s.R
			s.look = "phone"
			s.laugh = 0.8 if u > 0.45 and u < 0.7 else 0.0
		"vsign":   # two fingers up for the camera, the head cocked
			s.L = "peace" if u > 0.1 and u < 0.85 else s.L
			s.look = "phone"
			s.cock = 0.2 if u > 0.15 and u < 0.85 else 0.0
		"dance":
			s.party = 1.0 if u < 0.92 else 0.0
			s.roll = 0.6 if u < 0.92 else 0.0
			s.R = "fist" if u > 0.2 and u < 0.85 else s.R
			s.look = Vector2(0.1, 0.0)
			s.eyes = 1.0 if u > 0.3 and u < 0.65 else 0.0
		"wavewin": # at nobody
			s.look = "window"
			s.R = "wavewin" if u > 0.18 and u < 0.85 else s.R
		"loll":    # the head sinks to the side, eyes shut, then it's caught
			s.loll = 0.5 * smoothstep(0.0, 0.55, u) if u < 0.82 else 0.0
			s.eyes = 1.0 if u > 0.2 and u < 0.82 else 0.0
			s.look = Vector2(0.12, 0.2 + 0.2 * smoothstep(0.0, 0.5, u)) if u < 0.82 else Vector2(0.3, 0.0)
			if u >= 0.82 and (_idle_t - delta) / _idle_len < 0.82:
				_jerk = 0.45
		"photo":   # the Tourist: up to the eye, out of the window (somewhere else each time), a photo, a look at it
			if _idle_t - delta <= 0.0:
				_aim_out = Vector2(_rng.randf_range(-1.0, -0.7), _rng.randf_range(-0.2, 0.14))
			if u > 0.06 and u < 0.58:
				s.L = "snap"
				s.R = "camr"
				s.click = u > 0.2
				s.look = _aim_out
				s.side = 0.35
			elif u >= 0.58 and u < 0.94:
				s.L = "camview"
				s.look = Vector2(0.02, 0.42)
				s.nod = 0.6 if u > 0.76 else 0.0
		"check":   # through the photos on its screen, pleased with them
			if u > 0.06 and u < 0.92:
				s.L = "camview"
				s.R = "camr" if u < 0.7 else s.R
				s.look = Vector2(0.02, 0.42)
				s.nod = 0.7 if u > 0.45 and u < 0.75 else 0.0
		"press":   # the face at the window, looking down into the city
			s.look = BELOW if u > 0.3 else "window"
			s.side = smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.8, 1.0, u))
		"lookback":   # round to the rear window, over the shoulder on the car's middle side (as the Shady's "rear")
			var k := smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.7, 1.0, u))
			s.look = Vector2(1.2 * k * side, 0.12 - 0.17 * k)
			s.twist = 0.7 * k * side
		"sulk":    # arms crossed, out of their own window, the back half turned to the other one
			if u > 0.04 and u < 0.94:
				s.L = "cross"
				s.R = "cross"
				s.look = "window" if u < 0.8 else Vector2(-0.3 * side, 0.1)
				s.turn = -0.35
		"glance":  # at the other one; caught: away at once, back into the phone
			s.look = "partner" if u > 0.1 and u < 0.5 else "window" if u >= 0.5 and u < 0.82 else s.look
		"sigh":    # the shoulders up, held, then dropped, the head with them
			s.shrug = 0.9 if u > 0.1 and u < 0.45 else 0.0
			s.look = Vector2(0.1 * side, -0.22) if u > 0.1 and u < 0.5 else Vector2(0.0, 0.3)
			s.slump = float(s.slump) + (0.1 if u >= 0.45 and u < 0.9 else 0.0)
		"peek":    # leans over a little to see who the other one is writing to, then sits up innocently
			if u > 0.08 and u < 0.66:
				s.look = THEIR_HAND
				s.side = -0.5
				s.cock = 0.12
			elif u < 0.9 and u >= 0.66:
				s.look = Vector2(-0.3 * side, -0.12)
		"stare":   # the Android: at the driver, dead still
			s.look = "driver"
		"scan":    # ... the head tilts, the light goes amber and flickers, the eyes sweep the cab in steps
			s.lamp = "amber"
			s.cock = 0.2 if u > 0.06 and u < 0.94 else 0.0
			s.look = Vector2([0.0, 0.45, 0.15, -0.25, 0.0][clampi(int(u * 5.0), 0, 4)], 0.06)
		"window":
			s.look = "window"
		"down":
			s.look = Vector2(0.0, 0.45)
		"shift":
			s.slump = float(s.slump) - 0.08 * sin(PI * clampf(u, 0.0, 1.0))
	if _idle_t >= _idle_len:
		_idle = ""
		var gap := IDLE_GAP_ANDROID if type == "ANDROID" else IDLE_GAP_TOURIST if type in ["TOURIST", "STREAMER"] else IDLE_GAP
		_next_idle = _rng.randf_range(gap.x, gap.y)
		on_call = false
		_cup_tilt_to = 0.0


## The Partier's hiccup takes (owner's, made by hand 2026-12-21: assets/audio/voice/<lang>/hiccup_m|f.mp3):
## when each hiccup starts in the take, s. The body jerks on them.
const HICCUPS := {"en_m": [0.14, 0.62, 1.37], "en_f": [0.11, 0.49, 1.65], "uk_m": [0.09, 0.51, 1.44],
	"uk_f": [0.08, 0.55, 1.2], "ru_m": [0.12, 0.55, 1.28], "ru_f": [0.09, 0.68, 1.31, 2.03]}
const HICCUP_AT := 0.4      # s into the idle the take starts
var _hiccups: Array = [0.5, 1.9, 3.1]


func _start_idle(what: String, length: float) -> void:
	_doze_back = false
	_idle = what
	_idle_t = 0.0
	_idle_len = length
	if what == "hiccup":
		_hiccup_take()


## Plays the hiccup take in the game's language and the passenger's sex, and times the jerks to it.
## (Sfx looked up, not named: the acting tools run this script with --script, before the autoload exists.)
func _hiccup_take() -> void:
	var sx := "f" if int(person.get_meta("model", 0)) >= 6 else "m"
	var lang := TranslationServer.get_locale().left(2)
	if not HICCUPS.has(lang + "_" + sx):
		lang = "en"
	_hiccups = (HICCUPS[lang + "_" + sx] as Array).map(func(s: float) -> float: return s + HICCUP_AT)
	var sfx := get_tree().root.get_node_or_null("Sfx") if is_inside_tree() else null
	if sfx:
		get_tree().create_timer(HICCUP_AT, false).timeout.connect(sfx.call.bind("voice", "hiccup_" + sx, -2.0))


## Starts an idle action now (the acting demo shows each one).
## Plays a line's gestures without the line (it was said outside, boarding), over `length` s.
func act_silently(key: String, length: float) -> void:
	_silent = {"key": key, "who": who, "t": 0.0, "len": length}


func force_idle(what: String, length: float) -> void:
	_held = {}
	_act = {}
	_act_key = ""
	_start_idle("doze" if what == "doze_back" else what, length)
	_doze_back = what == "doze_back"


## "PAX_WORKER_BOARD_1" -> "BOARD_1" (also strips the driver/couple/same-sex suffixes' owners' prefix).
## "then": [[seconds it lasts until (from the line's end), stance], ...].
static func then_from(then: Array, kv: Array) -> float:
	var i := then.find(kv)
	return 0.0 if i <= 0 else float(then[i - 1][0])


static func then_time(then: Array) -> float:
	return 0.0 if then.is_empty() else float(then[-1][0])


## s a type goes on acting after a line (the close-up in the cab waits for it: Fares).
static func after_line(pax_type: String, key: String) -> float:
	var acts: Dictionary = ACTS.get(pax_type, {})
	for k: String in acts:
		if key.contains(k) and (acts[k] as Dictionary).has("then"):
			return then_time(acts[k].then)
	return 0.0


func _line_key(key: String) -> String:
	var k := key.trim_prefix("PAX_%s_" % type)
	for suffix in ["_TO_M", "_TO_F", "_SAME", "_FF", "_MM"]:
		k = k.trim_suffix(suffix)
	return k


## A look as a head turn: "driver" (the mirror is ahead and towards the car's middle), "window".
func _look_at(look: Variant) -> Vector2:
	if look is Vector2:
		return look
	match str(look):
		"driver":
			return Vector2(0.62 if side > 0.0 else -0.3, -0.04)
		"halfway":   # the Android's first step round to them
			return _look_at("driver") * 0.5
		"partner":   # (right beside them: the body turns with it, "turn")
			return Vector2(1.12 * side, 0.02)
		THEIR_HAND:
			return Vector2(0.85 * side, 0.4)
		"window":
			return Vector2(-1.0 * side, 0.05)
		BELOW:
			return Vector2(-0.9 * side, 0.34)
		"phone":   # the Streamer's own screen
			if not _sf.has("phone"):
				return Vector2(-0.15, -0.02)
			var d: Vector3 = (_sf.phone as Vector3) - _eyes_at()
			return Vector2(-atan2(d.x, -d.z), -atan2(d.y, Vector2(d.x, d.z).length())) * 0.9
		"kite":   # following the hand up and out
			return Vector2(-0.35 * side, 0.1).lerp(Vector2(-0.6 * side, -0.32), _kite())
	return Vector2.ZERO


## Her shoulder bag lying on her lap (the couple).
func _flat_bag() -> bool:
	return _lap is SwingBag and (_lap as SwingBag).flat


## The VIP woman's elbows with her hands on the bag: room between them and her body (owner, 2027-01-01). [sitting straight, leaning
## all the way towards that arm (the shoulder comes down to the hand: further out, or the elbow goes into her side), away from it
## (the shoulder goes up: lower, or the elbow lifts like a wing)]; x = out.
const PURSE_ELBOW := [Vector3(0.7, -0.33, 0.17), Vector3(0.85, -0.2, 0.15), Vector3(0.6, -0.4, 0.2)]
const PURSE_LEAN := 0.3      # rad: all the way
var _sway := 0.0             # the cab's sideways lean now (+ = to their right)


## Hand `h` towards anchor `what` (wrist spot, person space), smoothed; elbow out and back.
func _place_hand(h: String, what: String, delta: float) -> void:
	var ik: SkeletonModifier3D = _ik.get(h)
	if not ik:
		return
	var spot := _sf_spot(h, what, delta) if what.begins_with("sf") else _anchor(h, what)
	var talking := _talk_share(h, what)
	if talking > 0.0:   # talking hands: up off the leg, near the body, elbow bent, beating with the words
		var amp := float(TALK_HANDS.get(type, 0.8))
		var beat := 0.5 + 0.5 * sin(_t * 6.3) * sin(_t * 2.3 + 1.0)
		spot = spot.lerp(_anchor(h, "talk") + Vector3(0.0, 0.035 * beat, -0.02 * beat) * amp, talking)
	if what == "tap":
		spot.y += 0.04 * maxf(0.0, sin(_t * 9.0))
	elif what == "brace" and _hand.has(h):   # out round in front of the belly on the way, then onto the bag
		var far := smoothstep(0.06, 0.3, (_hand[h] as Vector3).distance_to(spot))
		spot += Vector3(0.0, 0.05, -0.2) * far
	elif what == "stick" and _hand.has(h) and not bool(_gripped.get(h, false)):   # down onto the crook from above
		spot.y += 0.09 * smoothstep(0.03, 0.16, (_hand[h] as Vector3).distance_to(spot))
	elif what == "lapbag" and _flat_bag() and _hand.has(h):   # down onto the bag from above
		spot.y += 0.07 * smoothstep(0.02, 0.12, (_hand[h] as Vector3).distance_to(spot))
	elif what == "wave":
		spot.x += 0.07 * sin(_t * 7.0)
	if type in EASED and _hand.has(h) and what != "grab":   # out in front of the body on the way, never quite still
		var far := smoothstep(0.08, 0.35, (_hand[h] as Vector3).distance_to(spot))
		spot += Vector3(0.0, 0.0, -0.13) * far
		if type == "PARTIER" and not what in ["lazy", "phonelap"]:
			spot += Vector3(sin(_t * 1.3), sin(_t * 1.9 + 1.0), sin(_t * 1.1 + 2.0)) * 0.007
	# Within this body's reach (models differ: a spot out of reach left the hand hanging in the air short
	# of it): pulled in towards the shoulder.
	var arm_from := _bone_at("UpperArm." + h)
	var reach := _reach(h)
	var off := spot - arm_from
	if reach > 0.1 and off.length() > reach * 0.97:
		spot = arm_from + off.normalized() * reach * 0.97
	if not _hand.has(h):
		_hand[h] = spot
	if what != "stick":
		_gripped[h] = false
	elif (_hand[h] as Vector3).distance_to(spot) < STICK_LANDED:
		_gripped[h] = true
	var rate := 20.0 if what == "grab" else 5.0 if type in ["ELDER", "PARTIER"] else 7.0   # (the Elder: unhurried)
	if type in EASED and what != "grab":   # sets off softly
		if str(_hand.get("doing_" + h, what)) != what:
			_hand["since_" + h] = 0.0
		_hand["since_" + h] = float(_hand.get("since_" + h, 1.0)) + delta
		rate *= _set_off(h)
	_hand["doing_" + h] = what
	if what.begins_with("sf"):   # (already eased in _sf_spot: the hand keeps up with the stick)
		rate = 40.0
	if what == "stick":   # holding it, the hand goes where the stick goes
		rate = lerpf(rate, 60.0, smoothstep(0.0, STICK_CLOSE, float(_grip_t.get(h, 0.0))))
	_hand[h] = (_hand[h] as Vector3).lerp(spot, 1.0 - exp(-delta * rate))
	var s := -1.0 if h == "L" else 1.0
	var shoulder := _bone_at("UpperArm." + h)
	# Up at the face or chest the elbow hangs down in front; anywhere lower it goes out and back. (Picked by
	# what the hand does: by height alone a hand on the raised toolbox handle got the face elbow and flew up.)
	# The neck rub too, like the yawn (owner: a raised, outward elbow twisted the shoulder; the forearm
	# should go up, not back).
	var high := what in ["raise", "self", "eyes", "mouth", "brow", "salute", "wave", "thumb", "neck", "cheek", "sip", "ear", "watch",
		"point", "pointleft", "gun", "finger", "stop", "lapel", "cupaway", "smooth", "jabdown", "tip", "phone", "show", "glove", "heart", "hush", "kite", "wag", "collar", "ring",
		"shush", "cover", "wipe", "peace", "wavewin", "selfie", "atyou", "tower", "whee", "camup", "camout", "camview", "camchest", "snap", "camr", "quote",
		"scroll", "thumbat", "pointat", "clap", "throw", "cross", "finger"]
	var pole := Vector3(s * 0.3, -0.5, -0.05) if high else Vector3(s * 0.45, -0.2, 0.35)
	if what == "glove":   # the picking hand's elbow raised out to the side, well above the other one (owner)
		pole = Vector3(s * 0.05, -0.65, 0.3)   # a little out, down and back (owner: out to the side lifted it to
		# shoulder height; then "move the elbow backwards"; then closer to the body, more relaxed)
	if what == "neck":   # the elbow rises with the hand in one go: from the yawn's (down in front; from
		# its resting spot the forearm swung out level) to out at the side
		# (on the way up the elbow points forward and down, not just down: with the yawn's elbow the hand
		# folded in onto the chest)
		var np: Vector3 = (NECK_STYLES[neck_style] as Array)[1]
		pole = Vector3(s * 0.3, -0.45, -0.3).lerp(Vector3(s * np.x, np.y, np.z), neck_elbow)
	elif what in ["lap", "knees"] or (what == "knee" and type == "WORKER"):   # the elbow well out to the side: the forearm
		# comes in over the thigh, not through it (owner 2026-12-22)
		pole = Vector3(s * 0.75, -0.2, 0.15)
	elif what in ["cup", "chop"]:   # the upper arm hanging straight down, elbow by the body (owner: the
		# forearm turned ~25 degrees in)
		pole = Vector3(s * 0.06, -0.6, 0.12)
	elif what == "watchtap":
		pole = Vector3(s * 0.7, 0.05, -0.05)
	elif what == "clutch":
		pole = Vector3(s * 0.22, -0.55, 0.15)
	elif what == "watch":   # elbow raised out to the side, the forearm level across the chest (owner)
		pole = Vector3(s * 0.7, 0.05, -0.05)
	elif what in ["bag", "pat"] and _bag_elbow.has(h):   # the elbow onto its spot on the bag
		pole = ((_bag_elbow[h] as Vector3) - shoulder) * 2.0
	elif what == "over":
		pole = Vector3(s * 0.55, -0.1, 0.1)
	elif what == "cam":
		pole = Vector3(s * 0.3, -0.5, 0.2)
	elif what in ["snap", "camr"]:
		pole = Vector3(s * 0.2, -0.8, -0.2)
	elif what == "cross":
		pole = (_from("Chest", "crosselbow_" + h) - shoulder) * 2.0
	elif what == "scroll":
		pole = Vector3(s * 0.2, -0.65, 0.1) if not _flat_bag() else Vector3(s * 0.55, -0.45, 0.2)
	elif what == "lapbag" and _flat_bag():   # (the elbows out, the forearms over the bag's edge)
		pole = Vector3(s * 0.55, -0.12, 0.3) if h == "R" else Vector3(s * 0.45, -0.2, 0.35)
	elif what == "stash":
		pole = Vector3(s * 0.4, -0.3, 0.5)
	elif what == "thumbat":
		pole = Vector3(s * 0.4, -0.6, 0.0)
	elif what in ["pointat", "hisarm", "between", "around"]:
		pole = Vector3(s * 0.2, -0.7, -0.05)
	elif what == "clap":
		pole = Vector3(s * 0.45, -0.55, 0.0) if not _flat_bag() else Vector3(s * 0.7, -0.3, 0.05)
	elif what == "quote":
		pole = Vector3(s * 0.35, -0.7, 0.05)
	elif what in ["whee", "camup"]:
		pole = Vector3(s * 0.45, -0.3, -0.25)
	elif what == "spread":   # palm up with the elbow down by the side (out and back it twisted the wrist, owner)
		pole = Vector3(s * 0.3, -0.6, 0.1)
	elif what == "lazy":
		pole = Vector3(s * 0.4, -0.45, 0.3)
	elif what == "phonelap":
		pole = Vector3(s * 0.4, -0.5, 0.25)
	elif what in ["arms", "armsphone"]:
		pole = Vector3(s * 0.4, -0.6, 0.15)
	elif what == "tower":
		pole = Vector3(s * 0.3, -0.6, 0.2)
	elif what in ["pane", "knock", "outside"]:
		pole = Vector3(s * 0.35, -0.6, 0.05)
	elif what == "fist":
		pole = Vector3(s * 0.5, -0.5, 0.0)
	elif what == "wipe":
		pole = Vector3(s * 0.45, -0.5, -0.1)
	elif what in ["cover", "peace"]:   # down in front, not out at the door
		pole = Vector3(s * 0.14, -0.6, -0.12)
	elif what == "shush":
		pole = Vector3(s * 0.4, -0.5, -0.1)
	elif what == "flat":   # the Android: elbows by the sides, the same on both
		pole = Vector3(s * 0.28, -0.5, 0.25)
	elif what == "kneepat":   # elbows out and a little back, the forearm coming down onto the leg
		pole = Vector3(s * 0.6, -0.15, 0.3)
	elif what == "ring":
		pole = Vector3(s * 0.45, -0.6, -0.2)
	elif what == "purse" and type == "VIP" and _lap is SwingBag:
		var tip := clampf(_sway * s / PURSE_LEAN, -1.0, 1.0)   # (+ = towards this arm)
		var out := (PURSE_ELBOW[0] as Vector3).lerp(PURSE_ELBOW[1 if tip > 0.0 else 2], absf(tip))
		pole = Vector3(s * out.x, out.y, out.z)
	elif what in ["purse", "stick"]:   # elbows by the sides, a little out
		pole = Vector3(s * 0.35, -0.5, 0.2)
	elif what == "brace":   # the elbow out to the side and forward: the arm swings round to the bag
		pole = Vector3(s * 0.5, -0.25, -0.35)
	elif what in ["case", "drum"]:   # (owner: the elbow lower and half as far out from the body)
		pole = Vector3(s * 0.22, -0.55, 0.15)
	elif what == "ear":   # forward, not back (owner)
		# (s * 0.25 out: the forearm crossed the face; then owner: 45 degrees out, not tensely forward,
		# and her shoulder went back)
		# (then: 25 degrees out, not 45, and 10 degrees lower)
		# (then: 20 degrees lower again)
		pole = Vector3(s * 0.22, -0.55, 0.15).lerp(Vector3(s * 0.42, -0.72, -0.9), smoothstep(0.0, 0.67, ear_arc))
	elif what.begins_with("sf"):   # the forearm in line with the hand on the stick (SelfieHold)
		pole = _sf.get("pole_" + h, pole)
	elif what == "sftap":
		pole = Vector3(s * 0.3, -0.6, -0.05)
	elif what == "lid":
		# elbow out and up enough for the forearm to lie along the lid (owner, after the longer arms):
		# per body model (LID_POLE)
		var lp: Vector3 = LID_POLE.get(int(person.get_meta("model", -1)), LID_POLE[5])
		pole = Vector3(s * lp.x, lp.y, lp.z)
	# Eased like the hand: switching from a low to a high anchor snapped the elbow over for a frame while
	# the hand was still on its way (owner: one odd frame in the yawn).
	var pole_to := shoulder + pole
	if not _pole_at.has(h):
		_pole_at[h] = pole_to
	_pole_at[h] = (_pole_at[h] as Vector3).lerp(pole_to, 1.0 - exp(-delta * rate))
	# Out of their own legs, belly, face and the bag beside them (ArmRoom), whatever this body's girth
	var fingers := Vector3.ZERO
	var dirs := _aim_dirs(h, what)
	if not dirs.is_empty():
		var f := (dirs[0] as Vector3).lerp(_aim_dirs(h, "talk")[0], talking).normalized()
		fingers = Vector3(-f.x, f.y, -f.z)   # (the rig's axes -> the person's)
	if not _room:
		_room = ArmRoom.new(self)
		_room.bench_box = BENCH_BOX.get(type, AABB())
	var wrist: Vector3 = _hand[h]
	if what == "camr" and _stance_l in CAM_HELD:   # the camera moved out of the body by the hand that holds it
		wrist += _room.moved("L")
		_room.push(wrist, _pole_at[h], fingers, delta)
	var free: Array = _room.clear(h, what, wrist, _pole_at[h], fingers, delta)
	(_target[h] as Node3D).position = free[0]
	(_pole[h] as Node3D).position = free[1]
	ik.influence = 1.0


## The bag beside them (its own space -> person space).
func bench_xf() -> Transform3D:
	var bench: Node3D = car.call("bench") if car and car.has_method("bench") else null
	if not bench or not bench.is_inside_tree() or not person.is_inside_tree():
		return Transform3D.IDENTITY
	return person.global_transform.affine_inverse() * bench.global_transform


## The hand's shape per anchor (right hand; the left mirrors the roll): [roll of the wrist about the
## forearm (palm down on a leg), bend at the wrist (+ = fingers down), finger curl]. Bone-local turns.
## The Shady's arm lying along the sports bag (_bag_arm).
## Folded arms (the couple; owner: tight to the chest, the arm on TOP has its hand in the other armpit, the arm under it
## holds the top one's upper arm; the elbow over the tucked hand stands off the ribs to make room). From the chest bone, person axes (-z forward, their right +x), men and women:
## each arm's [wrist, elbow, fingers, palm]. The left arm is on top (its wrist must stay ~2 cm further out than the right
## forearm, or the crossing flips), the right hand comes up from under the
## left arm (wrist low, bent back ~60 degrees, fingers up), palm on the inner side of the upper arm, fingers over it.
const CROSS_CURL := {"R": 0.85, "L": 0.1}   # rad per finger joint
const CROSS_FLAT := 0.05   # rad per joint: the tucked (left) hand lies flat in the armpit, fingers straight (owner)
## The holding (right) hand's fingers: rad at the knuckle and the two joints after it, per body model. Fitted: `tools/render_cross.tscn -- --fit`.
const CROSS_FINGERS := {
	0: {"Index": [0.56, 0.82, 0.61], "Middle": [0.62, 0.9, 0.67], "Pinky": [0.68, 0.98, 0.73], "Ring": [0.68, 0.97, 0.72]},
	1: {"Index": [0.2, 1.09, 0.82], "Middle": [0.47, 1.02, 0.76], "Pinky": [0.67, 0.96, 0.72], "Ring": [0.67, 0.96, 0.72]},
	4: {"Index": [0.57, 0.82, 0.61], "Middle": [0.64, 0.91, 0.68], "Pinky": [0.69, 0.99, 0.74], "Ring": [0.68, 0.98, 0.73]},
	6: {"Index": [0.7, 1.0, 0.75], "Middle": [0.73, 1.05, 0.79], "Pinky": [0.75, 1.08, 0.81], "Ring": [0.75, 1.08, 0.81]},
	7: {"Index": [0.71, 1.02, 0.76], "Middle": [0.74, 1.06, 0.79], "Pinky": [0.75, 1.08, 0.81], "Ring": [0.75, 1.08, 0.81]},
	9: {"Index": [0.23, 1.34, 0.94], "Middle": [0.53, 1.19, 0.87], "Pinky": [0.75, 1.08, 0.81], "Ring": [0.75, 1.08, 0.81]},
}
const CROSS_ROLL := 0.3   # rad: without it the hand doesn't reach round the other arm
const CROSS_M := {"R": [Vector3(-0.12, -0.122, -0.105), Vector3(0.195, -0.165, -0.125), Vector3(-0.25, 0.88, -0.32), Vector3(-0.97, -0.2, 0.15)],
	"L": [Vector3(0.09, -0.1, -0.205), Vector3(-0.13, -0.165, -0.215), Vector3(0.35, 0.55, 0.8), Vector3(-0.8, 0.0, 0.6)]}
const CROSS_F := {"R": [Vector3(-0.105, -0.145, -0.128), Vector3(0.17, -0.205, -0.135), Vector3(-0.25, 0.88, -0.32), Vector3(-0.97, -0.2, 0.15)],
	"L": [Vector3(0.072, -0.118, -0.207), Vector3(-0.115, -0.2, -0.23), Vector3(0.35, 0.55, 0.8), Vector3(-0.8, 0.0, 0.6)]}
const PELVIS_TURN := 0.375   # share of the body turn (twist) in the pelvis and thighs: 0.7 twist = ~15 degrees
const SHIN_LEAN := 2.0       # how far the shins lean back under the turned knees (x the thigh turn): feet stay put
const GLASS_Z := 0.35   # the cab partition (TaxiInterior), car space
const STICK_FLOOR := -0.08   # m from the foot bones down to the soles (the stick's tip)
const STICK_CORNER := Vector3(0.0, 0.648, -0.292)   # where the fallen stick touches the seat's front roll: cab metres from the Elder's seat_for()
const STICK_TWIST := 1.3      # rad the crook turns while falling, from their left to their belly
const STICK_THIGH_M := -0.034   # ... and x there, against the left thigh's inner side (measured on both bodies)
const STICK_THIGH_F := -0.008
const LAP_ALONG := 0.5     # share of the way from the hip to the knee where the lap prop stands
const LAP_THIGH := 0.075   # m from the thigh bone up to the top of the thigh
# m more per body model (PEOPLE index), measured on the seated skinned mesh (Dec 2026): the cloth's top under
# the prop is that far above the plain thigh line, on the taxi's low seats (SEAT_KNEES), the skirt as it lies (Skirt).
const LAP_LIFT := {7: -0.012, 8: 0.002, 9: 0.004, 10: 0.011}
const BAG_HANDS_BACK := 0.045
const PURSE_HANDS := Vector3(0.06, 0.03, 0.02)   # crossed hands on the lap prop: wrist out to the side, the
                                                 # right hand that much higher, forward
const BAG_HAND := Vector3(0.092, 0.042, -0.1)   # on the bag lying on her lap: the wrist this far to its side, this far above the face, this share along it
const PURSE_ROLL := 0.6   # share of the hand's turn that the forearm takes (HandAim.rolls): all of it in the wrist wrung the cuff (owner)
const WRIST_BEND := 1.15   # rad: the couple's hands, changing from one gesture to the next, never fold over further than this
const CLUTCH_HANDS := Vector3(0.075, 0.048, -0.012)   # his: the wrist out to the side, up off the clutch's top (a palm's thickness), + = back
const CLUTCH_CURL := {"L": -0.03, "R": 0.12}   # ... rad per finger joint: the lower hand flat, the upper one lying over it
const KNEEPAT_AT := 0.73     # a knee pat: the wrist that far along the thigh (hip 0 .. knee 1), the fingers over the knee
const KNEEPAT_UP := 0.098    # m from the bone line up to the wrist, square to the thigh
const FLAT_UP := 0.088       # ... the Android's, not patting (straight up from the line): the fingers tipped onto the cloth
const FLAT_TIP := 0.12       # rad
const PAT_DROOP := 0.12      # rad: the fingers that much down onto the cloth
const PAT_IN := 0.2          # rad: the hands turned in, towards each other
const PAT_OUT := 0.015       # m: the wrist that far to the outer side of the thigh's middle
const PAT_TIP := 0.45   # rad: how far a pat lifts the fingers at the wrist
const BAG_ARM := 0.045   # the forearm's middle this far above the bag's top
const BRACE_AT := Vector2(0.0, 0.16)   # the other hand bracing on the bag (bag space: x forward, z towards them)

const CLASP := 0.075   # m: each wrist this far to its own side when the hands lie one over the other (lap, knees)
const HAND_SHAPES := {
	"knee": Vector3(0.0, 0.0, 0.25),   # just slightly curled: resting, relaxed (owner)
	"seat": Vector3(0.0, 0.0, 0.2),   # the VIP's finger along the seat: near flat
	"thigh": Vector3(0.0, 0.0, 0.25),   # (turned by HandAim: _aim_dirs)
	"lid": Vector3(0.0, 0.0, 0.9),       # fingers hanging over the lid's front edge
	"toolbox": Vector3(0.0, 0.0, 0.3),
	"thumb": Vector3(0.0, 0.0, 1.5),     # a fist (the thumb stays straight: THUMB_OUT)
	"lap": Vector3(0.0, 0.0, 0.45), "knees": Vector3(0.0, 0.0, 0.45),
	"case": Vector3(0.0, 0.0, 0.3),      # resting flat on the briefcase
	"cup": Vector3(0.0, 0.0, 1.15),      # wrapped round the cup
	"sip": Vector3(0.0, 0.0, 1.15), "chop": Vector3(0.0, 0.0, 1.15),
	"drum": Vector3(0.0, 0.0, 0.3),      # (each finger taps in turn: _shape_hand)
	"ear": Vector3(0.0, 0.0, 0.0),       # fingers straight, the tips on top of the earpiece (owner)
	"watch": Vector3(0.0, 0.0, 0.5),
	# the Exec's gestures (FINGER_CURL straightens single fingers)
	"point": Vector3(0.0, 0.0, 1.3), "pointleft": Vector3(0.0, 0.0, 1.3), "gun": Vector3(0.0, 0.0, 1.3),
	"finger": Vector3(0.0, 0.0, 1.3), "stop": Vector3(0.0, 0.0, 0.1), "offer": Vector3(0.0, 0.0, 0.15), "spread": Vector3(0.0, 0.0, 0.15),
	"bag": Vector3(0.0, 0.0, 0.4), "pat": Vector3(0.0, 0.0, 0.3), "over": Vector3(0.0, 0.0, 0.8),
	"pocket": Vector3(0.0, 0.0, 0.6), "brace": Vector3(0.0, 0.0, 0.3), "smooth": Vector3(0.0, 0.0, 0.1),
	"jabdown": Vector3(0.0, 0.0, 1.3), "purse": Vector3(0.0, 0.0, 0.3),
	"tip": Vector3(0.0, 0.0, 0.9), "glove": Vector3(0.0, 0.0, 0.45), "show": Vector3(0.0, 0.0, 0.08), "phone": Vector3(0.0, 0.0, -0.12),   # fingers flat along the phone (owner; 0.03 still poked through it)
	# the Partier's
	"lazy": Vector3(0.0, 0.0, 0.3), "phonelap": Vector3(0.0, 0.0, 0.1), "selfie": Vector3(0.0, 0.0, 0.0),
	"arms": Vector3(0.0, 0.0, 0.2), "armsphone": Vector3(0.0, 0.0, 0.1), "shush": Vector3(0.0, 0.0, 1.35), "cover": Vector3(0.0, 0.0, 0.35),
	"wipe": Vector3(0.0, 0.0, 0.45), "pane": Vector3(0.0, 0.0, 0.05), "knock": Vector3(0.0, 0.0, 1.2), "tower": Vector3(0.0, 0.0, 1.3), "outside": Vector3(0.0, 0.0, 1.3),
	"atyou": Vector3(0.0, 0.0, 1.3), "peace": Vector3(0.0, 0.0, 1.4), "fist": Vector3(0.0, 0.0, 1.45), "wavewin": Vector3(0.0, 0.0, 0.15),
	# the Tourist's
	"cam": Vector3(0.0, 0.0, 0.95), "snap": Vector3(0.0, 0.0, 0.95), "camview": Vector3(0.0, 0.0, 0.95), "camchest": Vector3(0.0, 0.0, 0.95),
	"camout": Vector3(0.0, 0.0, 0.95), "camup": Vector3(0.0, 0.0, 0.95), "camr": Vector3(0.0, 0.0, 0.95), "quote": Vector3(0.0, 0.0, 1.4), "whee": Vector3(0.0, 0.0, 0.05),
	# the couple's
	"scroll": Vector3(0.0, 0.0, 0.05), "stash": Vector3(0.0, 0.0, 0.5), "cross": Vector3(0.0, 0.0, 0.55), "thumbat": Vector3(0.0, 0.0, 1.5),
	"pointat": Vector3(0.0, 0.0, 1.3), "hisarm": Vector3(0.0, 0.0, 0.5), "between": Vector3(0.0, 0.0, 0.25), "around": Vector3(0.0, 0.0, 0.5),
	"clap": Vector3(0.0, 0.0, 0.05), "throw": Vector3(0.0, 0.0, 0.1), "lapbag": Vector3(0.0, 0.0, 0.16),
	"flat": Vector3(0.0, 0.0, 0.06), "ring": Vector3(0.0, 0.0, 1.3),
	"stick": Vector3(0.0, 0.0, 0.95), "kneepat": Vector3(0.0, 0.0, 0.3), "heart": Vector3(0.0, 0.0, 0.15), "hush": Vector3(0.0, 0.0, 0.12),
	"kite": Vector3(0.0, 0.0, 0.3), "wag": Vector3(0.0, 0.0, 1.3), "collar": Vector3(0.0, 0.0, 0.7), "headtap": Vector3(0.0, 0.0, 0.25),
	"lapel": Vector3(0.0, 0.0, 0.45), "clutch": Vector3(0.0, 0.0, 0.9), "watchtap": Vector3(0.0, 0.0, 0.5),
	"cupout": Vector3(0.0, 0.0, 1.15), "cupaway": Vector3(0.0, 0.0, 1.15), "jab": Vector3(0.0, 0.0, 1.15),
}
## Per finger share of the curl for some poses (1 = the pose's curl): the index straight to point.
const FINGER_CURL := {
	"point": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"jabdown": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"pointleft": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"finger": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"wag": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"ring": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"shush": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"pointat": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"tower": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"outside": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"atyou": {"Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0},
	"peace": {"Index": 0.0, "Middle": 0.0, "Ring": 1.0, "Pinky": 1.0},
	"quote": {"Index": 0.0, "Middle": 0.0, "Ring": 1.0, "Pinky": 1.0},   # (the two hook: _shape_hand)
	"gun": {"Index": 0.0, "Middle": 0.1, "Ring": 1.0, "Pinky": 1.0},
	"tip": {"Index": 0.3, "Middle": 0.8, "Ring": 1.0, "Pinky": 1.1},   # the index half out: the fingertip looked at
	"glove": {"Index": 1.15, "Middle": 0.7, "Ring": 0.6, "Pinky": 0.5},   # thumb and index pinch (a grain of salt), the rest loose
}
const HAND_ROLL := -1.3
## Sipping: [fingers, palm] in skeleton space (their left +X, forward +Z), per hand.
const SIP_AIM := {"R": [Vector3(0.33, 0.55, 0.77), Vector3(1.0, 0.0, 0.0)], "L": [Vector3(-0.33, 0.55, 0.77), Vector3(-1.0, 0.0, 0.0)]}
const THUMB_OUT := ["thumb", "gun", "thumbat", "scroll"]
## Anchors where HandAim sets the hand's direction (_aim_dirs); the rest keep the arm's own.
const AIMED := ["knee", "kneepat", "thigh", "toolbox", "lid", "thumb", "case", "cup", "sip", "chop", "drum", "ear", "watch",
	"point", "pointleft", "gun", "finger", "stop", "offer", "spread", "lapel", "clutch", "watchtap", "cupout", "cupaway", "jab",
	"bag", "pat", "over", "pocket", "brace", "smooth", "jabdown", "purse", "tip", "glove", "phone", "show",
	"stick", "heart", "hush", "kite", "wag", "collar", "headtap", "flat", "ring",
	"lazy", "phonelap", "selfie", "arms", "armsphone", "shush", "cover", "wipe", "pane", "knock", "outside", "tower", "atyou", "peace",
	"fist", "wavewin", "cam", "snap", "camview", "camchest", "camout", "camup", "camr", "whee", "quote", "lap", "knees",
	"scroll", "stash", "cross", "thumbat", "pointat", "hisarm", "between", "around", "clap", "throw", "lapbag", "seat"]
## The finger on the ring: [fingers, palm] of the left hand, skeleton space (their left +X, forward +Z).
const RING_AIM := [Vector3(-0.35, 0.74, -0.57), Vector3(-0.86, -0.5, -0.12)]
const RING_REACH := Vector3(0.072, 0.119, 0.121)   # ... and its index tip from its wrist as drawn (person space, measured after the IK)
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
## On the toolbox lid the fingers drape unevenly, index straightest (owner: all alike looked like
## they were struggling to hook on)
const LID_FINGERS := {"Index": 0.55, "Middle": 0.8, "Ring": 1.0, "Pinky": 1.2}


## Where the hand points and the palm faces for anchor `what` (skeleton space = the rig's: faces +Z,
## their left +X): [fingers, palm], or [] for the arm's own. Talking blends towards "talk".
func _aim_dirs(h: String, what: String, final := false) -> Array:
	var inward := Vector3(1.0 if h == "R" else -1.0, 0.0, 0.0)
	match what:
		"knee", "kneepat":    # palm level, a touch raised, then tipped up 40 degrees about the car's side-to-side
			# axis (owner's pick, 2026-12-13): the heel of the hand on the thigh, fingers over the kneecap
			var tip := 0.0 if raw_aim else -deg_to_rad(20.0)   # (40, then 20 down: owner)
			if what == "kneepat":   # flat along the thigh, whatever its slope, turned in a little; a pat lifts the
				# hand at the wrist, left and right in turn (owner: not the arm)
				var leg := _bone_at("LowerLeg." + h) - _bone_at("UpperLeg." + h)
				var along := Vector3(0.0, leg.y, maxf(-leg.z, 0.05)).normalized()
				var up := Vector3(0.0, along.z, -along.y)
				tip = PAT_TIP * maxf(0.0, sin(_t * 7.5 + (0.0 if h == "R" else 0.9))) * _patting() - PAT_DROOP
				return [(along * cos(tip) + up * sin(tip)).rotated(up, inward.x * PAT_IN), (along * sin(tip) - up * cos(tip)).rotated(up, inward.x * PAT_IN)]
			return [Vector3(0.0, 0.12, 1.0).normalized().rotated(Vector3.RIGHT, tip), Vector3.DOWN.rotated(Vector3.RIGHT, tip)]
		"thigh":
			return [Vector3(0.0, -0.1, 1.0).normalized(), Vector3.DOWN]
		"lazy":     # dropped on the thigh, turned out a little
			var flat := _aim_dirs(h, "flat")
			return [(flat[0] as Vector3).rotated(Vector3.UP, inward.x * 0.25), (flat[1] as Vector3).rotated(Vector3.UP, inward.x * 0.25)]
		"phonelap":   # the back of the hand on the thigh, the screen up at them
			return [Vector3(inward.x * 0.4, 0.12, 1.0).normalized(), Vector3(0.0, 1.0, -0.35).normalized()]
		"selfie":
			return _aim_dirs(h, "phone")
		"arms", "armsphone":   # open arms, palms up and in
			return [Vector3(-inward.x * 0.5, 0.35, 0.85).normalized(), Vector3(inward.x * 0.45, 0.9, 0.0).normalized()]
		"shush":    # the index up across the lips, the back of the hand out
			var up := _spine()
			var tip := up * 0.15 - Vector3(0.0, up.z, -up.y) * 0.08
			return [Vector3(inward.x * 0.016, tip.y, -tip.z).normalized(), Vector3(inward.x * 0.75, -0.2, -0.6).normalized()]
		"cover":    # the palm over the mouth, the fingers across to the other cheek
			return [Vector3(inward.x * 0.95, 0.4, -0.12).normalized(), Vector3(-inward.x * 0.1, 0.0, -1.0).normalized()]
		"wipe":     # the back of the hand along the mouth
			return [Vector3(inward.x, 0.15, 0.05).normalized(), Vector3(0.0, -0.2, 1.0).normalized()]
		"pane":     # flat against the glass behind the driver
			return [Vector3(inward.x * 0.15, 1.0, 0.12).normalized(), Vector3(0.0, -0.1, 1.0).normalized()]
		"knock":    # the knuckles on it, from the wrist
			var rap := 0.35 * maxf(0.0, sin(_t * 11.0))
			return [Vector3(inward.x * 0.15, 0.95, 0.3).normalized().rotated(Vector3.RIGHT, -rap), Vector3(0.0, -0.3, 0.95).normalized().rotated(Vector3.RIGHT, -rap)]
		"tower":    # the arm out ahead, the index in line with it, at something out there (Tourist)
			return [Vector3(-inward.x * 0.5, 0.3, 0.8).normalized(), Vector3(inward.x * 0.5, -0.8, 0.0).normalized()]
		"outside":  # the index out of their window
			return [Vector3(-inward.x * 0.85, 0.12, 0.5).normalized(), Vector3(0.0, -1.0, 0.1).normalized()]
		"atyou":    # the index at the driver, wagging a little
			return [Vector3(inward.x * 0.45, 0.12 + 0.08 * sin(_t * 5.0), 1.0).normalized(), Vector3(inward.x * 0.6, -0.8, 0.0).normalized()]
		"peace":
			return [Vector3(-inward.x * 0.15, 1.0, 0.12).normalized(), Vector3(inward.x * 0.25, 0.0, 1.0).normalized()]
		"fist":     # by the shoulder, pumping
			return [Vector3(-inward.x * 0.05, 1.0, 0.2).normalized(), Vector3(inward.x * 0.7, 0.0, 0.7).normalized()]
		"wavewin":  # the palm to the window, rocking
			var rock := 0.35 * sin(_t * 8.0)
			return [Vector3(0.0, 1.0, 0.05).normalized().rotated(Vector3.RIGHT, rock), Vector3(-inward.x, 0.0, 0.45).normalized().rotated(Vector3.RIGHT, rock)]
		"flat":     # along the thigh, whatever its slope on this body
			var d := _bone_at("LowerLeg." + h) - _bone_at("UpperLeg." + h)
			var f := Vector3(0.0, d.y, maxf(-d.z, 0.05)).normalized().rotated(Vector3.RIGHT, FLAT_TIP)
			return [f, Vector3(0.0, -f.z, f.y)]
		"ring":   # the index up to it from in front and below, the palm towards the face
			return [RING_AIM[0] * Vector3(-inward.x, 1.0, 1.0), RING_AIM[1] * Vector3(-inward.x, 1.0, 1.0)]
		"cam", "snap", "camview", "camchest", "camout", "camup", "camr":   # round the camera (Tourist.grip)
			var g := _cam_grip(h, what)
			return [Tourist.rig(g[1]), Tourist.rig(g[2])]
		"quote":    # both hands up beside the face, the palms at the driver, rocking with the two fingers
			return [Vector3(-inward.x * 0.12, 1.0, 0.1 + 0.22 * _hook()).normalized(), Vector3(inward.x * 0.2, 0.0, 1.0).normalized()]
		"scroll":
			return _aim_dirs(h, "phone")
		"stash":    # into the pocket beside the hip (her bag): the fingers down
			return [Vector3(0.0, -0.75, -0.3 if not _lap else 0.5).normalized(), inward if not _lap else Vector3(0.0, -0.5, -0.8).normalized()]
		"cross":    # folded arms (CROSS_M)
			var cb := _bone_xf("Chest").basis
			var out := []
			for k: String in ["crossfingers_", "crosspalm_"]:   # (turning with the chest; person axes -> the rig's)
				var d := (cb * (_local.get(k + h, Vector3.FORWARD) as Vector3)).normalized()
				out.append(Vector3(-d.x, d.y, -d.z))
			return out
		"thumbat":  # a fist, the thumb over at the other one
			return [Vector3(side * 0.95, 0.25, 0.05).normalized(), Vector3(0.0, 0.2, -1.0).normalized()]
		"pointat":  # the index at the other one
			return [Vector3(side * 0.95, 0.1, 0.3).normalized(), Vector3(0.0, -1.0, 0.1).normalized()]
		"hisarm":   # laid on it from the front
			return [Vector3(side * 0.8, 0.15, -0.45).normalized(), Vector3(side * 0.45, -0.3, -0.85).normalized()]
		"between":  # open on the bench between them
			return [Vector3(side * 0.75, 0.05, 0.65).normalized(), Vector3(0.0, 1.0, 0.0)]
		"around":   # over the other one's shoulder
			return [Vector3(side * 0.9, -0.2, 0.3).normalized(), Vector3(0.0, -0.8, 0.6).normalized()]
		"clap":
			return [Vector3(0.0, 0.75, 0.65).normalized(), inward]
		"throw":    # up and open
			return [Vector3(-inward.x * 0.35, 0.85, 0.4).normalized(), Vector3(inward.x * 0.4, 0.2, 0.9).normalized()]
		"lapbag":
			if _flat_bag():   # flat on its upper face, down along it
				var on: Array = (_lap as SwingBag).on_top(0.0, 0.0)
				var along := _lap_xf.basis * (on[1] as Vector3)
				var up := _lap_xf.basis * (on[2] as Vector3)
				along = Vector3(-along.x, along.y, -along.z).normalized()   # person -> skeleton space
				return [(along - Vector3(0.0, 0.12 if h == "R" else 0.02, 0.0)).normalized(), -Vector3(-up.x, up.y, -up.z).normalized()]
			return [(inward * 0.6 + Vector3(0.0, -0.1, 0.8)).normalized(), Vector3.DOWN]
		"seat":   # palm down, level, fingers forward and a touch up: the tips on the cushion, never into it (#30)
			return [Vector3(inward.x * 0.1, 0.06, 1.0).normalized(), Vector3.DOWN]
		"whee":     # an open hand up in the air
			return [Vector3(-inward.x * 0.25, 1.0, 0.15).normalized(), Vector3(inward.x * 0.3, 0.0, 1.0).normalized()]
		"stick":    # palm down over the crook, the fingers forward and round it, crossing a little
			return [Vector3(inward.x * 0.2, -0.3, 1.0).normalized(), Vector3(0.0, -1.0, -0.3).normalized()]
		"heart", "collar":    # flat on the chest, the fingers across it and up
			var up_k := 0.45 if what == "heart" else 0.9
			return [Vector3(inward.x, up_k, 0.1).normalized(), Vector3(0.0, 0.1, -1.0).normalized()]
		"hush":     # palm down in front; patting the air with the hand only
			var tip := 0.45 * maxf(0.0, sin(_t * 5.0))
			return [Vector3(inward.x * 0.2, 0.05, 1.0).normalized().rotated(Vector3.RIGHT, -tip), Vector3.DOWN.rotated(Vector3.RIGHT, -tip)]
		"headtap":  # fingertips up against the glass partition behind the driver, tapping from the wrist
			var tap := 0.4 * maxf(0.0, sin(_t * 8.0))
			return [Vector3(0.0, 0.8, 0.6).normalized().rotated(Vector3.RIGHT, -tap), Vector3(0.0, -0.6, 0.8).normalized().rotated(Vector3.RIGHT, -tap)]
		"kite":     # an open hand, palm to the sky it follows
			var wave := 0.25 * sin(_t * 4.0)
			return [Vector3(-inward.x * 0.25, 0.75, 0.6).normalized().rotated(Vector3.BACK, wave), Vector3(0.0, -0.6, 0.8).normalized().rotated(Vector3.BACK, wave)]
		"wag":      # a raised finger, rocking side to side at the wrist, palm forward
			var rock := 0.32 * sin(_t * 9.0)
			return [Vector3(0.0, 1.0, 0.25).normalized().rotated(Vector3.BACK, rock), Vector3(inward.x * 0.4, -0.2, 1.0).normalized().rotated(Vector3.BACK, rock)]
		"toolbox":
			return [Vector3(0.0, -0.2, 1.0).normalized(), Vector3.DOWN]
		"lid" when not bool(_lid_ok.get(h, true)):
			return _aim_dirs(h, "thigh")
		"lid":     # on the lid's outer slope, fingers forward: the turn and the wrist bent back (25,
			# like the knee hand's tip-up) are the owner's picks from photo sweeps (2026-12-13)
			var n := _bench_dir(_lid_normal())
			var fw := _bench_dir(Vector3(0.0, 0.0, -1.0))
			if n == Vector3.ZERO:
				return [Vector3.BACK, Vector3.DOWN]
			var d := _rolled(h, [fw, -n], 0.0 if raw_aim else deg_to_rad(-70.0))
			var bend := 0.0 if raw_aim else -deg_to_rad(25.0)
			return [(d[0] as Vector3).rotated(Vector3.RIGHT, bend), (d[1] as Vector3).rotated(Vector3.RIGHT, bend)]
		"case":    # flat on the case's top, fingers forward
			var fw := _bench_dir(Vector3(0.0, 0.0, -1.0))
			var into := _bench_dir(Vector3(1.0, 0.0, 0.0))   # the case lies on its side: its local +x is down
			if fw == Vector3.ZERO:
				return _aim_dirs(h, "thigh")
			var tip := deg_to_rad(CASE_TIP)
			return [fw * cos(tip) + into * sin(tip), into * cos(tip) - fw * sin(tip)]
		"cup", "chop":     # upright round the cup, fingers forward and a little out (owner: the wrist
			# open outwards), palm in
			var open := deg_to_rad(25.0) * (-1.0 if h == "R" else 1.0)
			return [Vector3(inward.x * 0.25, -0.15, 1.0).normalized().rotated(Vector3.UP, open), inward.rotated(Vector3.UP, open)]
		"sip":     # the cup at the lips: the wrist in line with the forearm (fingers up, forward and in),
			# palm in (owner: curled in too far)
			var open := deg_to_rad(15.0) * (-1.0 if h == "R" else 1.0)
			return [(SIP_AIM[h][0] as Vector3).normalized().rotated(Vector3.UP, open), (SIP_AIM[h][1] as Vector3).rotated(Vector3.UP, open)]
		"drum":
			return _aim_dirs(h, "case")
		"ear":     # the hand level, fingers back over the ear (in line with a forearm coming from in front),
			# palm to the head (owner: turned 90 degrees from fingers up)
			# (then owner: turned 30 degrees counter-clockwise in the palm's plane, seen from outside: the fingers
			# slope up, in line with the forearm: a relaxed wrist)
			var fin := Vector3(-inward.x * 0.15, 0.15, -1.0).normalized().rotated(-inward, deg_to_rad(30.0))
			if ear_arc >= 0.999 or final:
				return [fin, inward]
			# The fingers (owner: the wrist looked tough): from the resting angle they line up with the forearm
			# as the elbow lifts off the case, stay straight with it, and bend to the final angle from 2/3 on.
			# The palm turns from its resting way to its final one smoothly all the way.
			var c: Array = _aim_dirs(h, "case")
			var fingers: Vector3 = c[0]
			if _arm_at.has(h):
				var a: Array = _arm_at[h]
				var fore := (a[0] as BoneAttachment3D).global_position - (a[1] as BoneAttachment3D).global_position
				var sk := Models._skeleton(person)
				var along := (sk.global_basis.inverse() * fore).normalized()
				fingers = (c[0] as Vector3).slerp(along, smoothstep(0.0, 0.3, ear_arc)).slerp(fin, smoothstep(0.67, 1.0, ear_arc))
			else:
				fingers = (c[0] as Vector3).slerp(fin, ear_arc)
			fingers = fingers.normalized()
			var palm := (c[1] as Vector3).slerp(inward, ear_arc)
			palm = (palm - fingers * palm.dot(fingers)).normalized()
			return [fingers, palm]
		"watch":   # forearm level across the chest, the hand hanging down from the wrist, the palm facing
			# out, away from the body (owner: facing the chest looked wrong)
			# (then owner: the palm towards the car's left door, i.e. their left: +X in the rig)
			# (then: tipped up 30 degrees towards the forearm, relaxed, not hanging like a rag)
			var up := deg_to_rad(30.0) * (1.0 if h == "R" else -1.0)
			return [Vector3(inward.x * 0.35, -1.0, 0.15).normalized().rotated(Vector3.BACK, up), Vector3(1.0, 0.0, 0.0).rotated(Vector3.BACK, up)]
		# The Exec's gestures (skeleton space: forward +Z, their left +X)
		"point":   # forward past the driver, palm down and in
			return [Vector3(0.05, 0.05, 1.0).normalized(), Vector3(inward.x * 0.5, -0.85, 0.0).normalized()]
		"pointleft":   # ahead and to their left, past the driver's head
			return [Vector3(0.5, 0.1, 1.0).normalized(), Vector3(inward.x * 0.4, -0.9, 0.0).normalized()]
		"gun":     # at the driver (ahead, to their left), thumb up: the palm in
			return [Vector3(0.35, 0.12, 1.0).normalized(), inward]
		"finger", "stop":  # "one moment": the index up / a flat palm up, palm forward
			return [Vector3(0.0, 1.0, 0.15).normalized(), Vector3(0.0, 0.0, 1.0)]
		"offer":   # an open palm up, towards the driver
			return [Vector3(0.3, 0.05, 1.0).normalized(), Vector3.UP]
		"spread":  # out to the side, palm up
			return [Vector3(-inward.x * 0.7, 0.05, 0.7).normalized(), Vector3.UP]
		"lapel":   # fingers up the lapel, palm on the chest
			return [Vector3(inward.x * 0.2, 1.0, 0.15).normalized(), Vector3(0.0, 0.0, -1.0)]
		"clutch":
			return _aim_dirs(h, "case")
		"lap", "knees":   # one hand over the other, fingers across and forward
			return [(inward * 0.85 + Vector3(0.0, -0.12, 0.5)).normalized(), (Vector3.DOWN + inward * -0.12).normalized()]
		"purse":   # palm down, fingers across to the other side and a little forward
			# (on her standing bag straight across, not down over its front)
			if _lap is SwingBag:
				return [(inward * 0.95 + Vector3(0.0, 0.06, 0.0)).normalized(), Vector3.DOWN]
			# (his clutch lies tilted along the thighs: the hands flat along its own top, or the fingers sink into it)
			var n := _lap_xf.basis.y.normalized()
			n = Vector3(-n.x, n.y, -n.z)   # person -> skeleton space
			var over := inward * 0.95 + Vector3(0.0, 0.0, 0.12)
			return [(over - n * over.dot(n)).normalized(), -n]
		"show":    # the top hand held up, palm towards her face, fingers up and across
			var sf := _show_dirs()
			return [sf[0], sf[1]]
		"glove":   # (owner) hovering over the top hand: the back of the hand to the front, the fingers hanging
			# down onto the fingertip, thumb and index pinching it from above
			# (then tipped well out towards the front, owner: fingers forward and down, ~40 degrees)
			var f := Vector3(inward.x * 0.25, -0.75, 0.6).normalized()
			var palm := Vector3(0.0, 0.3, -1.0)
			palm = (palm - f * palm.dot(f)).normalized()
			var up_axis := f.cross(Vector3.UP).normalized()   # then the wrist tipped up GLOVE_TIP_UP (owner)
			return [f.rotated(up_axis, deg_to_rad(GLOVE_TIP_UP)), palm.rotated(up_axis, deg_to_rad(GLOVE_TIP_UP))]
		"tip":     # palm up and towards the face, fingers forward and across; the thumb rub = a small wrist wobble
			var f := (inward * 0.45 + Vector3(0.0, 0.25, 0.85)).normalized()
			var palm := Vector3(0.0, 0.75, -0.65).normalized()
			palm = (palm - f * palm.dot(f)).normalized()
			return [f, palm.rotated(f, 0.12 * sin(_t * 9.0))]
		"phone":   # held up: the palm (and the screen on it) faces her eyes from wherever the hand is, the fingers in
			# line with the forearm (owner: the wrist was bent too far, and the screen turned out past the face)
			var palm := Vector3(-inward.x * 0.1, 0.45, -0.85).normalized()
			var f := Vector3(inward.x * 0.15, 0.85, 0.45).normalized()
			if _hand.has(h):   # eyes from the hand, person -> skeleton space (x and z flip)
				var to_eyes := _bone_at("Head") + Vector3(0.0, 0.04, -0.09) - (_hand[h] as Vector3)
				palm = Vector3(-to_eyes.x, to_eyes.y, -to_eyes.z).normalized()
			if _arm_at.has(h):   # along the forearm, elbow -> wrist
				var a: Array = _arm_at[h]
				var fore := (a[0] as BoneAttachment3D).global_position - (a[1] as BoneAttachment3D).global_position
				f = (Models._skeleton(person).global_basis.inverse() * fore).normalized()
			f = (f - palm * f.dot(palm)).normalized()
			return [f, palm]
		"bag", "pat":   # palm down on the top of the sports bag, fingers forward along it like the forearm
			# (the bag's local +x is forward, +z towards them). A pat lifts the fingers at the wrist and drops
			# them back, the forearm stays still (owner: the whole elbow moved).
			var tip := Basis(Vector3(0.0, 0.0, 1.0), PAT_TIP * maxf(0.0, sin(_t * 8.0)) if what == "pat" else 0.0)
			var f := _bench_dir(tip * Vector3(1.0, -0.12, 0.0))
			if f == Vector3.ZERO:
				return _aim_dirs(h, "thigh")
			return [f, _bench_dir(tip * Vector3(0.12, -1.0, 0.0))]
		"over":   # the forearm across the top, the hand down over its far side
			var f := _bench_dir(Vector3(0.2, -0.3, -0.9))   # (more down than this sank into it)
			if f == Vector3.ZERO:
				return _aim_dirs(h, "thigh")
			return [f, _bench_dir(Vector3(0.0, -0.95, 0.3))]
		"brace":   # palm down on the bag, fingers over towards its middle (across from the near side)
			var f := _bench_dir(Vector3(0.25, 0.25, -1.0))   # (up the rounded side)
			if f == Vector3.ZERO:
				return _aim_dirs(h, "thigh")
			return [f, _bench_dir(Vector3(0.0, -1.0, -0.25))]
		"pocket":   # in the hoodie's front pocket: fingers in and down, the palm on the belly
			return [Vector3(inward.x * 0.85, -0.2, 0.1).normalized(), Vector3(0.0, 0.0, -1.0)]
		"watchtap":
			return _aim_dirs(h, "watch")
		"smooth":   # palm down, fingers forward
			return [Vector3(0.05, 0.0, 1.0).normalized(), Vector3(inward.x * 0.1, -1.0, 0.0).normalized()]
		"jabdown":  # the index down and a little forward, the palm back towards them
			return [Vector3(0.0, -0.85, 0.5).normalized(), Vector3(0.0, -0.5, -0.85).normalized()]
		"cupout", "cupaway", "jab":   # still holding the cup (it stays upright: PaxActing._place_cup)
			return _aim_dirs(h, "cup")
		"talk":    # loose, fingers up and forward, the palm turned in towards the body (owner)
			return [Vector3(inward.x * 0.3, 0.75, 0.55).normalized(), (inward * 0.8 + Vector3(0.0, 0.1, -0.6)).normalized()]
		"thumb":   # fist ahead of the chest, palm in; this rig's thumb lies along the hand, so the hand
			# tips up until the thumb points up
			return [Vector3(0.0, 0.9, 0.42).normalized(), inward]
	return []


## [fingers, palm] with the palm turned by `a` about the fingers' line, + = towards the outside.
func _rolled(h: String, dirs: Array, a: float) -> Array:
	if absf(a) < 0.001:
		return dirs
	var f: Vector3 = (dirs[0] as Vector3).normalized()
	var palm: Vector3 = dirs[1]
	var outward := Vector3(-1.0 if h == "R" else 1.0, 0.0, 0.0)
	var sgn := 1.0 if palm.rotated(f, 0.1).dot(outward) > palm.dot(outward) else -1.0
	return [f, palm.rotated(f, a * sgn)]


## The outward normal of the lid slope facing the passenger (bench space: +x = towards them).
static func _lid_normal() -> Vector3:
	var e := PaxProps.TOOLBOX_EAVE
	var r := PaxProps.TOOLBOX_RIDGE
	return Vector3(r.y - e.y, e.x - r.x, 0.0).normalized()


## A direction on the bench prop (its own space) in skeleton space; ZERO when there is none.
func _bench_dir(local: Vector3) -> Vector3:
	var bench: Node3D = car.call("bench") if car and car.has_method("bench") else null
	var sk := Models._skeleton(person)
	if not bench or not sk or not bench.is_inside_tree():
		return Vector3.ZERO
	return (sk.global_transform.basis.inverse() * (bench.global_transform.basis * local)).normalized()


## A wrist's direction (skeleton space): the bone (fingers) along `f`, the palm facing `palm`. Which of
## the bone's side axes is the palm comes from the neutral frame, where the hand hangs palm to the thigh.
func _aim_basis(n: Basis, h: String, f: Vector3, palm: Vector3) -> Basis:
	return HandAim.hand_basis(person, n, h, f, palm)



## A new gesture's speed, slow in its first moments (the Partier).
func _set_off(h: String) -> float:
	return lerpf(0.12, 1.25, smoothstep(0.0, 0.28, float(_hand.get("since_" + h, 1.0))))


const TURN_RATE := 7.0   # 1/s, the Partier's wrist and fingers going from one gesture to the next
## How much of the hand's curl this finger takes (FINGER_CURL); the Partier's change gradually.
func _finger_share(h: String, f: String, what: String, delta: float) -> float:
	var to := float((FINGER_CURL.get(what, {}) as Dictionary).get(f, 1.0))
	if not type in EASED:
		return to
	var key := "share_" + f + h
	_hand[key] = lerpf(float(_hand.get(key, to)), to, 1.0 - exp(-delta * TURN_RATE * _set_off(h)))
	return _hand[key]


## Folded arms, the holding hand: the bend of a finger's bone 2, 3 or 4 (bone 1 lies inside the palm).
func _cross_fit(f: String, bone: int) -> float:
	var fit: Dictionary = cross_try if not cross_try.is_empty() else CROSS_FINGERS.get(int(person.get_meta("model", 0)), {})
	return float((fit.get(f, [0.4, 0.5, 0.3]) as Array)[bone - 2])


## Turns the wrist and curls the fingers for what the hand is doing (after the pose; IK keeps them).
func _shape_hand(h: String, what: String, delta: float, fingers := "") -> void:
	var sk := Models._skeleton(person)
	if not sk:
		return
	if what.begins_with("sf") and _aim and _sf.has("wb_" + h):   # on the stick: the owner's grip, the wrist from _sf_spot
		_aim.aims[sk.find_bone("Wrist." + h)] = [_sf["wb_" + h], 1.0]
		if not _sf.has("curls_" + h):
			_sf["curls_" + h] = SelfieHold.curls(person, h)
		_aim.curls.merge(_sf["curls_" + h], true)
		SelfieHold.thumb_follow(person, h, _aim, _sf["curls_" + h], float(_sf.get("twist_" + h, 0.0)))
		return
	var want: Vector3 = HAND_SHAPES.get(fingers if fingers else what, Vector3(0.0, 0.0, 0.2))
	if what == "stick" and not _gripped.get(h, false):
		want.z *= STICK_OPEN   # the palm lands on the crook first, then the fingers close (owner)
	elif what == "stick" and h == "R":
		want.z *= STICK_TOP_CURL
	elif what == "cross":   # (per hand: one holds an arm, one is in the armpit)
		want.z = CROSS_CURL[h]
		if h == "R" and _hand.has("L") and (_hand.L as Vector3).distance_to(_anchor("L", "cross")) > 0.1:
			want.z *= 0.4   # loose until the left arm is there to hold
	var key := "shape_" + h
	var now: Vector3 = _hand.get(key, want)
	now = now.lerp(want, 1.0 - exp(-delta * 8.0 * (_set_off(h) if type in EASED else 1.0)))
	_hand[key] = now
	var s := 1.0 if h == "R" else -1.0
	var wrist := sk.find_bone("Wrist." + h)
	var rest := what in AIMED
	var aim_w := float(_hand.get("aim_" + h, 0.0))
	var aim_to := 1.0 if rest else 0.0
	aim_w = lerpf(aim_w, aim_to, 1.0 - exp(-delta * 8.0))
	_hand["aim_" + h] = aim_w
	if wrist >= 0 and _aim:
		var neutral: Array = person.get_meta("neutral_globals", [])
		var dirs := _aim_dirs(h, what)
		if wrist < neutral.size() and not dirs.is_empty():
			dirs = _rolled(h, dirs, float(roll.get(h, 0.0)))
			var up := -float(pitch.get(h, 0.0))   # about the rig's x: + would tip the fingers down
			if up != 0.0:
				dirs = [(dirs[0] as Vector3).rotated(Vector3.RIGHT, up), (dirs[1] as Vector3).rotated(Vector3.RIGHT, up)]
			var n: Basis = (neutral[wrist] as Transform3D).basis
			var b := _aim_basis(n, h, dirs[0], dirs[1])
			var talking := _talk_share(h, what)
			if talking > 0.0:
				var t: Array = _aim_dirs(h, "talk")
				b = Basis(b.get_rotation_quaternion().slerp(_aim_basis(n, h, t[0], t[1]).get_rotation_quaternion(), talking))
			if type in EASED:   # the wrist turns over on the way (the others' turn at once, hidden by the move)
				var to := b.get_rotation_quaternion()
				var held: Quaternion = _hand.get("turn_" + h, to)
				held = held.slerp(to, 1.0 - exp(-delta * TURN_RATE * _set_off(h))) if aim_w > 0.05 else to
				_hand["turn_" + h] = held
				b = Basis(held)
			_aim.aims[wrist] = [b, aim_w]
			if type == "COUPLE":
				_aim.bends[wrist] = WRIST_BEND
			var arm := sk.get_bone_parent(wrist)
			var share := lerpf(float(_hand.get("roll_" + h, 0.0)), PURSE_ROLL if what in ["purse", "lapbag"] or (type == "COUPLE" and what == "lazy") else 0.0, 1.0 - exp(-delta * 8.0))
			_hand["roll_" + h] = share
			_aim.rolls[wrist] = [share, (neutral[arm] as Transform3D).basis.get_rotation_quaternion().inverse() * n.get_rotation_quaternion()]
		elif _aim.aims.has(wrist):
			(_aim.aims[wrist] as Array)[1] = aim_w   # fading out, towards the arm's own
		if not rest:
			sk.set_bone_pose_rotation(wrist, sk.get_bone_pose_rotation(wrist)
				* Quaternion(Vector3.UP, now.x * s) * Quaternion(Vector3.RIGHT, now.y))
	# The finger bones don't mirror either: the same local turn curls the left fingers into the palm and
	# the right ones back (renders, 2026-12-12), so the right hand turns the other way.
	# (Owner 2026-12-13: the left fingers curled out of the palm with the old -s; both hands the same way.)
	var curl := -now.z
	curl = lerpf(curl, -0.35, _talk_share(h, what))   # talking: loosely open
	for f: String in FINGERS:
		for i in [1, 2, 3]:
			var b := sk.find_bone("%s%d.%s" % [f, i, h])
			if b >= 0:
				var k := (0.8 if i == 1 else 1.0) * (float(LID_FINGERS[f]) if what == "lid" else 1.0) \
					* _finger_share(h, f, fingers if fingers else what, delta if i == 1 else 0.0)
				var c := curl * k
				if what == "stick":   # closed round the crook, the palm flat (joint 1 is inside the palm)
					c = -float(ElderBody.CURL[f][i - 1]) * (now.z / float((HAND_SHAPES["stick"] as Vector3).z))
				if h == "R" and _mask_w > 0.0 and i == 1:   # spread: a gap between the index and the middle finger
					var spread := deg_to_rad(mask_spread) * smoothstep(0.0, 1.0, _mask_w) * (1.0 if f == "Index" else -1.0)
					sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * Quaternion(Vector3.BACK, spread))
				if what == "cross" and i == 1:   # (that joint is inside the palm)
					c = 0.0
				elif what == "cross" and h == "R":   # each joint closed until it touches the arm
					c = -_cross_fit(f, i) * clampf(now.z / float(CROSS_CURL.R), 0.0, 1.0)
				if what == "scroll" and i > 1:   # the outer fingers round its edge
					c -= 0.12
				if what == "drum" and i == 1:   # pinky to index in turn, lifted then tapped down
					var ph := _t * 11.0 - float(3 - FINGERS.find(f)) * 0.9
					c += 0.45 * maxf(0.0, sin(ph)) * (1.0 if fmod(_t, 1.4) < 0.9 else 0.0)
				if what == "quote" and f in ["Index", "Middle"]:
					c = lerpf(c, -([0.1, 1.0, 0.8][i - 1] as float) * _hook(), smoothstep(0.1, 0.35, float(_hand.get("since_" + h, 1.0))))
				sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * Quaternion(Vector3.RIGHT, c))
	if what == "cross" and h == "R":   # (the last joint: the loop above stops at 3)
		for f: String in FINGERS:
			var b := sk.find_bone("%s4.R" % f)
			if b >= 0:
				sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b)
					* Quaternion(Vector3.RIGHT, -_cross_fit(f, 4) * clampf(now.z / float(CROSS_CURL.R), 0.0, 1.0)))
	# Flat, whatever the animation curls: the hand in the armpit (folded arms), both hands on his clutch (their fingers went through it).
	var on_clutch := type == "VIP" and what == "purse" and not _lap is SwingBag
	if h == "L" or type == "VIP":
		var flat := lerpf(float(_hand.get("flat_" + h, 0.0)), 1.0 if what == "cross" or on_clutch else 0.0, 1.0 - exp(-delta * 8.0))
		_hand["flat_" + h] = flat
		var bent: float = CLUTCH_CURL[h] if type == "VIP" else CROSS_FLAT
		if flat > 0.01:
			for f: String in FINGERS:
				for i in [2, 3, 4]:
					var b := sk.find_bone("%s%d.%s" % [f, i, h])
					if b >= 0:
						var q := sk.get_bone_pose_rotation(b)
						var d := q * Vector3.UP   # the finger piece's direction in the one before it
						var flat_q := Quaternion(Vector3.RIGHT, -atan2(d.z, d.y) - bent) * q
						sk.set_bone_pose_rotation(b, q.slerp(flat_q, flat))
	if what not in THUMB_OUT:
		for i in [2, 3]:
			var b := sk.find_bone("Thumb%d.%s" % [i, h])
			if b >= 0:
				sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * Quaternion(Vector3.RIGHT, curl * (1.1 if what == "fist" else 0.5)))
	if what == "scroll":   # the thumb slides up the screen now and then
		var b := sk.find_bone("Thumb2." + h)
		if b >= 0:
			sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * Quaternion(Vector3.RIGHT, -0.15 - 0.35 * _swipe()))
	if h == "L":   # the glove pick: the owner's tuned pinch, eased in and out
		_pinch_w = move_toward(_pinch_w, 1.0 if what == "glove" else 0.0, get_physics_process_delta_time() * 4.0)
		if _pinch_w > 0.0:
			_pinch_pose(sk, _pinch_w)


## The glove pick's arm pose, set by the owner in the joint slider window (tools/acting_joints.ps1,
## 2026-12-14): degrees on top of the IK pose (JointTurns: raise, swing, turn, twist), both arms, eased in
## while the left hand picks.
const GLOVE_JOINTS := {
	"Shoulder.L": Vector4(0, 19, -4, 0), "UpperArm.L": Vector4(10, -22, -12, 3),
	"LowerArm.L": Vector4(-8, 3, -3, 53), "Wrist.L": Vector4(-39, -34, -3, -50),
	"Shoulder.R": Vector4(1, 32, 0, 0), "UpperArm.R": Vector4(0, 1, 0, -2),
	"LowerArm.R": Vector4(0, -9, -1, 0), "Wrist.R": Vector4(10, 16, 3, -41)}
var _jturns: JointTurns


## The mask gesture's right arm: the owner's slider poses (joint slider window, 2026-12-15) as local joint
## rotations. The arm goes there from its resting spot joint by joint (JointTurns.pose), so the hand rises
## straight up in front and comes down the same way; the IK stays at rest meanwhile.
const MASK_POSE_F := {
	"Shoulder.R": Quaternion(-0.2753, 0.4867, 0.3636, 0.7451), "UpperArm.R": Quaternion(0.5155, -0.5689, -0.6076, -0.2035),
	"LowerArm.R": Quaternion(-0.2493, 0.1691, 0.8547, 0.4228), "Wrist.R": Quaternion(0.1572, 0.5359, -0.6370, 0.5312)}
const MASK_POSE_M := {
	"Shoulder.R": Quaternion(-0.4360, 0.8259, 0.3000, 0.1946), "UpperArm.R": Quaternion(-0.6483, 0.4451, 0.1470, 0.5999),
	"LowerArm.R": Quaternion(-0.3988, -0.0039, 0.7321, 0.5523), "Wrist.R": Quaternion(0.1094, 0.7285, -0.4371, 0.5160)}
const MASK_TIME := 0.8   # s, the hand's way up (and down)
var mask_spread := 7.0   # degrees: the index one way, the other fingers the other, for her eye (owner: + way, small)
var _glove_w := 0.0
var _mask_w := 0.0


## The owner's joint-slider poses as one layer after the IK (JointTurns): each stance's turns eased in and
## out by its own weight and added up.
func _glove_turns(delta: float) -> void:
	var glove := _stance_l == "glove" or (_stance_r == "show" and _idle == "glove")   # from the top hand's first move
	var mask := _stance_r == "mask"
	_glove_w = move_toward(_glove_w, 1.0 if glove else 0.0, delta * 2.5)
	_mask_w = move_toward(_mask_w, 1.0 if mask else 0.0, delta / MASK_TIME)
	if _jturns == null:
		if _glove_w <= 0.0 and _mask_w <= 0.0:
			return
		var sk := Models._skeleton(person)
		if sk == null:
			return
		_jturns = JointTurns.new()
		sk.add_child(_jturns)
	var sk2 := _jturns.get_skeleton()
	if sk2 and _jturns.get_index() < sk2.get_child_count() - 2 or (sk2 and not sk2.get_child(-1) is JointTurns):
		sk2.move_child(_jturns, -1)   # after the IK and HandAim (the slider window's own layer may come after it)
	var t := {}
	if _glove_w > 0.0:
		for bn: String in GLOVE_JOINTS:
			t[bn] = (GLOVE_JOINTS[bn] as Vector4) * _glove_w
	_jturns.turns = t
	_jturns.pose = MASK_POSE_M if int(person.get_meta("model", 0)) < 6 else MASK_POSE_F
	_jturns.pose_w = smoothstep(0.0, 1.0, _mask_w)
	_jturns.w = 1.0


## The left hand's thumb-index pinch for picking a glove fingertip, tuned by the owner in the slider tool
## (tools/render_pinch.gd --pinch-tune, 2026-12-14): every finger bone turned from its REST pose as there,
## blended over the hand's own pose by `w`.
const PINCH := {"index_knuckle": -0.29, "index_joints": 0.36, "others": 0.27, "thumb_mid": -2.33, "thumb_tip": -1.41,
	"thumb_turn": Vector3(-0.88, 1.6, -0.35), "thumb_roll": -0.18}
const PINCH_CURL := 0.45   # the tool's base curl, x PINCH_SHARE per finger (the joint by the knuckle x 0.8)
const PINCH_SHARE := {"Index": 1.15, "Middle": 0.7, "Ring": 0.6, "Pinky": 0.5}
var _pinch_w := 0.0


func _pinch_pose(sk: Skeleton3D, w: float) -> void:
	var set_to := func(bn: String, q: Quaternion) -> void:
		var b := sk.find_bone(bn)
		if b >= 0:
			var target := sk.get_bone_rest(b).basis.get_rotation_quaternion() * q
			sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(target, w))
	for f: String in FINGERS:
		for i in [1, 2, 3]:
			var c := PINCH_CURL * (0.8 if i == 1 else 1.0) * float(PINCH_SHARE[f])
			if f == "Index":
				c += float(PINCH.index_joints) + (float(PINCH.index_knuckle) if i == 1 else 0.0)
			else:
				c += float(PINCH.others)
			set_to.call("%s%d.L" % [f, i], Quaternion(Vector3.RIGHT, -c))   # (inwards on this hand = negative)
	var turn: Vector3 = PINCH.thumb_turn
	set_to.call("Thumb1.L", Quaternion(turn.normalized(), turn.length()) * Quaternion(Vector3.UP, float(PINCH.thumb_roll)))
	set_to.call("Thumb2.L", Quaternion(Vector3.RIGHT, PINCH_CURL * float(PINCH.thumb_mid)))
	set_to.call("Thumb3.L", Quaternion(Vector3.RIGHT, PINCH_CURL * float(PINCH.thumb_tip)))


## Shoulder to wrist with the arm straight (person space).
func _reach(h: String) -> float:
	return (_bone_at("LowerArm." + h) - _bone_at("UpperArm." + h)).length() \
		+ (_bone_at("Wrist." + h) - _bone_at("LowerArm." + h)).length()


## 0..1: how far hand `h` is in its talking gesture (their line playing; the right hand off a leg).
func _talk_share(h: String, what: String) -> float:
	return _speaking if h == "R" and what in ["thigh", "knee", "lazy"] and float(TALK_HANDS.get(type, 0.8)) > 0.0 else 0.0


## Where a wrist goes (person space) for anchor `what` on side `h`.
## The "show" hand's [fingers, palm] in skeleton space (their left +X, forward +Z): fingers up and towards
## her left, palm back towards the face.
func _show_dirs() -> Array:
	var f := Vector3(0.55, 0.78, 0.3).normalized()
	var palm := Vector3(0.1, 0.35, -0.93)
	return [f, (palm - f * palm.dot(f)).normalized()]


## A top-glove fingertip in person space, from where the right wrist is now.
func _glove_tip(finger: String) -> Vector3:
	var sf := _show_dirs()
	var f := Vector3(-(sf[0] as Vector3).x, (sf[0] as Vector3).y, -(sf[0] as Vector3).z)   # skeleton -> person
	var palm := Vector3(-(sf[1] as Vector3).x, (sf[1] as Vector3).y, -(sf[1] as Vector3).z)
	var thumb_side := palm.cross(f).normalized()   # (right hand, palm to the face: the thumb is on her left)
	if _tips_r.has(finger):   # measured (the estimate below had the fingers mirrored and short)
		return _tips_r[finger]
	var t: Vector2 = GLOVE_TIPS[finger]
	var rw: Vector3 = _hand.get("R", _anchor("R", "show"))
	return rw + f * t.x + thumb_side * t.y


func _anchor(h: String, what: String) -> Vector3:
	var s := -1.0 if h == "L" else 1.0
	var knee := _bone_at("LowerLeg." + h)
	var hip := _bone_at("UpperLeg." + h)
	match what:
		"lazy":
			return _anchor(h, "flat") + Vector3(s * 0.015, 0.004 + (0.025 if int(person.get_meta("model", -1)) == 7 else 0.0), 0.0)
		"phonelap":   # (the hand's back on the cloth)
			return _anchor(h, "flat") + Vector3(-s * 0.005, -0.03 + (0.04 if int(person.get_meta("model", -1)) == 7 else 0.0), 0.03)
		"selfie":     # out at arm's length, a little up and to their left
			return _from("Chest", "raise_" + h) + Vector3(s * 0.17, -0.07, -0.13)
		"arms":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.07, -0.06, -0.02)
		"armsphone":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.14, -0.06, -0.02)
		"shush":
			var up := _spine()   # (measured along the body: slid down in the seat the chest comes forward under the chin)
			return _from("Head", "lips") + Vector3(s * 0.025, 0.0, 0.0) - up * 0.15 + Vector3(0.0, up.z, -up.y) * 0.11
		"cover":
			return _from("Head", "lips") + Vector3(s * 0.085, -0.045, -0.02)
		"wipe":
			var wiped := 0.5 + 0.5 * sin(_t * 3.6)
			return _from("Head", "lips") + Vector3(s * (0.035 + 0.065 * wiped), -0.02, -0.035)
		"pane", "knock":
			return Vector3(-0.1 * side, hip.y + 0.44, (GLASS_Z - person.position.z) / person.scale.x + (0.05 if what == "pane" else 0.09))
		"tower":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.07, 0.1, -0.15)
		"outside":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.04, 0.1, -0.02)
		"atyou":
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.12, 0.08, -0.14)
		"peace":
			return _from("Head", "lips") + Vector3(s * 0.23, -0.15, -0.07)
		"fist":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.05, 0.08 + 0.07 * absf(sin(_t * BEAT)), 0.04)
		"wavewin":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.03, 0.12, 0.02)
		"kneepat":   # square on top of the thigh, back along it as far as the arm needs
			var leg := (knee - hip).normalized()
			var up := (Vector3.UP - leg * leg.y).normalized()
			var at := Vector3.ZERO
			for i in 12:
				at = hip.lerp(knee, KNEEPAT_AT - 0.03 * i) + up * KNEEPAT_UP + Vector3(s * PAT_OUT, 0.0, 0.0)
				if at.distance_to(_bone_at("UpperArm." + h)) <= _reach(h) * 0.96:
					break
			return at
		"flat":   # on top of the leg: back along it as far as the arm needs
			var kp := Vector3.ZERO
			for i in 12:
				kp = hip.lerp(knee, KNEEPAT_AT - 0.03 * i) + Vector3(s * 0.005, FLAT_UP, 0.0)
				if kp.distance_to(_bone_at("UpperArm." + h)) <= _reach(h) * 0.96:
					break
			return kp
		"knee":
			# Palm on the end of the thigh, fingers over the kneecap (owner: 10 cm lower than the first try,
			# which floated above the leg).
			# (and then 3 cm up again: it sank into the leg). A short arm: slides back along the thigh.
			# (owner's picker, 2026-12-13: 7 cm lower.) Per body: KNEE_FIX. A worker's arm doesn't
			# reach the knee (0.45 m arm, 0.59 m), so the hand ends on the thigh: the lift moves both.
			var lift := 0.0
			var fix: Vector3 = KNEE_FIX.get(int(person.get_meta("model", -1)), Vector3.ZERO)
			var on_knee := knee + Vector3(s * 0.005, -0.1 + lift, 0.17)
			# (the slide goes on up the thigh towards the hip: a hand target out of reach gets pulled up
			# towards the shoulder by _place_hand's clamp and floats above the leg)
			var back := hip.lerp(knee, 0.2) + Vector3(s * 0.02, 0.06 + lift, 0.0)
			for i in 21:
				var spot := on_knee.lerp(back, i / 20.0)
				if spot.distance_to(_bone_at("UpperArm." + h)) <= _reach(h) * 0.95:
					if _knee_dbg_once:
						_knee_dbg_once = false
						print("[acting] knee hand slid back ", i, "/20, reach ", _reach(h), " to knee ", on_knee.distance_to(_bone_at("UpperArm." + h)))
					return spot + fix + tune_knee
			if _knee_dbg_once:
				_knee_dbg_once = false
				print("[acting] knee hand out of reach: arm ", _reach(h), ", to the thigh spot ", back.distance_to(_bone_at("UpperArm." + h)), ", to the knee ", on_knee.distance_to(_bone_at("UpperArm." + h)))
			return back + fix + tune_knee
		"thigh":
			return hip.lerp(knee, 0.55) + Vector3(s * 0.02, 0.08, 0.0)
		"ring":   # the wrist an index finger's length from it
			var tap := 0.02 * maxf(0.0, sin(_t * 9.0)) if _act_key == "TALK2_5" else 0.0
			return _from("Head", "ring") - RING_REACH + Vector3(s * (0.008 + tap), 0.0, 0.0)
		# The Tourist's
		"cam", "snap", "camview", "camchest", "camout", "camup", "camr":
			return _cam_grip(h, what)[0]
		# The couple's
		"scroll":   # low in front of the chest, where two eyes fall on it
			return _from("Chest", "raise_" + h) + Vector3(-s * (0.09 if not _flat_bag() else 0.03), -0.14 + (0.12 if _flat_bag() else 0.0), 0.02)   # (clear of the bag on her lap)
		"stash":
			return _lap_xf * Vector3(s * 0.07, _lap_top + 0.05, 0.02) if _lap else hip + Vector3(s * 0.13, 0.09, 0.02)
		"cross":
			return _from("Chest", "cross_" + h)
		"thumbat":
			return _from("Chest", "raise_" + h) + Vector3(0.02 * sin(_t * 7.0) - side * 0.06, 0.09, 0.06)
		"pointat":
			return _from("Chest", "raise_" + h) + Vector3(-side * (0.06 + 0.02 * sin(_t * 8.0)), 0.04, 0.04)
		"hisarm":
			return _theirs("UpperArm." + ("L" if who == "pax2" else "R"), Vector3(0.0, -0.14, -0.11), _anchor(h, "talk"))
		"around":
			return _theirs("UpperArm." + ("R" if who == "pax" else "L"), Vector3(0.0, 0.07, 0.06), _anchor(h, "talk"))
		"between":
			return Vector3(-side * 0.44, hip.y + 0.11, lerpf(hip.z, knee.z, 0.35))
		"clap":     # apart, together once, then held there a moment
			var since := float(_hand.get("since_" + h, 1.0))
			var apart := 0.16 * smoothstep(0.0, 0.28, since) * (1.0 - smoothstep(0.34, 0.44, since))
			return _from("Chest", "self_" + h) + Vector3(s * (0.005 + apart), 0.06 if not _flat_bag() else 0.13, -0.14)   # (higher over the bag on her lap)
		"throw":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.12, 0.12, 0.02)
		"lapbag":
			if _flat_bag():
				var on: Array = (_lap as SwingBag).on_top(BAG_HAND.z, s * BAG_HAND.x)
				return _lap_xf * ((on[0] as Vector3) + (on[2] as Vector3) * (BAG_HAND.y - (0.008 if h == "R" else 0.0)))   # (the right one lay higher)
			return _lap_xf * Vector3(s * 0.05, _lap_top + 0.035, 0.03)
		"quote":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.05, 0.1 - 0.012 * _hook(), 0.0)
		"whee":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.04, 0.2 + 0.03 * sin(_t * 13.0), 0.03)
		# The Elder's
		"stick":
			var top := _stick_xf * Vector3(0.0, PaxProps.STICK_LONG, -ElderBody.HANDLE)
			return top + Vector3(s * STICK_GRIP.x, STICK_GRIP.y + (STICK_OVER if h == "R" else 0.0), STICK_GRIP.z - (STICK_TOP_ON if h == "R" else 0.0))
		"heart":
			if type == "ANDROID":   # (no stoop: higher and further out; her chest more)
				return _from("Chest", "self_" + h) + Vector3(s * 0.05, 0.12, -0.055 if int(person.get_meta("model", 0)) >= 6 else -0.012)
			return _from("Chest", "self_" + h) + Vector3(s * 0.05, 0.04, 0.03)
		"collar":
			return _from("Head", "collar_" + h) + Vector3(0.0, 0.008 * sin(_t * 8.0), 0.0)
		"hush":
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.06, -0.12, 0.0)
		"wag":
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.02, 0.1, 0.02)
		"headtap":   # the partition behind the driver's seat, ahead and towards the car's middle
			# (the glass partition stands between: the fingertips stop at it. GLASS_Z turned into person space)
			return Vector3(-0.22 * side, hip.y + 0.42, (GLASS_Z - person.position.z) / person.scale.x + 0.14)
		"kite":   # from the chest up and out towards their window
			return _from("Chest", "raise_" + h) + Vector3(0.0, -0.08, -0.04).lerp(Vector3(-s * 0.02, 0.32, -0.02), _kite()) \
				+ Vector3(0.03 * sin(_t * 4.0), 0.0, 0.0)
		"knees":   # leaning on them: the forearms over the knees, the hands clasped in front of them
			return Vector3(s * CLASP, knee.y + 0.13 + (0.022 if h == "R" else 0.0), knee.z - 0.1)
		"lap":     # clasped, lying on top of the thighs (not down between them)
			var on := hip.lerp(knee, 0.5)
			return Vector3(s * CLASP, on.y + 0.13 + (0.022 if h == "R" else 0.0), on.z)
		"purse":   # hands crossed on top of the lap prop: each wrist on its own side, fingers over to the
			# other, the right hand on top of the left
			var top := _lap_xf * Vector3(0.0, _lap_top + 0.02, 0.0)
			var up_r := PURSE_HANDS.y if h == "R" else 0.0
			var back := BAG_HANDS_BACK if _lap is SwingBag else 0.0   # (her bag stands: the hands lie along its top edge, its front in sight)
			if not _lap is SwingBag:
				return _lap_xf * Vector3(s * CLUTCH_HANDS.x, _lap_top + CLUTCH_HANDS.y + up_r, CLUTCH_HANDS.z)
			return top + Vector3(s * PURSE_HANDS.x, up_r, -PURSE_HANDS.z + back)
		"show":    # the top hand up in front of the chest, a little in (as "tip", 3 cm higher)
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.1, -0.03, 0.0)
		"glove":   # beyond the fingertip being pinched; moving to the next, it lifts off over the tips
			var k := int(_glove_u * 4.0)
			var p := _glove_u * 4.0 - float(k)
			var tip := _glove_tip(FINGERS[k])
			var sf := _show_dirs()
			var f := Vector3(-(sf[0] as Vector3).x, (sf[0] as Vector3).y, -(sf[0] as Vector3).z)
			var tug := 0.012 * sin(clampf((p - 0.3) / 0.45, 0.0, 1.0) * PI)   # a light pull up along the finger
			var hop := 0.025 * (1.0 - smoothstep(0.0, 0.25, p))                  # coming down from above onto the next tip
			# the left hand's own pinch point (between thumb and index tips) put on the tip, from above
			var off := _pinch_off if _pinch_off != Vector3.ZERO else Vector3(0.0, -GLOVE_PINCH, 0.0)
			var body_fix := Vector3(-GLOVE_MALE_LEFT, 0.0, 0.0) if int(person.get_meta("model", 0)) < 6 else Vector3.ZERO
			return tip - off + Vector3.UP * hop + f * tug + body_fix
		"tip":     # in front of the chest, a little in
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.12, -0.06, 0.02)
		"phone":   # below the chin, in front
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.14 - 0.1, 0.03, -0.05)   # (0.16 up: the phone hid the face; then 5 cm up from -0.02;
				# then 10 cm to her left, in front of the eyes: owner)
		"toolbox", "tap":
			return _bench_spot(Vector3(0.0, PaxProps.TOOLBOX_LID + 0.085, 0.04), hip + Vector3(s * 0.2, 0.05, -0.1))
		"talk":   # a relaxed talking hand: over the near end of the thigh, a little in, elbow folded
			return Vector3(hip.x - s * 0.05, hip.y + 0.2, lerpf(hip.z, knee.z, 0.3))
		"thumb":  # a thumbs up in front of the chest
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.04, -0.2, 0.08)
		"lid":
			# Palm flat on the near slope of the lid, towards its front end, the fingers reaching over the front
			# edge (any further forward and the arm can't reach: the box stands at the front of the seat).
			# On the lid's outer slope (owner: 10 cm further out than the near one), towards its front. A short
			# arm doesn't reach that far: the hand slides back along the lid, then in over the ridge, then onto
			# the near slope, until it does (else the hand hung in the air beside the box).
			var e := PaxProps.TOOLBOX_EAVE
			var r := PaxProps.TOOLBOX_RIDGE
			var fallback := hip + Vector3(s * 0.2, 0.1, -0.1)
			var shoulder := _bone_at("UpperArm." + h)
			var near_n := _lid_normal()
			var ridge := Vector3(0.0, r.y + 0.02, 0.0)
			var places := [   # [spot across the lid (x, y), clear of it along]
				[Vector3(-(e.x + r.x) * 0.5, (e.y + r.y) * 0.5, 0.0), near_n * Vector3(-1.0, 1.0, 1.0)],
				[ridge, Vector3.UP],
				[Vector3((e.x + r.x) * 0.5, (e.y + r.y) * 0.5, 0.0), near_n]]
			var spot := fallback
			_lid_ok[h] = true
			for place: Array in places:
				var z := -PaxProps.TOOLBOX_LONG * 0.5 + 0.12
				while z < PaxProps.TOOLBOX_LONG * 0.5 - 0.05:
					spot = _bench_spot((place[0] as Vector3) + Vector3(0.0, 0.0, z) + (place[1] as Vector3) * 0.03, fallback)
					if spot.distance_to(shoulder) <= _reach(h) * 0.95:
						# then 2 cm further forward (owner: the curled fingers sank into the lid)
						return _bench_spot((place[0] as Vector3) + Vector3(0.0, 0.0, z - 0.03) + (place[1] as Vector3) * 0.03, fallback) \
							+ (LID_FIX.get(int(person.get_meta("model", -1)), Vector3.ZERO) as Vector3) + tune_lid
					z += 0.02
			_lid_ok[h] = false   # can't reach the box: the hand rests on the thigh beside it
			return _anchor(h, "thigh")
		"case":   # flat on the top of the briefcase lying beside them (Car.CASE_SPOT): the spot nearest
			# the middle of its near half that the arm reaches
			var shoulder := _bone_at("UpperArm." + h)
			var fallback := hip + Vector3(s * 0.2, 0.05, -0.05)
			var spots: Array = []
			for iy in 11:
				for iz in 13:
					spots.append(Vector2(0.06 + iy * 0.022, -0.16 + iz * 0.026))   # (along the case's height, its length)
			var best := fallback
			var best_d := INF
			for sp: Vector2 in spots:
				var at := _bench_spot(Vector3(-PaxProps.BRIEFCASE_THICK * 0.5 - 0.045, sp.x, sp.y), fallback)
				var d := sp.distance_to(Vector2(0.22, -0.06))
				if d < best_d and at.distance_to(shoulder) <= _reach(h) * 0.95:
					best = at
					best_d = d
			return best
		"cup":   # on the thigh near the knee, the cup standing on it inside the hand
			return _anchor(h, "knee") + Vector3(s * 0.03, 0.06, 0.0) \
				+ (CUP_FIX.get(int(person.get_meta("model", -1)), Vector3.ZERO) as Vector3) + Vector3.UP * _cup_lift
		"chop":  # the cup hand up off the leg, short chops with the words of the call
			return _anchor(h, "cup") + Vector3(-s * 0.04, 0.12 + 0.05 * absf(sin(_t * 7.0)), -0.06)
		"sip":   # the cup's rim at the lips (the cup sits in front of the palm, inward of the wrist)
			# (first try: the cup stopped at the chest, ~15 cm short.) Placed by where the cup goes: the
			# wrist sits behind it along the hand (the owner turned the hand round the cup)
			# (owner: off the mouth to one side on both bodies, each its own way: fixed numbers per body
			# didn't hold, so the cup's real place is measured and the target nudged until it centres)
			return _wrist_for_cup(_from("Head", "mouth_" + h) + Vector3(-s * 0.03 + _sip_steer, 0.05, -0.045), _aim_dirs(h, "sip"))
		"drum":
			return _anchor(h, "case") + Vector3(0.0, 0.01, 0.0)
		"bag", "pat":   # the forearm lying along the middle line of the bag's top, the elbow on it towards the
			# back, the upper arm out from the body (owner; the hand on the near edge looked stiff): _bag_arm
			return _bag_arm(h, hip + Vector3(s * 0.2, 0.05, -0.05))[1]   # (a pat tips the wrist only: _aim_dirs)
		"brace":   # the other hand across the body onto the near side of the bag's top, beside the arm
			# lying along it (the spot nearest BRACE_AT that the arm reaches)
			var shoulder := _bone_at("UpperArm." + h)
			var best := _anchor(h, "pocket")
			var best_d := INF
			for ix in 9:
				for iz in 5:
					var sp := Vector2(-0.12 + ix * 0.03, 0.08 + iz * 0.025)   # (along the bag, across it towards them)
					var at := _bench_spot(Vector3(sp.x, PaxProps.bag_top(sp.y) + 0.07, sp.y), best)
					var d := sp.distance_to(BRACE_AT)
					if d < best_d and at.distance_to(shoulder) <= _reach(h) * 0.95:
						best = at
						best_d = d
			return best
		"over":   # the arm thrown over the bag: the wrist on the far half of its top
			return _bench_spot(Vector3(0.02, PaxProps.bag_top(0.0) + (0.075 if Models.size_of(person) < 1.0 else 0.11), 0.0), _anchor(h, "bag"))   # (his hand is bigger)
		"pocket":
			return _from("Chest", "pocket_" + h)
		"ear":   # fingers on the earpiece in the left ear; with hair over the ear the fingertips come in
			# just in front of it and sweep the hair back behind the ear first (owner)
			# Aimed at the earpiece itself: the fingertips on its top, the wrist a hand's length in front
			# (fingers point back: _aim_dirs "ear"). (Offsets from the head joint: 5 cm low, then too high.)
			# The wrist a straight hand's length back along the fingers from the earpiece's top, so the middle
			# fingertip lands on it at once (a fingertip correction after landing moved the arm on: owner).
			var at := _from("Head", "ear_" + h)
			var top := _bud_top()
			if top != Vector3.INF:
				var dirs := _aim_dirs(h, "ear", true)
				var f: Vector3 = dirs[0]
				f = Vector3(-f.x, f.y, -f.z)   # skeleton -> person space
				var palm: Vector3 = dirs[1]
				palm = Vector3(-palm.x, palm.y, -palm.z)
				at = top - f * _ear_reach.x - palm * _ear_reach.y
			if ear_arc >= 0.999:
				return at
			# a half circle from the case to here, bulging forward (the plane through both and "forward")
			var from := _anchor(h, "case")
			var d := at - from
			var fwd := Vector3.FORWARD - d.normalized() * d.normalized().dot(Vector3.FORWARD)
			var th := PI * ear_arc
			return from.lerp(at, 0.5) - d * 0.5 * cos(th) + fwd.normalized() * d.length() * 0.5 * EAR_BULGE * sin(th)
		# The VIP's
		"back":   # a hand to the lower back, beside the hip and a little behind it
			return Vector3(hip.x + s * 0.17, hip.y + 0.12, hip.z + 0.06)
		"seat":   # a finger along the seat beside the hip, sliding a little forward and back
			return Vector3(hip.x + s * 0.24, hip.y + 0.03, hip.z - 0.08 - 0.04 * sin(_t * 2.5))
		"watch": # in front of the chest, the wrist turned up to read it
			return _from("Chest", "watch_" + h)
		"grab":   # the back of the seat in front
			return Vector3(s * 0.12, hip.y + 0.38, knee.z - 0.25)
		"raise":   # a small raised hand
			return _from("Chest", "raise_" + h)
		"self":   # thumb at the chest
			return _from("Chest", "self_" + h)
		"eyes", "mouth", "brow", "cheek":
			return _from("Head", what + "_" + h)
		"neck":   # in front of the face -> round past the ear (a wide half circle) -> behind the neck,
			# then rubbing: small strokes up and down
			# (owner's frame notes: no stop at the throat; outside the shoulder, up past the ear, then back
			# and down onto the back of the head: a cubic curve whose middle points are only handles)
			var a := neck_arc
			var b := 1.0 - a
			var nape := _from("Head", "neck_" + h + str(neck_style))
			var at := _from("Head", "neckfront_" + h) * b * b * b + _from("Head", "neckup_" + h) * 3.0 * a * b * b \
				+ _from("Head", "neckside_" + h) * 3.0 * a * a * b + nape * a * a * a
			return at + Vector3(0.0, 0.015 * sin(_t * 8.0), 0.0) * smoothstep(0.85, 1.0, a)
		"salute":
			return _from("Head", "brow_" + h) + Vector3(s * 0.06, 0.03, -0.14)
		# The Exec's gestures (person space: -z forward, their right +x; s = out for this hand)
		"point":
			return _from("Chest", "raise_" + h) + Vector3(0.0, 0.12, -0.2)
		"pointleft":
			return _from("Chest", "raise_" + h) + Vector3(-0.18, 0.12, -0.18)
		"gun":
			return _from("Chest", "raise_" + h) + Vector3(-0.08, 0.06, -0.15)
		"finger", "stop":
			return _from("Chest", "raise_" + h) + Vector3(0.0, 0.12, 0.02)
		"offer":
			return _from("Chest", "raise_" + h) + Vector3(-0.08, -0.15, -0.06)
		"spread":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.15, -0.2 if h == "R" or type != "EXEC" else -0.1, 0.08 if h == "R" or type != "EXEC" else 0.0)   # (clear of the case)
		"cupout":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.12, -0.25, 0.05)
		# The Shady's
		"smooth":   # a flat palm in front of the chest, gliding level side to side
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.06 + 0.07 * sin(_t * 1.6), -0.12, -0.12)
		"jabdown":  # a finger jabbing down in front ("in the smog")
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.05, -0.02 - 0.05 * absf(sin(_t * 7.0)), -0.18)
		"cupaway":
			return _from("Chest", "raise_" + h) + Vector3(s * 0.15, 0.08, 0.06)
		"jab":   # the cup jabbed at the driver
			return _from("Chest", "raise_" + h) + Vector3(-s * 0.1, -0.1, -0.12 - 0.05 * maxf(0.0, sin(_t * 9.0)))
		"lapel":   # smoothing the jacket front: slow strokes down
			return _from("Chest", "self_" + h) + Vector3(s * 0.05, 0.03 - 0.05 * (0.5 + 0.5 * sin(_t * 5.0)), 0.0)
		"clutch":
			return _anchor(h, "case")
		"watchtap":
			return _from("Chest", "watch_" + h) + Vector3(0.0, 0.012 * maxf(0.0, sin(_t * 10.0)), 0.0)
		"wave":
			return _from("Chest", "raise_" + h) + Vector3(0.0, 0.05, -0.05)
		"sftap":   # the Streamer's free hand at the screen, a finger jabbing it
			var ph: Vector3 = _sf.get("phone", _eyes_at() + Vector3(0.08, -0.1, -0.4))
			var n: Vector3 = _sf.get("screen_n", Vector3.BACK)
			return ph + n * (0.06 + 0.025 * maxf(0.0, sin(_t * 9.0))) + Vector3(0.0, -0.1, 0.0)
	return hip.lerp(knee, 0.55) + Vector3(0.0, 0.08, 0.0)


## A point on the bench prop (its own space) in person space; `fallback` when there is none.
func _bench_spot(local: Vector3, fallback: Vector3) -> Vector3:
	var bench: Node3D = car.call("bench") if car and car.has_method("bench") else null
	if not bench or not bench.is_inside_tree() or not person.is_inside_tree():
		return fallback
	return person.global_transform.affine_inverse() * (bench.global_transform * local)


## The Shady's arm along the top of the sports bag: [elbow, wrist] (person space). The elbow sits on the
## bag's middle line one upper arm from the shoulder (in front of the nearest spot), the wrist one forearm
## further forward along it, the hand hanging over the bag's rounded front end (owner: "this looks nice";
## the elbow further back with the hand flat on the top was not it).
const BAG_REACH_F := 0.05   # m
func _bag_arm(h: String, fallback: Vector3) -> Array:
	var shoulder := _bone_at("UpperArm." + h)
	var upper := (_bone_at("LowerArm." + h) - shoulder).length()
	var fore := (_bone_at("Wrist." + h) - _bone_at("LowerArm." + h)).length()
	var y := PaxProps.BAG_SIZE.y + BAG_ARM
	var o := _bench_spot(Vector3(0.0, y, 0.0), Vector3.INF)
	if o == Vector3.INF:
		return [fallback, fallback]
	var fwd := (_bench_spot(Vector3(1.0, y, 0.0), fallback) - o).normalized()
	# The nearest spot on the line, then forward along it to one upper arm away (never so far forward that
	# the wrist runs off the bag's front end).
	var near := clampf(fwd.dot(shoulder - o), -0.25, 0.25)
	var gap := (o + fwd * near).distance_to(shoulder)
	var x := near + (sqrt(upper * upper - gap * gap) if upper > gap else 0.0)
	x = minf(x, PaxProps.BAG_SIZE.x * 0.5 - 0.06 - fore)
	var elbow := o + fwd * x
	_bag_elbow[h] = elbow
	# (a woman's arm, 8 % shorter, left the fingers in the bag's top: the hand further on, owner)
	var on := BAG_REACH_F / Models.size_of(person) if int(person.get_meta("model", 0)) >= 6 else 0.0
	return [elbow, elbow + fwd * (fore + on)]


## Spots that move with the head or chest: measured once in the bone's space from the rest pose.
func _measure() -> void:
	var head := _bone_at("Head")
	var chest := _bone_at("Chest")
	for h in ["L", "R"]:
		var s := -1.0 if h == "L" else 1.0
		var hx: Transform3D = _bone_xf("Head").affine_inverse()
		var cx: Transform3D = _bone_xf("Chest").affine_inverse()
		if h == "R":
			_local["lips"] = _lips()
			if not _cam_eyes.is_empty():
				_local["cam_eye"] = _cam_eyes[0]
		_local["eyes_" + h] = hx * (head + Vector3(s * 0.02, 0.0, -0.2))
		_local["mouth_" + h] = hx * (head + Vector3(s * 0.01, -0.06, -0.19))
		_local["brow_" + h] = hx * (head + Vector3(s * 0.05, 0.05, -0.18))
		# The side of the neck under the ear, a little back (owner: deeper behind the head looked wrong).
		for n: int in NECK_STYLES:
			var ns: Vector3 = (NECK_STYLES[n] as Array)[0]
			_local["neck_" + h + str(n)] = hx * (head + Vector3(s * ns.x, ns.y, ns.z))
		# The neck rub's way up, all in front of the body (owner's frame notes: the hand sank into the chest,
		# then the arm swung out wide like a wing): in front of the chest, handles up in front of the face
		# and above the ear (forearm upright), then back and down onto the back of the head.
		# (2nd pass: further out in front, and in front of the shoulder, not the face: it crossed the face)
		_local["neckfront_" + h] = hx * (head + Vector3(s * 0.16, -0.25, -0.34))
		_local["neckup_" + h] = hx * (head + Vector3(s * 0.2, -0.02, -0.3))
		_local["neckside_" + h] = hx * (head + Vector3(s * 0.15, 0.22, -0.05))
		_local["collar_" + h] = hx * (head + Vector3(s * 0.1, -0.19, -0.17))
		_local["cheek_" + h] = hx * (head + Vector3(s * 0.1, -0.06, -0.08))   # beside the jaw, in front
		# (the ear is about level with the head joint; at -0.06 the hand stopped at the jaw)
		# (then owner: 5 cm higher, the fingertips on top of the earpiece)
		_local["ear_" + h] = hx * (head + Vector3(s * 0.12, 0.05, -0.12))       # the wrist in front of the ear,
		if person.has_meta("ring_touch") and h == "L":   # (HeadRing.wear)
			var tsk := Models._skeleton(person)
			_local["ring"] = tsk.get_bone_global_rest(tsk.find_bone("Head")).affine_inverse() * (person.get_meta("ring_touch") as Vector3)
		if person.has_meta("ear_spot") and h == "L":   # the earpiece (PaxProps.wear_earpiece: left ear, rest model space)
			var sk := Models._skeleton(person)
			var hb := sk.find_bone("Head")
			_local["bud_" + h] = sk.get_bone_global_rest(hb).affine_inverse() * (person.get_meta("ear_spot") as Vector3)
		_local["earfront_" + h] = hx * (head + Vector3(s * 0.12, 0.05, -0.19))   # fingers back on it; first further forward
		_local["watch_" + h] = cx * (chest + Vector3(s * 0.04, 0.0, -0.27))   # (-0.12 down ended in the lap)
		_local["raise_" + h] = cx * (chest + Vector3(s * 0.18, 0.0, -0.3))
		_local["chest_axes"] = cx.basis.inverse()
		var cross: Array = (CROSS_M if int(person.get_meta("model", 0)) < 6 else CROSS_F)[h]
		_local["cross_" + h] = cx * (chest + (cross[0] as Vector3))
		_local["crosselbow_" + h] = cx * (chest + (cross[1] as Vector3))
		_local["crossfingers_" + h] = cx.basis * (cross[2] as Vector3).normalized()
		_local["crosspalm_" + h] = cx.basis * (cross[3] as Vector3).normalized()
		_local["self_" + h] = cx * (chest + Vector3(s * 0.04, -0.06, -0.2))
		_local["pocket_" + h] = cx * (chest + Vector3(s * 0.12, -0.24, -0.14))   # the wrist at the hoodie pocket's side opening, the fingers inside the hoodie (s * 0.11, -0.12 forward: the arm hung at the side; -0.18: the hand lay on the belly)


## The chest bone's own axes as person axes (as _measure saw them): chest space x this = upright person directions.
func cross_axes() -> Basis:
	return _local.get("chest_axes", Basis.IDENTITY)


## The middle of the lips (head bone space): under the head mesh's foremost point, the nose.
func _lips() -> Vector3:
	var sk := Models._skeleton(person)
	var mesh := PaxProps.head_mesh(sk)
	var rest := sk.get_bone_global_rest(int(_bone.Head))
	var nose := rest.origin + Vector3(0.0, 0.02, 0.13)
	if mesh:
		var hx := Hoodie._head_xf(sk, mesh)
		nose.z = -INF
		for s in mesh.mesh.get_surface_count():
			var m := mesh.mesh.surface_get_material(s)
			if not m or not m.resource_name.begins_with("Skin"):   # (not the fringe)
				continue
			for raw: Vector3 in (mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var v := hx * raw
				if absf(v.x - rest.origin.x) < 0.02 and v.y > rest.origin.y - 0.05 and v.y < rest.origin.y + 0.1 and v.z > nose.z:
					nose = v
	return rest.affine_inverse() * (nose + Vector3(0.0, -0.035, -0.02))


## Which way the upper body points, hips to neck (person space, no sideways part).
func _spine() -> Vector3:
	var d := _bone_xf("Head").origin - _bone_xf("Hips").origin
	return Vector3(0.0, d.y, d.z).normalized() if d.length() > 0.01 else Vector3.UP


func _from(bone: String, spot: String) -> Vector3:
	return _bone_xf(bone) * (_local.get(spot, Vector3.ZERO) as Vector3)


func _bone_xf(bone: String) -> Transform3D:
	var bones: Array = person.get_meta("bones", [])
	var b := int(_bone.get(bone, -1))
	return bones[b] if b >= 0 and b < bones.size() else Transform3D.IDENTITY


## The lap prop standing on the middle of both thighs, its bottom on their tops, its long side across.
func _place_lap() -> void:
	_lap_xf = lap_spot(person)
	if _lap is SwingBag and (_lap as SwingBag).flat:
		_lap_xf = _lap_xf.translated_local(Vector3(0.0, 0.0, -SwingBag.FLAT_FORWARD))
	_lap.transform = _lap_xf


## The thumb on the phone: two or three strokes, then they read (0 = up, 1 = down).
func _swipe() -> float:
	var t := fmod(_t + (0.0 if who == "pax" else 1.7), 4.2)
	return maxf(0.0, sin(t * 5.2)) if t < 1.9 else 0.0


## Air quotes: 0 = the two fingers straight, 1 = hooked. Once (two quick hooks), then the hands rest (QUOTE_TIME).
func _hook() -> float:
	var beat := float(_hand.get("since_L", 0.0))
	return smoothstep(0.0, 1.0, maxf(0.0, sin((beat - 0.35) * TAU / 0.46))) if beat > 0.35 and beat < 1.27 else 0.0


## The Tourist's camera for what the left hand does with it (person space, the lens along -Z).
func _cam_pose(what: String) -> Transform3D:
	var hip := _bone_at("UpperLeg.L")
	var knee := _bone_at("LowerLeg.L")
	var eye := _from("Head", "cam_eye")
	match what:
		"snap":     # at the eye, pointing where the head does
			var hb := _bone_xf("Head").basis
			var f := (hb * (_cam_eyes[1] as Vector3)).normalized()
			return Transform3D(Basis.looking_at(f, (hb * (_cam_eyes[2] as Vector3)).normalized()), eye + f * (Tourist.CAM_BACK + 0.012) - (hb * (_cam_eyes[2] as Vector3)).normalized() * Tourist.CAM_EYE)
		"camview":  # in front of the chest, the screen to the eyes
			var at := _from("Chest", "raise_L") + Vector3(0.15, 0.0, 0.04)
			return Transform3D(Basis.looking_at(at - eye, Vector3.UP), at)
		"camchest": # held against the chest
			return Transform3D(Basis(Vector3.RIGHT, -0.1), _from("Chest", "raise_L") + Vector3(0.17, -0.06, 0.09))
		"camout":
			return Transform3D(Basis(Vector3.UP, 0.5), _from("Chest", "raise_L") + Vector3(-0.03, -0.04, 0.0))
		"camup":
			return Transform3D(Basis(Vector3.RIGHT, 0.25), _from("Chest", "raise_L") + Vector3(-0.1, 0.17 + 0.03 * sin(_t * 13.0 + 1.0), 0.03))
	# in the hand lying on the left thigh
	var d := (knee - hip).normalized()
	var b := Basis.looking_at((d + Vector3(0.25, 0.0, 0.0)).normalized(), Vector3.UP)
	return Transform3D(b, hip.lerp(knee, 0.42) + Vector3(0.05, 0.0, 0.0) + b.y * (LAP_THIGH + CAM_HAND + Tourist.CAM_LOW))


const CAM_HAND := 0.035    # m: the hand under it
const CAM_HELD := ["cam", "snap", "camview", "camchest", "camout", "camup"]   # what the left hand does with it
const CAM_TAKE := 0.035    # m (and ...
const CAM_TAKE_T := 0.5    # ... s at the latest) from the hanging camera: the hand has it
## Hand `h` on the camera: [wrist, fingers, palm] (person space). "camr" = the right hand joining the left.
func _cam_grip(h: String, what: String) -> Array:
	var how := _stance_l if what == "camr" else what
	if not how in CAM_HELD:
		how = "camchest"
	var to := _cam_pose(how)
	if not _cam_has:   # first to where it hangs
		to = person.global_transform.affine_inverse() * _camera.global_transform
	return Tourist.grip(person, h, to.orthonormalized())


## Who holds the camera and the fingers round it (each step, once the hands are placed).
func _cam_hands(delta: float) -> void:
	var wants := _stance_l in CAM_HELD
	if not wants:
		_cam_has = false
		_cam_reach = 0.0
	elif not _cam_has:
		_cam_reach += delta
		_cam_has = (_hand.L as Vector3).distance_to(_anchor("L", _stance_l)) < CAM_TAKE or _cam_reach > CAM_TAKE_T
	for h: String in ["L", "R"]:
		var on := (wants if h == "L" else _stance_r == "camr")
		var near := 0.0
		if on:
			near = 1.0 if h == "L" and _cam_has else 1.0 - smoothstep(0.03, 0.14, (_hand[h] as Vector3).distance_to(_anchor(h, _stance_l if h == "L" else "camr")))
		var k := "cam_" + h
		_hand[k] = lerpf(float(_hand.get(k, near)), near, 1.0 - exp(-delta * 12.0))
		Tourist.close(_aim, person, h, _hand[k])


## The camera in the left hand as drawn; null = it hangs on its strap (Tourist.Sling).
func _cam_in_hand() -> Variant:
	if not _cam_has or _arm_at.is_empty() or (person.get_meta("neutral_globals", []) as Array).is_empty():
		return null
	return Tourist.in_hand(person, "L", ((_arm_at.L as Array)[0] as BoneAttachment3D).global_transform)


## Takes the photo when the camera is there.
func _place_cam() -> void:
	var dt := get_physics_process_delta_time()
	_camera.hold_lit = _stance_l == "camview" and _cam_has
	var ps := person.global_basis.get_scale().x
	var there := _stance_l == "snap" and _cam_has \
		and (person.global_transform * _cam_pose("snap").origin).distance_to(_camera.global_position) < 0.035 * ps
	_cam_still = _cam_still + dt if there and _cam_want else 0.0
	if not _cam_want:
		_cam_done = false
	elif _cam_still > 0.35 and not _cam_done:
		_cam_done = true
		_camera.flash()


## Where a lap prop stands on a posed Models.person (person space, from its "bones" meta): on the middle of
## both thighs, its bottom on their tops, its long side across, -z towards the knees. Also for the cut-ins.
static func lap_spot(p: Node3D) -> Transform3D:
	var bones: Array = p.get_meta("bones", [])
	var sk := Models._skeleton(p)
	if bones.is_empty() or not sk:   # (not posed yet, e.g. walking to the stairs: a plain frame at hip height)
		return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, -0.2))
	var at := func(bone: String) -> Vector3:
		var b := sk.find_bone(bone) if sk else -1
		return (bones[b] as Transform3D).origin if b >= 0 and b < bones.size() else Vector3.ZERO
	var hl: Vector3 = at.call("UpperLeg.L")
	var hr: Vector3 = at.call("UpperLeg.R")
	var kl: Vector3 = at.call("LowerLeg.L")
	var kr: Vector3 = at.call("LowerLeg.R")
	var fwd := ((kl + kr) - (hl + hr)).normalized()   # along the thighs, towards the knees
	var bz := -fwd
	var by := bz.cross(Vector3.RIGHT).normalized()
	var bx := by.cross(bz).normalized()
	var mid := (hl.lerp(kl, LAP_ALONG) + hr.lerp(kr, LAP_ALONG)) * 0.5
	return Transform3D(Basis(bx, by, bz), mid + by * (LAP_THIGH + float(LAP_LIFT.get(int(p.get_meta("model", 0)), 0.0))))


## Where the Elder's stick stands on a seated Models.person (person space): its tip on the floor between and
## a little ahead of the feet, upright, tipped back towards them; `lean` 1 = let go, against the left thigh.
static func stick_spot(p: Node3D, lean := 0.0) -> Transform3D:
	var bones: Array = p.get_meta("bones", [])
	var sk := Models._skeleton(p)
	if bones.is_empty() or not sk:
		return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.3))
	var at := func(bone: String) -> Vector3:
		return (bones[sk.find_bone(bone)] as Transform3D).origin
	var feet: Vector3 = ((at.call("Foot.L") as Vector3) + (at.call("Foot.R") as Vector3)) * 0.5
	# The crook lies sideways, its middle over the line between the knees (owner), the shaft that much to the right.
	var cut: Array = p.get_meta("leg_cut", [0.0, 0.0])   # (their short legs don't reach the cab floor, the stick does)
	var tip := Vector3(ElderBody.HANDLE, feet.y + STICK_FLOOR - float(cut[1]), feet.z - 0.145)   # (clear of the knees' fronts, measured)
	# Let go of, it comes to rest in the corner between the left thigh's inner side and the front edge of the seat
	# (owner): sideways first, then back in between the thighs.
	var thigh := STICK_THIGH_F if int(p.get_meta("model", 0)) >= 6 else STICK_THIGH_M
	var to := STICK_CORNER / (0.72 * Models.size_of(p)) - tip   # (Car.PASSENGER_SCALE)
	var side_k := smoothstep(0.0, 0.65, lean)
	var back_k := smoothstep(0.35, 1.0, lean)
	var up := Vector3((thigh - tip.x) * side_k, to.y, to.z * back_k).normalized()
	var bx := up.cross(Vector3.RIGHT).normalized()
	# (the crook swings round towards the belly as it goes: pointing left it looped over the hand on the knee)
	return Transform3D(Basis(bx, up, bx.cross(up)).rotated(up, STICK_TWIST * back_k), tip)


## 0..1: how far the kite is up (over the rest of the line after its gesture starts).
func _kite() -> float:
	return smoothstep(0.5, 0.92, RideTalk.now_t / maxf(RideTalk.now_len, 0.1)) if not RideTalk.now.is_empty() else 1.0


## 1 while the line about the knees goes on (then the hands rest there).
func _patting() -> float:
	if pinned.has("patting"):
		return float(pinned.patting)
	return 1.0 if not RideTalk.now.is_empty() and RideTalk.now_t < RideTalk.now_len * 0.85 else 0.0


func _bone_at(bone: String) -> Vector3:
	return _bone_xf(bone).origin


func _set_eyes(shut: bool) -> void:
	if shut == _shut:
		return
	_shut = shut
	for l: Array in _lids:
		(l[0] as MeshInstance3D).set_surface_override_material(int(l[1]), l[2] if shut else l[3])


func _on_bump(strength: float) -> void:
	_bump = 0.0
	if strength > 0.15 and type != "ANDROID":
		_jerk = 1.0
	_idle = ""   # wakes up with a start (_jerk)
	_next_idle = _rng.randf_range(IDLE_GAP.x, IDLE_GAP.y)
	if asleep:
		_awake_for = WAKE_TIME


func _process(delta: float) -> void:
	_bump += delta
	if _ear:   # a short double blink every few seconds; steady on a call
		_blink -= delta
		if _blink < -0.5:
			_blink = _rng.randf_range(3.0, 6.0)
		var lit := on_call or (_blink < 0.0 and (_blink > -0.1 or (_blink < -0.25 and _blink > -0.35)))
		_ear.emission_energy_multiplier = 4.0 if lit else 0.0
	_awake_for = maxf(0.0, _awake_for - delta)


## The Exec's cup (right hand) and wristwatch (left): they follow the hands once the arm IK has placed them.
func _give_cup(sk: Skeleton3D) -> void:
	_give_arms(sk)
	_cup = PaxProps.coffee_cup()
	for mi: MeshInstance3D in _cup.find_children("*", "MeshInstance3D", true, false):
		mi.layers = 1 | CarFx.LAYER_PASSENGER
	person.add_child(_cup)


## Wrist, forearm and middle finger attachments on both hands (props placed after the arm IK: _place_cup).
func _give_arms(sk: Skeleton3D) -> void:
	if not _arm_at.is_empty():
		return
	for h in ["L", "R"]:
		var ats: Array = []
		for nm in ["Wrist.", "LowerArm.", "Middle1."]:
			var at := BoneAttachment3D.new()
			at.bone_name = nm + h
			sk.add_child(at)
			ats.append(at)
		_arm_at[h] = ats
	sk.skeleton_updated.connect(_place_cup)


## The palm's direction in hand `h`'s wrist bone space (from the neutral pose, as _aim_basis reads it).
func _palm_local(h: String) -> Vector3:
	if _palm_l.has(h):
		return _palm_l[h]
	var neutral: Array = person.get_meta("neutral_globals", [])   # (recorded by the first Models.pose)
	var sk := Models._skeleton(person)
	var wrist := sk.find_bone("Wrist." + h)
	var mb := sk.find_bone("Middle1." + h)
	if wrist < 0 or mb < 0 or wrist >= neutral.size() or mb >= neutral.size():
		return Vector3.ZERO
	var n: Basis = (neutral[wrist] as Transform3D).basis.orthonormalized()
	var p_l := n.inverse() * -(neutral[mb] as Transform3D).basis.z.normalized()
	_palm_l[h] = (p_l - Vector3.UP * p_l.dot(Vector3.UP)).normalized()
	return _palm_l[h]


## The cup upright in the right hand (its middle in front of the palm, between the wrist and the
## knuckles; tipped back towards the face by cup_tilt), the watch round the left wrist, face on its back.
func _place_cup() -> void:
	if _arm_at.is_empty():
		return
	if _phone:
		_place_phone()
	if _camera:
		_place_cam()
	if _selfie and _sf.has("wb_" + SELFIE_HAND):
		SelfieHold.place(person, SELFIE_HAND, _selfie, float(_sf.get("twist_" + SELFIE_HAND, 0.0)))
	if _stance_l == "glove" or _stance_r == "show":   # the glove idle: where the tips really are (after the IK)
		var skg := Models._skeleton(person)
		var inv := person.global_transform.affine_inverse()
		var at := func(bn: String) -> Vector3:
			var bi := skg.find_bone(bn)
			return inv * (skg.global_transform * skg.get_bone_global_pose(bi).origin) if bi >= 0 else Vector3.INF
		# Finger*4 is the last joint, not the tip: the tip is a last segment further on (owner: the pinch
		# touched the middle of the finger)
		var tip_of := func(bn: String) -> Vector3:
			var p4: Vector3 = at.call(bn.left(-2) + "4" + bn.right(2))
			var p3: Vector3 = at.call(bn.left(-2) + "3" + bn.right(2))
			return p4 + (p4 - p3) * GLOVE_TIP_SEG if p4 != Vector3.INF and p3 != Vector3.INF else Vector3.INF
		for f: String in FINGERS:
			var p: Vector3 = tip_of.call(f + ".R")
			if p != Vector3.INF:
				_tips_r[f] = p
		var wl: Vector3 = at.call("Wrist.L")
		var il: Vector3 = tip_of.call("Index.L")
		var t3: Vector3 = at.call("Thumb3.L")   # (no Thumb4: the tip is a last segment's length on)
		var t2: Vector3 = at.call("Thumb2.L")
		var tl := t3 + (t3 - t2) * 0.8 if t3 != Vector3.INF and t2 != Vector3.INF else Vector3.INF
		if wl != Vector3.INF and il != Vector3.INF and tl != Vector3.INF:
			_pinch_off = (il + tl) * 0.5 - wl
	if not _cup:
		return
	var ps := person.global_basis.get_scale().x
	var pr := _palm_local("R")
	var pl := _palm_local("L")
	if pr == Vector3.ZERO or pl == Vector3.ZERO:
		return
	var r: Array = _arm_at.R
	var w := r[0] as BoneAttachment3D
	var m := r[2] as BoneAttachment3D
	var palm := (w.global_basis * pr).normalized()
	var b := person.global_basis * Basis(Vector3.RIGHT, cup_tilt)
	var out := (m.global_position - w.global_position).normalized()
	var off := _cup_off()
	var mid := w.global_position.lerp(m.global_position, 0.6) + (palm * off.x + out * off.y) * ps
	_cup.global_transform = Transform3D(b, mid - b.y.normalized() * PaxProps.CUP_H * 0.45 * ps)
	_cup_mid = person.global_transform.affine_inverse() * mid
	if _stance_l == "ear":   # the call hand's reach as drawn (see _ear_reach)
		var dirs := _aim_dirs("L", "ear")   # the hand's directions now (the same frame as the measure)
		var fd: Vector3 = dirs[0]
		var pd: Vector3 = dirs[1]
		var inv := person.global_transform.affine_inverse()
		var sk := Models._skeleton(person)
		var g := sk.global_transform
		var m3 := g * sk.get_bone_global_pose(sk.find_bone("Middle3.L")).origin
		var m4 := g * sk.get_bone_global_pose(sk.find_bone("Middle4.L")).origin
		var wl := (_arm_at.L as Array)[0] as BoneAttachment3D
		var v := inv * (m4 + (m4 - m3) * 0.9) - inv * wl.global_position
		var got := Vector2(v.dot(Vector3(-fd.x, fd.y, -fd.z).normalized()), v.dot(Vector3(-pd.x, pd.y, -pd.z).normalized()))
		if float(_hand.get("aim_L", 0.0)) > 0.95:
			_ear_reach = _ear_reach.lerp(got, 0.2)
	if _watch:
		var l: Array = _arm_at.L
		var lw := (l[0] as BoneAttachment3D).global_position
		var along := ((l[1] as BoneAttachment3D).global_position - lw).normalized()   # up the forearm
		var back := -((l[0] as BoneAttachment3D).global_basis * pl).normalized()
		# reading it: the face turned up to the eyes (the hand hangs from the wrist then, so its back
		# doesn't say where the forearm's top is)
		_watch_read = lerpf(_watch_read, 1.0 if _stance_l == "watch" else 0.0, 0.15)
		var eyes := person.global_transform * _bone_at("Head") - lw
		back = back.lerp(eyes.normalized(), _watch_read)
		back = (back - along * along.dot(back)).normalized()
		var wb := Basis(along.cross(back), along, back).scaled(Vector3.ONE * ps)
		_watch.global_transform = Transform3D(wb, lw + along * float(PaxProps.WATCH_UP_BY.get(int(person.get_meta("model", -1)), PaxProps.WATCH_UP)) * ps)


## Where the wrist goes for the cup's middle to be at `cup` (person space) with the hand aimed
## [fingers, palm] (skeleton space): the cup sits in front of the palm, 60 % of the way to the knuckles
## (_place_cup).
func _wrist_for_cup(cup: Vector3, dirs: Array) -> Vector3:
	var f: Vector3 = (dirs[0] as Vector3).normalized()
	var palm: Vector3 = dirs[1]
	palm = (palm - f * f.dot(palm)).normalized()
	f = Vector3(-f.x, f.y, -f.z)        # skeleton -> person space (turned round)
	palm = Vector3(-palm.x, palm.y, -palm.z)
	var off := _cup_off()
	return cup - f * (0.05 + off.y) - palm * off.x


## The cup from the middle of the palm: [out from it, along the fingers] m, the grip the owner set for the stairs.
## The cup on the lap: its bottom exactly on the thigh, whatever the body and the seat (owner 2026-12-24: it stood inside the
## man's leg once the seats were lowered). Measured where the cup really is (_place_cup), the hand moved until it fits.
var _cup_lift := 0.0
func _cup_rest(delta: float) -> void:
	if _stance_r != "cup" or _cup_mid == Vector3.ZERO or not _room or _room.body.is_empty():
		return
	var low := _cup_mid - Vector3.UP * PaxProps.CUP_H * 0.45
	var top := -INF
	for h: String in ["L", "R"]:
		var hip := _bone_at("UpperLeg." + h)
		var knee := _bone_at("LowerLeg." + h)
		for dz: float in [-PaxProps.CUP_R * 0.8, 0.0, PaxProps.CUP_R * 0.8]:   # (the leg slopes under it: the highest of it)
			var t := clampf((low.z + dz - hip.z) / minf(knee.z - hip.z, -0.05), 0.0, 1.0)
			var row := ArmRoom._row(_room.body["thigh" + h], t)
			var mid := hip.lerp(knee, t)
			var out := maxf(absf(low.x - mid.x) - PaxProps.CUP_R * 0.6, 0.0) / maxf(row.y, 0.03)
			if out < 1.0:
				top = maxf(top, mid.y + row.x * sqrt(1.0 - out * out))
	if top > -INF:
		_cup_gap = low.y - top
		_cup_lift = clampf(_cup_lift - _cup_gap * minf(1.0, delta * 5.0), -0.12, 0.25)


var _cup_gap := 0.0   # m between the thigh and the cup's bottom just now (- = inside)


func _cup_off() -> Vector2:
	var cuts: GDScript = load("res://scripts/cutscenes.gd")   # (not a class: found when asked for)
	var c: Array = cuts.get_script_constant_map().CUP_GRIP["f" if Models.is_female(int(person.get_meta("model", 0))) else "m"].cup
	return Vector2(float(c[0]), float(c[1])) / 100.0


## ... and its fingers round the cup (the index stood off it, owner).
func _cup_fingers() -> void:
	var sk := Models._skeleton(person)
	var base := Models.neutral(person)
	if _cup_turns.is_empty():
		_cup_turns = load("res://scripts/cutscenes.gd").call("_cup_hold", Models.is_female(int(person.get_meta("model", 0))))
	var g := _cup_turns
	for bone: String in g:
		if bone.begins_with("Wrist") or bone.contains("Arm"):
			continue
		var b := sk.find_bone(bone)
		if b >= 0:
			_aim.curls[b] = [(base[b] as Transform3D).basis.get_rotation_quaternion() * (g[bone] as Basis).get_rotation_quaternion(), 1.0]


## Hand `h`'s middle fingertip in the head's rest space (where PaxProps.hair_tuck measures the hair), or
## a point far away when unknown.
func _fingertip_rest(h: String) -> Vector3:
	var far := Vector3(0.0, 99.0, 0.0)
	if not _arm_at.has(h):
		return far
	var sk := Models._skeleton(person)
	var head_at := sk.get_node_or_null("Earpiece") as BoneAttachment3D
	var hb := sk.find_bone("Head")
	if not head_at or hb < 0:
		return far
	var a: Array = _arm_at[h]
	var w := (a[0] as BoneAttachment3D).global_position
	var m := (a[2] as BoneAttachment3D).global_position
	var tip := m + (m - w).normalized() * 0.055 * person.global_basis.get_scale().x
	return sk.get_bone_global_rest(hb) * (head_at.global_transform.affine_inverse() * tip)


## The top of the earpiece's body (person space), with a finger's half thickness on it; INF if none.
func _bud_top() -> Vector3:
	var sk := Models._skeleton(person)
	var at := sk.get_node_or_null("Earpiece")
	if not at or at.get_child_count() == 0 or at.get_child(0).get_child_count() == 0:
		return Vector3.INF
	var body := at.get_child(0).get_child(0) as Node3D
	var top := body.global_transform * Vector3(0.0, 0.03, 0.0)
	var inv := person.global_transform.affine_inverse()
	return inv * top + Vector3(-0.05, 0.008, 0.0)   # (owner: 5 cm out, the hand over the earpiece, not under it)


const SF_LIFT := 0.13   # the low stick poses this much higher (person space; owner: 10 cm, the hand sank into the hip)
## The Streamer's eyes (person space), roughly: the screen is aimed at them.
func _eyes_at() -> Vector3:
	return _bone_at("Head") + Vector3(0.0, 0.0, -0.1)   # (+0.09 up put the phone at the top of the head: photos)


## A stick stance ("sf..."): where the phone goes and where its screen faces; from that (SelfieHold) the stick's turn,
## the wrist's turn with the owner's grip, where the wrist goes and where the elbow goes. Eased here (the phone and the
## stick's turn), so hand, wrist and elbow always agree. Returns the wrist's spot (person space).
func _sf_spot(h: String, what: String, delta: float) -> Vector3:
	var s := -1.0 if h == "L" else 1.0
	var eyes := _eyes_at()
	var drv := eyes + Vector3(-0.75 if side > 0.0 else 0.3, -0.05, -1.0)   # the driver's head, about
	var to_drv := (drv - eyes).normalized()
	var phone := eyes + Vector3(0.15 * s, -0.03, -0.42)
	var from := Vector3(0.03 * s, -0.4, 0.06)   # the hand from the phone: the stick's lean
	var screen := eyes
	match what:
		"sfread":     # close, low, to read (owner: 10 cm higher, the hand sank into the hip)
			phone = eyes + Vector3(0.12 * s, -0.17 + SF_LIFT, -0.3)
			from = Vector3(0.02 * s, -0.36, 0.12)
		"sfdriver":   # filming the driver (the back camera at them, the screen still at the Streamer)
			phone = eyes + to_drv * 0.46 + Vector3(0.0, 0.04, 0.0)
			from = Vector3(0.08 * s, -0.38, 0.08)
		"sfshow":     # the screen turned to the driver
			phone = eyes + to_drv * 0.42
			from = Vector3(0.08 * s, -0.38, 0.1)
			screen = drv
		"sfwindow":   # filming out of their window
			phone = eyes + Vector3(0.34 * s, -0.05 + SF_LIFT, -0.2)
			from = Vector3(-0.06 * s, -0.38, 0.08)
		"sfwind":     # out of the windscreen past the driver
			phone = eyes + Vector3(-0.12 if side > 0.0 else 0.05, 0.07, -0.5)
		"sfup":       # up in the air
			phone = eyes + Vector3(0.16 * s, 0.32, -0.22)
			from = Vector3(0.02 * s, -0.4, 0.04)
		"sfgroup", "sfrough":   # a selfie with the driver ("going viral"): the hand out on its own side of the body, the
			# stick leaning in across to the other side, the phone up in front (owner); the rough moments the same
			phone = eyes + Vector3(-0.04 * s, 0.15, -0.44)
			from = Vector3(0.22 * s, -0.38, 0.1)
			# (the screen straight at the eyes: aimed partly at the driver the stick turned 3/4 in the hand, owner)
		"sflap":      # down on the thigh, screen down: off
			phone = eyes + Vector3(0.12 * s, -0.55 + SF_LIFT, -0.44)   # (the hand further back went into the seat: owner's list)
			from = Vector3(0.0, -0.02, 0.24)
			screen = phone + Vector3(0.0, -1.0, -0.15)
	phone += Vector3(sin(_t * 17.0), sin(_t * 13.0 + 1.0), 0.5 * sin(_t * 11.0 + 2.0)) * 0.03 * _sf_wiggle
	# The hand holds the stick as with the screen at the eyes; turned any other way the stick spins round its own
	# length in the fingers, the wrist stays (owner: the wrist broke inwards when the phone turned to the driver).
	var b0 := SelfieHold.stick_basis(phone, eyes, phone + from)
	var want := SelfieHold.stick_basis(phone, screen, phone + from)
	var twist_to := b0.z.signed_angle_to(want.z, b0.y)
	var q_to := b0.get_rotation_quaternion()
	var k := 1.0 - exp(-delta * 6.0)
	var q: Quaternion = (_sf.get("q_" + h, q_to) as Quaternion).slerp(q_to, k)
	var p: Vector3 = (_sf.get("p_" + h, phone) as Vector3).lerp(phone, k)
	var twist := lerp_angle(float(_sf.get("twist_" + h, twist_to)), twist_to, k)
	_sf["q_" + h] = q
	_sf["p_" + h] = p
	_sf["twist_" + h] = twist
	_sf.phone = p
	_sf.screen_n = Basis(q).rotated(Basis(q).y, twist).z
	var wb := SelfieHold.wrist_basis(person, h, Basis(q))
	_sf["wb_" + h] = wb
	var wrist := SelfieHold.wrist_spot(person, h, wb, p)
	var fore := (_bone_at("Wrist." + h) - _bone_at("LowerArm." + h)).length()
	var elbow := wrist - SelfieHold.along(person, wb) * fore
	# The elbow half where the forearm lines up with the hand, half out to the side and down (owner: room for the arm;
	# the rest of the forearm's turn is the wrist's).
	_sf["pole_" + h] = ((elbow - _bone_at("UpperArm." + h)) * 2.0).lerp(SelfieHold.ELBOW * Vector3(s, 1.0, 1.0), SelfieHold.ELBOW_OUT)
	return wrist
