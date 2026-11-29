# Skyfare: notes for Claude

- Owner is not a programmer or 3D artist: explain what to test after each change, in plain words.
- Engine: Godot 4.7.2, GDScript, Forward+. Executable (winget install):
  `%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe`
- Verify changes yourself before handing over:
  - Script errors: `<godot> --headless --path . --quit-after 240`
  - Visual check: `<godot> --path . --write-movie <scratch>/f.png --fixed-fps 30 --quit-after 300 -- --autopilot`, then look at frames.
- Design source of truth: Notion page "Taxi 2049" (Mindmap, Assessment, Roadmap, Open Questions & Decisions). Tick roadmap items there when done.
- Commercial Steam release: no film-derived names/characters/scenes; log every third-party asset in LICENSES.md before use.
- Scale: 1 floor = 3.5 m; full city is 600 floors (~2.1 km). Smog layer = lowest part, faked with height fog for now.
- All player-facing text must go through Godot translation (tr()) once M2 localisation lands (EN, UK, RU).
