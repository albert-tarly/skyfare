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

var _far: FarCity                    # the towers past load_radius (far_city.gd)
var _wall_colors: Array[Color] = []
var _far_wall: ShaderMaterial
var _house_walls: Array[ShaderMaterial] = []   # suburb houses: walls, doors, roofs
var _materials := {}                 # material key -> Material
var _stores := [{}, {}]              # per kind: Vector2i -> Node3D
var _jobs: Array[Job] = []
var _wanted: Array = [[], []]        # per kind: cells nearest first
var _wanted_set: Array = [{}, {}]
var _centre := Vector2i(1 << 20, 0)

const SKYLINE_ROWS := 5              # last tower rows kept built when near/past the south edge
const SKYLINE_HALF_WIDTH := 20       # ... this many cells east and west (~1.4 km)
const SUBURB_DETAIL_RADIUS := 6


class Job:
	var cell: Vector2i
	var kind: int
	var task_id := -1
	var data: CityGen.CellData


const SIGN_GROUP := "neon_sign"
## The signs' letters, the owner's picks (2026-12-29); CityGen gives each sign a number. Photos: tools/sign_fonts.gd.
const SIGN_FONTS := [preload("res://assets/ui/fonts/neon_font.tres"), preload("res://assets/ui/fonts/sign_lobster.tres"),
	preload("res://assets/ui/fonts/sign_pacifico.tres"), preload("res://assets/ui/fonts/sign_comfortaa.tres"),
	preload("res://assets/ui/fonts/sign_unbounded.tres"), preload("res://assets/ui/fonts/sign_pressstart2p.tres"),
	preload("res://assets/ui/fonts/sign_poiretone.tres"), preload("res://assets/ui/fonts/ui_font.tres")]
const TALL := 1.9                        # words run down a board this many times taller than wide
const STACK_FROM := 0.6                  # letters stacked upright may be this much smaller than turned words
const STACK_STEP := 0.9                  # ... and stand this far apart, in letter sizes; the pixel font's are taller
const STACK_STEP_PIXELS := 1.12
const SIGN_PIXELS := 5
const SIGN_SCRIPTS := [1, 2]             # joined handwriting: only the first letter of a word is big


## The letters' rim: a deep shade of the sign's own colour (owner: not just black). Yellow and orange go towards brown-red.
static func sign_rim(color: Color) -> Color:
	var h := color.h
	if h > 0.05 and h < 0.2:
		h = lerpf(h, 0.03, 0.6)
	return Color.from_hsv(h, 1.0, 0.42)


static func sign_text(text: String, font: int) -> String:
	if not font in SIGN_SCRIPTS:
		return text
	var out := ""
	var first := true
	for c in text:
		out += c.to_upper() if first else c.to_lower()
		first = c in " «-"
	return out


## Neon sign text in the current language, sized to its panel.
static func _write_sign(label: Label3D) -> void:
	var panel: Vector2 = label.get_meta("panel")
	var home: Transform3D = label.get_meta("home")
	var font := SIGN_FONTS.find(label.font)
	var brand := StopNames.brand_text(label.get_meta("brand"))
	var text := sign_text(brand, font)
	var measure := func(t: String) -> Vector2: return label.font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, -1, label.font_size)
	# One line, or one word per line, whichever gives bigger letters.
	var best := 0.0
	label.line_spacing = 0.0
	label.autowrap_trim_flags = 0   # keeps the line that is only a space
	label.transform = home
	for t: String in [text, text.replace(" ", "\n")]:
		var need: Vector2 = measure.call(t)
		var px := minf(panel.x / need.x, panel.y / need.y)
		if px > best:
			best = px
			label.text = t
	if panel.y > panel.x * TALL:
		# A tall board (owner, 2026-12-29): the words turned to run down it ...
		for t: String in [text, text.replace(" ", "\n")]:
			var need: Vector2 = measure.call(t)
			var px := minf(panel.y / need.x, panel.x / need.y)
			if px > best:
				best = px
				label.text = t
				label.transform = home * Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3.ZERO)
		# ... or upright capitals one under another, an empty place between words (owner, 2026-12-29), unless they
		# come out much smaller. (Joined handwriting can't.)
		if not font in SIGN_SCRIPTS:
			var plain := brand.to_upper().replace("«", "").replace("»", "")
			var stack := "\n".join(plain.replace(" ", "\u00a0").split(""))
			var step := (STACK_STEP_PIXELS if font == SIGN_PIXELS else STACK_STEP) * label.font_size
			var tight := step - label.font.get_height(label.font_size)
			var need: Vector2 = measure.call(stack)
			var px := minf(panel.x / need.x, panel.y / (step * plain.length()))
			if px > best * STACK_FROM:
				best = px
				label.text = stack
				label.line_spacing = tight
				label.transform = home
	label.pixel_size = best


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_inside_tree():
		for label in get_tree().get_nodes_in_group(SIGN_GROUP):
			_write_sign(label as Label3D)


func _ready() -> void:
	var wall_shader: Shader = load("res://shaders/tower_wall.gdshader")
	var dirt := Deck.dirt()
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
		m.set_shader_parameter("dirt_tex", dirt)
		m.set_shader_parameter("tags_tex", Deck.TAGS)
		_materials["wall%d" % i] = m
		_wall_colors.append(wall_col)
	var neon_colors := [Color(1, 0.2, 0.6), Color(0.2, 0.9, 1), Color(1, 0.6, 0.1), Color(0.5, 1, 0.3), Color(0.7, 0.3, 1)]
	for i in 5:
		var n := StandardMaterial3D.new()
		n.albedo_color = neon_colors[i]
		n.emission_enabled = true
		n.emission = neon_colors[i]
		n.emission_energy_multiplier = 3.0
		_materials["neon%d" % i] = n
	for key: String in ["sign", "beacon"]:
		var lit := ShaderMaterial.new()
		lit.shader = load("res://shaders/neon_board.gdshader" if key == "sign" else "res://shaders/beacon.gdshader")
		_materials[key] = lit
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
	_suburb_materials(dirt)
	_far = FarCity.new()
	_far_wall = (_materials["wall0"] as ShaderMaterial).duplicate() as ShaderMaterial
	_far_wall.set_shader_parameter("wall_color", Color.WHITE)   # (each box has its own colour)
	_far.colors = _wall_colors
	_far.built = func(cell: Vector2i) -> bool: return cell in skip_cells or _stores[CityGen.Kind.SHELL].has(cell)
	_far.target = target
	_far.setup(_far_wall)
	add_child(_far)
	add_to_group("city")
	apply_wall_detail()
	for key in _materials:
		Sonar.apply(_materials[key])


## The player's setting (menu Settings): every tower and house with its own walls, or plain ones.
func apply_wall_detail() -> void:
	var style := -1 if Career.wall_detail() else -2
	_far_wall.set_shader_parameter("force_style", style)
	for m in _house_walls:
		m.set_shader_parameter("detail", 1.0 if style == -1 else 0.0)
	for i in 5:
		(_materials["wall%d" % i] as ShaderMaterial).set_shader_parameter("force_style", style)


## Materials for SuburbGen's keys (houses, gardens, roads, the wasteland).
func _suburb_materials(dirt: Texture2D) -> void:
	var plain := {
		"lawn": Color(0.32, 0.5, 0.24), "road": Color(0.2, 0.2, 0.215), "walk": Color(0.62, 0.6, 0.56),
		"drive": Color(0.76, 0.66, 0.58), "house0": Color(0.93, 0.92, 0.88), "house1": Color(0.66, 0.42, 0.35),
		"house2": Color(0.95, 0.76, 0.73), "house3": Color(0.62, 0.83, 0.8), "house4": Color(0.55, 0.42, 0.31),
		"house5": Color(0.8, 0.75, 0.66), "roof": Color.WHITE, "trim": Color(0.3, 0.29, 0.28),
		"door": SuburbGen.DOOR_COLOR, "plant": Color(0.2, 0.42, 0.15), "pole": Color(0.25, 0.26, 0.28),
		"trunk": Color(0.45, 0.35, 0.24), "frond": Color(0.24, 0.48, 0.16), "pool": Color(0.12, 0.62, 0.78), "mark": Color(0.9, 0.88, 0.8),
		"dirt": Color(0.36, 0.31, 0.24), "sand": Color(0.86, 0.78, 0.6),
	}
	for key in plain:
		var m := StandardMaterial3D.new()
		m.albedo_color = plain[key]
		m.roughness = 0.85
		_materials[key] = m
	# House walls and front doors open up where a stop's doorway is (Fares: doorway_pos).
	# The number = the wall's pattern (house_wall.gdshader).
	var patterns := {"house0": 1, "house1": 2, "house2": 1, "house3": 3, "house4": 3, "house5": 4, "door": 0, "roof": 5}
	for key: String in patterns:
		var wall := ShaderMaterial.new()
		wall.shader = load("res://shaders/house_wall.gdshader")
		wall.set_shader_parameter("wall_color", plain[key])
		wall.set_shader_parameter("pattern", patterns[key])
		wall.set_shader_parameter("dirt_tex", dirt)
		_house_walls.append(wall)
		_materials[key] = wall
	# The ground and the plants (garden.gdshader `kind`).
	var garden := {"lawn": 0, "road": 1, "walk": 2, "drive": 3, "plant": 4, "trunk": 5, "frond": 6, "pool": 7}
	for key: String in garden:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/garden.gdshader")
		m.set_shader_parameter("kind", garden[key])
		m.set_shader_parameter("color", plain[key])
		m.set_shader_parameter("dirt_tex", dirt)
		m.set_shader_parameter("suburb_z", World.SUBURB_Z)
		m.set_shader_parameter("beach_z", World.BEACH_Z)
		_materials[key] = m
	_materials["bloom"] = _materials["plant"]
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(1.0, 0.85, 0.6)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.8, 0.5)
	lamp.emission_energy_multiplier = 4.0
	_materials["lamp"] = lamp
	var glass := ShaderMaterial.new()
	glass.shader = load("res://shaders/house_glass.gdshader")
	_materials["glass"] = glass


func material(index: int) -> Material:
	return _materials["wall%d" % (index % 5)]


func neon(index: int) -> StandardMaterial3D:
	return _materials["neon%d" % (index % 5)]


## Build everything in range immediately (at start, so the player never sees an empty city).
func build_all_now() -> void:
	_refresh(_centre_cell())
	var todo: Array = []
	for kind in 2:
		for cell in _wanted[kind]:
			todo.append([cell, kind])
	# The cells side by side on every core (CityGen is made for it), then their meshes here.
	var made: Array[CityGen.CellData] = []
	made.resize(todo.size())
	var clear: Array[AABB] = keep_clear.duplicate()
	var skip: Array[Vector2i] = skip_cells.duplicate()
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void:
		made[i] = CityGen.generate(todo[i][0], todo[i][1], clear, skip), todo.size(), -1, true)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for data in made:
		_instantiate(data)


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
	_far.move_to(centre)
	for kind in 2:
		var radius := load_radius if kind == CityGen.Kind.SHELL else detail_radius
		if kind == CityGen.Kind.DETAIL and centre.y > World.EDGE_ROW + 1:
			radius = SUBURB_DETAIL_RADIUS   # clear air out there: palms and lamps seen from further
		var list: Array[Vector2i] = []
		var lookup := {}
		for dx in range(-radius, radius + 1):
			for dz in range(-radius, radius + 1):
				var c := centre + Vector2i(dx, dz)
				list.append(c)
				lookup[c] = true
		# Near or past the south edge: the last tower rows stay built further out, so the skyline
		# rising out of the smog bank can be seen from the suburbs and the beach.
		if kind == CityGen.Kind.SHELL and centre.y >= World.EDGE_ROW - SKYLINE_ROWS:
			for row in range(World.EDGE_ROW - SKYLINE_ROWS, World.EDGE_ROW + 1):
				for dx in range(-SKYLINE_HALF_WIDTH, SKYLINE_HALF_WIDTH + 1):
					var c3 := Vector2i(centre.x + dx, row)
					if not lookup.has(c3):
						list.append(c3)
						lookup[c3] = true
		list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return (a - centre).length_squared() < (b - centre).length_squared())
		_wanted[kind] = list
		_wanted_set[kind] = lookup
		# Free cells that are now well out of range.
		var store: Dictionary = _stores[kind]
		var keep := radius + (2 if kind == CityGen.Kind.SHELL else 1)
		for cell in store.keys():
			var c2: Vector2i = cell
			if not lookup.has(c2) and (absi(c2.x - centre.x) > keep or absi(c2.y - centre.y) > keep):
				(store[c2] as Node).queue_free()
				store.erase(c2)
				if kind == CityGen.Kind.SHELL:
					_far.show_cell(c2)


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
		if not acc.colors.is_empty():
			arrays[Mesh.ARRAY_COLOR] = acc.colors
		if not acc.uvs.is_empty():
			arrays[Mesh.ARRAY_TEX_UV] = acc.uvs
			arrays[Mesh.ARRAY_TEX_UV2] = acc.uv2s
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _materials[key])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		if key == "bloom":   # flower beds and grass tufts: small, so only near ones, no shadows
			mi.visibility_range_end = 230.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	for group: String in ["", "soft", "lawn"]:
		var faces: PackedVector3Array = {"": data.faces, "soft": data.soft, "lawn": data.lawn}[group]
		if faces.is_empty():
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var col := CollisionShape3D.new()
		col.shape = shape
		var body := StaticBody3D.new()
		body.collision_layer = World.LAYER_WORLD
		if group != "":
			body.add_to_group("soft")   # (Car._soft)
			body.add_to_group(group)
		body.add_child(col)
		root.add_child(body)
	for l in data.labels:
		var label := Label3D.new()
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # we write the text ourselves
		label.set_meta("brand", l[1])
		label.set_meta("panel", Vector2(l[2], l[3]))
		label.set_meta("home", l[0])
		label.add_to_group(SIGN_GROUP)
		label.font = SIGN_FONTS[l[5]]
		label.font_size = 64
		label.outline_size = 14   # a white-hot letter with a deep-coloured rim, to read on the shining board
		label.modulate = Color(1.0, 1.0, 0.95)
		label.outline_modulate = sign_rim(l[4])
		_write_sign(label)
		label.double_sided = false
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(label)
	add_child(root)
	var store: Dictionary = _stores[data.kind]
	store[data.cell] = root
	if data.kind == CityGen.Kind.SHELL:
		_far.show_cell(data.cell)
