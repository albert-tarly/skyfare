class_name HomeProps
extends RefCounted
## Smooth shapes for the driver's room (Home): bedding, fridge, food and drinks (owner: less low poly).
## Everything is made here from a few shapes: `lathe` (a profile turned round the y axis), `rounded` (a box
## with round edges), `slab` (a rounded rectangle with round edges and a domed front), `frame` (a hollow
## rounded box open at the front), `cushion` (a stuffed cloth thing). Metres; each stands on y = 0 unless said.


## A mesh from shared points; the triangles are turned outwards whatever order they came in (by the signed volume).
static func _mesh(pts: PackedVector3Array, idx: PackedInt32Array, mat: Material) -> MeshInstance3D:
	var volume := 0.0
	for i in range(0, idx.size(), 3):
		volume += pts[idx[i]].dot(pts[idx[i + 1]].cross(pts[idx[i + 2]]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i in range(0, idx.size(), 3):
		var a := pts[idx[i]]
		var b := pts[idx[i + 1]]
		var c := pts[idx[i + 2]]
		if (b - a).cross(c - a).length_squared() < 1e-16:
			continue
		for p: Vector3 in ([a, c, b] if volume > 0.0 else [a, b, c]):   # (Godot: clockwise = front)
			st.add_vertex(p)
	st.generate_normals()
	st.index()
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	return mi


## Rings of points joined one to the next; ends closed by a fan to the ring's middle, or `looped` back to the first.
static func _rings(rings: Array[PackedVector3Array], mat: Material, looped := false) -> MeshInstance3D:
	var pts := PackedVector3Array()
	var idx := PackedInt32Array()
	var n := rings[0].size()
	for r in rings:
		pts.append_array(r)
	var count := rings.size()
	for i in (count if looped else count - 1):
		var a := i * n
		var b := ((i + 1) % count) * n
		for j in n:
			var k := (j + 1) % n
			idx.append_array([a + j, b + j, b + k, a + j, b + k, a + k])
	if not looped:
		for end: int in [0, count - 1]:
			var mid := Vector3.ZERO
			for p in rings[end]:
				mid += p / n
			pts.append(mid)
			for j in n:
				var k := (j + 1) % n
				if end == 0:
					idx.append_array([pts.size() - 1, j, k])
				else:
					idx.append_array([pts.size() - 1, end * n + k, end * n + j])
	return _mesh(pts, idx, mat)


## `profile` = points (radius, height) from the bottom middle, up the outside (and back down the inside of a cup).
static func lathe(profile: Array, mat: Material, segments := 32) -> MeshInstance3D:
	var rings: Array[PackedVector3Array] = []
	for p: Vector2 in profile:
		var ring := PackedVector3Array()
		for j in segments:
			var a := TAU * j / segments
			ring.append(Vector3(cos(a) * maxf(p.x, 0.0004), p.y, sin(a) * maxf(p.x, 0.0004)))
		rings.append(ring)
	return _rings(rings, mat)


## The outline of a rounded rectangle round (0, 0), `steps` points per corner.
static func _outline(half: Vector2, r: float, steps := 7) -> PackedVector2Array:
	var out := PackedVector2Array()
	r = clampf(r, 0.0005, maxf(minf(half.x, half.y) - 0.0002, 0.0005))
	var corners: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for c in 4:
		var mid := Vector2(half.x - r, half.y - r) * corners[c]
		for i in steps:
			out.append(mid + Vector2.from_angle(PI / 2.0 * (c + float(i) / (steps - 1))) * r)
	return out


## A slab standing in the x-y plane, its back at z = 0: corners rounded by `corner`, the front edge by `edge`,
## the front swelling out by `dome` in the middle.
static func slab(size: Vector3, corner: float, edge: float, mat: Material, dome := 0.0) -> MeshInstance3D:
	var half := Vector2(size.x, size.y) / 2.0
	var prof: Array[Vector2] = [Vector2(edge * 0.6, 0.0), Vector2(edge * 0.2, edge * 0.06), Vector2(0.0, edge * 0.3)]   # (inset, z)
	for i in 6:
		var a := PI / 2.0 * i / 5.0
		prof.append(Vector2(edge * (1.0 - cos(a)), size.z - edge + edge * sin(a)))
	var most := minf(half.x, half.y) - 0.003
	for i in range(1, 6):
		var f := i / 5.0
		prof.append(Vector2(lerpf(edge, most, f), size.z + dome * (1.0 - (1.0 - f) * (1.0 - f))))
	var rings: Array[PackedVector3Array] = []
	for p in prof:
		var ring := PackedVector3Array()
		for q in _outline(half - Vector2.ONE * p.x, corner - p.x):
			ring.append(Vector3(q.x, q.y, p.y))
		rings.append(ring)
	return _rings(rings, mat)


## A box with round edges, centred.
static func rounded(size: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var half := size / 2.0
	r = minf(r, minf(half.x, minf(half.y, half.z)) * 0.98)
	var rings: Array[PackedVector3Array] = []
	for side in 2:
		for i in 6:
			var a := PI / 2.0 * (i if side == 0 else 5 - i) / 5.0
			var inset := r * (1.0 - sin(a))
			var y := (half.y - r + r * cos(a)) * (-1.0 if side == 0 else 1.0)
			var ring := PackedVector3Array()
			for q in _outline(Vector2(half.x - inset, half.z - inset), r - inset):
				ring.append(Vector3(q.x, y, q.y))
			rings.append(ring)
	return _rings(rings, mat)


## A hollow rounded box, open at both ends (z 0 .. size.z), walls `wall` thick, the front rim rounded.
static func frame(size: Vector3, corner: float, wall: float, mat: Material) -> MeshInstance3D:
	var half := Vector2(size.x, size.y) / 2.0
	var prof: Array[Vector2] = [Vector2(0.0, 0.0)]
	for i in 7:
		var a := PI * i / 6.0
		prof.append(Vector2(wall / 2.0 * (1.0 - cos(a)), size.z - wall / 2.0 + wall / 2.0 * sin(a)))
	prof.append(Vector2(wall, 0.0))
	var rings: Array[PackedVector3Array] = []
	for p in prof:
		var ring := PackedVector3Array()
		for q in _outline(half - Vector2.ONE * p.x, corner - p.x * 0.6):
			ring.append(Vector3(q.x, q.y, p.y))
		rings.append(ring)
	return _rings(rings, mat, true)


## A stuffed cloth thing lying flat, `size` = x, thickness, z. `crease` = depth of its wrinkles, `quilt` = cells
## (x, z) sewn down into squares, `dent` = (x, z, radius, depth) of a hollow in the top; a lower `fullness` = flatter
## top with rounder sides.
static func cushion(size: Vector3, mat: Material, crease := 0.004, quilt := Vector2.ZERO, dent := Vector4.ZERO,
		pattern := 1, fullness := 0.45) -> MeshInstance3D:
	var noise := FastNoiseLite.new()
	noise.seed = pattern
	noise.frequency = 5.0
	noise.fractal_octaves = 2
	var nx := 48
	var nz := 36
	var pts := PackedVector3Array()
	var idx := PackedInt32Array()
	for side in 2:
		for j in nz + 1:
			for i in nx + 1:
				# Denser towards the rim, where it curves.
				var u := sin((float(i) / nx * 2.0 - 1.0) * PI / 2.0)
				var v := sin((float(j) / nz * 2.0 - 1.0) * PI / 2.0)
				var h := pow(maxf((1.0 - pow(absf(u), 4.0)) * (1.0 - pow(absf(v), 4.0)), 0.0), fullness)
				# The sides bow in a little between the corners, like a real pillowcase.
				var x := u * size.x * 0.5 * (1.0 - 0.035 * (1.0 - v * v))
				var z := v * size.z * 0.5 * (1.0 - 0.045 * (1.0 - u * u))
				var y := size.y * 0.35 * (1.0 - h)
				if side == 0:
					y = size.y * 0.35 + size.y * 0.65 * h
					y += noise.get_noise_2d(x, z * 1.6) * crease * 2.0 * h
					if quilt != Vector2.ZERO:
						var q := absf(sin((u * 0.5 + 0.5) * PI * quilt.x) * sin((v * 0.5 + 0.5) * PI * quilt.y))
						y -= size.y * 0.3 * h * (1.0 - pow(q, 0.35))
					if dent.z > 0.0:
						var d := Vector2(x - dent.x, z - dent.y).length() / dent.z
						y -= dent.w * exp(-d * d * 2.0)
				pts.append(Vector3(x, y, z))
	var row := nx + 1
	var sheet := row * (nz + 1)
	for side in 2:
		for j in nz:
			for i in nx:
				var a := side * sheet + j * row + i
				var quad: Array[int] = [a, a + 1, a + row + 1, a, a + row + 1, a + row]
				if side == 1:
					quad.reverse()
				idx.append_array(quad)
	return _mesh(pts, idx, mat)


# ---------------------------------------------------------------- things made of them

static func _mat(color: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	m.disable_fog = true
	return m


static func _put(parent: Node3D, thing: Node3D, pos := Vector3.ZERO) -> Node3D:
	thing.position = pos
	parent.add_child(thing)
	return thing


static func bottle(glass: Color, label: Color, height := 0.28) -> Node3D:
	var n := Node3D.new()
	var k := height / 0.28
	_put(n, lathe([Vector2(0, 0.004), Vector2(0.026, 0.004), Vector2(0.031, 0.001), Vector2(0.0345, 0.006), Vector2(0.035, 0.014),
		Vector2(0.035, 0.15 * k), Vector2(0.0335, 0.168 * k), Vector2(0.028, 0.188 * k), Vector2(0.02, 0.206 * k),
		Vector2(0.0145, 0.224 * k), Vector2(0.0128, 0.24 * k), Vector2(0.0128, 0.262 * k), Vector2(0, 0.262 * k)], _mat(glass, 0.08)))
	_put(n, lathe([Vector2(0, 0.045 * k), Vector2(0.0357, 0.045 * k), Vector2(0.0357, 0.125 * k), Vector2(0, 0.125 * k)], _mat(label, 0.7)))
	_put(n, lathe([Vector2(0, 0.25 * k), Vector2(0.015, 0.25 * k), Vector2(0.0155, 0.253 * k), Vector2(0.0155, 0.272 * k),
		Vector2(0.0135, 0.276 * k), Vector2(0, 0.276 * k)], _mat(label.darkened(0.25), 0.4)))
	return n


static func can(color: Color, stripe: Color) -> Node3D:
	var n := Node3D.new()
	var tin := _mat(Color(0.75, 0.76, 0.78), 0.25, 0.9)
	_put(n, lathe([Vector2(0, 0.004), Vector2(0.021, 0.004), Vector2(0.023, 0.0), Vector2(0.026, 0.003), Vector2(0.0325, 0.013),
		Vector2(0.0325, 0.108), Vector2(0.027, 0.119), Vector2(0.0275, 0.122), Vector2(0.026, 0.1225), Vector2(0.025, 0.118),
		Vector2(0, 0.118)], tin))
	_put(n, lathe([Vector2(0, 0.013), Vector2(0.0329, 0.013), Vector2(0.0329, 0.107), Vector2(0, 0.107)], _mat(color, 0.3, 0.35)))
	_put(n, lathe([Vector2(0, 0.045), Vector2(0.0333, 0.045), Vector2(0.0333, 0.07), Vector2(0, 0.07)], _mat(stripe, 0.35, 0.2)))
	_put(n, rounded(Vector3(0.011, 0.002, 0.02), 0.001, tin), Vector3(0, 0.1195, 0.004))
	return n


## A cup with real walls and an ear; the hollow takes Home's tea (radius 0.029).
static func cup(color: Color, k := 1.0) -> Node3D:
	var n := Node3D.new()
	var china := _mat(color, 0.2)
	_put(n, lathe([Vector2(0, 0.003), Vector2(0.02, 0.003), Vector2(0.022, 0.0), Vector2(0.026, 0.002), Vector2(0.031, 0.012),
		Vector2(0.0345, 0.035), Vector2(0.036, 0.079), Vector2(0.0352, 0.081), Vector2(0.0338, 0.08), Vector2(0.0322, 0.035),
		Vector2(0.0295, 0.014), Vector2(0.026, 0.006), Vector2(0, 0.006)], china))
	var ear := TorusMesh.new()
	ear.inner_radius = 0.015
	ear.outer_radius = 0.023
	ear.material = china
	var mi := MeshInstance3D.new()
	mi.mesh = ear
	mi.rotation.x = PI / 2.0
	_put(n, mi, Vector3(-0.043, 0.042, 0))
	n.scale = Vector3.ONE * k
	return n


## Instant noodles: a paper cup with a rolled rim, a printed band and a foil lid.
static func noodles(color: Color) -> Node3D:
	var n := Node3D.new()
	_put(n, lathe([Vector2(0, 0.004), Vector2(0.034, 0.004), Vector2(0.036, 0.0), Vector2(0.0385, 0.002), Vector2(0.049, 0.09),
		Vector2(0.0525, 0.0925), Vector2(0.0525, 0.0965), Vector2(0.049, 0.098), Vector2(0, 0.098)], _mat(Color(0.93, 0.91, 0.86))))
	_put(n, lathe([Vector2(0, 0.018), Vector2(0.041, 0.018), Vector2(0.0478, 0.076), Vector2(0, 0.076)], _mat(color, 0.5)))
	_put(n, lathe([Vector2(0, 0.097), Vector2(0.048, 0.097), Vector2(0.048, 0.0992), Vector2(0, 0.0996)], _mat(color.lightened(0.25), 0.35, 0.4)))
	return n


static func jar(inside: Color, lid: Color) -> Node3D:
	var n := Node3D.new()
	_put(n, lathe([Vector2(0, 0.002), Vector2(0.036, 0.002), Vector2(0.042, 0.008), Vector2(0.043, 0.016), Vector2(0.043, 0.08),
		Vector2(0.04, 0.092), Vector2(0.035, 0.098), Vector2(0, 0.098)], _mat(inside, 0.1)))
	_put(n, lathe([Vector2(0, 0.096), Vector2(0.037, 0.096), Vector2(0.038, 0.099), Vector2(0.038, 0.112), Vector2(0.036, 0.116),
		Vector2(0, 0.116)], _mat(lid, 0.35, 0.5)))
	_put(n, lathe([Vector2(0, 0.03), Vector2(0.0436, 0.03), Vector2(0.0436, 0.068), Vector2(0, 0.068)], _mat(Color(0.92, 0.89, 0.8), 0.8)))
	return n


## The snack the driver takes: a steamed bun in an orange paper case. Centred.
static func bun() -> Node3D:
	var n := Node3D.new()
	_put(n, lathe([Vector2(0, -0.025), Vector2(0.033, -0.025), Vector2(0.043, 0.0), Vector2(0.041, 0.0), Vector2(0.0, -0.004)],
		_mat(Color(1.0, 0.5, 0.12))))
	_put(n, lathe([Vector2(0, -0.02), Vector2(0.034, -0.02), Vector2(0.0405, -0.004), Vector2(0.0405, 0.008), Vector2(0.035, 0.021),
		Vector2(0.024, 0.0295), Vector2(0.012, 0.033), Vector2(0.005, 0.032), Vector2(0, 0.0295)], _mat(Color(0.96, 0.88, 0.72), 0.55)))
	return n


## A milk carton with a gable top.
static func carton(color: Color) -> Node3D:
	var n := Node3D.new()
	var paper := _mat(Color(0.93, 0.94, 0.95), 0.5)
	_put(n, rounded(Vector3(0.07, 0.16, 0.07), 0.004, paper), Vector3(0, 0.08, 0))
	_put(n, rounded(Vector3(0.0706, 0.06, 0.0706), 0.004, _mat(color, 0.5)), Vector3(0, 0.055, 0))
	var roof := PrismMesh.new()
	roof.size = Vector3(0.069, 0.042, 0.068)
	roof.material = paper
	var mi := MeshInstance3D.new()
	mi.mesh = roof
	_put(n, mi, Vector3(0, 0.18, 0))
	_put(n, rounded(Vector3(0.005, 0.022, 0.068), 0.002, paper), Vector3(0, 0.207, 0))
	return n


## "If it's green, it's a vegetable. Probably.": shrivelled, stalk on. Centred.
static func green_thing() -> Node3D:
	var n := Node3D.new()
	_put(n, _lump(Vector3(0.04, 0.032, 0.045), 0.4, 1.1, 12, _mat(Color(0.3, 0.5, 0.12), 0.45)))
	var stalk := lathe([Vector2(0, 0), Vector2(0.008, 0), Vector2(0.005, 0.012), Vector2(0.006, 0.024), Vector2(0, 0.025)], _mat(Color(0.35, 0.36, 0.16), 0.8), 12)
	stalk.rotation.z = 0.3
	_put(n, stalk, Vector3(0, 0.024, 0))
	return n


# ---------------------------------------------------------------- litter (HomeMess)

## A lump: a ball with its surface pushed in and out (`rough` of its radius), sharp creases for paper and foil.
static func _lump(r: Vector3, rough: float, freq: float, pattern: int, mat: Material) -> MeshInstance3D:
	var noise := FastNoiseLite.new()
	noise.seed = pattern
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	noise.frequency = freq
	noise.fractal_octaves = 2
	var rings: Array[PackedVector3Array] = []
	var n := 32
	for i in range(1, 20):
		var b := PI * i / 20.0 - PI / 2.0
		var ring := PackedVector3Array()
		for j in n:
			var a := TAU * j / n
			var d := Vector3(cos(a) * cos(b), sin(b), sin(a) * cos(b))
			ring.append(d * r * (1.0 + noise.get_noise_3dv(d) * rough))
		rings.append(ring)
	return _rings(rings, mat)


static func paper_ball(r: float, pattern: int) -> Node3D:
	return _lump(Vector3.ONE * r, 0.45, 1.6, pattern, _mat(Color(0.72, 0.69, 0.62), 0.95))


static func bin_bag() -> Node3D:
	var n := Node3D.new()
	var black := _mat(Color(0.035, 0.035, 0.04), 0.28)
	_put(n, _lump(Vector3(0.2, 0.21, 0.2), 0.2, 1.3, 3, black), Vector3(0, 0.185, 0))
	_put(n, lathe([Vector2(0.06, 0.36), Vector2(0.028, 0.39), Vector2(0.016, 0.41), Vector2(0.022, 0.42), Vector2(0.042, 0.455), Vector2(0.05, 0.47),
		Vector2(0.02, 0.45), Vector2(0, 0.43)], black, 11))
	return n


## Noodles long eaten: no lid, a dark rest at the bottom, `sticks` = the chopsticks left in it.
static func empty_noodles(color: Color, sticks := true) -> Node3D:
	var n := Node3D.new()
	_put(n, lathe([Vector2(0, 0.004), Vector2(0.034, 0.004), Vector2(0.036, 0.0), Vector2(0.0385, 0.002), Vector2(0.049, 0.09),
		Vector2(0.0525, 0.0925), Vector2(0.0525, 0.0965), Vector2(0.049, 0.097), Vector2(0.0465, 0.09), Vector2(0.038, 0.018),
		Vector2(0, 0.018)], _mat(Color(0.85, 0.82, 0.74))))
	_put(n, lathe([Vector2(0.0418, 0.024), Vector2(0.0476, 0.074)], _mat(color.darkened(0.1), 0.6)))
	_put(n, lathe([Vector2(0, 0.02), Vector2(0.038, 0.02), Vector2(0.0392, 0.026), Vector2(0, 0.026)], _mat(Color(0.28, 0.14, 0.05), 0.15)))
	if sticks:
		for i in 2:
			var stick := rounded(Vector3(0.005, 0.2, 0.005), 0.002, _mat(Color(0.7, 0.55, 0.35), 0.8))
			stick.rotation = Vector3(0.1 - 0.14 * i, 0, -0.38)
			_put(n, stick, Vector3(0.028, 0.115, 0.008 - 0.016 * i))
	return n


static func dishes() -> Node3D:
	var n := Node3D.new()
	var china := _mat(Color(0.74, 0.73, 0.68), 0.3)
	_put(n, lathe([Vector2(0, 0.0), Vector2(0.045, 0.0), Vector2(0.06, 0.006), Vector2(0.095, 0.014), Vector2(0.097, 0.0165), Vector2(0.094, 0.018),
		Vector2(0.06, 0.0105), Vector2(0, 0.008)], china, 40))
	var bowl := lathe([Vector2(0, 0.004), Vector2(0.026, 0.004), Vector2(0.029, 0.0), Vector2(0.033, 0.003), Vector2(0.053, 0.02), Vector2(0.066, 0.048),
		Vector2(0.067, 0.051), Vector2(0.064, 0.05), Vector2(0.05, 0.024), Vector2(0.03, 0.011), Vector2(0, 0.009)], _mat(Color(0.3, 0.42, 0.5), 0.3), 40)
	bowl.rotation.x = 0.09
	_put(n, bowl, Vector3(0.01, 0.012, 0))
	_put(n, lathe([Vector2(0, 0.0), Vector2(0.045, 0.0), Vector2(0.047, 0.003), Vector2(0, 0.003)], _mat(Color(0.3, 0.16, 0.06), 0.25)), Vector3(0.01, 0.03, 0))
	return n


static func crushed_can(color: Color) -> Node3D:
	var n := Node3D.new()
	var body := can(color, Color(0.92, 0.94, 0.96))
	body.rotation = Vector3(PI / 2.0, 0, 0)
	var squash := Node3D.new()   # trodden flat-ish along the floor
	squash.add_child(body)
	squash.scale = Vector3(1.15, 0.6, 0.7)
	squash.position.y = -0.007
	n.add_child(squash)
	return n


## Something dropped on the floor and left there.
static func cloth(color: Color, size: Vector3, pattern: int) -> Node3D:
	return cushion(size, _mat(color, 0.97), size.y * 0.55, Vector2.ZERO, Vector4.ZERO, pattern, 0.8)


static func sock(pattern: int) -> Node3D:
	var n := Node3D.new()
	var wool := _mat(Color(0.34, 0.33, 0.36), 1.0)
	_put(n, _lump(Vector3(0.075, 0.024, 0.036), 0.25, 1.2, pattern, wool), Vector3(0, 0.022, 0))
	var toe := _lump(Vector3(0.062, 0.021, 0.034), 0.25, 1.2, pattern + 1, wool)
	toe.rotation.y = 1.1
	_put(n, toe, Vector3(0.07, 0.02, -0.04))
	_put(n, _lump(Vector3(0.026, 0.022, 0.035), 0.15, 1.2, pattern + 2, _mat(Color(0.5, 0.2, 0.16), 1.0)), Vector3(-0.062, 0.022, 0))
	return n


## A flat takeaway box left open, a dried crust in it.
static func takeaway_box() -> Node3D:
	var n := Node3D.new()
	var card := _mat(Color(0.5, 0.38, 0.25), 0.95)
	var inner := _mat(Color(0.62, 0.52, 0.38), 0.95)
	_put(n, rounded(Vector3(0.3, 0.004, 0.3), 0.0018, inner), Vector3(0, 0.002, 0))
	for i in 4:
		var wall := rounded(Vector3(0.3, 0.036, 0.004), 0.0018, card)
		wall.rotation.y = PI / 2.0 * i
		_put(n, wall, Vector3(sin(PI / 2.0 * i), 0, cos(PI / 2.0 * i)) * 0.149 + Vector3(0, 0.018, 0))
	var lid := rounded(Vector3(0.3, 0.3, 0.004), 0.0018, card)
	lid.rotation.x = -0.35
	_put(n, lid, Vector3(0, 0.175, -0.203))
	_put(n, _lump(Vector3(0.05, 0.013, 0.022), 0.4, 1.5, 6, _mat(Color(0.6, 0.36, 0.14), 0.9)), Vector3(0.06, 0.015, 0.05))
	_put(n, lathe([Vector2(0, 0.0), Vector2(0.06, 0.0), Vector2(0, 0.0006)], _mat(Color(0.4, 0.25, 0.1), 0.5)), Vector3(-0.04, 0.0045, -0.02))
	return n
