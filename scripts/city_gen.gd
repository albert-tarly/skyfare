class_name CityGen
extends RefCounted
## Pure, thread-safe city generation: turns a grid cell into raw triangle data.
## No scene-tree access here, so it can run on worker threads. The streamer turns the result
## into meshes and collision on the main thread.
##
## Two kinds of data per cell:
## - SHELL: the tower itself
## - DETAIL: obstacles. The smog is packed with them; above the smog only small protrusions
##   that never reach the traffic lanes.

enum Kind { SHELL, DETAIL }

# Above the smog nothing may reach closer than this to the cell centre line (keeps lanes clear).
const LANE_CLEAR_REACH := World.BLOCK / 2.0 - 6.0 - 2.8

# Face axes (normal, u, v) with u × v = normal.
const FACE_AXES := [
	[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
]


const PAINTED := ["roof", "door", "plant", "bloom", "trunk"]   # besides the walls and signs: their material reads the colour


class Accum:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()        # walls, houses, roofs, signs: white = the material's own, see TRIM
	var uvs := PackedVector2Array()         # signs only
	var uv2s := PackedVector2Array()


const SOFT := ["lawn", "plant"]   # materials the taxi springs off unhurt (owner, 2027-01-01)

class CellData:
	var cell: Vector2i
	var kind: int
	var surfaces := {}                      # material key -> Accum
	var faces := PackedVector3Array()       # collision triangles
	var soft := PackedVector3Array()        # the same for what gives way: lawns, hedges, bushes (SOFT; Car.brushed)
	var lawn := PackedVector3Array()        # ... the lawn by itself: a pool lets the taxi through it (Car._pools)
	var labels: Array = []                  # [Transform3D, brand data (StopNames.brand), width, height, neon colour, letters: a number in CityStreamer.SIGN_FONTS]
	var keep_clear: Array[AABB] = []
	var rng := RandomNumberGenerator.new()

	## `color`: for the wall and roof materials, which read it (TRIM).
	## False if something keeps the place clear.
	func box(xform: Transform3D, size: Vector3, key: String, solid := true, color := Color.WHITE) -> bool:
		var aabb := xform * AABB(-size / 2.0, size)
		for zone in keep_clear:
			if zone.intersects(aabb):
				return false
		var acc: Accum = surfaces.get(key)
		if acc == null:
			acc = Accum.new()
			surfaces[key] = acc
		var h := size / 2.0
		var board := key == "sign"
		var painted := board or key.begins_with("wall") or key.begins_with("house") or key in PAINTED
		for f in FACE_AXES:
			var n: Vector3 = f[0]
			var u: Vector3 = f[1]
			var v: Vector3 = f[2]
			var c := n * h
			var uu := u * h
			var vv := v * h
			var p0 := xform * (c - uu - vv)
			var p1 := xform * (c + uu - vv)
			var p2 := xform * (c + uu + vv)
			var p3 := xform * (c - uu + vv)
			var wn := (xform.basis * n).normalized()
			# Godot treats clockwise triangles as front faces.
			for p in [p0, p2, p1, p0, p3, p2]:
				acc.verts.append(p)
				acc.normals.append(wn)
				if painted:
					acc.colors.append(color)
				if board:   # metres from the middle of this face, and half its size
					var q: Vector3 = xform.affine_inverse() * p
					acc.uvs.append(Vector2(q.z if absf(n.x) > 0.5 else q.x, q.z if absf(n.y) > 0.5 else q.y))
					acc.uv2s.append(Vector2(h.z if absf(n.x) > 0.5 else h.x, h.z if absf(n.y) > 0.5 else h.y))
				if solid and key in SOFT:
					(lawn if key == "lawn" else soft).append(p)
				elif solid:
					faces.append(p)
		return true

	## Something soft to bump into, without a picture of its own (a bush: its lumps are only drawn).
	func soften(b: AABB) -> void:
		for f in FACE_AXES:
			var c: Vector3 = b.get_center() + (f[0] as Vector3) * b.size / 2.0
			var u: Vector3 = (f[1] as Vector3) * b.size / 2.0
			var v: Vector3 = (f[2] as Vector3) * b.size / 2.0
			soft.append_array([c - u - v, c + u + v, c + u - v, c - u - v, c - u + v, c + u + v])

	## A flat many-cornered face, its corners in order round it, seen from the side `normal` points to.
	func face(points: Array, normal: Vector3, key: String, solid := false, color := Color.WHITE, uvs := []) -> void:
		var acc: Accum = _acc(key)
		var turned := ((points[1] as Vector3) - (points[0] as Vector3)).cross((points[2] as Vector3) - (points[0] as Vector3)).dot(normal) > 0.0
		for i in range(1, points.size() - 1):
			for k: int in ([0, i + 1, i] if turned else [0, i, i + 1]):
				acc.verts.append(points[k])
				acc.normals.append(normal)
				acc.colors.append(color)
				if not uvs.is_empty():
					acc.uvs.append(uvs[k])
					acc.uv2s.append(Vector2.ZERO)
				if solid:
					faces.append(points[k])

	## A lumpy ball (bushes, tree crowns): `radii` each way, `lumps` = how uneven (0 = smooth).
	func blob(at: Vector3, radii: Vector3, key: String, color: Color, lumps := 0.15, sides := 8, rings := 5) -> void:
		var acc: Accum = _acc(key)
		var spot := func(i: int, j: int) -> Array:
			var a := TAU * float(i % sides) / sides + (0.4 if j % 2 == 1 else 0.0)
			var b := PI * float(j) / rings
			var n := Vector3(sin(b) * cos(a), cos(b), sin(b) * sin(a))
			var bump := 1.0
			if j > 0 and j < rings:
				bump += lumps * (float(hash(Vector3i(roundi(at.x * 10.0) + i % sides, j, roundi(at.z * 10.0))) % 1000) / 500.0 - 1.0)
			return [at + n * radii * bump, (n / radii).normalized()]
		for j in rings:
			for i in sides:
				var p := [spot.call(i, j), spot.call(i + 1, j), spot.call(i + 1, j + 1), spot.call(i, j + 1)]
				for t: Array in [[0, 1, 2], [0, 2, 3]]:
					if (j == 0 and t[1] == 1) or (j == rings - 1 and t[1] == 2):
						continue
					for k: int in t:
						acc.verts.append(p[k][0])
						acc.normals.append(p[k][1])
						acc.colors.append(color)

	## A round upright shape: [radius, height] from the bottom up (columns, turrets, vases, cones).
	func turned(at: Vector3, profile: Array, key: String, color: Color, sides := 10, solid := false) -> void:
		var acc: Accum = _acc(key)
		for j in profile.size() - 1:
			var lo: Vector2 = Vector2(profile[j][0], profile[j][1])
			var hi: Vector2 = Vector2(profile[j + 1][0], profile[j + 1][1])
			var slope := (lo.x - hi.x) / maxf(absf(hi.y - lo.y), 0.001)
			for i in sides:
				var d0 := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
				var d1 := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
				var n0 := (d0 + Vector3.UP * slope).normalized()
				var n1 := (d1 + Vector3.UP * slope).normalized()
				var p := [at + d0 * lo.x + Vector3.UP * lo.y, at + d1 * lo.x + Vector3.UP * lo.y, at + d1 * hi.x + Vector3.UP * hi.y, at + d0 * hi.x + Vector3.UP * hi.y]
				var n := [n0, n1, n1, n0]
				for k: int in [0, 1, 2, 0, 2, 3]:
					acc.verts.append(p[k])
					acc.normals.append(n[k])
					acc.colors.append(color)
					if solid:
						faces.append(p[k])

	func _acc(key: String) -> Accum:
		if not surfaces.has(key):
			surfaces[key] = Accum.new()
		return surfaces[key]

	## An upright drum (water tanks): `sides` flat walls, a lid and a bottom.
	func drum(at: Vector3, radius: float, height: float, key: String, color: Color, sides := 10) -> void:
		var acc: Accum = surfaces[key]
		var up := Vector3.UP * height
		for i in sides:
			var a := Vector3(radius, 0, 0).rotated(Vector3.UP, TAU * i / sides)
			var b := Vector3(radius, 0, 0).rotated(Vector3.UP, TAU * (i + 1) / sides)
			var out := (a + b).normalized()
			for tri: Array in [[a, b + up, b, out], [a, a + up, b + up, out], [up, b + up, a + up, Vector3.UP], [Vector3.ZERO, a, b, Vector3.DOWN]]:
				for k in 3:
					var p: Vector3 = at + tri[k]
					acc.verts.append(p)
					acc.normals.append(tri[3])
					acc.colors.append(color)
					faces.append(p)


## Generates one cell. Safe to call from any thread.
static func generate(cell: Vector2i, kind: int, keep_clear: Array[AABB], skip_cells: Array[Vector2i]) -> CellData:
	var data := CellData.new()
	data.cell = cell
	data.kind = kind
	# Keep-clear zones (stops, stations, the garage runway) only push out obstacles. Towers and
	# houses (SHELL) always stand: a stop's zone touching its own tower used to delete the tower
	# (or its top tier) when the cell was built after the ride was accepted, leaving the stop's
	# doorway and stairs floating in mid-air.
	if kind == Kind.DETAIL:
		var zones: Array[AABB] = keep_clear.duplicate()
		zones.append_array(Stations.zones_for_cell(cell))   # no obstacles in service stations
		data.keep_clear = zones
	if cell in skip_cells:
		return data
	if not World.city_cell(cell):
		SuburbGen.generate(data)   # past the south edge
		return data
	var t := tower_spec(cell)
	if t.is_empty():
		return data
	if kind == Kind.SHELL:
		_shell(data, t)
	else:
		_details(data, t)
	return data


## Tower dimensions for a cell, derived from its coordinate. Returns {} for empty cells.
static func tower_spec(cell: Vector2i) -> Dictionary:
	if not World.city_cell(cell):
		return {}   # past the south edge: smog bank, suburbs, sea
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) ^ 2049
	if rng.randf() < 0.06:
		return {}  # rare gap: a plaza / open shaft
	var w := rng.randf_range(20.0, 46.0)
	var d := rng.randf_range(20.0, 46.0)
	var h: float
	if rng.randf() < 0.15:
		h = rng.randf_range(World.CROWN_BOTTOM + 20.0, World.CITY_TOP - 30.0)
	else:
		h = rng.randf_range(World.SMOG_TOP + 150.0, World.CROWN_BOTTOM - 60.0)
	var tier := 0.0
	if rng.randf() < 0.5:
		tier = minf(rng.randf_range(40.0, 160.0), World.CITY_TOP - 10.0 - h)
		if tier < 15.0:
			tier = 0.0
	return {"w": w, "d": d, "h": h, "tier": tier, "wall": "wall%d" % (rng.randi() % 5),
		"centre": Vector3(cell.x * World.BLOCK, 0, cell.y * World.BLOCK)}


static func _shell(data: CellData, t: Dictionary) -> void:
	var c: Vector3 = t.centre
	var w: float = t.w
	var d: float = t.d
	var h: float = t.h
	var tier: float = t.tier
	data.box(Transform3D(Basis(), c + Vector3(0, h / 2.0, 0)), Vector3(w, h, d), t.wall)
	if tier > 0.0:
		data.box(Transform3D(Basis(), c + Vector3(0, h + tier / 2.0, 0)), Vector3(w * 0.6, tier, d * 0.6), t.wall)
	_trimmings(data, t)


## Ledges and corner columns stick out this far; nothing collides with them (climbing along a wall must not snag).
const LEDGE_OUT := 0.4
const LEDGE_H := 0.9
const LEDGE_EVERY := [16, 26]            # floors between two ledges
const PARAPET_H := 0.9
## Colours of what stands on the walls and roofs. They're part of the tower's own mesh and material (no extra draw
## calls): alpha 0 tells tower_wall.gdshader "this colour as it is, no windows".
const TRIM := {"steel": Color(0.34, 0.36, 0.4), "tank": Color(0.45, 0.27, 0.17), "tank2": Color(0.5, 0.5, 0.47), "dark": Color(0.13, 0.13, 0.15)}


static func trim(name: String) -> Color:
	return Color((TRIM[name] as Color).srgb_to_linear(), 0.0)


## Heights of a tower's ledges, above the smog. Pure: Fares keeps doorways off them (`off_ledge`).
static func ledges(cell: Vector2i, t: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) ^ 5151
	if rng.randf() < 0.3:
		return out   # a smooth tower
	var step: float = rng.randi_range(LEDGE_EVERY[0], LEDGE_EVERY[1]) * World.FLOOR_HEIGHT
	var y := ceilf(World.SMOG_TOP / World.FLOOR_HEIGHT + rng.randi_range(3, 14)) * World.FLOOR_HEIGHT
	while y < float(t.h) - 15.0:
		out.append(y)
		y += step
	return out


## A taxi stop whose floor is at `y` (a floor line), one floor up if a ledge would cross its doorway or stairs.
static func off_ledge(cell: Vector2i, t: Dictionary, y: float) -> float:
	for l in ledges(cell, t):
		if l > y - 1.5 and l < y + 4.1:
			return l + World.FLOOR_HEIGHT
	return y


## Ledges, corner columns, roof edges, and on the roofs: lift houses, water tanks, vents, aerials.
static func _trimmings(data: CellData, t: Dictionary) -> void:
	var rng := data.rng
	rng.seed = hash(data.cell) ^ 6262
	var c: Vector3 = t.centre
	var w: float = t.w
	var d: float = t.d
	var h: float = t.h
	var tier: float = t.tier
	var key: String = t.wall
	var stations := Stations.zones_for_cell(data.cell)
	var stone := Color(1.0, 1.0, 1.0, 0.25)   # (alpha 0.25: the tower's own colour, lighter, no windows)
	for y in ledges(data.cell, t):
		var size := Vector3(w + LEDGE_OUT * 2.0, LEDGE_H, d + LEDGE_OUT * 2.0)
		if _free_of(stations, AABB(c + Vector3(0, y, 0) - size / 2.0, size)):
			data.box(Transform3D(Basis(), c + Vector3(0, y, 0)), size, key, false, stone)
	if rng.randf() < 0.4:   # corner columns
		var lo := World.SMOG_TOP - 40.0
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				data.box(Transform3D(Basis(), c + Vector3(sx * (w / 2.0 - 0.45), (lo + h) / 2.0, sz * (d / 2.0 - 0.45))),
					Vector3(1.4, h - lo, 1.4), key, false, stone)
	_roof_edge(data, c + Vector3(0, h, 0), w, d, key, stone)
	if tier > 0.0:
		_roof_edge(data, c + Vector3(0, h + tier, 0), w * 0.6, d * 0.6, key, stone)
		# The step round the narrower top is free of stops and stations' pads: machines along its sides.
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				if rng.randf() < 0.9:
					_roof_thing(data, rng, stations, c + Vector3(sx * w * 0.4, h, sz * d * 0.4), minf(w, d) * 0.2 - 1.2, key)
	# The top roof: only the corners of a big one, clear of the taxi stops (Fares puts them within 0.2 of the middle).
	var k := 0.6 if tier > 0.0 else 1.0
	var top := c + Vector3(0, h + tier, 0)
	if minf(w, d) * k >= 27.0:
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				if rng.randf() < 0.6:
					_roof_thing(data, rng, stations, top + Vector3(sx * (w * k / 2.0 - 3.0), 0, sz * (d * k / 2.0 - 3.0)), 3.6, key)
	var lamps := rng.randf() < 0.35 or top.y > World.CROWN_BOTTOM   # warning lamps on the roof's corners
	if lamps:
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_beacon(data, top + Vector3(sx * (w * k / 2.0 - 0.15), PARAPET_H + 0.3, sz * (d * k / 2.0 - 0.15)))
	if rng.randf() < 0.45:   # an aerial on a corner
		var foot := top + Vector3((w * k / 2.0 - 0.8) * (1.0 if rng.randf() < 0.5 else -1.0), 0, (d * k / 2.0 - 0.8) * (1.0 if rng.randf() < 0.5 else -1.0))
		var tall := rng.randf_range(8.0, 20.0)
		if _free_of(stations, AABB(foot - Vector3(1, 0, 1), Vector3(2, tall, 2))):
			data.box(Transform3D(Basis(), foot + Vector3(0, tall / 2.0, 0)), Vector3(0.22, tall, 0.22), key, false, trim("dark"))
			_beacon(data, foot + Vector3(0, tall + 0.25, 0))
			for i in 3:
				data.box(Transform3D(Basis(Vector3.UP, i * 0.9), foot + Vector3(0, tall * (0.55 + 0.17 * i), 0)), Vector3(2.0 - i * 0.5, 0.1, 0.1), key, false, trim("dark"))


## A red warning lamp (beacon.gdshader makes it blink).
static func _beacon(data: CellData, at: Vector3) -> void:
	data.box(Transform3D(Basis(), at), Vector3(0.5, 0.6, 0.5), "beacon", false)


static func _free_of(zones: Array[AABB], box: AABB) -> bool:
	for z in zones:
		if z.intersects(box):
			return false
	return true


## A cornice just under the roof and a low wall along its edge.
static func _roof_edge(data: CellData, at: Vector3, w: float, d: float, key: String, color: Color) -> void:
	data.box(Transform3D(Basis(), at - Vector3(0, 0.62, 0)), Vector3(w + 1.0, 1.2, d + 1.0), key, false, color)
	for s in [-1.0, 1.0]:
		data.box(Transform3D(Basis(), at + Vector3(0, PARAPET_H / 2.0, s * (d / 2.0 - 0.15))), Vector3(w, PARAPET_H, 0.3), key, true, color)
		data.box(Transform3D(Basis(), at + Vector3(s * (w / 2.0 - 0.15), PARAPET_H / 2.0, 0)), Vector3(0.3, PARAPET_H, d - 0.6), key, true, color)


## One machine on a roof, `room` metres wide at most: a water tank on legs, a lift house, or a row of vents.
static func _roof_thing(data: CellData, rng: RandomNumberGenerator, zones: Array[AABB], at: Vector3, room: float, key: String) -> void:
	var s := clampf(room, 1.2, 4.0)
	if not _free_of(zones, AABB(at - Vector3(s / 2.0, 0, s / 2.0), Vector3(s, 7.0, s))):
		return
	match rng.randi() % 3:
		0:
			var legs := 1.6
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					data.box(Transform3D(Basis(), at + Vector3(x * s * 0.28, legs / 2.0, z * s * 0.28)), Vector3(0.18, legs, 0.18), key, false, trim("dark"))
			data.drum(at + Vector3(0, legs, 0), s * 0.45, s * 0.9, key, trim("tank" if rng.randf() < 0.6 else "tank2"))
			data.drum(at + Vector3(0, legs + s * 0.9, 0), s * 0.5, 0.18, key, trim("dark"))
		1:
			var tall := rng.randf_range(2.4, 3.4)
			data.box(Transform3D(Basis(), at + Vector3(0, tall / 2.0, 0)), Vector3(s, tall, s * 0.8), key, true, Color(1.0, 1.0, 1.0, 0.25))
			data.box(Transform3D(Basis(), at + Vector3(0, tall + 0.1, 0)), Vector3(s + 0.3, 0.2, s * 0.8 + 0.3), key, false, trim("dark"))
			for out: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
				if rng.randf() < 0.6:
					var room_w := (s * 0.8 if out.x != 0.0 else s) - 0.2
					var deep := (s if out.x != 0.0 else s * 0.8) / 2.0
					_spray(data, at + out * (deep + 0.02) + Vector3.UP * minf(tall * 0.5, 1.5), out, minf(room_w, tall * 1.8), rng.randi() % 16, key)
		_:
			for i in 2:
				var x := (i - 0.5) * s * 0.52
				data.box(Transform3D(Basis(), at + Vector3(x, 0.65, 0)), Vector3(s * 0.44, 1.3, s * 0.7), key, true, trim("steel"))
				data.box(Transform3D(Basis(), at + Vector3(x, 1.34, 0)), Vector3(s * 0.3, 0.1, s * 0.5), key, false, trim("dark"))


## Graffiti `wide` m across on something in a tower's mesh, facing `out`. The spot on the picture and its number go in the
## colour (alpha 0.35 = a tag, tower_wall.gdshader); around the tag it looks like the wall behind.
static func _spray(data: CellData, at: Vector3, out: Vector3, wide: float, tag: int, key: String) -> void:
	var side := Vector3.UP.cross(out) * wide / 2.0
	var up := Vector3.UP * wide / 4.0
	var acc := data._acc(key)
	var points := [at - side + up, at + side + up, at + side - up, at - side - up]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		acc.verts.append(points[k])
		acc.normals.append(out)
		acc.colors.append(Color(uvs[k].x, uvs[k].y, (tag + 0.5) / 16.0, 0.35))


static func _neon(rng: RandomNumberGenerator) -> String:
	return "neon%d" % (rng.randi() % 5)


static func _details(data: CellData, t: Dictionary) -> void:
	var rng := data.rng
	rng.seed = hash(data.cell) ^ 7777
	var h: float = t.h
	# The smog: dense, chaotic clutter on every face and across the streets.
	for i in rng.randi_range(100, 140):
		_face_obstacle(data, t, rng.randf_range(12.0, World.SMOG_TOP - 6.0), true)
	for i in rng.randi_range(26, 36):
		_crossing(data, t, rng.randf_range(12.0, World.SMOG_TOP - 12.0))
	for i in rng.randi_range(8, 12):
		_hanging_cable(data, t)
	# Floors 1-20: a chaotic rubble landscape, so the bottom is no shortcut.
	for i in rng.randi_range(35, 55):
		_rubble(data, t)
	# Above the smog: a few lane-safe protrusions.
	for i in rng.randi_range(2, 4):
		_face_obstacle(data, t, rng.randf_range(World.SMOG_TOP + 5.0, h - 8.0), false)


## Face 0..3 = +X, -X, +Z, -Z. Returns [normal, tangent, half extent along normal, along tangent].
static func _face(t: Dictionary, f: int) -> Array:
	var w: float = t.w
	var d: float = t.d
	match f:
		0: return [Vector3.RIGHT, Vector3.BACK, w / 2.0, d / 2.0]
		1: return [Vector3.LEFT, Vector3.BACK, w / 2.0, d / 2.0]
		2: return [Vector3.BACK, Vector3.RIGHT, d / 2.0, w / 2.0]
		_: return [Vector3.FORWARD, Vector3.RIGHT, d / 2.0, w / 2.0]


## Basis whose local X points along `x_dir`.
static func _basis_along(x_dir: Vector3) -> Basis:
	var x := x_dir.normalized()
	var z := x.cross(Vector3.UP).normalized()
	if z.length() < 0.01:
		z = Vector3.BACK
	var y := z.cross(x).normalized()
	return Basis(x, y, z)


static func _face_obstacle(data: CellData, t: Dictionary, y: float, smog: bool) -> void:
	var rng := data.rng
	var f := _face(t, rng.randi() % 4)
	var n: Vector3 = f[0]
	var tng: Vector3 = f[1]
	var hn: float = f[2]
	var ht: float = f[3]
	var c: Vector3 = t.centre
	var max_reach := 34.0 if smog else LANE_CLEAR_REACH - hn   # how far it may stick out of the face
	if max_reach < 1.0:
		return
	var along := rng.randf_range(-ht * 0.85, ht * 0.85)
	var fp := c + n * hn + tng * along + Vector3(0, y, 0)       # point on the face
	var rot := Basis.looking_at(-n)   # local Z along the face normal, local X along the face
	var kind := rng.randi() % (9 if smog else 3)
	match kind:
		0:  # big banner on brackets, parallel to the face
			var out := minf(rng.randf_range(1.0, 8.0), max_reach - 0.5)
			var size := Vector3(rng.randf_range(10.0, 26.0), rng.randf_range(6.0, 16.0), 0.5)
			for s in [-0.4, 0.4]:
				data.box(Transform3D(rot, fp + n * (out / 2.0) + tng * size.x * s), Vector3(0.4, 0.4, out), "metal")
			# Words on the outward face (local +Z of `rot` points away from the wall).
			_sign(data, Transform3D(rot, fp + n * (out + 0.25)), size, [Transform3D(rot, fp + n * (out + 0.6))], smog)
		1:  # blade sign, perpendicular to the face
			var depth := minf(rng.randf_range(6.0, 16.0), max_reach)
			var tall := rng.randf_range(10.0, 26.0)
			# Words on both sides of the blade, running along its depth.
			var sides: Array = []
			for side in [1.0, -1.0]:
				sides.append(Transform3D(Basis.looking_at(-tng * side), fp + n * depth / 2.0 + tng * side * 0.55))
			_sign(data, Transform3D(rot, fp + n * depth / 2.0), Vector3(0.8, tall, depth), sides, smog)
		2:  # ledge / balcony slab
			var depth2 := minf(rng.randf_range(4.0, 12.0), max_reach)
			data.box(Transform3D(rot, fp + n * depth2 / 2.0), Vector3(rng.randf_range(10.0, 30.0), 1.0, depth2), t.wall)
		3:  # scaffolding cage
			_scaffold(data, rot, fp, n, tng)
		4:  # crane jib with a hanging load
			var jib := rng.randf_range(15.0, 32.0)
			data.box(Transform3D(rot, fp + n * jib / 2.0), Vector3(1.6, 1.6, jib), "warning")
			var drop := rng.randf_range(8.0, 30.0)
			var tip := fp + n * (jib - 2.0)
			data.box(Transform3D(Basis(), tip - Vector3(0, drop / 2.0, 0)), Vector3(0.25, drop, 0.25), "metal")
			var load_size := rng.randf_range(2.5, 5.0)
			data.box(Transform3D(Basis(), tip - Vector3(0, drop + load_size / 2.0, 0)), Vector3(load_size, load_size, load_size), "rust")
		5:  # pipe cluster running along the face, sticking out
			for k in rng.randi_range(2, 4):
				data.box(Transform3D(rot, fp + n * rng.randf_range(1.5, 6.0) + Vector3(0, k * 2.2, 0)), Vector3(ht * 1.6, 1.2, 1.2), "rust")
		6:  # vertical pipe / downpipe running along the face for a long way
			var len := rng.randf_range(40.0, 160.0)
			data.box(Transform3D(rot, fp + n * rng.randf_range(1.5, 5.0) - Vector3(0, len / 2.0, 0)), Vector3(1.4, len, 1.4), "rust")
		7:  # AC units / boxes cluster
			for k in rng.randi_range(3, 6):
				var s := rng.randf_range(2.0, 4.0)
				data.box(Transform3D(rot, fp + n * (s / 2.0 + 0.2) + tng * rng.randf_range(-6.0, 6.0) + Vector3(0, rng.randf_range(-6.0, 6.0), 0)),
					Vector3(s, s * 0.8, s), "metal")
		_:  # hanging cargo / debris pod on a short arm
			var arm := rng.randf_range(5.0, 14.0)
			data.box(Transform3D(rot, fp + n * arm / 2.0), Vector3(0.6, 0.6, arm), "metal")
			data.box(Transform3D(rot, fp + n * arm - Vector3(0, 3.0, 0)), Vector3(4.0, 5.0, 4.0), "rust")


## Neon colours of the signs (the same five as the plain neon tubes, city_streamer.gd).
const NEON := [Color(1.0, 0.2, 0.6), Color(0.2, 0.9, 1.0), Color(1.0, 0.6, 0.1), Color(0.5, 1.0, 0.3), Color(0.7, 0.3, 1.0)]
const PICTURE_SHARE := 0.6


## A neon sign: a shining board `size` in its neon colour with tubes on it, drawn by neon_board.gdshader (frame style, picture, two colours) and a
## brand name on each of `sides` (transforms of its broad faces, their middle). Above the smog most signs get words;
## few in the smog (you can't see them there anyway, and it keeps the label count low). The name is stored as data
## (StopNames.brand_text) and written out by CityStreamer in the current language.
static func _sign(data: CellData, xform: Transform3D, size: Vector3, sides: Array, smog: bool) -> void:
	var rng := data.rng
	var worded := rng.randf() <= (0.12 if smog else 0.9)
	var half := Vector2(size.x if size.x > size.z else size.z, size.y) / 2.0
	var wide := half.x > half.y
	var roomy := maxf(half.x, half.y) > minf(half.x, half.y) * 1.6   # room for a picture next to the words
	var frame := rng.randi() % 4
	var picture := 1 + rng.randi() % 7 if (not worded or (roomy and rng.randf() < PICTURE_SHARE)) else 0
	var color: Color = NEON[rng.randi() % NEON.size()]
	var design := frame + 4 * picture + 32 * (rng.randi() % 3) + (0 if worded else 96)
	var paint := color.srgb_to_linear()
	paint.a = design / 255.0
	if not data.box(xform, size, "sign", true, paint) or not worded:
		return
	# Where the words go: inside the frame, beside or under the picture (the same numbers as `spot` in the shader).
	var small := minf(half.x, half.y)
	var pad := small * 0.28 + 0.2
	var room := half * 2.0 - Vector2(pad, pad) * 2.0 - Vector2(1.6 if frame == 3 and wide else 0.0, 0.0)
	var shift := Vector2.ZERO
	if picture > 0:
		if wide:
			shift.x = 0.62 * half.y
			room.x -= 1.24 * half.y
		else:
			shift.y = -0.62 * half.x
			room.y -= 1.24 * half.x
	var letters := int(rng.randf() * SIGN_LETTERS) % SIGN_LETTERS
	var brand := StopNames.brand(rng)
	for side: Transform3D in sides:
		data.labels.append([side.translated_local(Vector3(shift.x, shift.y, 0.0)), brand, room.x, room.y, color, letters])


const SIGN_LETTERS := 8   # how many fonts the signs have (CityStreamer.SIGN_FONTS)


static func _scaffold(data: CellData, rot: Basis, fp: Vector3, n: Vector3, tng: Vector3) -> void:
	var rng := data.rng
	var width := rng.randf_range(10.0, 24.0)
	var height := rng.randf_range(12.0, 30.0)
	var depth := rng.randf_range(3.0, 6.0)
	var base := fp - Vector3(0, height / 2.0, 0)
	for sx in [-0.5, 0.5]:
		for sd in [0.3, 1.0]:
			data.box(Transform3D(Basis(), base + tng * width * sx + n * depth * sd + Vector3(0, height / 2.0, 0)),
				Vector3(0.35, height, 0.35), "metal")
	for l in int(height / 4.0) + 1:
		var yl := l * 4.0
		data.box(Transform3D(rot, base + n * depth + Vector3(0, yl, 0)), Vector3(width, 0.3, 0.3), "metal")
		data.box(Transform3D(rot, base + n * depth * 0.65 + Vector3(0, yl, 0)), Vector3(width, 0.15, depth * 0.7), "warning")


## Something spanning the street to the +X or +Z neighbour: skybridge, pipe, arch or sagging arc.
static func _crossing(data: CellData, t: Dictionary, y: float) -> void:
	var rng := data.rng
	var c: Vector3 = t.centre
	var to_x := rng.randf() < 0.5
	var dir := Vector3.RIGHT if to_x else Vector3.BACK
	var side := Vector3.BACK if to_x else Vector3.RIGHT
	var hn: float = (t.w if to_x else t.d) / 2.0
	var ht: float = (t.d if to_x else t.w) / 2.0
	var start := hn - 1.0                       # just inside this tower's face
	var finish := World.BLOCK - 9.0             # inside the neighbour (its half-width is at least 10)
	var span := finish - start
	var mid := c + dir * (start + span / 2.0) + side * rng.randf_range(-ht * 0.7, ht * 0.7) + Vector3(0, y, 0)
	var kind := rng.randi() % 5
	match kind:
		0:  # skybridge
			data.box(Transform3D(_basis_along(dir), mid), Vector3(span, 4.0, rng.randf_range(5.0, 9.0)), t.wall)
		1:  # sloped pipe
			var v := dir * span + Vector3(0, rng.randf_range(-14.0, 14.0), 0)
			data.box(Transform3D(_basis_along(v), mid), Vector3(v.length(), 1.4, 1.4), "rust")
		2:  # bundle of cables / beams
			for k in rng.randi_range(2, 5):
				data.box(Transform3D(_basis_along(dir), mid + Vector3(0, k * 1.5, side.dot(Vector3.ONE) * rng.randf_range(-3, 3))),
					Vector3(span, 0.4, 0.4), "metal")
		_:  # arch (up) or sagging arc (down), made of segments
			var sag := rng.randf_range(6.0, 16.0) * (1.0 if kind == 3 else -1.0)
			var segs := 7
			var mat: String = "metal" if kind == 3 else _neon(rng)
			var prev := Vector3.ZERO
			for s in segs + 1:
				var u := float(s) / segs * 2.0 - 1.0            # -1..1 across the street
				var p := mid + dir * (u * span / 2.0) + Vector3(0, sag * (1.0 - u * u), 0)
				if s > 0:
					var seg := p - prev
					data.box(Transform3D(_basis_along(seg), (p + prev) / 2.0), Vector3(seg.length() + 0.6, 1.2, 2.0), mat)
				prev = p


const RUBBLE_TOP := 70.0   # floors 1-20


## One piece of ground-level wreckage somewhere in this block (streets included), randomly tilted.
static func _rubble(data: CellData, t: Dictionary) -> void:
	var rng := data.rng
	var c: Vector3 = t.centre
	var half := World.BLOCK / 2.0
	var p := c + Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))
	var mats := ["rust", "metal", t.wall, "rust", "warning"]
	var mat: String = mats[rng.randi() % mats.size()]
	match rng.randi() % 6:
		0:  # debris mound: a cluster of half-buried chunks
			for k in rng.randi_range(3, 6):
				var s := Vector3(rng.randf_range(6, 20), rng.randf_range(4, 14), rng.randf_range(6, 20))
				var off := Vector3(rng.randf_range(-8, 8), rng.randf_range(0, 6), rng.randf_range(-8, 8))
				data.box(Transform3D(_random_basis(rng), p + off), s, mat)
		1:  # fallen beam / girder at a steep or shallow angle
			var length := rng.randf_range(30.0, 70.0)
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.7, 0.7))
			data.box(Transform3D(b, p + Vector3(0, rng.randf_range(5.0, RUBBLE_TOP - 10.0), 0)),
				Vector3(1.6, 1.6, length), "rust")
		2:  # leaning slab
			var b2 := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(0.3, 1.2))
			data.box(Transform3D(b2, p + Vector3(0, rng.randf_range(4.0, 25.0), 0)),
				Vector3(rng.randf_range(10, 25), 0.8, rng.randf_range(8, 18)), mat)
		3:  # broken pillar stump
			var h := rng.randf_range(10.0, RUBBLE_TOP)
			var w := rng.randf_range(2.0, 5.0)
			var tilt := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25))
			data.box(Transform3D(tilt, p + Vector3(0, h / 2.0, 0)), Vector3(w, h, w), t.wall)
		4:  # pile of wrecked cars
			for k in rng.randi_range(2, 6):
				var off2 := Vector3(rng.randf_range(-4, 4), 1.0 + k * 1.3, rng.randf_range(-4, 4))
				data.box(Transform3D(_random_basis(rng), p + off2), Vector3(2.4, 1.4, 4.8), mat)
		_:  # tangle of pipes at random angles
			var centre := p + Vector3(0, rng.randf_range(8.0, RUBBLE_TOP - 8.0), 0)
			for k in rng.randi_range(3, 6):
				data.box(Transform3D(_random_basis(rng), centre + Vector3(rng.randf_range(-5, 5), rng.randf_range(-5, 5), rng.randf_range(-5, 5))),
					Vector3(0.9, 0.9, rng.randf_range(12.0, 30.0)), "rust")


static func _random_basis(rng: RandomNumberGenerator) -> Basis:
	return Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))


## Long vertical cable hanging from high up into the street, so diving isn't safe either.
static func _hanging_cable(data: CellData, t: Dictionary) -> void:
	var rng := data.rng
	var f := _face(t, rng.randi() % 4)
	var n: Vector3 = f[0]
	var tng: Vector3 = f[1]
	var hn: float = f[2]
	var ht: float = f[3]
	var c: Vector3 = t.centre
	var top := rng.randf_range(200.0, World.SMOG_TOP - 10.0)
	var len := rng.randf_range(60.0, 220.0)
	var p := c + n * (hn + rng.randf_range(4.0, 20.0)) + tng * rng.randf_range(-ht, ht) + Vector3(0, top - len / 2.0, 0)
	data.box(Transform3D(Basis(), p), Vector3(0.5, len, 0.5), "metal")
	data.box(Transform3D(Basis(), p - Vector3(0, len / 2.0 + 1.5, 0)), Vector3(3.0, 3.0, 3.0), "rust")
