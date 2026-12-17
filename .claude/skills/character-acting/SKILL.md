---
name: character-acting
description: Everything about how people look and move in Skyfare (passengers and the driver; seated, standing, walking, on the stairs, at the car door, in the driver's room). Covers poses, gestures, idles, hands and grips, posture, body shapes, hair, clothes, worn things and carried props, plus the tools for showing the owner stills, frame pages and clips. Use before changing pax_acting.gd, driver_acting.gd, cutscenes.gd (people), tipsy_body.gd, elder_body.gd, home_body.gd, head_ring.gd, party_glow.gd, tourist.gd, pack_moves.gd, hand_aim.gd or people code in models.gd, before adding or changing a passenger type, when someone pokes through the taxi, floats, jerks or looks stiff, and before rendering acting stills or videos.
---

# People in Skyfare: looks, poses and movement

Learned over many owner rounds (Dec 2026). Read this page first, then only the topic files the task needs.
Plan + progress per passenger type: `docs/passenger_acting_plan.md`.

## Which file to read

| The task | File |
|---|---|
| A hand on something, a gesture, a reach, fingers, an elbow, a prop or bag in the hand or on the lap | [hands-and-props.md](hands-and-props.md) |
| Posture, turns, legs and feet, sitting, stillness, drunkenness, weight, the driver's room | [body-and-movement.md](body-and-movement.md) |
| Getting in or out, the stairs, the car door, someone poking through the taxi | [stairs-and-car-door.md](stairs-and-car-door.md) |
| Body shape, hair, beard, clothes, gloves, jewellery, glasses, lights on a person | [looks.md](looks.md) |
| Showing the work: stills, pickers, sliders, frame pages, clips, measuring | [review-tools.md](review-tools.md) |

By passenger type (where its lessons are): Worker, Exec = hands; Shady = body, hands; VIP = hands (bags, mask), looks
(gloves); Old-Timers = body (stoop, stick), looks (hair, beard); Android = looks (ring), body (stillness);
Partier = body (drunk in the seat), hands (at the mouth), stairs (TipsyBody), looks (glow); Tourist = hands (two-handed prop), stairs (pack off and on, PackMoves), looks (backpack straps).

## Before you start, every time

1. Both bodies, always: a pose that fits the man can float or sink on the woman, and the other way round.
2. Check reach first. Most "the hand floats / won't move" trouble is a target beyond the arm's length.
3. Measure instead of guessing (positions, reach, overlaps, turn directions): a headless run takes a minute, a wrong
   guess costs an owner round.
4. Look at the frames yourself before sending, at full frame rate for anything that moves.

## A new passenger type: where things go

1. The plan's rows (props, stairs, idle, lines) and the line texts in `i18n/strings.csv`; body models in `passengers.gd` ("m"/"f": check every one).
2. Props: `PaxProps.make` (bench) or a script of their own (`tourist.gd`, `party_glow.gd`) with the fit measured per body model.
3. `pax_acting.gd`: `BASE`, `IDLES`, `ACTS`, `TALK_HANDS`, `BENCH`; a new hand spot needs `_anchor`, `_aim_dirs`, `AIMED`, `HAND_SHAPES` and an elbow pole in
   `_place_hand`. Add the type to `EASED` so its gestures flow into each other.
4. Stairs: `cutscenes.gd` `_equip` + `_board_person` / `_alight_person`; the pickup wait in `fares.gd`.
5. Check: `acting_tour.py` (all bodies) -> grips with `--hand` -> stairs from the usual camera -> `--cut-cam-door` -> full video.

## How the owner works with you

- They judge stills, not code. Every change: stills of BOTH bodies of that type, then their verdict.
  No long video (`tools/render_acting.ps1`, ~35 min) until they approve the stills.
- Their numbers are literal: "3 cm up", "-160 deg", "15 deg down". Apply exactly, show again.
- "Right/left hand" = the character's own side. When a message names a hand that contradicts the
  thing it describes, say how you read it (once "right hand ... on the lid" meant the knee hand).
- When a direction is unclear or several values could fit: a photo picker beats guessing.
  Rows of 7-18 photos of ONE worker, one thing changing per row, current value marked "now",
  Copy button -> they paste `name = value`. Steps they liked: 10 deg (turns), 1 cm (offsets).
- Before showing a picker, look at two extreme photos yourself: if they look the same, the change
  isn't doing what you think (the elbow-pole lesson in hands-and-props.md). They noticed when it wasn't.
- **Directions in the owner's notes**: they correct themselves ("meant counter-clockwise", "meant the
  watch, not the sip"). Say in the reply which way you read "clockwise" / "left" (seen from where, whose
  left), so a wrong reading costs one message, not one render.
- Once the look is roughly right, go to the full acting video and collect notes there: the owner found still-by-still
  rounds on small details too granular.
- The owner judges from the standard game camera, uncropped, the same one as for every other passenger: no camera of its own.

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
- Rig: Finger*4 is the LAST JOINT, not the fingertip (tip = one more segment on); there is no Thumb4 (tip =
  Thumb3 + 0.8 x the Thumb2->Thumb3 segment). Aiming at Index4 put the pinch on the middle of the finger.
- **Palm and finger bones:** `Index1/Middle1/Ring1/Pinky1` lie inside the palm; the fingers bend at joints 2, 3, 4
  (the thumb at 1, 2, 3). Counting the "1" bones as fingers put them 13-35 mm into whatever was held.
- **Women are 8 % smaller** (`Models.FEMALE_SIZE` 0.92, as the person's own scale): whoever sets a person's scale
  multiplies by `Models.size_of(p)`. Spots tuned for a man need a second look for her (reach, head height).
- **Read bones after the IK.** In `pose()` (physics) `get_bone_global_pose` is the pose BEFORE the
  modifiers: the arm still hanging. Measure in the `skeleton_updated` callback (`_place_cup`) or use the
  BoneAttachments (`_arm_at`), one frame late but post-IK.
- **`Models.hold` sets absolute rotations from the upright pose**, so a hold cancels a stoop
  (the Old-Timers'): the "look at the
  phone" hold put their faces to the floor on the stairs. No holds on head or spine for a stooped body.
- `HandAim` lives in its own file because `Models` uses it: nothing `Models` depends on may pull in PaxActing or
  RideTalk (studio scripts then fail with "Identifier not found: Sfx").

## Working rules for the code

- Offsets that should follow a search result must be added to every return path (both the found spot
  and the fallback).
- Changing how the palm is found invalidates every angle picked under the old rule: convert or re-pick.
- Python edits that add a trailing comment to a line of a dict can swallow the next entry if they were
  on one line: re-read the edited lines.
- Don't edit scripts while a render that starts several Godot runs is going: the later runs load the half-made file and hang.

When you learn something new, add it to the topic file it belongs to (one bullet: what went wrong, what fixed it,
the constant or function to look at), not to this page, unless every task needs it.
