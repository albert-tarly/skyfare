extends Node3D
## Messy, lively traffic between the smog and the Crown.
## - Several vehicle types (bikes to container haulers) with their own size and speed range.
## - Every car has its own altitude and offset from the street centre; some slowly climb or sink.
## - Directions are mixed at every height, so cross traffic passes through intersections around you.
## - Some cars turn at intersections.
## Cars are recycled: when one gets too far from the player it respawns upstream.

@export var max_cars := 160
@export var radius := 480.0          # horizontal range kept populated around the player
@export var vertical_range := 140.0  # cars spawn within this height of the player (clamped to the Lanes)
@export var turn_chance := 0.3       # chance to turn at each intersection

var target: Node3D

const TRAFFIC_EDGE_Z := World.CITY_EDGE_Z - 12.0   # no lanes south of the city's last towers

# name, size (w, h, length), speed range m/s, spawn weight, colours
const TYPES := [
	{"name": "bike", "size": Vector3(0.9, 0.9, 2.4), "speed": Vector2(40, 60), "weight": 1.5},
	{"name": "compact", "size": Vector3(2.0, 1.1, 3.8), "speed": Vector2(30, 48), "weight": 4.0},
	{"name": "cab", "size": Vector3(2.4, 1.4, 4.8), "speed": Vector2(25, 42), "weight": 4.0},
	{"name": "van", "size": Vector3(2.8, 2.4, 6.5), "speed": Vector2(20, 32), "weight": 2.0},
	{"name": "bus", "size": Vector3(3.4, 3.2, 12.0), "speed": Vector2(16, 24), "weight": 1.0},
	{"name": "hauler", "size": Vector3(3.6, 3.6, 16.0), "speed": Vector2(13, 20), "weight": 0.6},
]

## Vice-look experiment: these vehicle types use Quaternius car models (see Models).
const MODEL_KINDS := {
	"compact": ["car1", "car2", "sports", "sports2", "suv"],
	"cab": ["taxi"],
	"van": ["ambulance", "truck"],
	"bus": ["bus", "bus", "schoolbus"],
	"hauler": ["truck"],
}
const HAULER_CAB := 6.0   # length of the truck at the front of a hauler; the rest is the container
const HAULER_GAP := 0.4   # gap between truck and container
## 80s pastel and neon car paints for the model cars.
const PAINTS := [
	Color(1.0, 0.45, 0.65), Color(0.3, 0.85, 0.85), Color(0.95, 0.95, 0.92), Color(0.55, 0.4, 0.9),
	Color(1.0, 0.6, 0.3), Color(0.2, 0.25, 0.55), Color(0.12, 0.12, 0.14), Color(0.85, 0.15, 0.25),
	Color(0.5, 0.9, 0.6), Color(1.0, 0.85, 0.35),
]

var _cars: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _hull_mats: Array[StandardMaterial3D] = []
var _glass: StandardMaterial3D
var _head_mat: StandardMaterial3D
var _tail_mat: StandardMaterial3D
var _container_mats: Array[StandardMaterial3D] = []
var _ribs := {}

## Engine sounds: the AUDIO_VOICES nearest moving cars each carry a 3D engine loop (with doppler).
const AUDIO_VOICES := 6
const ENGINE_SOUND := {
	"bike": ["k/spaceEngineSmall_000", 1.35, -4.0], "compact": ["k/spaceEngineSmall_000", 1.0, -4.0],
	"cab": ["k/engineCircular_000", 1.0, -4.0], "van": ["k/spaceEngineLow_000", 1.0, -2.0],
	# Big ones: the taxi's own hover hum played much deeper (owner: the Kenney large engine buzzed).
	"bus": ["fs/engine_hum", 0.45, 11.0], "hauler": ["fs/engine_hum", 0.36, 13.0],
}
var _voices: Array[AudioStreamPlayer3D] = []
var _voice_cars: Array = []           # the car dictionary each voice follows (or null)
var _voice_timer := 0.0


func _ready() -> void:
	_rng.randomize()
	_make_materials()
	for i in max_cars:
		var car := _make_car(_pick_type())
		_cars.append(car)
		_respawn(car, true)
	for i in AUDIO_VOICES:
		var v := AudioStreamPlayer3D.new()
		v.bus = "World"
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		v.unit_size = 9.0
		v.max_distance = 220.0
		v.volume_db = -80.0
		add_child(v)
		Sfx.stop_on_exit(v)
		_voices.append(v)
		_voice_cars.append(null)


func _physics_process(delta: float) -> void:
	if not target:
		return
	var p := target.global_position
	# Vertical range is measured from the nearest traffic height: high in the Crown (or deep in the
	# smog) every car is far below/above the player, and must not be respawned every frame.
	p.y = clampf(p.y, World.TRAFFIC_MIN, World.TRAFFIC_MAX)
	for car in _cars:
		if car.get("parked", false):
			if _rng.randf() < 0.05:   # try a new spot now and then
				_respawn(car, true)
			continue
		var node: AnimatableBody3D = car.node
		var dir: Vector3 = car.dir
		var pos := node.global_position
		var along_x := absf(dir.x) > 0.5
		var before := pos.x if along_x else pos.z
		pos += dir * float(car.speed) * delta
		pos.y = clampf(pos.y + float(car.climb) * delta, World.TRAFFIC_MIN - 30.0, World.TRAFFIC_MAX + 30.0)
		node.global_position = pos
		_maybe_turn(car, before, pos.x if along_x else pos.z)

		var off := node.global_position - p
		var d: Vector3 = car.dir
		var along := off.dot(d)
		var lateral := absf(off.dot(Vector3(d.z, 0, -d.x)))
		if absf(along) > radius or lateral > radius or absf(off.y) > vertical_range + 60.0 \
				or node.global_position.z > TRAFFIC_EDGE_Z:
			_respawn(car, false)
	_update_voices(delta)


## Gives the engine voices to the nearest moving cars (re-picked ~3x a second; a voice that changes
## car fades out first, then fades in on the new one).
func _update_voices(delta: float) -> void:
	var listener := get_viewport().get_camera_3d()
	if listener == null:
		return
	var ear := listener.global_position
	_voice_timer -= delta
	if _voice_timer <= 0.0:
		_voice_timer = 0.3
		var near: Array = []
		for car in _cars:
			if car.get("parked", false):
				continue
			var d := (car.node as Node3D).global_position.distance_squared_to(ear)
			if d < 220.0 * 220.0:
				near.append([d, car])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var wanted: Array = []
		for i in mini(near.size(), AUDIO_VOICES):
			wanted.append(near[i][1])
		for i in AUDIO_VOICES:
			if _voice_cars[i] != null and not wanted.has(_voice_cars[i]):
				_voice_cars[i] = null   # fades out below, then is free
		for car in wanted:
			if _voice_cars.has(car):
				continue
			for i in AUDIO_VOICES:
				if _voice_cars[i] == null and _voices[i].volume_db <= -60.0:
					_assign_voice(i, car)
					break
	for i in AUDIO_VOICES:
		var v := _voices[i]
		var car: Variant = _voice_cars[i]
		if car == null:
			v.volume_db = move_toward(v.volume_db, -80.0, 120.0 * delta)
			if v.volume_db <= -79.0 and v.playing:
				v.stop()
			continue
		v.global_position = ((car as Dictionary).node as Node3D).global_position
		v.volume_db = move_toward(v.volume_db, float(v.get_meta("db")), 40.0 * delta)


func _assign_voice(i: int, car: Dictionary) -> void:
	var t: Dictionary = car.type
	var e: Array = ENGINE_SOUND.get(t.name, ENGINE_SOUND["compact"])
	var v := _voices[i]
	v.stream = Sfx.looped(e[0])
	v.pitch_scale = float(e[1]) * _rng.randf_range(0.92, 1.08)
	v.set_meta("db", float(e[2]))
	v.volume_db = -60.0
	v.global_position = (car.node as Node3D).global_position
	v.play(_rng.randf() * minf(4.0, v.stream.get_length() * 0.9))
	_voice_cars[i] = car


## When a car passes an intersection centre, it may turn left or right onto the cross street.
## `before`/`after` are the car's coordinate along its travel axis this frame.
func _maybe_turn(car: Dictionary, before: float, after: float) -> void:
	var crossing := World.street_centre(after)   # centre of the cross street nearest to us
	if (before - crossing) * (after - crossing) > 0.0 or _rng.randf() > turn_chance:
		return
	var node: AnimatableBody3D = car.node
	var dir: Vector3 = car.dir
	var new_dir := Vector3(-dir.z, 0, dir.x) if _rng.randf() < 0.5 else Vector3(dir.z, 0, -dir.x)
	var right := Vector3(-new_dir.z, 0, new_dir.x)
	var pos := node.global_position
	# Snap onto the cross street, keeping right of its centre line.
	if absf(new_dir.x) > 0.5:
		pos.z = World.street_centre(pos.z) + right.z * float(car.lane)
	else:
		pos.x = World.street_centre(pos.x) + right.x * float(car.lane)
	if absf(dir.x) > 0.5:
		pos.x = crossing
	else:
		pos.z = crossing
	node.global_position = pos
	node.look_at(pos + new_dir, Vector3.UP)
	car.dir = new_dir


func _pick_type() -> Dictionary:
	var total := 0.0
	for t in TYPES:
		total += float(t.weight)
	var r := _rng.randf() * total
	for t in TYPES:
		r -= float(t.weight)
		if r <= 0.0:
			return t
	return TYPES[0]


func _respawn(car: Dictionary, anywhere: bool) -> void:
	var p := target.global_position if target else Vector3(0, World.TRAFFIC_MIN, 0)
	var focus_y := clampf(p.y, World.TRAFFIC_MIN + vertical_range * 0.5, World.TRAFFIC_MAX - vertical_range * 0.5)
	var y := clampf(focus_y + _rng.randf_range(-vertical_range, vertical_range), World.TRAFFIC_MIN, World.TRAFFIC_MAX)

	var east_west := _rng.randf() < 0.5
	var dir_sign := 1.0 if _rng.randf() < 0.5 else -1.0
	var dir := Vector3(dir_sign, 0, 0) if east_west else Vector3(0, 0, dir_sign)
	var right := Vector3(-dir.z, 0, dir.x)
	var lane := _rng.randf_range(2.5, 10.0)

	# Most cars go on the player's own street or the next few, where they can actually be seen.
	var cross_player := p.z if east_west else p.x
	var r := _rng.randf()
	var k := 0
	if r < 0.4:
		k = 0
	elif r < 0.8:
		k = _rng.randi_range(-2, 2)
	else:
		k = _rng.randi_range(-6, 6)
	var street := World.street_centre(cross_player) + k * World.BLOCK
	var lateral := street + lane * (right.z if east_west else right.x)

	var along_player := p.x if east_west else p.z
	var along: float
	if anywhere:
		along = along_player + _rng.randf_range(-radius, radius) * 0.95
	else:
		along = along_player - dir_sign * radius * _rng.randf_range(0.7, 0.95)

	var node: AnimatableBody3D = car.node
	node.global_position = Vector3(along, y, lateral) if east_west else Vector3(lateral, y, along)
	if node.global_position.z > TRAFFIC_EDGE_Z:
		# No lanes past the city's south edge: parked out of sight until a spot in the city comes up.
		node.global_position = Vector3(p.x, -2000.0, p.z)
		node.visible = false
		car.parked = true
		return
	node.visible = true
	car.parked = false
	node.look_at(node.global_position + dir, Vector3.UP)
	var t: Dictionary = car.type
	var sp: Vector2 = t.speed
	car.dir = dir
	car.lane = lane
	car.speed = _rng.randf_range(sp.x, sp.y)
	car.climb = _rng.randf_range(-4.0, 4.0) if _rng.randf() < 0.3 else 0.0
	if car.has("model"):
		Models.repaint(car.model, Models.paint(PAINTS[_rng.randi() % PAINTS.size()]))
	else:
		var hull: MeshInstance3D = car.hull
		hull.material_override = _hull_mats[_rng.randi() % _hull_mats.size()]


func _make_car(t: Dictionary) -> Dictionary:
	var size: Vector3 = t.size
	var node := AnimatableBody3D.new()
	node.sync_to_physics = false
	node.collision_layer = World.LAYER_TRAFFIC
	node.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	node.add_child(col)

	var kind: String = t.name
	if Models.ENABLED and MODEL_KINDS.has(kind):
		var options: Array = MODEL_KINDS[kind]
		var model_size := size
		if kind == "hauler":
			model_size = Vector3(size.x * 0.95, size.y, HAULER_CAB)   # truck in front, container behind
		var model := Models.car(options[_rng.randi() % options.size()], model_size, null, false)
		model.position.z = -(size.z - model_size.z) / 2.0
		node.add_child(model)
		if kind == "hauler":
			_container(node, size)
		add_child(node)
		return {"node": node, "model": model, "type": t, "dir": Vector3.FORWARD, "speed": 30.0, "lane": 5.0, "climb": 0.0}
	var hull_size := size
	if kind == "hauler":
		hull_size = Vector3(size.x, size.y, 4.0)   # tractor unit; container behind
	var hull := _box(node, hull_size, Vector3(0, 0, -(size.z - hull_size.z) / 2.0), null)
	if kind == "hauler":
		_box(node, Vector3(size.x, size.y, size.z - 4.5), Vector3(0, 0, 2.25), _container_mats[_rng.randi() % _container_mats.size()])
	if kind != "bike":
		var cabin_len := minf(2.4, size.z * 0.4)
		_box(node, Vector3(size.x * 0.85, size.y * 0.4, cabin_len),
			Vector3(0, size.y * 0.55, -size.z / 2.0 + cabin_len / 2.0 + 0.4), _glass)
	_box(node, Vector3(size.x * 0.9, 0.18, 0.1), Vector3(0, 0, -size.z / 2.0 - 0.02), _head_mat)
	_box(node, Vector3(size.x * 0.9, 0.18, 0.1), Vector3(0, 0, size.z / 2.0 + 0.02), _tail_mat)
	add_child(node)
	return {"node": node, "hull": hull, "type": t, "dir": Vector3.FORWARD, "speed": 30.0, "lane": 5.0, "climb": 0.0}


## Shipping container trailer behind a model truck: ribbed sides, door bars, hover pads, tail lights.
func _container(node: Node3D, size: Vector3) -> void:
	var length := size.z - HAULER_CAB - HAULER_GAP
	var centre_z := size.z / 2.0 - length / 2.0
	var h := size.y * 0.92
	var mat: StandardMaterial3D = _container_mats[_rng.randi() % _container_mats.size()]
	var rib_mat := _rib_mat(mat)
	_box(node, Vector3(size.x * 0.96, h, length), Vector3(0, 0.05, centre_z), mat)
	var ribs := int(length / 0.9)
	for i in ribs:   # corrugation ribs on both sides and the roof
		var z := centre_z - length / 2.0 + (i + 0.5) * length / ribs
		_box(node, Vector3(size.x * 0.96 + 0.08, h - 0.15, 0.14), Vector3(0, 0.05, z), rib_mat)
	for x in [-0.3, -0.1, 0.1, 0.3]:   # door locking bars at the back
		_box(node, Vector3(0.05, h - 0.3, 0.06), Vector3(x * size.x, 0.05, size.z / 2.0 + 0.02), _glass)
	_box(node, Vector3(size.x * 0.9, 0.16, 0.08), Vector3(0, -h / 2.0 + 0.25, size.z / 2.0 + 0.04), _tail_mat)
	for z in [centre_z - length * 0.3, centre_z + length * 0.3]:
		for x in [-1.0, 1.0]:
			Models.hover_pad(node, Vector3(x * size.x * 0.33, -h / 2.0 + 0.04, z), 0.5)


func _rib_mat(base: StandardMaterial3D) -> StandardMaterial3D:
	var key := "rib_" + base.albedo_color.to_html()
	if not _ribs.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = base.albedo_color.darkened(0.25)
		m.roughness = 0.9
		_ribs[key] = m
	return _ribs[key]


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	if mat:
		mi.material_override = mat
	parent.add_child(mi)
	return mi


func _make_materials() -> void:
	for c in [Color(0.8, 0.1, 0.1), Color(0.15, 0.3, 0.8), Color(0.85, 0.85, 0.85),
			Color(0.1, 0.1, 0.1), Color(0.2, 0.6, 0.3), Color(0.6, 0.2, 0.7), Color(0.9, 0.5, 0.1)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.metallic = 0.4
		m.roughness = 0.4
		_hull_mats.append(m)
	for c in [Color(0.6, 0.2, 0.15), Color(0.15, 0.35, 0.5), Color(0.5, 0.45, 0.2)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		_container_mats.append(m)
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.08, 0.1, 0.14)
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
