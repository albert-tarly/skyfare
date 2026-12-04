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

const FARE_BASE := 30.0
const FARE_PER_METRE := 0.11        # trip distance = horizontal grid distance + half the height change
const SMOG_MULTIPLIER := 2.0
const CROWN_MULTIPLIER := 2.2
const SUBURB_MULTIPLIER := 1.3       # long trips out to the coast (they also pay by distance)
const SUBURB_OFFER_SHARE := 0.125    # share of city offers that go out to the suburbs
const TIP_MAX := 0.3                 # up to +30% for a very happy passenger

const CRASH_PATIENCE := 15.0         # patience lost per hard crash (scaled by crash strength)
const RATING_FIRE_BELOW := 3.5
const RATING_MIN_RIDES := 10         # no firing for rating before this many rides
const RATING_WINDOW := 20            # rating = average of the last N rides

const REPAIR_PER_PERCENT := 30
# Sonar (health 0..100): a hard hit (crash strength >= SONAR_HIT_MIN) knocks off SONAR_HIT x strength,
# so a 20 m/s smash costs ~20 %. Fixed at the garage together with the body.
const SONAR_HIT_MIN := 0.25
const SONAR_HIT := 40.0
const SONAR_REPAIR_PER_PERCENT := 6   # dead sonar = $600 (a day's lease)
const TOTALLED_DEBT := 10000         # 100% damage: car written off, this is added to your debt
const DEBT_INSTALMENT := 500         # debt is paid off with the morning lease, this much per day

# Fuel (tank = 100 units). Burn per second = (idle + speed share) x altitude factor, plus climbing.
const FUEL_TANK := 100.0
const FUEL_PRICE := 1.2              # per unit: a full tank is ~$120
const FUEL_IDLE := 0.03              # units/s just hovering
const FUEL_AT_MAX_SPEED := 0.28      # extra units/s at full (unboosted) speed
const FUEL_BOOST := 1.6              # boosting multiplies the speed part
const FUEL_PER_CLIMB_M := 0.004      # climbing 1,000 m costs 4 units
const FUEL_REGEN_PER_DESCENT_M := 0.001
const FUEL_SMOG_FACTOR := 0.8        # cheap down below...
const FUEL_CROWN_FACTOR := 1.8       # ...expensive up top (thin air, emission rules)
const REFUEL_RATE := 25.0            # units per second at a pump
const TOW_FEE := 300                 # out of fuel: tow home with a little fuel
const CROWN_TOLL_PER_SECOND := 1.0   # Crown airspace toll (Sky-Tier Permit comes later)

# Needs, per real second (a day is 15 real minutes). 0 = fine, 100 = critical.
const FATIGUE_FLYING := 0.16         # ~10 minutes of flying to exhaustion
const FATIGUE_IDLE := 0.07
const HUNGER_RATE := 0.12            # ~14 minutes from full to starving
const RAGE_DECAY := 0.35
const RAGE_BREATHE := 9.0            # holding "breathe"
const RAGE_NO_TIP := 10.0
const RAGE_BAD_RATING := 15.0
const RAGE_CRASH := 6.0

# Rest and food
const SLEEP_HOURS := 8
const NAP_HOURS := 4
const NAP_RESTORE := 0.5             # a nap removes half of the fatigue
const POD_PRICE := 50
const NAP_POLICE_CHANCE := 0.25     # a patrol finds you napping in the Lanes (a police stop, FINE_NAP) ...
const NAP_POLICE_CHANCE_CROWN := 0.6 # ... in the Crown; never in the smog or the suburbs (no patrols there)
const MEAL_SMOG := 15
const MEAL_LANES := 30
const MEAL_CROWN := 60

# The driver's room (home.gd): each action also passes some game time.
const HOME_TEA_FATIGUE := 12.0       # a cup of tea: a little less tired, a little calmer
const HOME_TEA_RAGE := 5.0
const HOME_TEA_MINUTES := 15
const HOME_SNACK_HUNGER := 15.0      # a snack from the fridge: a tiny bit less hungry
const HOME_SNACK_PRICE := 4
const HOME_SNACK_MINUTES := 5
const HOME_TV_RAGE := 35.0           # watching TV wears off the anger
const HOME_TV_MINUTES := 45

# Police (police.gd). Fines are doubled in the Crown.
const FINE_SPEEDING := 150
const FINE_DAMAGE := 200             # unsafe vehicle: a patrol saw the car 50 %+ damaged
const FINE_HIT_COP := 500            # ramming a patrol car
const FINE_EVADING := 300            # driving off from a stop / not pulling over
const FINE_NAP := 200                # sleeping in a traffic lane (a nap in the air)
const FINE_CROWN_MULT := 2.0
const BRIBE_SHARE := 0.5             # a bribe costs this share of what you owe ...
const BRIBE_CHANCE := 0.6            # ... and works this often (Smooth Talker: +20 %, 20 % cheaper)
const BRIBE_FAIL_FINE := 250         # refused: the fine plus this for attempted bribery
const IMPOUND_FEE := 500             # busted in a chase: the car is impounded at the leasing depot
const BUSTED_HOURS := 10             # ... and you spend this long in a holding cell
const RAGE_POLICE_STOP := 8.0
const RAGE_BUSTED := 25.0
const STOP_PATIENCE := 12.0          # a passenger on board loses this much patience per stop

# Ride offers: share of pickups / drop-offs in the Crown (rich clients mostly arrive, rarely leave).
const CROWN_PICKUP_SHARE := 0.03
const CROWN_DROPOFF_SHARE := 0.12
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
