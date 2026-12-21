# Getting in and out: the stairs and the car door

Part of the `character-acting` skill. `scripts/cutscenes.gd`; the Partier's own scene is `scripts/tipsy_body.gd`.

## Without poking through the taxi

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

## Hand-overs between grips

- Cut-ins: no gap between two IK holds. Riding up, the rail grip ran past the rail's end into the air,
  then the arm let go before reaching for the door: grips are clamped to the rail (`_rail_clamp`) and
  the door reach starts from the last rail spot (`rail_top` meta, per person for the couple).

## Types with their own way

- **The Android on the stairs:** no handrail and no phone, both arms straight down (`_sides_hold`), one move to the door handle. Flat
  hands on the thighs: `FLAT_UP` (height), `FLAT_TIP` (fingers tipped onto the cloth).
- **The Android at the car door:** the ring is wider than the head and cut through the frame. `cutscenes._ring_on` puts it out while
  ducking (0.15 s), and it lights up again once seated or standing (0.5 s). Anything else wide on a head needs the same check.
- **Sway on top of the normal walk** (the Partier's first version, `cutscenes._stagger` / `_weave`, replaced by TipsyBody):
  it turned the whole person over the feet; amplitude 0 at the doorway, the rail's foot and the car door, so the normal
  path and door code still fit. Good enough for a light wobble, too tame for drunk.

## Drunk on the stairs (TipsyBody)

- Whole-body moves = a score, not layered sway: keys per track over time, each foot planted until its next step
  (leg IK), hands given to named grips. `board()` / `alight()` read top to bottom like a scene.
- The stairs run ~21 deg off the perpendicular to the taxi: ground and car poses use the car's frame, the ride the stairs'
  frame. Mixing them put the passenger beside the doorway.
- Arms out needs feet apart; sideways leans and the tip backwards must be bigger than feels right (game camera is far).
- Weight (owner: "slower and heavier, especially hitting the door side or rotating"): stretch turns and knocks most
  (`DOOR_PACE`, `FLOOR_PACE` ~1.5-1.9), the head trails the turn, the knees give just AFTER the contact, slow recovery.
- **A knock has a shape** (owner, two rounds): speed up into it (`hit(t, values)` = a key reached at full speed), and then it THROWS THEM
  BACK at once: the head snaps back first, the body after it with a step backwards. Then the hurt (a hand to the spot, bent
  over it), a look at what hit them, a look at the right way, and only then the corrected move, slow and careful. Stopping
  dead against the post and leaning there was wrong. Measure the contact: forehead against the post's face, 1-5 cm.
- A raised hand comes up in front of the body (a stop at `chest2` on the way), not out to the side.
- **A hand that holds must carry the body.** The roof hand hung in the air because the body turned away further than the
  arm is long (8-29 cm short). `HOLDS` + `_pull`: while a grip holds, the body is drawn back within the arm's reach.
  The whole hand lies on the roof, the wrist at its edge (`roof` in cutscenes.gd).
- **Where TipsyBody meets the ordinary poses** (sitting down, standing up) the heading must be theirs (`out_th` from `_diag()`): a
  guessed 135 / 191 degrees made the whole body snap 10-20 degrees in one frame. The arms go over by `own` / `release`.
- **The car door sweeps past them as it shuts**: a hand left on its top gets folded into the shoulder. The near hand takes the free
  edge (`edge`), the palm on the outside, and pulls it shut.
- Hands by the open door: rest them on TOP of the frame and move them up and back towards the chest to let go; a straight
  path to the next grip goes through the window. Standing up out of the car: face outwards-back first
  (`TIPSY_AHEAD` < 0) and sit nearer the sill, or the head goes through the roof or the open door.
- Compare takes only with the same `--pax-seed`. Check both bodies, both car sides, `--cut-cam-door` and `--cut-cam-follow`.

## Something in the hand on the stairs (the Tourist)

- **An arm that holds something while walking** (Tourist.Carry): keep its IK on all the time, the target in the Chest bone's space. Fading the
  IK in and out over the walk's own arm swing is what looks like a rag doll.
- **The dot on the door panel** while they bend in is usually a knee (look at its colour), not the prop: sit deeper (`SILL_DEEPER`/`SILL_ELDER`). Getting
  out facing the car's nose while ducking puts a tall man's head through the roof edge: face out (`_diag()`), duck with `_tipsy_duck`, turn to
  `_alight_facing()` while shutting the door.
- **A bag never glides from the shoulder to the seat** (owner). `PackMoves` (pack_moves.gd, on TipsyBody's engine with `unsteady` 0.12) = strap
  off, round to the front, both hands on its sides, bend, throw, stand up, sit; getting out: out by its loop, into the other hand, the
  free hand shuts the door, on the back riding down. `BagMoves` = the Shady's sports bag: up by the handles, the other hand under its
  far end, in end first, a shove; out by the handles, passed to the other hand. Both extend `LoadMoves` (load_moves.gd: the body, the
  flight to the seat through a point inside the doorway, the drag out, the wide door). A new bag type = one more small file like these.
- **Bending at the door needs a step back first** (owner: they poked through the door). `LoadMoves.WIDE_OPEN` 1.3 opens the door to 108 deg. They step back on
  a landing made LONGER for them, all on one level (`LoadMoves.LAND` 0.32 m, `TYPES`): stepping a tread down and up again looked like jumping on and
  off (owner 2026-12-17). `_top` = where the stairs end, `_stand` = the spot at the car door (the same for everybody else). Boarding they stay at the
  outer end and reach the handle from there, lunge with one foot, then turn on `_stand`. The door closes back to the usual 1.0 while they sit.
- **Swinging a load from the back or side to the front**: give it a wide arc round the OUTSIDE of the arm (`PackMoves.ROUND`), never through it. A long
  bag crosses the front crosswise against the body and turns end first only once it is in line with the doorway.
- **A hand through a strap: prove it, then show it** (owner: "the hand doesn't go through it"). The hook alone only drags the strap to the arm. What works
  (`PackMoves.fetch`): the pack held STILL by the other hand with the strap hanging open, the hand starts short of the loop (`_in_loop(-0.24)`), goes in
  from the body's side outwards (`0.2`), and from then on the PACK follows the arm ("ride"/"up": it hangs on the spot of the arm the loop is at), so nothing
  can pull the arm out again. Second arm: the pack still swung out 35 deg on the first shoulder, the hand back into the gap, out through the strap, then it
  swings in. Straps damped (7/s) or they fly round the chest. `render_pack.gd -- out --strap` prints where the arm crosses the loop and the pack's speed.
- **A loose strap hangs by itself** (owner: it jumped onto the hand). `Tourist.Pack.swing` = a small rope simulation in world space: hooked on the arm
  at one point or free at both loops. The hand goes to the real strap and through it (`openN` -> `intoN`, `meetF`), then the strap follows the arm.
  Stop driving the load from the hands once it has left them (`LoadMoves._gone`), or its straps freeze in the air.
- **Room at the car door**: the landing is behind the doorway (person at z 1.0, the opening z 0.22..0.8), so anything held in front or on the
  car's side goes into the rear panel, unseen until you look for it. Turn along the car to handle a big thing, throw at a slant with the
  thing square to the opening, carry it on the side away from the car. MEASURE it: sample points of the prop in the car body's
  space each frame and count those inside the flank or the open door (30 cm deep at first, the frames looked fine).
- **Moves the car hides**: `tools/render_pack.gd` films them alone, both bodies from two sides (`out`, `--close`).
- Something to do on the ride (the photo): start after the first treads, be done before the door (12-88 % of the ride), the other hand on the
  rail throughout; the head and the prop turn to the side the usual camera is on, or nobody sees it.
- **Thin slivers on a cut door** (#35): the door cut can leave a 1-2 cm strip of trim on the door's front or back edge; when the door opens it hangs off it like a whisker. `TaxiDoors.build_outline` option `sliver` (metres; the cruiser uses 0.04) keeps such strips on the body. Look for it on the free (back) edge first: doors hinge at the front.
- **A window that leans in (the cruiser)**: a straight inner cut (`x_min`) cuts the glass where it leans in past that x, so the top of the window stayed in the frame when the door opened. `build_outline` option `lean` = [y, x_top] tilts the inner cut above height y; `inner` = [depth, material] gives the door a body (inner panel + walls on the cut edges) and `TaxiDoors.furnish` adds sill, armrest, handle, pocket and speaker, each placed by a ray against the skin at its own height (car sides narrow towards the window: on one flat plane the sill and handle poked through the paint). Check the door shut from outside too.
