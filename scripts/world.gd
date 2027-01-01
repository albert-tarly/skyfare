class_name World
extends RefCounted
## World scale and layer heights, shared by every system.

const FLOOR_HEIGHT := 3.5                    # metres per floor
const BLOCK := 70.0                          # metres between tower centres; streets run between them

const SMOG_TOP := 300 * FLOOR_HEIGHT         # 1050 m: floors 1-300 are smog
const CROWN_BOTTOM := 550 * FLOOR_HEIGHT     # 1925 m: floors 550-600 are the rich Crown
const CITY_TOP := 600 * FLOOR_HEIGHT         # 2100 m
const CEILING := CITY_TOP - 3.0              # hard airspace ceiling: no flying over the rooftops

# Physics layers
const LAYER_WORLD := 1                       # towers, obstacles, ground
const LAYER_TRAFFIC := 2                     # AI cars

const TRAFFIC_MIN := SMOG_TOP + 50.0         # lowest traffic lane level
const TRAFFIC_MAX := CROWN_BOTTOM - 45.0     # highest traffic lane level

# South coast. The city is endless in every direction but south (+Z): its last tower row is
# EDGE_ROW (an abrupt cliff of towers wrapped in a smog bank), then the smog clears over SMOG_FADE,
# low-rise suburbs stand on the ground up to BEACH_Z, then beach, sea and a storm wall you can't
# fly through.
const EDGE_ROW := 35                         # last cell row (cell.y) with towers: ~2.45 km south of home
const CITY_EDGE_Z := (EDGE_ROW + 0.5) * BLOCK   # 2485 m: street centre just past the last towers
const SMOG_FADE := 220.0                     # metres past the edge where the smog has cleared
const TUTORIAL_Z := CITY_EDGE_Z - 6.0 * BLOCK   # the tutorial goes no further south: no stations out there, and the coast is a surprise (owner, 2027-01-01)
static var south_limit := INF               # m, z: TUTORIAL_Z in the tutorial (main.gd); nothing past it is offered or routed to
const SUBURB_Z := CITY_EDGE_Z + 3.0 * BLOCK  # first suburb plots (~2.7 km)
const BEACH_Z := SUBURB_Z + 19.0 * BLOCK     # end of the suburbs, start of the beach (~4 km)
const SEA_Z := BEACH_Z + 140.0               # waterline
const STORM_Z := SEA_Z + 900.0               # storm wall: pushed back here (~5 km)
const SEA_LEVEL := 0.0

const HOME_FLOOR := 203
const HOME_PAD_Y := HOME_FLOOR * FLOOR_HEIGHT
const HOME_PAD_Z := BLOCK / 2.0              # garage pad reaches into the street south of the home tower

# Leasing company depot (a replacement car waits here after a total loss): the north face of the
# home tower, in the Lanes.
const LEASE_FLOOR := 400
const LEASE_PAD_Y := LEASE_FLOOR * FLOOR_HEIGHT
const LEASE_PAD_Z := -BLOCK / 2.0

# Garages, both open on the east side. Home (south face): a one-car box against the tower face.
# Leasing depot: two whole floors of the home tower (owner, 2026-12-28), glass on the north and south faces.
# The car waits inside and leaves in a cut-in: home to the street centre 40 m east, the depot out over the crossing
# into the street north of the tower.
const TOWER_FACE := 13.0                     # home tower half size (|z| of its faces)
const HOME_GARAGE_DEPTH := 5.0               # z from the tower face: 4.4 m inside, the cab is 2.4 m wide
const HOME_GARAGE_HALF_LEN := 4.5            # x from -4.5 (back wall) to +4.5 (open side); cab is 4.8 m long
const HOME_GARAGE_HEIGHT := 3.6
const DEPOT_HEIGHT := 2.0 * FLOOR_HEIGHT
const DEPOT_EXIT_X := 60.0                   # where a car leaving the depot ends up
const GARAGE_EXIT_X := 40.0                  # where the leave-the-garage scene ends


## The car's spot in a garage (`side` 1 = home, -1 = depot), facing east: inside, or out in front.
static func garage_xf(floor_y: float, side: float, outside: bool) -> Transform3D:
	var spot := Vector3(0.0, floor_y + 1.5, 0.0)   # the depot: the middle of the tower
	if outside:
		spot.x = GARAGE_EXIT_X if side > 0.0 else DEPOT_EXIT_X
		spot.z = side * BLOCK / 2.0
	elif side > 0.0:
		spot.z = TOWER_FACE + HOME_GARAGE_DEPTH / 2.0
	return Transform3D(Basis(Vector3.UP, -PI / 2.0), spot)


## In or just in front of the home garage (repairs, refuelling, sleep).
static func at_home_garage(p: Vector3) -> bool:
	return p.x > -HOME_GARAGE_HALF_LEN and p.x < HOME_GARAGE_HALF_LEN + 12.0 and p.z > TOWER_FACE \
		and p.z < TOWER_FACE + HOME_GARAGE_DEPTH + 9.0 and absf(p.y - HOME_PAD_Y) < 6.0


## In the leasing depot's hall or just in front of its mouth (its counter: depot.gd).
static func at_depot(p: Vector3) -> bool:
	return p.x > -TOWER_FACE and p.x < TOWER_FACE + 8.0 and absf(p.z) < TOWER_FACE \
		and p.y > LEASE_PAD_Y - 2.0 and p.y < LEASE_PAD_Y + DEPOT_HEIGHT + 1.0


## Under a roof: inside the home garage box or the leasing depot hall (no sonar there).
static func in_garage(p: Vector3) -> bool:
	var home := p.x > -HOME_GARAGE_HALF_LEN and p.x < HOME_GARAGE_HALF_LEN and p.z > TOWER_FACE \
		and p.z < TOWER_FACE + HOME_GARAGE_DEPTH and absf(p.y - HOME_PAD_Y - HOME_GARAGE_HEIGHT / 2.0) < HOME_GARAGE_HEIGHT
	var depot := absf(p.x) < TOWER_FACE and absf(p.z) < TOWER_FACE \
		and p.y > LEASE_PAD_Y - 1.0 and p.y < LEASE_PAD_Y + DEPOT_HEIGHT
	return home or depot


static func floor_at(y: float) -> int:
	return int(y / FLOOR_HEIGHT)


## Layer by height only (inside the city). Use layer_at() when the position is known.
static func layer_name(y: float) -> String:
	if y < SMOG_TOP:
		return "Smog"
	if y < CROWN_BOTTOM:
		return "Lanes"
	return "Crown"


## Layer at a position: "Suburbs" (and "Sea") south of the city edge, else by height.
static func layer_at(p: Vector3) -> String:
	if p.z > BEACH_Z:
		return "Sea"
	if p.z > CITY_EDGE_Z:
		return "Suburbs"
	return layer_name(p.y)


## Inside the city's smog (below SMOG_TOP and north of the edge).
static func in_smog(p: Vector3) -> bool:
	return p.y < SMOG_TOP and p.z < CITY_EDGE_Z + SMOG_FADE * 0.5


## 1 inside the city, fading to 0 across SMOG_FADE south of the edge.
static func smog_amount(z: float) -> float:
	return 1.0 - smoothstep(CITY_EDGE_Z - 20.0, CITY_EDGE_Z + SMOG_FADE, z)


## Cells (cell.y = row) that may hold a city tower.
static func city_cell(cell: Vector2i) -> bool:
	return cell.y <= EDGE_ROW


## Suburb plot cells (houses).
static func suburb_cell(cell: Vector2i) -> bool:
	var z := cell.y * BLOCK
	return z > SUBURB_Z and z < BEACH_Z


## Centre coordinate of the street nearest to `v` (streets lie halfway between tower centres).
static func street_centre(v: float) -> float:
	return (floorf(v / BLOCK) + 0.5) * BLOCK


## The nearest floor line (the slab between two floors of every tower) to height `y`; `down` = the one under it.
static func floor_line(y: float, down := false) -> float:
	return (floorf(y / FLOOR_HEIGHT) if down else roundf(y / FLOOR_HEIGHT)) * FLOOR_HEIGHT
