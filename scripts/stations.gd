class_name Stations
extends RefCounted
## Service stations at street intersections: fuel pumps, food stalls and sleep pods.
## Pure and thread-safe (CityGen uses it to keep obstacles away from stations).
## Intersection (ix, iz) sits at ((ix + 0.5) * BLOCK, (iz + 0.5) * BLOCK); whether it has a station,
## of which type and at what height is derived from its coordinates, so it never changes.

enum Type { FUEL, FOOD, POD }

const PAD_SIZE := 16.0


## Station at an intersection, or {}: {type, pos (top of the pad), name (sign text, English),
## name_data (for translated text, see StopNames.name_text), ix, iz}.
static func at(ix: int, iz: int) -> Dictionary:
	if ix >= -1 and ix <= 0 and iz >= -1 and iz <= 0:
		return {}   # keep the area around the home garage clear
	if (iz + 0.5) * World.BLOCK >= World.CITY_EDGE_Z:
		return {}   # none past the city's south edge
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(ix, iz)) ^ 9191
	var r := rng.randf()
	var type: int
	var y: float
	var name: String
	var name_data := {}
	if r < 0.07:
		type = Type.FUEL
		name = "FUEL"
		if rng.randf() < 0.7:
			y = rng.randf_range(World.TRAFFIC_MIN + 20.0, World.TRAFFIC_MAX - 20.0)
		else:
			y = rng.randf_range(300.0, World.SMOG_TOP - 60.0)
	elif r < 0.12:
		type = Type.FOOD
		var food: Array = StopNames.SETS["food"][0]
		var i := rng.randi() % food.size()
		name = food[i]
		name_data = {"set": "food", "i": i}
		if rng.randf() < 0.7:
			y = rng.randf_range(1600.0, World.CITY_TOP - 60.0)   # "go to the top to eat"
		else:
			y = rng.randf_range(200.0, World.SMOG_TOP - 60.0)    # cheap smog street food
	elif r < 0.155:
		type = Type.POD
		name = "SLEEP PODS"
		y = rng.randf_range(200.0, World.TRAFFIC_MAX)
	else:
		return {}
	return {"type": type, "pos": Vector3((ix + 0.5) * World.BLOCK, y, (iz + 0.5) * World.BLOCK),
		"name": name, "name_data": name_data, "ix": ix, "iz": iz}


## Space that must stay free of obstacles around a station.
static func clear_zone(st: Dictionary) -> AABB:
	var p: Vector3 = st.pos
	return AABB(p - Vector3(14, 12, 14), Vector3(28, 30, 28))


## Keep-clear zones of the stations at the four corners of a city cell.
static func zones_for_cell(cell: Vector2i) -> Array[AABB]:
	var zones: Array[AABB] = []
	for ix in [cell.x - 1, cell.x]:
		for iz in [cell.y - 1, cell.y]:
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
			if st.is_empty() or int(st.type) != type:
				continue
			var d := pos.distance_to(st.pos)
			if d < best_d:
				best_d = d
				best = st
	return best


static func meal_price(y: float) -> int:
	if y < World.SMOG_TOP:
		return Economy.MEAL_SMOG
	if y >= World.CROWN_BOTTOM:
		return Economy.MEAL_CROWN
	return Economy.MEAL_LANES
