class_name Models
## Third-party models (Quaternius, CC0, see LICENSES.md) turned into game pieces.
## - car(): a street car without wheels, scaled to a given box, facing -Z, with glowing hover pads.
## - person(): a clothed character playing an idle (or waving) animation.
## Main thread only (loads and instantiates scenes).

const ENABLED := true   # vice-look experiment switch: false = the old box cars and capsule people

## Vehicle models. "yaw" turns the model's nose to -Z. "paint": surfaces that take the traffic paint
## colour (null = every surface except FIXED_SURFACES, [] = keep the model's own colours).
const CARS := {
	"taxi": {"path": "res://assets/models/cars/Taxi.fbx", "yaw": PI, "paint": null},
	"car1": {"path": "res://assets/models/cars/NormalCar1.fbx", "yaw": PI, "paint": null},
	"car2": {"path": "res://assets/models/cars/NormalCar2.fbx", "yaw": PI, "paint": null},
	"suv": {"path": "res://assets/models/cars/SUV.fbx", "yaw": PI, "paint": null},
	"sports": {"path": "res://assets/models/cars/SportsCar.fbx", "yaw": PI, "paint": null},
	"sports2": {"path": "res://assets/models/cars/SportsCar2.fbx", "yaw": PI, "paint": null},
	"bus": {"path": "res://assets/models/cars/Bus.fbx", "yaw": -PI / 2.0, "paint": ["Bottom"]},
	"schoolbus": {"path": "res://assets/models/cars/SchoolBus.fbx", "yaw": -PI / 2.0, "paint": []},
	"ambulance": {"path": "res://assets/models/cars/Ambulance.fbx", "yaw": PI, "paint": []},
	"truck": {"path": "res://assets/models/cars/Truck.glb", "yaw": PI, "paint": []},
}
const PEOPLE := [
	"res://assets/models/people/M_Casual_2.gltf", "res://assets/models/people/M_Casual_Hoodie.gltf",
	"res://assets/models/people/M_Suit.gltf", "res://assets/models/people/M_Beach.gltf",
	"res://assets/models/people/M_Punk.gltf", "res://assets/models/people/M_Worker.gltf",
	"res://assets/models/people/F_Casual.gltf", "res://assets/models/people/F_Formal.gltf",
	"res://assets/models/people/F_Suit.gltf", "res://assets/models/people/F_Punk.gltf",
	"res://assets/models/people/F_Worker.gltf",
]
## Car surfaces that keep their own material; every other surface is paint and can be recoloured.
const FIXED_SURFACES := ["Windows", "Black", "Grey", "Headlights", "TailLights"]

static var _scenes := {}
static var _mats := {}


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


static func _glow(key: String, color: Color, energy: float) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		_mats[key] = m
	return _mats[key]


## Car body fitted into `size` (width, height, length), centred on the origin, nose towards -Z.
## `paint` (optional) recolours the body. Shadow casting is off for cheap traffic (`shadows` false).
static func car(kind: String, size: Vector3, paint: Material = null, shadows := true) -> Node3D:
	var info: Dictionary = CARS[kind]
	var model: Node3D = _scene(info.path).instantiate()
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if "Wheel" in str(mi.name):
			mi.get_parent().remove_child(mi)
			mi.free()
	var box := AABB()
	var first := true
	var slots := []
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = _local_xform(mi, model) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
		slots.append_array(_style_car_mesh(mi, paint, info.paint))
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# holder -> fit (scale, stretch along -Z) -> turn (nose to -Z) -> model (centred on the origin).
	var turn := Node3D.new()
	turn.rotation.y = info.yaw
	turn.add_child(model)
	model.position = -box.get_center()
	var dims := (Basis(Vector3.UP, info.yaw) * box.size).abs()   # model size after turning
	# Uniform scale so it fits the box (a little bulge allowed), then stretch long vehicles to length.
	var k := minf(size.z / dims.z, minf(size.x / dims.x, size.y / dims.y) * 1.15)
	var stretch := clampf(size.z / (dims.z * k), 1.0, 1.35)
	var holder := Node3D.new()
	holder.name = "Model"
	holder.set_meta("paint_slots", slots)
	var fit := Node3D.new()
	fit.scale = Vector3(k, k, k * stretch)   # unrotated, so z is the vehicle's length
	fit.add_child(turn)
	holder.add_child(fit)

	# Hover pads where the wheels were (more pairs on long vehicles).
	var half := dims * Vector3(k, k, k * stretch) * 0.5
	var pairs := 2 if half.z < 4.0 else 3
	for i in pairs:
		var z := lerpf(-half.z * 0.62, half.z * 0.62, float(i) / float(pairs - 1))
		for x in [-1.0, 1.0]:
			hover_pad(holder, Vector3(x * half.x * 0.72, -half.y + 0.02, z), 0.35 * minf(k, 1.6))
	return holder


## A glowing hover thruster disc (used under cars and trailers).
static func hover_pad(parent: Node3D, pos: Vector3, radius: float) -> void:
	var key := "padmesh%.2f" % radius
	if not _mats.has(key):
		var pad := CylinderMesh.new()
		pad.top_radius = radius * 0.9
		pad.bottom_radius = radius
		pad.height = 0.08
		pad.radial_segments = 12
		pad.material = _glow("pad", Color(0.35, 0.95, 1.0), 5.0)
		_mats[key] = pad
	var p := MeshInstance3D.new()
	p.mesh = _mats[key]
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = pos
	parent.add_child(p)


## Transform of `node` relative to `root` (works before the nodes are in the scene tree).
static func _local_xform(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Swaps lights/windows for game materials; returns the paint surfaces as [mesh, surface] pairs.
static func _style_car_mesh(mi: MeshInstance3D, paint: Material, paintable: Variant) -> Array:
	var slots := []
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		var nm := m.resource_name if m else ""
		if nm in ["Headlights", "Lights"]:
			mi.set_surface_override_material(s, _glow("head", Color(1.0, 0.93, 0.75), 4.0))
		elif nm in ["TailLights", "BrakeLight"]:
			mi.set_surface_override_material(s, _glow("tail", Color(1.0, 0.12, 0.2), 4.0))
		elif nm == "Windows":
			mi.set_surface_override_material(s, _window_mat())
		elif (paintable == null and not nm in FIXED_SURFACES) or (paintable is Array and nm in paintable):
			slots.append([mi, s])
			if paint:
				mi.set_surface_override_material(s, paint)
	return slots


## Recolours a car made by car().
static func repaint(car_model: Node3D, mat: Material) -> void:
	for slot in car_model.get_meta("paint_slots", []):
		(slot[0] as MeshInstance3D).set_surface_override_material(slot[1], mat)


static func _window_mat() -> StandardMaterial3D:
	if not _mats.has("win"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.08, 0.1, 0.16)
		m.metallic = 0.8
		m.roughness = 0.08
		m.metallic_specular = 1.0
		_mats["win"] = m
	return _mats["win"]


## Glossy car paint in a given colour (one material per colour is shared by all cars).
static func paint(color: Color) -> StandardMaterial3D:
	var key := "paint_" + color.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = 0.35
		m.roughness = 0.28
		m.clearcoat_enabled = true
		m.clearcoat = 0.6
		_mats[key] = m
	return _mats[key]


## Stable character choice for a fare (same person at the pickup and in the back seat).
static func pick_for(shirt: Color) -> int:
	return hash(shirt.to_html())


## A person, ~1.8 m tall, feet at the origin, facing -Z. `pick` chooses the character (any int).
## `anim`: "Idle", "Wave" (waves then idles, repeating) or "" (still pose).
static func person(pick: int, anim := "Idle") -> Node3D:
	var model: Node3D = _scene(PEOPLE[posmod(pick, PEOPLE.size())]).instantiate()
	var holder := Node3D.new()
	holder.name = "Person"
	holder.add_child(model)
	model.rotation.y = PI
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap and anim != "":
		ap.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
		ap.get_animation("Wave").loop_mode = Animation.LOOP_NONE
		ap.play("Idle")
		ap.seek(randf() * 1.5)
		if anim == "Wave":
			var wave := func() -> void:
				ap.play("Wave")
				ap.queue("Idle")
			wave.call()
			var t := Timer.new()
			t.wait_time = 4.0
			t.autostart = true
			t.timeout.connect(wave)
			holder.add_child(t)
	return holder


## Switches a person() to another looping animation ("Walk", "Idle", "Run"...).
static func play(person_node: Node3D, anim: String) -> void:
	var ap := person_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap and ap.has_animation(anim):
		person_node.remove_meta("base_pose")   # leave a pose() hold, the animation takes over again
		ap.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
		ap.play(anim, 0.2)


## Holds a person() in a procedural pose, built on one still frame of `base_anim`
## (feet side by side for "Idle_Neutral"):
## - `sit` 0..1: hips and knees bend to sitting, the back and head lean forward;
##   the feet rise by SIT_DROP * sit, so lower the person by that to keep them on the floor;
## - `duck` 0..1: extra forward lean of the back and head (getting under a car roof);
## - `together` 0..1: feet closer together.
## Model space of the rig: +Y up, the person faces +Z, their left is +X. play() ends the hold.
const SIT_DROP := 0.42
static func pose(person_node: Node3D, sit: float, duck := 0.0, together := 0.0, base_anim := "Idle_Neutral") -> void:
	var skels := person_node.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var sk := skels[0] as Skeleton3D
	if not person_node.has_meta("base_pose"):
		var ap := person_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap and ap.has_animation(base_anim):
			ap.play(base_anim, 0.0)
			ap.seek(0.5, true)   # apply that frame now
			ap.pause()
		var base: Array[Transform3D] = []
		for b in sk.get_bone_count():
			base.append(sk.get_bone_pose(b))
		person_node.set_meta("base_pose", base)
	var base_pose: Array[Transform3D] = person_node.get_meta("base_pose")
	var x := Vector3.RIGHT
	var spread := 0.07 * together
	var lean := 0.25 * sit + 0.35 * duck
	var turns := {   # model-space rotation for each bone, about its own joint
		"UpperLeg.L": Basis(x, -1.45 * sit) * Basis(Vector3.BACK, -spread),
		"UpperLeg.R": Basis(x, -1.45 * sit) * Basis(Vector3.BACK, spread),
		"LowerLeg.L": Basis(x, 1.5 * sit),
		"LowerLeg.R": Basis(x, 1.5 * sit),
		"Abdomen": Basis(x, lean),
		"Chest": Basis(x, lean),
		"Head": Basis(x, 0.15 * sit + 0.3 * duck),
	}
	var globals: Array[Transform3D] = []
	for b in sk.get_bone_count():
		var parent := sk.get_bone_parent(b)
		var g: Transform3D = base_pose[b] if parent < 0 else globals[parent] * base_pose[b]
		var bone_name := sk.get_bone_name(b)
		if turns.has(bone_name):
			g.basis = (turns[bone_name] as Basis) * g.basis
		globals.append(g)
		var local := g if parent < 0 else globals[parent].affine_inverse() * g
		sk.set_bone_pose_rotation(b, local.basis.get_rotation_quaternion())
