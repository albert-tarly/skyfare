extends Node3D
## Ride-hailing loop: the Farewell app offers rides, you fly to the waiting passenger, slow down in the ring to
## board, fly them to the destination, slow down to drop off, get paid + tip + star rating.
## Passenger patience drains with time and crashes (faster in a damaged car).
##
## Pickup / drop-off spots ("stops"):
## - wall: a landing pad sticking out of a tower wall at that floor (most common)
## - roof: a tower rooftop
## - air: a mid-air connection point in the street (rare)
## Test flag: --test-fare (accepts rides and teleports the taxi, to check the flow automatically);
## add --test-talk to stay on board long enough for the conversation, --pax=<TYPE> for one type only.
##
## Passenger types (Passengers): each offer has a type, a gender and a look; they talk (RideTalk): a
## boarding line, one conversation after PAX_TALK_AFTER s, rough-ride reactions, a good or bad goodbye;
## and each type has its own pay / patience / tip rules and events (economy.gd PAX_*).

signal offers_changed
signal taxi_moved          # bust, wreck, tow: Navi drops its route (navigator.gd)
signal ride_done(stars: int, tip: float, paid: bool)   # after the passenger got off (self_talk.gd)

enum Stage { NONE, TO_PICKUP, ON_BOARD }

const ARRIVE_RADIUS := 9.0           # metres, horizontal
const ARRIVE_HEIGHT := 6.0           # metres, vertical
const ARRIVE_MAX_KMH := 45.0         # slow enough inside the ring: the stairs cut-in glides the taxi in
const PAD_OUT := 9.0                 # how far a wall pad sticks out of the wall
const STOP_OUT := 5.0                # where the taxi hovers, measured from the wall
const HOVER := 2.5                   # taxi hovers this far above the pad / roof

var car: CharacterBody3D
var state: GameState
var city: Node3D                     # city streamer (for keep-clear zones)

var offers: Array[Dictionary] = []
var stage := Stage.NONE
var fare: Dictionary = {}
var patience := 100.0
var wait_left := 0.0
var offer_timer := 0.0
var last_type := ""                 # whoever was on board last: never the same type twice in a row (owner 2026-12-26)
var offers_enabled := true          # the tutorial holds offers back until the ride lesson
var keys_taken := false             # the phone's bank app uses 1/2 (debt payments): no offers accepted
var paid_rides := 0                 # rides delivered and paid for (the tutorial waits for one)

var needs: Node                     # rage/traits affect patience; rides affect rage
var cutscenes: Node                 # boarding / alighting by the taxi's electric stairs
var radio: Radio                    # what is on in the cab: they have an opinion
var police: Node                    # a police chase makes passengers nervous
var talk: RideTalk                   # the passengers' lines and subtitles

var _rng := RandomNumberGenerator.new()
var _crown_share := 0.08
var _suburb_share := Economy.SUBURB_OFFER_SHARE   # city offers that go out to the suburbs (1.0 with --test-suburb)
var _marker: Node3D
var _marker_extras: Array[Node3D] = []   # beam, ring, waiting person: hidden during the stairs scene
var _gate: Dictionary = {}               # doorway at a building stop: {door, slide, inside} (Cutscenes)
var _clear_zones: Array[AABB] = []
var _test := false
var _test_timer := 0.0
var _test_ride := 3.0                    # seconds "on board" in the test (--test-talk: long enough to talk)
var _pulled_over := false                  # police_stopped(): the line is picked for a taxi that stands
var _only_type := ""                     # --pax=<TYPE>
var _only_couple := ""                   # --couple=mf|mm|ff
var _only_sex := ""                      # --pax-sex=m|f (one passenger)
var _only_model := -1                    # --pax-model=<Models.PEOPLE index> (review renders: one body model)
var last_rider := "HE"                   # HE / SHE / THEY: who got off last (self_talk.gd, "before she changes her mind")
var auto_talk := true                    # false: lines only when someone else plays them (acting_demo.gd)


func _ready() -> void:
	_close_doorway()
	_rng.randomize()
	for a in OS.get_cmdline_user_args():   # (tests: the same stops and people every run)
		if a.begins_with("--pax-seed="):
			_rng.seed = a.get_slice("=", 1).to_int()
	_test = "--test-fare" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pax="):
			_only_type = a.get_slice("=", 1).to_upper()
		if a.begins_with("--couple="):
			_only_couple = a.get_slice("=", 1)
		if a.begins_with("--pax-sex="):
			_only_sex = a.get_slice("=", 1)
		if a.begins_with("--pax-model="):
			_only_model = int(a.get_slice("=", 1))
		if a.begins_with("--pax-acting="):   # acting_demo.gd: picks them up, then waits for the demo
			_only_type = a.get_slice("=", 1).to_upper()
			_test_ride = INF
			auto_talk = false
		if a == "--test-talk":
			_test_ride = Economy.PAX_TALK_AFTER + 30.0
	if "--test-suburb" in OS.get_cmdline_user_args():
		_test = true
		_suburb_share = 1.0   # every city offer goes out to the suburbs
	car.connect("crashed", _on_crashed)
	_restore(state.loaded.get("ride", {}))


# ---------------------------------------------------------------- saving

## The ride, whoever is on board and the offers on the phone: leaving the game never gets rid of an order or
## brings new ones (owner, 2026-12-26).
func to_dict() -> Dictionary:
	if Career.tutorial:   # (it resumes from the start of its lesson)
		return {}
	var out := {"offers": offers.map(_pack), "offer_timer": offer_timer, "stage": int(stage), "last_type": last_type}
	if stage != Stage.NONE:
		if stage == Stage.ON_BOARD:
			fare["asleep"] = _pax_asleep()
		out.merge({"fare": _pack(fare), "patience": patience, "wait_left": wait_left})
	return out


## An offer or fare as JSON (with its vectors and colours) and the look of whoever it is.
static func _pack(o: Dictionary) -> Variant:
	var d := o.duplicate()
	d["look"] = int(Models.shirt_looks.get((o.shirt as Color).to_html(), 0))
	return JSON.from_native(d)


static func _unpack(v: Variant) -> Dictionary:
	var d: Variant = JSON.to_native(v) if v is Dictionary else null
	if not d is Dictionary or not (d as Dictionary).has_all(["shirt", "look", "type", "pickup_info", "dropoff_info"]):
		return {}
	Models.shirt_looks[(d.shirt as Color).to_html()] = int(d.look)
	(d as Dictionary).erase("look")
	return d


## The keep-clear zones of a saved ride's stops, for main.gd: the city is built before Fares is there.
static func saved_zones(d: Dictionary) -> Array[AABB]:
	var out: Array[AABB] = []
	if int(d.get("stage", 0)) == Stage.NONE or Career.tutorial:
		return out
	var f := _unpack(d.get("fare"))
	if not f.is_empty():
		out.assign([_zone(f.pickup_info), _zone(f.dropoff_info)])
	return out


func _restore(d: Dictionary) -> void:
	if d.is_empty() or Career.tutorial:
		return
	last_type = str(d.get("last_type", ""))
	for v: Variant in d.get("offers", []):
		var o := _unpack(v)
		if not o.is_empty():
			offers.append(o)
	offer_timer = float(d.get("offer_timer", 0.0))
	var s := int(d.get("stage", 0))
	var f := _unpack(d.get("fare")) if s != Stage.NONE else {}
	if f.is_empty():
		return
	fare = f
	stage = s as Stage
	patience = float(d.get("patience", 100.0))
	wait_left = float(d.get("wait_left", Economy.PICKUP_WAIT_EXTRA))
	_clear_zones = saved_zones(d)   # (main.gd gave them to the city)
	if stage == Stage.TO_PICKUP:
		_show_marker(fare.pickup_info, Color(1.0, 0.8, 0.2), true)
		return
	car.set("passenger2_look", int(fare.look2))
	car.set("passenger_type", str(fare.type))
	car.call("set_passenger", true, fare.shirt, fare.skin)
	_show_marker(fare.dropoff_info, Color(0.3, 1.0, 0.45), false)
	_hello = fare.get("hello", [])
	_hello_due = not bool(fare.get("greeted", true))
	var p: Node3D = car.call("passenger")
	var act := p.get_node_or_null("Acting") as PaxActing if p else null
	if act:
		act.asleep = bool(fare.get("asleep", false))


## Position of the current target, or null.
func target() -> Variant:
	var info: Variant = target_info()
	return null if info == null else (info as Dictionary).pos


## Full stop info of the current target ({pos, approach, ns, kind, normal}), or null.
func target_info() -> Variant:
	match stage:
		Stage.TO_PICKUP:
			return fare.pickup_info
		Stage.ON_BOARD:
			return fare.dropoff_info
	return null


func _physics_process(delta: float) -> void:
	if state.over or state.paused:
		return
	offer_timer -= delta
	if not offers_enabled:   # the tutorial before its ride lesson
		if not offers.is_empty():
			offers.clear()
			offers_changed.emit()
	elif stage == Stage.NONE and (offers.is_empty() or offer_timer <= 0.0):
		_make_offers()
	for i in 3:
		if Input.is_action_just_pressed("fare_%d" % (i + 1)) and not keys_taken and not Input.is_action_pressed("phone_pad"):
			accept(i)
	if _test:
		_run_test(delta)

	match stage:
		Stage.TO_PICKUP:
			var before := ceili(wait_left)
			if state.rule("patience"):
				wait_left -= delta
			if wait_left < 15.0 and ceili(wait_left) != before:   # the passenger is about to give up
				Sfx.play("k/tick_002", -6.0 if wait_left < 6.0 else -10.0, 1.0)
			if Input.is_action_just_pressed("route_cancel"):
				_call_off()
			elif wait_left <= 0.0:
				_cancelled()
			elif _arrived(fare.pickup):
				_stairs_scene(true)
		Stage.ON_BOARD:
			if _hello_due:   # saved before they had said hello
				_hello_due = false
				_greet()
			var dmg: float = car.get("damage")
			var mood: float = needs.call("patience_multiplier") if needs else 1.0   # rage, traits
			if police and int(police.get("heat")) >= 2:
				mood *= 1.5   # a police chase on board
			var was := patience
			var wear := (1.0 + dmg / 100.0) * mood
			if fare.type == "COUPLE":
				wear = 1.0   # they drain whatever you do
			wear *= 1.0 - Economy.RADIO_PATIENCE * _hear_radio(delta)
			if state.rule("patience"):
				patience = maxf(0.0, patience - float(fare.patience_rate) * delta * wear)
			_ride_events(delta)
			for mark in [50.0, 25.0]:   # the passenger gets fidgety: a nudge from the phone
				if was >= mark and patience < mark:
					Sfx.play("k/question_001", -8.0, 0.9 if mark < 30.0 else 1.0)
			if _arrived(fare.dropoff):
				_stairs_scene(false)


func accept(index: int) -> void:
	if stage != Stage.NONE:
		Sfx.play("k/error_001", -10.0)
		state.say(tr("PHONE_BUSY"), "feed", "", "farewell")
		return
	if index >= offers.size():
		return
	fare = offers[index]
	offers.clear()
	offers_changed.emit()
	stage = Stage.TO_PICKUP
	Sfx.play("k/confirmation_001", -6.0)
	var to_pickup := _grid_distance(car.global_position, fare.pickup)
	wait_left = to_pickup / 25.0 * 2.0 + Economy.PICKUP_WAIT_EXTRA
	_reserve(fare.pickup_info)
	_reserve(fare.dropoff_info)
	_show_marker(fare.pickup_info, Color(1.0, 0.8, 0.2), true)
	state.save_game()
	state.say(tr("MSG_ACCEPTED") % [Economy.money(fare.price),
		StopNames.display_name(fare.pickup_info), StopNames.display_name(fare.dropoff_info)], "feed", "", "farewell")


func _make_offers() -> void:
	offers.clear()
	var keep := {}   # forget the looks of offers nobody took
	if not fare.is_empty():
		keep[(fare.shirt as Color).to_html()] = Models.shirt_looks.get((fare.shirt as Color).to_html(), 0)
	Models.shirt_looks = keep
	for i in 3:
		var o := _make_offer()
		if not o.is_empty():
			offers.append(o)
	offer_timer = Economy.OFFER_REFRESH
	offers_changed.emit()


func _make_offer() -> Dictionary:
	var here := car.global_position
	var pickup: Dictionary
	var dropoff: Dictionary
	if here.z > World.CITY_EDGE_Z:
		# Out in the suburbs: someone near you needs a lift back into the city.
		pickup = _find_house_stop(here, 1, 4)
		if pickup.is_empty():
			return {}
		_crown_share = Economy.CROWN_DROPOFF_SHARE
		var edge := Vector3(pickup.pos.x, 0, World.CITY_EDGE_Z - World.BLOCK * 3.0)
		dropoff = _find_stop(edge, 0, 8)
	else:
		_crown_share = Economy.CROWN_PICKUP_SHARE    # rich clients rarely leave the Crown by taxi...
		pickup = _find_stop(here, 1, 4)
		if pickup.is_empty():
			return {}
		_crown_share = Economy.CROWN_DROPOFF_SHARE   # ...but often arrive there
		if _rng.randf() < _suburb_share and not Career.tutorial:
			# A long trip out to the coast: a house somewhere south of roughly the same avenue.
			var south := Vector3(pickup.pos.x, 0, _rng.randf_range(World.SUBURB_Z + 100.0, World.BEACH_Z - 100.0))
			dropoff = _find_house_stop(south, 0, 4)
		else:
			dropoff = _find_stop(pickup.pos, 3, 12)
	if dropoff.is_empty():
		return {}
	var a: Vector3 = pickup.pos
	var b: Vector3 = dropoff.pos
	# Who rides: a passenger type (Passengers), their gender and look.
	var crown := World.layer_at(a) == "Crown" or World.layer_at(b) == "Crown"
	var type := _only_type if Passengers.TYPES.has(_only_type) else Passengers.pick(_rng, crown, state.hour(), last_type)
	# No Shady rides that stay in the smog: no patrol can see them and the tail is lost at once (owner, 2026-12-20).
	while type == "SHADY" and _only_type == "" and World.in_smog(a) and World.in_smog(b):
		type = Passengers.pick(_rng, crown, state.hour(), last_type)
	dropoff = _line_stop(type, pickup, dropoff)
	b = dropoff.pos
	if maxf(a.z, b.z) > World.south_limit - World.BLOCK:   # (the tutorial)
		return {}
	var trip := _grid_distance(a, b)
	var mult := maxf(_layer_multiplier(a), _layer_multiplier(b))
	var price := roundf((Economy.FARE_BASE + trip * Economy.FARE_PER_METRE) * mult)
	var horiz := absf(a.x - b.x) + absf(a.z - b.z)
	var est := horiz / 32.0 + absf(a.y - b.y) / 40.0 + 12.0
	if World.in_smog(a) or World.in_smog(b):
		est *= 1.3   # the smog is slow going
	var female := _rng.randf() < 0.5 and type != "COUPLE"   # the couple: P1 is the passenger, P2 the second
	if _only_sex in ["m", "f"] and type != "COUPLE":
		female = _only_sex == "f"
	# Couples: a man and a woman, two men or two women (Economy.PAX_COUPLE_MM / _FF).
	var couple := ""
	if type == "COUPLE":
		var r := _rng.randf()
		couple = "mm" if r < Economy.PAX_COUPLE_MM else ("ff" if r < Economy.PAX_COUPLE_MM + Economy.PAX_COUPLE_FF else "mf")
		if _only_couple in ["mf", "mm", "ff"]:
			couple = _only_couple
	var shirt := Color.from_hsv(_rng.randf(), 0.65, 0.85)
	var look := Passengers.look(_rng, type, couple == "ff" or female)
	if _only_model >= 0:   # (the model is the look's lowest digit: Models.make_look)
		look += _only_model - int(Models.look_parts(look).model)
	Models.shirt_looks[shirt.to_html()] = look
	var look2 := -1
	if type == "COUPLE":
		var f2 := couple != "mm"
		look2 = Passengers.look(_rng, type, f2)
		for i in 4:   # two different people, if the type has more than one model
			if Models.look_parts(look2).model != Models.look_parts(look).model:
				break
			look2 = Passengers.look(_rng, type, f2)
	# Who's calling (Farewell shows their name, and their photo once they're on board): either of a couple.
	var caller_f := female
	var caller2 := false
	if type == "COUPLE":
		caller2 = _rng.randf() < 0.5
		caller_f = (couple != "mm") if caller2 else (couple == "ff")
	var drain := 1.0
	match type:
		"EXEC":
			drain = Economy.PAX_EXEC_PATIENCE
		"TOURIST":
			drain = Economy.PAX_TOURIST_PATIENCE
			price = roundf(price * (1.0 + trip / 1000.0 * Economy.PAX_TOURIST_PER_KM))
		"COUPLE":
			drain = Economy.PAX_COUPLE_PATIENCE
		"ELDER":
			drain = Economy.PAX_ELDER_PATIENCE
			price = roundf(price * Economy.PAX_ELDER_PAY)
		"SHADY":
			price = roundf(price * Economy.PAX_SHADY_PAY)
	var range_of: Array = Economy.PAX_RATING[type]
	var rated := snappedf(_rng.randf_range(range_of[0], range_of[1]), 0.1)
	var mood := Economy.rating_mood(type, rated)
	price = roundf(price * (1.0 + Economy.rating_pay(rated)))
	drain *= 1.0 - Economy.RATING_PATIENCE * mood
	return {
		"pickup": a, "dropoff": b, "pickup_info": pickup, "dropoff_info": dropoff,
		"line": str(dropoff.get("line", "")),   # the hello that names this drop-off (_line_stop)
		"price": price, "trip": trip, "est": est,
		"patience_rate": 100.0 / (est * Economy.PATIENCE_SPAN) * drain,
		"passenger_rating": rated, "tip_rate": 1.0 + Economy.RATING_TIP * mood,
		"shirt": shirt,
		"skin": Color.from_hsv(_rng.randf_range(0.03, 0.1), _rng.randf_range(0.25, 0.6), _rng.randf_range(0.35, 0.95)),
		"type": type, "female": female, "couple": couple,
		"partner_same": type != "COUPLE" and _rng.randf() < Economy.PAX_SAME_PARTNER,
		"look2": look2,
		"name": Passengers.random_name(_rng, caller_f),
		"caller_look": look2 if caller2 else look,
		# during the ride
		"t": 0.0, "flown": 0.0, "bumps": 0, "hard": 0, "talked": false, "rough_t": -100.0,
		"sick": false, "reroute": type == "PARTIER" and _rng.randf() < Economy.PAX_PARTIER_REROUTE,
		"tail": "none" if type == "SHADY" else "", "tail_t": 0.0, "shady_seen": false,
		"tips": type != "WORKER" or _rng.randf() < Economy.PAX_WORKER_TIP,   # (known now: one hello says "no tip")
		"dare": "", "dare_t": 0.0, "dare_y": 0.0, "dare_done": false,
	}


## A stop `min_blocks`..`max_blocks` away (grid distance) with free space around it.
## Returns {pos, approach, ns, kind, normal} or {}.
func _find_stop(origin: Vector3, min_blocks: int, max_blocks: int) -> Dictionary:
	var base := Vector2i(roundi(origin.x / World.BLOCK), roundi(origin.z / World.BLOCK))
	for attempt in 60:
		var dx := _rng.randi_range(-max_blocks, max_blocks)
		var dz := _rng.randi_range(-max_blocks, max_blocks)
		if absi(dx) + absi(dz) < min_blocks:
			continue
		var cell := base + Vector2i(dx, dz)
		var roll := _rng.randf()
		var stop: Dictionary
		if roll < 0.6:
			stop = _wall_stop(cell)
		elif roll < 0.88:
			stop = _roof_stop(cell)
		else:
			stop = _air_stop(cell)
		# Roof stops hover just above the roof, wall stops a few metres from the wall.
		if stop.is_empty() or not Permits.allows(state.gear, World.layer_at(stop.pos)):   # no permit, no rides there
			continue
		if not _is_clear(stop.pos, 2.0 if stop.kind == "roof" else 4.0):
			continue
		if stop.kind == "air" and not _is_clear(_person_spot(stop), 3.0):
			continue
		if _near_station(stop.pos) or _near_station(stop.approach):
			continue   # slowing down there would land the taxi on the station's pad instead
		return stop
	return {}


## A station's pad (fuel / food / pods) close enough that pulling up here would dock at it.
func _near_station(p: Vector3) -> bool:
	return not Stations.near(p, Economy.STOP_STATION_GAP).is_empty()


## A house in the suburbs `min_blocks`..`max_blocks` from `origin` (grid distance), or {}.
func _find_house_stop(origin: Vector3, min_blocks: int, max_blocks: int) -> Dictionary:
	var base := Vector2i(roundi(origin.x / World.BLOCK), roundi(origin.z / World.BLOCK))
	for attempt in 40:
		var dx := _rng.randi_range(-max_blocks, max_blocks)
		var dz := _rng.randi_range(-max_blocks, max_blocks)
		if absi(dx) + absi(dz) < min_blocks:
			continue
		var stop := _house_stop(base + Vector2i(dx, dz))
		if not stop.is_empty() and _is_clear(stop.pos, 2.0):   # 2.8 m up: a bigger sphere would touch the ground
			return stop
	return {}


## Stop in front of a suburb house: the taxi hovers over the driveway, the passenger comes out of
## the front door. Built as a "wall" stop (doorway, stairs scene) with `house` set (no landing pad).
func _house_stop(cell: Vector2i) -> Dictionary:
	var plots := SuburbGen.plots(cell)
	if plots.is_empty():
		return {}
	var p: Dictionary = plots[_rng.randi() % plots.size()]
	var n: Vector3 = p.front
	# Doorway at the taxi's height. The passenger's feet and the stairs' foot go on top of the
	# driveway / path slabs (up to SuburbGen.PATH_TOP), not on the lawn under them (ankle-deep).
	var wall: Vector3 = (p.door as Vector3) + Vector3.UP * (HOVER + SuburbGen.PATH_TOP - SuburbGen.GROUND_TOP + 0.02)
	var pos := wall + n * STOP_OUT
	var c := Vector3(cell.x * World.BLOCK, pos.y, cell.y * World.BLOCK)
	var road := c + n * (World.BLOCK / 2.0)                           # the road the house faces
	var approach := Vector3(road.x, pos.y, pos.z) if absf(n.x) > 0.5 else Vector3(pos.x, pos.y, road.z)
	var on_avenue := absf(n.x) > 0.5
	return {"pos": pos, "approach": approach, "ns": on_avenue, "kind": "wall", "normal": n, "wall": wall,
		"house": true, "name": {"set": "suburb", "i": _rng.randi() % (StopNames.SETS["suburb"][0] as Array).size()},
		"address": StopNames.address(approach, on_avenue)}


func _random_height() -> float:
	var roll := _rng.randf()
	if not state.has("crown"):   # (its share goes to the others, not to nowhere)
		roll = maxf(roll, _crown_share)
	if roll < _crown_share:
		return _rng.randf_range(World.CROWN_BOTTOM + 15.0, World.CITY_TOP - 40.0)
	if roll < _crown_share + 0.3 and state.has("smog"):
		return _rng.randf_range(150.0, World.SMOG_TOP - 40.0)
	return _rng.randf_range(World.TRAFFIC_MIN, World.TRAFFIC_MAX)


## `at_y`: this height instead of a random one.
func _wall_stop(cell: Vector2i, at_y := -1.0) -> Dictionary:
	if cell == Vector2i.ZERO:
		return {}
	var t := CityGen.tower_spec(cell)
	if t.is_empty():
		return {}
	# The pad (HOVER below the taxi) lies level with a floor slab, never halfway up a window (owner, 2026-12-28).
	var y := CityGen.off_ledge(cell, t, World.floor_line((at_y if at_y > 0.0 else _random_height()) - HOVER)) + HOVER
	if y > float(t.h) - 10.0:
		return {}
	var faces := [[Vector3.RIGHT, Vector3.BACK, t.w, t.d], [Vector3.LEFT, Vector3.BACK, t.w, t.d],
		[Vector3.BACK, Vector3.RIGHT, t.d, t.w], [Vector3.FORWARD, Vector3.RIGHT, t.d, t.w]]
	var f: Array = faces[_rng.randi() % 4]
	var n: Vector3 = f[0]
	var tng: Vector3 = f[1]
	var hn: float = float(f[2]) / 2.0
	var ht: float = float(f[3]) / 2.0
	var c: Vector3 = t.centre
	var along := _rng.randf_range(-ht * 0.5, ht * 0.5)
	var pos := c + n * (hn + STOP_OUT) + tng * along + Vector3(0, y, 0)
	var approach := c + n * (World.BLOCK / 2.0) + tng * along + Vector3(0, y, 0)   # street centre in front
	var on_avenue := absf(n.x) > 0.5
	return {"pos": pos, "approach": approach, "ns": on_avenue, "kind": "wall", "normal": n,
		"wall": c + n * hn + tng * along + Vector3(0, y, 0),
		"name": StopNames.place(_rng, y), "address": StopNames.address(approach, on_avenue)}   # name = translatable data


func _roof_stop(cell: Vector2i) -> Dictionary:
	if cell == Vector2i.ZERO:
		return {}
	var t := CityGen.tower_spec(cell)
	if t.is_empty():
		return {}
	var roof := float(t.h) + float(t.tier)
	var footprint := 0.6 if float(t.tier) > 0.0 else 1.0     # the set-back tier is smaller
	var c: Vector3 = t.centre
	var pos := c + Vector3(_rng.randf_range(-0.2, 0.2) * float(t.w) * footprint, roof + HOVER,
		_rng.randf_range(-0.2, 0.2) * float(t.d) * footprint)
	if pos.y > World.CEILING - 3.0:
		return {}
	return {"pos": pos, "approach": pos, "ns": true, "kind": "roof", "normal": Vector3.UP, "centre": c,
		"name": StopNames.tower(cell),
		"address": StopNames.address(Vector3(c.x, pos.y, c.z + World.BLOCK / 2.0), false)}


func _air_stop(cell: Vector2i) -> Dictionary:
	if not World.city_cell(cell):
		return {}   # air buoys only in the city
	var y := _random_height()
	var ns := _rng.randf() < 0.5
	var pos: Vector3
	if ns:
		pos = Vector3((cell.x + 0.5) * World.BLOCK, y, cell.y * World.BLOCK)
	else:
		pos = Vector3(cell.x * World.BLOCK, y, (cell.y + 0.5) * World.BLOCK)
	return {"pos": pos, "approach": pos, "ns": ns, "kind": "air", "normal": Vector3.UP,
		"air_kind": _rng.randi() % StopNames.AIR_KEYS.size(), "air_num": _rng.randi_range(1, 999),
		"address": StopNames.address(pos, ns)}


func _is_clear(pos: Vector3, radius: float) -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sphere
	q.transform = Transform3D(Basis(), pos)
	q.collision_mask = World.LAYER_WORLD
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Keeps obstacles out of a stop (and the pad's space by the wall) in blocks generated later.
func _reserve(stop: Dictionary) -> void:
	var zone := _zone(stop)
	_clear_zones.append(zone)
	var zones: Array[AABB] = city.get("keep_clear")
	zones.append(zone)


static func _zone(stop: Dictionary) -> AABB:
	var pos: Vector3 = stop.pos
	var zone := AABB(pos - Vector3(10, 8, 10), Vector3(20, 16, 20))
	if stop.kind == "wall":
		zone = zone.expand(stop.wall)
	elif stop.kind == "air":   # the floating pad too
		zone = zone.merge(AABB(_person_spot(stop) - Vector3(3, 3, 3), Vector3(6, 6, 6)))
	return zone


## Inside the ring and slow: the cut-in starts at once (there used to be a 1 s "hold still" bar)
## and glides the taxi the rest of the way.
func _arrived(point: Vector3) -> bool:
	var p := car.global_position
	return Vector2(p.x - point.x, p.z - point.z).length() < ARRIVE_RADIUS \
		and absf(p.y - point.y) < ARRIVE_HEIGHT \
		and float(car.call("speed_kmh")) < ARRIVE_MAX_KMH


## Arrived at the pickup (`boarding`) or the drop-off: the stairs cut-in, then the ride goes on.
func _stairs_scene(boarding: bool) -> void:
	if not boarding:   # they finish what they were saying, a beat, the goodbye, then they get off
		if not fare.has("settle"):   # (saved while they got off: what they pay was settled then)
			fare.settle = _settle()
			state.save_game()
		if talk:   # a crash just before the stop: no reaction any more, straight to the goodbye
			talk.drop_reaction("rough")
		_say_part("GOOD" if fare.settle.good else "BAD", "bye", false, Economy.PAX_BYE_PAUSE)
		if cutscenes:
			cutscenes.set("stay_aboard", func() -> bool: return talk != null and talk.busy())
	else:
		car.set("passenger2_look", int(fare.look2))   # the couple: both use the stairs
		car.set("passenger_type", str(fare.type))
		fare.greeted = false   # the hello waits for the cab close-up after the stairs (_cab_scene)
		var all := Passengers.beats(str(fare.type), "BOARD")
		var fits := _true_beats("BOARD")
		_hello = fits[_rng.randi() % fits.size()] if not fits.is_empty() else []
		for a in OS.get_cmdline_user_args():   # (tests: which boarding line, 1...)
			if a.begins_with("--hello=") and not all.is_empty():
				_hello = all[clampi(a.get_slice("=", 1).to_int() - 1, 0, all.size() - 1)]
		fare["hello"] = _hello
		if cutscenes and not cutscenes.is_connected("stepped_on", _greet_outside):
			cutscenes.connect("stepped_on", _greet_outside)
	if not cutscenes:
		if boarding:
			_board()
		else:
			_complete()
		return
	var stop: Dictionary = fare.pickup_info if boarding else fare.dropoff_info
	for n in _marker_extras:
		if is_instance_valid(n):
			n.visible = false
	var spot := _person_spot(stop)
	var side := Vector3(stop.pos.x - spot.x, 0, stop.pos.z - spot.z)
	if stop.kind == "wall":
		side = stop.normal
	cutscenes.call("play_stairs", boarding, spot, side, fare.shirt, fare.skin,
		_board if boarding else _complete, _gate)
	if boarding and auto_talk and talk and not _hello.is_empty() and not Career.skips("cab"):
		_cab_scene()


## Where the passenger stands at a stop (feet, world): in front of the doorway (wall, roof) or on
## the hover pad (air).
static func _person_spot(stop: Dictionary) -> Vector3:
	var pos: Vector3 = stop.pos
	match stop.kind:
		"wall":
			return (stop.wall as Vector3) + (stop.normal as Vector3) * (GATE_DEPTH + 0.9) - Vector3(0, HOVER, 0)
		"air":
			return pos + _air_dir(stop) * (ARRIVE_RADIUS + 3.0) - Vector3(0, HOVER, 0)
	return pos + Vector3(3.0 * _roof_dir(stop), -HOVER, 0)


## Air stops: the pad floats along the street from the ring (across it, it ended up against a tower).
static func _air_dir(stop: Dictionary) -> Vector3:
	return Vector3.BACK if bool(stop.ns) else Vector3.RIGHT


## Roof stops: +1 or -1 along x, towards the middle of the roof (where the access hut has room).
static func _roof_dir(stop: Dictionary) -> float:
	return -1.0 if (stop.pos as Vector3).x > (stop.get("centre", stop.pos) as Vector3).x else 1.0


func _board() -> void:
	stage = Stage.ON_BOARD
	patience = 100.0
	_test_timer = 0.0
	car.set("passenger2_look", int(fare.look2))
	car.set("passenger_type", str(fare.type))
	car.call("set_passenger", true, fare.shirt, fare.skin)
	_show_marker(fare.dropoff_info, Color(0.3, 1.0, 0.45), false)
	state.say(tr("MSG_BOARDED"))
	state.save_game()
	if not cutscenes or not bool(cutscenes.call("has_next")):   # no close-up (or skipped)
		_end_cab_scene()


const CAB_CAM := Vector3(-0.12, 0.42, 0.0)       # car body space: just behind the partition, looking back
const CAB_CAM_TWO := Vector3(0.0, 0.4, -0.12)
const CAB_LOOK := Vector3(0.28, 0.1, 0.95)      # the passenger's chest
const CAB_LOOK_TWO := Vector3(0.02, 0.06, 0.92) # the couple: the middle of the bench
const CAB_BEAT := 0.5                           # s in the close-up before the line, and after it
const CAB_SILENT := 4.0                         # s of silent gestures after a line said outside
const CAB_MAX := 30.0
var _hello: Array = []                          # the boarding line(s) picked for this ride
var _hello_due := false                         # a loaded ride: not said yet
var _cab_cam: Camera3D
var _cab_quiet := 0.0                           # close-up time when the talking was over (0 = not yet)


## After the stairs: the passenger close up in the cab while they say their hello (owner, 2026-12-15: the
## acting should be seen), then the ride goes on. Enter skips it; the line then goes on in the mirror.
func _cab_scene() -> void:
	_cab_cam = Camera3D.new()
	_cab_cam.fov = 68.0 if int(fare.look2) < 0 else 66.0
	_cab_cam.cull_mask = 0xFFFFF & ~CarFx.LAYERS_OUTSIDE & ~CarFx.LAYER_DRIVER
	(car.call("body") as Node3D).add_child(_cab_cam)
	_cab_quiet = 0.0
	talk.in_bar = true
	cutscenes.call("play_custom", CAB_MAX, _cab_cam, _cab_frame, _end_cab_scene, "cab")


func in_cab_scene() -> bool:
	return is_instance_valid(_cab_cam) and cutscenes != null and str(cutscenes.get("_kind")) == "custom"


func _cab_frame(t: float) -> void:
	var look := CAB_LOOK if int(fare.look2) < 0 else CAB_LOOK_TWO
	var from := (CAB_CAM if int(fare.look2) < 0 else CAB_CAM_TWO).lerp(look, 0.1 * smoothstep(0.0, 8.0, t))   # a slow push in
	_cab_cam.transform = Transform3D(Basis.looking_at(look - from), from)
	if t < CAB_BEAT or t >= CAB_MAX or talk.busy():
		return
	if not fare.greeted:
		_greet()
	elif bool(Passengers.SAID_OUTSIDE.get(str(_hello[0]), false)) and not fare.get("mimed", false):
		fare.mimed = true   # said on the stairs: its gestures now that they're seated
		var p: Node3D = car.call("passenger")
		var act := p.get_node_or_null("Acting") as PaxActing if p else null
		if act:
			act.act_silently(str(_hello[0]), CAB_SILENT)
			_cab_quiet = t + CAB_SILENT
	elif _cab_quiet <= 0.0:
		_cab_quiet = t + PaxActing.after_line(str(fare.type), str(_hello[0]))
	elif t >= _cab_quiet + CAB_BEAT:
		cutscenes.call("finish_custom")


func _end_cab_scene() -> void:
	if is_instance_valid(_cab_cam):
		_cab_cam.queue_free()
	_cab_cam = null
	if talk:
		talk.in_bar = false
	_greet()


## The lines that only make sense outside (Passengers.SAID_OUTSIDE), as they step onto the stairs.
func _greet_outside() -> void:
	if not _hello.is_empty() and Passengers.SAID_OUTSIDE.has(str(_hello[0])):
		_greet()


## The boarding line(s), once per ride (picked in _stairs_scene).
func _greet() -> void:
	if fare.is_empty() or bool(fare.get("greeted", false)) or not auto_talk:
		return
	fare.greeted = true
	_say_part("BOARD", "board", true, -1.0, _hello)


func _complete() -> void:
	var s: Dictionary = fare.settle if fare.has("settle") else _settle()
	var stars: int = s.stars
	var pay: float = s.pay
	var tip: float = s.tip
	if s.paid:
		paid_rides += 1
		state.say(tr("MSG_PAID") % [Economy.money(pay), Economy.money(tip), stars], "good" if stars >= 3 else "warn", "", "farewell")
		Sfx.play("fs/cash", -6.0)
		if tip > 0.0:
			var tw := create_tween()
			tw.tween_interval(0.9)
			tw.tween_callback(Sfx.play.bind("fs/coins", -8.0))
		if stars <= 2:
			Sfx.play("k/error_003", -8.0, 0.8)
	else:
		state.say(tr("MSG_NOT_PAID"), "warn", "", "farewell")
		Sfx.play("k/error_003", -4.0, 0.8)
	for note: String in s.notes:
		state.say(note.trim_prefix("!"), "warn" if note.begins_with("!") else "good")
	state.earn(pay, "BANK_VOUCHER" if fare.type == "ANDROID" else "BANK_FARE")
	state.earn(tip, "BANK_TIP")
	if fare.sick:
		state.charge(Economy.PAX_CLEANING_FEE, "BANK_CLEANING")
	state.completed += 1
	CareerStats.ride(state.stats, str(fare.type), pay, tip)
	state.add_rating(stars)
	if needs:
		needs.call("on_ride_result", stars, tip)
		if fare.type == "WORKER" and int(fare.bumps) == 0:   # a calm ride with a calm passenger
			needs.set("rage", maxf(0.0, float(needs.get("rage")) - Economy.PAX_WORKER_CALM))
	var paid: bool = s.paid
	last_rider = "THEY" if fare.type == "COUPLE" else ("SHE" if fare.female else "HE")
	_finish()
	ride_done.emit(stars, tip, paid)


## Stars for the patience left at the drop-off, before the type's own rules.
static func stars_for(left: float) -> int:
	var stars := 1
	for i in Economy.STAR_FROM.size():
		if left >= float(Economy.STAR_FROM[i]):
			stars = i + 1
	return stars


## What the passenger pays and rates at the drop-off: the base rules (patience -> stars and tip, damage
## cuts the tip) plus their type's (economy.gd PAX_*). {stars, pay, tip, paid, good, notes}; a note
## starting with "!" is bad news.
func _settle() -> Dictionary:
	var out := {"stars": 1, "pay": 0.0, "tip": 0.0, "paid": false, "good": false, "notes": []}
	var notes: Array = out.notes
	if fare.sick:
		notes.append("!" + tr("MSG_PAX_CLEANING") % Economy.money(Economy.PAX_CLEANING_FEE))
	if patience <= 0.0:
		return out
	var stars := stars_for(patience)
	var pay := float(fare.price)
	var dmg: float = car.get("damage")
	var tip := pay * Economy.TIP_MAX * clampf((patience - Economy.TIP_FROM) / (100.0 - Economy.TIP_FROM), 0.0, 1.0) * (1.0 - dmg / 200.0) * float(fare.get("tip_rate", 1.0))
	var bumps: int = fare.bumps
	var hard: int = fare.hard
	var promised := 0.0   # a bonus agreed on the way: paid whatever the stars
	match str(fare.type):
		"EXEC":
			var est: float = fare.est
			if float(fare.t) < est:   # fast: tip grows with speed
				tip += pay * Economy.PAX_EXEC_FAST_TIP * (1.0 - float(fare.t) / est)
			if float(fare.flown) > float(fare.trip) * Economy.PAX_DETOUR:
				stars -= 1
				notes.append("!" + _ptr("MSG_PAX_DETOUR"))
		"VIP":
			if hard > 0:
				tip = 0.0
			elif bumps == 0:
				tip *= Economy.PAX_VIP_PERFECT
				notes.append(tr("MSG_PAX_SMOOTH"))
		"PARTIER":
			var r := _rng.randf()
			if r < Economy.PAX_PARTIER_NO_PAY:
				notes.append("!" + _ptr("MSG_PAX_PARTIER_NO_PAY"))
				return out
			if r < Economy.PAX_PARTIER_NO_PAY + Economy.PAX_PARTIER_TRIPLE:
				pay *= 3.0
				notes.append(_ptr("MSG_PAX_PARTIER_TRIPLE"))
		"SHADY":
			if fare.tail == "lost":
				promised = float(fare.price) * Economy.PAX_SHADY_TAIL_BONUS
		"ELDER":
			if bumps == 0:
				stars = 5
				notes.append(_ptr("MSG_PAX_GENTLE"))
			stars -= hard   # hard bumps hurt double
		"ANDROID":
			pay *= Economy.PAX_ANDROID_VOUCHER
			notes.append(tr("MSG_PAX_VOUCHER") % Economy.money(pay))
		"STREAMER":
			if fare.dare_done:
				stars += 1
				promised = float(fare.price) * Economy.PAX_STREAMER_DARE
			if hard > 0:
				stars -= 2
		"WORKER":
			tip = tip if fare.tips else 0.0
	out.stars = clampi(stars, 1, 5)
	out.pay = roundf(pay)
	if out.stars < Economy.TIP_STARS:
		tip = 0.0
	tip += promised
	tip *= 1.0 + Economy.RADIO_TIP * clampf(float(fare.get("radio", 0.0)) / maxf(float(fare.t), 1.0), -1.0, 1.0)
	out.tip = roundf(tip)
	out.paid = true
	out.good = out.stars >= 4 or (out.stars == 3 and out.tip > 0.0)
	return out


## A translated text in the passenger's gender ("Тусовщик ...|Тусовщиця ...").
## What this passenger makes of the radio: -1 can't stand it, 0, 1 likes it. Adds it up for the tip, and says so once a ride.
const ABOUT_VOICES := ["VIP", "TOURIST", "SHADY", "STREAMER"]   # their line about the scanner is about people talking: not over plain static


func _hear_radio(delta: float) -> int:
	var taste := radio.taste(fare) if radio else 0
	if taste == 0:
		return 0
	fare["radio"] = float(fare.get("radio", 0.0)) + taste * delta
	if not fare.get("radio_told", false) and absf(float(fare.radio)) > Economy.RADIO_OPINION:
		_radio_opinion(taste)
	return taste


## What they say about it, once a ride (rows PAX_<TYPE>_RADIO_<STATION>), when the cab is quiet; nobody to say it = a message.
func _radio_opinion(taste: int) -> void:
	var part := "RADIO_" + radio.topic(fare)
	if not talk or not auto_talk or Passengers.beats(fare.type, part).is_empty():
		fare["radio_told"] = true
		var key := "MSG_RADIO_LIKE" if taste > 0 else "MSG_RADIO_DISLIKE"
		state.say(tr("MSG_RADIO_COUPLE") if fare.type == "COUPLE" else _ptr(key))
		return
	if talk.busy() or talk.quiet() or _pax_asleep() or part == "RADIO_SCANNER" and fare.type in ABOUT_VOICES and not radio.voices():
		return
	fare["radio_told"] = true
	_say_part(part, "radio")


func _ptr(key: String) -> String:
	return Plural.gender(tr(key), bool(fare.female))


## Plays one beat of the passenger's `part` (BOARD, TALK1, ROUGH...) as `what` (RideTalk.kind).
func _say_part(part: String, what: String, interrupt := false, after := -1.0, keys: Array = [], lead := 0.0) -> void:
	if not talk or fare.is_empty():
		return
	var lines := _part_lines(part, keys)
	if lines.is_empty():
		return
	if lead > 0.0:   # a reaction: RideTalk.react waits for the driver and any bang after this one
		talk.react(lines, what, lead)
	else:
		talk.play(lines, what, interrupt, after)


## The conversations that make sense where the taxi is now. The Tourist asks about what they see: towers in the clear
## air, no view in the smog, pools and the sea in the suburbs (owner, 2026-12-28); past the city's edge it goes by what is
## ahead and how high they are (owner, 2026-12-29: pools came up while climbing along the smog wall, facing the city).
## [] = nothing to ask about just now (high over the suburbs, looking out to sea): the talk waits.
const POOLS_FROM := 260.0        # m up: higher than that nobody makes out a pool
const HOUSES_FROM := 400.0       # ...or how clean the streets are
const LOOK_AHEAD := 250.0        # m: what lies this far ahead is what they see
const WALL_NEAR := 450.0         # m from the edge: this close and below its top, the smog wall hides the towers
func _talks_here() -> Array[String]:
	if str(fare.type) != "TOURIST":
		return ["TALK1", "TALK2"]
	var p := car.global_position
	var south := -car.global_basis.z.z   # 1 = facing the sea, -1 = the city
	var ahead := p.z + south * LOOK_AHEAD
	if World.in_smog(p):
		return ["TALK3", "TALK4"]
	if p.z < World.CITY_EDGE_Z:
		if ahead > World.CITY_EDGE_Z:   # (the last towers are behind them)
			return ["TALK2"]
		return ["TALK1", "TALK2"]
	if ahead > World.SUBURB_Z and p.z > World.SUBURB_Z:
		if p.y < POOLS_FROM:
			if south < -0.3:   # (TALK5 ends with the sea: not with their back to it)
				return ["TALK6"]
			return ["TALK5", "TALK6"]
		if p.y < HOUSES_FROM:
			return ["TALK6"]
	if south < -0.3:   # towards the city: its towers, over the smog or from far enough away, else the wall of smog
		if p.y > World.SMOG_TOP - 100.0 or p.z > World.CITY_EDGE_Z + WALL_NEAR:
			return ["TALK1", "TALK2"]
		return ["TALK2", "TALK3"]
	return []


## The lines of one exchange of `part` (a random true one, or `keys`), or [] if there is none.
func _part_lines(part: String, keys: Array = []) -> Array[Dictionary]:
	var all := _true_beats(part) if keys.is_empty() else [keys]
	if all.is_empty():
		return []
	if keys.is_empty():
		keys = all[_rng.randi() % all.size()]
	if keys.has(RATING_LINE):
		keys = keys.map(_rating_key)
	return Passengers.lines(keys, bool(fare.female), Models.is_female(Career.look), _couple(),
		bool(fare.get("partner_same", false)))


## Seconds left to the drop-off: the offer's estimate (est) from here, at the driver's average speed on this
## ride when that is faster.
func _eta() -> float:
	var p := car.global_position
	var b: Vector3 = fare.dropoff
	var avg := float(fare.flown) / maxf(float(fare.t), 1.0)
	return (absf(p.x - b.x) + absf(p.z - b.z)) / maxf(32.0, avg) + absf(p.y - b.y) / 40.0


## Hellos that name the place: a share of these types' rides really go there (_line_stop), and then they say it.
## A floor number, or "top" (Exec: "Paragon Tower, top floor", the top floor of a Crown tower) or "gallery"
## (Crown resident: "Halcyon Gallery, level three", a wall stop in the Crown); those two stops get the name
## the line says (STOP_PARAGON_TOP / STOP_HALCYON_GALLERY), so Farewell shows it (owner, 2026-12-21).
const LINE_STOPS := {"EXEC": ["PAX_EXEC_BOARD_1", "top"], "VIP": ["PAX_VIP_BOARD_3", "gallery"],
	"ELDER": ["PAX_ELDER_BOARD_3", 112], "WORKER": ["PAX_WORKER_BOARD_1", 60]}
const LINE_STOP_SHARE := 0.35
const LINE_STOP_NAMES := {"top": "STOP_PARAGON_TOP", "gallery": "STOP_HALCYON_GALLERY"}
## The Streamer asks the driver's rating: the driver says it (rounded to 0.1; "Don't ask." under 3.5) and chat
## reacts: cool from 4.7, mid 3.5-4.6, gross under 3.5 (owner, 2026-12-21). 4.6 keeps the first take's key.
const RATING_LINE := "PAX_STREAMER_TALK1_2_D"
const RATING_CHAT := "PAX_STREAMER_TALK1_3"


## The drop-off, moved to the place the type's hello names (city rides only; a floor: only when the ride
## goes to that layer anyway).
func _line_stop(type: String, pickup: Dictionary, dropoff: Dictionary) -> Dictionary:
	if not LINE_STOPS.has(type) or _rng.randf() > LINE_STOP_SHARE:
		return dropoff
	var from: Vector3 = pickup.pos
	if from.z > World.CITY_EDGE_Z or dropoff.get("house", false) or (dropoff.pos as Vector3).z > World.CITY_EDGE_Z:
		return dropoff
	var what: Variant = LINE_STOPS[type][1]
	if what is int and World.layer_at(dropoff.pos) != World.layer_name((float(what) + 0.5) * World.FLOOR_HEIGHT):
		return dropoff
	var base := Vector2i(roundi(from.x / World.BLOCK), roundi(from.z / World.BLOCK))
	for i in 60:
		var off := Vector2i(_rng.randi_range(-12, 12), _rng.randi_range(-12, 12))
		if absi(off.x) + absi(off.y) < 3:
			continue
		var y := 0.0
		if what is int:
			y = (float(what) + 0.5) * World.FLOOR_HEIGHT
		elif what == "top":
			var t := CityGen.tower_spec(base + off)
			if t.is_empty():
				continue
			y = (float(World.floor_at(float(t.h) - 12.0)) + 0.5) * World.FLOOR_HEIGHT   # the top floor under the roof
			if y < World.CROWN_BOTTOM:
				continue
		else:
			y = _rng.randf_range(World.CROWN_BOTTOM + 15.0, World.CITY_TOP - 40.0)
		var s := _wall_stop(base + off, y)
		if not s.is_empty() and Permits.allows(state.gear, World.layer_at(s.pos)) and _is_clear(s.pos, 4.0) and not _near_station(s.pos) and not _near_station(s.approach):
			if LINE_STOP_NAMES.has(what):
				s.name = {"key": LINE_STOP_NAMES[what]}
			s.line = LINE_STOPS[type][0]
			return s
	return dropoff


## The rating lines with the driver's real rating (RATING_LINE, RATING_CHAT).
func _rating_key(key: String) -> String:
	var r := snappedf(clampf(state.rating(), 0.0, 5.0), 0.1)
	if key == RATING_LINE:
		if r < 3.45:
			return "PAX_STREAMER_TALK1_2_LOW_D"
		var n := roundi(r * 10.0)
		return key if n == 46 else "PAX_STREAMER_TALK1_2_R%d_D" % n
	if key == RATING_CHAT:
		if r >= 4.65:
			return key + "_HIGH"
		if r < 3.45:
			return key + "_LOW"
	return key


## The beats of a part that are true for this ride (owner, 2026-12-20: "here's a little extra" with no tip...).
func _true_beats(part: String) -> Array:
	var type := str(fare.type)
	var all := Passengers.beats(type, part)
	var line := str(fare.get("line", ""))
	if part == "BOARD" and line != "":
		return all.filter(func(b: Array) -> bool: return b[0] == line)
	return all.filter(func(b: Array) -> bool: return _is_true(str(b[0])))


## Whether what a line claims is so: the tip, the stars, the time, the bumps...
func _is_true(key: String) -> bool:
	var s: Dictionary = fare.get("settle", {})
	var tip := float(s.get("tip", 0.0))
	var stars := int(s.get("stars", 0))
	var late := float(fare.t) > float(fare.est)
	for type: String in LINE_STOPS:   # (only on the ride that goes there: _true_beats)
		if key == LINE_STOPS[type][0]:
			return false
	var p := key.split("_")
	match "%s_%s_%s" % [p[1], p[2], p[3]]:
		"WORKER_BOARD_3":
			return not fare.tips
		"WORKER_GOOD_2", "ELDER_GOOD_1", "TOURIST_GOOD_2":
			return tip > 0.0
		"VIP_GOOD_1":
			return tip > 0.0 and int(fare.bumps) == 0
		"PARTIER_GOOD_2":
			return tip > 0.0 or float(s.get("pay", 0.0)) > float(fare.price)
		"EXEC_GOOD_1":
			return tip > 0.0 and not late
		"EXEC_BAD_1", "WORKER_BAD_1":
			return late
		"EXEC_BAD_2":
			return stars == 1
		"TOURIST_GOOD_1", "COUPLE_GOOD_2":
			return stars == 5
		"STREAMER_GOOD_1":
			return stars == 4
		"TOURIST_BAD_1", "VIP_BAD_1":
			return int(fare.bumps) > 0
		"COUPLE_BAD_2":
			return tip <= 0.0
		"PARTIER_GOOD_3", "PARTIER_BAD_2":
			return fare.sick
		"PARTIER_BAD_1", "SHADY_BAD_2", "ANDROID_BAD_1":
			return not s.get("paid", false)
		"SHADY_BAD_3", "SHADY_BAD_4":
			return s.get("paid", false)
		"PARTIER_BAD_3":
			return s.get("paid", false) and not fare.sick
		"SHADY_BAD_1":
			return fare.shady_seen and fare.tail != "lost"
		"SHADY_POLICE_1":   # "I told you to lose the tail!"
			return _told_tail()
		"SHADY_POLICE_2":
			return not _told_tail() and not _pulled_over   # "Don't you dare stop!"
		"SHADY_POLICE_3":
			return not _told_tail() and _pulled_over   # "Not a word about the bag."
	return true


## The police want this taxi: the passenger says something about it, once a ride (owner, 2026-12-24), when they are told
## to stop, after the loudspeaker; not as a chase starts (owner 2026-12-25; the Streamer's "we're in a real cop chase now!" too: it
## shows how naive they are).
func police_lights() -> void:
	if stage != Stage.ON_BOARD or not (auto_talk and talk) or fare.get("police_said", false) or _pax_asleep():
		return
	if cutscenes and bool(cutscenes.get("busy")):
		return
	if _true_beats("POLICE").is_empty():
		return
	fare["police_said"] = true
	_say_part("POLICE", "police", true, -1.0, [], Economy.PAX_POLICE_PAUSE)


## They have stopped the taxi and the choice is up: the line that hasn't begun, or was never started because they were
## there at once, comes over it (owner 2026-12-26), one that is true with the taxi standing. Choosing doesn't cut it.
func police_stopped() -> void:
	if talk and talk.drop_reaction("police"):
		fare["police_said"] = false
	_pulled_over = true
	police_lights()
	_pulled_over = false


## The couple's pair ("mf" for everyone else and for rides saved before same-sex couples).
func _couple() -> String:
	var c := str(fare.get("couple", ""))
	return c if c != "" else "mf"



## The Exec's "Turn left, I can see the tower" and the navigator joke after it make no sense once there or nearly
## there: the talk then ends on the line before (owner, 2026-12-28). RideTalk asks as the line is about to begin.
const NAVIGATOR_LINE := "PAX_EXEC_TALK1_3_B"
func _way_to_go() -> bool:
	return stage == Stage.ON_BOARD and not fare.is_empty() and _eta() >= Economy.PAX_NAVIGATOR_ETA


## The Shady Client's "Lose it. In the smog." Only once it has been said out loud on this ride (and the tail is still
## there) may they shout "I told you to lose the tail!" at the police (owner, 2026-12-29).
const TAIL_LINE := "PAX_SHADY_TALK1_5"
func _tells_tail() -> bool:   # (RideTalk asks as the line begins)
	fare["told_tail"] = true
	return true


func _told_tail() -> bool:
	return bool(fare.get("told_tail", false)) and fare.tail != "lost"


## On board, every flying frame: the conversation and the type's events.
func _ride_events(delta: float) -> void:
	fare.t = float(fare.t) + delta
	var v: Vector3 = car.velocity
	fare.flown = float(fare.flown) + (absf(v.x) + absf(v.z) + absf(v.y) * 0.5) * delta
	var t: float = fare.t
	if auto_talk and not fare.talked and t >= Economy.PAX_TALK_AFTER and talk and not talk.busy() and not talk.quiet() \
			and not _pax_asleep() and not _talks_here().is_empty():
		fare.talked = true
		# No conversation the ride is too short for: the time left must be at least TALK_ETA_SHARE of it
		# (owner, 2026-12-21).
		var talks := _talks_here()
		var lines := _part_lines(talks[_rng.randi() % talks.size()])
		var length := RideTalk.duration(lines)
		if _eta() < length * Economy.TALK_ETA_SHARE:
			print("[talk] skipped: %.0f s to go, the talk takes %.0f s" % [_eta(), length])
		elif not lines.is_empty():
			for l: Dictionary in lines:
				if l.key == NAVIGATOR_LINE:
					l["fits"] = _way_to_go
				elif l.key == TAIL_LINE:
					l["fits"] = _tells_tail
			talk.play(lines, "talk")
	var kmh := float(car.call("speed_kmh"))
	var p := car.global_position
	# A challenge or a change of plans comes after the conversation, never before or over it (owner, 2026-12-24).
	fare.calm = 0.0 if talk and talk.busy() else float(fare.get("calm", 0.0)) + delta
	var said: bool = fare.talked or not auto_talk or talk == null or _pax_asleep()
	var free: bool = said and float(fare.calm) >= Economy.PAX_TASK_PAUSE
	match str(fare.type):
		"PARTIER":
			if fare.reroute and t > 25.0 and free:
				fare.reroute = false
				_reroute()
		"SHADY":
			if fare.tail == "none" and t > 12.0 and free and _eta() >= Economy.PAX_TASK_ETA:
				fare.tail = "on"
				state.say(_tail_text(), "warn", "pax")
				Sfx.play("k/question_001", -6.0)
			elif fare.tail == "on":
				if World.in_smog(p) or kmh > Economy.PAX_SHADY_TAIL_KMH:
					fare.tail_t = float(fare.tail_t) + delta
				if float(fare.tail_t) >= Economy.PAX_SHADY_TAIL_TIME:
					fare.tail = "lost"
					state.say(tr("MSG_PAX_TAIL_LOST") % _tail_tip(), "good", "pax_done")
					Sfx.play("k/confirmation_002", -6.0)
		"STREAMER":
			# (only one they have to do something for: owner 2026-12-24, "passed" came up with no challenge seen)
			var dares: Array[String] = []
			if fare.dare == "" and t > 30.0 and free and _eta() >= Economy.PAX_TASK_ETA:
				if kmh <= Economy.PAX_STREAMER_DARE_FROM:
					dares.append("speed")
				if p.y - Economy.PAX_STREAMER_DARE_DIVE >= Economy.PAX_STREAMER_DARE_ROOM:
					dares.append("dive")
			if not dares.is_empty():
				fare.dare = dares[_rng.randi() % dares.size()]
				fare.dare_t = Economy.PAX_STREAMER_DARE_TIME
				fare.dare_y = p.y
				state.say(_dare_text(), "warn", "pax")
				Sfx.play("k/question_001", -6.0)
				_pax_event("dare")
			elif fare.dare in ["speed", "dive"]:
				fare.dare_t = float(fare.dare_t) - delta
				var done: bool = kmh >= Economy.PAX_STREAMER_DARE_KMH if fare.dare == "speed" \
					else float(fare.dare_y) - p.y >= Economy.PAX_STREAMER_DARE_DIVE
				if done:
					fare.dare = "done"
					fare.dare_done = true
					state.say(tr("MSG_PAX_DARE_DONE") % _dare_tip(), "good", "pax_done")   # (its own banner: the dare's stays readable)
					Sfx.play("k/confirmation_002", -6.0)
					_pax_event("dared")
				elif float(fare.dare_t) <= 0.0:
					fare.dare = "failed"
					state.say(tr("MSG_PAX_DARE_FAILED"), "warn", "pax_done")


## The partier changes their mind once: a new drop-off nearby, paid by the extra distance.
func _reroute() -> void:
	var d := _find_stop(car.global_position, 2, 6)
	if d.is_empty() or (d.pos as Vector3).z > World.south_limit - World.BLOCK:
		return
	fare.price = roundf(float(fare.price) + _grid_distance(car.global_position, d.pos) * Economy.FARE_PER_METRE)
	fare.trip = float(fare.trip) + _grid_distance(fare.dropoff, d.pos)
	fare.dropoff = d.pos
	fare.dropoff_info = d
	_reserve(d)
	state.save_game()
	_show_marker(d, Color(0.3, 1.0, 0.45), false)
	_pax_event("there")
	state.say(tr("MSG_PAX_REROUTE") % StopNames.display_name(d), "warn", "pax")


## A patrol sees the taxi: true once per ride if a Shady Client is on board (police.gd adds the offence).
func report_shady() -> bool:
	if stage != Stage.ON_BOARD or fare.type != "SHADY" or fare.shady_seen:
		return false
	fare.shady_seen = true
	return true


## Cancels the current ride (towed away, car totalled). A passenger on board rates you 1 star.
func abort_ride() -> void:
	if stage == Stage.NONE:
		return
	if stage == Stage.ON_BOARD:
		state.say(tr("MSG_RIDE_ABORTED"), "warn")
		Sfx.play("k/error_003", -4.0, 0.8)
		state.add_rating(1)
	_finish()


## The game has moved the taxi (bust, wreck, tow): the rides on offer were picked round the old place, so new ones,
## and a Navi route led from the old place, so it ends.
func moved() -> void:
	taxi_moved.emit()
	if stage != Stage.NONE:
		return
	offers.clear()
	offer_timer = 0.0
	offers_changed.emit()


## Key 0 on the way to a pickup: the driver drops the ride for a fee (no star lost).
func _call_off() -> void:
	state.charge(Economy.CALL_OFF_FEE, "BANK_CALL_OFF")
	state.say(tr("MSG_CALLED_OFF") % Economy.money(Economy.CALL_OFF_FEE), "warn", "", "farewell")
	Sfx.play("k/error_003", -4.0, 0.8)
	_finish()


func _cancelled() -> void:
	state.say(tr("MSG_CANCELLED"), "warn", "", "farewell")
	Sfx.play("k/error_003", -4.0, 0.8)
	state.add_rating(2)
	_finish()


func _finish() -> void:
	if talk and talk.kind in ["board", "talk", "rough"]:   # the goodbye plays on
		talk.stop()
	car.call("set_passenger", false)
	car.set("passenger2_look", -1)
	car.set("passenger_type", "")
	car.call("bench_prop", "")
	if stage == Stage.ON_BOARD:
		last_type = str(fare.type)
	stage = Stage.NONE
	fare = {}
	if _marker:
		_marker.queue_free()
		_marker = null
	_close_doorway()
	var zones: Array[AABB] = city.get("keep_clear")
	for z in _clear_zones:
		zones.erase(z)
	_clear_zones.clear()
	offer_timer = 0.0   # new offers right away
	state.save_game()


func _on_crashed(strength: float) -> void:
	if stage != Stage.ON_BOARD or state.paused:
		return
	fare.bumps = int(fare.bumps) + 1
	if strength >= 0.5:
		fare.hard = int(fare.hard) + 1
	_fine_crash(strength)
	if not fare.type in ["ANDROID", "WORKER"]:   # they don't care / never complain
		patience = maxf(0.0, patience - Economy.CRASH_PATIENCE * (0.4 + strength))
	if fare.type == "PARTIER" and not fare.sick and _rng.randf() < Economy.PAX_PARTIER_SICK:
		fare.sick = true
		_pax_event("sick")
		state.say(tr("MSG_PAX_SICK") % Economy.money(Economy.PAX_CLEANING_FEE), "warn", "pax")
	# A rough-ride reaction (at most every PAX_ROUGH_GAP s, counted from the bang that started it) comes after
	# PAX_ROUGH_PAUSE s of silence, waits out a rage outburst, and every bang before it speaks starts that
	# silence over (RideTalk.react).
	if not (auto_talk and talk):
		return
	# The bang silences the conversation at once, the driver's line too (owner, 2026-12-21), and nothing
	# new starts until the burst and its pause are over.
	if talk.kind in ["talk", "board", "self"]:
		talk.stop()
	talk.hold(Economy.PAX_ROUGH_PAUSE)
	if _eta() < Economy.PAX_ROUGH_ETA:   # nearly there: the goodbye comes next, not a reaction
		talk.drop_reaction("rough")
		return
	if talk.kind == "rough":
		_say_part("ROUGH", "rough", true, -1.0, [], Economy.PAX_ROUGH_PAUSE)   # (only restarts the wait)
	elif float(fare.t) - float(fare.rough_t) >= Economy.PAX_ROUGH_GAP:
		fare.rough_t = fare.t
		_say_part("ROUGH", "rough", true, -1.0, [], Economy.PAX_ROUGH_PAUSE)


## The leasing company fines a hard hit with a passenger on board. A hit that wrecks the car isn't fined here:
## that one goes on the debt (Needs._totalled).
func _fine_crash(strength: float) -> void:
	if strength < Economy.PAX_FINE_HIT or not state.rule("lease") or float(car.get("damage")) >= 100.0:
		return
	var n := int(fare.get("fined", 0))
	if n >= Economy.PAX_FINE_MAX:
		return
	fare["fined"] = n + 1
	state.charge(Economy.PAX_FINE, "BANK_PAX_FINE")
	state.say(tr("MSG_PAX_FINE") % [tr("LEASE_NAME"), Economy.money(Economy.PAX_FINE)], "warn", "pax_fine")
	state.save_game()


func _dare_text() -> String:
	var secs := int(Economy.PAX_STREAMER_DARE_TIME)
	return tr("MSG_PAX_DARE_SPEED") % [int(Economy.PAX_STREAMER_DARE_KMH), secs, _dare_tip()] if fare.dare == "speed" \
		else tr("MSG_PAX_DARE_DIVE") % [Plural.n(int(Economy.PAX_STREAMER_DARE_DIVE / World.FLOOR_HEIGHT), "WORD_FLOORS"), secs, _dare_tip()]


func _tail_text() -> String:
	return tr("MSG_PAX_TAIL") % [int(Economy.PAX_SHADY_TAIL_KMH), int(Economy.PAX_SHADY_TAIL_TIME), _tail_tip()]


func _tail_tip() -> String:
	return Economy.money(float(fare.price) * Economy.PAX_SHADY_TAIL_BONUS)


func _dare_tip() -> String:
	return Economy.money(float(fare.price) * Economy.PAX_STREAMER_DARE)


## A passenger's challenge still open (owner, 2026-12-21: keep it on screen until it's done or failed), for the
## job card: {text, share 0..1 of it done}, or {} for none. The Streamer's text counts: how far it is, the seconds left.
func challenge() -> Dictionary:
	if stage != Stage.ON_BOARD or fare.is_empty():
		return {}
	if fare.get("tail", "") == "on":
		return {"text": tr("HUD_TAIL") % [int(Economy.PAX_SHADY_TAIL_KMH), int(float(car.call("speed_kmh"))),
			ceili(maxf(Economy.PAX_SHADY_TAIL_TIME - float(fare.tail_t), 0.0))],
			"share": float(fare.tail_t) / Economy.PAX_SHADY_TAIL_TIME}
	if fare.get("dare", "") in ["speed", "dive"]:
		var left := ceili(float(fare.dare_t))
		if fare.dare == "speed":
			var kmh := float(car.call("speed_kmh"))
			return {"text": tr("HUD_DARE_SPEED") % [int(Economy.PAX_STREAMER_DARE_KMH), int(kmh), left],
				"share": kmh / Economy.PAX_STREAMER_DARE_KMH}
		var down := clampf(float(fare.dare_y) - car.global_position.y, 0.0, Economy.PAX_STREAMER_DARE_DIVE)
		return {"text": tr("HUD_DARE_DIVE") % [Plural.n(maxi(int((Economy.PAX_STREAMER_DARE_DIVE - down) / World.FLOOR_HEIGHT), 1), "WORD_FLOORS"), left],
			"share": down / Economy.PAX_STREAMER_DARE_DIVE}
	return {}


## Has the passenger act something out (PaxActing.event).
func _pax_event(what: String) -> void:
	var p: Node3D = car.call("passenger") if car.has_method("passenger") else null
	var act := p.get_node_or_null("Acting") as PaxActing if p else null
	if act:
		act.event(what)


## The passenger fell asleep on board (PaxActing.asleep, e.g. the Worker's "wake me if we crash"): no
## conversation for the rest of the ride.
func _pax_asleep() -> bool:
	var p: Node3D = car.call("passenger") if car.has_method("passenger") else null
	var act := p.get_node_or_null("Acting") as PaxActing if p else null
	return act != null and act.asleep


func _grid_distance(a: Vector3, b: Vector3) -> float:
	return absf(a.x - b.x) + absf(a.z - b.z) + absf(a.y - b.y) * 0.5


func _layer_multiplier(p: Vector3) -> float:
	match World.layer_at(p):
		"Smog":
			return Economy.SMOG_MULTIPLIER
		"Crown":
			return Economy.CROWN_MULTIPLIER
		"Suburbs":
			return Economy.SUBURB_MULTIPLIER
	return 1.0


func _layer_name(y: float) -> String:
	return tr("LAYER_" + World.layer_name(y).to_upper())


# ---------------------------------------------------------------- markers

func _unshaded(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color, alpha)
	m.disable_fog = true
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## The walls' opening for the stop's doorway goes with the door: a house was left with a hole in its wall after the ride
## (owner, 2026-12-29). Also at the start: the shaders keep it through a reload of the scene.
func _close_doorway() -> void:
	_gate = {}
	RenderingServer.global_shader_parameter_set("doorway_pos", Vector3(0, -10000, 0))


## Glowing beam (visible through the smog), a ring where to stop, the landing pad for wall stops,
## and a waiting passenger at pickups.
func _show_marker(stop: Dictionary, color: Color, with_person: bool) -> void:
	if _marker:
		_marker.queue_free()
	_marker = Node3D.new()
	add_child(_marker)
	var pos: Vector3 = stop.pos
	_marker.global_position = pos

	var beam := CylinderMesh.new()
	beam.top_radius = 1.2
	beam.bottom_radius = 1.2
	beam.height = 500.0
	beam.material = _unshaded(color, 0.28)
	var beam_mi := MeshInstance3D.new()
	beam_mi.mesh = beam
	beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.add_child(beam_mi)
	_marker_extras = [beam_mi]

	var ring := TorusMesh.new()
	ring.inner_radius = ARRIVE_RADIUS - 0.6
	ring.outer_radius = ARRIVE_RADIUS
	ring.material = _unshaded(color)
	var ring_mi := MeshInstance3D.new()
	ring_mi.mesh = ring
	ring_mi.position.y = -HOVER + 0.4
	_marker.add_child(ring_mi)
	_marker_extras.append(ring_mi)

	var person_spot := _person_spot(stop) - pos
	match "house" if stop.get("house", false) else stop.kind:
		"wall":
			# Landing pad sticking out of the wall, with a lit edge.
			var n: Vector3 = stop.normal
			var wall: Vector3 = stop.wall
			var pad_centre := wall + n * (PAD_OUT / 2.0) - Vector3(0, HOVER + 0.3, 0)
			var pad_size := Vector3(12.0, 0.6, PAD_OUT)
			var pad_basis := Basis.looking_at(-n)
			var body := StaticBody3D.new()
			body.collision_layer = World.LAYER_WORLD
			var shape := BoxShape3D.new()
			shape.size = pad_size
			var col := CollisionShape3D.new()
			col.shape = shape
			body.add_child(col)
			var pad_mesh := BoxMesh.new()
			pad_mesh.size = pad_size
			pad_mesh.material = Deck.material(Deck.Kind.PAD, Color(0.24, 0.24, 0.27), pad_size, 0.5)
			var pad_mi := MeshInstance3D.new()
			pad_mi.mesh = pad_mesh
			body.add_child(pad_mi)
			var edge := BoxMesh.new()
			edge.size = Vector3(12.0, 0.25, 0.3)
			edge.material = _unshaded(color)
			var edge_mi := MeshInstance3D.new()
			edge_mi.mesh = edge
			edge_mi.position = Vector3(0, 0.4, PAD_OUT / 2.0)
			body.add_child(edge_mi)
			_marker.add_child(body)
			body.global_transform = Transform3D(pad_basis, pad_centre)
		"air":
			var hover_pad := CylinderMesh.new()
			hover_pad.top_radius = 2.2
			hover_pad.bottom_radius = 2.2
			hover_pad.height = 0.3
			hover_pad.material = Deck.material(Deck.Kind.PAD, Color(0.3, 0.3, 0.35), Vector3(4.4, 0.3, 4.4), 0.3, Deck.Stripes.ROUND_PAD)
			var hp := MeshInstance3D.new()
			hp.mesh = hover_pad
			# Its top at the passenger's feet (_person_spot), not its middle (they stood ankle-deep in it).
			hp.position = person_spot - Vector3(0, hover_pad.height / 2.0, 0)
			_marker.add_child(hp)
			for x in [-1.0, 1.0]:   # four hover pads under it: it floats
				for z in [-1.0, 1.0]:
					Models.hover_pad(hp, Vector3(x * 1.15, -hover_pad.height / 2.0 - 0.04, z * 1.15), 0.5)

	# Buildings get a doorway with a sliding door: the passenger comes out of it (or goes in) in the
	# stairs cut-in, so nobody waits outside. Air stops keep a passenger waiting on the pad.
	_close_doorway()
	match stop.kind:
		"wall":
			# The walls' shaders read this: no windows behind a tower's doorway, a real opening in a house's wall.
			var at := (stop.wall as Vector3) - Vector3(0, HOVER, 0)
			RenderingServer.global_shader_parameter_set("doorway_pos", at)
			RenderingServer.global_shader_parameter_set("doorway_out", stop.normal)
			var house: bool = stop.get("house", false)
			if house:   # the house's own front door slides open: the corridor is inside, behind it
				at -= (stop.normal as Vector3) * HOUSE_DOOR_IN
			_gate = _build_gate(at, stop.normal, color, false, house)
		"roof":
			var dir := _roof_dir(stop)
			_gate = _build_gate(pos + person_spot + Vector3((GATE_DEPTH + 0.7) * dir, 0, 0), Vector3(-dir, 0, 0), color, true)
	with_person = with_person and _gate.is_empty()

	if with_person and Models.ENABLED:
		# Clothed character (Quaternius, CC0) waving at the taxi, facing the stop ring.
		var p := Models.person(Models.pick_for(fare.shirt), "Idle" if fare.type == "ANDROID" else "Wave")   # (it just stands there)
		p.position = person_spot
		_marker.add_child(p)
		Soles.keep(p)
		_marker_extras.append(p)
		var to_ring := Vector3(-person_spot.x, 0, -person_spot.z)
		if to_ring.length() > 0.5:
			p.rotation.y = atan2(-to_ring.x, -to_ring.z)   # -Z towards the ring
		if fare.type == "TOURIST":
			Tourist.wait(p)
		if p.has_meta("elder"):   # no young waving: stooped over the stick
			p.add_child(ElderBody.Waiting.new())
	elif with_person:
		var body_mesh := CapsuleMesh.new()
		body_mesh.radius = 0.35
		body_mesh.height = 1.4
		var shirt := StandardMaterial3D.new()
		shirt.albedo_color = fare.shirt
		body_mesh.material = shirt
		var body_mi := MeshInstance3D.new()
		body_mi.mesh = body_mesh
		body_mi.position = person_spot + Vector3(0, 0.85, 0)
		_marker.add_child(body_mi)
		_marker_extras.append(body_mi)
		var head := SphereMesh.new()
		head.radius = 0.2
		head.height = 0.4
		var skin := StandardMaterial3D.new()
		skin.albedo_color = fare.skin
		head.material = skin
		var head_mi := MeshInstance3D.new()
		head_mi.mesh = head
		head_mi.position = person_spot + Vector3(0, 1.8, 0)
		_marker.add_child(head_mi)
		_marker_extras.append(head_mi)


## A doorway at `base` (floor level, on a wall facing `out`) with a lit corridor behind a sliding
## door; `hut` adds a small rooftop access hut around it. Returns what the stairs scene needs:
## {door: Node3D, slide: world offset of the open door, inside: where the passenger stands inside}.
func _build_gate(base: Vector3, out: Vector3, color: Color, hut: bool, house := false) -> Dictionary:
	var gate := Node3D.new()
	_marker.add_child(gate)
	gate.global_transform = Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), base)
	var metal := Deck.material(Deck.Kind.PANELS, Color(0.36, 0.37, 0.4))
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.1, 0.1, 0.12)
	Sonar.apply(dark)
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color(1.0, 0.82, 0.6)
	lit.emission_enabled = true
	lit.emission = Color(1.0, 0.8, 0.55)
	lit.emission_energy_multiplier = 0.8
	if hut:
		var hut_body := StaticBody3D.new()
		hut_body.collision_layer = World.LAYER_WORLD
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.8 * DOOR_K, 3.3 * DOOR_K, 2.4)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(0, 1.65 * DOOR_K, -1.2)
		hut_body.add_child(col)
		gate.add_child(hut_body)
	# Everything seen is built 2.6 m high and 1.8 m wide and shrunk to DOOR_HIGH (not the depth: people walk it).
	var frame := Node3D.new()
	frame.scale = Vector3(DOOR_K, DOOR_K, 1.0)
	gate.add_child(frame)
	gate = frame
	if hut:
		_gate_box(gate, Vector3(2.8, 3.3, 2.4), Vector3(0, 1.65, -1.2), metal)
		_gate_box(gate, Vector3(2.9, 0.08, 2.5), Vector3(0, 3.32, -1.2), _unshaded(color))
	var d := GATE_DEPTH
	_gate_box(gate, Vector3(1.8, 2.6, 0.05), Vector3(0, 1.3, 0.03), lit)            # lit corridor end
	for x in [-0.9, 0.9]:
		_gate_box(gate, Vector3(0.05, 2.6, d), Vector3(x, 1.3, d / 2.0), dark)          # corridor sides
		_gate_box(gate, Vector3(0.22, 2.9, d + 0.1), Vector3(x * 1.12, 1.45, d / 2.0), metal)   # frame posts
	_gate_box(gate, Vector3(1.8, 0.05, d), Vector3(0, 2.6, d / 2.0), dark)
	_gate_box(gate, Vector3(2.46, 0.3, d + 0.1), Vector3(0, 2.75, d / 2.0), metal)  # lintel
	_gate_box(gate, Vector3(1.9, 0.06, 0.03), Vector3(0, 2.75, d + 0.06), _unshaded(color))
	var door := Node3D.new()
	door.position = Vector3(0, 0, d + 0.12)
	gate.add_child(door)
	var leaf: Material = Deck.material(Deck.Kind.SHUTTER, Color(0.4, 0.41, 0.44))
	if house:
		_gate_box(gate, Vector3(1.8, 0.04, d), Vector3(0, -0.01, d / 2.0), dark)   # the floor inside
		var painted := StandardMaterial3D.new()
		painted.albedo_color = SuburbGen.door_color_at(base)
		painted.roughness = 0.85
		Sonar.apply(painted)
		leaf = painted
	_gate_box(door, Vector3(1.86, 2.62, 0.06), Vector3(0, 1.31, 0), leaf)
	_gate_box(door, Vector3(0.06, 1.4, 0.08), Vector3(0.75, 1.3, 0), _unshaded(color))   # handle strip
	_graffiti(gate, door, hut, house, absi(hash(Vector3i(base))))
	var glow := _door_glow(gate)
	# The door slides to the left as you face it from outside (owner).
	return {"door": door, "slide": gate.global_transform.basis.x * -2.05, "inside": gate.global_transform * Vector3(0, 0, 0.1),
		"glow": glow[0], "light": glow[1]}


## Tags on a rooftop hut's sides and back and across its door; on some doors down in the walls too (not on houses).
func _graffiti(gate: Node3D, door: Node3D, hut: bool, house: bool, pick: int) -> void:
	if house or (not hut and pick % 5 > 1):
		return
	var leaf := Deck.graffiti(pick % 16, 1.6)
	leaf.position = Vector3(-0.08, 1.15, 0.045)
	door.add_child(leaf)
	if hut:
		for i in 3:
			var turn := [PI / 2.0, -PI / 2.0, PI][i] as float
			var tag := Deck.graffiti((pick / 16 + i * 5 + 1) % 16, 2.2 if i < 2 else 2.6)
			tag.rotation.y = turn
			tag.position = [Vector3(1.42, 1.6, -1.2), Vector3(-1.42, 1.6, -1.2), Vector3(0, 1.6, -2.42)][i]
			gate.add_child(tag)


const DOOR_HAZE := preload("res://shaders/door_haze.gdshader")
const DOOR_HIGH := 2.0         # m, the opening (owner: no higher than 2 m, the width in proportion: 1.4 m)
const DOOR_K := DOOR_HIGH / 2.6
const HOUSE_DOOR_IN := 1.27    # a house's corridor starts this far inside: the door leaf slides just off the wall
const GATE_DEPTH := 1.3       # metres of glowing corridor behind a building's door (people walk into the haze)
const HAZE_SLICES := 14       # thin haze layers in it: the deeper someone walks, the more of them hide them
## The doorway's corridor full of glowing yellow smog (slices a passenger walks in behind and vanishes
## into, Cutscenes), a warm light on whoever stands in front and a lit patch on the floor out of it.
func _door_glow(gate: Node3D) -> Array:
	for i in HAZE_SLICES:
		var mat := ShaderMaterial.new()
		mat.shader = DOOR_HAZE
		mat.set_shader_parameter("seed", float(i))
		mat.set_shader_parameter("strength", 0.16)
		var quad := QuadMesh.new()
		quad.size = Vector2(1.76, 2.56)
		quad.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, 1.3, lerpf(0.08, GATE_DEPTH - 0.08, float(i) / (HAZE_SLICES - 1)))
		gate.add_child(mi)
	var patch := ShaderMaterial.new()
	patch.shader = DOOR_HAZE
	patch.set_shader_parameter("floor_glow", true)
	patch.set_shader_parameter("strength", 0.7)
	patch.set_shader_parameter("energy", 1.3)
	var floor_quad := QuadMesh.new()
	floor_quad.size = Vector2(2.6, GATE_DEPTH + 2.6)
	floor_quad.material = patch
	patch.set_shader_parameter("size", floor_quad.size)
	patch.set_shader_parameter("z0", 0.05)
	patch.set_shader_parameter("slide", -2.05)
	patch.set_shader_parameter("door_z", GATE_DEPTH + 0.12)
	var fl := MeshInstance3D.new()
	fl.mesh = floor_quad
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fl.rotation.x = -PI / 2.0
	fl.position = Vector3(0, 0.03, 0.05 + floor_quad.size.y / 2.0)
	gate.add_child(fl)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.45)
	light.light_energy = 0.0   # lit as the door opens (Cutscenes)
	light.omni_range = 4.5
	light.position = Vector3(0, 1.6, GATE_DEPTH)
	gate.add_child(light)
	return [patch, light]


func _gate_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)


# ---------------------------------------------------------------- test helper

## Automated check of the whole loop: accept, teleport to the pickup, board, wait, teleport, drop off.
func _run_test(delta: float) -> void:
	_test_timer += delta
	match stage:
		Stage.NONE:
			if not offers.is_empty() and _test_timer > 1.0:
				accept(0)
				_test_timer = 0.0
		Stage.TO_PICKUP:
			_park_at(fare.pickup)
		Stage.ON_BOARD:
			if _test_timer > _test_ride:   # a few seconds of "flying" so patience drains a bit
				_park_at(fare.dropoff)


func _park_at(pos: Vector3) -> void:
	car.global_position = pos
	car.velocity = Vector3.ZERO
