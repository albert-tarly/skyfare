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

const FARE_BASE := 42.0               # (30 and 0.11 until 2026-12-27: +40 %, repairs halved)
const FARE_PER_METRE := 0.154       # trip distance = horizontal grid distance + half the height change
const SMOG_MULTIPLIER := 2.0
const CROWN_MULTIPLIER := 2.2
const SUBURB_MULTIPLIER := 1.3       # long trips out to the coast (they also pay by distance)
const SUBURB_OFFER_SHARE := 0.125    # share of city offers that go out to the suburbs
const TIP_MAX := 0.3                 # up to +30% for a very happy passenger
const TIP_STARS := 4                 # fewer stars than this = no tip (owner, 2027-01-01); only a bonus promised on the screen is paid (Shady, Streamer)
const TIP_FROM := 61.0               # no tip at this patience or less (a ride of ~0.85 x the estimate)

# Stars (owner, 2026-12-20): on time (the estimate) = 4, a third faster = 5, 3 only when late by well over half.
# The passenger's own rating (Farewell shows it): a hint at who is calling. Each type rates within its range; the lower
# the rating, the more the ride pays, for the risk that comes with such riders (a Partier may not pay, a Shady Client
# brings the police); the lower within a type's range, the less patient and the smaller the tip (owner, 2026-12-28).
const PAX_RATING := {"ELDER": [4.7, 5.0], "ANDROID": [4.6, 5.0], "WORKER": [4.5, 4.9], "TOURIST": [4.4, 4.9],
	"VIP": [4.2, 4.8], "EXEC": [4.0, 4.7], "STREAMER": [3.9, 4.6], "COUPLE": [3.7, 4.4], "SHADY": [3.6, 4.3],
	"PARTIER": [3.4, 4.2]}
const RATING_PAY_FROM := 4.5         # no extra pay from this rating up ...
const RATING_PAY_LOW := 3.4          # ... rising to RATING_PAY_MAX at this one
const RATING_PAY_MAX := 0.15
const RATING_PATIENCE := 0.1         # patience drains up to 10 % faster / slower at the ends of a type's range
const RATING_TIP := 0.2              # the tip: up to 20 % smaller / bigger


## Extra share of the fare for a passenger rated `rating`.
static func rating_pay(rating: float) -> float:
	return RATING_PAY_MAX * clampf((RATING_PAY_FROM - rating) / (RATING_PAY_FROM - RATING_PAY_LOW), 0.0, 1.0)


## Where `rating` lies in the type's range: -1 lowest .. 1 highest.
static func rating_mood(type: String, rating: float) -> float:
	var r: Array = PAX_RATING[type]
	return clampf((rating - float(r[0])) / (float(r[1]) - float(r[0])), 0.0, 1.0) * 2.0 - 1.0


const PATIENCE_SPAN := 2.2           # patience runs out after this many times the estimated ride time
const STAR_FROM := [0.0, 5.0, 15.0, 30.0, 70.0]   # patience left for 1, 2, 3, 4, 5 stars

const CRASH_PATIENCE := 15.0         # patience lost per hard crash (scaled by crash strength)
const RATING_FIRE_BELOW := 3.5
const RATING_WARN_BELOW := 3.8       # a warning after each ride from here down
const RATING_LOW := 4.0              # the rating turns orange on screen below this (owner)
const RATING_WARN_RIDES := 5         # ... once there are this many rides
const RATING_MIN_RIDES := 10         # no firing for rating before this many rides
const RATING_WINDOW := 20            # rating = average of the last N rides

const REPAIR_PER_PERCENT := 15
# Sonar (health 0..100): a hard hit (crash strength >= SONAR_HIT_MIN) knocks off SONAR_HIT x strength,
# so a 20 m/s smash costs ~20 %. Fixed at the garage together with the body.
const SONAR_HIT_MIN := 0.25
const SONAR_HIT := 40.0
const SONAR_REPAIR_PER_PERCENT := 6   # dead sonar = $600 (a day's lease)
const CRITICAL_LEFT := 40.0           # "critical damage only" at the garage: down to this much, the sonar left alone (owner, 2026-12-26)
const TOTALLED_DEBT := 10000         # 100% damage: car written off, this is added to your debt
# Fined by the leasing company for crashing with a passenger on board (owner, 2026-12-25): each hard hit
# (crash strength >= PAX_FINE_HIT = 20 m/s into something), at most PAX_FINE_MAX times a ride; a wreck with them
# inside goes on the debt on top of TOTALLED_DEBT.
const PAX_FINE := 100
const PAX_FINE_HIT := 0.5
const PAX_FINE_MAX := 3
const PAX_FINE_WRECK := 1000
const DEBT_INSTALMENT := 500         # debt is paid off with the morning lease, this much per day
const DEBT_PAY_STEP := 1000          # the bank app's "pay part of the debt" key pays this much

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
const STOP_STATION_GAP := 45.0       # metres: ride stops keep this far from station pads (docking = 22 m)
const DOCK_REFUEL_SCALE := 1.25      # station pump cut-in: seconds on the pad = units / REFUEL_RATE * this
const TOW_FEE := 300                 # out of fuel: tow home with a little fuel
const CROWN_TOLL_PER_SECOND := 1.0   # Crown airspace toll, until the Crown Permit

# Permits and the auto-sonar, fitted at the leasing depot (owner, 2026-12-30; permits.gd)
const PERMIT_RIDES := 20             # completed rides: the Smog Permit is free from here, the Crown one on sale
const SMOG_PERMIT_PRICE := 2000      # ... the Smog Permit before that
const CROWN_PERMIT_PRICE := 5000
const AUTO_SONAR_PRICE := 2000

# Needs, per real second (a day is 15 real minutes). 0 = fine, 100 = critical.
const FATIGUE_FLYING := 0.16         # ~10 minutes of flying to exhaustion
const FATIGUE_IDLE := 0.07
const HUNGER_RATE := 0.12            # ~14 minutes from full to starving
const HOME_NEEDS_PACE := 0.5         # in the driver's room hunger and fatigue grow at half speed (owner, 2026-12-20)
const RAGE_DECAY := 0.35
const RADIO_CALM := 0.15             # Rich FM: anger taken off per second, on top
const RADIO_SONG := 0.07             # ... an MP3: a small lift
const RADIO_ADVERT := 0.6            # Diamond Station's adverts: anger put on per second of one (about 10 s each)
const SONG_AT := [5000.0, 10000.0, 25000.0, 50000.0, 75000.0]   # MP3 awards: earned in fares, tips not counted, less TOTALLED_DEBT / COMPANY_TIMES per car totalled (owner, 2026-12-30, 2027-01-01)
const COMPANY_TIMES := 10.0          # the fare you see is your 10 % ("You made us $50,000!" at $5,000)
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
const HOME_BREATHS := 3              # breathing at the window: as calming as the same breaths in the car (RAGE_BREATHE)
const HOME_BREATHE_MINUTES := 1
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
# Passenger types (passengers.gd, fares.gd; rules approved in docs/voice_scripts_decisions.md)
# The radio (radio.gd TASTE): at most this much for music they like / can't stand, all ride long
const RADIO_PATIENCE := 0.1          # patience drains slower / faster
const RADIO_TIP := 0.1               # the tip: bigger / smaller
const RADIO_OPINION := 5.0           # s of it before they make up their mind (one message a ride)
const PAX_TALK_AFTER := 20.0         # seconds of flight before the passenger starts a conversation
const TALK_QUIET := 10.0            # silence after any spoken line/exchange before a calm line (RideTalk.quiet)
const TALK_ETA_SHARE := 0.5          # a conversation starts only if the drop-off is at least this share of its length away
const PAX_NAVIGATOR_ETA := 10.0      # Exec: "Turn left" and the navigator joke only with at least this many seconds to the drop-off
const PAX_TASK_PAUSE := 1.5          # quiet seconds after the conversation before a passenger's challenge / change of plans
const PAX_TASK_ETA := 12.0           # no challenge with less than this many seconds of the ride left
const PAX_ROUGH_GAP := 20.0          # at most one rough-ride reaction per this many seconds
const PAX_POLICE_PAUSE := 0.7   # s of silence after the police loudspeaker before the passenger says something about it
const PAX_ROUGH_PAUSE := 2.0         # silence after a crash before the reaction (owner, 2026-12-21: lines overlapped)
const PAX_ROUGH_ETA := 6.0          # no reaction to a crash with less than this many seconds to the drop-off (owner)
const PAX_BYE_PAUSE := 0.9          # seconds of quiet between the last words of a conversation and the goodbye
const PAX_COUPLE_MM := 0.1          # share of couples who are two men (owner: 10 %)
const PAX_COUPLE_FF := 0.1          # ... two women (the rest: a man and a woman)
const PAX_SAME_PARTNER := 0.2       # riders whose husband/wife (in their lines) is the same sex as them
const PAX_DETOUR := 1.6              # Exec: flying this many times the route length costs a star
const PAX_EXEC_PATIENCE := 1.5       # patience drain multipliers
const PAX_TOURIST_PATIENCE := 0.6
const PAX_COUPLE_PATIENCE := 1.3     # the couple drains whatever you do (damage and mood don't matter)
const PAX_ELDER_PATIENCE := 0.5
const PAX_EXEC_FAST_TIP := 0.25      # Exec: extra tip share for a ride faster than the estimate
const PAX_TOURIST_PER_KM := 0.06     # Tourist: pay +6 % per km of trip
const PAX_VIP_PERFECT := 2.0         # Crown resident: tip x2 with no bumps, none after a hard one
const PAX_PARTIER_NO_PAY := 0.15     # Partier: chance of not paying / of paying triple
const PAX_PARTIER_TRIPLE := 0.1
const PAX_PARTIER_SICK := 0.35       # chance per rough moment that they throw up (cleaning fee)
const CALL_OFF_FEE := 25.0             # dropping an accepted ride on the way to the pickup (key 0)
const PAX_CLEANING_FEE := 150.0
const PAX_PARTIER_REROUTE := 0.6     # share of partier rides that change the destination once
const PAX_SHADY_PAY := 1.6           # Shady: big cash
const PAX_SHADY_TAIL_BONUS := 0.5    # bonus share of the fare for losing the "tail"
const PAX_SHADY_TAIL_TIME := 8.0     # seconds in the smog or over PAX_SHADY_TAIL_KMH to lose it
const PAX_SHADY_TAIL_KMH := 200.0   # just over the 198 it cruises at: takes the boost (owner, 2026-12-30; was 160)
const PUNCH_DAMAGE := 5.0            # % per fist on the panel (owner 2026-12-24: every punch, not only the one at rage 100)
const FINE_SHADY := 250.0            # a patrol sees you carrying them
const PAX_ELDER_PAY := 0.75          # Old-timer: pays little; a ride with no bumps rates 5 stars
const PAX_ANDROID_VOUCHER := 0.85    # Android: vouchers worth this much of the fare in cash
const PAX_STREAMER_DARE := 0.4       # Streamer: tip share for a dare done
const PAX_STREAMER_DARE_TIME := 15.0 # seconds to do it
const PAX_STREAMER_DARE_KMH := 180.0
const PAX_STREAMER_DARE_DIVE := 100.0   # metres down
const PAX_STREAMER_DARE_FROM := 130.0   # km/h: no speed dare while flying faster (it was won the moment it was made)
const PAX_STREAMER_DARE_ROOM := 90.0    # m left under them after the dive, at least
const PAX_WORKER_TIP := 0.2          # Night-shift worker: tips a fifth as often (as much)
const PAX_WORKER_CALM := 8.0         # rage taken off after a ride with no bumps
# Driver self-talk (self_talk.gd)
const SELF_SCRAPE_GAP := 20.0        # the driver's own crash line: at most one per this many seconds
const SELF_ZONE_WAIT := 5.0          # a zone line (an area, the smog) waits this long after entering it and after any
                                     # line, cut-in or pause, so it doesn't run on from them (owner, 2026-12-21)
const SELF_AREA_AGAIN := 600.0       # an area's lines wait this long before another visit counts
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


## The garage's price: body and sonar, or only the damage over CRITICAL_LEFT (`critical`). 0 = nothing to do.
static func repair_cost(damage: float, sonar: float, critical := false) -> float:
	if critical:
		return maxf(ceilf(damage) - CRITICAL_LEFT, 0.0) * REPAIR_PER_PERCENT
	var lost := 100.0 - sonar
	return 0.0 if damage < 1.0 and lost < 1.0 else ceilf(damage) * REPAIR_PER_PERCENT + ceilf(lost) * SONAR_REPAIR_PER_PERCENT
