class_name Career
extends RefCounted
## Career slots and what the menu hands to the game (static: survives the scene reload between the
## menu and the game).
##
## - Saves: user://saves/slot1..3.json (shown in the menu); slot 0 is a hidden slot that test runs
##   (--test-fare, --new-game, ...) use, so they never touch the player's careers. The old single
##   user://save.json is moved into slot 1 on first start.
## - Settings (language): user://settings.json, for the whole game.

const SLOTS := 3
const DIR := "user://saves/"
const OLD_SAVE := "user://save.json"
const SETTINGS := "user://settings.json"
const TEST_FLAGS := ["--test-fare", "--test-suburb", "--test-needs", "--autopilot", "--perf",
	"--auto-traits", "--new-game", "--test-home", "--test-police"]

static var menu := true          # the scene shows the menu (true) or the game (false)
static var slot := 1             # career being played
static var pending := {}         # a new career from the menu: {name, look, strength, flaw}; {} = load the save
static var look := 0             # the driver's model (Models.PEOPLE index), read by Car
static var wizard_slot := 0      # open the menu straight at "new career" for this slot (after a game over)
static var reel := false          # --reel: hide the player's careers from the title screen
static var tutorial := false      # the tutorial (tutorial.gd) is being played (in TUTORIAL_SLOT; tests: slot 0)
static var test_look := 0        # --look=<n>
static var _checked_args := false
const TUTORIAL_SLOT := 9         # the tutorial's own save (slot9.json): resumed from its lesson, restartable


## Test runs skip the menu and play in the hidden slot 0. Called once at startup.
static func check_args() -> void:
	if _checked_args:
		return
	_checked_args = true
	for a in OS.get_cmdline_user_args():
		if a in TEST_FLAGS or a.begins_with("--spawn-y=") or a.begins_with("--sound-demo=") or a.begins_with("--test-save") \
				or a.begins_with("--playtest="):
			menu = false
			slot = 0
		if a == "--reel" or a == "--reel-update":   # the gameplay / 0.7.1 reels start at the menu but play in slot 0
			slot = 0
			reel = true
		if a == "--tutorial":   # the player's tutorial, resumed where it was left
			menu = false
			slot = TUTORIAL_SLOT
			tutorial = true
		if a == "--test-tutorial" or a == "--test-tutorial-resume":   # the test slot: fresh, or go on from its save
			menu = false
			slot = 0
			tutorial = true
			if a == "--test-tutorial":
				pending = {"name": "Driver"}
	for a in OS.get_cmdline_user_args():   # (--test-save runs side by side: a file each, save_test.gd deletes it)
		if a.begins_with("--look=") and slot == 0:   # (the driver in a test: Models.PEOPLE index)
			test_look = a.get_slice("=", 1).to_int()
		if a.begins_with("--test-slot=") and slot == 0:
			slot = clampi(a.get_slice("=", 1).to_int(), 20, 29)
	migrate()


static func path(s: int) -> String:
	return DIR + "slot%d.json" % s


static func exists(s: int) -> bool:
	return FileAccess.file_exists(path(s)) or FileAccess.file_exists(path(s) + ".bak")


static func migrate() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	if FileAccess.file_exists(OLD_SAVE) and not exists(1):
		var data := _read(OLD_SAVE)
		if not data.is_empty():
			data["name"] = "Driver"
			_write(path(1), data)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OLD_SAVE))


## What the menu shows for a slot: the save's data, or {} if it's empty.
static func summary(s: int) -> Dictionary:
	return _read(path(s)) if exists(s) else {}


## The tutorial's save: {} (never started), else its data: "tutorial_lesson" (1-6), "over" (finished).
static func tutorial_summary() -> Dictionary:
	return summary(TUTORIAL_SLOT)


static func delete(s: int) -> void:
	for ext in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path(s) + ext):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path(s) + ext))


## Slot `s` from day 1 with the same driver: name, look, strength, flaw and, in creative, its rules and money
## (owner, 2026-12-26). The game starts it at the next scene reload.
static func again(s: int) -> void:
	var d := summary(s)
	var body: Dictionary = d.get("needs", {})
	pending = {"name": str(d.get("name", "Driver")), "look": int(d.get("look", 0))}
	for id: String in ["strength", "flaw"]:
		if body.has(id):
			pending[id] = str(body[id])
	if bool(d.get("creative", false)):
		pending["rules"] = d.get("rules", {})
		pending["money"] = float(d.get("start_money", Economy.START_MONEY))
	delete(s)
	slot = s
	look = int(pending.look)
	menu = false


## The slot played most recently (0 if none can be continued).
static func last_slot() -> int:
	if reel:
		return 0
	var best := 0
	var best_time := -1.0
	for s in range(1, SLOTS + 1):
		var d := summary(s)
		if d.is_empty() or d.get("over", false):
			continue
		var t := float(d.get("played", 0.0))
		if t > best_time:
			best_time = t
			best = s
	return best


static func first_empty() -> int:
	for s in range(1, SLOTS + 1):
		if not exists(s):
			return s
	return 0


## Rating from a save's ratings list (5.0 with no rides yet).
static func rating_of(d: Dictionary) -> float:
	var rs: Array = d.get("ratings", [])
	if rs.is_empty():
		return 5.0
	var sum := 0.0
	for r in rs:
		sum += float(r)
	return sum / rs.size()


## A driver's name for display: the placeholder "Driver" (old saves, tests) is translated.
static func shown_name(driver_name: String) -> String:
	if driver_name == "" or driver_name == "Driver":
		return TranslationServer.translate("DRIVER_DEFAULT")
	return driver_name


static func day_of(d: Dictionary) -> int:
	return int(float(d.get("total_minutes", 0.0)) / 1440.0) + 1


# ---------------------------------------------------------------- settings

## The game's language: the player's choice, or the computer's language if the game has it.
static func locale() -> String:
	var lang := str(_read(SETTINGS).get("locale", ""))
	return lang if lang in GameState.LOCALES else GameState.system_locale()


static func set_locale(lang: String) -> void:
	var s := _read(SETTINGS)
	s["locale"] = lang
	_write(SETTINGS, s)
	TranslationServer.set_locale(lang)


## Full screen (borderless, the whole monitor) or a window. On by default.
static func fullscreen() -> bool:
	return bool(_read(SETTINGS).get("fullscreen", true))


static func set_fullscreen(on: bool) -> void:
	var s := _read(SETTINGS)
	s["fullscreen"] = on
	_write(SETTINGS, s)
	apply_window()


## Windows, panels and dirt on the towers by day (tower_wall.gdshader); off = plain walls, for weaker computers. On by default.
static func wall_detail() -> bool:
	if "--quality=low" in OS.get_cmdline_user_args():   # (as a player gets it with Low)
		return false
	return bool(_read(SETTINGS).get("wall_detail", true))


static func set_wall_detail(on: bool) -> void:
	var s := _read(SETTINGS)
	s["wall_detail"] = on
	_write(SETTINGS, s)


## Graphics quality (owner, 2026-12-29): how large the city is drawn before it's scaled up to the screen; panels stay sharp.
## Medium = 67 %, sharpened (FSR 1): ~10.6 ms a frame instead of 17.5 on a GTX 1050 Ti, room for weather.
## Low = for old computers (0.8.0, target 30 a second; what it saves: tools/low_cost.gd): half the size, the cheap
## smoothing of edges (FXAA, free; MSAA cost 1.4 ms on a GTX 1050 Ti), no glow, no shadows, plain walls (wall_detail), fewer cars closer by (traffic.gd), the mirror every other frame (rear_view.gd).
const QUALITIES := ["high", "medium", "low"]
const LOW_SCALE := 0.5


## The saved level; "" = none yet (quality_pick.gd measures and picks one). Films, tests and tools are always "high",
## unless they say `--quality=medium`.
static func quality() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			return a.get_slice("=", 1)
	if DisplayServer.get_name() == "headless" or Engine.get_write_movie_path() != "" or not OS.get_cmdline_user_args().is_empty():
		return "high"
	var q := str(_read(SETTINGS).get("quality", ""))
	return q if q in QUALITIES else ""


static func set_quality(q: String) -> void:
	var s := _read(SETTINGS)
	s["quality"] = q
	s["wall_detail"] = q != "low"   # (can be changed on its own afterwards)
	_write(SETTINGS, s)


## Puts the level to work: the window here, the sun and the walls through their groups.
static func apply_quality(tree: SceneTree) -> void:
	var q := quality()
	var full := q == "high" or q == ""
	tree.root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q == "medium" else Viewport.SCALING_3D_MODE_BILINEAR
	tree.root.scaling_3d_scale = 1.0 if full else (LOW_SCALE if q == "low" else 0.67)
	tree.root.msaa_3d = Viewport.MSAA_DISABLED if q == "low" else Viewport.MSAA_4X   # (as in project.godot)
	tree.root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == "low" else Viewport.SCREEN_SPACE_AA_DISABLED
	tree.call_group("sky", "apply_quality")
	tree.call_group("quality", "apply_quality")
	tree.call_group("city", "apply_wall_detail")


## Puts the window in the saved mode. Not in headless runs or while recording a movie (tests, reels).
static func apply_window() -> void:
	# (--write-movie is not in OS.get_cmdline_args(): the engine eats it; ask the Engine instead)
	if DisplayServer.get_name() == "headless" or Engine.get_write_movie_path() != "":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen() else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)


## The kinds of cut-in scenes the player can have skipped every time (owner, 2026-12-27): passengers getting in and out,
## the hello in the cab, stations, home + its garage, arrests + "lost them", the wrecked car + its replacement.
const SCENES := ["board", "cab", "service", "home", "police", "wreck"]


## Is this kind of scene skipped every time? The player's setting counts in their careers and the tutorial only;
## tests say it with `--skip-scenes=all` or a list.
static func skips(kind: String) -> bool:
	if slot >= 1 and slot <= TUTORIAL_SLOT:
		return skip_setting(kind)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--skip-scenes="):
			var list := a.get_slice("=", 1).split(",")
			return kind in SCENES and ("all" in list or kind in list)
	return false


static func skip_setting(kind: String) -> bool:
	var s := _read(SETTINGS)
	var old := kind == "cab" and bool(s.get("skip_cab", false))   # (up to 0.7.1 only the cab had a setting)
	return bool((s.get("skip_scenes", {}) as Dictionary).get(kind, old))


static func set_skip(on: bool, kinds: Array) -> void:
	var s := _read(SETTINGS)
	var all: Dictionary = s.get("skip_scenes", {})
	for kind: String in kinds:
		all[kind] = on
	s["skip_scenes"] = all
	_write(SETTINGS, s)


## Does skipping a scene by hand bring up the question? Until "Don't ask again" is ticked there (owner, 2026-12-29):
## then never again, for any kind, whatever is changed in Settings later.
static func asks_skip() -> bool:
	return bool(_read(SETTINGS).get("ask_skip", true))


static func stop_asking_skip() -> void:
	var s := _read(SETTINGS)
	s["ask_skip"] = false
	_write(SETTINGS, s)


## The newer version the player chose not to get (update_check.gd): not offered again by itself.
static func update_passed() -> String:
	return str(_read(SETTINGS).get("update_passed", ""))


static func pass_update(version: String) -> void:
	var s := _read(SETTINGS)
	s["update_passed"] = version
	_write(SETTINGS, s)


## Sound volumes 0..1 (Sfx.VOLUMES keys: master, effects, ambience, music, interface).
static func volume(key: String) -> float:
	return clampf(float(_read(SETTINGS).get("vol_" + key, {"master": 0.8, "music": 0.5}.get(key, 1.0))), 0.0, 1.0)


static func set_volume(key: String, v: float) -> void:
	var s := _read(SETTINGS)
	s["vol_" + key] = snappedf(clampf(v, 0.0, 1.0), 0.01)
	_write(SETTINGS, s)


# ---------------------------------------------------------------- files

## Reads a JSON file; if it is missing, empty or broken (the game was killed mid-save), the backup
## copy (<file>.bak, the save before the last one) is used instead.
static func _read(file: String) -> Dictionary:
	var data := _parse(file)
	if data.is_empty() and FileAccess.file_exists(file + ".bak"):
		data = _parse(file + ".bak")
		if not data.is_empty():
			push_warning("[career] %s could not be read: using the backup" % file)
	return data


static func _parse(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {}
	var f := FileAccess.open(file, FileAccess.READ)
	if not f:
		return {}
	var text := f.get_as_text()
	if text.strip_edges() == "":
		return {}
	var data: Variant = JSON.parse_string(text)
	return data if typeof(data) == TYPE_DICTIONARY else {}


## Crash-safe write: the new data goes to <file>.tmp first; only once that is complete is the old
## file kept as <file>.bak and the .tmp renamed into place. A crash or a killed process at any
## moment leaves either the old save or the new one, never an empty file.
static func _write(file: String, data: Dictionary) -> void:
	var tmp := file + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if not f:
		push_warning("[career] can't write %s (error %d)" % [tmp, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify(data))
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok or _parse(tmp).is_empty():
		push_warning("[career] writing %s failed: the old file is kept" % file)
		return
	var g_file := ProjectSettings.globalize_path(file)
	if FileAccess.file_exists(file) and not _parse(file).is_empty():
		DirAccess.copy_absolute(g_file, g_file + ".bak")
	DirAccess.remove_absolute(g_file)
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), g_file)
	if err != OK:
		push_warning("[career] can't move %s into place (error %d)" % [tmp, err])
