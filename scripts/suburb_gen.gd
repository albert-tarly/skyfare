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
## Kinds: SHELL = ground, roads, houses, pools (seen from far away); DETAIL = palms, hedges, lamps.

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

const HOUSE_KEYS := ["house0", "house1", "house2", "house3"]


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


## Box in a plot's own frame: x along `right`, y up, z along `front`.
static func _pbox(data: CityGen.CellData, p: Dictionary, local: Vector3, size: Vector3, key: String, solid := true) -> void:
	var r: Vector3 = p.right
	var f: Vector3 = p.front
	var b := Basis(r, Vector3.UP, f)
	var origin: Vector3 = p.centre
	origin.y = 0.0   # `local` heights already count from 0 (they add GROUND_TOP themselves): the plot
	                 # centre sits on the lawn, so using it as is lifted every house part 0.3 m too high
	data.box(Transform3D(b, origin + r * local.x + Vector3.UP * local.y + f * local.z), size, key, solid)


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
	# Floors: the ground floor, then smaller upper floors pushed forward (cantilevered) or back.
	for i in floors:
		var fw := w * (1.0 if i == 0 else (0.82 if i == 1 else 0.6))
		var fd := d * (1.0 if i == 0 else 0.85)
		var shift := 0.0 if i == 0 else (1.6 if i == 1 else -1.5)
		var y := GROUND_TOP + i * FLOOR_H
		var off := (w - fw) / 2.0 * (1.0 if i % 2 == 1 else -1.0) * float(p.side)
		_pbox(data, p, Vector3(x0 + off, y + FLOOR_H / 2.0, z0 + shift), Vector3(fw, FLOOR_H, fd), key)
		# Roof slab overhanging a little, darker.
		_pbox(data, p, Vector3(x0 + off, y + FLOOR_H + 0.12, z0 + shift + 0.3), Vector3(fw + 0.8, 0.25, fd + 1.4), "trim")
		# Big window band on the front, small ones on the sides.
		var front_z := z0 + shift + fd / 2.0 + 0.04
		var gw := fw * (0.55 if i == 0 else 0.75)
		var gx := x0 + off - float(p.side) * (fw - gw) / 2.0 * 0.6
		_pbox(data, p, Vector3(gx, y + 1.65, front_z), Vector3(gw, 2.1, 0.1), "glass", false)
		for sx in [-1.0, 1.0]:
			_pbox(data, p, Vector3(x0 + off + sx * (fw / 2.0 + 0.04), y + 1.8, z0 + shift), Vector3(0.1, 1.3, fd * 0.4), "glass", false)
		# Back windows.
		_pbox(data, p, Vector3(x0 + off, y + 1.7, z0 + shift - fd / 2.0 - 0.04), Vector3(fw * 0.5, 1.6, 0.1), "glass", false)
	# Front door with a little canopy, and the driveway from the door to the road.
	var door: Vector3 = p.door
	var dx := (door - origin).dot(r)
	var dz := z0 + d / 2.0
	# (as high as the sliding door Fares puts in its place at a stop: Fares.DOOR_HIGH)
	_pbox(data, p, Vector3(dx, GROUND_TOP + 1.04, dz + 0.06), Vector3(1.4, 2.08, 0.12), "door", false)
	# Not solid: it would block the taxi stop right in front of the door (Fares._is_clear).
	_pbox(data, p, Vector3(dx, GROUND_TOP + 2.9, dz + 1.0), Vector3(3.0, 0.2, 2.0), "trim", false)
	var drive_len := hf + WALK - dz
	_pbox(data, p, Vector3(dx, (GROUND_TOP + PATH_TOP) / 2.0, dz + drive_len / 2.0), Vector3(4.5, PATH_TOP - GROUND_TOP, drive_len), "drive", false)
	# Pool: beside the driveway on the far side of the front yard, or behind a big house.
	if p.pool:
		var back_gap := z0 - d / 2.0 + hf   # space behind the house
		if back_gap > 9.0:
			_pbox(data, p, Vector3(x0, GROUND_TOP + 0.02, -hf + back_gap / 2.0), Vector3(minf(w * 0.6, 12.0), 0.06, back_gap - 4.0), "pool", false)
		else:
			var px := dx - float(p.side) * minf(w / 2.0, float(p.hr) - 4.0)
			_pbox(data, p, Vector3(px, GROUND_TOP + 0.02, dz + 9.0), Vector3(4.5, 0.06, 7.5), "pool", false)
			_pbox(data, p, Vector3(px, GROUND_TOP + 0.01, dz + 9.0), Vector3(6.0, 0.04, 9.0), "walk", false)


static func _suburb_details(data: CityGen.CellData, c: Vector3) -> void:
	var rng := data.rng
	rng.seed = hash(data.cell) ^ 6161
	# Street lamps on the north and west sidewalks (neighbours light the other sides).
	for i in 2:
		var t := -17.0 + i * 34.0
		_lamp(data, c + Vector3(t, GROUND_TOP, -World.BLOCK / 2.0 + ROAD + 0.6), Vector3.BACK)
		_lamp(data, c + Vector3(-World.BLOCK / 2.0 + ROAD + 0.6, GROUND_TOP, t), Vector3.RIGHT)
	# Centre-line dashes on the north and west roads.
	for i in 5:
		var t := -28.0 + i * 14.0
		data.box(Transform3D(Basis(), c + Vector3(t, GROUND_TOP + 0.07, -World.BLOCK / 2.0)), Vector3(5.0, 0.02, 0.3), "mark", false)
		data.box(Transform3D(Basis(), c + Vector3(-World.BLOCK / 2.0, GROUND_TOP + 0.07, t)), Vector3(0.3, 0.02, 5.0), "mark", false)
	for p in plots(data.cell):
		_garden(data, p, rng)


static func _lamp(data: CityGen.CellData, base: Vector3, out: Vector3) -> void:
	data.box(Transform3D(Basis(), base + Vector3(0, 3.5, 0)), Vector3(0.22, 7.0, 0.22), "pole")
	data.box(Transform3D(Basis(), base + Vector3(0, 6.9, 0) + out * 0.9), Vector3(0.18, 0.15, 0.18) + out.abs() * 1.6, "pole", false)
	data.box(Transform3D(Basis(), base + Vector3(0, 6.75, 0) + out * 1.6), Vector3(0.6, 0.12, 0.6), "lamp", false)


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
	_pbox(data, p, Vector3(0, GROUND_TOP + hh / 2.0, -hf + 0.4), Vector3(hr * 2.0, hh, 0.8), "hedge")
	for sx in [-1.0, 1.0]:
		_pbox(data, p, Vector3(sx * (hr - 0.4), GROUND_TOP + hh / 2.0, 0), Vector3(0.8, hh, hf * 2.0), "hedge")
	var gap0 := dx - 3.0
	var gap1 := dx + 3.0
	if gap0 > -hr:
		_pbox(data, p, Vector3((-hr + gap0) / 2.0, GROUND_TOP + hh / 2.0, hf - 0.4), Vector3(gap0 + hr, hh, 0.8), "hedge")
	if gap1 < hr:
		_pbox(data, p, Vector3((gap1 + hr) / 2.0, GROUND_TOP + hh / 2.0, hf - 0.4), Vector3(hr - gap1, hh, 0.8), "hedge")
	# Palms in the yards, clear of the house, the driveway and the taxi stop.
	var h: Dictionary = p.house
	var hp: Vector3 = h.pos
	var hs: Vector3 = h.size
	var hx := (hp - origin).dot(r)
	var hz := (hp - origin).dot(f)
	var pad: Vector3 = p.pad
	var placed := 0
	var wanted := rng.randi_range(2, 4)
	for attempt in 14:
		if placed >= wanted:
			break
		var lx := rng.randf_range(-hr + 2.0, hr - 2.0)
		var lz := rng.randf_range(-hf + 2.0, hf - 2.0)
		if absf(lx - hx) < hs.x / 2.0 + 2.5 and absf(lz - hz) < hs.z / 2.0 + 3.5:
			continue
		if absf(lx - dx) < 5.0 and lz > hz:
			continue   # driveway
		var world := origin + r * lx + f * lz
		if Vector2(world.x - pad.x, world.z - pad.z).length() < 9.0:
			continue
		_palm(data, world + Vector3(0, GROUND_TOP, 0), rng)
		placed += 1


static func _palm(data: CityGen.CellData, base: Vector3, rng: RandomNumberGenerator) -> void:
	var height := rng.randf_range(7.0, 12.0)
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.6, 1.8)
	var segs := 5
	var prev := base
	var top := base
	for i in segs:
		var u := float(i + 1) / segs
		top = base + Vector3.UP * height * u + lean * u * u
		var mid := (prev + top) / 2.0
		var b := Basis(Quaternion(Vector3.UP, (top - prev).normalized()))
		var w := lerpf(0.45, 0.3, u)
		data.box(Transform3D(b, mid), Vector3(w, prev.distance_to(top) + 0.05, w), "trunk", i < 2)
		prev = top
	for k in 7:
		var yaw := TAU * k / 7.0 + rng.randf_range(-0.2, 0.2)
		var droop := rng.randf_range(0.35, 0.7)
		var b2 := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, droop)
		var tip := b2 * Vector3(0, 0, 2.2)
		data.box(Transform3D(b2, top + tip), Vector3(0.9, 0.06, 4.4), "leaf", false)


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
