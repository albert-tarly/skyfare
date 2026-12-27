# Body, posture and movement

Part of the `character-acting` skill. Poses come from `Models.pose` + extra bone turns; per type: `pax_acting.gd`,
`elder_body.gd`, `home_body.gd`, `tipsy_body.gd`.

## Turns, legs and feet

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
- **Knees in a turn** point halfway between where the hips and that foot point (`TipsyBody._legs`), or the planted leg twists.
- **Feet on the floor:** the models' soles lie up to 0.9 cm under their origin and the Walk animation puts the heels
  1.4-2.1 cm under. `Soles.keep(person)` (scripts/soles.gd) lifts the body per frame; add it to anyone standing or walking.
- **Turns past 180 degrees:** `lerp_angle` takes the shorter way. A facing tuned a bit past straight out flipped the
  boarding turn to go round by the rear; `_turn_out` in cutscenes.gd always goes by the taxi's front.

## Head and seat

- **Head turns**: `look` = Vector2(x = to their LEFT, y = down), radians shared by chest/neck/head. An
  exact aim at a point computed from geometry tipped the head far too much (the eyes do part of it in
  life): keep hand-tuned look values.
- **Seat place per type**: `Car.SEAT_SHIFT` / `Car.seat_for(type)` moves a passenger (and their bench
  prop) along the bench; the boarding cut-in (`_door_pose`) ends there too.

## The Old-Timers: stoop, stick and walk

- `scripts/elder_body.gd` (`ElderBody`): `wear()` reshapes the meshes once per model (hump, neckline, bust, belly,
  straight trousers, bun, beard, loose neck); `posture()` is the stoop, on top of any pose; `Stick` = stick, planted
  feet, arm IK and walk; `Waiting` = standing at the pickup. Glasses: `PaxProps.wear_specs`.
- **A stoop is spread up the spine**, most of it in the chest and neck (`STOOP`), little at the waist: bent at the waist
  it read as "bent", not old. Spine turns ADD UP along the chain, so the head needs a big turn back to look ahead.
  The head also moves down and forward (`HEAD_AT`), shoulders roll in (`SLUMP`), arms hang forward.
- A hump is low, wide and gentle. Small and high = "a bag or a ball".
- Walk: stick first, then one foot, then the other; deeper lean (`WALK_LEAN`), stick well ahead (`STICK_AHEAD`).
- A slow walker breaks fixed timings: the building door shut on them. Scale by `_walk_speed` (cutscenes.gd).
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

## The Android: stillness

- **Stillness is the acting:** the body doesn't jolt on bumps, only the head moves, at one speed (`SNAP`) and then stops
  dead. `cock` = head tilt, `dip` = nod. `LEVEL` is the head pitch that looks straight ahead on the upright back; without
  it the head droops.
- **Upright while the cab tilts:** measure the torso against the world, don't trust the formula. The pitch was only half
  cancelled until the factor became 2.

## The Partier: drunk in the seat

- **Drunk = late, not random** (`_drunk_step`): the body follows the car through a soft spring that overshoots, plus a
  slow circle; the head hangs a little behind it; blinks are long. Hands travel in an arc with a small wobble that
  dies out on arrival. Nothing shakes fast.
- **Events** (`PaxActing.event("sick" / "there")`, called by Fares): a timed pose laid over
  whatever line or idle is on; the bump grab is skipped while it lasts.
- Not everyone braces the same on a bump: the Partier is late, the Tourist saves the camera first (`_stance`, the `_bump` branches).

## The Tourist: never still

- Upright (`slump` below 0), short gaps between idles (`IDLE_GAP_TOURIST`), big head turns. `side` in a stance = leaning over to their window
  (hips and chest share it, the head gives part back). An idle that aims somewhere picks a new direction each time (`_aim_out`).

## The driver in the room: standing, reaching, sitting (scripts/home_body.gd)

- **Work poses out from the body, don't tune them per model.** `bend_for` finds the bend with which the hand reaches,
  `fit` closes each finger until it touches the thing (`FoodShape` = its outline), `_tired_fit` searches bend and nod
  until the elbow lands on the knee AND the chin on the fist. All 11 bodies then come out right at once.
- **Jerks:** a hard reach limit drops the body in one frame (use a soft minimum, `_height`); a look target that
  switches turns the head in one frame (ease it); an arm stretched past its length flicks the elbow. Film at 60 fps:
  a 20 fps clip looks shaky by itself.
- **Moving a hand or prop for a better view moves it into something else.** After each such change measure hand,
  forearm and prop against the walls around them, every item, both sexes. In a narrow space point the elbow down.
- **Relaxed sitting:** elbows down by the sides; pointing outwards looked tense. Tired = straight forward, no lean to
  the side (owner). Arms left hanging beside someone on a bed go into the mattress.
- **Two people, one line** (the couple): every line has an act for each of them, key + "/1" (right seat) and "/2" (left seat), so the one who isn't talking reacts.
  Touching the partner: the bench is wide (about 1 unit), so the toucher leans over (`side` around -1.3) or both slide closer (`scoot`, m); check the reach line the studio prints.
- **Knees swinging sideways when lying or sitting with the legs out** (capsule, owner 2026-12-26): a knee told to point "forwards" has nowhere to go once the leg itself points forwards, so only the small outward part was left. `TipsyBody._legs` turns that direction upwards as a `held` leg comes level.

## Walking

- **Anybody walking more than two steps uses the models' own "Walk" animation** (owner 2026-12-26). Steps worked out from formulas looked robotic, and
  tuning them (lower hips, soft knees, more roll) made them look drunk: the owner compared them with the walk to the stairs, which is that animation.
  `Gait` is for shuffling and turning in small spaces only.
- **How it is laid over planted feet** (`PadMoves.stroll`, `_read_clip`, `_walk_over`, `_carry_on`): the way is cut into whole steps (`STEP`), the animation runs by
  the distance covered, each foot goes from one real place to the next by the animation's own curve, so nobody slides (under 3 cm in 0.1 s). Back, arms
  and head come from the animation; a hand that holds something keeps it.
- **One straight line** to where they go; no corner points unless something is in the way. A foot opens towards the way, then they set off while still turning. Into a last turn
  the foot on that side comes last (`stroll` adds or drops a step), or the legs cross.
- **Feet glued together everywhere** = the stance, not the walk: `TipsyBody` takes the ankles from a pose with `together` 1 (11 cm apart, for the narrow stairs). `PadMoves._init`
  puts them back to `STANCE` (24 cm, x size). Look at the base pose first when something is wrong in every scene.
- **A hop lands one foot first**: the `split` track (one foot ahead of the other); set it back to 0 before they sit, or both feet slide.
- **Measure**: `& $g --headless --path . --script res://tools/station_check.gd -- --at=fuel|food|pod --model=9` (a few seconds: ankles and knees apart, hips' height, sliding, jumps).

## The driver at the stations (station_act.gd)

- **Out of a seat = legs with the hips**: `held` / `ahead` / `lift` / `tip` tracks carry the legs while they hang off a seat, lie on a mattress or sit on a stool;
  planted feet with leg IK only once a foot stands.
- Places are in car space at the top of station_act.gd, and the props' own sizes come from `services.gd parts()`: change the prop there and the pose follows.
- Judge with the player page, both bodies: `python tools/make_station_page.py` -> export/acting/stations.html.
- **Asleep in bed** (`Sleeper`; owner 2026-12-27: straight with the knees up was robotic): `sit` must be 0 lying down (0.12 lifted the thighs), thighs back until the heels touch, one leg rolled out with
  the knee over, head turned, a hand on the belly, eyes shut. The duvet's height comes from the skinned body itself; guessing the feet from the bones left the boots poking through.
