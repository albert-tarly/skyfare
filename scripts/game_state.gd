class_name GameState
extends Node
## Money, clock, daily lease, driver rating, win/lose and save/load (into the Career slot).
## Test flags: --new-game, --fast-clock=<multiplier>, --lang=en|uk|ru

## A message for the player. `level`: "feed" (routine, small, top-left), "good" / "warn" / "danger"
## (a banner, top centre). `id`: the same id twice refreshes one banner instead of stacking two.
signal message(text: String, level: String, id: String, app: String)
signal game_over(title: String, text: String)
signal moved(amount: float, what: String)   # any money in or out, with its BANK_* key (the HUD's fly-in)
signal morning()                     # 06:00: a new day began and the lease was taken (or missed)
signal booked(entry: Dictionary)     # a new line in the bank statement (the phone's Bank screen)

const LOCALES := ["en", "uk", "ru"]
const LEDGER_SIZE := 150             # bank statement lines kept (and saved)
const INBOX_SIZE := 60               # messages kept (and saved)
const LEDGER_MERGE_MINUTES := 20.0   # the same small charge again this soon adds to the last line (pump, toll)

var car: Node
var needs: Node                      # set by main; saved with the game
var home: Node                       # the driver's room (main); saved: at home or out in the car
var police: Node                     # police.gd; saved: unpaid fines, a stop or chase under way, an arrest
var fares: Node                      # fares.gd; saved: the ride, whoever is on board and Farewell's offers
var cutscenes: Node                  # where a cut-in under way leaves the car (saved as if it had finished)
var loaded: Dictionary = {}          # raw save data (Needs reads its part from here)
var paused := false                  # e.g. while choosing traits: the clock stops
var money := float(Economy.START_MONEY)
var debt := 0.0                      # e.g. a totalled car; paid off with the morning lease
var total_minutes := 0.0             # in-game minutes since day 1, 06:00
var lease_paid := false              # this morning's lease was charged and there was money for it
var strikes := 0                     # missed lease payments in a row
var ratings: Array[float] = []
var rides := 0                       # rated ones, cancelled and aborted too
var completed := 0                   # rides taken to the drop-off (the Farewell profile)
## The bank statement, newest last: {m: game minute, a: amount (+ in, - out), k: CSV key of what it was,
## b: balance after, d: debt added (a totalled car: no money moves, the debt grows)}.
var ledger: Array[Dictionary] = []
## The phone's messages, newest last: {m: game minute, from: CSV key of who sent it, k: which (its text = INBOX_<k>),
## a: what goes into the text (numbers = money), read: seen in the Messages app}.
var inbox: Array[Dictionary] = []
var stats := CareerStats.fresh(1)    # career_stats.gd
var won := false                       # the goal was reached just now (menu.gd plays the last song)
var radio := {"on": "", "t": 0.0}     # the station that is on ("" = off) and its clock (radio.gd)
var gear := Permits.fresh(false)     # permits and the auto-sonar (permits.gd)
var over := false
var time_scale := 1.0
var locale := "en"
var driver_name := "Driver"
var look := 0                        # the driver's model (Models.PEOPLE), see Career.look
var creative := false                # a creative career: its own rules (saved, changeable in the pause menu)
var start_money := float(Economy.START_MONEY)   # what a creative career began with
var rules := Rules.all_on()          # which systems are on (rules.gd); the tutorial switches them itself
var tutorial_step := -1              # the tutorial's step and lesson (1-6), saved in its slot
var tutorial_lesson := 1


## Is this game system on? (fuel, hunger, fatigue, rage, lease, tolls, firing, goal, police, traffic,
## damage, patience; see rules.gd)
func rule(id: String) -> bool:
	return bool(rules.get(id, true))


## Is this fitted: "smog" (permit + sonar), "crown" (permit), "auto" (the auto-sonar)?
func has(id: String) -> bool:
	return bool(gear.get(id, false))


## Buys it at the depot (depot.gd). False: not on sale yet, or not enough money.
func buy(id: String) -> bool:
	var cost := Permits.price(id, completed)
	if has(id) or Permits.locked(id, gear, completed) != "" or (cost > 0 and not spend(cost, "BANK_" + id.to_upper())):
		return false
	gear[id] = true
	_fit()
	save_game()
	return true


func auto_sonar() -> bool:
	return has("auto") and bool(gear.auto_on)


func set_auto_sonar(on: bool) -> void:
	gear.auto_on = on
	Sfx.play("k/select_001", -6.0, 1.3 if on else 1.0)
	say(tr("MSG_AUTO_ON" if on else "MSG_AUTO_OFF"))


## True the first time only: a message sent once a career.
func tell(what: String) -> bool:
	if what in gear.told:
		return false
	(gear.told as Array).append(what)
	return true


## A message into the phone's Messages app, where it stays (the pop-up is up to whoever sends it).
func send(from: String, k: String, args := []) -> void:
	inbox.append({"m": total_minutes, "from": from, "k": k, "a": args, "read": false})
	while inbox.size() > INBOX_SIZE:
		inbox.pop_front()


func unread() -> int:
	return inbox.filter(func(e: Dictionary) -> bool: return not bool(e.read)).size()


func send_permit(id: String) -> void:
	send("LEASE_NAME", "PERMIT_" + id.to_upper(), [Economy.CROWN_PERMIT_PRICE] if id == "crown" else [])


func _fit() -> void:
	if car:
		car.set("has_sonar", has("smog"))


## Saves go to the career slot the menu picked (Career.slot; slot 0 = test runs).
func save_path() -> String:
	return Career.path(Career.slot)


## A career that starts now (not loaded from a save): the first room scene says "Home sweet home" (home.gd).
var new_career := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var loaded := false
	if Career.pending.is_empty() and not "--new-game" in args:
		loaded = load_game()
		if not loaded and FileAccess.file_exists(save_path()):
			# The slot has a file that can't be read: set it aside rather than overwrite it.
			var g := ProjectSettings.globalize_path(save_path())
			var keep := g.replace(".json", "-unreadable-%d.json" % int(Time.get_unix_time_from_system()))
			DirAccess.copy_absolute(g, keep)
			push_warning("[game] the save could not be read; kept a copy as " + keep)
	if not loaded:
		new_career = true
		driver_name = str(Career.pending.get("name", "Driver"))
		look = int(Career.pending.get("look", Career.test_look))
		if Career.pending.has("rules"):   # a creative career from the menu
			creative = true
			rules = Rules.normalized(Career.pending.rules)
			money = float(Career.pending.get("money", Economy.START_MONEY))
			start_money = money
		if Career.tutorial:
			rules = Rules.normalized({})
			for id: String in rules:
				rules[id] = false   # the tutorial switches them on lesson by lesson (tutorial.gd)
		gear = Permits.fresh(creative, Career.tutorial)
		_fit()
	locale = Career.locale()   # one language for the whole game (menu Settings)
	for a in args:
		if a.begins_with("--fast-clock="):
			time_scale = a.get_slice("=", 1).to_float()
		elif a.begins_with("--lang="):
			locale = a.get_slice("=", 1)
	TranslationServer.set_locale(locale)
	if loaded:
		say(tr("MSG_LOADED") % [day(), Economy.money(money)])
	elif Career.tutorial:
		save_game()   # no lease: tutorial.gd runs the show
	else:
		_charge_lease()   # day 1 starts with paying for the car
		save_game()


func _process(delta: float) -> void:
	if over or paused:
		return
	if car and not car.get("scripted"):
		stats.metres = float(stats.metres) + (car.get("velocity") as Vector3).length() * delta
	advance_minutes(delta * time_scale * Economy.GAME_MINUTES_PER_SECOND)


## Moves the clock forward (also used for sleeping); charges the lease for every new morning.
func advance_minutes(minutes: float) -> void:
	var before := day()
	total_minutes += minutes
	for d in range(before + 1, day() + 1):
		_charge_lease(d)
		if over:
			return
		morning.emit()
		if d == 8:
			say(tr("MSG_WEEK"), "good")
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


## Money in. `what`: a BANK_* key for the statement.
func earn(amount: float, what := "BANK_OTHER") -> void:
	money += amount
	book(amount, what)
	if money - debt >= Economy.GOAL and rule("goal"):
		won = not over
		if won:
			Radio.give(self, Radio.win_song(look))
		_end(tr("END_WIN_TITLE"), tr("END_WIN_TEXT") % [Economy.money(money - debt), Plural.n(day(), "WORD_DAYS")])


## Pays the debt (the totalled car) off early from the bank, up to `amount` and what's in the account.
## Returns what was paid (0 when there's no debt or no money).
func pay_debt(amount: float) -> float:
	var paid := minf(minf(amount, debt), maxf(money, 0.0))
	if paid < 0.01:
		return 0.0
	debt -= paid
	charge(paid, "BANK_DEBT_PAY")
	return paid


## Money out, only if there's enough.
func spend(amount: float, what := "BANK_OTHER") -> bool:
	if money < amount:
		return false
	money -= amount
	book(-amount, what)
	return true


## Money out whether or not there's enough (fines, fees, the lease): the balance may go negative.
func charge(amount: float, what: String) -> void:
	money -= amount
	book(-amount, what)


## Writes a statement line (the money has already moved). Tiny repeated charges of the same kind
## (the garage pump, the Crown toll per frame) add up into one line.
## Only real money moves: debts (the totalled car) are owed to the leasing company and stay off it.
func book(amount: float, what: String) -> void:
	if absf(amount) < 0.005:
		return
	moved.emit(amount, what)
	CareerStats.money(stats, amount, what, day())
	if not ledger.is_empty():
		var last: Dictionary = ledger[-1]
		if str(last.k) == what and what in ["BANK_FUEL", "BANK_TOLL"] \
				and total_minutes - float(last.m) < LEDGER_MERGE_MINUTES:
			last.a = float(last.a) + amount
			last.b = money
			last.m = total_minutes
			return
	var e := {"m": total_minutes, "a": amount, "k": what, "b": money}
	ledger.append(e)
	while ledger.size() > LEDGER_SIZE:
		ledger.pop_front()
	booked.emit(e)


## "Day 3 14:05" for a statement line.
## A moment as [day, hour, minute].
static func when_of(minutes: float) -> Array[int]:
	var m := int(fmod(minutes / 60.0 + Economy.DAY_START_HOUR, 24.0) * 60.0)
	return [int(minutes / 1440.0) + 1, m / 60, m % 60]


static func when_text(minutes: float) -> String:
	var d := int(minutes / 1440.0) + 1
	var m := int(fmod(minutes / 60.0 + Economy.DAY_START_HOUR, 24.0) * 60.0)
	return TranslationServer.translate("BANK_WHEN") % [d, m / 60, m % 60]


## A crash that didn't wreck the car (car.gd `hurt`).
func on_hurt(amount: float) -> void:
	if rule("damage"):
		CareerStats.crash(stats, amount)


func add_rating(stars: float) -> void:
	CareerStats.count(stats, "stars", stars)
	CareerStats.count(stats, "rated")
	ratings.append(stars)
	while ratings.size() > Economy.RATING_WINDOW:
		ratings.pop_front()
	rides += 1
	if rides >= Economy.RATING_MIN_RIDES and rating() < Economy.RATING_FIRE_BELOW and rule("firing"):
		_end(tr("END_FIRED_TITLE"), tr("END_FIRED_RATING") % Economy.RATING_FIRE_BELOW)
	elif rides >= Economy.RATING_WARN_RIDES and rating() < Economy.RATING_WARN_BELOW and rule("firing"):
		say(tr("MSG_RATING_LOW") % [rating(), Economy.RATING_FIRE_BELOW], "warn", "rating", "farewell")


## `app` = the phone app it comes from (PhoneIcons.COLORS): its icon stands by the text.
func say(text: String, level := "feed", id := "", app := "") -> void:
	print("[game] ", KeyCaps.plain(text))
	message.emit(text, level, id, app)


## The computer's language if the game has it (e.g. "uk_UA" -> "uk"), otherwise English.
static func system_locale() -> String:
	var lang := OS.get_locale_language()
	return lang if lang in LOCALES else "en"


func _charge_lease(for_day := -1) -> void:
	var d := day() if for_day < 0 else for_day
	lease_paid = false
	var instalment := minf(debt, Economy.DEBT_INSTALMENT)   # a totalled car is paid off bit by bit
	debt -= instalment
	var lease: float = float(Economy.LEASE) if rule("lease") else 0.0
	var due: float = lease + instalment
	if due <= 0.0:
		return   # creative / tutorial without a lease, and nothing owed
	if lease > 0.0:
		charge(lease, "BANK_LEASE")
	if instalment > 0.0:
		charge(instalment, "BANK_DEBT_PAY")
	if money < 0.0:
		strikes += 1
		Sfx.play("k/error_003", -2.0, 0.7)
		say(tr("MSG_LEASE_MISSED") % [d, strikes, Economy.MAX_STRIKES], "danger", "", "bank")
		if strikes >= Economy.MAX_STRIKES and rule("firing"):
			_end(tr("END_FIRED_TITLE"), tr("END_FIRED_LEASE"))
	else:
		strikes = 0
		lease_paid = lease > 0.0
		say(tr("MSG_LEASE_PAID") % [d, Economy.money(due)], "good", "", "bank")


## The career ends some other way (e.g. jail, police.gd).
func end_career(title: String, text: String) -> void:
	_end(title, text)


func _end(title: String, text: String) -> void:
	if over:
		return
	# The career stays in its slot, marked as finished (the menu shows how it ended).
	_write_save({"over": true, "ending": title, "ending_text": text})
	over = true
	print("[game] END: ", title, " - ", text)
	game_over.emit(title, text)


func save_game() -> void:
	if over:
		return
	_write_save({})


func _write_save(extra: Dictionary) -> void:
	var data := {
		"version": 2,
		"name": driver_name,
		"look": look,
		"played": Time.get_unix_time_from_system(),
		"money": money,
		"debt": debt,
		"total_minutes": total_minutes,
		"strikes": strikes,
		"ratings": ratings,
		"rides": rides,
		"completed": completed,
		"ledger": ledger,
		"stats": stats,
		"gear": gear,
		"radio": radio,
		"inbox": inbox,
		"damage": car.get("damage") if car else 0.0,
		"sonar": car.get("sonar_health") if car else 100.0,
		"plate": car.get("plate") if car else "",
		"needs": needs.call("to_dict") if needs else loaded.get("needs", {}),
		"police": police.call("to_dict") if police else loaded.get("police", {}),
		"ride": fares.call("to_dict") if fares else loaded.get("ride", {}),
		"lease_paid": lease_paid,
	}
	if creative:
		data["creative"] = true
		data["start_money"] = start_money   # (Career.again: starting over with the same driver)
		data["rules"] = rules
	if Career.tutorial:   # where the tutorial got to (tutorial.gd resumes at that lesson's start)
		data["tutorial"] = true
		data["rules"] = rules
		data["tutorial_step"] = tutorial_step
		data["tutorial_lesson"] = tutorial_lesson
	# Where the driver is: in their room (the car parked in the garage) or out in the car.
	if car and home:
		var xf: Transform3D = (car as Node3D).global_transform
		var to: Variant = cutscenes.call("leaves_car_at") if cutscenes else null
		if to is Transform3D:
			xf = to
		var p := xf.origin
		var backing_in: bool = cutscenes != null and cutscenes.call("going_home")
		data["where"] = "home" if home.get("inside") or backing_in else "car"
		data["pos"] = [p.x, p.y, p.z]
		data["yaw"] = xf.basis.get_euler().y if to is Transform3D else car.call("heading")   # (halfway round a corner: where it was turning to)
		if not car.get("scripted"):
			var v: Vector3 = car.get("velocity")
			data["vel"] = [v.x, v.y, v.z]
	data.merge(extra, true)
	Career._write(save_path(), data)


## What the Stats screen reads (the same keys as a save).
func summary() -> Dictionary:
	return {"name": driver_name, "total_minutes": total_minutes, "money": money, "debt": debt, "ratings": ratings,
		"completed": completed, "rides": rides, "stats": stats}


func load_game() -> bool:
	var d := Career.summary(Career.slot)
	if d.is_empty():
		return false
	loaded = d
	driver_name = str(d.get("name", "Driver"))
	look = int(d.get("look", 0))
	money = float(d.get("money", Economy.START_MONEY))
	debt = float(d.get("debt", 0.0))
	total_minutes = float(d.get("total_minutes", 0.0))
	strikes = int(d.get("strikes", 0))
	stats = CareerStats.from_save(d, day())
	rides = int(d.get("rides", 0))
	gear = Permits.from_save(d)
	var tuned: Variant = d.get("radio")
	if tuned is Dictionary:
		radio = {"on": str((tuned as Dictionary).get("on", "")), "t": float((tuned as Dictionary).get("t", 0.0)),
			"f": float((tuned as Dictionary).get("f", 97.0)), "way": int((tuned as Dictionary).get("way", 0)),
			"last": str((tuned as Dictionary).get("last", "")), "said": Array((tuned as Dictionary).get("said", [])),
			"songs": Array((tuned as Dictionary).get("songs", [])), "song": str((tuned as Dictionary).get("song", "")),
			"song_t": float((tuned as Dictionary).get("song_t", 0.0))}
	if Career.tutorial:
		gear.crown = false
	_fit()
	lease_paid = bool(d.get("lease_paid", false))
	completed = int(d.get("completed", rides))   # (older saves only counted all of them)
	creative = bool(d.get("creative", false))
	start_money = float(d.get("start_money", Economy.START_MONEY))
	rules = Rules.normalized(d.get("rules", {}) if creative or Career.tutorial else {})
	tutorial_step = int(d.get("tutorial_step", -1))
	tutorial_lesson = int(d.get("tutorial_lesson", 1))
	ratings.clear()
	for r in d.get("ratings", []):
		ratings.append(float(r))
	ledger.clear()
	for e in d.get("ledger", []):
		if e is Dictionary and not (e as Dictionary).has("d"):   # older saves listed debts too
			ledger.append(e)
	inbox.clear()
	for e in d.get("inbox", []):
		if e is Dictionary:
			inbox.append(({"m": 0.0, "from": "LEASE_NAME", "k": "", "a": [], "read": false} as Dictionary).merged(e, true))
	if not d.has("inbox"):   # told before there was a Messages app, and not fetched yet: it waits there
		for id: String in ["smog", "crown"]:
			if id in gear.told and not has(id):
				send_permit(id)
	if car:
		car.set("damage", float(d.get("damage", 0.0)))
		car.set("sonar_health", float(d.get("sonar", 100.0)))
		if str(d.get("plate", "")) != "":
			car.call("set_plate", str(d.plate))
	return true


## Where a loaded career left the car out in the city, or null (new career, at home, old save).
func saved_car_spot() -> Variant:
	if str(loaded.get("where", "home")) != "car" or not loaded.has("pos"):
		return null
	var a: Array = loaded.pos
	if a.size() != 3:
		return null
	return Transform3D(Basis(Vector3.UP, float(loaded.get("yaw", -PI / 2.0))), Vector3(float(a[0]), float(a[1]), float(a[2])))


## How fast the car was going there.
func saved_velocity() -> Vector3:
	var a: Array = loaded.get("vel", [])
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a.size() == 3 else Vector3.ZERO


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
