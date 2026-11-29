class_name Economy
extends RefCounted
## All money and balance numbers in one place. Tune here (see Notion Mindmap, section 10).

const START_MONEY := 5000
const GOAL := 100000                 # retire to the beach
const LEASE := 600                   # charged every morning at 06:00
const MAX_STRIKES := 3               # missed lease payments in a row -> fired

const REAL_MINUTES_PER_DAY := 15.0
const GAME_MINUTES_PER_SECOND := 1440.0 / (REAL_MINUTES_PER_DAY * 60.0)
const DAY_START_HOUR := 6

const FARE_BASE := 40.0
const FARE_PER_METRE := 0.18         # trip distance = horizontal grid distance + half the height change
const SMOG_MULTIPLIER := 1.5
const CROWN_MULTIPLIER := 3.0
const TIP_MAX := 0.3                 # up to +30% for a very happy passenger

const CRASH_PATIENCE := 15.0         # patience lost per hard crash (scaled by crash strength)
const RATING_FIRE_BELOW := 3.5
const RATING_MIN_RIDES := 10         # no firing for rating before this many rides
const RATING_WINDOW := 20            # rating = average of the last N rides

const REPAIR_PER_PERCENT := 30
const OFFER_REFRESH := 40.0          # seconds between new sets of ride offers
const PICKUP_WAIT_EXTRA := 45.0      # seconds a passenger waits on top of the expected travel time


## "$12,345" (or "-$600").
static func money(value: float) -> String:
	var n := roundi(value)
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if n < 0 else "") + "$" + digits + out


## "320 m" or "1.4 km", translated.
static func distance(metres: float) -> String:
	if metres < 1000.0:
		return str(TranslationServer.translate("DIST_M")) % int(metres)
	return str(TranslationServer.translate("DIST_KM")) % (metres / 1000.0)
