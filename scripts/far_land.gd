extends MeshInstance3D
## Land south of the city edge as far as you can see: one long, cheap strip (wasteland, suburbs,
## beach sloping into the sea) a little below the detailed cells that CityGen/SuburbGen build
## around you, so the land reaches the horizon instead of stopping where streaming stops. Painted
## by shaders/far_land.gdshader; follows the player east-west.

var target: Node3D

const HALF_WIDTH := 7000.0
const BELOW := 0.3                     # under the detailed ground, so it never shows through up close


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Profile north to south: flat ground, then the beach slope (SuburbGen.sand_height) into the sea.
	var zs: Array[float] = [World.CITY_EDGE_Z - 20.0, World.BEACH_Z,
		World.SEA_Z - SuburbGen.BEACH_SLOPE, World.SEA_Z, World.SEA_Z + SuburbGen.BEACH_SLOPE, World.SEA_Z + 200.0]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in zs.size() - 1:
		var z0: float = zs[i]
		var z1: float = zs[i + 1]
		var y0 := _height(z0)
		var y1 := _height(z1)
		var n := Vector3(0, z1 - z0, y0 - y1).normalized()
		var a := Vector3(-HALF_WIDTH, y0, z0)
		var b := Vector3(HALF_WIDTH, y0, z0)
		var c := Vector3(HALF_WIDTH, y1, z1)
		var d := Vector3(-HALF_WIDTH, y1, z1)
		for v in [a, b, c, a, c, d]:   # clockwise seen from above = front face in Godot
			verts.append(v)
			normals.append(n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/far_land.gdshader")
	m.set_shader_parameter("block", World.BLOCK)
	m.set_shader_parameter("suburb_z", World.SUBURB_Z)
	m.set_shader_parameter("beach_z", World.BEACH_Z)
	Sonar.apply(m)
	am.surface_set_material(0, m)
	mesh = am
	custom_aabb = AABB(Vector3(-HALF_WIDTH, -10.0, World.CITY_EDGE_Z - 30.0),
		Vector3(HALF_WIDTH * 2.0, 20.0, World.SEA_Z + 250.0 - World.CITY_EDGE_Z))


func _height(z: float) -> float:
	if z <= World.BEACH_Z:
		return SuburbGen.GROUND_TOP - BELOW
	return SuburbGen.sand_height(z) - BELOW


func _process(_delta: float) -> void:
	if target:
		position.x = snappedf(target.global_position.x, World.BLOCK)
