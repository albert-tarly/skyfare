class_name StopNames
extends RefCounted
## Names and street addresses for pickup / drop-off stops. All names are made up.
##
## Street grid: north-south streets are numbered Avenues (North/South by side of the city centre),
## east-west streets are numbered Streets (West/East). House numbers count along the street,
## 100 per block, like a real grid city.
## Addresses are stored as data and formatted when shown, so switching language updates them.

const SMOG_PLACES := ["Old Wu's Dumplings", "Rustline Pawn", "Smog Hollow Motel", "Lower Deck Clinic",
	"Grit & Gin", "The Filter Exchange", "The Blind Owl", "Night Market 9", "Dockside Repairs",
	"Lanternfish Karaoke", "Synth Scrapyard", "Ma Bao's Laundry", "Deep Shaft Gym", "The Murk Lounge",
	"Copper Kettle Diner", "Last Breath Bar", "Gutterlight Tattoo", "Bottom Floor Bingo",
	"Sump Street Shelter", "Fogwalker Hostel", "Rat King Arcade", "Second Lung Pharmacy"]
const LANES_PLACES := ["Mama Linh's Noodles", "Jade Tea House", "Hailr Driver Hub", "Velvet Room",
	"Orbit Optics", "Neon Moth Cinema", "Quanta Data Center", "Midline General Hospital", "Pixel Palace Arcade",
	"Lucky 600 Casino", "Capsule Inn", "Turbo Burgers", "Iron Tiger Dojo", "BioLattice Clinic",
	"Cloud Nine Spa", "Echo Records", "Chrome Garage", "The Paper Lantern", "Hanging Gardens Mall",
	"Blue Hour Jazz Club", "Kilowatt Coffee", "Transit Tower Offices", "Pinwheel Daycare", "Saint Volt Chapel"]
const CROWN_PLACES := ["Aurora Sky Lounge", "Crown Pavilion Hotel", "Heliotrope Gallery", "The Zenith Club",
	"Silver Spire Residences", "Opaline Opera House", "Altitude Bistro", "Penthouse 600", "BioLattice HQ",
	"The Gilded Cage", "Stratos Yacht Club", "Halo Observatory", "Maison Nimbus", "The Last Floor"]
const OWNERS := ["Rosa", "Ivo", "Dex", "Nadia", "Kenji", "Marta", "Bo", "Lina", "Oskar", "Priya",
	"Tomas", "Yuki", "Zora", "Gus", "Esme", "Rafa", "Vera", "Milo", "Ines", "Sol"]
const SHOPS := ["Bar", "Diner", "Noodles", "Barbershop", "Clinic", "Pharmacy", "Bakery", "Laundry",
	"Karaoke", "Motel", "Repairs", "Pawn", "Kebab", "Tea Room", "Bookshop"]
const TOWER_FIRST := ["Heliotrope", "Meridian", "Obsidian", "Halcyon", "Cobalt", "Vesper", "Argent",
	"Solace", "Juniper", "Monolith", "Kestrel", "Lumen", "Paragon", "Tessera", "Aster"]
const TOWER_SECOND := ["Tower", "Spire", "Heights", "Plaza", "Block", "Needle", "Exchange"]
const AIR_KEYS := ["STOP_AIR_PLATFORM", "STOP_AIR_BUOY", "STOP_AIR_SKYSTOP"]


static func _pick(rng: RandomNumberGenerator, list: Array) -> String:
	return list[rng.randi() % list.size()]


## Business name for a wall pad, matching the layer.
static func place(rng: RandomNumberGenerator, y: float) -> String:
	if rng.randf() < 0.3:
		return _pick(rng, OWNERS) + "'s " + _pick(rng, SHOPS)
	if y < World.SMOG_TOP:
		return _pick(rng, SMOG_PLACES)
	if y >= World.CROWN_BOTTOM:
		return _pick(rng, CROWN_PLACES)
	return _pick(rng, LANES_PLACES)


## Tower name, the same for a given cell every time.
static func tower(cell: Vector2i) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) ^ 4242
	return _pick(rng, TOWER_FIRST) + " " + _pick(rng, TOWER_SECOND)


## Address data for a point on the street grid. `on_avenue`: the point faces a north-south street.
static func address(pos: Vector3, on_avenue: bool) -> Dictionary:
	if on_avenue:
		var i := floori(pos.x / World.BLOCK)
		return {"type": "ave", "ord": absi(i) + 1, "neg": pos.z < 0.0, "num": _house(pos.z, pos.x)}
	var j := floori(pos.z / World.BLOCK)
	return {"type": "st", "ord": absi(j) + 1, "neg": pos.x < 0.0, "num": _house(pos.x, pos.z)}


## House number: 100 per block along the street, even on one side, odd on the other.
static func _house(along: float, across: float) -> int:
	var n := maxi(2, int(absf(along) / World.BLOCK * 100.0))
	n -= n % 2
	return n + (1 if fmod(across, World.BLOCK) < World.BLOCK / 2.0 else 0)


static func format_address(a: Dictionary) -> String:
	var n: int = a.ord
	var is_avenue: bool = a.type == "ave"
	var ordinal: String
	if TranslationServer.get_locale().begins_with("en"):
		var suffix := "th"
		if n % 100 < 11 or n % 100 > 13:
			suffix = ["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][n % 10]
		ordinal = str(n) + suffix
	else:
		ordinal = str(TranslationServer.translate("ORD_AVE" if is_avenue else "ORD_ST")).format({"n": n})
	var dir_key: String
	if is_avenue:
		dir_key = "DIR_S_AVE" if not a.neg else "DIR_N_AVE"
	else:
		dir_key = "DIR_W_ST" if a.neg else "DIR_E_ST"
	var template := str(TranslationServer.translate("ADDR_AVE" if is_avenue else "ADDR_ST"))
	return template.format({"num": a.num, "dir": str(TranslationServer.translate(dir_key)), "ord": ordinal})


## Display name of a stop (translated where it contains words).
static func display_name(stop: Dictionary) -> String:
	match stop.kind:
		"air":
			return str(TranslationServer.translate(AIR_KEYS[int(stop.air_kind)])) % int(stop.air_num)
		"roof":
			return str(TranslationServer.translate("STOP_ROOF")) % stop.name
	return stop.name
