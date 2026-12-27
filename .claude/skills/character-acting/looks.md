# Looks: bodies, hair, clothes and worn things

Part of the `character-acting` skill. `scripts/models.gd`, `elder_body.gd`, `head_ring.gd`, `party_glow.gd`,
`pax_props.gd`.

## Wearables and clothes

- **Wearables on every body model**: names differ between models. The head mesh is `*_Head` (Casual_Head,
  Suit_Head...), eye materials are "Eye", "Eye_*" or plain "Brown" (F_Suit). Match by pattern and render
  both bodies of the type before saying it works (the earpiece was missing on both suits at first).
  Spots on the head (the ear): from the mesh itself, e.g. the outermost skin vertex at eye height.
- **Worn things belong to the look, not to the seat.** The gloves were put on in PaxActing, so they were missing
  while waiting and on the stairs. Put wearables on in `Models.person` (by `style`), and pass colours to
  props through the person's meta (`bag`), so every scene shows the same person.
- **Hands and what they rest on need different SHADES, not different colours.** Gloves exactly like the bag
  blurred into one shape on the lap in the dim cab; banning same-colour pairs was too much (owner: "don't do
  that"). Same colour is allowed, the bag clearly lighter (`Models.GLOVES` / `BAGS`, `vip_leather`). Judge
  it in a zoomed cab frame: the neutral photo light of `tools/render_outfits.gd` looks far clearer than the game.
- **Clothes refits** (the woman's hoodie = the man's refitted, hoodie.gd): slivers under the arms in the seated
  pose were NOT fixed by moving arm weights to the chest or by refitting underarm points with the body only
  (both reverted / no visible effect); they show where the sleeve folds at the bent elbow. Compare with the
  original code (git show HEAD:...) on the same still before blaming a new change.
- Hair that hangs goes through a bent neck. Physics made it flick up; a bun (or a short cut) solved it.

## Hair, beards and bald heads (the Old-Timers)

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

## The Android's ring of light (scripts/head_ring.gd)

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
- **The mirror decides the size:** the player sees the passenger a few dozen pixels tall. The temple light was close to
  invisible there. Crop the mirror inset out of a clip before calling a small light or prop done.

## The Partier's glow tubes (scripts/party_glow.gd)

- **Glow tubes** (`PartyGlow`): shaped to the clothes' surface, then smoothed; the back needs more clearance than the front.
  Filling a packed array that sits in a Dictionary through a cast copies it: assign the result back.

## Worn bags (the Tourist's backpack, scripts/tourist.gd)

- **A backpack on any body** (`Tourist._fit`): the back's rearmost cloth and the straps' line are measured on the standing mesh (`PartyGlow._standing`,
  `_skinned`, `_top_at`), kept in the Chest bone's space, made once per model. Smoothing a strap's line pulls it into the shirt: push every
  point out onto the cloth again afterwards, checked at both edges of the strap, not only its middle.
- Straps that come off are redrawn each frame (`Tourist.Pack.draw`): per strap worn round the body / hooked over an arm / hanging loose, blended.

## Thin things on a surface

- Thin things on a surface (a lamp, a display) need to stand several mm clear of it and of the dirt sheet over it, or
  they flicker.

## Faces that talk

- Lips and mouth are fitted per face by `Mouth`; brows, jaw and moustache are blend shapes on the head (`Mouth.HEAD_SHAPES`). Anybody new who speaks on screen needs a
  `Talker` child, and new takes need `python tools/make_lipsync.py`, or the mouth stays shut.
- Judge a face where it is seen: the driver's in the mirror, flipped and cut in half. Clips: tools/render_talk.gd, then `python tools/make_talk_page.py`.
- **A hole in the dress on the lap** (F_Formal seated, 2026-12-27): the middle column of the skirt's front followed the hips, its neighbours the thighs, so it sank into a V down to the seat.
  `Skirt` (skirt.gd, blend shape "seated") lays it on the thighs and loose on the seat, not glued to the legs (owner 2026-12-28); the cloth is two-sided. To see such holes, put a bright seat under the person in the studio (tools/render_couple.gd).
