# Hands, gestures and props

Part of the `character-acting` skill (rig facts and the owner's way of working are in SKILL.md). Mostly
`scripts/pax_acting.gd`.

## Where the numbers live (pax_acting.gd)

- `_anchor(h, what)`: where the wrist goes (person space). `_aim_dirs(h, what)`: [fingers, palm] in
  skeleton space (turn, tip). `HAND_SHAPES`: curl per pose; `LID_FINGERS`: uneven curl per finger.
- Per body: `KNEE_FIX`, `LID_FIX` (person-space metres, -z forward), `LID_POLE` (elbow pole, x = out).
- Prop placement: `Car.BENCH_SPOT`; toolbox lid geometry `PaxProps.TOOLBOX_EAVE/RIDGE`.

## Reach and elbows

- **Out of reach = floating hand.** `_place_hand` pulls a target beyond 0.97 x arm length towards the
  shoulder, so the hand hangs in the air and lowering the target does nothing. Anchors therefore search
  for a reachable spot (`knee` slides along the thigh, `lid` tries outer slope -> ridge -> near slope).
  The `[acting] knee hand slid back N/20` line says how far it had to slide. When an offset "doesn't
  take", check reach first.
- **A pole only sets a direction.** The elbow can only swing round the shoulder-wrist line; moving the
  pole a few cm barely turns it, and "elbow backwards" along that line is impossible. To move an elbow
  along the arm, move the hand (`LID_FIX`); to swing it out/down, change the pole (`LID_POLE`).
- **Elbow poles differ per gesture:** hand over the mouth = down in front; wiping = out to the side and down; a finger at the
  lips = out and slightly forward. One shared pole gave wings on the women or a forearm inside the men.
- **Limbs like a rag doll's** (owner) came from mixing a swinging pose with an arm IK by its influence: each bone is blended on
  its own, the elbow flips, the wrist folds back (153 degrees once). What works (`TipsyBody._move_arm`): ONE wrist position
  from the shoulder, always (hanging, on its way, holding), then the elbow from a fixed rule, then both bones set from the
  neutral pose with the elbow's plane, so nothing twists. No IK influence anywhere.
- **The elbow's side is a function of the arm's direction** (`TipsyBody.elbow_side`): down in front, back when it hangs, forwards
  when it's up, turned along from one middle direction, so it changes smoothly everywhere an arm can go. A fixed pole spins
  the elbow when the arm swings past it; limiting the turn speed only slows the spin down.
- **Hands travel round the shoulder, not in a straight line** (`_round`): a straight line can pass a few cm from the shoulder and
  whips the arm round at 1000+ deg/s. Never fold an arm under ~0.36 of its length; give a reach 0.4 s or more.
- **The wrist bends 50 degrees at most** (`BEND`): point the hand where the grip wants it, as far as the forearm allows.

## A hand travelling (the Worker's neck rub, the Exec's call)

- **Check where the target really is before changing the elbow.** Four neck-rub poses in a row had the
  elbow swing back whatever the pole said: the hand target sat 12 cm under the head joint (top of the
  back, behind the shoulder), so no elbow could be forward. Print target, pole and shoulder in person
  space (`--acting-neck` does: `[neck] target ... pole ... shoulder ...`) and compare heights.
- Head-local spots (`_measure`, `_from("Head", ...)`) are offsets from the head JOINT (the neck's top),
  person axes at the rest pose: -z forward, +x his right (for R; s mirrors). The nape is about y -0.03,
  the back of the head / upper neck y +0.06; an ear is ~0.08 to the side.
- **Paths, not two spots.** Jumping between anchors ("cheek" then "neck") looked like two steps. Drive
  one parameter 0..1 through the idle (`neck_arc`) and move the hand along a Bezier whose middle points
  are only handles. Keep every point OUTSIDE the body: in front of the chest, then in front of the
  SHOULDER (not the face), up past the ear, then back and down. Straight lines from the knee cut into
  the chest; a path in front of the face makes the forearm cross it.
- **The elbow moves with the hand**, one parameter from start to end (`neck_elbow`), never "hand first,
  then elbow". On the way up point it forward and down (straight down folded the hand onto the chest;
  out to the side made a wing). End pose: elbow in front, not behind the body and not over the face.
- The pole is eased like the hand (`_pole_at`): switching a low anchor to a high one snapped the elbow
  over for one frame (the owner saw it in the yawn).
- **The way back is the same path in reverse** inside the idle, then hand and elbow drop to rest
  together. Ending the idle mid-pose sends the hand in a straight line to the knee, through the body.
- An idle that gains a way back needs a longer length, or the action itself gets too short.
- Judge from the usual demo camera (STILL_SHOTS 0, front-left) too: a pose that is clean from the
  front can put the forearm across the cheek from there.
- **A reach is one swing, not stages** (the Exec's call, Dec 2026). The owner's words: "as if it was stuck
  on a lace and running up straight, the rest of the bones twisting to keep up". What they approved
  (`ear_arc`, `_anchor "ear"`): the hand travels a half circle in a near-vertical plane from where it rests
  to where it ends, bulging forward through the front (`EAR_BULGE` 0.8); the elbow pole goes once from
  its resting direction to its final one and is THERE by 2/3 of the way, then stays (no "up high, then
  down again", no correction after landing); the fingers line up with the forearm as the elbow lifts,
  stay straight with it, and bend to the final angle only after 2/3; the palm's roll turns smoothly all
  the way (`_aim_dirs "ear"` slerps; forearm = Wrist minus LowerArm attachment). They don't want a copy of
  another move (the yawn) literally, only that feel.
- **No closed-loop corrections on a landing.** Steering the wrist until the fingertip hit its mark kept
  moving the arm for a second after it arrived; the owner saw it at once. Place it open-loop: measure
  the hand AS DRAWN in its own frame (wrist -> middle fingertip along fingers and palm, `_ear_reach`,
  taken after the IK) and put the wrist that far back from the mark. The rig's rest finger length is
  NOT the drawn one (wrist->Middle4 rest ~0.26 put the hand on the cheek).
- **Slider poses: don't fade the turns in over a moving IK hand** (the VIP's mask, Dec 2026). Half of a big
  turn on a hand halfway there is a pose nobody chose (arm out to the side, palm flipping). Bake the end pose
  as local joint rotations (print them after JointTurns, flutter off, per body), keep the IK at rest and move
  joint by joint (`JointTurns.pose` / `pose_w`, `MASK_POSE_F/M`). A wrist roll near half a turn needs its
  direction chosen (`_roll_to`: palm down -> thumb up and out -> palm to the face); slerp picks the wrong one.
- Small strand/hair moves: only where the fingertips actually touch (`PaxProps.comb`), not a blend.
- **A raise goes straight up** (the mask): the owner rejected a hand that swung out to the side or turned over on
  its way. Check the frames between rest and end pose, not only the end pose, on both bodies: the male wrist
  turned the unnatural way while the female one only swung out.
- **A gesture change must not snap.** The hand's path was eased, but the wrist's direction (`_aim_dirs`) and each finger's
  share (`FINGER_CURL`) switched in one frame: invisible in 10 fps sheets, plain at 30. The types in `PaxActing.EASED` ease both
  (`TURN_RATE`) and set off slowly (`_set_off`). The other types still switch at once (approved that way).
  To find snaps: ffmpeg `tblend=all_mode=difference,signalstats` on the cab crop, list frames far above their
  neighbours, look at 12 consecutive frames there (a sunlight glint on the partition also shows up: harmless).

## Small gestures

- **A pat is the HAND only, never the arm** (owner, said twice: the Shady's bag pat, then the Elder's knees).
  Forearm and wrist stay still, the fingers lift and drop at the wrist. Don't animate the anchor's height: the
  Elder's first `kneepat` did (`spot.y += ...` in `_place_hand`) and the whole arm pumped. Model: the Shady's
  `"pat"` in `_aim_dirs` (`PAT_TIP`). The hand must land ON the surface: the Elder's sank into the knees, so
  check the lowest point of the pat from the low side camera, on both bodies.
- **Wrist-only gestures** (a pat, a tap): keep the wrist target still and move the hand through `_aim_dirs`
  (tip [fingers, palm] about the side axis, `PAT_TIP`). Bouncing the wrist target moves the whole elbow.
- **Reaching across the body** (`brace`): the hand path swings out in front of the belly while far from its
  spot, the pole points out and forward, and the body leans in and turns a little towards it; a straight
  reach put the arm through the torso.

## A hand resting on or holding something

- **Holding is done with the fingers** (owner: "hanging by the wrists"). A grip is [where the KNUCKLES go, the fingers' way, the
  palm's way, the curl], and the wrist is worked out back from it (`_taken`, `_hand_len`), never placed on the thing itself. Measure
  the edge first (slice the mesh: the car door's top is 0.60 high, 7 cm wide). Over an edge = `CURLS.hook`, flat with the
  tips pressed on = `claw`, round a rail = `fist`.
- **A hand resting on a surface** (the case top): search a grid of spots on the surface for the one
  nearest a preferred spot that is within reach (like the lid). Tipping the fingers DOWN onto it sinks
  them in (owner: "the hand is sunk in the case"): keep the hand level or tipped slightly up and let the
  curl put the fingertips on the edge. Judge it from the low side camera (STILL_SHOTS 3), not the front.
- **Something held on the thigh** (the cup): the leg's surface height differs per body (female thighs
  sat lower in the cab: +15 cm vs +7 cm); per-body fixes keyed by `person.get_meta("model")` (CUP_FIX).
- **A prop in the hand follows the hand AFTER the IK**: a BoneAttachment3D on the wrist/Middle1 and the
  prop placed in `sk.skeleton_updated` (`_place_cup`), offset along the palm by the prop's radius plus a
  finger's thickness. The palm direction needs the neutral pose, which exists only after the first
  `Models.pose`: compute it lazily (`_palm_local`), never in `_ready` (the cup floated above the hand).
- **Centring on the face** (the cup at the mouth): fixed per-body offsets went the wrong way twice.
  Measure where the prop really is and nudge the target sideways while the hand is settled (`_sip_steer`):
  fine for a slow hold, but never for a landing (see "A hand travelling").
- **Watch on the wrist**: along the forearm, face on the back of the wrist (= -palm), turned towards the
  eyes while read (`_watch_read`); how far up the forearm differs per model (WATCH_UP_BY).
- **A forearm lying along a prop** (`_bag_arm`): solve the elbow on the prop's middle line from the
  shoulder (upper-arm length), forearm parallel to the line; the owner liked the elbow forward with the hand
  over the far end better than a flat hand on the near edge.
- **Carried props**: check which local axis is the long side; a bag is carried long side front to back
  (`cutscenes._carry_frame`).
- **Anything held is placed in `skeleton_updated`** (after the arm IK), or it trails one frame behind the hand.
- **Two hands on one stick:** palm lands first, then the fingers close (`_gripped`, `STICK_LANDED`). The top hand needs
  2 cm forward and half the curl (`STICK_TOP_ON`, `STICK_TOP_CURL`) or its fingers go into the lower hand.
- Stick grip: finger joint 1 is inside the palm, so curling it folds the hand itself. Curl per joint
  (`ElderBody.CURL`, 4 values) and measure where the palm is (`GRIP`, `GRIP_PALM`).
- **Finger poses must be absolute while an animation plays** (`HandAim.curls` as [rotation, weight]): the Walk
  animation's own fingers broke the grip.
- The left index bent about local x (the curl axis) swings sideways, not down: extra index bend for a pinch
  needs its own axis, found in the isolated scene.
- Picking a glove fingertip (the VIP): the picking hand hovers over the other hand, back of the hand to the
  front, tipped up 50 degrees from hanging; elbow down by the side and a little back (out to the side lifted it
  to shoulder height); the wrist target = measured fingertip minus the hand's own measured pinch offset.
- The owner's pinch: thumb forward-ish (a thumb square to the hand looked tense), nail three-quarters in,
  index straighter at the knuckle; set from the REST pose per bone (`_pinch_pose`), blended in by `_pinch_w`.

## Hands at the mouth

- **Hands at the mouth:** measure the nose tip (`_lips`): only "Skin" surfaces (a fringe sticks out further than the nose),
  with the head's own offset applied (`Hoodie._head_xf`), or the spot is inside the skull. Offset the WRIST from it:
  a raised finger needs the wrist 9-10 cm in front of the lips and 15 cm below, or the forearm goes into the chest.

## Bags on the lap and in the hand (the VIP)

- **Measure the cloth, don't eyeball it.** A dark bag under crossed hands is hard to judge in a still: I lifted
  it 10 cm "out of the skirt" and the owner saw it float. The real gap came from skinning the body by hand
  (`MeshInstance3D.bake_mesh_from_current_skeleton_pose()` returns null on these models): per vertex
  sum(weight * bone_global_pose * skin bind_pose * v), into the lap frame, highest non-"Skin" surface within the
  prop's footprint. Result per body in `PaxActing.LAP_LIFT` (F_Formal skirt +2.3 cm, F_Suit -1.5 cm; M_Suit sits
  3 cm high but the owner approved it as is).
- **Anything computed from `bones` meta (lap_spot) is empty until Models.pose runs**: in the stairs cut-in
  that is only from the stairs on. A degenerate parent transform made the carried bag vanish until then; lap_spot
  now falls back to a plain frame.
- **Lying bag (SwingBag)**: bottom towards the knees, the handle folded forward over its top (owner); the
  handle is a hinge pendulum (gravity minus the hinge's acceleration, damped, limited to 2.2..2.9 rad so a bump
  lifts it but it always falls forward). Carried in the crook of the arm: a spherical pendulum from a point on the
  forearm, handle taut. The owner liked the swing on the walk.
- **A clutch in the hand**: held by its top edge, long side level front to back; **glued** to the wrist (its spot
  in the wrist frame taken once the hold is fully on, a few frames in), not placed by world-up each frame: that
  shook against the fingers (owner: "no need for it to shake").
- **Hands on a flat thing on the lap** (his clutch; owner 2026-12-27): it lies tilted along the thighs, so the hands take their direction and height from ITS top
  (`_lap_xf`, `CLUTCH_HANDS`), not from level ground. The sitting animation bends the fingers by itself: curl 0 still sent them through it; straighten the joints
  first (`flat_L/R` in `_shape_hand`), then `CLUTCH_CURL`.
- **A wrung wrist** (owner 2026-12-27): `HandAim` turns only the wrist, so the hand's whole turn about the forearm sat in that joint (his clutch: 134 deg). `HandAim.rolls` gives
  the forearm a share (`PURSE_ROLL` 0.6 = the wrist keeps 54); on for the VIPs' lap hands only. `--acting-debug` prints `[twist]`.
- **A thing used in both hands (the Tourist's camera)**: decide where the THING goes first (`_cam_pose`: at the eye, at the chest, on
  the thigh), then derive each hand from it (`Tourist.grip`). After the IK the prop sits in the left hand as drawn (`Tourist.in_hand`). One-shot effects (flash) wait until the prop has really arrived (`_cam_still`), not for a share of the line.
- **A grip on a hard thing: fit it once, alone, and store it** (owner: fingers poked through the camera). `tools/render_grip.gd` shows one hand and the
  prop from six sides, closes each finger joint until it touches the prop's outline (`HomeBody.fit` on a `FoodShape`; the camera's is
  `cam_shape.gd`), and writes prop-in-hand + finger turns per body to `cam_grips.gd`. In the game only that stored pair is used: wrist = prop x
  inverse of the stored place, fingers through `HandAim.curls` (`Tourist.close`). No hand-made curl angles, no tilt per pose.
- A hand only "has" a hanging thing once it got there (`_cam_has`): it first goes to where the thing hangs, then carries it.
- **Something on a strap round the neck** (`Tourist.Sling`): frees both hands for a gesture. Let go, it is a damped pendulum kept in
  front of the body's measured outline; the strap's ribbon sags when there's slack.
- **Air quotes** (`quote`): both hands beside the face, only index and middle hook (`_hook`: two quick hooks), the wrist rocks a little with them. Once per line, then both hands go
  back to rest (`QUOTE_TIME`, owner: a single go is enough). The same for any emphatic gesture: make it once, don't loop it to fill the line.
- **After the line** (`"then"` in an act): what they do once it's said (ask, then take the photo). The cab close-up waits for it
  (`PaxActing.after_line`, Fares `_cab_frame`).
- Elbows with a camera at the eye: pole down and slightly forward (0.12, -0.8, -0.3); more to the side made a wing at ear height.
- **Pointing** (`tower`): the hand well away from the shoulder and the index in line with the forearm. With the wrist close to the shoulder
  (`outside`) the hand folded down at the wrist and looked limp.
- A light in the cab (the flash) is far stronger than it seems: energy 5 whited out the whole picture, 1.3 is a small pop. Look at
  the brightest frame. Raised props go out to the side: from the usual cab camera they cover the face otherwise.
- **Holding a bag's strap** (the couple's woman, cutscenes.gd `_strap_grip` / `_strap_hand`): start from the strap's real place on the model (`STRAP_AT`), then
  step back to the wrist by the hand's length (`STRAP_HAND`). A spot guessed from the shoulder put the fist on her chest, a hand's width off the strap. A shoulder
  bag hangs with its long side front to back, so one side of the strap runs down the front of the shoulder. Keep the spot in the person's own space: the hand trails a frame on the stairs otherwise.
- The wrist's turn needs the `neutral_globals` meta, which only the first `Models.pose` makes: someone who just walks hasn't got it yet (her hand stayed open
  until the stairs). Make it when the bag is given.
- **Folded arms** (`cross`; owner: tight to the chest, the arm on TOP has its hand in the other armpit, the arm under it
  holds the top one's upper arm, the elbow over the tucked hand off the ribs; the first version had top and under the wrong way round). Per arm and per sex `CROSS_M` / `CROSS_F` = [wrist, elbow, fingers, palm] from the chest bone, so it all turns with the chest. What made it work:
  an elbow point per arm, the top wrist ~2 cm further out than the lower forearm (closer, and the crossing flips: check from the front), shoulders rolled forward (`CROSS_ROLL`; without it the hand can't reach round the arm),
  a separate curl per hand with the joint inside the palm left straight (`CROSS_CURL`). Folding: the right hand takes hold, the left arm closes over it and tucks in;
  opening: the left one first (`_unfold_order`), together they slide through each other. Tune it alone: `tools/render_cross.tscn`.
- **A hand holding an arm** (owner): the wrist is tucked low under the arm and bent back (fingers up), the palm lies on the arm's INNER side, the fingers drape over
  the top. Coming from the front with the palm facing back gave a claw that only touched with its tips. Then fit, don't guess: `render_cross.tscn -- --fit --fov=10
  --at=hand` closes each joint until it touches the real mesh, inside human limits (`LIMITS`), evens out neighbours (`CROSS_FINGERS` per body model) and prints the
  wrist bend. If ring and pinky ball up, the hand sits too high or too far forward: move the wrist, not the fingers. Until the other arm arrives the hand stays loose.
- **A hand tucked in an armpit is flat, fingers straight** (owner): `CROSS_FLAT` in `_shape_hand` takes the animation's own curl out of joints 2-4 (adding 0 curl leaves
  the idle's bend in). Close-up: `render_cross.tscn -- --fov=12 --at=tuck`.
- The general curl loop in `_shape_hand` covers bones 1-3 only, so the last joint (4) never bends there: fitted fingers need their own line for bone 4 (the values were
  once shifted by one joint, and the fingers arched in the air although the fit said they touched).
- **A phone never appears in mid-air**: `_phone_step` sends the hand to the pocket or bag first (`stash`), then shows or hides it.
- **A hand spot with no entry in `AIMED` / `_aim_dirs` has no HandAim**: the wrist just hangs off the IK and the fingers point down into whatever is under them (#30, the VIP's "seat" spot sank into the cushion). Every new spot gets an aim (level palm down, fingers forward and a touch up for a resting hand) and a `HAND_SHAPES` curl.
- **Hands at rest or clasped on the lap** (Worker, owner 2026-12-22: the hand sat in the hip, the arms went through the legs): elbows further out (pole (0.75, -0.2, 0.15) in
  `_place_hand`), clasped hands ON the thighs half way to the knee ("lap") or in front over the knees leaning forward ("knees"), `CLASP` apart. Check with `--acting-still=hands:lap`.
- **Seated hands and arms stay out of the body by themselves** (`ArmRoom`, scripts/arm_room.gd, owner's list of 40 places 2026-12-23): each body's thighs, trunk and
  forearms are measured off the mesh once; every step the wrist and the elbow are moved out of thighs, belly, face, cushion and the bag beside them (`BENCH_BOX`).
  Don't add per-body lifts for sinking hands: fix the spot only if the pose itself is wrong. `HOLDING` = the hand stays on its thing, only the elbow moves;
  the Tourist's camera moves with the hand, and `push()` moves it for the other hand. Compare with `--no-arm-room`.
- **A handbag on the lap stands upright** (owner 2026-12-24): lying flat it was a muddle with the hands on it once the knees came up. Hands along its top edge, set back (`BAG_HANDS_BACK`), fingers straight across: pointing forward they drape over the front and hide it. The handle's end rests on the thighs (`SwingBag._lap_hi`).
- **A cup on the thigh** (the Exec): pax_acting.gd `_cup_rest` measures the gap from the cup's bottom to the thigh's own surface (`ArmRoom._row`) and lifts or
  lowers the hand (`_cup_lift`): +6 cm on the man, -3 cm on the woman. A fixed height sank into him.
- **A fist** seen from the front looks like an open hand while the thumb sticks out and the back of the hand faces the camera: fold the thumb across
  and turn the palm three quarters to the camera. Curls alone still read as an open hand (this rig's palm is 12 cm, the fingers 9): driver_punch.gd
  `_make_fist` also draws the knuckles in towards the wrist (`PALM_IN`, HandAim `pulls`) and aims each thumb piece at a spot in front of the fingers.
  More than ~3.5 rad of curl in all pushes the fingertips out through the back of the hand.
- **A blow is one sweep** (the driver's punch, driver_punch.gd): wind-up, stop, strike read as two moves. One curve through the
  raised fist, the way covered = time squared, top speed at the hit. The fist never passes behind the head.
  Judge it in the mirror, not only from the side: `tools/punch_studio.ps1` shows the game's mirror and four sides, frame by frame.
- **A hand looks tiny next to a face that is right at the camera** (the mirror): move them away from the lens, with a small lean (10 deg; 25 was too much for the owner)
  (rear_view.gd PUNCH_FACE), don't scale the hand; pin the hit in the camera's space so the fist still lands on the same spot.
- **Elbow side vector nearly in line with the wrist = the elbow whips round or stalls.** Print the elbow's height per frame:
  it must rise a little more each frame. Keep the side vector well off the shoulder-wrist line and re-check when the targets move.
- **Hands on the knees** (the Old-Timers, owner 2026-12-26: "twisted", "too high", "sinking"): the thigh slopes UP to the knee in the cab, so a level hand floats at one end
  and sinks at the other. Fingers along the thigh (`_aim_dirs` "kneepat"), the wrist square off it (`KNEEPAT_UP`), hands turned in a little (`PAT_IN`). A deep lean
  brings the shoulders so near that the arms fold up and her wrists bent back 140 deg: little lean (0.1), elbows out and slightly back.
- **A bag on the lap under folded arms** (the couple; owner 2026-12-27): standing, it reached into the forearms. It lies on its back, the bottom towards her (`SwingBag.flat`, `FLAT_BACK`, the back face along the thighs, slope measured per body in `_seat()`).
- **A bag's handle over the knees** (owner 2026-12-28: "pierced through the knees"): a fixed bend can't fit moving knees. `SwingBag.over_knees` lays it like a strap over the leg outline, then lets it hang. The mesh must be subdivided (`_fine_handle`) or its long edges cut corners, and PackedArrays inside an Array are shared: `.duplicate()` before bending, or the second lay bends the bent one.
- **Hands on a lying bag** go to its real upper face (`on_top`, `BAG_HAND`), not to the old lap spot. The L and R hand need different wrist heights and tilts; measure with render_couple `--pierce` ("hands in it", "above it").
- **Arms through the lap bag in some lines** (2026-12-28): two checked poses looked fine, all 71 did not. `ArmRoom` now treats the flat bag as solid (`SwingBag.out_of`, `under`); folded arms rise together, after the belly has pushed them forward. Folded arms and leaning forward (`fwd`) don't fit over a bag. `--pierce` prints a trail over time: a pose that is wrong at 1.8 s is held wrong, not passing through.
  A studio must seat people as the taxi does (meta "knees" = car.gd `SEAT_KNEES`): without it the bag looked right and hovered in the cab, and the dress (model 7) hid that its lap folds inside out (now two-sided, models.gd `_tint`).
- **A hand that wrings for a few frames between two gestures** (unfolding the arms: 175 deg about the forearm, 98 over): both end poses were fine, the arm just swings faster than the hand
  turns. The forearm takes its share (`HandAim.rolls`, also for the couple's "lazy" and "lapbag") and `HandAim.bends` (`WRIST_BEND`) caps how far the hand folds over. Measure the wrist against the forearm every 2nd frame of the change, not only the poses.
