class_name UpdateCheck
extends HTTPRequest
## Once per launch, when the title menu comes up (menu.gd `_ready`): asks GitHub which release is the newest. Newer than
## this game = `found` -> menu.gd asks: get it (the browser downloads this computer's file) or stay (`stay()`: that
## version isn't offered again by itself, a button on the title stays). No internet, no answer, anything odd = nothing
## happens. Nothing about the player is sent. Not in tests, films and headless runs; `--update-test=0.9.0` = pretend
## the newest one is 0.9.0.

signal found

const REPO := "albert-tarly/skyfare"
const LATEST := "https://api.github.com/repos/" + REPO + "/releases/latest"   # (drafts and pre-releases don't count)
const PAGES := "https://github.com/" + REPO + "/releases/"                    # nothing outside of here is ever opened
const FILES := {"Windows": "-windows.exe", "Linux": "-linux-x86_64.tar.gz", "macOS": "-macos.zip"}

static var newer := ""      # the newer version, "" = none known
static var link := ""       # what to open for it
static var _asked := false  # one question to GitHub per launch (the menu is rebuilt after every career)


static func current() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Is version a newer than b? "0.10.0" > "0.9.1"; a finished "0.8.0" > "0.8.0-test2".
static func is_newer(a: String, b: String) -> bool:
	var x := a.get_slice("-", 0).split(".")
	var y := b.get_slice("-", 0).split(".")
	for i in 3:
		var m := x[i].to_int() if i < x.size() else 0
		var n := y[i].to_int() if i < y.size() else 0
		if m != n:
			return m > n
	return b.contains("-") and not a.contains("-")


## GitHub's answer -> `newer` and `link`. False = nothing newer, or not an answer we understand.
static func read(answer: Variant, system: String) -> bool:
	if not answer is Dictionary:
		return false
	var d: Dictionary = answer
	var version := str(d.get("tag_name", "")).trim_prefix("v")
	var shape := RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+$")
	if shape.search(version) == null or not is_newer(version, current()):
		return false
	link = PAGES + "tag/v" + version
	var files: Variant = d.get("assets", [])
	if files is Array:
		for f: Variant in files:
			if f is Dictionary:
				var url := str((f as Dictionary).get("browser_download_url", ""))
				if url.begins_with(PAGES + "download/") and url.ends_with(str(FILES.get(system, "?"))):
					link = url
	newer = version
	return true


func start() -> void:
	if _asked:
		return
	_asked = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--update-test="):
			if read({"tag_name": "v" + a.get_slice("=", 1)}, OS.get_name()):
				found.emit.call_deferred()
			return
	if not OS.get_cmdline_user_args().is_empty() or DisplayServer.get_name() == "headless" or Engine.get_write_movie_path() != "":
		return
	timeout = 10.0
	body_size_limit = 1 << 20
	request_completed.connect(_answered)
	request(LATEST, ["Accept: application/vnd.github+json"])


func _answered(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != RESULT_SUCCESS or code != 200:
		return
	var json := JSON.new()   # (parse_string would print an error for a broken answer)
	if json.parse(body.get_string_from_utf8()) == OK and read(json.data, OS.get_name()):
		found.emit()
