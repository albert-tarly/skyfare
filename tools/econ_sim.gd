extends SceneTree
## Economy simulator: plays many simulated careers with the numbers from economy.gd and prints
## net income per day and how long it takes to reach the goal, for a few driving strategies.
## Run: <godot> --headless --path . --script res://tools/econ_sim.gd
## Rough model (no crashes, no traffic): tweak economy.gd, re-run, compare.

const RUNS := 300
const MAX_DAYS := 300
const WORK_SECONDS := 600.0          # 16 game hours awake = 10 real minutes (sleep skips the night)
const SPEED_H := 38.0                # average horizontal m/s incl. turns
const SPEED_V := 45.0
const SMOG_SLOWDOWN := 1.6           # flying by sonar is slower
const RIDE_OVERHEAD := 20.0          # choosing, boarding, drop-off, small detours (s)
const CRASH_CHANCE := 0.12           # per ride, a hard crash (doubled in the smog)
const NO_PAY_CHANCE := 0.04          # per ride, patience ran out (doubled in the smog)

var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = 2049
	print("Skyfare economy simulator: %d careers per strategy, goal %s" % [RUNS, Economy.money(Economy.GOAL)])
	print("%-16s %12s %12s %10s %10s %12s" % ["strategy", "net/day", "rides/day", "goal day", "fired %", "day1-3 net"])
	# Permits (permits.gd): "all" = both from the start (before 0.8.0); "wait" = the smog one free after PERMIT_RIDES;
	# "early" = bought as soon as there is money. The Crown one when it is on sale and there is enough left.
	for strategy in ["anything", "best_price", "no_smog", "no_crown", "wait", "early"]:
		_report(strategy)
	quit()


var _smog := true                    # the permits this career has now
var _crown := true


func _height(crown_share: float) -> float:
	var r := rng.randf()
	if r < crown_share and _crown:
		return rng.randf_range(World.CROWN_BOTTOM + 15.0, World.CITY_TOP - 40.0)
	if r < crown_share + 0.3 and _smog:
		return rng.randf_range(150.0, World.SMOG_TOP - 40.0)
	return rng.randf_range(World.TRAFFIC_MIN, World.TRAFFIC_MAX)


func _mult(y: float) -> float:
	if y < World.SMOG_TOP:
		return Economy.SMOG_MULTIPLIER
	if y >= World.CROWN_BOTTOM:
		return Economy.CROWN_MULTIPLIER
	return 1.0


func _fuel_factor(y: float) -> float:
	if y < World.SMOG_TOP:
		return Economy.FUEL_SMOG_FACTOR
	if y >= World.CROWN_BOTTOM:
		return Economy.FUEL_CROWN_FACTOR
	return 1.0


## One offer: {price, seconds, fuel, toll} for flying from `from_y` to the pickup and on to the drop-off.
func _offer(from_y: float) -> Dictionary:
	var a := _height(Economy.CROWN_PICKUP_SHARE)
	var b := _height(Economy.CROWN_DROPOFF_SHARE)
	var to_pickup_h := rng.randi_range(1, 4) * World.BLOCK
	var trip_h := rng.randi_range(3, 12) * World.BLOCK
	var trip := trip_h + absf(a - b) * 0.5
	var price := roundf((Economy.FARE_BASE + trip * Economy.FARE_PER_METRE) * maxf(_mult(a), _mult(b)))
	var smog := a < World.SMOG_TOP or b < World.SMOG_TOP
	var t := (to_pickup_h + trip_h) / SPEED_H + (absf(from_y - a) + absf(a - b)) / SPEED_V
	if smog:
		t *= SMOG_SLOWDOWN
	t += RIDE_OVERHEAD
	var climb := maxf(0.0, a - from_y) + maxf(0.0, b - a)
	var avg_y := (a + b) / 2.0
	var fuel := t * (Economy.FUEL_IDLE + Economy.FUEL_AT_MAX_SPEED * 0.7) * _fuel_factor(avg_y) \
		+ climb * Economy.FUEL_PER_CLIMB_M
	var toll := 0.0
	if b >= World.CROWN_BOTTOM or a >= World.CROWN_BOTTOM:
		toll = 25.0 * Economy.CROWN_TOLL_PER_SECOND
	# Tips: assume a decent driver gets ~60% of the maximum tip.
	var tip := price * Economy.TIP_MAX * 0.6
	# Things go wrong: crashes cost repairs and the tip; sometimes the passenger won't pay at all.
	# The smog is riskier.
	var risk := 2.0 if smog else 1.0
	var repair := 0.0
	if rng.randf() < CRASH_CHANCE * risk:
		var hurt := rng.randf_range(10.0, 30.0)
		repair = hurt * Economy.REPAIR_PER_PERCENT
		if hurt >= 17.0:   # a hit of 20 m/s or more: the leasing company's passenger fine
			repair += Economy.PAX_FINE
		tip = 0.0
	if rng.randf() < NO_PAY_CHANCE * risk:
		price = 0.0
		tip = 0.0
	return {"price": price + tip - repair, "seconds": t, "fuel": fuel, "toll": toll, "smog": smog,
		"crown": a >= World.CROWN_BOTTOM or b >= World.CROWN_BOTTOM, "end_y": b}


func _pick(offers: Array, strategy: String) -> Dictionary:
	var best := {}
	for o in offers:
		if strategy == "no_smog" and o.smog:
			continue
		if strategy == "no_crown" and o.crown:
			continue
		if best.is_empty():
			best = o
			if strategy == "anything":
				return best
		elif float(o.price) / float(o.seconds) > float(best.price) / float(best.seconds):
			best = o
	return best


func _career(strategy: String) -> Dictionary:
	var money := float(Economy.START_MONEY)
	var strikes := 0
	var y := World.HOME_PAD_Y
	var total_net := 0.0
	var early_net := 0.0
	var rides := 0
	_smog = not strategy in ["wait", "early"]
	_crown = _smog
	for day in range(1, MAX_DAYS + 1):
		if day == 4:
			early_net = total_net / 3.0
		var start := money
		money -= Economy.LEASE
		if money < 0.0:
			strikes += 1
			if strikes >= Economy.MAX_STRIKES:
				return {"goal_day": -1, "fired": true, "net": total_net / day, "rides": float(rides) / day, "early": early_net if day > 3 else total_net / day}
		else:
			strikes = 0
		money -= Economy.MEAL_LANES * 1.5   # one or two meals a day
		var time := WORK_SECONDS
		while time > 0.0:
			if not _smog and (rides >= Economy.PERMIT_RIDES or (strategy == "early" and money > Economy.SMOG_PERMIT_PRICE + 700.0)):
				_smog = true
				money -= Permits.price("smog", rides)
				time -= 40.0   # to the depot and back
			if not _crown and rides >= Economy.PERMIT_RIDES and money > Economy.CROWN_PERMIT_PRICE + 1500.0:
				_crown = true
				money -= Economy.CROWN_PERMIT_PRICE
				time -= 40.0
			var offers := [_offer(y), _offer(y), _offer(y)]
			var o := _pick(offers, strategy)
			if o.is_empty():
				time -= 15.0   # wait for new offers
				continue
			time -= float(o.seconds)
			if time < 0.0:
				break
			money += float(o.price) - float(o.fuel) * Economy.FUEL_PRICE - float(o.toll)
			y = o.end_y
			rides += 1
		total_net += money - start
		if money >= Economy.GOAL:
			return {"goal_day": day, "fired": false, "net": total_net / day, "rides": float(rides) / day, "early": early_net}
	return {"goal_day": MAX_DAYS + 1, "fired": false, "net": total_net / MAX_DAYS, "rides": float(rides) / MAX_DAYS, "early": early_net}


func _report(strategy: String) -> void:
	var nets: Array[float] = []
	var days: Array[int] = []
	var rides := 0.0
	var fired := 0
	var early := 0.0
	for i in RUNS:
		var r := _career(strategy)
		nets.append(float(r.net))
		early += float(r.early)
		rides += float(r.rides)
		if r.fired:
			fired += 1
		else:
			days.append(int(r.goal_day))
	nets.sort()
	days.sort()
	var median_day := "-" if days.is_empty() else (">%d" % MAX_DAYS if days[days.size() / 2] > MAX_DAYS else str(days[days.size() / 2]))
	print("%-16s %12s %12.1f %10s %9d%% %12s" % [strategy, Economy.money(nets[nets.size() / 2]), rides / RUNS,
		median_day, fired * 100 / RUNS, Economy.money(early / RUNS)])
