extends Node3D
## Builds the visuals of nearby service stations (see Stations): a landing pad, a pillar with a
## sign and a short beacon visible through the smog. Fuel = blue, food = orange, sleep pods = purple.

@export var radius := 6              # intersections in each direction

var target: Node3D

var _nodes := {}                     # Vector2i -> Node3D
var _centre := Vector2i(1 << 20, 0)
var _pad_mat: StandardMaterial3D
var _colors := {Stations.Type.FUEL: Color(0.25, 0.6, 1.0), Stations.Type.FOOD: Color(1.0, 0.55, 0.15),
	Stations.Type.POD: Color(0.7, 0.35, 1.0)}


const FOOD_SIGNS := "food_sign"


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_inside_tree():
		for label: Label3D in get_tree().get_nodes_in_group(FOOD_SIGNS):
			label.text = StopNames.name_text(label.get_meta("name_data"))


func _ready() -> void:
	_pad_mat = StandardMaterial3D.new()
	_pad_mat.albedo_color = Color(0.2, 0.21, 0.24)
	Sonar.apply(_pad_mat)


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


func _glow(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color, alpha)
	m.disable_fog = true
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _build(st: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.position = st.pos
	var color: Color = _colors[int(st.type)]

	var body := StaticBody3D.new()
	body.collision_layer = World.LAYER_WORLD
	var shape := BoxShape3D.new()
	shape.size = Vector3(Stations.PAD_SIZE, 1.0, Stations.PAD_SIZE)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = -0.5
	body.add_child(col)
	var pillar_shape := BoxShape3D.new()
	pillar_shape.size = Vector3(1.6, 10.0, 1.6)
	var pillar_col := CollisionShape3D.new()
	pillar_col.shape = pillar_shape
	pillar_col.position = Vector3(Stations.PAD_SIZE / 2.0 - 1.5, 5.0, Stations.PAD_SIZE / 2.0 - 1.5)
	body.add_child(pillar_col)
	root.add_child(body)

	var pad := BoxMesh.new()
	pad.size = shape.size
	pad.material = _pad_mat
	_mesh(root, pad, col.position)
	var edge := BoxMesh.new()
	edge.size = Vector3(Stations.PAD_SIZE + 0.4, 0.3, Stations.PAD_SIZE + 0.4)
	edge.material = _glow(color)
	_mesh(root, edge, Vector3(0, -0.8, 0))   # bottom 5 cm above the pad's, or the two faces flicker
	var pillar := BoxMesh.new()
	pillar.size = pillar_shape.size
	pillar.material = _pad_mat
	_mesh(root, pillar, pillar_col.position)

	var beacon := CylinderMesh.new()
	beacon.top_radius = 0.5
	beacon.bottom_radius = 0.5
	beacon.height = 60.0
	beacon.material = _glow(color, 0.35)
	_mesh(root, beacon, pillar_col.position + Vector3(0, 35.0, 0))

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
	label.position = pillar_col.position + Vector3(0, 7.5, 0)
	root.add_child(label)
	return root


func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
