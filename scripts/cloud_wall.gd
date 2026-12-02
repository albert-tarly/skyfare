class_name CloudWall
extends MultiMeshInstance3D
## A long, billowing cloud front along an east-west line (the smog bank at the city edge, the storm
## wall out at sea): hundreds of big round puffs (shaders/cloud_puff.gdshader) stacked into lumpy
## columns with a rounded, uneven top, like a dust storm rolling in. The puffs are laid out per
## world column (same place, same puffs every time) and the window of columns follows `target`
## east-west.
##
## Set the exports before adding it to the tree.

@export var front_z := 0.0            # the face people look at
@export var facing := 1.0             # +1: viewers are south of it (bigger z), -1: north
@export var top := 1000.0             # average height of the top
@export var top_jitter := 160.0       # columns rise and fall this much
@export var puff_size := 180.0        # average puff diameter
@export var spacing := 95.0           # between columns
@export var half_columns := 26        # columns each side of the target (~5 km wide)
@export var salt := 0                 # different walls, different puffs
@export var opacity := 0.95
@export var max_dist := 1000000.0     # puffs and sheets fade out beyond this (from 60 % of it)
@export var backlit := false          # storm lighting: dark body, faint rim (no sunny tops)

var target: Node3D
var material: ShaderMaterial

var _centre_col := 1 << 30
var _per_column := 0
var _sheets: Array[MeshInstance3D] = []
var _noise: NoiseTexture2D


## Adds a soft haze curtain (shaders/haze_sheet.gdshader) `behind` metres behind the front (away
## from the viewers), fading out below `sheet_top`. Drawn before the puffs. Call after _ready.
func add_sheet(behind: float, sheet_top: float, sheet_fade: float, sheet_opacity: float,
		shade_low := 0.7, shade_high := 1.05) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/haze_sheet.gdshader")
	m.set_shader_parameter("top", sheet_top)
	m.set_shader_parameter("fade", sheet_fade)
	m.set_shader_parameter("opacity", sheet_opacity)
	m.set_shader_parameter("shade_low", shade_low)
	m.set_shader_parameter("shade_high", shade_high)
	m.set_shader_parameter("noise_tex", _noise)
	m.set_shader_parameter("max_dist", max_dist)
	m.render_priority = -1   # under the puffs
	var quad := QuadMesh.new()
	quad.size = Vector2(spacing * (half_columns * 2 + 4), sheet_top + 50.0)
	quad.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)
	mi.global_position = Vector3(0, (sheet_top + 50.0) / 2.0 - 50.0, front_z - facing * behind)
	_sheets.append(mi)


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/cloud_puff.gdshader")
	material.set_shader_parameter("opacity", opacity)
	material.set_shader_parameter("max_dist", max_dist)
	material.set_shader_parameter("backlit", 1.0 if backlit else 0.0)
	material.set_shader_parameter("wall_top", top)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = noise
	_noise = tex
	material.set_shader_parameter("noise_tex", tex)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	# Puffs per column: front row up to the top, back row the upper part only (rounder top).
	var levels := ceili((top + top_jitter) / (puff_size * 0.5)) + 1
	_per_column = levels + ceili(levels * 0.5)
	mm.instance_count = (half_columns * 2 + 1) * _per_column
	multimesh = mm
	# Huge, camera-facing: never let culling hide it.
	custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	_relayout(0)


func set_color(c: Color) -> void:
	material.set_shader_parameter("color", Vector3(c.r, c.g, c.b))
	for s in _sheets:
		(s.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("color", Vector3(c.r, c.g, c.b))


func _process(_delta: float) -> void:
	if target:
		for s in _sheets:
			s.global_position.x = target.global_position.x
		var col := roundi(target.global_position.x / spacing)
		if col != _centre_col:
			_relayout(col)


## Height of a column's top: smooth along the wall (neighbouring columns agree).
func _column_top(i: int) -> float:
	var a := _hash01(i / 4, 1)
	var b := _hash01(i / 4 + 1, 1)
	var t := float(posmod(i, 4)) / 4.0
	var wave := lerpf(a, b, t * t * (3.0 - 2.0 * t))
	return top + (wave - 0.5) * 2.0 * top_jitter + (_hash01(i, 2) - 0.5) * puff_size * 0.4


func _hash01(i: int, k: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(i, k, salt))
	return rng.randf()


func _relayout(centre_col: int) -> void:
	_centre_col = centre_col
	var mm := multimesh
	var idx := 0
	var rng := RandomNumberGenerator.new()
	# Back to front for the usual viewer (no per-puff sorting): back row first, then the front row.
	for row in [1, 0]:
		for c in range(centre_col - half_columns, centre_col + half_columns + 1):
			rng.seed = hash(Vector3i(c, row, salt))
			var col_top := _column_top(c)
			var levels := ceili(col_top / (puff_size * 0.5)) + 1
			var first := 0 if row == 0 else levels / 2
			for level in range(first, levels):
				if idx >= mm.instance_count:
					break
				var u := float(level) / maxf(levels - 1, 1)
				# Bigger, rounder puffs near the top, and a fat rolling bulge along the ground.
				var bulge := 1.0 + 0.5 * maxf(1.0 - u * 4.0, 0.0) + 0.35 * u
				var size := puff_size * rng.randf_range(0.8, 1.2) * bulge
				var y := minf(level * puff_size * 0.5 + rng.randf_range(-20.0, 20.0), col_top)
				var out := rng.randf_range(-15.0, 25.0) + (40.0 if level == 0 and row == 0 else 0.0)
				var z: float = front_z + facing * (out - float(row) * puff_size * 0.55)
				var x := c * spacing + rng.randf_range(-spacing * 0.4, spacing * 0.4)
				mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(x, y, z)))
				mm.set_instance_custom_data(idx, Color(rng.randf(), rng.randf_range(0.01, 0.03) * (1.0 if rng.randf() < 0.5 else -1.0), 0, 0))
				idx += 1
	# Park the unused instances out of sight.
	for j in range(idx, mm.instance_count):
		mm.set_instance_transform(j, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -1e4, 0)))
