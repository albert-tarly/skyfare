extends Node
## `--test-save[=case,case...]`: saving and leaving in the middle of everything (owner, 2026-12-26). Each case starts a
## career in the test slot, gets into a state (a passenger getting in, a police stop, a tow...), leaves through the pause
## menu's own "save and exit", goes on from the title menu, and compares. Lives under the root: outlives the scene reloads.
## `--test-slot=<20-29>` = a slot file of its own (several runs at once; deleted at the end).
## Prints `[save] ok / FAIL <case>: <what>` and a total.

const LANES := Vector3(35.0, 1300.0, 35.0)
const TYPES := ["EXEC", "VIP", "PARTIER", "SHADY", "TOURIST", "COUPLE", "ELDER", "ANDROID", "STREAMER", "WORKER"]
const CASES := ["offers", "pickup", "called_off", "boarding", "hello", "types", "getting_off", "window_closed", "corner",
	"pull_over", "stop", "stop_pax", "stop_line", "chase", "manhunt", "smog_chase", "arrest", "receipt", "jail", "nap", "wreck", "wreck_chase",
	"empty_tank", "tow", "fuel", "food", "pod", "arriving", "leaving", "room", "repair", "breathe", "restart", "no_twice",
	"fresh_rides", "talks", "floors", "announcers", "bulletins", "cursor"]

static var started := false

var _case := ""
var _ok := 0
var _bad := 0
# The game on now (_find): null on the title screen.
var main: Node
var car: CharacterBody3D
var state: GameState
var fares: Node
var needs: Node
var police: Node
var cut: Node
var home: Node
var menu: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var list := CASES.duplicate()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test-save="):
			list = Array(a.get_slice("=", 1).split(","))
	for c: String in list:
		_case = c
		var from := Time.get_ticks_msec()
		await call("_case_" + c)
		print("[save] -- %s done in %.1f s" % [c, (Time.get_ticks_msec() - from) / 1000.0])
	print("[save] TOTAL %d ok, %d failed" % [_ok, _bad])
	if Career.slot >= 20:
		Career.delete(Career.slot)
	get_tree().quit(1 if _bad > 0 else 0)


# ---------------------------------------------------------------- helpers

func _check(good: bool, what: String) -> void:
	if good:
		_ok += 1
	else:
		_bad += 1
	print("[save] %s %s: %s" % ["ok  " if good else "FAIL", _case, what])


func _same(a: Variant, b: Variant, what: String, within := 0.01) -> void:
	var good: bool = absf(float(a) - float(b)) <= within if a is float or a is int else a == b
	_check(good, what + ("" if good and str(a).length() > 60 else " (%s -> %s)" % [a, b]))


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Waits up to `most` game seconds for `test`.
func _until(test: Callable, most := 40.0) -> bool:
	for i in int(most * 60.0):
		if test.call():
			return true
		await get_tree().physics_frame
	_check(false, "waited %.0f s for nothing" % most)
	return false


func _find() -> void:
	main = get_tree().current_scene
	car = main.get_node_or_null("Car")
	state = main.get_node_or_null("GameState")
	fares = main.get_node_or_null("Fares")
	needs = main.get_node_or_null("Needs")
	police = main.get_node_or_null("Police")
	cut = main.get_node_or_null("Cutscenes")
	home = main.get_node_or_null("Home")
	menu = main.get("_menu")


func _scene(playing: bool) -> void:
	await get_tree().process_frame
	while true:
		await get_tree().physics_frame
		if get_tree().current_scene and get_tree().current_scene.is_node_ready():
			_find()
			if (state != null) == playing:
				return


## A career out in the Lanes (or `at`), no patrols about until a case wants them.
func _start(at := LANES, more := {}) -> void:
	var d := {"version": 2, "name": "Test", "look": 0, "money": 5000.0, "debt": 0.0, "total_minutes": 300.0, "strikes": 0,
		"ratings": [5, 5, 5, 5], "rides": 4, "completed": 4, "ledger": [], "damage": 10.0, "sonar": 90.0, "plate": "TEST 1",
		"needs": {"fuel": 80.0, "fatigue": 20.0, "hunger": 20.0, "rage": 10.0, "strength": "NIGHT_OWL", "flaw": "SHORT_FUSE"},
		"police": {"grace": 900.0}, "where": "car", "pos": [at.x, at.y, at.z], "yaw": -PI / 2.0}
	d.merge(more, true)
	Career.delete(Career.slot)
	Career._write(Career.path(Career.slot), d)
	await _play()


func _play() -> void:
	Career.pending = {}
	Career.look = 0
	Career.menu = false
	get_tree().paused = false
	get_tree().reload_current_scene()
	await _scene(true)
	await _frames(3)


## Save and exit to the menu, then back in: what the game says before and after.
func _again() -> Array:
	var a := _view()
	menu.call("_open_pause")
	await get_tree().process_frame
	await get_tree().process_frame
	menu.call("_exit_to_menu")
	await _scene(false)
	menu.call("_play", Career.slot)
	await _scene(true)
	var b := _view()
	await _frames(3)
	return [a, b]


func _view() -> Dictionary:
	var v := {"money": state.money, "debt": state.debt, "damage": car.get("damage"), "plate": car.get("plate"), "pos": car.global_position,
		"stage": int(fares.get("stage")), "patience": fares.get("patience"), "wait": fares.get("wait_left"), "ratings": state.ratings.size(),
		"fare": (fares.get("fare") as Dictionary).duplicate(true), "offers": [], "pax": car.call("passenger") != null,
		"pax2": (car.get("_passenger_parts") as Array).size() > 1, "marker": fares.get("_marker") != null,
		"heat": police.get("heat"), "fine": police.get("fine"), "warrant": police.get("warrant"), "stopped": police.get("_stopped"),
		"reasons": (police.get("reasons") as Array).duplicate(), "timer": police.get("_timer"), "unseen": police.get("_unseen"), "bust": police.get("_bust"),
		"chasers": 0, "near": INF, "rage": needs.get("rage"), "fuel": needs.get("fuel"), "fatigue": needs.get("fatigue"),
		"hunger": needs.get("hunger"), "inside": home.get("inside"), "looks": []}
	for o: Dictionary in fares.get("offers"):
		v.offers.append([o.name, o.price, o.pickup, o.dropoff, o.type, Models.shirt_looks.get((o.shirt as Color).to_html())])
	if v.stage > 0:
		v.looks = [Models.shirt_looks.get((v.fare.shirt as Color).to_html()), v.fare.look2]
	for c: Dictionary in police.get("_cruisers"):
		if str(c.mode) == "chase":
			v.chasers += 1
			v.near = minf(v.near, (c.node as Node3D).global_position.distance_to(car.global_position))
	return v


func _same_ride(v: Array) -> void:
	var a: Dictionary = v[0]
	var b: Dictionary = v[1]
	_same(a.stage, b.stage, "stage")
	_same(a.looks, b.looks, "who it is")
	_same(a.patience, b.patience, "patience", 1.0)
	_same(a.wait, b.wait, "waiting time", 1.0)
	_same(a.pax, b.pax, "someone on the back seat")
	_same(a.pax2, b.pax2, "a second one")
	_check(b.marker, "the stop is marked")
	var differ: Array[String] = []
	for k: String in a.fare:
		if not k in ["t", "flown", "calm", "asleep", "greeted", "hello"] and str(a.fare[k]) != str(b.fare.get(k)):   # (as text: the last digits of a float don't matter)
			differ.append("%s: %s -> %s" % [k, a.fare[k], b.fare.get(k)])
	_check(differ.is_empty(), "the ride's own numbers %s" % ["; ".join(differ)])


func _order(type := "WORKER") -> bool:
	fares.set("_only_type", type)
	for i in 5:
		fares.call("_make_offers")
		if not (fares.get("offers") as Array).is_empty():
			break
	if (fares.get("offers") as Array).is_empty():
		_check(false, "no offers")
		return false
	fares.call("accept", 0)
	return true


## On board without the stairs.
func _on_board(type := "WORKER") -> void:
	_order(type)
	fares.get("fare")["greeted"] = true
	fares.call("_board")


func _to(point: Vector3) -> void:
	car.global_position = point
	car.velocity = Vector3.ZERO


## A cruiser of theirs `far` m east of the taxi.
func _patrol(far: float) -> void:
	var c: Dictionary = police.get("_cruisers")[0]
	c.mode = "patrol"
	c.speed = 25.0
	c.lane = 0.0
	police.call("_show", c, car.global_position + Vector3(far, 0, 0), Vector3.LEFT)


func _chase(level: int, far := 60.0) -> void:
	_patrol(far)
	police.call("_offend", "POLICE_HIT", Economy.FINE_HIT_COP, level)


func _playing(kind: String) -> bool:
	return cut.get("busy") and str(cut.get("_kind")) == kind


func _banked(d: Array, what: String) -> int:
	return d.filter(func(e: Dictionary) -> bool: return e.k == what).size()


# ---------------------------------------------------------------- rides

func _case_offers() -> void:
	await _start()
	await _until(func() -> bool: return not (fares.get("offers") as Array).is_empty())
	fares.set("offer_timer", 7.0)
	var v := await _again()
	_check((v[0].offers as Array).size() > 0, "there were offers")
	_same(v[0].offers, v[1].offers, "the same offers")
	_check(float(fares.get("offer_timer")) > 5.0, "they stay as long as they would have")


## Bust, wreck, tow: the rides on offer afterwards start near where the taxi is now (owner, 2026-12-28).
func _case_fresh_rides() -> void:
	for how: String in ["bust", "wreck", "tow"]:
		await _start(Vector3(1435.0, 1300.0, 35.0))
		await _until(func() -> bool: return not (fares.get("offers") as Array).is_empty())
		var old: Array = (fares.get("offers") as Array).map(func(o: Dictionary) -> Vector3: return o.pickup)
		fares.set("offer_timer", 1000.0)
		var navi: Node = main.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("navi_on"))[0]
		navi.call("route_to", "home" if how == "bust" else "food")
		_check(navi.call("navi_on"), how + ": a Navi route is on")
		match how:
			"bust": police.call("_impound", 500.0)
			"wreck": needs.call("_replace_car")
			"tow": needs.call("_tow")
		if how == "bust":
			await _until(func() -> bool: return police.get("_receipt") != null)
			state.paused = false
		cut.set("_t", 1000.0)
		await _until(func() -> bool: return not (fares.get("offers") as Array).is_empty())
		_check(not navi.call("navi_on"), how + ": the Navi route is gone")
		var here := car.global_position
		var far := 0.0
		for o: Dictionary in fares.get("offers"):
			far = maxf(far, Vector2(o.pickup.x - here.x, o.pickup.z - here.z).length())
			_check(not old.has(o.pickup), how + ": a new ride")
		_check(far < 600.0, how + ": all near the taxi (%.0f m at most)" % far)


## The Tourist's talk fits the place; the driver's chase lines come once a chase, the smog ones only in the smog.
func _case_talks() -> void:
	await _start()
	_on_board("TOURIST")
	for at: Array in [   # place, facing (0 = the city, 180 = the sea, 90 = along the coast), talks
			[Vector3(35, 1300, 35), 0, ["TALK1", "TALK2"]], [Vector3(35, 700, 35), 180, ["TALK3", "TALK4"]],
			[Vector3(35, 1300, 2400), 180, ["TALK2"]],
			[Vector3(35, 60, 3400), 180, ["TALK5", "TALK6"]], [Vector3(35, 60, 3400), 90, ["TALK5", "TALK6"]],
			[Vector3(35, 60, 3400), 0, ["TALK6"]], [Vector3(35, 60, 4150), 180, ["TALK5", "TALK6"]],
			[Vector3(35, 320, 3400), 180, ["TALK6"]], [Vector3(35, 1140, 3400), 180, []],
			[Vector3(35, 1000, 2700), 0, ["TALK1", "TALK2"]], [Vector3(35, 1140, 3400), 0, ["TALK1", "TALK2"]],
			[Vector3(35, 500, 2700), 0, ["TALK2", "TALK3"]], [Vector3(35, 100, 2720), 0, ["TALK2", "TALK3"]]]:
		car.global_position = at[0]
		car.global_rotation = Vector3(0, deg_to_rad(at[1]), 0)
		_check((fares.call("_talks_here") as Array).is_typed(), "a list the ride can use")
		_same(Array(fares.call("_talks_here")), at[2], "the Tourist at %s facing %d" % [at[0], at[1]])
	for part: String in ["TALK3", "TALK4", "TALK5", "TALK6"]:
		_same((fares.call("_part_lines", part) as Array).size(), 4 if part == "TALK6" else 6, part + ": every line")
	var st: Node = main.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is SelfTalk)[0]
	st.set_process(false)
	var talk: Node = st.get("talk")
	police.set("heat", 2)
	var said := func(unseen: float, kmh: float, smog: bool) -> String:
		talk.call("stop")
		for p: AudioStreamPlayer in Sfx._voice_pool:
			p.stop()
		police.set("_unseen", unseen)
		for i in 12:
			st.call("_chase_lines", kmh, smog)
		return str(st.get("_playing")) if talk.call("busy") else ""
	_same(said.call(0.0, 60.0, false), "", "slow: nothing")
	_same(said.call(3.0, 180.0, false), "", "out of sight but not in the smog: nothing")
	_same(said.call(0.0, 180.0, false), "FLEE", "running")
	_same(said.call(0.0, 180.0, false), "", "once a chase")
	_same(said.call(0.0, 180.0, true), "", "seen in the smog: nothing")
	_same(said.call(3.0, 40.0, true), "HIDE", "hidden in the smog")
	_same(said.call(3.0, 40.0, true), "", "once a chase too")


## Lawns, hedges and bushes in the suburbs: the taxi springs off, no harm done; the road is as hard as ever.
func _case_soft() -> void:
	var cell := Vector2i(roundi(LANES.x / World.BLOCK), roundi((World.SUBURB_Z + 400.0) / World.BLOCK))
	while not World.suburb_cell(cell):
		cell.y += 1
	var p: Dictionary = SuburbGen.plots(cell)[0]
	var mid: Vector3 = p.centre
	var side: Vector3 = p.right
	var back: Vector3 = mid - (p.front as Vector3) * (float(p.hf) - 0.4)
	await _start(mid + Vector3.UP * 60.0)
	var got := {"soft": 0, "green": 0, "hard": 0}
	car.connect("brushed", func(_s: float, green: bool) -> void: got["green" if green else "soft"] += 1)
	car.connect("crashed", func(_s: float) -> void: got.hard += 1)
	var road := Vector3(cell.x * World.BLOCK + World.BLOCK / 2.0 - 2.0, 0.0, cell.y * World.BLOCK)
	var lawn := Vector3.INF
	for k in 400:   # (an open piece of lawn: nothing above it, no paving)
		var q := mid + side * (float(p.hr) - 3.5) * sin(k * 1.7) + (p.front as Vector3) * (float(p.hf) - 3.5) * cos(k * 2.9)
		await _frames(1) if k % 40 == 0 else null
		var hit := car.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 30.0, q, World.LAYER_WORLD))
		if not hit.is_empty() and (hit.position as Vector3).y < 0.5 and not SuburbGen.paved(hit.position):
			lawn = hit.position
			break
	_check(lawn != Vector3.INF, "an open lawn found")
	for what: Array in [["the lawn", lawn, "soft"], ["the hedge", back, "green"], ["the road", road, "hard"]]:
		car.call("place", Transform3D(Basis(Vector3.UP, atan2(side.x, side.z) + PI / 2.0), (what[1] as Vector3) + Vector3.UP * 9.0))
		car.set("damage", 0.0)
		car.set("_since_hit", INF)
		for k: String in got:
			got[k] = 0
		await _frames(2)
		var rose := 0.0
		var heard := {}
		for i in 60:
			if int(got.soft) + int(got.green) + int(got.hard) == 0:
				car.velocity = Vector3.DOWN * 22.0
			rose = maxf(rose, car.velocity.y)
			await get_tree().physics_frame
			for q: AudioStreamPlayer in Sfx.find_children("*", "AudioStreamPlayer", true, false):
				if q.playing and q.stream and q.stream.resource_path.get_file().begins_with("soft_"):
					heard[q.stream.resource_path.get_file()] = true
		print("[soft] %s: %s, rose %.1f m/s, damage %.1f" % [what[0], got, rose, car.get("damage")])
		_check(int(got[what[2]]) > 0, "%s: what it was" % what[0])
		_same(float(car.get("damage")) > 0.0, what[2] == "hard", "%s: damage only from the road" % what[0])
		_check(rose > 1.0, "%s: springs up" % what[0])
		if what[2] != "soft" or heard.size() < 2:   # (a hedge may be brushed next to the lawn)
			_check({"soft": "soft_lawn.mp3", "green": "soft_bush.mp3"}.get(what[2], "") in heard or what[2] == "hard", "%s: its sound (%s)" % [what[0], heard.keys()])


## A pool: in with a splash, no harm done, back out by itself; then the lawn holds the taxi again.
func _case_pool() -> void:
	var at := Vector3.INF
	var cell := Vector2i(roundi(LANES.x / World.BLOCK), roundi((World.SUBURB_Z + 400.0) / World.BLOCK))
	for k in 20:
		for x in range(-28, 29):
			for z in range(-28, 29):
				var q := Vector3((cell.x + k) * World.BLOCK + x, 0.0, cell.y * World.BLOCK + z)
				if at == Vector3.INF and SuburbGen.pool_at(q, 2.0) > 0.0:
					at = q
	_check(at != Vector3.INF, "a pool found")
	await _start(at + Vector3.UP * 40.0)
	car.set("damage", 0.0)
	var got := {"splash": 0, "hit": 0, "lawn": 0}
	car.connect("splashed", func(_s: float) -> void: got.splash += 1)
	car.connect("crashed", func(_s: float) -> void: got.hit += 1)
	car.connect("brushed", func(_s: float, _g: bool) -> void: got.lawn += 1)
	car.call("place", Transform3D(Basis(), at + Vector3.UP * 9.0))
	var low := INF
	var out := 0.0
	for i in 150:
		if got.splash == 0:
			car.velocity = Vector3.DOWN * 22.0
		await get_tree().physics_frame
		low = minf(low, car.global_position.y)
		if got.splash > 0:
			out = maxf(out, car.global_position.y)
	print("[pool] %s, lowest %.2f, back up to %.2f, damage %.1f" % [got, low, out, car.get("damage")])
	_check(got.splash >= 1 and got.hit == 0, "splash, no crash")
	_check(low < 1.0 and out > 1.9, "in and out again")
	_same(float(car.get("damage")), 0.0, "no damage")
	car.call("place", Transform3D(Basis(), at + Vector3.UP * 20.0))
	await _frames(20)
	_same([car.get("_pool_on"), (car.get("_pool_lawns") as Array).size() > 0], [true, true] if SuburbGen.pool_at(car.global_position) > 0.0 and car.global_position.y < 5.0 else [car.get("_pool_on"), car.get("_pool_on")], "the lawn's state")
	car.call("place", Transform3D(Basis(), at + Vector3(40, 30, 0)))
	await _frames(10)
	_same([car.get("_pool_on"), car.get_collision_exceptions().filter(func(n: Node) -> bool: return n.is_in_group("lawn")).size()], [false, 0], "away from it: the lawn is solid again")


## What the driver says after a bang: "Sorry, wall." to walls only, its own lines to other cars.
func _case_bumps() -> void:
	await _start()
	var st: Node = main.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is SelfTalk)[0]
	var talk: Node = st.get("talk")
	for what: Array in [["a car", World.LAYER_TRAFFIC, "BUMP", false], ["a wall", World.LAYER_WORLD, "SCRAPE", true]]:
		var body := AnimatableBody3D.new()
		body.collision_layer = what[1]
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = Vector3(4, 8, 8)
		body.add_child(shape)
		main.add_child(body)
		var hits := [0]
		var count := func(_s: float) -> void: hits[0] += 1
		car.connect("crashed", count)
		body.global_position = car.global_position + Vector3.RIGHT * 9.0
		car.velocity = Vector3.RIGHT * 25.0
		await _until(func() -> bool: return hits[0] > 0, 5.0)
		_same(car.get("hit_vehicle"), what[2] == "BUMP", "%s: another car?" % what[0])
		_same(car.get("hit_wall"), what[3], "%s: a wall?" % what[0])
		body.queue_free()
		car.disconnect("crashed", count)
		car.velocity = Vector3.ZERO
		await _until(func() -> bool: return str(st.get("_playing")) == what[2] and talk.call("busy"), 8.0)
		_same(st.get("_playing"), what[2], "%s: whose lines" % what[0])
		talk.call("stop")
		await _frames(30)
		st.set("_scrape_said", -1e9)
	car.set("hit_wall", false)   # (a roof)
	var walls := 0
	for i in 60:
		talk.call("stop")
		st.set("_playing", "")
		if st.call("_moment", "SCRAPE", true) and int((st.get("_last") as Dictionary).SCRAPE) == 3:
			walls += 1
	_same(walls, 0, "a roof is never called a wall")
	talk.call("stop")


## Pads on the towers' walls lie level with a floor slab.
func _case_floors() -> void:
	await _start()
	var off := 0.0
	var n := 0
	for x in range(-12, 13):
		for z in range(-12, 13):
			var stop: Dictionary = fares.call("_wall_stop", Vector2i(x, z))
			if not stop.is_empty():
				var y := (float(stop.pos.y) - 2.5) / World.FLOOR_HEIGHT
				off = maxf(off, absf(y - roundf(y)))
				n += 1
			var st := Stations.at(x, z)
			if not st.is_empty() and st.kind == "wall":
				var sy := float(st.pos.y) / World.FLOOR_HEIGHT
				off = maxf(off, absf(sy - roundf(sy)))
				n += 1
	_check(n > 100 and off < 0.01, "%d pads on the floor lines (off by %.3f floors at most)" % [n, off])


func _case_pickup() -> void:
	await _start()
	_order()
	await _frames(60)
	_same_ride(await _again())
	_check((fares.get("offers") as Array).is_empty(), "no new offers")
	var zones: Array = (main.get("_state") as GameState).fares.get("city").get("keep_clear")
	_same(zones.size(), 5, "the stops are kept clear")   # (two stops + the three in front of the garages: main.gd runway)


func _case_called_off() -> void:
	await _start()
	_order()
	await _frames(5)
	fares.call("_call_off")
	var v := await _again()
	_same(v[0].money, v[1].money, "the fee stays charged")
	_same(v[1].stage, 0, "no ride")


func _case_boarding() -> void:
	await _start()
	_order()
	_to(fares.get("fare").pickup)
	await _until(func() -> bool: return _playing("stairs") and float(cut.get("_t")) > 3.0)
	_same_ride(await _again())
	await _until(func() -> bool: return _playing("stairs"), 3.0)
	_check(_playing("stairs"), "they get in again")
	await _until(func() -> bool: return int(fares.get("stage")) == 2, 60.0)
	_check(car.call("passenger") != null, "and are on board")


func _case_hello() -> void:
	await _start()
	_order()
	_to(fares.get("fare").pickup)
	await _until(func() -> bool: return bool(fares.call("in_cab_scene")), 60.0)
	fares.get("fare")["greeted"] = false
	_same_ride(await _again())
	await _until(func() -> bool: return bool(fares.get("fare").get("greeted", false)), 3.0)
	_check(str((fares.get("talk") as RideTalk).kind) == "board", "they say hello after all")


func _case_types() -> void:
	for type: String in TYPES:
		_case = "types " + type
		await _start()
		_on_board(type)
		var f: Dictionary = fares.get("fare")
		f.talked = true
		f.bumps = 2
		f.hard = 1
		f["fined"] = 1
		f.sick = type == "PARTIER"
		if type == "SHADY":
			f.tail = "on"
			f.tail_t = 2.0
			f.shady_seen = true
		if type == "STREAMER":
			f.dare = "dive"
			f.dare_t = 20.0
			f.dare_y = car.global_position.y
		if type == "WORKER":
			((car.call("passenger") as Node3D).get_node("Acting") as PaxActing).asleep = true
		fares.set("patience", 62.0)
		var v := await _again()
		if type == "STREAMER":   # (the clock of the dare ran on for a frame)
			_same(v[0].fare.dare_t, v[1].fare.dare_t, "time for the dare", 0.2)
			v[1].fare.dare_t = v[0].fare.dare_t
		if type == "SHADY":
			_same(v[0].fare.tail_t, v[1].fare.tail_t, "the tail", 0.2)
			v[1].fare.tail_t = v[0].fare.tail_t
		_same_ride(v)
		if type == "WORKER":
			_check(bool(fares.call("_pax_asleep")), "still asleep")
		await _frames(60)


func _case_getting_off() -> void:
	await _start()
	_on_board("PARTIER")
	fares.get("fare").reroute = false
	_to(fares.get("fare").dropoff)
	await _until(func() -> bool: return _playing("stairs") and float(cut.get("_t")) > 2.0)
	var due: Dictionary = fares.get("fare").settle.duplicate()
	_same_ride(await _again())
	var had := state.money
	await _until(func() -> bool: return int(fares.get("stage")) == 0, 90.0)
	_same(state.money - had, float(due.pay) + float(due.tip), "paid once, what was settled")
	_same(state.ratings.size(), 5, "one rating")


func _case_window_closed() -> void:
	await _start()
	_on_board("EXEC")
	var a := _view()
	state.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	await _play()
	_same_ride([a, _view()])


## No mouse cursor in the game, only on the menu's screens. In a window (not --headless) the real cursor is asked too.
func _case_cursor() -> void:
	await _start()
	await _cursor_is(true, "driving")
	menu.call("_open_pause")
	await _cursor_is(false, "the pause menu")
	menu.call("_resume")
	await _cursor_is(true, "driving on")
	menu.call("ask_skip", "board")
	await _cursor_is(false, "skip such scenes?")
	(menu.get("_back") as Callable).call()
	await _cursor_is(true, "the answer given")
	_on_board("EXEC")
	await _cursor_is(true, "with a passenger")
	menu.call("_open_pause")
	await get_tree().process_frame
	menu.call("_exit_to_menu")
	await _scene(false)
	await _cursor_is(false, "the title")
	menu.call("_play", Career.slot)
	await _scene(true)
	await _cursor_is(true, "a career loaded")
	state.end_career("The end", "A test")
	await _cursor_is(false, "the end screen")


func _cursor_is(gone: bool, where: String) -> void:
	for i in 3:
		await get_tree().process_frame
	_same(menu.get("cursor_hidden"), gone, where)
	if DisplayServer.get_name() != "headless":
		_same(Input.mouse_mode == Input.MOUSE_MODE_HIDDEN, gone, where + ", the real cursor")


func _case_corner() -> void:
	await _start()
	car.set("_target_yaw", -PI / 2.0 + PI / 4.0)
	await _frames(4)
	await _again()
	_same(wrapf(float(car.rotation.y), -PI, PI), -PI / 4.0, "faces where it was turning to", 0.01)


# ---------------------------------------------------------------- police

func _case_pull_over() -> void:
	await _start()
	_patrol(200.0)
	police.call("_offend", "POLICE_SPEEDING", Economy.FINE_SPEEDING)
	car.velocity = Vector3(-50, 0, 0)
	await _frames(20)
	var v := await _again()
	_same(v[0].heat, v[1].heat, "heat")
	_same(v[0].fine, v[1].fine, "fine")
	_same(v[0].reasons, v[1].reasons, "what for")
	_same(v[0].timer, v[1].timer, "seconds to pull over", 0.5)
	_same(v[0].chasers, v[1].chasers, "their cars")
	_same(v[0].near, v[1].near, "how near", 10.0)


func _stop_open(pax: bool) -> void:
	await _start()
	if pax:
		_on_board("SHADY")
	_patrol(15.0)
	police.call("_offend", "POLICE_SPEEDING", Economy.FINE_SPEEDING)
	await _until(func() -> bool: return bool(police.get("_stopped")))
	var v := await _again()
	_check(bool(police.get("_stopped")) and state.paused, "the choice is on the screen again")
	_same(v[0].fine, police.get("fine"), "fine")
	_same(v[0].rage, needs.get("rage"), "no angrier for it", 0.5)
	_same(v[0].patience, fares.get("patience"), "nor the passenger", 0.5)
	if pax:
		_same_ride(v)
	var had := state.money
	var owed := float(police.get("fine"))
	police.call("_choose", 0)
	_same(had - state.money, owed, "paying works")
	_same(police.get("heat"), 0, "and ends it")
	_check(not state.paused, "the game goes on")


func _case_stop() -> void:
	await _stop_open(false)


func _case_stop_pax() -> void:
	await _stop_open(true)


## The passenger's word on the police over the choice, when they are there at once; choosing doesn't cut it.
func _case_stop_line() -> void:
	for type: String in ["SHADY", "EXEC", "COUPLE"]:   # (when the Shady one says which: _case_tail)
		await _start()
		_on_board(type)
		police.call("_offend", "POLICE_SPEEDING", Economy.FINE_SPEEDING)
		police.call("_open_stop")
		var said := func() -> String: return str(RideTalk.now.get("key", ""))
		await _until(func() -> bool: return "POLICE" in str(said.call()), 12.0)
		_check(type + "_POLICE" in str(said.call()) and not "SHADY_POLICE_2" in str(said.call()), "says it over the choice: " + str(said.call()))
		_check(bool(police.get("_stopped")), "the choice still up")
		police.call("_choose", 0)
		await _frames(5)
		_check("POLICE" in str(said.call()), "goes on after it")


## "I told you to lose the tail!" only after the Shady Client has said "Lose it." on this ride, and while it is there.
func _case_tail() -> void:
	await _start()
	_on_board("SHADY")
	var fare: Dictionary = fares.get("fare")
	var talk: Node = fares.get("talk")
	var lines := func(stopped: bool) -> Array:
		fares.set("_pulled_over", stopped)
		var out: Array = fares.call("_true_beats", "POLICE").map(func(b: Array) -> int: return int(str(b[0]).right(1)))
		fares.set("_pulled_over", false)
		return out
	fare.tail = "on"
	_same(lines.call(false), [2], "never asked, flying")
	_same(lines.call(true), [3], "never asked, stopped")
	fare.t = Economy.PAX_TALK_AFTER
	for i in 40:   # until it's the talk about the grey car
		talk.call("stop")
		talk.set("_quiet", 0.0)
		fare.talked = false
		await _until(func() -> bool: return fare.talked, 20.0)
		if str(RideTalk.now.get("key", "")).begins_with("PAX_SHADY_TALK1"):
			break
	_check(not fare.get("told_tail", false), "not asked yet as the talk begins")
	await _until(func() -> bool: return RideTalk.now.get("key", "") == "PAX_SHADY_TALK1_5", 40.0)
	_check(fare.get("told_tail", false), "asked out loud")
	_same(lines.call(false), [1], "asked, flying")
	_same(lines.call(true), [1], "asked, stopped")
	fare.tail = "lost"
	_same(lines.call(false), [2], "the tail is lost already, flying")
	_same(lines.call(true), [3], "the tail is lost already, stopped")


## Never the same type twice in a row, after loading either.
func _case_no_twice() -> void:
	await _start()
	_on_board("EXEC")
	fares.set("_only_type", "")
	fares.call("_finish")
	_same(fares.get("last_type"), "EXEC", "who it was")
	await _again()
	_same(fares.get("last_type"), "EXEC", "kept in the save")
	var rng := RandomNumberGenerator.new()
	var got := {}
	for but: String in TYPES:
		for i in 2000:
			var t := Passengers.pick(rng, i % 2 == 0, 23.0 if i % 3 == 0 else 12.0, but)
			got[t] = true
			if t == but:
				_check(false, but + " twice in a row")
				return
	_same(got.size(), TYPES.size(), "everyone else still comes")


func _chase_kept(level: int) -> void:
	await _start()
	_on_board("EXEC")
	_chase(level)
	car.velocity = Vector3(-60, 0, 0)
	await _frames(30)
	var v := await _again()
	_same(v[0].heat, v[1].heat, "heat")
	_same(v[0].fine, v[1].fine, "fine")
	_same(v[0].chasers, v[1].chasers, "their cars")
	_same(v[0].near, v[1].near, "how near", 10.0)
	_same_ride(v)
	await _frames(100)
	_same(police.get("heat"), level, "not caught before you can move")
	await _until(func() -> bool: return police.get("heat") != level, 40.0)
	_check(not (police.get("_verdict") as Dictionary).is_empty(), "standing still they do catch you")


func _case_chase() -> void:
	await _chase_kept(2)


func _case_manhunt() -> void:
	await _chase_kept(3)


func _case_smog_chase() -> void:
	await _start()
	_chase(2, 200.0)
	_to(Vector3(35.0, 700.0, 105.0))
	police.set("_unseen", 14.0)
	await _frames(20)
	var v := await _again()
	_same(v[0].heat, v[1].heat, "heat")
	_same(v[0].unseen, v[1].unseen, "how long out of sight", 0.5)
	await _until(func() -> bool: return police.get("heat") == 0, 15.0)
	_same(police.get("warrant"), v[0].fine, "lost them: a warrant for the fine")
	var w := await _again()
	_same(w[0].warrant, w[1].warrant, "the warrant is kept")
	_same(w[1].heat, 0, "nobody after you")


func _arrested(level: int) -> float:
	await _start(LANES, {"police": {"grace": 900.0, "warrant": 100.0}})
	_on_board("EXEC")
	_chase(level, 20.0)
	await _frames(5)
	var owed := float(police.get("fine")) + 100.0
	police.call("_busted")
	await _frames(60)
	_check(_playing("custom"), "the arrest is on")
	return owed


func _case_arrest() -> void:
	var owed := await _arrested(2)
	var v := await _again()
	await _frames(5)
	_same(v[0].money - state.money, owed + Economy.IMPOUND_FEE, "fines and the impound", 0.01)
	_same(police.get("warrant"), 0.0, "nothing owed after that")
	_same(fares.get("stage"), 0, "the passenger is gone")
	_same(state.ratings.size(), 5, "with their one star")
	_check(police.get("_receipt") != null, "the receipt is shown")
	_same(World.floor_at(car.global_position.y), World.LEASE_FLOOR, "at the depot", 1.0)


func _case_receipt() -> void:
	await _arrested(2)
	cut.set("_t", 1000.0)
	await _until(func() -> bool: return police.get("_receipt") != null, 60.0)
	var v := await _again()
	_same(v[0].money, v[1].money, "not charged twice")
	_same(v[0].ratings, v[1].ratings, "not rated twice")
	_check(_playing("leave"), "the car leaves the depot")
	await _until(func() -> bool: return not cut.get("busy"), 20.0)
	_check(not state.paused and not car.get("scripted"), "and is yours again")


func _case_jail() -> void:
	await _arrested(3)
	await _again()
	await _frames(5)
	_check(state.over, "still jailed")
	_check(bool(Career.summary(Career.slot).get("over", false)), "the career is over in its slot")


func _case_nap() -> void:
	await _start()
	needs.set("fatigue", 60.0)
	needs.call("nap", 1.0)
	await _until(func() -> bool: return bool(police.get("_waking")))
	var v := await _again()
	_check(bool(police.get("_stopped")), "the stop opens")
	_same(police.get("fine"), Economy.FINE_NAP, "the nap's fine")
	_same(v[0].fatigue, v[1].fatigue, "rested once", 0.5)
	for f: Array in [[97.0, 0.0, "exhausted, wobbling about"], [75.0, 60.0, "in full flight"], [75.0, 0.0, "hanging still"]]:
		await _start(LANES, {"police": {"grace": 9000.0}})
		var tired := float(f[0])
		needs.set("fatigue", tired)
		car.velocity = Vector3(0.0, 0.0, -float(f[1]))
		await _frames(1 if float(f[1]) > 0.0 else 150)
		var fast := float(car.call("speed_kmh"))
		Input.action_press("sleep")
		await _frames(3)
		Input.action_release("sleep")
		await _until(func() -> bool: return float(needs.get("fatigue")) < tired * 0.6, 12.0)
		_check(float(needs.get("fatigue")) < tired * 0.6, "Z at %d km/h, %s: a nap" % [fast, f[2]])
	await _start(LANES, {"police": {"grace": 9000.0}})
	var notes: Array = []   # game seconds of each "nodding off"
	var clock := [0.0, 0, 0.0]   # time, flashes, the blink before
	state.message.connect(func(text: String, _l: String, _i: String, _a: String) -> void:
		if text == tr("MSG_NODDING"):
			notes.append(clock[0]))
	for i in 60 * 45:
		needs.set("fatigue", 95.0)
		await get_tree().physics_frame
		clock[0] += 1.0 / 60.0
		var b := float(needs.get("_blink"))
		clock[1] += int(b > float(clock[2]))
		clock[2] = b
	var apart: bool = notes.size() < 2 or float(notes[1]) - float(notes[0]) >= 29.9
	_check(int(clock[1]) > notes.size() and notes.size() == 2 and apart, "%d flashes, nodding off told at %s s" % [clock[1], notes])
	await _start(LANES, {})
	car.velocity = Vector3(0.0, 0.0, -60.0)
	Input.action_press("sleep")
	await _frames(3)
	Input.action_release("sleep")
	_check(bool(car.get("settling")), "stopping for it")
	Input.action_press("throttle")
	await _frames(3)
	Input.action_release("throttle")
	_check(not bool(car.get("settling")), "W: flies on instead")


# ---------------------------------------------------------------- the car

func _case_wreck() -> void:
	await _start()
	_on_board("EXEC")
	car.set("damage", 100.0)
	await _until(func() -> bool: return _playing("crash") and float(cut.get("_t")) > 1.0)
	var v := await _again()
	await _frames(5)
	_same(state.debt, float(Economy.TOTALLED_DEBT + Economy.PAX_FINE_WRECK), "the debt, once")
	_check(str(v[0].plate) != str(car.get("plate")), "a new car")
	_same(car.get("damage"), 0.0, "without a scratch")
	_same(fares.get("stage"), 0, "the passenger is gone")
	_same(state.ratings.size(), 5, "with their one star")
	_same(World.floor_at(car.global_position.y), World.LEASE_FLOOR, "at the depot", 1.0)
	await _again()
	_same(state.debt, float(Economy.TOTALLED_DEBT + Economy.PAX_FINE_WRECK), "and once more: no more debt")


func _case_wreck_chase() -> void:
	await _start()
	_chase(2)
	await _frames(5)
	var owed := float(police.get("fine"))
	car.set("damage", 100.0)
	await _until(func() -> bool: return _playing("crash") and float(cut.get("_t")) > 1.0)
	var v := await _again()
	await _until(func() -> bool: return police.get("heat") == 0, 30.0)
	_same(v[0].money - state.money, owed, "the fines are due", 1.0)


func _case_empty_tank() -> void:
	await _start()
	_on_board("EXEC")
	needs.set("fuel", 0.0)
	await _frames(20)
	var v := await _again()
	_same(needs.get("fuel"), 0.0, "still empty")
	_same_ride(v)


func _case_tow() -> void:
	await _start()
	_on_board("EXEC")
	needs.set("fuel", 0.0)
	needs.call("_tow")
	var v := await _again()
	_same(v[1].money, 5000.0 - Economy.TOW_FEE, "the tow, once", 5.0)
	_same(v[1].stage, 0, "the ride is over")
	_same(v[0].pos, v[1].pos, "the car is where they left it") if (v[0].pos as Vector3).distance_to(v[1].pos) == 0.0 else \
		_check((v[0].pos as Vector3).distance_to(v[1].pos) < 3.0, "the car is where they left it")


## At a station of this kind, in the middle of using it.
func _served(type: int) -> Dictionary:
	await _start(LANES, {"needs": {"fuel": 40.0, "fatigue": 80.0, "hunger": 60.0, "rage": 10.0, "strength": "NIGHT_OWL", "flaw": "SHORT_FUSE"}})
	var st: Dictionary = Stations.nearby(type, LANES, 1)[0]
	car.call("place", Stations.landing_xf(st))
	await _until(func() -> bool: return _playing("dock"))
	await _until(func() -> bool:
		cut.call("dock_choose", true)
		return int(cut.get("_dock_choice")) >= 0)
	await _frames(60)
	return st


func _case_fuel() -> void:
	await _served(Stations.Type.FUEL)
	var v := await _again()
	_same(v[0].money, v[1].money, "paid once")
	_same(v[1].fuel, Economy.FUEL_TANK, "a full tank", 1.0)


func _case_food() -> void:
	await _served(Stations.Type.FOOD)
	var v := await _again()
	_same(v[0].money, v[1].money, "paid once")
	_check(float(v[1].hunger) < 1.0, "fed")


func _case_pod() -> void:
	await _served(Stations.Type.POD)
	_check(bool(needs.get("_pod_due")), "paid, not asleep yet")
	var v := await _again()
	_check(float(needs.get("fatigue")) < 1.0, "slept")
	_same(_banked(state.ledger, "BANK_POD"), 1, "paid once")
	_same(v[0].fuel, v[1].fuel, "fuel", 1.0)


# ---------------------------------------------------------------- home

func _case_arriving() -> void:
	await _start()
	cut.call("play_arrive_home", World.garage_xf(World.HOME_PAD_Y, 1.0, false), Callable(home, "enter"))
	await _frames(60)
	await _again()
	await _until(func() -> bool: return bool(home.get("inside")), 3.0)
	_check(bool(home.get("inside")), "home")


func _case_leaving() -> void:
	await _start(LANES, {"where": "home"})
	await _until(func() -> bool: return bool(home.get("inside")) and not cut.get("busy"))
	home.call("_leave")
	await _until(func() -> bool: return _playing("leave") and float(cut.get("_t")) > 1.0)
	await _again()
	_check(not home.get("inside"), "out")
	_check(car.global_position.distance_to(World.garage_xf(World.HOME_PAD_Y, 1.0, true).origin) < 3.0, "in the street in front of the garage")


func _case_room() -> void:
	await _start(LANES, {"where": "home"})
	await _until(func() -> bool: return bool(home.get("inside")) and not cut.get("busy"))
	home.call("_use", "bed")
	await _frames(30)
	var v := await _again()
	_check(bool(v[1].inside) or bool(home.get("inside")) or bool(main.get("_intro")), "still home")
	_same(v[0].money, v[1].money, "nothing paid")
	_check(float(v[1].fatigue) > 5.0, "left before falling asleep: not rested")


## The garage's two repairs, in the room and on the pad.
## The career's counted-up numbers (career_stats.gd), the Stats screen, and a save from before they existed.
func _case_stats() -> void:
	await _start(LANES, {})
	car.emit_signal("hurt", 12.0)
	CareerStats.ride(state.stats, "PARTIER", 120.0, 14.0)
	state.earn(134.0, "BANK_FARE")
	state.charge(75.0, "BANK_REPAIR")
	CareerStats.count(state.stats, "wrecks")
	var before := state.stats.duplicate(true)
	await _again()
	for k: String in before:
		if k != "metres":
			_same(JSON.parse_string(JSON.stringify(before[k])), JSON.parse_string(JSON.stringify(state.stats[k])), "stats: " + k)
	_check(is_equal_approx(float(state.stats.damage), 12.0) and int(state.stats.types.get("PARTIER", 0)) == 1, "counted once")
	menu.call("_open_pause")
	menu.call("_show_live_stats", menu.get("_screen_pause"))
	await _frames(3)
	menu.call("_resume")
	var old := CareerStats.from_save({"rides": 40}, 9)
	_check(int(old.from) == 9 and int(old.rides) == 0 and CareerStats.per_ten(old) < 0.0, "an older career counts from today")


## The scratched glass (glass_carving.gd): this car's stays with it, a new car after a wreck has another.
func _case_glass() -> void:
	await _start(LANES, {"plate": "SMOG DOG"})
	var glass := func() -> Array:
		var g: MeshInstance3D = car.find_children("*", "GlassCarving", true, false)[0]
		return [g.get("car_id"), g.mesh.get_aabb().size.snappedf(0.0001), g.mesh.surface_get_array_len(0)]
	var was: Array = glass.call()
	_same(was[0], "SMOG DOG", "the glass goes by the plate")
	await _again()
	_same(glass.call(), was, "the same glass after loading")
	car.call("new_car")
	_check(str(glass.call()[0]) != "SMOG DOG" and glass.call() != was, "another glass in the new car")
	var bad := 0
	var crowded := 0
	var wide := func(id: int) -> float: return GlassCarving._widest(id)
	for i in 3000:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var plan := GlassMarks.plan(rng, wide)
		crowded += int(plan.size() < 3)
		bad += int(plan.is_empty() or str(plan[0].kind) != "word")
	_check(bad < 30, "a word on nearly every glass (%d of 3000 without)" % bad)
	_check(crowded < 300, "three marks at least on most (%d of 3000 fewer)" % crowded)
	for id in range(1, GlassMarks.WORDS + 1):
		for lang in ["en", "uk", "ru"]:
			var word := str(TranslationServer.get_translation_object(lang).get_message("CAB_CARVING_%d" % id))
			for c in word:
				if GlassMarks.letter(c).is_empty():
					_check(false, "no strokes for %s in %s" % [c, word])


## The radio (radio.gd): off in an older career; the station and the place in the programme are saved; the tip and patience.
func _case_radio() -> void:
	await _start(LANES, {})
	_same(state.radio.on, "", "an older career: off")
	await _start(LANES, {"radio": {"on": "news_of_2090", "t": 5.0}})
	_same(state.radio.on, "", "a station it doesn't know: off")
	var radio: Node = main.get_node("Radio")
	radio.call("nudge", 1)
	radio.call("nudge", 1)
	await _frames(5)
	var f := float(radio.call("frequency"))
	await _again()
	radio = main.get_node("Radio")
	_same([state.radio.on, float(radio.call("frequency")), radio.call("moving")], ["scanner", f, false], "the needle stays where it was left")
	radio.call("tune", "crown")
	await _frames(120)
	var hiss: AudioStreamPlayer = radio.get("_hiss")
	_check(hiss.volume_db < -70.0, "channel 1: no static (%.0f dB)" % hiss.volume_db)
	radio.call("nudge", 1)   # (from 106.6 by hand: off it, then right back on it)
	await _frames(120)
	_check(hiss.playing and hiss.volume_db > -40.0, "beside its frequency: static (%.0f dB)" % hiss.volume_db)
	radio.call("nudge", -1)
	await _frames(120)
	var music: AudioStreamPlayer = radio.get("_music")
	_check(hiss.volume_db < -70.0 and music.playing, "right on %.1f: no static (%.0f dB), music %.1f dB" % [radio.call("frequency"), hiss.volume_db, music.volume_db])
	radio.set("_dip", 1.0)   # (as if somebody had just spoken)
	for mhz: float in [88.6, 88.7, 94.0]:   # (on a far-off station, beside it, between stations)
		radio.set("_dial", mhz)
		await _frames(120)
		var low := 0.0
		var high := -80.0
		for i in 100:   # (10 s)
			await _frames(6)
			low = minf(low, hiss.volume_db)
			high = maxf(high, hiss.volume_db)
		_check(hiss.playing and high - low < 0.1 and is_equal_approx(hiss.pitch_scale, 1.0), "%.1f: the static is steady (%.2f..%.2f dB)" % [mhz, low, high])
	Sfx.apply_volume("master", 0.8)   # (not the player's own settings; nothing is saved)
	Sfx.apply_volume("music", 0.5)
	radio.call("tune", "crown")
	await _frames(5)
	var t := float(state.radio.t)
	await _again()
	_same(state.radio.on, "crown", "still on after loading")
	_check(float(state.radio.t) >= t - 0.1 and float(state.radio.t) < t + 5.0, "goes on where it was (%.1f, %.1f)" % [t, state.radio.t])
	radio = main.get_node("Radio")
	var fares_ := fares
	fares_.set("fare", {"type": "ELDER", "female": false, "t": 100.0, "est": 200.0, "tips": true, "bumps": 0, "price": 50.0})
	_same(fares_.call("_hear_radio", 50.0), 1, "the Old-Timer likes it")
	var rt: RideTalk = main.get_node("RideTalk")
	for i in 900:
		if rt.kind == "radio":
			break
		await _frames(1)
		fares_.call("_hear_radio", 0.0)
	_check(rt.kind == "radio" and str(rt.now.get("key", "")) == "PAX_ELDER_RADIO_CROWN_1" and bool(fares_.get("fare").get("radio_told", false)), "says so, once (%s)" % [rt.now.get("text", "")])
	rt.stop()
	fares_.get("fare").type = "EXEC"
	_same(fares_.call("_hear_radio", 50.0), -1, "the Exec doesn't")
	_same(float(fares_.get("fare").radio), 0.0, "half and half: no change to the tip")
	radio.call("tune", "crown")
	_same([state.radio.on, fares_.call("_hear_radio", 1.0)], ["", 0], "off: no opinion")
	fares_.set("fare", {})
	await _again()
	radio = main.get_node("Radio")
	radio.call("switch")
	_same(state.radio.on, "crown", "key 3 after loading: on again, the same channel")
	radio.call("nudge", 1)
	radio.call("switch")
	_same(state.radio.on, "", "key 3: off")
	radio.call("switch")
	_same(state.radio.on, "scanner", "key 3: back to where the needle was")
	rt = main.get_node("RideTalk")
	radio.set("_cop_next", 0.0)
	var c: Dictionary = (radio.get("police").get("_cruisers") as Array)[0]
	c.mode = "patrol"
	for i in 900:
		(c.node as Node3D).global_position = car.global_position + Vector3(0, 60, 200)
		await _frames(1)
		if float(radio.get("_cop_left")) > 0.0:
			break
	_check(rt.aired == tr(str(radio.get("_cop_key"))) and rt.quiet(), "a patrol near: police on the scanner (%s)" % rt.aired)
	radio.call("switch")
	await _frames(3)
	_same([rt.aired, float(radio.get("_cop_left"))], ["", 0.0], "switched off: they stop")


## MP3 awards: one song at a time for what was earned in fares, a message each, kept with the place where it stopped; the win's song.
func _case_songs() -> void:
	Sfx.apply_volume("master", 0.8)   # (not the player's own settings; nothing is saved)
	Sfx.apply_volume("music", 0.5)
	await _start(LANES, {})
	var radio: Radio = main.get_node("Radio")
	_same(radio.songs(), [], "a new career: no songs")
	state.earn(4900.0, "BANK_FARE")
	state.earn(900.0, "BANK_TIP")
	await _frames(400)
	_same(radio.songs(), [], "$4,900 in fares and $900 in tips: none yet")
	CareerStats.count(state.stats, "wrecks")
	state.earn(1000.0, "BANK_FARE")
	await _frames(400)
	_same(radio.songs(), [], "$5,900 in fares and a car totalled: none yet")
	state.earn(100.0, "BANK_FARE")
	await _until(func() -> bool: return radio.songs().size() == 1, 20.0)
	_same(radio.songs(), Radio.AWARDS.slice(0, 1), "$6,000 and a car totalled: the first song")
	state.earn(5000.0, "BANK_FARE")
	await _until(func() -> bool: return radio.songs().size() == 2, 40.0)
	_same(radio.songs(), Radio.AWARDS.slice(0, 2), "$11,000 and a car totalled: two songs")
	_same(state.inbox.map(func(e: Dictionary) -> String: return e.k), ["SONG", "SONG"], "a message for each")
	_same(state.inbox[0].a, [50000.0, "Rusty Workhorse Taxi"], "what it says")
	radio.tune("mp3")
	await _frames(120)
	var music: AudioStreamPlayer = radio.get("_music")
	_check(music.playing and str(radio.get("_track")) == Radio.AWARDS[0] and radio.signal_now("mp3") == 1.0, "the first one plays (%.1f dB)" % music.volume_db)
	_check((radio.get("_hiss") as AudioStreamPlayer).volume_db < -60.0, "no static")
	radio.skip(1)
	await _frames(120)
	_same(str(radio.get("_track")), Radio.AWARDS[1], "the next one")
	var t := float(state.radio.song_t)
	await _again()
	radio = main.get_node("Radio")
	_same([state.radio.on, radio.song(), radio.songs().size()], ["mp3", Radio.AWARDS[1], 2], "after loading: the same song")
	_check(absf(float(state.radio.song_t) - t) < 5.0, "from where it was (%.1f, %.1f)" % [t, state.radio.song_t])
	state.radio.song_t = Radio._length(Radio.AWARDS[1]) - 0.5
	await _frames(90)
	_same(radio.song(), Radio.AWARDS[0], "at its end: the other one")
	await _frames(400)
	_same(state.inbox.size(), 2, "no song twice")
	needs.set("rage", 50.0)
	radio.tune("crown")
	await _frames(60)
	if ResourceLoader.exists("res://assets/audio/voice/en/ad_crown_1.mp3"):
		radio.host.call("_begin", "AD_CROWN_1")
	var before := float(needs.get("rage"))
	await _frames(180)
	_check(float(needs.get("rage")) > before, "an advert annoys the driver (%.2f to %.2f)" % [before, needs.get("rage")])
	state.earn(Economy.GOAL + state.debt, "BANK_OTHER")
	await _frames(5)
	var menu: Node = main.find_children("WinSong", "AudioStreamPlayer", true, false)[0] if not main.find_children("WinSong", "AudioStreamPlayer", true, false).is_empty() else null
	_check(state.over and menu != null and (menu as AudioStreamPlayer).playing and Radio.win_song(state.look) in radio.songs(), "the goal: its song plays and joins the rest")
	get_tree().paused = false


## The radio's announcers (radio_host.gd): a break comes, its subtitle shows, calm talk waits, a passenger's line goes over it,
## what was heard is saved. Without any take in the project (a build's state before they are passed) it only says so.
func _case_announcers() -> void:
	Sfx.apply_volume("master", 0.8)   # (not the player's own settings; nothing is saved)
	Sfx.apply_volume("music", 0.5)
	await _start(LANES, {"radio": {"on": "crown", "t": 5.0}})
	var host: RadioHost = main.get_node("Radio").get("host")
	if host.call("_pick", "NEWS_CROWN_") == "":
		_check(true, "no takes yet, nothing to test")
		return
	var talk: RideTalk = main.get_node("RideTalk")
	host.set("_next", 0.2)
	host.set("_queue", ["NEWS"])
	for i in 600:
		await _frames(1)
		if host.on_air != "":
			break
	await _frames(20)
	_check(host.on_air.begins_with("NEWS_CROWN_"), "news on the air (%s)" % host.on_air)
	_check(talk.aired == tr(host.on_air) and talk.quiet(), "its subtitle; calm talk waits")
	state.radio.said = []
	host.call("_end", true)
	_same((state.radio.said as Array).size(), 1, "heard")
	var was: Array = state.radio.said.duplicate()
	await _again()
	_same(state.radio.said, was, "still counted as heard after loading")
	host = main.get_node("Radio").get("host")
	host.set("_next", 0.2)
	host.set("_queue", ["AD"])
	for i in 600:
		await _frames(1)
		if host.on_air != "":
			break
	Sfx.voice("self_cruise_1_m")
	await _frames(15)
	_same([bool(host.get("_spoiled")), main.get_node("RideTalk").get("aired")], [true, ""], "the driver talks over it: no subtitle, it doesn't count")
	main.get_node("Radio").call("tune", "")
	await _frames(5)
	_same([host.on_air, state.radio.said], ["", was], "switched off in the middle")
	_check(not main.get_node("RideTalk").get("on_break"), "calm talk is free again")
	main.get_node("Radio").call("tune", "crown")
	await _frames(30)
	host.set("_queue", ["OPEN", "NEWS", "CLOSE"])
	host.set("_next", 0.2)
	var heard: Array = []
	var held := true
	for i in 3600:
		await _frames(1)
		if host.on_air != "" and not host.on_air in heard:
			heard.append(host.on_air)
		elif host.on_air == "" and heard.size() in [1, 2]:
			held = held and (main.get_node("RideTalk") as RideTalk).quiet()
		if heard.size() == 3:
			break
	_check(heard.size() == 3 and str(heard[2]).begins_with("CLOSE_") and held, "a whole bulletin, calm talk waits in its pauses too (%s)" % [heard])
	var rt: RideTalk = main.get_node("RideTalk")
	# Somebody getting in or out: the bulletin runs on; any other scene halts it.
	for type: String in ["board", "cab", "wreck"]:
		while host.on_air == "":
			host.set("_queue", ["NEWS", "NEWS"])
			host.set("_next", 0.1)
			await _frames(20)
		var player: AudioStreamPlayer = host.get("_player")
		var key := host.on_air
		cut.call("play_custom", 60.0, get_viewport().get_camera_3d(), func(_t: float) -> void: pass, Callable(), type)
		await _frames(20)
		_same([state.paused, player.stream_paused, host.on_air, rt.aired == tr(key)], [true, type == "wreck", key, type != "wreck"], "the news during a \"%s\" scene" % type)
		if type == "cab":
			host.call("_end", true)
			host.set("_queue", [])
			host.set("_next", 0.1)
			await _frames(120)
			_same(host.on_air, "", "no new break starts in a scene")
		cut.call("finish_custom")
		await _until(func() -> bool: return not bool(cut.get("busy")), 5.0)
		await _frames(5)
	Sfx.apply_volume("music", 0.1)
	await _frames(3)
	_same([host.on_air != "", rt.on_break], [true, false], "radio at 10 %: it reads on, nobody waits for it")
	Sfx.apply_volume("music", 0.5)
	await _frames(3)
	_check(rt.on_break, "louder again: they wait")
	Sfx.apply_volume("master", 0.0)
	await _frames(3)
	_same([host.on_air, rt.aired, rt.on_break], ["", "", false], "sound off: no announcer, no subtitle")
	Sfx.apply_volume("master", 0.8)


## The order inside the news: the traffic report and the weather only at the end (RadioHost.LAST), in all three languages.
func _case_bulletins() -> void:
	await _start(LANES, {"radio": {"on": "", "t": 5.0}})
	var host: RadioHost = main.get_node("Radio").get("host")
	var was := TranslationServer.get_locale()
	for lang: String in ["en", "uk", "ru"]:
		TranslationServer.set_locale(lang)
		for station: String in ["crown", "palace"]:
			var name_ := "%s, %s: " % [lang, station]
			var all: Array = []
			var forgotten: Array = []
			var n := 1
			while tr("NEWS_%s_%d" % [station.to_upper(), n]) != "NEWS_%s_%d" % [station.to_upper(), n]:
				var key := "NEWS_%s_%d" % [station.to_upper(), n]
				all.append(key)
				for start: String in ["And now", "And finally", "А тепер", "І наостанок", "І насамкінець", "А теперь", "И напоследок", "И наконец"]:
					if tr(key).begins_with(start) and not key in RadioHost.LAST:
						forgotten.append(key)
				n += 1
			_same(forgotten, [], name_ + "every \"and now...\" is in RadioHost.LAST")
			var early: Array = []
			var twice := 0
			var heard := {}
			var closing := 0
			state.radio.said = []
			for i in 400:
				var plan: Array = []
				for b: Array in RadioHost.BREAKS[station]:
					if "NEWS" in b:
						plan = b
				host.set("_queue", plan.duplicate())
				var news: Array = []
				while not (host.get("_queue") as Array).is_empty():
					var key: String = host.call("_next_key", station)
					if key == "":
						continue
					host.set("_last", key)
					(state.radio.said as Array).append(key)
					if key.begins_with("NEWS_"):
						news.append(key)
						heard[key] = true
				for k: String in news.slice(0, -1):
					if k in RadioHost.LAST:
						early.append(k)
				closing += int(news.size() == 2 and news[1] in RadioHost.LAST)
				twice += int(news.size() != 2 or news[0] == news[1])
			_same(early, [], name_ + "400 bulletins, traffic and weather never before other news")
			_same(twice, 0, name_ + "two different pieces in each")
			_same(heard.size(), all.size(), name_ + "every piece still gets on the air")
			_check(closing > 10, name_ + "%d of them end with it" % closing)
	TranslationServer.set_locale(was)


## Permits (permits.gd): an older career, a new one, buying at the depot's counter, what's saved, which rides come.
func _case_permits() -> void:
	await _start(LANES, {"completed": 30})   # (no "gear": from before 0.8.0)
	_same([state.has("smog"), state.has("crown"), state.has("auto")], [true, false, false], "an older career")
	var none := {"smog": false, "crown": false, "auto": false, "auto_on": true, "told": ["blind"]}
	await _start(LANES, {"completed": 5, "gear": none, "sonar": 100.0})
	_same([state.has("smog"), car.get("has_sonar")], [false, false], "no permit, no sonar")
	_check(not state.buy("crown") and not state.buy("auto"), "the others aren't on sale yet")
	_same(state.money, 5000.0, "nothing paid", 5.0)
	var bad := 0
	var seen := 0
	for i in 25:
		fares.call("_make_offers")
		for o: Dictionary in fares.get("offers"):
			seen += 1
			for p: Vector3 in [o.pickup, o.dropoff]:
				bad += int(World.layer_at(p) in ["Smog", "Crown"])
	_check(seen > 40 and bad == 0, "no rides in the smog or the Crown (%d of %d offers)" % [bad, seen])
	var v := await _again()
	_same(state.has("smog"), false, "still none after loading")
	_same(v[0].offers, v[1].offers, "the same offers")
	var depot: Node = main.get_node("Depot")
	_to(Vector3(4.0, World.LEASE_PAD_Y + 1.5, 0.0))
	await _frames(5)
	_check(depot.call("here"), "at the counter")
	var had := state.money
	depot.call("open")
	depot.call("pick", "smog")
	_same(had - state.money, float(Economy.SMOG_PERMIT_PRICE), "paid", 1.0)
	_same([state.has("smog"), car.get("has_sonar")], [true, true], "the sonar is in")
	depot.call("pick", "crown")
	_check(not state.has("crown"), "no Crown Permit after 5 rides")
	v = await _again()   # (left with the counter open)
	_same([state.has("smog"), state.paused, car.get("scripted")], [true, false, false], "saved, and the counter is closed")
	state.completed = Economy.PERMIT_RIDES
	state.money = 9000.0
	_check(state.buy("crown") and state.buy("auto"), "both the others")
	_same(state.money, 9000.0 - Economy.CROWN_PERMIT_PRICE - Economy.AUTO_SONAR_PRICE, "paid for both", 1.0)
	state.set_auto_sonar(false)
	await _again()
	_same([state.has("crown"), state.has("auto"), state.auto_sonar()], [true, true, false], "all saved, switched off too")
	state.gear.smog = false
	_same([Permits.price("smog", 19), Permits.price("smog", 20)], [Economy.SMOG_PERMIT_PRICE, 0], "free after 20 rides")
	state.gear.smog = true
	had = state.money
	_to(Vector3(35.0, World.CROWN_BOTTOM + 40.0, 300.0))
	await _frames(60)
	_same(state.money, had, "no toll with the permit", 0.01)
	state.gear.crown = false
	await _frames(60)
	_check(state.money < had - 0.5, "toll without it")
	state.gear.crown = true
	var smog := 0
	var crown := 0
	_to(LANES)
	for i in 40:
		fares.call("_make_offers")
		for o: Dictionary in fares.get("offers"):
			var l := [World.layer_at(o.pickup), World.layer_at(o.dropoff)]
			smog += int("Smog" in l)
			crown += int("Crown" in l)
	_check(smog > 0 and crown > 0, "smog and Crown rides with the permits (%d, %d)" % [smog, crown])


## The phone's Messages app: permit messages stay, the unread count goes once they were on the screen.
func _case_messages() -> void:
	var none := {"smog": false, "crown": false, "auto": false, "auto_on": true, "told": ["smog", "crown"]}
	await _start(LANES, {"completed": 30, "gear": none})   # (told before there was a Messages app)
	_same(state.inbox.map(func(e: Dictionary) -> String: return e.k), ["PERMIT_SMOG", "PERMIT_CROWN"], "missed ones are waiting")
	await _again()
	_same([state.inbox.size(), state.unread()], [2, 2], "not twice, still unread")
	none = none.duplicate()
	none.told = []
	await _start(LANES, {"completed": 30, "gear": none})
	_same(state.inbox.size(), 0, "nothing yet")
	await _until(func() -> bool: return state.inbox.size() == 2, 20.0)
	_same([state.inbox.size(), state.unread()], [2, 2], "both sent")
	var phone: Node = fares.get_parent().find_children("*", "CanvasLayer", true, false).filter(func(n: Node) -> bool: return n.has_method("_show_app"))[0]
	_same(phone.call("_apps").slice(0, 2), ["farewell", "messages"], "second app")
	phone.call("_show_app", "bank", true)
	await _frames(30)
	_same(state.unread(), 2, "another app: still unread")
	phone.call("_show_app", "messages", true)
	await _frames(30)
	_same([state.unread(), fares.get("keys_taken")], [0, true], "read, and no rides taken by 1-3")
	await _again()
	_same([state.inbox.size(), state.unread()], [2, 0], "kept, read")
	for i in 70:
		state.send("LEASE_NAME", "PERMIT_SMOG")
	_same(state.inbox.size(), GameState.INBOX_SIZE, "no more than that many kept")
	await _start(LANES, {"completed": 30})   # (before 0.8.0: smog free, crown on sale but never told)
	_same(state.inbox.size(), 0, "an older career: none until it's sent")


func _case_repair() -> void:
	await _start(LANES, {"where": "home", "damage": 70.0, "sonar": 50.0})
	await _until(func() -> bool: return bool(home.get("inside")) and not cut.get("busy"))
	var list: Array = home.call("_door_options")
	_same(list.map(func(o: Array) -> String: return o[0]), ["repair_go", "patch_go", "door"], "the ways out")
	_same(home.call("_repair_cost", false), 70.0 * Economy.REPAIR_PER_PERCENT + 50.0 * Economy.SONAR_REPAIR_PER_PERCENT, "everything")
	_same(home.call("_repair_cost", true), 30.0 * Economy.REPAIR_PER_PERCENT, "critical only")
	state.money = 1000.0
	_same(home.call("_door_default"), 1, "the one there's money for comes first")
	var had := state.money
	home.call("_use", "patch_go")
	await _until(func() -> bool: return float(car.get("damage")) < 41.0, 10.0)
	_same(car.get("damage"), 40.0, "damage left")
	_same(car.get("sonar_health"), 50.0, "the sonar as it was")
	_same(had - state.money, 30.0 * Economy.REPAIR_PER_PERCENT, "paid")
	await _until(func() -> bool: return not home.get("inside"), 20.0)
	_check(not home.get("inside"), "and down to the car")
	list = home.call("_door_options")
	_same(list.size(), 2, "nothing critical left to offer")


func _case_breathe() -> void:
	await _start(LANES, {"where": "home", "needs": {"fuel": 80.0, "rage": 90.0, "strength": "NIGHT_OWL", "flaw": "SHORT_FUSE"}})
	await _until(func() -> bool: return bool(home.get("inside")) and not cut.get("busy"))
	home.call("_use", "window")
	await _frames(20)
	_check(cut.get("busy"), "the scene is on")
	await _until(func() -> bool: return not cut.get("busy"), 20.0)
	_same(needs.get("rage"), 36.0, "calmer", 2.0)


## Starting over from the pause menu, the end screen's way and the careers page's (the same call).
func _case_restart() -> void:
	var rules := Rules.all_on()
	rules["police"] = false
	for creative: bool in [false, true]:
		var more := {"look": 23, "name": "Mira", "debt": 700.0, "where": "car"}
		if creative:
			more.merge({"creative": true, "rules": rules, "start_money": 25000.0})
		await _start(LANES, more)
		_on_board("EXEC")
		_chase(2)
		await _frames(5)
		menu.call("_open_pause")
		await _frames(2)
		menu.call("_ask_restart", Career.slot, Callable(menu, "_screen_pause"))
		await _frames(2)
		(menu.get("_ask_yes") as Callable).call()
		await get_tree().process_frame
		await _scene(true)
		await _until(func() -> bool: return bool(home.get("inside")), 10.0)
		_same([state.driver_name, state.look, Career.look], ["Mira", 23, 23], "the same driver")
		_same([needs.get("strength"), needs.get("flaw")], ["NIGHT_OWL", "SHORT_FUSE"], "the same traits")
		_same(state.day(), 1, "day 1")
		_same(state.money, (25000.0 if creative else float(Economy.START_MONEY)) - Economy.LEASE, "the starting money", 30.0)
		_same([state.debt, state.rides, police.get("heat"), police.get("warrant"), fares.get("stage")], [0.0, 0, 0, 0.0, 0], "nothing carried over")
		_same(state.rule("police"), not creative, "the rules")
		_same(state.creative, creative, "the mode")
	Career.pending = {}
