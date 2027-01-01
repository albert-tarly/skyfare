class_name SuburbGen
extends RefCounted
## Pure, thread-safe generation of everything south of the city edge (see World): the wasteland
## strip right outside the smog bank and the low-rise suburbs on the ground. CityGen.generate()
## hands those cells here. Same rules as CityGen: no scene-tree access, boxes only (CellData.box).
##
## A suburb cell (one 70 m block) has roads along its four edges (5 m of each road belongs to this
## cell, so neighbours make a 10 m road), a sidewalk, and one big plot or two side-by-side plots,
## each with a modern house (1-3 floors, flat roofs, big windows), a driveway to the road, often a
## pool, palms, a hedge round the plot and street lamps. plots() describes them without building
## anything, so Fares can put a pickup in front of a front door.
##
## Kinds: SHELL = ground, roads, houses, pools (seen from far away); DETAIL = palms, trees, bushes, flower beds, hedges, lamps.

const ROAD := 5.0                         # road width owned by each cell, per edge
const WALK := 2.0                         # sidewalk inside the road
const INNER := World.BLOCK / 2.0 - ROAD - WALK   # 28: half size of the plot area
const DOOR_COLOR := Color(0.35, 0.22, 0.14)
const GROUND_TOP := 0.3                   # lawn surface height
const PATH_TOP := GROUND_TOP + 0.06       # top of the driveway slab in front of the door
const FLOOR_H := 3.3
const PAD_OUT := 8.0                      # taxi stop: this far out from the front door, over the driveway
const BEACH_SLOPE := 60.0                 # sand runs down from SEA_Z - this to SEA_Z + this
const BEACH_DEEP := -3.0                  # sand height at the end of the slope (under the water)

const HOUSE_KEYS := ["house0", "house1", "house2", "house3", "house4", "house5"]   # plaster, brick, pink plaster, mint boards, wood, stone
## Roof kinds: colour, and in alpha the pattern on top (house_wall.gdshader): gravel, clay tiles, metal, grass.
const ROOFS := [Color(0.5, 0.48, 0.45, 1.0), Color(0.62, 0.35, 0.26, 0.75), Color(0.34, 0.38, 0.42, 0.5), Color(0.3, 0.46, 0.2, 0.25)]
## Wall shades per HOUSE_KEYS entry, one per floor block at random; and front doors.
const SHADES := [
	["f0ede4", "f3e3c0", "e6c088", "e3a587", "bcd3df", "c9d6b8", "d5c6df", "f2dd93"],
	["a86b59", "8a5a48", "c79f78", "8d8783", "d9cfc3", "6f4a4c"],
	["f2c2ba", "eda98f", "f4d9cf", "d98f86", "c5dedb", "f0e6d2"],
	["9ed4cc", "44607d", "a04a40", "eceade", "93a886", "4b5054", "ecd491", "7fa3bb"],
	["8c6b4f", "6b4a36", "a59a8c", "b98d5e", "4d3b32"],
	["ccbfa8", "9d9c98", "6e757d", "dccba3", "b3a295"],
]
const DOORS := ["593824", "b23a33", "1f7a7a", "e0a82e", "2d5a3c", "2f4470", "ece6da", "7a3f6d"]
const FRAME := Color(0.86, 0.85, 0.82, 0.0)   # white window frames (linear, 0 = painted)
const FLOWERS := ["f0407a", "f7f1ec", "ffb21a", "c04ae0", "ff5a36", "ff8fc4", "5a6bff", "e3203c"]
const SOLAR := Color(0.05, 0.08, 0.18, 0.0)


## Fills `data` for a cell south of the city's last tower row.
static func generate(data: CityGen.CellData) -> void:
	var cell := data.cell
	var c := Vector3(cell.x * World.BLOCK, 0, cell.y * World.BLOCK)
	if World.suburb_cell(cell):
		if data.kind == CityGen.Kind.SHELL:
			_suburb_shell(data, c)
		else:
			_suburb_details(data, c)
	elif c.z < World.SUBURB_Z:
		_wasteland(data, c)
	elif c.z - World.BLOCK / 2.0 < World.SEA_Z + BEACH_SLOPE:
		_beach(data, c)


## The plots of a suburb cell (deterministic), [] for other cells. Each plot:
## {centre, half: Vector2(x, z), front: Vector3 (towards its road), right: Vector3,
##  house: {pos (footprint centre on the ground), size: Vector3 (along right, height, along front)},
##  floors, style, door (world, on the ground), pad (world, ground point over the driveway),
##  pool: bool, side: float (+1/-1: which side of the house the door and driveway are)}
static func plots(cell: Vector2i) -> Array:
	if not World.suburb_cell(cell):
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) ^ 4242
	var c := Vector3(cell.x * World.BLOCK, GROUND_TOP, cell.y * World.BLOCK)
	var out: Array = []
	if rng.randf() < 0.55:
		var fronts := [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]
		out.append(_plot(rng, c, Vector2(INNER, INNER), fronts[rng.randi() % 4], true))
	else:
		# Two plots, west and east, both facing north or south (their outer sides are too shallow).
		var half := Vector2(INNER / 2.0 - 0.5, INNER)
		for sx in [-1.0, 1.0]:
			var f: Vector3 = Vector3.FORWARD if rng.randf() < 0.5 else Vector3.BACK
			out.append(_plot(rng, c + Vector3(sx * (INNER / 2.0 + 0.5), 0, 0), half, f, false))
	return out


static func _plot(rng: RandomNumberGenerator, centre: Vector3, half: Vector2, front: Vector3, big: bool) -> Dictionary:
	var right := Vector3.UP.cross(front)   # so Basis(right, up, front) is a proper (unmirrored) rotation
	var hf := half.y if absf(front.z) > 0.5 else half.x     # half extent along the front axis
	var hr := half.x if absf(front.z) > 0.5 else half.y
	var floors := 1 + int(rng.randf() < 0.6) + int(rng.randf() < (0.35 if big else 0.15))
	var w := rng.randf_range(14.0, minf(30.0, hr * 2.0 - 6.0)) if big else rng.randf_range(10.0, hr * 2.0 - 4.0)
	var d := rng.randf_range(12.0, 20.0) if big else rng.randf_range(10.0, 16.0)
	var yard := rng.randf_range(16.0, 19.0)                 # front yard depth: room to land
	d = minf(d, hf * 2.0 - yard - 2.0)
	var pos := centre + front * (hf - yard - d / 2.0)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var door := pos + front * (d / 2.0) + right * side * (w / 4.0)
	return {"centre": centre, "half": half, "front": front, "right": right,
		"house": {"pos": pos, "size": Vector3(w, floors * FLOOR_H, d)}, "floors": floors,
		"style": rng.randi() % HOUSE_KEYS.size(), "door": door, "pad": door + front * PAD_OUT,
		"pool": rng.randf() < 0.6, "side": side, "hf": hf, "hr": hr}


## Whether `at` (on the ground of a suburb block) is paved: a road, a sidewalk or a driveway, not the lawn.
static func paved(at: Vector3) -> bool:
	var cell := Vector2i(roundi(at.x / World.BLOCK), roundi(at.z / World.BLOCK))
	if maxf(absf(at.x - cell.x * World.BLOCK), absf(at.z - cell.y * World.BLOCK)) > INNER:
		return true
	for p in plots(cell):
		var to: Vector3 = at - (p.door as Vector3)
		if absf(to.dot(p.right)) < 2.25 and to.dot(p.front) > 0.0 and absf((at - (p.centre as Vector3)).dot(p.front)) < float(p.hf) + 0.1:
			return true
	return false


static var _pools_cell := Vector2i(1 << 30, 0)
static var _pools: Array = []    # the last cell asked about: [[plot, its pool], ...] (main thread only)


## The pool under `at` (at least `inside` m from its edge): its narrower side, m; 0 = none.
static func pool_at(at: Vector3, inside := 0.6) -> float:
	var cell := Vector2i(roundi(at.x / World.BLOCK), roundi(at.z / World.BLOCK))
	if not World.suburb_cell(cell):
		return 0.0
	if cell != _pools_cell:
		_pools_cell = cell
		_pools = []
		for p in plots(cell):
			var to: Vector3 = (p.house.pos as Vector3) - (p.centre as Vector3)
			var pool := _pool(p, to.dot(p.right), to.dot(p.front), p.house.size.x, p.house.size.z)
			if pool.size.x > 0.0:
				_pools.append([p, pool])
	for e: Array in _pools:
		var to: Vector3 = at - (e[0].centre as Vector3)
		var rect: Rect2 = e[1]
		if rect.grow(-inside).has_point(Vector2(to.dot(e[0].right), to.dot(e[0].front))):
			return minf(rect.size.x, rect.size.y)
	return 0.0


## Box in a plot's own frame: x along `right`, y up, z along `front`.
static func _pbox(data: CityGen.CellData, p: Dictionary, local: Vector3, size: Vector3, key: String, solid := true, color := Color.WHITE) -> void:
	var r: Vector3 = p.right
	var f: Vector3 = p.front
	var b := Basis(r, Vector3.UP, f)
	var origin: Vector3 = p.centre
	origin.y = 0.0   # `local` heights already count from 0 (they add GROUND_TOP themselves): the plot
	                 # centre sits on the lawn, so using it as is lifted every house part 0.3 m too high
	data.box(Transform3D(b, origin + r * local.x + Vector3.UP * local.y + f * local.z), size, key, solid, color)


static func _suburb_shell(data: CityGen.CellData, c: Vector3) -> void:
	var b := World.BLOCK
	# Lawn, then roads and sidewalks along the four edges.
	data.box(Transform3D(Basis(), c + Vector3(0, GROUND_TOP / 2.0, 0)), Vector3(b, GROUND_TOP, b), "lawn")
	for e in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var along_x := absf(e.z) > 0.5
		var len_road := b if along_x else b - ROAD * 2.0       # the N/S strips own the corners
		var size_road := Vector3(len_road, 0.06, ROAD) if along_x else Vector3(ROAD, 0.06, len_road)
		data.box(Transform3D(Basis(), c + e * (b / 2.0 - ROAD / 2.0) + Vector3(0, GROUND_TOP + 0.03, 0)), size_road, "road", false)
		var len_walk := b - ROAD * 2.0 if along_x else b - (ROAD + WALK) * 2.0
		var size_walk := Vector3(len_walk, 0.15, WALK) if along_x else Vector3(WALK, 0.15, len_walk)
		data.box(Transform3D(Basis(), c + e * (b / 2.0 - ROAD - WALK / 2.0) + Vector3(0, GROUND_TOP + 0.075, 0)), size_walk, "walk", false)
	for p in plots(data.cell):
		_house(data, p)


static func _house(data: CityGen.CellData, p: Dictionary) -> void:
	var h: Dictionary = p.house
	var size: Vector3 = h.size
	var hf: float = p.hf
	var key: String = HOUSE_KEYS[int(p.style)]
	var origin: Vector3 = p.centre
	var f: Vector3 = p.front
	var r: Vector3 = p.right
	var hp: Vector3 = h.pos
	var z0 := (hp - origin).dot(f)                         # house centre along the front axis (plot frame)
	var x0 := (hp - origin).dot(r)
	var floors: int = p.floors
	var w := size.x
	var d := size.z
	var rng := RandomNumberGenerator.new()   # (its own: plots() must not change)
	rng.seed = hash(p.centre) ^ 7117
	_drive_and_pool(data, p, x0, z0, w, d)
	var look := villa(p)
	if look != Villa.MODERN:
		_mansion(data, p, look, x0, z0, w, d, rng)
		return
	var roof: Color = _linear(ROOFS[rng.randi() % ROOFS.size()])
	var ground := _shade(int(p.style), rng)
	# In four houses of ten the upper floors are of something else: brick below, boards above...
	var upper_key := key
	var upper := ground
	if rng.randf() < 0.4:
		var other := rng.randi() % HOUSE_KEYS.size()
		upper_key = HOUSE_KEYS[other]
		upper = _shade(other, rng)
	# Floors: the ground floor, then smaller upper floors pushed forward (cantilevered) or back.
	for i in floors:
		var fw := w * (1.0 if i == 0 else (0.82 if i == 1 else 0.6))
		var fd := d * (1.0 if i == 0 else 0.85)
		var shift := 0.0 if i == 0 else (1.6 if i == 1 else -1.5)
		var y := GROUND_TOP + i * FLOOR_H
		var off := (w - fw) / 2.0 * (1.0 if i % 2 == 1 else -1.0) * float(p.side)
		_pbox(data, p, Vector3(x0 + off, y + FLOOR_H / 2.0, z0 + shift), Vector3(fw, FLOOR_H, fd), key if i == 0 else upper_key, true, ground if i == 0 else upper)
		# Roof slab overhanging a little, darker.
		_pbox(data, p, Vector3(x0 + off, y + FLOOR_H + 0.12, z0 + shift + 0.3), Vector3(fw + 0.8, 0.25, fd + 1.4), "roof", true, roof)
		if i == floors - 1:
			_on_roof(data, p, Vector3(x0 + off, y + FLOOR_H + 0.245, z0 + shift), fw, fd, rng)
		# Big window band on the front, small ones on the sides.
		var front_z := z0 + shift + fd / 2.0 + 0.04
		var gw := fw * (0.55 if i == 0 else 0.75)
		var gx := x0 + off - float(p.side) * (fw - gw) / 2.0 * 0.6
		_pbox(data, p, Vector3(gx, y + 1.65, front_z - 0.03), Vector3(gw + 0.24, 2.34, 0.1), "door", false, FRAME)
		_pbox(data, p, Vector3(gx, y + 1.65, front_z), Vector3(gw, 2.1, 0.1), "glass", false)
		for k in range(1, int(gw / 1.8) + 1):
			_pbox(data, p, Vector3(gx - gw / 2.0 + gw * k / (int(gw / 1.8) + 1), y + 1.65, front_z + 0.02), Vector3(0.08, 2.1, 0.1), "door", false, FRAME)
		for sx in [-1.0, 1.0]:
			_pbox(data, p, Vector3(x0 + off + sx * (fw / 2.0 + 0.04), y + 1.8, z0 + shift), Vector3(0.1, 1.3, fd * 0.4), "glass", false)
		# Back windows.
		_pbox(data, p, Vector3(x0 + off, y + 1.7, z0 + shift - fd / 2.0 - 0.04), Vector3(fw * 0.5, 1.6, 0.1), "glass", false)
	# Front door with a little canopy, and the driveway from the door to the road.
	var door: Vector3 = p.door
	var dx := (door - origin).dot(r)
	var dz := z0 + d / 2.0
	# (as high as the sliding door Fares puts in its place at a stop: Fares.DOOR_HIGH)
	_pbox(data, p, Vector3(dx, GROUND_TOP + 1.04, dz + 0.06), Vector3(1.4, 2.08, 0.12), "door", false, _painted(door_color(door)))
	# Not solid: it would block the taxi stop right in front of the door (Fares._is_clear).
	_pbox(data, p, Vector3(dx, GROUND_TOP + 2.9, dz + 1.0), Vector3(3.0, 0.2, 2.0), "trim", false)


## What a house looks like: a modern villa, a painted Victorian (steep gables, bay windows, a turret) or a pale palace
## (columns, a balustrade, a steep slate roof), like the rich hills of San Francisco (owner, 2026-12-29).
enum Villa { MODERN, VICTORIAN, PALACE }


static func villa(p: Dictionary) -> Villa:
	var rich := wealth(p.centre)
	var roll := float(absi(hash(p.centre) ^ 2929) % 100) / 100.0
	if roll > lerpf(0.06, 0.95, smoothstep(0.0, 0.85, rich)):
		return Villa.MODERN
	return Villa.PALACE if float(absi(hash(p.centre) ^ 4747) % 100) / 100.0 < lerpf(0.05, 0.75, rich) else Villa.VICTORIAN


## The nearer to the sea and the further from the smog, the richer (owner, 2026-12-29): 0 by the city .. 1 at the beach.
static func wealth(at: Vector3) -> float:
	return clampf(inverse_lerp(World.SUBURB_Z, World.BEACH_Z - World.BLOCK, at.z), 0.0, 1.0)


static func _drive_and_pool(data: CityGen.CellData, p: Dictionary, x0: float, z0: float, w: float, d: float) -> void:
	var hf: float = p.hf
	var dx := ((p.door as Vector3) - (p.centre as Vector3)).dot(p.right)
	var dz := z0 + d / 2.0
	var drive_len := hf + WALK - dz
	_pbox(data, p, Vector3(dx, (GROUND_TOP + PATH_TOP) / 2.0, dz + drive_len / 2.0), Vector3(4.5, PATH_TOP - GROUND_TOP, drive_len), "drive", false)
	var pool := _pool(p, x0, z0, w, d)
	if pool.size.x > 0.0:
		var mid := pool.get_center()
		_pbox(data, p, Vector3(mid.x, GROUND_TOP + 0.02, mid.y), Vector3(pool.size.x, 0.06, pool.size.y), "pool", false)
		for s in [-1.0, 1.0]:   # its pale stone edge
			_pbox(data, p, Vector3(mid.x, GROUND_TOP + 0.05, mid.y + s * (pool.size.y / 2.0 + 0.3)), Vector3(pool.size.x + 1.2, 0.12, 0.6), "walk", false)
			_pbox(data, p, Vector3(mid.x + s * (pool.size.x / 2.0 + 0.3), GROUND_TOP + 0.05, mid.y), Vector3(0.6, 0.12, pool.size.y), "walk", false)


## The pool in the plot's own frame (x right, y towards the street), or an empty one: behind a big house, else beside
## the driveway on the far side of the front yard. Nothing grows in it.
static func _pool(p: Dictionary, x0: float, z0: float, w: float, d: float) -> Rect2:
	if not p.pool:
		return Rect2()
	var hf: float = p.hf
	var back_gap := z0 - d / 2.0 + hf   # space behind the house
	if back_gap > 9.0:
		var wide := minf(w * 0.6, 12.0)
		return Rect2(x0 - wide / 2.0, -hf + 2.0, wide, back_gap - 4.0)
	var dx := ((p.door as Vector3) - (p.centre as Vector3)).dot(p.right)
	return Rect2(dx - float(p.side) * minf(w / 2.0, float(p.hr) - 4.0) - 2.25, z0 + d / 2.0 + 5.25, 4.5, 7.5)


const VICTORIAN := ["e9a7b4", "8fbfd6", "f0cf7e", "a9cfa4", "c3a5d6", "f2b98a", "7fb8b0", "d97f78", "9aa9dc"]
const VICTORIAN_TRIM := ["fffaf0", "fffaf0", "f7efe0", "fbe9ee"]
const VICTORIAN_ACCENT := ["6d2f4f", "24506b", "8a3b2e", "2f5b46", "50386e", "b98a2c"]
const PALACE := ["f6efe0", "f3e2c4", "f7d9cd", "e6ecef", "f1ead9", "efe0ea"]
const SLATES := ["4d5a6b", "5b4f5f", "3f5a57", "6b4b45"]


## A clean, rich house on the same ground, with the same front door, as the modern one would have: two or three floors.
static func _mansion(data: CityGen.CellData, p: Dictionary, look: Villa, x0: float, z0: float, w: float, d: float, rng: RandomNumberGenerator) -> void:
	var palace := look == Villa.PALACE
	var rich := wealth(p.centre)
	var pick := func(from: Array) -> Color: return _painted(Color(str(from[rng.randi() % from.size()])))
	var wall: Color = pick.call(PALACE if palace else VICTORIAN)
	var white: Color = pick.call(VICTORIAN_TRIM)
	var accent: Color = pick.call(VICTORIAN_ACCENT)
	var slate := _linear(Color(Color(str(SLATES[rng.randi() % SLATES.size()])), 0.75))
	var key := "house0" if palace else "house3"
	var floors := maxi(int(p.floors), 2)
	var g := GROUND_TOP
	var fh := FLOOR_H + 0.25
	var high := floors * fh
	var front := z0 + d / 2.0
	var dx := ((p.door as Vector3) - (p.centre as Vector3)).dot(p.right)
	_pbox(data, p, Vector3(x0, g + high / 2.0, z0), Vector3(w, high, d), key, true, wall)
	_pbox(data, p, Vector3(x0, g + 0.25, z0), Vector3(w + 0.16, 0.5, d + 0.16), "house5", false, _painted(Color("d8cfc0")))   # the stone foot
	for i in range(1, floors + 1):   # a white band at every floor, a deep cornice at the top
		var last := i == floors
		_pbox(data, p, Vector3(x0, g + i * fh - (0.2 if last else 0.0), z0), Vector3(w + (0.9 if last else 0.3), 0.4 if last else 0.2, d + (0.9 if last else 0.3)), "door", last, white)
	if palace:
		for i in int(w / 0.7):       # little blocks under the cornice
			_pbox(data, p, Vector3(x0 - w / 2.0 + 0.35 + i * 0.7, g + high - 0.55, front + 0.16), Vector3(0.22, 0.28, 0.3), "door", false, white)
	for sx in [-1.0, 1.0]:           # corners
		for sz in [-1.0, 1.0]:
			if palace:
				for i in int(high / 0.8):
					_pbox(data, p, Vector3(x0 + sx * (w / 2.0 - 0.2), g + 0.6 + i * 0.8, z0 + sz * (d / 2.0 - 0.2)), Vector3(0.62 if i % 2 == 0 else 0.46, 0.7, 0.62 if i % 2 else 0.46) , "door", false, white)
			else:
				_pbox(data, p, Vector3(x0 + sx * (w / 2.0 - 0.1), g + high / 2.0, z0 + sz * (d / 2.0 - 0.1)), Vector3(0.36, high, 0.36), "door", false, white)
	# Bay windows on the front, clear of the door and of the way to it.
	var bays: Array[float] = []
	var turret := not palace and rng.randf() < 0.3 + 0.6 * rich
	var turret_x := x0 - signf(dx - x0) * (w / 2.0 - 0.3)
	var spots := maxi(int(w / 3.4), 3)
	for i in spots:
		var wx := x0 - w / 2.0 + w * (i + 0.5) / spots
		var by_door := absf(wx - dx) < 2.4
		if turret and absf(wx - turret_x) < 2.6:
			continue
		if not by_door and (i % 2 == 0 or not palace) and (bays.is_empty() or absf(wx - bays[-1]) > 4.6):
			bays.append(wx)
			_bay(data, p, Vector3(wx, g + 0.35, front), floors, fh, key, wall, white, accent if not palace else slate)
			continue
		for f in floors:
			if absf(wx - dx) < 1.75 or (f == 0 and by_door):   # (the balcony's own window is there)
				continue
			_window(data, p, Vector3(wx, g + f * fh + 1.95, front), 1.15, 1.9, 0, white, palace)
	for f in floors:                 # the other three sides
		for i in maxi(int(d / 3.6), 2):
			var z := z0 - d / 2.0 + d * (i + 0.5) / maxi(int(d / 3.6), 2)
			for sx in [-1, 1]:
				_window(data, p, Vector3(x0 + sx * w / 2.0, g + f * fh + 1.95, z), 1.1, 1.8, sx, white, palace)
		for i in spots:
			_window(data, p, Vector3(x0 - w / 2.0 + w * (i + 0.5) / spots, g + f * fh + 1.95, z0 - d / 2.0), 1.1, 1.8, 2, white, palace)
	# The porch: round columns, a roof with a balcony on it. (Not solid: the stop is right in front of it.)
	for sx in [-1.0, 1.0]:
		var foot := _at(p, Vector3(dx + sx * 1.6, g + 0.06, front + 1.5))
		data.turned(foot, [[0.26, 0.0], [0.26, 0.16], [0.17, 0.24], [0.15, 2.6], [0.2, 2.68], [0.27, 2.76], [0.27, 2.86]], "door", white, 10)
	_pbox(data, p, Vector3(dx, g + 3.08, front + 0.95), Vector3(4.0, 0.34, 2.0), "door", false, white)
	_railing(data, p, Vector3(dx - 1.9, g + 3.25, front + 1.85), Vector3(dx + 1.9, g + 3.25, front + 1.85), white)
	for sx in [-1.0, 1.0]:
		_railing(data, p, Vector3(dx + sx * 1.9, g + 3.25, front), Vector3(dx + sx * 1.9, g + 3.25, front + 1.85), white)
	_window(data, p, Vector3(dx, g + fh + 1.55, front), 1.3, 2.4, 0, white, palace)
	_pbox(data, p, Vector3(dx, g + 1.04, front + 0.06), Vector3(1.4, 2.08, 0.12), "door", false, _painted(door_color(p.door)))
	for sx in [-1.0, 1.0]:
		_pbox(data, p, Vector3(dx + sx * 0.8, g + 1.2, front + 0.08), Vector3(0.2, 2.4, 0.2), "door", false, white)
		_pbox(data, p, Vector3(dx + sx * 1.15, g + 2.0, front + 0.14), Vector3(0.18, 0.3, 0.18), "lamp", false)
	var top := g + high
	if palace:
		# A steep slate roof set back behind a balustrade, with dormers, and urns on its corners.
		var rise := 2.6
		_slopes(data, p, Vector3(x0, top, z0), w - 2.0, d - 2.0, w - 5.4, d - 5.4, rise, slate)
		for side: Array in [[Vector3(-1, 0, 1), Vector3(1, 0, 1)], [Vector3(-1, 0, -1), Vector3(1, 0, -1)], [Vector3(-1, 0, -1), Vector3(-1, 0, 1)], [Vector3(1, 0, -1), Vector3(1, 0, 1)]]:
			var half := Vector3(w / 2.0 + 0.1, 0, d / 2.0 + 0.1)
			_railing(data, p, Vector3(x0, top, z0) + (side[0] as Vector3) * half, Vector3(x0, top, z0) + (side[1] as Vector3) * half, white)
			var urn := _at(p, Vector3(x0, top, z0) + (side[0] as Vector3) * half)
			data.turned(urn, [[0.2, 0.0], [0.2, 0.95], [0.1, 1.05], [0.3, 1.4], [0.26, 1.55], [0.0, 1.7]], "door", white, 8)
		for i in 3 if w > 15.0 else 2:
			var n := 3 if w > 15.0 else 2
			var x := x0 + (i - (n - 1) / 2.0) * w * 0.26
			_pbox(data, p, Vector3(x, top + 1.0, z0 + d / 2.0 - 1.7), Vector3(1.5, 1.9, 1.8), key, false, wall)
			_window(data, p, Vector3(x, top + 1.05, z0 + d / 2.0 - 0.8), 0.8, 1.2, 0, white, false)
			_gable(data, p, Vector3(x, top + 1.95, z0 + d / 2.0 - 1.7), 1.9, 2.1, 0.7, false, slate, white)
		if rng.randf() < rich * 1.1 - 0.15:   # a dome in the middle
			var mid := _at(p, Vector3(x0, top + rise, z0))
			data.turned(mid, [[1.7, 0.0], [1.7, 1.5], [1.9, 1.6], [1.9, 1.75]], "door", white, 14)
			data.turned(mid + Vector3.UP * 1.75, [[1.75, 0.0], [1.62, 0.65], [1.24, 1.24], [0.67, 1.62], [0.16, 1.75], [0.1, 2.5], [0.0, 2.9]], "roof", _linear(Color(Color("5fa08c"), 0.5)), 14)
	else:
		# Steep gables: one along the house, one or two facing the street, their fronts scalloped in the accent colour.
		var rise := minf(d * 0.42, 4.6)
		_gable(data, p, Vector3(x0, top, z0), w + 0.9, d + 0.9, rise, true, slate, wall)
		var n := 2 if w > 14.0 else 1
		for i in n:
			var x := x0 + (0.0 if n == 1 else (i - 0.5) * w * 0.52)
			if turret and absf(x - turret_x) < 3.0:
				continue
			var gw := minf(w * 0.42, 5.6)
			_gable(data, p, Vector3(x, top, z0 + d / 4.0 + 0.45), gw, d / 2.0 + 0.7, rise * 0.86, false, slate, accent)
			_window(data, p, Vector3(x, top + rise * 0.3, front + 0.62), 0.8, 1.3, 0, white, true)
		for sx in [-1.0, 1.0]:
			if rng.randf() < 0.6:    # chimneys
				_pbox(data, p, Vector3(x0 + sx * w * 0.3, top + rise * 0.75, z0 - d * 0.2), Vector3(0.9, rise * 1.1, 0.7), "house1", false, _painted(Color("a86b59")))
				_pbox(data, p, Vector3(x0 + sx * w * 0.3, top + rise * 1.32, z0 - d * 0.2), Vector3(1.1, 0.18, 0.9), "door", false, white)
		if turret:
			var foot := _at(p, Vector3(turret_x, g, front - 0.4))
			var r := 1.9
			data.turned(foot, [[r, 0.0], [r, high + 1.6]], key, wall, 16, true)
			for f in floors + 1:
				var y := minf(f * fh, high + 1.6) if f > 0 else 0.35
				data.turned(foot + Vector3.UP * (y - 0.12), [[r, 0.0], [r + 0.14, 0.02], [r + 0.14, 0.24], [r, 0.26]], "door", white, 16)
			data.turned(foot + Vector3.UP * (high + 1.5), [[r, 0.0], [r + 0.35, 0.1], [r + 0.35, 0.3]], "door", white, 16)
			data.turned(foot + Vector3.UP * (high + 1.8), [[r + 0.45, 0.0], [r * 0.55, 2.2], [0.08, 4.6], [0.05, 5.4], [0.0, 5.6]], "roof", slate, 16)
			for f in floors:
				for a in [-0.75, 0.0, 0.75]:
					_round_window(data, p, Vector3(turret_x, g + f * fh + 1.95, front - 0.4), r, a - signf(dx - x0) * 0.35, white)


## A spot in a plot's own frame -> world (see _pbox).
static func _at(p: Dictionary, local: Vector3) -> Vector3:
	var o: Vector3 = p.centre
	return Vector3(o.x, 0.0, o.z) + (p.right as Vector3) * local.x + Vector3.UP * local.y + (p.front as Vector3) * local.z


## A white-framed window with crossbars, its middle at `at` on a wall: `side` 0 front, 2 back, -1 / 1 left / right.
static func _window(data: CityGen.CellData, p: Dictionary, at: Vector3, w: float, h: float, side: int, frame: Color, hood: bool) -> void:
	var out := Vector3(0, 0, 1) if side == 0 else (Vector3(0, 0, -1) if side == 2 else Vector3(side, 0, 0))
	var across := Vector3(1, 0, 0) if side == 0 or side == 2 else Vector3(0, 0, 1)
	var size := func(a: float, b: float, c: float) -> Vector3: return across * a + Vector3.UP * b + out.abs() * c
	_pbox(data, p, at + out * 0.03, size.call(w + 0.3, h + 0.3, 0.1), "door", false, frame)
	_pbox(data, p, at + out * 0.06, size.call(w, h, 0.1), "glass", false)
	_pbox(data, p, at + out * 0.08, size.call(0.07, h, 0.1), "door", false, frame)
	_pbox(data, p, at + out * 0.08, size.call(w, 0.07, 0.1), "door", false, frame)
	_pbox(data, p, at + out * 0.12 - Vector3.UP * (h / 2.0 + 0.17), size.call(w + 0.5, 0.12, 0.3), "door", false, frame)
	if hood:
		_pbox(data, p, at + out * 0.12 + Vector3.UP * (h / 2.0 + 0.24), size.call(w + 0.55, 0.16, 0.34), "door", false, frame)


## A tall pane on a turret, `a` round from straight ahead.
static func _round_window(data: CityGen.CellData, p: Dictionary, at: Vector3, r: float, a: float, frame: Color) -> void:
	var b := Basis(p.right, Vector3.UP, p.front) * Basis(Vector3.UP, a)
	var mid := _at(p, at)
	data.box(Transform3D(b, mid + b.z * (r - 0.03)), Vector3(1.05, 2.0, 0.12), "door", false, frame)
	data.box(Transform3D(b, mid + b.z * r), Vector3(0.8, 1.75, 0.12), "glass", false)
	data.box(Transform3D(b, mid + b.z * (r + 0.02)), Vector3(0.8, 0.07, 0.12), "door", false, frame)


## Bay windows one above the other: three panes standing out of the wall, a panel under each, a little roof on top.
static func _bay(data: CityGen.CellData, p: Dictionary, foot: Vector3, floors: int, fh: float, key: String, wall: Color, white: Color, cap: Color) -> void:
	var deep := 1.0
	var half := 1.55
	var inner := 0.95
	var top := floors * fh - 0.75
	var ring := func(y: float, more: float) -> Array:
		return [_at(p, foot + Vector3(-half - more, y, 0)), _at(p, foot + Vector3(-inner - more * 0.5, y, deep + more)),
			_at(p, foot + Vector3(inner + more * 0.5, y, deep + more)), _at(p, foot + Vector3(half + more, y, 0))]
	var shell := func(y0: float, y1: float, more: float, k: String, c: Color, solid: bool) -> void:
		var lo: Array = ring.call(y0, more)
		var hi: Array = ring.call(y1, more)
		for i in 3:
			var n := Vector3.UP.cross((lo[i + 1] as Vector3) - (lo[i] as Vector3)).normalized()
			n = n if n.dot(p.front) > 0.0 else -n
			data.face([lo[i], lo[i + 1], hi[i + 1], hi[i]], n, k, solid, c)
		data.face(hi, Vector3.UP, k, false, c)
		data.face(lo, Vector3.DOWN, k, false, c)
	shell.call(0.0, top, 0.0, key, wall, true)
	for f in floors:
		var y := f * fh
		shell.call(y + 0.75, y + 0.9, 0.12, "door", white, false)
		shell.call(y + 2.75, y + 2.9, 0.12, "door", white, false)
		var b := Basis(p.right, Vector3.UP, p.front)
		data.box(Transform3D(b, _at(p, foot + Vector3(0, y + 1.82, deep))), Vector3(inner * 2.0 - 0.2, 1.8, 0.1), "glass", false)
		for x in [-inner + 0.04, 0.0, inner - 0.04]:
			data.box(Transform3D(b, _at(p, foot + Vector3(x, y + 1.82, deep + 0.03))), Vector3(0.12, 1.9, 0.12), "door", false, white)
		for sx in [-1.0, 1.0]:
			var turned := b * Basis(Vector3.UP, sx * atan2(deep, half - inner))
			data.box(Transform3D(turned, _at(p, foot + Vector3(sx * (half + inner) / 2.0, y + 1.82, deep / 2.0))), Vector3(0.75, 1.8, 0.1), "glass", false)
	shell.call(top, top + 0.22, 0.25, "door", white, false)
	var lo: Array = ring.call(top + 0.22, 0.2)
	var tip := _at(p, foot + Vector3(0, top + 1.0, 0))
	for i in 3:
		var n := ((lo[i + 1] as Vector3) - (lo[i] as Vector3)).cross(tip - (lo[i] as Vector3)).normalized()
		data.face([lo[i], lo[i + 1], tip], n if n.y > 0.0 else -n, "roof", false, Color(cap, 0.75))


## A pitched roof `rise` high over a w x d floor, its ridge along the house or towards the street; its two ends are walls.
static func _gable(data: CityGen.CellData, p: Dictionary, at: Vector3, w: float, d: float, rise: float, along: bool, slate: Color, wall: Color) -> void:
	var c := func(x: float, y: float, z: float) -> Vector3: return _at(p, at + (Vector3(x * w / 2.0, y, z * d / 2.0) if along else Vector3(z * w / 2.0, y, x * d / 2.0)))
	for s in [-1.0, 1.0]:
		var pts := [c.call(-1.0, 0.0, s), c.call(1.0, 0.0, s), c.call(1.0, rise, 0.0), c.call(-1.0, rise, 0.0)]
		var n := ((pts[1] as Vector3) - (pts[0] as Vector3)).cross((pts[3] as Vector3) - (pts[0] as Vector3)).normalized()
		n = n if n.y > 0.0 else -n
		data.face(pts, n, "roof", true, slate)
		var end := [c.call(s, 0.0, -1.0), c.call(s, 0.0, 1.0), c.call(s, rise, 0.0)]
		var out: Vector3 = (p.right if along else p.front) * s
		data.face(end.map(func(v: Vector3) -> Vector3: return v - out * 0.35), out, "house3", false, wall)
		# White boards along the gable's edges.
		for k in 2:
			var a: Vector3 = end[k]
			var b: Vector3 = end[2]
			var down := Vector3.DOWN * 0.32
			data.face([a, b, b + down, a + down], out, "door", false, _painted(Color("fffaf0")))


## Four steep slopes and a flat top.
static func _slopes(data: CityGen.CellData, p: Dictionary, at: Vector3, w: float, d: float, w2: float, d2: float, rise: float, color: Color) -> void:
	var lo: Array = []
	var hi: Array = []
	for k: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		lo.append(_at(p, at + Vector3(k.x * w / 2.0, 0, k.y * d / 2.0)))
		hi.append(_at(p, at + Vector3(k.x * w2 / 2.0, rise, k.y * d2 / 2.0)))
	for i in 4:
		var j := (i + 1) % 4
		var n := ((lo[j] as Vector3) - (lo[i] as Vector3)).cross((hi[i] as Vector3) - (lo[i] as Vector3)).normalized()
		data.face([lo[i], lo[j], hi[j], hi[i]], n if n.y > 0.0 else -n, "roof", true, color)
	data.face(hi, Vector3.UP, "roof", true, color)


## A white balustrade between two spots.
static func _railing(data: CityGen.CellData, p: Dictionary, a: Vector3, b: Vector3, white: Color) -> void:
	var long := a.distance_to(b)
	var mid := (a + b) / 2.0
	var size := (b - a).abs()
	_pbox(data, p, mid + Vector3.UP * 0.8, size + Vector3(0.2, 0.12, 0.2), "door", false, white)
	_pbox(data, p, mid + Vector3.UP * 0.08, size + Vector3(0.18, 0.12, 0.18), "door", false, white)
	for i in int(long / 0.55) + 1:
		var u := float(i) / maxf(int(long / 0.55), 1.0)
		_pbox(data, p, a.lerp(b, u) + Vector3.UP * 0.44, Vector3(0.12, 0.66, 0.12), "door", false, white)


## A colour for the house materials: alpha 0 = "this one, not the material's own".
static func _painted(c: Color) -> Color:
	return Color(c.srgb_to_linear(), 0.0)


static func _shade(style: int, rng: RandomNumberGenerator) -> Color:
	var set_: Array = SHADES[style]
	return _painted(Color(str(set_[rng.randi() % set_.size()])))


## The front door's paint, from where the door is (Fares asks for the sliding door it puts there).
static func door_color(door: Vector3) -> Color:
	return Color(str(DOORS[absi(hash(Vector2i(roundi(door.x), roundi(door.z)))) % DOORS.size()]))


## The same for a doorway near `pos`: the nearest house's door.
static func door_color_at(pos: Vector3) -> Color:
	var best := INF
	var color := DOOR_COLOR
	for p: Dictionary in plots(Vector2i(roundi(pos.x / World.BLOCK), roundi(pos.z / World.BLOCK))):
		var door: Vector3 = p.door
		var dist := Vector2(door.x - pos.x, door.z - pos.z).length()
		if dist < best:
			best = dist
			color = door_color(door)
	return color


static func _linear(c: Color) -> Color:
	return Color(c.srgb_to_linear(), c.a)


## On the top roof: a chimney or an air conditioner in a back corner, often a row of tilted solar panels.
static func _on_roof(data: CityGen.CellData, p: Dictionary, at: Vector3, w: float, d: float, rng: RandomNumberGenerator) -> void:
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var corner := at + Vector3(side * (w / 2.0 - 1.2), 0, -d / 2.0 + 1.3)
	if rng.randf() < 0.5:
		_pbox(data, p, corner + Vector3(0, 0.7, 0), Vector3(0.8, 1.4, 0.8), "house1")
		_pbox(data, p, corner + Vector3(0, 1.46, 0), Vector3(1.0, 0.14, 1.0), "trim", false)
	else:
		_pbox(data, p, corner + Vector3(0, 0.45, 0), Vector3(1.3, 0.9, 0.9), "walk")
		_pbox(data, p, corner + Vector3(0, 0.92, 0), Vector3(0.8, 0.06, 0.6), "trim", false)
	if rng.randf() < 0.55:
		var r: Vector3 = p.right
		var f: Vector3 = p.front
		var origin: Vector3 = p.centre
		origin.y = 0.0
		for i in int((w - 4.0) / 2.6):
			var spot := origin + r * (at.x - side * (w / 2.0 - 1.8 - i * 2.6)) + Vector3.UP * (at.y + 0.42) + f * (at.z + d * 0.12)
			data.box(Transform3D(Basis(r, Vector3.UP, f) * Basis(Vector3.RIGHT, 0.3), spot), Vector3(2.4, 0.08, 1.6), "roof", false, _linear(SOLAR))


static func _suburb_details(data: CityGen.CellData, c: Vector3) -> void:
	var rng := data.rng
	rng.seed = hash(data.cell) ^ 6161
	# Street lamps on the north and west sidewalks (neighbours light the other sides).
	for i in 2:
		var t := -17.0 + i * 34.0
		_lamp(data, c + Vector3(t, GROUND_TOP, -World.BLOCK / 2.0 + ROAD + 0.6), Vector3.BACK)
		_lamp(data, c + Vector3(-World.BLOCK / 2.0 + ROAD + 0.6, GROUND_TOP, t), Vector3.RIGHT)
	# Centre-line dashes on the north and west roads.
	for i in 3:   # (the zebra crossings at the corners are painted by garden.gdshader)
		var t := -14.0 + i * 14.0
		data.box(Transform3D(Basis(), c + Vector3(t, GROUND_TOP + 0.07, -World.BLOCK / 2.0)), Vector3(5.0, 0.02, 0.3), "mark", false)
		data.box(Transform3D(Basis(), c + Vector3(-World.BLOCK / 2.0, GROUND_TOP + 0.07, t)), Vector3(0.3, 0.02, 5.0), "mark", false)
	for p in plots(data.cell):
		_garden(data, p, rng)


static func _lamp(data: CityGen.CellData, base: Vector3, out: Vector3) -> void:
	data.box(Transform3D(Basis(), base + Vector3(0, 3.5, 0)), Vector3(0.22, 7.0, 0.22), "pole")
	data.box(Transform3D(Basis(), base + Vector3(0, 6.9, 0) + out * 0.9), Vector3(0.18, 0.15, 0.18) + out.abs() * 1.6, "pole", false)
	data.box(Transform3D(Basis(), base + Vector3(0, 6.75, 0) + out * 1.6), Vector3(0.6, 0.12, 0.6), "lamp", false)


const NO_FLOWERS := Color(1, 1, 1, 0)


static func _garden(data: CityGen.CellData, p: Dictionary, rng: RandomNumberGenerator) -> void:
	var hf: float = p.hf
	var hr: float = p.hr
	var origin: Vector3 = p.centre
	origin.y = 0.0   # palms add GROUND_TOP themselves (see _pbox)
	var r: Vector3 = p.right
	var f: Vector3 = p.front
	var door: Vector3 = p.door
	var dx := (door - origin).dot(r)
	# Hedge round the plot, with a gap for the driveway at the front.
	var hh := 1.1
	_pbox(data, p, Vector3(0, GROUND_TOP + hh / 2.0, -hf + 0.4), Vector3(hr * 2.0, hh, 0.8), "plant", true, NO_FLOWERS)
	for sx in [-1.0, 1.0]:
		_pbox(data, p, Vector3(sx * (hr - 0.4), GROUND_TOP + hh / 2.0, 0), Vector3(0.8, hh, hf * 2.0), "plant", true, NO_FLOWERS)
	var gap0 := dx - 3.0
	var gap1 := dx + 3.0
	if gap0 > -hr:
		_pbox(data, p, Vector3((-hr + gap0) / 2.0, GROUND_TOP + hh / 2.0, hf - 0.4), Vector3(gap0 + hr, hh, 0.8), "plant", true, NO_FLOWERS)
	if gap1 < hr:
		_pbox(data, p, Vector3((gap1 + hr) / 2.0, GROUND_TOP + hh / 2.0, hf - 0.4), Vector3(hr - gap1, hh, 0.8), "plant", true, NO_FLOWERS)
	_borders(data, p, rng, dx)
	# Palms and trees in the yards, clear of the house, the driveway and the taxi stop.
	var h: Dictionary = p.house
	var hp: Vector3 = h.pos
	var hs: Vector3 = h.size
	var hx := (hp - origin).dot(r)
	var hz := (hp - origin).dot(f)
	var pad: Vector3 = p.pad
	var placed := 0
	var pool := _pool(p, hx, hz, hs.x, hs.z)
	var rich := wealth(origin)
	var wanted := rng.randi_range(2, 4) + roundi(9.0 * rich)
	for attempt in 36:
		if placed >= wanted:
			break
		var lx := rng.randf_range(-hr + 2.0, hr - 2.0)
		var lz := rng.randf_range(-hf + 2.0, hf - 2.0)
		if absf(lx - hx) < hs.x / 2.0 + 2.5 and absf(lz - hz) < hs.z / 2.0 + 3.5:
			continue
		if absf(lx - dx) < 5.0 and lz > hz:
			continue   # driveway
		if pool.grow(1.8).has_point(Vector2(lx, lz)):
			continue
		var world := origin + r * lx + f * lz
		if Vector2(world.x - pad.x, world.z - pad.z).length() < 9.0:
			continue
		var foot := world + Vector3(0, GROUND_TOP, 0)
		match rng.randi() % 5:
			0, 1:
				_palm(data, foot, rng)
			2:
				_tree(data, foot, rng)
			_:
				_bush(data, foot, rng.randf_range(0.8, 1.3), rng)
		placed += 1


## A flower colour and how thickly it flowers, for the "plant" material.
static func _flower(rng: RandomNumberGenerator, share: float) -> Color:
	return Color(Color(str(FLOWERS[rng.randi() % FLOWERS.size()])).srgb_to_linear(), share)


## Something that isn't in a stop's or station's way.
static func _clear(data: CityGen.CellData, at: Vector3, r: float) -> bool:
	var box := AABB(at - Vector3(r, 0, r), Vector3(r * 2.0, 2.0, r * 2.0))
	for zone in data.keep_clear:
		if zone.intersects(box):
			return false
	return true


## A rounded bush, most of them in flower: two or three lumps grown together.
static func _bush(data: CityGen.CellData, at: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	if not _clear(data, at, r):
		return
	var color := _flower(rng, rng.randf_range(0.35, 0.75)) if rng.randf() < 0.75 else NO_FLOWERS
	for i in rng.randi_range(2, 3):
		var a := rng.randf() * TAU
		var k := rng.randf_range(0.65, 1.0) * r
		data.blob(at + Vector3(cos(a), 0, sin(a)) * r * 0.45 + Vector3.UP * k * 0.55, Vector3(k, k * 0.85, k), "plant", color, 0.1, 10, 6)
	data.soften(AABB(at - Vector3(r, 0.0, r) * 0.9, Vector3(r * 1.8, r * 1.2, r * 1.8)))


## A tree with a crown of a few lumps; some are all in blossom (pink cherry, violet jacaranda, white).
static func _tree(data: CityGen.CellData, at: Vector3, rng: RandomNumberGenerator) -> void:
	if not _clear(data, at, 1.6):
		return
	var color := NO_FLOWERS
	if rng.randf() < 0.6:
		color = Color(Color(str(["ff9ec7", "9d7bf0", "fff2f4"][rng.randi() % 3])).srgb_to_linear(), 0.95)
	var high := rng.randf_range(2.4, 3.6)
	data.turned(at, [[0.26, 0.0], [0.17, high * 0.5], [0.13, high + 0.6]], "trunk", Color.WHITE, 7, true)
	for i in 5:
		var a := TAU * i / 5.0 + rng.randf()
		var k := rng.randf_range(1.1, 1.6)
		var out := 0.0 if i == 0 else 1.1
		data.blob(at + Vector3(cos(a) * out, high + 0.7 + (0.9 if i == 0 else rng.randf_range(-0.2, 0.5)), sin(a) * out), Vector3(k, k * 0.8, k), "plant", color, 0.18, 8, 5)


## Beds of flowers along the front of the house and both sides of the driveway, cone-shaped evergreens by the porch,
## stone posts with lamps at the gate, tufts of longer grass by the hedges.
static func _borders(data: CityGen.CellData, p: Dictionary, rng: RandomNumberGenerator, dx: float) -> void:
	var hf: float = p.hf
	var hr: float = p.hr
	var size: Vector3 = p.house.size
	var hx := ((p.house.pos as Vector3) - (p.centre as Vector3)).dot(p.right)
	var front := ((p.door as Vector3) - (p.centre as Vector3)).dot(p.front)
	var g := GROUND_TOP
	var rich := wealth(p.centre)
	var colors := [_flower(rng, 0.85), _flower(rng, 0.85), NO_FLOWERS]
	if rich > 0.6 and villa(p) != Villa.MODERN:
		_fountain(data, p, dx, front, hx, size)
	var x := hx - size.x / 2.0 + 0.6
	while x < hx + size.x / 2.0 - 0.3:
		var r := rng.randf_range(0.42, 0.62)
		var at := _at(p, Vector3(x, g + r * 0.45, front + 1.75 + rng.randf_range(-0.12, 0.12)))
		if absf(x - dx) > 3.4 and _clear(data, at, r) and rng.randf() < 0.3 + rich:
			data.blob(at, Vector3(r, r * 0.95, r), "bloom", colors[rng.randi() % 3], 0.14, 6, 4)
		x += r * 1.5
	var z := front + 3.0
	while z < hf - 1.6:
		for sx in [-1.0, 1.0]:
			var r := rng.randf_range(0.24, 0.34)
			var at := _at(p, Vector3(dx + sx * 2.65, g + r * 0.4, z))
			if rich > 0.25 and _clear(data, at, r):
				data.blob(at, Vector3(r, r, r), "bloom", colors[0 if sx < 0.0 else 1], 0.12, 6, 3)
		z += 0.75
	for sx in [-1.0, 1.0]:
		var foot := _at(p, Vector3(dx + sx * 2.9, g, front + 0.9))
		if rich > 0.35 and _clear(data, foot, 0.5):
			data.turned(foot, [[0.34, 0.0], [0.42, 0.45], [0.36, 0.5]], "door", FRAME, 8)
			data.turned(foot + Vector3.UP * 0.45, [[0.1, 0.0], [0.5, 0.25], [0.34, 1.2], [0.0, 2.3]], "bloom", NO_FLOWERS, 9)
		var post := Vector3(dx + sx * 3.1, g, hf - 0.4)
		if rich < 0.35:
			continue
		_pbox(data, p, post + Vector3.UP * 0.85, Vector3(0.6, 1.7, 0.6), "house5", true, _painted(Color("d8cfc0")))
		_pbox(data, p, post + Vector3.UP * 1.76, Vector3(0.78, 0.14, 0.78), "door", false, FRAME)
		_pbox(data, p, post + Vector3.UP * 2.0, Vector3(0.3, 0.34, 0.3), "lamp", false)
	for i in 46:                     # grass left long along the hedges
		var edge := rng.randi() % 3
		var u := rng.randf_range(-1.0, 1.0)
		var local := Vector3(u * (hr - 1.2), g, -hf + rng.randf_range(0.9, 1.5)) if edge == 0 else Vector3((hr - rng.randf_range(0.9, 1.5)) * (1.0 if edge == 1 else -1.0), g, u * (hf - 1.2))
		var foot := _at(p, local)
		for k in 4:
			var a := rng.randf() * TAU
			var side := Vector3(cos(a), 0, sin(a)) * 0.035
			var tip := foot + Vector3(cos(a + 1.3) * 0.16, rng.randf_range(0.3, 0.55), sin(a + 1.3) * 0.16)
			data.face([foot - side, foot + side, tip], Vector3(sin(a), 0.6, cos(a)).normalized(), "bloom", false, NO_FLOWERS)


## A round two-tier fountain on the front lawn, on the side with more room, off the driveway and the pool.
static func _fountain(data: CityGen.CellData, p: Dictionary, dx: float, front: float, hx: float, size: Vector3) -> void:
	var side := -1.0 if dx > hx else 1.0
	var spot := Vector2(dx + side * 9.0, front + 6.5)
	var hz := ((p.house.pos as Vector3) - (p.centre as Vector3)).dot(p.front)
	var at := _at(p, Vector3(spot.x, GROUND_TOP, spot.y))
	if absf(spot.x) > float(p.hr) - 3.2 or spot.y > float(p.hf) - 3.2 or not _clear(data, at, 2.4) or _pool(p, hx, hz, size.x, size.z).grow(3.2).has_point(spot):
		return
	data.turned(at, [[2.1, 0.0], [2.1, 0.55], [2.2, 0.6], [2.2, 0.7], [1.85, 0.7], [1.85, 0.3]], "door", FRAME, 18, true)
	data.turned(at, [[1.86, 0.5], [0.0, 0.52]], "pool", Color.WHITE, 18)
	data.turned(at, [[0.34, 0.4], [0.2, 0.8], [0.2, 1.4], [0.95, 1.7], [0.98, 1.78], [0.85, 1.78]], "door", FRAME, 14)
	data.turned(at, [[0.86, 1.74], [0.0, 1.76]], "pool", Color.WHITE, 14)
	data.turned(at, [[0.13, 1.7], [0.08, 2.2], [0.17, 2.3], [0.0, 2.5]], "door", FRAME, 8)


## A palm: a ringed, slightly bent trunk swelling at the foot, a crown of arched feathery fronds, dry ones hanging, coconuts.
static func _palm(data: CityGen.CellData, base: Vector3, rng: RandomNumberGenerator) -> void:
	if not _clear(data, base, 1.0):
		return
	var height := rng.randf_range(7.0, 12.0)
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.6, 1.8)
	var spine: Array[Vector3] = []
	var steps := 7
	for i in steps + 1:
		var u := float(i) / steps
		spine.append(base + Vector3.UP * height * u + lean * u * u)
	var sides := 8
	var wide := func(u: float) -> float: return 0.17 + 0.2 * pow(1.0 - u, 6.0) + 0.05 * (1.0 - u)
	var acc: CityGen.Accum = data._acc("trunk")
	for i in steps:
		for s in sides:
			var pts := []
			for k: Vector2i in [Vector2i(s, i), Vector2i(s + 1, i), Vector2i(s + 1, i + 1), Vector2i(s, i + 1)]:
				var n := Vector3(cos(TAU * k.x / sides), 0, sin(TAU * k.x / sides))
				pts.append([spine[k.y] + n * float(wide.call(float(k.y) / steps)), n])
			for k: int in [0, 1, 2, 0, 2, 3]:
				acc.verts.append(pts[k][0])
				acc.normals.append(pts[k][1])
				acc.colors.append(Color.WHITE)
				if i < 3:
					data.faces.append(pts[k][0])
	var top := spine[-1]
	for i in 4:
		var a := TAU * i / 4.0
		data.blob(top + Vector3(cos(a) * 0.24, -0.2, sin(a) * 0.24), Vector3.ONE * 0.16, "trunk", Color.WHITE, 0.0, 6, 4)
	for k in 17:
		var low := k >= 13       # the oldest hang down
		var yaw := TAU * k / (4.0 if low else 13.0) + rng.randf_range(-0.2, 0.2)
		var up: float = rng.randf_range(-1.25, -0.95) if low else [0.95, 0.35, 0.0][k % 3] + rng.randf_range(-0.12, 0.12)
		_frond(data, top, yaw, up, rng.randf_range(2.6, 3.4) if low else rng.randf_range(3.4, 4.4))


## One frond: a folded leaf `long` m along an arch that starts `up` rad above level and bends down.
static func _frond(data: CityGen.CellData, from: Vector3, yaw: float, up: float, long: float) -> void:
	var out := Vector3(cos(yaw), 0, sin(yaw))
	var side := Vector3(-sin(yaw), 0, cos(yaw))
	var steps := 5
	var at := from
	var angle := up
	var rows := []
	for i in steps + 1:
		var u := float(i) / steps
		var dir := out * cos(angle) + Vector3.UP * sin(angle)
		var over := Vector3.UP * cos(angle) - out * sin(angle)
		var half := 0.62 * sin(PI * clampf(u * 0.82 + 0.16, 0.0, 1.0)) + 0.06
		rows.append([at, at - side * half - over * half * 0.45, at + side * half - over * half * 0.45, over, u])
		at += dir * long / steps
		angle -= 0.36
	for i in steps:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for s in [1, 2]:
			var x := -1.0 if s == 1 else 1.0
			var n := ((a[3] as Vector3) + side * x * 0.45).normalized()
			data.face([a[0], a[s], b[s], b[0]], n, "frond", false, Color.WHITE, [Vector2(0, a[4]), Vector2(x, a[4]), Vector2(x, b[4]), Vector2(0, b[4])])


## Sand height at `z`: flat, then down under the waterline.
static func sand_height(z: float) -> float:
	return lerpf(GROUND_TOP, BEACH_DEEP, clampf((z - (World.SEA_Z - BEACH_SLOPE)) / (BEACH_SLOPE * 2.0), 0.0, 1.0))


## Beach cells: sand sloping into the sea (sea plane: Coast), parasols and loungers, a lifeguard hut.
static func _beach(data: CityGen.CellData, c: Vector3) -> void:
	var b := World.BLOCK
	if data.kind == CityGen.Kind.SHELL:
		# Sand in 10 m strips (north to south), each tilted to follow the slope.
		for i in 7:
			var z0 := c.z - b / 2.0 + i * 10.0
			var y0 := sand_height(z0)
			var y1 := sand_height(z0 + 10.0)
			var tilt := atan2(y0 - y1, 10.0)
			var mid := Vector3(c.x, (y0 + y1) / 2.0 - 0.5, z0 + 5.0)
			data.box(Transform3D(Basis(Vector3.RIGHT, -tilt), mid), Vector3(b, 1.0, 10.05 / cos(tilt)), "sand")
		return
	var rng := data.rng
	rng.seed = hash(data.cell) ^ 9090
	for i in rng.randi_range(2, 5):
		var p := c + Vector3(rng.randf_range(-30, 30), 0, rng.randf_range(-30, 30))
		if p.z > World.SEA_Z - 15.0:
			continue
		p.y = sand_height(p.z)
		# Parasol: pole and a flat striped-ish top, two loungers.
		data.box(Transform3D(Basis(), p + Vector3(0, 1.3, 0)), Vector3(0.1, 2.6, 0.1), "pole", false)
		data.box(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p + Vector3(0, 2.6, 0)), Vector3(2.8, 0.12, 2.8),
			HOUSE_KEYS[rng.randi() % HOUSE_KEYS.size()], false)
		for sx in [-1.0, 1.0]:
			data.box(Transform3D(Basis(), p + Vector3(sx * 1.0, 0.3, 1.2)), Vector3(0.7, 0.2, 1.9), "walk", false)
	if rng.randf() < 0.3:
		var hut := c + Vector3(rng.randf_range(-20, 20), 0, 0)
		hut.z = minf(hut.z, World.SEA_Z - 30.0)
		hut.y = sand_height(hut.z)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				data.box(Transform3D(Basis(), hut + Vector3(sx * 1.2, 1.5, sz * 1.2)), Vector3(0.15, 3.0, 0.15), "trunk")
		data.box(Transform3D(Basis(), hut + Vector3(0, 4.0, 0)), Vector3(3.0, 2.0, 3.0), "house2")
		data.box(Transform3D(Basis(), hut + Vector3(0, 5.15, 0)), Vector3(3.6, 0.3, 3.6), "trim")


## Between the smog bank and the suburbs: dusty open ground, a cracked road grid, junk, and a
## white wall round the suburbs on their north side.
static func _wasteland(data: CityGen.CellData, c: Vector3) -> void:
	var b := World.BLOCK
	if data.kind == CityGen.Kind.SHELL:
		data.box(Transform3D(Basis(), c + Vector3(0, GROUND_TOP / 2.0, 0)), Vector3(b, GROUND_TOP, b), "dirt")
		for e in [Vector3.FORWARD, Vector3.LEFT]:
			var along_x := absf(e.z) > 0.5
			var size_road := Vector3(b, 0.06, ROAD * 2.0) if along_x else Vector3(ROAD * 2.0, 0.06, b)
			data.box(Transform3D(Basis(), c + e * (b / 2.0) + Vector3(0, GROUND_TOP + 0.03, 0)), size_road, "road", false)
		# The suburbs' wall: along the last wasteland row's south side, 4 m high, gaps at the roads.
		if (data.cell.y + 1) * b > World.SUBURB_Z:
			var z := c.z + b / 2.0 - ROAD - 1.0
			data.box(Transform3D(Basis(), Vector3(c.x, GROUND_TOP + 2.0, z)), Vector3(b - ROAD * 2.0 - 4.0, 4.0, 0.6), "house0")
			data.box(Transform3D(Basis(), Vector3(c.x, GROUND_TOP + 4.1, z)), Vector3(b - ROAD * 2.0 - 3.6, 0.3, 0.9), "trim")
		return
	var rng := data.rng
	rng.seed = hash(data.cell) ^ 3131
	for i in rng.randi_range(3, 7):
		var p := c + Vector3(rng.randf_range(-28, 28), GROUND_TOP, rng.randf_range(-28, 28))
		var s := Vector3(rng.randf_range(1.0, 4.0), rng.randf_range(0.6, 2.2), rng.randf_range(1.0, 6.0))
		var rot := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.2))
		data.box(Transform3D(rot, p + Vector3(0, s.y / 2.0, 0)), s, "rust" if rng.randf() < 0.4 else "trim")
