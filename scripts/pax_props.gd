class_name PaxProps
## Passenger props made in code (docs/passenger_acting_plan.md section 7). The picked models live in
## assets/models/props; these are the ones no free model fitted.

const BAG_SIZE := Vector3(0.58, 0.38, 0.38)   # long side, height, depth (m)
const SUNGLASSES := "res://assets/models/props/sunglasses.glb"   # J-Toastie, CC-BY (LICENSES.md)
const SUNGLASSES_W := 0.808     # the model's width; its lenses face -Z at z 0, the arms run to +Z
const SUNGLASSES_ROOM := 0.012  # m the lenses sit in front of the eyes
static var _shades_mat: StandardMaterial3D
const TOOLBOX := "res://assets/models/props/toolbox.glb"   # jeremy, CC-BY (LICENSES.md)
const TOOLBOX_LONG := 0.45      # m, its long side (the model: 9.93 units along z, origin on its bottom)
const TOOLBOX_TOP := 0.26       # m to the top of its handle at that size
const TOOLBOX_LID := 0.2        # m to the flat edge of its lid (a hand resting on it)
## Its lid (measured from the model at that size): a gable along its length, sloping 37 degrees from the
## top of the walls (EAVE: x either side of the middle, y) up to a narrow ridge (RIDGE) under the handle.
## Front and back ends at +-TOOLBOX_LONG / 2 (front = -z).
const TOOLBOX_EAVE := Vector2(0.093, 0.186)
const TOOLBOX_RIDGE := Vector2(0.027, 0.236)


## The Worker's metal toolbox at real size: origin in the middle of its bottom, long side along z.
static func toolbox() -> Node3D:
	var holder := Node3D.new()
	holder.name = "Toolbox"
	var box: Node3D = (load(TOOLBOX) as PackedScene).instantiate()
	box.scale = Vector3.ONE * (TOOLBOX_LONG / 9.93)
	box.position.y = 0.02 * box.scale.y
	holder.add_child(box)
	return holder


## Puts every mesh of a prop on render `layers`.
static func set_layers(prop: Node3D, layers: int) -> void:
	for mi: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		mi.layers = layers


## Dark sunglasses on a Models.person: on the Head bone, sized to the face, lenses just in front of the
## eyes, frame and lenses black (owner).
static func wear_sunglasses(person: Node3D) -> void:
	var sks := person.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	var sk := sks[0] as Skeleton3D
	var head := sk.get_node_or_null("Casual_Head") as MeshInstance3D
	var hb := sk.find_bone("Head")
	if not head or hb < 0:
		return
	var hx := Hoodie._head_xf(sk, head)
	var eyes := AABB()
	var face := AABB()
	var first := true
	var first_face := true
	for s in head.mesh.get_surface_count():
		var mat := head.mesh.surface_get_material(s)
		var nm := mat.resource_name if mat else ""
		var vs: PackedVector3Array = head.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		if nm == "Eye" or nm == "Brown" or nm.begins_with("Eye_"):
			for v in vs:
				eyes = AABB(hx * v, Vector3.ZERO) if first else eyes.expand(hx * v)
				first = false
		elif nm.begins_with("Skin"):
			for v in vs:
				face = AABB(hx * v, Vector3.ZERO) if first_face else face.expand(hx * v)
				first_face = false
	if first:
		return
	var c := eyes.get_center()
	# As wide as the face at the eyes, a touch more.
	var half := 0.0
	for s in head.mesh.get_surface_count():
		var mat := head.mesh.surface_get_material(s)
		if not mat or not mat.resource_name.begins_with("Skin"):
			continue
		for v: Vector3 in head.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			var q := hx * v
			if absf(q.y - c.y) < 0.012:
				half = maxf(half, absf(q.x - c.x))
	var k := (half * 2.0 + 0.012) / SUNGLASSES_W
	var glasses: Node3D = (load(SUNGLASSES) as PackedScene).instantiate()
	if not _shades_mat:
		_shades_mat = StandardMaterial3D.new()
		_shades_mat.albedo_color = Color(0.03, 0.03, 0.035)
		_shades_mat.roughness = 0.15
		_shades_mat.metallic = 0.4
	for mi: MeshInstance3D in glasses.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, _shades_mat)
		mi.layers = head.layers
	var at := BoneAttachment3D.new()
	at.name = "Sunglasses"
	at.bone_name = "Head"
	sk.add_child(at)
	# Where it sits at the rest pose (model space), then made relative to the head bone.
	var place := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * k), Vector3(c.x, c.y, eyes.end.z + SUNGLASSES_ROOM))
	glasses.transform = sk.get_bone_global_rest(hb).affine_inverse() * place
	at.add_child(glasses)


## The Shady Client's sports bag: a bulky, squarish soft holdall, black with grey end panels and piping,
## a dark red band down each long side, a zip with a pull along the top, two carry handles joined by a
## wrap, an end pocket, a blank patch. Origin at the middle of its bottom, long side along X.
static func sports_bag() -> Node3D:
	var n := Node3D.new()
	n.name = "SportsBag"
	var black := _mat(Color(0.07, 0.07, 0.08), 0.8)
	var grey := _mat(Color(0.26, 0.27, 0.29), 0.7)
	var red := _mat(Color(0.48, 0.08, 0.1), 0.75)
	var metal := _mat(Color(0.62, 0.62, 0.64), 0.35, 0.8)
	var hx := BAG_SIZE.x * 0.5
	var prof := _profile(BAG_SIZE.z * 0.5, BAG_SIZE.y, 0.05, 0.12, 32)
	# The soft body: the profile swept along X, bulging a little in the middle.
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stations := 10
	var rows: Array = []
	for i in stations + 1:
		var x := lerpf(-hx + 0.022, hx - 0.022, float(i) / stations)
		rows.append(_section(prof, x, _bulge(x, hx)))
	for i in stations:
		for j in prof.size():
			var j2 := (j + 1) % prof.size()
			_quad(body, rows[i][j], rows[i][j2], rows[i + 1][j2], rows[i + 1][j], Vector3((rows[i][j] as Vector3).x, BAG_SIZE.y * 0.5, 0))
	body.generate_normals()
	_add(n, body, black)
	# End panels (grey, a touch proud of the body), piping round them, a zipped pocket on each.
	for sx: float in [-1.0, 1.0]:
		var x0 := sx * (hx - 0.024)
		var x1 := sx * hx
		var a := _section(prof, x0, 1.03)
		var b := _section(prof, x1, 1.03)
		var panel := SurfaceTool.new()
		panel.begin(Mesh.PRIMITIVE_TRIANGLES)
		var mid := Vector3(x1, BAG_SIZE.y * 0.5, 0)
		for j in prof.size():
			var j2 := (j + 1) % prof.size()
			_quad(panel, a[j], a[j2], b[j2], b[j], Vector3(x0, BAG_SIZE.y * 0.5, 0))
			_tri(panel, mid, b[j], b[j2], Vector3(0, BAG_SIZE.y * 0.5, 0))
		panel.generate_normals()
		_add(n, panel, grey)
		var pipe := _section(prof, x0, 1.055)
		for j in pipe.size():
			_bar(n, pipe[j], pipe[(j + 1) % pipe.size()], 0.006, grey)
		var px := x1 + sx * 0.012
		_box(n, Vector3(0.024, 0.17, 0.22), Vector3(px, 0.13, 0), black)
		_bar(n, Vector3(px + sx * 0.013, 0.205, -0.1), Vector3(px + sx * 0.013, 0.205, 0.1), 0.0035, grey)
		_box(n, Vector3(0.006, 0.03, 0.012), Vector3(px + sx * 0.016, 0.19, 0.07), metal)
	# Bottom guard.
	var bottom := _profile(BAG_SIZE.z * 0.5 + 0.004, 0.0, 0.05, 0.05, 32)
	_box(n, Vector3(BAG_SIZE.x - 0.01, 0.016, BAG_SIZE.z + 0.01), Vector3(0, 0.008, 0), grey)
	bottom.clear()
	# Red band down both long sides, following the bulge.
	for sz: float in [-1.0, 1.0]:
		var pts: Array = []
		for i in stations + 1:
			var x := lerpf(-hx + 0.05, hx - 0.05, float(i) / stations)
			pts.append(Vector3(x, BAG_SIZE.y * 0.45, sz * (BAG_SIZE.z * 0.5 * _bulge(x, hx) + 0.003)))
		for i in stations:
			_strap(n, pts[i], pts[i + 1], 0.05, 0.004, red, Vector3.UP)
	# A blank woven patch on one side.
	_box(n, Vector3(0.09, 0.045, 0.004), Vector3(-0.12, BAG_SIZE.y * 0.66, BAG_SIZE.z * 0.5 * _bulge(-0.12, hx) + 0.003), grey)
	# Zip along the top with its pull.
	var top_y := BAG_SIZE.y
	for i in stations:
		var xa := lerpf(-hx + 0.04, hx - 0.04, float(i) / stations)
		var xb := lerpf(-hx + 0.04, hx - 0.04, float(i + 1) / stations)
		_strap(n, Vector3(xa, top_y * _lift(xa, hx) + 0.002, 0), Vector3(xb, top_y * _lift(xb, hx) + 0.002, 0), 0.024, 0.004, grey, Vector3.BACK)
	var pull_x := hx * 0.55
	_box(n, Vector3(0.022, 0.01, 0.016), Vector3(pull_x, top_y * _lift(pull_x, hx) + 0.008, 0), metal)
	_box(n, Vector3(0.012, 0.005, 0.04), Vector3(pull_x, top_y * _lift(pull_x, hx) + 0.009, 0.026), metal)
	# Two carry handles: webbing loops stitched to the top edge of each long side, leaning in so
	# they meet over the zip, held by a wrap.
	for sz: float in [-1.0, 1.0]:
		var foot := sz * BAG_SIZE.z * 0.33
		var loop: Array = []
		for i in 9:
			var u := float(i) / 8.0
			var x := lerpf(-0.13, 0.13, u)
			var lift := sin(u * PI)
			loop.append(Vector3(x, top_y * _lift(x, hx) - 0.02 + 0.13 * lift, lerpf(foot, sz * 0.022, lift)))
		for i in 8:
			_strap(n, loop[i], loop[i + 1], 0.034, 0.006, black, Vector3.BACK)
		for e in [0, 8]:   # stitched tabs
			_box(n, Vector3(0.05, 0.05, 0.006), (loop[e] as Vector3) + Vector3(0, 0.0, sz * 0.012), grey)
	_box(n, Vector3(0.1, 0.036, 0.075), Vector3(0, top_y * _lift(0.0, hx) - 0.02 + 0.13, 0), grey)
	return n


## A rounded rectangle (z, y) half `hz` deep and `h` tall, bottom corners `rb`, top corners `rt`,
## ~`segs` points, going round from the bottom middle.
static func _profile(hz: float, h: float, rb: float, rt: float, segs: int) -> Array:
	var corners := [[Vector2(hz - rb, rb), rb, -90.0], [Vector2(hz - rt, h - rt), rt, 0.0],
		[Vector2(-hz + rt, h - rt), rt, 90.0], [Vector2(-hz + rb, rb), rb, 180.0]]
	var out: Array = []
	var per := segs / 4
	for c: Array in corners:
		for i in per + 1:
			var a := deg_to_rad(float(c[2]) + 90.0 * float(i) / per)
			var cen: Vector2 = c[0]
			out.append(cen + Vector2(cos(a), sin(a)) * float(c[1]))
	return out


## The profile at `x`, puffed by `k` (depth, and height above the bottom).
static func _section(prof: Array, x: float, k: float) -> Array:
	var out: Array = []
	for p: Vector2 in prof:
		out.append(Vector3(x, p.y * (1.0 + (k - 1.0) * 0.5), p.x * k))
	return out


static func _bulge(x: float, hx: float) -> float:
	return 1.0 + 0.04 * cos(clampf(x / hx, -1.0, 1.0) * PI * 0.5)


static func _lift(x: float, hx: float) -> float:
	return 1.0 + (_bulge(x, hx) - 1.0) * 0.5


static func _add(parent: Node3D, st: SurfaceTool, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	st.set_material(mat)
	mi.mesh = st.commit()
	parent.add_child(mi)


## A triangle facing away from `ref` (Godot's front faces are clockwise).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ref: Vector3) -> void:
	var nrm := (c - a).cross(b - a)
	if nrm.length_squared() < 1e-14:
		return
	if nrm.dot((a + b + c) / 3.0 - ref) < 0.0:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ref: Vector3) -> void:
	_tri(st, a, b, c, ref)
	_tri(st, a, c, d, ref)


static func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	mi.mesh = b
	mi.position = pos
	parent.add_child(mi)
	return mi


## A round bar from `a` to `b` (piping, rings).
static func _bar(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	if a.distance_to(b) < 0.0005:
		return
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = a.distance_to(b) + r
	c.radial_segments = 6
	c.rings = 1
	c.material = mat
	mi.mesh = c
	parent.add_child(mi)
	mi.transform = _along(a, b, Vector3.UP)


## A flat strap (webbing) from `a` to `b`, `w` wide across `wdir`, `t` thick.
static func _strap(parent: Node3D, a: Vector3, b: Vector3, w: float, t: float, mat: Material, wdir: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(w, a.distance_to(b) + 0.002, t)
	bx.material = mat
	mi.mesh = bx
	parent.add_child(mi)
	mi.transform = _along(a, b, wdir)


## A transform at the middle of a..b: Y along it, X as close to `wdir` as it can be.
static func _along(a: Vector3, b: Vector3, wdir: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var x := wdir - y * wdir.dot(y)
	if x.length_squared() < 1e-6:
		x = y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.UP)
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Transform3D(Basis(x, y, z), (a + b) * 0.5)
