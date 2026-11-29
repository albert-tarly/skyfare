extends Node3D
## Endless city: builds skyscraper cells around the target and frees far ones.
## Each cell is generated from its grid coordinate, so the same place always looks the same.

@export var load_radius := 9         # cells in each direction (~630 m), hidden by fog
@export var cells_per_frame := 6     # spread building work over frames to avoid hitches

var target: Node3D
var skip_cells: Array[Vector2i] = [Vector2i.ZERO]   # (0,0) is the home tower, built by main

var _cells := {}                     # Vector2i -> Node3D
var _materials: Array[StandardMaterial3D] = []
var _neon: Array[StandardMaterial3D] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for shade in [0.25, 0.32, 0.4, 0.48, 0.55]:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(shade, shade * 0.97, shade * 1.05)
		m.roughness = 0.9
		_materials.append(m)
	for c in [Color(1, 0.2, 0.6), Color(0.2, 0.9, 1), Color(1, 0.6, 0.1), Color(0.5, 1, 0.3)]:
		var n := StandardMaterial3D.new()
		n.albedo_color = c
		n.emission_enabled = true
		n.emission = c
		n.emission_energy_multiplier = 3.0
		_neon.append(n)


## Build everything in range immediately (used at start so the player never sees an empty city).
func build_all_now() -> void:
	for cell in _wanted_cells():
		if not _cells.has(cell):
			_build_cell(cell)


func material(index: int) -> StandardMaterial3D:
	return _materials[index % _materials.size()]


func neon(index: int) -> StandardMaterial3D:
	return _neon[index % _neon.size()]


func _physics_process(_delta: float) -> void:
	if not target:
		return
	var wanted := _wanted_cells()
	var built := 0
	for cell in wanted:
		if built >= cells_per_frame:
			break
		if not _cells.has(cell):
			_build_cell(cell)
			built += 1

	var centre := _centre_cell()
	for cell in _cells.keys():
		var c: Vector2i = cell
		if absi(c.x - centre.x) > load_radius + 2 or absi(c.y - centre.y) > load_radius + 2:
			_cells[c].queue_free()
			_cells.erase(c)


func _centre_cell() -> Vector2i:
	var p := target.global_position
	return Vector2i(roundi(p.x / World.BLOCK), roundi(p.z / World.BLOCK))


## Cells in range, nearest first.
func _wanted_cells() -> Array[Vector2i]:
	var centre := _centre_cell()
	var list: Array[Vector2i] = []
	for dx in range(-load_radius, load_radius + 1):
		for dz in range(-load_radius, load_radius + 1):
			list.append(centre + Vector2i(dx, dz))
	list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - centre).length_squared() < (b - centre).length_squared())
	return list


func _build_cell(cell: Vector2i) -> void:
	var root := Node3D.new()
	_cells[cell] = root
	add_child(root)
	if cell in skip_cells:
		return
	_rng.seed = hash(cell) ^ 2049
	if _rng.randf() < 0.06:
		return  # rare gap: a plaza / open shaft, useful for diving into the smog
	var centre := Vector3(cell.x * World.BLOCK, 0, cell.y * World.BLOCK)
	_build_tower(root, centre)


func _build_tower(root: Node3D, centre: Vector3) -> void:
	var w := _rng.randf_range(20.0, 46.0)
	var d := _rng.randf_range(20.0, 46.0)
	var h: float
	if _rng.randf() < 0.15:
		h = _rng.randf_range(World.CROWN_BOTTOM + 30.0, World.CITY_TOP + 60.0)   # Crown tower
	else:
		h = _rng.randf_range(World.SMOG_TOP + 150.0, World.CROWN_BOTTOM - 60.0)  # ends in the Lanes
	var mat := material(_rng.randi())
	_add_box(root, centre + Vector3(0, h / 2.0, 0), Vector3(w, h, d), mat)

	# Set-back upper tier.
	if _rng.randf() < 0.5:
		var h2 := _rng.randf_range(40.0, 160.0)
		_add_box(root, centre + Vector3(0, h + h2 / 2.0, 0), Vector3(w * 0.6, h2, d * 0.6), mat)

	# Neon signs sticking out of the faces (obstacles), mostly in the traffic layer.
	for i in _rng.randi_range(0, 3):
		var y := _rng.randf_range(World.SMOG_TOP - 100.0, h - 10.0)
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		_add_box(root, centre + Vector3(0, y, side * (d / 2.0 + 0.4)), Vector3(w * 0.5, 5.0, 0.6), neon(_rng.randi()))

	# Balconies / construction ledges.
	for i in _rng.randi_range(0, 2):
		var y2 := _rng.randf_range(World.SMOG_TOP - 200.0, h - 10.0)
		var side2 := 1.0 if _rng.randf() < 0.5 else -1.0
		_add_box(root, centre + Vector3(side2 * (w / 2.0 + 2.5), y2, 0), Vector3(5.0, 1.0, d * 0.7), mat)


func _add_box(root: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var body := StaticBody3D.new()
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.add_child(mi)
	root.add_child(body)
