# Review tools: stills, pickers, sliders, frames, clips

Part of the `character-acting` skill. Short to long: studio photo (seconds) -> cab stills (~3 min) -> frame page
(~6 min) -> one-part clip (~5 min) -> full acting video (~35 min, only once the owner approved the stills).

## Commands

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
- Tools: `tools/render_elder.gd` (studio photos: `--heads`, `--walk`, `--front`, `--close`, `--young`);
  `python tools/acting_tour.py ELDER --models 0,6` -> export/acting/poses_elder.html (every act and idle, both bodies).
  Grips: add `--hand L` (or R): close photos of that hand from the front, above and both sides; `--only "idle check,BOARD_1 at 42"` = only these.
- Quick check of a pose: all 11 bodies in a row, front and side, orthographic, in a throwaway scene (a few seconds).

## Fine details: model them separately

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

## Measuring

- **Find the ragdoll moments by numbers** (`python tools/limb_check.py <log>`, its header has the few lines of temporary game code
  that write the log): turn speed of every limb part, as seen from the chest, at 30 fps. Natural reaches stay under ~450 deg/s;
  over 600, a one-frame jump, or a wrist bent over ~60 degrees looks broken. Headless, about a minute for both bodies. It found
  snaps of the whole body nobody had noted. Then look at those moments on film: numbers say where, not how it looks.
- Mark every line of temporary code with `# PROBE` and delete by that mark (cutting "up to the next function" once took new
  functions with it).
- Overlaps can be measured headless by skinning vertices by hand (mesh baking fails there): no render needed.
- **To see where a prop is**, tint it a flat unshaded colour for one still (temporary material_override).

- **One small moment as frames** (a hand into a strap): `python tools/strap_frames.py` -> export/acting/frames_tourist_strap.html: studio film with two close
  cameras on both bodies, slider, comments, a label per stage. Anything that hides the hand (the neck camera) left off. Copy it for the next such moment.
- **What goes through what at the car door**: run the demo headless with `--pax-acting=<TYPE> --acting-parts=NONE --pax-sex=m|f --acting-clash`: lines
  `[clash] in/out <s> car: | door: | bag-car: | bag-door: | bag-person:` with the limb, the spot and the depth (tools/clash.gd, triangle against
  triangle; clash_watch.gd). ~1 min for both bodies. Under 3-4 cm on a hand is a hand touching; a palm on the door is meant to be there. "car" also holds
  the cab's lining and the bench, so a few cm where the bag lands is the cushion. It can't tell a worn strap from a fault, so film too.

- **Through the car door or the taxi's side**: `--pax-acting=<TYPE> --acting-parts=NONE --door-poke`, headless at 10 fps (tools/door_poke.gd): people, props and worn things, cm out on
  the other side. "leg ... shell" is always there (feet by the partition). Then look at 12 fps frames from `--cut-cam-tail`: a fingertip in the window shows only there.
- **Hands and arms inside things**: `--hand-check` (tools/hand_check.gd: depth of each hand, forearm and upper arm in the legs, body, partner, seat, bag, every frame,
  after the arm IK), then `python tools/overlap_list.py <ride logs> [<in/out logs>]` -> export/acting/overlaps.html: the owner's list to tick fix / fine. Under 2.5 cm is touching.
  The logs must come from the same scripts, `--pax-seed` and 6 fps as the frame pages (frames are matched by the lines' labels).
  Quick version, every held pose of a type: `--acting-still=window --acting-tour[=BOARD_1,idle] --hand-check --hand-check-cab --hand-check-tour`
  (headless, 6 fps; `[tour] pose` lines name the pose, one look per pose once settled; `--acting-tour-part=1/3` = a third of them). Photos from the frame pages' cameras: `--acting-cam=14` with the tour.

## What to look out for

- **Force the body model** in review renders: `--pax-model=<PEOPLE index>` (fares.gd), `acting_stills.ps1 -ModelM 2 -ModelF 7`;
  otherwise a type with two models per sex shows whichever the dice picked.
- **Close review camera** for carries: `--cut-cam-close` (cutscenes.gd) follows the passenger on the carrying
  hand's side; it ends up inside the car body once they sit (review only).
- **Acting nobody sees is wasted**: boarding lines play in the cab close-up (Fares `_cab_scene`), so check a
  BOARD gesture there too (`--test-fare --pax=<TYPE> --hello=<n>`): knees and hands in frame, subtitle off them.
- **Review renders**: the police can stop the cab mid-video (a wanted passenger): the `--pax-acting` demo turns
  the police rule off. Check the durations and a contact sheet before sending.
- **Full videos need ~2.5 GB free** for both bodies (AVI + MP4): a full disk cuts the recording off with no clear error.
- **One body, one pose, close up**: `tools/render_cross.tscn` (folded arms; `--fov=13` = the hands only, `--frames` = folding and opening at 15 fps).
  It also prints how deep hands and forearms sit in the body, read from the skinned meshes after the arm IK: copy it for the next such pose.
- **The couple's studio**: `tools/render_couple.tscn` (run the scene, not the script: it needs the Sfx autoload), options in the script's header: every moment of every line from four
  sides -> export/acting/couple. Draws only the photos and runs with `--disable-vsync`: 20 poses in 10 s instead of 10 minutes; do the same in any new studio.
- `--cut-cam-close --cut-cam-her` = the couple's woman on the stairs, close, from her bag's side.
- **One seated person, one line, alone**: `python tools/make_lap_page.py [--type ELDER] [--line BOARD_1]` (~40 s) -> export/acting/lap_<type>_<line>.html: both bodies, four
  sides, play / scrub / notes. The numbers (cm over the cloth, wrist bend) go to export/acting/lap/*.txt. The player itself is tools/player_page.py: use it for any new page.
- **Hands on the handrail**: `python tools/rail_check.py [TYPE:m|f ...]` (3 at a time, ~40 s each three): cm over the rail, the palm's angle, close-ups in one sheet.
