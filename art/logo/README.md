# Logo taxi: 3D model, vector taxi and backups

This folder is not imported by Godot (`art/.gdignore`), so nothing here goes into the game.

| File | What it is |
|---|---|
| `skyfare_taxi.svg` | The taxi the game's logo uses: traced from the 3D model into smooth vector shapes (Bezier outlines, gradient fills, soft shading and reflections, blurred glows), so it scales without pixel steps. `tools/make_logo.py` copies everything between its `taxi:begin` / `taxi:end` marks into `assets/ui/skyfare_logo.svg`. Generated: don't edit by hand. |
| `skyfare_taxi.glb` | The logo taxi as a 3D model for Blender or any other 3D program: every part is a named mesh (paint, glass, screen, lamp, gold_*, pod_*...), TAXI is real letter geometry, and `logo_camera` is the logo's camera. Materials are plain stand-ins (part colour; the lights glow). The neon look itself (studio-light reflections, rim light, halo) only exists in the Godot shaders of `tools/logo_taxi3d.gd`. Mesh resolution is halved (~3 MB). |
| `backup/` | The logo before the 3D retrace: the hand-drawn SVG taxi (`skyfare_logo_v1_handdrawn_taxi.svg`), a PNG of it, and the `make_logo.py` that built it. |

## The source

The model is made by code, not by hand: `tools/logo_taxi3d.gd` builds it from the numbers in
`tools/logo_taxi3d.json` (body sections, cabin, lamp, pods, softboxes, halo, camera `view`).
Render it with Godot 4.7.2 (the console exe from CLAUDE.md as `$g`), not headless:

    & $g --path . --script res://tools/logo_taxi3d.gd -- preview out.png 3      # the approved logo look
    & $g --path . --script res://tools/logo_taxi3d.gd -- shade out.png 3        # lit, transparent background
    & $g --path . --script res://tools/logo_taxi3d.gd -- id out.png 6           # every part one flat colour
    & $g --headless --path . --script res://tools/logo_taxi3d.gd -- glb art/logo/skyfare_taxi.glb

- The number is the scale of the 2000 x 690 reference frame (3 = 6000 x 2070 px).
- `--crop=x,y,w,h` renders only that rectangle of the frame (in reference px), for example
  `--crop=1550,180,450,250` for the car alone.
- An `.rgba` output name writes raw pixels instead of a PNG (for the vector tracer).
- `tools/logo_taxi_fit.py` solves the camera against the reference picture's `fit_points` (writes `camera`).

## The vector taxi

`tools/logo_taxi_trace.py` (plain Python, no extra packages) turns renders of the model into
`skyfare_taxi.svg`. Its header explains the method; in short: every part is split into pieces with
Bezier outlines and a fitted gradient, soft shapes on top rebuild the shading and each studio
light's reflection, and blurred silhouettes make the glow behind the car and the neon bloom over it.

    python tools/logo_taxi_trace.py --render --fit-glow --check   # after the model changed (renders ~2 min, not headless)
    python tools/logo_taxi_trace.py --fit-glow --check            # again from the last renders in export/logo_trace/
    python tools/make_logo.py                                      # into assets/ui/skyfare_logo.svg
    & $g --headless --path . --import                              # the game picks up the new logo

- `--fit-glow` weighs the glow layers against the 3D render (saved in `tools/logo_taxi_glow.json`);
  the committed SVG is a `--fit-glow` run. `--check` prints how far the SVG (drawn the way Godot
  draws it, `tools/svg_raster.gd`) is from the render; `--bg` adds the dark background; `--out` another file.
- The renders it uses are extra `logo_taxi3d.gd` modes: `base` (paint without lights), `rim`,
  `streak` and `refl --box=<softbox>` (one light alone, black elsewhere).
- Only what Godot's SVG importer (ThorVG) draws is used: paths, linear and radial gradients, clip
  paths and Gaussian blur (no blend modes). About 300 KB.
- The tracer frames the default JSON's view: `CROP` (the car) and `VIEW` (the SVG's frame) are
  reference pixels at the top of the script; change them for another framing.

## Other logo formats

Copy `tools/logo_taxi3d.json`, change its `view`:
- `yaw_deg`, `elev_deg`, `dist`, `roll_deg`, `fov` move the camera;
- `centre_px` says where the car lands in the frame;
- `frame` sets the picture size in px (default `[2000, 690]`; for example `[1000, 1000]` for a square icon).

Then render with `--data=res://path/to/copy.json`.
