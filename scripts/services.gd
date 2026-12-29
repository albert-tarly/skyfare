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
var _queue: Array[Vector2i] = []     # still to build, the nearest last
var _centre := Vector2i(1 << 20, 0)
var _pad_mat: ShaderMaterial
var _metal: Material
var _wall: Material
var _shapes := {}                    # see _arrays
var _cushions := {}                  # size -> Mesh
var _decks := {}                     # "kind/color" -> textured material (Deck, shared)
var _glows := {}                     # Color -> unshaded material (shared)
var _lits := {}                      # "color/metallic/roughness" -> lit material (shared)
var _colors := {Stations.Type.FUEL: Color(0.25, 0.6, 1.0), Stations.Type.FOOD: Color(1.0, 0.55, 0.15),
	Stations.Type.POD: Color(0.7, 0.35, 1.0)}

const HALF := Stations.PAD_SIZE / 2.0
const FOOD_SIGNS := "food_sign"
const WARM := Color(1.0, 0.82, 0.55)
const LAMP := Color(0.92, 0.95, 1.0)
const DETAIL_RANGE := 400.0
const YELLOW := Color(0.85, 0.6, 0.06)
const BLACK := Color(0.05, 0.05, 0.06)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_inside_tree():
		for label: Label3D in get_tree().get_nodes_in_group(FOOD_SIGNS):
			label.text = StopNames.name_text(label.get_meta("name_data"))


func _ready() -> void:
	_pad_mat = Deck.material(Deck.Kind.PAD, Color(0.22, 0.23, 0.26), Vector3.ONE * Stations.PAD_SIZE, 0.6, Deck.Stripes.ALL_ROUND)
	_metal = _deck(Deck.Kind.PANELS, Color(0.36, 0.37, 0.41))
	_wall = _deck(Deck.Kind.ENAMEL, Color(0.17, 0.16, 0.19))


func _process(_delta: float) -> void:
	if not target:
		return
	var c := Stations.intersection_of(target.global_position)
	if c == _centre:
		if not _queue.is_empty():            # one a frame, so entering a new block doesn't hitch
			_add(_queue.pop_back())
		return
	var first := _nodes.is_empty()
	_centre = c
	_queue.clear()
	for key in _nodes.keys():
		var k: Vector2i = key
		if absi(k.x - c.x) > radius + 1 or absi(k.y - c.y) > radius + 1:
			(_nodes[k] as Node).queue_free()
			_nodes.erase(k)
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			var k2 := c + Vector2i(dx, dz)
			if not _nodes.has(k2):
				_queue.append(k2)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() > (b - c).length_squared())
	if first:
		while not _queue.is_empty():
			_add(_queue.pop_back())


func _add(k: Vector2i) -> void:
	if _nodes.has(k):
		return
	var st := Stations.at(k.x, k.y)
	_nodes[k] = _build(st) if not st.is_empty() else Node3D.new()
	add_child(_nodes[k])


## The moving parts of a station that is built now (StationAct): "nozzle", "hose", "hose_from" (world), "count" (the
## pump's numbers), "hatch" (the open capsule's shutter); {} if it isn't there.
func parts(st: Dictionary) -> Dictionary:
	if is_inside_tree() and not _nodes.has(Vector2i(int(st.ix), int(st.iz))):
		_add(Vector2i(int(st.ix), int(st.iz)))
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


## Textured metal, paint, wood or tiles (Deck), shared between stations.
func _deck(kind: Deck.Kind, color: Color) -> ShaderMaterial:
	var key := "%d/%s" % [kind, color]
	if not _decks.has(key):
		_decks[key] = Deck.material(kind, color)
	return _decks[key]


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
			sign_at = _food(root, body, color, rng, Stations.meal_price((st.pos as Vector3).y))
		_:
			sign_at = _pods(root, body, color, rng)
	_merge(root)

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
	for x in [-4.6, 3.4]:   # machines on its roof
		_box(root, Vector3(1.9, 1.0, 1.5), c_at + Vector3(x, 0.9, 1.4), _deck(Deck.Kind.SHUTTER, Color(0.5, 0.51, 0.54)))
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
			# A bumper of rubber and yellow paint round its foot, an extinguisher on it.
			for i in 4:
				_box(root, Vector3(0.62, 0.28, 0.62), Vector3(col_at.x, 0.14 + i * 0.28, z), _deck(Deck.Kind.ENAMEL, YELLOW if i % 2 == 0 else BLACK))
			var ext := Vector3(col_at.x - sx * 0.35, 1.55, z)
			_round(root, 0.08, 0.08, 0.42, ext, _deck(Deck.Kind.ENAMEL, Color(0.8, 0.08, 0.05)))
			_round(root, 0.03, 0.04, 0.1, ext + Vector3.UP * 0.26, _lit(BLACK, 0.2, 0.5))
	# Pump islands: a kerb, two pumps with a lit screen facing the open side, a hose on each.
	for x in [-3.6, 3.6]:
		_box(root, Vector3(1.6, 0.3, 4.4), Vector3(x, 0.15, HALF - 4.0), _wall)
		_box(root, Vector3(1.7, 0.08, 4.5), Vector3(x, 0.32, HALF - 4.0), _deck(Deck.Kind.ENAMEL, YELLOW))
		_box(root, Vector3(1.72, 0.03, 4.52), Vector3(x, 0.3, HALF - 4.0), _glow(Color(1.0, 0.85, 0.2)))
		for z in [HALF - 6.0, HALF - 2.0]:   # posts at its ends keep the cars off the pumps
			for i in 4:
				_round(root, 0.1, 0.1, 0.2, Vector3(x, 0.46 + i * 0.2, z), _deck(Deck.Kind.ENAMEL, YELLOW if i % 2 else BLACK))
		# A bin and a bucket between the two pumps.
		_round(root, 0.24, 0.2, 0.62, Vector3(x + signf(x) * 0.4, 0.67, HALF - 4.0), _deck(Deck.Kind.ENAMEL, Color(0.2, 0.33, 0.3)))
		_round(root, 0.26, 0.26, 0.05, Vector3(x + signf(x) * 0.4, 1.0, HALF - 4.0), _lit(BLACK, 0.2, 0.5))
		_solid(body, Vector3(1.6, 2.3, 4.4), Vector3(x, 1.15, HALF - 4.0))
		for z in [HALF - 5.2, HALF - 2.8]:
			_box(root, Vector3(1.0, 2.0, 0.8), Vector3(x, 1.3, z), _deck(Deck.Kind.ENAMEL, Color(0.86, 0.87, 0.88)))
			# A dark foot, a painted band, a cap with a lamp in it; frames round the screen and the lit plate.
			_box(root, Vector3(1.04, 0.16, 0.84), Vector3(x, 0.44, z), _lit(BLACK, 0.2, 0.6))
			_box(root, Vector3(1.02, 0.3, 0.82), Vector3(x, 0.98, z), _deck(Deck.Kind.ENAMEL, color.darkened(0.25)))
			_box(root, Vector3(1.1, 0.1, 0.9), Vector3(x, 2.33, z), _deck(Deck.Kind.ENAMEL, color.darkened(0.25)))
			_box(root, Vector3(0.8, 0.2, 0.3), Vector3(x, 2.48, z), _glow(color))
			_box(root, Vector3(0.8, 0.6, 0.02), Vector3(x, 1.75, z - 0.4), _lit(BLACK, 0.2, 0.5))
			for i in 6:   # buttons
				_box(root, Vector3(0.07, 0.05, 0.02), Vector3(x - 0.12 + (i % 3) * 0.12, 1.33 - (i / 3) * 0.08, z - 0.41), _lit(Color(0.5, 0.5, 0.52), 0.2, 0.5))
			_box(root, Vector3(0.7, 0.5, 0.02), Vector3(x, 1.75, z - 0.41), _glow(color))
			_box(root, Vector3(0.7, 0.18, 0.02), Vector3(x, 0.55, z - 0.41), _glow(Color(1.0, 0.85, 0.2)))
			_pump_side(root, Vector3(x - signf(x) * 0.5, 0.0, z), -signf(x), x < 0.0 and z < HALF - 4.0)
	# Price totem at a front corner: tall dark slab with lit bands.
	var t_at := Vector3(HALF - 0.8, 4.5, -HALF + 0.8)
	_box(root, Vector3(1.4, 9.0, 0.5), t_at, _wall)
	_solid(body, Vector3(1.4, 9.0, 0.5), t_at)
	_box(root, Vector3(1.6, 0.5, 0.7), Vector3(t_at.x, 0.25, t_at.z), _deck(Deck.Kind.ENAMEL, YELLOW))
	_box(root, Vector3(1.5, 0.12, 0.6), t_at + Vector3(0, 4.5, 0), _metal)
	_box(root, Vector3(1.1, 0.55, 0.04), t_at + Vector3(0, 3.6, -0.27), _glow(color))
	for row: Array in [["$%.2f" % Economy.FUEL_PRICE, 2.7], ["24/7", 1.9]]:
		_box(root, Vector3(1.2, 0.62, 0.04), t_at + Vector3(0, row[1], -0.26), _lit(BLACK, 0.2, 0.5))
		_text(root, row[0], 0.44, t_at + Vector3(0, row[1], -0.29), Color(1.0, 0.8, 0.2), 200.0)
	for i in 5:
		_box(root, Vector3(1.1, 0.08, 0.04), t_at + Vector3(0, 1.0 - i * 0.22, -0.27), _glow(color.darkened(0.12 * i)))
	# At the back: two drinks machines, a rack of battery cells.
	_machine(root, body, Vector3(0.7, 0, HALF - 0.75), Color(0.75, 0.1, 0.12))
	_machine(root, body, Vector3(1.9, 0, HALF - 0.75), color.darkened(0.3))
	_solid(body, Vector3(1.6, 1.5, 0.7), Vector3(-0.9, 0.75, HALF - 0.75))
	for y in [0.06, 0.75, 1.45]:
		_box(root, Vector3(1.6, 0.06, 0.7), Vector3(-0.9, y, HALF - 0.75), _metal)
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.06, 1.5, 0.7), Vector3(-0.9 + sx * 0.8, 0.75, HALF - 0.75), _metal)
	for i in 8:
		var cell := Vector3(-1.45 + (i % 4) * 0.36, 0.36 + (i / 4) * 0.69, HALF - 0.8)
		_round(root, 0.13, 0.13, 0.5, cell, _deck(Deck.Kind.ENAMEL, YELLOW if i % 3 else Color(0.8, 0.3, 0.1)))
		_round(root, 0.135, 0.135, 0.05, cell + Vector3.UP * 0.1, _glow(color))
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
		nozzle.set_meta("moves", true)
		hose.set_meta("moves", true)
		root.set_meta("parts", {"nozzle": nozzle, "hose": hose, "hose_from": from, "count": count})


## Noodle bar: a kiosk over the back half with a lit serving hatch, a counter, a striped awning,
## paper lanterns and a row of stools. Returns where the sign goes.
func _food(root: Node3D, body: StaticBody3D, color: Color, rng: RandomNumberGenerator, price: int) -> Vector3:
	var k_size := Vector3(14.0, 4.8, 4.2)
	var k_at := Vector3(0, k_size.y / 2.0, HALF - k_size.z / 2.0 - 0.3)
	var front := k_at.z - k_size.z / 2.0
	_box(root, k_size, k_at, _deck(Deck.Kind.PLANKS, Color(0.42, 0.2, 0.13)))
	_solid(body, k_size, k_at)
	# Lit kitchen behind the hatch, the counter in front of it.
	_box(root, Vector3(11.0, 1.9, 0.05), Vector3(0, 2.4, front - 0.03), _glow(WARM))
	for x in [-3.7, 0.0, 3.7]:   # hatch frame posts
		_box(root, Vector3(0.25, 1.9, 0.12), Vector3(x, 2.4, front - 0.08), _wall)
	var counter := Vector3(12.0, 1.1, 0.9)
	var ct_at := Vector3(0, 0.55, front - 0.45)
	_box(root, counter, ct_at, _deck(Deck.Kind.TILES, Color(0.62, 0.14, 0.1)))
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
	_kitchen(root, body, color, front, price)
	# Roof: a big lit bowl-shaped sign box and a vent stack.
	_box(root, Vector3(5.0, 1.6, 0.4), Vector3(0, k_size.y + 0.9, front + 0.6), _glow(color))
	_box(root, Vector3(4.6, 1.2, 0.05), Vector3(0, k_size.y + 0.9, front + 0.38), _glow(WARM))
	var vent_x := rng.randf_range(3.5, 6.0) * (1.0 if rng.randf() < 0.5 else -1.0)
	_box(root, Vector3(0.9, 2.2, 0.9), Vector3(vent_x, k_size.y + 1.1, k_at.z + 0.8), _metal)
	_box(root, Vector3(1.2, 0.12, 1.2), Vector3(vent_x, k_size.y + 2.4, k_at.z + 0.8), _metal)
	_box(root, Vector3(14.4, 0.25, 4.6), Vector3(0, k_size.y + 0.1, k_at.z), _metal)
	_box(root, Vector3(2.0, 1.1, 1.4), Vector3(-vent_x, k_size.y + 0.75, k_at.z + 0.6), _deck(Deck.Kind.SHUTTER, Color(0.5, 0.51, 0.54)))
	return Vector3(0, k_size.y + 2.4, front + 0.6)


## Behind the hatch: shelves of bottles and bowls in front of the light; steaming pots, chopsticks and lamps on the
## counter; short curtains; a menu board with the meal's real price; gas bottles and crates beside the kiosk.
func _kitchen(root: Node3D, body: StaticBody3D, color: Color, front: float, price: int) -> void:
	var steel := _lit(Color(0.6, 0.61, 0.64), 0.7, 0.3)
	_box(root, Vector3(11.0, 0.05, 0.14), Vector3(0, 2.75, front - 0.1), _deck(Deck.Kind.PLANKS, Color(0.45, 0.28, 0.16)))
	var glass := [Color(0.1, 0.35, 0.15), Color(0.45, 0.12, 0.05), Color(0.75, 0.55, 0.15), Color(0.12, 0.2, 0.42)]
	for i in 34:
		var x := -5.3 + i * 0.32
		if absf(absf(x) - 3.7) < 0.22 or absf(x) < 0.22:   # (the hatch's posts)
			continue
		if i % 5 == 4:
			_round(root, 0.1, 0.06, 0.09, Vector3(x, 2.82, front - 0.1), _lit(Color(0.85, 0.83, 0.78), 0.0, 0.3))
			continue
		var m := _lit(glass[(i * 7) % 4], 0.0, 0.2)
		var tall := 0.2 + 0.05 * (i * 3 % 3)
		_round(root, 0.045, 0.05, tall, Vector3(x, 2.78 + tall / 2.0, front - 0.1), m)
		_round(root, 0.018, 0.02, 0.09, Vector3(x, 2.82 + tall, front - 0.1), m)
	# Short curtains over the hatch, a gap between each two.
	for i in 12:
		var cx := -5.0 + i * 0.91
		_box(root, Vector3(0.8, 0.42, 0.03), Vector3(cx, 3.2, front - 0.2), _lit(Color(0.6, 0.07, 0.06) if i % 2 == 0 else Color(0.09, 0.13, 0.3), 0.0, 0.95))
		_round(root, 0.12, 0.12, 0.02, Vector3(cx, 3.2, front - 0.22), _lit(Color(0.92, 0.88, 0.8), 0.0, 0.9)).rotation.x = PI / 2.0
	for x in [-4.6, -2.4, 4.8]:   # pots on the counter
		var y := 1.17
		_round(root, 0.27, 0.25, 0.34, Vector3(x, y + 0.17, front - 0.35), steel)
		_round(root, 0.29, 0.29, 0.03, Vector3(x, y + 0.35, front - 0.35), steel)
		_round(root, 0.04, 0.04, 0.05, Vector3(x, y + 0.39, front - 0.35), _lit(BLACK, 0.2, 0.5))
	for i in 6:   # at each stool: a jar of chopsticks, a sauce bottle, every other one a bowl
		var x := -4.75 + i * 2.0
		_round(root, 0.05, 0.045, 0.12, Vector3(x, 1.23, front - 0.55), _lit(Color(0.2, 0.3, 0.45), 0.0, 0.4))
		for k in 4:
			_round(root, 0.006, 0.005, 0.22, Vector3(x - 0.02 + k * 0.013, 1.32, front - 0.55 + (k % 2) * 0.02), _lit(Color(0.75, 0.55, 0.3), 0.0, 0.6))
		_round(root, 0.03, 0.035, 0.15, Vector3(x + 0.16, 1.25, front - 0.5), _lit(Color(0.7, 0.08, 0.04), 0.0, 0.3))
		if i % 2 == 0:
			_round(root, 0.12, 0.06, 0.09, Vector3(x - 0.3, 1.22, front - 0.65), _lit(Color(0.88, 0.86, 0.8), 0.0, 0.3))
	_round(root, 0.025, 0.025, 12.4, Vector3(0, 0.22, front - 1.0), steel).rotation.z = PI / 2.0     # the foot rail
	# The menu: a board on the kiosk's end of the hatch side, with a price.
	var at := Vector3(6.25, 2.35, front - 0.06)
	_box(root, Vector3(1.2, 1.7, 0.08), at, _deck(Deck.Kind.PLANKS, Color(0.3, 0.18, 0.11)))
	_box(root, Vector3(1.04, 1.54, 0.02), at + Vector3(0, 0, -0.045), _lit(BLACK, 0.0, 0.8))
	_round(root, 0.27, 0.12, 0.2, at + Vector3(0, 0.3, -0.06), _glow(color)).scale.z = 0.12
	for i in 3:
		_box(root, Vector3(0.025, 0.2, 0.01), at + Vector3(-0.12 + i * 0.12, 0.54, -0.06), _glow(WARM))
	_text(root, Economy.money(price), 0.3, at + Vector3(0, -0.12, -0.06), WARM, 120.0)
	for i in 3:
		_box(root, Vector3(0.7 - 0.1 * i, 0.03, 0.01), at + Vector3(0, -0.4 - i * 0.11, -0.06), _lit(Color(0.7, 0.66, 0.58), 0.0, 0.9))
	# Beside the kiosk: gas bottles on one side, crates and sacks on the other.
	for i in 3:
		var g := Vector3(7.5, 0.0, front + 0.6 + i * 0.52)
		_round(root, 0.2, 0.2, 1.1, g + Vector3.UP * 0.55, _deck(Deck.Kind.ENAMEL, Color(0.75, 0.32, 0.08) if i != 1 else Color(0.5, 0.55, 0.58)))
		_round(root, 0.07, 0.16, 0.14, g + Vector3.UP * 1.17, steel)
	_solid(body, Vector3(0.5, 1.3, 1.6), Vector3(7.5, 0.65, front + 1.1))
	for c: Array in [[0.0, 0.0, 0.1], [0.0, 0.75, -0.15], [0.85, 0.0, -0.05]]:
		var b := Vector3(-7.45, 0.25 + float(c[1]) * 0.66, front + 0.5 + float(c[0]))
		_box(root, Vector3(0.6, 0.48, 0.72), b, _deck(Deck.Kind.PLANKS, Color(0.55, 0.4, 0.24))).rotation.y = c[2]
	_solid(body, Vector3(0.7, 1.0, 1.7), Vector3(-7.45, 0.5, front + 0.95))
	# A string of bulbs from the roof's corners, sagging.
	for i in 23:
		var u := i / 22.0
		var p := Vector3(-7.2 + 14.4 * u, 5.0 - 0.45 * sin(u * PI * 3.0) * sin(u * PI * 3.0), front - 0.2)
		_round(root, 0.05, 0.05, 0.1, p, _glow(WARM if i % 2 == 0 else Color(1.0, 0.45, 0.25)))


## A round table with two stools and a bowl of noodles on it, where StationAct seats the driver.
func _table(root: Node3D, color: Color) -> void:
	var park: Vector3 = Stations.PARKED[Stations.Type.FOOD]
	var place := func(p: Vector2, y: float) -> Vector3:   # (car space -> pad space, the taxi standing sideways)
		return Vector3(park.x, y, park.y) + Basis(Vector3.UP, park.z) * Vector3(-p.x, 0.0, p.y)
	var wood := Deck.material(Deck.Kind.WOOD, Color(0.62, 0.36, 0.17))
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


func _round(root: Node3D, top: float, bottom: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = 8 if maxf(top, bottom) < 0.06 else 20
	c.rings = 0
	c.material = mat
	var mi := _mesh(root, c, pos)
	mi.visibility_range_end = DETAIL_RANGE if maxf(maxf(top, bottom) * 2.0, height) > 0.4 else 90.0
	return mi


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
	_open_wall(root, w_size, w_at, _deck(Deck.Kind.PANELS, Color(0.78, 0.77, 0.84)))
	_solid(body, w_size, w_at)
	for r in rows:
		var y := 0.6 + r * (pod.y + 0.5) + pod.y / 2.0
		for c in cols:
			var x := -w_size.x / 2.0 + gap + pod.x / 2.0 + c * (pod.x + gap)
			# Its number, a lamp (green = free) and a vent, in the strip over it.
			_text(root, "%d%02d" % [r + 1, c + 1], 0.17, Vector3(x - pod.x / 2.0 + 0.3, y + pod.y / 2.0 + 0.13, front - 0.02), Color(0.25, 0.2, 0.32), 60.0)
			_box(root, Vector3(0.5, 0.1, 0.02), Vector3(x + pod.x / 2.0 - 0.4, y + pod.y / 2.0 + 0.13, front - 0.01), _deck(Deck.Kind.SHUTTER, Color(0.3, 0.3, 0.34)))
			if r == 0 and c == OURS:
				_box(root, Vector3(0.1, 0.1, 0.03), Vector3(x, y + pod.y / 2.0 + 0.13, front - 0.02), _glow(Color(0.3, 1.0, 0.45)))
				_capsule(root, Vector3(x, y, front), color)
				continue
			# Dark rounded-ish rim, then the hatch: lit (someone inside), curtained or empty.
			_box(root, Vector3(pod.x, pod.y, 0.08), Vector3(x, y, front - 0.04), _wall)
			var roll := rng.randf()
			var inner: Color = WARM if roll < 0.35 else (color.lightened(0.2) if roll < 0.7 else Color(0.25, 0.22, 0.3))
			_box(root, Vector3(pod.x - 0.35, pod.y - 0.35, 0.04), Vector3(x, y, front - 0.1), _glow(inner))
			_box(root, Vector3(0.1, 0.1, 0.03), Vector3(x, y + pod.y / 2.0 + 0.13, front - 0.02), _glow(Color(1.0, 0.25, 0.2) if roll < 0.7 else Color(0.3, 1.0, 0.45)))
			if roll < 0.35:   # someone in there: a pillow and a blanket against the light
				_box(root, Vector3(0.5, 0.2, 0.02), Vector3(x - 0.75, y - 0.45, front - 0.125), _lit(Color(0.9, 0.88, 0.85), 0.0, 0.9))
				_box(root, Vector3(1.45, 0.34, 0.02), Vector3(x + 0.3, y - 0.42, front - 0.125), _lit(Color(0.3, 0.22, 0.5) if c % 2 else Color(0.2, 0.36, 0.45), 0.0, 0.95))
			else:
				_box(root, Vector3(0.05, 0.3, 0.05), Vector3(x + pod.x / 2.0 - 0.32, y, front - 0.14), _lit(Color(0.7, 0.7, 0.74), 0.7, 0.3))
			if roll >= 0.35 and roll < 0.7:   # curtain drawn part-way
				_box(root, Vector3((pod.x - 0.35) * rng.randf_range(0.3, 0.7), pod.y - 0.35, 0.04),
					Vector3(x - 0.4, y, front - 0.13), _lit(Color(0.3, 0.15, 0.4), 0.0, 0.9))
		# Catwalk with a glowing rail under each row above the ground floor.
		if r > 0:
			var cw_y := 0.6 + r * (pod.y + 0.5) - 0.2
			_box(root, Vector3(w_size.x, 0.12, 0.7), Vector3(0, cw_y, front - 0.35), _metal)
			for i in 11:
				_box(root, Vector3(0.05, 0.95, 0.05), Vector3(lerpf(-w_size.x / 2.0 + 0.05, w_size.x / 2.0 - 0.05, i / 10.0), cw_y + 0.5, front - 0.68), _lit(Color(0.3, 0.3, 0.34), 0.6, 0.4))
			_box(root, Vector3(w_size.x, 0.03, 0.03), Vector3(0, cw_y + 0.5, front - 0.68), _lit(Color(0.3, 0.3, 0.34), 0.6, 0.4))
			_box(root, Vector3(w_size.x, 0.06, 0.06), Vector3(0, cw_y + 0.95, front - 0.68), _glow(color))
	# Ladder down one side.
	var lx := w_size.x / 2.0 + 0.25
	for sx in [-0.25, 0.25]:
		_box(root, Vector3(0.08, w_size.y - 0.6, 0.08), Vector3(lx + sx, (w_size.y - 0.6) / 2.0, front + 0.4), _metal)
	for i in int((w_size.y - 0.8) / 0.32):
		_box(root, Vector3(0.5, 0.04, 0.05), Vector3(lx, 0.32 + i * 0.32, front + 0.4), _lit(Color(0.45, 0.45, 0.5), 0.6, 0.4))
	# On the roof: air conditioners and a water tank. By the far end of the wall: a drinks machine, lockers, a bench.
	for x in [-5.0, -3.0, 4.6]:
		_box(root, Vector3(1.5, 0.9, 1.2), Vector3(x, w_size.y + 0.45, w_at.z + 0.5), _deck(Deck.Kind.SHUTTER, Color(0.52, 0.52, 0.56)))
	_round(root, 0.8, 0.8, 1.5, Vector3(2.4, w_size.y + 0.75, w_at.z + 0.5), _metal)
	_machine(root, body, Vector3(7.35, 0, 1.0), color.darkened(0.35), -PI / 2.0)
	_solid(body, Vector3(0.6, 1.9, 1.8), Vector3(7.45, 0.95, -0.7))
	for i in 3:
		for y in [0.5, 1.4]:
			_box(root, Vector3(0.6, 0.88, 0.58), Vector3(7.45, y, -1.3 + i * 0.6), _deck(Deck.Kind.ENAMEL, color.darkened(0.45) if (i + int(y)) % 2 else Color(0.5, 0.48, 0.56)))
			_box(root, Vector3(0.03, 0.12, 0.04), Vector3(7.13, y, -1.5 + i * 0.6), _lit(BLACK, 0.2, 0.5))
	_box(root, Vector3(0.5, 0.07, 1.9), Vector3(7.3, 0.48, -3.3), _deck(Deck.Kind.PLANKS, Color(0.5, 0.33, 0.2)))
	for z in [-4.0, -2.6]:
		_box(root, Vector3(0.4, 0.45, 0.08), Vector3(7.3, 0.22, z), _metal)
	# Reception booth at a front corner with a lit window.
	var b_at := Vector3(-HALF + 1.6, 1.5, -HALF + 1.6)
	_box(root, Vector3(2.6, 3.0, 2.6), b_at, _deck(Deck.Kind.PANELS, Color(0.78, 0.77, 0.84)))
	_solid(body, Vector3(2.6, 3.0, 2.6), b_at)
	_box(root, Vector3(1.8, 1.0, 0.04), b_at + Vector3(0, 0.3, 1.32), _glow(WARM))
	_box(root, Vector3(2.8, 0.2, 2.8), b_at + Vector3(0, 1.6, 0), _glow(color))
	# Its window: a sill with a bell, a screen and a plant behind the glass; a door on the pad's side with a lamp over it.
	_box(root, Vector3(2.0, 0.08, 0.4), b_at + Vector3(0, -0.25, 1.5), _metal)
	_round(root, 0.03, 0.08, 0.06, b_at + Vector3(0.5, -0.18, 1.55), _lit(Color(0.9, 0.7, 0.25), 0.8, 0.25))
	_box(root, Vector3(0.45, 0.32, 0.02), b_at + Vector3(-0.45, 0.02, 1.35), _lit(BLACK, 0.2, 0.4))
	_round(root, 0.1, 0.07, 0.16, b_at + Vector3(0.65, -0.08, 1.38), _lit(Color(0.6, 0.3, 0.2), 0.0, 0.8))
	for i in 5:
		_box(root, Vector3(0.04, 0.36, 0.01), b_at + Vector3(0.65 + (i - 2) * 0.05, 0.16, 1.37), _lit(Color(0.12, 0.35, 0.15), 0.0, 0.8)).rotation.z = (2 - i) * 0.28
	_box(root, Vector3(0.04, 2.2, 1.0), b_at + Vector3(1.32, -0.4, -0.3), _deck(Deck.Kind.SHUTTER, color.darkened(0.45)))
	_box(root, Vector3(0.08, 0.1, 0.7), b_at + Vector3(1.34, 0.85, -0.3), _glow(WARM))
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


## A cushion, worked out once per size (it takes ~20 ms) and shared by every hostel.
func _cushion(size: Vector3, mat: Material) -> MeshInstance3D:
	if not _cushions.has(size):
		var made := HomeProps.cushion(size, mat)
		_cushions[size] = made.mesh
		made.free()
	var mi := MeshInstance3D.new()
	mi.mesh = _cushions[size]
	mi.material_override = mat
	mi.set_meta("moves", true)      # (kept out of _merge: too many points to add up each time)
	return mi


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
	var bed := _cushion(Vector3(w - 0.04, low, DEEP - 0.06), _lit(Color(0.75, 0.76, 0.82), 0.0, 0.95))
	bed.position = at + Vector3(0, -h / 2.0 + low / 2.0, DEEP / 2.0)
	root.add_child(bed)
	var pillow := _cushion(Vector3(0.4, 0.16, 0.6), _lit(Color(0.93, 0.93, 0.95), 0.0, 0.95))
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
	hatch.set_meta("moves", true)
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


## A drinks machine (`at` = the middle of its foot, `turn` 0 = facing the front of the pad): lit shelves of cans behind glass.
func _machine(root: Node3D, body: StaticBody3D, at: Vector3, paint: Color, turn := 0.0) -> void:
	var m := Node3D.new()
	m.position = at
	m.rotation.y = turn
	root.add_child(m)
	_box(m, Vector3(1.05, 1.95, 0.75), Vector3(0, 0.98, 0), _deck(Deck.Kind.ENAMEL, paint))
	_box(m, Vector3(0.7, 1.25, 0.02), Vector3(-0.1, 1.2, -0.38), _glow(LAMP.darkened(0.25)))
	var tins := [Color(0.85, 0.15, 0.1), Color(0.1, 0.5, 0.85), Color(0.95, 0.7, 0.1), Color(0.2, 0.65, 0.3)]
	for i in 24:
		_round(m, 0.036, 0.036, 0.15, Vector3(-0.38 + (i % 6) * 0.112, 0.72 + (i / 6) * 0.3, -0.42), _lit(tins[(i / 6 + (i % 6) / 3) % 4], 0.3, 0.35))
	for i in 4:
		_box(m, Vector3(0.7, 0.02, 0.09), Vector3(-0.1, 0.635 + i * 0.3, -0.42), _lit(Color(0.6, 0.61, 0.64), 0.7, 0.3))
	_box(m, Vector3(0.14, 0.3, 0.02), Vector3(0.38, 1.3, -0.385), _lit(BLACK, 0.2, 0.5))
	_box(m, Vector3(0.09, 0.05, 0.02), Vector3(0.38, 1.38, -0.4), _glow(Color(0.4, 1.0, 0.6)))
	_box(m, Vector3(0.6, 0.18, 0.03), Vector3(-0.1, 0.35, -0.385), _lit(BLACK, 0.2, 0.5))
	var turned := absf(sin(turn)) > 0.5
	_solid(body, Vector3(0.8, 1.95, 1.05) if turned else Vector3(1.05, 1.95, 0.8), at + Vector3(0, 0.98, 0))


## Letters `high` m tall on a face looking at the pad's front (-Z), the same in every language.
func _text(root: Node3D, text: String, high: float, at: Vector3, color: Color, seen: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.font_size = 48
	l.pixel_size = high / 48.0
	l.outline_size = 0
	l.modulate = color
	l.position = at
	l.rotation.y = PI
	l.double_sided = false
	l.visibility_range_end = seen
	root.add_child(l)


## All the still pieces of a station that share a material and a range become one mesh: a handful to draw instead of
## hundreds. What moves (StationAct's parts, meta "moves") stays as it is.
func _merge(root: Node3D) -> void:
	var sums := {}                       # [material, range] -> [verts, normals, indices]
	var gone: Array[Node] = []
	var todo: Array = [[root, Transform3D(), false]]
	while not todo.is_empty():
		var step: Array = todo.pop_back()
		for child in (step[0] as Node).get_children():
			if not child is Node3D:
				continue
			var moves: bool = step[2] or child.has_meta("moves")
			var xf: Transform3D = (step[1] as Transform3D) * (child as Node3D).transform
			todo.append([child, xf, moves])
			var mi := child as MeshInstance3D
			if not mi:
				continue
			var shape: Mesh = mi.get_meta("shape", mi.mesh)
			if moves or mi.visibility_range_end <= 0.0:   # (the pad, its glowing edge and the beacon are seen from afar)
				if mi.has_meta("shape"):
					mi.mesh = shape
				continue
			var prim := shape as PrimitiveMesh
			var arrays: Array = _arrays(prim) if prim else shape.surface_get_arrays(0)
			var key := [prim.material if prim else (mi.material_override if mi.material_override else shape.surface_get_material(0)), mi.visibility_range_end]
			if not sums.has(key):
				sums[key] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
			var sum: Array = sums[key]
			sums.erase(key)                     # (the only holder: they grow in place)
			var verts: PackedVector3Array = sum[0]
			var normals: PackedVector3Array = sum[1]
			var idx: PackedInt32Array = sum[2]
			sum.clear()
			var first := verts.size()
			verts.append_array(xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			var turned := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
			normals.append_array(turned * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array))
			for k: int in arrays[Mesh.ARRAY_INDEX]:
				idx.append(first + k)
			sums[key] = [verts, normals, idx]
			gone.append(mi)
	for key: Array in sums:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = sums[key][0]
		a[Mesh.ARRAY_NORMAL] = sums[key][1]
		a[Mesh.ARRAY_INDEX] = sums[key][2]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var all := MeshInstance3D.new()
		all.mesh = mesh
		all.material_override = key[0]
		all.visibility_range_end = key[1]
		all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(all)
	for n in gone:
		n.free()


## A shape's points, kept: asking the engine takes 0.4 ms each, and every station of a type has the same ones.
func _arrays(m: PrimitiveMesh) -> Array:
	var key := []
	if m is BoxMesh:
		key = [(m as BoxMesh).size]
	elif m is CylinderMesh:
		var c := m as CylinderMesh
		key = [c.top_radius, c.bottom_radius, c.height, c.radial_segments, c.rings]
	else:
		return m.get_mesh_arrays()
	if not _shapes.has(key):
		_shapes[key] = m.get_mesh_arrays()
	return _shapes[key]


## Details (everything but the pad, its glowing edge and the beacon) drop out past DETAIL_RANGE.
func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, detail := true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := _mesh(parent, mesh, pos)
	if detail:
		mi.visibility_range_end = DETAIL_RANGE if size[size.max_axis_index()] > 0.4 else 90.0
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
	mi.set_meta("shape", mesh)      # (not `mesh` yet: _merge takes most of them, and a mesh nobody draws is slow to make)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
