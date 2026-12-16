class_name HomeMess
extends RefCounted
## The state the driver's room (Home) is in: dust, stains, cobwebs and litter nobody has time for (owner: no
## time to clean up, hardly ever eats at home). Looks only; `build()` once, in the room's own space.
## Keep clear of where the driver stands and sits: the fridge (-7.15, 10.2), the counter, the bed's
## front edge at z 10.8-11.2, and the way to the door.

const Grime := preload("res://shaders/home_grime.gdshader")
const Room := preload("res://scripts/home.gd")


static func build(room: Node3D) -> void:
	_dirt(room)
	_litter(room)
	_motes(room)


## A sheet of dirt: `pos` = its middle, lying flat (`turn` = 0), else a rotation. `opts` = shader parameters.
static func _sheet(room: Node3D, size: Vector2, pos: Vector3, turn: Vector3, opts: Dictionary) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = Grime
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("seed", fposmod(pos.x * 3.1 + pos.y * 1.7 + pos.z * 2.3, 9.0))
	for k: String in opts:
		m.set_shader_parameter(k, opts[k])
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.position = pos
	mi.rotation = turn
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(mi)
	return mi


static func _dirt(room: Node3D) -> void:
	var flat := Vector3(-PI / 2.0, 0, 0)
	# Floor (the rug and the bed cover parts of it), rug, mattress.
	_sheet(room, Vector2(5.9, 3.9), Vector3(-7.65, 0.004, 10.95), flat, {"amount": 0.22, "rim": 0.75, "rim_width": 0.7, "stains": 0.6})
	_sheet(room, Vector2(1.8, 1.3), Vector3(-7.6, 0.0135, 11.25), flat, {"amount": 0.35, "rim": 0.2, "rim_width": 0.2, "stains": 0.75})
	_sheet(room, Vector2(0.72, 2.06), Vector3(-10.1, Room.MATTRESS_TOP + 0.002, 10.675), flat, {"amount": 0.1, "rim": 0.1, "stains": 0.5,
		"stain": Color(0.2, 0.15, 0.08)})
	# Counter (cup rings, a spill), the shelf, the TV console, the sill, the top of the fridge.
	_sheet(room, Vector2(1.24, 0.54), Vector3(-8.7, 0.9425, 9.27), flat, {"amount": 0.12, "rim": 0.7, "rim_width": 0.12, "stains": 0.6,
		"stain": Color(0.2, 0.1, 0.04),
		"rings": [Vector4(0.78, 0.42, 0.031, 0.7), Vector4(0.9, 0.38, 0.031, 0.5), Vector4(0.3, 0.4, 0.04, 0.6), Vector4(0.96, 0.17, 0.034, 0.5)]})
	_sheet(room, Vector2(0.21, 1.0), Vector3(-10.49, 1.5325, 10.6), flat, {"amount": 0.75, "rim": 0.2, "stains": 0.0})
	_sheet(room, Vector2(0.35, 1.0), Vector3(-4.875, 0.3525, 11.2), flat, {"amount": 0.8, "rim": 0.3, "rim_width": 0.1, "stains": 0.2,
		"rings": [Vector4(0.12, 0.3, 0.033, 0.7), Vector4(), Vector4(), Vector4()]})
	_sheet(room, Vector2(5.3, 0.2), Vector3(-7.7, 0.3525, 12.8), flat, {"amount": 0.8, "rim": 0.3, "rim_width": 0.08, "stains": 0.3})
	_sheet(room, Vector2(0.62, 0.5), Vector3(-7.175, 1.753, 9.3), flat, {"amount": 0.9, "rim": 0.1, "stains": 0.1})
	# Walls: damp running down from the ceiling, grime above the floor.
	var runs := {"amount": 0.0, "rim": 0.35, "rim_width": 0.35, "stains": 0.5, "stretch": Vector2(1.0, 0.22), "dust": Color(0.2, 0.18, 0.15)}
	_sheet(room, Vector2(5.9, 1.8), Vector3(-7.65, 1.8, 9.004), Vector3.ZERO, runs)
	_sheet(room, Vector2(3.9, 1.8), Vector3(-10.596, 1.8, 10.95), Vector3(0, PI / 2.0, 0), runs)
	_sheet(room, Vector2(2.6, 2.6), Vector3(-4.704, 1.35, 11.55), Vector3(0, -PI / 2.0, 0), runs)
	var low := {"amount": 0.1, "rim": 0.4, "rim_width": 0.3, "stains": 0.45, "stretch": Vector2(1.0, 0.5)}
	_sheet(room, Vector2(5.9, 0.9), Vector3(-7.65, 0.45, 9.024), Vector3.ZERO, low)
	_sheet(room, Vector2(1.2, 0.86), Vector3(-8.7, 0.45, 9.504), Vector3.ZERO, low)   # the counter's front
	# The window: dirty along the frame, the middle still see-through.
	_sheet(room, Vector2(Room.WIN_X1 - Room.WIN_X0, Room.WIN_Y1 - Room.WIN_Y0), Vector3(-7.7, 1.4, Room.Z1 + 0.03), Vector3(0, PI, 0),
		{"amount": 0.1, "rim": 0.5, "rim_width": 0.4, "stains": 0.16, "stretch": Vector2(1.0, 0.3)})
	# Cobwebs under the ceiling: by the lamp, and over the window.
	_web(room, Vector3(Room.X0, Room.H, Room.Z0), PI / 4.0, 0.55)
	_web(room, Vector3(Room.X0, Room.H, Room.Z1), PI * 0.75, 0.45)
	_web(room, Vector3(Room.X1, Room.H, Room.Z1), -PI * 0.75, 0.5)


## A cobweb hung in a ceiling corner (`corner`): two halves, one on each side of the corner's middle line.
static func _web(room: Node3D, corner: Vector3, yaw: float, r: float) -> void:
	var out := Vector3(sin(yaw), 0, cos(yaw))   # into the room
	for side: float in [-1.0, 1.0]:
		var m := ShaderMaterial.new()
		m.shader = Grime
		m.set_shader_parameter("web", true)
		m.set_shader_parameter("seed", corner.z + side)
		# Spun between the wall's edge (down), and the ceiling (out along one wall): a triangle-ish sheet.
		var along := out.rotated(Vector3.UP, side * PI / 4.6)
		var quad := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		var down := (Vector3.DOWN + out * 0.45).normalized()
		arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, along * r, along * r + down * r, down * r])
		arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([out, out, out, out])
		arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		quad.surface_set_material(0, m)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.position = corner + out * 0.02 + Vector3(0, -0.01, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		room.add_child(mi)


static func _put(room: Node3D, thing: Node3D, pos: Vector3, turn := Vector3.ZERO) -> Node3D:
	thing.position = pos
	thing.rotation = turn
	room.add_child(thing)
	return thing


static func _litter(room: Node3D) -> void:
	var lying := PI / 2.0
	# A full bin bag between the counter and the fridge, and what missed it.
	_put(room, HomeProps.bin_bag(), Vector3(-7.83, 0.0, 9.28), Vector3(0, 0.6, 0))
	_put(room, HomeProps.paper_ball(0.035, 2), Vector3(-7.86, 0.03, 9.66))
	_put(room, HomeProps.paper_ball(0.03, 5), Vector3(-8.02, 0.026, 9.6))
	# The counter: an eaten noodle cup with the sticks in it, a bowl on a plate.
	_put(room, HomeProps.empty_noodles(Color(0.85, 0.3, 0.2)), Vector3(-8.2, 0.943, 9.14))
	_put(room, HomeProps.dishes(), Vector3(-8.32, 0.943, 9.3))
	# By the window: more cups, a bottle that rolled away, a shirt on the floor.
	_put(room, HomeProps.empty_noodles(Color(0.85, 0.6, 0.2)), Vector3(-6.35, 0.004, 12.55))
	_put(room, HomeProps.empty_noodles(Color(0.85, 0.45, 0.2), false), Vector3(-6.55, 0.048, 12.4), Vector3(lying, 0.0, 0.7))
	_put(room, HomeProps.bottle(Color(0.16, 0.5, 0.34), Color(0.9, 0.85, 0.6)), Vector3(-7.2, 0.038, 12.45), Vector3(lying, 0.4, 0))
	_put(room, HomeProps.cloth(Color(0.2, 0.28, 0.4), Vector3(0.48, 0.11, 0.36), 4), Vector3(-8.75, 0.0, 12.2), Vector3(0, 0.5, 0))
	_put(room, HomeProps.sock(7), Vector3(-9.4, 0.0, 10.15), Vector3(0, 0.9, 0))   # socks
	_put(room, HomeProps.sock(8), Vector3(-9.25, 0.0, 10.32), Vector3(0, -0.4, 0))
	# The takeaway box on the rug, cans by the bed and the TV.
	_put(room, HomeProps.takeaway_box(), Vector3(-8.05, 0.012, 11.65), Vector3(0, 0.35, 0))
	_put(room, HomeProps.crushed_can(Color(0.15, 0.45, 0.85)), Vector3(-9.42, 0.028, 11.62), Vector3(0, 0.8, 0))
	_put(room, HomeProps.crushed_can(Color(0.9, 0.3, 0.45)), Vector3(-5.4, 0.028, 11.85), Vector3(0, -0.5, 0))
	_put(room, HomeProps.can(Color(0.9, 0.3, 0.45), Color(0.92, 0.94, 0.96)), Vector3(-4.87, 0.353, 10.85))
	_put(room, HomeProps.can(Color(0.15, 0.45, 0.85), Color(0.92, 0.94, 0.96)), Vector3(-4.93, 0.386, 11.5), Vector3(lying, 0.9, 0))
	_put(room, HomeProps.cup(Color(0.5, 0.6, 0.55), 1.2), Vector3(-9.2, 0.353, 12.8), Vector3(0, 2.0, 0))
	_put(room, HomeProps.paper_ball(0.032, 9), Vector3(-5.25, 0.028, 12.1))


## Dust hanging in the air; it catches the light.
static func _motes(room: Node3D) -> void:
	var p := CPUParticles3D.new()
	p.amount = 70
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(2.7, 1.1, 1.7)
	p.direction = Vector3(1, 0.1, 0.3)
	p.spread = 180.0
	p.gravity = Vector3(0, -0.002, 0)
	p.initial_velocity_min = 0.01
	p.initial_velocity_max = 0.04
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.set_color(1, Color(1, 1, 1, 0))
	ramp.add_point(0.3, Color(1, 1, 1, 1))
	ramp.add_point(0.7, Color(1, 1, 1, 1))
	p.color_ramp = ramp
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.92, 0.78, 0.4)
	m.albedo_texture = Room._soft_dot()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.disable_fog = true
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA   # (no blobs right in front of the camera)
	m.distance_fade_min_distance = 0.6
	m.distance_fade_max_distance = 1.4
	var q := QuadMesh.new()
	q.size = Vector2(0.009, 0.009)
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(-7.65, 1.3, 10.95)
	room.add_child(p)
