---
name: pax-hand-posing
description: Posing a seated passenger's or the driver's hands, arms and fingers in Skyfare (hand on a knee/thigh, on a prop like the toolbox lid, gestures, thumbs up, elbow placement), reshaping a body or its posture (the Old-Timers' stoop, stick and walk), the Android's head ring and stillness, posing the driver in their room (grips on food, sitting on the bed), fixing a passenger who pokes through the taxi getting in or out, or tuning PaxActing anchors, wrist turns and finger curls from owner feedback. Use before touching pax_acting.gd or home_body.gd hand code or rendering acting stills.
---

# Posing passenger hands (Skyfare)

Learned the hard way on the Worker (Dec 2026, ~2 days of owner rounds). Read this before changing
`scripts/pax_acting.gd` hand code. Plan + progress per type: `docs/passenger_acting_plan.md`.

## How the owner works with you

- They judge stills, not code. Every change: stills of BOTH worker bodies, then their verdict.
  No long video (`tools/render_acting.ps1`, ~35 min) until they approve the stills.
- Their numbers are literal: "3 cm up", "-160 deg", "15 deg down". Apply exactly, show again.
- "Right/left hand" = the character's own side. When a message names a hand that contradicts the
  thing it describes, say how you read it (once "right hand ... on the lid" meant the knee hand).
- When a direction is unclear or several values could fit: a photo picker beats guessing.
  Rows of 7-18 photos of ONE worker, one thing changing per row, current value marked "now",
  Copy button -> they paste `name = value`. Steps they liked: 10 deg (turns), 1 cm (offsets).
- Before showing a picker, look at two extreme photos yourself: if they look the same, the change
  isn't doing what you think (the elbow-pole lesson below). They noticed when it wasn't.

## Rig facts (Quaternius people, `Models.PEOPLE`)

- Skeleton space faces +Z, their left = +X. Person (holder) space faces -Z, their right = +X.
  Seated passengers: person scale 0.72; cab lean-back = Car.PASSENGER_RECLINE 0.4 + the type's `slump`.
- The L and R wrists and finger bones do NOT mirror each other. Never derive "palm" from the wrist
  axes: `_aim_basis` reads the palm from the Middle1 finger's curl direction (neutral pose), which is
  right on every body model. Fingers curl about their local x by `-curl`, both hands (HAND_SHAPES z).
- Upper arms were 18/22 cm (male/female) on a 1.55 m body, too short to rest a hand on the thigh in
  the cab: `Models.UPPER_ARM` = 1.5 stretches them at load (bone + skin) for every person.
- Body models differ (male worker torso 48 cm shoulder-hip, female 41): per-body fixes are keyed by
  `person.get_meta("model")` (PEOPLE index; WORKER = 5 male, 10 female). `--pax-sex=m|f` forces one.
- Hands are `Models.HAND_SCALE` (0.77) via the HandScale modifier (first in the stack).
- Modifier order: HandScale -> ArmIK L/R (TwoBoneIK3D) -> HandAim (wrist basis from [fingers, palm]).
  `get_bone_global_pose` outside the modifier step returns the pre-IK pose: measure inside a modifier
  (HandAim debug, `--acting-debug`) or use `_bone_at` only for rest-ish points (shoulder, hip, knee).

## Pitfalls that cost rounds

- **Out of reach = floating hand.** `_place_hand` pulls a target beyond 0.97 x arm length towards the
  shoulder, so the hand hangs in the air and lowering the target does nothing. Anchors therefore search
  for a reachable spot (`knee` slides along the thigh, `lid` tries outer slope -> ridge -> near slope).
  The `[acting] knee hand slid back N/20` line says how far it had to slide. When an offset "doesn't
  take", check reach first.
- **A pole only sets a direction.** The elbow can only swing round the shoulder-wrist line; moving the
  pole a few cm barely turns it, and "elbow backwards" along that line is impossible. To move an elbow
  along the arm, move the hand (`LID_FIX`); to swing it out/down, change the pole (`LID_POLE`).
- Offsets that should follow a search result must be added to every return path (both the found spot
  and the fallback).
- Changing how the palm is found invalidates every angle picked under the old rule: convert or re-pick.
- Python edits that add a trailing comment to a line of a dict can swallow the next entry if they were
  on one line: re-read the edited lines.

## Motion (a hand travelling: the neck rub, Dec 2026, ~10 rounds)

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
- **Read bones after the IK.** In `pose()` (physics) `get_bone_global_pose` is the pose BEFORE the
  modifiers: the arm still hanging. Measure in the `skeleton_updated` callback (`_place_cup`) or use the
  BoneAttachments (`_arm_at`), one frame late but post-IK.
- **Slider poses: don't fade the turns in over a moving IK hand** (the VIP's mask, Dec 2026). Half of a big
  turn on a hand halfway there is a pose nobody chose (arm out to the side, palm flipping). Bake the end pose
  as local joint rotations (print them after JointTurns, flutter off, per body), keep the IK at rest and move
  joint by joint (`JointTurns.pose` / `pose_w`, `MASK_POSE_F/M`). A wrist roll near half a turn needs its
  direction chosen (`_roll_to`: palm down -> thumb up and out -> palm to the face); slerp picks the wrong one.
- Small strand/hair moves: only where the fingertips actually touch (`PaxProps.comb`), not a blend.
- Cut-ins: no gap between two IK holds. Riding up, the rail grip ran past the rail's end into the air,
  then the arm let go before reaching for the door: grips are clamped to the rail (`_rail_clamp`) and
  the door reach starts from the last rail spot (`rail_top` meta, per person for the couple).

## Props, surfaces and the body (the Exec, Dec 2026, ~6 rounds)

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
  fine for a slow hold, but never for a landing (see Motion).
- **Wearables on every body model**: names differ between models. The head mesh is `*_Head` (Casual_Head,
  Suit_Head...), eye materials are "Eye", "Eye_*" or plain "Brown" (F_Suit). Match by pattern and render
  both bodies of the type before saying it works (the earpiece was missing on both suits at first).
  Spots on the head (the ear): from the mesh itself, e.g. the outermost skin vertex at eye height.
- **Watch on the wrist**: along the forearm, face on the back of the wrist (= -palm), turned towards the
  eyes while read (`_watch_read`); how far up the forearm differs per model (WATCH_UP_BY).
- **Head turns**: `look` = Vector2(x = to their LEFT, y = down), radians shared by chest/neck/head. An
  exact aim at a point computed from geometry tipped the head far too much (the eyes do part of it in
  life): keep hand-tuned look values.
- **Seat place per type**: `Car.SEAT_SHIFT` / `Car.seat_for(type)` moves a passenger (and their bench
  prop) along the bench; the boarding cut-in (`_door_pose`) ends there too.
- **Directions in the owner's notes**: they correct themselves ("meant counter-clockwise", "meant the
  watch, not the sip"). Say in the reply which way you read "clockwise" / "left" (seen from where, whose
  left), so a wrong reading costs one message, not one render.

## Body turns, legs and small gestures (the Shady, Dec 2026, ~8 rounds)

- **Measure a bone's turn direction before you flip a sign.** Two guessed flips of the pelvis cost two rounds.
  A temp script that poses the person with one bone turned (`Models.pose(..., extra)`) and prints where the
  chest faces and where the knees/feet land settles it at once: every bone turns the same way (+ about up =
  to their left). "Body" is the pelvis (parent of "Hips"), and the thighs hang off it only loosely.
- **What you see is not the bone you turned.** The hips' cloth is skinned to the thighs, not to "Hips"/"Body":
  swinging the thighs away from a turn made the hips look turned the wrong way. A turn back (`_twist`):
  pelvis + thighs ~15 degrees with the body (PELVIS_TURN), hips and chest further, the knees go with it.
- **Planted feet**: after turning the thighs, each shin leans back under its knee and turns back
  (`SHIN_LEAN` x the thigh turn about z, then minus it about up) so the foot lands within ~2 cm of its rest
  spot (measured). Turning a near-upright shin about the vertical only swings the toes out.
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
- **A forearm lying along a prop** (`_bag_arm`): solve the elbow on the prop's middle line from the
  shoulder (upper-arm length), forearm parallel to the line; the owner liked the elbow forward with the hand
  over the far end better than a flat hand on the near edge.
- **Carried props**: check which local axis is the long side; a bag is carried long side front to back
  (`cutscenes._carry_frame`).
- **Review renders**: the police can stop the cab mid-video (a wanted passenger): the `--pax-acting` demo turns
  the police rule off. Check the durations and a contact sheet before sending.
- **Clothes refits** (the woman's hoodie = the man's refitted, hoodie.gd): slivers under the arms in the seated
  pose were NOT fixed by moving arm weights to the chest or by refitting underarm points with the body only
  (both reverted / no visible effect); they show where the sleeve folds at the bent elbow. Compare with the
  original code (git show HEAD:...) on the same still before blaming a new change.

## Bags on the lap and in the hand (the VIP, Dec 2026, ~5 rounds)

- **Measure the cloth, don't eyeball it.** A dark bag under crossed hands is hard to judge in a still: I lifted
  it 10 cm "out of the skirt" and the owner saw it float. The real gap came from skinning the body by hand
  (`MeshInstance3D.bake_mesh_from_current_skeleton_pose()` returns null on these models): per vertex
  sum(weight * bone_global_pose * skin bind_pose * v), into the lap frame, highest non-"Skin" surface within the
  prop's footprint. Result per body in `PaxActing.LAP_LIFT` (F_Formal skirt +2.3 cm, F_Suit -1.5 cm; M_Suit sits
  3 cm high but the owner approved it as is).
- **To see where a prop is**, tint it a flat unshaded colour for one still (temporary material_override).
- **Force the body model** in review renders: `--pax-model=<PEOPLE index>` (fares.gd), `acting_stills.ps1 -ModelM 2 -ModelF 7`;
  otherwise a type with two models per sex shows whichever the dice picked.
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
- **Close review camera** for carries: `--cut-cam-close` (cutscenes.gd) follows the passenger on the carrying
  hand's side; it ends up inside the car body once they sit (review only).

- **A raise goes straight up** (the mask): the owner rejected a hand that swung out to the side or turned over on
  its way. Check the frames between rest and end pose, not only the end pose, on both bodies: the male wrist
  turned the unnatural way while the female one only swung out.
- **Hands and what they rest on need different SHADES, not different colours.** Gloves exactly like the bag
  blurred into one shape on the lap in the dim cab; banning same-colour pairs was too much (owner: "don't do
  that"). Same colour is allowed, the bag clearly lighter (`Models.GLOVES` / `BAGS`, `vip_leather`). Judge
  it in a zoomed cab frame: the neutral photo light of `tools/render_outfits.gd` looks far clearer than the game.
- **Worn things belong to the look, not to the seat.** The gloves were put on in PaxActing, so they were missing
  while waiting and on the stairs. Put wearables on in `Models.person` (by `style`), and pass colours to
  props through the person's meta (`bag`), so every scene shows the same person.
- **Acting nobody sees is wasted**: boarding lines play in the cab close-up (Fares `_cab_scene`), so check a
  BOARD gesture there too (`--test-fare --pax=<TYPE> --hello=<n>`): knees and hands in frame, subtitle off them.

## Fine details: model them separately (owner, Dec 2026)

- Complex, thin details (a thumb-index pinch, a grip, a ring) are checked in their own scene first, not in
  cab stills: at cab size the fingers are unreadable and each round costs minutes. `tools/render_pinch.gd`
  poses one hand of a body (no PaxActing) per variant, photographs it from several sides and prints a
  measured number (tip gap) -> export/acting/pinch.html. Tune there, then copy the numbers into PaxActing
  and only then render cab stills or frames.
- **Sliders beat photo rounds** (owner: "I really like the slider tool"): `tools/render_pinch.gd -- --pinch-tune` opens a
  live window: the hand at full size with red nails painted on the skin (triangles weighted to the last bone,
  nail side found by flexing the finger once), a slider per bend (index knuckle / all joints, other fingers,
  thumb middle / tip joint, three thumb-base turns, thumb roll, camera), the measured tip gap (also x0.77 for
  the cab) and the thumb's angle off the hand (38 deg at rest). "Copy values" -> a `pinch key=value ...` line
  the owner pastes back; PaxActing `PINCH` holds it. For a new fine detail, give the owner sliders like these
  early instead of guessing through stills. `-- --pinch-tune --pinch-shot` saves a screenshot to check the tool.
- **Joint sliders on the real seated pose** (owner asked, Dec 2026): `powershell -NoProfile -File tools/acting_joints.ps1
  -Type VIP -Idle glove [-At 0.5]` = the cab, the idle frozen at a moment (slider), per arm joint (shoulder blade,
  upper arm, forearm, hand; both sides) raise / swing / turn / twist in degrees ON TOP of the game's pose
  (`JointTurns`, a modifier after the IK and HandAim), camera presets + orbit, Copy -> `L UpperArm raise = 20`
  lines. Reopen with values: `--joints=L UpperArm raise=20;R Wrist twist=-10`. To bake a picked set, apply the
  same JointTurns values in the game for that stance (weighted in/out) rather than re-deriving anchors.
- Measuring in a separate scene: Models' modifiers (HandScale 0.77) run after the pose, and
  `get_bone_global_pose` doesn't include them: switch them off there (the scale is even, shapes don't change),
  or the measured tips sit a quarter of a hand past the drawn ones.
- The owner's pinch: thumb forward-ish (a thumb square to the hand looked tense), nail three-quarters in,
  index straighter at the knuckle; set from the REST pose per bone (`_pinch_pose`), blended in by `_pinch_w`.
- Rig: Finger*4 is the LAST JOINT, not the fingertip (tip = one more segment on); there is no Thumb4 (tip =
  Thumb3 + 0.8 x the Thumb2->Thumb3 segment). Aiming at Index4 put the pinch on the middle of the finger.
- The left index bent about local x (the curl axis) swings sideways, not down: extra index bend for a pinch
  needs its own axis, found in the isolated scene.
- Picking a glove fingertip (the VIP): the picking hand hovers over the other hand, back of the hand to the
  front, tipped up 50 degrees from hanging; elbow down by the side and a little back (out to the side lifted it
  to shoulder height); the wrist target = measured fingertip minus the hand's own measured pinch offset.

## Bodies, posture and the stick (the Elder, Dec 2026, ~12 rounds)

- `scripts/elder_body.gd` (`ElderBody`): `wear()` reshapes the meshes once per model (hump, neckline, bust, belly,
  straight trousers, bun, beard, loose neck); `posture()` is the stoop, on top of any pose; `Stick` = stick, planted
  feet, arm IK and walk; `Waiting` = standing at the pickup. Glasses: `PaxProps.wear_specs`.
- **A stoop is spread up the spine**, most of it in the chest and neck (`STOOP`), little at the waist: bent at the waist
  it read as "bent", not old. Spine turns ADD UP along the chain, so the head needs a big turn back to look ahead.
  The head also moves down and forward (`HEAD_AT`), shoulders roll in (`SLUMP`), arms hang forward.
- A hump is low, wide and gentle. Small and high = "a bag or a ball".
- **`Models.hold` sets absolute rotations from the upright pose**, so a hold cancels the stoop: the "look at the
  phone" hold put their faces to the floor on the stairs. No holds on head or spine for a stooped body.
- Hair that hangs goes through a bent neck. Physics made it flick up; a bun (or a short cut) solved it.
- Stick grip: finger joint 1 is inside the palm, so curling it folds the hand itself. Curl per joint
  (`ElderBody.CURL`, 4 values) and measure where the palm is (`GRIP`, `GRIP_PALM`).
- Walk: stick first, then one foot, then the other; deeper lean (`WALK_LEAN`), stick well ahead (`STICK_AHEAD`).
- A slow walker breaks fixed timings: the building door shut on them. Scale by `_walk_speed` (cutscenes.gd).
- `HandAim` lives in its own file because `Models` uses it: nothing `Models` depends on may pull in PaxActing or
  RideTalk (studio scripts then fail with "Identifier not found: Sfx").
- Tools: `tools/render_elder.gd` (studio photos: `--heads`, `--walk`, `--front`, `--close`, `--young`);
  `python tools/acting_tour.py ELDER --models 0,6` -> export/acting/poses_elder.html (every act and idle, both bodies).

## Feet, grips and turns (Dec 2026)

- **Feet on the floor:** the models' soles lie up to 0.9 cm under their origin and the Walk animation puts the heels
  1.4-2.1 cm under. `Soles.keep(person)` (scripts/soles.gd) lifts the body per frame; add it to anyone standing or walking.
- **Two hands on one stick:** palm lands first, then the fingers close (`_gripped`, `STICK_LANDED`). The top hand needs
  2 cm forward and half the curl (`STICK_TOP_ON`, `STICK_TOP_CURL`) or its fingers go into the lower hand.
- **The seated stick** (`_stick_step`, `stick_spot`): upright while a hand holds it, the crook's MIDDLE on the line
  between the knees (off centre, one arm stretches and looks tense). Both off = it falls into the corner between
  the left thigh's inner side and the seat's front edge, the crook turning to the belly (pointing left it looped
  over the hand on the knee). The left hand comes down on it from above, stands it up, then the right one joins. A
  line that starts during a pickup loses its hand gesture: straight from the knee it looked like tapping the air.
  Review cameras: `--acting-cam=14` (from the side) / `15` (straight on, both arms), `--acting-beat=4.5`.
- **Shorter legs** (`ElderBody.LEGS` 0.85): bones in the neutral pose (`shorten`, meta "leg_cut") + the same squeeze in the
  skin's bind poses (`_short_legs`), so knees and trousers bend cleanly; shoes keep their size. Seated the hips stay on
  the seat, so the knees move back: `Car.ELDER_FORWARD` brings them over the edge again. Recheck after a change of
  height: stick, knees against the seat, head against the car door, handrail (`RAIL_H`).
- **Women are 8 % smaller** (`Models.FEMALE_SIZE` 0.92, as the person's own scale): whoever sets a person's scale
  multiplies by `Models.size_of(p)`. Spots tuned for a man need a second look for her (reach, head height).
- **Palm and finger bones:** `Index1/Middle1/Ring1/Pinky1` lie inside the palm; the fingers bend at joints 2, 3, 4
  (the thumb at 1, 2, 3). Counting the "1" bones as fingers put them 13-35 mm into whatever was held.
- **Anything held is placed in `skeleton_updated`** (after the arm IK), or it trails one frame behind the hand.
- **Turns past 180 degrees:** `lerp_angle` takes the shorter way. A facing tuned a bit past straight out flipped the
  boarding turn to go round by the rear; `_turn_out` in cutscenes.gd always goes by the taxi's front.
- Overlaps can be measured headless by skinning vertices by hand (mesh baking fails there): no render needed.

## The driver in the room: standing, reaching, sitting (Dec 2026, scripts/home_body.gd)

- **Work poses out from the body, don't tune them per model.** `bend_for` finds the bend with which the hand reaches,
  `fit` closes each finger until it touches the thing (`FoodShape` = its outline), `_tired_fit` searches bend and nod
  until the elbow lands on the knee AND the chin on the fist. All 11 bodies then come out right at once.
- **Finger poses must be absolute while an animation plays** (`HandAim.curls` as [rotation, weight]): the Walk
  animation's own fingers broke the grip.
- **Jerks:** a hard reach limit drops the body in one frame (use a soft minimum, `_height`); a look target that
  switches turns the head in one frame (ease it); an arm stretched past its length flicks the elbow. Film at 60 fps:
  a 20 fps clip looks shaky by itself.
- **Moving a hand or prop for a better view moves it into something else.** After each such change measure hand,
  forearm and prop against the walls around them, every item, both sexes. In a narrow space point the elbow down.
- **Relaxed sitting:** elbows down by the sides; pointing outwards looked tense. Tired = straight forward, no lean to
  the side (owner). Arms left hanging beside someone on a bed go into the mattress.
- Thin things on a surface (a lamp, a display) need to stand several mm clear of it and of the dirt sheet over it, or
  they flicker.
- Quick check of a pose: all 11 bodies in a row, front and side, orthographic, in a throwaway scene (a few seconds).

## Hair, beards and bald heads (the Elder, Dec 2026, ~8 rounds)

All in `scripts/elder_body.gd`, built once per head and cut, then cached. `wear()` picks the cut from the outfit's
seed, so the same person always has the same head (ride and phone photo).

- **Who gets what:** men `HAIR_FULL` (bun) / `HAIR_FRINGE` (half bald) / `HAIR_NONE`, the two darkest skins
  (`CURLY_SKINS`) only the last two; women bun / `HAIR_SHORT` / short curls (a perm), the darkest skins curly bun or short curls.
- **The models' own hair is a thick helmet.** Curls on top of it read as "a hat". Adding or shrinking curls didn't help:
  the mass under them had to go. `_on_skull(p, keep, square)` draws each hair point in to the skull; `keep` = share of what
  stood off it that stays (0.1 under curls, `SLIM` 0.35 straight, `SHORT` 0.5). Judge hair mass from the SIDE.
- **The man's model (0) has a whole scalp, the woman's (6) has none:** bald works on him at once; on her the hair must
  always cover the hole. Check the skin under the hair before promising a cut on another model.
- **Skin coming through the hair:** her forehead has square corners, so a round skull shape let it through at the temples;
  `square` 3.2 fixed it. Scaling the whole hair towards a middle also pushed it under the skin at the forehead and nape.
- **Hairline:** cut the hair's own triangles (`HAIRLINE`), not the curls: leaving curls out showed bare hair under them.
- **Curls** (`_curls`): small uneven balls spread evenly over every hair surface (`CURL_GAP`, `CURL_SIZE`, finer on the beard
  with `CURL_BEARD`). Smooth normals: flat facets looked like gravel. Match the hair material by exact name ("Hair",
  "Hair_Blond"): her eyebrows are "Hair_Brown" and grew curls too. Build the arrays directly, SurfaceTool was slower.
- **A beard needs volume:** a sheet lifted off the jaw looked flat. Now closed rings round the chin to a tip
  (`BEARD_RINGS`), cheeks with walls down to the skin (`_shell`), a moustache with an underside. `_shell` also makes the
  half-bald ring out of the scalp: use it for any layer of hair on skin.
- **Workflow:** stills of the separate model in the studio (seconds), never a game render, for looks. Show all variants as
  rows of one picture (front, three-quarter, both sides, back, above), old against new when they choose. Look at every
  row yourself first: stray curls and skin patches show from one side only.
- Once the look is roughly right, go to the full acting video and collect notes there: the owner found still-by-still
  rounds on small details too granular.
- Don't edit scripts while a render that starts several Godot runs is going: the later runs load the half-made file and hang.

## The Android: stillness and the ring of light (Dec 2026)

- **The ring** (`scripts/head_ring.gd`, put on by `Models.person()` for `STYLE_ANDROID`): a circle floating round the head
  at the forehead, in three arcs. The owner dropped the first version, a small light on the temple: it looked like a known
  game's androids. Check any new "robot" mark against known films and games before building it.
- **How it was picked:** three versions (band on the head / thin full ring / three arcs), each on all four bodies, front,
  side and back, in an isolated scene; the owner chose from the pictures, and only then did it go into the game.
- **Fit:** `_fit` cuts the head mesh, hair included, at eye height + `UP`, takes the middle and the widest radius, and adds
  `GAP`. No per-body numbers; cached per body model. It hangs on a BoneAttachment3D on the Head bone, so it works while
  waiting, on the stairs and in the cab.
- **Its states** come from the stance: `"lamp"` in ACTS / IDLES = `HeadRing.mode` ("" slow blue pulse and turn, "amber"
  fast spin, "red" stops dead and flashes, "flash" spins up, "send" steps with each blink). `held` = a finger on it: the
  nearest arc comes round to `TOUCH` and waits there.
- **Finger on the ring** (`"L": "ring"`, left hand only): the touch spot is person meta `ring_touch`, so the hand follows
  the fitted radius. The wrist goes `RING_REACH` back from it: the index tip as drawn, measured after the IK. Change
  `RING_AIM` and `RING_REACH` must be measured again.
- **The car door:** the ring is wider than the head and cut through the frame. `cutscenes._ring_on` puts it out while
  ducking (0.15 s), and it lights up again once seated or standing (0.5 s). Anything else wide on a head needs the same check.
- **The mirror decides the size:** the player sees the passenger a few dozen pixels tall. The temple light was close to
  invisible there. Crop the mirror inset out of a clip before calling a small light or prop done.
- **Stillness is the acting:** the body doesn't jolt on bumps, only the head moves, at one speed (`SNAP`) and then stops
  dead. `cock` = head tilt, `dip` = nod. `LEVEL` is the head pitch that looks straight ahead on the upright back; without
  it the head droops.
- **Upright while the cab tilts:** measure the torso against the world, don't trust the formula. The pitch was only half
  cancelled until the factor became 2.
- **On the stairs:** no handrail and no phone, both arms straight down (`_sides_hold`), one move to the door handle. Flat
  hands on the thighs: `FLAT_UP` (height), `FLAT_TIP` (fingers tipped onto the cloth).

## Getting in and out without poking through the taxi

- Between the roof and the open door there's only a narrow gap. Each fix by eye moved the problem: upright = through the
  roof, ducked = through the door window. The usual cameras hide the spot: film with `--cut-cam-door`.
- **Measure, don't guess.** What settled it: temporary code in cutscenes.gd that, each frame, draws a segment from the
  head's centre to each head vertex (posed), intersects it with the taxi's and the door's triangles, and prints the
  depth in cm per phase. Headless with `--fixed-fps 30` it takes ~40 s, so sweep the constants (16 runs, 4 at a time),
  then film the winner once. It covers only the vertices you give it: check hands, knees and props on film.
- Levers (`_door_pose`, `_step_back`, `_diag`): `STEP_BACK_BY` (step to the rear while turning), `SILL_ELDER` /
  `SILL_DEEPER` (where they sit on the edge), `ELDER_AHEAD` (how far they face forward; out and slightly back keeps the
  head off the door), `ELDER_DUCK` (only while sliding in), `Car.SEAT_SHIFT` (final seat; + is towards the RIGHT side,
  which is the near door when seated on the right, so "deeper" for that seat is negative).
- Getting out is the same poses in reverse: check both directions and both bodies.

## Where the numbers live (pax_acting.gd)

- `_anchor(h, what)`: where the wrist goes (person space). `_aim_dirs(h, what)`: [fingers, palm] in
  skeleton space (turn, tip). `HAND_SHAPES`: curl per pose; `LID_FINGERS`: uneven curl per finger.
- Per body: `KNEE_FIX`, `LID_FIX` (person-space metres, -z forward), `LID_POLE` (elbow pole, x = out).
- Prop placement: `Car.BENCH_SPOT`; toolbox lid geometry `PaxProps.TOOLBOX_EAVE/RIDGE`.

## Tools

- Stills, both bodies: `powershell -NoProfile -File tools/acting_stills.ps1 [-Type WORKER] [-Still window|talk|thumb]`
  -> `export/acting/stills_<type>.png` (male left, female right; ~3 min). Read it before sending.
- Angle sweep: `--acting-sweep` (acting_demo.gd `_sweep_list`: roll/pitch per hand, `raw_aim` drops the
  built-in turns) -> picker page like `export/hand_roll.html`.
- Offset picker: `--acting-tune` (`_tune` entries [name, cm, shot]; PaxActing `tune_knee` / `tune_lid`),
  page via `python tools/make_tune_picker.py export/hand_tune.html` (edit ROWS).
  STILL_SHOTS: 1 profile across the bench, 4/5 knee, 6 both arms, 7 lid from the front, 8 from above.
- A short video of one part: `tools/render_acting.ps1 -Type WORKER -Suffix _check -Parts IDLE` [-Sex m|f] (pickup cut-in,
  that part, drop-off; ~5 min instead of 35). Boarding/alighting poses live in cutscenes.gd (`SILL`, `_diag`,
  `_alight_facing`, `_board_person`/`_alight_person`).
- Bones and proportions from the side: `tools/render_bones_side.gd` (header has the command).
- Frames -> one photo per sweep step: log `[sweep]`/`[tune] frame N ...`, then ffmpeg crop + scale.
- Options as photos, both bodies: `powershell -NoProfile -File tools/acting_photos.ps1 -Mode neck|tune`
  -> export/hand_neck/<m|f>_<option>_<shot>.png (neck: one per `NECK_STYLES` entry; add temporary ones to compare).
  STILL_SHOTS 9 upper body from the front, 10 his right three-quarter, 11 his right side (poor).
- **Frame review (the owner's favourite for motion, Dec 2026):** `powershell -NoProfile -File tools/acting_frames.ps1
  -Type EXEC -Idle call [-Shots 2,12] [-Len 7] [-Fps 10]` (~6 min) -> `export/acting/frames_<type>_<idle>.html`:
  every view (male/female x camera) in step, slider / arrow keys (Shift = 5) / Play / slow, a comment per
  frame (marked frames turn yellow), Copy -> "#k t=+1.3s: note" lines. The idle plays once in real time
  (`--acting-frames=<idle>`, 2 s sitting looking ahead first, 1.5 s after). In the Browser pane it needs
  `python -m http.server 8765 --bind 127.0.0.1` in export/acting (file:// opens as data: there: no images,
  no localStorage); in the owner's own browser the file works directly. Each view is a separate run, so
  the random people differ between views; the movement is the same. Before showing it, make a contact
  sheet yourself: `ffmpeg -start_number 18 -i m_2/%03d.jpg -vf "select='not(mod(n\,2))',crop=...,tile=8x2"`.
  STILL_SHOTS 2 head close-up, 12 straight on, 13 from behind (rear window).
- The full acting video (`render_acting.ps1` without -Parts) leaves out BAD/GOOD: they play at the drop-off
  in the alighting cut-in, with no mirror view (owner, Dec 2026). The acts stay in the code for a later
  mirror view of the drop-off; `-Parts ...,BAD,GOOD` still shows them.
- Older way: cut the move out of a `-Parts IDLE -Sex m|f` clip at 8 fps into a page,
  one card per frame with a "wrong" tick + comment and Copy (like export/neck_frames2.html); they mark the
  bad frames ("f21-f25 shouldn't be there"). For the final check: the move alone, male | female side by
  side, normal then half speed (export/acting/neck_rub_check.mp4). Render both bodies at once (two jobs).
