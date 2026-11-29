# Skyfare: notes for Claude

- Owner is not a programmer or 3D artist: explain what to test after each change, in plain words.
- Engine: Godot 4.7.2, GDScript, Forward+. Executable (winget install):
  `%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe`
- Verify changes yourself before handing over:
  - Script errors: `<godot> --headless --path . --quit-after 240`
  - Visual check: `<godot> --path . --write-movie <scratch>/f.png --fixed-fps 30 --quit-after 300 -- --autopilot`, then look at frames.
  - Lag check: `<godot> --path . --quit-after 900 -- --autopilot --perf --spawn-y=1300` prints worst frame time, position and damage every 2 s (60 fps = 16.7 ms; the first 2 s include startup).
  - `--spawn-y=<metres>` starts away from the garage (smog < 1050, Lanes 1050-1925, Crown above).
- City generation runs on worker threads (CityGen is pure/thread-safe; CityStreamer instantiates on the main thread). Never touch the scene tree from CityGen.
- Every world material needs `Sonar.apply(mat)` so the sonar ring can draw on it.
- Design source of truth: Notion page "Taxi 2049" (Mindmap, Assessment, Roadmap, Open Questions & Decisions). Tick roadmap items there when done.
- Commercial Steam release: no film-derived names/characters/scenes; log every third-party asset in LICENSES.md before use.
- Scale: 1 floor = 3.5 m; full city is 600 floors (~2.1 km). Smog layer = lowest part, faked with height fog for now.
- All player-facing text goes through `tr("KEY")`; add every new key to `i18n/strings.csv` in en, uk and ru (owner proofreads Ukrainian). Run `--import` after editing the CSV.
- Balance numbers live only in `scripts/economy.gd`.
- Gameplay checks: `-- --new-game --test-fare` (ride loop), `-- --new-game --fast-clock=1000` (days, lease strikes, firing). Look for `[game]` lines in the output.
- The save file is `%APPDATA%\Godot\app_userdata\Skyfare\save.json`.
