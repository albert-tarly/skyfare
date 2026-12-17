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
