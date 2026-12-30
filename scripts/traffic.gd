extends Node3D
## Messy, lively traffic between the smog and the Crown.
## - Several vehicle types (bikes to container haulers) with their own size and speed range.
## - Every car has its own altitude and offset from the street centre; some slowly climb or sink.
## - Directions are mixed at every height, so cross traffic passes through intersections around you.
## - Some cars turn at intersections.
## - Drivers avoid each other: they brake behind a slower car, hop up or down over / under it or an
##   oncoming one, and give way (brake or hop) to cross traffic at intersections.
## - CARELESS_SHARE of drivers don't look: two cars that touch crash, lose their hover and tumble down
##   in smoke and sparks until they're out of sight.
## Cars are recycled: when one gets too far from the player it respawns upstream.
## `--traffic-log`: every 30 s prints crashes / hops / yields and the time traffic takes per frame.

@export var max_cars := 160
@export var radius := 480.0          # horizontal range kept populated around the player
const LOW_CARS := 90                 # on Low graphics (career.gd): fewer cars, closer by, so the streets don't look much emptier
const LOW_RADIUS := 400.0
@export var vertical_range := 140.0  # cars spawn within this height of the player (clamped to the Lanes)
@export var turn_chance := 0.3       # chance to turn at each intersection

signal wreck(pos: Vector3)           # two cars crashed into each other here (self_talk.gd)

var target: Node3D
var state: GameState                 # the game's rules (creative / tutorial "traffic" off); null in the menu
var _off := false                    # every car parked out of the world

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

const CARELESS_SHARE := 0.12         # drivers who never avoid anyone (the ones who crash)
const GRID := 50.0                   # neighbour buckets (metres)
const HOP_SPEED := 7.0               # m/s up or down when hopping over / under someone
const WRECK_TIME := 9.0              # a wreck falls this long, then it is recycled

var _cars: Array[Dictionary] = []
var _full: Array = []                # max_cars and radius on High and Medium
var _grid := {}                      # Vector2i bucket (x, z) -> cars in it (rebuilt every frame)
var _frame := 0
var _spark_mat: StandardMaterial3D
var _smoke_mat: StandardMaterial3D
var _fire_mat: StandardMaterial3D
var _log := false
var _log_time := 0.0
var _log_usec := 0
var _log_frames := 0
var _stats := {"crashes": 0, "hops": 0, "yields": 0}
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
	_log = "--traffic-log" in OS.get_cmdline_user_args()
	_full = [max_cars, radius]
	apply_quality()
	add_to_group("quality")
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


## As many cars as the graphics level allows; the rest go or come at once (Settings).
func apply_quality() -> void:
	var low := Career.quality() == "low"
	max_cars = mini(_full[0], LOW_CARS) if low else int(_full[0])
	radius = minf(_full[1], LOW_RADIUS) if low else float(_full[1])
	while _cars.size() > max_cars:
		var gone: Dictionary = _cars.pop_back()
		for i in _voice_cars.size():
			if _voice_cars[i] != null and is_same(_voice_cars[i], gone):
				_voice_cars[i] = null
		(gone.node as Node).queue_free()
	while _cars.size() < max_cars:
		var car := _make_car(_pick_type())
		_cars.append(car)
		_respawn(car, true)
		if _off:
			(car.node as Node3D).visible = false
			(car.node as Node3D).global_position = Vector3(0.0, -4000.0, 0.0)


func _physics_process(delta: float) -> void:
	if not target:
		return
	var on := state == null or state.rule("traffic")
	if on == _off:   # switched (creative pause menu, the tutorial's police lesson)
		_off = not on
		for car: Dictionary in _cars:
			if _off:
				var node: Node3D = car.node
				node.visible = false
				node.global_position = Vector3(0.0, -4000.0, 0.0)
			else:
				(car.node as Node3D).visible = true
				_respawn(car, true)
		for v in _voices:
			v.volume_db = -80.0
	if _off:
		return
	var p := target.global_position
	# Vertical range is measured from the nearest traffic height: high in the Crown (or deep in the
	# smog) every car is far below/above the player, and must not be respawned every frame.
	p.y = clampf(p.y, World.TRAFFIC_MIN, World.TRAFFIC_MAX)
	var t0 := Time.get_ticks_usec()
	_frame += 1
	_build_grid()
	for i in _cars.size():
		var car: Dictionary = _cars[i]
		if car.get("parked", false):
			if _rng.randf() < 0.05:   # try a new spot now and then
				_respawn(car, true)
			continue
		if car.wreck:
			_fall(car, delta, p)
			continue
		if (i + _frame) % 3 == 0:   # each driver looks around every third frame
			_avoid(car)
			if car.wreck:
				continue
		var node: AnimatableBody3D = car.node
		var dir: Vector3 = car.dir
		var pos := node.global_position
		var along_x := absf(dir.x) > 0.5
		var before := pos.x if along_x else pos.z
		car.yield_t = maxf(0.0, float(car.yield_t) - delta)
		var want: float = car.want
		car.speed = move_toward(float(car.speed), want, (14.0 if want > float(car.speed) else 26.0) * delta)
		pos += dir * float(car.speed) * delta
		var hv := clampf(float(car.hop), -HOP_SPEED * delta, HOP_SPEED * delta)
		car.hop = 0.0 if absf(float(car.hop) - hv) < 0.01 else float(car.hop) - hv
		pos.y = clampf(pos.y + float(car.climb) * delta + hv, World.TRAFFIC_MIN - 30.0, World.TRAFFIC_MAX + 30.0)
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
	if _log:
		_log_usec += Time.get_ticks_usec() - t0
		_log_frames += 1
		_log_time += delta
		if _log_time >= 30.0:
			print("[traffic] last %.0f s: crashes %d, hops %d, yields %d, traffic %.2f ms/frame" % [_log_time,
				_stats.crashes, _stats.hops, _stats.yields, _log_usec / 1000.0 / maxi(_log_frames, 1)])
			_log_time = 0.0
			_log_usec = 0
			_log_frames = 0
			_stats = {"crashes": 0, "hops": 0, "yields": 0}


# ---------------------------------------------------------------- avoiding and crashing

func _key(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / GRID), floori(pos.z / GRID))


func _build_grid() -> void:
	_grid.clear()
	for car in _cars:
		if car.get("parked", false) or car.wreck:
			continue
		var k := _key((car.node as Node3D).global_position)
		if _grid.has(k):
			(_grid[k] as Array).append(car)
		else:
			_grid[k] = [car]


## Half size of a car along the world axes (cars always fly along X or Z).
static func _half(dir: Vector3, size: Vector3) -> Vector3:
	if absf(dir.x) > 0.5:
		return Vector3(size.z, size.y, size.x) * 0.5
	return size * 0.5


## Looks at the cars around: brakes, hops or gives way, sets `want` (the speed it aims for). Careless
## drivers only notice when they hit someone.
func _avoid(car: Dictionary) -> void:
	var me := (car.node as Node3D).global_position
	var d: Vector3 = car.dir
	var right := Vector3(-d.z, 0, d.x)
	var size: Vector3 = (car.type as Dictionary).size
	var my_half := _half(d, size)
	var speed := maxf(float(car.speed), 1.0)
	var want: float = car.cruise
	if float(car.yield_t) > 0.0:
		want = float(car.cruise) * 0.3
	var k := _key(me)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var bucket: Variant = _grid.get(k + Vector2i(dx, dz))
			if bucket == null:
				continue
			for o: Dictionary in bucket:
				if is_same(o, car) or o.wreck:
					continue
				var rel := (o.node as Node3D).global_position - me
				var osize: Vector3 = (o.type as Dictionary).size
				var vsep := (size.y + osize.y) * 0.5 + 0.6
				if absf(rel.y) > vsep + 6.0:
					continue
				var od: Vector3 = o.dir
				var oh := _half(od, osize)
				if absf(rel.x) < my_half.x + oh.x and absf(rel.y) < my_half.y + oh.y and absf(rel.z) < my_half.z + oh.z:
					_crash(car, o)
					return
				if car.careless:
					continue
				var level := absf(rel.y) < vsep   # at the same height, give or take
				var dot := d.dot(od)
				var ahead := rel.dot(d)
				var side := absf(rel.dot(right)) < (size.x + osize.x) * 0.5 + 0.8
				if dot > 0.7:   # same way: keep a gap, maybe hop over / under a slow one
					if level and side and ahead > 0.0:
						var gap := ahead - (size.z + osize.z) * 0.5
						var safe := 4.0 + speed * 0.6
						if gap < safe:
							want = minf(want, float(o.speed) * clampf(gap / safe, 0.0, 1.0))
							if float(car.hop) == 0.0 and float(o.cruise) < float(car.cruise) - 3.0 and _rng.randf() < 0.04:
								_hop(car, size, osize)
				elif dot < -0.7:   # oncoming in our lane: hop out of the way
					if level and side and ahead > 0.0 and ahead < speed * 2.0 and float(car.hop) == 0.0:
						_hop(car, size, osize)
				elif level:   # cross traffic: whoever gets to the crossing later gives way
					var t1 := ahead / speed
					var t2 := (-rel).dot(od) / maxf(float(o.speed), 1.0)
					if t1 > 0.0 and t1 < 2.5 and t2 > -0.4 and t2 < 3.0 and absf(t1 - t2) < 0.9 and t1 >= t2:
						if float(car.hop) == 0.0 and _rng.randf() < 0.5:
							_hop(car, size, osize)
						elif float(car.yield_t) <= 0.0:
							car.yield_t = 1.2
							want = minf(want, float(car.cruise) * 0.3)
							_stats.yields += 1
	car.want = want


## Up or down by a car height and a bit, staying inside the traffic band.
func _hop(car: Dictionary, size: Vector3, other: Vector3) -> void:
	var amount := (size.y + other.y) * 0.5 + 1.5
	var y := (car.node as Node3D).global_position.y
	var up := _rng.randf() < 0.5
	if y + amount > World.TRAFFIC_MAX:
		up = false
	elif y - amount < World.TRAFFIC_MIN:
		up = true
	car.hop = amount if up else -amount
	_stats.hops += 1


## Two cars touched: both lose their hover, spin and fall burning (recycled after WRECK_TIME).
func _crash(a: Dictionary, b: Dictionary) -> void:
	var pa := (a.node as Node3D).global_position
	var pb := (b.node as Node3D).global_position
	var mid := (pa + pb) * 0.5
	for pair in [[a, pb], [b, pa]]:
		var c: Dictionary = pair[0]
		var away: Vector3 = (c.node as Node3D).global_position - (pair[1] as Vector3)
		away.y = 0.0
		c.wreck = true
		c.wreck_t = 0.0
		c.fall = (c.dir as Vector3) * float(c.speed) * 0.5 + away.normalized() * 6.0 \
			+ Vector3(0.0, _rng.randf_range(1.0, 4.0), 0.0)
		c.spin = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1, 1)).normalized()
		c.spin_rate = _rng.randf_range(1.2, 3.5)
		c.smoke = _smoke(c.node as Node3D, (c.type as Dictionary).size)
	_sparks(mid)
	wreck.emit(mid)
	Sfx.play_at("fs/impact_hard", mid, 4.0, _rng.randf_range(0.8, 1.0), "World", 450.0)
	_stats.crashes += 1


func _fall(car: Dictionary, delta: float, p: Vector3) -> void:
	var node: AnimatableBody3D = car.node
	car.wreck_t = float(car.wreck_t) + delta
	var fall: Vector3 = car.fall
	fall.y -= 6.0 * delta             # the hover pads sputter: not quite a free fall
	fall.x = move_toward(fall.x, 0.0, 3.0 * delta)
	fall.z = move_toward(fall.z, 0.0, 3.0 * delta)
	car.fall = fall
	node.global_position += fall * delta
	node.rotate(car.spin, float(car.spin_rate) * delta)
	if float(car.wreck_t) > WRECK_TIME or node.global_position.distance_to(p) > radius * 1.2:
		_respawn(car, false)


## A one-shot burst of sparks where two cars hit.
func _sparks(pos: Vector3) -> void:
	var em := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.12)
	quad.material = _spark_mat
	em.mesh = quad
	em.amount = 48
	em.lifetime = 0.8
	em.one_shot = true
	em.explosiveness = 1.0
	em.direction = Vector3.UP
	em.spread = 180.0
	em.initial_velocity_min = 6.0
	em.initial_velocity_max = 16.0
	em.gravity = Vector3(0, -9.8, 0)
	em.color = Color(1.0, 0.8, 0.35)
	add_child(em)
	em.global_position = pos
	em.emitting = true
	get_tree().create_timer(1.6).timeout.connect(em.queue_free)


## Smoke and a little fire trailing a falling wreck (freed when the car is recycled). Sized by the
## vehicle (`size`): a hauler burns along its whole length with ~3x bigger puffs than a cab.
func _smoke(node: Node3D, size: Vector3) -> Node3D:
	var k := clampf(size.length() / Vector3(2.4, 1.4, 4.8).length(), 0.5, 3.0)   # 1 = a cab
	var holder := Node3D.new()
	node.add_child(holder)
	for spec in [[_smoke_mat, 40, 3.2, Vector2(2.0, 5.0), Color(0.12, 0.11, 0.1, 0.85)],
			[_fire_mat, 24, 0.5, Vector2(0.8, 1.8), Color(1.0, 0.5, 0.15)]]:
		var em := CPUParticles3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		quad.material = spec[0]
		em.mesh = quad
		em.amount = roundi(int(spec[1]) * sqrt(k))
		em.lifetime = float(spec[2]) * (1.0 + 0.25 * (k - 1.0))
		em.local_coords = false
		em.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		em.emission_box_extents = size * Vector3(0.35, 0.3, 0.4)   # along the whole body
		em.direction = Vector3.UP
		em.spread = 25.0
		em.initial_velocity_min = 1.0 * sqrt(k)
		em.initial_velocity_max = 3.0 * sqrt(k)
		em.gravity = Vector3(0, 1.5, 0)
		em.scale_amount_min = (spec[3] as Vector2).x * k
		em.scale_amount_max = (spec[3] as Vector2).y * k
		em.color = spec[4]
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 1))
		fade.set_color(1, Color(1, 1, 1, 0))
		em.color_ramp = fade
		holder.add_child(em)
		em.emitting = true
	return holder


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
			if car.get("parked", false) or car.wreck:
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
	car.wreck = false
	car.hop = 0.0
	car.yield_t = 0.0
	if car.get("smoke") is Node:
		(car.smoke as Node).queue_free()
	car.smoke = null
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
	car.cruise = _rng.randf_range(sp.x, sp.y)
	car.speed = car.cruise
	car.want = car.cruise
	car.careless = _rng.randf() < CARELESS_SHARE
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
	var fields := {"type": t, "dir": Vector3.FORWARD, "speed": 30.0, "lane": 5.0, "climb": 0.0,
		"cruise": 30.0, "want": 30.0, "hop": 0.0, "yield_t": 0.0, "careless": false, "wreck": false,
		"wreck_t": 0.0, "fall": Vector3.ZERO, "spin": Vector3.UP, "spin_rate": 0.0, "smoke": null}
	if Models.ENABLED and kind == "bike":   # no bike in the model pack: a hover-bike built from shapes
		var bike := _hover_bike(size)
		node.add_child(bike)
		add_child(node)
		fields.merge({"node": node, "model": bike})
		return fields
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
		fields.merge({"node": node, "model": model})
		return fields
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
	fields.merge({"node": node, "hull": hull})
	return fields


## A hover-bike in `size` (nose to -Z): a slim painted body with a nose fairing, a seat, a rider in a
## glossy helmet with a glowing visor, a windscreen, head / tail lights and two hover pads. The body is
## the repaint slot (Models.repaint), like the model cars.
func _hover_bike(size: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Model"
	var paint := Models.paint(PAINTS[_rng.randi() % PAINTS.size()])
	var dark := _bike_mat("dark", Color(0.08, 0.08, 0.1), 0.6)
	var suit := _bike_mat("suit", Color(0.15, 0.15, 0.18), 0.8)
	var helmet := _bike_mat("helmet", Color(0.9, 0.9, 0.92), 0.15)
	var visor := Models._glow("visor", Color(0.3, 0.9, 1.0), 3.0)
	var half_l := size.z / 2.0
	# Body: a capsule lying along the bike, a little fatter at the front.
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = size.x * 0.32
	cap.height = size.z * 0.92
	body.mesh = cap
	body.rotation.x = PI / 2.0
	body.position = Vector3(0, -size.y * 0.12, 0)
	body.set_surface_override_material(0, paint)
	holder.add_child(body)
	var nose := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = size.x * 0.4
	sph.height = size.x * 0.6
	nose.mesh = sph
	nose.position = Vector3(0, -size.y * 0.05, -half_l * 0.55)
	nose.set_surface_override_material(0, paint)
	holder.add_child(nose)
	holder.set_meta("paint_slots", [[body, 0], [nose, 0]])
	_part(holder, BoxMesh, Vector3(size.x * 0.4, 0.12, size.z * 0.3), Vector3(0, size.y * 0.12, half_l * 0.25), dark)   # seat
	_part(holder, BoxMesh, Vector3(size.x * 0.5, 0.28, 0.04), Vector3(0, size.y * 0.25, -half_l * 0.55), _glass, -0.6)   # windscreen
	# Rider: torso leaning forward, helmet with a visor strip.
	_part(holder, CapsuleMesh, Vector3(0.18, 0.62, 0.0), Vector3(0, size.y * 0.42, half_l * 0.05), suit, -0.9)
	_part(holder, SphereMesh, Vector3(0.15, 0.3, 0.0), Vector3(0, size.y * 0.7, -half_l * 0.2), helmet)
	_part(holder, BoxMesh, Vector3(0.2, 0.06, 0.04), Vector3(0, size.y * 0.71, -half_l * 0.2 - 0.14), visor)
	_part(holder, BoxMesh, Vector3(size.x * 0.35, 0.08, 0.05), Vector3(0, -size.y * 0.05, -half_l - 0.02), Models._glow("head", Color(1.0, 0.93, 0.75), 4.0))
	_part(holder, BoxMesh, Vector3(size.x * 0.3, 0.07, 0.05), Vector3(0, 0.0, half_l * 0.93), Models._glow("tail", Color(1.0, 0.12, 0.2), 4.0))
	for z in [-half_l * 0.55, half_l * 0.55]:
		Models.hover_pad(holder, Vector3(0, -size.y * 0.38, z), 0.3)
	for mi in holder.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder


## One primitive of the hover-bike. `dims`: box size, or (radius, height) for a capsule / sphere.
func _part(parent: Node3D, kind: Variant, dims: Vector3, pos: Vector3, mat: Material, tilt := 0.0) -> void:
	var mesh: PrimitiveMesh
	if kind == BoxMesh:
		var b := BoxMesh.new()
		b.size = dims
		mesh = b
	elif kind == CapsuleMesh:
		var c := CapsuleMesh.new()
		c.radius = dims.x
		c.height = dims.y
		mesh = c
	else:
		var sp := SphereMesh.new()
		sp.radius = dims.x
		sp.height = dims.y
		mesh = sp
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.x = tilt
	mi.material_override = mat
	parent.add_child(mi)


func _bike_mat(key: String, color: Color, roughness: float) -> StandardMaterial3D:
	if not _ribs.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		_ribs[key] = m
	return _ribs[key]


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
	for spec in [["spark", BaseMaterial3D.BLEND_MODE_ADD], ["smoke", BaseMaterial3D.BLEND_MODE_MIX], ["fire", BaseMaterial3D.BLEND_MODE_ADD]]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = spec[1]
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _soft_dot()
		match spec[0]:
			"spark":
				_spark_mat = m
			"smoke":
				_smoke_mat = m
			_:
				_fire_mat = m


## A round soft-edged dot for particles.
static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex


