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

const HOME_FLOOR := 203
const HOME_PAD_Y := HOME_FLOOR * FLOOR_HEIGHT
const HOME_PAD_Z := BLOCK / 2.0              # garage pad reaches into the street south of the home tower

# Leasing company depot (a replacement car waits here after a total loss): the north face of the
# home tower, in the Lanes.
const LEASE_FLOOR := 400
const LEASE_PAD_Y := LEASE_FLOOR * FLOOR_HEIGHT
const LEASE_PAD_Z := -BLOCK / 2.0

# Garages, both open on the east side. Home (south face): a one-car box against the tower face.
# Leasing depot (north face): a parking hall from the tower face out past the street centre.
# The car waits inside and leaves to the street centre 40 m east in a cut-in.
const TOWER_FACE := 13.0                     # home tower half size (|z| of its faces)
const HOME_GARAGE_DEPTH := 5.0               # z from the tower face: 4.4 m inside, the cab is 2.4 m wide
const HOME_GARAGE_HALF_LEN := 4.5            # x from -4.5 (back wall) to +4.5 (open side); cab is 4.8 m long
const HOME_GARAGE_HEIGHT := 3.6
const DEPOT_OUTER := BLOCK / 2.0 + 8.0       # depot outer wall (|z|)
const DEPOT_HALF_WIDTH := 15.0               # x from -15 (back wall) to +15 (open side)
const DEPOT_HEIGHT := 7.0
const GARAGE_EXIT_X := 40.0                  # where the leave-the-garage scene ends


## The car's spot in a garage (`side` 1 = home, -1 = depot), facing east: inside, or out in front.
static func garage_xf(floor_y: float, side: float, outside: bool) -> Transform3D:
	var z := side * BLOCK / 2.0
	if not outside and side > 0.0:
		z = TOWER_FACE + HOME_GARAGE_DEPTH / 2.0
	return Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(GARAGE_EXIT_X if outside else 0.0, floor_y + 1.5, z))


## In or just in front of the home garage (repairs, refuelling, sleep).
static func at_home_garage(p: Vector3) -> bool:
	return p.x > -HOME_GARAGE_HALF_LEN and p.x < HOME_GARAGE_HALF_LEN + 12.0 and p.z > TOWER_FACE \
		and p.z < TOWER_FACE + HOME_GARAGE_DEPTH + 9.0 and absf(p.y - HOME_PAD_Y) < 6.0


static func floor_at(y: float) -> int:
	return int(y / FLOOR_HEIGHT)


static func layer_name(y: float) -> String:
	if y < SMOG_TOP:
		return "Smog"
	if y < CROWN_BOTTOM:
		return "Lanes"
	return "Crown"


## Centre coordinate of the street nearest to `v` (streets lie halfway between tower centres).
static func street_centre(v: float) -> float:
	return (floorf(v / BLOCK) + 0.5) * BLOCK
