class_name FarCity
extends MultiMeshInstance3D
## The city beyond the built towers: every tower as plain boxes in its real place, size and colour
## (CityGen.tower_spec), out to RADIUS cells, drawn in one go with the same wall shader. city_streamer.gd says when the
## real tower is built or gone (`show_cell`): then its box is hidden / back, so nothing pops up at the end of a street.
## The cells sit on a wrap-around grid: moving one block rewrites one row, not the whole city.

const RADIUS := 32                   # cells each way (~2.2 km; the haze hides the last ones)
const SIDE := RADIUS * 2 + 1
const HIDDEN := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
const SMOG_DEPTH := 60.0             # m under the smog top: nothing far is visible from here down

var target: Node3D
var built: Callable                  # built(cell) -> bool: the real tower stands there (or main.gd builds it)
var colors: Array[Color] = []        # per wall kind

var _centre := Vector2i(1 << 20, 0)


func setup(wall: Material) -> void:
	var box := BoxMesh.new()
	box.material = wall
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = box
	multimesh.instance_count = SIDE * SIDE * 2   # the tower and its narrower top
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(_delta: float) -> void:
	visible = target != null and target.global_position.y > World.SMOG_TOP - SMOG_DEPTH


## The taxi is in `centre` now: fill the cells that came into reach.
func move_to(centre: Vector2i) -> void:
	var old := _centre
	_centre = centre
	for x in range(centre.x - RADIUS, centre.x + RADIUS + 1):
		for z in range(centre.y - RADIUS, centre.y + RADIUS + 1):
			if absi(x - old.x) > RADIUS or absi(z - old.y) > RADIUS:
				_write(Vector2i(x, z))
	var half := (RADIUS + 1) * World.BLOCK
	custom_aabb = AABB(Vector3(centre.x * World.BLOCK - half, 0.0, centre.y * World.BLOCK - half),
		Vector3(half * 2.0, World.CITY_TOP + 10.0, half * 2.0))


## The real tower of `cell` was just built or freed.
func show_cell(cell: Vector2i) -> void:
	if absi(cell.x - _centre.x) <= RADIUS and absi(cell.y - _centre.y) <= RADIUS:
		_write(cell)


func _write(cell: Vector2i) -> void:
	var i := (posmod(cell.x, SIDE) * SIDE + posmod(cell.y, SIDE)) * 2
	var t: Dictionary = {} if built.call(cell) else CityGen.tower_spec(cell)
	if t.is_empty():
		multimesh.set_instance_transform(i, HIDDEN)
		multimesh.set_instance_transform(i + 1, HIDDEN)
		return
	var c: Vector3 = t.centre
	var h: float = t.h
	var tier: float = t.tier
	var color := colors[str(t.wall).trim_prefix("wall").to_int()].srgb_to_linear()
	multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(t.w, h, t.d)), c + Vector3(0, h / 2.0, 0)))
	multimesh.set_instance_color(i, color)
	multimesh.set_instance_color(i + 1, color)
	multimesh.set_instance_transform(i + 1, HIDDEN if tier <= 0.0 else
		Transform3D(Basis.from_scale(Vector3(float(t.w) * 0.6, tier, float(t.d) * 0.6)), c + Vector3(0, h + tier / 2.0, 0)))
