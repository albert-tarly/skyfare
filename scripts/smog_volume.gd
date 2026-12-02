extends MeshInstance3D
## The city's smog as seen from outside the city (shaders/smog_volume.gdshader): a box over the city
## below the smog top, ending at the south edge, that fogs whatever you see through it by how much of
## it your view crosses. Drawn as a full-screen pass (the box itself is only maths in the shader).
## Inside the city it's off (the engine's fog already does this there). Follows the player east-west.

var target: Node3D

const HALF_WIDTH := 6000.0
const DEPTH := 6000.0                  # how far north of the edge the box reaches

var _mat: ShaderMaterial


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)       # the shader puts it over the whole screen
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/smog_volume.gdshader")
	_mat.render_priority = -20   # before the clouds and the sea, which sit in front of it
	quad.material = _mat
	mesh = quad
	extra_cull_margin = 16384.0  # never culled: it's always on screen
	ignore_occlusion_culling = true


func _process(_delta: float) -> void:
	if not target:
		return
	var p := target.global_position
	global_position = p          # keeps it inside the view for culling
	var x := snappedf(p.x, World.BLOCK)
	var strength := 1.0 - World.smog_amount(p.z)
	visible = strength > 0.0
	_mat.set_shader_parameter("strength", strength)
	_mat.set_shader_parameter("box_min", Vector3(x - HALF_WIDTH, 0.0, World.CITY_EDGE_Z - DEPTH))
	_mat.set_shader_parameter("box_max", Vector3(x + HALF_WIDTH, World.SMOG_TOP, World.CITY_EDGE_Z))
