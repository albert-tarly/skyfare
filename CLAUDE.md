# Skyfare: brief for Claude

"Skyfare: Neon Dispatch" (title since 0.7.0; saves pinned to app_userdata/Skyfare by
`config/custom_user_dir_name`, keep it): flying-taxi survival sim in a 600-floor smog megacity. Godot 4.7.2, GDScript,
everything built in code (no hand-made scenes or assets yet). Target: commercial Steam release.
Read this file first; open only the scripts the task needs (see the map below) to save tokens.

## Working with the owner

- Not a programmer or 3D artist. After each change, say in plain words what changed and what to test.
- Flow per task: do it -> verify yourself (below) -> owner playtests -> commit only when asked
  (commit messages in English, end with the Co-Authored-By line from the system prompt).
- Owner may write in Ukrainian; answer in the language they used.
- Owner likes: arcade weight/speed of forward flight, snappy strafe/climb, thick smog where nothing is
  visible, sonar, messy traffic. Asked twice for "more danger" in the smog. Don't undo these unasked.
- Requirements, decisions still open and milestones: `TASK.md` (official version, wins over Notion; owner, 2026-12-17). Read it before
  designing a new feature; when a requirement changes, update it there and add a dated line to the Notion decision log.
- Playtest feedback collected before a "go" goes into `docs/playtest_notes.md` (cause + planned fix; delete the row when fixed).
- Non-critical ideas the owner drops in chat go into `docs/ideas.md` (numbered, not started until they set the order).
- Keep the Notion decision log and roadmap current (see Notion below), briefly.

## Commands (PowerShell; `$g` = Godot console exe)

`$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"`

- Script errors: `& $g --headless --path . --quit-after 240` (after adding a class_name or editing the CSV, run `--import` first)
- Ride loop: `& $g --headless --path . --quit-after 4500 -- --new-game --test-fare` -> check `[game]` lines
  (the stairs cut-ins add ~20 s per ride)
- Days/lease/firing: `... -- --new-game --fast-clock=1000 --auto-traits` (headless frames run faster than real time)
- Needs: `& $g --path . --quit-after 1100 -- --new-game --test-needs` -> `[test]` lines (refuel, eat, sleep, nap, tow, totalled + crash scene; the station scenes play in full, ~17 s each)
- Police: `& $g --headless --path . --quit-after 12000 -- --new-game --test-police --lang=en` -> `[test]`/`[police]` lines
  (damage stop paid, speeding stop bribed, drive off (HEAD_START: the stop's cruiser lags for 6 s) + 4 s full-throttle run, then stop + bust + impound receipt (the exact second of the bust shifts with headless frame rate), smog hide -> warrant + smog cut-in, shallow-smog chase (they dive), suburbs chase -> busted, low in the smog bank by the suburbs -> busted, hovering over a roof -> busted, manhunt -> jail);
  `--test-police --police-scene=smog|lanes|nap|arrest|jail` goes straight to one "lost them" cut-in, a nap found by a patrol or the arrest tow (render with `--write-movie`)
  `--police-scene=yard` = low beside a suburb house (they must come down and bust), `=edge` = the smog cut-in at the city's edge;
  `--police-from=<step>,<seconds>` starts the list part-way (`21,112` = roof + manhunt). Add `--fixed-fps 60` for even timing.
- Home: `& $g --headless --path . --quit-after 9000 -- --new-game --test-home` (uses every room thing, leaves,
  parks in the street, saves; `--fridge-line=<1-5>` picks the fridge line and its food), then `... --quit-after 4000 -- --test-home` (loads that spot, flies home) -> `[test]` lines
- Save and quit in the middle of anything: `& $g --headless --path . --fixed-fps 60 -- --test-save=<case,case...> --test-slot=20 --no-warm-up --lang=en` (cases = `_case_*` in scripts/save_test.gd, ~30 s each; `types` ~4 min;
  up to 3 lists at once, each with its own slot 20-29) -> `[save]` lines, `TOTAL n ok, 0 failed`. A new thing that can be interrupted needs a case there.
- Tutorial: `& $g --headless --path . --quit-after 9000 -- --test-tutorial` (every step: rings by teleport, the rest skipped
  after 1.5 s, the police stop for real) -> `[test] tutorial step ...` / `tutorial done`; `--test-tutorial-resume` resumes slot 0 from its lesson; `-- --tutorial` plays the real one (slot9.json)
- Damage/crash looks: a temporary `extends SceneTree` script that loads `res://scenes/main.tscn`, then sets
  `car.damage` / calls `car.fx.contact(...)` (or damage 100 for the crash), rendered with `--write-movie`.
- The perf test runs ~9 fps on this machine even on old code (Nov 2026): compare against a baseline, not 60 fps.
- Balance: `& $g --headless --path . --script res://tools/econ_sim.gd` (net/day, days to goal per strategy)
- Test players (a bot that plays like a person, scripts/playtester.gd): `python tools/playtest.py --drivers careful,average,careless --seeds 1-2 --days 2 --name <n>`
  (~6-10 min per career-day batch of 3; slots 20-29) -> export/playtest/<n>/summary.txt (money, time, rides, hits per driver); `--watch average` = look at one in a window, its thoughts in a panel;
  `--project <copy>` while the scripts are being edited. Film: `--write-movie` with `-- --new-game --playtest=average --test-slot=28`.
- Without flags the game opens the title menu. Any test flag (or `--auto-traits`) skips the menu and plays in the hidden slot 0.
- Lag: `& $g --path . --quit-after 900 -- --new-game --autopilot --perf --spawn-y=1300` (16.7 ms = 60 fps; first 2 s is startup)
- Screenshots: `& $g --path . --write-movie <scratchpad>\x\f.png --fixed-fps 30 --quit-after 100 -- <flags>`, then Read a few frames
- Logo: `python tools/make_logo.py` -> assets/ui/skyfare_logo.svg (then `--import`); taxi traced from the 3D model (art/logo/README.md);
  `--kerning-page` -> export/logo_kerning.html (slider per SKYFARE pair; the owner pastes back a `GAPS = {...}` line for make_logo.py)
  Icon (owner, 2026-12-24: close-up of the TAXI lamp + SF from 48 px up, slanted SF alone at 32 px and down, solid black border): `python tools/make_icon.py` -> art/logo/skyfare_icon.svg, export/icon (sizes, .ico, preview.html) + the game's copies assets/ui/icon.png (window, project config/icon) and assets/ui/skyfare.ico (every size: the window on Windows, config/windows_native_icon; the exe, export preset application/icon); needs Edge/Chrome + ffmpeg.
  Game taxi = the logo's car (car.gd `SKYFARE_TAXI`): `& $g --path . --script res://tools/logo_taxi3d.gd -- game assets/models/cars/skyfare_taxi.glb`
  (~2.5 min, then `--import`); placed at car.gd `TAXI_AT` so its cab lines up with the old one (sill, floor, bench: seats, stairs and door grips still fit);
  build it WITHOUT --headless (headless drops the textures: the domes' gradient = skyfare_taxi__albedo.png beside the glb);
  after a new taxi model, a new outline or ANY edit of taxi_doors.gd: `& $g --headless --path . --quit-after 5 -- --new-game --bake-doors` (~1 min) remakes the ready-cut doors
  assets/models/cars/skyfare_taxi_doors.res (door_bake.gd); out of date = a `[doors]` warning and ~30 s more per load; check it through the menu too, not only with test flags;
  door outlines: `& $g --path . --script res://tools/door_marker.gd` (click points on the body; Copy -> body-space points per door);
  stairs fit (taxi vs the stairs' top, sill, door angle; scrub getting in/out frame by frame):
  `& $g --path . --script res://tools/stairs_studio.gd -- --new-game --test-fare [--pax=VIP]` (Copy -> a `board | ...` line for Cutscenes.board_fit (SitMoves: spots and timings of getting in and out) and a `stairs | ...` line for Cutscenes.fit; `--studio-shots=sit,slide,8.3` = photos of both scenes);
  cab fit: taxi_interior.gd BENCH_DROP / BENCH_BACK / GLASS_DROP, car.gd SEAT_KNEES (feet on the floor); landing = cutscenes.gd LAND_Y / LAND_IN (0.72 m under the car's middle: the handle 84 cm above it, so nobody bends to the door);
  hover pad colours: `& $g --path . --script res://tools/tune_pad.gd` (sliders, Copy -> a `pad | ...` line for logo_taxi3d.gd `PAD`);
  the .glb round trip brightens emission colours twice by the sRGB curve: write picked glow colours through `_glb_glow()`;
  doors = `TAXI_DOOR` (TaxiDoors.build_outline), `TaxiInterior.build(..., true)` keeps the bench and partition, police.gd `SKYFARE_NOSE`/`_BUMPER` for the arrest hook.
  Square logo: `python tools/make_logo_square.py` -> art/logo/skyfare_logo_square.svg (same sign + taxi, skyline/arc/swoosh drawn there; `--transparent` drops the background)
- Studio splash (launch): `python tools/make_splash.py` -> assets/ui/studio_splash.png (logo art/studio/perebor_logo.png + "Perebor Studio",
  Merriweather Italic 900 from assets/fonts/Merriweather-Italic.ttf (owner's pick over Roboto; `--font Roboto-Italic.ttf --out export/x.png` = a trial), kept out of the build by .gdignore; black, ink #f0f0f0, hare 100 px), then `--import`.
  The first scene is scenes/boot.tscn (boot.gd, window up in ~2.5 s): scripts/studio_splash.gd fades the logo in, loads main.tscn on a
  thread, waits for WarmUp (bar), fades out to black, then into the title. Skipped with test flags/reels/headless/recordings (`--splash` films it).
- Build the shareable exe: `& $g --headless --path . --export-release "Windows Desktop" export/Skyfare.exe`
  (preset in export_presets.cfg: one exe with the game data embedded, ~270 MB since 0.7.1, ~140 MB of it voices; `export/` is git-ignored;
  Windows templates 4.7.2 are installed in `%APPDATA%\Godot\export_templates\4.7.2.stable`).
  Version = semantic `application/config/version` in project.godot (shown on the title screen); for each build you hand out
  bump it and `application/file_version`/`product_version` in the preset to match (x.y.z.0; `modify_resources=true` stamps them into the exe), and name the exe
  `export/Skyfare-<x.y.z>.exe`.
  Player-facing changes per version go in CHANGELOG.md (owner wants it in Ukrainian).
- Automatic builds (GitHub Actions, `.github/workflows/build.yml` -> `tools/ci_build.sh`): every push to main (not
  docs/.md/art-only pushes; or by hand: Actions -> Build -> Run workflow) builds Windows + Linux + macOS (universal,
  ad-hoc signed, not notarized) on one Linux runner and replaces the release "latest-build" with
  Skyfare-<ver>-windows.exe / -linux-x86_64.tar.gz / -macos.zip. Only committed files go in. CI switches on
  ETC2/ASTC textures (Mac needs them) in its own copy of project.godot; the "macOS" preset can't export here (no Mac template).
- Linux build (x86_64, one binary with the data embedded, any glibc distro; Vulkan, falls back to OpenGL):
  `& $g --headless --path . --export-release "Linux" export/linux/Skyfare.x86_64`, then `python tools/pack_linux.py`
  -> `export/Skyfare-<x.y.z>-linux-x86_64.tar.gz` (sets the exec bit, adds Skyfare.sh + README-LINUX.txt).
  Linux templates (linux_release/debug.x86_64) installed 2026-12-11 in the same 4.7.2.stable folder. Not yet tried on a real Linux PC (no WSL here).
- Language: the Windows display language if it's en/uk/ru, else English, until changed in Settings (one setting for the whole game). No F1/F2 keys any more: help and language live in the menu.
- Sound effects (ElevenLabs): `powershell -File tools/make_sfx.ps1 [-Only breath_in,breath_out] [-Force]` -> assets/audio/el/<id>.mp3, played as Sfx "el/<id>" (prompt + length per effect in the script; run `--import` after; `_f` = female driver takes).
- Voice lines (ElevenLabs): `powershell -File tools/make_voices.ps1 [-Only cop_smog] [-Langs uk,ru] [-Force]`
  (needs the owner's key in the User env var ELEVENLABS_API_KEY; never type it yourself; text = the CSV caption;
  per-line voice/model/emotion tags in the script; run `--import` after). Lines so far: cop_smog (v3, frustrated), cop_lost, cop_rights_1-3, cop_nap_m/_f + cop_pull_over (Megaphone bus: patrol finds you napping / every ordinary stop), driver_rage_1-10_m/_f (male/female driver by look; {ARGH} in a spec = a spoken "AAARGH" per language), home_<group>_<n>_m/_f (room lines: enter/tea/fridge/bed/door/tv, counts in home.gd SAY_LINES) + home_tv_news_1-5 (anchor, played on the "Tv" bus).
  On a permission error from the API: stop and ask the owner to add the permission.
  ALWAYS pass the language with every generation (owner: odd accents otherwise): `language_code` in the request, plus the
  per-language v3 tag from the owner's A/B test (2026-12-06, `$LANG_TAG_MODE`): en/uk = native-speaker tag in front of the text,
  ru = no tag (it sounded more native without). NO stress marks by default (they made takes worse); `-WithStress` adds them.
  Trials go to another folder: `-OutDir export/voice_ab/<variant> -LangTag native|accent|none [-WithStress] [-Model eleven_multilingual_v2]`.
  Voices: en = English premade voices (Callum, Laura, Daniel, cops); uk/ru = native Voice Library voices the owner picked
  (2026-12-07, `$LANG_VOICES` in make_voices.ps1, added to the account as "Skyfare UK/RU ..."; the key has voices_write).
  New role or language: `powershell -File tools/find_voices.ps1 [-Langs uk]` -> `export/voice_pick.html` (previews + role picker) -> owner pastes picks.
  Passenger voices (20 roles `pax_<type>_m/_f`, couple = one man + one woman): `powershell -File tools/find_pax_voices.ps1`
  -> `export/pax_voice_pick.html` (per role: brief + sample line, per language native-only candidates, en premades first = no voice slot).
  Passenger/self-talk scripts and decisions: `docs/voice_scripts_decisions.md` (key and speaker conventions for PAX_*/SELF_* rows).
  make_voices.ps1 builds every PAX_*/SELF_* row into takes (ids = lower-case key + _m/_f; acting tags per type in `$PAX_ACT`,
  per self-talk moment in `$SELF_ACT`; "male|female" cells split per take; voices from tools/pax_voices.txt, library voices
  added to the account as "Skyfare <role> <lang>" on first use). `-Only` takes wildcards: `-Only "pax_partier_*"`.
  Review one group: `powershell -File tools/make_voice_review.ps1 -Filter pax_partier`. Partier voiced as the test type (2026-12-07).
  Old vs trial takes: `make_voices.ps1 -OutDir export/voice_ab/<name>` then `powershell -File tools/make_voice_compare.ps1 -New export/voice_ab/<name> -Label <name>`
  -> `export/voice_compare.html` (old/new pick + a comment per take; several trials: `-New dirA,dirB -Names a,b`; takes shown = those
  still in the first folder, so move picked takes into assets and delete the rest). Partier "drunk v2" (hiccup, drawl, giggle: `mid`/`drawl`/`after` in `$PAX_ACT`) is in export/voice_ab/partier_drunk_v2.
  Spoken spellings (Hailr -> "Хейлер" in uk/ru) and optional stress marks live in `tools/voice_stress.txt` (`lang | word | say+it`),
  never in the CSV (subtitles stay clean).
  A take that stays wrong: list variants in `tools/voice_trials.txt` (tags, lang tag, stability, model, spelling swaps),
  `powershell -File tools/voice_trials.ps1` -> `export/voice_trials.html` (owner picks one per take) -> copy the winner into
  assets and add its settings to `$OVER` in make_voices.ps1 (per take, per language) so a later run makes it the same way.
  make_voices.ps1 is read as ANSI by Windows PowerShell: no Cyrillic in it (use `Cyr 0x...`); Cyrillic goes in the .txt files.
  Dialogue sequences (pauses + retakes): `python tools/make_dialogue_review.py` -> `export/dialogue_review.html` (per language/genders,
  drag the pause after a line, tick redo); `GAP <lang> <take> <s>` lines go into `assets/audio/voice/gaps.txt` (RideTalk `_gap_after`).
  Passenger looks: `& $g --path . --script res://tools/render_looks.gd` (photos -> export/looks) then `python tools/make_look_picker.py`
  -> `export/look_picker.html` (models, skin tones, hair per type). Same-sex couples / partner lines draft: docs/diversity_draft.md.
  New lines before voicing: `python tools/make_lines_review.py [regex ...]` -> `export/lines_review.html` (edit EN/UK/RU per row, tick fine; output `KEY | lang | text` / `OK KEY`).
  Owner's listening check: `powershell -File tools/make_voice_review.ps1` -> `export/voice_review.html` (play each take, tick the bad ones, copy the `-Only` list).
  Takes the owner made by hand on the ElevenLabs site are listed in `$HAND` in make_voices.ps1 (never overwritten, not even with -Force); add any new hand-made take there.
  Even out voice loudness: `python tools/voice_loudness.py` (ffmpeg EBU R128 per take -> `assets/audio/voice/gain.txt`, dB per take added by
  Sfx.voice on top of VOICE_GAIN; target = median of all takes, gain capped by the take's true peak; MP3s untouched; run after new takes;
  ffmpeg installed by winget 2026-12-08; gain.txt is in the export include_filter).
  Takes that stop while still loud (cut off): `python tools/find_cutoffs.py --fade` (tail vs speech level -> export/cutoffs.tsv,
  0.15 s fade + 0.2 s silence copies in export/voice_ab/fade), `python tools/make_fade_review.py` -> export/voice_fade_review.html
  (old / faded / redo, worst first), then `python tools/find_cutoffs.py --apply <FADE lines>` (originals in export/voice_ab/fade_orig).
  A tick after the take's last word (too quiet for find_cutoffs): `python tools/find_end_clicks.py --copies` -> export/voice_ab/click_a,
  page via make_voice_compare.ps1 (command in the script header); its cut is wrong after t/k/p (use `--soft` = 70 ms fade there).
  A 5 ms tick after real silence that find_end_clicks rates inaudible: `python tools/find_silent_ticks.py` -> export/voice_ab/tick_cut. tools/cut_breath.py cut real words: don't use it unreviewed.
  Cut a take's tail (breath, noise) without re-encoding: `python tools/trim_mp3.py <file.mp3> <seconds>` (cut inside a silence), then `--import`.
  Halve the longest pause inside a take: `python tools/cut_pause.py <file.mp3> [--keep 0.3] [--index N] [--show]` (no ffmpeg on this machine).
  Join a take's start to a separately made ending: `python tools/join_mp3.py <head.mp3> <cut_s> <tail.mp3> <out.mp3>` (make the ending alone with a swap that removes the start).
  Retries after a review: plan `tools/redo/<name>.txt` (`langs | ids | tags | langtag | swaps | swaps for take b`), `powershell -File tools/redo_takes.ps1 -Plan ... -Name <name>`
  -> export/voice_ab/<name>_a,_b; one page for many batches: `powershell -File tools/make_voice_second_pass.ps1 -Groups a,b -Out export/<page>.html -Title "<pass>"`
  (old/a/b + comment per take, auto-play; output lines `group lang/id = pick  # comment`).
- Audio review = an HTML page in export/ (the owner's preferred way for any batch of sound changes): never change a take in
  assets unreviewed, not even when the owner's note names the fix ("70ms", "denoise"): make it, then show it on a page. Put candidates in `export/voice_ab/<name>/<lang>/<id>.mp3` (assets untouched), build the page with
  `make_voice_compare.ps1 -New <dirs> -Names <labels> -Label <name> -Out export/voice_compare_<name>.html` (old + each candidate
  + an explicit "neither" + a comment per take; picks kept in localStorage; Copy -> `lang/id = pick  # comment` lines pasted in chat),
  or `make_voice_second_pass.ps1` for several batches on one page. `-Hints <file>` = a note per take on the page. Then: back up the replaced takes (`export/voice_ab/<name>_orig`),
  copy the picks in, move the candidate folder aside (rows drop off as "settled"), `voice_loudness.py`, `--import`, script check,
  rebuild `make_dialogue_review.py`. Owner's comments: "old # <note>" = a diagnosis (what the candidate broke), "neither # <note>"
  = try again gentler, "needs redoing" = new takes via tools/redo (+ `[exhales]` after, then a soft fade).
- Review pages in the app's browser pane: start `preview_start` "review-pages" (.claude/launch.json: tools/review_server.py, port 8765; serves only export/ and assets/,
  also to the owner's phone on the same Wi-Fi: the address is in its log, `preview_logs`; not on the VPN) and open `http://localhost:8765/export/<page>.html`. Opened as a file, the pane loads the
  page under its own internal address and the relative `../assets/...` audio links don't play (Chrome as a file is fine).
- Sound review clips: `powershell -File tools/render_sound_review.ps1 [case ...]` -> `export/sound_review/*.avi`
  (video + sound per case, `--sound-demo=<case>` scenes in sound_demo.gd, ~1 min per clip). Headless runs may print
  ogg "leaked at exit" warnings (dummy audio driver race at quit); windowed runs don't. Ignore them.
- Gameplay reel (vertical 1080x1920, 60 s, with sound): `powershell -File tools/render_reel.ps1` -> `export/reel/skyfare_reel.avi`
  (scripts/reel.gd: menu -> new career -> room -> smog -> Lanes ride with an input autopilot; random stops each run)
- Rage + police reel (vertical, ~1 min, with sound): `powershell -File tools/render_reel.ps1 -Chase` -> `export/reel/skyfare_chase_reel.avi`
  (scripts/chase_reel.gd, flag `--reel-chase` with `--new-game --auto-traits`. Half 1: leasing depot exit, a fare, three swerves
  into walls (22/41/60 % damage), two DRIVER_RAGE outbursts with the mirror in split mode, hold V to breathe. Half 2: Lanes manhunt
  in formation, smog dive + wreck shot, smog "lost them" cut-in, beach chase -> arrest; slow cut-in parts sped up with Engine.time_scale)
- 0.7.1 promo reel (vertical, ~56 s, with sound): `powershell -File tools/render_reel.ps1 -Update` -> `export/reel/skyfare_update_0.7.1.mp4`
  (scripts/update_reel.gd, flag `--reel-update`, starts at the menu like `--reel`: big neon logo, random drivers + dyed hair,
  Navi (Tab x3, route to fuel), 45-degree double tap at a crossing, sea dive + SELF_WATER_1, a two-men couple at a Lanes wall stop,
  split-mirror ride, end card). Recordings stay windowed: Career.apply_window checks `Engine.get_write_movie_path()`.
- 0.7.2 story trailer (3:23, wide + tall, narrator + music): shots = scripts/trailer_shots.gd (loaded only by the render tool, in a COPY of the project: `git clone` + copy `.godot`),
  `python tools/render_trailer.py --project <copy> --out <folder> [--tall] [--draft] [shot ...]` (one run at a time), then `python tools/edit_trailer.py --shots <folder> --out export/trailer/<name>.mp4 [--tall] --music <file>`
  (EDIT = the cut list). Screenplay, narrator (Bella) and music (noir jazz, owner's picks 2026-12-27): tools/make_screenplay_page.py, make_trailer_voice.py, make_narrator_page.py, make_trailer_music.py, make_music_page.py.
- Passenger props (docs/passenger_acting_plan.md = the agreed acting plan + progress): `python tools/find_props.py 10 "<query>" ... > scan.jsonl`
  (Poly Pizza search, licence per model), `python tools/fetch_props.py export/prop_candidates` (CATS in the script) ->
  `& $g --path . --script res://tools/render_props.gd` (photos, runtime GLB load, nothing imported) -> `python tools/make_prop_picker.py`
  -> export/prop_picker.html (owner picks; CC-BY picks need a credit + LICENSES.md row).
- People (poses, hands, bodies, hair, stairs, review tools): project skill `.claude/skills/character-acting` (SKILL.md = start page + one file per topic: rig facts, reach and elbow pitfalls,
  owner workflow); stills of both bodies: `powershell -NoProfile -File tools/acting_stills.ps1 -Type WORKER`.
  Motion, frame by frame (owner's preferred review): `tools/acting_frames.ps1 -Type EXEC -Idle call` -> export/acting/frames_<type>_<idle>.html.
  A type's whole ride as a frame page: `tools/acting_frames.ps1 -Type WORKER -Sex m -Shots "14,15" -Fps 6 -Res 960x540 -Size 640:360 -Q 6 -Parts "BOARD,IDLE,TALK1,..."`.
  Hands inside things, measured: `--pax-acting=<TYPE> --acting-parts=<parts|NONE> --hand-check` (+ `--hand-check-cab` = the ride only, `--hand-check-half` = every 2nd frame) headless at 6 fps -> `[hand]` lines;
  `python tools/overlap_list.py <ride logs> [<in/out logs>]` -> export/acting/overlaps.html (numbered list with pictures, fix / fine + comment, Copy).
  What pokes through the car doors getting in and out: `--acting-parts=NONE --door-poke` (10 fps headless) -> `[poke]` lines (tools/door_poke.gd).
  How upright they are at the car door: `--acting-parts=NONE --door-lean` -> `[lean]` lines. `--cut-cam-tail` = camera behind the taxi, into the open door; `--acting-still=hands:lap|knees` = both hands clasped.
  Hands on the handrail, every type: `python tools/rail_check.py [TYPE:m|f ...]` (3 at a time). One seated person acting one line alone, as a player page:
  `python tools/make_lap_page.py [--type ELDER] [--line BOARD_1]` -> export/acting/lap_<type>_<line>.html (player for any page: tools/player_page.py).
  Jumps and leans on foot: `--acting-parts=NONE --body-glide` (30 fps headless) -> `[glide]` lines, `python tools/body_glide.py <logs>` (also `[legs]`: hips dropping, feet crossing, "<-- LOOK"; `[steps]` = every step's time and length, `[path]` = m walked, m backwards, m sideways (and when), degrees turned, `[glitch]` = a body part (cm) or the whole person ("turn", deg) out and back within 0.17 s: any "turn" is a bug, `[hold]` = cm between the knuckles and their spot on the car door). Several stops: `--pax-seed=1..9`, once without --fixed-fps too; `--cut-side=r|l` = the taxi's side used. Hands in every held pose, fast: `--acting-still=window --acting-tour --hand-check --hand-check-cab --hand-check-tour`.
  Every line gesture and idle as photos, both bodies: `python tools/acting_tour.py ELDER` -> export/acting/poses_<type>.html (`--hand L|R` = close-ups of the grip).
  More review flags: `--cut-cam-door` (in front of the open car door), `--cut-cam-follow` (close, from the usual side), `--pax-seed=<n>` (same stops and people every run), `--acting-cam=14|15`, `--acting-beat=<s>`.
  Sizes: women `Models.FEMALE_SIZE` 0.92 (multiply by `Models.size_of(p)` when you set a person's scale), handrail
  `RAIL_H` 0.83, building doors `Fares.DOOR_HIGH` 2 m.
  One body model: `--pax-model=<PEOPLE index>` (stills: `-ModelM 2 -ModelF 7`); carry close-up on the stairs: `--cut-cam-close`.
  Coffee cup grip (the Exec on the stairs), sliders for every joint, wrist, arm, cup and camera, both bodies: `& $g --path . --script res://tools/tune_cup_grip.gd`
  (Copy -> the owner pastes `cup_grip m|f | ...` lines; bend = local -X, side = Z, twist = Y, euler XYZ on the neutral pose; the game changes only
  once they go into `Cutscenes._cup_hold`); photos of the grip in the game: tools/render_cup_grip.gd.
  Short check clip: `tools/render_acting.ps1 -Type WORKER -Suffix _check -Parts IDLE -Sex m|f`; pose options as photos: `tools/acting_photos.ps1 -Mode neck|tune`.
- Cut-in scenes skipped by themselves in a test: `--skip-scenes=all` or a list of board,cab,service,home,police,wreck (tests ignore the player's own setting)
- Other flags: `--spawn-y=<m>` (smog <1050, Lanes 1050-1925, Crown above), `--lang=en|uk|ru`, `--look=<PEOPLE index>` (the driver in a test's new career), `--test-slot=20..29` (tests side by side)
- Quick one-off checks: write a temporary `extends SceneTree` script in the project, run `--script res://x.gd`, delete it.
- Saves: `%APPDATA%\Godot\app_userdata\Skyfare\saves\slot1-3.json` are the owner's careers (never delete them);
  `slot9.json` is the owner's tutorial progress (don't delete); tests write only `slot0.json` (fine to delete).
  Language: `settings.json` there.
  Writes are crash-safe (`Career._write`: .tmp -> old kept as .bak -> rename; `_read` falls back to .bak);
  a slot that still can't be read is copied to `slotN-unreadable-<time>.json` before a new career replaces it.
- Git: remote `origin` = github.com/albert-tarly/skyfare (private). Repo-local credential helper uses
  the GitHub CLI, so plain `git push` works. Git is 2.56.1 (updated 2026-12-25; the installer aborts while anything runs through Git Bash).

## Code map (scripts/)

| File | What it does |
|---|---|
| career.gd / menu.gd | `Career` (static, survives scene reloads): save slots user://saves/slot1-3.json (slot 0 = hidden test slot, used whenever a test flag is passed), settings.json (language), what the menu hands the game (pending new career, look). Menu: title over the live city (main.gd menu mode), careers, How to play (tutorial block on top), 4-step new career (mode Career/Creative, driver = name + "Random character" (look + a name of the look's gender, NAME_SEX) + look preview with model/skin/hair/clothes, traits, contract or creative rules), rules/controls/settings, Esc/Start pause (creative: live rules editor; tutorial: skip step), end screen; starting/leaving reloads the scene |
| loading_screen.gd | Black "Loading..." over the scene reload (menu.gd `_go` -> `swap(tree)`; a plain reload in headless runs and recordings) |
| door_bake.gd | The taxi's ready-cut doors: `fit()` loads them if their key (model, outlines, taxi_doors.gd) still matches, else car.gd cuts them slowly; `--bake-doors` saves them. No class_name on purpose |
| credits.gd | `Credits`: PURE data for the title menu's Credits page (team, CC-BY props) + the engine's licence texts; every "credit required" asset in LICENSES.md needs its row here |
| save_test.gd | `--test-save`: quits and reloads in the middle of every kind of moment and compares. Saved: fares.gd / needs.gd / police.gd `to_dict()` (ride, offers, wreck, paid capsule, heat, cruisers, verdict), GameState `where`/`pos`/`vel`; `Career.again(slot)` = Restart with the same driver |
| playtester.gd | `Playtester` (`--playtest=<driver>`, node made by main.gd): presses the player's keys only, `react` s late; sees as far as the air / sonar lets it; `_plan_move` pictures each possible move (`_picture`, a copy of car.gd's flight physics: change both together) and takes the first clear one; phone, stations, home, repairs, police stops; `DRIVERS` = the three characters; `[play]` lines + JSON report |
| rules.gd | `Rules`: the 12 switchable systems (fuel, hunger, fatigue, rage, lease, tolls, firing, goal, police, traffic, damage, patience), presets, creative start money. `GameState.rules` / `state.rule(id)` (saved only for `creative` careers); each system checks its rule (needs `_rules_off`, fares patience, police hides cruisers, traffic parks every car, HUD hides gauges) |
| tutorial.gd | Tutorial (`Career.tutorial`, own save `Career.TUTORIAL_SLOT` = slot9.json with rules + `tutorial_step`/`tutorial_lesson`, resumes at the lesson start; all rules off at first, switched on per lesson; started/continued/restarted from How to play on the title, restart also in its pause menu): left card (lesson, title, text, live line: ring/station/home arrow + distance), steps {info / ring / done / back / live}, training-area fence in lessons 1-2, fares `offers_enabled`, phone hidden until the ride lesson, `police.tutorial_stop()`; ends with `state.end_career` -> end screen "Start a career" |
| main.gd | Wires everything (or, with `Career.menu`, only the city + a drifting camera + the menu); home tower + two garages, open to the east: home = one-car box on floor 203 south face (windowless band round the tower there), leasing depot = parking hall on floor 400 north (bays A1-B8, 6 parked cars, office booth); places the car where the save left it (`GameState.saved_car_spot`), else starts in the room (Home; skipped with test flags); old hover-at-garage repair (G); test flags --autopilot/--perf |
| world.gd | `World`: scale (BLOCK 70 m, 3.5 m/floor), layer heights, ceiling, physics layers; south coast zones (city ends at row EDGE_ROW 35 ~2.5 km south, smog fades, suburbs SUBURB_Z..BEACH_Z, sea, storm wall), `layer_at(pos)`, `in_smog(pos)` |
| suburb_gen.gd | `SuburbGen`: PURE (called by CityGen for cells past the edge): wasteland strip + white wall, suburb plots (modern houses, pools, palms, hedges, lamps, roads on the same grid), beach; `plots(cell)` describes houses for Fares |
| coast.gd + shaders/sea.gdshader | Sea: flat far plane + a 640 m wave patch around the camera (Gerstner waves, depth-based shallows, shore/crest foam, ripple normals, reflections of the storm and smog bank done in the shader; the far plane cuts a hole for it); storm front (CloudWall, fades out beyond ~4 km); shaders/storm_horizon.gdshader = dark band on the far southern horizon on a 3.5 km camera-following sphere (hidden in smog); hard stop at the storm with a toast |
| cloud_wall.gd + shaders/cloud_puff.gdshader | `CloudWall`: MultiMesh of big camera-facing, ball-lit, slowly turning puffs stacked into a billowing front (haboob look), per-world-column layout following the player. Used for the smog bank (atmosphere.gd) and the storm (coast.gd). Global `sun_dir` lights them. `add_sheet()` = soft haze curtain (shaders/haze_sheet.gdshader): inside the bank (in front of the last tower faces) to fill puff gaps, and the grey storm sky behind the storm. Both shaders do the engine fog by hand from globals `fog_now_density`/`fog_now_color` (atmosphere.gd), so they vanish inside the smog |
| economy.gd | `Economy`: ALL balance numbers + money/distance formatting |
| game_state.gd | `GameState`: money, clock, lease, strikes, rating, win/lose, save/load (incl. `where` home/car, car `pos`/`yaw`), language; bank statement `ledger` (saved, 60 lines): every money change goes through `earn`/`spend`/`charge` with a BANK_* key (never `money -=` directly), fuel/toll ticks merge into one line; debts (the totalled car) are not bank transactions: they stay off the statement (HUD zone A shows them) |
| fares.gd | Ride offers, stops (wall pad / roof / air / suburb house = "wall" stop with `house`), patience, pay/tips/stars, markers, --test-fare, --test-suburb (every offer goes to the suburbs) |
| passengers.gd / ride_talk.gd / self_talk.gd | `Passengers`: PURE data for the 10 passenger types (looks, offer weights: VIP only on Crown rides, Partier only at night) + line lookup (`beats(type, part)`, `lines()` picks _TO_M/_TO_F and one of two driver answers in a row, `line()` = voice id + caption by speaker gender). `RideTalk` (CanvasLayer): plays lines one at a time with a subtitle strip (under the mirror inset, hud.gd moves the job card down; else low centre; also during cut-ins), passenger blue / 2nd passenger violet / driver yellow, prints `[talk]`. `SelfTalk`: the driver's SELF_ lines on triggers (areas, smog in/deep/out, idle, cruise, night/dawn, garage exit, needs, scrapes, traffic wreck nearby, tips, lost the police, money milestones); empty cab only (night/dawn, zones, smog and the sea's WATER line also with a passenger, `WITH_PAX`), never with police heat, rage 70+ or at home; gaps in economy.gd SELF_*; off in the tutorial. Per-type rules and events live in fares.gd (`_settle`, `_ride_events`, numbers PAX_* in economy.gd): talk after PAX_TALK_AFTER s, rough reactions on crashes, goodbye at the drop-off; Partier reroute/sick/no pay/triple, Shady tail + patrol offence (`report_shady`), Streamer dares (start only if there is something to do: PAX_STREAMER_DARE_FROM / _ROOM; `challenge()` = live text on the job card), Android vouchers, etc. Couple = two people on the back bench (`car.passenger2_look`), `fare.couple` "mf"/"mm"/"ff" (Economy.PAX_COUPLE_MM/_FF; `--couple=` forces one): the speaker of the other sex has takes `<key>_mm`/`<key>_ff`, uk/ru word changes in rows `<KEY>_FF`; `fare.partner_same` (PAX_SAME_PARTNER): lines about a husband/wife use `<KEY>_SAME` rows (takes `<key>_same_m/_f`), Passengers.line(). After any line/exchange ends RideTalk stays `quiet()` for Economy.TALK_QUIET (10 s): the conversation and calm self-talk wait, reactions (ROUGH, scrapes...) and the goodbye don't. POLICE part: police.gd `_tell_passenger` -> fares `police_lights()`, once a ride, after the loudspeaker tells you to stop, never as a chase starts (owner 2026-12-25; `_is_true`: Shady 1 only with the tail on). A tip line may have `_SHE` / `_THEY` rows (`fares.last_rider`). Drop-off: the goodbye waits for the talk to end + PAX_BYE_PAUSE (RideTalk.play `after`), and the passenger stays seated until it's said (`cutscenes.stay_aboard`). Hailr shows a random rider name (`Passengers.random_name`/`name_text`, NAMES_F/M in en/uk/ru + an initial; a couple's caller is either of them), never the type: you find out at the pickup; on board the phone adds the caller's passport photo (portrait.gd `Portrait.snap`: off-screen SubViewport, cached per look). RIDER_* rows are unused now. Test: `--test-fare --test-talk [--pax=<TYPE>]` |
| swing_bag.gd | `SwingBag`: the VIP woman's handbag cut into bag + handle at load; the handle is a damped hinge pendulum (on the lap the bag stands upright on its bottom, owner 2026-12-24; the handle folded forward onto the thighs, `_lap_hi`, jumps on bumps), carried it swings from the forearm (cutscenes `_vip_carry_frame`); `PaxActing.lap_spot` + `LAP_LIFT` (cloth height per body model) place lap props |
| pax_acting.gd / driver_acting.gd / acting_demo.gd | `PaxActing` (child "Acting" of a seated passenger, Car._update_sway calls `pose()`): base pose per type, looks, talking hand (near the body, palm in), idles, per-line acts (`ACTS`, "at" = share of the line), bumps, `asleep` (a "sleep" line: Fares starts no talk, a bump wakes them for WAKE_TIME), arm IK + `HandAim` (palm/finger direction per anchor, `_aim_dirs`; the rig's L/R wrists and fingers don't mirror). `DriverActing`: mirror driver's glances (road <-> mirror) and head beats on his lines (no jaw bone: no mouth). `ActingDemo` = `--pax-acting=<TYPE>` review video (tools/render_acting.ps1), `--acting-still=<idle/talk/thumb>` stills |
| stop_names.gd | `StopNames`: EN/UK/RU name tables (by layer, owners+shops, towers, food), grid street addresses |
| needs.gd | Fuel (altitude burn, climb cost), fatigue/hunger/rage + effects on car and screen (rage 70+: the driver rages out loud every 8-15 s, DRIVER_RAGE_1..10, one plain line, then one with a punch: a punch at least every PUNCH_EVERY 30 s (owner 2026-12-25), wordless if a passenger is talking when the time is up; after the PUNCH_LINES (1 "Move it", 7 "Hailr, I swear", 10 "don't punch the dashboard") signal `punching` -> rear_view.gd `punch()` = the arm in the mirror moves by scripts/driver_punch.gd (one accelerating sweep, hit at HIT = Needs.PUNCH_SWING 0.5 s; PUNCH_COCK; the driver leans back 10 deg (owner) (`DriverPunch.LEAN`, `car.punch_lean`) with a furious face (mouth.gd) and the whole face comes into the mirror's picture (rear_view.gd PUNCH_FACE); the hit = PUNCH_X / PUNCH_Z in front of them, pinned in the cab, `_aim_punch` fits the height per body; studio with the game's own mirror on top and a note per frame: `powershell -File tools/punch_studio.ps1` (~1 min) -> export/acting/punch.html), then `_punch()` = own/driver_panel_hit + sparks + Economy.PUNCH_DAMAGE (5 %, every punch, never past 99), V before the swing starts cancels it; rage 100 = a punch too; rage falls by itself, RAGE_DECAY; `growl()` = own/driver_stomach before a SELF_HUNGRY line; `yawn()` = driver_yawn_m/_f (the owner's takes per language) before a SELF_TIRED line, not the HOME_SAY_BED ones (they yawn themselves); hold V = quick breaths: el/breath_in + el/breath_out, 1 s each, `car.breath` -> Models.pose `breath`: chest swells, shoulders and head rise in the mirror; `car.calming` + scripts/driver_breath.gd: they stay as they sit (no leaning back, owner 2026-12-27), lips parted in, round out, head up and down; every breath cuts whatever is being said in the cab, passengers too, `RideTalk.hush` / `Sfx.hush_voices`, and nobody starts till it's over; the police loudspeaker goes on), traits picker, sleep/nap/eat/tow, totalled car, Crown toll, --test-needs |
| stations.gd / services.gd | `Stations`: PURE placement of fuel/food/pod stations: each intersection may own one, on a rooftop or as a wall ledge on one of its 4 towers (`kind`, `yaw` = back to the wall), CityGen keeps them clear; flying up to one (22 m, under 60 km/h) starts the landing cut-in (`Cutscenes.play_dock`), on the pad G/Enter = use it (Needs `_offer`/`_serve`), W = fly on; the same station grabs you again only after 45 m away / their visuals: filling station (canopy, pumps, totem), noodle bar (kiosk, awning, lanterns), capsule hostel (pod wall, booth); building on the pad's back half, front half open to land, struts under wall ledges, details hidden past 400 m |
| station_act.gd / pad_moves.gd | `StationAct`: the driver out of the taxi on a station's pad (hose, capsule, noodle table), started by needs.gd `_act_there` -> `Cutscenes.dock_act`; places in car space at the top of the file; `PadMoves` (extends SitMoves) = out by the driver's door (car.gd `TAXI_FRONT_DOOR`, `front_doors`, `driver_away`), walking, sitting. The taxi's place on each pad: Stations.PARKED; the pump, capsule and table: services.gd (`parts()`). `held` / `ahead` / `lift` / `tip` tracks (TipsyBody._body) = legs that go with the hips instead of standing (hanging off the seat, straight on the mattress, on the stool); on foot over the pad = the models' "Walk" animation over real footsteps (`stroll`; `tools/station_check.gd` measures it); a player of three bodies: `python tools/make_station_page.py [--project <copy>]` -> export/acting/stations.html (one scene, any camera: tools/render_station.gd); in the city: `--new-game --test-needs --needs-at=fuel|food|pod` with `--write-movie` |
| navigator.gd | Route line, flowing arrowheads, guide arrow, `hint()` text; picks the street end ahead of the taxi (turning back costs extra), roof stops via the tower corner, city <-> suburbs through the Lanes (CRUISE_Y); H = route home with no ride (orange beam at the garage mouth, off on arrival or when a ride starts, `home_text()` for the HUD); the phone's Navi app calls `route_to("fuel"|"food"|"pod"|"home")` (`service` = a station, teal route + beam, `Stations.nearby`, the same kind again = next nearest, ends within SERVICE_ARRIVED), `cancel()` (key 0 = `route_cancel`, works with the phone closed too), `navi_on()` (fares `keys_taken`: no rides meanwhile) |
| hud.gd / hud_kit.gd / phone.gd | HUD with one fixed zone per kind of info: A career top-left (day, money + fly-in changes, rating, lease countdown, strikes/debt/fines, fatigue/hunger/rage as `HudKit.NeedGauge`: drawn icon + bar, in a card like the cluster; every HUD bar is `HudKit.draw_segments`), D centre notices (state.say "feed": big pale-yellow `HudKit.NOTICE` text above the taxi; a closing "(...)" or the part after "\n" goes on a smaller second line), B directive (next turn, floors) + police bar + C banners top centre, F job card under the mirror, H altimeter tape right, J flight cluster bottom-right (speed+limit, floor, fuel, hull, sonar), I key prompts bottom centre (`needs.prompts()`, main `garage_prompt`). `HudKit` = shared colours (white info, green good, orange warn, red danger, taxi yellow only for job/route), panels, key caps, Meter, Tape, `choice_card` (police stop, station dock). Phone = bottom-left, Tab cycles Hailr offers -> SMOGBANK statement (GameState.ledger by day, wheel / PgUp PgDn / pad right scroll it; with a debt 1 pays DEBT_PAY_STEP, 2 all of it, `fares.keys_taken` blocks ride keys) -> Navi (nearest fuel/food/pods, 1-3 route, H home, 0 `navi_cancel`) -> hidden; a pill on a ride / in split-mirror mode, a short BANK pill when money moves. Police `_show_receipt` = itemised impound card after an arrest |
| car.gd | Hover-car controller (45° grid turns, two taps = cross street), the sea (dips in, splash, pops out; ignores the "ground" plane over the sea), boost unstick, damage + bounce off what it hit (`BOUNCE*`, then no faster than `WARY_SPEED` into the same wall while they press on it), passenger seat, `set_passenger`, `repair`, number plates front + rear (`set_plate`) |
| city_gen.gd | `CityGen`: PURE, thread-safe tower + obstacle + sign-label generation per grid cell |
| city_streamer.gd | Runs CityGen on WorkerThreadPool, builds merged meshes/collision/Label3D, keep-clear zones |
| police.gd | Sky Patrol (M5): heat 0 clean / 1 pull over / 2 chase / 3 manhunt; pool of 8 cruisers (Models "sports", light bar, layer 2), patrols around the player in the Lanes/Crown (never below SMOG_TOP+15) and PATROLS_SUBURB low over the suburbs/beach/sea (SUBURB_PATROL_Y, sight SIGHT_SUBURB; `_out_there`: a patrol belongs to the taxi's side of the city edge); offences only when a cruiser sees you (ray, taxi excluded) except Crown speed cameras; stop panel (game paused, 1 pay / 2 bribe / 3 drive off); chase on the street grid (`_route`); chasers that see you fly a box formation behind the taxi (`FORMATION`, `formation_slot`: front pair upper corners inside BUST_RANGE, rear pair lower; slots clamped into the taxi's street), lost when out of sight for LOSE_TIME (chasers dive SMOG_DIVE into the smog, slower there, and hit an obstacle in their way unless they dodge it (SMOG_DODGE): crash = falling burning wreck, one fewer chaser; in the smog nobody sees you, except a chaser within THERMAL_RANGE sideways while you are less than THERMAL_DEPTH under the top; past the smog bank chasers come down to LOW_Y over the suburbs and see SIGHT_OPEN) -> `warrant` (saved), busted = impound at the leasing depot + hours, heat 3 bust = `state.end_career` jail. Lost them in a chase = cut-in (`play_custom` + `set_caption`): in the smog one cruiser creeps the next street over with a sweeping roof searchlight (shaders/police_beam.gdshader), cab shot with two capped officers, lights off, lifts out; up top the chasers coast to a stop, lights off, each leaves its own way. A stop starts with SIREN_LEAD (5 s) of siren before the cruiser can reach you; `speeding_level()` colours the HUD speed (yellow over the limit, red 25 % over). Smog cut-in cab: the driver knocks twice on the patrol monitor (fist hold + arm IK), then speaks; the cab sits on CAB_LAYER so the roof searchlight skips it. Naps above the smog (needs.gd `nap()`): the screen fades out first, `nap_found()` puts the patrol there in the dark, `nap_stop()` opens the stop once the picture is back (owner 2026-12-25; FINE_NAP). Fines in economy.gd Cruisers are solid (`_keep_apart`: shove + sparks vs the taxi and each other). Busted = arrest cut-in (`_scene_arrest`): the cruiser lines its front door up just ahead of the taxi, the real model door (cut lazily by `_cruiser_doors` from CRUISER_DOOR: the whole window leans out with it ("lean"), a door body ("inner": panel + edges) and fittings (`TaxiDoors.furnish`); the front-door word rides on it; lettering reads "SKY | PATROL" left to right on both sides: left side SKY front door, right side PATROL front door) opens, the seated officer leans out and hooks the winch cable to the front bumper, drives off, the cable pays out, then it tows while reading rights (CUT_RIGHTS_1..3), then impound/jail. |
| traffic.gd | 6 vehicle types, varied heights/offsets, turns at intersections (AnimatableBody3D, layer 2); drivers avoid each other (2D neighbour grid, each looks every 3rd frame: keep a gap, hop over/under, give way at crossings), CARELESS_SHARE 12 % don't and crash (tumble down smoking, recycled); bikes = procedural hover-bike (`_hover_bike`, no bike in the model pack); `--traffic-log` prints crashes/hops/yields + ms per frame (~2 ms, ~0.7 of it avoidance) |
| atmosphere.gd + shaders/sky.gdshader | Sky (own sky shader: procedural gradient + sun, plus the storm band south and the smog bank band north painted into the sky so the sea reflects them; sky/sun values pushed only ~10x/s, each change re-renders reflections), sun, day/night from the game clock, smog fog by player height |
| far_land.gd + shaders/far_land.gdshader | Far LOD strip south of the edge (wasteland, painted suburb grid, beach slope) under the streamed cells, following the player east-west |
| smog_volume.gd + shaders/smog_volume.gdshader | The city's smog seen from outside: depth-buffer fog box over the city below SMOG_TOP, drawn as a full-screen pass (box faces got clipped by the 4 km camera far = hard-edged holes), soft top, fades out 3-3.9 km away (off inside the city) |
| sonar.gd + shaders/sonar_pass.gdshader | `Sonar`: red ring via global shader params + next_pass overlay. `car.sonar_health` (hard crashes knock it down, garage repair fixes it): <70 % shorter reach + patchy ring (`sonar_range`/`sonar_glitch` globals), <30 % misfires, 0 = offline |
| shaders/tower_wall.gdshader | Tower wall material with procedural night windows (global `city_night`, set in atmosphere.gd) |
| angry_face.gd | `AngryFace._angry`: the angry / excited brow and eye shapes, used by Mouth's moving head |
| talker.gd | `Talker` (child of a person, role driver / pax / pax2 / cop): each frame finds the voice take playing for them (Sfx sets meta "take" on the player; RideTalk.now says who) and moves the mouth to its playback position; rage lines furious; meta "fury" = the punch (driver_punch.gd). Add one to anybody new who speaks on screen |
| mouth.gd | `Mouth` (plan approved 2026-12-25, in the game since 2026-12-25): lips + mouth fitted on any face, blend shapes open / ee / oo / teeth / angry (`set_shape`), lip colour darker and redder than the skin, lipstick for some women, lips laid on a full beard. Darker skin gets fuller lips and a wider nose (owner 2026-12-25; `FEATURES` per `Models.SKINS`, `shape_nose` = a changed copy of the head mesh). Steps: 1 photos (`tools/render_lips.gd`, `tools/make_lips_page.py` -> export/acting/lips.html), 2 the studio page with sound, export/acting/talk.html, 3 the game (all done 2026-12-25). Lip sync: `python tools/make_lipsync.py` (~1 min; run after new takes, like voice_loudness) aligns every take with its caption -> assets/audio/voice/mouth.txt, read by lip_track.gd `LipTrack.at(take, seconds)` / `at_furious`; the head gets blend shapes `HEAD_SHAPES` (angry, jaw, lip = the moustache goes with the top lip, up = excited brows from "!" / "?" and LIVELY types in the tool; `_moving_head`; mouth.txt is in the export include_filter); `Models.person()` puts the mouth on everybody (lipstick by look), the meshes are kept on the head's mesh, WarmUp makes them after the launch (30-50 ms per face); clips: `tools/render_talk.gd -- --lang=en [--clip=a,b]`, then `python tools/make_talk_page.py` |
| rear_view.gd, chase_camera.gd, input_setup.gd | Mirror (M; shown flipped like a real mirror, `MIRROR_FOV` 50, set 2.5 deg towards the driver; the mirror-only driver faces the road, head too (owner 2026-12-25), and the left edge cuts their face in half; glances turn the head to the mirror (at the punch they look up at the panel, `DriverPunch.LOOK_UP`): `car.mirror_turn` x `DriverActing.looking()`; crack overlay), chase cam with wall collision and the front view while F / pad X is held (a tap of X or M = the mirror's layout, on release), all key/pad bindings |
| car_fx.gd | `CarFx` (child of the car): sparks on contact, soot/scratch Decals (cull mask = taxi layer 2), partition crack at 50 %, blood decals at 75 %. Render layers: 2 = taxi's outside, 4 = driver (mirror only), 8 = passenger, 14 / 15 = its rear / front doors (each door carries its own copy of a mark and swings with it; cab cameras skip `LAYERS_OUTSIDE`); blood hangs on the head bone |
| cutscenes.gd | Cut-ins (game paused, car `scripted`, HUD/mirror/phone/navigator hidden, Enter skips): electric stairs board/alight through a building doorway with a sliding door (Fares builds it: wall stops, rooftop huts), leaving a garage (one S-curve Bezier with banking), backing into the home garage (`play_arrive_home`), `play_custom` (someone else animates it frame by frame with their own camera, `set_fade`), scenes chained via `_pending`, totalled car sinking slowly in flames (fixed camera, scene fades to black) -> `car.new_car()` at the leasing depot (Needs). Every scene has a type (`Career.SCENES`; `_begin(kind, done, type)`, last argument of `play_custom` / `play_leave_garage`): a type set to be skipped (`Career.skips`, Settings -> Cut-in scenes) runs to its end behind a black veil (`_auto`), the station's choice card still waits; one skipped by hand emits `ask_skip` once the player is back in control -> menu.gd `ask_skip` (only these / all / just this time = not asked again till a restart, `Career.let_be`). A new scene needs its type |
| home.gd + shaders/home_smog.gdshader, home_tv.gdshader | The driver's room inside the home tower behind the garage (x -10.6..-4.7, z 9..12.9, node at the garage floor height; hidden unless `inside`). Game start / loading at home / flying into the garage zone without a passenger (arrive cut-in) -> `enter()`. Upstairs: state paused (no offers/police) but the clock runs (`state.advance_minutes`, `needs.home_tick`: hunger/fatigue at HOME_NEEDS_PACE), 06:00 there = a SELF_DAWN line (`SelfTalk.dawn_line`: only the true ones), a line begun in the car is finished first (subtitle too), then `ENTER_AFTER` 2 s, then the coming-home line, the door line or (`left_quietly`) the garage line, never both; car scripted in the garage, car refuelled, atmosphere `indoor` (no fog, no sun), Needs `at_home`. A/D pick, G use, 1-4/Z shortcuts; window (breathe, V)/bed/tea/fridge/TV/door, each a `play_custom` scene with the driver (Models.person, IK reach in the fridge); door with a damaged car: W/S = repair / critical damage only (`Economy.repair_cost`, `car.patch_up`; key 4 on the garage pad) / go as is. Window = one quad with parallax smog layers in the shader. `--test-home` |
| home_body.gd / food_shape.gd | `HomeBody`: the driver standing in the room's scenes: planted feet, bend from the hips worked out from the arm's reach, grips fitted to the thing (`fit`: fingers close until they touch; `FoodShape` = the thing's outline from its meshes), sitting on the bed: `tired` = elbow on the knee, chin on the hand (TV only, owner), `hands_on_thighs` = waking up |
| sleeper.gd | `Sleeper`: asleep in the room's bed: pose, shut eyes (`lids`, PaxActing's too), the duvet draped over the body as measured (skinned by hand, any body); photos: tools/render_sleep.gd -> export/acting/sleep.png |
| home_props.gd | `HomeProps`: smooth shapes for the room (bedding, fridge, food, drinks), made in code |
| home_mess.gd + shaders/home_grime.gdshader | `HomeMess`: dust, stains, cobwebs, litter (looks only; keep clear of where the driver walks) |
| sfx.gd (autoload `Sfx`) | Sound: buses Master <- Effects <- World (low-pass muffle in the smog) / Megaphone (police loudspeaker: band-pass, overdrive, slap echo) / Radio (police radio: narrow, lo-fi, dry, squelch clicks), Ambience, Interface; volumes in settings.json (`Career.volume`); `play`/`play_at` (3D)/`loop`/`steer`; names `fs/<file>` (assets/audio/fs, Freesound CC0) and `k/<file>` (assets/audio/kenney, CC0); clicks/hovers on every Button automatically; `voice(line, db, fx)` plays assets/audio/voice/<en|uk|ru>/<line>.ogg or .mp3 (fx "Megaphone"/"Radio") if recorded (English fallback, else the caption alone; lines so far: cop_smog, cop_lost); game sounds pause with the tree, Interface doesn't |
| car_audio.gd | `CarAudio` (child of the car): turbine + rumble engine by speed/throttle, thruster hiss, boost, air brake, impacts (Car.crashed) and scrape loop (Car.scraped), wind, damage alarm >= 70 %, low-fuel beep, engine dies on empty; silent at home and while the wreck burns |
| ambience.gd | Layer beds (smog / Lanes / Crown, crossfading `Bed`s that loop any file), random 3D events (sirens, falling metal, groans, horns), smog muffle; also in the menu |
| sound_demo.gd | `SoundDemo`: `--sound-demo=<case>` scripted scenes with captions for the review clips |
| plates.gd | `Plates`: punny/random number plates; new car = new plate (saved) |
| elder_body.gd | `ElderBody` (style `Models.STYLE_ELDER`): the Old-Timers, made from the young models: reshaped meshes, stoop, legs at `LEGS` 0.85, hair cuts / bald / beard (picked by the outfit seed), glasses (PaxProps.wear_specs), `_temples` (skin under her thin hair: the model has a hole there), the stick walk (`Stick`, `SPEED`), `Waiting` at the pickup. Photos: tools/render_elder.gd -> export/elder |
| head_ring.gd | `HeadRing` (style `Models.STYLE_ANDROID`): the Android's ring of light round the head, three arcs; `mode` amber / red / flash / send, `held` = a finger on it; lit all the time, getting in and out too (owner 2026-12-24) |
| tipsy_body.gd | `TipsyBody`: the Partier's drunk stairs (cutscenes.gd `_tipsy_board` / `_tipsy_alight`, grips in `_make_drunk`): a score of keys over time (`board()`, `alight()`), planted feet with leg IK, hands that grab rail / handle / roof / door top; `*_PACE` = how much slower each stretch is played than written (turns and knocks the most; owner: heavy, not rushing); arms without IK modifiers: `_move_arm` sets wrist path, elbow side, hand and finger curl (grips = knuckle spot + directions, cutscenes `_make_drunk`) |
| tourist.gd | `Tourist`: the Tourist's camera (`Cam`: flash, the photo on its lit screen) on its neck strap (`Sling`: hangs and swings when let go), backpack (`Pack`: straps redrawn as worn / over an arm / loose; `_fit()` = measured per body), `grip()`/`close()` = a hand on the camera from `cam_grips.gd`, `Carry` = the camera arm on foot (stairs, waiting at the pickup); seated poses are in pax_acting.gd (`_cam_pose`) |
| tools/render_couple.tscn | Studio for the couple (acts in pax_acting.gd ACTS "COUPLE": key + "/1" right seat, "/2" left seat): every moment of every line from four sides in seconds -> export/acting/couple; her shoulder bag on the stairs = cutscenes.gd `_shoulder_frame`, `_strap_grip`; folded arms alone, close up: tools/render_cross.tscn |
| cam_grips.gd / cam_shape.gd | `CamGrips`: GENERATED by tools/render_grip.gd (each body's fingers fitted round the camera; photos -> export/acting/grip), `CamShape` = the camera's outline for that fitting |
| gait.gd | `Gait`: PURE footstep planner. A score of moves writes only the body's way (`key()`: a, b, th) and calls `on_feet(from, to)`; the steps come from here (never crossing; a foot steps only when it is far enough off (`WORTH`), a standing one swivels with the body, so few long steps). Never write `step()`/`walk()` by hand for a sober person on the landing (only the Partier's stumbling and the legs over the sill are) |
| sit_moves.gd | `SitMoves` (extends TipsyBody, sober): getting in and out of the taxi for EVERY type (owner 2026-12-22). In: walk along the landing until the handle is in the arm's reach (`TipsyBody._reach_spot`, upright, never leaning), open, back to the seat, sit on the edge, legs in one by one, swing forward, pull the door shut. Out: push the door open, swing round to face out, legs out, stand up, walk clear, turn back, shut it, to the stairs. The couple boards by the right door (she slides across) and leaves by the left one. The Partier, Tourist and Shady hand over to it at the open door |
| load_moves.gd / pack_moves.gd / bag_moves.gd | `LoadMoves` (extends TipsyBody, sober): a bag at the car door: door wide, a step back on a longer level landing (`LAND`, only for `TYPES`; cutscenes `_stand` = the spot at the door, `_top` = the stairs' end), the flight to the seat through the doorway, the drag out. `PackMoves` = the Tourist's backpack (`stow`, `fetch`: off, round, thrown in; out, on again riding down, loose straps simulated by `Tourist.Pack.swing`), `BagMoves` = the Shady's sports bag (lifted by both hands, pushed in end first; out, passed to the other hand). Studio film without the car: tools/render_pack.gd (`--bag` = the Shady); hands through the straps frame by frame: `python tools/strap_frames.py`; what goes through what: `--acting-clash` (tools/clash.gd, clash_watch.gd) |
| party_glow.gd | `PartyGlow` (style `Models.STYLE_PARTIER`): the Partier's glow necklace and bracelets: tubes shaped to the body mesh when the person is made, colours from the outfit seed; bracelets follow the forearm |
| hand_aim.gd | `HandAim`: modifier after the arm IK: turns a wrist to [fingers, palm] (`hand_basis`), `curls` per finger bone = extra radians, or [pose rotation, weight] = absolute |
| arm_room.gd | `ArmRoom`: keeps a seated person's hands and forearms out of their own legs, belly, face, the cushion and the bag beside them (girth measured off each body's mesh; used by PaxActing `_place_hand`; `--no-arm-room` = off, to compare) |
| soles.gd | `Soles.keep(person)`: lifts a standing / walking person each frame so the shoes never sink into the floor (used by the stairs cut-ins and people waiting on pads) |
| models.gd | `Models` (vice-look experiment, switch `Models.ENABLED`): a look int = model + 11 * (skin + 7 * hair) + OUTFIT_STRIDE * outfit (`make_look`/`look_parts`, SKINS/HAIRS recolour the "Skin"/"Hair" materials, HAIR_MATS = hair with a plain colour name, head mesh only; outfit = seed for clothes colours per OUTFIT_SLOTS (`outfit_colors`), random for passengers, picked in the menu for the driver; `style` STYLE_EXEC/STYLE_VIP have their own palettes EXEC_SUITS, VIP_SUITS, VIP_DRESSES, and a VIP's gloves (put on in `person()`) and bag are picked apart (GLOVES / BAGS, may be the same colour), shoes = gloves, photos of all: tools/render_outfits.gd + `python tools/make_outfit_page.py` -> export/outfits.html); Quaternius cars/buses/trucks on hover pads, animated people, paints; `pose()` = procedural bone pose (sit/duck/recline/lean, call every frame OK), `hold()` = arm/head holds over any animation (bone_tweak.gd, a SkeletonModifier3D), `mirrored()` = same turns for the other side, `arm_ik()` = TwoBoneIK3D hand-to-target (handrail, door edge), `give_phone()` |
| warm_up.gd | `WarmUp` (node under the root, started by main.gd): in the first seconds after the launch makes every passenger body once, a job a frame, and loads the props, so the first boarding of a body model doesn't hitch. Main thread on purpose (a background thread hung, and people share meshes). Load props with `Models._scene(path)` (kept), not `load()`. New passenger types come from Passengers.TYPES by themselves; `--no-warm-up` turns it off |
| taxi_interior.gd + shaders/cab_inner.gdshader | `TaxiInterior`: mirror-view back cabin; walls = shrunk inside-out copy of the taxi body (measured cab: roof 0.66, sills 0.23), smoked tinted glass in the windows |
| taxi_doors.gd | `TaxiDoors`: `build_outline()` cuts doors out of any car model (box outline + optional raked-pillar slope; "glass": the whole side window goes with the door, two-sided; used for the cruiser front doors); rear doors clipped out of the taxi mesh + cab lining + glass (outline z 0.22..0.8, y -0.42..0.6, side x 0.95), hinged at the front; `car.doors`, `TaxiDoors.open(pivot, 0..1)` |

Text: `i18n/strings.csv` (keys, en, uk, ru). Number + noun: `Plural.n(count, "WORD_FLOORS")` (plural.gd; forms in
`WORD_*` rows, "one|other" en, "one|few|many" uk/ru); never put "%d поверхів" in a string. Man/woman forms in one cell
"Паливний скнара|Паливна скнара" -> `Plural.gender(text, Models.is_female(look))`. Text review page:
`python tools/make_text_review.py` (suggestions in tools/text_suggestions.json) -> export/translation_review.html. Assets licence log: `LICENSES.md`. Player docs: `README.md`.

## Rules and gotchas

- Never touch the scene tree from CityGen (it runs on worker threads). Instantiate in CityStreamer.
- A stop's doorway: fares.gd sets the shader globals `doorway_pos` / `doorway_out`; tower_wall clears the windows behind it, house_wall cuts the villa's door opening.
- Every world material needs `Sonar.apply(mat)` or the sonar ring won't show on it.
- Arrest timer: in a chase, during a passenger's stairs / cab close-up, only police.gd `_chase_in_scene` runs (chasers close in, the bust fills, red line in the upper bar via `Cutscenes.set_alert`); the arrest follows once the stairs are over. Patience, toll and clock stay frozen.
- Passenger lines must be true: fares.gd `_true_beats` / `_is_true` filter each part by the ride (tip, stars, late, bumps, paid, sick, police), `LINE_STOPS` = hellos naming a place (a share of those rides go there, `fare.line`; Exec/VIP stops get the line's name: `StopNames` name data `{"key": ...}`), `_rating_key` = the Streamer's rating exchange with the real rating (keys `PAX_STREAMER_TALK1_2_R<35-50>_D`, `_LOW_D`, chat `TALK1_3_HIGH/_LOW`). Stars: `Fares.stars_for` + Economy STAR_FROM / PATIENCE_SPAN. A new line that claims something: add its rule there.
- Pause works in cut-ins (cutscenes `_key_wait` stops the closing key skipping); skip = `confirm` (Enter, pad B), pause = Esc / pad Start.
- Money moves: GameState `moved` signal (every earn/spend/charge) -> HUD fly-in with the BANK_* name; red only for HudKit PENALTIES.
- Messages: `state.say(text, level, id)`: level "feed" (routine, default) or "good"/"warn"/"danger" (banner); same `id` = one banner refreshed, not a new one. Don't add HUD text lines: give a value a place in a zone (see hud.gd header).
- Player-facing text: `tr("KEY")` + add the key to the CSV in all three languages. Addresses/names are
  formatted at display time (StopNames) so a language switch updates them.
- Balance numbers only in economy.gd. World scale/layers only in world.gd.
- GDScript: don't name locals `basis`, `scale`, `visible`, `tan`, `load`, `sign` etc. (shadowing warnings).
  Typed `:=` fails on Variant/Dictionary values; give an explicit type.
- People rig (Quaternius): Foot.L/R hang off Root, not the shins: any code that bends legs must carry the feet (Models._feet_follow in pose()), or the shoes stretch to the standing floor.
- `export/` must hold an empty `.gdignore` (git-ignored folder, so a fresh checkout lacks it): without it Godot imports
  every trial take in export/voice_ab and the "all_resources" build packs them into the exe (found 2026-12-11, 3777 files).
- A temporary `--script` file must not name classes that use the `Sfx` autoload (RideTalk, SelfTalk...): they compile before it exists. Look nodes up with has_method().
- Height fog (`fog_height_density`) ignores distance: past the city's edge it also fills interiors (atmosphere `cab_shot`, `indoor` switch it off).
- Godot uses clockwise front faces (CityGen.CellData.box already handles it).
- PowerShell 5.1: `Set-Content -Encoding utf8` adds a BOM; prefer Write/Edit tools or strip the BOM.
  Empty-string args get dropped when passed to native exes.
- Smog look = thick distance fog when the player is below SMOG_TOP + height fog seen from above.
  The taxi is NOT fog-proof (owner rejected that). Pickup beams, route and sonar ignore fog on purpose.
- Stops reserve keep-clear AABBs so later-generated obstacles don't fill them; they're removed after the ride.
  Keep-clear only applies to DETAIL cells: towers/houses (SHELL) must never be dropped (floating stops bug).
- Commercial release: no film-derived names/characters/scenes (Fifth Element, Blade Runner) and no real
  brands (e.g. Wendy's). Log any third-party asset in LICENSES.md before using it.

## Notion (decision history, roadmap checklists; workspace page "Taxi 2049"; requirements are in TASK.md)

Fetch only the page you need:
- Draft idea (owner's original, don't edit): 42715fd3-58cd-80d7-a908-d2deb7e0a559
- Game Design Mindmap: 42715fd3-58cd-810c-9b15-d43345339778
- Critical Assessment: 42715fd3-58cd-81f2-b857-cfc5331874e0
- Project Plan & MVP Roadmap: 42715fd3-58cd-81ed-80b7-e74399094e8e
- Open Questions & Decisions (decision log): 42715fd3-58cd-8179-bb35-ccd3cbc9d960
For small updates use `update_content` / `insert_content`; the pages use `<b>` for bold, so match plain substrings.

## Status (update this when a milestone closes)

- Done: M0 setup, M1 flight feel, M2 core loop (Hailr offers, wall/roof/air stops with translated names
  and addresses, patience/pay/tips/rating, $600 daily lease, 3 strikes or rating <3.5 -> fired, $100k
  win, day/night, save/load, EN/UK/RU, repairs), sonar, dense smog obstacles, rubble on floors 1-20,
  traffic, neon sign names, night windows. M3 built (needs playtest): fuel + altitude economy, fatigue/
  hunger/rage, stations, sleep/naps, tow, totalled car as debt, traits, economy simulator.
- Balance 2026-12-27 (owner): fare $42 + $0.154/m (+40 %), repairs $15 per % (was 30), checked with the test players (TASK.md).
- Balance pass 1 done (fare was $30 + $0.11/m, smog x2.0, Crown x2.2; simulator includes crash/no-pay risk):
  good driver ~$1,000/day net, smog-inclusive beats smog-avoiding, careless drivers get fired, goal
  ~94 days without upgrades (M5 upgrades/permits are meant to speed up the late game).
- Feel pass (built, needs playtest): driver's face slice in a flipped mirror, damage look (sparks,
  soot/scratches, cracks at 50 %, blood at 75 %), stairs board/alight cut-ins, burning crash cut-in +
  Fly-By-Night Leasing depot (floor 400, north face of the home tower), punny number plates.
- Waiting on owner: M3 + feel-pass playtest, cab lean (car.lean: bones, torso tips at the hips against the body's bank + inertia, knees stay; mirror camera fixed to the tilting body), boarding with door/phone/handrail, translated neon signs, Ukrainian proofreading.
- Police (built Dec 2026, needs playtest): heat 0-3, patrol cruisers, stops with fine/bribe/drive off,
  grid chases, smog as the escape, warrant, impound, jail ending, two "lost them" cut-ins, naps end in a police stop. econ_sim doesn't model fines yet.
- Next (confirmed 2026-12-17, TASK.md section 12): finish 0.7.2 acting -> playtest + friends build (no new features
  before that) -> upgrades at the depot, Smog Permit (brings the sonar; owner, 2026-12-27) and Crown Permit, payment refusals, retire when you choose ->
  trademark search + Steam page -> arc A + demo -> Early Access.
- Suburbs (built Dec 2026, needs playtest): city ends ~2.5 km south in a smog bank, coastal suburbs,
  beach, sea, storm wall; ~1 in 8 city offers go there (x1.3), suburb pickups go back to the city.
- Home (Dec 2026, playtested, owner happy): the driver's room behind the garage (start, sleep, tea,
  snack, TV, repair-or-go at the door), auto fly-in cut-in at the garage, S-curve garage exit, the save
  keeps where the car is (or "at home").
  Reworked 2026-12-16 (owner approved): fridge and tea scenes, smooth props, dirt, sitting poses (TV tired, waking up plain).
- Sound first pass (Dec 2026, waiting on owner review of the clips): car, sonar, ambience, traffic, phone/money,
  garage/fuel, crash, doors, UI, volume sliders. Plan + later items (music, voices) on Notion page "Audio Design".
- 0.6.0 (built 2026-12-06, needs playtest): Tutorial (6 lessons), Creative mode (rules + presets, live editor in
  pause), food/station pointer with ↑↓←→ arrow and "186 пов." floors, female breathing (el/breath_*_f).
- Passengers + voices (built 2026-12-08, needs playtest): 10 types with their rules and events, passenger dialogues
  and driver self-talk voiced in EN/UK/RU with subtitles. Simplified for now: the Shady "tail" is a challenge (smog or
  speed for 8 s, no real chasing car), the couple's "pick a side" answer is random; econ_sim doesn't model types yet.
  The couple both use the stairs (cutscenes.gd `_couple`, `_as_second`, his own path `_path2`): ladies first (owner),
  out of the doorway side by side, then he follows a step behind (FOLLOW), rides up STEP_BACK treads behind her and waits on the landing (WAIT_AT) while she
  gets in (she leaves the door open), then gets in and shuts it; getting out he slides across right behind her and
  shuts the door by hand while she rides down (owner 2026-12-25), then follows; each steps onto the stairs right away and finishes the turn riding (`step_on`, `_hold_on`). The hello (BOARD lines) plays in a cab close-up right after the stairs
  (Fares `_cab_scene`, Enter skips; `--hello=<n>` picks the line in tests); only `Passengers.SAID_OUTSIDE` lines (the VIP's
  "clean in there?") are said on the stairs, their seated gestures then play silently (`PaxActing.act_silently`).
  The stairs are an escalator (cutscenes.gd `_belt`): still until someone steps on, coasting to a stop when the last one is
  off, motor sound with it; people ride locked to a tread (`_ridden`, whole-tread timing), fixed landing plate at the door,
  the top tread lies in a notch in the plate (NOTCH_*, UNDER_DEEP: no two lit strips level with each other, they flicker) and the treads run in under it; scenes free their moves with `_free_moves()` / `let_go()` (lambdas on self leaked). `--cut-cam-close` = close camera (couple: him). Building doorways (fares.gd `_door_glow`, shaders/door_haze.gdshader): the
  corridor (GATE_DEPTH 1.3 m) is full of HAZE_SLICES thin glowing yellow haze layers people walk into and vanish; the lit floor patch is shaped by the
  opening and cut by the sliding door (which slides left), the light comes on as it opens.
  Phone: Tab cycles Hailr (on a ride: the current ride) -> SMOGBANK -> hidden.
- Known gaps: police cruisers and AI cars pass through each other (traffic avoids traffic only); econ_sim doesn't model suburb fares yet. Neon signs are brand data
  (StopNames.brand / brand_text) written out by CityStreamer and rewritten on a language switch.
