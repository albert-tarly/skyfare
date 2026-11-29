extends Node3D
## Lane traffic between the smog and the Crown.
## Lane levels alternate direction: even levels run east-west, odd levels north-south,
## so traffic follows you on your level and crosses above and below you.
## Cars are recycled: when one gets too far from the player it respawns upstream.

@export var max_cars := 150
@export var radius := 480.0          # horizontal range kept populated around the player
@export var vertical_range := 160.0  # levels within this distance of the player get cars
@export var level_step := 40.0       # metres between lane levels
@export var lane_offset := 6.0       # each street has one lane per direction, offset from centre

var target: Node3D

var _cars: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _mesh_hull: BoxMesh
var _mesh_cabin: BoxMesh
var _mesh_light: BoxMesh
var _hull_mats: Array[StandardMaterial3D] = []
var _head_mat: StandardMaterial3D
var _tail_mat: StandardMaterial3D


func _ready() -> void:
	_rng.randomize()
	_make_assets()
	for i in max_cars:
		var car := _make_car()
		_cars.append(car)
		_respawn(car, true)


func _physics_process(delta: float) -> void:
	if not target:
		return
	var p := target.global_position
	for car in _cars:
		var node: AnimatableBody3D = car.node
		var dir: Vector3 = car.dir
		node.global_position += dir * float(car.speed) * delta
		var off := node.global_position - p
		var along := off.dot(dir)
		var lateral := absf(off.dot(Vector3(dir.z, 0, -dir.x)))
		# Recycle cars that passed far behind / ahead, drifted sideways, or are off-level.
		if absf(along) > radius or lateral > radius or absf(off.y) > vertical_range + level_step:
			_respawn(car, false)


func _level_ys() -> Array[float]:
	var ys: Array[float] = []
	var y := World.TRAFFIC_MIN
	while y <= World.TRAFFIC_MAX:
		ys.append(y)
		y += level_step
	return ys


func _respawn(car: Dictionary, anywhere: bool) -> void:
	var p := target.global_position if target else Vector3(0, World.TRAFFIC_MIN, 0)
	var focus_y := clampf(p.y, World.TRAFFIC_MIN, World.TRAFFIC_MAX)
	var candidates: Array[int] = []
	var ys := _level_ys()
	for i in ys.size():
		if absf(ys[i] - focus_y) <= vertical_range:
			candidates.append(i)
	var level: int = candidates[_rng.randi() % candidates.size()]
	var y: float = ys[level]

	var east_west := level % 2 == 0
	var dir_sign := 1.0 if _rng.randf() < 0.5 else -1.0
	var dir := Vector3(dir_sign, 0, 0) if east_west else Vector3(0, 0, dir_sign)

	# Pick a street near the player on the cross axis, keep right of its centre line.
	var cross_player := p.z if east_west else p.x
	# Most cars go on the player's own street or the next few, where they can actually be seen.
	var r := _rng.randf()
	var k := 0
	if r < 0.45:
		k = 0
	elif r < 0.8:
		k = _rng.randi_range(-2, 2)
	else:
		k = _rng.randi_range(-6, 6)
	var street := World.street_centre(cross_player) + k * World.BLOCK
	var lane := street + lane_offset * dir_sign * (1.0 if east_west else -1.0)

	# Along the travel axis: anywhere at start, otherwise upstream so it drives towards the player.
	var along_player := p.x if east_west else p.z
	var along: float
	if anywhere:
		along = along_player + _rng.randf_range(-radius, radius) * 0.95
	else:
		along = along_player - dir_sign * radius * _rng.randf_range(0.7, 0.95)

	var node: AnimatableBody3D = car.node
	node.global_position = Vector3(along, y, lane) if east_west else Vector3(lane, y, along)
	node.look_at(node.global_position + dir, Vector3.UP)
	car.dir = dir
	car.speed = _rng.randf_range(22.0, 42.0)
	var hull: MeshInstance3D = car.hull
	hull.material_override = _hull_mats[_rng.randi() % _hull_mats.size()]


func _make_car() -> Dictionary:
	var node := AnimatableBody3D.new()
	node.sync_to_physics = false
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.4, 1.4, 4.8)
	var col := CollisionShape3D.new()
	col.shape = shape
	node.add_child(col)

	var hull := MeshInstance3D.new()
	hull.mesh = _mesh_hull
	node.add_child(hull)
	var cabin := MeshInstance3D.new()
	cabin.mesh = _mesh_cabin
	cabin.position = Vector3(0, 0.7, 0.2)
	node.add_child(cabin)
	var head := MeshInstance3D.new()
	head.mesh = _mesh_light
	head.material_override = _head_mat
	head.position = Vector3(0, 0.05, -2.42)
	node.add_child(head)
	var tail := MeshInstance3D.new()
	tail.mesh = _mesh_light
	tail.material_override = _tail_mat
	tail.position = Vector3(0, 0.05, 2.42)
	node.add_child(tail)
	add_child(node)
	return {"node": node, "hull": hull, "dir": Vector3.FORWARD, "speed": 30.0}


func _make_assets() -> void:
	_mesh_hull = BoxMesh.new()
	_mesh_hull.size = Vector3(2.4, 0.8, 4.8)
	_mesh_cabin = BoxMesh.new()
	_mesh_cabin.size = Vector3(2.0, 0.6, 2.4)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.1, 0.14)
	_mesh_cabin.material = glass
	_mesh_light = BoxMesh.new()
	_mesh_light.size = Vector3(2.2, 0.18, 0.1)
	for c in [Color(0.8, 0.1, 0.1), Color(0.15, 0.3, 0.8), Color(0.85, 0.85, 0.85),
			Color(0.1, 0.1, 0.1), Color(0.2, 0.6, 0.3), Color(0.6, 0.2, 0.7)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.metallic = 0.4
		m.roughness = 0.4
		_hull_mats.append(m)
	_head_mat = StandardMaterial3D.new()
	_head_mat.albedo_color = Color(1, 0.95, 0.8)
	_head_mat.emission_enabled = true
	_head_mat.emission = Color(1, 0.95, 0.8)
	_head_mat.emission_energy_multiplier = 5.0
	_tail_mat = StandardMaterial3D.new()
	_tail_mat.albedo_color = Color(1, 0.1, 0.1)
	_tail_mat.emission_enabled = true
	_tail_mat.emission = Color(1, 0.1, 0.1)
	_tail_mat.emission_energy_multiplier = 4.0
