class_name GameState
extends Node
## Money, clock, daily lease, driver rating, win/lose and save/load.
## Test flags: --new-game, --fast-clock=<multiplier>, --lang=en|uk|ru

signal message(text: String)
signal game_over(title: String, text: String)

const SAVE_PATH := "user://save.json"
const LOCALES := ["en", "uk", "ru"]

var car: Node
var needs: Node                      # set by main; saved with the game
var loaded: Dictionary = {}          # raw save data (Needs reads its part from here)
var paused := false                  # e.g. while choosing traits: the clock stops
var money := float(Economy.START_MONEY)
var debt := 0.0                      # e.g. a totalled car; paid off with the morning lease
var total_minutes := 0.0             # in-game minutes since day 1, 06:00
var strikes := 0                     # missed lease payments in a row
var ratings: Array[float] = []
var rides := 0
var over := false
var time_scale := 1.0
var locale := "en"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var loaded := false
	if not "--new-game" in args:
		loaded = load_game()
	if not loaded:
		locale = system_locale()   # a saved game keeps the language the player chose (F2)
	for a in args:
		if a.begins_with("--fast-clock="):
			time_scale = a.get_slice("=", 1).to_float()
		elif a.begins_with("--lang="):
			locale = a.get_slice("=", 1)
	TranslationServer.set_locale(locale)
	if loaded:
		say(tr("MSG_LOADED") % [day(), Economy.money(money)])
	else:
		_charge_lease()   # day 1 starts with paying for the car
		save_game()


func _process(delta: float) -> void:
	if over or paused:
		return
	advance_minutes(delta * time_scale * Economy.GAME_MINUTES_PER_SECOND)


## Moves the clock forward (also used for sleeping); charges the lease for every new morning.
func advance_minutes(minutes: float) -> void:
	var before := day()
	total_minutes += minutes
	for d in range(before + 1, day() + 1):
		_charge_lease(d)
		if over:
			return
		if d == 8:
			say(tr("MSG_WEEK"))
	if day() > before:
		save_game()


func day() -> int:
	return int(total_minutes / 1440.0) + 1


func hour() -> float:
	return fmod(total_minutes / 60.0 + Economy.DAY_START_HOUR, 24.0)


func clock_text() -> String:
	var m := int(hour() * 60.0)
	return "%02d:%02d" % [m / 60, m % 60]


func rating() -> float:
	if ratings.is_empty():
		return 5.0
	var sum := 0.0
	for r in ratings:
		sum += r
	return sum / ratings.size()


func earn(amount: float) -> void:
	money += amount
	if money - debt >= Economy.GOAL:
		_end(tr("END_WIN_TITLE"), tr("END_WIN_TEXT") % [Economy.money(money), day()])


func spend(amount: float) -> bool:
	if money < amount:
		return false
	money -= amount
	return true


func add_rating(stars: float) -> void:
	ratings.append(stars)
	while ratings.size() > Economy.RATING_WINDOW:
		ratings.pop_front()
	rides += 1
	if rides >= Economy.RATING_MIN_RIDES and rating() < Economy.RATING_FIRE_BELOW:
		_end(tr("END_FIRED_TITLE"), tr("END_FIRED_RATING") % Economy.RATING_FIRE_BELOW)


func say(text: String) -> void:
	print("[game] ", text)
	message.emit(text)


## The computer's language if the game has it (e.g. "uk_UA" -> "uk"), otherwise English.
static func system_locale() -> String:
	var lang := OS.get_locale_language()
	return lang if lang in LOCALES else "en"


func cycle_language() -> void:
	locale = LOCALES[(LOCALES.find(locale) + 1) % LOCALES.size()]
	TranslationServer.set_locale(locale)
	say(tr("MSG_LANGUAGE") % tr("LANG_NAME"))
	save_game()


func new_game() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	get_tree().reload_current_scene()


func _charge_lease(for_day := -1) -> void:
	var d := day() if for_day < 0 else for_day
	var instalment := minf(debt, Economy.DEBT_INSTALMENT)   # a totalled car is paid off bit by bit
	debt -= instalment
	var due := Economy.LEASE + instalment
	money -= due
	if money < 0.0:
		strikes += 1
		say(tr("MSG_LEASE_MISSED") % [d, strikes, Economy.MAX_STRIKES])
		if strikes >= Economy.MAX_STRIKES:
			_end(tr("END_FIRED_TITLE"), tr("END_FIRED_LEASE"))
	else:
		strikes = 0
		say(tr("MSG_LEASE_PAID") % [d, Economy.money(due)])


func _end(title: String, text: String) -> void:
	if over:
		return
	over = true
	print("[game] END: ", title, " - ", text)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	game_over.emit(title, text)


func save_game() -> void:
	if over:
		return
	var data := {
		"version": 1,
		"money": money,
		"debt": debt,
		"total_minutes": total_minutes,
		"strikes": strikes,
		"ratings": ratings,
		"rides": rides,
		"locale": locale,
		"damage": car.get("damage") if car else 0.0,
		"sonar": car.get("sonar_health") if car else 100.0,
		"plate": car.get("plate") if car else "",
		"needs": needs.call("to_dict") if needs else loaded.get("needs", {}),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return false
	var data: Variant = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = data
	loaded = d
	money = float(d.get("money", Economy.START_MONEY))
	debt = float(d.get("debt", 0.0))
	total_minutes = float(d.get("total_minutes", 0.0))
	strikes = int(d.get("strikes", 0))
	rides = int(d.get("rides", 0))
	locale = str(d.get("locale", "en"))
	ratings.clear()
	for r in d.get("ratings", []):
		ratings.append(float(r))
	if car:
		car.set("damage", float(d.get("damage", 0.0)))
		car.set("sonar_health", float(d.get("sonar", 100.0)))
		if str(d.get("plate", "")) != "":
			car.call("set_plate", str(d.plate))
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
