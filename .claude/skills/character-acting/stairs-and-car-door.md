# Getting in and out: the stairs and the car door

Part of the `character-acting` skill. `scripts/cutscenes.gd`; the Partier's own scene is `scripts/tipsy_body.gd`.

## Everybody's way in and out: SitMoves (sit_moves.gd, owner 2026-12-22)

- **Nobody ever leans to the door** (owner, three rounds): they walk upright, or in their usual stoop, until the handle is within the hand's reach. The spot is
  computed from their own arm (`TipsyBody._reach_spot`), the handle `REACH_OUT` to the side of the shoulder (straight ahead, a low handle folds the forearm
  through the belly). When the handle was too low for that, the landing went down (`LAND_Y`), not the back. Check: `--door-lean`; the back stays under ~5 degrees.
- The door starts moving only once the hand has closed on the handle.
- **Getting out is its own scene, never boarding backwards** (owner: "flies out of the seat like a magician"): swing round on the seat's edge, legs over the sill
  one at a time, a beat with both feet down, up with the hands off the thighs, walk clear of the door's swing, turn back, shut it, go.
- **They sit down properly** (owner 2026-12-23: "only the very edge of their bum touches the edge of the seat"): hips at `sit_x` 0.52 (the cushion ends at x 0.63), the same getting out.
- **Nothing through the car door** (owner 2026-12-23). Measure with `--door-poke`: a door is a thin shell, `--hand-check` can't see an arm that passes through it.
  What helped: the door opens wider (`SitMoves.WIDE` 1.3; its window leans back over the opening), they step back out of its swing opening and shutting it
  (`_back_off`, `CLEAR` 1.42 m from the hinge), a case is held back from the taxi's side meanwhile (`aside`), the hand on the outside of the edge is flat
  (curled fingers went through the glass), the inner grip is under the window line and lets go before the door is shut.
- **A hand takes the door at the person's own waist** (owner 2026-12-23: relaxed, proportionate to their height): `TipsyBody.waist` (their Abdomen bone, lower for the
  Old-Timers) is the height of the "handle" and "edge" grips. An arm too short for its target only points at it, which lifts the hand to the chest: `_level_with` keeps the
  height, and nobody reaches before the door has swung into reach (`half` 0.75 in SitMoves.sit_out).
- **Someone sinks to the floor for no reason = a planted foot is somewhere else** (`TipsyBody._height` lowers the hips until both feet reach). The Partier did the splits at the
  car door: a leftover clamp kept his feet on the stairs' top after the door scene moved to the landing (removed 2026-12-23). A pose that drops shows in `--door-poke` as "trunk shell".
- Bags are thrown in from the landing, bending down inside, before sitting down (Worker, Tourist, Shady).
- Numbers: `Cutscenes.board_fit` (tools/stairs_studio.gd moves them live). Look from the tail: `--cut-cam-tail`.

## Without poking through the taxi

- Between the roof and the open door there's only a narrow gap. Each fix by eye moved the problem: upright = through the
  roof, ducked = through the door window. The usual cameras hide the spot: film with `--cut-cam-door`.
- **Measure, don't guess.** What settled it: temporary code in cutscenes.gd that, each frame, draws a segment from the
  head's centre to each head vertex (posed), intersects it with the taxi's and the door's triangles, and prints the
  depth in cm per phase. Headless with `--fixed-fps 30` it takes ~40 s, so sweep the constants (16 runs, 4 at a time),
  then film the winner once. It covers only the vertices you give it: check hands, knees and props on film.
- Levers: `board_fit` lean (the back bowed out under the roof), sit_x / sit_z (the seat's edge), gap_x / gap_z (standing in the opening), `Car.SEAT_SHIFT`
  (final seat; + is towards the RIGHT side, which is the near door when seated on the right, so "deeper" for that seat is negative).
- Check both directions and both bodies.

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
- **The dot on the door panel** while they bend in is usually a knee (look at its colour), not the prop: sit deeper (`board_fit` sit_x). Getting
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
- **The car door's spot is not the stairs' top** (`_stand` vs `_top`, ~0.6 m apart since the wide landing). Whoever rides down must first walk over to `_top`: the Tourist and the Shady rode from `_stand` and went down outside the rail (`LoadMoves.leave` = the way over, set in `_pack_times`).
- **A carried bag needs its place set on every frame before its own moves start**: `_bench_move` returned early when getting in, and the Shady came out of the building empty-handed (the bag only appeared at the car door). Film from the building door, not from the car.
- **A bag held by a score of keys can drift out of the hand**: its handles were 0.79 m from a shoulder whose arm and hand reach 0.58. `BagMoves._lifted` raises it into reach (`inF` / `inN` = which hand holds it); pulling it in sideways would put it in the leg.
- **Hand on the rail, both ways, for everyone with a free hand** (owner 2026-12-23). Not: the Exec (case + cup), the Android (arms at the sides), the couple's woman (bag strap). The Streamer gestures only while walking; the Tourist takes the rail coming down once the first strap is on. Riding down, 0.2 m ahead is also lower and 14 cm out of reach: `_rail_reach` slides the grip back along the rail until the arm gets there. The usual camera hides such a gap: measure the knuckles to the rail (about 5 cm = held).
- **One long stride back from the door makes them dip** (the hips drop until both feet reach): several short steps instead.
- **"Leans metres into the void and glides back"** (owner 2026-12-23; Shady, Tourist, Partier): two causes. (a) A score of moves must START where the
  person really is: the bag carriers' began at the door spot, 0.56 m from the stairs' end, and jumped there in one frame (`LoadMoves.come_from` / `come_th`).
  (b) A held spot out of reach pulls the body after the hand: `TipsyBody.DRAG` caps it; put the feet nearer, let go before sitting.
  Check: `--body-glide` (30 fps headless) then `python tools/body_glide.py <logs>`.
- **The taxi hovers 10 cm lower at the stairs for the Old-Timers** (`Cutscenes.ELDER_LOW`, owner's idea): `_land_y()` instead of `fit.top_y` everywhere.
- **"Like a spider", crossed steps to the driver's door, then a jump back** (owner 2026-12-24, Worker): the moves are written before the
  taxi has glided in, and the handle was measured on the taxi where it still WAS (up to 2 m off, depending on the stop). Everything planned
  from the car now runs inside `Cutscenes._parked()`. Any new moves measured on the car go in there too.
- **Steps are worked out, not written** (`Gait`, `TipsyBody.on_feet`): hand-timed steps fit one distance and one body; anything else crossed
  the feet or left them behind, and the hips follow feet left behind down to the floor. Write the body's way only, give each walk the time
  its length needs (`SitMoves._walk_time`), and let it go FORWARDS (heading along the way first): half a metre sideways in 0.5 s looked like a jump.
- Test at several stops (`--pax-seed=1..9`), both sides (`--cut-side=r|l`), once in real time: one seed hid this bug for a day.
- **Few, long steps** (owner 2026-12-24: "many short quick steps"): `Gait.WORTH` = how far off its place a foot must be before it steps, `Gait.swivel` =
  a standing foot turns with the body, `SLOW` / `FAST` = s per step. About 10 steps in, 10 out; check `[steps]`: none under 0.36 s.
- **No detours, no circles**: turn while walking on, and always the short way round (headings are plain numbers: 25 to -205 is most of a circle).
- **One-frame whips** (owner 2026-12-24, Tourist and Shady before sitting down): two headings keyed almost at the same time. `SitMoves.sit_in` wrote its
  walk-to-the-gap turn although they stood there already; the Partier's `top + ALONG` key lands late (written under RIDE_PACE). Check `[glitch] ... turn`: none.
- **The Exec's door is powered** (owner 2026-12-24: they walk into a door that is already open and walk away from it): it opens while they ride up
  (cutscenes.gd `POWER_LEAD`, `POWER_OPEN`), sit_in gets `door: open`, `shut: power`; out = `then: past`, the door shuts itself behind them. No hand on it.
- **The Streamer's panorama** = one full even turn on the spot (sit_moves.gd, "look"), riding down since 2026-12-25 (owner: saves time;
  `SELFIE_RIDE`): the moves go on till the bottom, their `origin` moves with the treads; it ends `LOOK_REST` early or the last step twitches into the walk. The 22 deg version was too little: the owner missed it.
- **No sidesteps** (owner 2026-12-24, the Streamer: "turn towards the nose and walk forward"): first round to the way they go, then walk, then turn to
  the thing (`SitMoves._set_off`); out of the opening door's way = one step straight BACK (`_back_off` along `BACK_TH`), never aside; the turn with the
  back to the seat only once they are in the gap. They shut the door from a spot already back by the stairs (`_shut_spot`), without moving. A look round
  (the Streamer's view for the chat) = the full turn above, on the spot. Check `[path]` "side" (m at 50-130 deg to the way they face): 0-2 cm,
  the bag carriers up to 17 while they swing the bag in.
- **A hand on the car door** (owner: "hanging in the air near the door"). Three causes: the grip was worked out from the OLD car's side (now `_door_skin`,
  measured on the real door: measure again when the car changes); the door was moved AFTER the hand (`_car_door` goes before `frame()`, always); the
  spot was beyond the arm. `TipsyBody.meet(w, grip, door key)` fits the door to the hand: how far open it is when they meet and when the hand lets go
  (the last bit swings by itself). `_reach_spot` / `_handle_spot` = where to stand for it. Check `[hold]`: 0-3 cm on every frame.
  The `size` track must be applied in `_body()`, before the arm is measured.
- **Square stairs** (owner 2026-12-24: "closer to perpendicular", more of the doorway in view): they slanted 34 deg because the
  taxi's middle stopped opposite the doorway while the stairs meet it by the tail. The taxi now stops `AHEAD` (= `LAND_STAIRS`)
  further on; `STAIR_RUN` 3.1. Headings in LoadMoves that mean "along the stairs" go through `_on_stairs(th)`, the walk to
  their top through `_to_top(a)`: never fixed car headings.
- **Onto the first tread**: the walk clip snapped to feet together in one frame; `_hold_pose` blends out of the stride over `STRIDE_OUT`.
- **Things on the bench** move with it: `BENCH_DROP` / `BENCH_BACK` belong in every bench spot (`Car.pack_spot` had missed them,
  the pack floated 10 cm).
- **The couple's second person waits on the landing** (`WAIT_AT`, owner 2026-12-24), riding up `STEP_BACK` treads behind: walk straight on, then turn; coming up closer they bumped, turning first made a sidestep.
- **Flicker = two faces at one height.** A tread at rest overlaps the next by 8 %: the one hidden under the landing must lie lower (`UNDER_DEEP`). Check the stairs standing still as well as running.
- **A hand on the handrail lies over the TOP of it** (owner 2026-12-26: beside or under it, nobody can tell in the dark that they hold it). `_rail_dirs`: fingers
  over the rail and down its far side, palm down. Three things kept the hands off it: the spot was 4 cm inside the rail as drawn (`RAIL_SIDE`), the way from
  wrist to knuckles was guessed as a straight line (`TipsyBody.knuckles` measures it: a grip with a fifth entry, "exact"), and going down the rail is 2-4 cm
  out of reach (`DOWN_DROOP`: the wrist higher; `TO_RAIL`: they stand up to 4.5 cm nearer). Check all types: `python tools/rail_check.py`.
  Not on the rail on purpose: Exec (hands full), Android, the couple's woman with her bag strap, the Streamer's selfie on the way down.
- **Down the stairs right away** (the couple, owner 2026-12-26): no shuffling into place first. `TipsyBody.step_on` finds the step nearest the way's end, the stairs start
  there, and the rest of the turn is done riding (`sit_out` `then: "ride"`). A step's `at` is in the stairs' (a, b), not car x / z: mixing them left a foot behind.
- **A hand that jumps for one frame** (`[glitch]`): a search that stops at the first step without gain halts too early where the first candidates are one clamped
  spot (`_rail_reach`: 30 cm at the rail's end); a grip right at the shoulder has no direction, so keep the last one (`TipsyBody._move_arm`). A body nudge computed in
  a loop adds up: cap the sum (`_most`), not each step.
- **Grip spots are measured from the thing, never from the person**: the rail spot hung on the person's own position moved along when they were nudged towards it.
