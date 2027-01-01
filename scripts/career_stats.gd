class_name CareerStats
extends RefCounted
## What a career has counted up (owner, 2026-12-28): a plain dictionary in the save ("stats"), kept by GameState and shown
## by the menu's Stats screen. Counted since 0.7.3: `from` = the day the counting began (1 = the whole career).

const LAST := 10                     # rides in "damage in the last rides"


static func fresh(day: int) -> Dictionary:
	return {"from": day, "rides": 0, "stars": 0.0, "rated": 0, "metres": 0.0, "types": {},
		"best_fare": 0.0, "best_tip": 0.0, "best_day": 0.0, "best_day_no": 0, "day_no": day, "day_in": 0.0,
		"in": {}, "out": {}, "wrecks": 0, "damage": 0.0, "since_ride": 0.0, "per_ride": [], "repaired": 0.0,
		"stops": 0, "escaped": 0, "arrests": 0}


## A save's stats with anything missing filled in.
static func from_save(d: Dictionary, day: int) -> Dictionary:
	var out := fresh(day)
	if d.get("stats") is Dictionary:
		out.merge(d.stats, true)
	return out


## Money moved: + in, - out. `what`: a BANK_* key.
static func money(s: Dictionary, amount: float, what: String, day: int) -> void:
	var side: Dictionary = s["in"] if amount > 0.0 else s["out"]
	side[what] = float(side.get(what, 0.0)) + absf(amount)
	if amount <= 0.0:
		return
	if int(s.day_no) != day:
		s.day_no = day
		s.day_in = 0.0
	s.day_in = float(s.day_in) + amount
	if float(s.day_in) > float(s.best_day):
		s.best_day = s.day_in
		s.best_day_no = day


## Earned in fares, vouchers too, tips not.
static func fares(s: Dictionary) -> float:
	return float((s["in"] as Dictionary).get("BANK_FARE", 0.0)) + float((s["in"] as Dictionary).get("BANK_VOUCHER", 0.0))


## What the MP3 awards go by (radio.gd): the fares less every car totalled, its debt paid off or not. The company
## makes COMPANY_TIMES the fare, so a $10,000 car is $1,000 of fares (owner, 2027-01-01: the first song at $6,000 after one wreck).
static func worth(s: Dictionary) -> float:
	return fares(s) - float(s.wrecks) * Economy.TOTALLED_DEBT / Economy.COMPANY_TIMES


## A passenger was taken to the drop-off.
static func ride(s: Dictionary, type: String, pay: float, tip: float) -> void:
	s.rides = int(s.rides) + 1
	s.types[type] = int(s.types.get(type, 0)) + 1
	s.best_fare = maxf(float(s.best_fare), pay)
	s.best_tip = maxf(float(s.best_tip), tip)
	var last: Array = s.per_ride
	last.append(s.since_ride)
	while last.size() > LAST:
		last.pop_front()
	s.since_ride = 0.0


## A crash took `amount` % off the car. The hit that wrecks it isn't counted here, only as a wreck.
static func crash(s: Dictionary, amount: float) -> void:
	s.damage = float(s.damage) + amount
	s.since_ride = float(s.since_ride) + amount


static func count(s: Dictionary, what: String, by := 1.0) -> void:
	s[what] = float(s.get(what, 0.0)) + by


static func total(side: Dictionary) -> float:
	var sum := 0.0
	for k: String in side:
		sum += float(side[k])
	return sum


## Damage per 10 rides over the whole career, -1 before the first 10 rides.
static func per_ten(s: Dictionary) -> float:
	var n := int(s.rides)
	return float(s.damage) / n * 10.0 if n >= 10 else -1.0


static func last_ten(s: Dictionary) -> float:
	var sum := 0.0
	for v in s.per_ride:
		sum += float(v)
	return sum
