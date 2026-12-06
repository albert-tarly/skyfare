extends Node3D
## Ride-hailing loop: the Hailr app offers rides, you fly to the waiting passenger, slow down in the ring to
## board, fly them to the destination, slow down to drop off, get paid + tip + star rating.
## Passenger patience drains with time and crashes (faster in a damaged car).
##
## Pickup / drop-off spots ("stops"):
## - wall: a landing pad sticking out of a tower wall at that floor (most common)
## - roof: a tower rooftop
## - air: a mid-air connection point in the street (rare)
## Test flag: --test-fare (accepts rides and teleports the taxi, to check the flow automatically).

signal offers_changed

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
var offers_enabled := true          # the tutorial holds offers back until the ride lesson
var paid_rides := 0                 # rides delivered and paid for (the tutorial waits for one)

var needs: Node                     # rage/traits affect patience; rides affect rage
var cutscenes: Node                 # boarding / alighting by the taxi's electric stairs
var police: Node                    # a police chase makes passengers nervous

var _rng := RandomNumberGenerator.new()
var _crown_share := 0.08
var _suburb_share := Economy.SUBURB_OFFER_SHARE   # city offers that go out to the suburbs (1.0 with --test-suburb)
var _marker: Node3D
var _marker_extras: Array[Node3D] = []   # beam, ring, waiting person: hidden during the stairs scene
var _gate: Dictionary = {}               # doorway at a building stop: {door, slide, inside} (Cutscenes)
var _clear_zones: Array[AABB] = []
var _test := false
var _test_timer := 0.0


func _ready() -> void:
	_rng.randomize()
	_test = "--test-fare" in OS.get_cmdline_user_args()
	if "--test-suburb" in OS.get_cmdline_user_args():
		_test = true
		_suburb_share = 1.0   # every city offer goes out to the suburbs
	car.connect("crashed", _on_crashed)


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
		if Input.is_action_just_pressed("fare_%d" % (i + 1)):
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
			if wait_left <= 0.0:
				_cancelled()
			elif _arrived(fare.pickup):
				_stairs_scene(true)
		Stage.ON_BOARD:
			var dmg: float = car.get("damage")
			var mood: float = needs.call("patience_multiplier") if needs else 1.0   # rage, traits
			if police and int(police.get("heat")) >= 2:
				mood *= 1.5   # a police chase on board
			var was := patience
			if state.rule("patience"):
				patience = maxf(0.0, patience - float(fare.patience_rate) * delta * (1.0 + dmg / 100.0) * mood)
			for mark in [50.0, 25.0]:   # the passenger gets fidgety: a nudge from the phone
				if was >= mark and patience < mark:
					Sfx.play("k/question_001", -8.0, 0.9 if mark < 30.0 else 1.0)
			if _arrived(fare.dropoff):
				_stairs_scene(false)


func accept(index: int) -> void:
	if stage != Stage.NONE:
		Sfx.play("k/error_001", -10.0)
		state.say(tr("PHONE_BUSY"))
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
	state.say(tr("MSG_ACCEPTED") % [Economy.money(fare.price),
		StopNames.display_name(fare.pickup_info), StopNames.display_name(fare.dropoff_info)])


func _make_offers() -> void:
	offers.clear()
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
		if _rng.randf() < _suburb_share:
			# A long trip out to the coast: a house somewhere south of roughly the same avenue.
			var south := Vector3(pickup.pos.x, 0, _rng.randf_range(World.SUBURB_Z + 100.0, World.BEACH_Z - 100.0))
			dropoff = _find_house_stop(south, 0, 4)
		else:
			dropoff = _find_stop(pickup.pos, 3, 12)
	if dropoff.is_empty():
		return {}
	var a: Vector3 = pickup.pos
	var b: Vector3 = dropoff.pos
	var trip := _grid_distance(a, b)
	var mult := maxf(_layer_multiplier(a), _layer_multiplier(b))
	var price := roundf((Economy.FARE_BASE + trip * Economy.FARE_PER_METRE) * mult)
	var horiz := absf(a.x - b.x) + absf(a.z - b.z)
	var est := horiz / 32.0 + absf(a.y - b.y) / 40.0 + 12.0
	if World.in_smog(a) or World.in_smog(b):
		est *= 1.3   # the smog is slow going
	return {
		"pickup": a, "dropoff": b, "pickup_info": pickup, "dropoff_info": dropoff,
		"price": price, "trip": trip,
		"patience_rate": 100.0 / (est * 1.7),
		"passenger_rating": snappedf(_rng.randf_range(3.6, 5.0), 0.1),
		"shirt": Color.from_hsv(_rng.randf(), 0.65, 0.85),
		"skin": Color.from_hsv(_rng.randf_range(0.03, 0.1), _rng.randf_range(0.25, 0.6), _rng.randf_range(0.35, 0.95)),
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
		if stop.is_empty() or not _is_clear(stop.pos, 2.0 if stop.kind == "roof" else 4.0):
			continue
		return stop
	return {}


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
	if roll < _crown_share:
		return _rng.randf_range(World.CROWN_BOTTOM + 15.0, World.CITY_TOP - 40.0)
	if roll < _crown_share + 0.3:
		return _rng.randf_range(150.0, World.SMOG_TOP - 40.0)
	return _rng.randf_range(World.TRAFFIC_MIN, World.TRAFFIC_MAX)


func _wall_stop(cell: Vector2i) -> Dictionary:
	if cell == Vector2i.ZERO:
		return {}
	var t := CityGen.tower_spec(cell)
	if t.is_empty():
		return {}
	var y := _random_height()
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
	var pos: Vector3 = stop.pos
	var zone := AABB(pos - Vector3(10, 8, 10), Vector3(20, 16, 20))
	if stop.kind == "wall":
		zone = zone.expand(stop.wall)
	_clear_zones.append(zone)
	var zones: Array[AABB] = city.get("keep_clear")
	zones.append(zone)


## Inside the ring and slow: the cut-in starts at once (there used to be a 1 s "hold still" bar)
## and glides the taxi the rest of the way.
func _arrived(point: Vector3) -> bool:
	var p := car.global_position
	return Vector2(p.x - point.x, p.z - point.z).length() < ARRIVE_RADIUS \
		and absf(p.y - point.y) < ARRIVE_HEIGHT \
		and float(car.call("speed_kmh")) < ARRIVE_MAX_KMH


## Arrived at the pickup (`boarding`) or the drop-off: the stairs cut-in, then the ride goes on.
func _stairs_scene(boarding: bool) -> void:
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


## Where the passenger stands at a stop (feet, world): in front of the doorway (wall, roof) or on
## the hover pad (air).
func _person_spot(stop: Dictionary) -> Vector3:
	var pos: Vector3 = stop.pos
	match stop.kind:
		"wall":
			return (stop.wall as Vector3) + (stop.normal as Vector3) * 1.5 - Vector3(0, HOVER, 0)
		"air":
			return pos + Vector3(ARRIVE_RADIUS + 3.0, -HOVER, 0)
	return pos + Vector3(3.0 * _roof_dir(stop), -HOVER, 0)


## Roof stops: +1 or -1 along x, towards the middle of the roof (where the access hut has room).
func _roof_dir(stop: Dictionary) -> float:
	return -1.0 if (stop.pos as Vector3).x > (stop.get("centre", stop.pos) as Vector3).x else 1.0


func _board() -> void:
	stage = Stage.ON_BOARD
	patience = 100.0
	_test_timer = 0.0
	car.call("set_passenger", true, fare.shirt, fare.skin)
	_show_marker(fare.dropoff_info, Color(0.3, 1.0, 0.45), false)
	state.say(tr("MSG_BOARDED"))


func _complete() -> void:
	var stars := 1
	var pay := 0.0
	var tip := 0.0
	if patience > 0.0:
		stars = clampi(ceili(patience / 20.0), 1, 5)
		pay = float(fare.price)
		paid_rides += 1
		var dmg: float = car.get("damage")
		tip = roundf(pay * Economy.TIP_MAX * clampf((patience - 50.0) / 50.0, 0.0, 1.0) * (1.0 - dmg / 200.0))
		state.say(tr("MSG_PAID") % [Economy.money(pay), Economy.money(tip), stars], "good" if stars >= 3 else "warn")
		Sfx.play("fs/cash", -6.0)
		if tip > 0.0:
			var tw := create_tween()
			tw.tween_interval(0.9)
			tw.tween_callback(Sfx.play.bind("fs/coins", -8.0))
		if stars <= 2:
			Sfx.play("k/error_003", -8.0, 0.8)
	else:
		state.say(tr("MSG_NOT_PAID"), "warn")
		Sfx.play("k/error_003", -4.0, 0.8)
	state.earn(pay, "BANK_FARE")
	state.earn(tip, "BANK_TIP")
	state.add_rating(stars)
	if needs:
		needs.call("on_ride_result", stars, tip)
	_finish()


## Cancels the current ride (towed away, car totalled). A passenger on board rates you 1 star.
func abort_ride() -> void:
	if stage == Stage.NONE:
		return
	if stage == Stage.ON_BOARD:
		state.say(tr("MSG_RIDE_ABORTED"), "warn")
		Sfx.play("k/error_003", -4.0, 0.8)
		state.add_rating(1)
	_finish()


func _cancelled() -> void:
	state.say(tr("MSG_CANCELLED"), "warn")
	Sfx.play("k/error_003", -4.0, 0.8)
	state.add_rating(2)
	_finish()


func _finish() -> void:
	car.call("set_passenger", false)
	stage = Stage.NONE
	fare = {}
	if _marker:
		_marker.queue_free()
		_marker = null
	var zones: Array[AABB] = city.get("keep_clear")
	for z in _clear_zones:
		zones.erase(z)
	_clear_zones.clear()
	offer_timer = 0.0   # new offers right away
	state.save_game()


func _on_crashed(strength: float) -> void:
	if stage == Stage.ON_BOARD:
		patience = maxf(0.0, patience - Economy.CRASH_PATIENCE * (0.4 + strength))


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
			var pad_mat := StandardMaterial3D.new()
			pad_mat.albedo_color = Color(0.22, 0.22, 0.25)
			Sonar.apply(pad_mat)
			pad_mesh.material = pad_mat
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
			hover_pad.material = _unshaded(Color(0.3, 0.3, 0.35))
			var hp := MeshInstance3D.new()
			hp.mesh = hover_pad
			# Its top at the passenger's feet (_person_spot), not its middle (they stood ankle-deep in it).
			hp.position = Vector3(ARRIVE_RADIUS + 3.0, -HOVER - hover_pad.height / 2.0, 0)
			_marker.add_child(hp)

	# Buildings get a doorway with a sliding door: the passenger comes out of it (or goes in) in the
	# stairs cut-in, so nobody waits outside. Air stops keep a passenger waiting on the pad.
	_gate = {}
	match stop.kind:
		"wall":
			_gate = _build_gate((stop.wall as Vector3) - Vector3(0, HOVER, 0), stop.normal, color, false)
		"roof":
			var dir := _roof_dir(stop)
			_gate = _build_gate(pos + person_spot + Vector3(1.3 * dir, 0, 0), Vector3(-dir, 0, 0), color, true)
	with_person = with_person and _gate.is_empty()

	if with_person and Models.ENABLED:
		# Clothed character (Quaternius, CC0) waving at the taxi, facing the stop ring.
		var p := Models.person(Models.pick_for(fare.shirt), "Wave")
		p.position = person_spot
		_marker.add_child(p)
		_marker_extras.append(p)
		var to_ring := Vector3(-person_spot.x, 0, -person_spot.z)
		if to_ring.length() > 0.5:
			p.rotation.y = atan2(-to_ring.x, -to_ring.z)   # -Z towards the ring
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
func _build_gate(base: Vector3, out: Vector3, color: Color, hut: bool) -> Dictionary:
	var gate := Node3D.new()
	_marker.add_child(gate)
	gate.global_transform = Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), base)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.36, 0.37, 0.4)
	metal.metallic = 0.6
	metal.roughness = 0.4
	Sonar.apply(metal)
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
		shape.size = Vector3(2.8, 3.3, 2.4)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(0, 1.65, -1.2)
		hut_body.add_child(col)
		gate.add_child(hut_body)
		_gate_box(gate, shape.size, col.position, metal)
		_gate_box(gate, Vector3(2.9, 0.08, 2.5), Vector3(0, 3.32, -1.2), _unshaded(color))
	_gate_box(gate, Vector3(1.8, 2.6, 0.05), Vector3(0, 1.3, 0.03), lit)            # lit corridor end
	for x in [-0.9, 0.9]:
		_gate_box(gate, Vector3(0.05, 2.6, 0.6), Vector3(x, 1.3, 0.3), dark)          # corridor sides
		_gate_box(gate, Vector3(0.22, 2.9, 0.7), Vector3(x * 1.12, 1.45, 0.3), metal) # frame posts
	_gate_box(gate, Vector3(1.8, 0.05, 0.6), Vector3(0, 2.6, 0.3), dark)
	_gate_box(gate, Vector3(2.46, 0.3, 0.7), Vector3(0, 2.75, 0.3), metal)            # lintel
	_gate_box(gate, Vector3(1.9, 0.06, 0.03), Vector3(0, 2.75, 0.66), _unshaded(color))
	var door := Node3D.new()
	door.position = Vector3(0, 0, 0.72)
	gate.add_child(door)
	_gate_box(door, Vector3(1.86, 2.62, 0.06), Vector3(0, 1.31, 0), metal)
	_gate_box(door, Vector3(0.06, 1.4, 0.08), Vector3(0.75, 1.3, 0), _unshaded(color))   # handle strip
	return {"door": door, "slide": gate.global_transform.basis.x * 2.05, "inside": gate.global_transform * Vector3(0, 0, 0.3)}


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
			if _test_timer > 3.0:   # a few seconds of "flying" so patience drains a bit
				_park_at(fare.dropoff)


func _park_at(pos: Vector3) -> void:
	car.global_position = pos
	car.velocity = Vector3.ZERO
