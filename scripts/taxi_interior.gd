class_name TaxiInterior
## Back cabin of the model taxi (vice-look experiment, Models.ENABLED), seen in the rear-view mirror.
## - Walls/roof: a slightly shrunk copy of the taxi's own body, drawn from the inside
##   (shaders/cab_inner.gdshader), so doors, pillars and roof curve like the exterior and the
##   window openings match the real windows. Dark trim below, light lining above, a pink neon line.
## - Rounded leather bench with headrests and bolsters, dome light, parcel shelf, taxi partition.
## Coordinates: car body space, nose towards -Z. The mirror camera sits at (0, Car.mirror_y, -0.55)
## looking back (+Z).

const SHRINK := Vector3(0.95, 0.94, 0.97)       # inner shell vs exterior
const SHRINK_CENTRE := Vector3(0, 0.25, 0.3)    # shrink towards the middle of the cab
const SKIP_SURFACES := ["Windows", "Headlights", "TailLights"]


## The Skyfare taxi's back bench (base, seats, headrests, armrest; not the box behind it or the parcel shelf) sits this much further
## back than these outlines say (owner 2026-12-22: 20 cm deeper, the doors moved forward); Car.PASSENGER_SEAT follows.
const BENCH_DROP := 0.1   # bench lower, m (owner 2026-12-22, with BENCH_BACK: men's heads under the roof)
const GLASS_DROP := 0.1   # the partition glass reaches this much lower (owner: knees and hands in the mirror)
const BENCH_BACK := -0.12   # bench AND partition, m (+ = back). 0.2 on 2026-12-22, undone the same day (no room for the head under the rear window); -0.12 the same day: men's heads poked through the roof (owner: try 10-15 cm forward before raising the roof)

## Side outline of a back seat (z back, y up; car body space), swept across its width by _sweep: under
## the front roll, the roll, the cushion dipping to the crease, the backrest with a lumbar bulge leaning
## back with the passenger, the rounded top, down its back.
const SEAT_SIDE := [Vector2(0.64, -0.27), Vector2(0.595, -0.2), Vector2(0.59, -0.13), Vector2(0.615, -0.085),
	Vector2(0.68, -0.065), Vector2(0.8, -0.08), Vector2(0.92, -0.09), Vector2(0.985, -0.075), Vector2(1.0, -0.035),
	Vector2(0.995, 0.05), Vector2(1.005, 0.13), Vector2(1.03, 0.21), Vector2(1.05, 0.27), Vector2(1.08, 0.305),
	Vector2(1.12, 0.315), Vector2(1.16, 0.29), Vector2(1.175, 0.2), Vector2(1.2, 0.0), Vector2(1.2, -0.27)]
## The headrest's outline: a soft pad leaning back with the backrest, its top at the seated nape.
const HEADREST_SIDE := [Vector2(1.07, 0.3), Vector2(1.06, 0.34), Vector2(1.065, 0.38), Vector2(1.09, 0.395),
	Vector2(1.13, 0.39), Vector2(1.15, 0.37), Vector2(1.15, 0.33), Vector2(1.13, 0.3)]


## The fold-down armrest between the seats (side outline, z/y): a padded block, rounded at the front,
## its top a little above the cushions, sloping up towards the backrest.
const CENTRE_REST := [Vector2(0.67, -0.1), Vector2(0.645, -0.06), Vector2(0.655, -0.01), Vector2(0.7, 0.012),
	Vector2(0.86, 0.02), Vector2(1.0, 0.035), Vector2(1.04, 0.0), Vector2(1.03, -0.1)]
## The wing beside each backrest, against the side of the cab (z/y), between seat and door.
const WING_SIDE := [Vector2(0.96, -0.12), Vector2(0.95, 0.04), Vector2(0.98, 0.17), Vector2(1.04, 0.25),
	Vector2(1.11, 0.27), Vector2(1.17, 0.22), Vector2(1.19, -0.12)]
## The armrest along each rear door (x/y, right side; mirrored for the left), swept along z: a padded
## top with a rounded inner edge, its outer side in the door.
const DOOR_REST := [Vector2(0.8, 0.02), Vector2(0.735, 0.025), Vector2(0.705, 0.055), Vector2(0.71, 0.1),
	Vector2(0.74, 0.125), Vector2(0.8, 0.13)]


## `exterior`: the taxi model from Models.car() (already added under `parent`). `skyfare`: the Skyfare taxi
## (Car.SKYFARE_TAXI): it has its own dark lining, so no shell copy and no headliner; its long rear doors
## have their own armrests (no wings or door rests, they stood in the doorway), and its cab is narrower
## up top (partition and the box behind the bench a little narrower).
static func build(parent: Node3D, exterior: Node3D, skyfare := false) -> void:
	if skyfare:
		_build_skyfare_glass(parent, exterior)
	else:
		_build_shell(parent, exterior)
		_build_glass(parent, exterior)

	var leather := _seat_mat(Color(0.34, 0.12, 0.1))
	var leather_dark := _seat_mat(Color(0.2, 0.07, 0.06))
	if skyfare:   # gray, like the taxi's front seats (owner)
		leather = _seat_mat(Color(0.2, 0.2, 0.21))
		leather_dark = _seat_mat(Color(0.12, 0.12, 0.13))
	# the Skyfare cab is narrower: seats 10 cm narrower each, closer together, clear of the doors (owner)
	var seat_x := 0.34 if skyfare else 0.37
	var seat_w := 0.29 if skyfare else 0.34
	var trim := _mat(Color(0.13, 0.12, 0.15), 0.7)
	var carpet := _mat(Color(0.07, 0.07, 0.08), 1.0)
	var chrome := _mat(Color(0.75, 0.75, 0.78), 0.2, 0.9)
	var dome := _glow(Color(1.0, 0.85, 0.6), 2.0)
	var plexi := StandardMaterial3D.new()
	plexi.albedo_color = Color(0.75, 0.85, 0.9, 0.1)
	plexi.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	plexi.roughness = 0.05
	plexi.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Measured cab of the fitted Quaternius taxi: floor ~-0.35, window sills 0.23, roof 0.66 over
	# z -0.2..0.8, rear window sloping from (0.65 at z 0.8) down to (0.3 at z 1.5), width ±0.85.
	# Everything must stay inside, or it pokes through the opaque exterior.

	# Floor (sunk low, just above the underside) and rear bench, set low and forward so a seated
	# passenger's head clears the roof (it slopes down into the rear window behind z ~0.9);
	# Car.PASSENGER_SEAT sits on it. The base also hides the passenger's legs.
	_box(parent, Vector3(1.5, 0.04, 2.0), Vector3(0, -0.42, 0.5), carpet)
	var bench := Node3D.new()   # (everything of the bench, shifted back as one)
	bench.name = "Bench"
	bench.position.z = BENCH_BACK if skyfare else 0.0
	bench.position.y = -BENCH_DROP if skyfare else 0.0
	parent.add_child(bench)
	var rests := Node3D.new()   # the headrests: 4 cm lower in the Skyfare taxi, under its rear window once moved back
	rests.position.y = 0.0   # (-0.04 while the bench sat 0.2 further back)
	bench.add_child(rests)
	_box(bench, Vector3(1.24 if skyfare else 1.48, 0.24, 0.44), Vector3(0, -0.28, 0.84), leather_dark)       # bench base (shallow: shins hang clear)
	for x: float in [-seat_x, seat_x]:
		# One stuffed seat (owner 2026-12-12: the boxes were no place to doze): cushion with a front roll,
		# a backrest that follows the passenger's back (Car.PASSENGER_SEAT, PASSENGER_RECLINE) with a
		# lumbar bulge and a rounded top, all one swept shape with soft sides; a headrest above it at
		# the nape, so a sleeper's head tips back over it.
		_sweep(bench, SEAT_SIDE, x - seat_w, x + seat_w, 0.04, leather)
		_sweep(rests, HEADREST_SIDE, x - 0.14, x + 0.14, 0.03, leather)
		for px: float in [-0.08, 0.08]:   # its two posts into the top of the backrest
			var post := _cyl(rests, 0.008, 0.07, Vector3(x + px, 0.31, 1.115), Vector3.UP, chrome)
			post.rotation.x = -0.25
	# Behind the backrest, filling the gap down to the parcel shelf.
	var fill := minf(BENCH_BACK, 0.0) if skyfare else 0.0   # (bench forward: this fills the gap behind it, its back face kept)
	_box(parent, Vector3(1.3 if skyfare else 1.4, 0.5, 0.3 - fill), Vector3(0, 0.0, 1.3 + fill * 0.5), leather_dark)   # (not moved back with the bench: it poked out over the rear window; the moved seat still covers it)
	# Armrests and side wings, stuffed like the seats (owner: the capsules looked primitive).
	for sx: float in ([] if skyfare else [-1.0, 1.0]):
		var wing: Array = []
		var door: Array = []
		for q: Vector2 in DOOR_REST:
			door.append(Vector2(q.x * sx, q.y))
		_sweep(parent, WING_SIDE, sx * 0.79 if sx < 0.0 else 0.69, sx * 0.69 if sx < 0.0 else 0.79, 0.025, leather_dark)
		_sweep(parent, door, 0.58, 1.12, 0.035, leather_dark, true)
	_sweep(bench, CENTRE_REST, -0.055, 0.055, 0.03, leather_dark)                    # fold-down armrest

	# Parcel shelf under the rear window, with round speakers.
	# (the Skyfare taxi's window comes down lower there: the shelf's top stuck out through its middle. owner 2026-12-24)
	var shelf := Vector3(0, 0.25, 1.4) if skyfare else Vector3(0, 0.29, 1.42)
	_box(parent, Vector3(1.0 if skyfare else 1.2, 0.03, 0.16), shelf, trim)
	for x in [-0.4, 0.4]:
		_cyl(parent, 0.06, 0.015, shelf + Vector3(x, 0.015, 0), Vector3.UP, carpet)

	# Headliner closing the roof (the shell is cut at its height), with a dome light.
	var lining := _mat(Color(0.55, 0.52, 0.5), 0.95)
	if not skyfare:
		_box(parent, Vector3(1.25, 0.02, 1.1), Vector3(0, 0.625, 0.3), lining)
		_cap(parent, 0.03, 0.24, Vector3(0, 0.605, 0.5), Vector3.RIGHT, dome)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 0.5, 0.65)
	lamp.light_color = Color(1.0, 0.85, 0.65)
	lamp.light_energy = 0.9
	lamp.omni_range = 1.6
	lamp.shadow_enabled = false
	parent.add_child(lamp)

	# Taxi partition: lower panel with a payment tray, rounded chrome frame, plexiglass window.
	var k := 0.9 if skyfare else 1.0   # (the Skyfare cab is 65 cm wide at the rail's height)
	var screen := Node3D.new()   # (moved with the bench)
	screen.name = "Partition"
	screen.position.z = BENCH_BACK if skyfare else 0.0
	parent.add_child(screen)
	var low := GLASS_DROP if skyfare else 0.0
	_box(screen, Vector3(1.48, 0.47 - low, 0.04), Vector3(0, -0.185 - low * 0.5, 0.35), trim)
	_box(screen, Vector3(0.22, 0.025, 0.07), Vector3(0.3, 0.06 - low, 0.39), trim)              # payment tray
	_cyl(screen, 0.02, 1.36 * k, Vector3(0, 0.58, 0.35), Vector3.RIGHT, chrome)           # top rail
	_cyl(screen, 0.018, 1.48, Vector3(0, 0.06 - low, 0.35), Vector3.RIGHT, chrome)              # sill
	for side in [-1.0, 1.0]:
		var post := _cyl(screen, 0.018, 0.53 + low, Vector3(side * 0.71 * k, 0.32 - low * 0.5, 0.35), Vector3.UP, chrome)
		post.rotation.z = side * 0.12   # follows the inward lean of the doors
	_box(screen, Vector3(1.38 * k, 0.5 + low, 0.01), Vector3(0, 0.32 - low * 0.5, 0.35), plexi)
	var carving := GlassCarving.new()
	carving.position = Vector3(0, -low, 0.357)   # (on the passengers' side)
	screen.add_child(carving)


## The Skyfare taxi's windows seen from inside (the mirror): its outer glass is nearly black and hidden
## from the mirror (layer 2), so a lighter copy 1.5 cm inside lets the mirror see the road behind.
static func _build_skyfare_glass(parent: Node3D, exterior: Node3D) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.02, 0.035, 0.05, 0.47)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.metallic = 0.3
	glass.roughness = 0.04
	glass.resource_name = "Windows"   # TaxiDoors: goes with the door
	var mesh := ArrayMesh.new()
	for mi: MeshInstance3D in exterior.find_children("*", "MeshInstance3D", true, false):
		if not str(mi.name).begins_with("glass"):
			continue
		var xf: Transform3D = Models._local_xform(mi, parent)
		var nb := xf.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i in verts.size():
				var n := (nb * normals[i]).normalized()
				verts[i] = xf * verts[i] - n * 0.015
				normals[i] = n
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TANGENT] = null
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, glass)
	var pane := MeshInstance3D.new()
	pane.name = "CabGlass"
	pane.mesh = mesh
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(pane)


## Copies the taxi body (minus windows and lights) into car-body space, shrunk a little, drawn
## from the inside with the cab shader.
static func _build_shell(parent: Node3D, exterior: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/cab_inner.gdshader")
	var shell := _inner_copy(parent, exterior, mat, func(nm: String) -> bool: return not nm in SKIP_SURFACES)
	shell.name = "CabShell"


## Tinted glass in the window openings: the taxi's own window surfaces, shrunk like the shell, dark
## smoked tint with a glossy sheen. Transparent, so the mirror still shows the road behind.
static func _build_glass(parent: Node3D, exterior: Node3D) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.02, 0.035, 0.05, 0.47)   # 40 % lighter than the first try (0.78)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.metallic = 0.3
	glass.roughness = 0.04
	glass.metallic_specular = 1.0
	glass.rim_enabled = true      # a faint edge glare sells the glass from inside
	glass.rim = 0.25
	glass.rim_tint = 0.9
	var pane := _inner_copy(parent, exterior, glass, func(nm: String) -> bool: return nm == "Windows")
	pane.name = "CabGlass"


## Shrunk copy (in car-body space) of the exterior surfaces whose material name passes `keep`.
static func _inner_copy(parent: Node3D, exterior: Node3D, mat: Material, keep: Callable) -> MeshInstance3D:
	var shrink := Transform3D(Basis.from_scale(SHRINK), Vector3.ZERO)
	var to_centre := Transform3D(Basis.IDENTITY, SHRINK_CENTRE)
	var mesh := ArrayMesh.new()
	for mi: MeshInstance3D in exterior.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is CylinderMesh:
			continue   # hover pads
		var xf: Transform3D = to_centre * shrink * to_centre.affine_inverse() * Models._local_xform(mi, parent)
		var nb := xf.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if not keep.call(src.resource_name if src else ""):
				continue
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in verts.size():
				verts[i] = xf * verts[i]
			arrays[Mesh.ARRAY_VERTEX] = verts
			if arrays[Mesh.ARRAY_NORMAL] != null:
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				for i in normals.size():
					normals[i] = (nb * normals[i]).normalized()
				arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TANGENT] = null
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var shell := MeshInstance3D.new()
	shell.mesh = mesh
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shell)
	return shell


## A closed side outline `side` ((z, y) points) swept across x0..x1, smoothed, its sides rounded off over
## `round_r` and closed with a flat cap: a stuffed cushion.
## `along_z`: the outline is (x, y) and the sweep runs along z from x0 to x1 instead.
static func _sweep(parent: Node3D, side: Array, x0: float, x1: float, round_r: float, mat: Material,
		along_z := false) -> MeshInstance3D:
	var prof: Array = side.duplicate()
	for _pass in 2:   # Chaikin: rounder corners
		var out: Array = []
		for i in prof.size():
			var a: Vector2 = prof[i]
			var b: Vector2 = prof[(i + 1) % prof.size()]
			out.append(a.lerp(b, 0.25))
			out.append(a.lerp(b, 0.75))
		prof = out
	var n := prof.size()
	var area := 0.0
	for i in n:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	var flip := -1.0 if area < 0.0 else 1.0
	var norms: Array = []   # outward, in (z, y)
	for i in n:
		var a: Vector2 = prof[(i - 1 + n) % n]
		var b: Vector2 = prof[i]
		var c: Vector2 = prof[(i + 1) % n]
		var e1 := (b - a).normalized()
		var e2 := (c - b).normalized()
		norms.append((Vector2(e1.y, -e1.x) + Vector2(e2.y, -e2.x)).normalized() * flip)
	var centre := Vector2.ZERO
	for q: Vector2 in prof:
		centre += q / n
	# Rings across the width: the sides curve in (a quarter circle of radius round_r).
	var xs: Array = []
	var steps := 4
	for k in steps + 1:   # a: 0 at the very side .. PI/2 where the full outline starts
		var a := PI / 2.0 * float(k) / steps
		xs.append([x0 + round_r * (1.0 - cos(a)), a, -1.0])
	for k in range(steps, -1, -1):
		var a := PI / 2.0 * float(k) / steps
		xs.append([x1 - round_r * (1.0 - cos(a)), a, 1.0])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for r: Array in xs:
		var a := float(r[1])
		var inset := round_r * (1.0 - sin(a))
		var ring: Array = []
		for i in n:
			var nn: Vector2 = norms[i]
			var q: Vector2 = prof[i] - nn * inset
			var nrm := Vector3(float(r[2]) * cos(a), nn.y * sin(a), nn.x * sin(a)).normalized()
			if along_z:
				ring.append([Vector3(q.x, q.y, float(r[0])), Vector3(nrm.z, nrm.y, nrm.x)])
			else:
				ring.append([Vector3(float(r[0]), q.y, q.x), nrm])
		rings.append(ring)
	for k in rings.size() - 1:
		for i in n:
			var a: Array = rings[k][i]
			var b: Array = rings[k][(i + 1) % n]
			var c: Array = rings[k + 1][(i + 1) % n]
			var d: Array = rings[k + 1][i]
			_tri_out(st, a, b, c)
			_tri_out(st, a, c, d)
	for end: int in [0, rings.size() - 1]:   # flat caps at the very ends
		var s := -1.0 if end == 0 else 1.0
		var ring: Array = rings[end]
		var mid := Vector3(centre.x, centre.y, float(xs[end][0])) if along_z \
			else Vector3(float(xs[end][0]), centre.y, centre.x)
		var cap_n := Vector3(0, 0, s) if along_z else Vector3(s, 0, 0)
		for i in n:
			_tri_out(st, [mid, cap_n], ring[i], ring[(i + 1) % n])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## One triangle of [point, outward normal] corners, wound so its front faces out (Godot: clockwise).
static func _tri_out(st: SurfaceTool, a: Array, b: Array, c: Array) -> void:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var pc: Vector3 = c[0]
	var out: Vector3 = (a[1] as Vector3) + (b[1] as Vector3) + (c[1] as Vector3)
	var order := [a, b, c] if (pb - pa).cross(pc - pa).dot(out) < 0.0 else [a, c, b]
	for v: Array in order:
		st.set_normal(v[1])
		st.add_vertex(v[0])


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	return _add(parent, mesh, pos)


## Cylinder of `radius` and `length` lying along `axis` (RIGHT, UP or BACK).
static func _cyl(parent: Node3D, radius: float, length: float, pos: Vector3, axis: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 12
	mesh.rings = 1
	mesh.material = mat
	return _orient(_add(parent, mesh, pos), axis)


## Capsule (rounded ends) of `radius` and total `length` along `axis`.
static func _cap(parent: Node3D, radius: float, length: float, pos: Vector3, axis: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(length, radius * 2.0)
	mesh.radial_segments = 12
	mesh.rings = 4
	mesh.material = mat
	return _orient(_add(parent, mesh, pos), axis)


static func _orient(mi: MeshInstance3D, axis: Vector3) -> MeshInstance3D:
	if axis == Vector3.RIGHT:
		mi.rotation.z = PI / 2.0
	elif axis == Vector3.BACK:
		mi.rotation.x = PI / 2.0
	return mi


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Old, slightly dirty leather (shaders/cab_seat.gdshader).
static func _seat_mat(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/cab_seat.gdshader")
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("dirt_tex", Deck.dirt())
	return m


static func _mat(color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(color, 0.5)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
