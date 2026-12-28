class_name Portrait
extends Node
## Passport-style head-and-shoulders photo of a person (Models.PEOPLE look) on a plain neutral
## background, for the rider card on the Farewell phone. Rendered once in its own small world (an
## off-screen SubViewport, a child of this node), copied into an ImageTexture, and the viewport freed
## again. An ordinary node (the phone owns one): a static cache of textures crashed the engine at exit.

const SIZE := Vector2i(192, 240)
const BACKDROP := Color(0.74, 0.77, 0.8)   # light grey-blue, like an ID photo wall

var _cache := {}                           # look -> ImageTexture


## Calls `done(texture)` with the photo of `look`, a frame or two later (right away if made before).
func snap(look: int, done: Callable) -> void:
	if _cache.has(look):
		done.call(_cache[look])
		return
	if not Models.ENABLED:
		return
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BACKDROP
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.9)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()   # soft key light from the front, a little above and to the side
	key.light_energy = 1.1
	key.rotation = Vector3(deg_to_rad(-25.0), deg_to_rad(20.0), 0.0)
	vp.add_child(key)
	var person := Models.person(look, "Idle")
	vp.add_child(person)
	person.rotation.y = PI   # the rig faces -Z in the world; turn it to the camera on +Z
	Models.pose(person, 0.0)
	var cam := Camera3D.new()
	cam.fov = 22.0
	vp.add_child(cam)
	_frame(cam, person)
	cam.current = true
	_finish(vp, look, done)


## Head and shoulders: the camera in front of the face, a touch above, looking at the chin line.
func _frame(cam: Camera3D, person: Node3D) -> void:
	var head := Vector3(0.0, 1.55, 0.0)
	if person.has_meta("head"):
		head = person.global_transform * (person.get_meta("head") as Transform3D).origin
	var k := person.scale.y
	var face := head + Vector3(0.0, 0.1, 0.0) * k
	cam.position = face + Vector3(0.0, 0.05, 1.6) * k
	cam.look_at(face - Vector3(0.0, 0.1, 0.0) * k, Vector3.UP)


func _finish(vp: SubViewport, look: int, done: Callable) -> void:
	# Two frames: the pose and the lights settle, then the picture is drawn.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(vp) or not is_inside_tree():
		return
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img == null:
		return
	var tex := ImageTexture.create_from_image(img)
	_cache[look] = tex
	done.call(tex)
