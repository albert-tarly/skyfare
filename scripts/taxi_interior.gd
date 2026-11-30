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


## `exterior`: the taxi model from Models.car() (already added under `parent`).
static func build(parent: Node3D, exterior: Node3D) -> void:
	_build_shell(parent, exterior)
	_build_glass(parent, exterior)

	var leather := _mat(Color(0.34, 0.12, 0.1), 0.45)
	var leather_dark := _mat(Color(0.2, 0.07, 0.06), 0.5)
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
	_box(parent, Vector3(1.48, 0.24, 0.44), Vector3(0, -0.28, 0.84), leather_dark)       # bench base (shallow: shins hang clear)
	for x in [-0.37, 0.37]:
		# Seat pad: flat top with a rounded front roll, like a stuffed cushion.
		_box(parent, Vector3(0.7, 0.1, 0.34), Vector3(x, -0.14, 0.84), leather)
		_cyl(parent, 0.065, 0.7, Vector3(x, -0.15, 0.66), Vector3.RIGHT, leather)
		# Backrest pad, leaning back towards the rear window, rounded top roll, stitched centre panel.
		var back := _box(parent, Vector3(0.7, 0.4, 0.1), Vector3(x, 0.07, 1.06), leather)
		back.rotation.x = -0.3
		_cyl(parent, 0.055, 0.7, Vector3(x, 0.26, 1.12), Vector3.RIGHT, leather)
		var tuft := _box(parent, Vector3(0.46, 0.3, 0.02), Vector3(x, 0.07, 1.005), leather_dark)
		tuft.rotation.x = -0.3
	# Behind the backrest, filling the gap down to the parcel shelf.
	_box(parent, Vector3(1.4, 0.5, 0.3), Vector3(0, 0.0, 1.3), leather_dark)
	for x in [-0.73, 0.73]:
		_cap(parent, 0.06, 0.36, Vector3(x, 0.04, 1.0), Vector3.UP, leather_dark)         # side bolsters
	_cap(parent, 0.045, 0.36, Vector3(0, -0.06, 0.86), Vector3.BACK, leather_dark)        # fold-down armrest
	for x in [-0.76, 0.76]:
		_cap(parent, 0.05, 0.5, Vector3(x, 0.08, 0.85), Vector3.BACK, leather_dark)       # door armrests

	# Parcel shelf under the rear window, with round speakers.
	_box(parent, Vector3(1.2, 0.03, 0.16), Vector3(0, 0.29, 1.42), trim)
	for x in [-0.4, 0.4]:
		_cyl(parent, 0.06, 0.015, Vector3(x, 0.305, 1.42), Vector3.UP, carpet)

	# Headliner closing the roof (the shell is cut at its height), with a dome light.
	var lining := _mat(Color(0.55, 0.52, 0.5), 0.95)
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
	_box(parent, Vector3(1.48, 0.47, 0.04), Vector3(0, -0.185, 0.35), trim)
	_box(parent, Vector3(0.22, 0.025, 0.07), Vector3(0.3, 0.06, 0.39), trim)              # payment tray
	_cyl(parent, 0.02, 1.36, Vector3(0, 0.58, 0.35), Vector3.RIGHT, chrome)               # top rail
	_cyl(parent, 0.018, 1.48, Vector3(0, 0.06, 0.35), Vector3.RIGHT, chrome)              # sill
	for side in [-1.0, 1.0]:
		var post := _cyl(parent, 0.018, 0.53, Vector3(side * 0.71, 0.32, 0.35), Vector3.UP, chrome)
		post.rotation.z = side * 0.12   # follows the inward lean of the doors
	_box(parent, Vector3(1.38, 0.5, 0.01), Vector3(0, 0.32, 0.35), plexi)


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
