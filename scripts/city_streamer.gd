extends Node3D
## Endless city streaming. Cells are generated on worker threads (CityGen) and turned into
## merged meshes + one collision shape per cell on the main thread, a few per frame.
## The list of wanted cells is only recomputed when the player enters a new block.

@export var load_radius := 9         # tower shells in each direction (~630 m)
@export var detail_radius := 3       # obstacles in each direction (~210 m); the smog hides the rest
@export var max_jobs := 4            # cells being generated in parallel
@export var max_instances_per_frame := 1

var target: Node3D
var skip_cells: Array[Vector2i] = [Vector2i.ZERO]   # (0,0) is the home tower, built by main
var keep_clear: Array[AABB] = []                    # no obstacles may intrude here (e.g. the garage runway)

var _materials := {}                 # material key -> Material
var _stores := [{}, {}]              # per kind: Vector2i -> Node3D
var _jobs: Array[Job] = []
var _wanted: Array = [[], []]        # per kind: cells nearest first
var _wanted_set: Array = [{}, {}]
var _centre := Vector2i(1 << 20, 0)


class Job:
	var cell: Vector2i
	var kind: int
	var task_id := -1
	var data: CityGen.CellData


const SIGN_GROUP := "neon_sign"


## Neon sign text in the current language, sized to its panel.
static func _write_sign(label: Label3D) -> void:
	var panel: Vector2 = label.get_meta("panel")
	var fit := CityGen.fit_label(StopNames.brand_text(label.get_meta("brand")), panel.x, panel.y)
	label.text = fit[0]
	label.pixel_size = fit[1]


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_inside_tree():
		for label in get_tree().get_nodes_in_group(SIGN_GROUP):
			_write_sign(label as Label3D)


func _ready() -> void:
	var wall_shader: Shader = load("res://shaders/tower_wall.gdshader")
	for i in 5:
		var shade: float = [0.25, 0.32, 0.4, 0.48, 0.55][i]
		var m := ShaderMaterial.new()   # walls with procedural night windows
		m.shader = wall_shader
		var wall_col := Color(shade, shade * 0.97, shade * 1.05)
		if Models.ENABLED:   # vice-look experiment: faded 80s pastel towers instead of grey
			wall_col = [Color(0.3, 0.22, 0.32), Color(0.46, 0.3, 0.3), Color(0.26, 0.4, 0.42),
				Color(0.55, 0.47, 0.37), Color(0.64, 0.5, 0.56)][i]
		m.set_shader_parameter("wall_color", wall_col)
		m.set_shader_parameter("smog_top", World.SMOG_TOP)
		_materials["wall%d" % i] = m
	var neon_colors := [Color(1, 0.2, 0.6), Color(0.2, 0.9, 1), Color(1, 0.6, 0.1), Color(0.5, 1, 0.3), Color(0.7, 0.3, 1)]
	for i in 5:
		var n := StandardMaterial3D.new()
		n.albedo_color = neon_colors[i]
		n.emission_enabled = true
		n.emission = neon_colors[i]
		n.emission_energy_multiplier = 3.0
		_materials["neon%d" % i] = n
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.35, 0.36, 0.38)
	metal.metallic = 0.7
	metal.roughness = 0.5
	_materials["metal"] = metal
	var rust := StandardMaterial3D.new()
	rust.albedo_color = Color(0.42, 0.25, 0.15)
	rust.roughness = 0.95
	_materials["rust"] = rust
	var warning := StandardMaterial3D.new()
	warning.albedo_color = Color(0.9, 0.7, 0.1)
	_materials["warning"] = warning
	for key in _materials:
		Sonar.apply(_materials[key])


func material(index: int) -> Material:
	return _materials["wall%d" % (index % 5)]


func neon(index: int) -> StandardMaterial3D:
	return _materials["neon%d" % (index % 5)]


## Build everything in range immediately (at start, so the player never sees an empty city).
func build_all_now() -> void:
	_refresh(_centre_cell())
	for kind in 2:
		for cell in _wanted[kind]:
			_instantiate(CityGen.generate(cell, kind, keep_clear, skip_cells))


func _process(_delta: float) -> void:
	if not target:
		return
	var centre := _centre_cell()
	if centre != _centre:
		_refresh(centre)
	_collect_jobs()
	_start_jobs()


func _exit_tree() -> void:
	for job in _jobs:
		WorkerThreadPool.wait_for_task_completion(job.task_id)
	_jobs.clear()


func _centre_cell() -> Vector2i:
	var p := target.global_position
	return Vector2i(roundi(p.x / World.BLOCK), roundi(p.z / World.BLOCK))


func _refresh(centre: Vector2i) -> void:
	_centre = centre
	for kind in 2:
		var radius := load_radius if kind == CityGen.Kind.SHELL else detail_radius
		var list: Array[Vector2i] = []
		var lookup := {}
		for dx in range(-radius, radius + 1):
			for dz in range(-radius, radius + 1):
				var c := centre + Vector2i(dx, dz)
				list.append(c)
				lookup[c] = true
		list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return (a - centre).length_squared() < (b - centre).length_squared())
		_wanted[kind] = list
		_wanted_set[kind] = lookup
		# Free cells that are now well out of range.
		var store: Dictionary = _stores[kind]
		var keep := radius + (2 if kind == CityGen.Kind.SHELL else 1)
		for cell in store.keys():
			var c2: Vector2i = cell
			if absi(c2.x - centre.x) > keep or absi(c2.y - centre.y) > keep:
				(store[c2] as Node).queue_free()
				store.erase(c2)


func _is_pending(cell: Vector2i, kind: int) -> bool:
	for job in _jobs:
		if job.cell == cell and job.kind == kind:
			return true
	return false


func _start_jobs() -> void:
	if _jobs.size() >= max_jobs:
		return
	# Details first: obstacles near the player matter most; then shells.
	for kind in [CityGen.Kind.DETAIL, CityGen.Kind.SHELL]:
		var store: Dictionary = _stores[kind]
		for cell in _wanted[kind]:
			if _jobs.size() >= max_jobs:
				return
			if store.has(cell) or _is_pending(cell, kind):
				continue
			var job := Job.new()
			job.cell = cell
			job.kind = kind
			var clear: Array[AABB] = keep_clear.duplicate()
			var skip: Array[Vector2i] = skip_cells.duplicate()
			job.task_id = WorkerThreadPool.add_task(func() -> void:
				job.data = CityGen.generate(job.cell, job.kind, clear, skip))
			_jobs.append(job)


func _collect_jobs() -> void:
	var made := 0
	for i in range(_jobs.size() - 1, -1, -1):
		if made >= max_instances_per_frame:
			return
		var job := _jobs[i]
		if not WorkerThreadPool.is_task_completed(job.task_id):
			continue
		WorkerThreadPool.wait_for_task_completion(job.task_id)
		_jobs.remove_at(i)
		var wanted: Dictionary = _wanted_set[job.kind]
		var store: Dictionary = _stores[job.kind]
		if wanted.has(job.cell) and not store.has(job.cell):
			_instantiate(job.data)
			made += 1


func _instantiate(data: CityGen.CellData) -> void:
	var root := Node3D.new()
	for key in data.surfaces:
		var acc: CityGen.Accum = data.surfaces[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = acc.verts
		arrays[Mesh.ARRAY_NORMAL] = acc.normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _materials[key])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		root.add_child(mi)
	if not data.faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(data.faces)
		var col := CollisionShape3D.new()
		col.shape = shape
		var body := StaticBody3D.new()
		body.collision_layer = World.LAYER_WORLD
		body.add_child(col)
		root.add_child(body)
	for l in data.labels:
		var label := Label3D.new()
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # we write the text ourselves
		label.set_meta("brand", l[1])
		label.set_meta("panel", Vector2(l[2], l[3]))
		label.add_to_group(SIGN_GROUP)
		_write_sign(label)
		label.font_size = 64
		label.outline_size = 14
		label.modulate = Color(1.0, 1.0, 0.95)
		label.outline_modulate = Color(0.05, 0.02, 0.08)
		label.double_sided = false
		label.transform = l[0]
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(label)
	add_child(root)
	var store: Dictionary = _stores[data.kind]
	store[data.cell] = root
