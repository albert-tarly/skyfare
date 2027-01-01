class_name Stations
extends RefCounted
## Service stations: fuel pumps, food stalls and sleep pods, each on a pad either on a tower's
## rooftop or bolted onto a tower wall (a ledge sticking out into the street), never floating free.
## Pure and thread-safe (CityGen uses it to keep obstacles away from stations).
## Each street intersection (ix, iz), at ((ix + 0.5) * BLOCK, (iz + 0.5) * BLOCK), may own one
## station on one of the four towers round it; whether it has one, of which type, on which tower
## and at what height is derived from its coordinates, so it never changes.

enum Type { FUEL, FOOD, POD }

const PAD_SIZE := 16.0
const LAND_H := 0.98                       # m: the taxi's middle above the pad, standing on it
const ROOF_MARGIN := 1.0                  # the pad must fit this far inside the roof's edges
const WALL_BELOW_ROOF := 12.0             # wall pads stay at least this far under the roof


## Station of an intersection, or {}: {type, pos (top of the pad, centre), yaw (the pad's turn:
## its local +Z points to the back, where the building stands; for wall pads that's the wall),
## kind ("roof" / "wall"), name (sign text, English), name_data (translated text, see
## StopNames.name_text), ix, iz}.
static func at(ix: int, iz: int) -> Dictionary:
	var st := _service(ix, iz)
	if st.is_empty():
		return st
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(ix, iz)) ^ 3131
	# The tower on one of the intersection's corners.
	var ox := rng.randi() % 2
	var oz := rng.randi() % 2
	var cell := Vector2i(ix + ox, iz + oz)
	var t := CityGen.tower_spec(cell)
	if t.is_empty():
		return {}
	var c: Vector3 = t.centre
	var h: float = t.h
	var tier: float = t.tier
	var lo: float = st.lo
	var hi: float = st.hi
	var y := rng.randf_range(lo, hi)
	# Rooftop, if the roof is at a height this kind of station likes and is big enough for the pad.
	var roof := h + tier
	var k := 0.6 if tier > 0.0 else 1.0
	var fits := minf(float(t.w), float(t.d)) * k >= PAD_SIZE + ROOF_MARGIN * 2.0 and roof < World.CEILING - 12.0
	var roof_ok := fits and roof >= lo and roof <= hi + 120.0
	if roof_ok and (rng.randf() < 0.5 or y > h - WALL_BELOW_ROOF):
		st.kind = "roof"
		st.pos = Vector3(c.x, roof + 1.0, c.z)   # the pad slab lies on the roof
		st.yaw = PI / 2.0 * (rng.randi() % 4)
	else:
		y = minf(y, h - WALL_BELOW_ROOF)
		if y < lo:
			return {}   # the tower is too low for this station
		y = World.floor_line(y, true)   # the pad's top level with a floor slab (down: never up into a parked taxi)
		# A ledge on the wall facing the intersection, pushed along it towards the corner.
		var sx := 1.0 if ox == 0 else -1.0       # from the tower towards the intersection
		var sz := 1.0 if oz == 0 else -1.0
		var on_x := rng.randf() < 0.5            # face normal along x (else along z)
		var n := Vector3(sx, 0, 0) if on_x else Vector3(0, 0, sz)
		var tng := Vector3(0, 0, sz) if on_x else Vector3(sx, 0, 0)
		var hn: float = (float(t.w) if on_x else float(t.d)) / 2.0
		var ht: float = (float(t.d) if on_x else float(t.w)) / 2.0
		var along := maxf(0.0, ht - PAD_SIZE / 2.0 - 2.0)
		st.kind = "wall"
		st.pos = c + n * (hn + PAD_SIZE / 2.0) + tng * along + Vector3(0, y, 0)
		st.yaw = atan2(-n.x, -n.z)               # local +Z (the back) towards the wall
	st.erase("lo")
	st.erase("hi")
	return st


## Front of the pad (local -Z) in world space, flat.
static func front_dir(st: Dictionary) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, float(st.yaw))


## Type, name and preferred height band of an intersection's station, or {}.
static func _service(ix: int, iz: int) -> Dictionary:
	if ix >= -1 and ix <= 0 and iz >= -1 and iz <= 0:
		return {}   # keep the area around the home garage clear
	if (iz + 0.5) * World.BLOCK >= World.CITY_EDGE_Z:
		return {}   # none past the city's south edge
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(ix, iz)) ^ 9191
	var r := rng.randf()
	var type: int
	var lo: float
	var hi: float
	var name: String
	var name_data := {}
	# A few more than when they floated at the intersections: some fall through (no tower, too low).
	if r < 0.085:
		type = Type.FUEL
		name = "FUEL"
		if rng.randf() < 0.7:
			lo = World.TRAFFIC_MIN + 20.0
			hi = World.TRAFFIC_MAX - 20.0
		else:
			lo = 300.0
			hi = World.SMOG_TOP - 60.0
	elif r < 0.145:
		type = Type.FOOD
		var food: Array = StopNames.SETS["food"][0]
		var i := rng.randi() % food.size()
		name = food[i]
		name_data = {"set": "food", "i": i}
		if rng.randf() < 0.7:
			lo = 1600.0                                    # "go to the top to eat"
			hi = World.CITY_TOP - 60.0
		else:
			lo = 200.0                                     # cheap smog street food
			hi = World.SMOG_TOP - 60.0
	elif r < 0.185:
		type = Type.POD
		name = "SLEEP PODS"
		lo = 200.0
		hi = World.TRAFFIC_MAX
	else:
		return {}
	return {"type": type, "lo": lo, "hi": hi, "name": name, "name_data": name_data, "ix": ix, "iz": iz}


## Space that must stay free of obstacles around a station: the pad, room above it to land, and
## the air in front of it (wall pads: out in the street).
static func clear_zone(st: Dictionary) -> AABB:
	var p: Vector3 = st.pos
	var zone := AABB(p - Vector3(PAD_SIZE / 2.0 + 2.0, 6.0, PAD_SIZE / 2.0 + 2.0), Vector3(PAD_SIZE + 4.0, 24.0, PAD_SIZE + 4.0))
	return zone.expand(p + front_dir(st) * (PAD_SIZE / 2.0 + 14.0) + Vector3(0, 10, 0))


## Keep-clear zones of the stations at the four corners of a city cell.
static func zones_for_cell(cell: Vector2i) -> Array[AABB]:
	var zones: Array[AABB] = []
	# The intersections round the cell and the next ring out: a wall pad and the air in front of it
	# reach into the streets beside its tower.
	for ix in range(cell.x - 2, cell.x + 2):
		for iz in range(cell.y - 2, cell.y + 2):
			var st := at(ix, iz)
			if not st.is_empty():
				zones.append(clear_zone(st))
	return zones


static func intersection_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / World.BLOCK), floori(pos.z / World.BLOCK))


## Nearest station of a type within `radius` intersections, or {}.
static func nearest(type: int, pos: Vector3, radius := 8) -> Dictionary:
	var c := intersection_of(pos)
	var best := {}
	var best_d := INF
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			var st := at(c.x + dx, c.y + dz)
			if st.is_empty() or int(st.type) != type or (st.pos as Vector3).z > World.south_limit:
				continue
			var d := pos.distance_to(st.pos)
			if d < best_d:
				best_d = d
				best = st
	return best


## The station's name in the game's language: the food stall's own name, else "Fuel" / "Sleep pods".
static func display_name(st: Dictionary) -> String:
	var nd: Dictionary = st.get("name_data", {})
	if not nd.is_empty():
		return StopNames.name_text(nd)
	match int(st.get("type", 0)):
		Type.FUEL:
			return TranslationServer.translate("NAVI_FUEL")
		Type.FOOD:
			return TranslationServer.translate("NAVI_FOOD")
	return TranslationServer.translate("NAVI_POD")


## Up to `count` stations of a type within `radius` intersections, nearest first (the way a taxi
## flies: along the streets plus the climb), for the phone's Navi app.
static func nearby(type: int, pos: Vector3, count: int, radius := 8) -> Array[Dictionary]:
	var c := intersection_of(pos)
	var found: Array[Dictionary] = []
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			var st := at(c.x + dx, c.y + dz)
			if not st.is_empty() and int(st.type) == type and (st.pos as Vector3).z <= World.south_limit:
				found.append(st)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return way(pos, a.pos) < way(pos, b.pos))
	return found.slice(0, count)


## Rough length of the way from `a` to `b`: along the street grid, plus the height difference.
static func way(a: Vector3, b: Vector3) -> float:
	return absf(a.x - b.x) + absf(a.z - b.z) + absf(a.y - b.y)


## The nearest station whose pad centre is within `radius` metres of `pos`, or {}.
static func near(pos: Vector3, radius: float) -> Dictionary:
	var c := intersection_of(pos)
	var best := {}
	var best_d := radius
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var st := at(c.x + dx, c.y + dz)
			if st.is_empty():
				continue
			var d := pos.distance_to(st.pos)
			if d < best_d:
				best_d = d
				best = st
	return best


## Where the taxi rests on the pad (pad space x, z, and its turn): beside a pump, nose out; by the capsules, nose out;
## sideways in front of the noodle bar's tables, the driver's door towards them (owner, 2026-12-24).
const PARKED := {Type.FUEL: Vector3(0.0, 1.35, 0.0), Type.POD: Vector3(0.0, 0.8, 0.0), Type.FOOD: Vector3(0.9, -3.2, PI / 2.0)}


## ... as a world transform.
static func landing_xf(st: Dictionary) -> Transform3D:
	var b := Basis(Vector3.UP, float(st.yaw))
	var p: Vector3 = PARKED[int(st.type)]
	return Transform3D(b * Basis(Vector3.UP, p.z), (st.pos as Vector3) + b * Vector3(p.x, LAND_H, p.y))


## Where the taxi hovers after taking off again: out in front of the pad, nose out.
static func takeoff_xf(st: Dictionary) -> Transform3D:
	var b := Basis(Vector3.UP, float(st.yaw))
	return Transform3D(b, (st.pos as Vector3) + b * Vector3(0, 3.5, -PAD_SIZE / 2.0 - 2.5))   # streets can be 24 m wide


static func meal_price(y: float) -> int:
	if y < World.SMOG_TOP:
		return Economy.MEAL_SMOG
	if y >= World.CROWN_BOTTOM:
		return Economy.MEAL_CROWN
	return Economy.MEAL_LANES
