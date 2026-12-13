---
name: pax-hand-posing
description: Posing a seated passenger's or the driver's hands, arms and fingers in Skyfare (hand on a knee/thigh, on a prop like the toolbox lid, gestures, thumbs up, elbow placement), or tuning PaxActing anchors, wrist turns and finger curls from owner feedback. Use before touching pax_acting.gd hand code or rendering acting stills.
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
- Cut-ins: no gap between two IK holds. Riding up, the rail grip ran past the rail's end into the air,
  then the arm let go before reaching for the door: grips are clamped to the rail (`_rail_clamp`) and
  the door reach starts from the last rail spot (`rail_top` meta, per person for the couple).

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
- Motion the owner should judge: cut the move out of a `-Parts IDLE -Sex m|f` clip at 8 fps into a page,
  one card per frame with a "wrong" tick + comment and Copy (like export/neck_frames2.html); they mark the
  bad frames ("f21-f25 shouldn't be there"). For the final check: the move alone, male | female side by
  side, normal then half speed (export/acting/neck_rub_check.mp4). Render both bodies at once (two jobs).
