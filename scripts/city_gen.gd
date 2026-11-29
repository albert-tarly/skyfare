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


class Accum:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()


class CellData:
	var cell: Vector2i
	var kind: int
	var surfaces := {}                      # material key -> Accum
	var faces := PackedVector3Array()       # collision triangles
	var labels: Array = []                  # [Transform3D, text, pixel_size] for sign text
	var keep_clear: Array[AABB] = []
	var rng := RandomNumberGenerator.new()

	func box(xform: Transform3D, size: Vector3, key: String, solid := true) -> void:
		var aabb := xform * AABB(-size / 2.0, size)
		for zone in keep_clear:
			if zone.intersects(aabb):
				return
		var acc: Accum = surfaces.get(key)
		if acc == null:
			acc = Accum.new()
			surfaces[key] = acc
		var h := size / 2.0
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
				if solid:
					faces.append(p)


## Generates one cell. Safe to call from any thread.
static func generate(cell: Vector2i, kind: int, keep_clear: Array[AABB], skip_cells: Array[Vector2i]) -> CellData:
	var data := CellData.new()
	data.cell = cell
	data.kind = kind
	var zones: Array[AABB] = keep_clear.duplicate()
	zones.append_array(Stations.zones_for_cell(cell))   # no obstacles in service stations
	data.keep_clear = zones
	if cell in skip_cells:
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
			data.box(Transform3D(rot, fp + n * (out + 0.25)), size, _neon(rng))
			for s in [-0.4, 0.4]:
				data.box(Transform3D(rot, fp + n * (out / 2.0) + tng * size.x * s), Vector3(0.4, 0.4, out), "metal")
			# Text on the outward face (local +Z of `rot` points away from the wall).
			_label(data, Transform3D(rot, fp + n * (out + 0.6)), size.x, size.y, smog)
		1:  # blade sign, perpendicular to the face
			var depth := minf(rng.randf_range(6.0, 16.0), max_reach)
			var tall := rng.randf_range(10.0, 26.0)
			data.box(Transform3D(rot, fp + n * depth / 2.0), Vector3(0.8, tall, depth), _neon(rng))
			# Text on both sides of the blade, running along its depth.
			for side in [1.0, -1.0]:
				var side_basis := Basis.looking_at(-tng * side)
				_label(data, Transform3D(side_basis, fp + n * depth / 2.0 + tng * side * 0.55), depth, tall, smog)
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


## Sign text that fits a `width` x `height` panel. Most signs above the smog get text; few in the
## smog (you can't see them there anyway, and it keeps the label count low).
static func _label(data: CellData, xform: Transform3D, width: float, height: float, smog: bool) -> void:
	var rng := data.rng
	if rng.randf() > (0.12 if smog else 0.9):
		return
	var text := brand(rng)
	# Label3D at font size 64: a character is ~0.62 x 1.25 (line height) of the font size in pixels.
	# Try one line and one word per line; use whichever gives bigger letters.
	var one_line := minf(height * 0.6 / 64.0, width * 0.9 / (text.length() * 0.62 * 64.0))
	var words := text.split(" ")
	var longest := 0
	for w in words:
		longest = maxi(longest, w.length())
	var stacked := minf(height * 0.8 / (words.size() * 1.25 * 64.0), width * 0.9 / (longest * 0.62 * 64.0))
	if words.size() > 1 and stacked > one_line:
		data.labels.append([xform, "\n".join(words), stacked])
	else:
		data.labels.append([xform, text, one_line])


const BRAND_FIRST := ["NEO", "ULTRA", "HYPER", "LUCKY", "GOLDEN", "RED", "ZEN", "OMNI", "SKY", "CLOUD",
	"NEON", "ATOM", "PIXEL", "NOVA", "ORBIT", "QUANTA", "VELVET", "MIDNIGHT", "IRON", "CHROME",
	"JADE", "TIGER", "PHOENIX", "SPARK", "VOLT", "ECHO", "MOON", "STAR", "DRAGON", "TURBO"]
const BRAND_SECOND := ["NOODLES", "DUMPLINGS", "PHARMA", "LOANS", "SUSHI", "KARAOKE", "CLINIC", "MOTEL",
	"PAWN", "REPAIR", "IMPLANTS", "TEA", "FILTERS", "AIR", "SYNTHS", "PARTS", "RAMEN", "BURGERS",
	"PODS", "DATA", "OPTICS", "TATTOO", "BAR", "ARCADE", "DINER", "CREDIT", "TOWING", "FITNESS"]
const BRAND_FIXED := ["MAMA LINH'S NOODLES", "OLD WU'S DUMPLINGS", "BIOLATTICE", "HAILR",
	"FIVE STARS ONLY", "SMOGBUSTER", "OPEN 25 HOURS", "SYNTH-O-MATIC", "CAPSULE HOTEL", "BREATHE+",
	"FLOOR 600 CLUB", "NO PARKING", "VACANCY", "HOT RAMEN", "KARAOKE", "PAWN", "LUCKY 7", "24/7"]


## A made-up shop or company name for a sign.
static func brand(rng: RandomNumberGenerator) -> String:
	if rng.randf() < 0.3:
		return BRAND_FIXED[rng.randi() % BRAND_FIXED.size()]
	return BRAND_FIRST[rng.randi() % BRAND_FIRST.size()] + " " + BRAND_SECOND[rng.randi() % BRAND_SECOND.size()]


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
