extends Node3D
## Builds the visuals of nearby service stations (see Stations) on their landing pad, each with a
## sign and a short beacon visible through the smog:
## - fuel (blue): a filling station, pumps under a canopy over the back half of the pad;
## - food (orange): a noodle bar kiosk with a lit serving hatch, awning, lanterns and stools;
## - sleep pods (purple): a capsule hostel, a wall of glowing pods with catwalks and a reception booth.
## The building fills the back half of the pad; the front half stays open to land on (and you can
## fly in under the fuel canopy). Each station is turned a random quarter (fixed per intersection).

@export var radius := 6              # intersections in each direction

var target: Node3D

var _nodes := {}                     # Vector2i -> Node3D
var _centre := Vector2i(1 << 20, 0)
var _pad_mat: StandardMaterial3D
var _metal: StandardMaterial3D
var _wall: StandardMaterial3D
var _glows := {}                     # Color -> unshaded material (shared)
var _lits := {}                      # "color/metallic/roughness" -> lit material (shared)
var _colors := {Stations.Type.FUEL: Color(0.25, 0.6, 1.0), Stations.Type.FOOD: Color(1.0, 0.55, 0.15),
	Stations.Type.POD: Color(0.7, 0.35, 1.0)}

const HALF := Stations.PAD_SIZE / 2.0
const FOOD_SIGNS := "food_sign"
const WARM := Color(1.0, 0.82, 0.55)
const LAMP := Color(0.92, 0.95, 1.0)
const DETAIL_RANGE := 400.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_inside_tree():
		for label: Label3D in get_tree().get_nodes_in_group(FOOD_SIGNS):
			label.text = StopNames.name_text(label.get_meta("name_data"))


func _ready() -> void:
	_pad_mat = _lit(Color(0.2, 0.21, 0.24), 0.0, 0.8)
	_metal = _lit(Color(0.34, 0.35, 0.38), 0.6, 0.4)
	_wall = _lit(Color(0.16, 0.15, 0.17), 0.0, 0.9)


func _process(_delta: float) -> void:
	if not target:
		return
	var c := Stations.intersection_of(target.global_position)
	if c == _centre:
		return
	_centre = c
	for key in _nodes.keys():
		var k: Vector2i = key
		if absi(k.x - c.x) > radius + 1 or absi(k.y - c.y) > radius + 1:
			(_nodes[k] as Node).queue_free()
			_nodes.erase(k)
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			var k2 := c + Vector2i(dx, dz)
			if _nodes.has(k2):
				continue
			var st := Stations.at(k2.x, k2.y)
			_nodes[k2] = _build(st) if not st.is_empty() else Node3D.new()
			add_child(_nodes[k2])


## The moving parts of a station that is built now (StationAct): "nozzle", "hose", "hose_from" (world), "count" (the
## pump's numbers), "hatch" (the open capsule's shutter); {} if it isn't there.
func parts(st: Dictionary) -> Dictionary:
	var node: Node3D = _nodes.get(Vector2i(int(st.ix), int(st.iz)))
	if not node or not node.has_meta("parts"):
		return {}
	var p: Dictionary = (node.get_meta("parts") as Dictionary).duplicate()
	if p.has("hose_from"):
		p.hose_from = node.global_transform * (p.hose_from as Vector3)
	return p


## Lit (fog-affected, sonar-ready) material, shared between stations.
func _lit(color: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var key := "%s/%s/%s" % [color, metallic, rough]
	if _lits.has(key):
		return _lits[key]
	var m := StandardMaterial3D.new()
	_lits[key] = m
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	Sonar.apply(m)
	return m


func _glow(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var key := Color(color, alpha)
	if _glows.has(key):
		return _glows[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = key
	m.disable_fog = true
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glows[key] = m
	return m


func _build(st: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.position = st.pos
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(int(st.ix), int(st.iz))) ^ 5151
	root.rotation.y = float(st.yaw)   # local +Z = the back (the wall, for wall ledges)
	var color: Color = _colors[int(st.type)]

	var body := StaticBody3D.new()
	body.collision_layer = World.LAYER_WORLD
	root.add_child(body)
	_solid(body, Vector3(Stations.PAD_SIZE, 1.0, Stations.PAD_SIZE), Vector3(0, -0.5, 0))
	_box(root, Vector3(Stations.PAD_SIZE, 1.0, Stations.PAD_SIZE), Vector3(0, -0.5, 0), _pad_mat, false)
	# Bottom 5 cm above the pad's, or the two faces flicker.
	_box(root, Vector3(Stations.PAD_SIZE + 0.4, 0.3, Stations.PAD_SIZE + 0.4), Vector3(0, -0.8, 0), _glow(color), false)
	# Landing markings in front of the taxi's place and behind it.
	var park: Vector3 = Stations.PARKED[int(st.type)]
	var long := 1.6 if absf(park.z) > 0.1 else 3.2
	for z in [park.y - long, park.y + long]:
		_box(root, Vector3(3.6 if long > 2.0 else 6.4, 0.02, 0.18), Vector3(park.x, 0.01, z), _glow(color))
	if st.kind == "wall":
		_ledge(root, body)

	var sign_at: Vector3
	match int(st.type):
		Stations.Type.FUEL:
			sign_at = _fuel(root, body, color)
		Stations.Type.FOOD:
			sign_at = _food(root, body, color, rng)
		_:
			sign_at = _pods(root, body, color, rng)

	var beacon := CylinderMesh.new()
	beacon.top_radius = 0.5
	beacon.bottom_radius = 0.5
	beacon.height = 60.0
	beacon.material = _glow(color, 0.35)
	_mesh(root, beacon, sign_at + Vector3(0, 32.0, 0))

	var label := Label3D.new()
	var nd: Dictionary = st.name_data
	if nd.is_empty():
		label.text = "SIGN_FUEL" if st.name == "FUEL" else "SIGN_PODS"   # Label3D translates keys itself
	else:
		# Food stall names are data: written out here, and again when the language changes.
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.set_meta("name_data", nd)
		label.add_to_group(FOOD_SIGNS)
		label.text = StopNames.name_text(nd)
	label.font_size = 64
	label.pixel_size = 0.03
	label.outline_size = 14
	label.modulate = color.lightened(0.4)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = sign_at + Vector3(0, 2.0, 0)
	root.add_child(label)
	return root


## Filling station: a canopy over the back half on four columns, two pump islands under it, and a
## price totem at a front corner. Returns where the sign goes.
func _fuel(root: Node3D, body: StaticBody3D, color: Color) -> Vector3:
	var h := 7.0
	var canopy := Vector3(Stations.PAD_SIZE + 0.4, 0.8, 8.4)
	var c_at := Vector3(0, h + 0.4, HALF - 4.2)
	_box(root, canopy, c_at, _metal)
	_solid(body, canopy, c_at)
	# Glowing band round the canopy's edge and lights underneath.
	_box(root, Vector3(canopy.x + 0.1, 0.3, 0.1), c_at + Vector3(0, 0, -canopy.z / 2.0 - 0.05), _glow(color))
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.1, 0.3, canopy.z), c_at + Vector3(sx * (canopy.x / 2.0 + 0.05), 0, 0), _glow(color))
	for x in [-5.0, 0.0, 5.0]:
		_box(root, Vector3(2.2, 0.05, 1.2), Vector3(x, h - 0.03, HALF - 4.2), _glow(LAMP))
	for sx in [-1.0, 1.0]:
		for z in [0.6, HALF - 0.4]:
			var col_at := Vector3(sx * (HALF - 0.4), h / 2.0, z)
			_box(root, Vector3(0.5, h, 0.5), col_at, _metal)
			_solid(body, Vector3(0.5, h, 0.5), col_at)
	# Pump islands: a kerb, two pumps with a lit screen facing the open side, a hose on each.
	for x in [-3.6, 3.6]:
		_box(root, Vector3(1.6, 0.3, 4.4), Vector3(x, 0.15, HALF - 4.0), _wall)
		_box(root, Vector3(1.7, 0.08, 4.5), Vector3(x, 0.32, HALF - 4.0), _glow(Color(1.0, 0.85, 0.2)))
		_solid(body, Vector3(1.6, 2.3, 4.4), Vector3(x, 1.15, HALF - 4.0))
		for z in [HALF - 5.2, HALF - 2.8]:
			_box(root, Vector3(1.0, 2.0, 0.8), Vector3(x, 1.3, z), _lit(Color(0.85, 0.87, 0.9), 0.3, 0.35))
			_box(root, Vector3(0.7, 0.5, 0.02), Vector3(x, 1.75, z - 0.41), _glow(color))
			_box(root, Vector3(0.7, 0.18, 0.02), Vector3(x, 0.55, z - 0.41), _glow(Color(1.0, 0.85, 0.2)))
			_pump_side(root, Vector3(x - signf(x) * 0.5, 0.0, z), -signf(x), x < 0.0 and z < HALF - 4.0)
	# Price totem at a front corner: tall dark slab with lit bands.
	var t_at := Vector3(HALF - 0.8, 4.5, -HALF + 0.8)
	_box(root, Vector3(1.4, 9.0, 0.5), t_at, _wall)
	_solid(body, Vector3(1.4, 9.0, 0.5), t_at)
	for i in 4:
		_box(root, Vector3(1.1, 0.55, 0.04), t_at + Vector3(0, 2.6 - i * 1.0, -0.27),
			_glow(color if i == 0 else Color(1.0, 0.85, 0.2)))
	return Vector3(t_at.x, 9.5, t_at.z)


## The side of a pump the taxi stands at (`at` = the foot of its face, `out` = which way that looks along x): the holster
## with the nozzle in it and its hose. `ours` = the one the driver uses (StationAct moves its nozzle).
func _pump_side(root: Node3D, at: Vector3, out: float, ours: bool) -> void:
	var dark := _lit(Color(0.06, 0.06, 0.07), 0.2, 0.5)
	_box(root, Vector3(0.05, 0.34, 0.2), at + Vector3(out * 0.025, 1.15, 0), dark)
	var nozzle := Node3D.new()
	# Its spout down into the pump.
	nozzle.transform = Transform3D(Basis.looking_at(Vector3(-out, -0.55, 0).normalized(), Vector3.UP), at + Vector3(out * 0.16, 1.2, 0))
	root.add_child(nozzle)
	_box(nozzle, Vector3(0.05, 0.06, 0.16), Vector3(0, 0, 0.0), _lit(Color(0.85, 0.12, 0.1), 0.1, 0.4))
	_box(nozzle, Vector3(0.035, 0.16, 0.045), Vector3(0, -0.075, 0.09), dark).rotation.x = -0.35
	_box(nozzle, Vector3(0.012, 0.012, 0.1), Vector3(0, -0.075, 0.03), dark)      # the trigger's guard
	var spout := CylinderMesh.new()
	spout.top_radius = 0.014
	spout.bottom_radius = 0.016
	spout.height = 0.2
	spout.material = _metal
	_mesh(nozzle, spout, Vector3(0, 0.0, -0.16)).rotation.x = PI / 2.0
	var hose := MeshInstance3D.new()
	hose.material_override = dark
	hose.visibility_range_end = DETAIL_RANGE
	root.add_child(hose)
	var from := at + Vector3(out * 0.06, 1.95, 0.32)
	_box(root, Vector3(0.12, 0.08, 0.08), from, dark)
	StationAct.draw_hose(hose, from, nozzle.transform * Vector3(0, -0.13, 0.12))
	if ours:
		var count := Label3D.new()
		count.text = "0.0\n$0"
		count.font_size = 48
		count.pixel_size = 0.0022
		count.modulate = Color(0.6, 1.0, 0.75)
		count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		count.position = at + Vector3(out * 0.022, 1.72, 0)
		count.rotation.y = out * PI / 2.0
		count.visibility_range_end = 60.0
		root.add_child(count)
		_box(root, Vector3(0.02, 0.34, 0.5), at + Vector3(out * 0.01, 1.72, 0), dark)
		root.set_meta("parts", {"nozzle": nozzle, "hose": hose, "hose_from": from, "count": count})


## Noodle bar: a kiosk over the back half with a lit serving hatch, a counter, a striped awning,
## paper lanterns and a row of stools. Returns where the sign goes.
func _food(root: Node3D, body: StaticBody3D, color: Color, rng: RandomNumberGenerator) -> Vector3:
	var k_size := Vector3(14.0, 4.8, 4.2)
	var k_at := Vector3(0, k_size.y / 2.0, HALF - k_size.z / 2.0 - 0.3)
	var front := k_at.z - k_size.z / 2.0
	_box(root, k_size, k_at, _lit(Color(0.22, 0.13, 0.1), 0.0, 0.8))
	_solid(body, k_size, k_at)
	# Lit kitchen behind the hatch, the counter in front of it.
	_box(root, Vector3(11.0, 1.9, 0.05), Vector3(0, 2.4, front - 0.03), _glow(WARM))
	for x in [-3.7, 0.0, 3.7]:   # hatch frame posts
		_box(root, Vector3(0.25, 1.9, 0.12), Vector3(x, 2.4, front - 0.08), _wall)
	var counter := Vector3(12.0, 1.1, 0.9)
	var ct_at := Vector3(0, 0.55, front - 0.45)
	_box(root, counter, ct_at, _lit(Color(0.45, 0.28, 0.16), 0.0, 0.6))
	_box(root, Vector3(12.2, 0.08, 1.0), ct_at + Vector3(0, 0.58, 0), _metal)
	_solid(body, counter, ct_at)
	# Awning in stripes, tilted down towards the front.
	var stripes := 8
	var w := 14.6 / stripes
	for i in stripes:
		var m := _glow(color.darkened(0.15)) if i % 2 == 0 else _lit(Color(0.92, 0.88, 0.8), 0.0, 0.7)
		var a := _box(root, Vector3(w, 0.12, 2.6), Vector3(-7.3 + w * (i + 0.5), 4.1, front - 1.1), m)
		a.rotation.x = -0.32
	# Paper lanterns along the awning's edge.
	for i in 5:
		var lantern := SphereMesh.new()
		lantern.radius = 0.32
		lantern.height = 0.75
		lantern.material = _glow(Color(1.0, 0.35, 0.2) if i % 2 == 0 else Color(1.0, 0.75, 0.3))
		_mesh(root, lantern, Vector3(-6.0 + i * 3.0, 3.25, front - 2.3)).visibility_range_end = DETAIL_RANGE
	# Stools (no collision: they are knee-high and you land in front of them).
	for i in 6:
		_stool(root, Vector3(-5.0 + i * 2.0, 0.0, front - 1.35), 0.75, color)
	_table(root, color)
	# Roof: a big lit bowl-shaped sign box and a vent stack.
	_box(root, Vector3(5.0, 1.6, 0.4), Vector3(0, k_size.y + 0.9, front + 0.6), _glow(color))
	_box(root, Vector3(4.6, 1.2, 0.05), Vector3(0, k_size.y + 0.9, front + 0.38), _glow(WARM))
	var vent_x := rng.randf_range(3.5, 6.0) * (1.0 if rng.randf() < 0.5 else -1.0)
	_box(root, Vector3(0.9, 2.2, 0.9), Vector3(vent_x, k_size.y + 1.1, k_at.z + 0.8), _metal)
	return Vector3(0, k_size.y + 2.4, front + 0.6)


## A round table with two stools and a bowl of noodles on it, where StationAct seats the driver.
func _table(root: Node3D, color: Color) -> void:
	var park: Vector3 = Stations.PARKED[Stations.Type.FOOD]
	var place := func(p: Vector2, y: float) -> Vector3:   # (car space -> pad space, the taxi standing sideways)
		return Vector3(park.x, y, park.y) + Basis(Vector3.UP, park.z) * Vector3(-p.x, 0.0, p.y)
	var wood := _lit(Color(0.5, 0.31, 0.17), 0.0, 0.5)
	var at: Vector3 = place.call(StationAct.TABLE, 0.0)
	for part: Array in [[0.42, 0.42, 0.04, StationAct.TABLE_H - 0.02, wood], [0.43, 0.43, 0.015, StationAct.TABLE_H - 0.045, _metal],
			[0.035, 0.035, StationAct.TABLE_H - 0.05, StationAct.TABLE_H / 2.0, _metal], [0.2, 0.24, 0.03, 0.015, _metal]]:
		_round(root, part[0], part[1], part[2], at + Vector3.UP * float(part[3]), part[4])
	var across := StationAct.TABLE * 2.0 - StationAct.STOOL
	for s: Vector2 in [StationAct.STOOL, across]:
		_stool(root, place.call(s, 0.0), StationAct.STOOL_H, color)
	var bowl_at: Vector3 = place.call(StationAct.TABLE - Vector2(0, 0.2), StationAct.TABLE_H)
	var bowl := HomeProps.lathe([Vector2(0.0, 0.0), Vector2(0.05, 0.0), Vector2(0.055, 0.012), Vector2(0.09, 0.035), Vector2(0.108, 0.075),
		Vector2(0.103, 0.076), Vector2(0.085, 0.04), Vector2(0.0, 0.03)],
		_lit(Color(0.75, 0.12, 0.1), 0.0, 0.25))
	bowl.position = bowl_at
	bowl.visibility_range_end = 80.0
	root.add_child(bowl)
	_round(root, 0.096, 0.09, 0.01, bowl_at + Vector3.UP * 0.052, _lit(Color(0.55, 0.25, 0.08), 0.0, 0.2))
	for i in 7:   # noodles lying in it
		var ring := TorusMesh.new()
		ring.inner_radius = 0.018 + 0.004 * (i % 3)
		ring.outer_radius = ring.inner_radius + 0.008
		ring.rings = 16
		ring.ring_segments = 6
		ring.material = _lit(Color(0.95, 0.8, 0.45), 0.0, 0.6)
		var mi := _mesh(root, ring, bowl_at + Vector3(0.045 * cos(i * 2.4) * (i / 7.0 + 0.3), 0.058, 0.045 * sin(i * 2.4) * (i / 7.0 + 0.3)))
		mi.rotation = Vector3(0.2 * sin(i * 1.7), i, 0.2 * cos(i * 1.3))
		mi.visibility_range_end = 80.0


func _stool(root: Node3D, at: Vector3, high: float, color: Color) -> void:
	_round(root, 0.19, 0.18, 0.06, at + Vector3.UP * (high - 0.03), _lit(color.darkened(0.35), 0.0, 0.6))
	_round(root, 0.03, 0.03, high - 0.06, at + Vector3.UP * (high - 0.06) / 2.0, _metal)
	_round(root, 0.15, 0.17, 0.02, at + Vector3.UP * 0.01, _metal)


func _round(root: Node3D, top: float, bottom: float, height: float, pos: Vector3, mat: Material) -> void:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.material = mat
	_mesh(root, c, pos).visibility_range_end = DETAIL_RANGE


## Capsule hostel: a wall of sleeping pods (rows of glowing hatches, some curtained) with catwalks,
## and a small reception booth at a front corner. Returns where the sign goes.
func _pods(root: Node3D, body: StaticBody3D, color: Color, rng: RandomNumberGenerator) -> Vector3:
	var cols := 5
	var rows := 4
	var pod := Vector2(2.6, 1.6)
	var gap := 0.3
	var w_size := Vector3(cols * (pod.x + gap) + gap, rows * (pod.y + 0.5) + 0.6, 3.4)
	var w_at := Vector3(0, w_size.y / 2.0, HALF - w_size.z / 2.0 - 0.2)
	var front := w_at.z - w_size.z / 2.0
	_open_wall(root, w_size, w_at, _lit(Color(0.85, 0.85, 0.88), 0.1, 0.5))
	_solid(body, w_size, w_at)
	for r in rows:
		var y := 0.6 + r * (pod.y + 0.5) + pod.y / 2.0
		for c in cols:
			var x := -w_size.x / 2.0 + gap + pod.x / 2.0 + c * (pod.x + gap)
			if r == 0 and c == OURS:
				_capsule(root, Vector3(x, y, front), color)
				continue
			# Dark rounded-ish rim, then the hatch: lit (someone inside), curtained or empty.
			_box(root, Vector3(pod.x, pod.y, 0.08), Vector3(x, y, front - 0.04), _wall)
			var roll := rng.randf()
			var inner: Color = WARM if roll < 0.35 else (color.lightened(0.2) if roll < 0.7 else Color(0.25, 0.22, 0.3))
			_box(root, Vector3(pod.x - 0.35, pod.y - 0.35, 0.04), Vector3(x, y, front - 0.1), _glow(inner))
			if roll >= 0.35 and roll < 0.7:   # curtain drawn part-way
				_box(root, Vector3((pod.x - 0.35) * rng.randf_range(0.3, 0.7), pod.y - 0.35, 0.04),
					Vector3(x - 0.4, y, front - 0.13), _lit(Color(0.3, 0.15, 0.4), 0.0, 0.9))
		# Catwalk with a glowing rail under each row above the ground floor.
		if r > 0:
			var cw_y := 0.6 + r * (pod.y + 0.5) - 0.2
			_box(root, Vector3(w_size.x, 0.12, 0.7), Vector3(0, cw_y, front - 0.35), _metal)
			_box(root, Vector3(w_size.x, 0.06, 0.06), Vector3(0, cw_y + 0.95, front - 0.68), _glow(color))
	# Ladder down one side.
	var lx := w_size.x / 2.0 + 0.25
	for sx in [-0.25, 0.25]:
		_box(root, Vector3(0.08, w_size.y - 0.6, 0.08), Vector3(lx + sx, (w_size.y - 0.6) / 2.0, front + 0.4), _metal)
	# Reception booth at a front corner with a lit window.
	var b_at := Vector3(-HALF + 1.6, 1.5, -HALF + 1.6)
	_box(root, Vector3(2.6, 3.0, 2.6), b_at, _lit(Color(0.85, 0.85, 0.88), 0.1, 0.5))
	_solid(body, Vector3(2.6, 3.0, 2.6), b_at)
	_box(root, Vector3(1.8, 1.0, 0.04), b_at + Vector3(0, 0.3, 1.32), _glow(WARM))
	_box(root, Vector3(2.8, 0.2, 2.8), b_at + Vector3(0, 1.6, 0), _glow(color))
	# Roof edge strip.
	_box(root, Vector3(w_size.x + 0.1, 0.25, 0.1), Vector3(0, w_size.y - 0.15, front - 0.05), _glow(color))
	return Vector3(0, w_size.y + 0.6, w_at.z)


const OURS := 1                      # which capsule of the ground row the driver sleeps in, from the left
const INSIDE := Vector2(2.3, 1.3)    # its opening
const DEEP := 1.3


## The hostel's wall with a hole for that capsule.
func _open_wall(root: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var x := -StationAct.CAPSULE.x
	var y := 1.4
	var front := at.z - size.z / 2.0
	var left := -size.x / 2.0
	var x0 := x - INSIDE.x / 2.0
	var x1 := x + INSIDE.x / 2.0
	var y0 := y - INSIDE.y / 2.0
	var y1 := y + INSIDE.y / 2.0
	for b: Array in [[left, x0, 0.0, size.y], [x1, -left, 0.0, size.y], [x0, x1, 0.0, y0], [x0, x1, y1, size.y]]:
		_box(root, Vector3(float(b[1]) - float(b[0]), float(b[3]) - float(b[2]), size.z),
			Vector3((float(b[0]) + float(b[1])) / 2.0, (float(b[2]) + float(b[3])) / 2.0, at.z), mat)
	_box(root, Vector3(INSIDE.x, INSIDE.y, size.z - DEEP), Vector3(x, y, front + DEEP + (size.z - DEEP) / 2.0), mat)


## The capsule the driver climbs into (`at` = the middle of its opening): rim, soft lining, mattress, pillow, a strip
## of light and a shutter that rolls up.
func _capsule(root: Node3D, at: Vector3, color: Color) -> void:
	var w := INSIDE.x
	var h := INSIDE.y
	for b: Array in [[Vector3(w + 0.3, 0.15, 0.08), Vector3(0, h / 2.0 + 0.075, 0)], [Vector3(w + 0.3, 0.15, 0.08), Vector3(0, -h / 2.0 - 0.075, 0)],
			[Vector3(0.15, h, 0.08), Vector3(w / 2.0 + 0.075, 0, 0)], [Vector3(0.15, h, 0.08), Vector3(-w / 2.0 - 0.075, 0, 0)]]:
		_box(root, b[0], at + (b[1] as Vector3) + Vector3(0, 0, -0.04), _wall)
	_box(root, Vector3(w, h, 0.02), at + Vector3(0, 0, DEEP - 0.02), _lit(color.lerp(Color(0.8, 0.78, 0.82), 0.7), 0.0, 0.9))
	_box(root, Vector3(w - 0.3, 0.04, 0.03), at + Vector3(0, h / 2.0 - 0.12, DEEP - 0.05), _glow(WARM))
	var low := StationAct.CAPSULE_H - (at.y - h / 2.0)      # the mattress' thickness
	var bed := HomeProps.cushion(Vector3(w - 0.04, low, DEEP - 0.06), _lit(Color(0.75, 0.76, 0.82), 0.0, 0.95))
	bed.position = at + Vector3(0, -h / 2.0 + low / 2.0, DEEP / 2.0)
	root.add_child(bed)
	var pillow := HomeProps.cushion(Vector3(0.4, 0.16, 0.6), _lit(Color(0.93, 0.93, 0.95), 0.0, 0.95))
	pillow.position = at + Vector3(-w / 2.0 + 0.27, -h / 2.0 + low + 0.07, 0.62)
	pillow.rotation.z = -0.25
	root.add_child(pillow)
	for m: MeshInstance3D in [bed, pillow]:
		m.visibility_range_end = 120.0
	var hatch := Node3D.new()                              # (scaled in y: it rolls up under the rim)
	hatch.position = at + Vector3(0, h / 2.0, -0.02)
	root.add_child(hatch)
	_box(hatch, Vector3(w, h, 0.03), Vector3(0, -h / 2.0, 0), _glow(color.lightened(0.2)))
	for i in 6:
		_box(hatch, Vector3(w, 0.02, 0.04), Vector3(0, -h * (i + 0.5) / 6.0, -0.005), _wall)
	root.set_meta("parts", {"hatch": hatch})


## Wall ledge: a deep steel beam under the pad along the wall and two slanted struts from under
## the pad's front corners down to the wall, so it reads as bolted to the tower.
func _ledge(root: Node3D, body: StaticBody3D) -> void:
	_box(root, Vector3(Stations.PAD_SIZE, 2.4, 1.2), Vector3(0, -2.2, HALF - 0.6), _metal, false)
	_solid(body, Vector3(Stations.PAD_SIZE, 2.4, 1.2), Vector3(0, -2.2, HALF - 0.6))
	for sx in [-1.0, 1.0]:
		var top := Vector3(sx * (HALF - 1.0), -1.0, -HALF + 1.5)
		var foot := Vector3(sx * (HALF - 1.0), -11.0, HALF)
		var seg := foot - top
		var mi := _box(root, Vector3(0.6, 0.6, seg.length()), (top + foot) / 2.0, _metal, false)
		mi.basis = Basis.looking_at(seg, Vector3.UP)
		_box(root, Vector3(0.12, 0.12, seg.length()), (top + foot) / 2.0 + Vector3(0, 0.36, 0), _glow(Color(1.0, 0.85, 0.2)), true).basis = Basis.looking_at(seg, Vector3.UP)


## Details (everything but the pad, its glowing edge and the beacon) drop out past DETAIL_RANGE.
func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, detail := true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := _mesh(parent, mesh, pos)
	if detail:
		mi.visibility_range_end = DETAIL_RANGE
	return mi


func _solid(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = pos
	body.add_child(col)


func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
