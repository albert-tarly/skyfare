class_name KeyCaps
## Drawn keys inside any text: i18n/strings.csv says `{Tab}: hide`, the player sees a key with "Tab" on it.
## Each key is one character of our own font assets/ui/fonts/keycaps.ttf (made by tools/make_keycaps.gd, a fallback of
## ui_font.tres), so it works in every label, at any size and colour. `dress_all()` (Sfx, at the launch) puts them into the
## loaded translations and glues a key to its action, so a line never breaks between them. A new key: add it at the END of KEYS, then run
## the tool and --import.

const KEYS := ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z",
	"0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "Tab", "Esc", "Enter", "Space", "Shift", "Ctrl", "Backspace", "F3", "<", ">", "-", "+", "Alt", "F11"]
const FIRST := 0xE100          # private-use characters: no real letter lives there
const NBSP := "\u00a0"
const SHORT := 26              # an action up to this long stays on one line whole

static var _done := false


static func cap(key: String) -> String:
	var i := KEYS.find(key)
	return key if i < 0 else String.chr(FIRST + i)


## "W / S", "1-3, H" -> the same with drawn keys (the Controls page).
static func keys(text: String) -> String:
	return _swap(text, "[A-Za-z0-9]+|[<>]|(?<![0-9])[-+]", 0)


## A text from the CSV: `{Tab}` -> the drawn key, held together with what it does.
static func dress(text: String) -> String:
	if not text.contains("{"):
		return text
	var t := _swap(text, "\\{([A-Za-z0-9]+|[-<>+])\\}", 1)
	if t == text:
		return text   # {num}, {dir}: StopNames' own places
	var k := "[\\x{E100}-\\x{E1FF}]"
	t = _sub(t, "(%s)-(?=%s)" % [k, k], "$1\u2011")            # 1-3: a hyphen that doesn't break
	t = _sub(t, "(%s) / (?=%s)" % [k, k], "$1" + NBSP + "/" + NBSP)
	var re := RegEx.create_from_string("%s:? [^·().\\n]*" % k)
	var out := ""
	var at := 0
	for m in re.search_all(t):
		var s := m.get_string().strip_edges(false, true)
		var tail := m.get_string().substr(s.length())
		var short := s.contains(": ") and s.length() <= SHORT
		s = s.replace(" ", NBSP) if short else _sub(s, "(%s:?) " % k, "$1" + NBSP)
		out += t.substr(at, m.get_start() - at) + s + tail
		at = m.get_end()
	return out + t.substr(at)


## For the log: the keys as plain words again.
static func plain(text: String) -> String:
	for i in KEYS.size():
		text = text.replace(String.chr(FIRST + i), KEYS[i])
	return text.replace(NBSP, " ").replace("\u2011", "-")


static func dress_all() -> void:
	if _done:
		return
	_done = true
	for lang in TranslationServer.get_loaded_locales():
		var tr_file := TranslationServer.get_translation_object(lang)
		for id in tr_file.get_message_list():
			var was := str(tr_file.get_message(id))
			var now := dress(was)
			if now != was:
				tr_file.add_message(id, now)


static func _swap(text: String, pattern: String, group: int) -> String:
	var out := ""
	var at := 0
	for m in RegEx.create_from_string(pattern).search_all(text):
		var key := m.get_string(group)
		out += text.substr(at, m.get_start() - at) + (cap(key) if key in KEYS else m.get_string())
		at = m.get_end()
	return out + text.substr(at)


static func _sub(text: String, pattern: String, to: String) -> String:
	return RegEx.create_from_string(pattern).sub(text, to, true)
